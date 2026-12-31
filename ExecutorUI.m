// ExecutorUI.m — وەرزی نوێ، شوشەیی و ئاسانتر بۆ بەکارهێنان

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "Executor.h"

#pragma mark - ڕەنگەکان

static UIColor *cDeep(void)   { return [UIColor colorWithRed:0.06 green:0.06 blue:0.08 alpha:1]; }
static UIColor *cLight(void)  { return [UIColor colorWithWhite:0.96 alpha:1]; }
static UIColor *cDim(void)    { return [UIColor colorWithWhite:0.58 alpha:1]; }
static UIColor *cAccent(void) { return [UIColor colorWithRed:0.10 green:0.80 blue:0.58 alpha:1]; }
static UIColor *cDanger(void) { return [UIColor colorWithRed:0.95 green:0.36 blue:0.36 alpha:1]; }
static UIColor *cHair(void)   { return [UIColor colorWithWhite:1.0 alpha:0.10]; }

#pragma mark - ڕێگاکان

static NSString *ollieBase(void) {
    NSString *base = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/OllieExec"];
    [[NSFileManager defaultManager] createDirectoryAtPath:base
                              withIntermediateDirectories:YES attributes:nil error:nil];
    return base;
}
static NSString *scriptsDir(void) {
    NSString *dir = [ollieBase() stringByAppendingPathComponent:@"scripts"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
static NSString *configPath(void) {
    return [ollieBase() stringByAppendingPathComponent:@"config.plist"];
}
static NSString *draftPath(void) {
    return [ollieBase() stringByAppendingPathComponent:@"draft.lua"];
}

#pragma mark - سکریپتە ئامادەکان

static NSArray<NSDictionary<NSString *, NSString *> *> *builtInScripts(void) {
    return @[
        @{@"name": @"Hello ollie",
          @"code": @"print(\"hello from ollie exec\")"},
        @{@"name": @"LocalPlayer info",
          @"code": @"local lp = game:GetService(\"Players\").LocalPlayer\nprint(lp.Name, lp.UserId)\nprint(\"Place:\", game.PlaceId)"},
        @{@"name": @"Players list",
          @"code": @"for _, p in ipairs(game:GetService(\"Players\"):GetPlayers()) do\n    print(p.Name, p.UserId)\nend"},
        @{@"name": @"Character parts",
          @"code": @"local char = game:GetService(\"Players\").LocalPlayer.Character\nif char then\n    for _, v in ipairs(char:GetDescendants()) do\n        if v:IsA(\"BasePart\") then print(v.Name) end\n    end\nend"},
        @{@"name": @"WalkSpeed 32",
          @"code": @"local char = game:GetService(\"Players\").LocalPlayer.Character\nif char then\n    local h = char:FindFirstChildOfClass(\"Humanoid\")\n    if h then h.WalkSpeed = 32; print(\"speeds up\") end\nend"},
        @{@"name": @"JumpPower 80",
          @"code": @"local char = game:GetService(\"Players\").LocalPlayer.Character\nif char then\n    local h = char:FindFirstChildOfClass(\"Humanoid\")\n    if h then h.JumpPower = 80; print(\"jump set\") end\nend"},
    ];
}

#pragma mark - پێشەکییەکان

@class ExecWindow, ExecPanel, FloatButton, ScriptCell;

static ExecWindow *gWin = nil;
static ExecPanel *gPanel = nil;
static FloatButton *gFloat = nil;

static void savePanelState(BOOL visible, CGPoint pos, CGFloat w, CGFloat h);
static NSDictionary *loadPanelState(void);
static void showPanel(BOOL animate);
static void hidePanel(void);

#pragma mark - FloatButton

@interface FloatButton : UIButton
@end

@implementation FloatButton
- (instancetype)initWithFrame:(CGRect)f {
    self = [super initWithFrame:f];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithRed:0.10 green:0.10 blue:0.14 alpha:0.92];
    self.layer.cornerRadius = f.size.width / 2.0;
    self.layer.borderWidth = 1.5;
    self.layer.borderColor = cAccent().CGColor;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.7;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, 2);
    [self setTitle:@"O" forState:UIControlStateNormal];
    [self setTitleColor:cAccent() forState:UIControlStateNormal];
    self.titleLabel.font = [UIFont monospacedSystemFontOfSize:18 weight:UIFontWeightBold];
    return self;
}
@end

#pragma mark - ScriptCell

@interface ScriptCell : UIButton
@property (nonatomic, strong) UILabel *nameLbl;
@property (nonatomic, strong) UILabel *subLbl;
@end

