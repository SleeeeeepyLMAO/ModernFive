// ModernFive — SpringBoard part
// iOS 12.x, iPhone 5s (arm64). Every private class/method is checked before use,
// so a wrong guess means "feature doesn't work", not "SpringBoard crashes".

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import "Prefs.h"
#import "HotspotKeeper.h"

#pragma mark - Private interfaces (iOS 12)

@interface UIWindow (MFPrivate)
- (void)_setSecure:(BOOL)secure;
@end

@interface SBControlCenterController : NSObject
+ (instancetype)sharedInstance;
- (void)presentAnimated:(BOOL)animated;
- (void)presentAnimated:(BOOL)animated completion:(id)completion;
@end

@interface SBUIController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)handleHomeButtonSinglePressUp;
- (void)clickedMenuButton;
@end

@interface SpringBoard : UIApplication
- (void)_simulateHomeButtonPress;
@end

@interface SBIcon : NSObject
@end

@interface SBApplicationIcon : SBIcon
- (NSString *)applicationBundleID;
@end

@interface SBDockView : UIView
@end

@interface SBIconView : UIView
@end

#pragma mark - Settings

static BOOL mfEnabled;
static BOOL mfTripped;        // emergency switch / crash guard turned ModernFive off
static BOOL mfNative;         // iPhone X Mode, as it was when SpringBoard started
static BOOL mfHomeBar;
static BOOL mfSwipeUpHome;
static BOOL mfTopRightCC;
static BOOL mfCorners;
static BOOL mfFloatingDock;
static BOOL mfHideLabels;
static BOOL mfCustomIcons;
static BOOL mfIsland;          // look-only "Dynamic Island" pill at the top
static BOOL mfKeepAlive;
static BOOL mfAutoReconnect;
static BOOL mfHotspotOnly;
static BOOL mfEmergencySwitch;
static int mfScreenshotComboFix; // Home+Power screenshot fix: 2 = waiting for the press set, 1 = skip next click shortcut, 0 = done

// Settings that only apply after a respring (they're read when a process starts).
static NSString *MFRespringSignature(void) {
    NSMutableString *s = [NSMutableString string];
    for (NSString *k in @[@"enabled", @"safeModeTripped", @"nativeGestures", @"homeBar", @"bottomInset",
                          @"keyboardDock", @"roundedDock", @"modernStatusBar", @"lockScreenButtons", @"reduceRows", @"fasterAnimations"]) {
        BOOL fallback = !([k isEqualToString:@"safeModeTripped"] || [k isEqualToString:@"lockScreenButtons"] || [k isEqualToString:@"reduceRows"]);
        [s appendString:MFPrefBool(k, fallback) ? @"1" : @"0"];
    }
    return s;
}
static NSString *mfLaunchSignature;

static void MFLoadPrefs(void) {
    mfTripped       = MFPrefBool(@"safeModeTripped", NO);
    mfEnabled       = !mfTripped && MFPrefBool(@"enabled", YES);
    mfHomeBar       = mfEnabled && MFPrefBool(@"homeBar", YES);
    mfSwipeUpHome   = mfEnabled && MFPrefBool(@"swipeUpHome", YES);
    mfTopRightCC    = mfEnabled && MFPrefBool(@"topRightCC", YES);
    mfCorners       = mfEnabled && MFPrefBool(@"roundedCorners", YES);
    mfFloatingDock  = mfEnabled && MFPrefBool(@"roundedDock", YES);
    mfHideLabels    = mfEnabled && MFPrefBool(@"hideLabels", NO);
    mfCustomIcons   = mfEnabled && MFPrefBool(@"customIcons", YES);
    mfIsland        = mfEnabled && MFPrefBool(@"fakeIsland", NO);
    mfKeepAlive     = mfEnabled && MFPrefBool(@"keepAlive", YES);
    mfAutoReconnect = mfEnabled && MFPrefBool(@"autoReconnect", YES);
    mfHotspotOnly   = MFPrefBool(@"hotspotOnly", YES);
    mfEmergencySwitch = MFPrefBool(@"emergencySwitch", YES); // works even while disabled
}

#pragma mark - Helpers

static id MFIvar(id obj, const char *name) {
    if (!obj) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    return iv ? object_getIvar(obj, iv) : nil;
}

static CGSize MFScreenSize(void) {
    return [UIScreen mainScreen].bounds.size;
}

static void MFPresentControlCenter(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class cls = %c(SBControlCenterController);
        SBControlCenterController *cc = [cls respondsToSelector:@selector(sharedInstance)] ? [cls sharedInstance] : nil;
        if ([cc respondsToSelector:@selector(presentAnimated:)]) {
            [cc presentAnimated:YES];
        } else if ([cc respondsToSelector:@selector(presentAnimated:completion:)]) {
            [cc presentAnimated:YES completion:nil];
        } else {
            NSLog(@"[ModernFive] can't find a way to open Control Center");
        }
    });
}

