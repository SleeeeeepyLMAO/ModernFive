#import "MSMinefort.h"
#import "MSModels.h"
#import <UIKit/UIKit.h>
#import <AuthenticationServices/AuthenticationServices.h>
#import <CommonCrypto/CommonDigest.h>

// Minefort's official OAuth server + MCP endpoint (found via minefort.com/.well-known/oauth-*).
// The old api.minefort.com host now points at the Minecraft proxy, so HTTPS there just hangs.
NSString *const MSMinefortChangedNotification = @"MSMinefortChanged";

static NSString *const kAuthorize = @"https://minefort.com/api/v1/auth/oauth2/authorize";
static NSString *const kToken     = @"https://minefort.com/api/v1/auth/oauth2/token";
static NSString *const kRevoke    = @"https://minefort.com/api/v1/auth/oauth2/revoke";
static NSString *const kMCP       = @"https://minefort.com/mcp";
// Public "native" client registered for MC Status (no secret; PKCE protects the login).
// Allowed redirects: the app's own scheme, and the PC sign-in page on GitHub Pages.
static NSString *const kClientID  = @"oLOUIELwtjxjqqWZeTdNwsieqnsxPEth";
static NSString *const kPCPage    = @"https://sleeeeeepylmao.github.io/ModernFive/mc/";
static NSString *const kScheme    = @"com.sleeeeeepylmao.mcstatus";
static NSString *const kRedirect  = @"com.sleeeeeepylmao.mcstatus:/oauth";
static NSString *const kScope     = @"workloads offline_access";

static NSString *const kAccessKey  = @"minefortAccess";
static NSString *const kRefreshKey = @"minefortRefresh";
static NSString *const kExpiryKey  = @"minefortExpiry";

static NSString *MFBase64URL(NSData *d) {
    NSString *s = [d base64EncodedStringWithOptions:0];
    s = [s stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    s = [s stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    return [s stringByReplacingOccurrencesOfString:@"=" withString:@""];
}
static NSString *MFRandom(NSUInteger bytes) {
    NSMutableData *d = [NSMutableData dataWithLength:bytes];
    arc4random_buf(d.mutableBytes, bytes);
    return MFBase64URL(d);
}
static NSString *MFEncode(NSString *s) {
    NSMutableCharacterSet *ok = [NSMutableCharacterSet alphanumericCharacterSet];
    [ok addCharactersInString:@"-._~"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:ok];
}
static NSData *MFForm(NSDictionary *params) {
    NSMutableArray *parts = [NSMutableArray array];
    [params enumerateKeysAndObjectsUsingBlock:^(NSString *k, NSString *v, BOOL *stop) {
        [parts addObject:[NSString stringWithFormat:@"%@=%@", MFEncode(k), MFEncode(v)]];
    }];
    return [[parts componentsJoinedByString:@"&"] dataUsingEncoding:NSUTF8StringEncoding];
}
static NSString *MFHeader(NSHTTPURLResponse *r, NSString *name) {
    for (NSString *k in r.allHeaderFields)
        if ([k caseInsensitiveCompare:name] == NSOrderedSame) return r.allHeaderFields[k];
    return nil;
}

@implementation MSMinefort {
    BOOL _busy;
    id _authSession;          // ASWebAuthenticationSession, kept alive while the sheet is up
    NSString *_mcpSession;    // Mcp-Session-Id from initialize
    NSInteger _rpcID;
}

+ (instancetype)shared {
    static MSMinefort *m; static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [MSMinefort new]; });
    return m;
}

#pragma mark - Tokens

- (NSUserDefaults *)d { return [NSUserDefaults standardUserDefaults]; }
- (BOOL)signedIn { return [[self d] stringForKey:kRefreshKey].length > 0 || [[self d] stringForKey:kAccessKey].length > 0; }
- (BOOL)isBusy { return _busy; }

- (void)storeTokens:(NSDictionary *)j {
    if ([j[@"access_token"] isKindOfClass:[NSString class]]) [[self d] setObject:j[@"access_token"] forKey:kAccessKey];
    if ([j[@"refresh_token"] isKindOfClass:[NSString class]]) [[self d] setObject:j[@"refresh_token"] forKey:kRefreshKey];
    double ttl = [j[@"expires_in"] respondsToSelector:@selector(doubleValue)] ? [j[@"expires_in"] doubleValue] : 3600;
    [[self d] setDouble:[NSDate date].timeIntervalSince1970 + ttl forKey:kExpiryKey];
    _mcpSession = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ [[NSNotificationCenter defaultCenter] postNotificationName:MSMinefortChangedNotification object:nil]; });
}

