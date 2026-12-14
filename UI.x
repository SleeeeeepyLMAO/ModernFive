// ModernFive — loaded into every app and SpringBoard (filter: com.apple.UIKit).
//
// iPhone X Mode: iOS 12 already contains everything Apple built for the iPhone X
// (fluid gestures, the home bar, the app switcher, Control Center from the
// top-right, the inset keyboard). It picks those based on the device's home
// button type, so reporting "no home button" (type 2) switches the whole
// system to the iPhone X behaviour, natively. Approach proven on iOS 11/12 by
// HomeGesture, LittleX and LittleXS. The physical buttons are kept working the
// 5s way by ModernFive.dylib in SpringBoard.
//
// Settings are read once when each process starts, so changes here need a
// respring (and a relaunch of apps that were already open).

#import <UIKit/UIKit.h>
#import "Prefs.h"
#import <objc/runtime.h>
#import <substrate.h>

static BOOL mfNative;
static BOOL mfHomeBar;
static BOOL mfBottomInset;
static BOOL mfKeyboardDock;
static BOOL mfRoundedDock;
static BOOL mfStatusBar;
static BOOL mfFake5G;
static BOOL mfBigKeys;
static BOOL mfKeyHaptics;

static const CGFloat kMFBottomInset = 21.0;   // room for the home bar under app content

#pragma mark - iPhone X Mode

%group NativeGestures
%hook BSPlatform
- (NSInteger)homeButtonType {
    return 2; // "no home button" → iPhone X gestures, home bar, app switcher
}
%end
%end

// Hide Apple's home bar when the Home Bar switch is off.
%group HideNativeHomeBar
%hook MTLumaDodgePillView
- (id)initWithFrame:(CGRect)frame {
    return nil;
}
%end
%end

// Rounded app switcher cards and the iPhone X floating dock follow the
// display's corner radius, which is 0 on a 5s.
%group RoundedDock
%hook UITraitCollection
- (CGFloat)displayCornerRadius {
    return MF_CORNER_RADIUS;
}
%end
%end

// Leave space at the bottom of apps so the home bar doesn't cover tab bars,
// toolbars and buttons (the iPhone X has 34pt; 21pt fits the 5s).
%group BottomInset
%hook UIApplicationSceneSettings
- (UIEdgeInsets)safeAreaInsetsPortrait {
    UIEdgeInsets i = %orig; i.bottom = kMFBottomInset; return i;
}
- (UIEdgeInsets)safeAreaInsetsPortraitUpsideDown {
    UIEdgeInsets i = %orig; i.bottom = kMFBottomInset; return i;
}
- (UIEdgeInsets)safeAreaInsetsLandscapeLeft {
    UIEdgeInsets i = %orig; i.bottom = kMFBottomInset; return i;
}
- (UIEdgeInsets)safeAreaInsetsLandscapeRight {
    UIEdgeInsets i = %orig; i.bottom = kMFBottomInset; return i;
}
%end

// Some apps size their tab bar to exactly 49pt and ignore the safe area.
%hook UITabBar
- (void)layoutSubviews {
    %orig;
    CGRect f = self.frame;
    CGFloat screenH = [UIScreen mainScreen].bounds.size.height;
    if (f.size.height == 49.0 && CGRectGetMaxY(f) >= screenH - 0.5) {
        f.size.height = 49.0 + kMFBottomInset;
        f.origin.y = screenH - f.size.height;
        self.frame = f;
    }
}
%end
%end

// iPhone X keyboard: extra space under the keys for the home bar, with the
// emoji and dictation buttons moved down into it.
%group KeyboardDock
%hook UIKeyboardImpl
+ (UIEdgeInsets)deviceSpecificPaddingForInterfaceOrientation:(NSInteger)orientation inputMode:(id)mode {
    UIEdgeInsets i = %orig;
    i.bottom = 40.0;
    return i;
}
%end
%hook UIKeyboardDockView
- (CGRect)bounds {
    CGRect b = %orig;
    b.size.height += 15.0;
    return b;
}
%end
%end