@implementation ScriptCell
- (instancetype)initWithTitle:(NSString *)title subtitle:(NSString *)subtitle {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.layer.cornerRadius = 10;
    self.layer.borderWidth = 1;
    self.layer.borderColor = cHair().CGColor;
    self.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;

    self.nameLbl = [UILabel new];
    self.nameLbl.text = title;
    self.nameLbl.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightSemibold];
    self.nameLbl.textColor = cLight();
    self.nameLbl.userInteractionEnabled = NO;
    self.nameLbl.translatesAutoresizingMaskIntoConstraints = NO;

    self.subLbl = [UILabel new];
    self.subLbl.text = subtitle;
    self.subLbl.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.subLbl.textColor = cDim();
    self.subLbl.userInteractionEnabled = NO;
    self.subLbl.translatesAutoresizingMaskIntoConstraints = NO;

    [self addSubview:self.nameLbl];
    [self addSubview:self.subLbl];

    [NSLayoutConstraint activateConstraints:@[
        [self.nameLbl.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
        [self.nameLbl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
        [self.nameLbl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
        [self.subLbl.topAnchor constraintEqualToAnchor:self.nameLbl.bottomAnchor constant:2],
        [self.subLbl.leadingAnchor constraintEqualToAnchor:self.nameLbl.leadingAnchor],
        [self.subLbl.trailingAnchor constraintEqualToAnchor:self.nameLbl.trailingAnchor],
        [self.subLbl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
    ]];
    return self;
}
@end

#pragma mark - ExecPanel

@interface ExecPanel : UIView <UITextViewDelegate>
@property (nonatomic, strong) UIVisualEffectView *glass;
@property (nonatomic, strong) UIView *topBar;
@property (nonatomic, strong) UIView *dot;
@property (nonatomic, strong) UILabel *titleLbl;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UISegmentedControl *tabs;
@property (nonatomic, strong) UIView *content;
@property (nonatomic, strong) UITextView *editor;
@property (nonatomic, strong) UITextView *console;
@property (nonatomic, strong) UIScrollView *savedScroll;
@property (nonatomic, strong) UIView *consoleHeader;
@property (nonatomic, strong) UITextField *filterField;
@property (nonatomic, strong) UIButton *autoscrollBtn, *latestCopyBtn;
@property (nonatomic, strong) UILabel *statusLbl;
@property (nonatomic, strong) UIButton *clearBtn, *scriptCopyBtn, *saveBtn, *execBtn;
@property (nonatomic, strong) UIActivityIndicatorView *spin;
@property (nonatomic, strong) NSMutableString *logBuf;
@property (nonatomic, strong) NSMutableArray<NSString *> *logLines;
@property (nonatomic, assign) NSInteger currentTab;
@property (nonatomic, assign) BOOL autoscroll;
@property (nonatomic, assign) CGPoint panStart;
@end

@implementation ExecPanel

- (instancetype)init {
    self = [super initWithFrame:CGRectMake(20, 80, 340, 500)];
    if (!self) return nil;
    self.backgroundColor = [UIColor clearColor];
    self.logBuf = [NSMutableString string];
    self.logLines = [NSMutableArray array];
    self.autoscroll = YES;
    self.currentTab = 0;

    [self buildUI];
    [self gestures];
    [self loadDraft];
    [self refreshStatus];

    __weak typeof(self) w = self;
    gOnLog = ^(NSString *m) {
        dispatch_async(dispatch_get_main_queue(), ^{ [w log:m]; });
    };
    return self;
}

- (void)buildUI {
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    self.glass = [[UIVisualEffectView alloc] initWithEffect:blur];
    self.glass.translatesAutoresizingMaskIntoConstraints = NO;
    self.glass.layer.cornerRadius = 18;
    self.glass.clipsToBounds = YES;
    self.glass.layer.borderWidth = 1;
    self.glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
    [self addSubview:self.glass];

    UIView *tint = [UIView new];
    tint.translatesAutoresizingMaskIntoConstraints = NO;
    tint.backgroundColor = [UIColor colorWithRed:0.05 green:0.05 blue:0.07 alpha:0.55];
    [self.glass.contentView addSubview:tint];

    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.75;
    self.layer.shadowRadius = 22;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.layer.masksToBounds = NO;

    UIView *root = self.glass.contentView;

    [NSLayoutConstraint activateConstraints:@[
        [self.glass.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.glass.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [self.glass.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.glass.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [tint.topAnchor constraintEqualToAnchor:root.topAnchor],
        [tint.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [tint.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [tint.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
    ]];

    self.topBar = [UIView new];
    self.topBar.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.topBar];

    self.dot = [UIView new];
    self.dot.backgroundColor = cAccent();
    self.dot.layer.cornerRadius = 4;
    self.dot.translatesAutoresizingMaskIntoConstraints = NO;
    [self.topBar addSubview:self.dot];

    self.titleLbl = [UILabel new];
    self.titleLbl.text = @"ollie exec";
    self.titleLbl.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightSemibold];
    self.titleLbl.textColor = cLight();
    self.titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [self.topBar addSubview:self.titleLbl];

    self.closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:cDanger() forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    [self.closeBtn addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.closeBtn];

    [NSLayoutConstraint activateConstraints:@[
        [self.topBar.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.topBar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.topBar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [self.topBar.heightAnchor constraintEqualToConstant:46],

        [self.dot.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:14],
        [self.dot.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.dot.widthAnchor constraintEqualToConstant:8],
        [self.dot.heightAnchor constraintEqualToConstant:8],

        [self.titleLbl.leadingAnchor constraintEqualToAnchor:self.dot.trailingAnchor constant:10],
        [self.titleLbl.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],

        [self.closeBtn.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-8],
        [self.closeBtn.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.closeBtn.widthAnchor constraintEqualToConstant:36],
        [self.closeBtn.heightAnchor constraintEqualToConstant:36],
    ]];

    self.tabs = [[UISegmentedControl alloc] initWithItems:@[@"Script", @"Console", @"Saved"]];
    self.tabs.translatesAutoresizingMaskIntoConstraints = NO;
    self.tabs.selectedSegmentIndex = 0;
    self.tabs.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.tabs.selectedSegmentTintColor = cAccent();
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cLight(),
                                         NSFontAttributeName: [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightSemibold]}
                             forState:UIControlStateNormal];
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cDeep(),
                                         NSFontAttributeName: [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightBold]}
                             forState:UIControlStateSelected];
    [self.tabs addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
    [root addSubview:self.tabs];

    [NSLayoutConstraint activateConstraints:@[
        [self.tabs.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor constant:2],
        [self.tabs.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.tabs.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],
        [self.tabs.heightAnchor constraintEqualToConstant:34],
    ]];

    self.content = [UIView new];
    self.content.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.content];

    self.editor = [[UITextView alloc] init];
    self.editor.translatesAutoresizingMaskIntoConstraints = NO;
    self.editor.backgroundColor = [UIColor colorWithWhite:1 alpha:0.03];
    self.editor.textColor = cLight();
    self.editor.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.editor.layer.cornerRadius = 10;
    self.editor.layer.borderWidth = 1;
    self.editor.layer.borderColor = cHair().CGColor;
    self.editor.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.editor.autocorrectionType = UITextAutocorrectionTypeNo;
    self.editor.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.editor.keyboardType = UIKeyboardTypeASCIICapable;
    self.editor.delegate = self;
    self.editor.text = @"print(\"hello from ollie exec\")\n";
    [self.content addSubview:self.editor];

    self.consoleHeader = [UIView new];
    self.consoleHeader.translatesAutoresizingMaskIntoConstraints = NO;
    self.consoleHeader.hidden = YES;
    [self.content addSubview:self.consoleHeader];

    self.latestCopyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.latestCopyBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.latestCopyBtn setTitle:@"⧉ Copy" forState:UIControlStateNormal];
    [self.latestCopyBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.latestCopyBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.latestCopyBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.latestCopyBtn.layer.cornerRadius = 8;
    self.latestCopyBtn.layer.borderWidth = 1;
    self.latestCopyBtn.layer.borderColor = cHair().CGColor;
    [self.latestCopyBtn addTarget:self action:@selector(copyLog) forControlEvents:UIControlEventTouchUpInside];
    [self.consoleHeader addSubview:self.latestCopyBtn];

    self.filterField = [[UITextField alloc] init];
    self.filterField.translatesAutoresizingMaskIntoConstraints = NO;
    self.filterField.placeholder = @"filter log…";
    self.filterField.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.filterField.textColor = cLight();
    self.filterField.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.filterField.layer.cornerRadius = 8;
    self.filterField.layer.borderWidth = 1;
    self.filterField.layer.borderColor = cHair().CGColor;
    self.filterField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.filterField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.filterField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.filterField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 8)];
    self.filterField.leftViewMode = UITextFieldViewModeAlways;
    self.filterField.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 8)];
    self.filterField.rightViewMode = UITextFieldViewModeAlways;
    [self.filterField addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventEditingChanged];
    [self.consoleHeader addSubview:self.filterField];

    self.autoscrollBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.autoscrollBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.autoscrollBtn setTitle:@"↓ Auto" forState:UIControlStateNormal];
    [self.autoscrollBtn setTitleColor:cAccent() forState:UIControlStateNormal];
    self.autoscrollBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.autoscrollBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.autoscrollBtn.layer.cornerRadius = 8;
    self.autoscrollBtn.layer.borderWidth = 1;
    self.autoscrollBtn.layer.borderColor = cAccent().CGColor;
    [self.autoscrollBtn addTarget:self action:@selector(toggleAutoscroll) forControlEvents:UIControlEventTouchUpInside];
    [self.consoleHeader addSubview:self.autoscrollBtn];

    self.console = [[UITextView alloc] init];
    self.console.translatesAutoresizingMaskIntoConstraints = NO;
    self.console.backgroundColor = [UIColor colorWithWhite:1 alpha:0.03];
    self.console.textColor = cLight();
    self.console.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.console.layer.cornerRadius = 10;
    self.console.layer.borderWidth = 1;
    self.console.layer.borderColor = cHair().CGColor;
    self.console.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.console.editable = NO;
    self.console.hidden = YES;
    self.console.text = @"(no output yet — press Run on the Script tab)";
    [self.content addSubview:self.console];

    self.savedScroll = [[UIScrollView alloc] init];
    self.savedScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.savedScroll.backgroundColor = [UIColor clearColor];
    self.savedScroll.hidden = YES;
    self.savedScroll.showsVerticalScrollIndicator = YES;
    self.savedScroll.alwaysBounceVertical = YES;
    [self.content addSubview:self.savedScroll];

    [NSLayoutConstraint activateConstraints:@[
        [self.content.topAnchor constraintEqualToAnchor:self.tabs.bottomAnchor constant:8],
        [self.content.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.content.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [self.editor.topAnchor constraintEqualToAnchor:self.content.topAnchor],
        [self.editor.leadingAnchor constraintEqualToAnchor:self.content.leadingAnchor],
        [self.editor.trailingAnchor constraintEqualToAnchor:self.content.trailingAnchor],
        [self.editor.bottomAnchor constraintEqualToAnchor:self.content.bottomAnchor],

        [self.consoleHeader.topAnchor constraintEqualToAnchor:self.content.topAnchor],
        [self.consoleHeader.leadingAnchor constraintEqualToAnchor:self.content.leadingAnchor],
        [self.consoleHeader.trailingAnchor constraintEqualToAnchor:self.content.trailingAnchor],
        [self.consoleHeader.heightAnchor constraintEqualToConstant:32],

        [self.latestCopyBtn.leadingAnchor constraintEqualToAnchor:self.consoleHeader.leadingAnchor],
        [self.latestCopyBtn.topAnchor constraintEqualToAnchor:self.consoleHeader.topAnchor],
        [self.latestCopyBtn.bottomAnchor constraintEqualToAnchor:self.consoleHeader.bottomAnchor],
        [self.latestCopyBtn.widthAnchor constraintEqualToConstant:66],

        [self.autoscrollBtn.trailingAnchor constraintEqualToAnchor:self.consoleHeader.trailingAnchor],
        [self.autoscrollBtn.topAnchor constraintEqualToAnchor:self.consoleHeader.topAnchor],
        [self.autoscrollBtn.bottomAnchor constraintEqualToAnchor:self.consoleHeader.bottomAnchor],
        [self.autoscrollBtn.widthAnchor constraintEqualToConstant:66],

        [self.filterField.leadingAnchor constraintEqualToAnchor:self.latestCopyBtn.trailingAnchor constant:6],
        [self.filterField.trailingAnchor constraintEqualToAnchor:self.autoscrollBtn.leadingAnchor constant:-6],
        [self.filterField.topAnchor constraintEqualToAnchor:self.consoleHeader.topAnchor],
        [self.filterField.bottomAnchor constraintEqualToAnchor:self.consoleHeader.bottomAnchor],

        [self.console.topAnchor constraintEqualToAnchor:self.consoleHeader.bottomAnchor constant:6],
        [self.console.leadingAnchor constraintEqualToAnchor:self.content.leadingAnchor],
        [self.console.trailingAnchor constraintEqualToAnchor:self.content.trailingAnchor],
        [self.console.bottomAnchor constraintEqualToAnchor:self.content.bottomAnchor],

        [self.savedScroll.topAnchor constraintEqualToAnchor:self.content.topAnchor],
        [self.savedScroll.leadingAnchor constraintEqualToAnchor:self.content.leadingAnchor],
        [self.savedScroll.trailingAnchor constraintEqualToAnchor:self.content.trailingAnchor],
        [self.savedScroll.bottomAnchor constraintEqualToAnchor:self.content.bottomAnchor],
    ]];

    self.statusLbl = [UILabel new];
    self.statusLbl.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLbl.text = @"ready";
    self.statusLbl.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    self.statusLbl.textColor = cDim();
    [root addSubview:self.statusLbl];

    [NSLayoutConstraint activateConstraints:@[
        [self.statusLbl.topAnchor constraintEqualToAnchor:self.content.bottomAnchor constant:6],
        [self.statusLbl.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [self.statusLbl.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [self.statusLbl.heightAnchor constraintEqualToConstant:14],
    ]];

    UIView *actionBar = [UIView new];
    actionBar.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:actionBar];

    self.clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.clearBtn setTitle:@"Clear" forState:UIControlStateNormal];
    [self.clearBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.clearBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.clearBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.clearBtn.layer.cornerRadius = 9;
    self.clearBtn.layer.borderWidth = 1;
    self.clearBtn.layer.borderColor = cHair().CGColor;
    [self.clearBtn addTarget:self action:@selector(clear) forControlEvents:UIControlEventTouchUpInside];
    [actionBar addSubview:self.clearBtn];

    self.scriptCopyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.scriptCopyBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scriptCopyBtn setTitle:@"Copy" forState:UIControlStateNormal];
    [self.scriptCopyBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.scriptCopyBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.scriptCopyBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.scriptCopyBtn.layer.cornerRadius = 9;
    self.scriptCopyBtn.layer.borderWidth = 1;
    self.scriptCopyBtn.layer.borderColor = cHair().CGColor;
    [self.scriptCopyBtn addTarget:self action:@selector(copyCurrent) forControlEvents:UIControlEventTouchUpInside];
    [actionBar addSubview:self.scriptCopyBtn];

    self.saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.saveBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.saveBtn setTitle:@"Save" forState:UIControlStateNormal];
    [self.saveBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.saveBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.saveBtn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    self.saveBtn.layer.cornerRadius = 9;
    self.saveBtn.layer.borderWidth = 1;
    self.saveBtn.layer.borderColor = cHair().CGColor;
    [self.saveBtn addTarget:self action:@selector(saveScript) forControlEvents:UIControlEventTouchUpInside];
    [actionBar addSubview:self.saveBtn];

    self.execBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.execBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.execBtn setTitle:@"▶ Run" forState:UIControlStateNormal];
    [self.execBtn setTitleColor:cDeep() forState:UIControlStateNormal];
    self.execBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    self.execBtn.backgroundColor = cAccent();
    self.execBtn.layer.cornerRadius = 9;
    self.execBtn.layer.shadowColor = cAccent().CGColor;
    self.execBtn.layer.shadowOpacity = 0.4;
    self.execBtn.layer.shadowRadius = 8;
    self.execBtn.layer.shadowOffset = CGSizeZero;
    [self.execBtn addTarget:self action:@selector(exec) forControlEvents:UIControlEventTouchUpInside];
    [actionBar addSubview:self.execBtn];

    self.spin = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spin.translatesAutoresizingMaskIntoConstraints = NO;
    self.spin.color = cDeep();
    self.spin.hidesWhenStopped = YES;
    [self.execBtn addSubview:self.spin];

    [NSLayoutConstraint activateConstraints:@[
        [actionBar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:10],
        [actionBar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-10],
        [actionBar.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-10],
        [actionBar.heightAnchor constraintEqualToConstant:46],

        [self.clearBtn.leadingAnchor constraintEqualToAnchor:actionBar.leadingAnchor],
        [self.clearBtn.topAnchor constraintEqualToAnchor:actionBar.topAnchor],
        [self.clearBtn.bottomAnchor constraintEqualToAnchor:actionBar.bottomAnchor],
        [self.clearBtn.widthAnchor constraintEqualToConstant:52],

        [self.scriptCopyBtn.leadingAnchor constraintEqualToAnchor:self.clearBtn.trailingAnchor constant:6],
        [self.scriptCopyBtn.topAnchor constraintEqualToAnchor:actionBar.topAnchor],
        [self.scriptCopyBtn.bottomAnchor constraintEqualToAnchor:actionBar.bottomAnchor],
        [self.scriptCopyBtn.widthAnchor constraintEqualToConstant:52],

        [self.saveBtn.leadingAnchor constraintEqualToAnchor:self.scriptCopyBtn.trailingAnchor constant:6],
        [self.saveBtn.topAnchor constraintEqualToAnchor:actionBar.topAnchor],
        [self.saveBtn.bottomAnchor constraintEqualToAnchor:actionBar.bottomAnchor],
        [self.saveBtn.widthAnchor constraintEqualToConstant:52],

        [self.execBtn.leadingAnchor constraintEqualToAnchor:self.saveBtn.trailingAnchor constant:6],
        [self.execBtn.topAnchor constraintEqualToAnchor:actionBar.topAnchor],
        [self.execBtn.bottomAnchor constraintEqualToAnchor:actionBar.bottomAnchor],
        [self.execBtn.trailingAnchor constraintEqualToAnchor:actionBar.trailingAnchor],

        [self.spin.centerYAnchor constraintEqualToAnchor:self.execBtn.centerYAnchor],
        [self.spin.trailingAnchor constraintEqualToAnchor:self.execBtn.trailingAnchor constant:-8],
    ]];

    [self.content.bottomAnchor constraintEqualToAnchor:self.statusLbl.topAnchor constant:-6].active = YES;
}

