#import "FGAccounts.h"

NSString *const FGAccountsChangedNotification = @"FGAccountsChanged";

static NSString *const kConnectPage = @"https://sleeeeeepylmao.github.io/ModernFive/5sgpt/connect/";
static NSString *const kAnthropicMessages = @"https://api.anthropic.com/v1/messages";
static NSString *const kAnthropicModels   = @"https://api.anthropic.com/v1/models?limit=100";
static NSString *const kOpenAIChat   = @"https://api.openai.com/v1/chat/completions";
static NSString *const kOpenAIModels = @"https://api.openai.com/v1/models";

// Shown until the real list has been loaded with your key (Dec 2026 names).
static NSArray *FGDefaultModels(NSString *provider) {
    if ([provider isEqualToString:@"anthropic"])
        return @[@{@"id": @"claude-opus-5-5", @"name": @"Claude Opus 5.5"},
                 @{@"id": @"claude-sonnet-5-5", @"name": @"Claude Sonnet 5.5"},
                 @{@"id": @"claude-haiku-5-5", @"name": @"Claude Haiku 5.5"}];
    return @[@{@"id": @"gpt-6.2-astra"}, @{@"id": @"gpt-6.2-sol"}, @{@"id": @"gpt-6.1-terra"}, @{@"id": @"gpt-6-luna"}];
}

@implementation FGAccounts

+ (instancetype)shared {
    static FGAccounts *a; static dispatch_once_t once;
    dispatch_once(&once, ^{ a = [FGAccounts new]; });
    return a;
}
+ (NSString *)connectLink { return kConnectPage; }

- (NSUserDefaults *)d { return [NSUserDefaults standardUserDefaults]; }
- (NSString *)keyFor:(NSString *)p { return [[self d] stringForKey:[@"key_" stringByAppendingString:p]]; }
- (BOOL)connected:(NSString *)p { return [self keyFor:p].length > 0; }
- (NSString *)nameFor:(NSString *)p { return [p isEqualToString:@"anthropic"] ? @"Claude" : @"OpenAI"; }

- (NSArray *)modelsFor:(NSString *)p {
    NSArray *m = [[self d] arrayForKey:[@"models_" stringByAppendingString:p]];
    return m.count ? m : FGDefaultModels(p);
}
- (NSUInteger)modelCountFor:(NSString *)p { return [self connected:p] ? [self modelsFor:p].count : 0; }

- (NSArray<FGEndpoint *> *)endpoints {
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *p in @[@"anthropic", @"openai"]) {
        NSString *key = [self keyFor:p];
        if (!key.length) continue;
        for (NSDictionary *m in [self modelsFor:p]) {
            if (![m isKindOfClass:[NSDictionary class]] || ![m[@"id"] isKindOfClass:[NSString class]]) continue;
            FGEndpoint *e = [FGEndpoint new];
            e.provider = [self nameFor:p];
            e.kind = p;
            e.model = m[@"id"];
            e.displayName = [m[@"name"] isKindOfClass:[NSString class]] ? m[@"name"] : nil;
            e.url = [p isEqualToString:@"anthropic"] ? kAnthropicMessages : kOpenAIChat;
            e.apiKey = key;
            e.vision = YES; // current Claude and GPT models all read photos
            [out addObject:e];
        }
    }
    return out;
}

- (void)signOut:(NSString *)p {
    [[self d] removeObjectForKey:[@"key_" stringByAppendingString:p]];
    [[self d] removeObjectForKey:[@"models_" stringByAppendingString:p]];
    NSString *pref = [[self d] stringForKey:@"preferredModel"];
    if ([pref hasPrefix:[[self nameFor:p] stringByAppendingString:@"/"]]) [[self d] removeObjectForKey:@"preferredModel"];
    [[NSNotificationCenter defaultCenter] postNotificationName:FGAccountsChangedNotification object:nil];
}

