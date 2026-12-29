// DAILoginPay.m
// 诉说抖音助手 · 登录/支付模块
// 移植自 DDAllInOne v19：cryptid 内存修正 + mobileprovision 屏蔽 + bundle 伪装 + receipt + header + 布尔
// 默认常开，不提供开关（避免用户误关导致登录失败）

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/dyld_images.h>
#import <mach-o/loader.h>
#import <mach/mach.h>
#include <dlfcn.h>
#include <string.h>
#import "DTempleSuSafeMem.h"


static const char *LPdec(const uint8_t *src, int n, char *out);
static const uint8_t kRBA[] = {0x08,0x04,0x06,0x45,0x18,0x18,0x45,0x02,0x1b,0x03,0x04,0x05,0x0e,0x45,0x1e,0x0c,0x08,0x45,0x2a,0x1c,0x0e,0x06,0x0e};
static NSString *DAIRealBundle(void) {
    static NSString *v = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        char b[24];
        LPdec(kRBA, sizeof(kRBA), b);
        v = @(b);
    });
    return v;
}
static __unsafe_unretained NSBundle *gDAIMain = nil;

static const uint8_t kIDA[] = {0x28,0x2d,0x29,0x1e,0x05,0x0f,0x07,0x0e,0x22,0x0f,0x0e,0x05,0x1f,0x02,0x0d,0x02,0x0e,0x19,0x6b,0x08,0x04,0x06,0x45,0x18,0x18,0x45,0x02,0x1b,0x03,0x04,0x05,0x0e,0x45,0x1e,0x0c,0x08,0x45,0x2a,0x1c,0x0e,0x06,0x0e,0x6b,0x2a,0x1b,0x1b,0x22,0x0f,0x0e,0x05,0x1f,0x02,0x0d,0x02,0x0e,0x19,0x3b,0x19,0x0e,0x0d,0x02,0x13,0x6b,0x58,0x21,0x3f,0x3b,0x2e,0x2a,0x5f,0x3e,0x3e,0x5c,0x45,0x6b,0x28,0x23,0x2a,0x25,0x25,0x2e,0x27,0x34,0x25,0x2a,0x26,0x2e,0x6b,0x2a,0x1b,0x1b,0x4b,0x38,0x1f,0x04,0x19,0x0e,0x6b,0x2a,0x3b,0x3b,0x34,0x38,0x3f,0x24,0x39,0x2e,0x34,0x2a,0x3b,0x3b,0x34,0x22,0x2f,0x6b,0x5a,0x5a,0x59,0x53,0x6b,0x38,0x38,0x2a,0x1b,0x1b,0x22,0x2f};
static char gIDB[128];

static const char *LPdec(const uint8_t *src, int n, char *out) {
    for (int i = 0; i < n; i++) out[i] = (char)(src[i] ^ 0x6B);
    out[n] = 0;
    return out;
}
static void DAILog(NSString *fmt, ...) {
    (void)fmt;
}

/* ---------- cryptid 0->1（登录决定性） ---------- */
static int DAIPatchCryptids(void) {
    int fixed = 0;
    uint32_t one = 1;
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, "/Aweme.app/")) continue;
        const struct mach_header_64 *h = (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!h || !DTempleSuSafeReadable(h)) continue;
        if (h->magic != MH_MAGIC_64) continue;
        uintptr_t cur = (uintptr_t)(h + 1);
        for (uint32_t j = 0; j < h->ncmds; j++) {
            struct load_command *lc = (struct load_command *)cur;
            if (!DTempleSuSafeReadable(lc)) break;
            if (!lc->cmdsize) break;
            if (lc->cmd == LC_ENCRYPTION_INFO_64) {
                struct encryption_info_command_64 *ei = (void *)lc;
                if (DTempleSuSafeReadable(&ei->cryptid) && ei->cryptid == 0 &&
                    DTempleSuSafeWrite(&ei->cryptid, &one, sizeof(one))) fixed++;
            } else if (lc->cmd == LC_ENCRYPTION_INFO) {
                struct encryption_info_command *ei = (void *)lc;
                if (DTempleSuSafeReadable(&ei->cryptid) && ei->cryptid == 0 &&
                    DTempleSuSafeWrite(&ei->cryptid, &one, sizeof(one))) fixed++;
            }
            cur += lc->cmdsize;
        }
    }
    if (fixed) DAILog(@"cryptid fixed=%d", fixed);
    return fixed;
}

