//
//  DKAmbience.xm
//  DYxs
//
//  氛围动效（移植自 DySkin v1.6.0 的 glowOrbs / sparkles，按行为重写）：
//  - 光球：主页与消息页背景层上 3 颗柔和的彩色光球，可随设备倾斜视差漂移。
//  - 粒子：缓慢上飘的星点粒子，密度可调。
//  挂载在壁纸层之上、页面内容之下，不挡触摸。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import <CoreMotion/CoreMotion.h>
#import <objc/runtime.h>

@interface AWEIMChatListViewController : UIViewController
@end

static NSUserDefaults *DKADefaults(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKAOn(NSString *key) { return DKDySkinOn() && [DKADefaults() boolForKey:key]; }

static char kDKAOrbsKey;
static char kDKASparklesKey;

static CMMotionManager *gDKAMotion;
static NSMutableArray<UIView *> *gDKAOrbContainers;

static CAGradientLayer *DKAOrbLayer(UIColor *color, CGRect frame) {
    CAGradientLayer *layer = [CAGradientLayer layer];
    layer.type = kCAGradientLayerRadial;
    layer.colors = @[
        (__bridge id)[color colorWithAlphaComponent:0.45].CGColor,
        (__bridge id)[color colorWithAlphaComponent:0.0].CGColor,
    ];
    layer.locations = @[ @0.0, @1.0 ];
    layer.startPoint = CGPointMake(0.5, 0.5);
    layer.endPoint = CGPointMake(1.0, 1.0);
    layer.frame = frame;
    return layer;
}

static UIView *DKABuildOrbs(CGRect bounds) {
    UIView *container = [[UIView alloc] initWithFrame:bounds];
    container.userInteractionEnabled = NO;
    container.clipsToBounds = YES;
    CGFloat w = bounds.size.width, h = bounds.size.height;
    [container.layer addSublayer:DKAOrbLayer(
        [UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:1],
        CGRectMake(-w * 0.3, -h * 0.15, w * 0.9, w * 0.9))];
    [container.layer addSublayer:DKAOrbLayer(
        [UIColor colorWithRed:0.55 green:0.35 blue:0.98 alpha:1],
        CGRectMake(w * 0.45, h * 0.25, w * 0.85, w * 0.85))];
    [container.layer addSublayer:DKAOrbLayer(
        [UIColor colorWithRed:0.30 green:0.65 blue:0.98 alpha:1],
        CGRectMake(-w * 0.15, h * 0.6, w * 0.8, w * 0.8))];
    return container;
}

static UIImage *DKASparkleImage(void) {
    static UIImage *image;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(8, 8), NO, 0);
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1 alpha:0.9].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(2, 2, 4, 4));
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

static CAEmitterLayer *DKABuildSparkles(CGRect bounds) {
    CAEmitterLayer *emitter = [CAEmitterLayer layer];
    emitter.frame = bounds;
    emitter.emitterPosition = CGPointMake(bounds.size.width / 2, bounds.size.height + 10);
    emitter.emitterSize = CGSizeMake(bounds.size.width, 1);
    emitter.emitterShape = kCAEmitterLayerLine;
    CAEmitterCell *cell = [CAEmitterCell emitterCell];
    cell.contents = (__bridge id)DKASparkleImage().CGImage;
    NSInteger density = [DKADefaults() objectForKey:DKKeyAmbienceSparkleDensity]
        ? [DKADefaults() integerForKey:DKKeyAmbienceSparkleDensity] : 30;
    cell.birthRate = 1 + density / 5.0;
    cell.lifetime = 7;
    cell.velocity = 18;
    cell.velocityRange = 10;
    cell.emissionLongitude = -M_PI_2;
    cell.emissionRange = 0.4;
    cell.scale = 0.6;
    cell.scaleRange = 0.5;
    cell.alphaSpeed = -0.12;
    emitter.emitterCells = @[ cell ];
    return emitter;
}

