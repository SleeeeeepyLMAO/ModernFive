#import <Foundation/Foundation.h>
@class MSServer;

// Starts / wakes your own Minefort servers through Minefort's official login (OAuth, opens
// minefort.com in a secure Safari sheet) and Minefort's MCP API at https://minefort.com/mcp.
// Your password never touches this app; only the login tokens Minefort hands back are kept.
extern NSString *const MSMinefortChangedNotification;

@interface MSMinefort : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL signedIn;
// Opens the Minefort sign-in sheet. nil error = signed in.
- (void)signIn:(void (^)(NSString *error))done;
- (void)signOut;
// Backup when the sign-in sheet is stuck on Minefort's browser check: sign in on a computer at this
// page, then scan its QR code with the iPhone camera, which opens MC Status with the login code.
+ (NSString *)computerSignInLink;
// Handles com.sleeeeeepylmao.mcstatus:/pc?c=…&v=… links. Returns NO if the URL isn't one.
- (BOOL)handleURL:(NSURL *)url completion:(void (^)(NSString *error))done;
+ (BOOL)isMinefortAddress:(NSString *)address;
// progress: short status lines ("Waking up…"); done: nil error = started.
- (void)startServer:(MSServer *)server progress:(void (^)(NSString *step))progress completion:(void (^)(NSString *error))done;
@property (nonatomic, readonly, getter=isBusy) BOOL busy;
@end