- (void)signOut {
    NSString *rt = [[self d] stringForKey:kRefreshKey];
    if (rt.length) { // best effort: tell Minefort to forget this login
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kRevoke]];
        req.HTTPMethod = @"POST";
        [req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
        req.HTTPBody = MFForm(@{ @"token": rt, @"token_type_hint": @"refresh_token", @"client_id": kClientID });
        [[[NSURLSession sharedSession] dataTaskWithRequest:req] resume];
    }
    for (NSString *k in @[kAccessKey, kRefreshKey, kExpiryKey]) [[self d] removeObjectForKey:k];
    [[self d] removeObjectForKey:@"minefortSession"]; // left over from 0.3.2
    _mcpSession = nil;
    [[NSNotificationCenter defaultCenter] postNotificationName:MSMinefortChangedNotification object:nil];
}

- (void)tokenRequest:(NSDictionary *)params done:(void (^)(NSString *error))done {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kToken]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    req.HTTPBody = MFForm(params);
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *r, NSError *err) {
        NSDictionary *j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![j isKindOfClass:[NSDictionary class]]) j = nil;
        NSString *error = nil;
        if (err) error = err.localizedDescription;
        else if (!j) error = [NSString stringWithFormat:@"Minefort's login server sent an unexpected reply (HTTP %ld).", (long)((NSHTTPURLResponse *)r).statusCode];
        else if (!j[@"access_token"]) error = [j[@"error_description"] isKindOfClass:[NSString class]] ? j[@"error_description"] : (j[@"error"] ?: @"Login failed");
        else [self storeTokens:j];
        dispatch_async(dispatch_get_main_queue(), ^{ done(error); });
    }] resume];
}

// Calls done with nil once there is a usable access token.
- (void)freshToken:(void (^)(NSString *error))done {
    double exp = [[self d] doubleForKey:kExpiryKey];
    if ([[self d] stringForKey:kAccessKey].length && exp - 60 > [NSDate date].timeIntervalSince1970) { done(nil); return; }
    [self forceRefresh:done];
}
- (void)forceRefresh:(void (^)(NSString *error))done {
    NSString *rt = [[self d] stringForKey:kRefreshKey];
    if (!rt.length) { [self signOut]; done(@"Your Minefort login expired. Sign in again."); return; }
    [self tokenRequest:@{ @"grant_type": @"refresh_token", @"refresh_token": rt, @"client_id": kClientID, @"resource": kMCP }
                  done:^(NSString *error) {
        if (error) { [self signOut]; done([@"Your Minefort login expired, sign in again. " stringByAppendingString:error]); }
        else done(nil);
    }];
}

#pragma mark - Sign in (official Minefort page in a Safari sheet)

- (void)signIn:(void (^)(NSString *error))done {
    if (_authSession) return;
    NSString *verifier = MFRandom(48), *state = MFRandom(16);
    NSData *v = [verifier dataUsingEncoding:NSASCIIStringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(v.bytes, (CC_LONG)v.length, hash);
    NSString *challenge = MFBase64URL([NSData dataWithBytes:hash length:sizeof hash]);
    NSString *url = [NSString stringWithFormat:@"%@?response_type=code&client_id=%@&redirect_uri=%@&scope=%@&resource=%@&code_challenge=%@&code_challenge_method=S256&state=%@",
                     kAuthorize, kClientID, MFEncode(kRedirect), MFEncode(kScope), MFEncode(kMCP), challenge, state];

    __weak MSMinefort *weakSelf = self;
    void (^finish)(NSURL *, NSError *) = ^(NSURL *callback, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MSMinefort *me = weakSelf;
            if (!me) return;
            me->_authSession = nil;
            if (!callback) {
                BOOL cancelled = [error.domain isEqualToString:ASWebAuthenticationSessionErrorDomain] && error.code == ASWebAuthenticationSessionErrorCodeCanceledLogin;
                done(cancelled ? @"Sign-in was cancelled." : (error.localizedDescription ?: @"Sign-in didn't finish."));
                return;
            }
            NSURLComponents *c = [NSURLComponents componentsWithURL:callback resolvingAgainstBaseURL:NO];
            NSString *code = nil, *gotState = nil, *err = nil, *errDesc = nil;
            for (NSURLQueryItem *q in c.queryItems) {
                if ([q.name isEqualToString:@"code"]) code = q.value;
                if ([q.name isEqualToString:@"state"]) gotState = q.value;
                if ([q.name isEqualToString:@"error"]) err = q.value;
                if ([q.name isEqualToString:@"error_description"]) errDesc = q.value;
            }
            if (err || !code) { done(errDesc ?: err ?: @"Minefort didn't send a login code back."); return; }
            if (![gotState isEqualToString:state]) { done(@"The login reply didn't match (state). Try again."); return; }
            [me tokenRequest:@{ @"grant_type": @"authorization_code", @"code": code, @"redirect_uri": kRedirect,
                                @"client_id": kClientID, @"code_verifier": verifier, @"resource": kMCP } done:done];
        });
    };
    ASWebAuthenticationSession *s = [[ASWebAuthenticationSession alloc] initWithURL:[NSURL URLWithString:url]
                                                                  callbackURLScheme:kScheme completionHandler:finish];
    _authSession = s;
    if (![s start]) { _authSession = nil; done(@"Couldn't open the Minefort sign-in sheet."); }
}

