#import "AWLibraryDetailViewController.h"
#import "AWLibraryClient.h"
#import "AWBackgroundKeeper.h"
#import "AWComponents.h"
#import "AWShared.h"
#import "AWTheme.h"
#import <AVFoundation/AVFoundation.h>

static NSString *AWDetailDate(NSString *value) {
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

static NSString *AWTimecode(double seconds) {
    NSInteger total = MAX(0, (NSInteger)seconds);
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

@interface AWLibraryDetailViewController () <AVAudioPlayerDelegate, UITextViewDelegate>
@property(nonatomic, strong) NSDictionary *item;
@property(nonatomic, copy) NSString *baseURL;
@property(nonatomic, strong) AWLibraryClient *client;
@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) UIStackView *stack;
@property(nonatomic, strong) UILabel *metaLabel;
@property(nonatomic, strong) UILabel *summaryLabel;
@property(nonatomic, strong) UILabel *keyPointsLabel;
@property(nonatomic, strong) UITextView *transcriptView;
@property(nonatomic, strong) UILabel *actionsLabel;
@property(nonatomic, strong) UIStackView *actionsStack;
@property(nonatomic, strong) UILabel *actionsEmptyLabel;
@property(nonatomic, strong) UIButton *playButton;
@property(nonatomic, strong) UIActivityIndicatorView *spinner;
@property(nonatomic, strong) NSDictionary *detail;
@property(nonatomic, assign) BOOL downloading;
@property(nonatomic, strong) AVAudioPlayer *audioPlayer;
@property(nonatomic, strong) NSTimer *progressTimer;
@property(nonatomic, strong) UIView *playerPanel;
@property(nonatomic, strong) UISlider *progressSlider;
@property(nonatomic, strong) UILabel *currentTimeLabel;
@property(nonatomic, strong) UILabel *durationLabel;
@property(nonatomic, assign) BOOL seeking;
@property(nonatomic, assign) BOOL wasPlayingBeforeSeek;
@property(nonatomic, copy) NSString *selectedTranscriptText;
@end

@implementation AWLibraryDetailViewController

- (instancetype)initWithItem:(NSDictionary *)item baseURL:(NSString *)baseURL {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _item = [item copy] ?: @{};
        _baseURL = [baseURL copy] ?: @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"录音详情";
    self.view.backgroundColor = AWPaperColor();
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.client = [AWLibraryClient new];

    self.scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    self.scrollView.alwaysBounceVertical = YES;
    [self.view addSubview:self.scrollView];
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.scrollView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    self.stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 14;
    [self.scrollView addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor constant:20],
        [self.stack.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor constant:-20],
        [self.stack.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor constant:12],
        [self.stack.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor constant:-30],
        [self.stack.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor constant:-40],
    ]];

    [self buildHeader];
    [self buildLoading];
    [self fetchDetail];
}

- (UILabel *)sectionLabel:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = AWFont(UIFontTextStyleFootnote, UIFontWeightSemibold);
    label.textColor = AWMutedColor();
    return label;
}

- (UILabel *)bodyLabel:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = AWFont(UIFontTextStyleBody, UIFontWeightRegular);
    label.textColor = AWInkColor();
    label.numberOfLines = 0;
    return label;
}

- (void)buildHeader {
    UILabel *title = [UILabel new];
    title.text = [self.item[@"title"] isKindOfClass:NSString.class] ? self.item[@"title"] : (self.item[@"name"] ?: @"录音");
    title.font = AWFont(UIFontTextStyleTitle2, UIFontWeightSemibold);
    title.textColor = AWInkColor();
    title.numberOfLines = 0;
    self.metaLabel = [UILabel new];
    self.metaLabel.font = AWFont(UIFontTextStyleCaption1, UIFontWeightRegular);
    self.metaLabel.textColor = AWMutedColor();
    self.metaLabel.numberOfLines = 0;

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.playButton setTitle:@"播放录音" forState:UIControlStateNormal];
    [self.playButton setImage:AWIcon(@"play.fill", 15, UIFontWeightSemibold) forState:UIControlStateNormal];
    self.playButton.tintColor = AWAmberInkColor();
    self.playButton.titleLabel.font = AWFont(UIFontTextStyleHeadline, UIFontWeightSemibold);
    self.playButton.backgroundColor = AWAmberColor();
    self.playButton.layer.cornerRadius = 14;
    self.playButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.playButton.contentEdgeInsets = UIEdgeInsetsMake(0, 18, 0, 18);
    [self.playButton.heightAnchor constraintEqualToConstant:50].active = YES;
    [self.playButton addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    self.playButton.hidden = ![self.item[@"has_audio"] boolValue];

    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[ title, self.metaLabel, self.playButton ]];
    header.axis = UILayoutConstraintAxisVertical;
    header.spacing = 10;
    [self.stack addArrangedSubview:header];
    [self.stack setCustomSpacing:10 afterView:header];
    [self buildPlayerPanel];
    [self updateMeta];
}

