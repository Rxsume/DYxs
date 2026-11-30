//
//  DKUpdateBlock.xm
//  屏蔽 App 更新（独立开关 DKKeyBlockAppUpdate，默认关）。
//  拦截点（DY778 1.1-2 experimental.hideUpdatePopup 同源线索，类名/方法名
//  取自其 dylib 字符串表）：
//  ① AWENewVersionAlertManager 的 checkAppNewVersion* 检查方法——运行时
//     swizzle，只装类上真实存在的方法，开关开时不调用原实现；
//  ② AWEVersionUpdateAlert 出现时立即退出（VC 走 dismiss、View 走移除，
//     按运行时真实类型分流）；
//  ③ presentViewController 兜底：版本更新类控制器与含更新字样的系统
//     弹窗不呈现。
//  事件环形缓冲 40 条，摇一摇导出带出核对哪层命中。
//

#import "DKUpdateBlock.h"
#import "DKKeys.h"
#import "DKSettings.h"
#import "DKUtils.h"
#import <objc/runtime.h>
#import <objc/message.h>

static NSMutableArray<NSString *> *gUBEvents = nil;
static NSTimeInterval gUBStart = 0;

static void DKUBLog(NSString *format, ...) {
    if (!gUBEvents) {
        gUBEvents = [NSMutableArray array];
        gUBStart = CACurrentMediaTime();
    }
    va_list args;
    va_start(args, format);
    NSString *body = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [gUBEvents addObject:[NSString stringWithFormat:@"[%.2f] %@", CACurrentMediaTime() - gUBStart, body]];
    while (gUBEvents.count > 40) [gUBEvents removeObjectAtIndex:0];
}

NSString *DKUpdateBlockText(void) {
    NSMutableString *text = [NSMutableString stringWithString:@"\n=== update block ===\n"];
    [text appendFormat:@"enabled=%d\n", DKPrefBool(DKKeyBlockAppUpdate) ? 1 : 0];
    if (gUBEvents.count == 0) [text appendString:@"(no events)\n"];
    for (NSString *event in gUBEvents) [text appendFormat:@"%@\n", event];
    return text;
}

static BOOL DKUBEnabled(void) {
    return DKPrefBool(DKKeyBlockAppUpdate);
}

// 检查方法原 IMP 表：键 = 类名|选择子|meta（meta=1 为类方法）。
// 参数一律 void*：检查方法可能带 BOOL/整数等非对象参数，id 形参会被
// ARC 在入口 retain，小整数（如 1）直接崩（0.6.9.87 真机闪退定案）。
typedef void (*DKUBVoidIMP)(id, SEL, void *, void *, void *, void *);
static NSMutableDictionary<NSString *, NSValue *> *gUBOriginals = nil;

static void DKUBCheckReplacement(id self, SEL _cmd, void *a, void *b, void *c, void *d) {
    if (DKUBEnabled()) {
        DKUBLog(@"blocked check %@.%@", NSStringFromClass([self class]), NSStringFromSelector(_cmd));
        return;
    }
    int meta = ((id)[self class] == self) ? 1 : 0;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%d",
                     NSStringFromClass([self class]), NSStringFromSelector(_cmd), meta];
    DKUBVoidIMP orig = (DKUBVoidIMP)[gUBOriginals[key] pointerValue];
    if (orig) orig(self, _cmd, a, b, c, d);
}

static BOOL DKUBClassDefinesMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    BOOL found = NO;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == sel) { found = YES; break; }
    }
    free(methods);
    return found;
}

static void DKUBInstallCheckHooks(void) {
    if (!gUBOriginals) gUBOriginals = [NSMutableDictionary dictionary];
    Class cls = NSClassFromString(@"AWENewVersionAlertManager");
    if (!cls) {
        DKUBLog(@"AWENewVersionAlertManager not found");
        return;
    }
    NSArray<NSString *> *names = @[
        @"checkAppNewVersion",
        @"checkAppNewVersionInhouse",
        @"checkAppNewVersionInhouseWithDelay",
        @"checkAppNewVersionTestFlight",
        @"checkInhouseNewVersionWithDelay",
    ];
    for (NSString *name in names) {
        SEL sel = NSSelectorFromString(name);
        for (int meta = 0; meta < 2; meta++) {
            Class target = meta ? object_getClass(cls) : cls;
            if (!DKUBClassDefinesMethod(target, sel)) continue;
            Method method = class_getInstanceMethod(target, sel);
            if (!method) continue;
            NSString *key = [NSString stringWithFormat:@"%@|%@|%d", NSStringFromClass(cls), name, meta];
            if (gUBOriginals[key]) continue;
            gUBOriginals[key] = [NSValue valueWithPointer:(void *)method_getImplementation(method)];
            method_setImplementation(method, (IMP)DKUBCheckReplacement);
            DKUBLog(@"hooked %@%@.%@", meta ? @"+" : @"-", NSStringFromClass(cls), name);
        }
    }
}