#pragma mark - Sign in on a computer (QR code → com.sleeeeeepylmao.mcstatus:/pc?c=…&v=…)

+ (NSString *)computerSignInLink { return kPCPage; }

- (BOOL)handleURL:(NSURL *)url completion:(void (^)(NSString *error))done {
    if (![[url.scheme lowercaseString] isEqualToString:kScheme]) return NO;
    NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSString *code = nil, *verifier = nil;
    for (NSURLQueryItem *q in c.queryItems) {
        if ([q.name isEqualToString:@"c"]) code = q.value;
        if ([q.name isEqualToString:@"v"]) verifier = q.value;
    }
    if (!code.length || !verifier.length) return NO;
    [self tokenRequest:@{ @"grant_type": @"authorization_code", @"code": code, @"redirect_uri": kPCPage,
                          @"client_id": kClientID, @"code_verifier": verifier, @"resource": kMCP } done:^(NSString *error) {
        if (error && [error rangeOfString:@"invalid" options:NSCaseInsensitiveSearch].location != NSNotFound)
            error = [error stringByAppendingString:@"\n\nThe QR code may have expired or been used already. Sign in on the computer again and scan the new code right away."];
        done(error);
    }];
    return YES;
}

#pragma mark - MCP (JSON-RPC over streamable HTTP)

static id MFParseRPC(NSData *data, NSInteger wantID) {
    if (!data.length) return nil;
    id j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([j isKindOfClass:[NSDictionary class]]) return j;
    // Server-sent events: pick the "data:" message that answers our id.
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSDictionary *found = nil;
    for (NSString *line in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        if (![line hasPrefix:@"data:"]) continue;
        NSData *chunk = [[[line substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *m = [NSJSONSerialization JSONObjectWithData:chunk options:0 error:nil];
        if (![m isKindOfClass:[NSDictionary class]]) continue;
        if ([m[@"id"] respondsToSelector:@selector(integerValue)] && [m[@"id"] integerValue] == wantID) return m;
        if (m[@"result"] || m[@"error"]) found = m;
    }
    return found;
}

- (void)rpc:(NSString *)method params:(NSDictionary *)params timeout:(NSTimeInterval)timeout retried:(BOOL)retried
       done:(void (^)(NSDictionary *result, NSString *error))done {
    BOOL notification = [method hasPrefix:@"notifications/"];
    NSInteger rid = ++_rpcID;
    NSMutableDictionary *msg = [@{ @"jsonrpc": @"2.0", @"method": method } mutableCopy];
    if (params) msg[@"params"] = params;
    if (!notification) msg[@"id"] = @(rid);

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kMCP]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:timeout];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"application/json, text/event-stream" forHTTPHeaderField:@"Accept"];
    [req setValue:@"2025-06-18" forHTTPHeaderField:@"MCP-Protocol-Version"];
    [req setValue:[@"Bearer " stringByAppendingString:[[self d] stringForKey:kAccessKey] ?: @""] forHTTPHeaderField:@"Authorization"];
    if (_mcpSession) [req setValue:_mcpSession forHTTPHeaderField:@"Mcp-Session-Id"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:msg options:0 error:nil];

    __weak MSMinefort *weakSelf = self;
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *r, NSError *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MSMinefort *me = weakSelf;
            if (!me) return;
            NSHTTPURLResponse *http = [r isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)r : nil;
            if (err) { done(nil, err.code == NSURLErrorTimedOut ? @"Minefort took too long to answer." : err.localizedDescription); return; }
            NSString *sid = MFHeader(http, @"Mcp-Session-Id");
            if (sid.length) me->_mcpSession = sid;
            if ((http.statusCode == 401 || http.statusCode == 404) && !retried) {
                // 401: token expired → refresh. 404: MCP session expired → start a new one.
                me->_mcpSession = nil;
                void (^again)(NSString *) = ^(NSString *e) {
                    if (e) { done(nil, e); return; }
                    if ([method isEqualToString:@"initialize"]) [me rpc:method params:params timeout:timeout retried:YES done:done];
                    else [me ensureSession:^(NSString *e2) {
                        if (e2) done(nil, e2); else [me rpc:method params:params timeout:timeout retried:YES done:done];
                    }];
                };
                if (http.statusCode == 401) [me forceRefresh:again]; else again(nil);
                return;
            }
            if (http.statusCode == 401) { [me signOut]; done(nil, @"Minefort signed you out. Sign in again."); return; }
            if (notification) { done(@{}, nil); return; }
            NSDictionary *m = MFParseRPC(data, rid);
            if (!m) { done(nil, [NSString stringWithFormat:@"Minefort sent an unexpected reply (HTTP %ld).", (long)http.statusCode]); return; }
            if ([m[@"error"] isKindOfClass:[NSDictionary class]]) { done(nil, m[@"error"][@"message"] ?: @"Minefort returned an error."); return; }
            done([m[@"result"] isKindOfClass:[NSDictionary class]] ? m[@"result"] : @{}, nil);
        });
    }] resume];
}

