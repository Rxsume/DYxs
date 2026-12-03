// 应用内消息横幅美化（DySkin 1.6.2 新增1 的行为重写，防御式）。
// 横幅类名已按 DySkin 1.6.2 在 41.3.0 的运行日志校准：AWEInnerNotificationContainerView /
// AWEIMPushView / AWEInnerPushCommonView / AWEMultiAccountInnerNotificationView 为真实横幅类，
// 另保留 Banner/NoticeBar 等宽松匹配兜底。
// 换紧凑玻璃材质并给头像加旋转彩色流光环；不动横幅的点击与回复逻辑。
// 匹配不到类名时完全不动作，等横幅出现时的摇一摇导出校准。默认关，受总开关门控。
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "DKKeys.h"
#import "DKAppearance.h"
#import "DKSettings.h"

static BOOL DKIBOn(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    return [defaults boolForKey:DKKeyDySkinEnabled] && [defaults boolForKey:DKKeyBannerGlassEnabled];
}

static char kDKIBDoneKey;

static BOOL DKIBIsBannerView(UIView *view) {
    NSString *name = NSStringFromClass(view.class);
    return [name containsString:@"InnerNotification"] || [name containsString:@"IMPushView"] ||
           [name containsString:@"InnerPush"] ||
           [name containsString:@"Banner"] || [name containsString:@"NoticeBar"] ||
           [name containsString:@"PushBanner"] || [name containsString:@"InAppBanner"];
}

static UIImageView *DKIBAvatarView(UIView *root) {
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count > 0) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UIImageView.class]) {
            CGSize size = view.bounds.size;
            if (size.width >= 28 && size.width <= 72 && fabs(size.width - size.height) < 6) {
                return (UIImageView *)view;
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }
    return nil;
}

static void DKIBBeautify(UIView *banner) {
    if (objc_getAssociatedObject(banner, &kDKIBDoneKey)) return;
    objc_setAssociatedObject(banner, &kDKIBDoneKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
        banner.layer.cornerRadius = 18;
        banner.layer.masksToBounds = YES;
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:DKGlassEffectForStyle()];
        glass.frame = banner.bounds;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        glass.userInteractionEnabled = NO;
        [banner insertSubview:glass atIndex:0];

        UIImageView *avatar = DKIBAvatarView(banner);
        if (avatar) {
            avatar.layer.cornerRadius = avatar.bounds.size.width / 2;
            avatar.layer.masksToBounds = YES;
            CAGradientLayer *ring = [CAGradientLayer layer];
            ring.type = kCAGradientLayerConic;
            ring.colors = @[
                (__bridge id)[UIColor systemRedColor].CGColor,
                (__bridge id)[UIColor systemOrangeColor].CGColor,
                (__bridge id)[UIColor systemYellowColor].CGColor,
                (__bridge id)[UIColor systemGreenColor].CGColor,
                (__bridge id)[UIColor systemBlueColor].CGColor,
                (__bridge id)[UIColor systemPurpleColor].CGColor,
                (__bridge id)[UIColor systemRedColor].CGColor,
            ];
            CGFloat ringSize = avatar.bounds.size.width + 6;
            ring.frame = CGRectMake(-3, -3, ringSize, ringSize);
            CAShapeLayer *mask = [CAShapeLayer layer];
            mask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(ring.bounds, 1.5, 1.5)].CGPath;
            mask.fillColor = nil;
            mask.strokeColor = [UIColor blackColor].CGColor;
            mask.lineWidth = 3;
            ring.mask = mask;
            [avatar.layer.superlayer insertSublayer:ring below:avatar.layer];
            CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
            spin.fromValue = @0;
            spin.toValue = @(M_PI * 2);
            spin.duration = 4.0;
            spin.repeatCount = HUGE_VALF;
            [ring addAnimation:spin forKey:@"dkibSpin"];
        }
    } @catch (__unused NSException *exception) {
    }
}

%hook UIWindow

- (void)addSubview:(UIView *)view {
    %orig;
    if (!DKIBOn()) return;
    if (DKIBIsBannerView(view)) DKIBBeautify(view);
}

%end

%ctor {
    DKSettingsRegister(DKKeyBannerGlassEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyBannerGlassEnabled, @"消息横幅美化", @"应用内消息横幅换成紧凑玻璃，头像带旋转彩色流光。");
    });
}