static BOOL FGUsefulOpenAIModel(NSString *idv) {
    NSString *s = [idv lowercaseString];
    if (!([s hasPrefix:@"gpt-"] || [s hasPrefix:@"chatgpt"] || ([s hasPrefix:@"o"] && s.length > 1 && isdigit([s characterAtIndex:1])))) return NO;
    for (NSString *bad in @[@"audio", @"realtime", @"tts", @"transcribe", @"image", @"search", @"embedding", @"moderation", @"instruct", @"codex", @"cyber", @"health"])
        if ([s containsString:bad]) return NO;
    // Skip dated snapshots like gpt-6.1-sol-2026-09-01 (the plain name is the same model).
    NSRegularExpression *date = [NSRegularExpression regularExpressionWithPattern:@"-\\d{4}-\\d{2}-\\d{2}$" options:0 error:nil];
    return [date numberOfMatchesInString:s options:0 range:NSMakeRange(0, s.length)] == 0;
}

- (void)refreshModels:(NSString *)p done:(void (^)(NSUInteger, NSString *))done {
    NSString *key = [self keyFor:p];
    if (!key.length) { if (done) done(0, @"Not connected"); return; }
    BOOL anthropic = [p isEqualToString:@"anthropic"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:anthropic ? kAnthropicModels : kOpenAIModels]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    if (anthropic) {
        [req setValue:key forHTTPHeaderField:@"x-api-key"];
        [req setValue:@"2023-06-01" forHTTPHeaderField:@"anthropic-version"];
    } else {
        [req setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *r, NSError *err) {
        NSInteger status = [r isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSDictionary *j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSString *error = nil;
        NSMutableArray *models = [NSMutableArray array];
        if (err) error = err.localizedDescription;
        else if (status == 401 || status == 403) error = @"The key was rejected. Make a new one and scan again.";
        else if (![j isKindOfClass:[NSDictionary class]] || ![j[@"data"] isKindOfClass:[NSArray class]]) error = [NSString stringWithFormat:@"Unexpected answer (HTTP %ld).", (long)status];
        else {
            NSArray *list = j[@"data"];
            if (!anthropic) list = [list sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [@([b[@"created"] doubleValue]) compare:@([a[@"created"] doubleValue])]; }];
            for (NSDictionary *m in list) {
                if (![m isKindOfClass:[NSDictionary class]] || ![m[@"id"] isKindOfClass:[NSString class]]) continue;
                if (anthropic && ![m[@"id"] hasPrefix:@"claude"]) continue;
                if (!anthropic && !FGUsefulOpenAIModel(m[@"id"])) continue;
                NSMutableDictionary *e = [@{ @"id": m[@"id"] } mutableCopy];
                if ([m[@"display_name"] isKindOfClass:[NSString class]]) e[@"name"] = m[@"display_name"];
                [models addObject:e];
                if (models.count >= 30) break;
            }
            if (models.count) [[self d] setObject:models forKey:[@"models_" stringByAppendingString:p]];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:FGAccountsChangedNotification object:nil];
            if (done) done(error ? 0 : [self modelsFor:p].count, error);
        });
    }] resume];
}

