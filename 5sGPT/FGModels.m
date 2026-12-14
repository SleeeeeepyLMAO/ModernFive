#import "FGModels.h"

@implementation FGMessage
+ (instancetype)messageWithRole:(NSString *)role text:(NSString *)text {
    FGMessage *m = [FGMessage new];
    m.role = role; m.text = text ?: @""; m.imageFiles = @[];
    return m;
}
+ (instancetype)fromDictionary:(NSDictionary *)d {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    FGMessage *m = [FGMessage new];
    m.role = [d[@"role"] isKindOfClass:[NSString class]] ? d[@"role"] : @"user";
    m.text = [d[@"text"] isKindOfClass:[NSString class]] ? d[@"text"] : @"";
    m.imageFiles = [d[@"images"] isKindOfClass:[NSArray class]] ? d[@"images"] : @[];
    m.via = [d[@"via"] isKindOfClass:[NSString class]] ? d[@"via"] : nil;
    m.isError = [d[@"error"] boolValue];
    return m;
}
- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [@{ @"role": self.role ?: @"user", @"text": self.text ?: @"",
                                 @"images": self.imageFiles ?: @[], @"error": @(self.isError) } mutableCopy];
    if (self.via) d[@"via"] = self.via;
    return d;
}
@end

@implementation FGConversation
@end

@implementation FGStore {
    NSMutableArray<FGConversation *> *_list;
    NSString *_root;
}

+ (instancetype)shared {
    static FGStore *s; static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [FGStore new]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        NSFileManager *fm = [NSFileManager defaultManager];
        // System apps run as "mobile" and aren't sandboxed: keep data in mobile's Library.
        NSArray *candidates = @[ @"/var/mobile/Library/5sGPT",
                                 [NSHomeDirectory() stringByAppendingPathComponent:@"Library/5sGPT"] ];
        for (NSString *c in candidates) {
            [fm createDirectoryAtPath:[c stringByAppendingPathComponent:@"chats"] withIntermediateDirectories:YES attributes:nil error:nil];
            [fm createDirectoryAtPath:[c stringByAppendingPathComponent:@"images"] withIntermediateDirectories:YES attributes:nil error:nil];
            if ([fm isWritableFileAtPath:[c stringByAppendingPathComponent:@"chats"]]) { _root = c; break; }
        }
        if (!_root) _root = NSTemporaryDirectory();
        [self load];
    }
    return self;
}

- (NSString *)supportFolder { return _root; }
- (NSString *)chatsDir { return [_root stringByAppendingPathComponent:@"chats"]; }
- (NSString *)imagesDir { return [_root stringByAppendingPathComponent:@"images"]; }

- (void)load {
    _list = [NSMutableArray array];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[self chatsDir] error:nil];
    for (NSString *f in files) {
        if (![f.pathExtension isEqualToString:@"json"]) continue;
        NSData *data = [NSData dataWithContentsOfFile:[[self chatsDir] stringByAppendingPathComponent:f]];
        if (!data) continue;
        NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        FGConversation *c = [FGConversation new];
        c.uid = [d[@"id"] isKindOfClass:[NSString class]] ? d[@"id"] : f.stringByDeletingPathExtension;
        c.title = [d[@"title"] isKindOfClass:[NSString class]] ? d[@"title"] : @"Chat";
        c.updated = [NSDate dateWithTimeIntervalSince1970:[d[@"updated"] doubleValue]];
        c.messages = [NSMutableArray array];
        for (NSDictionary *md in ([d[@"messages"] isKindOfClass:[NSArray class]] ? d[@"messages"] : @[])) {
            FGMessage *m = [FGMessage fromDictionary:md];
            if (m) [c.messages addObject:m];
        }
        [_list addObject:c];
    }
    [self sort];
}

- (void)sort {
    [_list sortUsingComparator:^NSComparisonResult(FGConversation *a, FGConversation *b) {
        return [b.updated compare:a.updated];
    }];
}

- (NSArray<FGConversation *> *)conversations { return [_list copy]; }