// Camera: lift the shutter bar and zoom control above the home bar so a swipe
// on the shutter doesn't go home (offsets from LittleXS's camera fix).
%group CameraFix
%hook CAMBottomBar
- (void)setFrame:(CGRect)frame {
    frame.origin.y -= 40.0;
    %orig(frame);
}
%end
%hook CAMZoomControl
- (void)setFrame:(CGRect)frame {
    frame.origin.y -= 30.0;
    %orig(frame);
}
%end
%end

#pragma mark - iPhone X status bar (time on the left, icons on the right)

%group ModernStatusBar
%hook UIStatusBar_Base
+ (Class)_implementationClass {
    return %c(UIStatusBar_Modern) ?: %orig;
}
+ (void)_setImplementationClass:(Class)cls {
    Class modern = %c(UIStatusBar_Modern);
    %orig(modern ?: cls);
}
+ (Class)_statusBarImplementationClass {
    return %c(UIStatusBar_Modern) ?: %orig;
}
+ (BOOL)forceModern {
    return YES;
}
%end

%hook UIStatusBarWindow
+ (void)setStatusBar:(Class)cls {
    Class modern = %c(UIStatusBar_Modern);
    %orig(modern ?: cls);
}
%end

%hook _UIStatusBar
+ (BOOL)forceSplit {
    return YES;
}
%end

%hook _UIStatusBarVisualProvider_iOS
+ (Class)class {
    return %c(_UIStatusBarVisualProvider_Split58) ?: %orig;
}
%end
%end


#pragma mark - "5G UC" status bar (hide Wi-Fi, full bars, 5G with small UC)

// Works on the modern (iPhone X) status bar data model in iOS 12:
// _UIStatusBarData has a wifiEntry and a cellularEntry. Hiding the Wi-Fi entry
// makes room for the cellular network-type text, as on an iPhone X on LTE.
@interface _UIStatusBarDataEntry : NSObject <NSCopying>
+ (instancetype)entry;
+ (instancetype)disabledEntry;
@property (nonatomic, getter=isEnabled) BOOL enabled;
@end
@interface _UIStatusBarDataIntegerEntry : _UIStatusBarDataEntry
@property (nonatomic) long long rawValue;
@property (nonatomic) long long displayValue;
@property (nonatomic) BOOL displayRawValue;
@end
@interface _UIStatusBarDataNetworkEntry : _UIStatusBarDataIntegerEntry
@property (nonatomic) long long status;
@end
@interface _UIStatusBarDataCellularEntry : _UIStatusBarDataNetworkEntry
@property (nonatomic) long long type;
@property (nonatomic, copy) NSString *string;
@property (nonatomic, copy) NSString *crossfadeString;
@property (nonatomic, copy) NSString *badgeString;
@end

@interface _UIStatusBarStringView : UILabel
@end

static const void *kMF5GKey = &kMF5GKey;
// The network-type label is given the text "5GU" so the status bar reserves room for
// "5G" plus the badge; it is then drawn by hand: "5G" and a tiny U stacked over a tiny C,
// like Apple's real 5G UC icon.
static NSString *const kMF5GMarker = @"5GU";
static NSString *const kMFCarrier = @"T-Mobile";

// Control Center's status bar lives inside CCUIHeaderPocketView (ControlCenterUI).
static BOOL MFInControlCenter(UIView *v) {
    for (UIView *p = v; p; p = p.superview) {
        NSString *n = NSStringFromClass([p class]);
        if ([n hasPrefix:@"CCUI"] || [n rangeOfString:@"ControlCenter"].location != NSNotFound) return YES;
    }
    return v.window && [NSStringFromClass([v.window class]) rangeOfString:@"ControlCenter"].location != NSNotFound;
}

static UIFont *MFSmallUCFont(UIFont *base, CGFloat *letterCap, CGFloat *gap) {
    CGFloat cap = base.capHeight > 0 ? base.capHeight : base.pointSize * 0.7;
    CGFloat g = MAX(0.75, round(cap * 0.10 * 4) / 4);
    CGFloat lc = (cap - g) / 2.0;
    UIFont *probe = [UIFont systemFontOfSize:100 weight:UIFontWeightHeavy];
    UIFont *small = [UIFont systemFontOfSize:lc / (probe.capHeight / 100.0) weight:UIFontWeightHeavy];
    if (letterCap) *letterCap = lc;
    if (gap) *gap = g;
    return small;
}

