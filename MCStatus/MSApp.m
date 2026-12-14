#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import "MSModels.h"
#import "MSMinefort.h"

static UIColor *MSBg(void)    { return [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1]; }
static UIColor *MSCard(void)  { return [UIColor colorWithRed:0.12 green:0.12 blue:0.135 alpha:1]; }
static UIColor *MSText(void)  { return [UIColor colorWithWhite:0.95 alpha:1]; }
static UIColor *MSDim(void)   { return [UIColor colorWithWhite:0.6 alpha:1]; }

// Placeholder icon: rounded square with the server's first letter.
static UIImage *MSLetterIcon(NSString *name, CGFloat side) {
    NSString *letter = name.length ? [[name substringToIndex:1] uppercaseString] : @"?";
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [[UIColor colorWithRed:0.2 green:0.45 blue:0.28 alpha:1] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, side, side) cornerRadius:side * 0.22] fill];
        NSDictionary *a = @{ NSFontAttributeName: [UIFont boldSystemFontOfSize:side * 0.5], NSForegroundColorAttributeName: [UIColor whiteColor] };
        CGSize s = [letter sizeWithAttributes:a];
        [letter drawAtPoint:CGPointMake((side - s.width) / 2, (side - s.height) / 2) withAttributes:a];
    }];
}

static NSString *MSAgo(NSDate *d) {
    if (!d) return @"never";
    NSTimeInterval t = -[d timeIntervalSinceNow];
    if (t < 10) return @"just now";
    if (t < 60) return [NSString stringWithFormat:@"%.0fs ago", t];
    if (t < 3600) return [NSString stringWithFormat:@"%.0f min ago", floor(t / 60)];
    return [NSString stringWithFormat:@"%.0f h ago", floor(t / 3600)];
}

#pragma mark - Player-count chart

@interface MSChartView : UIView
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *points;
@end
@implementation MSChartView
- (void)drawRect:(CGRect)rect {
    CGRect r = CGRectInset(self.bounds, 8, 10);
    UIBezierPath *axis = [UIBezierPath bezierPath];
    [axis moveToPoint:CGPointMake(r.origin.x, CGRectGetMaxY(r))];
    [axis addLineToPoint:CGPointMake(CGRectGetMaxX(r), CGRectGetMaxY(r))];
    [[UIColor colorWithWhite:1 alpha:0.12] setStroke]; [axis stroke];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970], start = now - 86400;
    NSInteger maxCount = 1;
    for (NSArray *p in self.points) maxCount = MAX(maxCount, [p[1] integerValue]);
    if (self.points.count < 2) {
        NSString *msg = @"The graph fills in as you check (last 24 h)";
        NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:12], NSForegroundColorAttributeName: MSDim() };
        CGSize s = [msg sizeWithAttributes:a];
        [msg drawAtPoint:CGPointMake(CGRectGetMidX(r) - s.width / 2, CGRectGetMidY(r) - s.height / 2) withAttributes:a];
        return;
    }
    UIBezierPath *line = [UIBezierPath bezierPath];
    BOOL first = YES;
    for (NSArray *p in self.points) {
        CGFloat x = r.origin.x + (CGFloat)(([p[0] doubleValue] - start) / 86400.0) * r.size.width;
        CGFloat y = CGRectGetMaxY(r) - (CGFloat)[p[1] integerValue] / (CGFloat)maxCount * r.size.height;
        if (first) { [line moveToPoint:CGPointMake(x, y)]; first = NO; } else [line addLineToPoint:CGPointMake(x, y)];
    }
    line.lineWidth = 2; line.lineJoinStyle = kCGLineJoinRound;
    [MSStateColor(MSStateOnline) setStroke]; [line stroke];
    NSDictionary *a = @{ NSFontAttributeName: [UIFont systemFontOfSize:10], NSForegroundColorAttributeName: MSDim() };
    [[NSString stringWithFormat:@"max %ld", (long)maxCount] drawAtPoint:CGPointMake(r.origin.x, r.origin.y - 8) withAttributes:a];
    [@"24 h ago" drawAtPoint:CGPointMake(r.origin.x, CGRectGetMaxY(r) - 12) withAttributes:a];
    NSString *nowS = @"now"; CGSize ns = [nowS sizeWithAttributes:a];
    [nowS drawAtPoint:CGPointMake(CGRectGetMaxX(r) - ns.width, CGRectGetMaxY(r) - 12) withAttributes:a];
}
@end

#pragma mark - Server card cell