- (BOOL)handleURL:(NSURL *)url done:(void (^)(NSString *, NSString *))done {
    if (![[url.scheme lowercaseString] isEqualToString:@"com.sleeeeeepylmao.5sgpt"]) return NO;
    NSString *p = nil, *k = nil;
    for (NSURLQueryItem *q in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems) {
        if ([q.name isEqualToString:@"p"]) p = q.value;
        if ([q.name isEqualToString:@"k"]) k = [q.value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (!([p isEqualToString:@"anthropic"] || [p isEqualToString:@"openai"]) || k.length < 20) return NO;
    [[self d] setObject:k forKey:[@"key_" stringByAppendingString:p]];
    [[self d] removeObjectForKey:[@"models_" stringByAppendingString:p]];
    NSString *name = [self nameFor:p];
    [self refreshModels:p done:^(NSUInteger count, NSString *error) {
        if (error) { done([name stringByAppendingString:@" key saved"], [@"But loading the model list failed: " stringByAppendingString:error]); return; }
        // Nothing picked yet: use the everyday model (Sonnet / the first GPT) so it just works.
        NSString *picked = nil;
        if (![[self d] stringForKey:@"preferredModel"].length) {
            for (FGEndpoint *e in [self endpoints]) {
                if (![e.kind isEqualToString:p]) continue;
                if ([p isEqualToString:@"anthropic"] ? [e.model containsString:@"sonnet"] : YES) { picked = e.displayName ?: e.model; [[self d] setObject:e.identifier forKey:@"preferredModel"]; break; }
            }
        }
        done([name stringByAppendingString:@" connected"],
             [NSString stringWithFormat:@"%lu models are now in Settings → Model.%@ Each message is billed to your %@ account.",
              (unsigned long)count, picked ? [NSString stringWithFormat:@" Now using %@.", picked] : @"", name]);
    }];
    return YES;
}
@end

#pragma mark - Anthropic request body

static NSDictionary *FGAnthropicBlock(id part) {
    if ([part isKindOfClass:[NSString class]]) return [part length] ? @{ @"type": @"text", @"text": part } : nil;
    if (![part isKindOfClass:[NSDictionary class]]) return nil;
    if ([part[@"type"] isEqualToString:@"text"]) { NSString *t = part[@"text"]; return t.length ? @{ @"type": @"text", @"text": t } : nil; }
    if ([part[@"type"] isEqualToString:@"image_url"]) {
        NSString *u = [part[@"image_url"] isKindOfClass:[NSDictionary class]] ? part[@"image_url"][@"url"] : nil;
        NSRange comma = [u rangeOfString:@","];
        if (![u hasPrefix:@"data:"] || comma.location == NSNotFound) return nil;
        NSString *meta = [u substringWithRange:NSMakeRange(5, comma.location - 5)]; // image/jpeg;base64
        NSString *mime = [meta componentsSeparatedByString:@";"][0];
        return @{ @"type": @"image", @"source": @{ @"type": @"base64", @"media_type": mime.length ? mime : @"image/jpeg",
                                                  @"data": [u substringFromIndex:comma.location + 1] } };
    }
    return nil;
}

NSDictionary *FGAnthropicBody(NSArray *messages, NSString *model) {
    NSMutableArray *system = [NSMutableArray array], *out = [NSMutableArray array];
    for (NSDictionary *m in messages) {
        if (![m isKindOfClass:[NSDictionary class]]) continue;
        NSString *role = m[@"role"];
        id content = m[@"content"];
        if ([role isEqualToString:@"system"]) { if ([content isKindOfClass:[NSString class]]) [system addObject:content]; continue; }
        if (![role isEqualToString:@"user"] && ![role isEqualToString:@"assistant"]) continue;
        NSMutableArray *blocks = [NSMutableArray array];
        for (id part in ([content isKindOfClass:[NSArray class]] ? content : @[content ?: @""])) {
            NSDictionary *b = FGAnthropicBlock(part);
            if (b) [blocks addObject:b];
        }
        if (!blocks.count) continue;
        if (!out.count && [role isEqualToString:@"assistant"]) continue; // must start with the user
        NSMutableDictionary *last = out.lastObject;
        if (last && [last[@"role"] isEqualToString:role]) [last[@"content"] addObjectsFromArray:blocks]; // merge same-role turns
        else [out addObject:[@{ @"role": role, @"content": blocks } mutableCopy]];
    }
    NSMutableDictionary *body = [@{ @"model": model, @"max_tokens": @4096, @"stream": @YES, @"messages": out } mutableCopy];
    if (system.count) body[@"system"] = [system componentsJoinedByString:@"\n\n"];
    return body;
}
