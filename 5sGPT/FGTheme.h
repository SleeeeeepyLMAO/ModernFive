#import <UIKit/UIKit.h>

// Colours and small drawn icons for 5sGPT (light and dark).
@interface FGTheme : NSObject
+ (BOOL)dark;
+ (void)setDark:(BOOL)dark;
+ (UIColor *)background;
+ (UIColor *)text;
+ (UIColor *)secondaryText;
+ (UIColor *)userBubble;
+ (UIColor *)composerBackground;
+ (UIColor *)border;
+ (UIColor *)codeBackground;
+ (UIColor *)sidebarBackground;
+ (UIColor *)accent;          // send button fill
+ (UIColor *)accentContent;   // arrow on the send button
+ (UIColor *)errorText;
+ (UIImage *)iconMenu;
+ (UIImage *)iconPlus;
+ (UIImage *)iconArrowUp;
+ (UIImage *)iconStop;
+ (UIImage *)iconNewChat;
+ (UIImage *)iconClose;
+ (UIImage *)logoOfSize:(CGFloat)size;
@end

extern NSString *const FGThemeChangedNotification;