static void MFGoHome(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class ui = %c(SBUIController);
        SBUIController *c = [ui respondsToSelector:@selector(sharedInstance)] ? [ui sharedInstance] : nil;
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        if ([c respondsToSelector:@selector(handleHomeButtonSinglePressUp)]) {
            [c handleHomeButtonSinglePressUp];
        } else if ([sb respondsToSelector:@selector(_simulateHomeButtonPress)]) {
            [sb _simulateHomeButtonPress];
        } else if ([c respondsToSelector:@selector(clickedMenuButton)]) {
            [c clickedMenuButton];
        } else {
            NSLog(@"[ModernFive] can't find a way to go home");
        }
    });
}


@interface FBSystemService : NSObject
+ (instancetype)sharedInstance;
- (void)exitAndRelaunch:(BOOL)relaunch;
@end

@interface SpringBoard (MFRespring)
- (void)_relaunchSpringBoardNow;
@end

static void MFRespring(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class fb = %c(FBSystemService);
        FBSystemService *svc = [fb respondsToSelector:@selector(sharedInstance)] ? [fb sharedInstance] : nil;
        if ([svc respondsToSelector:@selector(exitAndRelaunch:)]) {
            [svc exitAndRelaunch:YES];
            return;
        }
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        if ([sb respondsToSelector:@selector(_relaunchSpringBoardNow)]) [sb _relaunchSpringBoardNow];
    });
}

// A plain alert shown by SpringBoard over whatever is on screen. The window
// takes touches only while the alert is up and is thrown away afterwards.
static UIWindow *mfAlertWindow;

static void MFShowAlert(NSString *title, NSString *message, NSString *actionTitle, void (^action)(void)) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (mfAlertWindow) return; // one at a time
        UIWindow *w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 50;
        w.backgroundColor = [UIColor clearColor];
        if ([w respondsToSelector:@selector(_setSecure:)]) [w _setSecure:YES];
        UIViewController *root = [UIViewController new];
        root.view.backgroundColor = [UIColor clearColor];
        w.rootViewController = root;
        mfAlertWindow = w;
        [w makeKeyAndVisible];

        void (^close)(void) = ^{
            mfAlertWindow.hidden = YES;
            mfAlertWindow = nil;
        };
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message
                                                             preferredStyle:UIAlertControllerStyleAlert];
        if (action) {
            [ac addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel
                                                 handler:^(UIAlertAction *a) { close(); }]];
            [ac addAction:[UIAlertAction actionWithTitle:actionTitle style:UIAlertActionStyleDefault
                                                 handler:^(UIAlertAction *a) { close(); action(); }]];
        } else {
            [ac addAction:[UIAlertAction actionWithTitle:actionTitle ?: @"OK" style:UIAlertActionStyleCancel
                                                 handler:^(UIAlertAction *a) { close(); }]];
        }
        [root presentViewController:ac animated:YES completion:nil];

        // Safety net: never leave an alert window over the screen. If nobody
        // answers within 20 seconds, take it away (counts as "Later").
        UIWindow *shown = w;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (mfAlertWindow == shown) {
                [ac dismissViewControllerAnimated:NO completion:nil];
                close();
            }
        });
    });
}

#pragma mark - Overlay windows (home bar + rounded corners)
// v0.1.1: one small window per piece (4 corners + home bar) instead of one
// full-screen window. A SpringBoard window above an app swallows that app's
// touches at the system level, so each window also tells the system to skip it
// when deciding where a touch goes (_ignoresHitTest), and is only as big as the
// thing it draws, so it can never cover anything you need to tap.

@interface MFPassthroughWindow : UIWindow
@end
@implementation MFPassthroughWindow
- (BOOL)_ignoresHitTest { return YES; }
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event { return nil; }
- (BOOL)_canBecomeKeyWindow { return NO; }
@end

// Draws black outside a screen-sized rounded rectangle, for one corner window.
@interface MFCornerView : UIView
@property (nonatomic) CGFloat radius;
@property (nonatomic) CGPoint screenOrigin; // this view's top-left in screen coordinates
@end
@implementation MFCornerView
- (void)drawRect:(CGRect)rect {
    CGSize screen = [UIScreen mainScreen].bounds.size;
    CGRect rounded = CGRectMake(-self.screenOrigin.x, -self.screenOrigin.y, screen.width, screen.height);
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:self.bounds];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:rounded cornerRadius:self.radius]];
    path.usesEvenOddFillRule = YES;
    [[UIColor blackColor] setFill];
    [path fill];
}
@end