static CGSize MF5GSize(UILabel *label) {
    UIFont *font = label.font ?: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    UIFont *small = MFSmallUCFont(font, NULL, NULL);
    CGSize g = [@"5G" sizeWithAttributes:@{ NSFontAttributeName: font }];
    CGFloat uc = MAX([@"U" sizeWithAttributes:@{ NSFontAttributeName: small }].width, [@"C" sizeWithAttributes:@{ NSFontAttributeName: small }].width);
    return CGSizeMake(ceil(g.width + 1.0 + uc), ceil(g.height));
}

static void MFDraw5GUC(UILabel *label, CGRect rect) {
    UIFont *font = label.font ?: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    UIColor *color = label.textColor ?: [UIColor whiteColor];
    CGFloat lc = 0, gap = 0;
    UIFont *small = MFSmallUCFont(font, &lc, &gap);
    NSDictionary *big = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color };
    NSDictionary *tiny = @{ NSFontAttributeName: small, NSForegroundColorAttributeName: color };
    CGSize total = MF5GSize(label);
    CGSize g = [@"5G" sizeWithAttributes:big];
    CGFloat x = rect.origin.x + MAX(0, (rect.size.width - total.width) / 2.0);
    CGFloat y = rect.origin.y + (rect.size.height - g.height) / 2.0;
    [@"5G" drawAtPoint:CGPointMake(x, y) withAttributes:big];
    CGFloat baseline = y + font.ascender;
    CGFloat capTop = baseline - (font.capHeight > 0 ? font.capHeight : font.pointSize * 0.7);
    CGFloat ucX = x + g.width + 1.0;
    CGFloat ucW = total.width - g.width - 1.0;
    CGSize uS = [@"U" sizeWithAttributes:tiny], cS = [@"C" sizeWithAttributes:tiny];
    [@"U" drawAtPoint:CGPointMake(ucX + (ucW - uS.width) / 2.0, capTop + lc - small.ascender) withAttributes:tiny];
    [@"C" drawAtPoint:CGPointMake(ucX + (ucW - cS.width) / 2.0, baseline - small.ascender) withAttributes:tiny];
}

