#import "FGAccounts.h"
#import "FGControllers.h"
#import "FGTheme.h"
#import "FGChatClient.h"

#pragma mark - Chats list (side menu)

@interface FGHistoryViewController () <UITableViewDataSource, UITableViewDelegate>
@end

@implementation FGHistoryViewController {
    UITableView *_table;
    UIButton *_newChat;
    UIButton *_settings;
    UILabel *_header;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _header = [UILabel new];
    _header.text = @"5sGPT";
    _header.font = [UIFont boldSystemFontOfSize:20];
    _header.translatesAutoresizingMaskIntoConstraints = NO;

    _newChat = [UIButton buttonWithType:UIButtonTypeSystem];
    [_newChat setTitle:@"  New chat" forState:UIControlStateNormal];
    [_newChat setImage:[FGTheme iconNewChat] forState:UIControlStateNormal];
    _newChat.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    _newChat.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    _newChat.translatesAutoresizingMaskIntoConstraints = NO;
    [_newChat addTarget:self action:@selector(newChat) forControlEvents:UIControlEventTouchUpInside];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self; _table.delegate = self;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = 44;
    _table.tableFooterView = [UIView new];
    _table.translatesAutoresizingMaskIntoConstraints = NO;

    _settings = [UIButton buttonWithType:UIButtonTypeSystem];
    [_settings setTitle:@"⚙︎  Settings" forState:UIControlStateNormal];
    _settings.titleLabel.font = [UIFont systemFontOfSize:16];
    _settings.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    _settings.translatesAutoresizingMaskIntoConstraints = NO;
    [_settings addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *v in @[_header, _newChat, _table, _settings]) [self.view addSubview:v];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_header.topAnchor constraintEqualToAnchor:safe.topAnchor constant:14],
        [_header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [_newChat.topAnchor constraintEqualToAnchor:_header.bottomAnchor constant:14],
        [_newChat.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_newChat.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_newChat.heightAnchor constraintEqualToConstant:40],
        [_table.topAnchor constraintEqualToAnchor:_newChat.bottomAnchor constant:8],
        [_table.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_table.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_table.bottomAnchor constraintEqualToAnchor:_settings.topAnchor constant:-6],
        [_settings.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:18],
        [_settings.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_settings.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
        [_settings.heightAnchor constraintEqualToConstant:40] ]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:FGThemeChangedNotification object:nil];
    [self applyTheme];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (void)applyTheme {
    self.view.backgroundColor = [FGTheme sidebarBackground];
    _table.backgroundColor = [FGTheme sidebarBackground];
    _header.textColor = [FGTheme text];
    _newChat.tintColor = [FGTheme text];
    [_newChat setTitleColor:[FGTheme text] forState:UIControlStateNormal];
    [_settings setTitleColor:[FGTheme text] forState:UIControlStateNormal];
    [_table reloadData];
}

- (void)reload { [_table reloadData]; }
- (void)newChat { [self.drawer.chat startNewChat]; }
- (void)openSettings { [self.drawer showSettings]; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[FGStore shared].conversations.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *c = [tableView dequeueReusableCellWithIdentifier:@"c"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
    FGConversation *conv = [FGStore shared].conversations[(NSUInteger)indexPath.row];
    c.textLabel.text = conv.title;
    c.textLabel.font = [UIFont systemFontOfSize:15];
    BOOL current = (conv == self.drawer.chat.conversation);
    c.textLabel.textColor = [FGTheme text];
    c.backgroundColor = current ? [FGTheme border] : [FGTheme sidebarBackground];
    UIView *sel = [UIView new]; sel.backgroundColor = [FGTheme border];
    c.selectedBackgroundView = sel;
    return c;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.drawer.chat openConversation:[FGStore shared].conversations[(NSUInteger)indexPath.row]];
    [self.drawer closeMenu];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete) return;
    FGConversation *conv = [FGStore shared].conversations[(NSUInteger)indexPath.row];
    BOOL wasOpen = (conv == self.drawer.chat.conversation);
    [[FGStore shared] remove:conv];
    [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    if (wasOpen) [self.drawer.chat startNewChat];
}
@end