static NSMutableArray<MFPassthroughWindow *> *mfCornerWindows;
static MFPassthroughWindow *mfHomeBarWindow;
static MFPassthroughWindow *mfIslandWindow;

static const CGFloat kMFCornerRadius  = 20.0;
static const CGFloat kMFHomeBarBottom = 8.0;   // gap between pill and screen edge
static const CGFloat kMFHomeBarHeight = 5.0;

static MFPassthroughWindow *MFMakeOverlayWindow(CGRect frame) {
    MFPassthroughWindow *w = [[MFPassthroughWindow alloc] initWithFrame:frame];
    w.windowLevel = 10000;                 // above apps, Control Center and alerts
    w.backgroundColor = [UIColor clearColor];
    w.userInteractionEnabled = NO;
    w.opaque = NO;
    if ([w respondsToSelector:@selector(_setSecure:)]) [w _setSecure:YES]; // lock screen too
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = [UIColor clearColor];
    root.view.userInteractionEnabled = NO;
    w.rootViewController = root;
    return w;
}

static void MFUpdateOverlay(void) {
    CGRect screen = [UIScreen mainScreen].bounds;

    if (!mfCornerWindows) {
        mfCornerWindows = [NSMutableArray array];
        CGFloat r = kMFCornerRadius;
        CGPoint origins[4] = {
            CGPointMake(0, 0),
            CGPointMake(screen.size.width - r, 0),
            CGPointMake(0, screen.size.height - r),
            CGPointMake(screen.size.width - r, screen.size.height - r),
        };
        for (int i = 0; i < 4; i++) {
            MFPassthroughWindow *w = MFMakeOverlayWindow(CGRectMake(origins[i].x, origins[i].y, r, r));
            MFCornerView *v = [[MFCornerView alloc] initWithFrame:CGRectMake(0, 0, r, r)];
            v.radius = r;
            v.screenOrigin = origins[i];
            v.opaque = NO;
            v.backgroundColor = [UIColor clearColor];
            v.userInteractionEnabled = NO;
            [w.rootViewController.view addSubview:v];
            [mfCornerWindows addObject:w];
        }
    }

    if (!mfHomeBarWindow) {
        // iPhone 17 home bar is ~134x5pt on a 402pt-wide screen; scale it for 320pt.
        CGFloat barW = round(screen.size.width * 0.34);
        CGFloat pad = 4.0; // room for the shadow
        CGRect frame = CGRectMake((screen.size.width - barW) / 2.0 - pad,
                                  screen.size.height - kMFHomeBarBottom - kMFHomeBarHeight - pad,
                                  barW + pad * 2, kMFHomeBarHeight + pad * 2);
        mfHomeBarWindow = MFMakeOverlayWindow(frame);
        UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(pad, pad, barW, kMFHomeBarHeight)];
        bar.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
        bar.layer.cornerRadius = kMFHomeBarHeight / 2.0;
        bar.layer.shadowColor = [UIColor blackColor].CGColor;
        bar.layer.shadowOpacity = 0.35;
        bar.layer.shadowRadius = 2.0;
        bar.layer.shadowOffset = CGSizeZero;
        bar.userInteractionEnabled = NO;
        [mfHomeBarWindow.rootViewController.view addSubview:bar];
    }

    if (!mfIslandWindow) {
        // A black pill in the middle of the status bar, where the iPhone X split
        // status bar leaves a gap. iOS 12 has no Dynamic Island, so it's look only.
        // iPhone 17: ~126pt wide on 402pt; the 5s status bar is 20pt tall, so the
        // pill is scaled down to sit inside it.
        CGFloat w = round(screen.size.width * 0.30);
        CGFloat h = 18.0;
        mfIslandWindow = MFMakeOverlayWindow(CGRectMake((screen.size.width - w) / 2.0, 1.0, w, h));
        UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h)];
        pill.backgroundColor = [UIColor blackColor];
        pill.layer.cornerRadius = h / 2.0;
        pill.userInteractionEnabled = NO;
        [mfIslandWindow.rootViewController.view addSubview:pill];
    }

    for (MFPassthroughWindow *w in mfCornerWindows) w.hidden = !mfCorners;
    mfHomeBarWindow.hidden = !(mfHomeBar && !mfNative);
    mfIslandWindow.hidden = !mfIsland;
}

#pragma mark - SpringBoard launch

%hook SpringBoard
- (void)applicationDidFinishLaunching:(id)application {
    if (mfEnabled && mfNative) mfScreenshotComboFix = 2;
    %orig;
    MFUpdateOverlay();
    MFKeepAliveConfigure(mfKeepAlive, mfAutoReconnect, mfHotspotOnly);
    if (mfTripped) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            MFShowAlert(@"ModernFive is off",
                        @"It was switched off by the emergency volume buttons or because SpringBoard kept restarting. Turn \"Emergency Off\" off in Settings → ModernFive to use it again.",
                        @"OK", nil);
        });
    }
}
%end