- (FGConversation *)newConversation {
    FGConversation *c = [FGConversation new];
    c.uid = [[NSUUID UUID] UUIDString];
    c.title = @"New chat";
    c.updated = [NSDate date];
    c.messages = [NSMutableArray array];
    return c; // added to the list on first save
}

- (void)save:(FGConversation *)c {
    if (!c) return;
    NSMutableArray *msgs = [NSMutableArray array];
    for (FGMessage *m in c.messages) if (!m.pending) [msgs addObject:[m dictionary]];
    if (msgs.count == 0) return; // don't keep empty chats
    c.updated = [NSDate date];
    if (![_list containsObject:c]) [_list addObject:c];
    [self sort];
    NSDictionary *d = @{ @"id": c.uid, @"title": c.title ?: @"Chat",
                         @"updated": @([c.updated timeIntervalSince1970]), @"messages": msgs };
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:0 error:nil];
    [data writeToFile:[[self chatsDir] stringByAppendingPathComponent:[c.uid stringByAppendingPathExtension:@"json"]] atomically:YES];
}

- (void)deleteImagesOf:(FGConversation *)c {
    for (FGMessage *m in c.messages)
        for (NSString *f in m.imageFiles)
            [[NSFileManager defaultManager] removeItemAtPath:[[self imagesDir] stringByAppendingPathComponent:f] error:nil];
}

- (void)remove:(FGConversation *)c {
    if (!c) return;
    [self deleteImagesOf:c];
    [[NSFileManager defaultManager] removeItemAtPath:[[self chatsDir] stringByAppendingPathComponent:[c.uid stringByAppendingPathExtension:@"json"]] error:nil];
    [_list removeObject:c];
}

- (void)removeAll {
    for (FGConversation *c in [_list copy]) [self remove:c];
}

- (NSString *)saveImage:(UIImage *)image {
    if (!image) return nil;
    // Shrink so requests stay small (free endpoints cap the body at ~2 MB).
    CGFloat maxSide = 1024.0;
    CGSize s = image.size;
    CGFloat scale = MIN(1.0, maxSide / MAX(s.width, s.height));
    CGSize target = CGSizeMake(floor(s.width * scale), floor(s.height * scale));
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0; fmt.opaque = YES;
    UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:target format:fmt] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    }];
    NSData *jpeg = UIImageJPEGRepresentation(small, 0.72);
    if (!jpeg) return nil;
    NSString *name = [[[NSUUID UUID] UUIDString] stringByAppendingPathExtension:@"jpg"];
    if (![jpeg writeToFile:[[self imagesDir] stringByAppendingPathComponent:name] atomically:YES]) return nil;
    return name;
}

- (UIImage *)imageForFile:(NSString *)file {
    return file ? [UIImage imageWithContentsOfFile:[[self imagesDir] stringByAppendingPathComponent:file]] : nil;
}

- (NSData *)jpegDataForFile:(NSString *)file {
    return file ? [NSData dataWithContentsOfFile:[[self imagesDir] stringByAppendingPathComponent:file]] : nil;
}
@end

@implementation FGEndpoint
+ (instancetype)fromDictionary:(NSDictionary *)d vision:(BOOL)vision {
    if (![d isKindOfClass:[NSDictionary class]]) return nil;
    NSString *url = d[@"url"], *model = d[@"model"];
    if (![url isKindOfClass:[NSString class]] || ![model isKindOfClass:[NSString class]]) return nil;
    if (![url hasPrefix:@"http"] || model.length == 0) return nil;
    FGEndpoint *e = [FGEndpoint new];
    e.url = url; e.model = model;
    e.provider = [d[@"provider"] isKindOfClass:[NSString class]] ? d[@"provider"] : @"Free";
    e.apiKey = [d[@"key"] isKindOfClass:[NSString class]] ? d[@"key"] : nil;
    e.vision = vision;
    return e;
}
- (NSString *)identifier { return [NSString stringWithFormat:@"%@/%@", self.provider, self.model]; }
- (NSString *)label { return [NSString stringWithFormat:@"%@ · %@", self.displayName ?: self.model, self.provider]; }
@end
