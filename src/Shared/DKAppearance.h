// 外观模式与液态玻璃样式（DySkin 1.6.2 外观页的行为重写）。
// 外观模式：0 跟随系统 / 1 浅色 / 2 深色，驱动壁纸深浅切换与他人主页自适应。
// 液态玻璃样式：0 清透玻璃 / 1 标准液态 / 2 经典磨砂，作用于 DYxs 自己的玻璃面。
#import <UIKit/UIKit.h>
#import "DKKeys.h"

static inline NSInteger DKAppearanceMode(void) {
    return [NSUserDefaults.standardUserDefaults integerForKey:DKKeyAppearanceMode];
}

static inline BOOL DKAppearanceIsDark(void) {
    NSInteger mode = DKAppearanceMode();
    if (mode == 1) return NO;
    if (mode == 2) return YES;
    return UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
}

static inline UIBlurEffect *DKGlassEffectForStyle(void) {
    NSInteger style = [NSUserDefaults.standardUserDefaults integerForKey:DKKeyLiquidGlassStyle];
    switch (style) {
        case 1: return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
        case 2: return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        default: return [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
    }
}
