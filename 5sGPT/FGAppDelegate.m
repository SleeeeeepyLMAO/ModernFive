#import <UIKit/UIKit.h>
#import "FGControllers.h"
#import "FGChatClient.h"

@interface FGAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation FGAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [FGDrawerController new];
    [self.window makeKeyAndVisible];
    [[FGChatClient shared] refreshModelList:nil]; // newest free-model list from the repo
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([FGAppDelegate class]));
    }
}