#pragma mark - Drawer

@implementation FGDrawerController {
    FGChatViewController *_chat;
    UINavigationController *_chatNav;
    FGHistoryViewController *_history;
    UIView *_dim;
    BOOL _open;
}

- (FGChatViewController *)chat { return _chat; }
- (UINavigationController *)chatNav { return _chatNav; }

- (void)viewDidLoad {
    [super viewDidLoad];
    _history = [FGHistoryViewController new];
    _history.drawer = self;
    [self addChildViewController:_history];
    _history.view.frame = self.view.bounds;
    _history.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_history.view];
    [_history didMoveToParentViewController:self];

    _chat = [FGChatViewController new];
    _chat.drawer = self;
    _chatNav = [[UINavigationController alloc] initWithRootViewController:_chat];
    [self addChildViewController:_chatNav];
    _chatNav.view.frame = self.view.bounds;
    _chatNav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _chatNav.view.layer.shadowColor = [UIColor blackColor].CGColor;
    _chatNav.view.layer.shadowOpacity = 0.15;
    _chatNav.view.layer.shadowRadius = 8;
    [self.view addSubview:_chatNav.view];
    [_chatNav didMoveToParentViewController:self];

    _dim = [UIView new];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.0];
    _dim.hidden = YES;
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(closeMenu)]];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dimPanned:)];
    [_dim addGestureRecognizer:pan];
    [_chatNav.view addSubview:_dim];

    UIScreenEdgePanGestureRecognizer *edge = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(edgePanned:)];
    edge.edges = UIRectEdgeLeft;
    [_chatNav.view addGestureRecognizer:edge];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTheme) name:FGThemeChangedNotification object:nil];
    [self applyTheme];
}

- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }

- (CGFloat)menuWidth { return MIN(280, self.view.bounds.size.width - 40); }

- (void)applyTheme {
    UINavigationBar *bar = _chatNav.navigationBar;
    bar.barStyle = [FGTheme dark] ? UIBarStyleBlack : UIBarStyleDefault;
    bar.barTintColor = [FGTheme background];
    bar.translucent = NO;
    bar.shadowImage = [UIImage new];
    [bar setBackgroundImage:[UIImage new] forBarMetrics:UIBarMetricsDefault];
    bar.backgroundColor = [FGTheme background];
    bar.tintColor = [FGTheme text];
    bar.titleTextAttributes = @{ NSForegroundColorAttributeName: [FGTheme text],
                                 NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] };
    self.view.backgroundColor = [FGTheme sidebarBackground];
    [self setNeedsStatusBarAppearanceUpdate];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return [FGTheme dark] ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault;
}
- (UIViewController *)childViewControllerForStatusBarStyle { return nil; }

- (void)setOffset:(CGFloat)x animated:(BOOL)animated {
    CGFloat w = [self menuWidth];
    x = MAX(0, MIN(w, x));
    void (^apply)(void) = ^{
        CGRect f = self->_chatNav.view.frame; f.origin.x = x; self->_chatNav.view.frame = f;
        self->_dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25 * (x / w)];
    };
    _dim.frame = _chatNav.view.bounds;
    _dim.hidden = (x <= 0.5);
    [_chatNav.view bringSubviewToFront:_dim];
    if (animated) [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:apply completion:^(BOOL f) {
        self->_dim.hidden = (x <= 0.5);
    }];
    else apply();
}

- (void)openMenu {
    [_history reload];
    [self.view endEditing:YES];
    _open = YES;
    [self setOffset:[self menuWidth] animated:YES];
}

- (void)closeMenu {
    if (!_open && _chatNav.view.frame.origin.x <= 0.5) return;
    _open = NO;
    [self setOffset:0 animated:YES];
}

