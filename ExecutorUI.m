#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "Executor.h"

// ── Colors
static UIColor *cDeep(void)   { return [UIColor colorWithRed:0.07 green:0.07 blue:0.09 alpha:1]; }
static UIColor *cCard(void)   { return [UIColor colorWithRed:0.13 green:0.13 blue:0.16 alpha:1]; }
static UIColor *cLight(void)  { return [UIColor colorWithWhite:0.95 alpha:1]; }
static UIColor *cDim(void)    { return [UIColor colorWithWhite:0.55 alpha:1]; }
static UIColor *cAccent(void) { return [UIColor colorWithRed:0.10 green:0.78 blue:0.56 alpha:1]; }
static UIColor *cDanger(void) { return [UIColor colorWithRed:0.95 green:0.36 blue:0.36 alpha:1]; }
static UIColor *cBorder(void) { return [UIColor colorWithWhite:0.22 alpha:1]; }

// ── Paths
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

// ── Forward decls
@class ExecWindow, ExecPanel, FloatButton;

static ExecWindow *gWin = nil;
static ExecPanel *gPanel = nil;
static FloatButton *gFloat = nil;

static void savePanelState(BOOL visible, CGPoint pos);
static NSDictionary *loadPanelState(void);
static void showPanel(BOOL animate);
static void hidePanel(void);

// ── Window
@interface ExecWindow : UIWindow
- (void)toggle;
- (void)floatPan:(UIPanGestureRecognizer *)g;
@end

// ── Float button
@interface FloatButton : UIButton
@end

// ── Panel
@interface ExecPanel : UIView
@property (nonatomic, strong) UIView *topBar;
@property (nonatomic, strong) UITextView *editor;
@property (nonatomic, strong) UITextView *console;
@property (nonatomic, strong) UIButton *execBtn, *clearBtn, *saveBtn, *closeBtn;
@property (nonatomic, strong) UISegmentedControl *tabs;
@property (nonatomic, strong) NSMutableString *logBuf;
@property (nonatomic, assign) BOOL consoleMode;
@property (nonatomic, assign) CGPoint panStart;
@end

@implementation FloatButton

- (instancetype)initWithFrame:(CGRect)f {
    self = [super initWithFrame:f];
    if (!self) return nil;
    self.backgroundColor = cCard();
    self.layer.cornerRadius = f.size.width / 2.0;
    self.layer.borderWidth = 1.5;
    self.layer.borderColor = cAccent().CGColor;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.75;
    self.layer.shadowRadius = 8;
    self.layer.shadowOffset = CGSizeMake(0, 2);
    [self setTitle:@"O" forState:UIControlStateNormal];
    [self setTitleColor:cAccent() forState:UIControlStateNormal];
    self.titleLabel.font = [UIFont monospacedSystemFontOfSize:18 weight:UIFontWeightBold];
    return self;
}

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

@implementation ExecPanel

- (instancetype)init {
    self = [super initWithFrame:CGRectMake(20, 80, 340, 480)];
    if (!self) return nil;
    self.backgroundColor = cDeep();
    self.layer.cornerRadius = 16;
    self.layer.borderWidth = 1;
    self.layer.borderColor = cBorder().CGColor;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.8;
    self.layer.shadowRadius = 24;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.clipsToBounds = YES;
    self.logBuf = [NSMutableString string];
    [self build];
    [self gestures];
    __weak typeof(self) w = self;
    gOnLog = ^(NSString *m) {
        dispatch_async(dispatch_get_main_queue(), ^{ [w log:m]; });
    };
    return self;
}

