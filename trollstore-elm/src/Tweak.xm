//
//  ElmTroll v0.2.2 —— 自动任务版（目标：淘宝 App 内 engage-hub 页）
//
//  v0.2.2 修复（2026-12-09 真机验证）：
//    v0.2.1 的探针已通（url-changed matched=YES、js-probe mtop-ready），
//    但自动任务一次没启动：真机进的是 tb.ele.me/wow/alsc/mod/ 容器页
//    （bizscene=interact_center、missioncollectid=3112），URL 里没有
//    "engage-hub"，ElmTrollIsEngageHubURL 门直接拦掉，且不记日志。
//    v0.2.2 把自动任务门放宽：tb.ele.me + engage-hub，或 tb.ele.me +
//    wow/alsc/mod + bizscene=interact_center（幸运星任务页实测形态）；
//    非任务页的 alsc 容器页仍只探针不启动。另补一行 skipped 日志，
//    下次门拦住时有据可查。
//
//  v0.2.1 修复（2026-12-09 真机验证）：
//    v0.2.0 只在 KVO "loading" 变 NO 时检查一次 URL。实测活动页在
//    已加载的 tb.ele.me/wow/alsc/mod/ 容器内经 SPA 路由切入，loading
//    不再翻转，活动页 URL 从未出现在日志里，探针/自动任务全程不触发。
//    v0.2.1 加宽触发面：KVO "URL"（SPA 路由）+ 每 5 秒复查已挂
//    webview 当前 URL + ele.me 页内 location.href 复核（容器/iframe
//    内页）；匹配关键词补 "alsc"（日志里出现的容器页，仅探针用，
//    自动任务仍只认 engage-hub）。
//
//  两种模式（偏好控制，默认只读探针）：
//    A. 只读探针（默认，v0.1.0 行为不变）：hook WKWebView init，KVO 监听
//       页面加载完成，记录 URL；命中活动页时做一次只读 JS 探针（检查
//       window.lib.mtop 是否就绪，不调用、不发请求）。
//    B. 自动任务（ElmTrollAutoTask=YES 时才开）：命中淘宝 engage-hub 页
//       （tb.ele.me/app/TBTakeout/engage-hub/home）后，注入
//       src/elm_auto_task.js（见 src/elm_auto_task_js.h 嵌入副本）：
//       等 mtop 就绪 → querytask 只读拿清单 → 签到 → 只跑 THIRD 任务
//       （trigger → callback，回调接受后立即 receiveprize 即领，不做
//       轮末重查），任务间隔随机 3–8 秒，单轮最多 ElmTrollMaxTasks 个
//       （默认 3），每天最多 1 轮。遇 FAIL_SYS_USER_VALIDATE /
//       FAIL_BIZ_USER_RISK 或连续 2 次 405 即停整轮并写当日停止锁。
//
//  偏好（plist，任一来源即可，后者优先）：
//    - NSUserDefaults（宿主 App 域）
//    - Documents/elm_troll_prefs.plist（Filza 可编辑）
//    ElmTrollEnabled     默认 YES（总开关）
//    ElmTrollLogEnabled  默认 YES
//    ElmTrollAlertEnabled 默认 NO（命中活动页弹窗）
//    ElmTrollAutoTask    默认 NO（自动任务开关，默认关）
//    ElmTrollMaxTasks    默认 3（单轮最多任务数）
//    ElmTrollLat / ElmTrollLng  默认 0（定位；自动任务要求非零，
//      未填时拒绝启动，只记一行日志。填你所在城市的经纬度，
//      与青龙 ELM_LAT / ELM_LNG 用同一组值即可）
//
//  文件（全部在宿主 App 沙盒 Documents/ 下，Filza 可见）：
//    elm_troll.log        日志（标准行：injected / webview-attached /
//                         page-finished matched / url-changed matched /
//                         url-sweep matched / sweep-href / js-probe，
//                         另加 auto-task 进度行；只记任务 ID、数量、
//                         ret 码，不记任何 Cookie / token / 票据值）
//    elm_troll_stop.lock  当日停止锁（遇停轮码或 405x2 时写，含日期与原因；
//                         删掉它可解除当日的停轮锁定）
//    elm_troll_last_run   当日已跑标记（每天最多 1 轮；删掉它可再跑一轮）
//
//  注意：本插件不降低账号风险分；自动任务只在真 App 会话里跑页面自带
//  的 mtop 调用，仍可能回 FAIL_BIZ_USER_RISK，那是服务端对账号的判定，
//  与传输形态无关。
//

