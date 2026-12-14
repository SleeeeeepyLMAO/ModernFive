#import <Foundation/Foundation.h>
@class MSServer;

// Starts / wakes your own Minefort servers through api.minefort.com (the API the
// Minefort website uses). Sign in once; only the session token is kept on the phone.
@interface MSMinefort : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) BOOL signedIn;
- (void)signInWithEmail:(NSString *)email password:(NSString *)password completion:(void (^)(NSString *error))done;
- (void)useSessionToken:(NSString *)token;
- (void)signOut;
+ (BOOL)isMinefortAddress:(NSString *)address;
// progress: short status lines ("Waking up…"); done: nil error = online.
- (void)startServer:(MSServer *)server progress:(void (^)(NSString *step))progress completion:(void (^)(NSString *error))done;
@property (nonatomic, readonly, getter=isBusy) BOOL busy;
@end