- (void)edgePanned:(UIScreenEdgePanGestureRecognizer *)g {
    CGFloat x = [g translationInView:self.view].x;
    if (g.state == UIGestureRecognizerStateBegan) { [_history reload]; [self.view endEditing:YES]; }
    if (g.state == UIGestureRecognizerStateChanged) [self setOffset:x animated:NO];
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        if (x > [self menuWidth] * 0.35 || [g velocityInView:self.view].x > 500) [self openMenu]; else [self closeMenu];
    }
}

- (void)dimPanned:(UIPanGestureRecognizer *)g {
    CGFloat x = [self menuWidth] + [g translationInView:self.view].x;
    if (g.state == UIGestureRecognizerStateChanged) [self setOffset:x animated:NO];
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        if (x < [self menuWidth] * 0.65 || [g velocityInView:self.view].x < -500) [self closeMenu]; else [self openMenu];
    }
}

- (void)showSettings {
    FGSettingsViewController *s = [[FGSettingsViewController alloc] initWithStyle:UITableViewStyleGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:s];
    nav.navigationBar.barStyle = [FGTheme dark] ? UIBarStyleBlack : UIBarStyleDefault;
    nav.navigationBar.tintColor = [FGTheme text];
    [self presentViewController:nav animated:YES completion:nil];
}
@end

#pragma mark - Settings

@implementation FGSettingsViewController {
    NSArray<FGEndpoint *> *_endpoints;
}

typedef NS_ENUM(NSInteger, FGSection) { FGSectionAccounts, FGSectionModel, FGSectionCustom, FGSectionLook, FGSectionData, FGSectionAbout, FGSectionCount };

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Settings";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    _endpoints = [[FGChatClient shared] allEndpoints];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accountsChanged) name:FGAccountsChangedNotification object:nil];
    [self applyTheme];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)accountsChanged {
    _endpoints = [[FGChatClient shared] allEndpoints];
    [self.tableView reloadData];
}

- (void)showAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)accountTapped:(NSString *)p {
    FGAccounts *acc = [FGAccounts shared];
    NSString *name = [acc nameFor:p];
    if ([acc connected:p]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:name
            message:[NSString stringWithFormat:@"Connected with your API key · %lu models.", (unsigned long)[acc modelCountFor:p]] preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Update model list" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            [acc refreshModels:p done:^(NSUInteger count, NSString *error) {
                [self showAlert:error ? @"Couldn't update" : @"Model list updated"
                        message:error ?: [NSString stringWithFormat:@"%lu %@ models.", (unsigned long)count, name]];
            }];
        }]];
        [a addAction:[UIAlertAction actionWithTitle:@"Sign out" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { [acc signOut:p]; }]];
        [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    NSString *link = [FGAccounts connectLink];
    NSString *site = [p isEqualToString:@"anthropic"] ? @"console.anthropic.com" : @"platform.openai.com";
    UIAlertController *a = [UIAlertController alertControllerWithTitle:[@"Sign in to " stringByAppendingString:name]
        message:[NSString stringWithFormat:@"1. On your computer, open:\n%@\n\n2. Pick %@, sign in at %@ and make an API key, then paste it on that page.\n\n3. Point this iPhone's Camera at the QR code and tap the banner. 5sGPT opens and connects.",
                 [link stringByReplacingOccurrencesOfString:@"https://" withString:@""], name, site]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Copy link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIPasteboard generalPasteboard].string = link; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)applyTheme {
    self.tableView.backgroundColor = [FGTheme dark] ? [UIColor colorWithWhite:0.07 alpha:1] : [UIColor groupTableViewBackgroundColor];
    self.navigationController.navigationBar.barStyle = [FGTheme dark] ? UIBarStyleBlack : UIBarStyleDefault;
    [self.tableView reloadData];
}