- (void)buildPlayerPanel {
    self.playerPanel = [UIView new];
    self.playerPanel.translatesAutoresizingMaskIntoConstraints = NO;
    self.playerPanel.backgroundColor = [AWAmberColor() colorWithAlphaComponent:0.055];
    self.playerPanel.layer.cornerRadius = 14;
    self.playerPanel.layer.cornerCurve = kCACornerCurveContinuous;
    self.playerPanel.layer.borderWidth = 1;
    self.playerPanel.layer.borderColor = [AWAmberColor() colorWithAlphaComponent:0.25].CGColor;
    self.playerPanel.hidden = YES;

    self.progressSlider = [UISlider new];
    self.progressSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.progressSlider.minimumValue = 0;
    self.progressSlider.maximumValue = 1;
    self.progressSlider.value = 0;
    self.progressSlider.minimumTrackTintColor = AWAmberColor();
    self.progressSlider.maximumTrackTintColor = AWRuleColor();
    self.progressSlider.thumbTintColor = AWAmberColor();
    [self.progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(sliderChanged) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    self.currentTimeLabel = [UILabel new];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.currentTimeLabel.textColor = AWMutedColor();
    self.durationLabel = [UILabel new];
    self.durationLabel.text = @"--:--";
    self.durationLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.durationLabel.textColor = AWMutedColor();
    self.durationLabel.textAlignment = NSTextAlignmentRight;

    UIStackView *times = [[UIStackView alloc] initWithArrangedSubviews:@[ self.currentTimeLabel, self.durationLabel ]];
    times.axis = UILayoutConstraintAxisHorizontal;
    times.distribution = UIStackViewDistributionFillEqually;
    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[ self.progressSlider, times ]];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 4;
    [self.playerPanel addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:self.playerPanel.leadingAnchor constant:14],
        [content.trailingAnchor constraintEqualToAnchor:self.playerPanel.trailingAnchor constant:-14],
        [content.topAnchor constraintEqualToAnchor:self.playerPanel.topAnchor constant:10],
        [content.bottomAnchor constraintEqualToAnchor:self.playerPanel.bottomAnchor constant:-8],
    ]];
    [self.stack addArrangedSubview:self.playerPanel];
    [self.stack setCustomSpacing:22 afterView:self.playerPanel];
}

- (void)updateMeta {
    NSDictionary *detail = self.detail ?: self.item;
    NSDictionary *contact = [detail[@"contact"] isKindOfClass:NSDictionary.class] ? detail[@"contact"] : nil;
    NSMutableArray *parts = [NSMutableArray array];
    if ([contact[@"name"] isKindOfClass:NSString.class]) [parts addObject:contact[@"name"]];
    NSString *date = AWDetailDate(detail[@"recorded_at"]);
    if (date.length) [parts addObject:date];
    if ([detail[@"duration_label"] isKindOfClass:NSString.class]) [parts addObject:detail[@"duration_label"]];
    if ([detail[@"kind_label"] isKindOfClass:NSString.class]) [parts addObject:detail[@"kind_label"]];
    if ([detail[@"status_label"] isKindOfClass:NSString.class]) [parts addObject:detail[@"status_label"]];
    self.metaLabel.text = [parts componentsJoinedByString:@"  ·  "];
    self.playButton.hidden = ![detail[@"has_audio"] boolValue];
}

- (void)buildLoading {
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = AWAmberColor();
    self.spinner.hidesWhenStopped = YES;
    [self.stack addArrangedSubview:self.spinner];
    [self.spinner startAnimating];
}

