//
//  DY778LiveBatchSupport.m
//  见 DY778LiveBatchSupport.h。直播批触发与框架符号的 DYxs 最小实现。
//

#import "DY778LiveBatchSupport.h"
#import "DY778Core.h"
#import "DY778Lamp.h"
#import "DY778LivePoints.h"
#import "DY778LiveRoomContext.h"
#import <objc/runtime.h>
#include <string.h>

#pragma mark - 当前直播间状态

static __weak UIViewController *DY778LiveBatchHost;
static NSString *DY778LiveBatchRoom;
static BOOL DY778LiveBatchActive;

static void DY778LiveBatchMain(dispatch_block_t block) {
    if (NSThread.isMainThread) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

static void DY778LiveBatchEnter(UIViewController *host, id roomHint) {
    if (!host) return;
    NSString *room = DY778LiveContextRoomID(host) ?: DY778LiveContextRoomID(roomHint);
    if (!room.length) return;
    DY778LiveBatchHost = host;
    DY778LiveBatchRoom = room;
    DY778LiveBatchActive = YES;
    DY778LampRefresh(host, room);
    DY778LivePointsBind(host, room);
}

static void DY778LiveBatchLeave(UIViewController *host, BOOL resign) {
    if (DY778LiveBatchHost == host) DY778LiveBatchActive = NO;
    DY778LampDeactivate(host);
    if (resign) DY778LivePointsPauseOrUnbind(host);
    else DY778LivePointsUnbind(host);
}

#pragma mark - 上游框架符号（最小实现）

BOOL DY778LiveIdentityAutomaticActionsPaused(void) { return NO; }
BOOL DY778LiveIdentityBlocksAutomationForRoom(__unused NSString *roomID) { return NO; }
BOOL DY778LiveIdentityGuestForRoom(__unused NSString *roomID) { return NO; }
BOOL DY778LiveToolsStealthActive(void) { return NO; }
BOOL DY778LiveEntriesMenuVisible(__unused UIViewController *host) { return NO; }
BOOL DY778LiveAssistantPanelIsPresented(__unused UIViewController *host) { return NO; }
BOOL DY778QuickOwnsController(__unused UIViewController *controller) { return NO; }

BOOL DY778LiveIdentityHasRoom(NSString *roomID) {
    return DY778LiveBatchActive && roomID.length && [DY778LiveBatchRoom isEqualToString:roomID];
}

void DY778LiveIdentityPerformForRoom(__unused NSString *roomID, __unused BOOL guest, dispatch_block_t action) {
    // DYxs 无游客身份切换，请求上下文即本人身份，直接执行。
    if (action) action();
}

BOOL DY778LiveToolsOwnerIsCurrent(UIViewController *owner, NSString *roomID) {
    if (!NSThread.isMainThread || !owner || !roomID.length) return NO;
    if (!DY778LiveBatchActive || DY778LiveBatchHost != owner ||
        ![DY778LiveBatchRoom isEqualToString:roomID] ||
        ![roomID isEqualToString:DY778LiveContextRoomID(owner)]) return NO;
    UIView *view = owner.viewIfLoaded;
    UIWindow *window = view.window;
    if (!window || window.hidden || CGRectIsEmpty(view.bounds) ||
        owner.isBeingDismissed || owner.isMovingFromParentViewController ||
        owner.presentedViewController ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    for (UIView *v = view; v; v = v.superview) if (v.hidden || v.alpha < .05) return NO;
    CGRect visible = CGRectIntersection([view convertRect:view.bounds toView:window], window.bounds);
    return !CGRectIsNull(visible) &&
        visible.size.width >= MIN(window.bounds.size.width, view.bounds.size.width) * .85 &&
        visible.size.height >= MIN(window.bounds.size.height, view.bounds.size.height) * .65;
}

BOOL DY778LiveToolsIsRoomVisible(NSString *roomID) {
    return DY778LiveToolsOwnerIsCurrent(DY778LiveBatchHost, roomID);
}

#pragma mark - DY778EnqueueLiveToast（上游 Core 新增，DYxs Core 无此函数）

void DY778EnqueueLiveToast(NSString *key, NSString *channel, NSString *message, BOOL success,
                           __unused UIWindow *window, BOOL (^isCurrent)(void), dispatch_block_t didShow) {
    // 上游按 key 排队去重直播 Toast；DYxs Toast 自带 channel 覆盖，
    // 这里只做 key 去重 + 当前性检查后转发。续灯完成提示每房每日一次，
    // key 已含账号/主播/日期，去重集合封顶防无限增长。
    static NSMutableSet<NSString *> *shown;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shown = [NSMutableSet new]; });
    DY778LiveBatchMain(^{
        if (key.length) {
            if ([shown containsObject:key]) return;
            if (shown.count >= 128) [shown removeAllObjects];
            [shown addObject:key];
        }
        if (isCurrent && !isCurrent()) return;
        DY778ShowToast(channel ?: @"live", message, NO, success);
        if (didShow) didShow();
    });
}

