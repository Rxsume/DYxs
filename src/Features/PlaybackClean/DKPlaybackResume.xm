//
//  DKPlaybackResume.xm
//  DYxs
//
//  背景（0.6.9.90→91）：推荐页切后台回来视频停住、要点两次才播；播放
//  中途也会间断性停住。90 的诊断实证（2026-11-30 23:37 导出）：
//  - 前台播放中出现 16 秒时间回调停滞（playTime 卡在 1.4 秒），停滞
//    不是切后台专属；
//  - 回前台调 playIfActive 无效：播放器内部状态以为在播（无暂停图标），
//    playIfActive 被其状态判断挡掉，实际播放没有恢复。
//  故 91 改为直接对当前播放器控制器调播放入口，并加停滞看门狗：
//  1. 强力恢复：找到当前可见的播放器控制器（AWEDPlayerViewController_Merge
//     / AWEPlayVideoViewController），依次尝试其 play 系入口（带
//     respondsToSelector: 守卫、逐个记日志），最后兜底 feed 的
//     playVideoOnScrollDidEnd。
//  2. 看门狗：每秒检查一次——App 在前台、时间回调停滞超过 3 秒、
//     播放进度未到结尾、暂停图标未显示（排除用户手动暂停）、播放器
//     视图在窗口内可见时，触发一次强力恢复（5 秒冷却）。
//  3. 方法表诊断：把播放器控制器类里 play/pause/resume/start/stop 相关
//     方法名随导出带出，强力恢复再无效时可按真实方法名定点修。
//
//  播放时间回调 hook 只记时间戳并 %orig，不断 AutoPlay / AutoMessage
//  在同方法上的串联。
//

#import "DKPlaybackResume.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@interface AWEFeedTableViewController : UIViewController
- (void)playIfActive;
@end

static NSMutableArray<NSString *> *gDKPRLog;
static CFAbsoluteTime gDKPRInstallTime;
static CFAbsoluteTime gDKPRBackgroundTime;   // 最近一次进后台/失活时刻，0=未记录
static CFAbsoluteTime gDKPRLastTimeCallback; // 最近一次播放时间回调时刻
static CFAbsoluteTime gDKPRLastKickTime;
static double gDKPRLastPlayTime;
static double gDKPRLastTotalTime;
static NSString *gDKPRMethodDump;

static void DKPRLog(NSString *fmt, ...) {
    if (!gDKPRLog) gDKPRLog = [NSMutableArray array];
    va_list args;
    va_start(args, fmt);
    NSString *body = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    [gDKPRLog addObject:[NSString stringWithFormat:@"[%.2f] %@",
                         CFAbsoluteTimeGetCurrent() - gDKPRInstallTime, body]];
    while (gDKPRLog.count > 100) [gDKPRLog removeObjectAtIndex:0];
}

// 在 VC 树里深度优先找 AWEFeedTableViewController（深度上限防异常层级）。
static UIViewController *DKPRFindFeedVC(UIViewController *vc, int depth) {
    if (!vc || depth > 10) return nil;
    if ([vc isKindOfClass:NSClassFromString(@"AWEFeedTableViewController")]) return vc;
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *found = DKPRFindFeedVC(child, depth + 1);
        if (found) return found;
    }
    if (vc.presentedViewController) {
        return DKPRFindFeedVC(vc.presentedViewController, depth + 1);
    }
    return nil;
}

static UIViewController *DKPRFeedVC(void) {
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if ([NSStringFromClass(window.class) hasPrefix:@"DKDebug"]) continue;
        UIViewController *feed = DKPRFindFeedVC(window.rootViewController, 0);
        if (feed) return feed;
    }
    return nil;
}

// 视图在窗口内的可见面积；不在窗口或不可见返回 0。
static CGFloat DKPRVisibleArea(UIView *view) {
    if (!view || !view.window || view.hidden) return 0;
    CGRect rect = [view convertRect:view.bounds toView:view.window];
    CGRect visible = CGRectIntersection(rect, view.window.bounds);
    if (CGRectIsNull(visible)) return 0;
    return visible.size.width * visible.size.height;
}

