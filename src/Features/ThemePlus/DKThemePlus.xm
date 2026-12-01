//
//  DKThemePlus.xm
//  DYxs
//
//  主题与美化补强（DySkin v1.6 说明对照缺口，行为重写）：
//  - 我的主页组件自由开关：资料/简介/统计/标签/快捷入口/服务区/提醒横幅
//  - 他人主页美化三样式：星幕画报/玻璃档案卡/电影海报（覆盖层，不动原生结构）
//  - 他人主页合集悬浮小胶囊、轻点复制抖音号、喜欢小锁、关注按钮玫瑰玻璃
//  全部默认关，且受主题与美化总开关门控；他人主页相关按类名/文案防御式定位，
//  找不到就什么都不做。
//

#import "DKSettings.h"
#import "DKKeys.h"
#import "DouyinHeaders.h"
#import <objc/runtime.h>

static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKTPOn(NSString *key) { return DKDySkinOn() && [NSUserDefaults.standardUserDefaults boolForKey:key]; }
static NSInteger DKTPInt(NSString *key) { return DKDySkinOn() ? [NSUserDefaults.standardUserDefaults integerForKey:key] : 0; }

static AWEProfileBaseContainerViewController *DKTPContainerForView(UIView *view) {
    UIResponder *responder = view;
    while ((responder = [responder nextResponder])) {
        if ([responder isKindOfClass:NSClassFromString(@"AWEProfileBaseContainerViewController")]) {
            return (AWEProfileBaseContainerViewController *)responder;
        }
    }
    return nil;
}

static BOOL DKTPIsOwnProfile(UIView *view) {
    AWEProfileBaseContainerViewController *vc = DKTPContainerForView(view);
    return vc && [vc respondsToSelector:@selector(isInUserHomePage)] && vc.isInUserHomePage;
}

static void DKTPHideIfOn(UIView *view, NSString *key) {
    if (!view) return;
    BOOL hide = DKTPOn(key) && DKTPIsOwnProfile(view);
    if (hide) {
        view.hidden = YES;
        view.alpha = 0;
    }
}

#pragma mark - 我的主页组件开关

@interface AWEProfileHeaderNameAreaSectionCell : UICollectionViewCell
@end
@interface AWEProfileHeaderSignatureCollectionViewCell : UICollectionViewCell
@end
@interface AWEProfileHeaderSocialStatisticCollectionViewCellV : UICollectionViewCell
@end
@interface AWEProfileHeaderTagAreaCell : UICollectionViewCell
@end
@interface AWEProfileHeaderHomeShortcutView : UIView
@end
@interface AWEProfileHeaderProvidedServiceCollectionView : UICollectionView
@end
@interface AWEProfileHeaderRemindBannerView : UIView
@end

%hook AWEProfileHeaderNameAreaSectionCell
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideNameArea); }
%end

%hook AWEProfileHeaderNameAreaSectionCell_New
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideNameArea); }
%end

%hook AWEProfileHeaderSignatureCollectionViewCell
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideSignature); }
%end

%hook AWEProfileHeaderSocialStatisticCollectionViewCellV
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideStats); }
%end

%hook AWEProfileHeaderSocialStatisticCollectionViewCellV2
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideStats); }
%end

%hook AWEProfileHeaderTagAreaCell
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideTags); }
%end

%hook AWEProfileHeaderHomeShortcutView
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideShortcuts); }
%end

%hook AWEProfileHeaderProvidedServiceCollectionView
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideServices); }
%end

%hook AWEProfileHeaderRemindBannerView
- (void)layoutSubviews { %orig; DKTPHideIfOn(self, DKKeyProfileHideRemindBanner); }
%end

#pragma mark - 他人主页：工具

static void DKTPCollectViews(UIView *view, NSMutableArray<UIView *> *out, NSInteger depth) {
    if (!view || depth > 14 || out.count > 600) return;
    [out addObject:view];
    for (UIView *sub in view.subviews) DKTPCollectViews(sub, out, depth + 1);
}

