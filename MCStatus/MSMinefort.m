#import "MSMinefort.h"
#import "MSModels.h"

static NSString *const kBase = @"https://api.minefort.com/v1";

// Server states used by Minefort's API.
enum { MFStateServiceOffline = 0, MFStateUploading = 1, MFStateDownloading = 2, MFStateStarting = 3,
       MFStateOnline = 4, MFStateOffline = 5, MFStateBackup = 6, MFStateRestore = 7, MFStateStopping = 8 };

@implementation MSMinefort {
    BOOL _busy;
}

+ (instancetype)shared {
    static MSMinefort *m; static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [MSMinefort new]; });
    return m;
}

- (NSString *)token { return [[NSUserDefaults standardUserDefaults] stringForKey:@"minefortSession"]; }
- (BOOL)signedIn { return [self token].length > 0; }
- (BOOL)isBusy { return _busy; }
- (void)signOut { [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"minefortSession"]; }

- (void)useSessionToken:(NSString *)token {
    token = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([token hasPrefix:@"minefort-session="]) token = [token substringFromIndex:17];
    if (token.length) [[NSUserDefaults standardUserDefaults] setObject:token forKey:@"minefortSession"];
}

+ (BOOL)isMinefortAddress:(NSString *)address {
    return [[address lowercaseString] containsString:@".minefort.com"];
}

static NSString *MFServerName(MSServer *s) {
    NSString *a = [s.address lowercaseString];
    NSRange r = [a rangeOfString:@".minefort.com"];
    return r.location != NSNotFound ? [a substringToIndex:r.location] : [s.name lowercaseString];
}

- (void)call:(NSString *)method path:(NSString *)path body:(NSDictionary *)body
        done:(void (^)(NSDictionary *json, NSHTTPURLResponse *resp, NSString *error))done {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[kBase stringByAppendingString:path]]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    req.HTTPMethod = method;
    req.HTTPShouldHandleCookies = NO;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if ([self token].length) [req setValue:[@"minefort-session=" stringByAppendingString:[self token]] forHTTPHeaderField:@"Cookie"];
    if (body) req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *r, NSError *err) {
        NSHTTPURLResponse *http = [r isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)r : nil;
        NSDictionary *j = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![j isKindOfClass:[NSDictionary class]]) j = nil;
        NSString *error = nil;
        if (err) error = err.localizedDescription;
        else if (!j) error = [NSString stringWithFormat:@"Minefort sent an unexpected reply (HTTP %ld). Their API may have changed.", (long)http.statusCode];
        else if (![j[@"status"] isEqual:@"OK"]) {
            NSString *st = [j[@"status"] isKindOfClass:[NSString class]] ? j[@"status"] : @"error";
            if ([st isEqualToString:@"NOT_AUTHENTICATED"]) error = @"Signed out by Minefort – sign in again.";
            else if ([st isEqualToString:@"INVALID_CREDENTIALS"]) error = @"Wrong email or password.";
            else if ([st isEqualToString:@"NO_PERMISSION"]) error = @"Your account can't control this server.";
            else error = [@"Minefort said: " stringByAppendingString:st];
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(j, http, error); });
    }] resume];
}

- (void)signInWithEmail:(NSString *)email password:(NSString *)password completion:(void (^)(NSString *))done {
    [self signOut];
    [self call:@"POST" path:@"/auth/login" body:@{ @"emailAddress": email ?: @"", @"password": password ?: @"" }
          done:^(NSDictionary *j, NSHTTPURLResponse *resp, NSString *error) {
        if (error) { done(error); return; }
        NSString *token = nil;
        for (id key in resp.allHeaderFields) {
            if (![key isKindOfClass:[NSString class]] || [key caseInsensitiveCompare:@"Set-Cookie"] != NSOrderedSame) continue;
            NSString *v = resp.allHeaderFields[key];
            NSRange r = [v rangeOfString:@"minefort-session="];
            if (r.location == NSNotFound) continue;
            NSString *rest = [v substringFromIndex:NSMaxRange(r)];
            NSRange end = [rest rangeOfString:@";"];
            token = end.location == NSNotFound ? rest : [rest substringToIndex:end.location];
        }
        if (!token.length) {
            // Fall back to the cookie jar in case the header was folded.
            for (NSHTTPCookie *c in [[NSHTTPCookieStorage sharedHTTPCookieStorage] cookiesForURL:[NSURL URLWithString:kBase]])
                if ([c.name isEqualToString:@"minefort-session"]) token = c.value;
        }
        if (!token.length) { done(@"Signed in, but Minefort didn't send a session. Try \"Use session token\" instead."); return; }
        [self useSessionToken:token];
        done(nil);
    }];
}

