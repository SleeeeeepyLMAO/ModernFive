#import <Foundation/Foundation.h>
#import "FGModels.h"

// Your own Claude (Anthropic) and OpenAI API keys, added by scanning a QR code made on a
// computer (sleeeeeepylmao.github.io/ModernFive/5sgpt/connect). Keys stay on this phone.
// Note: Claude Pro/Max and ChatGPT Plus logins can't be used by other apps (Anthropic's
// terms allow subscription logins only in Claude.ai and Claude Code), so these are API keys.
extern NSString *const FGAccountsChangedNotification;

@interface FGAccounts : NSObject
+ (instancetype)shared;
+ (NSString *)connectLink;                         // the computer page
- (BOOL)connected:(NSString *)provider;            // "anthropic" or "openai"
- (NSString *)nameFor:(NSString *)provider;        // "Claude" / "OpenAI"
- (NSArray<FGEndpoint *> *)endpoints;              // every model of every connected account
- (NSUInteger)modelCountFor:(NSString *)provider;
- (void)signOut:(NSString *)provider;
- (void)refreshModels:(NSString *)provider done:(void (^)(NSUInteger count, NSString *error))done;
// com.sleeeeeepylmao.5sgpt:/connect?p=anthropic&k=… → saves the key and loads its models.
- (BOOL)handleURL:(NSURL *)url done:(void (^)(NSString *title, NSString *message))done;
@end

// Turns OpenAI-style chat messages into an Anthropic Messages API request body.
NSDictionary *FGAnthropicBody(NSArray *messages, NSString *model);