#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <Foundation/Foundation.h>
#import "elm_auto_task_js.h"

#ifndef ELMTROLL_VERSION
#define ELMTROLL_VERSION @"0.2.2"
#endif

#pragma mark - 偏好

static NSDictionary *ElmTrollPrefs(void) {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionary];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    for (NSString *key in @[@"ElmTrollEnabled", @"ElmTrollLogEnabled", @"ElmTrollAlertEnabled",
                           @"ElmTrollAutoTask", @"ElmTrollMaxTasks", @"ElmTrollLat", @"ElmTrollLng"]) {
        id value = [defaults objectForKey:key];
        if (value) prefs[key] = value;
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *path = [docs stringByAppendingPathComponent:@"elm_troll_prefs.plist"];
    NSDictionary *filePrefs = [NSDictionary dictionaryWithContentsOfFile:path];
    if (filePrefs) [prefs addEntriesFromDictionary:filePrefs];
    return prefs;
}

static BOOL ElmTrollPrefBool(NSString *key, BOOL fallback) {
    id value = ElmTrollPrefs()[key];
    return value ? [value boolValue] : fallback;
}

static double ElmTrollPrefDouble(NSString *key, double fallback) {
    id value = ElmTrollPrefs()[key];
    return value ? [value doubleValue] : fallback;
}

static BOOL ElmTrollIsEnabled(void)      { return ElmTrollPrefBool(@"ElmTrollEnabled", YES); }
static BOOL ElmTrollLogEnabled(void)     { return ElmTrollPrefBool(@"ElmTrollLogEnabled", YES); }
static BOOL ElmTrollAlertEnabled(void)   { return ElmTrollPrefBool(@"ElmTrollAlertEnabled", NO); }
static BOOL ElmTrollAutoTaskEnabled(void){ return ElmTrollPrefBool(@"ElmTrollAutoTask", NO); }
static NSInteger ElmTrollMaxTasks(void)  {
    NSInteger n = (NSInteger)ElmTrollPrefDouble(@"ElmTrollMaxTasks", 3);
    return n > 0 ? n : 3;
}

#pragma mark - 日志

static NSString *ElmTrollLogPath(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"elm_troll.log"];
}

static void ElmTrollLog(NSString *format, ...) {
    if (!ElmTrollLogEnabled()) return;
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    });
    NSString *line = [NSString stringWithFormat:@"[%@] %@\n", [formatter stringFromDate:[NSDate date]], message];

    NSString *path = ElmTrollLogPath();
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!handle) {
        [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    [handle seekToEndOfFile];
    [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [handle closeFile];
}

#pragma mark - 日期 / 停止锁 / 每日一轮

static NSString *ElmTrollTodayString(void) {
    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd";
    });
    return [formatter stringFromDate:[NSDate date]];
}

static NSString *ElmTrollDocsPath(NSString *name) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:name];
}

// 当日停止锁：文件首行是当天日期即生效。删掉文件可解除锁定。
static BOOL ElmTrollStopLockActive(void) {
    NSString *content = [NSString stringWithContentsOfFile:ElmTrollDocsPath(@"elm_troll_stop.lock")
                                                    encoding:NSUTF8StringEncoding error:nil];
    return content && [content hasPrefix:ElmTrollTodayString()];
}

