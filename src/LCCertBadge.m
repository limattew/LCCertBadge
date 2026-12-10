// LCCertBadge — LiveContainer 宿主插件：签名倒计时徽标（中文）
// 注入 LC 本体后，在界面右下角显示一个小徽标，实时显示当前证书还剩几天。
// 到期时间直接读 LC 自己的 embedded.mobileprovision（描述文件），是真实值，
// 续期后自动变，不用手动设置。点徽标展开详情（到期日期、已用百分比），再点收起。
//
// 安装：dylib 导入 LC 的 Tweaks 全局目录 → 签名 → 开发者设置开
// 「Load Tweaks to LiveContainer Itself」→ 划掉 LC 重开。

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static UILabel *gBadgeLabel = nil;
static UIView *gBadgeView = nil;
static BOOL gExpanded = NO;
static NSDate *gExpiry = nil;
static NSDate *gCreation = nil;

// 从 embedded.mobileprovision 里解析 ExpirationDate / CreationDate。
// 描述文件是 CMS 签名包，中间嵌着一段 plist XML，截出来解析即可。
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
    if (days < 0) return [UIColor systemRedColor];
    if (days < 1) return [UIColor systemRedColor];
    if (days < 2) return [UIColor systemOrangeColor];
    if (days <= 3) return [UIColor systemYellowColor];
    return [UIColor systemGreenColor];
}

static void LCCBRefresh(void) {
    if (!gBadgeLabel) return;
    if (!gExpiry) {
        gBadgeLabel.text = @"签名：读不到描述文件";
        gBadgeLabel.textColor = [UIColor systemRedColor];
        return;
    }
    NSTimeInterval left = [gExpiry timeIntervalSinceNow];
    double days = left / 86400.0;
    long wholeDays = (long)floor(days);
    long hours = (long)floor((left - wholeDays * 86400.0) / 3600.0);
    UIColor *color = LCCBColorForDays(days);
    gBadgeLabel.textColor = color;
    if (!gExpanded) {
        gBadgeLabel.text = left <= 0 ? @"签名已过期！" : [NSString stringWithFormat:@"签名剩 %ld 天", wholeDays];
    } else {
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"M月d日 HH:mm";
        NSString *expiryText = [fmt stringFromDate:gExpiry];
        double usedRatio = 0;
        if (gCreation && [gExpiry timeIntervalSinceDate:gCreation] > 0) {
            usedRatio = [[NSDate date] timeIntervalSinceDate:gCreation] / [gExpiry timeIntervalSinceDate:gCreation];
            usedRatio = MIN(1, MAX(0, usedRatio));
        }
        gBadgeLabel.text = left <= 0
            ? [NSString stringWithFormat:@"签名已过期\n到期：%@\n马上去 SideStore 续期", expiryText]
            : [NSString stringWithFormat:@"签名还剩 %ld 天 %ld 小时\n到期：%@\n已用 %.0f%%", wholeDays, hours, expiryText, usedRatio * 100];
    }
    [gBadgeView sizeToFit];
    CGRect f = gBadgeView.frame;
    f.size.width += 20;
    f.size.height += 12;
    UIWindow *window = gBadgeView.window;
    if (window) {
        f.origin.x = window.bounds.size.width - f.size.width - 12;
        f.origin.y = window.bounds.size.height - f.size.height - 90;
    }
    gBadgeView.frame = f;
}

static void LCCBToggle(void) {
    gExpanded = !gExpanded;
    gBadgeLabel.numberOfLines = gExpanded ? 3 : 1;
    LCCBRefresh();
}

@interface LCCertBadgeHelper : NSObject
+ (instancetype)shared;
- (void)tap:(UITapGestureRecognizer *)recognizer;
@end

@implementation LCCertBadgeHelper
+ (instancetype)shared {
    static LCCertBadgeHelper *instance = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[LCCertBadgeHelper alloc] init]; });
    return instance;
}
- (void)tap:(UITapGestureRecognizer *)recognizer { LCCBToggle(); }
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
    if (gBadgeView && gBadgeView.window == window) return;

    gBadgeView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 120, 32)];
    gBadgeView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.72];
    gBadgeView.layer.cornerRadius = 10;
    gBadgeView.layer.masksToBounds = YES;

    gBadgeLabel = [[UILabel alloc] initWithFrame:gBadgeView.bounds];
    gBadgeLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    gBadgeLabel.textAlignment = NSTextAlignmentCenter;
    gBadgeLabel.font = [UIFont boldSystemFontOfSize:13];
    gBadgeLabel.numberOfLines = 1;
    [gBadgeView addSubview:gBadgeLabel];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:[LCCertBadgeHelper shared] action:@selector(tap:)];
    [gBadgeView addGestureRecognizer:tap];
    gBadgeView.userInteractionEnabled = YES;

    [window addSubview:gBadgeView];
    LCCBLoadProfile();
    LCCBRefresh();

    // 每小时刷新一次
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