#pragma mark - 进房/离房触发 hook

static IMP DY778LiveBatchOrigAppear, DY778LiveBatchOrigEnter, DY778LiveBatchOrigLeave,
           DY778LiveBatchOrigResign, DY778LiveBatchOrigActive;

static void DY778LiveBatchAppear(id self, SEL cmd, BOOL animated) {
    ((void (*)(id, SEL, BOOL))DY778LiveBatchOrigAppear)(self, cmd, animated);
    DY778LiveBatchMain(^{ DY778LiveBatchEnter(self, nil); });
}
static void DY778LiveBatchEnterRoom(id self, SEL cmd, id room) {
    ((void (*)(id, SEL, id))DY778LiveBatchOrigEnter)(self, cmd, room);
    DY778LiveBatchMain(^{ DY778LiveBatchEnter(self, room); });
}
static void DY778LiveBatchLeaveRoom(id self, SEL cmd) {
    DY778LiveBatchMain(^{ DY778LiveBatchLeave(self, NO); });
    ((void (*)(id, SEL))DY778LiveBatchOrigLeave)(self, cmd);
}
static void DY778LiveBatchResign(id self, SEL cmd, id room) {
    DY778LiveBatchMain(^{ DY778LiveBatchLeave(self, YES); });
    ((void (*)(id, SEL, id))DY778LiveBatchOrigResign)(self, cmd, room);
}
static void DY778LiveBatchActiveRoom(id self, SEL cmd, id room) {
    ((void (*)(id, SEL, id))DY778LiveBatchOrigActive)(self, cmd, room);
    DY778LiveBatchMain(^{ DY778LiveBatchEnter(self, room); });
}

static BOOL DY778LiveBatchSignature(Class cls, SEL sel, const char *arguments) {
    Method method = cls ? class_getInstanceMethod(cls, sel) : NULL;
    if (!method || method_getNumberOfArguments(method) != strlen(arguments) + 2) return NO;
    char type[32] = {0};
    method_getReturnType(method, type, sizeof(type));
    if (type[0] != 'v') return NO;
    for (NSUInteger i = 0; i < strlen(arguments); i++) {
        method_getArgumentType(method, (unsigned)i + 2, type, sizeof(type));
        const char *t = type;
        while (*t && strchr("rnNoORV", *t)) t++;
        if (arguments[i] == 'B' ? !strchr("BcC", *t) : *t != arguments[i]) return NO;
    }
    return YES;
}

static void DY778LiveBatchInstall(NSString *selector, const char *arguments, IMP replacement, IMP *original) {
    if (*original) return;
    Class cls = NSClassFromString(@"IESLiveAudienceViewController");
    SEL sel = NSSelectorFromString(selector);
    BOOL valid = DY778LiveBatchSignature(cls, sel, arguments);
    BOOL installed = valid && DY778Hook(cls, sel, replacement, original);
    DY778RecordHook([NSString stringWithFormat:@"直播批 / IESLiveAudienceViewController.%@", selector], installed);
}

void DY778InstallLiveBatchHooks(void) {
    DY778LiveBatchMain(^{
        DY778LiveBatchInstall(@"viewDidAppear:", "B", (IMP)DY778LiveBatchAppear, &DY778LiveBatchOrigAppear);
        DY778LiveBatchInstall(@"didEnterRoom:", "@", (IMP)DY778LiveBatchEnterRoom, &DY778LiveBatchOrigEnter);
        DY778LiveBatchInstall(@"onStartLeaveRoomAnimation", "", (IMP)DY778LiveBatchLeaveRoom, &DY778LiveBatchOrigLeave);
        DY778LiveBatchInstall(@"roomWillResignActive:", "@", (IMP)DY778LiveBatchResign, &DY778LiveBatchOrigResign);
        DY778LiveBatchInstall(@"roomDidBecomeActive:", "@", (IMP)DY778LiveBatchActiveRoom, &DY778LiveBatchOrigActive);
    });
}
