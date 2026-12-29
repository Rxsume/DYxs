#import "DAIStatusProbe.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>

static id DTKV(id obj, NSString *key) {
    if (!obj || !key) return nil;
    @try { return [obj valueForKey:key]; } @catch (NSException *e) { return nil; }
}

static NSString *DTStr(id v) {
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return nil;
}

#pragma mark - 账号

// 抖音的登录态挂在几个用户服务单例上，挨个问一遍；读到 userID 才算真的登录。
static id DTCurrentLoginUser(void) {
    NSArray<NSString *> *clsNames = @[@"AWEUserService", @"DYUserServiceImp", @"AWEAccountManager", @"IESLiveUserServiceImpl"];
    NSArray<NSString *> *singletonSels = @[@"sharedService", @"sharedInstance", @"defaultService", @"sharedManager", @"defaultManager"];
    NSArray<NSString *> *userSels = @[@"currentLoginUser", @"currentUser", @"user"];
    for (NSString *cn in clsNames) {
        Class cls = NSClassFromString(cn);
        if (!cls) continue;
        for (NSString *ss in singletonSels) {
            SEL s = NSSelectorFromString(ss);
            if (![cls respondsToSelector:s]) continue;
            id inst = nil;
            @try { inst = ((id (*)(id, SEL))objc_msgSend)(cls, s); }
            @catch (NSException *e) { inst = nil; }
            if (!inst) continue;
            for (NSString *us in userSels) {
                id u = DTKV(inst, us);
                if (u && DTStr(DTKV(u, @"userID")).length > 0) return u;
            }
        }
    }
    return nil;
}

NSString *DTCheckAccountIdentifier(void) {
    // 每次读都要遍历单例 + KVC，页面每次重建会调 4~6 次；缓存 2 秒足够
    static NSString *cached = nil;
    static NSTimeInterval at = 0;
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    if (now - at < 2.0 && at > 0) return cached;
    at = now;
    id user = DTCurrentLoginUser();
    NSString *uid = user ? DTStr(DTKV(user, @"userID")) : nil;
    cached = uid.length > 0 ? uid : nil;
    return cached;
}

BOOL DTCheckAccountActive(void) {
    return DTCheckAccountIdentifier().length > 0;
}

#pragma mark - 团购 / 支付

// 客户端里这些能力类的真实名字跟猜测的完整类名对不上（二进制里只有 GrouponC/GrouponImpl 这类片段），
// 所以直接遍历运行时类表按关键字找，找到才说明这个版本真的带这套能力。
static NSString *DTCSearchClassContaining(NSString *keyword) {
    if (keyword.length == 0) return nil;
    const char *needle = keyword.UTF8String;
    if (!needle) return nil;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return nil;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return nil;
    NSString *hit = nil;
    count = objc_getClassList(classes, count);
    for (int i = 0; i < count; i++) {
        // class_getName 拿 C 字符串直接 strstr，别再给几万个类各造一个 NSString
        const char *nm = class_getName(classes[i]);
        if (nm && nm[0] && strstr(nm, needle)) {
            hit = @(nm);
            break;
        }
    }
    free(classes);
    return hit;
}

NSString *DTCheckGrouponClass(void) {
    static NSString *cached;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *kw in @[@"GrouponContainerViewController", @"GrouponTabManager", @"GrouponImpl", @"GrouponSubPageVCManager", @"Groupon"]) {
            NSString *hit = DTCSearchClassContaining(kw);
            if (hit.length > 0) { cached = hit; break; }
        }
    });
    return cached;
}

NSString *DTCheckPayClass(void) {
    static NSString *cached;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (NSString *kw in @[@"PayServiceImpl", @"PayService", @"BDUGPayManager", @"IAPService", @"WalletService"]) {
            NSString *hit = DTCSearchClassContaining(kw);
            if (hit.length > 0) { cached = hit; break; }
        }
    });
    return cached;
}

BOOL DTCheckGrouponActive(void) {
    // 能力在客户端里，且必须已登录账号，团购下单才有意义
    return DTCheckGrouponClass() != nil && DTCheckAccountActive();
}

BOOL DTCheckPayActive(void) {
    return DTCheckPayClass() != nil && DTCheckAccountActive();
}
