#import <Foundation/Foundation.h>
#import "FGModels.h"

typedef void (^FGStartBlock)(FGEndpoint *endpoint);
typedef void (^FGDeltaBlock)(NSString *textSoFar);
typedef void (^FGDoneBlock)(NSString *text, FGEndpoint *used, NSError *error);

// Sends a chat to the free models in order. If one is busy, out of quota,
// slow to answer or broken, it moves on to the next (and skips that one for a while).
@interface FGChatClient : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSDate *configDate;    // when the model list was last downloaded
- (void)refreshModelList:(void (^)(BOOL ok))done;      // from the ModernFive repo
- (NSArray<FGEndpoint *> *)chainForVision:(BOOL)vision;
- (NSArray<FGEndpoint *> *)allEndpoints;
- (void)sendMessages:(NSArray<NSDictionary *> *)messages
              vision:(BOOL)vision
             onStart:(FGStartBlock)onStart
             onDelta:(FGDeltaBlock)onDelta
          completion:(FGDoneBlock)completion;
- (void)cancel;
@property (nonatomic, readonly, getter=isBusy) BOOL busy;
@end

// Removes <think>…</think> reasoning blocks (also an unfinished one at the end).
NSString *FGCleanAnswer(NSString *raw);
