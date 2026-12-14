#import "FGViews.h"
#import "FGTheme.h"
#import "FGMarkdown.h"

static const CGFloat kFont = 16.0;

#pragma mark - User message (grey bubble on the right, photos above it)

@implementation FGUserCell {
    UIStackView *_stack;
    UIStackView *_photos;
    UIView *_bubble;
    UILabel *_label;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _photos = [UIStackView new];
        _photos.axis = UILayoutConstraintAxisHorizontal; _photos.spacing = 6;

        _bubble = [UIView new];
        _bubble.layer.cornerRadius = 18;
        _label = [UILabel new];
        _label.numberOfLines = 0;
        _label.font = [UIFont systemFontOfSize:kFont];
        _label.translatesAutoresizingMaskIntoConstraints = NO;
        [_bubble addSubview:_label];
        [NSLayoutConstraint activateConstraints:@[
            [_label.topAnchor constraintEqualToAnchor:_bubble.topAnchor constant:9],
            [_label.bottomAnchor constraintEqualToAnchor:_bubble.bottomAnchor constant:-9],
            [_label.leadingAnchor constraintEqualToAnchor:_bubble.leadingAnchor constant:14],
            [_label.trailingAnchor constraintEqualToAnchor:_bubble.trailingAnchor constant:-14] ]];

        _stack = [[UIStackView alloc] initWithArrangedSubviews:@[_photos, _bubble]];
        _stack.axis = UILayoutConstraintAxisVertical; _stack.alignment = UIStackViewAlignmentTrailing; _stack.spacing = 6;
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_stack];
        [NSLayoutConstraint activateConstraints:@[
            [_stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],
            [_stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
            [_stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
            [_stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.leadingAnchor constant:56],
            [_bubble.widthAnchor constraintLessThanOrEqualToAnchor:self.contentView.widthAnchor multiplier:0.8] ]];
    }
    return self;
}

- (void)showMessage:(FGMessage *)m {
    self.backgroundColor = [FGTheme background];
    self.contentView.backgroundColor = [FGTheme background];
    _bubble.backgroundColor = [FGTheme userBubble];
    _label.textColor = [FGTheme text];
    _label.text = m.text;
    _bubble.hidden = (m.text.length == 0);
    for (UIView *v in _photos.arrangedSubviews) { [_photos removeArrangedSubview:v]; [v removeFromSuperview]; }
    for (NSString *f in m.imageFiles) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:[[FGStore shared] imageForFile:f]];
        iv.contentMode = UIViewContentModeScaleAspectFill;
        iv.clipsToBounds = YES; iv.layer.cornerRadius = 14;
        iv.backgroundColor = [FGTheme userBubble];
        CGFloat side = m.imageFiles.count == 1 ? 150 : 90;
        [iv.widthAnchor constraintEqualToConstant:side].active = YES;
        [iv.heightAnchor constraintEqualToConstant:side].active = YES;
        [_photos addArrangedSubview:iv];
    }
    _photos.hidden = (m.imageFiles.count == 0);
}
@end

#pragma mark - Assistant message (plain text, full width, like modern chat apps)