// 从 feed 控制器向下找当前最可见的播放器控制器。
static UIViewController *DKPRCurrentPlayerVC(UIViewController *feed) {
    Class mergeClass = NSClassFromString(@"AWEDPlayerViewController_Merge");
    Class playClass = NSClassFromString(@"AWEPlayVideoViewController");
    UIViewController *best = nil;
    CGFloat bestArea = 0;
    NSMutableArray<UIViewController *> *stack = [NSMutableArray arrayWithObject:feed];
    while (stack.count) {
        UIViewController *vc = stack.lastObject;
        [stack removeLastObject];
        if ((mergeClass && [vc isKindOfClass:mergeClass]) ||
            (playClass && [vc isKindOfClass:playClass])) {
            CGFloat area = DKPRVisibleArea(vc.viewIfLoaded);
            if (area > bestArea) { bestArea = area; best = vc; }
        }
        [stack addObjectsFromArray:vc.childViewControllers];
    }
    return best;
}

// 暂停图标是否显示（用户手动暂停时抖音会亮暂停图标；脱节停滞时不亮）。
static BOOL DKPRPauseIconShowing(UIView *view, int depth) {
    if (!view || depth > 8) return NO;
    if ([view isKindOfClass:NSClassFromString(@"AWEAwemePlayVideoPauseIcon")]) {
        return !view.hidden && view.alpha > 0.5;
    }
    for (UIView *sub in view.subviews) {
        if (DKPRPauseIconShowing(sub, depth + 1)) return YES;
    }
    return NO;
}

// 播放器控制器类里与播放控制相关的方法名（诊断用，只取一次）。
static void DKPRDumpMethods(Class cls) {
    if (gDKPRMethodDump || !cls) return;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        NSString *name = NSStringFromSelector(method_getName(methods[i]));
        NSString *lower = name.lowercaseString;
        if ([lower containsString:@"play"] || [lower containsString:@"pause"] ||
            [lower containsString:@"resume"] || [lower containsString:@"start"] ||
            [lower containsString:@"stop"]) {
            [names addObject:name];
        }
    }
    if (methods) free(methods);
    gDKPRMethodDump = [NSString stringWithFormat:@"methods(%@): %@",
                       NSStringFromClass(cls),
                       [names componentsJoinedByString:@","]];
}

static void DKPRStrongKick(NSString *reason) {
    gDKPRLastKickTime = CFAbsoluteTimeGetCurrent();
    UIViewController *feed = DKPRFeedVC();
    if (!feed) {
        DKPRLog(@"kick(%@): feed vc not found", reason);
        return;
    }
    UIViewController *player = DKPRCurrentPlayerVC(feed);
    if (player) {
        DKPRDumpMethods(player.class);
        // 只试语义明确的播放入口；resume/start 太通用，可能是无关方法，不再盲调。
        NSArray<NSString *> *candidates = @[@"play", @"resumePlay", @"startPlay",
                                            @"playVideo", @"playIfNeeded",
                                            @"recoverPlay"];
        for (NSString *name in candidates) {
            SEL sel = NSSelectorFromString(name);
            if ([player respondsToSelector:sel]) {
                @try {
                    [player performSelector:sel];
                    DKPRLog(@"kick(%@): %@.%@", reason, NSStringFromClass(player.class), name);
                    return;
                } @catch (NSException *e) {
                    DKPRLog(@"kick(%@): %@.%@ exception %@", reason,
                            NSStringFromClass(player.class), name, e.reason);
                }
            }
        }
        DKPRLog(@"kick(%@): no play selector on %@", reason, NSStringFromClass(player.class));
    } else {
        DKPRLog(@"kick(%@): player vc not found", reason);
    }
    // 不再兜底 playVideoOnScrollDidEnd：它会触发滚动结束逻辑，滑动中被调会打断滚动（断触）。
    if ([feed respondsToSelector:@selector(playIfActive)]) {
        [(id)feed playIfActive];
        DKPRLog(@"kick(%@): feed playIfActive", reason);
    }
}

