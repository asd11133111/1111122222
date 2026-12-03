#import "XWViewController.h"
#import "XWRootHelper.h"

static UIColor *XWBlue(void)  { return [UIColor colorWithRed:0.10 green:0.32 blue:0.72 alpha:1]; }
static UIColor *XWRed(void)   { return [UIColor colorWithRed:0.85 green:0.22 blue:0.16 alpha:1]; }
static UIColor *XWGreen(void) { return [UIColor colorWithRed:0.13 green:0.59 blue:0.33 alpha:1]; }
static UIColor *XWGray(void)  { return [UIColor colorWithRed:0.53 green:0.56 blue:0.60 alpha:1]; }

@interface XWViewController () <UIAlertViewDelegate>
@property (nonatomic, strong) UILabel *stateLabel;
@property (nonatomic, strong) UILabel *rootLabel;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) UIButton *onButton;
@property (nonatomic, strong) UIButton *offButton;
@property (nonatomic, assign) BOOL busy;
@end

@implementation XWViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"监管开关";
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.97 blue:0.98 alpha:1];

    CGFloat W = self.view.bounds.size.width;
    CGFloat y = 24;

    UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(18, y, W - 36, 34)];
    brand.text = @"小旺数码 · 监管开关";
    brand.font = [UIFont boldSystemFontOfSize:22];
    brand.textColor = XWBlue();
    brand.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:brand];
    y += 40;

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(18, y, W - 36, 18)];
    sub.text = @"免激活 · TrollStore 安装 · 仅开关监管";
    sub.font = [UIFont systemFontOfSize:11];
    sub.textColor = XWGray();
    sub.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:sub];
    y += 34;

    // 状态卡
    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(18, y, W - 36, 96)];
    card.backgroundColor = [UIColor whiteColor];
    card.layer.cornerRadius = 12;
    [self.view addSubview:card];

    self.stateLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 16, card.bounds.size.width - 24, 34)];
    self.stateLabel.font = [UIFont boldSystemFontOfSize:20];
    self.stateLabel.textAlignment = NSTextAlignmentCenter;
    self.stateLabel.text = @"状态：读取中…";
    self.stateLabel.textColor = XWGray();
    [card addSubview:self.stateLabel];

    self.rootLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 56, card.bounds.size.width - 24, 26)];
    self.rootLabel.font = [UIFont systemFontOfSize:12];
    self.rootLabel.textAlignment = NSTextAlignmentCenter;
    self.rootLabel.textColor = XWGray();
    self.rootLabel.text = @"提权：检测中…";
    [card addSubview:self.rootLabel];
    y += 110;

    // 两个大按钮
    CGFloat btnH = 56;
    self.onButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.onButton.frame = CGRectMake(18, y, W - 36, btnH);
    [self.onButton setTitle:@"开启监管" forState:UIControlStateNormal];
    self.onButton.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    [self.onButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.onButton.backgroundColor = XWBlue();
    self.onButton.layer.cornerRadius = 10;
    [self.onButton addTarget:self action:@selector(doEnable) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.onButton];
    y += btnH + 12;

    self.offButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.offButton.frame = CGRectMake(18, y, W - 36, btnH);
    [self.offButton setTitle:@"关闭监管" forState:UIControlStateNormal];
    self.offButton.titleLabel.font = [UIFont boldSystemFontOfSize:18];
    [self.offButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.offButton.backgroundColor = XWRed();
    self.offButton.layer.cornerRadius = 10;
    [self.offButton addTarget:self action:@selector(doDisable) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.offButton];
    y += btnH + 14;

    UIButton *refresh = [UIButton buttonWithType:UIButtonTypeSystem];
    refresh.frame = CGRectMake(18, y, W - 36, 34);
    [refresh setTitle:@"刷新状态" forState:UIControlStateNormal];
    refresh.titleLabel.font = [UIFont systemFontOfSize:13];
    [refresh addTarget:self action:@selector(refreshState) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:refresh];
    y += 44;

    UILabel *logTitle = [[UILabel alloc] initWithFrame:CGRectMake(18, y, W - 36, 16)];
    logTitle.text = @"运行日志";
    logTitle.font = [UIFont systemFontOfSize:11];
    logTitle.textColor = XWGray();
    [self.view addSubview:logTitle];
    y += 20;

    CGFloat logH = self.view.bounds.size.height - y - 54;
    if (logH < 120) logH = 120;
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(18, y, W - 36, logH)];
    self.logView.editable = NO;
    self.logView.font = [UIFont systemFontOfSize:11];
    self.logView.backgroundColor = [UIColor whiteColor];
    self.logView.layer.cornerRadius = 10;
    self.logView.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    [self.view addSubview:self.logView];
    y += logH + 8;

    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(18, y, W - 36, 18)];
    footer.text = @"小旺数码 · 库克远房老表 · 微信号 13319551049";
    footer.font = [UIFont systemFontOfSize:10];
    footer.textColor = XWGray();
    footer.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:footer];

    [self appendLog:@"打开后先确认提权正常，再点开/关监管"];
    [self refreshState];
    [self probeRoot];
}