- (void)gestures {
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
    [self.topBar addGestureRecognizer:pan];
    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinch:)];
    [self.topBar addGestureRecognizer:pinch];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    if (g.state == UIGestureRecognizerStateBegan) self.panStart = self.frame.origin;
    self.frame = CGRectMake(self.panStart.x + t.x, self.panStart.y + t.y,
                            self.frame.size.width, self.frame.size.height);
    [g setTranslation:CGPointZero inView:self.superview];
    if (g.state == UIGestureRecognizerStateEnded) {
        savePanelState(!self.hidden, self.frame.origin, self.frame.size.width, self.frame.size.height);
    }
}

- (void)pinch:(UIPinchGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateChanged) {
        CGFloat s = g.scale;
        CGRect f = self.frame;
        CGFloat nw = f.size.width * s, nh = f.size.height * s;
        if (nw < 260 || nh < 340 || nw > 720 || nh > 940) return;
        self.frame = CGRectMake(f.origin.x, f.origin.y, nw, nh);
        g.scale = 1.0;
    }
    if (g.state == UIGestureRecognizerStateEnded) {
        savePanelState(!self.hidden, self.frame.origin, self.frame.size.width, self.frame.size.height);
    }
}

- (void)tabChanged {
    NSInteger idx = self.tabs.selectedSegmentIndex;
    self.currentTab = idx;
    self.editor.hidden = idx != 0;
    self.console.hidden = idx != 1;
    self.consoleHeader.hidden = idx != 1;
    self.savedScroll.hidden = idx != 2;
    if (idx == 2) [self refreshSaved];
    [self refreshStatus];
}

