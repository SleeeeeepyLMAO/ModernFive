#import <Foundation/Foundation.h>
@class MSServer;

// Starts / wakes your own Minefort servers through Minefort's official login (OAuth, opens
// minefort.com in a secure Safari sheet) and Minefort's MCP API at https://minefort.com/mcp.
// Your password never touches this app; only the login tokens Minefort hands back are kept.
@interface MSMinefort : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL signedIn;
// Opens the Minefort sign-in sheet. nil error = signed in.
- (void)signIn:(void (^)(NSString *error))done;
- (void)signOut;
+ (BOOL)isMinefortAddress:(NSString *)address;
// progress: short status lines ("Waking up…"); done: nil error = started.
- (void)startServer:(MSServer *)server progress:(void (^)(NSString *step))progress completion:(void (^)(NSString *error))done;
@property (nonatomic, readonly, getter=isBusy) BOOL busy;
@end
