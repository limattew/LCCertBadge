// LCCertBadge — LiveContainer 宿主插件：签名倒计时卡片 + 桌面组件数据桥（中文）
// 在 LC 界面里显示一张小组件风格的卡片：圆环进度 + 剩余天数大数字 +
// 到期日期 + 状态文字。到期时间直接读 LC 自己的 embedded.mobileprovision
// （描述文件），是真实值，续期后自动变。卡片可拖动，点按切换紧凑/详细。
// 数据桥：LC 打开/回到前台时，若到期时间变了（比如刚续期），自动调用
// 快捷指令「签名同步」把真实到期时间传给 Scripting 桌面小组件，
// 桌面组件显示的就是真值。只读描述文件，不改任何 LC 数据。
//
// 安装：dylib 导入 LC 的 Tweaks 全局目录 → 签名 → 开发者设置开
// 「Load Tweaks to LiveContainer Itself」→ 划掉 LC 重开。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

static UIView *gCard = nil;
static CAShapeLayer *gRingBg = nil;
static CAShapeLayer *gRingFg = nil;
static UILabel *gDaysLabel = nil;
static UILabel *gTitleLabel = nil;
static UILabel *gDetailLabel = nil;
static BOOL gCompact = NO;
static NSDate *gExpiry = nil;
static NSDate *gCreation = nil;

static void LCCBLoadProfile(void) {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"embedded" ofType:@"mobileprovision"];
    if (!path) return;
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    NSRange start = [text rangeOfString:@"<?xml"];
    NSRange end = [text rangeOfString:@"</plist>"];
    if (start.location == NSNotFound || end.location == NSNotFound) return;
    NSString *plistText = [text substringWithRange:NSMakeRange(start.location, end.location + end.length - start.location)];
    NSData *plistData = [plistText dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *profile = [NSPropertyListSerialization propertyListWithData:plistData
                                                                        options:0
                                                                         format:NULL
                                                                          error:NULL];
    if ([profile isKindOfClass:[NSDictionary class]]) {
        gExpiry = profile[@"ExpirationDate"];
        gCreation = profile[@"CreationDate"];
    }
}

static UIColor *LCCBColorForDays(double days) {
    if (days < 1) return [UIColor systemRedColor];
    if (days < 2) return [UIColor systemOrangeColor];
    if (days <= 3) return [UIColor systemYellowColor];
    return [UIColor systemGreenColor];
}

static void LCCBLayout(void) {
    if (!gCard) return;
    CGFloat w = gCompact ? 96 : 150;
    CGFloat h = gCompact ? 96 : 168;
    gCard.bounds = CGRectMake(0, 0, w, h);

    CGFloat ringSize = gCompact ? 64 : 92;
    CGFloat cx = w / 2.0;
    CGFloat cy = gCompact ? h / 2.0 : 62;
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(cx, cy)
                                                        radius:ringSize / 2.0 - 5
                                                    startAngle:-M_PI_2
                                                      endAngle:M_PI * 1.5
                                                     clockwise:YES];
    gRingBg.path = path.CGPath;
    gRingBg.frame = gCard.bounds;
    gRingFg.path = path.CGPath;
    gRingFg.frame = gCard.bounds;

    gDaysLabel.frame = CGRectMake(0, cy - (gCompact ? 16 : 22), w, gCompact ? 32 : 44);
    gDaysLabel.font = [UIFont boldSystemFontOfSize:gCompact ? 24 : 34];
    gTitleLabel.frame = CGRectMake(0, cy + (gCompact ? 14 : 20), w, 16);
    gTitleLabel.font = [UIFont systemFontOfSize:gCompact ? 10 : 11];
    gDetailLabel.hidden = gCompact;
    gDetailLabel.frame = CGRectMake(6, 118, w - 12, 44);
}