- (void)refreshStatus {
    if (self.currentTab == 0) {
        self.statusLbl.text = [NSString stringWithFormat:@"%lu bytes · script",
                               (unsigned long)self.editor.text.length];
    } else if (self.currentTab == 1) {
        self.statusLbl.text = [NSString stringWithFormat:@"%lu lines · log",
                               (unsigned long)self.logLines.count];
    } else {
        NSArray *f = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:scriptsDir() error:nil];
        NSUInteger cnt = 0;
        for (NSString *x in f) {
            if ([[x.pathExtension lowercaseString] isEqualToString:@"lua"]) cnt++;
        }
        self.statusLbl.text = [NSString stringWithFormat:@"%lu saved scripts", (unsigned long)cnt];
    }
}

- (void)refreshSaved {
    for (UIView *v in self.savedScroll.subviews) [v removeFromSuperview];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 6;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.savedScroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.savedScroll.contentLayoutGuide.topAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:self.savedScroll.contentLayoutGuide.leadingAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:self.savedScroll.contentLayoutGuide.bottomAnchor],
        [stack.widthAnchor constraintEqualToAnchor:self.savedScroll.frameLayoutGuide.widthAnchor],
    ]];

    UILabel *h1 = [UILabel new];
    h1.text = @"BUILT-IN";
    h1.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold];
    h1.textColor = cDim();
    [h1.heightAnchor constraintEqualToConstant:18].active = YES;
    [stack addArrangedSubview:h1];

    __weak typeof(self) w = self;
    for (NSDictionary *s in builtInScripts()) {
        ScriptCell *cell = [[ScriptCell alloc] initWithTitle:s[@"name"] subtitle:@"tap to load"];
        [cell.heightAnchor constraintEqualToConstant:52].active = YES;
        NSString *code = s[@"code"];
        [cell addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
            [w loadScript:code];
        }] forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:cell];
    }

    UILabel *h2 = [UILabel new];
    h2.text = @"SAVED";
    h2.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightBold];
    h2.textColor = cDim();
    [h2.heightAnchor constraintEqualToConstant:18].active = YES;
    [stack addArrangedSubview:h2];

    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:scriptsDir() error:nil];
    NSMutableArray *luaFiles = [NSMutableArray array];
    for (NSString *f in files) {
        if ([[f.pathExtension lowercaseString] isEqualToString:@"lua"]) [luaFiles addObject:f];
    }
    [luaFiles sortUsingSelector:@selector(compare:)];

    if (luaFiles.count == 0) {
        UILabel *empty = [UILabel new];
        empty.text = @"no saved scripts yet";
        empty.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
        empty.textColor = cDim();
        [empty.heightAnchor constraintEqualToConstant:20].active = YES;
        [stack addArrangedSubview:empty];
    } else {
        for (NSString *fname in luaFiles) {
            NSString *path = [scriptsDir() stringByAppendingPathComponent:fname];
            NSString *name = [fname stringByDeletingPathExtension];
            ScriptCell *cell = [[ScriptCell alloc] initWithTitle:name subtitle:fname];
            [cell.heightAnchor constraintEqualToConstant:52].active = YES;
            [cell addAction:[UIAction actionWithHandler:^(__kindof UIAction *a) {
                NSString *code = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
                if (code) [w loadScript:code];
            }] forControlEvents:UIControlEventTouchUpInside];

            UILongPressGestureRecognizer *lpg = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                             action:@selector(deleteSaved:)];
            objc_setAssociatedObject(lpg, "path", path, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [cell addGestureRecognizer:lpg];

            [stack addArrangedSubview:cell];
        }
    }
}

