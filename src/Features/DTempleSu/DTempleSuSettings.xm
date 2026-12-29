//
//  DTempleSuSettings.xm
//  DYxs — DTempleSu（TempleLab/DTempleSu 1.0.3，MIT）设置登记。
//
//  上游独立设置页注入器未合（DYxs 已 hook AWESettingBaseViewController
//  的 viewWillAppear，叠加会冲突）；通行凭证三行、团购通行开关、关于
//  彩蛋与 Telegram 入口改登记进 DYxs 设置体系，布局见 DKSettingsLayout.m
//  的「通行凭证」分区。状态文案与点击明细沿用上游 DAISettingsInjector。
//
//  团购开关：DYxs 侧键 DKXSPassGrouponEnabled 同步到上游读取的
//  dai_pass_groupon_enabled；默认关，改动后重启抖音生效（与上游一致）。
//  若用户此前装过独立版 DTempleSu 且已开启，首次登记时把上游键的值
//  采纳到 DKXS 键，避免开关显示与实际生效不一致。
//

#import "DKSettings.h"
#import "DAILoginPay.h"
#import "DAIStatusProbe.h"
#import "DAIEasterEgg.h"

static NSString *const kDKXSPassGrouponKey = @"DKXSPassGrouponEnabled";
static NSString *const kDAIPassGrouponKey = @"dai_pass_groupon_enabled";

static void DTempleSuSyncGrouponKey(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kDKXSPassGrouponKey]) {
        [defaults setBool:[defaults boolForKey:kDKXSPassGrouponKey] forKey:kDAIPassGrouponKey];
    } else if ([defaults objectForKey:kDAIPassGrouponKey]) {
        [defaults setBool:[defaults boolForKey:kDAIPassGrouponKey] forKey:kDKXSPassGrouponKey];
    }
}

static void DTempleSuAlert(UIViewController *presenter, NSString *title, NSString *message) {
    if (!presenter) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                     message:message
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

%ctor {
    DTempleSuSyncGrouponKey();

    // ---------- 通行凭证（状态实时检测，点击看明细） ----------
    DKSettingsRegister(@"DKXSPassAccountStatus", ^AWESettingItemModel *{
        BOOL account = DTCheckAccountActive();
        return DKSettingsWithoutBackup(DKMakeAction(@"DKXSPassAccountStatus", @"账号通行",
            account ? @"已生效 · 账号已登录" : @"未登录 · 团购与付费不可用",
            ^(__unused AWESettingItemModel *item, UIViewController *presenter) {
                NSString *uid = DTCheckAccountIdentifier();
                BOOL logged = uid.length > 0;
                DTempleSuAlert(presenter,
                    logged ? @"账号通行 · 已登录" : @"账号通行 · 未登录",
                    logged
                      ? [NSString stringWithFormat:@"当前账号 UID：%@\n\n登录态由抖音自行维护，插件只读取、不改写。", uid]
                      : @"客户端里读不到登录账号。\n\n如需使用团购与付费，请先在抖音内完成登录。");
            }));
    });
    DKSettingsRegister(@"DKXSPassGrouponStatus", ^AWESettingItemModel *{
        BOOL gonOn = DAIPassGrouponEnabled();
        BOOL groupon = DTCheckGrouponActive();
        NSString *detail = !gonOn ? @"未开启 · 在下方开启并重启抖音后生效"
            : (groupon ? @"已生效 · 团购页可下单"
                       : (DTCheckGrouponClass() ? @"待登录" : @"不可用 · 当前客户端无团购"));
        return DKSettingsWithoutBackup(DKMakeAction(@"DKXSPassGrouponStatus", @"团购通行", detail,
            ^(__unused AWESettingItemModel *item, UIViewController *presenter) {
                NSString *cls = DTCheckGrouponClass();
                BOOL logged = DTCheckAccountActive();
                if (cls.length > 0 && logged) {
                    DTempleSuAlert(presenter, @"团购通行 · 已生效", @"团购能力已在客户端加载，账号已登录。");
                } else if (cls.length > 0) {
                    DTempleSuAlert(presenter, @"团购通行 · 待登录", @"客户端具备团购能力，但当前未登录。");
                } else {
                    DTempleSuAlert(presenter, @"团购通行 · 不可用", @"这个版本的客户端里没有找到团购能力。");
                }
            }));
    });
    DKSettingsRegister(@"DKXSPassPayStatus", ^AWESettingItemModel *{
        BOOL pay = DTCheckPayActive();
        NSString *detail = pay ? @"已生效 · 收银台可拉起"
            : (DTCheckPayClass() ? @"待登录" : @"不可用 · 当前客户端无收银台");
        return DKSettingsWithoutBackup(DKMakeAction(@"DKXSPassPayStatus", @"付费通行", detail,
            ^(__unused AWESettingItemModel *item, UIViewController *presenter) {
                NSString *cls = DTCheckPayClass();
                BOOL logged = DTCheckAccountActive();
                if (cls.length > 0 && logged) {
                    DTempleSuAlert(presenter, @"付费通行 · 已生效", @"支付链路已在客户端加载，账号已登录。");
                } else if (cls.length > 0) {
                    DTempleSuAlert(presenter, @"付费通行 · 待登录", @"客户端具备支付能力，但当前未登录账号，付款页无法拉起。");
                } else {
                    DTempleSuAlert(presenter, @"付费通行 · 不可用", @"这个版本的客户端里没有找到支付能力。");
                }
            }));
    });

    // ---------- 团购通行开关（默认关，重启生效） ----------
    DKSettingsRegister(kDKXSPassGrouponKey, ^AWESettingItemModel *{
        return DKSettingsNeedsRestart(DKSettingsOnChange(DKSettingsWithInfo(
            DKMakeSwitch(kDKXSPassGrouponKey, @"启用团购通行", @""),
            @"默认关闭。开启后必须完全退出并重新打开抖音才生效：下次启动进主页后会做环境准备（dyld 镜像表路径改写），团购页才可下单。关闭同样需要重启生效。账号通行与付费通行不受此开关影响。"),
            ^{ DTempleSuSyncGrouponKey(); }));
    });

    // ---------- 关于 ----------
    DKSettingsRegister(@"DKXSPassAbout", ^AWESettingItemModel *{
        return DKSettingsWithoutBackup(DKMakeAction(@"DKXSPassAbout", @"关于 DTempleSu",
            @"通行凭证由 TempleLab/DTempleSu 合并", ^(__unused AWESettingItemModel *item, __unused UIViewController *presenter) {
                DAIShowEasterEggPanel();
            }));
    });
    DKSettingsRegister(@"DKXSPassTelegram", ^AWESettingItemModel *{
        return DKMakeWebLink(@"DKXSPassTelegram", @"Telegram 频道", @"https://t.me/TempleSus");
    });
}