- (void)done { [self dismissViewControllerAnimated:YES completion:nil]; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return FGSectionCount; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case FGSectionAccounts: return @"Accounts";
        case FGSectionModel:  return @"Model";
        case FGSectionCustom: return @"Your own API (optional)";
        case FGSectionLook:   return @"Appearance";
        case FGSectionData:   return @"Data";
        default:              return @"About";
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == FGSectionAccounts) return @"Use Claude (Sonnet, Opus…) and OpenAI (GPT) models with your own API key: sign in on a computer, then scan a QR code. Claude Pro/Max and ChatGPT Plus logins only work in Anthropic's and OpenAI's own apps, so this uses API keys, billed per message. Your key stays on this phone.";
    if (section == FGSectionModel) return @"Auto tries free models in order and skips any that are busy, out of quota or broken. Photos always go to a model that can see images. No sign-in needed.";
    if (section == FGSectionCustom) return @"Any OpenAI-compatible service (for example a free Groq, Gemini or OpenRouter key). It's tried first; the free models stay as backup. Your key stays on this phone.";
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case FGSectionAccounts: return 2;
        case FGSectionModel:  return 1 + (NSInteger)_endpoints.count;
        case FGSectionCustom: return 4;
        case FGSectionLook:   return 1;
        case FGSectionData:   return 2;
        default:              return 2;
    }
}

