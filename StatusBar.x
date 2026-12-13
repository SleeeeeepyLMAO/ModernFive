// ModernFive — iPhone X style status bar (time on the left, icons on the right).
// Loaded into every app. Uses iOS 12's own "modern" status bar that Apple built
// for the iPhone X, so it's native UIKit drawing, not a fake overlay.
// Changes need an app relaunch (or a respring for the home screen).

#import <UIKit/UIKit.h>
#import "Prefs.h"

%group ModernStatusBar

%hook UIStatusBar_Base
+ (Class)_implementationClass {
    return %c(UIStatusBar_Modern) ?: %orig;
}
+ (void)_setImplementationClass:(Class)cls {
    Class modern = %c(UIStatusBar_Modern);
    %orig(modern ?: cls);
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
        if (!MFPrefBool(@"enabled", YES) || !MFPrefBool(@"modernStatusBar", YES)) return;
        if (!%c(UIStatusBar_Modern) || !%c(_UIStatusBarVisualProvider_Split58)) {
            NSLog(@"[ModernFive] modern status bar classes missing, skipping");
            return;
        }
        %init(ModernStatusBar);
    }
}
