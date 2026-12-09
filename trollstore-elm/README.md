# ElmTroll —— 淘宝闪购巨魔插件（v0.2.1 自动任务版）

v0.2.1（2026-12-09）：修真机匹配失效。v0.2.0 只在页面加载完成时检查
一次 URL，活动页在已加载的 tb.ele.me/wow/alsc/mod/ 容器内经 SPA 路由
切入时 loading 不翻转，活动页 URL 从不出现在日志里。v0.2.1 加 KVO
"URL" 监听 + 每 5 秒复查已挂 webview 当前 URL + ele.me 页内
location.href 复核；匹配关键词补 "alsc"（容器页，仅探针用，自动
任务仍只认 engage-hub）。

iOS 16.6 + 巨魔（TrollStore）环境下的淘宝闪购自动化插件。
方案背景见 `~/workspace/x5sec_solver/docs/trollstore_plugin_plan.md`；
自动任务设计见 `docs/AUTO_TASK.md`。

## 目标

淘宝 App（已验证解密版 10.69.16，Bundle ID `com.taobao.taobao4iphone`）
内闪购活动页 `tb.ele.me/app/TBTakeout/engage-hub/home`。插件注入淘宝
App，在真 App 会话里调页面自带 `lib.mtop` 做签到 + 任务，不走脚本
形态流量、不碰 x5sec / wua 这类短命票据。

饿了么 App（`me.ele`）仍保留在注入过滤里，只读探针继续覆盖它；
自动任务只在淘宝 engage-hub 页触发。

## 两种模式

- **只读探针（默认）**：hook `WKWebView` 初始化，KVO 监听页面加载
  完成，识别活动页 URL，做一次只读 JS 探针（检查 `window.lib.mtop`
  是否就绪），不调用接口、不发请求。v0.1.0 行为，原样保留。
- **自动任务（`ElmTrollAutoTask=YES` 才开，默认关）**：命中 engage-hub
  页后注入 `src/elm_auto_task.js`：等 mtop 就绪（30 秒超时）→
  querytask 只读拿清单 → 签到 → 只跑 THIRD 任务（PAGEVIEW / ORDER /
  P2P 全跳过），trigger → callback，回调接受后等 5 秒立即
  receiveprize 领奖（即领，不做轮末重查）；任务间隔随机 3–8 秒；
  单轮最多 `ElmTrollMaxTasks` 个（默认 3）；每天最多 1 轮。遇
  `FAIL_SYS_USER_VALIDATE` / `FAIL_BIZ_USER_RISK` 或连续 2 次 405
  即停整轮并写当日停止锁（`Documents/elm_troll_stop.lock`）。

偏好（NSUserDefaults 或 `Documents/elm_troll_prefs.plist`，默认
开/开/关/关/3）：`ElmTrollEnabled` / `ElmTrollLogEnabled` /
`ElmTrollAlertEnabled` / `ElmTrollAutoTask` / `ElmTrollMaxTasks` /
`ElmTrollLat` / `ElmTrollLng`（定位，自动任务要求非零，见 INSTALL.md）。

日志写 App 沙盒 `Documents/elm_troll.log`（标准行：injected /
webview-attached / page-finished matched / url-changed matched /
url-sweep matched / sweep-href / js-probe，另加 auto-task
进度行）。**日志只记任务 ID、数量、ret 码，不记任何 Cookie / token /
票据值；代码里也没有这些值。**

## 工程结构

```
trollstore-elm/
├── Makefile                  # Theos 工程（make dylib 出 packages/ElmTroll.dylib）
├── control                   # 版本号来源（0.2.1）
├── ElmTroll.plist            # 注入过滤（me.ele + com.taobao.taobao4iphone）
├── src/Tweak.xm              # 插件本体（WebView 监听 + 日志 + 探针 + 自动任务注入）
├── src/elm_auto_task.js      # 自动任务 JS（唯一可读源文件，页面上下文里运行）
├── src/elm_auto_task_js.h    # 由 tools/embed_js.py 从 .js 生成的嵌入副本（勿手改）
├── tools/embed_js.py         # .js → .h 生成器 + 字节一致校验（--check）
├── docs/AUTO_TASK.md         # 自动任务版设计、限制与真机验证清单
├── .github/workflows/build.yml   # CI：macos runner 构建 dylib 并上传 artifact
├── .github/scripts/          # Theos 工具链安装 / 构建脚本（改自 DYxs CI）
├── INSTALL.md                # 手机注入与安装步骤（ESign/Azule + 巨魔）
└── README.md                 # 本文件
```

## 构建

- **GitHub Actions（推荐）**：推到仓库后 `build ElmTroll dylib` workflow 自动构建，产物在 run 的 Artifacts 里（`ElmTroll-0.2.1-<run>`）。也可手动 `workflow_dispatch` 触发。
- 本地：macOS + Theos 环境下 `make dylib`。
- 本地 Linux VM 无 iOS SDK，**无法本地编译**，以 CI 构建为准。
- 改完 `src/elm_auto_task.js` 后先跑 `python3 tools/embed_js.py`
  重新生成 `src/elm_auto_task_js.h`（并用 `--check` 核对字节一致）
  再提交，否则 tweak 里嵌的还是旧 JS。

## 用户侧前置（启动真机验证前）

1. 确认 iOS 16.6 巨魔可用（能装 IPA）。
2. 淘宝解密 IPA 已备好：10.69.16（cryptid=0，`com.taobao.taobao4iphone`，
   最低 iOS 15.0），与手机上跑通 B2/HAR 的版本一致。
3. 定共存副本显示名（默认建议「淘宝·闪购」，Bundle ID
   `com.taobao.taobao4iphone.troll`）。
4. 按 `INSTALL.md` 注入安装，先验证只读探针，再开自动任务。

## 下一步

1. 仓库已通：代码在 Rxsume/DYxs 的 `trollstore-elm/` 子目录（PR #145
   已合并，CI `build ElmTroll dylib` 出包）。v0.2.1 同样走浏览器开
   PR #146 → 合并 → CI 出 dylib。
2. 用户真机验证：注入不闪退、活动页识别、js-probe=mtop-ready
   （只读探针通过标准；v0.2.1 预期日志里出现 `url-changed` /
   `url-sweep` / `sweep-href` 行）。
3. 通过后开自动任务单轮验证：看 `elm_troll.log` 里的 auto-task 行，
   按 `docs/AUTO_TASK.md` 的验证清单逐项核对（querytask 形态、
   trigger/callback 接受、即领结果、停止锁）。

## 纪律

- 自动化遇 `FAIL_BIZ_USER_RISK` / `FAIL_SYS_USER_VALIDATE` 立即停整轮
  并写当日停止锁（自动任务版已实现）。
- **巨魔路线不降低账号风险分**；日常下单/购物用原淘宝 App，
  共存副本只做任务验证。
- 不升级 iOS（升过巨魔支持上限即失效）。
- App 更新后需重新解密 IPA + 重注入（见 docs/AUTO_TASK.md）。