%group Fake5G
%hook _UIStatusBarData
// Only entries that are actually in this update are changed. (0.3.3-0.3.6 added a
// Wi-Fi and cellular entry to every update, even empty ones, which kept the status
// bar busy.) The changed entry is made once per real entry and reused.
- (id)wifiEntry {
    id real = %orig;
    if (!real) return nil;
    id fake = objc_getAssociatedObject(real, kMF5GKey);
    if (!fake) {
        fake = [[real class] disabledEntry]; // no Wi-Fi icon
        if (fake) objc_setAssociatedObject(real, kMF5GKey, fake, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return fake ?: real;
}
- (id)cellularEntry {
    _UIStatusBarDataCellularEntry *real = %orig;
    if (!real) return nil;
    _UIStatusBarDataCellularEntry *e = objc_getAssociatedObject(real, kMF5GKey);
    if (e) return e;
    e = [real copy];
    if (!e) return real;
    e.enabled = YES;
    e.status = 5;            // 5 = connected
    e.displayRawValue = NO;
    e.displayValue = 4;      // full bars (the X-style bar has 4)
    if (e.type == 0) e.type = 5; // any data type, so the type label shows; drawn as 5G UC below
    // Carrier name "T-Mobile" (instead of "No SIM"); it's only drawn in Control Center.
    if ([e respondsToSelector:@selector(setString:)]) [e setString:kMFCarrier];
    if ([e respondsToSelector:@selector(setCrossfadeString:)]) [e setCrossfadeString:nil];
    if ([e respondsToSelector:@selector(setBadgeString:)]) [e setBadgeString:nil];
    objc_setAssociatedObject(real, kMF5GKey, e, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return e;
}
%end

%hook _UIStatusBarCellularItem
- (id)_stringForCellularType:(long long)type {
    return kMF5GMarker;
}
%end

%hook _UIStatusBarStringView
- (void)setText:(NSString *)text {
    BOOL is5G = [text isEqualToString:kMF5GMarker];
    objc_setAssociatedObject(self, kMF5GKey, is5G ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig;
    if (is5G) { [self invalidateIntrinsicContentSize]; [self setNeedsDisplay]; }
}
- (CGSize)intrinsicContentSize {
    if (objc_getAssociatedObject(self, kMF5GKey)) return MF5GSize((UILabel *)self);
    return %orig;
}
- (CGSize)sizeThatFits:(CGSize)size {
    if (objc_getAssociatedObject(self, kMF5GKey)) return MF5GSize((UILabel *)self);
    return %orig;
}
- (void)drawTextInRect:(CGRect)rect {
    if (objc_getAssociatedObject(self, kMF5GKey)) { MFDraw5GUC((UILabel *)self, self.bounds); return; }
    // "T-Mobile" shows only in Control Center; every other status bar stays as it was.
    if ([((UILabel *)self).text isEqualToString:kMFCarrier] && !MFInControlCenter((UIView *)self)) return;
    %orig;
}
- (void)didMoveToWindow {
    %orig;
    if ([((UILabel *)self).text isEqualToString:kMFCarrier]) [(UIView *)self setNeedsDisplay];
}
- (void)applyStyleAttributes:(id)attrs {
    %orig; // new font / colour (light or dark bar): redraw the badge
    if (objc_getAssociatedObject(self, kMF5GKey)) { [self invalidateIntrinsicContentSize]; [self setNeedsDisplay]; }
}
%end
%end

#pragma mark - Bigger keys + key haptics

// How iOS draws a key (checked in Apple's UIKitCore code):
//  - UIKBGeometry: paddedFrame = frame minus the key's padding. So "frame" is the
//    whole slot (key + gap around it) and "paddedFrame" is the visible key.
//  - UIKBRenderFactory -traitsForKey:onKeyplane: copies both into a UIKBRenderGeometry
//    (displayFrame and symbolFrame start as copies of paddedFrame), and UIKBRenderer
//    draws the key background from paddedFrame.
// Bigger Keys grows the visible key toward its slot, leaving thin gaps. Taps are
// matched against the slot, so where taps land doesn't change.
@interface UIKBRenderGeometry : NSObject
@property (nonatomic) CGRect frame;
@property (nonatomic) CGRect paddedFrame;
@property (nonatomic) CGRect displayFrame;
@property (nonatomic) CGRect symbolFrame;
@end
@interface UIKBRenderTraits : NSObject
@property (nonatomic, retain) UIKBRenderGeometry *geometry;
@end

static BOOL MFNear(CGRect a, CGRect b);
static const CGFloat kMFKeyGapX = 4.0;  // space left between keys side by side
static const CGFloat kMFKeyGapY = 8.0;  // space left between rows
static const CGFloat kMFMaxGrowX = 2.0; // per side
static const CGFloat kMFMaxGrowY = 5.0;

static BOOL MFNear(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 0.01 && fabs(a.origin.y - b.origin.y) < 0.01
        && fabs(a.size.width - b.size.width) < 0.01 && fabs(a.size.height - b.size.height) < 0.01;
}

// What the keyboard hooks did in this app, for the "mfdiag" report.
static long mfDiagTraits, mfDiagShape, mfDiagGrown, mfDiagSame, mfDiagNotInside, mfDiagTooBig, mfDiagEmpty, mfDiagCacheKeys;
static NSString *mfDiagSample, *mfDiagSampleShape;
static NSMutableSet *mfDiagFactories;

// Grows the visible key rect toward its slot. Returns the new rect (or `key` unchanged).
static CGRect MFGrownRect(CGRect slot, CGRect key) {
    if (CGRectIsEmpty(slot) || CGRectIsEmpty(key)) { mfDiagEmpty++; return key; }
    if (MFNear(slot, key)) { mfDiagSame++; return key; }
    if (!CGRectContainsRect(CGRectInset(slot, -0.5, -0.5), key)) { mfDiagNotInside++; return key; }
    if (key.size.width > 200 || key.size.height > 80) { mfDiagTooBig++; return key; }
    CGRect target = CGRectInset(slot, kMFKeyGapX / 2.0, kMFKeyGapY / 2.0);
    CGRect grown = CGRectIntersection(CGRectUnion(key, target), CGRectInset(key, -kMFMaxGrowX, -kMFMaxGrowY));
    if (CGRectIsNull(grown)) return key;
    mfDiagGrown++;
    return grown;
}

static void MFGrowKey(UIKBRenderGeometry *g) {
    if (![g respondsToSelector:@selector(paddedFrame)] || ![g respondsToSelector:@selector(setPaddedFrame:)]) return;
    CGRect slot = g.frame, key = g.paddedFrame;
    if (!mfDiagSample && key.size.width > 15 && key.size.width < 50)
        mfDiagSample = [NSString stringWithFormat:@"slot %@\nkey %@\ndisplay %@\nsymbol %@", NSStringFromCGRect(slot), NSStringFromCGRect(key),
                        NSStringFromCGRect(g.displayFrame), NSStringFromCGRect(g.symbolFrame)];
    CGRect grown = MFGrownRect(slot, key);
    if (MFNear(grown, key)) return;
    BOOL displaySame = [g respondsToSelector:@selector(displayFrame)] && MFNear(g.displayFrame, key);
    BOOL symbolSame = [g respondsToSelector:@selector(symbolFrame)] && MFNear(g.symbolFrame, key);
    g.paddedFrame = grown;
    if (displaySame) g.displayFrame = grown;
    if (symbolSame) g.symbolFrame = grown;
}

@interface UIKBShape : NSObject
- (CGRect)frame;
@end

%group BiggerKeys
// iOS keeps finished key pictures in a shared image cache (UIKeyboardCache, backed by the
// TextInput image cache) and looks them up by name on every draw (displayImagesForView:
// checks the cache whatever +[UIKeyboardCache enabled] says). Pictures made before
// Bigger Keys was on would be reused forever, so the bigger keys get their own cache
// names: iOS misses, draws the keys again (through the hook below) and stores them.
static NSString *const kMFKeySuffix = @"|MFBigKeys2";
static id MFSuffixKey(id key) {
    if (![key isKindOfClass:[NSString class]] || [key hasSuffix:kMFKeySuffix]) return key;
    return [key stringByAppendingString:kMFKeySuffix];
}
static id MFSuffixKeys(id keys) {
    if (![keys isKindOfClass:[NSDictionary class]]) return keys;
    NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:[keys count]];
    [(NSDictionary *)keys enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) { m[k] = MFSuffixKey(v); }];
    return m;
}

// The source of every key's size: UIKBShape (frame = slot, paddedFrame = visible key).
// Everything later (render geometry, popups) copies from here.
%hook UIKBShape
- (CGRect)paddedFrame {
    CGRect key = %orig;
    mfDiagShape++;
    CGRect slot = [self frame];
    if (!mfDiagSampleShape && key.size.width > 15 && key.size.width < 50)
        mfDiagSampleShape = [NSString stringWithFormat:@"slot %@\nkey %@", NSStringFromCGRect(slot), NSStringFromCGRect(key)];
    return MFGrownRect(slot, key);
}
%end

%hook UIKBKeyplaneView
- (id)cacheKey { mfDiagCacheKeys++; return MFSuffixKey(%orig); }
- (id)cacheKeysForRenderFlags:(id)flags { return MFSuffixKeys(%orig); }
%end

%hook UIKBKeyView
- (id)cacheKey { return MFSuffixKey(%orig); }
- (id)cacheKeysForRenderFlags:(id)flags { return MFSuffixKeys(%orig); }
%end

%hook UIKBRenderFactory
+ (id)cacheKeyForString:(id)string withRenderFlags:(long long)flags renderingContext:(id)ctx {
    return MFSuffixKey(%orig);
}
%end

%hook UIKBRenderFactory
- (id)traitsForKey:(id)key onKeyplane:(id)keyplane {
    id traits = %orig;
    mfDiagTraits++;
    if (!mfDiagFactories) mfDiagFactories = [NSMutableSet set];
    [mfDiagFactories addObject:NSStringFromClass(object_getClass(self))];
    if ([traits respondsToSelector:@selector(geometry)]) MFGrowKey([(UIKBRenderTraits *)traits geometry]);
    return traits;
}
%end
%end

// Sound ID 1352 is "vibrate" like 4095, but it ignores Settings > Sounds > Vibrate
// on Ring / Vibrate on Silent; with 4095 the phone stayed still on Martin's 5s.
// The 5s has the older vibration motor (no Taptic Engine), so UIFeedbackGenerator does
// nothing on it. iOS's own short-pulse call drives the motor for a few milliseconds instead
// (same approach as the open-source tweaks legacyvibes and KeyTransition).
extern void AudioServicesPlaySystemSoundWithVibration(unsigned int inSystemSoundID, id arg, NSDictionary *vibratePattern);
static NSDictionary *mfTapPattern;
static CFAbsoluteTime mfLastBuzz;

static void MFBuzz(void) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - mfLastBuzz < 0.08) return; // one press = one buzz, even if several hooks fire
    mfLastBuzz = now;
    AudioServicesPlaySystemSoundWithVibration(1352, nil, mfTapPattern);
}

