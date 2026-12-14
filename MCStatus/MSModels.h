#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, MSState) {
    MSStateUnknown = 0,  // not checked yet
    MSStateOnline,       // running, players can join
    MSStateAsleep,       // Minefort answered "offline – start it at minefort.com"
    MSStateOffline,      // nothing answered
    MSStateError         // the status services couldn't be reached
};

@interface MSPlayer : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *uuid;
@end

@interface MSServer : NSObject
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *address;     // host or host:port
@property (nonatomic) BOOL notify;                 // alert when players join
// last result (not all saved)
@property (nonatomic) MSState state;
@property (nonatomic) NSInteger online;
@property (nonatomic) NSInteger max;
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *motd;        // raw, with § codes
@property (nonatomic, strong) UIImage *icon;
@property (nonatomic, copy) NSArray<MSPlayer *> *players;
@property (nonatomic, strong) NSDate *checked;
@property (nonatomic, copy) NSString *lastPlayerNames; // for join notifications
@property (nonatomic) BOOL checking;
@end

@interface MSStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSMutableArray<MSServer *> *servers;
- (void)save;
- (MSServer *)addServerNamed:(NSString *)name address:(NSString *)address;
- (void)removeServer:(MSServer *)s;
// Player-count history: array of @[timestamp, count] for the last 24 h.
- (NSArray<NSArray<NSNumber *> *> *)historyFor:(MSServer *)s;
- (void)recordCount:(NSInteger)count for:(MSServer *)s;
@end

// Asks free public status APIs (mcstatus.io, then mcsrvstat.us as backup).
@interface MSChecker : NSObject
+ (void)check:(MSServer *)server completion:(void (^)(MSServer *server))done;
@end

NSAttributedString *MSRenderMOTD(NSString *raw, CGFloat fontSize, UIColor *defaultColor);
NSString *MSStateText(MSState s);
UIColor *MSStateColor(MSState s);