#pragma mark - Swipe down from the top-right = Control Center
// iOS 12 runs "swipe down from the top" through SBCoverSheetSystemGesturesDelegate's
// presentGestureRecognizer. When it starts on the right side, open Control Center
// instead of the notifications. Only the starting x matters: when this is asked,
// the finger has barely moved, so don't check direction.

@interface SBCoverSheetSystemGesturesDelegate : NSObject
@property (retain, nonatomic) UIPanGestureRecognizer *presentGestureRecognizer;
@end

%group TopRightCC
%hook SBCoverSheetSystemGesturesDelegate
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    BOOL isPresentGesture = [self respondsToSelector:@selector(presentGestureRecognizer)]
                            && g == self.presentGestureRecognizer;
    if (mfTopRightCC && isPresentGesture) {
        UIView *v = g.view;
        CGFloat width = v ? v.bounds.size.width : MFScreenSize().width;
        CGFloat x = [g locationInView:v].x;
        if (x > width * 0.62) {
            MFPresentControlCenter();
            return NO; // don't also pull down Notification Center
        }
    }
    return %orig;
}
%end
%end

#pragma mark - Swipe up from the bottom = go home
// On a 5s, iOS 12's bottom-edge swipe is an SBGrabberTongue whose delegate is
// SBControlCenterController. With "Swipe Up to Go Home" on, we swallow every
// pull callback (so Control Center never opens from the bottom) and go home
// when the swipe ends far or fast enough.

%group SwipeUpHome
%hook SBControlCenterController
- (void)grabberTongueBeganPulling:(id)tongue withDistance:(double)distance andVelocity:(double)velocity {
    if (!mfSwipeUpHome) %orig;
}
- (void)grabberTongueUpdatedPulling:(id)tongue withDistance:(double)distance andVelocity:(double)velocity {
    if (!mfSwipeUpHome) %orig;
}
- (void)grabberTongueEndedPulling:(id)tongue withDistance:(double)distance andVelocity:(double)velocity {
    if (!mfSwipeUpHome) { %orig; return; }
    if (fabs(distance) > 40.0 || fabs(velocity) > 400.0) MFGoHome();
}
- (void)grabberTongueCanceledPulling:(id)tongue withDistance:(double)distance andVelocity:(double)velocity {
    if (!mfSwipeUpHome) %orig;
}
// Fullscreen apps/games show a small arrow on the first swipe; go straight through instead.
- (BOOL)grabberTongue:(id)tongue shouldShowTongueOnFirstSwipeWithEdgeLocation:(double)location {
    return mfSwipeUpHome ? NO : %orig;
}
%end
%end

#pragma mark - Floating, rounded dock
// Background is inset and rounded, and lifted so the home bar sits in the gap
// under it instead of cutting into it. The icons are lifted by the same amount
// so they stay centered on the background.

static const CGFloat kMFDockSide   = 8.0;
static const CGFloat kMFDockTop    = 2.0;
static const CGFloat kMFDockBottom = 22.0;  // clears the home bar (which ends 13pt from the bottom)

%group FloatingDock
%hook SBDockView
- (void)layoutSubviews {
    %orig;
    UIView *bg = MFIvar(self, "_backgroundView");
    UIView *icons = MFIvar(self, "_iconListView");
    if (mfFloatingDock) {
        CGRect b = self.bounds;
        if ([bg isKindOfClass:[UIView class]]) {
            bg.frame = CGRectMake(kMFDockSide, kMFDockTop,
                                  b.size.width - kMFDockSide * 2,
                                  b.size.height - kMFDockTop - kMFDockBottom);
            bg.layer.cornerRadius = 24.0;
            bg.layer.masksToBounds = YES;
        }
        if ([icons isKindOfClass:[UIView class]]) {
            icons.transform = CGAffineTransformMakeTranslation(0, -(kMFDockBottom - kMFDockTop) / 2.0);
        }
    } else {
        if ([bg isKindOfClass:[UIView class]]) {
            bg.layer.cornerRadius = 0;
            bg.layer.masksToBounds = NO;
        }
        if ([icons isKindOfClass:[UIView class]]) icons.transform = CGAffineTransformIdentity;
    }
}
%end
%end

#pragma mark - Hide icon labels (iOS 18 style option)

%group IconLabels
%hook SBIconView
- (void)layoutSubviews {
    %orig;
    UIView *label = MFIvar(self, "_labelView");
    if ([label isKindOfClass:[UIView class]]) {
        label.hidden = mfHideLabels;
    }
}
%end
%end