static void DKPRNoteTimeCallback(double time, double total) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (gDKPRLastTimeCallback > 0 && now - gDKPRLastTimeCallback > 3.0 &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        DKPRLog(@"stall gap %.1fs (playTime %.1f/%.1f)",
                now - gDKPRLastTimeCallback, gDKPRLastPlayTime, gDKPRLastTotalTime);
    }
    gDKPRLastTimeCallback = now;
    gDKPRLastPlayTime = time;
    gDKPRLastTotalTime = total;
}

// feed 的滚动视图是否正在拖动/减速（访问上限防异常层级）。
static BOOL DKPRFeedScrolling(UIViewController *feed) {
    UIView *view = feed.viewIfLoaded;
    NSMutableArray<UIView *> *stack = [NSMutableArray array];
    if (view) [stack addObject:view];
    int visited = 0;
    while (stack.count && visited < 200) {
        UIView *current = stack.lastObject;
        [stack removeLastObject];
        visited++;
        if ([current isKindOfClass:UIScrollView.class]) {
            UIScrollView *scroll = (UIScrollView *)current;
            if (scroll.isDragging || scroll.isDecelerating || scroll.isTracking) return YES;
        }
        [stack addObjectsFromArray:current.subviews];
    }
    return NO;
}

static void DKPRWatchdogTick(void) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (gDKPRLastTimeCallback <= 0 || now - gDKPRLastTimeCallback < 5.0) return;
    if (gDKPRLastTotalTime <= 1 || gDKPRLastPlayTime >= gDKPRLastTotalTime - 1.0) return;
    if (now - gDKPRLastKickTime < 10.0) return;
    UIViewController *feed = DKPRFeedVC();
    if (!feed) return;
    // 滑动/减速中不踢：换视频加载时回调本就会停一会儿，踢了会打断滚动（断触）。
    if (DKPRFeedScrolling(feed)) return;
    UIViewController *player = DKPRCurrentPlayerVC(feed);
    if (!player) return;
    if (DKPRPauseIconShowing(player.viewIfLoaded, 0)) return; // 用户手动暂停，不打扰
    DKPRLog(@"watchdog: stall %.1fs playTime=%.1f/%.1f",
            now - gDKPRLastTimeCallback, gDKPRLastPlayTime, gDKPRLastTotalTime);
    DKPRStrongKick(@"watchdog");
}

NSString *DKPlaybackResumeText(void) {
    NSMutableString *s = [NSMutableString stringWithString:@"\n=== playback resume ===\n"];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (gDKPRLastTimeCallback > 0) {
        [s appendFormat:@"lastTimeCallback=%.1fs ago playTime=%.1f total=%.1f\n",
         now - gDKPRLastTimeCallback, gDKPRLastPlayTime, gDKPRLastTotalTime];
    } else {
        [s appendString:@"lastTimeCallback=(none)\n"];
    }
    if (gDKPRMethodDump) [s appendFormat:@"%@\n", gDKPRMethodDump];
    for (NSString *line in gDKPRLog) [s appendFormat:@"%@\n", line];
    return s;
}

%hook AWEDPlayerViewController_Merge

- (void)player:(id)player updatePlayTime:(double)time canPlayTime:(double)buffered totalTime:(double)total {
    DKPRNoteTimeCallback(time, total);
    %orig(player, time, buffered, total);
}

%end

%hook AWEAwemePlayVideoViewController

- (void)player:(id)player updatePlayTime:(double)time canPlayTime:(double)buffered totalTime:(double)total {
    DKPRNoteTimeCallback(time, total);
    %orig(player, time, buffered, total);
}

%end

%ctor {
    gDKPRInstallTime = CFAbsoluteTimeGetCurrent();
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        gDKPRBackgroundTime = CFAbsoluteTimeGetCurrent();
        DKPRLog(@"willResignActive");
    }];
    [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        gDKPRBackgroundTime = CFAbsoluteTimeGetCurrent();
        DKPRLog(@"didEnterBackground");
    }];
    [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        double away = gDKPRBackgroundTime > 0 ? now - gDKPRBackgroundTime : 0;
        DKPRLog(@"didBecomeActive away=%.1fs", away);
        gDKPRBackgroundTime = 0;
        if (away > 0.3) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                DKPRStrongKick(@"foreground");
            });
        }
    }];
    [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
        DKPRWatchdogTick();
    }];
}