static void ElmTrollWriteStopLock(NSString *reason) {
    NSString *content = [NSString stringWithFormat:@"%@ %@\n", ElmTrollTodayString(), reason ?: @"stop"];
    [content writeToFile:ElmTrollDocsPath(@"elm_troll_stop.lock")
              atomically:YES encoding:NSUTF8StringEncoding error:nil];
    ElmTrollLog(@"auto-task stop-lock written reason=%@", reason ?: @"stop");
}

// 每日一轮：当天已跑过一轮即跳过。删掉文件可再跑一轮。
static BOOL ElmTrollAlreadyRanToday(void) {
    NSString *content = [NSString stringWithContentsOfFile:ElmTrollDocsPath(@"elm_troll_last_run")
                                                    encoding:NSUTF8StringEncoding error:nil];
    return content && [content hasPrefix:ElmTrollTodayString()];
}

static void ElmTrollMarkRanToday(void) {
    NSString *content = [NSString stringWithFormat:@"%@\n", ElmTrollTodayString()];
    [content writeToFile:ElmTrollDocsPath(@"elm_troll_last_run")
              atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

#pragma mark - 页面识别

static BOOL ElmTrollIsActivityURL(NSURL *url) {
    if (!url) return NO;
    NSString *absolute = url.absoluteString.lowercaseString;
    if (![absolute containsString:@"ele.me"]) return NO;
    // "alsc" 是 2026-12-09 真机日志里出现的活动容器页
    //（tb.ele.me/wow/alsc/mod/）：触发只读探针；其中 bizscene=
    // interact_center 的任务页也可启动自动任务（见 ElmTrollIsEngageHubURL）。
    for (NSString *keyword in @[@"engage-hub", @"waimai-guide", @"lucky", @"growth", @"task", @"alsc"]) {
        if ([absolute containsString:keyword]) return YES;
    }
    return NO;
}

// 淘宝 App 内闪购活动页：
//   - tb.ele.me/app/TBTakeout/engage-hub/home（原形态），或
//   - tb.ele.me/wow/alsc/mod/ + bizscene=interact_center（2026-12-09 真机
//     实测形态：任务页在 alsc 容器内打开，missioncollectid=3112）。
// 非任务页的 alsc 容器页（如帮助中心、客服页）没有 bizscene=interact_center，
// 仍只探针不启动。
static BOOL ElmTrollIsEngageHubURL(NSURL *url) {
    if (!url) return NO;
    NSString *absolute = url.absoluteString.lowercaseString;
    if (![absolute containsString:@"tb.ele.me"]) return NO;
    if ([absolute containsString:@"engage-hub"]) return YES;
    return [absolute containsString:@"wow/alsc/mod"] &&
           [absolute containsString:@"bizscene=interact_center"];
}

#pragma mark - 弹窗（可选，默认关）

static NSMutableSet<NSString *> *ElmTrollAlertedURLs(void) {
    static NSMutableSet<NSString *> *set;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ set = [NSMutableSet set]; });
    return set;
}

static void ElmTrollShowAlert(NSString *message) {
    if (!ElmTrollAlertEnabled()) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = nil;
        for (UIWindow *candidate in UIApplication.sharedApplication.windows) {
            if (candidate.isKeyWindow) { window = candidate; break; }
        }
        UIViewController *root = window.rootViewController;
        while (root.presentedViewController) root = root.presentedViewController;
        if (!root) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"ElmTroll"
                                                                         message:message
                                                                  preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [root presentViewController:alert animated:YES completion:nil];
    });
}

#pragma mark - WebView 监听 + 自动任务