#pragma mark - Custom icons
// Drop PNGs named <bundle id>.png (e.g. com.apple.mobilesafari.png) into
// /var/mobile/Library/ModernFive/Icons or /Library/ModernFive/Icons.

static NSCache *mfIconCache;

static UIImage *MFCustomIcon(NSString *bundleID, UIImage *original) {
    if (!bundleID || !original) return nil;
    NSString *cacheKey = [NSString stringWithFormat:@"%@@%.0fx%.0f", bundleID, original.size.width, original.size.height];
    id cached = [mfIconCache objectForKey:cacheKey];
    if (cached == [NSNull null]) return nil;
    if (cached) return cached;

    UIImage *art = nil;
    for (NSString *dir in @[@"/var/mobile/Library/ModernFive/Icons", @"/Library/ModernFive/Icons"]) {
        NSString *path = [dir stringByAppendingPathComponent:[bundleID stringByAppendingString:@".png"]];
        art = [UIImage imageWithContentsOfFile:path];
        if (art) break;
    }
    if (!art) {
        [mfIconCache setObject:[NSNull null] forKey:cacheKey];
        return nil;
    }

    CGRect r = CGRectMake(0, 0, original.size.width, original.size.height);
    UIGraphicsBeginImageContextWithOptions(r.size, NO, original.scale);
    [[UIBezierPath bezierPathWithRoundedRect:r cornerRadius:r.size.width * 0.2237] addClip];
    [art drawInRect:r];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    if (result) [mfIconCache setObject:result forKey:cacheKey];
    return result;
}

%group CustomIcons
%hook SBApplicationIcon
- (id)getIconImage:(int)format {
    UIImage *orig = %orig;
    if (!mfCustomIcons || ![orig isKindOfClass:[UIImage class]]) return orig;
    NSString *bid = [self respondsToSelector:@selector(applicationBundleID)] ? [self applicationBundleID] : nil;
    return MFCustomIcon(bid, orig) ?: orig;
}
- (id)generateIconImage:(int)format {
    UIImage *orig = %orig;
    if (!mfCustomIcons || ![orig isKindOfClass:[UIImage class]]) return orig;
    NSString *bid = [self respondsToSelector:@selector(applicationBundleID)] ? [self applicationBundleID] : nil;
    return MFCustomIcon(bid, orig) ?: orig;
}
%end
%end

#pragma mark - Physical buttons in iPhone X Mode
// iPhone X Mode tells iOS there's no home button. These hooks build the real
// button handlers the 5s way anyway (type 1 = home button), so the Home button,
// Touch ID unlock, Home+Power screenshots and Siri keep working. The selectors
// (including Apple's "initWitHomeButtonType:" typo) are from the iOS 12.0 headers.

%group OriginalButtons
%hook SBHomeHardwareButtonActions
- (id)initWitHomeButtonType:(long long)type {
    return %orig(1);
}
%end

%hook SBLockHardwareButtonActions
- (id)initWithHomeButtonType:(long long)type proximitySensorManager:(id)psm {
    return %orig(1, psm);
}
%end

%hook SBHomeHardwareButton
- (id)initWithScreenshotGestureRecognizer:(id)ss homeButtonType:(long long)type buttonActions:(id)actions gestureRecognizerConfiguration:(id)config {
    return %orig(ss, 1, actions, config);
}
- (id)initWithScreenshotGestureRecognizer:(id)ss homeButtonType:(long long)type {
    return %orig(ss, 1);
}
%end

%hook SBLockHardwareButton
- (id)initWithScreenshotGestureRecognizer:(id)ss shutdownGestureRecognizer:(id)sd proximitySensorManager:(id)psm homeHardwareButton:(id)home volumeHardwareButton:(id)vol buttonActions:(id)actions homeButtonType:(long long)type createGestures:(BOOL)create {
    return %orig(ss, sd, psm, home, vol, actions, 1, create);
}
- (id)initWithScreenshotGestureRecognizer:(id)ss shutdownGestureRecognizer:(id)sd proximitySensorManager:(id)psm homeHardwareButton:(id)home volumeHardwareButton:(id)vol homeButtonType:(long long)type {
    return %orig(ss, sd, psm, home, vol, 1);
}
%end

%hook SBVolumeHardwareButton
- (id)initWithScreenshotGestureRecognizer:(id)ss shutdownGestureRecognizer:(id)sd homeButtonType:(long long)type {
    return %orig(ss, sd, 1);
}
%end
%end

#pragma mark - Home+Power screenshots in iPhone X Mode
// With "no home button", iOS sets the screenshot shortcut to Side + Volume Up
// (press types 104 = lock, 102/103 = volume). Right after SpringBoard starts,
// swap that first set for Lock + Home (104, 101) and skip the duplicate click
// shortcut that follows. Same technique as LittleXS's "original buttons" on iOS 12.