- (void)deleteSaved:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSString *path = objc_getAssociatedObject(g, "path");
    if (!path) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Delete script?"
                                                                 message:path.lastPathComponent
                                                          preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        [self refreshSaved];
        [self refreshStatus];
    }]];
    UIViewController *vc = [self topVC];
    if (vc) [vc presentViewController:ac animated:YES completion:nil];
}

- (void)loadScript:(NSString *)code {
    self.tabs.selectedSegmentIndex = 0;
    [self tabChanged];
    self.editor.text = code;
    [self saveDraft];
    [self refreshStatus];
}

- (void)loadDraft {
    NSString *draft = [NSString stringWithContentsOfFile:draftPath() encoding:NSUTF8StringEncoding error:nil];
    if (draft.length) self.editor.text = draft;
}

- (void)saveDraft {
    [self.editor.text writeToFile:draftPath() atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

- (void)filterChanged {
    [self rebuildConsoleDisplay];
}

- (void)rebuildConsoleDisplay {
    if (self.logLines.count == 0) {
        self.console.text = @"(no output yet — press Run on the Script tab)";
        return;
    }
    NSString *q = self.filterField.text;
    if (q.length > 0) {
        NSString *ql = q.lowercaseString;
        NSMutableArray *keep = [NSMutableArray array];
        for (NSString *line in self.logLines) {
            if ([line.lowercaseString containsString:ql]) [keep addObject:line];
        }
        self.console.text = [keep componentsJoinedByString:@"\n"];
    } else {
        self.console.text = [self.logLines componentsJoinedByString:@"\n"];
    }
    if (self.autoscroll && self.console.text.length && !self.console.hidden) {
        [self.console scrollRangeToVisible:NSMakeRange(self.console.text.length - 1, 1)];
    }
}

- (void)toggleAutoscroll {
    self.autoscroll = !self.autoscroll;
    [self.autoscrollBtn setTitleColor:(self.autoscroll ? cAccent() : cDim()) forState:UIControlStateNormal];
    self.autoscrollBtn.layer.borderColor = (self.autoscroll ? cAccent() : cHair()).CGColor;
}

- (void)copyLog {
    NSString *last = self.logLines.lastObject ?: @"";
    [UIPasteboard generalPasteboard].string = last;
    [self flashTitle:@"copied latest line"];
}

- (void)copyCurrent {
    if (self.currentTab == 1) {
        [UIPasteboard generalPasteboard].string = self.console.text ?: @"";
        [self flashTitle:@"copied log"];
    } else {
        [UIPasteboard generalPasteboard].string = self.editor.text ?: @"";
        [self flashTitle:@"copied script"];
    }
}

- (void)flashTitle:(NSString *)msg {
    NSString *old = self.titleLbl.text;
    self.titleLbl.text = msg;
    self.titleLbl.textColor = cAccent();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.1 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.titleLbl.text = old;
        self.titleLbl.textColor = cLight();
    });
}