/* ---------- bundle 身份 ---------- */
// 官方包 Info.plist 原值（41.4.0 实测）
static NSDictionary *DAIIdentityKeys(void) {
    static NSDictionary *d = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        LPdec(kIDA, sizeof(kIDA), gIDB);
        char *p = gIDB;
        NSString *k1 = @(p); p += strlen(p) + 1;
        NSString *v1 = @(p); p += strlen(p) + 1;
        NSString *k2 = @(p); p += strlen(p) + 1;
        NSString *v2 = @(p); p += strlen(p) + 1;
        NSString *k3 = @(p); p += strlen(p) + 1;
        NSString *v3 = @(p); p += strlen(p) + 1;
        NSString *k4 = @(p); p += strlen(p) + 1;
        NSString *v4 = @(p); p += strlen(p) + 1;
        NSString *k5 = @(p);
        d = @{
            k1: v1,
            k2: v2,
            k3: v3,
            k4: @1142110895,
            k5: v4,
        };
    });
    return d;
}


static NSString *(*o_bid)(id, SEL);
static NSString *h_bid(id self, SEL _cmd) { if (self == gDAIMain) return DAIRealBundle(); return o_bid(self, _cmd); }

static NSDictionary *(*o_info)(id, SEL);
static NSDictionary *h_info(id self, SEL _cmd) {
    NSDictionary *d = o_info(self, _cmd);
    if (self != gDAIMain || !d) return d;
    static NSDictionary *cached = nil;
    static NSObject *lock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    if (!cached) {
        @synchronized (lock) {
            if (!cached) {
                NSMutableDictionary *m = [d mutableCopy];
                if (m) {
                    [m addEntriesFromDictionary:DAIIdentityKeys()];
                    cached = [m copy];
                }
            }
        }
    }
    return cached ?: d;
}

static id (*o_key)(id, SEL, NSString *);
static id h_key(id self, SEL _cmd, NSString *k) {
    if (self == gDAIMain && [k isKindOfClass:[NSString class]]) {
        id v = DAIIdentityKeys()[k];
        if (v) return v;
    }
    return o_key(self, _cmd, k);
}

/* ---------- mobileprovision 屏蔽 ---------- */
static NSString *(*o_pathRes)(id, SEL, NSString *, NSString *);
static NSString *h_pathRes(id self, SEL _cmd, NSString *n, NSString *e) {
    if (self != gDAIMain) return o_pathRes(self, _cmd, n, e);
    if ([n isEqualToString:@"embedded"] && [e isEqualToString:@"mobileprovision"]) return nil;
    return o_pathRes(self, _cmd, n, e);
}
static NSString *(*o_pathResDir)(id, SEL, NSString *, NSString *, NSString *);
static NSString *h_pathResDir(id self, SEL _cmd, NSString *n, NSString *e, NSString *d) {
    if (self != gDAIMain) return o_pathResDir(self, _cmd, n, e, d);
    if ([n isEqualToString:@"embedded"] && [e isEqualToString:@"mobileprovision"]) return nil;
    return o_pathResDir(self, _cmd, n, e, d);
}
static NSURL *(*o_urlRes)(id, SEL, NSString *, NSString *);
static NSURL *h_urlRes(id self, SEL _cmd, NSString *n, NSString *e) {
    if (self != gDAIMain) return o_urlRes(self, _cmd, n, e);
    if ([n isEqualToString:@"embedded"] && [e isEqualToString:@"mobileprovision"]) return nil;
    return o_urlRes(self, _cmd, n, e);
}
static NSURL *(*o_receipt)(id, SEL);
static NSURL *h_receipt(id self, SEL _cmd) {
    NSURL *u = o_receipt(self, _cmd);
    if (self != gDAIMain) return u;
    if (u.path && [u.path rangeOfString:@"sandboxReceipt"].location != NSNotFound)
        return [NSURL fileURLWithPath:[u.path stringByReplacingOccurrencesOfString:@"sandboxReceipt" withString:@"receipt"]];
    if (!u) return [NSURL fileURLWithPath:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"StoreKit/receipt"]];
    return u;
}

