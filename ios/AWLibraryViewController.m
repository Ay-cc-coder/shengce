#import "AWLibraryViewController.h"
#import "AWLibraryDetailViewController.h"
#import "AWLibraryClient.h"
#import "AWComponents.h"
#import "AWConfig.h"
#import "AWPasswordStore.h"
#import "AWShared.h"
#import "AWTheme.h"

static NSString *AWLibraryDate(NSString *value) {
    if (![value isKindOfClass:NSString.class] || value.length == 0) return @"";
    static NSISO8601DateFormatter *fractional;
    static NSISO8601DateFormatter *plain;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fractional = [NSISO8601DateFormatter new];
        fractional.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
        plain = [NSISO8601DateFormatter new];
        plain.formatOptions = NSISO8601DateFormatWithInternetDateTime;
    });
    NSDate *date = [fractional dateFromString:value] ?: [plain dateFromString:value];
    return date ? AWShortTimeString(date.timeIntervalSince1970) : value;
}

@interface AWLibraryCell : UITableViewCell
@end

@implementation AWLibraryCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    return [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
}

@end

@interface AWLibraryViewController () <UITableViewDataSource, UITableViewDelegate>
@property(nonatomic, copy) NSString *baseURL;
@property(nonatomic, strong) AWLibraryClient *client;
@property(nonatomic, strong) UITableView *tableView;
@property(nonatomic, strong) UISegmentedControl *segment;
@property(nonatomic, strong) UILabel *emptyLabel;
@property(nonatomic, strong) UIView *loginView;
@property(nonatomic, strong) AWFieldView *passwordField;
@property(nonatomic, strong) UILabel *baseLabel;
@property(nonatomic, strong) UILabel *loginError;
@property(nonatomic, strong) UIActivityIndicatorView *spinner;
@property(nonatomic, strong) NSArray<NSDictionary *> *recordings;
@property(nonatomic, strong) NSArray<NSDictionary *> *actions;
@property(nonatomic, assign) BOOL authenticated;
@property(nonatomic, assign) BOOL loading;
@property(nonatomic, assign, readwrite) AWLibraryMode mode;
@property(nonatomic, copy) NSString *lastAutoLoginBaseURL;
@property(nonatomic, copy) NSString *libraryAddressError;
@property(nonatomic, assign) BOOL explicitBaseURL;
@property(nonatomic, assign) NSUInteger sessionGeneration;
@end

@implementation AWLibraryViewController

- (instancetype)initWithMode:(AWLibraryMode)mode {
    return [self initWithBaseURL:@"" mode:mode];
}

- (instancetype)initWithBaseURL:(NSString *)baseURL {
    return [self initWithBaseURL:baseURL mode:AWLibraryModeBoth];
}

- (instancetype)initWithBaseURL:(NSString *)baseURL mode:(AWLibraryMode)mode {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _baseURL = [baseURL copy] ?: @"";
        _explicitBaseURL = _baseURL.length > 0;
        _mode = mode;
        _recordings = @[];
        _actions = @[];
    }
    return self;
}