- (void)saveScript {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Save script"
                                                                 message:@"name (no extension)"
                                                          preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"myscript";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *name = ac.textFields.firstObject.text ?: @"";
        name = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) return;
        if (![name hasSuffix:@".lua"]) name = [name stringByAppendingString:@".lua"];
        NSString *path = [scriptsDir() stringByAppendingPathComponent:name];
        [self.editor.text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        [self log:[NSString stringWithFormat:@"saved: %@", name]];
        [self refreshStatus];
    }]];
    UIViewController *vc = [self topVC];
    if (vc) [vc presentViewController:ac animated:YES completion:nil];
}

- (void)clear {
    if (self.currentTab == 1) {
        [self.logLines removeAllObjects];
        [self.logBuf setString:@""];
        [self rebuildConsoleDisplay];
        [self refreshStatus];
    } else if (self.currentTab == 0) {
        self.editor.text = @"";
        [self saveDraft];
        [self refreshStatus];
    }
}

- (void)exec {
    NSString *code = self.editor.text;
    if (!code.length) return;
    [self saveDraft];
    [self.tabs setSelectedSegmentIndex:1];
    [self tabChanged];
    [self.spin startAnimating];
    self.execBtn.titleLabel.alpha = 0.0;
    [self log:[NSString stringWithFormat:@">>> %lu bytes", (unsigned long)code.length]];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        execLua(code);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self.spin stopAnimating];
            self.execBtn.titleLabel.alpha = 1.0;
        });
    });
}