- (void)ensureSession:(void (^)(NSString *error))done {
    if (_mcpSession) { done(nil); return; }
    NSDictionary *init = @{ @"protocolVersion": @"2025-06-18", @"capabilities": @{},
                            @"clientInfo": @{ @"name": @"MC Status", @"version": @"0.3.5" } };
    __weak MSMinefort *weakSelf = self;
    [self rpc:@"initialize" params:init timeout:30 retried:NO done:^(NSDictionary *result, NSString *error) {
        if (error) { done(error); return; }
        [weakSelf rpc:@"notifications/initialized" params:nil timeout:15 retried:YES done:^(NSDictionary *r, NSString *e) { done(nil); }];
    }];
}

// Calls a Minefort tool; hands back its text and whether it's an error.
- (void)tool:(NSString *)name args:(NSDictionary *)args timeout:(NSTimeInterval)timeout done:(void (^)(NSString *text, NSString *error))done {
    __weak MSMinefort *weakSelf = self;
    [self ensureSession:^(NSString *error) {
        if (error) { done(nil, error); return; }
        [weakSelf rpc:@"tools/call" params:@{ @"name": name, @"arguments": args ?: @{} } timeout:timeout retried:NO done:^(NSDictionary *result, NSString *e) {
            if (e) { done(nil, e); return; }
            NSMutableArray *texts = [NSMutableArray array];
            for (NSDictionary *c in [result[@"content"] isKindOfClass:[NSArray class]] ? result[@"content"] : @[])
                if ([c isKindOfClass:[NSDictionary class]] && [c[@"text"] isKindOfClass:[NSString class]]) [texts addObject:c[@"text"]];
            NSString *text = [texts componentsJoinedByString:@"\n"];
            if ([result[@"isError"] boolValue]) done(nil, text.length ? text : @"Minefort couldn't do that.");
            else done(text, nil);
        }];
    }];
}

#pragma mark - Start / wake

+ (BOOL)isMinefortAddress:(NSString *)address {
    return [[address lowercaseString] containsString:@".minefort.com"];
}

static NSString *MFSubdomain(MSServer *s) {
    NSString *a = [s.address lowercaseString];
    NSRange r = [a rangeOfString:@".minefort.com"];
    return r.location != NSNotFound ? [a substringToIndex:r.location] : [s.name lowercaseString];
}

static NSString *MFRequestID(NSString *text) {
    if ([text rangeOfString:@"request_id" options:NSCaseInsensitiveSearch].location == NSNotFound) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    return m ? [text substringWithRange:m.range] : nil;
}

