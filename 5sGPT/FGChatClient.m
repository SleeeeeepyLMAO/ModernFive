#import "FGChatClient.h"
#import "FGAccounts.h"

static NSString *const kModelListURL = @"https://sleeeeeepylmao.github.io/ModernFive/5sgpt/models.json";
static NSString *const kOVH   = @"https://oai.endpoints.kepler.ai.cloud.ovh.net/v1/chat/completions";
static NSString *const kLLM7  = @"https://api.llm7.io/v1/chat/completions";
static NSString *const kPolli = @"https://text.pollinations.ai/openai";

NSString *FGCleanAnswer(NSString *raw) {
    if (!raw.length) return @"";
    NSMutableString *s = [raw mutableCopy];
    while (YES) {
        NSRange open = [s rangeOfString:@"<think>"];
        if (open.location == NSNotFound) break;
        NSRange close = [s rangeOfString:@"</think>" options:0 range:NSMakeRange(open.location, s.length - open.location)];
        if (close.location == NSNotFound) { [s deleteCharactersInRange:NSMakeRange(open.location, s.length - open.location)]; break; }
        [s deleteCharactersInRange:NSMakeRange(open.location, NSMaxRange(close) - open.location)];
    }
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

#pragma mark - One attempt against one endpoint (streams if the server supports it)

@interface FGAttempt : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, strong) FGEndpoint *endpoint;
@property (nonatomic, copy) void (^onDelta)(NSString *text);
@property (nonatomic, copy) void (^onFinish)(NSString *text, NSInteger status, NSString *errorBody, NSError *error);
- (void)startWithMessages:(NSArray *)messages;
- (void)cancel;
@end

@implementation FGAttempt {
    NSURLSession *_session;
    NSURLSessionDataTask *_task;
    NSInteger _status;
    BOOL _stream;
    BOOL _finished;
    BOOL _gotData;
    NSMutableData *_body;
    NSMutableString *_lineBuffer;
    NSMutableString *_text;
}

- (void)startWithMessages:(NSArray *)messages {
    _body = [NSMutableData data];
    _lineBuffer = [NSMutableString string];
    _text = [NSMutableString string];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:self.endpoint.url]];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"text/event-stream, application/json" forHTTPHeaderField:@"Accept"];
    NSDictionary *payload;
    if ([self.endpoint.kind isEqualToString:@"anthropic"]) {
        // Claude: Anthropic Messages API (its own format and headers).
        [req setValue:self.endpoint.apiKey forHTTPHeaderField:@"x-api-key"];
        [req setValue:@"2023-06-01" forHTTPHeaderField:@"anthropic-version"];
        payload = FGAnthropicBody(messages, self.endpoint.model);
    } else if ([self.endpoint.kind isEqualToString:@"openai"]) {
        // OpenAI's own API: newer (reasoning) models want max_completion_tokens and no temperature.
        [req setValue:[@"Bearer " stringByAppendingString:self.endpoint.apiKey] forHTTPHeaderField:@"Authorization"];
        payload = @{ @"model": self.endpoint.model, @"messages": messages, @"stream": @YES, @"max_completion_tokens": @4096 };
    } else {
        if (self.endpoint.apiKey.length)
            [req setValue:[@"Bearer " stringByAppendingString:self.endpoint.apiKey] forHTTPHeaderField:@"Authorization"];
        payload = @{ @"model": self.endpoint.model, @"messages": messages,
                     @"stream": @YES, @"max_tokens": @2048, @"temperature": @0.7 };
    }
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = self.endpoint.kind ? 120 : 60;
    cfg.timeoutIntervalForResource = self.endpoint.kind ? 600 : 180;
    NSOperationQueue *q = [NSOperationQueue new];
    q.maxConcurrentOperationCount = 1;
    _session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:q];
    _task = [_session dataTaskWithRequest:req];
    [_task resume];

    // No first byte within 30 s: give up on this model.
    __weak FGAttempt *weakSelf = self;
    NSTimeInterval firstByte = self.endpoint.kind ? 90 : 30; // big paid models may think before answering
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(firstByte * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        FGAttempt *s = weakSelf;
        if (s && !s->_gotData && !s->_finished) {
            [s finishWithStatus:0 errorBody:nil error:[NSError errorWithDomain:@"5sGPT" code:-1001
                userInfo:@{NSLocalizedDescriptionKey: @"No answer in time"}]];
        }
    });
}