- (void)dealloc {
    [_client cancel];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [self modeTitle];
    self.view.backgroundColor = AWPaperColor();
    self.navigationItem.largeTitleDisplayMode = self.mode == AWLibraryModeBoth
        ? UINavigationItemLargeTitleDisplayModeNever
        : UINavigationItemLargeTitleDisplayModeAlways;
    self.client = [AWLibraryClient new];

    [self refreshLibraryBaseURL];
    [self buildTable];
    [self buildLogin];
    [self updateEmptyState];

    NSString *saved = [AWPasswordStore loadPasswordForAccount:@"library"];
    if (self.baseURL.length && saved.length) {
        self.lastAutoLoginBaseURL = self.baseURL;
        [self showLoadingState:YES];
        [self loginWithPassword:saved];
    } else {
        [self showLoginWithError:[self baseProblemMessage]];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    BOOL changed = [self refreshLibraryBaseURL];
    [self refreshBaseLabel];
    if (changed) {
        self.authenticated = NO;
        self.loading = NO;
        self.recordings = @[];
        self.actions = @[];
        [self showLoginWithError:[self baseProblemMessage]];
    }
    if (self.authenticated) {
        if (self.loginView.hidden) [self reloadData];
        return;
    }
    if (self.loading) return;
    NSString *saved = [AWPasswordStore loadPasswordForAccount:@"library"];
    if (self.baseURL.length && saved.length &&
        ![self.baseURL isEqualToString:self.lastAutoLoginBaseURL ?: @""]) {
        self.lastAutoLoginBaseURL = self.baseURL;
        [self showLoadingState:YES];
        [self loginWithPassword:saved];
        return;
    }
    if (!self.loginView.hidden && self.baseURL.length == 0) {
        self.loginError.text = [self baseProblemMessage];
        self.loginError.hidden = NO;
    }
}

- (NSString *)modeTitle {
    switch (self.mode) {
        case AWLibraryModeRecordings: return @"录音";
        case AWLibraryModeActions: return @"待办";
        default: return @"服务器资料库";
    }
}

- (BOOL)isShowingActions {
    if (self.mode == AWLibraryModeActions) return YES;
    if (self.mode == AWLibraryModeRecordings) return NO;
    return self.segment.selectedSegmentIndex == 1;
}

- (NSString *)missingLibraryAddressMessage {
    return @"请先在「设置」的「声册资料库」中填写资料库地址。";
}

- (NSString *)baseProblemMessage {
    if (self.libraryAddressError.length) return self.libraryAddressError;
    if (self.baseURL.length == 0) return [self missingLibraryAddressMessage];
    return nil;
}

- (BOOL)refreshLibraryBaseURL {
    if (self.explicitBaseURL) return NO;
    AWConfig *config = [AWConfig loadLocal];
    NSString *raw = [(config.webUIURL ?: @"") stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSString *next = @"";
    NSString *addressError = nil;
    if (raw.length) {
        NSString *error = nil;
        NSURL *url = AWWebUIURLFromString(raw, &error);
        if (url) next = url.absoluteString;
        else addressError = error ?: @"资料库地址格式不正确";
    }
    self.libraryAddressError = addressError;
    BOOL changed = ![(self.baseURL ?: @"") isEqualToString:next];
    if (changed) {
        self.baseURL = next;
        self.lastAutoLoginBaseURL = @"";
        self.sessionGeneration += 1;
    }
    return changed;
}

- (void)refreshBaseLabel {
    self.baseLabel.text = self.baseURL.length ? self.baseURL : @"尚未填写资料库地址";
}

- (void)buildTable {
    self.segment = [[UISegmentedControl alloc] initWithItems:@[ @"录音", @"待办" ]];
    self.segment.selectedSegmentIndex = self.mode == AWLibraryModeActions ? 1 : 0;
    self.segment.translatesAutoresizingMaskIntoConstraints = NO;
    [self.segment addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged];

    UIView *header = nil;
    if (self.mode == AWLibraryModeBoth) {
        header = [UIView new];
        header.frame = CGRectMake(0, 0, self.view.bounds.size.width, 54);
        header.backgroundColor = AWPaperColor();
        [header addSubview:self.segment];
        [NSLayoutConstraint activateConstraints:@[
            [self.segment.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
            [self.segment.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
            [self.segment.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        ]];
    }

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = AWPaperColor();
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor = AWRuleColor();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 72;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.tableHeaderView = header ?: [self tableHintHeader];
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 24, 0);
    [self.tableView registerClass:AWLibraryCell.class forCellReuseIdentifier:@"LibraryCell"];
    UIRefreshControl *refresh = [UIRefreshControl new];
    refresh.tintColor = AWAmberColor();
    [refresh addTarget:self action:@selector(reloadData) forControlEvents:UIControlEventValueChanged];
    self.tableView.refreshControl = refresh;
    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.emptyLabel = [UILabel new];
    self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.emptyLabel.font = AWFont(UIFontTextStyleSubheadline, UIFontWeightRegular);
    self.emptyLabel.textColor = AWMutedColor();
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    [self.view addSubview:self.emptyLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.emptyLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:40],
        [self.emptyLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-40],
        [self.emptyLabel.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-30],
    ]];
}

- (UIView *)tableHintHeader {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 60)];
    container.backgroundColor = AWPaperColor();
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, 6, MAX(0, self.view.bounds.size.width - 40), 48)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.font = AWFont(UIFontTextStyleCaption1, UIFontWeightRegular);
    label.textColor = AWMutedColor();
    label.numberOfLines = 2;
    label.text = self.mode == AWLibraryModeActions
        ? @"待办由你在录音对话里手动添加，系统不会自动生成。"
        : @"服务器上的录音；点按一条可查看转写、摘要和待办。";
    [container addSubview:label];
    return container;
}