// iOS versions name the touch-down method differently, so every known one is hooked
// if it exists (checked at runtime, nothing is hooked blindly).
static void (*orig_clickDown)(id, SEL, id);
static void hk_clickDown(id self, SEL _cmd, id key) { if (key) MFBuzz(); orig_clickDown(self, _cmd, key); }
static void (*orig_touchDown3)(id, SEL, id, CGPoint, id);
static void hk_touchDown3(id self, SEL _cmd, id key, CGPoint pt, id ctx) { if (key) MFBuzz(); orig_touchDown3(self, _cmd, key, pt, ctx); }
static void (*orig_touchDown4)(id, SEL, id, id, CGPoint, id);
static void hk_touchDown4(id self, SEL _cmd, id key, id info, CGPoint pt, id ctx) { if (key) MFBuzz(); orig_touchDown4(self, _cmd, key, info, pt, ctx); }

static void MFHookIfPresent(Class cls, SEL sel, void *replacement, void **orig) {
    if (cls && class_getInstanceMethod(cls, sel)) MSHookMessageEx(cls, sel, (IMP)replacement, (IMP *)orig);
}

static void MFInstallKeyHaptics(void) {
    Class star = objc_getClass("UIKeyboardLayoutStar");
    if (!star) return;
    mfTapPattern = @{ @"VibePattern": @[@YES, @50], @"Intensity": @1.0 }; // the 5s motor needs ~50 ms to be felt
    MFHookIfPresent(star, @selector(playKeyClickSoundOnDownForKey:), (void *)hk_clickDown, (void **)&orig_clickDown);
    MFHookIfPresent(star, @selector(touchDownWithKey:atPoint:executionContext:), (void *)hk_touchDown3, (void **)&orig_touchDown3);
    MFHookIfPresent(star, @selector(touchDownWithKey:withTouchInfo:atPoint:executionContext:), (void *)hk_touchDown4, (void **)&orig_touchDown4);
}