// 强制更新弹窗走 DUXAlertDialog 呈现（40.1.0 真机实证：check 已 blocked 仍弹窗，
// 触发不经 checkAppNewVersion）。按弹窗文字内容匹配：版本更新/立即升级/退出应用。
static BOOL DKUBViewTreeHasUpdateText(UIView *view) {
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *text = [(UILabel *)view text];
        if (text.length
            && ([text containsString:@"版本更新"]
                || [text containsString:@"立即升级"]
                || [text containsString:@"退出应用"]
                || [text containsString:@"版本过低"])) {
            return YES;
        }
    }
    for (UIView *sub in view.subviews) {
        if (DKUBViewTreeHasUpdateText(sub)) return YES;
    }
    return NO;
}

static BOOL DKUBIsUpdateDialog(UIViewController *vc) {
    if (!vc) return NO;
    NSString *name = NSStringFromClass([vc class]);
    if (![name containsString:@"DUXAlertDialog"]) return NO;
    [vc loadViewIfNeeded];
    return DKUBViewTreeHasUpdateText(vc.view);
}

@interface AWEVersionUpdateAlert : UIViewController
@end

%hook AWEVersionUpdateAlert

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (!DKUBEnabled()) return;
    DKUBLog(@"dismissed AWEVersionUpdateAlert (viewWillAppear)");
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.presentingViewController) {
            [self dismissViewControllerAnimated:NO completion:nil];
        } else if (self.parentViewController) {
            [self willMoveToParentViewController:nil];
            [self.view removeFromSuperview];
            [self removeFromParentViewController];
        }
    });
}

- (void)didMoveToWindow {
    %orig;
    if (!DKUBEnabled()) return;
    DKUBLog(@"removed AWEVersionUpdateAlert (didMoveToWindow)");
    if ([self isKindOfClass:[UIView class]]) {
        [(UIView *)self removeFromSuperview];
    } else {
        [self.view removeFromSuperview];
    }
}

%end

%hook UIViewController

- (void)presentViewController:(UIViewController *)viewControllerToPresent
                     animated:(BOOL)flag
                   completion:(void (^)(void))completion {
    if (DKUBEnabled() && viewControllerToPresent) {
        NSString *name = NSStringFromClass([viewControllerToPresent class]);
        BOOL isUpdateVC = [name containsString:@"VersionUpdate"]
            || [name containsString:@"UpdateAlert"]
            || [name containsString:@"NewVersion"];
        BOOL isUpdateAlert = NO;
        if ([viewControllerToPresent isKindOfClass:[UIAlertController class]]) {
            UIAlertController *alert = (UIAlertController *)viewControllerToPresent;
            NSString *text = [NSString stringWithFormat:@"%@ %@",
                              alert.title ?: @"", alert.message ?: @""];
            isUpdateAlert = [text containsString:@"更新"]
                || [text containsString:@"升级"]
                || [text containsString:@"新版本"];
        }
        if (isUpdateVC || isUpdateAlert) {
            DKUBLog(@"blocked present %@", name);
            if (completion) completion();
            return;
        }
        if (DKUBIsUpdateDialog(viewControllerToPresent)) {
            DKUBLog(@"blocked present %@ (update dialog text)", name);
            if (completion) completion();
            return;
        }
    }
    %orig;
}

%end

// 弹窗文字可能在呈现后才写入；出现后再核一遍，命中即退。
@interface DUXAlertDialog : UIViewController
@end

%hook DUXAlertDialog

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    if (!DKUBEnabled()) return;
    if (!DKUBViewTreeHasUpdateText(self.view)) return;
    DKUBLog(@"dismissed DUXAlertDialog (update dialog text)");
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.presentingViewController) {
            [self dismissViewControllerAnimated:NO completion:nil];
        } else if (self.parentViewController) {
            [self willMoveToParentViewController:nil];
            [self.view removeFromSuperview];
            [self removeFromParentViewController];
        }
    });
}

%end

%ctor {
    DKSettingsRegister(DKKeyBlockAppUpdate, ^AWESettingItemModel *{
        return DKMakeSwitch(DKKeyBlockAppUpdate, @"屏蔽 App 更新",
            @"开启后，抖音不再弹出版本更新提示（包括强制更新弹窗）。服务端若对旧版本停服则无法绕过。");
    });
    DKUBInstallCheckHooks();
    if (!NSClassFromString(@"AWENewVersionAlertManager")) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            DKUBInstallCheckHooks();
        });
    }
}
