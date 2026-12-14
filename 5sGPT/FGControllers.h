#import <UIKit/UIKit.h>
#import "FGModels.h"

@class FGDrawerController;

@interface FGChatViewController : UIViewController
@property (nonatomic, weak) FGDrawerController *drawer;
- (void)openConversation:(FGConversation *)c;
- (void)startNewChat;
@property (nonatomic, readonly) FGConversation *conversation;
@end

@interface FGHistoryViewController : UIViewController
@property (nonatomic, weak) FGDrawerController *drawer;
- (void)reload;
@end

@interface FGSettingsViewController : UITableViewController
@end

// ChatGPT-style side menu: the chat slides right to show your chats.
@interface FGDrawerController : UIViewController
@property (nonatomic, strong, readonly) FGChatViewController *chat;
@property (nonatomic, strong, readonly) UINavigationController *chatNav;
- (void)openMenu;
- (void)closeMenu;
- (void)showSettings;
- (void)applyTheme;
@end