- (void)buildLogin {
    self.loginView = [UIView new];
    self.loginView.translatesAutoresizingMaskIntoConstraints = NO;
    self.loginView.backgroundColor = AWPaperColor();
    [self.view addSubview:self.loginView];
    [NSLayoutConstraint activateConstraints:@[
        [self.loginView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.loginView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.loginView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.loginView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    UIImageView *icon = [[UIImageView alloc] initWithImage:AWIcon(@"waveform", 34, UIFontWeightSemibold)];
    icon.tintColor = AWAmberColor();
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [icon.widthAnchor constraintEqualToConstant:40].active = YES;
    [icon.heightAnchor constraintEqualToConstant:40].active = YES;
    UILabel *title = [UILabel new];
    title.text = @"连接声册资料库";
    title.font = AWFont(UIFontTextStyleTitle3, UIFontWeightSemibold);
    title.textColor = AWInkColor();
    title.textAlignment = NSTextAlignmentCenter;
    self.baseLabel = [UILabel new];
    self.baseLabel.font = AWFont(UIFontTextStyleCaption1, UIFontWeightRegular);
    self.baseLabel.textColor = AWMutedColor();
    self.baseLabel.textAlignment = NSTextAlignmentCenter;
    self.baseLabel.numberOfLines = 2;
    self.baseLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self refreshBaseLabel];
    self.passwordField = [[AWFieldView alloc] initWithTitle:@"声册管理员密码"
                                                 placeholder:@"WebUI 登录密码"
                                                      secure:YES
                                                keyboardType:UIKeyboardTypeDefault];
    self.passwordField.textField.returnKeyType = UIReturnKeyGo;
    [self.passwordField setHintText:@"只用于读取这个声册资料库里的录音、转写和待办，不会用于 WebDAV 上传；可点「粘贴」从剪贴板填入。"];
    self.loginError = [UILabel new];
    self.loginError.font = AWFont(UIFontTextStyleCaption1, UIFontWeightRegular);
    self.loginError.textColor = AWRustColor();
    self.loginError.textAlignment = NSTextAlignmentCenter;
    self.loginError.numberOfLines = 0;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"进入资料库" forState:UIControlStateNormal];
    button.titleLabel.font = AWFont(UIFontTextStyleHeadline, UIFontWeightSemibold);
    [button setTitleColor:AWAmberInkColor() forState:UIControlStateNormal];
    button.backgroundColor = AWAmberColor();
    button.layer.cornerRadius = 14;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button.heightAnchor constraintEqualToConstant:52].active = YES;
    [button addTarget:self action:@selector(connectTapped) forControlEvents:UIControlEventTouchUpInside];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = AWAmberColor();
    self.spinner.hidesWhenStopped = YES;

    AWCardView *card = [AWCardView new];
    UIStackView *stack = card.stack;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 14;
    for (UIView *view in @[ icon, title, self.baseLabel, self.passwordField, self.loginError, button, self.spinner ]) {
        [stack addArrangedSubview:view];
    }
    [stack setCustomSpacing:2 afterView:icon];
    [stack setCustomSpacing:24 afterView:self.baseLabel];
    [stack setCustomSpacing:18 afterView:self.loginError];
    [self.loginView addSubview:card];
    [NSLayoutConstraint activateConstraints:@[
        [card.leadingAnchor constraintEqualToAnchor:self.loginView.leadingAnchor constant:20],
        [card.trailingAnchor constraintEqualToAnchor:self.loginView.trailingAnchor constant:-20],
        [card.centerYAnchor constraintEqualToAnchor:self.loginView.centerYAnchor constant:-30],
    ]];
}

- (void)showLoginWithError:(NSString *)error {
    self.authenticated = NO;
    self.loading = NO;
    self.loginView.hidden = NO;
    self.loginView.userInteractionEnabled = YES;
    self.tableView.hidden = YES;
    self.emptyLabel.hidden = YES;
    self.passwordField.hidden = NO;
    self.loginError.text = error ?: @"";
    self.loginError.hidden = error.length == 0;
    [self.spinner stopAnimating];
}

- (void)showLoadingState:(BOOL)loading {
    self.loading = loading;
    self.loginView.hidden = NO;
    self.tableView.hidden = YES;
    self.emptyLabel.hidden = YES;
    self.passwordField.hidden = loading;
    self.loginError.hidden = YES;
    self.loginView.userInteractionEnabled = !loading;
    if (loading) [self.spinner startAnimating]; else [self.spinner stopAnimating];
}