// 数据桥：到期时间变化时，把真实到期时间（毫秒时间戳）经快捷指令
// 「签名同步」传给 Scripting 桌面小组件。只在变化时发送，避免每次打开都跳。
static void LCCBSyncToWidget(void) {
    if (!gExpiry) return;
    long long epochMs = (long long)([gExpiry timeIntervalSince1970] * 1000.0);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    long long lastSent = [ud longLongForKey:@"LCCertBadgeLastSentExpiry"];
    if (lastSent == epochMs) return;
    NSString *urlText = [NSString stringWithFormat:
        @"shortcuts://run-shortcut?name=%%E7%%AD%%BE%%E5%%90%%8D%%E5%%90%%8C%%E6%%AD%%A5&input=text&text=%lld", epochMs];
    NSURL *url = [NSURL URLWithString:urlText];
    if (!url) return;
    [ud setLongLong:epochMs forKey:@"LCCertBadgeLastSentExpiry"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

static void LCCBRefresh(void) {
    if (!gCard) return;
    if (!gExpiry) {
        gDaysLabel.text = @"?";
        gDaysLabel.textColor = [UIColor systemRedColor];
        gTitleLabel.text = @"读不到描述文件";
        gDetailLabel.text = @"";
        gRingFg.strokeEnd = 0;
        return;
    }
    NSTimeInterval left = [gExpiry timeIntervalSinceNow];
    double days = left / 86400.0;
    long wholeDays = (long)floor(MAX(days, 0));
    long hours = (long)floor((left - wholeDays * 86400.0) / 3600.0);
    UIColor *color = LCCBColorForDays(days);

    double total = 7 * 86400.0;
    if (gCreation && [gExpiry timeIntervalSinceDate:gCreation] > 0) {
        total = [gExpiry timeIntervalSinceDate:gCreation];
    }
    double ratio = MIN(1, MAX(0, left / total));

    gRingFg.strokeColor = color.CGColor;
    gRingFg.strokeEnd = ratio;
    gDaysLabel.textColor = color;
    gDaysLabel.text = left <= 0 ? @"0" : [NSString stringWithFormat:@"%ld", wholeDays];
    gTitleLabel.text = left <= 0 ? @"已过期" : @"签名剩余天数";

    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateFormat = @"M月d日 HH:mm";
    NSString *expiryText = [fmt stringFromDate:gExpiry];
    NSString *status = left <= 0 ? @"马上去 SideStore 续期"
        : days < 1 ? @"今天到期"
        : days < 2 ? @"明天到期"
        : days <= 3 ? @"快到期了" : @"状态正常";
    gDetailLabel.text = [NSString stringWithFormat:@"%@\n还剩 %ld 天 %ld 小时\n%@ 到期", status, wholeDays, hours, expiryText];
    gDetailLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1];
}

@interface LCCertBadgeHelper : NSObject
+ (instancetype)shared;
- (void)tap:(UITapGestureRecognizer *)recognizer;
- (void)pan:(UIPanGestureRecognizer *)recognizer;
@end

@implementation LCCertBadgeHelper
+ (instancetype)shared {
    static LCCertBadgeHelper *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[LCCertBadgeHelper alloc] init]; });
    return instance;
}
- (void)tap:(UITapGestureRecognizer *)recognizer {
    gCompact = !gCompact;
    LCCBLayout();
    LCCBRefresh();
}
- (void)pan:(UIPanGestureRecognizer *)recognizer {
    UIView *view = recognizer.view;
    CGPoint t = [recognizer translationInView:view.superview];
    view.center = CGPointMake(view.center.x + t.x, view.center.y + t.y);
    [recognizer setTranslation:CGPointZero inView:view.superview];
    if (recognizer.state == UIGestureRecognizerStateEnded) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setDouble:view.center.x forKey:@"LCCertBadgeCenterX"];
        [ud setDouble:view.center.y forKey:@"LCCertBadgeCenterY"];
    }
}
@end

static void LCCBInstall(void) {
    UIWindow *window = nil;
    for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *w in scene.windows) {
                if (w.isKeyWindow) { window = w; break; }
            }
        }
        if (window) break;
    }
    if (!window) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            LCCBInstall();
        });
        return;
    }
    if (gCard && gCard.window == window) return;

    gCard = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 150, 168)];
    gCard.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.78];
    gCard.layer.cornerRadius = 20;
    gCard.layer.masksToBounds = YES;
    gCard.layer.borderWidth = 0.5;
    gCard.layer.borderColor = [[UIColor whiteColor] colorWithAlphaComponent:0.18].CGColor;

    gRingBg = [CAShapeLayer layer];
    gRingBg.fillColor = [UIColor clearColor].CGColor;
    gRingBg.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.15].CGColor;
    gRingBg.lineWidth = 7;
    gRingBg.lineCap = kCALineCapRound;
    [gCard.layer addSublayer:gRingBg];

    gRingFg = [CAShapeLayer layer];
    gRingFg.fillColor = [UIColor clearColor].CGColor;
    gRingFg.strokeColor = [UIColor systemGreenColor].CGColor;
    gRingFg.lineWidth = 7;
    gRingFg.lineCap = kCALineCapRound;
    gRingFg.strokeEnd = 1;
    [gCard.layer addSublayer:gRingFg];

    gDaysLabel = [[UILabel alloc] init];
    gDaysLabel.textAlignment = NSTextAlignmentCenter;
    [gCard addSubview:gDaysLabel];

    gTitleLabel = [[UILabel alloc] init];
    gTitleLabel.textAlignment = NSTextAlignmentCenter;
    gTitleLabel.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    [gCard addSubview:gTitleLabel];

    gDetailLabel = [[UILabel alloc] init];
    gDetailLabel.textAlignment = NSTextAlignmentCenter;
    gDetailLabel.numberOfLines = 3;
    gDetailLabel.font = [UIFont systemFontOfSize:11];
    [gCard addSubview:gDetailLabel];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:[LCCertBadgeHelper shared] action:@selector(tap:)];
    [gCard addGestureRecognizer:tap];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc]
        initWithTarget:[LCCertBadgeHelper shared] action:@selector(pan:)];
    [gCard addGestureRecognizer:pan];
    gCard.userInteractionEnabled = YES;

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    double savedX = [ud doubleForKey:@"LCCertBadgeCenterX"];
    double savedY = [ud doubleForKey:@"LCCertBadgeCenterY"];
    if (savedX > 0 && savedY > 0) {
        gCard.center = CGPointMake(savedX, savedY);
    } else {
        gCard.center = CGPointMake(window.bounds.size.width - 87, window.bounds.size.height - 190);
    }

    [window addSubview:gCard];
    LCCBLoadProfile();
    LCCBLayout();
    LCCBRefresh();
    LCCBSyncToWidget();

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        LCCBLoadProfile();
        LCCBRefresh();
        LCCBSyncToWidget();
    }];

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
            while (YES) {
                [NSThread sleepForTimeInterval:3600];
                dispatch_async(dispatch_get_main_queue(), ^{
                    LCCBLoadProfile();
                    LCCBRefresh();
                });
            }
        });
    });
}

__attribute__((constructor)) static void LCCertBadgeInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LCCBInstall();
    });
}