- (void)log:(NSString *)m {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.logLines addObject:m ?: @""];
        if (self.logLines.count > 2000) {
            [self.logLines removeObjectsInRange:NSMakeRange(0, 500)];
        }
        [self.logBuf setString:[self.logLines componentsJoinedByString:@"\n"]];
        [self rebuildConsoleDisplay];
        if (self.currentTab == 1) [self refreshStatus];
    });
}

- (void)textViewDidChange:(UITextView *)textView {
    if (textView == self.editor) {
        [self saveDraft];
        [self refreshStatus];
    }
}

- (void)close {
    if (gPanel) {
        gPanel.hidden = YES;
        savePanelState(NO, gPanel.frame.origin, gPanel.frame.size.width, gPanel.frame.size.height);
    }
}

- (UIViewController *)topVC {
    UIViewController *vc = nil;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) {
            for (UIWindow *w in ((UIWindowScene *)s).windows) {
                if (w.rootViewController) { vc = w.rootViewController; break; }
            }
        }
        if (vc) break;
    }
    return vc;
}

@end

#pragma mark - ExecWindow

@interface ExecWindow : UIWindow
- (void)toggle;
- (void)floatPan:(UIPanGestureRecognizer *)g;
@end

@implementation ExecWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}
- (void)toggle {
    if (!gPanel) return;
    if (gPanel.hidden) showPanel(YES);
    else hidePanel();
}
- (void)floatPan:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.rootViewController.view];
    CGPoint c = gFloat.center;
    gFloat.center = CGPointMake(c.x + t.x, c.y + t.y);
    [g setTranslation:CGPointZero inView:self.rootViewController.view];
}
@end