- (void)findServer:(MSServer *)s done:(void (^)(NSDictionary *server, NSString *error))done {
    [self call:@"GET" path:@"/user/servers" body:nil done:^(NSDictionary *j, NSHTTPURLResponse *resp, NSString *error) {
        if (error) { done(nil, error); return; }
        NSArray *list = [j[@"result"] isKindOfClass:[NSArray class]] ? j[@"result"] : @[];
        NSString *want = MFServerName(s);
        for (NSDictionary *srv in list) {
            if (![srv isKindOfClass:[NSDictionary class]]) continue;
            NSString *name = [srv[@"serverName"] isKindOfClass:[NSString class]] ? [srv[@"serverName"] lowercaseString] : @"";
            if ([name isEqualToString:want]) { done(srv, nil); return; }
        }
        done(nil, [NSString stringWithFormat:@"\"%@\" isn't one of your Minefort servers (on this account).", want]);
    }];
}

- (void)startServer:(MSServer *)s progress:(void (^)(NSString *))progress completion:(void (^)(NSString *))done {
    if (_busy) return;
    if (![self signedIn]) { done(@"Sign in to Minefort first."); return; }
    _busy = YES;
    void (^finish)(NSString *) = ^(NSString *err) { self->_busy = NO; done(err); };
    progress(@"Finding your server…");
    [self findServer:s done:^(NSDictionary *srv, NSString *error) {
        if (error) { finish(error); return; }
        NSString *sid = [srv[@"serverId"] isKindOfClass:[NSString class]] ? srv[@"serverId"] : nil;
        if (!sid.length) { finish(@"Minefort didn't give a server id."); return; }
        NSInteger state = [srv[@"state"] integerValue];
        if (state == MFStateOnline) { progress(@"Already online!"); finish(nil); return; }
        // Sleeping servers need a wake-up first (Minefort moves the files back), then a start.
        if (state == MFStateOffline) [self sendStart:sid server:s progress:progress finish:finish];
        else {
            progress(@"Waking up…");
            [self call:@"POST" path:[NSString stringWithFormat:@"/server/%@/wakeup", sid] body:nil done:^(NSDictionary *j, NSHTTPURLResponse *r, NSString *err) {
                // "INVALID_STATE" just means it was already awake.
                [self poll:sid server:s started:NO tries:0 progress:progress finish:finish];
            }];
        }
    }];
}

- (void)sendStart:(NSString *)sid server:(MSServer *)s progress:(void (^)(NSString *))progress finish:(void (^)(NSString *))finish {
    progress(@"Starting…");
    [self call:@"POST" path:[NSString stringWithFormat:@"/server/%@/start", sid] body:nil done:^(NSDictionary *j, NSHTTPURLResponse *r, NSString *err) {
        if (err && ![err containsString:@"INVALID_STATE"]) { finish(err); return; }
        [self poll:sid server:s started:YES tries:0 progress:progress finish:finish];
    }];
}

// Checks every 5 s (up to ~5 min) until the server is online.
- (void)poll:(NSString *)sid server:(MSServer *)s started:(BOOL)started tries:(NSInteger)tries
    progress:(void (^)(NSString *))progress finish:(void (^)(NSString *))finish {
    if (tries > 60) { finish(@"It's taking a long time. Check again in a minute."); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self findServer:s done:^(NSDictionary *srv, NSString *error) {
            if (error) { finish(error); return; }
            NSInteger state = [srv[@"state"] integerValue];
            switch (state) {
                case MFStateOnline:
                    progress(@"Online!"); finish(nil); return;
                case MFStateOffline:
                    if (!started) { [self sendStart:sid server:s progress:progress finish:finish]; return; }
                    progress(@"Starting…"); break;
                case MFStateStarting: progress(@"Starting up… (usually under a minute)"); break;
                case MFStateDownloading: case MFStateUploading: progress(@"Waking up… (moving files back)"); break;
                case MFStateStopping: progress(@"It's stopping – waiting…"); break;
                default: progress(@"Waiting for Minefort…"); break;
            }
            [self poll:sid server:s started:started tries:tries + 1 progress:progress finish:finish];
        }];
    });
}
@end