@interface MSServerCell : UITableViewCell
- (void)show:(MSServer *)s;
@end
@implementation MSServerCell {
    UIView *_card; UIImageView *_icon; UILabel *_name; UILabel *_addr; UILabel *_status; UIView *_dot;
    UILabel *_players; UILabel *_motd;
}
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)rid {
    if ((self = [super initWithStyle:style reuseIdentifier:rid])) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _card = [UIView new]; _card.backgroundColor = MSCard(); _card.layer.cornerRadius = 16;
        _icon = [UIImageView new]; _icon.layer.cornerRadius = 10; _icon.clipsToBounds = YES;
        _icon.layer.magnificationFilter = kCAFilterNearest; // keep pixel-art icons crisp
        _name = [UILabel new]; _name.font = [UIFont boldSystemFontOfSize:17]; _name.textColor = MSText();
        _addr = [UILabel new]; _addr.font = [UIFont systemFontOfSize:12]; _addr.textColor = MSDim();
        _dot = [UIView new]; _dot.layer.cornerRadius = 4;
        _status = [UILabel new]; _status.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _players = [UILabel new]; _players.font = [UIFont monospacedDigitSystemFontOfSize:22 weight:UIFontWeightBold]; _players.textColor = MSText();
        _players.textAlignment = NSTextAlignmentRight;
        _motd = [UILabel new]; _motd.numberOfLines = 2;
        for (UIView *v in @[_card, _icon, _name, _addr, _dot, _status, _players, _motd]) v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_card];
        for (UIView *v in @[_icon, _name, _addr, _dot, _status, _players, _motd]) [_card addSubview:v];
        [NSLayoutConstraint activateConstraints:@[
            [_card.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:6],
            [_card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-6],
            [_card.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
            [_card.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
            [_icon.topAnchor constraintEqualToAnchor:_card.topAnchor constant:14],
            [_icon.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:14],
            [_icon.widthAnchor constraintEqualToConstant:48], [_icon.heightAnchor constraintEqualToConstant:48],
            [_name.topAnchor constraintEqualToAnchor:_icon.topAnchor constant:1],
            [_name.leadingAnchor constraintEqualToAnchor:_icon.trailingAnchor constant:12],
            [_name.trailingAnchor constraintLessThanOrEqualToAnchor:_players.leadingAnchor constant:-6],
            [_addr.topAnchor constraintEqualToAnchor:_name.bottomAnchor constant:1],
            [_addr.leadingAnchor constraintEqualToAnchor:_name.leadingAnchor],
            [_addr.trailingAnchor constraintLessThanOrEqualToAnchor:_players.leadingAnchor constant:-6],
            [_dot.leadingAnchor constraintEqualToAnchor:_name.leadingAnchor],
            [_dot.centerYAnchor constraintEqualToAnchor:_status.centerYAnchor],
            [_dot.widthAnchor constraintEqualToConstant:8], [_dot.heightAnchor constraintEqualToConstant:8],
            [_status.topAnchor constraintEqualToAnchor:_addr.bottomAnchor constant:3],
            [_status.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:6],
            [_players.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-14],
            [_players.centerYAnchor constraintEqualToAnchor:_icon.centerYAnchor],
            [_motd.topAnchor constraintEqualToAnchor:_icon.bottomAnchor constant:10],
            [_motd.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:14],
            [_motd.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-14],
            [_motd.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-14] ]];
        [_players setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    return self;
}
- (void)show:(MSServer *)s {
    _icon.image = s.icon ?: MSLetterIcon(s.name, 96);
    _name.text = s.name;
    _addr.text = s.address;
    MSState st = s.checking && s.state == MSStateUnknown ? MSStateUnknown : s.state;
    _dot.backgroundColor = MSStateColor(st);
    _status.textColor = MSStateColor(st);
    _status.text = [NSString stringWithFormat:@"%@ · %@", MSStateText(st), MSAgo(s.checked)];
    _players.text = s.state == MSStateOnline ? [NSString stringWithFormat:@"%ld/%ld", (long)s.online, (long)s.max] : @"–";
    if (s.state == MSStateAsleep)
        _motd.attributedText = [[NSAttributedString alloc] initWithString:@"Sleeping on Minefort. Swipe left and tap Start (or open it) to wake it up." attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:13], NSForegroundColorAttributeName: MSDim() }];
    else if (s.state == MSStateOffline)
        _motd.attributedText = [[NSAttributedString alloc] initWithString:@"Nothing answered at this address." attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:13], NSForegroundColorAttributeName: MSDim() }];
    else if (s.state == MSStateError)
        _motd.attributedText = [[NSAttributedString alloc] initWithString:@"Couldn't reach the status services. Check your connection." attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:13], NSForegroundColorAttributeName: MSDim() }];
    else
        _motd.attributedText = MSRenderMOTD(s.motd ?: @"", 13, MSDim());
}
@end

