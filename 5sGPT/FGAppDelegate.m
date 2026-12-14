#import <UIKit/UIKit.h>
#import "FGControllers.h"
#import "FGChatClient.h"
#import "FGAccounts.h"

@interface FGAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation FGAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [FGDrawerController new];
    [self.window makeKeyAndVisible];
    [[FGChatClient shared] refreshModelList:nil]; // newest free-model list from the repo
    for (NSString *p in @[@"anthropic", @"openai"])
        if ([[FGAccounts shared] connected:p]) [[FGAccounts shared] refreshModels:p done:nil]; // pick up new models
    return YES;
}

// QR code from the computer page → com.sleeeeeepylmao.5sgpt:/connect?p=…&k=…
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    __weak FGAppDelegate *weakSelf = self;
    return [[FGAccounts shared] handleURL:url done:^(NSString *title, NSString *message) {
        UIViewController *top = weakSelf.window.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [top presentViewController:a animated:YES completion:nil];
    }];
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([FGAppDelegate class]));
    }
}