static NSArray<UIView *> *DKTPAllViews(UIView *root) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    DKTPCollectViews(root, out, 0);
    return out;
}

static void DKTPToast(UIView *host, NSString *text) {
    if (!host || !text.length) return;
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    label.textColor = UIColor.whiteColor;
    label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.75];
    label.textAlignment = NSTextAlignmentCenter;
    label.layer.cornerRadius = 14;
    label.layer.masksToBounds = YES;
    CGSize size = [text sizeWithAttributes:@{NSFontAttributeName: label.font}];
    label.frame = CGRectMake((host.bounds.size.width - size.width - 28) / 2.0, host.bounds.size.height * 0.72, size.width + 28, 30);
    [host addSubview:label];
    [UIView animateWithDuration:0.3 delay:1.4 options:UIViewAnimationOptionCurveEaseOut animations:^{ label.alpha = 0; } completion:^(BOOL done) { [label removeFromSuperview]; }];
}

static UIImage *DKTPCoverImage(void) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"DYxsWallpaper"];
    for (NSString *name in @[@"header.jpg", @"global.jpg"]) {
        UIImage *image = [UIImage imageWithContentsOfFile:[dir stringByAppendingPathComponent:name]];
        if (image) return image;
    }
    return nil;
}

#pragma mark - 他人主页：美化覆盖层

static char kDKTPOverlayKey;
static char kDKTPOverlayStyleKey;
static char kDKTPReadabilityKey;
static char kDKTPOriginalInsetKey;
static char kDKTPCapsuleKey;
static char kDKTPCopyGestureKey;
static char kDKTPLockKey;

static UIView *DKTPBuildOverlay(NSInteger style, CGFloat width, CGFloat height) {
    UIView *overlay = [[UIView alloc] init];
    overlay.userInteractionEnabled = NO;
    BOOL adaptive = DKTPOn(DKKeyOtherProfileAdaptiveScrim);
    BOOL dark = UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIImage *cover = DKTPCoverImage();
    if (style == 2) { // 玻璃档案卡
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        glass.frame = CGRectMake(16, 96, width - 32, 150);
        glass.layer.cornerRadius = 24;
        glass.layer.masksToBounds = YES;
        glass.layer.borderWidth = 0.5;
        glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        [overlay addSubview:glass];
        if (cover) {
            UIImageView *bg = [[UIImageView alloc] initWithImage:cover];
            bg.contentMode = UIViewContentModeScaleAspectFill;
            bg.frame = CGRectMake(0, 0, width, 260);
            bg.clipsToBounds = YES;
            bg.alpha = (adaptive && dark) ? 0.32 : 0.5;
            [overlay insertSubview:bg atIndex:0];
        }
    } else { // 星幕画报 / 电影海报：大封面 + 底部渐变
        CGFloat coverHeight = (style == 3) ? height * 0.52 : 280;
        if (cover) {
            UIImageView *bg = [[UIImageView alloc] initWithImage:cover];
            bg.contentMode = UIViewContentModeScaleAspectFill;
            bg.frame = CGRectMake(0, 0, width, coverHeight);
            bg.clipsToBounds = YES;
            [overlay addSubview:bg];
        } else {
            CAGradientLayer *gradient = [CAGradientLayer layer];
            gradient.colors = @[
                (__bridge id)[UIColor colorWithRed:0.10 green:0.12 blue:0.30 alpha:1].CGColor,
                (__bridge id)[UIColor colorWithRed:0.45 green:0.25 blue:0.55 alpha:1].CGColor,
            ];
            gradient.frame = CGRectMake(0, 0, width, coverHeight);
            [overlay.layer addSublayer:gradient];
        }
        CAGradientLayer *fade = [CAGradientLayer layer];
        CGFloat fadeAlpha = (adaptive && dark) ? 0.30 : 0.55;
        fade.colors = @[
            (__bridge id)[UIColor colorWithWhite:0 alpha:0].CGColor,
            (__bridge id)[UIColor colorWithWhite:0 alpha:fadeAlpha].CGColor,
        ];
        fade.frame = CGRectMake(0, coverHeight - 90, width, 90);
        [overlay.layer addSublayer:fade];
    }
    return overlay;
}

