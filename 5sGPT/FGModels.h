#import <UIKit/UIKit.h>

@interface FGMessage : NSObject
@property (nonatomic, copy) NSString *role;          // "user" or "assistant"
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<NSString *> *imageFiles; // file names in the images folder
@property (nonatomic, copy) NSString *via;           // which model answered
@property (nonatomic) BOOL isError;
@property (nonatomic) BOOL pending;                  // still being written (not saved)
+ (instancetype)messageWithRole:(NSString *)role text:(NSString *)text;
+ (instancetype)fromDictionary:(NSDictionary *)d;
- (NSDictionary *)dictionary;
@end

@interface FGConversation : NSObject
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSDate *updated;
@property (nonatomic, strong) NSMutableArray<FGMessage *> *messages;
@end

@interface FGStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSArray<FGConversation *> *conversations; // newest first
- (FGConversation *)newConversation;
- (void)save:(FGConversation *)c;
- (void)remove:(FGConversation *)c;
- (void)removeAll;
- (NSString *)saveImage:(UIImage *)image;          // returns the file name
- (UIImage *)imageForFile:(NSString *)file;
- (NSData *)jpegDataForFile:(NSString *)file;
- (NSString *)supportFolder;
@end

// One model at one provider, OpenAI-compatible chat completions.
@interface FGEndpoint : NSObject
@property (nonatomic, copy) NSString *provider;   // e.g. "OVHcloud"
@property (nonatomic, copy) NSString *url;        // full chat-completions URL
@property (nonatomic, copy) NSString *model;
@property (nonatomic, copy) NSString *apiKey;     // optional
@property (nonatomic) BOOL vision;
@property (nonatomic, copy) NSString *kind;     // nil = OpenAI-compatible free service, "anthropic", "openai"
@property (nonatomic, copy) NSString *displayName; // e.g. "Claude Sonnet 5.5" (optional)
@property (nonatomic, readonly) NSString *identifier; // provider/model
@property (nonatomic, readonly) NSString *label;      // "model · provider"
+ (instancetype)fromDictionary:(NSDictionary *)d vision:(BOOL)vision;
@end
