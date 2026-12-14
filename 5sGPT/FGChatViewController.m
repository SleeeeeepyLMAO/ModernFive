#import "FGControllers.h"
#import "FGViews.h"
#import "FGTheme.h"
#import "FGChatClient.h"

static NSString *const kSystemPrompt =
    @"You are 5sGPT, a friendly and helpful AI assistant inside an app on an iPhone 5s. "
    @"Answer clearly. Keep answers reasonably short unless asked for detail. "
    @"Use Markdown (bold, lists, code blocks) when it helps. When the user sends a photo, look at it carefully and describe or analyse what is asked. "
    @"Today's date is %@.";

@interface FGChatViewController () <UITableViewDataSource, UITableViewDelegate, FGComposerDelegate,
                                    UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation FGChatViewController {
    UITableView *_table;
    FGComposerView *_composer;
    NSLayoutConstraint *_composerBottom;
    UIView *_empty;
    FGConversation *_conversation;
    FGMessage *_pending;
    BOOL _generating;
    CFAbsoluteTime _lastUIUpdate;
    BOOL _updateScheduled;
}

- (FGConversation *)conversation { return _conversation; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"5sGPT";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[FGTheme iconMenu] style:UIBarButtonItemStylePlain target:self action:@selector(menuTapped)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[FGTheme iconNewChat] style:UIBarButtonItemStylePlain target:self action:@selector(startNewChat)];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self; _table.delegate = self;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.estimatedRowHeight = 60;
    _table.rowHeight = UITableViewAutomaticDimension;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    _table.translatesAutoresizingMaskIntoConstraints = NO;
    [_table registerClass:[FGUserCell class] forCellReuseIdentifier:@"user"];
    [_table registerClass:[FGAssistantCell class] forCellReuseIdentifier:@"assistant"];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPress:)];
    [_table addGestureRecognizer:lp];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tableTapped:)];
    tap.cancelsTouchesInView = NO;
    [_table addGestureRecognizer:tap];
    [self.view addSubview:_table];

    _composer = [FGComposerView new];
    _composer.delegate = self;
    _composer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_composer];

    _empty = [self makeEmptyView];
    [self.view addSubview:_empty];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    _composerBottom = [_composer.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor];
    [NSLayoutConstraint activateConstraints:@[
        [_table.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_table.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_table.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_table.bottomAnchor constraintEqualToAnchor:_composer.topAnchor],
        [_composer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_composer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        _composerBottom,
        [_empty.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_empty.centerYAnchor constraintEqualToAnchor:_table.centerYAnchor],
        [_empty.widthAnchor constraintEqualToAnchor:self.view.widthAnchor constant:-40] ]];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:FGThemeChangedNotification object:nil];
    [self applyTheme];
    if (!_conversation) [self startNewChat];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (UIView *)makeEmptyView {
    UIStackView *s = [UIStackView new];
    s.axis = UILayoutConstraintAxisVertical; s.alignment = UIStackViewAlignmentCenter; s.spacing = 14;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageView *logo = [[UIImageView alloc] initWithImage:[FGTheme logoOfSize:44]];
    logo.tag = 11;
    UILabel *title = [UILabel new];
    title.text = @"What can I help with?";
    title.font = [UIFont boldSystemFontOfSize:22];
    title.tag = 12;
    [s addArrangedSubview:logo];
    [s addArrangedSubview:title];
    NSArray *ideas = @[ @[@"📷 Explain a photo", @"What's in this photo? "], @[@"✍️ Help me write", @"Help me write a message to "],
                        @[@"🎮 Game idea", @"Give me a fun Roblox game idea"], @[@"💡 Surprise me", @"Tell me a surprising fact"] ];
    UIStackView *grid = [UIStackView new];
    grid.axis = UILayoutConstraintAxisVertical; grid.spacing = 8;
    for (NSUInteger row = 0; row < 2; row++) {
        UIStackView *r = [UIStackView new];
        r.axis = UILayoutConstraintAxisHorizontal; r.spacing = 8; r.distribution = UIStackViewDistributionFillEqually;
        for (NSUInteger col = 0; col < 2; col++) {
            NSArray *idea = ideas[row * 2 + col];
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            [b setTitle:idea[0] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:14];
            b.layer.cornerRadius = 14; b.layer.borderWidth = 1;
            b.contentEdgeInsets = UIEdgeInsetsMake(10, 8, 10, 8);
            b.accessibilityHint = idea[1];
            b.tag = 20;
            [b addTarget:self action:@selector(ideaTapped:) forControlEvents:UIControlEventTouchUpInside];
            [r addArrangedSubview:b];
        }
        [grid addArrangedSubview:r];
    }
    [s addArrangedSubview:grid];
    [grid.widthAnchor constraintEqualToAnchor:s.widthAnchor].active = YES;
    return s;
}

