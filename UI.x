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

static BOOL mfNative;
static BOOL mfHomeBar;
static BOOL mfBottomInset;
static BOOL mfKeyboardDock;
static BOOL mfRoundedDock;
static BOOL mfStatusBar;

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
        }
    }
}