- (void)cancel {
    if (_finished) return;
    [self finishWithStatus:0 errorBody:nil error:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]];
}

- (void)finishWithStatus:(NSInteger)status errorBody:(NSString *)body error:(NSError *)error {
    @synchronized (self) {
        if (_finished) return;
        _finished = YES;
    }
    [_task cancel];
    [_session invalidateAndCancel];
    NSString *text = [_text copy];
    void (^finish)(NSString *, NSInteger, NSString *, NSError *) = self.onFinish;
    self.onFinish = nil; self.onDelta = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ if (finish) finish(text, status, body, error); });
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    _status = [http isKindOfClass:[NSHTTPURLResponse class]] ? http.statusCode : 0;
    NSString *type = @"";
    if ([http isKindOfClass:[NSHTTPURLResponse class]]) {
        for (id key in http.allHeaderFields) {
            if ([key isKindOfClass:[NSString class]] && [key caseInsensitiveCompare:@"Content-Type"] == NSOrderedSame) {
                id v = http.allHeaderFields[key];
                if ([v isKindOfClass:[NSString class]]) type = [v lowercaseString];
            }
        }
    }
    _stream = (_status == 200 && [type containsString:@"event-stream"]);
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (_finished) return;
    if (!_stream) { [_body appendData:data]; return; }
    NSString *chunk = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!chunk) { [_body appendData:data]; return; } // split UTF-8 sequence: keep for later
    if (_body.length) {
        NSMutableData *joined = [_body mutableCopy]; [joined appendData:data];
        NSString *retry = [[NSString alloc] initWithData:joined encoding:NSUTF8StringEncoding];
        if (retry) { chunk = retry; _body = [NSMutableData data]; }
    }
    [_lineBuffer appendString:chunk];
    BOOL changed = NO;
    while (YES) {
        NSRange nl = [_lineBuffer rangeOfString:@"\n"];
        if (nl.location == NSNotFound) break;
        NSString *line = [[_lineBuffer substringToIndex:nl.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        [_lineBuffer deleteCharactersInRange:NSMakeRange(0, nl.location + 1)];
        if (![line hasPrefix:@"data:"]) continue;
        NSString *payload = [[line substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([payload isEqualToString:@"[DONE]"]) continue;
        NSDictionary *j = [NSJSONSerialization JSONObjectWithData:[payload dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
        if (![j isKindOfClass:[NSDictionary class]]) continue;
        if ([j[@"type"] isKindOfClass:[NSString class]]) { // Anthropic stream events
            if ([j[@"type"] isEqualToString:@"content_block_delta"] && [j[@"delta"] isKindOfClass:[NSDictionary class]]
                && [j[@"delta"][@"type"] isEqualToString:@"text_delta"] && [j[@"delta"][@"text"] isKindOfClass:[NSString class]]) {
                [_text appendString:j[@"delta"][@"text"]]; changed = YES;
            } else if ([j[@"type"] isEqualToString:@"error"] && _text.length == 0) {
                NSData *errData = [NSJSONSerialization dataWithJSONObject:j options:0 error:nil];
                [self finishWithStatus:529 errorBody:[[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding] error:nil];
                return;
            }
            if (![j[@"choices"] isKindOfClass:[NSArray class]]) continue;
        }
        if (j[@"error"] && _text.length == 0) {
            NSData *errData = [NSJSONSerialization dataWithJSONObject:j options:0 error:nil];
            [self finishWithStatus:500 errorBody:[[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding] error:nil];
            return;
        }
        NSArray *choices = j[@"choices"];
        if (![choices isKindOfClass:[NSArray class]] || choices.count == 0) continue;
        NSDictionary *first = choices[0];
        if (![first isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *delta = [first[@"delta"] isKindOfClass:[NSDictionary class]] ? first[@"delta"] : first[@"message"];
        NSString *piece = [delta isKindOfClass:[NSDictionary class]] ? delta[@"content"] : nil;
        if ([piece isKindOfClass:[NSString class]] && piece.length) { [_text appendString:piece]; changed = YES; }
    }
    if (changed && FGCleanAnswer(_text).length) {
        _gotData = YES;
        NSString *snapshot = [_text copy];
        void (^delta)(NSString *) = self.onDelta;
        dispatch_async(dispatch_get_main_queue(), ^{ if (delta) delta(snapshot); });
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (_finished) return;
    if (error) { [self finishWithStatus:_status errorBody:nil error:error]; return; }
    if (_status != 200) {
        NSString *body = [[NSString alloc] initWithData:_body encoding:NSUTF8StringEncoding];
        [self finishWithStatus:_status errorBody:body error:nil];
        return;
    }
    if (!_stream) {
        // Plain JSON answer (server ignored "stream").
        NSDictionary *j = [NSJSONSerialization JSONObjectWithData:_body options:0 error:nil];
        NSString *content = nil;
        if ([j isKindOfClass:[NSDictionary class]] && [j[@"content"] isKindOfClass:[NSArray class]]) { // Anthropic
            NSMutableString *all = [NSMutableString string];
            for (NSDictionary *b in j[@"content"]) if ([b isKindOfClass:[NSDictionary class]] && [b[@"text"] isKindOfClass:[NSString class]]) [all appendString:b[@"text"]];
            content = all;
        } else if ([j isKindOfClass:[NSDictionary class]]) {
            NSArray *choices = j[@"choices"];
            if ([choices isKindOfClass:[NSArray class]] && choices.count) {
                NSDictionary *msg = [choices[0] isKindOfClass:[NSDictionary class]] ? choices[0][@"message"] : nil;
                content = [msg isKindOfClass:[NSDictionary class]] ? msg[@"content"] : nil;
            }
        }
        if ([content isKindOfClass:[NSString class]]) [_text setString:content];
        else {
            NSString *body = [[NSString alloc] initWithData:_body encoding:NSUTF8StringEncoding];
            [self finishWithStatus:500 errorBody:body error:nil];
            return;
        }
    }
    [self finishWithStatus:200 errorBody:nil error:nil];
}
@end

#pragma mark - The client

@implementation FGChatClient {
    NSArray<FGEndpoint *> *_vision;
    NSArray<FGEndpoint *> *_text;
    NSMutableDictionary<NSString *, NSDate *> *_cooldown; // identifier -> skip until
    FGAttempt *_current;
    BOOL _cancelled;
    NSDate *_configDate;
}

+ (instancetype)shared {
    static FGChatClient *c; static dispatch_once_t once;
    dispatch_once(&once, ^{ c = [FGChatClient new]; });
    return c;
}

- (instancetype)init {
    if ((self = [super init])) {
        _cooldown = [NSMutableDictionary dictionary];
        [self applyConfig:[self builtInConfig] date:nil];
        NSData *cached = [NSData dataWithContentsOfFile:[self cachePath]];
        NSDictionary *d = cached ? [NSJSONSerialization JSONObjectWithData:cached options:0 error:nil] : nil;
        if ([d isKindOfClass:[NSDictionary class]]) {
            NSDate *date = [[[NSFileManager defaultManager] attributesOfItemAtPath:[self cachePath] error:nil] fileModificationDate];
            [self applyConfig:d date:date];
        }
    }
    return self;
}

- (NSString *)cachePath { return [[[FGStore shared] supportFolder] stringByAppendingPathComponent:@"models.json"]; }
- (NSDate *)configDate { return _configDate; }

// Free, no-sign-in models (checked Dec 2026). The live list in the repo wins over this.
- (NSDictionary *)builtInConfig {
    return @{ @"vision": @[
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"qwen3-vl-30b-a3b" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"Qwen2.5-VL-72B-Instruct" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"Mistral-Small-3.2-24B-Instruct-2506" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"nemotron3-omni-30b" },
                  @{ @"provider": @"LLM7", @"url": kLLM7, @"model": @"gemma4:31b" } ],
              @"text": @[
                  @{ @"provider": @"Pollinations", @"url": kPolli, @"model": @"openai-fast" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"DeepSeek-V4.1-Flash-1017" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"Qwen3.6-27B" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"Meta-Llama-3_3-70B-Instruct" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"gpt-oss-120b" },
                  @{ @"provider": @"OVHcloud", @"url": kOVH, @"model": @"Mistral-Small-3.2-24B-Instruct-2506" },
                  @{ @"provider": @"LLM7", @"url": kLLM7, @"model": @"default" },
                  @{ @"provider": @"LLM7", @"url": kLLM7, @"model": @"gpt-oss:20b" } ] };
}

- (BOOL)applyConfig:(NSDictionary *)d date:(NSDate *)date {
    NSMutableArray *v = [NSMutableArray array], *t = [NSMutableArray array];
    for (NSDictionary *e in ([d[@"vision"] isKindOfClass:[NSArray class]] ? d[@"vision"] : @[])) {
        FGEndpoint *ep = [FGEndpoint fromDictionary:e vision:YES]; if (ep) [v addObject:ep];
    }
    for (NSDictionary *e in ([d[@"text"] isKindOfClass:[NSArray class]] ? d[@"text"] : @[])) {
        FGEndpoint *ep = [FGEndpoint fromDictionary:e vision:NO]; if (ep) [t addObject:ep];
    }
    if (v.count == 0 || t.count == 0) return NO; // broken list: keep what we have
    _vision = v; _text = t;
    if (date) _configDate = date;
    return YES;
}

- (void)refreshModelList:(void (^)(BOOL))done {
    NSURLRequest *req = [NSURLRequest requestWithURL:[NSURL URLWithString:kModelListURL]
                                         cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        BOOL ok = NO;
        NSInteger status = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        if (data && status == 200) {
            NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([d isKindOfClass:[NSDictionary class]]) {
                __block BOOL applied = NO;
                dispatch_sync(dispatch_get_main_queue(), ^{ applied = [self applyConfig:d date:[NSDate date]]; });
                if (applied) { [data writeToFile:[self cachePath] atomically:YES]; ok = YES; }
            }
        }
        if (done) dispatch_async(dispatch_get_main_queue(), ^{ done(ok); });
    }] resume];
}

- (FGEndpoint *)customEndpoint {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *url = [ud stringForKey:@"customURL"], *model = [ud stringForKey:@"customModel"];
    if (url.length < 8 || model.length == 0) return nil;
    if (![url containsString:@"/chat/completions"] && ![url hasSuffix:@"/openai"])
        url = [[url stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]] stringByAppendingString:@"/chat/completions"];
    FGEndpoint *e = [FGEndpoint new];
    e.provider = @"My API"; e.url = url; e.model = model;
    e.apiKey = [ud stringForKey:@"customKey"];
    e.vision = [ud boolForKey:@"customVision"];
    return e;
}

- (NSArray<FGEndpoint *> *)allEndpoints {
    NSMutableArray *all = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *paid = [[FGAccounts shared] endpoints]; // your Claude / OpenAI models first
    for (FGEndpoint *e in [[paid arrayByAddingObjectsFromArray:_text] arrayByAddingObjectsFromArray:_vision]) {
        if ([seen containsObject:e.identifier]) continue;
        [seen addObject:e.identifier]; [all addObject:e];
    }
    return all;
}

- (NSArray<FGEndpoint *> *)chainForVision:(BOOL)vision {
    NSMutableArray *chain = [(vision ? _vision : _text) mutableCopy];
    // The user's preferred model goes first (if it fits this kind of request).
    NSString *pref = [[NSUserDefaults standardUserDefaults] stringForKey:@"preferredModel"];
    if (pref.length) {
        for (FGEndpoint *e in [chain copy]) if ([e.identifier isEqualToString:pref]) { [chain removeObject:e]; [chain insertObject:e atIndex:0]; }
        // A picked Claude / OpenAI model goes first; the free models stay as backup.
        for (FGEndpoint *e in [[FGAccounts shared] endpoints]) if ([e.identifier isEqualToString:pref]) { [chain insertObject:e atIndex:0]; break; }
    }
    FGEndpoint *custom = [self customEndpoint];
    if (custom && (!vision || custom.vision)) [chain insertObject:custom atIndex:0];
    return chain;
}

- (BOOL)isBusy { return _current != nil; }

- (void)cancel {
    _cancelled = YES;
    [_current cancel];
}

static NSTimeInterval FGRetryAfter(NSString *body, NSTimeInterval fallback) {
    if (!body.length) return fallback;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"retry[_ ]?after[\"': ]*(\\d+)" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:body options:0 range:NSMakeRange(0, body.length)];
    if (m) { NSTimeInterval s = [[body substringWithRange:[m rangeAtIndex:1]] doubleValue]; if (s > 0 && s < 7200) return s; }
    return fallback;
}

- (void)sendMessages:(NSArray<NSDictionary *> *)messages vision:(BOOL)vision
             onStart:(FGStartBlock)onStart onDelta:(FGDeltaBlock)onDelta completion:(FGDoneBlock)completion {
    _cancelled = NO;
    NSArray *chain = [self chainForVision:vision];
    // Models resting after a failure go to the end instead of being dropped.
    NSMutableArray *ready = [NSMutableArray array], *resting = [NSMutableArray array];
    for (FGEndpoint *e in chain) {
        NSDate *until = _cooldown[e.identifier];
        if (until && [until timeIntervalSinceNow] > 0) [resting addObject:e]; else [ready addObject:e];
    }
    [ready addObjectsFromArray:resting];
    [self tryChain:ready index:0 messages:messages onStart:onStart onDelta:onDelta completion:completion lastError:nil];
}

- (void)tryChain:(NSArray<FGEndpoint *> *)chain index:(NSUInteger)i messages:(NSArray *)messages
         onStart:(FGStartBlock)onStart onDelta:(FGDeltaBlock)onDelta completion:(FGDoneBlock)completion lastError:(NSString *)lastError {
    if (_cancelled) { _current = nil; completion(@"", nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]); return; }
    if (i >= chain.count) {
        _current = nil;
        NSString *msg = @"All the free models are busy right now. Wait a minute and tap the message to try again.";
        if (lastError.length) msg = [msg stringByAppendingFormat:@"\n\n(Last error: %@)", lastError];
        completion(@"", nil, [NSError errorWithDomain:@"5sGPT" code:1 userInfo:@{NSLocalizedDescriptionKey: msg}]);
        return;
    }
    FGEndpoint *e = chain[i];
    if (onStart) onStart(e);
    FGAttempt *a = [FGAttempt new];
    a.endpoint = e;
    a.onDelta = ^(NSString *text) { if (onDelta) onDelta(FGCleanAnswer(text)); };
    __weak FGChatClient *weakSelf = self;
    a.onFinish = ^(NSString *text, NSInteger status, NSString *errorBody, NSError *error) {
        FGChatClient *s = weakSelf;
        if (!s) return;
        NSString *clean = FGCleanAnswer(text);
        BOOL cancelled = [error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled && s->_cancelled;
        if (cancelled) { s->_current = nil; completion(clean, e, error); return; }
        if (status == 200 && !error && clean.length) { s->_current = nil; completion(clean, e, nil); return; }
        if (clean.length > 40) { s->_current = nil; completion(clean, e, nil); return; } // cut off mid-answer: keep it

        // Failed: rest this model, then try the next one.
        NSTimeInterval rest = 30;
        if (status == 429 || status == 402) rest = FGRetryAfter(errorBody, 60);
        else if (status == 400 || status == 404 || status == 401 || status == 403) rest = 1800;
        s->_cooldown[e.identifier] = [NSDate dateWithTimeIntervalSinceNow:rest];
        NSString *why = error ? error.localizedDescription : [NSString stringWithFormat:@"%@ said HTTP %ld", e.provider, (long)status];
        if (e.kind && (status == 401 || status == 403)) why = [NSString stringWithFormat:@"%@ rejected the key (sign in again in Settings)", e.provider];
        else if (e.kind && status == 400 && [errorBody rangeOfString:@"credit" options:NSCaseInsensitiveSearch].location != NSNotFound) why = [NSString stringWithFormat:@"%@: no credit left on the account", e.provider];
        else if (e.kind && status == 429) why = [NSString stringWithFormat:@"%@: rate limit or quota reached", e.provider];
        [s tryChain:chain index:i + 1 messages:messages onStart:onStart onDelta:onDelta completion:completion lastError:why];
    };
    _current = a;
    [a startWithMessages:messages];
}
@end