@implementation FGAssistantCell {
    UITextView *_textView;
    UILabel *_footer;
    UIImageView *_logo;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _logo = [[UIImageView alloc] initWithImage:[FGTheme logoOfSize:22]];
        _logo.translatesAutoresizingMaskIntoConstraints = NO;

        _textView = [UITextView new];
        _textView.editable = NO; _textView.scrollEnabled = NO; _textView.selectable = YES;
        _textView.dataDetectorTypes = UIDataDetectorTypeLink;
        _textView.textContainerInset = UIEdgeInsetsZero;
        _textView.textContainer.lineFragmentPadding = 0;
        _textView.backgroundColor = [UIColor clearColor];
        _textView.translatesAutoresizingMaskIntoConstraints = NO;

        _footer = [UILabel new];
        _footer.font = [UIFont systemFontOfSize:11];
        _footer.translatesAutoresizingMaskIntoConstraints = NO;

        [self.contentView addSubview:_logo];
        [self.contentView addSubview:_textView];
        [self.contentView addSubview:_footer];
        [NSLayoutConstraint activateConstraints:@[
            [_logo.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10],
            [_logo.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
            [_logo.widthAnchor constraintEqualToConstant:22], [_logo.heightAnchor constraintEqualToConstant:22],
            [_textView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10],
            [_textView.leadingAnchor constraintEqualToAnchor:_logo.trailingAnchor constant:10],
            [_textView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-14],
            [_footer.topAnchor constraintEqualToAnchor:_textView.bottomAnchor constant:6],
            [_footer.leadingAnchor constraintEqualToAnchor:_textView.leadingAnchor],
            [_footer.trailingAnchor constraintEqualToAnchor:_textView.trailingAnchor],
            [_footer.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-10] ]];
    }
    return self;
}

- (UITextView *)textView { return _textView; }

- (void)showMessage:(FGMessage *)m thinking:(BOOL)thinking {
    self.backgroundColor = [FGTheme background];
    self.contentView.backgroundColor = [FGTheme background];
    _logo.tintColor = [FGTheme text];
    _textView.linkTextAttributes = @{ NSForegroundColorAttributeName: [UIColor colorWithRed:0.2 green:0.5 blue:1 alpha:1] };
    if (thinking && m.text.length == 0) {
        _textView.attributedText = [[NSAttributedString alloc] initWithString:@"Thinking…" attributes:@{
            NSFontAttributeName: [UIFont italicSystemFontOfSize:kFont], NSForegroundColorAttributeName: [FGTheme secondaryText] }];
    } else if (m.isError) {
        _textView.attributedText = [[NSAttributedString alloc] initWithString:m.text ?: @"" attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:kFont - 1], NSForegroundColorAttributeName: [FGTheme errorText] }];
    } else {
        _textView.attributedText = FGRenderMarkdown(m.text, [FGTheme text], [FGTheme codeBackground], kFont);
    }
    _footer.textColor = [FGTheme secondaryText];
    _footer.text = m.via.length ? (thinking ? [@"Trying " stringByAppendingString:m.via] : m.via) : @" ";
}
@end

#pragma mark - Composer (+ button, growing text box, send/stop)

