#import "AWWorkbenchViewController.h"
#import "AWComponents.h"
#import "AWDaemonClient.h"
#import "AWShared.h"
#import "AWTheme.h"

static NSString *AWCompactUploadTime(NSTimeInterval interval) {
    if (interval <= 0) return @"—";
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:interval];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    if ([NSCalendar.currentCalendar isDateInToday:date]) {
        formatter.dateFormat = @"HH:mm";
    } else if ([NSCalendar.currentCalendar isDateInYesterday:date]) {
        return @"昨天";
    } else {
        formatter.dateFormat = @"MM-dd";
    }
    return [formatter stringFromDate:date];
}

@interface AWWorkbenchViewController ()
@property(nonatomic, strong) AWDaemonClient *daemonClient;
@property(nonatomic, strong) NSDictionary *status;
@property(nonatomic, strong) NSDictionary *config;
@property(nonatomic, strong) UIRefreshControl *refreshControl;
@property(nonatomic, strong) AWStatCardView *pendingCard;
@property(nonatomic, strong) AWStatCardView *uploadedCard;
@property(nonatomic, strong) AWStatCardView *failedCard;
@property(nonatomic, strong) AWStatCardView *recentCard;
@property(nonatomic, strong) AWCardView *guideCard;
@property(nonatomic, strong) AWMonitorView *monitor;
@property(nonatomic, strong) AWCardView *activityCard;
@property(nonatomic, strong) UIStackView *activityStack;
@property(nonatomic, strong) UILabel *activityEmptyLabel;
@property(nonatomic, strong) UIButton *allActivityButton;
@property(nonatomic, strong) NSTimer *refreshTimer;
@property(nonatomic, assign) BOOL refreshing;
@end

@implementation AWWorkbenchViewController

- (void)dealloc {
    [_refreshTimer invalidate];
    [_daemonClient cancel];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"工作台";
    self.view.backgroundColor = AWPaperColor();
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.daemonClient = [AWDaemonClient new];
    self.status = @{};
    self.config = @{};
    [self buildLayout];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    AWApplyNavigationBarAppearance(self.navigationController.navigationBar);
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    [self refreshSnapshot];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self startRefreshTimer];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.refreshTimer invalidate];
    self.refreshTimer = nil;
}

