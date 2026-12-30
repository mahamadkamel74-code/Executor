#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "Executor.h"

static UIColor *cDeep()   { return [UIColor colorWithRed:0.05 green:0.05 blue:0.06 alpha:1]; }
static UIColor *cCard()   { return [UIColor colorWithRed:0.10 green:0.10 blue:0.12 alpha:1]; }
static UIColor *cLight()  { return [UIColor colorWithWhite:0.93 alpha:1]; }
static UIColor *cDim()    { return [UIColor colorWithWhite:0.55 alpha:1]; }
static UIColor *cAccent() { return [UIColor colorWithRed:0.06 green:0.72 blue:0.52 alpha:1]; }
static UIColor *cDanger() { return [UIColor colorWithRed:0.94 green:0.35 blue:0.35 alpha:1]; }

@interface ExecWindow : UIWindow @end
@implementation ExecWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return v == self ? nil : v;
}
@end

@interface ExecPanel : UIView
@property (nonatomic, strong) UIView *topBar;
@property (nonatomic, strong) UITextView *editor;
@property (nonatomic, strong) UITextView *console;
@property (nonatomic, strong) UIButton *execBtn, *clearBtn, *closeBtn;
@property (nonatomic, strong) UISegmentedControl *tabs;
@property (nonatomic, strong) NSMutableString *logBuf;
@property (nonatomic, assign) BOOL consoleMode;
@property (nonatomic, assign) CGPoint panStart;
@end

@implementation ExecPanel

- (instancetype)init {
    // iPhone default — 320×440
    self = [super initWithFrame:CGRectMake(20, 100, 320, 440)];
    if (!self) return nil;
    self.backgroundColor = cDeep();
    self.layer.cornerRadius = 14;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.6;
    self.layer.shadowRadius = 16;
    self.layer.shadowOffset = CGSizeMake(0, 6);
    self.clipsToBounds = YES;
    self.logBuf = [NSMutableString string];
    [self build];
    [self gestures];
    __weak typeof(self) w = self;
    gOnLog = ^(NSString *m) { dispatch_async(dispatch_get_main_queue(), ^{ [w log:m]; }); };
    return self;
}

- (void)build {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;

    self.topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 40)];
    self.topBar.backgroundColor = cCard();
    [self addSubview:self.topBar];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(12, 15, 10, 10)];
    dot.backgroundColor = cAccent();
    dot.layer.cornerRadius = 5;
    [self.topBar addSubview:dot];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(28, 0, 200, 40)];
    title.text = @"ollie exec";
    title.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightSemibold];
    title.textColor = cLight();
    [self.topBar addSubview:title];

    self.closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeBtn.frame = CGRectMake(W - 36, 6, 28, 28);
    [self.closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:cDanger() forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    [self.closeBtn addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.closeBtn];

    self.tabs = [[UISegmentedControl alloc] initWithItems:@[@"Script", @"Console"]];
    self.tabs.frame = CGRectMake(10, 48, W - 20, 30);
    self.tabs.selectedSegmentIndex = 0;
    self.tabs.backgroundColor = cCard();
    self.tabs.selectedSegmentTintColor = cAccent();
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cLight()} forState:UIControlStateNormal];
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cDeep()} forState:UIControlStateSelected];
    [self.tabs addTarget:self action:@selector(tab) forControlEvents:UIControlEventValueChanged];
    [self addSubview:self.tabs];

    CGFloat bodyY = 86, bodyH = H - bodyY - 96;
    self.editor = [[UITextView alloc] initWithFrame:CGRectMake(10, bodyY, W - 20, bodyH)];
    self.editor.backgroundColor = cCard();
    self.editor.textColor = cLight();
    self.editor.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.editor.layer.cornerRadius = 8;
    self.editor.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    self.editor.autocorrectionType = UITextAutocorrectionTypeNo;
    self.editor.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.editor.keyboardType = UIKeyboardTypeASCIICapable;
    self.editor.text = @"print(\"hello from ollie exec\")\n";
    [self addSubview:self.editor];

    self.console = [[UITextView alloc] initWithFrame:self.editor.frame];
    self.console.backgroundColor = cCard();
    self.console.textColor = cLight();
    self.console.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.console.layer.cornerRadius = 8;
    self.console.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    self.console.editable = NO;
    self.console.hidden = YES;
    [self addSubview:self.console];

    CGFloat btnY = H - 50;
    self.clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearBtn.frame = CGRectMake(10, btnY, 80, 38);
    self.clearBtn.backgroundColor = cCard();
    [self.clearBtn setTitle:@"Clear" forState:UIControlStateNormal];
    [self.clearBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.clearBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.clearBtn.layer.cornerRadius = 8;
    [self.clearBtn addTarget:self action:@selector(clear) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.clearBtn];

    self.execBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.execBtn.frame = CGRectMake(98, btnY, W - 108, 38);
    self.execBtn.backgroundColor = cAccent();
    [self.execBtn setTitle:@"Execute" forState:UIControlStateNormal];
    [self.execBtn setTitleColor:cDeep() forState:UIControlStateNormal];
    self.execBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    self.execBtn.layer.cornerRadius = 8;
    [self.execBtn addTarget:self action:@selector(exec) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.execBtn];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(10, H - 12, W - 20, 10)];
    hint.text = @"drag bar · pinch zoom · arm64e";
    hint.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    hint.textColor = cDim();
    hint.textAlignment = NSTextAlignmentCenter;
    [self addSubview:hint];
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
}

- (void)pinch:(UIPinchGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateChanged) return;
    CGFloat s = g.scale;
    CGRect f = self.frame;
    CGFloat nw = f.size.width * s, nh = f.size.height * s;
    if (nw < 240 || nh < 300 || nw > 700 || nh > 900) return;
    self.frame = CGRectMake(f.origin.x, f.origin.y, nw, nh);
    g.scale = 1.0;
}

- (void)tab {
    self.consoleMode = self.tabs.selectedSegmentIndex == 1;
    self.editor.hidden = self.consoleMode;
    self.console.hidden = !self.consoleMode;
}

- (void)clear {
    if (self.consoleMode) { [self.logBuf setString:@""]; self.console.text = @""; }
    else { self.editor.text = @""; }
}

- (void)exec {
    NSString *code = self.editor.text;
    if (!code.length) return;
    [self log:[NSString stringWithFormat:@">>> %lu bytes", (unsigned long)code.length]];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ execLua(code); });
}

- (void)log:(NSString *)m {
    [self.logBuf appendFormat:@"%@\n", m];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.console.text = self.logBuf;
        if (self.console.text.length) {
            [self.console scrollRangeToVisible:NSMakeRange(self.console.text.length - 1, 1)];
        }
    });
}

- (void)close { hideExecutorUI(); }
@end

static ExecWindow *gWin = nil;
static ExecPanel *gPanel = nil;

void showExecutorUI(void) {
    if (gWin) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindowScene *scene = nil;
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) { scene = (UIWindowScene *)s; break; }
        }
        if (!scene) return;
        gWin = [[ExecWindow alloc] initWithWindowScene:scene];
        gWin.windowLevel = UIWindowLevelAlert + 1;
        gWin.backgroundColor = [UIColor clearColor];
        gWin.rootViewController = [[UIViewController alloc] init];
        gWin.rootViewController.view.backgroundColor = [UIColor clearColor];
        [gWin makeKeyAndVisible];
        gPanel = [[ExecPanel alloc] init];
        [gWin.rootViewController.view addSubview:gPanel];
    });
}

void hideExecutorUI(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [gPanel removeFromSuperview];
        gPanel = nil;
        gWin.hidden = YES;
        gWin = nil;
    });
}