// JS 侧通过 window.webkit.messageHandlers.elmTroll.postMessage 回传进度：
//   {type:'log', msg:'...'}    -> 记一行 auto-task 日志
//   {type:'done', summary:{...}} -> 记汇总；stopReason 非空时写当日停止锁；
//                                  无论如何标记当日已跑一轮
@interface ElmTrollWebViewObserver : NSObject <WKScriptMessageHandler>
@property (nonatomic, weak) WKWebView *webView;
@property (nonatomic, strong) NSString *autoTaskURL; // 已启动自动任务的页面 URL（防重复注入）
@property (nonatomic, strong) NSString *lastSeenURL; // 上次记录过的顶层 URL（复查去重）
@property (nonatomic, strong) NSString *lastProbedURL; // 上次跑过探针的 URL（探针去重）
@end

@implementation ElmTrollWebViewObserver

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
    WKWebView *webView = (WKWebView *)object;
    if ([keyPath isEqualToString:@"loading"]) {
        if (webView.isLoading) return;
        [self checkURL:webView.URL inWebView:webView reason:@"page-finished"];
    } else if ([keyPath isEqualToString:@"URL"]) {
        // v0.2.1：SPA 路由（pushState/hash）只改 URL 不触发 loading，
        // 靠 URL 变化发现活动页切入。
        [self checkURL:webView.URL inWebView:webView reason:@"url-changed"];
    }
}

// 完整检查：记日志 +（命中时）探针 + 自动任务门。同一 URL 只探针一次。
- (void)checkURL:(NSURL *)url inWebView:(WKWebView *)webView reason:(NSString *)reason {
    if (!url) return;
    NSString *absolute = url.absoluteString;
    BOOL matched = ElmTrollIsActivityURL(url);
    ElmTrollLog(@"%@ matched=%@ url=%@", reason, matched ? @"YES" : @"NO", absolute);
    self.lastSeenURL = absolute;
    if (!matched) return;
    if (webView.isLoading) return; // 还在加载，等 page-finished 再探针/注入
    if ([self.lastProbedURL isEqualToString:absolute]) return;
    self.lastProbedURL = absolute;
    [self probeAndMaybeStartAutoTaskForWebView:webView url:url];
}

- (void)probeAndMaybeStartAutoTaskForWebView:(WKWebView *)webView url:(NSURL *)url {
    // 只读 JS 探针：仅检查页面 lib.mtop 是否就绪，不调用任何接口、不发请求
    [webView evaluateJavaScript:@"(window.lib && window.lib.mtop) ? 'mtop-ready' : 'no-mtop'"
              completionHandler:^(id result, NSError *error) {
        ElmTrollLog(@"js-probe result=%@ error=%@", result ?: @"(nil)", error.localizedDescription ?: @"(none)");
    }];

    NSString *key = url.absoluteString;
    if (![ElmTrollAlertedURLs() containsObject:key]) {
        [ElmTrollAlertedURLs() addObject:key];
        ElmTrollShowAlert([NSString stringWithFormat:@"插件已注入\n当前页面：%@", url.absoluteString]);
    }

    if (ElmTrollIsEngageHubURL(url)) {
        [self maybeStartAutoTaskForWebView:webView url:url];
    } else {
        ElmTrollLog(@"auto-task skipped: not an engage-hub/task page");
    }
}