- (void)connectTapped {
    [self.view endEditing:YES];
    NSString *password = self.passwordField.textField.text;
    if (password.length == 0) {
        [self showLoginWithError:@"请输入声册管理员密码。"];
        return;
    }
    [self showLoadingState:YES];
    [self loginWithPassword:password];
}

- (void)loginWithPassword:(NSString *)password {
    if (self.baseURL.length == 0) {
        [self showLoginWithError:[self baseProblemMessage]];
        return;
    }
    self.sessionGeneration += 1;
    NSUInteger generation = self.sessionGeneration;
    __weak typeof(self) weakSelf = self;
    [self.client loginWithBaseURL:self.baseURL password:password completion:^(BOOL success, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (generation != self.sessionGeneration) return;
        if (!success) {
            [self showLoginWithError:error.localizedDescription ?: @"资料库登录失败"];
            return;
        }
        self.authenticated = YES;
        self.loading = NO;
        self.loginView.hidden = YES;
        self.tableView.hidden = NO;
        [AWPasswordStore savePassword:password forAccount:@"library"];
        self.passwordField.textField.text = @"";
        self.loginError.hidden = YES;
        [self reloadData];
    }];
}

- (void)reloadData {
    if (!self.authenticated) return;
    if (self.loading) return;
    self.loading = YES;
    NSUInteger generation = self.sessionGeneration;
    __weak typeof(self) weakSelf = self;
    if (self.mode == AWLibraryModeActions) {
        [self.client fetchActions:^(NSArray<NSDictionary *> *actions, NSError *error) {
            typeof(self) self = weakSelf;
            if (!self) return;
            if (generation != self.sessionGeneration) return;
            if (!error) self.actions = actions ?: @[];
            [self finishLoadingWithError:error];
        }];
        return;
    }
    if (self.mode == AWLibraryModeRecordings) {
        [self.client fetchRecordings:^(NSArray<NSDictionary *> *items, NSError *error) {
            typeof(self) self = weakSelf;
            if (!self) return;
            if (generation != self.sessionGeneration) return;
            if (!error) self.recordings = items ?: @[];
            [self finishLoadingWithError:error];
        }];
        return;
    }
    [self.client fetchRecordings:^(NSArray<NSDictionary *> *items, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (generation != self.sessionGeneration) return;
        if (error) {
            [self finishLoadingWithError:error];
            return;
        }
        self.recordings = items ?: @[];
        [self.client fetchActions:^(NSArray<NSDictionary *> *actions, NSError *actionError) {
            typeof(self) self = weakSelf;
            if (!self) return;
            if (generation != self.sessionGeneration) return;
            if (!actionError) self.actions = actions ?: @[];
            [self finishLoadingWithError:actionError];
        }];
    }];
}

- (void)finishLoadingWithError:(NSError *)error {
    self.loading = NO;
    [self.tableView.refreshControl endRefreshing];
    if (error) {
        [self handleLoadError:error];
        return;
    }
    [self.tableView reloadData];
    [self updateEmptyState];
}

- (void)handleLoadError:(NSError *)error {
    if (error.code == 401) {
        [self showLoginWithError:@"登录已失效，请重新输入声册管理员密码。"];
        return;
    }
    [AWToastView showMessage:error.localizedDescription ?: @"资料库加载失败" inView:self.view];
    [self.tableView reloadData];
    [self updateEmptyState];
}

- (void)segmentChanged {
    [self.tableView reloadData];
    [self updateEmptyState];
}

- (NSArray<NSDictionary *> *)currentItems {
    return [self isShowingActions] ? self.actions : self.recordings;
}