#pragma mark - پاشەکەوتکردنی دۆخ

static void savePanelState(BOOL visible, CGPoint pos, CGFloat w, CGFloat h) {
    NSDictionary *d = @{@"visible": @(visible),
                        @"x": @(pos.x),
                        @"y": @(pos.y),
                        @"w": @(w),
                        @"h": @(h)};
    [d writeToFile:configPath() atomically:YES];
}

static NSDictionary *loadPanelState(void) {
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:configPath()];
    return d ?: @{};
}

static void showPanel(BOOL animate) {
    if (!gPanel) return;
    if (animate) {
        gPanel.alpha = 0;
        gPanel.transform = CGAffineTransformMakeScale(0.92, 0.92);
        gPanel.hidden = NO;
        [UIView animateWithDuration:0.22 animations:^{
            gPanel.alpha = 1;
            gPanel.transform = CGAffineTransformIdentity;
        }];
    } else {
        gPanel.hidden = NO;
    }
    savePanelState(YES, gPanel.frame.origin, gPanel.frame.size.width, gPanel.frame.size.height);
}

static void hidePanel(void) {
    if (!gPanel) return;
    [UIView animateWithDuration:0.18 animations:^{
        gPanel.alpha = 0;
        gPanel.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL finished) {
        if (gPanel) {
            gPanel.hidden = YES;
            gPanel.alpha = 1;
            gPanel.transform = CGAffineTransformIdentity;
        }
    }];
    savePanelState(NO, gPanel.frame.origin, gPanel.frame.size.width, gPanel.frame.size.height);
}

#pragma mark - UI entry points

void showExecutorUI(void) {
    if (gWin) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindowScene *scene = nil;
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)s; break; }
        }
        if (!scene) return;

        gWin = [[ExecWindow alloc] initWithWindowScene:scene];
        gWin.windowLevel = UIWindowLevelAlert + 10;
        gWin.backgroundColor = [UIColor clearColor];
        gWin.rootViewController = [[UIViewController alloc] init];
        gWin.rootViewController.view.backgroundColor = [UIColor clearColor];
        [gWin makeKeyAndVisible];

        NSDictionary *state = loadPanelState();
        CGFloat x = state[@"x"] ? [state[@"x"] floatValue] : 20;
        CGFloat y = state[@"y"] ? [state[@"y"] floatValue] : 90;
        CGFloat w = state[@"w"] ? [state[@"w"] floatValue] : 340;
        CGFloat h = state[@"h"] ? [state[@"h"] floatValue] : 500;

        gPanel = [[ExecPanel alloc] init];
        gPanel.frame = CGRectMake(x, y, w, h);
        [gWin.rootViewController.view addSubview:gPanel];

        gFloat = [[FloatButton alloc] initWithFrame:CGRectMake(16, 120, 44, 44)];
        [gFloat addTarget:gWin action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
        [gWin.rootViewController.view addSubview:gFloat];

        UIPanGestureRecognizer *fpan = [[UIPanGestureRecognizer alloc] initWithTarget:gWin
                                                                               action:@selector(floatPan:)];
        [gFloat addGestureRecognizer:fpan];

        if ([state[@"visible"] boolValue]) showPanel(NO);
        else {
            gPanel.hidden = NO;
            gPanel.tabs.selectedSegmentIndex = 1;
            [gPanel tabChanged];
        }
    });
}

void hideExecutorUI(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gPanel) gPanel.hidden = YES;
        if (gFloat) { [gFloat removeFromSuperview]; gFloat = nil; }
        if (gWin) { gWin.hidden = YES; gWin = nil; }
        gPanel = nil;
    });
}
