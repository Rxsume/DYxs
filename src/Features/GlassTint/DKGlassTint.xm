//
//  DKGlassTint.xm
//  DYxs
//
//  全局玻璃染色（移植自 DySkin v1.6.0 的 liquidGlassMode/glassTintColor，按行为重写）：
//  给界面里所有毛玻璃（UIVisualEffectView）叠一层自定义颜色，颜色与浓度可调，
//  DYxs 自建玻璃与抖音原生玻璃一并生效。小尺寸玻璃（角标等）跳过。
//

#import "DouyinHeaders.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import "DKColorScheme.h"
#import <objc/runtime.h>

static NSUserDefaults *DKTDefaults(void) { return NSUserDefaults.standardUserDefaults; }
static BOOL DKDySkinOn(void) { return [NSUserDefaults.standardUserDefaults boolForKey:DKKeyDySkinEnabled]; }
static BOOL DKTOn(void) { return DKDySkinOn() && [DKTDefaults() boolForKey:DKKeyGlassTintEnabled]; }

static char kDKTOverlayKey;
static char kDKTSignatureKey;

static UIColor *DKTTintColor(void) {
    NSString *hex = DKColorSchemeStoredColor(DKKeyGlassTintColor, NO);
    UIColor *color = hex.length ? DKColorSchemeRGB(hex) : nil;
    return color ?: [UIColor colorWithRed:0.55 green:0.35 blue:0.98 alpha:1];
}

static CGFloat DKTAlpha(void) {
    NSInteger percent = [DKTDefaults() objectForKey:DKKeyGlassTintAlpha]
        ? [DKTDefaults() integerForKey:DKKeyGlassTintAlpha] : 25;
    return MIN(MAX(percent, 0), 100) / 100.0 * 0.6;
}

static void DKTApply(UIVisualEffectView *effectView) {
    UIView *overlay = objc_getAssociatedObject(effectView, &kDKTOverlayKey);
    CGSize size = effectView.bounds.size;
    BOOL eligible = DKTOn() && effectView.effect && size.width >= 60 && size.height >= 30;
    if (!eligible) {
        [overlay removeFromSuperview];
        objc_setAssociatedObject(effectView, &kDKTOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(effectView, &kDKTSignatureKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!overlay) {
        overlay = [[UIView alloc] init];
        overlay.userInteractionEnabled = NO;
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [effectView.contentView insertSubview:overlay atIndex:0];
        objc_setAssociatedObject(effectView, &kDKTOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    overlay.frame = effectView.contentView.bounds;
    NSString *signature = [NSString stringWithFormat:@"%@|%.3f",
                           DKColorSchemeStoredColor(DKKeyGlassTintColor, NO) ?: @"", DKTAlpha()];
    if (![signature isEqualToString:objc_getAssociatedObject(effectView, &kDKTSignatureKey)]) {
        overlay.backgroundColor = [DKTTintColor() colorWithAlphaComponent:DKTAlpha()];
        objc_setAssociatedObject(effectView, &kDKTSignatureKey, signature, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

%hook UIVisualEffectView

- (void)layoutSubviews {
    %orig;
    DKTApply(self);
}

- (void)didMoveToWindow {
    %orig;
    if (self.window) DKTApply(self);
}

%end

static DKColorSample *DKTSample(void) {
    DKColorSample *sample = [DKColorSample new];
    sample.text = @"玻璃染色预览";
    sample.alpha = ^CGFloat { return 1.0; };
    return sample;
}

%ctor {
    DKSettingsRegister(DKKeyGlassTintEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyGlassTintEnabled, @"启用玻璃染色", @"给界面毛玻璃叠一层自定义颜色。");
    });
    DKSettingsRegister(DKKeyGlassTintColor, ^AWESettingItemModel *{
        return DKMakeColorPicker(DKKeyGlassTintColor, @"染色颜色", DKTSample());
    });
    DKSettingsRegister(DKKeyGlassTintAlpha, ^AWESettingItemModel *{
        return DKMakePercentSlider(DKKeyGlassTintAlpha, @"染色浓度", nil, 25, nil);
    });
}