/* ---------- header 改写（header 名结果缓存，重复头名只做一次字典命中） ---------- */
static BOOL isBundleHeader(NSString *f) {
    if (!f) return NO;
    NSUInteger n = f.length;
    if (n < 8 || n > 17) return NO;
    static NSMutableDictionary *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionaryWithCapacity:32]; });
    NSNumber *hit = nil;
    @synchronized (cache) { hit = cache[f]; }
    if (hit) return hit.boolValue;
    BOOL r = NO;
    if ([f rangeOfString:@"undle" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        r = [f caseInsensitiveCompare:@"X-Bundle-ID"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"X-App-Bundle-ID"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"bundle_id"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"bundleId"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"bundle-identifier"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"bundle_identifier"] == NSOrderedSame ||
            [f caseInsensitiveCompare:@"app-bundle-id"] == NSOrderedSame;
    }
    @synchronized (cache) {
        if (cache.count > 128) [cache removeAllObjects];
        cache[[f copy]] = @(r);
    }
    return r;
}
static void (*o_setVal)(id, SEL, NSString *, NSString *);
static void h_setVal(id self, SEL _cmd, NSString *v, NSString *f) { if (isBundleHeader(f)) v = DAIRealBundle(); o_setVal(self, _cmd, v, f); }
static void (*o_addVal)(id, SEL, NSString *, NSString *);
static void h_addVal(id self, SEL _cmd, NSString *v, NSString *f) { if (isBundleHeader(f)) v = DAIRealBundle(); o_addVal(self, _cmd, v, f); }
static void (*o_setHdr)(id, SEL, NSDictionary *);
static void h_setHdr(id self, SEL _cmd, NSDictionary *h) {
    if (!h) { o_setHdr(self, _cmd, h); return; }
    BOOL changed = NO;
    NSMutableDictionary *m = nil;
    for (NSString *k in h) {
        if (isBundleHeader(k)) {
            if (!m) m = [h mutableCopy];
            m[k] = DAIRealBundle();
            changed = YES;
        }
    }
    o_setHdr(self, _cmd, changed ? m : h);
}

/* ---------- 安装 ---------- */
void DAISessionStart(void) {
    gDAIMain = [NSBundle mainBundle];
    DAILog(@"boot, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);

    @try { DAIPatchCryptids(); } @catch (__unused NSException *e) {}

    Class nb = objc_getClass("NSBundle");
    if (nb) {
        Method m;
        m = class_getInstanceMethod(nb, sel_registerName("bundleIdentifier"));
        if (m) { o_bid = (NSString *(*)(id, SEL))method_getImplementation(m); method_setImplementation(m, (IMP)h_bid); }
        m = class_getInstanceMethod(nb, sel_registerName("infoDictionary"));
        if (m) { o_info = (NSDictionary *(*)(id, SEL))method_getImplementation(m); method_setImplementation(m, (IMP)h_info); }
        m = class_getInstanceMethod(nb, sel_registerName("objectForInfoDictionaryKey:"));
        if (m) { o_key = (id (*)(id, SEL, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_key); }
        m = class_getInstanceMethod(nb, sel_registerName("pathForResource:ofType:"));
        if (m) { o_pathRes = (NSString *(*)(id, SEL, NSString *, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_pathRes); }
        m = class_getInstanceMethod(nb, sel_registerName("pathForResource:ofType:inDirectory:"));
        if (m) { o_pathResDir = (NSString *(*)(id, SEL, NSString *, NSString *, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_pathResDir); }
        m = class_getInstanceMethod(nb, sel_registerName("URLForResource:withExtension:"));
        if (m) { o_urlRes = (NSURL *(*)(id, SEL, NSString *, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_urlRes); }
        m = class_getInstanceMethod(nb, sel_registerName("appStoreReceiptURL"));
        if (m) { o_receipt = (NSURL *(*)(id, SEL))method_getImplementation(m); method_setImplementation(m, (IMP)h_receipt); }
    }

    Class mr = objc_getClass("NSMutableURLRequest");
    if (mr) {
        Method m = class_getInstanceMethod(mr, sel_registerName("setValue:forHTTPHeaderField:"));
        if (m) { o_setVal = (void (*)(id, SEL, NSString *, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_setVal); }
        m = class_getInstanceMethod(mr, sel_registerName("addValue:forHTTPHeaderField:"));
        if (m) { o_addVal = (void (*)(id, SEL, NSString *, NSString *))method_getImplementation(m); method_setImplementation(m, (IMP)h_addVal); }
    }
    Class sq = objc_getClass("NSURLSessionConfiguration");
    if (sq) {
        Method m = class_getInstanceMethod(sq, sel_registerName("setHTTPAdditionalHeaders:"));
        if (m) { o_setHdr = (void (*)(id, SEL, NSDictionary *))method_getImplementation(m); method_setImplementation(m, (IMP)h_setHdr); }
    }

#ifndef DAI_NO_HMD_SWEEP
#endif

    DAILog(@"ready");
}

BOOL DAIPassGrouponEnabled(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"dai_pass_groupon_enabled"];
}