- (void)startRefreshTimer {
    [self.refreshTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.refreshTimer = [NSTimer timerWithTimeInterval:3.0 repeats:YES block:^(NSTimer *timer) {
        [weakSelf refreshSnapshot];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.refreshTimer forMode:NSRunLoopCommonModes];
}

#pragma mark - Layout

- (void)buildLayout {
    UIScrollView *scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:scrollView];
    [NSLayoutConstraint activateConstraints:@[
        [scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.refreshControl = [UIRefreshControl new];
    self.refreshControl.tintColor = AWAmberColor();
    [self.refreshControl addTarget:self action:@selector(refreshSnapshot) forControlEvents:UIControlEventValueChanged];
    scrollView.refreshControl = self.refreshControl;

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 14.0;
    [scrollView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.topAnchor constant:8],
        [stack.bottomAnchor constraintEqualToAnchor:scrollView.contentLayoutGuide.bottomAnchor constant:-28],
        [stack.widthAnchor constraintEqualToAnchor:scrollView.frameLayoutGuide.widthAnchor constant:-32],
    ]];

    self.pendingCard = [[AWStatCardView alloc] initWithTitle:@"待上传" symbol:@"arrow.up.circle"];
    self.pendingCard.hintLabel.text = @"队列空闲";
    self.uploadedCard = [[AWStatCardView alloc] initWithTitle:@"已上传" symbol:@"checkmark.circle"];
    self.uploadedCard.hintLabel.text = @"已成功上传";
    self.failedCard = [[AWStatCardView alloc] initWithTitle:@"失败" symbol:@"exclamationmark.triangle"];
    self.failedCard.hintLabel.text = @"没有失败记录";
    self.recentCard = [[AWStatCardView alloc] initWithTitle:@"最近上传" symbol:@"clock"];
    self.recentCard.valueLabel.text = @"—";
    self.recentCard.hintLabel.text = @"还没有上传记录";
    self.recentCard.valueLabel.adjustsFontSizeToFitWidth = YES;
    self.recentCard.valueLabel.minimumScaleFactor = 0.65;

    UIStackView *firstRow = [[UIStackView alloc] initWithArrangedSubviews:@[ self.pendingCard, self.uploadedCard ]];
    firstRow.axis = UILayoutConstraintAxisHorizontal;
    firstRow.spacing = 12.0;
    firstRow.distribution = UIStackViewDistributionFillEqually;
    UIStackView *secondRow = [[UIStackView alloc] initWithArrangedSubviews:@[ self.failedCard, self.recentCard ]];
    secondRow.axis = UILayoutConstraintAxisHorizontal;
    secondRow.spacing = 12.0;
    secondRow.distribution = UIStackViewDistributionFillEqually;
    [stack addArrangedSubview:firstRow];
    [stack addArrangedSubview:secondRow];

    self.guideCard = [self buildGuideCard];
    self.guideCard.hidden = YES;
    [stack addArrangedSubview:self.guideCard];

    self.monitor = [[AWMonitorView alloc] initWithFrame:CGRectZero];
    self.monitor.hidden = YES;
    [self.monitor.heightAnchor constraintGreaterThanOrEqualToConstant:204].active = YES;
    [self.monitor.scanButton addTarget:self action:@selector(scanTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.monitor.stopButton addTarget:self action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:self.monitor];

    self.activityCard = [self buildActivityCard];
    [stack addArrangedSubview:self.activityCard];
    [stack setCustomSpacing:18 afterView:self.monitor];
}

- (AWCardView *)buildGuideCard {
    AWCardView *card = [AWCardView new];
    card.stack.spacing = 8.0;

    UILabel *title = [UILabel new];
    title.text = @"开始自动上传";
    title.font = AWFont(UIFontTextStyleHeadline, UIFontWeightSemibold);
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = AWInkColor();

    UILabel *body = [UILabel new];
    body.text = @"在设置里连接 WebDAV、选择监控文件夹并开始监控，新录音就会自动上传到声册。";
    body.font = AWFont(UIFontTextStyleSubheadline, UIFontWeightRegular);
    body.adjustsFontForContentSizeCategory = YES;
    body.textColor = AWMutedColor();
    body.numberOfLines = 0;

    AWDynamicButton *button = [AWDynamicButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"去设置" forState:UIControlStateNormal];
    button.titleLabel.font = AWFont(UIFontTextStyleHeadline, UIFontWeightSemibold);
    [button setTitleColor:AWAmberInkColor() forState:UIControlStateNormal];
    button.backgroundColor = AWAmberColor();
    button.layer.cornerRadius = 12.0;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button.heightAnchor constraintEqualToConstant:46].active = YES;
    [button addTarget:self action:@selector(openSettingsTapped) forControlEvents:UIControlEventTouchUpInside];

    [card.stack addArrangedSubview:title];
    [card.stack addArrangedSubview:body];
    [card.stack setCustomSpacing:6 afterView:body];
    [card.stack addArrangedSubview:button];
    return card;
}

- (AWCardView *)buildActivityCard {
    AWCardView *card = [AWCardView new];
    card.stack.spacing = 4.0;

    UILabel *title = [UILabel new];
    title.text = @"最近动态";
    title.font = AWFont(UIFontTextStyleHeadline, UIFontWeightSemibold);
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = AWInkColor();

    self.allActivityButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.allActivityButton setTitle:@"全部" forState:UIControlStateNormal];
    self.allActivityButton.titleLabel.font = AWFont(UIFontTextStyleFootnote, UIFontWeightSemibold);
    [self.allActivityButton setTitleColor:AWAmberColor() forState:UIControlStateNormal];
    [self.allActivityButton addTarget:self action:@selector(openAllActivity) forControlEvents:UIControlEventTouchUpInside];

    UIView *spacer = [UIView new];
    [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[ title, spacer, self.allActivityButton ]];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;
    [card.stack addArrangedSubview:header];
    [card.stack setCustomSpacing:6 afterView:header];

    self.activityStack = [UIStackView new];
    self.activityStack.axis = UILayoutConstraintAxisVertical;
    self.activityStack.spacing = 0.0;
    [card.stack addArrangedSubview:self.activityStack];

    self.activityEmptyLabel = [UILabel new];
    self.activityEmptyLabel.font = AWFont(UIFontTextStyleSubheadline, UIFontWeightRegular);
    self.activityEmptyLabel.adjustsFontForContentSizeCategory = YES;
    self.activityEmptyLabel.textColor = AWMutedColor();
    self.activityEmptyLabel.numberOfLines = 0;
    self.activityEmptyLabel.text = @"还没有上传记录。\n新文件出现在监控文件夹后，会在这里显示上传状态。";
    [self.activityStack addArrangedSubview:self.activityEmptyLabel];
    self.allActivityButton.hidden = YES;
    return card;
}

#pragma mark - Data

- (void)refreshSnapshot {
    if (self.refreshing) return;
    self.refreshing = YES;
    __weak typeof(self) weakSelf = self;
    [self.daemonClient fetchSnapshot:^(AWDaemonSnapshot *snapshot, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self.refreshing = NO;
        [self.refreshControl endRefreshing];
        if (!snapshot) return;
        self.status = snapshot.status ?: @{};
        self.config = snapshot.config ?: @{};
        [self applyCards];
    }];
}

- (void)applyCards {
    NSInteger pending = [self.status[@"pending"] integerValue];
    NSInteger failed = [self.status[@"failed"] integerValue];
    NSInteger uploaded = [self.status[@"uploadedTotal"] integerValue];
    NSTimeInterval lastUploadAt = [self.status[@"lastUploadAt"] doubleValue];
    NSString *lastUploadName = [self.status[@"lastUploadName"] isKindOfClass:NSString.class]
        ? self.status[@"lastUploadName"]
        : @"";
    BOOL enabled = [self.config[@"enabled"] boolValue];

    self.pendingCard.valueLabel.text = [NSString stringWithFormat:@"%ld", (long)MAX(0, pending)];
    self.pendingCard.hintLabel.text = pending > 0 ? @"等待上传" : @"队列空闲";
    self.uploadedCard.valueLabel.text = [NSString stringWithFormat:@"%ld", (long)MAX(0, uploaded)];
    self.uploadedCard.hintLabel.text = @"已成功上传";
    self.failedCard.valueLabel.text = [NSString stringWithFormat:@"%ld", (long)MAX(0, failed)];
    self.failedCard.hintLabel.text = failed > 0 ? @"查看动态里的失败项" : @"没有失败记录";
    [self.failedCard setAlert:failed > 0];
    if (lastUploadAt > 0) {
        self.recentCard.valueLabel.text = AWCompactUploadTime(lastUploadAt);
        self.recentCard.hintLabel.text = lastUploadName.length ? lastUploadName : @"最近一次上传";
    } else {
        self.recentCard.valueLabel.text = @"—";
        self.recentCard.hintLabel.text = @"还没有上传记录";
    }

    self.guideCard.hidden = enabled;
    self.monitor.hidden = !enabled;
    [self applyMonitorEnabled:enabled pending:pending];
    [self applyActivity];
}

- (void)applyMonitorEnabled:(BOOL)enabled pending:(NSInteger)pending {
    NSString *network = [self.status[@"network"] isKindOfClass:NSString.class] ? self.status[@"network"] : @"unknown";
    NSString *networkText = @"网络未知";
    if ([network isEqualToString:@"online"]) networkText = @"网络正常";
    else if ([network isEqualToString:@"offline"]) networkText = @"网络不可用";

    NSString *stateText = @"未开始监控";
    NSString *detail = nil;
    UIColor *color = AWFaintColor();
    BOOL bars = NO;
    BOOL verified = [self.config[@"verified"] boolValue];
    NSString *daemonState = [self.status[@"state"] isKindOfClass:NSString.class] ? self.status[@"state"] : @"watching";

    if (!enabled) {
        stateText = @"未开始监控";
        detail = @"在设置里选择文件夹后开始";
        color = AWFaintColor();
        networkText = @"网络待命";
    } else if (!verified) {
        stateText = @"需要检查";
        detail = @"配置校验失败，请到设置重新测试";
        color = AWRustColor();
        networkText = @"未验证";
    } else if ([daemonState isEqualToString:@"uploading"]) {
        stateText = @"正在上传";
        color = AWAmberColor();
        bars = YES;
        NSString *file = [self.status[@"uploading"] isKindOfClass:NSString.class] ? self.status[@"uploading"] : @"";
        detail = file.length ? [NSString stringWithFormat:@"正在上传 %@", file] : nil;
    } else if ([daemonState isEqualToString:@"waiting_network"]) {
        stateText = @"等待网络";
        color = AWRustColor();
        detail = @"网络恢复后会自动继续";
        networkText = @"等待网络";
    } else if ([daemonState isEqualToString:@"error"]) {
        stateText = @"需要检查";
        color = AWRustColor();
        detail = [self.status[@"lastError"] isKindOfClass:NSString.class] ? self.status[@"lastError"] : @"后台服务报告错误";
    } else if ([daemonState isEqualToString:@"queued"]) {
        stateText = @"准备上传";
        color = AWAmberColor();
        detail = pending > 0 ? [NSString stringWithFormat:@"%ld 个文件在队列中", (long)pending] : nil;
    } else if ([daemonState isEqualToString:@"disabled"]) {
        stateText = @"已停止";
        color = AWFaintColor();
        networkText = @"待命";
    } else {
        stateText = @"静默监控";
        color = AWSignalColor();
    }

    NSString *rawWatchPath = [self.config[@"watchPath"] isKindOfClass:NSString.class] ? self.config[@"watchPath"] : @"";
    NSString *path = rawWatchPath.length ? AWDisplayPath(rawWatchPath) : @"还没有选择文件夹";
    NSString *lastUpload = @"还没有上传记录";
    if ([self.status[@"lastUploadAt"] doubleValue] > 0) {
        NSString *name = [self.status[@"lastUploadName"] isKindOfClass:NSString.class] ? self.status[@"lastUploadName"] : nil;
        lastUpload = [NSString stringWithFormat:@"最后上传 %@%@",
                      AWShortTimeString([self.status[@"lastUploadAt"] doubleValue]),
                      name.length ? [NSString stringWithFormat:@" · %@", name] : @""];
    }

    [self.monitor updateStateText:stateText
                           detail:detail
                          pending:pending
                        watchPath:path
                       lastUpload:lastUpload
                          network:networkText
                        barActive:bars
                          enabled:enabled
                            color:color];
}

- (void)applyActivity {
    for (UIView *view in [self.activityStack.arrangedSubviews copy]) {
        [self.activityStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSArray *queue = [self.status[@"queue"] isKindOfClass:NSArray.class] ? self.status[@"queue"] : @[];
    for (id item in queue) {
        if (items.count >= 3) break;
        if ([item isKindOfClass:NSDictionary.class]) [items addObject:item];
    }
    NSArray *recent = [self.status[@"recent"] isKindOfClass:NSArray.class] ? self.status[@"recent"] : @[];
    for (id item in recent) {
        if (items.count >= 3) break;
        if ([item isKindOfClass:NSDictionary.class]) [items addObject:item];
    }
    if (items.count == 0) {
        [self.activityStack addArrangedSubview:self.activityEmptyLabel];
    } else {
        for (NSDictionary *item in items) {
            AWActivityRowView *row = [AWActivityRowView new];
            row.translatesAutoresizingMaskIntoConstraints = NO;
            [row configureWithItem:item];
            [self.activityStack addArrangedSubview:row];
        }
    }
    self.allActivityButton.hidden = (queue.count + recent.count) == 0;
}

#pragma mark - Actions

- (void)scanTapped {
    __weak typeof(self) weakSelf = self;
    [self.daemonClient postCommand:@"/v1/scan" body:@{} completion:^(NSDictionary *response, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (error) {
            [AWToastView showMessage:error.localizedDescription ?: @"无法扫描监控文件夹" inView:self.view];
            return;
        }
        [AWToastView showMessage:@"已请求重新扫描" inView:self.view];
        [self refreshSnapshot];
    }];
}

- (void)stopTapped {
    __weak typeof(self) weakSelf = self;
    [self.daemonClient postCommand:@"/v1/disable" body:@{} completion:^(NSDictionary *response, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (error) {
            [AWToastView showMessage:error.localizedDescription ?: @"无法停止监控" inView:self.view];
            return;
        }
        [AWToastView showMessage:@"监控已停止。待上传队列会保留。" inView:self.view];
        [self refreshSnapshot];
    }];
}

- (void)openAllActivity {
    if (self.openActivity) self.openActivity();
}

- (void)openSettingsTapped {
    if (self.openSettings) self.openSettings();
}

@end