- (void)updateEmptyState {
    NSInteger count = self.currentItems.count;
    self.emptyLabel.hidden = self.loginView.hidden == NO || count > 0;
    if (!self.emptyLabel.hidden) {
        self.emptyLabel.text = [self isShowingActions]
            ? @"还没有待办。\n打开录音，在详情里点「添加待办」手动记下来。"
            : @"还没有录音。\n上传并处理完成后会出现在这里。";
    }
    self.tableView.hidden = self.loginView.hidden == NO;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.currentItems.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return 40;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *header = [UIView new];
    header.backgroundColor = AWPaperColor();
    UILabel *label = [UILabel new];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = AWFont(UIFontTextStyleFootnote, UIFontWeightSemibold);
    label.textColor = AWMutedColor();
    NSInteger count = self.currentItems.count;
    label.text = [self isShowingActions]
        ? [NSString stringWithFormat:@"待办 · %ld", (long)count]
        : [NSString stringWithFormat:@"录音 · %ld", (long)count];
    [header addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [label.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],
    ]];
    return header;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"LibraryCell" forIndexPath:indexPath];
    cell.backgroundColor = AWSurfaceColor();
    cell.contentView.backgroundColor = AWSurfaceColor();
    cell.separatorInset = UIEdgeInsetsMake(0, 52, 0, 0);
    cell.textLabel.font = AWFont(UIFontTextStyleBody, UIFontWeightSemibold);
    cell.textLabel.textColor = AWInkColor();
    cell.textLabel.numberOfLines = 2;
    cell.detailTextLabel.font = AWFont(UIFontTextStyleCaption1, UIFontWeightRegular);
    cell.detailTextLabel.textColor = AWMutedColor();
    cell.detailTextLabel.numberOfLines = 1;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.image = nil;
    cell.imageView.tintColor = AWAmberColor();
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    NSDictionary *item = self.currentItems[indexPath.row];
    if (![self isShowingActions]) {
        cell.textLabel.text = [item[@"title"] isKindOfClass:NSString.class] ? item[@"title"] : (item[@"name"] ?: @"未命名录音");
        NSDictionary *contact = [item[@"contact"] isKindOfClass:NSDictionary.class] ? item[@"contact"] : nil;
        NSMutableArray *parts = [NSMutableArray array];
        if ([contact[@"name"] isKindOfClass:NSString.class]) [parts addObject:contact[@"name"]];
        NSString *date = AWLibraryDate(item[@"recorded_at"]);
        if (date.length) [parts addObject:date];
        if ([item[@"duration_label"] isKindOfClass:NSString.class]) [parts addObject:item[@"duration_label"]];
        if ([item[@"action_open"] integerValue] > 0) [parts addObject:[NSString stringWithFormat:@"%ld 个待办", (long)[item[@"action_open"] integerValue]]];
        cell.detailTextLabel.text = [parts componentsJoinedByString:@"  ·  "];
        cell.imageView.image = AWIcon([item[@"has_audio"] boolValue] ? @"waveform" : @"doc.fill", 20, UIFontWeightSemibold);
    } else {
        cell.textLabel.text = [item[@"text"] isKindOfClass:NSString.class] ? item[@"text"] : @"待办";
        NSMutableArray *parts = [NSMutableArray array];
        if ([item[@"due_label"] isKindOfClass:NSString.class]) [parts addObject:item[@"due_label"]];
        NSDictionary *recording = [item[@"recording"] isKindOfClass:NSDictionary.class] ? item[@"recording"] : nil;
        if ([recording[@"title"] isKindOfClass:NSString.class]) [parts addObject:recording[@"title"]];
        if ([item[@"done"] boolValue]) [parts insertObject:@"已完成" atIndex:0];
        cell.detailTextLabel.text = [parts componentsJoinedByString:@"  ·  "];
        cell.imageView.image = AWIcon([item[@"done"] boolValue] ? @"checkmark.circle.fill" : @"circle", 20, UIFontWeightSemibold);
        cell.imageView.tintColor = [item[@"done"] boolValue] ? AWSignalColor() : AWAmberColor();
    }
    return cell;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (![self isShowingActions]) return nil;
    NSDictionary *item = self.currentItems[indexPath.row];
    BOOL done = [item[@"done"] boolValue];
    UIContextualAction *toggle = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                        title:done ? @"标为未完成" : @"标为完成"
                                                                      handler:^(UIContextualAction *action, UIView *sourceView, void (^completion)(BOOL)) {
        [self.client updateAction:item[@"id"] done:!done completion:^(BOOL success, NSError *error) {
            if (!success) {
                [AWToastView showMessage:error.localizedDescription ?: @"更新待办失败" inView:self.view];
                completion(NO);
                return;
            }
            [self reloadData];
            completion(YES);
        }];
    }];
    toggle.backgroundColor = AWAmberColor();
    return [UISwipeActionsConfiguration configurationWithActions:@[ toggle ]];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *item = self.currentItems[indexPath.row];
    if ([self isShowingActions]) {
        NSDictionary *recording = [item[@"recording"] isKindOfClass:NSDictionary.class] ? item[@"recording"] : nil;
        if (!recording) return;
        item = recording;
    }
    AWLibraryDetailViewController *detail = [[AWLibraryDetailViewController alloc] initWithItem:item baseURL:self.baseURL];
    [self.navigationController pushViewController:detail animated:YES];
}

@end
