//
//  DTempleSuEntry.m
//  DYxs — 合并 TempleLab/DTempleSu 1.0.3（d550fe2，MIT，© TempleLab）。
//
//  合入范围（以实际上游代码为准，README 已过期）：
//  - 通行凭证三项真实状态检测（账号/团购/付费，DAIStatusProbe）
//  - 团购通行开关（默认关，重启生效；开启后主界面出现时执行
//    DAIEnvPrepare 改写 dyld 镜像表非白名单条目的路径）
//  - 环境隐藏/身份改写常开（DAILoginPay：cryptid 0->1、主 bundle 身份、
//    embedded.mobileprovision 屏蔽、receipt 路径、bundle-id 请求头改写）
//  - 关于彩蛋（DAIEasterEgg）
//  上游最新提交已移除 LC 隐藏 / HMD sweep，本合并亦无此二者。
//  未合：上游独立设置页注入器（DAISettingsInjector 等）——DYxs 已 hook
//  AWESettingBaseViewController 的 viewWillAppear，再叠一层会冲突；
//  设置行改登记进 DYxs 设置体系，见 DTempleSuSettings.xm。
//  DAIConfig.h 为上游残留死头文件（接口无实现、无引用），未合。
//
//  入口沿用上游 Tweak.m 构造期初始化：身份改写须在宿主自检前装好，
//  故 DAISessionStart 在 constructor 里同步执行，不延后到主界面。
//

#import <UIKit/UIKit.h>
#import "DAILoginPay.h"
#import "DAIEnvCheck.h"

/// 只认 com.ss.iphone.ugc.Aweme 前缀，后缀不限（Aweme1 / Aweme08 / AwemeLite …）
static BOOL DTSSupportedHost(void) {
    NSString *bid = [NSBundle mainBundle].bundleIdentifier ?: @"";
    return [bid hasPrefix:@"com.ss.iphone.ugc.Aweme"];
}

// 团购通行开启时：启动期不做 dyld 表修改，等主界面（keyWindow + rootViewController）出现后再做 EnvPrepare
static void DAIWaitThenEnvPrepare(int attempt) {
    if (attempt > 240) return;   // 最多等 60s
    UIApplication *app = [UIApplication sharedApplication];
    for (UIWindow *w in app.windows) {
        if (w.isKeyWindow && w.rootViewController) {
            @try { DAIEnvPrepare(); } @catch (__unused NSException *e) {}
            return;
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        DAIWaitThenEnvPrepare(attempt + 1);
    });
}

__attribute__((constructor))
static void DTempleSuInit(void) {
    @autoreleasepool {
        if (!DTSSupportedHost()) return;
        @try { DAISessionStart(); } @catch (__unused NSException *e) {}
        // 团购通行默认关闭；开启后下次启动会在进主页之后执行 EnvPrepare
        if (DAIPassGrouponEnabled()) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                DAIWaitThenEnvPrepare(0);
            });
        }
    }
}