#pragma mark - "mfdiag" keyboard report
// Type mfdiag in any text field: an alert shows what the keyboard hooks did in this app.
@interface UIKeyboardImpl : UIView
- (void)insertText:(NSString *)text;
@end
static NSMutableString *mfTyped;

static void MFShowKeyboardReport(void) {
    NSString *msg = [NSString stringWithFormat:
        @"App: %@\niOS %@\nBigger Keys: %@  Haptics: %@\n\nRender factories: %@\ntraitsForKey: %ld\nshape paddedFrame: %ld\ncacheKey: %ld\n\ngrown: %ld\nsame size: %ld\nnot inside slot: %ld\ntoo big: %ld\nempty: %ld\n\nShape sample:\n%@\n\nRender sample:\n%@",
        [[NSProcessInfo processInfo] processName], [UIDevice currentDevice].systemVersion,
        mfBigKeys ? @"on" : @"off", mfKeyHaptics ? @"on" : @"off",
        [[mfDiagFactories allObjects] componentsJoinedByString:@", "] ?: @"none",
        mfDiagTraits, mfDiagShape, mfDiagCacheKeys, mfDiagGrown, mfDiagSame, mfDiagNotInside, mfDiagTooBig, mfDiagEmpty,
        mfDiagSampleShape ?: @"none", mfDiagSample ?: @"none"];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"ModernFive keyboard report" message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Copy" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIPasteboard generalPasteboard].string = msg; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    UIViewController *top = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:a animated:YES completion:nil];
}