- (void)ideaTapped:(UIButton *)b {
    NSString *prompt = b.accessibilityHint ?: @"";
    if ([prompt hasPrefix:@"What's in this photo"]) { [self composerTappedPlus:_composer]; }
    _composer.textView.text = prompt;
    [_composer.textView.delegate textViewDidChange:_composer.textView];
    [_composer.textView becomeFirstResponder];
}

- (void)applyTheme {
    self.view.backgroundColor = [FGTheme background];
    _table.backgroundColor = [FGTheme background];
    [_composer applyTheme];
    for (UIView *v in [self allSubviewsOf:_empty]) {
        if (v.tag == 11) v.tintColor = [FGTheme text];
        if (v.tag == 12) ((UILabel *)v).textColor = [FGTheme text];
        if (v.tag == 20) {
            UIButton *b = (UIButton *)v;
            [b setTitleColor:[FGTheme text] forState:UIControlStateNormal];
            b.layer.borderColor = [FGTheme border].CGColor;
        }
    }
    [_table reloadData];
}

- (NSArray<UIView *> *)allSubviewsOf:(UIView *)v {
    NSMutableArray *all = [NSMutableArray arrayWithObject:v];
    for (UIView *s in v.subviews) [all addObjectsFromArray:[self allSubviewsOf:s]];
    return all;
}

#pragma mark - Conversations

- (void)startNewChat {
    if (_generating) [[FGChatClient shared] cancel];
    _conversation = [[FGStore shared] newConversation];
    _pending = nil;
    [_composer clear];
    [self refresh];
    [self.drawer closeMenu];
}

- (void)openConversation:(FGConversation *)c {
    if (_generating) [[FGChatClient shared] cancel];
    _conversation = c;
    _pending = nil;
    [self refresh];
    [self scrollToBottomAnimated:NO];
}

- (void)refresh {
    _empty.hidden = _conversation.messages.count > 0;
    [_table reloadData];
}

- (void)menuTapped { [self.view endEditing:YES]; [self.drawer openMenu]; }

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_conversation.messages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    FGMessage *m = _conversation.messages[(NSUInteger)indexPath.row];
    if ([m.role isEqualToString:@"user"]) {
        FGUserCell *c = [tableView dequeueReusableCellWithIdentifier:@"user" forIndexPath:indexPath];
        [c showMessage:m];
        return c;
    }
    FGAssistantCell *c = [tableView dequeueReusableCellWithIdentifier:@"assistant" forIndexPath:indexPath];
    [c showMessage:m thinking:(m == _pending)];
    return c;
}

- (void)scrollToBottomAnimated:(BOOL)animated {
    NSInteger n = [_table numberOfRowsInSection:0];
    if (n > 0) [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:n - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:animated];
}

- (BOOL)nearBottom {
    CGFloat bottom = _table.contentOffset.y + _table.bounds.size.height - _table.adjustedContentInset.bottom;
    return bottom >= _table.contentSize.height - 80;
}