%group ScreenshotCombo
%hook SBPressGestureRecognizer
- (void)setAllowedPressTypes:(NSArray *)types {
    if (mfScreenshotComboFix == 2 && [types isKindOfClass:[NSArray class]]
        && [types isEqual:@[@104, @102, @103]]) {
        mfScreenshotComboFix = 1;
        %orig(@[@104, @101]);
        return;
    }
    %orig;
}
%end

%hook SBClickGestureRecognizer
- (void)addShortcutWithPressTypes:(id)types {
    if (mfScreenshotComboFix == 1) {
        mfScreenshotComboFix = 0;
        return;
    }
    %orig;
}
%end
%end

#pragma mark - iPhone X Mode polish (SpringBoard)

// Reachability on a gesture phone triggers far too easily from the bottom edge;
// LittleXS pins the swipe-down height to 100pt.
%group NativeReachability
%hook SBReachabilitySettings
- (void)setSystemWideSwipeDownHeight:(double)height {
    %orig(100.0);
}
%end
%end

// With the iPhone X status bar, Control Center's header "pocket" sits 20pt too
// low on a 5s and the status bar glitches after closing CC (fix from LittleXS,
// value for rounded corners on iOS 12.1+).
%group CCStatusBarFix
%hook CCUIHeaderPocketView
- (void)setFrame:(CGRect)frame {
    frame.origin.y = -20.0;
    %orig(frame);
}
%end
%end

#pragma mark - Lock screen flashlight & camera buttons (beta, off by default)
// iOS 12 already has the iPhone X lock screen buttons; it only shows them when
// the device "supports" them. The 5s has no 3D Touch, so a tap activates them
// (LittleXS does the same). Apple's own layout is kept.

@interface SBDashBoardQuickActionsView : UIView
- (void)handleButtonPress:(id)button;
@end

%group LockScreenButtons
%hook SBDashBoardQuickActionsViewController
+ (BOOL)deviceSupportsButtons {
    return YES;
}
%end
%hook SBDashBoardQuickActionsView
- (void)handleButtonTouchBegan:(id)button {
    if ([self respondsToSelector:@selector(handleButtonPress:)]) [self handleButtonPress:button];
    else %orig;
}
%end
%end

#pragma mark - One less icon row (off by default)
// On the 4-inch screen the iPhone X floating dock takes more room; dropping one
// home screen row gives the icons space (LittleXS "Reduce Icon Rows by 1").

%group ReduceRows
%hook SBIconListView
+ (NSUInteger)maxVisibleIconRowsInterfaceOrientation:(NSInteger)orientation {
    NSUInteger rows = %orig;
    return rows > 3 ? rows - 1 : rows;
}
%end
%end

#pragma mark - Emergency off switch (volume buttons, no app needed)
// Press Volume Up, Down, Up, Down, Up, Down within 4 seconds: ModernFive turns
// itself off everywhere and resprings. Turn it back on in Settings → ModernFive.

static NSInteger mfLastDirection;          // +1 up, -1 down, 0 none
static NSInteger mfDirectionChanges;
static CFAbsoluteTime mfSequenceStart;

static void MFTripEmergency(NSString *why) {
    NSLog(@"[ModernFive] emergency off: %@", why);
    MFPrefSetBool(@"safeModeTripped", YES);
    MFRespring();
}

static void MFVolumePressed(NSInteger direction) {
    if (!mfEmergencySwitch || mfTripped) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - mfSequenceStart > 4.0) {        // start a new sequence
        mfSequenceStart = now;
        mfDirectionChanges = 0;
        mfLastDirection = 0;
    }
    if (direction == mfLastDirection) return; // same button again (or its key-up)
    mfLastDirection = direction;
    if (++mfDirectionChanges >= 6) {
        mfDirectionChanges = 0;
        MFTripEmergency(@"volume up/down x3");
    }
}

%group EmergencySwitch
%hook SBVolumeHardwareButton
- (void)volumeIncreasePress:(id)press {
    MFVolumePressed(+1);
    %orig;
}
- (void)volumeDecreasePress:(id)press {
    MFVolumePressed(-1);
    %orig;
}
%end
%end

#pragma mark - Crash-loop guard
// If SpringBoard starts 4 times within 3 minutes without ever staying up for a
// minute, assume ModernFive is the problem and turn it off before installing
// any hook. (A launch that stays up a minute clears the history, so normal
// resprings while changing settings don't count.)

#define MF_GUARD_PATH @"/var/mobile/Library/ModernFive/launches.plist"

