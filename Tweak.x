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

// Where a pan started, in screen coordinates.
static BOOL MFPanInfo(UIGestureRecognizer *g, CGPoint *start, CGPoint *translation) {
    if (![g isKindOfClass:[UIPanGestureRecognizer class]]) return NO;
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)g;
    CGPoint now = [pan locationInView:nil];
    CGPoint t = [pan translationInView:nil];
    if (start) *start = CGPointMake(now.x - t.x, now.y - t.y);
    if (translation) *translation = t;
    return YES;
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

// A window that never takes touches, so everything underneath keeps working.
@interface MFPassthroughWindow : UIWindow
@end
@implementation MFPassthroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event { return nil; }
- (BOOL)_canBecomeKeyWindow { return NO; }
@end

// Black masks in the four corners, so the square 5s screen looks rounded.
@interface MFCornersView : UIView
@property (nonatomic) CGFloat radius;
@end
@implementation MFCornersView
- (void)drawRect:(CGRect)rect {
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:self.bounds];
    [path appendPath:[UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.radius]];
    path.usesEvenOddFillRule = YES;
    [[UIColor blackColor] setFill];
    [path fill];
}
@end

static MFPassthroughWindow *mfOverlayWindow;
static UIView *mfHomeBarView;
static MFCornersView *mfCornersView;

static void MFUpdateOverlay(void) {
    if (!mfOverlayWindow) {
        CGRect screen = [UIScreen mainScreen].bounds;
        mfOverlayWindow = [[MFPassthroughWindow alloc] initWithFrame:screen];
        mfOverlayWindow.windowLevel = 10000;           // above apps, CC and alerts
        mfOverlayWindow.backgroundColor = [UIColor clearColor];
        mfOverlayWindow.userInteractionEnabled = NO;
        if ([mfOverlayWindow respondsToSelector:@selector(_setSecure:)]) {
            [mfOverlayWindow _setSecure:YES];          // also show on the lock screen
        }

        UIViewController *root = [UIViewController new];
        root.view.backgroundColor = [UIColor clearColor];
        root.view.userInteractionEnabled = NO;
        mfOverlayWindow.rootViewController = root;

        mfCornersView = [[MFCornersView alloc] initWithFrame:screen];
        mfCornersView.radius = 20.0;
        mfCornersView.opaque = NO;
        mfCornersView.backgroundColor = [UIColor clearColor];
        mfCornersView.userInteractionEnabled = NO;
        [root.view addSubview:mfCornersView];

        // iPhone 17 home bar is ~134x5pt on a 402pt-wide screen; scale it for 320pt.
        CGFloat w = round(screen.size.width * 0.34);
        CGFloat h = 5.0;
        mfHomeBarView = [[UIView alloc] initWithFrame:CGRectMake((screen.size.width - w) / 2.0,
                                                                 screen.size.height - 8.0 - h, w, h)];
        mfHomeBarView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.92];
        mfHomeBarView.layer.cornerRadius = h / 2.0;
        mfHomeBarView.layer.shadowColor = [UIColor blackColor].CGColor;
        mfHomeBarView.layer.shadowOpacity = 0.35;
        mfHomeBarView.layer.shadowRadius = 2.0;
        mfHomeBarView.layer.shadowOffset = CGSizeZero;
        mfHomeBarView.userInteractionEnabled = NO;
        [root.view addSubview:mfHomeBarView];
    }

    mfCornersView.hidden = !mfCorners;
    mfHomeBarView.hidden = !mfHomeBar;
    mfOverlayWindow.hidden = !(mfCorners || mfHomeBar);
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

%group TopRightCC
%hook SBCoverSheetSystemGesturesDelegate
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (mfTopRightCC) {
        CGPoint start, t;
        if (MFPanInfo(g, &start, &t)) {
            CGSize s = MFScreenSize();
            BOOL fromTop = start.y < 44.0 && t.y > 0;
            BOOL rightSide = start.x > s.width * 0.62;
            if (fromTop && rightSide) {
                MFPresentControlCenter();
                return NO; // don't also pull down Notification Center
            }
        }
    }
    return %orig;
}
%end
%end

#pragma mark - Swipe up from the bottom = go home (like the home bar)

%group SwipeUpHome
%hook SBControlCenterController
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (mfSwipeUpHome) {
        CGPoint start, t;
        if (MFPanInfo(g, &start, &t)) {
            CGSize s = MFScreenSize();
            BOOL fromBottom = start.y > s.height - 44.0 && t.y < 0;
            if (fromBottom) {
                MFGoHome();
                return NO; // Control Center now lives in the top-right instead
            }
        }
    }
    return %orig;
}
%end
%end

#pragma mark - Floating, rounded dock

%group FloatingDock
%hook SBDockView
- (void)layoutSubviews {
    %orig;
    UIView *bg = MFIvar(self, "_backgroundView");
    if (![bg isKindOfClass:[UIView class]]) return;
    if (mfFloatingDock) {
        CGRect b = self.bounds;
        CGFloat side = 8.0, top = 4.0, bottom = 10.0;
        bg.frame = CGRectMake(side, top, b.size.width - side * 2, b.size.height - top - bottom);
        bg.layer.cornerRadius = 24.0;
        bg.layer.masksToBounds = YES;
    } else {
        bg.layer.cornerRadius = 0;
        bg.layer.masksToBounds = NO;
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