// While an answer streams in: update the last cell at most ~8 times a second.
- (void)pendingChanged {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - _lastUIUpdate < 0.12) {
        if (!_updateScheduled) {
            _updateScheduled = YES;
            __weak FGChatViewController *weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.13 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                FGChatViewController *s = weakSelf;
                if (!s) return;
                s->_updateScheduled = NO;
                [s pendingChanged];
            });
        }
        return;
    }
    _lastUIUpdate = now;
    NSUInteger idx = _pending ? [_conversation.messages indexOfObjectIdenticalTo:_pending] : NSNotFound;
    if (idx == NSNotFound) return;
    BOOL stick = [self nearBottom];
    FGAssistantCell *cell = (FGAssistantCell *)[_table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)idx inSection:0]];
    if ([cell isKindOfClass:[FGAssistantCell class]]) {
        [UIView performWithoutAnimation:^{
            [cell showMessage:self->_pending thinking:YES];
            [self->_table beginUpdates];
            [self->_table endUpdates];
        }];
    }
    if (stick) [self scrollToBottomAnimated:NO];
}

#pragma mark - Sending

- (void)composerTappedSend:(FGComposerView *)composer {
    NSString *text = [composer.textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *files = [NSMutableArray array];
    for (UIImage *img in composer.attachments) { NSString *f = [[FGStore shared] saveImage:img]; if (f) [files addObject:f]; }
    if (text.length == 0 && files.count == 0) return;

    FGMessage *user = [FGMessage messageWithRole:@"user" text:text];
    user.imageFiles = files;
    [_conversation.messages addObject:user];
    if (_conversation.messages.count == 1 || [_conversation.title isEqualToString:@"New chat"]) {
        NSString *t = text.length ? text : @"Photo";
        _conversation.title = t.length > 40 ? [[t substringToIndex:40] stringByAppendingString:@"…"] : t;
    }
    [composer clear];
    [self askAssistant];
}

- (NSArray<NSDictionary *> *)apiMessagesWithVision:(BOOL *)visionOut {
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateStyle = NSDateFormatterLongStyle;
    NSMutableArray *out = [NSMutableArray arrayWithObject:@{ @"role": @"system",
                                                            @"content": [NSString stringWithFormat:kSystemPrompt, [df stringFromDate:[NSDate date]]] }];
    // Last ~20 messages; photos are only sent with the newest photo message.
    NSMutableArray<FGMessage *> *history = [NSMutableArray array];
    for (FGMessage *m in _conversation.messages) if (m != _pending && !m.isError && (m.text.length || m.imageFiles.count)) [history addObject:m];
    if (history.count > 20) [history removeObjectsInRange:NSMakeRange(0, history.count - 20)];

    FGMessage *lastUser = nil;
    for (FGMessage *m in history) if ([m.role isEqualToString:@"user"]) lastUser = m;
    BOOL vision = lastUser.imageFiles.count > 0;

    for (FGMessage *m in history) {
        if ([m.role isEqualToString:@"user"] && m.imageFiles.count) {
            if (m == lastUser) {
                NSMutableArray *parts = [NSMutableArray arrayWithObject:@{ @"type": @"text",
                    @"text": m.text.length ? m.text : @"What's in this photo? Describe it and anything notable." }];
                for (NSString *f in m.imageFiles) {
                    NSData *jpeg = [[FGStore shared] jpegDataForFile:f];
                    if (!jpeg) continue;
                    NSString *url = [@"data:image/jpeg;base64," stringByAppendingString:[jpeg base64EncodedStringWithOptions:0]];
                    [parts addObject:@{ @"type": @"image_url", @"image_url": @{ @"url": url } }];
                }
                [out addObject:@{ @"role": @"user", @"content": parts }];
            } else {
                NSString *t = [NSString stringWithFormat:@"[sent %lu photo(s)] %@", (unsigned long)m.imageFiles.count, m.text ?: @""];
                [out addObject:@{ @"role": @"user", @"content": t }];
            }
        } else {
            [out addObject:@{ @"role": m.role, @"content": m.text ?: @"" }];
        }
    }
    if (visionOut) *visionOut = vision;
    return out;
}

- (void)askAssistant {
    BOOL vision = NO;
    NSArray *messages = [self apiMessagesWithVision:&vision];
    _pending = [FGMessage messageWithRole:@"assistant" text:@""];
    _pending.pending = YES;
    [_conversation.messages addObject:_pending];
    _generating = YES;
    _composer.generating = YES;
    [self refresh];
    [self scrollToBottomAnimated:YES];
    [[FGStore shared] save:_conversation];

    FGMessage *pending = _pending;
    FGConversation *conv = _conversation;
    __weak FGChatViewController *weakSelf = self;
    [[FGChatClient shared] sendMessages:messages vision:vision
        onStart:^(FGEndpoint *e) {
            pending.via = e.label;
            pending.text = @"";
            [weakSelf pendingChanged];
        }
        onDelta:^(NSString *text) {
            pending.text = text;
            [weakSelf pendingChanged];
        }
        completion:^(NSString *text, FGEndpoint *used, NSError *error) {
            FGChatViewController *s = weakSelf;
            BOOL cancelled = [error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled;
            pending.pending = NO;
            if (text.length) {
                pending.text = text;
                pending.via = used.label;
            } else if (cancelled) {
                pending.text = @"Stopped.";
                pending.isError = YES;
                pending.via = nil;
            } else {
                pending.text = error.localizedDescription ?: @"Something went wrong.";
                pending.isError = YES;
                pending.via = nil;
            }
            [[FGStore shared] save:conv];
            if (!s || s->_conversation != conv) return;
            s->_pending = nil;
            s->_generating = NO;
            s->_composer.generating = NO;
            BOOL stick = [s nearBottom];
            [s->_table reloadData];
            if (stick) [s scrollToBottomAnimated:YES];
        }];
}

- (void)composerTappedStop:(FGComposerView *)composer { [[FGChatClient shared] cancel]; }

- (void)composerHeightChanged:(FGComposerView *)composer {
    [UIView animateWithDuration:0.15 animations:^{ [self.view layoutIfNeeded]; }];
}

#pragma mark - Photos

- (void)composerTappedPlus:(FGComposerView *)composer {
    if (composer.attachments.count >= 3) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Take Photo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [self pickFrom:UIImagePickerControllerSourceTypeCamera];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Photo Library" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [self pickFrom:UIImagePickerControllerSourceTypePhotoLibrary];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)pickFrom:(UIImagePickerControllerSourceType)source {
    UIImagePickerController *p = [UIImagePickerController new];
    p.sourceType = source;
    p.mediaTypes = @[@"public.image"];
    p.delegate = self;
    [self presentViewController:p animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *img = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (img) [_composer addAttachment:img];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Long press: copy / regenerate; tap an error to retry

- (void)tableTapped:(UITapGestureRecognizer *)g {
    NSIndexPath *ip = [_table indexPathForRowAtPoint:[g locationInView:_table]];
    if (!ip || _generating) return;
    FGMessage *m = _conversation.messages[(NSUInteger)ip.row];
    if (m.isError && (NSUInteger)ip.row == _conversation.messages.count - 1) {
        [_conversation.messages removeLastObject];
        [self askAssistant];
    }
}

- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [_table indexPathForRowAtPoint:[g locationInView:_table]];
    if (!ip) return;
    FGMessage *m = _conversation.messages[(NSUInteger)ip.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (m.text.length) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Copy" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [UIPasteboard generalPasteboard].string = m.text;
        }]];
    }
    BOOL isLast = (NSUInteger)ip.row == _conversation.messages.count - 1;
    if ([m.role isEqualToString:@"assistant"] && isLast && !_generating) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Regenerate" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [self->_conversation.messages removeLastObject];
            [self askAssistant];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.actions.count > 1) [self presentViewController:sheet animated:YES completion:nil];
}

#pragma mark - Keyboard

- (void)keyboardWillChange:(NSNotification *)n {
    CGRect end = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect local = [self.view convertRect:end fromView:nil];
    CGFloat overlap = MAX(0, CGRectGetMaxY(self.view.bounds) - local.origin.y);
    CGFloat safe = self.view.safeAreaInsets.bottom;
    _composerBottom.constant = -MAX(0, overlap - safe);
    double duration = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    BOOL stick = [self nearBottom];
    [UIView animateWithDuration:duration animations:^{ [self.view layoutIfNeeded]; } completion:^(BOOL f) {
        if (stick) [self scrollToBottomAnimated:YES];
    }];
}
@end