static BOOL MFCrashGuardTripped(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:[MF_GUARD_PATH stringByDeletingLastPathComponent]
  withIntermediateDirectories:YES attributes:nil error:nil];
    NSArray *old = [NSArray arrayWithContentsOfFile:MF_GUARD_PATH] ?: @[];
    NSDate *now = [NSDate date];
    NSMutableArray *recent = [NSMutableArray array];
    for (id d in old) {
        if ([d isKindOfClass:[NSDate class]] && [now timeIntervalSinceDate:d] < 180.0) [recent addObject:d];
    }
    [recent addObject:now];
    [recent writeToFile:MF_GUARD_PATH atomically:YES];
    return recent.count >= 4;
}

static void MFCrashGuardMarkStable(void) {
    // After a minute of running fine, this launch no longer counts.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[NSFileManager defaultManager] removeItemAtPath:MF_GUARD_PATH error:nil];
    });
}

#pragma mark - Live settings changes

static NSString *mfLastAskedSignature;
static BOOL mfHapticsWasOn;
static BOOL mfBetterACWasOn;

// Better Auto-Correction: if the system's own switches are off, offer (once) to turn
// them on. Nothing changes unless Martin taps "Turn On".
@interface TIPreferencesController : NSObject
+ (instancetype)sharedPreferencesController;
- (id)valueForPreferenceKey:(NSString *)key;
- (void)setValue:(id)value forPreferenceKey:(NSString *)key;
- (void)synchronizePreferences;
@end
static NSArray *MFACKeys(void) { return @[@"KeyboardAutocorrection", @"KeyboardPrediction", @"KeyboardCheckSpelling"]; }
static TIPreferencesController *MFTIPrefs(void) {
    Class c = objc_getClass("TIPreferencesController");
    if (!c) { dlopen("/System/Library/PrivateFrameworks/TextInput.framework/TextInput", RTLD_LAZY); c = objc_getClass("TIPreferencesController"); }
    TIPreferencesController *tc = c ? [c sharedPreferencesController] : nil;
    return [tc respondsToSelector:@selector(valueForPreferenceKey:)] ? tc : nil;
}
static void MFCheckAutocorrect(BOOL evenIfAsked) {
    if (!MFPrefBool(@"betterAutocorrect", YES)) return;
    if (!evenIfAsked && MFPrefBool(@"autocorrectAsked", NO)) return;
    TIPreferencesController *tc = MFTIPrefs();
    if (!tc) return;
    NSMutableArray *off = [NSMutableArray array];
    NSDictionary *names = @{ @"KeyboardAutocorrection": @"Auto-Correction", @"KeyboardPrediction": @"Predictive", @"KeyboardCheckSpelling": @"Check Spelling" };
    for (NSString *k in MFACKeys()) {
        id v = [tc valueForPreferenceKey:k];
        if (v && ![v boolValue]) [off addObject:names[k]];
    }
    MFPrefSetBool(@"autocorrectAsked", YES);
    if (!off.count) return;
    MFShowAlert(@"Auto-Correction is off",
                [NSString stringWithFormat:@"%@ %@ off in Settings > General > Keyboard, so the keyboard won't fix your words. Turn %@ on?",
                 [off componentsJoinedByString:@", "], off.count == 1 ? @"is" : @"are", off.count == 1 ? @"it" : @"them"],
                @"Turn On", ^{
        TIPreferencesController *t2 = MFTIPrefs();
        for (NSString *k in MFACKeys()) [t2 setValue:@YES forPreferenceKey:k];
        if ([t2 respondsToSelector:@selector(synchronizePreferences)]) [t2 synchronizePreferences];
    });
}

// Turning Key Haptics on buzzes once (the same pulse keys use), so it's easy to tell
// whether the phone can vibrate at all (Settings > General > Accessibility > Vibration).
extern void AudioServicesPlaySystemSoundWithVibration(unsigned int inSystemSoundID, id arg, NSDictionary *vibratePattern);
static void MFTestBuzz(void) {
    AudioServicesPlaySystemSoundWithVibration(1352, nil, @{ @"VibePattern": @[@YES, @50], @"Intensity": @1.0 });
}

static void MFPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                           const void *object, CFDictionaryRef userInfo) {
    MFLoadPrefs();
    BOOL hapticsOn = MFPrefBool(@"keyHaptics", YES);
    BOOL justTurnedOn = hapticsOn && !mfHapticsWasOn;
    mfHapticsWasOn = hapticsOn;
    BOOL acOn = MFPrefBool(@"betterAutocorrect", YES);
    BOOL acJustOn = acOn && !mfBetterACWasOn;
    mfBetterACWasOn = acOn;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (justTurnedOn) MFTestBuzz();
        if (acJustOn) MFCheckAutocorrect(YES);
        MFUpdateOverlay();
        [mfIconCache removeAllObjects];

        // Some settings only apply after a respring: offer one.
        NSString *sig = MFRespringSignature();
        if (![sig isEqualToString:mfLaunchSignature] && ![sig isEqualToString:mfLastAskedSignature]) {
            mfLastAskedSignature = sig;
            MFShowAlert(@"ModernFive",
                        @"This change needs a respring. Apps that are already open pick it up after you close and reopen them.",
                        @"Respring", ^{ MFRespring(); });
        }
    });
    MFKeepAliveConfigure(mfKeepAlive, mfAutoReconnect, mfHotspotOnly);
}