- (void)startServer:(MSServer *)server progress:(void (^)(NSString *step))progress completion:(void (^)(NSString *error))done {
    if (_busy) return;
    _busy = YES;
    void (^finish)(NSString *) = ^(NSString *e) { self->_busy = NO; done(e); };
    NSString *sub = MFSubdomain(server);
    __weak MSMinefort *weakSelf = self;
    progress(@"Connecting to Minefort…");
    [self freshToken:^(NSString *error) {
        if (error) { finish(error); return; }
        // Find the workload whose name matches the address (punch.minefort.com → "Punch").
        [weakSelf tool:@"list_workloads" args:@{} timeout:30 done:^(NSString *list, NSString *e) {
            if (e) { finish(e); return; }
            NSString *workload = nil;
            for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
                NSArray *parts = [[line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] componentsSeparatedByString:@"  "];
                if (!parts.count) continue;
                NSString *name = [parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if ([name caseInsensitiveCompare:sub] != NSOrderedSame && [name caseInsensitiveCompare:server.name] != NSOrderedSame) continue;
                NSRange idr = [line rangeOfString:@"id="];
                workload = name;
                if (idr.location != NSNotFound) {
                    NSString *rest = [line substringFromIndex:NSMaxRange(idr)];
                    workload = [rest componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]][0];
                }
                break;
            }
            if (!workload) { finish([NSString stringWithFormat:@"Your Minefort account has no server called \"%@\". Only servers you own or manage can be started.", sub]); return; }
            progress(@"Waking up…");
            [weakSelf tool:@"power" args:@{ @"workload": workload, @"action": @"start", @"wait": @YES } timeout:75 done:^(NSString *text, NSString *e2) {
                if (e2) {
                    // "invalid_workload_state": Minefort won't start it because it isn't stopped/asleep
                    // right now – usually it is already starting (or already online). Watch it instead.
                    if ([e2 rangeOfString:@"invalid_workload_state" options:NSCaseInsensitiveSearch].location != NSNotFound
                        || [e2 rangeOfString:@"already" options:NSCaseInsensitiveSearch].location != NSNotFound)
                        [weakSelf watch:workload attempt:0 progress:progress done:finish];
                    else finish(e2);
                    return;
                }
                NSString *reqID = MFRequestID(text);
                if (!reqID) { finish(nil); return; }
                [weakSelf poll:reqID attempt:1 progress:progress done:finish];
            }];
        }];
    }];
}

// Reads the server's state from list_workloads ("Punch  id=…  Paper  online  server  role=owner").
static NSString *MFStateOf(NSString *list, NSString *workload) {
    for (NSString *line in [list componentsSeparatedByString:@"\n"]) {
        if ([line rangeOfString:workload options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        for (NSString *word in [line componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
            NSString *w = [word lowercaseString];
            if ([@[@"online", @"offline", @"starting", @"stopping", @"stopped", @"asleep", @"sleeping", @"waking", @"booting", @"backup", @"restoring"] containsObject:w]) return w;
        }
    }
    return nil;
}

- (void)watch:(NSString *)workload attempt:(NSInteger)n progress:(void (^)(NSString *))progress done:(void (^)(NSString *))done {
    __weak MSMinefort *weakSelf = self;
    [self tool:@"list_workloads" args:@{} timeout:30 done:^(NSString *list, NSString *e) {
        NSString *state = list ? MFStateOf(list, workload) : nil;
        if ([state isEqualToString:@"online"]) { done(nil); return; }
        if (n >= 18) { // about 3 minutes
            done([NSString stringWithFormat:@"Minefort won't start it right now (it says the server is %@). It may be stopping, backing up or busy – try again in a minute.", state ?: @"busy"]);
            return;
        }
        progress(state ? [NSString stringWithFormat:@"Already %@… waiting", [state isEqualToString:@"offline"] ? @"busy" : state] : @"Waiting for Minefort…");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf watch:workload attempt:n + 1 progress:progress done:done];
        });
    }];
}

- (void)poll:(NSString *)reqID attempt:(NSInteger)n progress:(void (^)(NSString *))progress done:(void (^)(NSString *))done {
    if (n > 10) { done(nil); return; } // ~4 min: let the normal status check take over
    progress(n == 1 ? @"Booting… (this can take a minute)" : [NSString stringWithFormat:@"Still booting… (%ld)", (long)n]);
    __weak MSMinefort *weakSelf = self;
    [self tool:@"check_request" args:@{ @"request_id": reqID } timeout:60 done:^(NSString *text, NSString *e) {
        if (e) { done(e); return; }
        if (MFRequestID(text) && [text rangeOfString:@"running" options:NSCaseInsensitiveSearch].location != NSNotFound)
            [weakSelf poll:reqID attempt:n + 1 progress:progress done:done];
        else done(nil);
    }];
}
@end