static void DKAStartParallax(void) {
    if (!DKAOn(DKKeyAmbienceParallax)) return;
    if (!gDKAMotion) gDKAMotion = [[CMMotionManager alloc] init];
    if (gDKAMotion.isDeviceMotionActive) return;
    gDKAMotion.deviceMotionUpdateInterval = 1.0 / 30.0;
    [gDKAMotion startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue
                                    withHandler:^(CMDeviceMotion *motion, NSError *error) {
        if (!motion) return;
        CGFloat dx = motion.gravity.x * 14;
        CGFloat dy = -motion.gravity.y * 14;
        for (UIView *container in gDKAOrbContainers) {
            container.transform = CGAffineTransformMakeTranslation(dx, dy);
        }
    }];
}

static void DKAStopParallaxIfIdle(void) {
    if (!gDKAOrbContainers.count) [gDKAMotion stopDeviceMotionUpdates];
}

static BOOL DKAAppliesTo(BOOL isProfile) {
    NSInteger pages = [DKADefaults() integerForKey:DKKeyAmbiencePages];
    if (pages == 1) return isProfile;
    if (pages == 2) return !isProfile;
    return YES;
}

static void DKAApply(UIViewController *vc, BOOL isProfile) {
    if (!vc.isViewLoaded) return;
    UIView *orbs = objc_getAssociatedObject(vc, &kDKAOrbsKey);
    CAEmitterLayer *sparkles = objc_getAssociatedObject(vc, &kDKASparklesKey);
    BOOL wantOrbs = DKAOn(DKKeyAmbienceOrbs) && DKAAppliesTo(isProfile);
    BOOL wantSparkles = DKAOn(DKKeyAmbienceSparkles) && DKAAppliesTo(isProfile);

    if (wantOrbs && !orbs) {
        orbs = DKABuildOrbs(vc.view.bounds);
        orbs.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [vc.view insertSubview:orbs atIndex:MIN(1, (NSInteger)vc.view.subviews.count)];
        objc_setAssociatedObject(vc, &kDKAOrbsKey, orbs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!gDKAOrbContainers) gDKAOrbContainers = [NSMutableArray array];
        [gDKAOrbContainers addObject:orbs];
        DKAStartParallax();
    } else if (!wantOrbs && orbs) {
        [orbs removeFromSuperview];
        [gDKAOrbContainers removeObject:orbs];
        objc_setAssociatedObject(vc, &kDKAOrbsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        DKAStopParallaxIfIdle();
    }
    if (wantSparkles && !sparkles) {
        sparkles = DKABuildSparkles(vc.view.bounds);
        [vc.view.layer insertSublayer:sparkles atIndex:1];
        objc_setAssociatedObject(vc, &kDKASparklesKey, sparkles, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (!wantSparkles && sparkles) {
        [sparkles removeFromSuperlayer];
        objc_setAssociatedObject(vc, &kDKASparklesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%hook AWEProfileBaseContainerViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKAApply(self, YES);
}

%end

%hook AWEIMChatListViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig(animated);
    DKAApply(self, NO);
}

%end

%ctor {
    DKSettingsRegister(DKKeyAmbienceOrbs, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyAmbienceOrbs, @"光球", @"主页与消息页背景加柔和彩色光球。");
    });
    DKSettingsRegister(DKKeyAmbienceParallax, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyAmbienceParallax, @"光球视差", @"光球随手机倾斜轻轻漂移。");
    });
    DKSettingsRegister(DKKeyAmbienceSparkles, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyAmbienceSparkles, @"星点粒子", @"缓慢上飘的小星点。");
    });
    DKSettingsRegister(DKKeyAmbienceSparkleDensity, ^AWESettingItemModel *{
        return DKMakePercentSlider(DKKeyAmbienceSparkleDensity, @"粒子密度", nil, 30, nil);
    });
    DKSettingsRegister(DKKeyAmbiencePages, ^AWESettingItemModel *{
        return DKMakeChoice(DKKeyAmbiencePages, @"作用页面",
                            @[ @"主页和消息页", @"仅主页", @"仅消息页" ]);
    });
}
