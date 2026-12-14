// mfdebloat – ModernFive's speed helper (runs as root, started by launchd).
//
// Stops iOS 12 background services the 5s doesn't need: cellular-only extras (there's
// no SIM), Apple diagnostics/telemetry uploaders, the software-update checkers (keeps
// the phone on 12.5.7), and heavy background analysis (photo analysis, Siri suggestions).
//
// SAFE BY DESIGN: it only *unloads* services for this boot (launchctl unload, no -w).
// Nothing is deleted and nothing is written to launchd's disabled list, so a reboot
// without the jailbreak always comes back to a completely stock phone, and turning
// the switch off loads everything again right away.
#import <Foundation/Foundation.h>
#include <spawn.h>
#include <sys/wait.h>
#include <sys/sysctl.h>

extern char **environ;

#define PREFS @"/var/mobile/Library/Preferences/com.sleeeeeepylmao.modernfive.plist"
#define LOG   @"/var/mobile/Library/Logs/ModernFive-Speed.log"

// Label → why it's safe to stop. Only services whose plist exists are touched.
static NSDictionary<NSString *, NSString *> *MFServices(void) {
    return @{
        // Cellular-only (no SIM in this 5s)
        @"com.apple.DumpBasebandCrash":        @"saves cellular-modem crash logs",
        @"com.apple.awdd":                     @"wireless/cellular diagnostics for Apple",
        @"com.apple.MobileInternetSharing":    @"Personal Hotspot from this phone's cellular data",
        @"com.apple.CallHistorySyncHelper":    @"syncs phone-call history",
        @"com.apple.vmd":                      @"visual voicemail",
        @"com.apple.voicemail.vmd":            @"visual voicemail",
        // Diagnostics / telemetry sent to Apple
        @"com.apple.analyticsd":               @"usage analytics",
        @"com.apple.dprivacyd":                @"differential-privacy statistics",
        @"com.apple.rtcreportingd":            @"reporting phone-home",
        @"com.apple.securityuploadd":          @"uploads security events to Apple",
        @"com.apple.OTACrashCopier":           @"copies crash logs for Apple",
        @"com.apple.ProxiedCrashCopier":       @"copies Apple Watch crash logs",
        @"com.apple.tailspind":                @"performance snapshots",
        @"com.apple.spindump":                 @"hang snapshots",
        @"com.apple.hangreporter":             @"hang reports",
        @"com.apple.hangtracerd":              @"hang tracing",
        @"com.apple.symptomsd-diag":           @"network diagnostics reports",
        @"com.apple.corecaptured":             @"Wi-Fi/Bluetooth diagnostic captures",
        @"com.apple.iosdiagnosticsd":          @"Apple diagnostics sessions",
        // Software update (keeps 12.5.7, stops update downloads and nags)
        @"com.apple.mobile.softwareupdated":   @"software update service",
        @"com.apple.softwareupdateservicesd":  @"OTA update downloads",
        @"com.apple.OTATaskingAgent":          @"checks for OTA updates",
        // Heavy background work
        @"com.apple.mediaanalysisd":           @"analyses photos/videos in the background (CPU heavy)",
        @"com.apple.suggestd":                 @"Siri Suggestions scanning (CPU heavy)",
        @"com.apple.tipsd":                    @"Tips app notifications",
        @"com.apple.ap.adprivacyd":            @"ad tracking",
        @"com.apple.ap.promotedcontentd":      @"App Store / News ads",
    };
}

static void MFLog(NSString *line) {
    NSString *stamp = [NSDateFormatter localizedStringFromDate:[NSDate date] dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterMediumStyle];
    NSString *old = [NSString stringWithContentsOfFile:LOG encoding:NSUTF8StringEncoding error:nil] ?: @"";
    if (old.length > 20000) old = [old substringFromIndex:old.length - 10000];
    NSString *all = [old stringByAppendingFormat:@"%@  %@\n", stamp, line];
    [all writeToFile:LOG atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static NSString *MFLaunchctl(void) {
    for (NSString *p in @[@"/bin/launchctl", @"/usr/bin/launchctl", @"/sbin/launchctl", @"/usr/sbin/launchctl"])
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:p]) return p;
    return nil;
}

static int MFRun(NSString *tool, NSArray<NSString *> *args) {
    NSMutableArray *all = [NSMutableArray arrayWithObject:tool];
    [all addObjectsFromArray:args];
    char **argv = calloc(all.count + 1, sizeof(char *));
    for (NSUInteger i = 0; i < all.count; i++) argv[i] = (char *)[all[i] UTF8String];
    pid_t pid = 0;
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, 2, "/dev/null", O_WRONLY, 0);
    int rc = posix_spawn(&pid, tool.UTF8String, &fa, NULL, argv, environ);
    posix_spawn_file_actions_destroy(&fa);
    free(argv);
    if (rc != 0) return rc;
    int status = 0;
    waitpid(pid, &status, 0);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSString *mode = argc > 1 ? @(argv[1]) : @"apply";
        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:PREFS];
        BOOL master = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
        BOOL want = prefs[@"debloat"] ? [prefs[@"debloat"] boolValue] : YES;
        BOOL stop = ([mode isEqualToString:@"apply"] || [mode isEqualToString:@"force"]) && master && want;

        // Only act when the wanted state changes (prefs are rewritten often).
        NSString *stateFile = @"/var/mobile/Library/Logs/ModernFive-Speed.state";
        NSString *last = [NSString stringWithContentsOfFile:stateFile encoding:NSUTF8StringEncoding error:nil];
        // The state includes the boot time, so after every reboot (+ jailbreak) it runs again.
        struct timeval boot = {0};
        size_t len = sizeof(boot);
        int mib[2] = { CTL_KERN, KERN_BOOTTIME };
        sysctl(mib, 2, &boot, &len, NULL, 0);
        NSString *now = [NSString stringWithFormat:@"%@@%ld", stop ? @"stopped" : @"normal", (long)boot.tv_sec];
        if ([last isEqualToString:now] && ![mode isEqualToString:@"force"]) return 0;

        NSString *lc = MFLaunchctl();
        if (!lc) { MFLog(@"launchctl not found – nothing changed"); return 0; }
        NSUInteger done = 0;
        NSMutableArray *names = [NSMutableArray array];
        NSDictionary *services = MFServices();
        for (NSString *label in [services.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            NSString *plist = [NSString stringWithFormat:@"/System/Library/LaunchDaemons/%@.plist", label];
            if (![[NSFileManager defaultManager] fileExistsAtPath:plist]) continue;
            int rc = MFRun(lc, @[stop ? @"unload" : @"load", plist]);
            if (rc == 0) { done++; [names addObject:label]; }
        }
        [now writeToFile:stateFile atomically:YES encoding:NSUTF8StringEncoding error:nil];
        MFLog([NSString stringWithFormat:@"%@ %lu services: %@", stop ? @"Stopped" : @"Started again", (unsigned long)done,
               [names componentsJoinedByString:@", "]]);
    }
    return 0;
}