- (UITableViewCell *)cellWithStyle:(UITableViewCellStyle)style {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:style reuseIdentifier:nil];
    c.backgroundColor = [FGTheme dark] ? [UIColor colorWithWhite:0.13 alpha:1] : [UIColor whiteColor];
    c.textLabel.textColor = [FGTheme text];
    c.detailTextLabel.textColor = [FGTheme secondaryText];
    c.tintColor = [FGTheme text];
    return c;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (ip.section == FGSectionAccounts) {
        NSString *p = ip.row == 0 ? @"anthropic" : @"openai";
        FGAccounts *acc = [FGAccounts shared];
        UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleValue1];
        c.textLabel.text = ip.row == 0 ? @"Claude" : @"OpenAI";
        c.detailTextLabel.text = [acc connected:p] ? [NSString stringWithFormat:@"Connected · %lu models", (unsigned long)[acc modelCountFor:p]] : @"Sign in";
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.section == FGSectionModel) {
        UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleSubtitle];
        NSString *pref = [ud stringForKey:@"preferredModel"] ?: @"";
        if (ip.row == 0) {
            c.textLabel.text = @"Auto (recommended)";
            c.accessoryType = pref.length == 0 ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        } else {
            FGEndpoint *e = _endpoints[(NSUInteger)ip.row - 1];
            c.textLabel.text = e.displayName ?: e.model;
            c.detailTextLabel.text = [NSString stringWithFormat:@"%@%@%@", e.provider, e.vision ? @" · sees photos" : @"", e.kind ? @" · your account" : @""];
            c.accessoryType = [pref isEqualToString:e.identifier] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        }
        return c;
    }
    if (ip.section == FGSectionCustom) {
        UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleValue1];
        if (ip.row == 3) {
            c.textLabel.text = @"Can see photos";
            UISwitch *sw = [UISwitch new];
            sw.on = [ud boolForKey:@"customVision"];
            [sw addTarget:self action:@selector(customVisionChanged:) forControlEvents:UIControlEventValueChanged];
            c.accessoryView = sw;
            c.selectionStyle = UITableViewCellSelectionStyleNone;
            return c;
        }
        NSArray *titles = @[@"Base URL", @"API key", @"Model"];
        NSArray *keys = @[@"customURL", @"customKey", @"customModel"];
        c.textLabel.text = titles[(NSUInteger)ip.row];
        NSString *v = [ud stringForKey:keys[(NSUInteger)ip.row]];
        if (ip.row == 1 && v.length) v = @"••••••";
        c.detailTextLabel.text = v.length ? v : @"Not set";
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return c;
    }
    if (ip.section == FGSectionLook) {
        UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleDefault];
        c.textLabel.text = @"Dark mode";
        UISwitch *sw = [UISwitch new];
        sw.on = [FGTheme dark];
        [sw addTarget:self action:@selector(darkChanged:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.selectionStyle = UITableViewCellSelectionStyleNone;
        return c;
    }
    if (ip.section == FGSectionData) {
        UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleDefault];
        c.textLabel.text = ip.row == 0 ? @"Update model list" : @"Delete all chats";
        c.textLabel.textColor = ip.row == 0 ? [FGTheme text] : [FGTheme errorText];
        return c;
    }
    UITableViewCell *c = [self cellWithStyle:UITableViewCellStyleValue1];
    if (ip.row == 0) {
        c.textLabel.text = @"5sGPT";
        c.detailTextLabel.text = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    } else {
        c.textLabel.text = @"Model list";
        NSDate *d = [FGChatClient shared].configDate;
        c.detailTextLabel.text = d ? [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle] : @"Built-in";
    }
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tableView deselectRowAtIndexPath:ip animated:YES];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (ip.section == FGSectionAccounts) { [self accountTapped:ip.row == 0 ? @"anthropic" : @"openai"]; return; }
    if (ip.section == FGSectionModel) {
        if (ip.row == 0) [ud removeObjectForKey:@"preferredModel"];
        else [ud setObject:_endpoints[(NSUInteger)ip.row - 1].identifier forKey:@"preferredModel"];
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:FGSectionModel] withRowAnimation:UITableViewRowAnimationNone];
    } else if (ip.section == FGSectionCustom && ip.row < 3) {
        NSArray *titles = @[@"Base URL", @"API key", @"Model"];
        NSArray *keys = @[@"customURL", @"customKey", @"customModel"];
        NSArray *hints = @[@"https://api.groq.com/openai/v1", @"key (leave empty if none)", @"model name"];
        NSString *key = keys[(NSUInteger)ip.row];
        UIAlertController *a = [UIAlertController alertControllerWithTitle:titles[(NSUInteger)ip.row] message:nil preferredStyle:UIAlertControllerStyleAlert];
        [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.text = [ud stringForKey:key];
            tf.placeholder = hints[(NSUInteger)ip.row];
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
            tf.keyboardType = ip.row == 0 ? UIKeyboardTypeURL : UIKeyboardTypeDefault;
            tf.secureTextEntry = (ip.row == 1);
        }];
        [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        __weak UIAlertController *weakA = a;
        [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
            NSString *v = [weakA.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (v.length) [ud setObject:v forKey:key]; else [ud removeObjectForKey:key];
            [tableView reloadSections:[NSIndexSet indexSetWithIndex:FGSectionCustom] withRowAnimation:UITableViewRowAnimationNone];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    } else if (ip.section == FGSectionData && ip.row == 0) {
        UITableViewCell *cell = [tableView cellForRowAtIndexPath:ip];
        cell.textLabel.text = @"Updating…";
        [[FGChatClient shared] refreshModelList:^(BOOL ok) {
            self->_endpoints = [[FGChatClient shared] allEndpoints];
            [tableView reloadData];
            UIAlertController *a = [UIAlertController alertControllerWithTitle:ok ? @"Model list updated" : @"Couldn't update"
                message:ok ? nil : @"Using the list you already have." preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:a animated:YES completion:nil];
        }];
    } else if (ip.section == FGSectionData && ip.row == 1) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Delete all chats?" message:@"This can't be undone." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *act) {
            [[FGStore shared] removeAll];
            FGDrawerController *drawer = (FGDrawerController *)self.presentingViewController;
            if ([drawer isKindOfClass:[FGDrawerController class]]) [drawer.chat startNewChat];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    }
}

- (void)customVisionChanged:(UISwitch *)sw { [[NSUserDefaults standardUserDefaults] setBool:sw.on forKey:@"customVision"]; }

- (void)darkChanged:(UISwitch *)sw {
    [FGTheme setDark:sw.on];
    [self applyTheme];
}
@end
