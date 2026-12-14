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

static BOOL mfNative;
static BOOL mfHomeBar;
static BOOL mfBottomInset;
static BOOL mfKeyboardDock;
static BOOL mfRoundedDock;
static BOOL mfStatusBar;
static BOOL mfFake5G;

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
@end

static const void *kMF5GKey = &kMF5GKey;

// "5G" in the bar's own font, then "UC" in small letters, like Apple's 5G UC badge.
static void MFApply5GUC(UILabel *label) {
    UIFont *base = label.font ?: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    UIColor *color = label.textColor ?: [UIColor whiteColor];
    UIFont *small = [UIFont systemFontOfSize:MAX(6.0, round(base.pointSize * 0.62)) weight:UIFontWeightBold];
    NSMutableAttributedString *t = [[NSMutableAttributedString alloc] initWithString:@"5G"
        attributes:@{ NSFontAttributeName: base, NSForegroundColorAttributeName: color, NSKernAttributeName: @(0.6) }];
    [t appendAttributedString:[[NSAttributedString alloc] initWithString:@"UC"
        attributes:@{ NSFontAttributeName: small, NSForegroundColorAttributeName: color, NSKernAttributeName: @(0.2) }]];
    label.attributedText = t;
    [label invalidateIntrinsicContentSize];
    [label.superview setNeedsLayout];
}

%group Fake5G
%hook _UIStatusBarData
- (id)wifiEntry {
    id real = %orig;
    Class cls = %c(_UIStatusBarDataWifiEntry);
    if (!real && !cls) return real;
    return [(real ? [real class] : cls) disabledEntry]; // no Wi-Fi icon, ever
}
- (id)cellularEntry {
    _UIStatusBarDataCellularEntry *real = %orig;
    _UIStatusBarDataCellularEntry *e = real ? [real copy] : [%c(_UIStatusBarDataCellularEntry) entry];
    if (!e) return real;
    e.enabled = YES;
    e.status = 5;            // 5 = connected
    e.displayRawValue = NO;
    e.displayValue = 4;      // full bars (the X-style bar has 4)
    if (e.type == 0) e.type = 5; // any data type, so the type label shows; its text is replaced below
    return e;
}
%end

%hook _UIStatusBarCellularItem
- (id)_stringForCellularType:(long long)type {
    return @"5G";
}
%end

%hook _UIStatusBarStringView
- (void)setText:(NSString *)text {
    %orig;
    BOOL is5G = [text isEqualToString:@"5G"];
    objc_setAssociatedObject(self, kMF5GKey, is5G ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (is5G) MFApply5GUC((UILabel *)self);
}
- (void)applyStyleAttributes:(id)attrs {
    %orig; // resets font and colour, so build "5G UC" again
    if (objc_getAssociatedObject(self, kMF5GKey)) MFApply5GUC((UILabel *)self);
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
    }
}
