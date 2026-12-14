#import "MSModels.h"

@implementation MSPlayer
@end

@implementation MSServer
- (NSDictionary *)dictionary {
    return @{ @"id": self.uid ?: @"", @"name": self.name ?: @"", @"address": self.address ?: @"",
              @"notify": @(self.notify), @"names": self.lastPlayerNames ?: @"" };
}
@end

static UIColor *MSHex(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

NSString *MSStateText(MSState s) {
    switch (s) {
        case MSStateOnline:  return @"Online";
        case MSStateAsleep:  return @"Asleep";
        case MSStateOffline: return @"Offline";
        case MSStateError:   return @"Can't check";
        default:             return @"Checking…";
    }
}

UIColor *MSStateColor(MSState s) {
    switch (s) {
        case MSStateOnline:  return MSHex(0x34C759);
        case MSStateAsleep:  return MSHex(0xFFB020);
        case MSStateOffline: return MSHex(0xFF453A);
        default:             return MSHex(0x8E8E93);
    }
}

#pragma mark - Store

@implementation MSStore {
    NSMutableArray<MSServer *> *_servers;
    NSMutableDictionary *_history;
    NSString *_dir;
}

+ (instancetype)shared {
    static MSStore *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [MSStore new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSFileManager *fm = [NSFileManager defaultManager];
        for (NSString *c in @[ @"/var/mobile/Library/MCStatus", [NSHomeDirectory() stringByAppendingPathComponent:@"Library/MCStatus"] ]) {
            [fm createDirectoryAtPath:c withIntermediateDirectories:YES attributes:nil error:nil];
            if ([fm isWritableFileAtPath:c]) { _dir = c; break; }
        }
        if (!_dir) _dir = NSTemporaryDirectory();
        _servers = [NSMutableArray array];
        NSArray *list = [NSArray arrayWithContentsOfFile:[_dir stringByAppendingPathComponent:@"servers.plist"]];
        if (list) {
            for (NSDictionary *d in list) {
                if (![d isKindOfClass:[NSDictionary class]]) continue;
                MSServer *s = [MSServer new];
                s.uid = d[@"id"]; s.name = d[@"name"]; s.address = d[@"address"];
                s.notify = [d[@"notify"] boolValue]; s.lastPlayerNames = d[@"names"];
                if (s.address.length) [_servers addObject:s];
            }
        } else {
            [self addServerNamed:@"Punch" address:@"punch.minefort.com"];
            [self addServerNamed:@"2DMinecraft" address:@"2dminecraft.minefort.com"];
        }
        _history = [[NSDictionary dictionaryWithContentsOfFile:[_dir stringByAppendingPathComponent:@"history.plist"]] mutableCopy] ?: [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSMutableArray<MSServer *> *)servers { return _servers; }

- (void)save {
    NSMutableArray *list = [NSMutableArray array];
    for (MSServer *s in _servers) [list addObject:[s dictionary]];
    [list writeToFile:[_dir stringByAppendingPathComponent:@"servers.plist"] atomically:YES];
    [_history writeToFile:[_dir stringByAppendingPathComponent:@"history.plist"] atomically:YES];
}

- (MSServer *)addServerNamed:(NSString *)name address:(NSString *)address {
    MSServer *s = [MSServer new];
    s.uid = [[NSUUID UUID] UUIDString];
    s.address = [[address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    s.name = name.length ? name : s.address;
    [_servers addObject:s];
    [self save];
    return s;
}

- (void)removeServer:(MSServer *)s {
    [_servers removeObject:s];
    [_history removeObjectForKey:s.uid];
    [self save];
}

- (NSArray<NSArray<NSNumber *> *> *)historyFor:(MSServer *)s {
    NSArray *h = _history[s.uid];
    return [h isKindOfClass:[NSArray class]] ? h : @[];
}

- (void)recordCount:(NSInteger)count for:(MSServer *)s {
    if (!s.uid) return;
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSMutableArray *h = [[self historyFor:s] mutableCopy];
    NSArray *last = h.lastObject;
    // At most one point every 2 minutes, keep 24 hours.
    if (last && now - [last[0] doubleValue] < 120) [h removeLastObject];
    [h addObject:@[@(now), @(count)]];
    while (h.count && now - [h.firstObject[0] doubleValue] > 86400) [h removeObjectAtIndex:0];
    _history[s.uid] = h;
}
@end

#pragma mark - Checker

@implementation MSChecker

static NSString *MSHost(NSString *address) {
    return [address stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]] ?: address;
}

static UIImage *MSIconFromDataURL(id v) {
    if (![v isKindOfClass:[NSString class]]) return nil;
    NSRange comma = [v rangeOfString:@","];
    if (comma.location == NSNotFound) return nil;
    NSData *d = [[NSData alloc] initWithBase64EncodedString:[v substringFromIndex:comma.location + 1] options:NSDataBase64DecodingIgnoreUnknownCharacters];
    return d ? [UIImage imageWithData:d] : nil;
}

static BOOL MSLooksAsleep(NSString *versionName, NSInteger protocol, NSString *motdClean) {
    // Minefort's front door answers for sleeping servers with version "Offline", protocol 1
    // and the MOTD "<name> is offline! Start your server at www.minefort.com".
    if ([[motdClean lowercaseString] containsString:@"minefort.com"] && [[motdClean lowercaseString] containsString:@"offline"]) return YES;
    if ([versionName isEqualToString:@"Offline"] && protocol <= 1) return YES;
    return NO;
}

+ (void)get:(NSString *)url done:(void (^)(NSDictionary *json))done {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [req setValue:@"MCStatus-iOS12/1.0 (ModernFive)" forHTTPHeaderField:@"User-Agent"];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSInteger code = [resp isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)resp).statusCode : 0;
        NSDictionary *j = (data && code == 200) ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        done([j isKindOfClass:[NSDictionary class]] ? j : nil);
    }] resume];
}