static UICollectionView *DKTPFirstCollectionView(UIView *root) {
    for (UIView *view in DKTPAllViews(root)) {
        if ([view isKindOfClass:UICollectionView.class]) return (UICollectionView *)view;
    }
    return nil;
}

static void DKTPApplyOtherProfile(AWEProfileBaseContainerViewController *vc) {
    if (!vc.isViewLoaded) return;
    if ([vc respondsToSelector:@selector(isInUserHomePage)] && vc.isInUserHomePage) return;
    NSInteger style = DKTPInt(DKKeyOtherProfileStyle);
    UIView *overlay = objc_getAssociatedObject(vc, &kDKTPOverlayKey);
    NSNumber *appliedStyle = objc_getAssociatedObject(vc, &kDKTPOverlayStyleKey);
    if (style <= 0) {
        [overlay removeFromSuperview];
        objc_setAssociatedObject(vc, &kDKTPOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(vc, &kDKTPOverlayStyleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (overlay && appliedStyle.integerValue == style) return;
    [overlay removeFromSuperview];
    overlay = DKTPBuildOverlay(style, vc.view.bounds.size.width, vc.view.bounds.size.height);
    overlay.frame = vc.view.bounds;
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view insertSubview:overlay atIndex:0];
    objc_setAssociatedObject(vc, &kDKTPOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc, &kDKTPOverlayStyleKey, @(style), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UICollectionView *collection = DKTPFirstCollectionView(vc.view);
    if (collection) {
        if (!objc_getAssociatedObject(collection, &kDKTPOriginalInsetKey)) {
            objc_setAssociatedObject(collection, &kDKTPOriginalInsetKey, @(collection.contentInset.top), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat original = [objc_getAssociatedObject(collection, &kDKTPOriginalInsetKey) doubleValue];
        UIEdgeInsets inset = collection.contentInset;
        inset.top = original + (style == 2 ? 60 : 120);
        collection.contentInset = inset;
    }
    // 深浅色自适应：给数据栏加一层可读性底（防御式，找不到就不加）。
    if (DKTPOn(DKKeyOtherProfileAdaptiveScrim)) {
        @try {
            for (UIView *view in DKTPAllViews(vc.view)) {
                if (![NSStringFromClass(view.class) containsString:@"SocialStatistic"]) continue;
                UIView *host = view;
                if ([view isKindOfClass:UICollectionViewCell.class]) {
                    host = ((UICollectionViewCell *)view).contentView;
                }
                if (objc_getAssociatedObject(host, &kDKTPReadabilityKey)) continue;
                UIView *fill = [[UIView alloc] initWithFrame:host.bounds];
                fill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                fill.backgroundColor = [UIColor colorWithWhite:0 alpha:0.18];
                fill.layer.cornerRadius = 12;
                fill.userInteractionEnabled = NO;
                [host insertSubview:fill atIndex:0];
                objc_setAssociatedObject(host, &kDKTPReadabilityKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        } @catch (__unused NSException *exception) {
        }
    }
}

#pragma mark - 他人主页：合集胶囊 / 复制抖音号 / 喜欢小锁 / 玫瑰关注

@interface DKTPActionTarget : NSObject
@property (nonatomic, weak) UIViewController *host;
- (void)capsuleTapped;
- (void)copyIDTapped:(UITapGestureRecognizer *)gesture;
@end

@implementation DKTPActionTarget
- (void)capsuleTapped {
    UIView *root = self.host.view;
    if (!root) return;
    for (UIView *view in DKTPAllViews(root)) {
        NSString *label = view.accessibilityLabel;
        NSString *text = nil;
        if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
        if ([view isKindOfClass:UIButton.class]) text = [((UIButton *)view) titleForState:UIControlStateNormal];
        if ((label && [label containsString:@"合集"]) || (text && [text containsString:@"合集"])) {
            if ([view isKindOfClass:UIControl.class]) {
                [((UIControl *)view) sendActionsForControlEvents:UIControlEventTouchUpInside];
                return;
            }
            UIView *target = view;
            while (target && ![target isKindOfClass:UIControl.class]) target = target.superview;
            if (target) {
                [((UIControl *)target) sendActionsForControlEvents:UIControlEventTouchUpInside];
                return;
            }
        }
    }
    DKTPToast(root, @"没找到合集入口");
}

- (void)copyIDTapped:(UITapGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    NSString *text = nil;
    if ([view isKindOfClass:UILabel.class]) text = ((UILabel *)view).text;
    if (!text.length) text = view.accessibilityLabel;
    if (!text.length) return;
    NSString *value = text;
    NSRange colon = [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"：:"]];
    if (colon.location != NSNotFound) value = [[text substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!value.length) return;
    UIPasteboard.generalPasteboard.string = value;
    DKTPToast(self.host.view, @"抖音号已复制");
}
@end

static char kDKTPTargetKey;

static DKTPActionTarget *DKTPTargetFor(UIViewController *vc) {
    DKTPActionTarget *target = objc_getAssociatedObject(vc, &kDKTPTargetKey);
    if (!target) {
        target = [DKTPActionTarget new];
        target.host = vc;
        objc_setAssociatedObject(vc, &kDKTPTargetKey, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return target;
}

static void DKTPApplyOtherExtras(AWEProfileBaseContainerViewController *vc) {
    if (!vc.isViewLoaded) return;
    if ([vc respondsToSelector:@selector(isInUserHomePage)] && vc.isInUserHomePage) return;
    UIView *root = vc.view;
    DKTPActionTarget *target = DKTPTargetFor(vc);

    // 合集悬浮小胶囊
    UIButton *capsule = objc_getAssociatedObject(vc, &kDKTPCapsuleKey);
    if (DKTPOn(DKKeyOtherProfileCollectionCapsule)) {
        if (!capsule) {
            capsule = [UIButton buttonWithType:UIButtonTypeCustom];
            [capsule setTitle:@"合集" forState:UIControlStateNormal];
            capsule.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
            [capsule setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            capsule.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
            capsule.layer.cornerRadius = 17;
            capsule.layer.masksToBounds = YES;
            capsule.frame = CGRectMake(root.bounds.size.width - 86, root.bounds.size.height - 150, 64, 34);
            capsule.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
            [capsule addTarget:target action:@selector(capsuleTapped) forControlEvents:UIControlEventTouchUpInside];
            [root addSubview:capsule];
            objc_setAssociatedObject(vc, &kDKTPCapsuleKey, capsule, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } else if (capsule) {
        [capsule removeFromSuperview];
        objc_setAssociatedObject(vc, &kDKTPCapsuleKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSArray<UIView *> *views = DKTPAllViews(root);
    BOOL privateHint = NO;
    for (UIView *view in views) {
        if ([view isKindOfClass:UILabel.class]) {
            NSString *text = ((UILabel *)view).text ?: @"";
            if ([text containsString:@"仅自己可见"] || [text containsString:@"未公开"] || [text containsString:@"私密账号"]) privateHint = YES;
        }
    }

    for (UIView *view in views) {
        // 轻点复制抖音号
        if (DKTPOn(DKKeyOtherProfileCopyID) && [view isKindOfClass:UILabel.class]) {
            NSString *text = ((UILabel *)view).text ?: @"";
            if ([text containsString:@"抖音号"] && !objc_getAssociatedObject(view, &kDKTPCopyGestureKey)) {
                view.userInteractionEnabled = YES;
                UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:target action:@selector(copyIDTapped:)];
                [view addGestureRecognizer:tap];
                objc_setAssociatedObject(view, &kDKTPCopyGestureKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        // 喜欢小锁（页面出现私密提示文案时才加）
        if (DKTPOn(DKKeyOtherProfileLikeLock) && privateHint && [view isKindOfClass:UILabel.class]) {
            NSString *text = ((UILabel *)view).text ?: @"";
            if ([text isEqualToString:@"喜欢"] && !objc_getAssociatedObject(view, &kDKTPLockKey)) {
                UIImageView *lock = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
                lock.tintColor = [UIColor colorWithWhite:1 alpha:0.85];
                lock.frame = CGRectMake(view.bounds.size.width + 2, 2, 10, 10);
                [view addSubview:lock];
                objc_setAssociatedObject(view, &kDKTPLockKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        // 关注按钮玫瑰玻璃
        if (DKTPOn(DKKeyOtherProfileRoseFollow) && [view isKindOfClass:UIButton.class]) {
            NSString *title = [((UIButton *)view) titleForState:UIControlStateNormal] ?: @"";
            if ([title isEqualToString:@"关注"] || [title isEqualToString:@"已关注"] || [title isEqualToString:@"互相关注"] || [title isEqualToString:@"回关"]) {
                UIButton *button = (UIButton *)view;
                button.backgroundColor = [UIColor colorWithRed:0.94 green:0.42 blue:0.55 alpha:0.88];
                button.layer.cornerRadius = 16;
                button.layer.masksToBounds = YES;
                [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            }
        }
    }
}

%hook AWEProfileBaseContainerViewController
- (void)viewDidLayoutSubviews {
    %orig;
    DKTPApplyOtherProfile(self);
    DKTPApplyOtherExtras(self);
}
%end

#pragma mark - 设置登记

%ctor {
    DKSettingsRegister(DKKeyProfileHideNameArea, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideNameArea, @"隐藏资料区", @"隐藏我主页顶部的昵称资料区。");
    });
    DKSettingsRegister(DKKeyProfileHideSignature, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideSignature, @"隐藏简介", @"隐藏我主页的个人简介。");
    });
    DKSettingsRegister(DKKeyProfileHideStats, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideStats, @"隐藏统计数据", @"隐藏关注/粉丝/获赞数据栏。");
    });
    DKSettingsRegister(DKKeyProfileHideTags, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideTags, @"隐藏标签区", @"隐藏我主页的标签行。");
    });
    DKSettingsRegister(DKKeyProfileHideShortcuts, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideShortcuts, @"隐藏快捷入口", @"隐藏我主页的快捷入口行。");
    });
    DKSettingsRegister(DKKeyProfileHideServices, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideServices, @"隐藏服务区", @"隐藏我主页的服务区。");
    });
    DKSettingsRegister(DKKeyProfileHideRemindBanner, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileHideRemindBanner, @"隐藏提醒横幅", @"隐藏我主页顶部的提醒横幅。");
    });
    DKSettingsRegister(DKKeyOtherProfileStyle, ^AWESettingItemModel *{
        return DKMakeChoice(DKKeyOtherProfileStyle, @"他人主页美化",
                            @[ @"关闭", @"星幕画报", @"玻璃档案卡", @"电影海报" ]);
    });
    DKSettingsRegister(DKKeyOtherProfileCollectionCapsule, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyOtherProfileCollectionCapsule, @"合集悬浮胶囊", @"他人主页右下角加一枚合集小胶囊，点按打开合集。");
    });
    DKSettingsRegister(DKKeyOtherProfileCopyID, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyOtherProfileCopyID, @"轻点复制抖音号", @"在他人主页轻点抖音号即可复制。");
    });
    DKSettingsRegister(DKKeyOtherProfileLikeLock, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyOtherProfileLikeLock, @"喜欢小锁", @"对方喜欢不公开时，给「喜欢」标签加小锁图标。");
    });
    DKSettingsRegister(DKKeyOtherProfileRoseFollow, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyOtherProfileRoseFollow, @"关注按钮玫瑰玻璃", @"他人主页的关注按钮换成柔和玫瑰色。");
    });
    DKSettingsRegister(DKKeyOtherProfileAdaptiveScrim, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyOtherProfileAdaptiveScrim, @"深浅色自适应", @"深色下减轻他人主页美化遮罩，并给数据栏加可读性底。");
    });
}