#pragma mark - 工具

- (void)appendLog:(NSString *)line {
    if (!line.length) return;
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"HH:mm:ss";
    NSString *ts = [fmt stringFromDate:[NSDate date]];
    NSString *all = [NSString stringWithFormat:@"[%@] %@\n%@", ts, line, self.logView.text ?: @""];
    if (all.length > 6000) all = [all substringToIndex:6000];
    self.logView.text = all;
    [self.logView scrollRangeToVisible:NSMakeRange(0, 0)];
}

- (void)setBusy:(BOOL)busy {
    self.busy = busy;
    self.onButton.enabled = !busy;
    self.offButton.enabled = !busy;
    self.onButton.alpha = busy ? 0.5 : 1.0;
    self.offButton.alpha = busy ? 0.5 : 1.0;
}

#pragma mark - 状态 / 提权

- (void)refreshState {
    __unsafe_unretained typeof(self) wf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL sup = NO;
        @try { sup = [XWRootHelper isSupervised]; } @catch (NSException *e) { sup = NO; }
        dispatch_async(dispatch_get_main_queue(), ^{
            wf.stateLabel.text = sup ? @"当前状态：已开启监管" : @"当前状态：未开启监管";
            wf.stateLabel.textColor = sup ? XWGreen() : XWGray();
        });
    });
}

- (void)probeRoot {
    __unsafe_unretained typeof(self) wf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL ok = NO;
        NSString *txt = @"";
        @try {
            ok = [XWRootHelper isRootCapable];
            txt = [XWRootHelper probeText] ?: @"";
        } @catch (NSException *e) {
            txt = [NSString stringWithFormat:@"检测异常：%@", e.reason ?: @"未知"];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            wf.rootLabel.text = ok
                ? [NSString stringWithFormat:@"提权：正常（%@）", txt]
                : @"提权：失败，请用 TrollStore 安装";
            wf.rootLabel.textColor = ok ? XWGreen() : XWRed();
            if (!ok) [wf appendLog:@"拿不到 root：本 App 必须用 TrollStore 安装，其他签名无效"];
        });
    });
}

#pragma mark - 开关操作

- (void)runOp:(BOOL)enable {
    if (self.busy) return;
    [self setBusy:YES];
    [self appendLog:enable ? @"正在开启监管…" : @"正在关闭监管…"];

    __unsafe_unretained typeof(self) wf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        BOOL ok = NO;
        NSMutableString *log = [NSMutableString string];
        @try {
            XWLogBlock lb = ^(NSString *line) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [wf appendLog:line];
                });
            };
            if (enable) {
                [log appendString:[XWRootHelper enableSupervision:&ok log:lb]];
            } else {
                [log appendString:[XWRootHelper disableSupervision:&ok log:lb]];
            }
        } @catch (NSException *e) {
            [log appendFormat:@"异常：%@\n", e.reason ?: @"未知"];
            ok = NO;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            [wf setBusy:NO];
            [wf appendLog:ok
                ? (enable ? @"开启监管完成 ✔" : @"关闭监管完成 ✔")
                : @"操作未生效，看上面日志"];
            [wf refreshState];

            NSString *title = ok ? @"完成" : @"没生效";
            NSString *msg = ok
                ? (enable
                    ? @"监管已开启。接下来照常装描述文件、做无感补丁。"
                    : @"监管已关闭。请到 设置→通用→软件更新 确认更新能继续。")
                : @"操作后复查没通过。可能原因：没用 TrollStore 装、系统版本不兼容，或需要重启手机。详细看运行日志。";
            UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                message:msg preferredStyle:UIAlertControllerStyleAlert];
            [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            @try { [wf presentViewController:a animated:YES completion:nil]; } @catch (NSException *e) {}
        });
    });
}

- (void)doEnable { [self runOp:YES]; }
- (void)doDisable { [self runOp:NO]; }

@end