#pragma mark - Detail screen

@interface MSDetailViewController : UITableViewController
@property (nonatomic, strong) MSServer *server;
- (void)minefortTapped:(NSInteger)row;
@end
@implementation MSDetailViewController {
    MSChartView *_chart;
    NSTimer *_timer;
    NSString *_startStatus;
}
- (BOOL)isMinefort { return [MSMinefort isMinefortAddress:self.server.address]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.server.name;
    self.tableView.backgroundColor = MSBg();
    self.tableView.separatorColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.refreshControl = [UIRefreshControl new];
    self.refreshControl.tintColor = MSDim();
    [self.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    _chart = [[MSChartView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 150)];
    _chart.backgroundColor = [UIColor clearColor];
    self.tableView.tableHeaderView = _chart;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(minefortChanged) name:MSMinefortChangedNotification object:nil];
    [self reloadAll];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)minefortChanged {
    if ([MSMinefort shared].signedIn && [_startStatus isEqualToString:@"Signing in…"]) _startStatus = @"Signed in";
    [self.tableView reloadData];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
    __weak MSDetailViewController *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:30 repeats:YES block:^(NSTimer *t) { [weakSelf refresh]; }];
}
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_timer invalidate]; _timer = nil; }
- (void)refresh {
    __weak MSDetailViewController *weakSelf = self;
    [MSChecker check:self.server completion:^(MSServer *s) {
        [[MSStore shared] save];
        [weakSelf.refreshControl endRefreshing];
        [weakSelf reloadAll];
    }];
}
- (void)reloadAll {
    _chart.points = [[MSStore shared] historyFor:self.server];
    [_chart setNeedsDisplay];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return [self isMinefort] ? 4 : 3; }
- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return @[@"Status", @"Players online", @"Server", @"Minefort"][(NSUInteger)s];
}
- (NSString *)tableView:(UITableView *)tv titleForFooterInSection:(NSInteger)s {
    if (s != 3) return nil;
    return [MSMinefort shared].signedIn ? @"Wakes a sleeping server and starts it. Can take a minute or two."
        : @"Sign in on Minefort's own login page to start and wake your servers from here. If that page gets stuck on \"Verifying your connection\", use \"Sign in using a computer\" instead. Your password goes only to Minefort.";
}
- (void)tableView:(UITableView *)tv willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section {
    if ([view isKindOfClass:[UITableViewHeaderFooterView class]]) ((UITableViewHeaderFooterView *)view).textLabel.textColor = MSDim();
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    if (s == 0) return 3;
    if (s == 1) return MAX(1, (NSInteger)self.server.players.count);
    if (s == 3) return 2;
    return 4;
}
- (UITableViewCell *)plainCell {
    UITableViewCell *c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    c.backgroundColor = MSCard(); c.textLabel.textColor = MSText(); c.detailTextLabel.textColor = MSDim();
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    return c;
}
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    MSServer *s = self.server;
    UITableViewCell *c = [self plainCell];
    if (ip.section == 0) {
        if (ip.row == 0) { c.textLabel.text = @"State"; c.detailTextLabel.text = MSStateText(s.state); c.detailTextLabel.textColor = MSStateColor(s.state); }
        if (ip.row == 1) { c.textLabel.text = @"Players"; c.detailTextLabel.text = s.state == MSStateOnline ? [NSString stringWithFormat:@"%ld of %ld", (long)s.online, (long)s.max] : @"–"; }
        if (ip.row == 2) { c.textLabel.text = @"Last checked"; c.detailTextLabel.text = MSAgo(s.checked); }
    } else if (ip.section == 1) {
        if (s.players.count == 0) {
            c.textLabel.text = s.state == MSStateOnline && s.online > 0 ? @"The server hides player names" : @"Nobody right now";
            c.textLabel.textColor = MSDim();
        } else {
            MSPlayer *p = s.players[(NSUInteger)ip.row];
            c.textLabel.text = p.name;
            static NSCache *heads; static dispatch_once_t once;
            dispatch_once(&once, ^{ heads = [NSCache new]; });
            UIImage *cached = [heads objectForKey:p.name];
            c.imageView.image = cached ?: MSLetterIcon(p.name, 28);
            if (cached) return c;
            // Real skin head from mc-heads.net (loaded in the background).
            NSString *url = [NSString stringWithFormat:@"https://mc-heads.net/avatar/%@/56", p.uuid.length ? p.uuid : p.name];
            __weak UITableViewCell *weakCell = c;
            [[[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:[url stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]]] completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                UIImage *img = d ? [UIImage imageWithData:d scale:2] : nil;
                if (img) dispatch_async(dispatch_get_main_queue(), ^{ [heads setObject:img forKey:p.name]; weakCell.imageView.image = img; [weakCell setNeedsLayout]; });
            }] resume];
        }
    } else if (ip.section == 3) {
        BOOL signedIn = [MSMinefort shared].signedIn;
        c.selectionStyle = UITableViewCellSelectionStyleDefault;
        c.textLabel.textColor = MSStateColor(MSStateOnline);
        if (ip.row == 0) {
            c.textLabel.text = signedIn ? (s.state == MSStateOnline ? @"Server is running" : @"Start / wake up server") : @"Sign in with Minefort";
            c.detailTextLabel.text = _startStatus;
            if ([MSMinefort shared].busy) {
                UIActivityIndicatorView *spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
                [spin startAnimating]; c.accessoryView = spin;
            }
            if (signedIn && s.state == MSStateOnline && ![MSMinefort shared].busy) c.textLabel.textColor = MSDim();
        } else {
            c.textLabel.text = signedIn ? @"Sign out of Minefort" : @"Sign in using a computer";
            c.textLabel.textColor = signedIn ? MSStateColor(MSStateOffline) : MSStateColor(MSStateOnline);
        }
    } else {
        NSArray *titles = @[@"Address", @"Version", @"Copy address", @"Open Minefort"];
        c.textLabel.text = titles[(NSUInteger)ip.row];
        if (ip.row == 0) c.detailTextLabel.text = s.address;
        if (ip.row == 1) c.detailTextLabel.text = s.version.length ? s.version : @"–";
        if (ip.row >= 2) { c.textLabel.textColor = MSStateColor(MSStateOnline); c.selectionStyle = UITableViewCellSelectionStyleDefault; }
    }
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.section == 3) { [self minefortTapped:ip.row]; return; }
    if (ip.section != 2) return;
    if (ip.row == 2) [UIPasteboard generalPasteboard].string = self.server.address;
    if (ip.row == 3) [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://minefort.com/servers"] options:@{} completionHandler:nil];
}

- (void)minefortTapped:(NSInteger)row {
    MSMinefort *mf = [MSMinefort shared];
    if (mf.busy) return;
    if (row == 1) {
        if (mf.signedIn) { [mf signOut]; _startStatus = nil; [self.tableView reloadData]; }
        else [self showComputerSignIn];
        return;
    }
    if (!mf.signedIn) { [self askForLogin]; return; }
    if (self.server.state == MSStateOnline) return;
    [self startServer];
}

- (void)startServer {
    __weak MSDetailViewController *weakSelf = self;
    _startStatus = @"Starting…";
    [self.tableView reloadData];
    [[MSMinefort shared] startServer:self.server progress:^(NSString *step) {
        MSDetailViewController *me = weakSelf;
        if (!me) return;
        me->_startStatus = step;
        [me.tableView reloadData];
    } completion:^(NSString *error) {
        MSDetailViewController *me = weakSelf;
        if (!me) return;
        me->_startStatus = error ? @"Didn't start" : @"Online!";
        [me refresh];
        if (error) {
            UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Couldn't start the server" message:error preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [me presentViewController:a animated:YES completion:nil];
        }
    }];
}