- (void)userContentController:(WKUserContentController *)userContentController
      didReceiveScriptMessage:(WKScriptMessage *)message {
    if (![message.name isEqualToString:@"elmTroll"]) return;
    if (![message.body isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *body = (NSDictionary *)message.body;
    NSString *type = body[@"type"];
    if ([type isEqualToString:@"log"]) {
        ElmTrollLog(@"auto-task %@", body[@"msg"] ?: @"");
    } else if ([type isEqualToString:@"done"]) {
        NSDictionary *summary = body[@"summary"];
        if (![summary isKindOfClass:[NSDictionary class]]) summary = @{};
        ElmTrollLog(@"auto-task done signin=%@ total=%@ tried=%@ accepted=%@ claimed=%@ no-token-skip=%@ stop=%@",
                    summary[@"signin"] ?: @"?",
                    summary[@"tasksTotal"] ?: @"?",
                    summary[@"tasksTried"] ?: @"?",
                    summary[@"tasksAccepted"] ?: @"?",
                    summary[@"claimed"] ?: @"?",
                    summary[@"skippedNoToken"] ?: @"?",
                    summary[@"stopReason"] ?: @"none");
        NSString *stopReason = summary[@"stopReason"];
        if ([stopReason isKindOfClass:[NSString class]] &&
            ([stopReason isEqualToString:@"stop-ret"] || [stopReason isEqualToString:@"405x2"])) {
            ElmTrollWriteStopLock(stopReason);
        }
        // 当日已跑只在真正跑过一轮（或被风控停轮）时记；mtop 未就绪 /
        // querytask 失败这类未开轮的情况不记，允许重试
        NSString *error = summary[@"error"];
        BOOL ran = ![error isKindOfClass:[NSString class]] || error.length == 0 ||
                   ([stopReason isKindOfClass:[NSString class]] && stopReason.length > 0);
        if (ran) ElmTrollMarkRanToday();
    }
}

- (void)maybeStartAutoTaskForWebView:(WKWebView *)webView url:(NSURL *)url {
    if (!ElmTrollAutoTaskEnabled()) return;
    NSString *absolute = url.absoluteString;
    if ([self.autoTaskURL isEqualToString:absolute]) return; // 同一页面不重复注入

    if (ElmTrollStopLockActive()) {
        ElmTrollLog(@"auto-task skipped: stop-lock active today (delete elm_troll_stop.lock to re-enable)");
        return;
    }
    if (ElmTrollAlreadyRanToday()) {
        ElmTrollLog(@"auto-task skipped: already ran today (delete elm_troll_last_run for another round)");
        return;
    }
    double lat = ElmTrollPrefDouble(@"ElmTrollLat", 0);
    double lng = ElmTrollPrefDouble(@"ElmTrollLng", 0);
    if (lat == 0 || lng == 0 || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        ElmTrollLog(@"auto-task skipped: set ElmTrollLat/ElmTrollLng prefs first (non-zero location required)");
        return;
    }

    NSString *js = [kElmAutoTaskJS stringByReplacingOccurrencesOfString:@"__ELM_MAX_TASKS__"
                                                              withString:[NSString stringWithFormat:@"%ld", (long)ElmTrollMaxTasks()]];
    js = [js stringByReplacingOccurrencesOfString:@"__ELM_LAT__"
                                       withString:[NSString stringWithFormat:@"%.6f", lat]];
    js = [js stringByReplacingOccurrencesOfString:@"__ELM_LNG__"
                                       withString:[NSString stringWithFormat:@"%.6f", lng]];
    self.autoTaskURL = absolute;
    ElmTrollLog(@"auto-task start url=%@ maxTasks=%ld", absolute, (long)ElmTrollMaxTasks());
    [webView evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        if (error) {
            ElmTrollLog(@"auto-task inject error=%@", error.localizedDescription ?: @"(unknown)");
            self.autoTaskURL = nil; // 注入失败允许重试（如下次页面重载）
        }
    }];
}

@end

static NSMutableArray<ElmTrollWebViewObserver *> *ElmTrollObservers(void) {
    static NSMutableArray<ElmTrollWebViewObserver *> *array;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ array = [NSMutableArray array]; });
    return array;
}

// 已注册 elmTroll 消息 handler 的 userContentController（防重复注册抛错）
static NSMutableSet<NSValue *> *ElmTrollMessagedControllers(void) {
    static NSMutableSet<NSValue *> *set;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ set = [NSMutableSet set]; });
    return set;
}

