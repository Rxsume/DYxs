// 个人主页作品栏标签隐藏（DySkin 1.6.2 新增3 的行为重写，视图层防御式）。
// 按标签标题隐藏我主页作品栏的标签项，至少保留一个可见。
// 只藏标签条上的项，不动 pager 数据源（左右滑仍可到被藏页），等导出校准后再做数据源过滤。
// 默认关，受「主题与美化」总开关门控。
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "DKKeys.h"
#import "DKSettings.h"
#import "DouyinHeaders.h"

static BOOL DKPTOn(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    return [defaults boolForKey:DKKeyDySkinEnabled] && [defaults boolForKey:DKKeyProfileTabHideEnabled];
}

static NSSet<NSString *> *DKPTHiddenTitles(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableSet<NSString *> *titles = [NSMutableSet set];
    if ([defaults boolForKey:DKKeyProfileTabHideWorks]) [titles addObject:@"作品"];
    if ([defaults boolForKey:DKKeyProfileTabHideDynamics]) [titles addObject:@"动态"];
    if ([defaults boolForKey:DKKeyProfileTabHideLikes]) [titles addObject:@"喜欢"];
    if ([defaults boolForKey:DKKeyProfileTabHideFavorites]) [titles addObject:@"收藏"];
    if ([defaults boolForKey:DKKeyProfileTabHideCollections]) [titles addObject:@"合集"];
    if ([defaults boolForKey:DKKeyProfileTabHideGoods]) [titles addObject:@"商品"];
    if ([defaults boolForKey:DKKeyProfileTabHideMusic]) [titles addObject:@"音乐"];
    if ([defaults boolForKey:DKKeyProfileTabHideAlbums]) [titles addObject:@"专辑"];
    return titles;
}

static NSString *DKPTLabelText(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) return ((UILabel *)view).text;
    for (UIView *sub in view.subviews) {
        NSString *text = DKPTLabelText(sub);
        if (text.length > 0) return text;
    }
    return nil;
}

static BOOL DKPTIsTabStrip(UIView *view) {
    NSString *name = NSStringFromClass(view.class);
    if (!([name containsString:@"Tab"] || [name containsString:@"Segment"] || [name containsString:@"Pager"])) return NO;
    NSInteger textItems = 0;
    for (UIView *sub in view.subviews) {
        NSString *text = DKPTLabelText(sub);
        if (text.length > 0 && text.length <= 6) textItems++;
    }
    return textItems >= 3;
}

static void DKPTApply(UIView *root) {
    NSSet<NSString *> *hidden = DKPTHiddenTitles();
    if (hidden.count == 0) return;
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count > 0) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if (DKPTIsTabStrip(view)) {
            NSMutableArray<UIView *> *items = [NSMutableArray array];
            for (UIView *sub in view.subviews) {
                NSString *text = DKPTLabelText(sub);
                if (text.length > 0 && text.length <= 6) [items addObject:sub];
            }
            NSInteger visibleCount = 0;
            for (UIView *item in items) {
                NSString *text = DKPTLabelText(item);
                BOOL shouldHide = [hidden containsObject:text];
                item.hidden = shouldHide;
                if (!shouldHide) visibleCount++;
            }
            if (visibleCount == 0 && items.count > 0) {
                items.firstObject.hidden = NO;
            }
        }
        [stack addObjectsFromArray:view.subviews];
    }
}

%hook AWEProfileBaseContainerViewController

- (void)viewDidLayoutSubviews {
    %orig;
    if (!DKPTOn()) return;
    if ([self respondsToSelector:@selector(isInUserHomePage)] && self.isInUserHomePage) {
        @try { DKPTApply(self.view); } @catch (__unused NSException *exception) {}
    }
}

%end

%ctor {
    DKSettingsRegister(DKKeyProfileTabHideEnabled, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideEnabled, @"作品栏标签隐藏", @"隐藏我主页作品栏选中的标签，至少保留一个。");
    });
    DKSettingsRegister(DKKeyProfileTabHideWorks, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideWorks, @"隐藏「作品」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideDynamics, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideDynamics, @"隐藏「动态」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideLikes, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideLikes, @"隐藏「喜欢」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideFavorites, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideFavorites, @"隐藏「收藏」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideCollections, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideCollections, @"隐藏「合集」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideGoods, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideGoods, @"隐藏「商品」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideMusic, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideMusic, @"隐藏「音乐」", @"");
    });
    DKSettingsRegister(DKKeyProfileTabHideAlbums, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyProfileTabHideAlbums, @"隐藏「专辑」", @"");
    });
}