+ (void)check:(MSServer *)s completion:(void (^)(MSServer *))done {
    s.checking = YES;
    NSString *host = MSHost(s.address);
    [self get:[@"https://api.mcstatus.io/v2/status/java/" stringByAppendingString:host] done:^(NSDictionary *j) {
        if (j) {
            dispatch_async(dispatch_get_main_queue(), ^{ [self applyMcstatus:j to:s]; s.checking = NO; done(s); });
            return;
        }
        // Backup service
        [self get:[@"https://api.mcsrvstat.us/3/" stringByAppendingString:host] done:^(NSDictionary *j2) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (j2) [self applyMcsrvstat:j2 to:s]; else s.state = MSStateError;
                s.checked = [NSDate date];
                s.checking = NO;
                done(s);
            });
        }];
    }];
}

+ (void)finish:(MSServer *)s online:(BOOL)online version:(NSString *)version protocol:(NSInteger)protocol
          motdRaw:(NSString *)motdRaw motdClean:(NSString *)motdClean players:(NSInteger)players max:(NSInteger)max
            names:(NSArray<MSPlayer *> *)names icon:(UIImage *)icon {
    s.checked = [NSDate date];
    if (!online) {
        s.state = MSStateOffline; s.online = 0; s.max = 0; s.players = @[]; s.lastPlayerNames = @"";
    } else if (MSLooksAsleep(version, protocol, motdClean)) {
        s.state = MSStateAsleep; s.online = 0; s.max = 0; s.players = @[]; s.lastPlayerNames = @"";
        s.motd = motdRaw;
    } else {
        s.state = MSStateOnline; s.online = players; s.max = max; s.players = names ?: @[];
        NSMutableArray *list = [NSMutableArray array];
        for (MSPlayer *p in s.players) if (p.name.length) [list addObject:p.name];
        s.lastPlayerNames = [list componentsJoinedByString:@","];
        s.version = version; s.motd = motdRaw;
        if (icon) s.icon = icon;
    }
    [[MSStore shared] recordCount:(s.state == MSStateOnline ? s.online : 0) for:s];
}

+ (void)applyMcstatus:(NSDictionary *)j to:(MSServer *)s {
    BOOL online = [j[@"online"] boolValue];
    NSDictionary *v = [j[@"version"] isKindOfClass:[NSDictionary class]] ? j[@"version"] : @{};
    NSDictionary *m = [j[@"motd"] isKindOfClass:[NSDictionary class]] ? j[@"motd"] : @{};
    NSDictionary *p = [j[@"players"] isKindOfClass:[NSDictionary class]] ? j[@"players"] : @{};
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *pl in ([p[@"list"] isKindOfClass:[NSArray class]] ? p[@"list"] : @[])) {
        if (![pl isKindOfClass:[NSDictionary class]]) continue;
        MSPlayer *mp = [MSPlayer new];
        mp.name = [pl[@"name_clean"] isKindOfClass:[NSString class]] ? pl[@"name_clean"] : @"?";
        mp.uuid = [pl[@"uuid"] isKindOfClass:[NSString class]] ? pl[@"uuid"] : nil;
        [names addObject:mp];
    }
    [self finish:s online:online
         version:[v[@"name_clean"] isKindOfClass:[NSString class]] ? v[@"name_clean"] : @""
        protocol:[v[@"protocol"] integerValue]
         motdRaw:[m[@"raw"] isKindOfClass:[NSString class]] ? m[@"raw"] : @""
       motdClean:[m[@"clean"] isKindOfClass:[NSString class]] ? m[@"clean"] : @""
         players:[p[@"online"] integerValue] max:[p[@"max"] integerValue]
           names:names icon:MSIconFromDataURL(j[@"icon"])];
}