// v0.2.1：5 秒复查。补两类 loading 不动的情况：
//   1. SPA 路由切入后顶层 URL 变了但无加载事件；
//   2. 容器/iframe 内页：顶层 URL 不变，用页面内 location.href 再核一次。
// 复查只在 URL 变化或命中时记日志，避免刷屏；JS href 复核只对 ele.me 页做。
static void ElmTrollStartSweepTimer(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_queue_t queue = dispatch_get_main_queue();
        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, queue);
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC),
                                  5 * NSEC_PER_SEC, NSEC_PER_SEC);
        dispatch_source_set_event_handler(timer, ^{
            if (!ElmTrollIsEnabled()) return;
            for (ElmTrollWebViewObserver *observer in ElmTrollObservers()) {
                WKWebView *webView = observer.webView;
                if (!webView) continue;
                NSURL *url = webView.URL;
                if (!url) continue;
                if (![observer.lastSeenURL isEqualToString:url.absoluteString]) {
                    [observer checkURL:url inWebView:webView reason:@"url-sweep"];
                }
                if (!url.host || ![url.host containsString:@"ele.me"]) continue;
                [webView evaluateJavaScript:@"(function(){try{return location.href+'|'+((window.lib&&window.lib.mtop)?'mtop-ready':'no-mtop')}catch(e){return ''}})()"
                          completionHandler:^(id result, NSError *error) {
                    if (![result isKindOfClass:[NSString class]]) return;
                    NSString *s = (NSString *)result;
                    if (!s.length) return;
                    NSArray *parts = [s componentsSeparatedByString:@"|"];
                    NSString *href = parts.count > 0 ? parts[0] : @"";
                    NSString *mtop = parts.count > 1 ? parts[1] : @"?";
                    if (!href.length || [href isEqualToString:url.absoluteString]) return;
                    ElmTrollLog(@"sweep-href href=%@ mtop=%@", href, mtop);
                    NSURL *hrefURL = [NSURL URLWithString:href];
                    if (hrefURL && ElmTrollIsActivityURL(hrefURL)) {
                        [observer checkURL:hrefURL inWebView:webView reason:@"sweep-href"];
                    }
                }];
            }
        });
        dispatch_resume(timer);
    });
}

static void ElmTrollAttachObserver(WKWebView *webView) {
    for (ElmTrollWebViewObserver *existing in ElmTrollObservers()) {
        if (existing.webView == webView) return;
    }
    ElmTrollWebViewObserver *observer = [[ElmTrollWebViewObserver alloc] init];
    observer.webView = webView;
    [ElmTrollObservers() addObject:observer];
    [webView addObserver:observer forKeyPath:@"loading" options:NSKeyValueObservingOptionNew context:nil];
    [webView addObserver:observer forKeyPath:@"URL" options:NSKeyValueObservingOptionNew context:nil];
    ElmTrollStartSweepTimer();
    // 自动任务进度回传通道：同一 controller 只注册一次
    WKUserContentController *controller = webView.configuration.userContentController;
    if (controller) {
        NSValue *key = [NSValue valueWithNonretainedObject:controller];
        if (![ElmTrollMessagedControllers() containsObject:key]) {
            [ElmTrollMessagedControllers() addObject:key];
            [controller addScriptMessageHandler:observer name:@"elmTroll"];
        }
    }
    ElmTrollLog(@"webview-attached ptr=%p", webView);
}

%hook WKWebView

- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    WKWebView *webView = %orig;
    if (webView && ElmTrollIsEnabled()) {
        ElmTrollAttachObserver(webView);
    }
    return webView;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    WKWebView *webView = %orig;
    if (webView && ElmTrollIsEnabled()) {
        ElmTrollAttachObserver(webView);
    }
    return webView;
}

%end

#pragma mark - 入口

%ctor {
    @autoreleasepool {
        if (!ElmTrollIsEnabled()) return;
        ElmTrollLog(@"injected version=%@ bundle=%@ process=%@ autoTask=%@",
                    ELMTROLL_VERSION,
                    NSBundle.mainBundle.bundleIdentifier ?: @"(unknown)",
                    NSProcessInfo.processInfo.processName ?: @"(unknown)",
                    ElmTrollAutoTaskEnabled() ? @"YES" : @"NO");
    }
}