@implementation FGComposerView {
    UITextView *_textView;
    UILabel *_placeholder;
    UIButton *_plus;
    UIButton *_send;
    UIView *_box;
    UIScrollView *_attachScroll;
    UIStackView *_attachStack;
    NSMutableArray<UIImage *> *_attachments;
    NSLayoutConstraint *_textHeight;
    NSLayoutConstraint *_attachHeight;
    UIView *_topLine;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _attachments = [NSMutableArray array];

        _topLine = [UIView new];
        _topLine.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_topLine];

        _attachScroll = [UIScrollView new];
        _attachScroll.showsHorizontalScrollIndicator = NO;
        _attachScroll.translatesAutoresizingMaskIntoConstraints = NO;
        _attachStack = [UIStackView new];
        _attachStack.axis = UILayoutConstraintAxisHorizontal; _attachStack.spacing = 8;
        _attachStack.translatesAutoresizingMaskIntoConstraints = NO;
        [_attachScroll addSubview:_attachStack];
        [self addSubview:_attachScroll];

        _plus = [UIButton buttonWithType:UIButtonTypeSystem];
        [_plus setImage:[FGTheme iconPlus] forState:UIControlStateNormal];
        _plus.layer.cornerRadius = 18; _plus.layer.borderWidth = 1;
        _plus.translatesAutoresizingMaskIntoConstraints = NO;
        [_plus addTarget:self action:@selector(plusTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_plus];

        _box = [UIView new];
        _box.layer.cornerRadius = 20; _box.layer.borderWidth = 1;
        _box.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_box];

        _textView = [UITextView new];
        _textView.font = [UIFont systemFontOfSize:kFont];
        _textView.backgroundColor = [UIColor clearColor];
        _textView.textContainerInset = UIEdgeInsetsMake(8, 2, 8, 2);
        _textView.scrollEnabled = NO;
        _textView.delegate = self;
        _textView.translatesAutoresizingMaskIntoConstraints = NO;
        [_box addSubview:_textView];

        _placeholder = [UILabel new];
        _placeholder.text = @"Message 5sGPT";
        _placeholder.font = [UIFont systemFontOfSize:kFont];
        _placeholder.translatesAutoresizingMaskIntoConstraints = NO;
        [_box addSubview:_placeholder];

        _send = [UIButton buttonWithType:UIButtonTypeCustom];
        _send.layer.cornerRadius = 15;
        _send.translatesAutoresizingMaskIntoConstraints = NO;
        [_send addTarget:self action:@selector(sendTapped) forControlEvents:UIControlEventTouchUpInside];
        [_box addSubview:_send];

        _textHeight = [_textView.heightAnchor constraintEqualToConstant:36];
        _attachHeight = [_attachScroll.heightAnchor constraintEqualToConstant:0];
        [NSLayoutConstraint activateConstraints:@[
            [_topLine.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_topLine.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_topLine.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_topLine.heightAnchor constraintEqualToConstant:0.5],

            [_attachScroll.topAnchor constraintEqualToAnchor:self.topAnchor constant:6],
            [_attachScroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
            [_attachScroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            _attachHeight,
            [_attachStack.topAnchor constraintEqualToAnchor:_attachScroll.topAnchor],
            [_attachStack.bottomAnchor constraintEqualToAnchor:_attachScroll.bottomAnchor],
            [_attachStack.leadingAnchor constraintEqualToAnchor:_attachScroll.leadingAnchor],
            [_attachStack.trailingAnchor constraintEqualToAnchor:_attachScroll.trailingAnchor],
            [_attachStack.heightAnchor constraintEqualToAnchor:_attachScroll.heightAnchor],

            [_box.topAnchor constraintEqualToAnchor:_attachScroll.bottomAnchor constant:6],
            [_box.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
            [_box.leadingAnchor constraintEqualToAnchor:_plus.trailingAnchor constant:8],
            [_box.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],

            [_plus.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10],
            [_plus.bottomAnchor constraintEqualToAnchor:_box.bottomAnchor constant:-2],
            [_plus.widthAnchor constraintEqualToConstant:36], [_plus.heightAnchor constraintEqualToConstant:36],

            [_textView.topAnchor constraintEqualToAnchor:_box.topAnchor constant:2],
            [_textView.bottomAnchor constraintEqualToAnchor:_box.bottomAnchor constant:-2],
            [_textView.leadingAnchor constraintEqualToAnchor:_box.leadingAnchor constant:10],
            [_textView.trailingAnchor constraintEqualToAnchor:_send.leadingAnchor constant:-6],
            _textHeight,

            [_placeholder.leadingAnchor constraintEqualToAnchor:_textView.leadingAnchor constant:6],
            [_placeholder.centerYAnchor constraintEqualToAnchor:_textView.centerYAnchor],

            [_send.trailingAnchor constraintEqualToAnchor:_box.trailingAnchor constant:-5],
            [_send.bottomAnchor constraintEqualToAnchor:_box.bottomAnchor constant:-5],
            [_send.widthAnchor constraintEqualToConstant:30], [_send.heightAnchor constraintEqualToConstant:30] ]];
        [self applyTheme];
        [self updateSend];
    }
    return self;
}

- (UITextView *)textView { return _textView; }
- (NSArray<UIImage *> *)attachments { return [_attachments copy]; }

- (void)applyTheme {
    self.backgroundColor = [FGTheme background];
    _topLine.backgroundColor = [UIColor clearColor];
    _box.backgroundColor = [FGTheme composerBackground];
    _box.layer.borderColor = [FGTheme border].CGColor;
    _plus.layer.borderColor = [FGTheme border].CGColor;
    _plus.tintColor = [FGTheme text];
    _textView.textColor = [FGTheme text];
    _textView.keyboardAppearance = [FGTheme dark] ? UIKeyboardAppearanceDark : UIKeyboardAppearanceDefault;
    _placeholder.textColor = [FGTheme secondaryText];
    [self updateSend];
}

- (BOOL)hasContent {
    NSString *t = [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return t.length > 0 || _attachments.count > 0;
}

- (void)updateSend {
    UIImage *icon = self.generating ? [FGTheme iconStop] : [FGTheme iconArrowUp];
    [_send setImage:icon forState:UIControlStateNormal];
    BOOL enabled = self.generating || [self hasContent];
    _send.backgroundColor = enabled ? [FGTheme accent] : [FGTheme border];
    _send.tintColor = [FGTheme accentContent];
    _send.enabled = enabled;
    _placeholder.hidden = _textView.text.length > 0;
}

- (void)setGenerating:(BOOL)generating { _generating = generating; [self updateSend]; }

- (void)textViewDidChange:(UITextView *)textView {
    CGFloat width = textView.bounds.size.width > 0 ? textView.bounds.size.width : 200;
    CGFloat h = [textView sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height;
    CGFloat clamped = MAX(36, MIN(120, h));
    textView.scrollEnabled = h > 120;
    if (fabs(_textHeight.constant - clamped) > 0.5) {
        _textHeight.constant = clamped;
        [self.delegate composerHeightChanged:self];
    }
    [self updateSend];
}

- (void)plusTapped { [self.delegate composerTappedPlus:self]; }
- (void)sendTapped {
    if (self.generating) [self.delegate composerTappedStop:self];
    else if ([self hasContent]) [self.delegate composerTappedSend:self];
}

- (void)rebuildAttachments {
    for (UIView *v in _attachStack.arrangedSubviews) { [_attachStack removeArrangedSubview:v]; [v removeFromSuperview]; }
    for (NSUInteger i = 0; i < _attachments.count; i++) {
        UIView *wrap = [UIView new];
        wrap.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageView *iv = [[UIImageView alloc] initWithImage:_attachments[i]];
        iv.contentMode = UIViewContentModeScaleAspectFill; iv.clipsToBounds = YES; iv.layer.cornerRadius = 10;
        iv.frame = CGRectMake(0, 4, 56, 56);
        [wrap addSubview:iv];
        UIButton *x = [UIButton buttonWithType:UIButtonTypeSystem];
        [x setImage:[FGTheme iconClose] forState:UIControlStateNormal];
        x.tintColor = [UIColor whiteColor];
        x.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
        x.layer.cornerRadius = 10;
        x.frame = CGRectMake(40, 0, 20, 20);
        x.tag = (NSInteger)i;
        [x addTarget:self action:@selector(removeAttachment:) forControlEvents:UIControlEventTouchUpInside];
        [wrap addSubview:x];
        [wrap.widthAnchor constraintEqualToConstant:62].active = YES;
        [_attachStack addArrangedSubview:wrap];
    }
    _attachHeight.constant = _attachments.count ? 62 : 0;
    [self updateSend];
    [self.delegate composerHeightChanged:self];
}

- (void)removeAttachment:(UIButton *)b {
    if (b.tag >= 0 && (NSUInteger)b.tag < _attachments.count) [_attachments removeObjectAtIndex:(NSUInteger)b.tag];
    [self rebuildAttachments];
}

- (void)addAttachment:(UIImage *)image {
    if (!image || _attachments.count >= 3) return;
    [_attachments addObject:image];
    [self rebuildAttachments];
}

- (void)clear {
    _textView.text = @"";
    [_attachments removeAllObjects];
    [self rebuildAttachments];
    [self textViewDidChange:_textView];
}
@end