+ (void)applyMcsrvstat:(NSDictionary *)j to:(MSServer *)s {
    BOOL online = [j[@"online"] boolValue];
    NSDictionary *m = [j[@"motd"] isKindOfClass:[NSDictionary class]] ? j[@"motd"] : @{};
    NSArray *raw = [m[@"raw"] isKindOfClass:[NSArray class]] ? m[@"raw"] : @[];
    NSArray *clean = [m[@"clean"] isKindOfClass:[NSArray class]] ? m[@"clean"] : @[];
    NSDictionary *p = [j[@"players"] isKindOfClass:[NSDictionary class]] ? j[@"players"] : @{};
    NSDictionary *proto = [j[@"protocol"] isKindOfClass:[NSDictionary class]] ? j[@"protocol"] : @{};
    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *pl in ([p[@"list"] isKindOfClass:[NSArray class]] ? p[@"list"] : @[])) {
        if (![pl isKindOfClass:[NSDictionary class]]) continue;
        MSPlayer *mp = [MSPlayer new];
        mp.name = [pl[@"name"] isKindOfClass:[NSString class]] ? pl[@"name"] : @"?";
        mp.uuid = [pl[@"uuid"] isKindOfClass:[NSString class]] ? pl[@"uuid"] : nil;
        [names addObject:mp];
    }
    [self finish:s online:online
         version:[j[@"version"] isKindOfClass:[NSString class]] ? j[@"version"] : @""
        protocol:[proto[@"version"] integerValue]
         motdRaw:[raw componentsJoinedByString:@"\n"] motdClean:[clean componentsJoinedByString:@"\n"]
         players:[p[@"online"] integerValue] max:[p[@"max"] integerValue]
           names:names icon:MSIconFromDataURL(j[@"icon"])];
}
@end

#pragma mark - MOTD colours (§ codes)

NSAttributedString *MSRenderMOTD(NSString *raw, CGFloat size, UIColor *defaultColor) {
    static NSDictionary<NSString *, NSNumber *> *colors;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        colors = @{ @"0": @0x000000, @"1": @0x0000AA, @"2": @0x00AA00, @"3": @0x00AAAA, @"4": @0xAA0000,
                    @"5": @0xAA00AA, @"6": @0xFFAA00, @"7": @0xAAAAAA, @"8": @0x555555, @"9": @0x5555FF,
                    @"a": @0x55FF55, @"b": @0x55FFFF, @"c": @0xFF5555, @"d": @0xFF55FF, @"e": @0xFFFF55, @"f": @0xFFFFFF };
    });
    NSMutableAttributedString *out = [NSMutableAttributedString new];
    UIColor *color = defaultColor;
    BOOL bold = NO, italic = NO, underline = NO, strike = NO;
    NSString *text = raw ?: @"";
    NSUInteger i = 0;
    while (i < text.length) {
        unichar c = [text characterAtIndex:i];
        if (c == 0x00A7 && i + 1 < text.length) {
            NSString *code = [[text substringWithRange:NSMakeRange(i + 1, 1)] lowercaseString];
            NSNumber *hex = colors[code];
            if (hex) { color = MSHex(hex.unsignedIntValue); bold = italic = underline = strike = NO; }
            else if ([code isEqualToString:@"l"]) bold = YES;
            else if ([code isEqualToString:@"o"]) italic = YES;
            else if ([code isEqualToString:@"n"]) underline = YES;
            else if ([code isEqualToString:@"m"]) strike = YES;
            else if ([code isEqualToString:@"r"]) { color = defaultColor; bold = italic = underline = strike = NO; }
            i += 2;
            continue;
        }
        UIFont *f = bold ? [UIFont boldSystemFontOfSize:size] : (italic ? [UIFont italicSystemFontOfSize:size] : [UIFont systemFontOfSize:size]);
        NSMutableDictionary *a = [@{ NSFontAttributeName: f, NSForegroundColorAttributeName: color } mutableCopy];
        if (underline) a[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
        if (strike) a[NSStrikethroughStyleAttributeName] = @(NSUnderlineStyleSingle);
        [out appendAttributedString:[[NSAttributedString alloc] initWithString:[text substringWithRange:NSMakeRange(i, 1)] attributes:a]];
        i++;
    }
    return out;
}