- (void)build {
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;

    self.topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 44)];
    self.topBar.backgroundColor = cCard();
    [self addSubview:self.topBar];

    UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(14, 17, 10, 10)];
    dot.backgroundColor = cAccent();
    dot.layer.cornerRadius = 5;
    [self.topBar addSubview:dot];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(30, 0, 200, 44)];
    title.text = @"ollie exec";
    title.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightSemibold];
    title.textColor = cLight();
    [self.topBar addSubview:title];

    self.closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.closeBtn.frame = CGRectMake(W - 40, 8, 30, 28);
    [self.closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:cDanger() forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    [self.closeBtn addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.closeBtn];

    self.tabs = [[UISegmentedControl alloc] initWithItems:@[@"Script", @"Console", @"Saved"]];
    self.tabs.frame = CGRectMake(10, 52, W - 20, 32);
    self.tabs.selectedSegmentIndex = 0;
    self.tabs.backgroundColor = cCard();
    self.tabs.selectedSegmentTintColor = cAccent();
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cLight()}
                             forState:UIControlStateNormal];
    [self.tabs setTitleTextAttributes:@{NSForegroundColorAttributeName: cDeep()}
                             forState:UIControlStateSelected];
    [self.tabs addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:self.tabs];

    CGFloat bodyY = 92, bodyH = H - bodyY - 100;
    self.editor = [[UITextView alloc] initWithFrame:CGRectMake(10, bodyY, W - 20, bodyH)];
    self.editor.backgroundColor = cCard();
    self.editor.textColor = cLight();
    self.editor.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.editor.layer.cornerRadius = 10;
    self.editor.layer.borderWidth = 1;
    self.editor.layer.borderColor = cBorder().CGColor;
    self.editor.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.editor.autocorrectionType = UITextAutocorrectionTypeNo;
    self.editor.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.editor.keyboardType = UIKeyboardTypeASCIICapable;
    self.editor.text = @"print(\"hello from ollie exec\")\n";
    [self addSubview:self.editor];

    self.console = [[UITextView alloc] initWithFrame:self.editor.frame];
    self.console.backgroundColor = cCard();
    self.console.textColor = cLight();
    self.console.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.console.layer.cornerRadius = 10;
    self.console.layer.borderWidth = 1;
    self.console.layer.borderColor = cBorder().CGColor;
    self.console.textContainerInset = UIEdgeInsetsMake(10, 10, 10, 10);
    self.console.editable = NO;
    self.console.hidden = YES;
    [self addSubview:self.console];

    CGFloat btnY = H - 52;
    self.clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearBtn.frame = CGRectMake(10, btnY, 68, 40);
    self.clearBtn.backgroundColor = cCard();
    self.clearBtn.layer.borderWidth = 1;
    self.clearBtn.layer.borderColor = cBorder().CGColor;
    [self.clearBtn setTitle:@"Clear" forState:UIControlStateNormal];
    [self.clearBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.clearBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.clearBtn.layer.cornerRadius = 10;
    [self.clearBtn addTarget:self action:@selector(clear) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.clearBtn];

    self.saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.saveBtn.frame = CGRectMake(82, btnY, 68, 40);
    self.saveBtn.backgroundColor = cCard();
    self.saveBtn.layer.borderWidth = 1;
    self.saveBtn.layer.borderColor = cBorder().CGColor;
    [self.saveBtn setTitle:@"Save" forState:UIControlStateNormal];
    [self.saveBtn setTitleColor:cLight() forState:UIControlStateNormal];
    self.saveBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.saveBtn.layer.cornerRadius = 10;
    [self.saveBtn addTarget:self action:@selector(saveScript) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.saveBtn];

    self.execBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.execBtn.frame = CGRectMake(154, btnY, W - 164, 40);
    self.execBtn.backgroundColor = cAccent();
    [self.execBtn setTitle:@"Execute" forState:UIControlStateNormal];
    [self.execBtn setTitleColor:cDeep() forState:UIControlStateNormal];
    self.execBtn.titleLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightBold];
    self.execBtn.layer.cornerRadius = 10;
    [self.execBtn addTarget:self action:@selector(exec) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:self.execBtn];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(10, H - 12, W - 20, 10)];
    hint.text = @"drag bar · pinch zoom · save = script";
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
    if (nw < 260 || nh < 340 || nw > 700 || nh > 900) return;
    self.frame = CGRectMake(f.origin.x, f.origin.y, nw, nh);
    g.scale = 1.0;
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

- (void)tabChanged {
    NSInteger idx = self.tabs.selectedSegmentIndex;
    if (idx == 2) {
        self.tabs.selectedSegmentIndex = 0;
        self.consoleMode = NO;
        self.editor.hidden = NO;
        self.console.hidden = YES;
        [self refreshSaved];
        return;
    }
    self.consoleMode = (idx == 1);
    self.editor.hidden = idx != 0;
    self.console.hidden = idx != 1;
}

- (void)refreshSaved {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSArray *files = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:scriptsDir() error:nil];
    for (NSString *f in files) {
        if ([f.pathExtension.lowerCaseString isEqualToString:@"lua"]) [names addObject:f];
    }

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Saved scripts"
                                                                 message:nil
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *name in names) {
        [ac addAction:[UIAlertAction actionWithTitle:name
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
            NSString *path = [scriptsDir() stringByAppendingPathComponent:name];
            NSString *code = [NSString stringWithContentsOfFile:path
                                                       encoding:NSUTF8StringEncoding error:nil];
            if (code) {
                self.tabs.selectedSegmentIndex = 0;
                self.consoleMode = NO;
                self.editor.hidden = NO;
                self.console.hidden = YES;
                self.editor.text = code;
            }
        }]];
    }
    if (names.count == 0) [ac setMessage:@"no saved scripts yet"];
    [ac addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIViewController *vc = [self topVC];
    if (vc) {
        // iPad: popover anchor بۆ action sheet
        if (ac.popoverPresentationController) {
            ac.popoverPresentationController.sourceView = self;
            ac.popoverPresentationController.sourceRect = CGRectMake(self.bounds.size.width / 2,
                                                                     self.bounds.size.height / 2,
                                                                     1, 1);
        }
        [vc presentViewController:ac animated:YES completion:nil];
    }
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
    }]];
    UIViewController *vc = [self topVC];
    if (vc) [vc presentViewController:ac animated:YES completion:nil];
}

- (void)clear {
    if (self.consoleMode) { [self.logBuf setString:@""]; self.console.text = @""; }
    else { self.editor.text = @""; }
}

- (void)exec {
    NSString *code = self.editor.text;
    if (!code.length) return;
    [self log:[NSString stringWithFormat:@">>> %lu bytes", (unsigned long)code.length]];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        execLua(code);
    });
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

- (void)close {
    if (gPanel) {
        gPanel.hidden = YES;
        savePanelState(NO, gPanel.frame.origin);
    }
}

@end

// ── State + show/hide
static void savePanelState(BOOL visible, CGPoint pos) {
    NSDictionary *d = @{@"visible": @(visible), @"x": @(pos.x), @"y": @(pos.y)};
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
    savePanelState(YES, gPanel.frame.origin);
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
    savePanelState(NO, gPanel.frame.origin);
}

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

        gPanel = [[ExecPanel alloc] init];
        gPanel.frame = CGRectMake(x, y, 340, 480);
        [gWin.rootViewController.view addSubview:gPanel];

        gFloat = [[FloatButton alloc] initWithFrame:CGRectMake(16, 120, 44, 44)];
        [gFloat addTarget:gWin action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
        [gWin.rootViewController.view addSubview:gFloat];

        UIPanGestureRecognizer *fpan = [[UIPanGestureRecognizer alloc] initWithTarget:gWin
                                                                               action:@selector(floatPan:)];
        [gFloat addGestureRecognizer:fpan];

        if ([state[@"visible"] boolValue]) showPanel(NO);
        else gPanel.hidden = YES;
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