- (void)showComputerSignIn {
    NSString *link = [MSMinefort computerSignInLink];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Sign in using a computer"
        message:[NSString stringWithFormat:@"1. On your computer, open:\n%@\n\n2. Sign in with Minefort there.\n\n3. Point this iPhone's Camera at the QR code it shows and tap the banner. MC Status opens and finishes signing in.", [link stringByReplacingOccurrencesOfString:@"https://" withString:@""]]
        preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Copy link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { [UIPasteboard generalPasteboard].string = link; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)askForLogin {
    __weak MSDetailViewController *weakSelf = self;
    _startStatus = @"Signing in…";
    [self.tableView reloadData];
    [[MSMinefort shared] signIn:^(NSString *error) {
        MSDetailViewController *me = weakSelf;
        if (!me) return;
        me->_startStatus = error ? @"Not signed in" : @"Signed in";
        [me.tableView reloadData];
        if (error) {
            if ([error hasPrefix:@"Sign-in was cancelled"]) return;
            UIAlertController *e = [UIAlertController alertControllerWithTitle:@"Sign-in failed" message:error preferredStyle:UIAlertControllerStyleAlert];
            [e addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
            [me presentViewController:e animated:YES completion:nil];
        } else if (me.server.state != MSStateOnline) {
            [me startServer];
        }
    }];
}
@end

#pragma mark - Server list

@interface MSListViewController : UITableViewController
@end
@implementation MSListViewController {
    NSTimer *_timer;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"MC Status";
    self.tableView.backgroundColor = MSBg();
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.estimatedRowHeight = 130;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    [self.tableView registerClass:[MSServerCell class] forCellReuseIdentifier:@"s"];
    self.refreshControl = [UIRefreshControl new];
    self.refreshControl.tintColor = MSDim();
    [self.refreshControl addTarget:self action:@selector(refreshAll) forControlEvents:UIControlEventValueChanged];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addServer)];
    self.navigationItem.leftBarButtonItem = self.editButtonItem;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
    [self refreshAll];
    __weak MSListViewController *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *t) { [weakSelf refreshAll]; }];
}
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [_timer invalidate]; _timer = nil; }
- (void)refreshAll {
    NSArray *servers = [[MSStore shared].servers copy];
    __block NSUInteger left = servers.count;
    if (left == 0) { [self.refreshControl endRefreshing]; return; }
    __weak MSListViewController *weakSelf = self;
    for (MSServer *s in servers) {
        [MSChecker check:s completion:^(MSServer *done) {
            [weakSelf.tableView reloadData];
            if (--left == 0) { [[MSStore shared] save]; [weakSelf.refreshControl endRefreshing]; }
        }];
    }
}
- (void)addServer {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Add server" message:@"Any Java server works, e.g. yourserver.minefort.com" preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"Name"; }];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Address"; tf.keyboardType = UIKeyboardTypeURL;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakA = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction *act) {
        NSString *name = weakA.textFields[0].text, *addr = weakA.textFields[1].text;
        if ([addr stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length < 3) return;
        [[MSStore shared] addServerNamed:name address:addr];
        [self.tableView reloadData];
        [self refreshAll];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return (NSInteger)[MSStore shared].servers.count; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    MSServerCell *c = [tv dequeueReusableCellWithIdentifier:@"s" forIndexPath:ip];
    [c show:[MSStore shared].servers[(NSUInteger)ip.row]];
    return c;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    MSDetailViewController *d = [[MSDetailViewController alloc] initWithStyle:UITableViewStyleGrouped];
    d.server = [MSStore shared].servers[(NSUInteger)ip.row];
    [self.navigationController pushViewController:d animated:YES];
}
- (BOOL)tableView:(UITableView *)tv canMoveRowAtIndexPath:(NSIndexPath *)ip { return YES; }
- (void)tableView:(UITableView *)tv moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSMutableArray *list = [MSStore shared].servers;
    MSServer *s = list[(NSUInteger)from.row];
    [list removeObjectAtIndex:(NSUInteger)from.row];
    [list insertObject:s atIndex:(NSUInteger)to.row];
    [[MSStore shared] save];
}
- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete) return;
    [[MSStore shared] removeServer:[MSStore shared].servers[(NSUInteger)ip.row]];
    [tv deleteRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationAutomatic];
}
- (NSArray<UITableViewRowAction *> *)tableView:(UITableView *)tv editActionsForRowAtIndexPath:(NSIndexPath *)ip {
    MSServer *s = [MSStore shared].servers[(NSUInteger)ip.row];
    UITableViewRowAction *del = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleDestructive title:@"Delete" handler:^(UITableViewRowAction *a, NSIndexPath *p) {
        [[MSStore shared] removeServer:s];
        [tv deleteRowsAtIndexPaths:@[p] withRowAnimation:UITableViewRowAnimationAutomatic];
    }];
    UITableViewRowAction *bell = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:s.notify ? @"Alerts off" : @"Alert on join" handler:^(UITableViewRowAction *a, NSIndexPath *p) {
        s.notify = !s.notify;
        [[MSStore shared] save];
        if (s.notify) [[UNUserNotificationCenter currentNotificationCenter] requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound) completionHandler:^(BOOL g, NSError *e) {}];
        [tv setEditing:NO animated:YES];
    }];
    bell.backgroundColor = [UIColor colorWithRed:0.2 green:0.55 blue:0.3 alpha:1];
    if ([MSMinefort isMinefortAddress:s.address] && s.state != MSStateOnline) {
        __weak MSListViewController *weakSelf = self;
        UITableViewRowAction *start = [UITableViewRowAction rowActionWithStyle:UITableViewRowActionStyleNormal title:@"Start" handler:^(UITableViewRowAction *a, NSIndexPath *p) {
            [tv setEditing:NO animated:YES];
            MSDetailViewController *d = [[MSDetailViewController alloc] initWithStyle:UITableViewStyleGrouped];
            d.server = s;
            [weakSelf.navigationController pushViewController:d animated:YES];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [d minefortTapped:0]; });
        }];
        start.backgroundColor = [UIColor colorWithRed:1 green:0.6 blue:0.1 alpha:1];
        return @[del, bell, start];
    }
    return @[del, bell];
}
@end

