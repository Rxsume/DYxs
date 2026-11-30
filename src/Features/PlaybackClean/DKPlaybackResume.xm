//
//  DKPlaybackResume.xm
//  DYxs
//
//  背景（0.6.9.90）：用户反馈推荐页切到桌面再回来视频停住、要点两次
//  才播。两次点击的形态说明播放器内部状态与实际播放脱节：它以为自己
//  在播（无暂停图标），实际已停；第一下点击被当成「暂停」，第二下才
//  是「播放」。DYxs 全树排查未见切后台调暂停的代码（音频 hook 只记
//  录、评论暂停协调器开关关时不动作），故本模块做两件事：
//  1. 回前台自动恢复：DidBecomeActive 后若刚经历过后台，延时 0.35 秒
//     找到 AWEFeedTableViewController，调抖音自己的 playIfActive（没有
//     则 playVideoOnScrollDidEnd）补一次播放触发。playIfActive 是抖音
//     滚动停稳后用的入口，自带可见性/状态判断，用户手动暂停时应被
//     其内部状态挡住，不会强行续播。
//  2. 暂停诊断：记录前后台切换、恢复触发与播放时间回调的停滞间隔，
//     随摇一摇导出带出。播放中途的间断性暂停若再现，导出里的 stall
//     记录能定位停滞发生在何时、与前后台切换是否相关。
//
//  播放时间回调 hook 只记时间戳并 %orig，不断 AutoPlay / AutoMessage
//  在同方法上的串联。
//

#import "DKPlaybackResume.h"
#import <UIKit/UIKit.h>

@interface AWEFeedTableViewController : UIViewController
- (void)playVideoOnScrollDidEnd;
- (void)playIfActive;
@end

static NSMutableArray<NSString *> *gDKPRLog;
static CFAbsoluteTime gDKPRInstallTime;
static CFAbsoluteTime gDKPRBackgroundTime;   // 最近一次进后台/失活时刻，0=未记录
static CFAbsoluteTime gDKPRLastTimeCallback; // 最近一次播放时间回调时刻
static double gDKPRLastPlayTime;
static double gDKPRLastTotalTime;

static void DKPRLog(NSString *fmt, ...) {
    if (!gDKPRLog) gDKPRLog = [NSMutableArray array];
    va_list args;
    va_start(args, fmt);
    NSString *body = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    [gDKPRLog addObject:[NSString stringWithFormat:@"[%.2f] %@",
                         CFAbsoluteTimeGetCurrent() - gDKPRInstallTime, body]];
    while (gDKPRLog.count > 80) [gDKPRLog removeObjectAtIndex:0];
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

static void DKPRKickFeedPlayback(void) {
    UIViewController *feed = nil;
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if ([NSStringFromClass(window.class) hasPrefix:@"DKDebug"]) continue;
        feed = DKPRFindFeedVC(window.rootViewController, 0);
        if (feed) break;
    }
    if (!feed) {
        DKPRLog(@"kick: feed vc not found");
        return;
    }
    if ([feed respondsToSelector:@selector(playIfActive)]) {
        [(id)feed playIfActive];
        DKPRLog(@"kick: playIfActive");
    } else if ([feed respondsToSelector:@selector(playVideoOnScrollDidEnd)]) {
        [(id)feed playVideoOnScrollDidEnd];
        DKPRLog(@"kick: playVideoOnScrollDidEnd");
    } else {
        DKPRLog(@"kick: no play selector on %@", NSStringFromClass(feed.class));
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

NSString *DKPlaybackResumeText(void) {
    NSMutableString *s = [NSMutableString stringWithString:@"\n=== playback resume ===\n"];
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (gDKPRLastTimeCallback > 0) {
        [s appendFormat:@"lastTimeCallback=%.1fs ago playTime=%.1f total=%.1f\n",
         now - gDKPRLastTimeCallback, gDKPRLastPlayTime, gDKPRLastTotalTime];
    } else {
        [s appendString:@"lastTimeCallback=(none)\n"];
    }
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
                DKPRKickFeedPlayback();
            });
        }
    }];
}
