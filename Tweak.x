// ModernFive — SpringBoard part
// iOS 12.x, iPhone 5s (arm64). Every private class/method is checked before use,
// so a wrong guess means "feature doesn't work", not "SpringBoard crashes".

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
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
static BOOL mfHomeBar;
static BOOL mfSwipeUpHome;
static BOOL mfTopRightCC;
static BOOL mfCorners;
static BOOL mfFloatingDock;
static BOOL mfHideLabels;
static BOOL mfCustomIcons;
static BOOL mfKeepAlive;
static BOOL mfAutoReconnect;

static void MFLoadPrefs(void) {
    mfEnabled       = MFPrefBool(@"enabled", YES);
    mfHomeBar       = mfEnabled && MFPrefBool(@"homeBar", YES);
    mfSwipeUpHome   = mfEnabled && MFPrefBool(@"swipeUpHome", YES);
    mfTopRightCC    = mfEnabled && MFPrefBool(@"topRightCC", YES);
    mfCorners       = mfEnabled && MFPrefBool(@"roundedCorners", YES);
    mfFloatingDock  = mfEnabled && MFPrefBool(@"floatingDock", YES);
    mfHideLabels    = mfEnabled && MFPrefBool(@"hideLabels", NO);
    mfCustomIcons   = mfEnabled && MFPrefBool(@"customIcons", YES);
    mfKeepAlive     = mfEnabled && MFPrefBool(@"keepAlive", YES);
    mfAutoReconnect = mfEnabled && MFPrefBool(@"autoReconnect", YES);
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

    for (MFPassthroughWindow *w in mfCornerWindows) w.hidden = !mfCorners;
    mfHomeBarWindow.hidden = !mfHomeBar;
}

#pragma mark - SpringBoard launch

%hook SpringBoard
- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    MFUpdateOverlay();
    MFKeepAliveConfigure(mfKeepAlive, mfAutoReconnect);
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

#pragma mark - Live settings changes

static void MFPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                           const void *object, CFDictionaryRef userInfo) {
    MFLoadPrefs();
    dispatch_async(dispatch_get_main_queue(), ^{
        MFUpdateOverlay();
        [mfIconCache removeAllObjects];
    });
    MFKeepAliveConfigure(mfKeepAlive, mfAutoReconnect);
}

%ctor {
    @autoreleasepool {
        MFLoadPrefs();
        mfIconCache = [NSCache new];

        %init(_ungrouped);
        if (%c(SBCoverSheetSystemGesturesDelegate)) %init(TopRightCC);
        else NSLog(@"[ModernFive] SBCoverSheetSystemGesturesDelegate missing");
        if (%c(SBControlCenterController)) %init(SwipeUpHome);
        if (%c(SBDockView)) %init(FloatingDock);
        if (%c(SBIconView)) %init(IconLabels);
        if (%c(SBApplicationIcon)) %init(CustomIcons);

        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                        MFPrefsChanged, CFSTR(MF_PREFS_CHANGED), NULL,
                                        CFNotificationSuspensionBehaviorCoalesce);
    }
}
