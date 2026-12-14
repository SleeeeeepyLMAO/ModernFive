#import "HotspotKeeper.h"
#import <UIKit/UIKit.h>
#import <ifaddrs.h>
#import <net/if.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <sys/socket.h>
#import <unistd.h>
#import <fcntl.h>
#import <dlfcn.h>

// SpringBoard's Wi-Fi manager (private, iOS 12)
@interface SBWiFiManager : NSObject
+ (instancetype)sharedInstance;
- (BOOL)wiFiEnabled;
- (void)setWiFiEnabled:(BOOL)enabled;
- (BOOL)isAssociated;
- (BOOL)isAssociatedToIOSHotspot;
@end

// IOKit power assertions, loaded at runtime so we don't need to link IOKit
typedef int MFIOReturn;
typedef uint32_t MFAssertionID;
static MFIOReturn (*pAssertionCreate)(CFStringRef type, uint32_t level, CFStringRef name, MFAssertionID *outID);
static MFIOReturn (*pAssertionRelease)(MFAssertionID assertionID);

static const NSTimeInterval kPingInterval       = 20.0;   // seconds between keep-alive packets
static const int            kMissesBeforeRejoin = 2;      // ~40s without an IP before rejoining
static const NSTimeInterval kMinRejoinGap       = 180.0;  // don't toggle Wi-Fi more than every 3 min
static const NSTimeInterval kBackoffRejoinGap   = 900.0;  // after 5 failed rejoins, wait 15 min
static const NSTimeInterval kHotspotGrace       = 600.0;  // keep trying 10 min after leaving the hotspot

static dispatch_queue_t  gQueue;
static dispatch_source_t gTimer;
static MFAssertionID     gAssertion;
static BOOL              gHasAssertion;
static BOOL              gAutoReconnect;
static BOOL              gHotspotOnly;
static CFAbsoluteTime    gLastOnHotspot;   // last time we saw an iPhone hotspot
static BOOL              gHadWiFi;         // only rejoin if we were connected this session
static int               gMisses;
static int               gFailedRejoins;
static CFAbsoluteTime    gLastRejoin;

static void MFLoadIOKit(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
        if (!h) h = dlopen("/System/Library/Frameworks/IOKit.framework/Versions/A/IOKit", RTLD_NOW);
        if (!h) { NSLog(@"[ModernFive] IOKit not found, keep-alive runs without power assertion"); return; }
        pAssertionCreate  = (__typeof__(pAssertionCreate))dlsym(h, "IOPMAssertionCreateWithName");
        pAssertionRelease = (__typeof__(pAssertionRelease))dlsym(h, "IOPMAssertionRelease");
    });
}

static void MFHoldAssertion(BOOL hold) {
    MFLoadIOKit();
    if (hold && !gHasAssertion && pAssertionCreate) {
        // kIOPMAssertionTypePreventUserIdleSystemSleep, kIOPMAssertionLevelOn (255).
        // The screen still turns off; only the CPU/Wi-Fi stay awake.
        MFIOReturn r = pAssertionCreate(CFSTR("PreventUserIdleSystemSleep"), 255,
                                        CFSTR("ModernFive hotspot keep-alive"), &gAssertion);
        gHasAssertion = (r == 0);
        NSLog(@"[ModernFive] power assertion %@", gHasAssertion ? @"held" : @"FAILED");
    } else if (!hold && gHasAssertion && pAssertionRelease) {
        pAssertionRelease(gAssertion);
        gHasAssertion = NO;
        NSLog(@"[ModernFive] power assertion released");
    }
}

// Returns the IPv4 address on Wi-Fi (en0), or 0 if not connected.
static in_addr_t MFWiFiAddress(void) {
    struct ifaddrs *list = NULL;
    in_addr_t found = 0;
    if (getifaddrs(&list) != 0) return 0;
    for (struct ifaddrs *i = list; i; i = i->ifa_next) {
        if (!i->ifa_addr || i->ifa_addr->sa_family != AF_INET) continue;
        if (strcmp(i->ifa_name, "en0") != 0) continue;
        if (!(i->ifa_flags & IFF_UP) || !(i->ifa_flags & IFF_RUNNING)) continue;
        in_addr_t a = ((struct sockaddr_in *)i->ifa_addr)->sin_addr.s_addr;
        if ((ntohl(a) & 0xFFFF0000) == 0xA9FE0000) continue; // 169.254.x.x = no real connection
        found = a;
        break;
    }
    freeifaddrs(list);
    return found;
}