%group KeyboardReport
%hook UIKeyboardImpl
- (void)insertText:(NSString *)text {
    %orig;
    if (![text isKindOfClass:[NSString class]]) return;
    if (!mfTyped) mfTyped = [NSMutableString string];
    [mfTyped appendString:text];
    if (mfTyped.length > 12) [mfTyped deleteCharactersInRange:NSMakeRange(0, mfTyped.length - 12)];
    if ([[mfTyped lowercaseString] hasSuffix:@"mfdiag"]) {
        [mfTyped setString:@""];
        dispatch_async(dispatch_get_main_queue(), ^{ MFShowKeyboardReport(); });
    }
}
%end
%end

%ctor {
    @autoreleasepool {
        if (!MFPrefBool(@"enabled", YES)) return;
        // Emergency switch / crash guard in SpringBoard can turn this off.
        if (MFPrefBool(@"safeModeTripped", NO)) return;

        mfNative       = MFPrefBool(@"nativeGestures", YES);
        mfHomeBar      = MFPrefBool(@"homeBar", YES);
        mfBottomInset  = MFPrefBool(@"bottomInset", YES);
        mfKeyboardDock = MFPrefBool(@"keyboardDock", YES);
        mfRoundedDock  = MFPrefBool(@"roundedDock", YES);
        mfStatusBar    = MFPrefBool(@"modernStatusBar", YES);
        mfFake5G       = MFPrefBool(@"fake5GUC", YES);
        mfBigKeys      = MFPrefBool(@"biggerKeys", YES);
        mfKeyHaptics   = MFPrefBool(@"keyHaptics", YES);

        if (mfNative && %c(BSPlatform)) {
            %init(NativeGestures);
            if (!mfHomeBar && %c(MTLumaDodgePillView)) %init(HideNativeHomeBar);
            if (mfRoundedDock) %init(RoundedDock);
            if (mfBottomInset && mfHomeBar && %c(UIApplicationSceneSettings)) %init(BottomInset);
            if (mfKeyboardDock && %c(UIKeyboardImpl) && %c(UIKeyboardDockView)) %init(KeyboardDock);
            if (mfHomeBar && [[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.camera"]
                && %c(CAMBottomBar) && %c(CAMZoomControl)) %init(CameraFix);
        }

        if (mfStatusBar && %c(UIStatusBar_Base) && %c(UIStatusBar_Modern)
            && %c(_UIStatusBarVisualProvider_iOS) && %c(_UIStatusBarVisualProvider_Split58)) {
            %init(ModernStatusBar);
            if (mfFake5G && %c(_UIStatusBarData) && %c(_UIStatusBarDataCellularEntry)
                && %c(_UIStatusBarCellularItem) && %c(_UIStatusBarStringView)) %init(Fake5G);
        }

        if (mfBigKeys && %c(UIKBRenderFactory) && [%c(UIKBRenderFactory) instancesRespondToSelector:@selector(traitsForKey:onKeyplane:)])
            %init(BiggerKeys);
        if (mfKeyHaptics) MFInstallKeyHaptics();
        if (%c(UIKeyboardImpl) && [%c(UIKeyboardImpl) instancesRespondToSelector:@selector(insertText:)]) %init(KeyboardReport);
    }
}