#pragma mark - Faster Animations (SpringBoard only)
// SpringBoard's own animations (folders, Control Center, Notification Center, banners,
// app switcher, unlock) run 25% shorter. Only the *duration* is changed, inside
// SpringBoard; apps, games and video keep their normal timing.
static const double kMFAnimScale = 0.75;

@interface BSAnimationSettings : NSObject
- (double)duration;
@end

%group FasterAnimations
%hook UIView
+ (void)animateWithDuration:(NSTimeInterval)d delay:(NSTimeInterval)delay options:(UIViewAnimationOptions)o animations:(void (^)(void))a completion:(void (^)(BOOL))c {
    %orig(d * kMFAnimScale, delay * kMFAnimScale, o, a, c);
}
+ (void)animateWithDuration:(NSTimeInterval)d delay:(NSTimeInterval)delay usingSpringWithDamping:(CGFloat)damp initialSpringVelocity:(CGFloat)v options:(UIViewAnimationOptions)o animations:(void (^)(void))a completion:(void (^)(BOOL))c {
    %orig(d * kMFAnimScale, delay * kMFAnimScale, damp, v, o, a, c);
}
+ (void)transitionWithView:(UIView *)view duration:(NSTimeInterval)d options:(UIViewAnimationOptions)o animations:(void (^)(void))a completion:(void (^)(BOOL))c {
    %orig(view, d * kMFAnimScale, o, a, c);
}
%end
// SpringBoard's settings-based animations (app open/close, unlock, switcher).
%hook BSAnimationSettings
- (double)duration { return %orig * kMFAnimScale; }
%end
%end

%ctor {
    @autoreleasepool {
        BOOL guardTripped = MFCrashGuardTripped();
        if (guardTripped && !MFPrefBool(@"safeModeTripped", NO)) {
            MFPrefSetBool(@"safeModeTripped", YES);
        }

        MFLoadPrefs();
        mfLaunchSignature = MFRespringSignature();
        mfHapticsWasOn = MFPrefBool(@"keyHaptics", YES);
        mfBetterACWasOn = MFPrefBool(@"betterAutocorrect", YES);
        // A little after SpringBoard is up, check the system auto-correction switches (asks once).
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ MFCheckAutocorrect(NO); });
        mfNative = mfEnabled && MFPrefBool(@"nativeGestures", YES);
        mfIconCache = [NSCache new];

        // The emergency switch and the settings listener always run, so ModernFive
        // can be switched off (and back on) even when everything else is off.
        if (%c(SBVolumeHardwareButton)) %init(EmergencySwitch);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        MFPrefsChanged, CFSTR(MF_PREFS_CHANGED), NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);

        %init(_ungrouped); // SpringBoard launch: overlays (respect settings), keep-alive, notices

        if (!mfEnabled) {
            NSLog(@"[ModernFive] off (%@)", mfTripped ? @"emergency/crash guard" : @"disabled in Settings");
            return;
        }
        MFCrashGuardMarkStable();

        if (mfNative) {
            if (%c(SBHomeHardwareButton) && %c(SBLockHardwareButton)) %init(OriginalButtons);
            if (%c(SBPressGestureRecognizer) && %c(SBClickGestureRecognizer)) %init(ScreenshotCombo);
            if (%c(SBReachabilitySettings)) %init(NativeReachability);
        } else {
            if (%c(SBCoverSheetSystemGesturesDelegate)) %init(TopRightCC);
            if (%c(SBControlCenterController)) %init(SwipeUpHome);
            if (%c(SBDockView)) %init(FloatingDock);
        }
        if (MFPrefBool(@"modernStatusBar", YES) && %c(CCUIHeaderPocketView)) %init(CCStatusBarFix);
        if (MFPrefBool(@"reduceRows", NO) && %c(SBIconListView)) %init(ReduceRows);
        if (MFPrefBool(@"lockScreenButtons", NO) && %c(SBDashBoardQuickActionsViewController)
            && %c(SBDashBoardQuickActionsView)) %init(LockScreenButtons);
        if (%c(SBIconView)) %init(IconLabels);
        if (%c(SBApplicationIcon)) %init(CustomIcons);
        if (MFPrefBool(@"fasterAnimations", YES) && %c(BSAnimationSettings)) %init(FasterAnimations);
    }
}