#pragma mark - App delegate (+ background checks for "someone joined" alerts)

@interface MSAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation MSAppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[MSListViewController new]];
    nav.navigationBar.barStyle = UIBarStyleBlack;
    nav.navigationBar.translucent = NO;
    nav.navigationBar.barTintColor = MSBg();
    nav.navigationBar.tintColor = MSStateColor(MSStateOnline);
    nav.navigationBar.prefersLargeTitles = YES;
    nav.navigationBar.largeTitleTextAttributes = @{ NSForegroundColorAttributeName: MSText() };
    nav.navigationBar.titleTextAttributes = @{ NSForegroundColorAttributeName: MSText() };
    self.window.rootViewController = nav;
    self.window.backgroundColor = MSBg();
    [self.window makeKeyAndVisible];
    [app setMinimumBackgroundFetchInterval:UIApplicationBackgroundFetchIntervalMinimum];
    return YES;
}

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
    __weak MSAppDelegate *weakSelf = self;
    return [[MSMinefort shared] handleURL:url completion:^(NSString *error) {
        UIViewController *top = weakSelf.window.rootViewController;
        while (top.presentedViewController) top = top.presentedViewController;
        UIAlertController *a = [UIAlertController alertControllerWithTitle:error ? @"Sign-in failed" : @"Signed in to Minefort"
            message:error ?: @"Open a sleeping Minefort server and tap Start / wake up, or swipe it left and tap Start." preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [top presentViewController:a animated:YES completion:nil];
    }];
}

- (void)application:(UIApplication *)app performFetchWithCompletionHandler:(void (^)(UIBackgroundFetchResult))completion {
    NSMutableArray *watched = [NSMutableArray array];
    for (MSServer *s in [MSStore shared].servers) if (s.notify) [watched addObject:s];
    if (watched.count == 0) { completion(UIBackgroundFetchResultNoData); return; }
    __block NSUInteger left = watched.count;
    __block BOOL news = NO;
    for (MSServer *s in watched) {
        NSSet *before = [NSSet setWithArray:[s.lastPlayerNames ?: @"" componentsSeparatedByString:@","]];
        [MSChecker check:s completion:^(MSServer *done) {
            NSMutableArray *names = [NSMutableArray array];
            for (MSPlayer *p in done.players) if (p.name.length) [names addObject:p.name];
            NSMutableArray *joined = [NSMutableArray array];
            for (NSString *n in names) if (![before containsObject:n]) [joined addObject:n];
            if (joined.count) {
                news = YES;
                UNMutableNotificationContent *c = [UNMutableNotificationContent new];
                c.title = done.name;
                c.body = [NSString stringWithFormat:@"%@ joined (%ld online)", [joined componentsJoinedByString:@", "], (long)done.online];
                c.sound = [UNNotificationSound defaultSound];
                [[UNUserNotificationCenter currentNotificationCenter] addNotificationRequest:
                    [UNNotificationRequest requestWithIdentifier:[[NSUUID UUID] UUIDString] content:c trigger:nil] withCompletionHandler:nil];
            }
            done.lastPlayerNames = [names componentsJoinedByString:@","];
            if (--left == 0) { [[MSStore shared] save]; completion(news ? UIBackgroundFetchResultNewData : UIBackgroundFetchResultNoData); }
        }];
    }
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass([MSAppDelegate class])); }
}