// Fires one small DNS query. iPhone Personal Hotspot always uses 172.20.10.x with
// the iPhone at 172.20.10.1, so on the hotspot we talk to the iPhone directly
// (works even if the hotspot has no internet). Otherwise we use 1.1.1.1.
static void MFSendKeepAlive(in_addr_t myAddress) {
    static const uint8_t query[] = {
        0x4D, 0x46, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x05, 'a', 'p', 'p', 'l', 'e', 0x03, 'c', 'o', 'm', 0x00,
        0x00, 0x01, 0x00, 0x01
    };
    int s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (s < 0) return;
    fcntl(s, F_SETFL, O_NONBLOCK);

    struct sockaddr_in dst;
    memset(&dst, 0, sizeof(dst));
    dst.sin_len = sizeof(dst);
    dst.sin_family = AF_INET;
    dst.sin_port = htons(53);
    BOOL onHotspot = (ntohl(myAddress) & 0xFFFFFFF0) == 0xAC140A00; // 172.20.10.0/28
    dst.sin_addr.s_addr = onHotspot ? inet_addr("172.20.10.1") : inet_addr("1.1.1.1");

    sendto(s, query, sizeof(query), 0, (struct sockaddr *)&dst, sizeof(dst));
    close(s);
}


// Asks SpringBoard's Wi-Fi manager (main thread) whether we're on an iPhone/iPad
// Personal Hotspot. Falls back to the hotspot's fixed subnet (172.20.10.0/28).
static BOOL MFOnIOSHotspot(in_addr_t addr) {
    __block BOOL onHotspot = NO;
    __block BOOL answered = NO;
    dispatch_sync(dispatch_get_main_queue(), ^{
        Class cls = NSClassFromString(@"SBWiFiManager");
        SBWiFiManager *m = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
        if ([m respondsToSelector:@selector(isAssociatedToIOSHotspot)]) {
            onHotspot = [m isAssociatedToIOSHotspot];
            answered = YES;
        }
    });
    if (!answered && addr) onHotspot = (ntohl(addr) & 0xFFFFFFF0) == 0xAC140A00;
    return onHotspot;
}

static void MFRejoinWiFi(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class cls = NSClassFromString(@"SBWiFiManager");
        SBWiFiManager *m = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
        if (![m respondsToSelector:@selector(setWiFiEnabled:)]) {
            NSLog(@"[ModernFive] SBWiFiManager unavailable, can't rejoin");
            return;
        }
        // Respect the user: if they turned Wi-Fi off themselves, leave it off.
        if ([m respondsToSelector:@selector(wiFiEnabled)] && ![m wiFiEnabled]) return;
        NSLog(@"[ModernFive] Wi-Fi dropped, toggling to rejoin");
        [m setWiFiEnabled:NO];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [m setWiFiEnabled:YES];
        });
    });
}

static void MFTick(void) {
    in_addr_t addr = MFWiFiAddress();
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();

    if (addr) {
        BOOL onHotspot = MFOnIOSHotspot(addr);
        if (onHotspot) gLastOnHotspot = now;
        BOOL care = !gHotspotOnly || onHotspot;
        MFHoldAssertion(care);
        if (!care) return;          // ordinary Wi-Fi with "hotspot only": let iOS save battery
        gHadWiFi = YES;
        gMisses = 0;
        gFailedRejoins = 0;
        MFSendKeepAlive(addr);
        return;
    }

    // Not connected. With "hotspot only", stay awake to rejoin for 10 minutes
    // after the hotspot was last seen, then give up and let the phone sleep.
    BOOL recentlyOnHotspot = (now - gLastOnHotspot) < kHotspotGrace;
    MFHoldAssertion(!gHotspotOnly || recentlyOnHotspot);
    if (!gAutoReconnect || !gHadWiFi) return;
    if (gHotspotOnly && !recentlyOnHotspot) return;
    if (++gMisses < kMissesBeforeRejoin) return;

    NSTimeInterval gap = (gFailedRejoins >= 5) ? kBackoffRejoinGap : kMinRejoinGap;
    if (now - gLastRejoin < gap) return;
    gLastRejoin = now;
    gFailedRejoins++;
    MFRejoinWiFi();
}

void MFKeepAliveConfigure(BOOL enabled, BOOL autoReconnect, BOOL hotspotOnly) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gQueue = dispatch_queue_create("com.sleeeeeepylmao.modernfive.keepalive", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(gQueue, ^{
        gAutoReconnect = autoReconnect;
        gHotspotOnly = hotspotOnly;
        if (enabled && !gTimer) {
            gTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gQueue);
            dispatch_source_set_timer(gTimer, dispatch_time(DISPATCH_TIME_NOW, 0),
                                      (uint64_t)(kPingInterval * NSEC_PER_SEC), 2 * NSEC_PER_SEC);
            dispatch_source_set_event_handler(gTimer, ^{ MFTick(); });
            dispatch_resume(gTimer);
            NSLog(@"[ModernFive] keep-alive on");
        } else if (!enabled && gTimer) {
            dispatch_source_cancel(gTimer);
            gTimer = nil;
            MFHoldAssertion(NO);
            gMisses = 0;
            NSLog(@"[ModernFive] keep-alive off");
        }
    });
}
