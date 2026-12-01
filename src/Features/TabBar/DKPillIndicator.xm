//
//  DKPillIndicator.xm
//  DYxs
//
//  悬浮胶囊底栏的胶囊指示器（移植自 DySkin v1.6.0 的 tabPillBar，按行为重写）：
//  DYxs 的玻璃底栏本身已是悬浮胶囊，本模块给选中 tab 加一枚滑动胶囊高亮，
//  切 tab 时弹簧滑到新位置。只作用于挂在抖音底栏里的自建 UITabBar。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import <objc/runtime.h>

static NSUserDefaults *DKPDefaults(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKPOn(void) { return DKDySkinOn() && [DKPDefaults() boolForKey:DKKeyPillIndicator]; }
static NSInteger DKPStyle(void) { return [DKPDefaults() integerForKey:DKKeyPillIndicatorStyle]; }

static char kDKPPillKey;
static char kDKPPillGradientKey;
static char kDKPPillIndexKey;

static BOOL DKPIsGlassBar(UITabBar *bar) {
    UIView *view = bar.superview;
    for (int depth = 0; view && depth < 4; depth++) {
        if ([NSStringFromClass(view.class) isEqualToString:@"AWENormalModeTabBar"]) return YES;
        view = view.superview;
    }
    return NO;
}

static NSArray<UIView *> *DKPTabButtons(UITabBar *bar) {
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    for (UIView *sub in bar.subviews) {
        if ([NSStringFromClass(sub.class) isEqualToString:@"_UITabButton"]) [buttons addObject:sub];
    }
    [buttons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return a.frame.origin.x < b.frame.origin.x ? NSOrderedAscending : NSOrderedDescending;
    }];
    return buttons;
}

static UIView *DKPEnsurePill(UITabBar *bar) {
    UIView *pill = objc_getAssociatedObject(bar, &kDKPPillKey);
    if (pill) return pill;
    pill = [[UIView alloc] init];
    pill.userInteractionEnabled = NO;
    pill.layer.borderWidth = 0.5;
    pill.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.25].CGColor;
    // 垫在 tab 按钮下面、底板上面：插到第一个 _UITabButton 之前。
    UIView *firstButton = DKPTabButtons(bar).firstObject;
    if (firstButton) [bar insertSubview:pill belowSubview:firstButton];
    else [bar insertSubview:pill atIndex:0];
    objc_setAssociatedObject(bar, &kDKPPillKey, pill, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return pill;
}

static void DKPStylePill(UIView *pill) {
    CAGradientLayer *gradient = objc_getAssociatedObject(pill, &kDKPPillGradientKey);
    switch (DKPStyle()) {
        case 1: // 品牌红
            [gradient removeFromSuperlayer];
            objc_setAssociatedObject(pill, &kDKPPillGradientKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            pill.backgroundColor = [UIColor colorWithRed:0.98 green:0.25 blue:0.35 alpha:0.85];
            break;
        case 2: // 渐变
            pill.backgroundColor = UIColor.clearColor;
            if (!gradient) {
                gradient = [CAGradientLayer layer];
                gradient.colors = @[
                    (__bridge id)[UIColor colorWithRed:0.98 green:0.45 blue:0.65 alpha:0.9].CGColor,
                    (__bridge id)[UIColor colorWithRed:0.55 green:0.35 blue:0.98 alpha:0.9].CGColor,
                    (__bridge id)[UIColor colorWithRed:0.30 green:0.65 blue:0.98 alpha:0.9].CGColor,
                ];
                gradient.startPoint = CGPointMake(0, 0.5);
                gradient.endPoint = CGPointMake(1, 0.5);
                [pill.layer insertSublayer:gradient atIndex:0];
                objc_setAssociatedObject(pill, &kDKPPillGradientKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            gradient.frame = pill.bounds;
            gradient.cornerRadius = pill.bounds.size.height / 2;
            break;
        default: // 半透白
            [gradient removeFromSuperlayer];
            objc_setAssociatedObject(pill, &kDKPPillGradientKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.20];
            break;
    }
}

static void DKPSyncPill(UITabBar *bar) {
    UIView *existing = objc_getAssociatedObject(bar, &kDKPPillKey);
    if (!DKPOn()) {
        [existing removeFromSuperview];
        objc_setAssociatedObject(bar, &kDKPPillKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(bar, &kDKPPillIndexKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    NSArray<UIView *> *buttons = DKPTabButtons(bar);
    NSInteger index = bar.selectedItem ? [bar.items indexOfObject:bar.selectedItem] : NSNotFound;
    if (index == NSNotFound || index >= (NSInteger)buttons.count) return;
    UIView *pill = DKPEnsurePill(bar);
    CGRect target = CGRectInset(buttons[index].frame, 3, 5);
    pill.layer.cornerRadius = target.size.height / 2;
    NSNumber *lastIndex = objc_getAssociatedObject(bar, &kDKPPillIndexKey);
    if (lastIndex && lastIndex.integerValue != index && !CGRectEqualToRect(pill.frame, CGRectZero)) {
        [UIView animateWithDuration:0.32 delay:0
             usingSpringWithDamping:0.82 initialSpringVelocity:0.4
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ pill.frame = target; } completion:nil];
    } else if (!CGRectEqualToRect(pill.frame, target)) {
        pill.frame = target;
    }
    objc_setAssociatedObject(bar, &kDKPPillIndexKey, @(index), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    DKPStylePill(pill);
}

%hook UITabBar

- (void)layoutSubviews {
    %orig;
    if (DKPIsGlassBar(self)) DKPSyncPill(self);
}

%end

%ctor {
    DKSettingsRegister(DKKeyPillIndicator, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyPillIndicator, @"胶囊指示器", @"给玻璃底栏的选中页加一枚滑动胶囊高亮。");
    });
    DKSettingsRegister(DKKeyPillIndicatorStyle, ^AWESettingItemModel *{
        return DKMakeChoice(DKKeyPillIndicatorStyle, @"指示器样式",
                            @[ @"半透白", @"品牌红", @"渐变" ]);
    });
}