- (void)fetchDetail {
    NSString *fileID = self.item[@"id"];
    if (fileID.length == 0) {
        [self finishWithError:@"缺少录音标识"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self.client fetchRecording:fileID completion:^(NSDictionary *detail, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (!detail) {
            [self finishWithError:error.localizedDescription ?: @"无法读取录音详情"];
            return;
        }
        self.detail = detail;
        [self.spinner stopAnimating];
        [self renderDetail];
    }];
}

- (void)finishWithError:(NSString *)message {
    [self.spinner stopAnimating];
    UILabel *error = [self bodyLabel:message ?: @"加载失败"];
    error.textColor = AWRustColor();
    [self.stack addArrangedSubview:error];
}

- (void)renderDetail {
    [self updateMeta];
    NSDictionary *detail = self.detail ?: @{};

    UILabel *summaryHeader = [self sectionLabel:@"摘要"];
    UILabel *summary = [self bodyLabel:[detail[@"summary"] isKindOfClass:NSString.class] && [detail[@"summary"] length] ? detail[@"summary"] : @"暂无摘要"];
    [self.stack addArrangedSubview:summaryHeader];
    [self.stack addArrangedSubview:summary];
    [self.stack setCustomSpacing:6 afterView:summaryHeader];
    [self.stack setCustomSpacing:22 afterView:summary];

    NSArray *points = [detail[@"key_points"] isKindOfClass:NSArray.class] ? detail[@"key_points"] : @[];
    if (points.count) {
        UILabel *pointsHeader = [self sectionLabel:@"要点"];
        NSMutableString *text = [NSMutableString string];
        for (id point in points) {
            if ([point isKindOfClass:NSString.class]) [text appendFormat:@"• %@\n", point];
        }
        UILabel *pointsLabel = [self bodyLabel:text];
        [self.stack addArrangedSubview:pointsHeader];
        [self.stack addArrangedSubview:pointsLabel];
        [self.stack setCustomSpacing:6 afterView:pointsHeader];
        [self.stack setCustomSpacing:22 afterView:pointsLabel];
    }

    NSArray *segments = [detail[@"segments"] isKindOfClass:NSArray.class] ? detail[@"segments"] : @[];
    UILabel *transcriptHeader = [self sectionLabel:@"对话转写"];
    [self.stack addArrangedSubview:transcriptHeader];
    [self.stack setCustomSpacing:8 afterView:transcriptHeader];
    self.transcriptView = [[UITextView alloc] initWithFrame:CGRectZero];
    self.transcriptView.translatesAutoresizingMaskIntoConstraints = NO;
    self.transcriptView.editable = NO;
    self.transcriptView.selectable = YES;
    self.transcriptView.delegate = self;
    self.transcriptView.scrollEnabled = YES;
    self.transcriptView.backgroundColor = [AWPaperColor() colorWithAlphaComponent:0.72];
    self.transcriptView.textColor = AWInkColor();
    self.transcriptView.font = AWFont(UIFontTextStyleSubheadline, UIFontWeightRegular);
    self.transcriptView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    self.transcriptView.layer.cornerRadius = 12;
    self.transcriptView.layer.borderWidth = 1;
    self.transcriptView.layer.borderColor = AWRuleColor().CGColor;
    [self.transcriptView.heightAnchor constraintEqualToConstant:380].active = YES;
    NSMutableString *transcript = [NSMutableString string];
    for (NSDictionary *segment in segments) {
        if (![segment isKindOfClass:NSDictionary.class]) continue;
        NSString *speaker = [segment[@"speaker_name"] isKindOfClass:NSString.class] ? segment[@"speaker_name"] : @"";
        NSString *text = [segment[@"text"] isKindOfClass:NSString.class] ? segment[@"text"] : @"";
        double start = [segment[@"start"] doubleValue];
        [transcript appendFormat:@"[%@] %@：%@\n\n", AWTimecode(start), speaker, text];
    }
    self.transcriptView.text = transcript.length ? transcript : @"暂无转写内容";
    [self.stack addArrangedSubview:self.transcriptView];
    [self.stack setCustomSpacing:22 afterView:self.transcriptView];

    NSArray *actions = [detail[@"actions"] isKindOfClass:NSArray.class] ? detail[@"actions"] : @[];
    UILabel *actionsHeader = [self sectionLabel:@"待办"];
    UIButton *addButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [addButton setTitle:@"添加待办" forState:UIControlStateNormal];
    addButton.titleLabel.font = AWFont(UIFontTextStyleFootnote, UIFontWeightSemibold);
    [addButton setTitleColor:AWAmberColor() forState:UIControlStateNormal];
    [addButton addTarget:self action:@selector(addActionTapped) forControlEvents:UIControlEventTouchUpInside];
    UIView *headerSpacer = [UIView new];
    [headerSpacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *actionsHeaderRow = [[UIStackView alloc] initWithArrangedSubviews:@[ actionsHeader, headerSpacer, addButton ]];
    actionsHeaderRow.axis = UILayoutConstraintAxisHorizontal;
    actionsHeaderRow.alignment = UIStackViewAlignmentCenter;
    actionsHeaderRow.spacing = 8;
    [self.stack addArrangedSubview:actionsHeaderRow];
    [self.stack setCustomSpacing:8 afterView:actionsHeaderRow];

    self.actionsStack = [UIStackView new];
    self.actionsStack.axis = UILayoutConstraintAxisVertical;
    self.actionsStack.spacing = 10;
    [self.stack addArrangedSubview:self.actionsStack];
    self.actionsEmptyLabel = [self bodyLabel:@"这段录音还没有待办。在转写里选中一句话，再点「添加待办」记下来。"];
    [self populateActions:actions];
}

- (void)populateActions:(NSArray<NSDictionary *> *)actions {
    for (UIView *view in [self.actionsStack.arrangedSubviews copy]) {
        [self.actionsStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    if (!actions.count) {
        [self.actionsStack addArrangedSubview:self.actionsEmptyLabel];
        return;
    }
    for (NSDictionary *action in actions) {
        [self.actionsStack addArrangedSubview:[self labelForAction:action]];
    }
}

- (UILabel *)labelForAction:(NSDictionary *)action {
    NSString *text = [action[@"text"] isKindOfClass:NSString.class] ? action[@"text"] : @"";
    NSString *due = [action[@"due_label"] isKindOfClass:NSString.class] ? action[@"due_label"] : @"";
    BOOL done = [action[@"done"] boolValue];
    UILabel *label = [UILabel new];
    label.numberOfLines = 0;
    NSString *line = due.length ? [NSString stringWithFormat:@"%@  ·  %@", text, due] : text;
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:line attributes:@{
        NSFontAttributeName: AWFont(UIFontTextStyleBody, UIFontWeightRegular),
        NSForegroundColorAttributeName: done ? AWMutedColor() : AWInkColor(),
    }];
    if (done) [attr addAttribute:NSStrikethroughStyleAttributeName value:@(NSUnderlineStyleSingle) range:NSMakeRange(0, attr.length)];
    label.attributedText = attr;
    return label;
}

- (void)textViewDidChangeSelection:(UITextView *)textView {
    if (textView != self.transcriptView) return;
    UITextRange *range = textView.selectedTextRange;
    if (!range || range.isEmpty) return;
    NSString *text = [textView textInRange:range] ?: @"";
    text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length) self.selectedTranscriptText = text;
}

- (void)addActionTapped {
    [self.view endEditing:YES];
    NSString *prefill = self.selectedTranscriptText ?: @"";
    UITextRange *range = self.transcriptView.selectedTextRange;
    if (prefill.length == 0 && range && !range.isEmpty) {
        prefill = [self.transcriptView textInRange:range] ?: @"";
        prefill = [prefill stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加待办"
                                                                   message:@"只有你确认的内容才会保存，系统不会自动生成待办。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"要做什么";
        field.text = prefill;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        typeof(self) self = weakSelf;
        if (!self) return;
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length == 0) {
            [AWToastView showMessage:@"请写下待办内容。" inView:self.view];
            return;
        }
        [self saveActionWithText:text];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)saveActionWithText:(NSString *)text {
    NSDictionary *detail = self.detail ?: self.item;
    NSString *fileID = [detail[@"id"] isKindOfClass:NSString.class] ? detail[@"id"] : @"";
    if (fileID.length == 0) {
        [AWToastView showMessage:@"缺少录音标识。" inView:self.view];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self.client createActionForRecording:fileID text:text completion:^(BOOL success, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (!success) {
            [AWToastView showMessage:error.localizedDescription ?: @"无法添加待办" inView:self.view];
            return;
        }
        [AWToastView showMessage:@"已添加待办，可在「待办」里查看。" inView:self.view];
        self.selectedTranscriptText = @"";
        if (self.actionsEmptyLabel.superview == self.actionsStack) {
            [self.actionsStack removeArrangedSubview:self.actionsEmptyLabel];
            [self.actionsEmptyLabel removeFromSuperview];
        }
        [self.actionsStack addArrangedSubview:[self labelForAction:@{ @"text": text, @"done": @NO }]];
    }];
}

- (void)playTapped {
    if (self.audioPlayer) {
        [self togglePlayback];
        return;
    }
    if (self.downloading) return;
    self.downloading = YES;
    self.playButton.enabled = NO;
    [self.playButton setTitle:@"准备音频…" forState:UIControlStateNormal];
    NSDictionary *detail = self.detail ?: self.item;
    NSString *fileID = detail[@"id"];
    NSString *name = [detail[@"name"] isKindOfClass:NSString.class] ? detail[@"name"] : @"audio.mp3";
    NSString *suffix = name.pathExtension.length ? name.pathExtension : @"mp3";
    NSString *destination = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"aw-library-%@.%@", fileID, suffix]];
    if ([[NSFileManager defaultManager] fileExistsAtPath:destination]) {
        self.downloading = NO;
        self.playButton.enabled = YES;
        [self preparePlayerAtPath:destination];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [self.client downloadAudio:fileID toPath:destination completion:^(BOOL success, NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self.downloading = NO;
        self.playButton.enabled = YES;
        [self updatePlayerButton];
        if (!success) {
            [AWToastView showMessage:error.localizedDescription ?: @"无法下载音频" inView:self.view];
            return;
        }
        [self preparePlayerAtPath:destination];
    }];
}

- (void)preparePlayerAtPath:(NSString *)path {
    NSError *sessionError = nil;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeSpokenAudio options:0 error:&sessionError];
    [session setActive:YES error:&sessionError];

    NSError *error = nil;
    self.audioPlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&error];
    if (!self.audioPlayer) {
        [AWToastView showMessage:error.localizedDescription ?: @"这个音频无法播放" inView:self.view];
        return;
    }
    self.audioPlayer.delegate = self;
    self.audioPlayer.volume = 1.0;
    [self.audioPlayer prepareToPlay];

    self.playerPanel.hidden = NO;
    self.progressSlider.maximumValue = MAX(1.0, self.audioPlayer.duration);
    self.progressSlider.value = 0;
    self.currentTimeLabel.text = @"00:00";
    self.durationLabel.text = [self timeString:self.audioPlayer.duration];
    [self startProgressTimer];
    [self.audioPlayer play];
    [self updatePlayerButton];
}

- (void)startProgressTimer {
    [self.progressTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.progressTimer = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        typeof(self) self = weakSelf;
        if (!self || !self.audioPlayer) return;
        if (self.seeking) return;
        double duration = self.audioPlayer.duration;
        if (duration > 0) {
            self.progressSlider.maximumValue = duration;
            self.durationLabel.text = [self timeString:duration];
        }
        double current = self.audioPlayer.currentTime;
        self.progressSlider.value = current;
        self.currentTimeLabel.text = [self timeString:current];
        [self updatePlayerButton];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.progressTimer forMode:NSRunLoopCommonModes];
}

- (void)togglePlayback {
    if (self.audioPlayer.isPlaying) {
        [self.audioPlayer pause];
        AWReassertBackgroundMonitoring();
    } else {
        [self.audioPlayer play];
    }
    [self updatePlayerButton];
}

- (void)updatePlayerButton {
    if (!self.audioPlayer) return;
    BOOL playing = self.audioPlayer.isPlaying;
    [self.playButton setTitle:(playing ? @"暂停" : @"播放") forState:UIControlStateNormal];
    [self.playButton setImage:AWIcon(playing ? @"pause.fill" : @"play.fill", 15, UIFontWeightSemibold) forState:UIControlStateNormal];
}

- (NSString *)timeString:(NSTimeInterval)seconds {
    NSInteger total = MAX(0, (NSInteger)seconds);
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)sliderTouchDown {
    self.seeking = YES;
    self.wasPlayingBeforeSeek = self.audioPlayer.isPlaying;
    [self.audioPlayer pause];
    AWReassertBackgroundMonitoring();
}

- (void)sliderChanged {
    self.currentTimeLabel.text = [self timeString:self.progressSlider.value];
}

- (void)sliderTouchUp {
    if (!self.audioPlayer) {
        self.seeking = NO;
        return;
    }
    self.audioPlayer.currentTime = self.progressSlider.value;
    self.currentTimeLabel.text = [self timeString:self.progressSlider.value];
    self.seeking = NO;
    if (self.wasPlayingBeforeSeek) [self.audioPlayer play];
    [self updatePlayerButton];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    [self.progressTimer invalidate];
    self.progressTimer = nil;
    player.currentTime = 0;
    self.progressSlider.value = 0;
    self.currentTimeLabel.text = @"00:00";
    [self updatePlayerButton];
    AWReassertBackgroundMonitoring();
}

- (void)dealloc {
    [_progressTimer invalidate];
    [_audioPlayer stop];
    [_client cancel];
    [[AVAudioSession sharedInstance] setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
    AWReassertBackgroundMonitoring();
}

@end
