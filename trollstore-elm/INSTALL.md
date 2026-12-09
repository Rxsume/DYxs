# ElmTroll v0.2.1 注入与安装说明（手机操作）

适用：iPhone iOS 16.6 + 巨魔（TrollStore）。全程在手机上完成，电脑只用于传文件（可选）。
目标 App 是**淘宝**（闪购活动页在淘宝 App 内），不是饿了么 App。

## 0. 前置确认

1. 巨魔能正常打开、能安装 IPA（随便装一个小 IPA 试一下）。
2. 淘宝 App 已登录（共存副本需要重新登录，见第 3 步）。
3. 手机装好 Filza（巨魔版）——后面看日志、改偏好要用。

## 1. 拿到解密 IPA（已备好）

注入需要**解密（脱壳）的淘宝 IPA**，App Store 直接下的 IPA 不能改。

- 已验证的解密包：淘宝 **10.69.16**（build 60261165），cryptid=0，
  Bundle ID `com.taobao.taobao4iphone`，最低 iOS 15.0，与手机上跑通
  B2/HAR 的版本一致。
- 不要用网上来路不明的解密 IPA（版本不可控、可能被植入）。App 更新后
  （如升到 10.70.0）需重新解密导出新版 IPA 再走一遍注入。

## 2. 拿到插件 dylib

- 从 GitHub Actions 构建产物（artifact）下载 `ElmTroll.dylib`，传到手机（隔空投送 / 文件 App / Filza 导入均可）。
- 代码在 Rxsume/DYxs 的 `trollstore-elm/` 子目录（PR #145 已合并，
  CI `build ElmTroll dylib` 出包）；v0.2.1 同样走浏览器开 PR → 合并
  → CI 出包。

## 3. 注入并改共存副本（ESign，推荐手机操作）

1. 打开 ESign，导入解密好的淘宝 10.69.16 IPA。
2. 选「注入 dylib」→ 选择 `ElmTroll.dylib`。
3. 改 Bundle ID：原 `com.taobao.taobao4iphone` 改为
   `com.taobao.taobao4iphone.troll`（后缀随意，不要和已有 App 冲突）。
4. 改显示名：如「淘宝·闪购」。
5. 签名方式选「不签名 / 巨魔安装」（ESign 里选导入巨魔或导出未签名 IPA）。
6. 导出 IPA 后用巨魔打开安装。

> 电脑操作备选（Azule，macOS/Linux）：
> `azule -i taobao.ipa -o taobao-troll.ipa -f ElmTroll.dylib -n "淘宝·闪购" -b com.taobao.taobao4iphone.troll`
> 然后把 `taobao-troll.ipa` 传到手机用巨魔安装。

共存副本说明：与原淘宝并存，登录态独立（需重新登录），推送失效，
支付跳转可能异常，日常下单购物继续用原 App；副本只用来跑闪购任务。
删掉副本即回滚，不影响原 App。

## 4. 验证（分两步，先只读，后自动）

### 4.1 只读探针（默认模式，不开自动任务）

1. 打开共存副本，登录淘宝账号（与饿了么账号同一体系）。
2. 进入闪购活动页（淘宝首页 → 闪购，或活动入口）。
3. 用 Filza 打开副本沙盒 `Documents/elm_troll.log`（路径：
   `/var/mobile/Containers/Data/Application/<副本UUID>/Documents/elm_troll.log`，
   在 Filza 里按 App 找「淘宝·闪购」）。
4. 日志应包含：
   - `injected version=0.2.1 ... autoTask=NO`（插件加载成功）
   - `webview-attached ...`（WebView 已挂监听）
   - `page-finished matched=YES url=...engage-hub...`（识别到活动页；
     v0.2.1 起 SPA 路由切入时还会出现 `url-changed matched=YES` /
     `url-sweep matched=YES`，容器内页另有 `sweep-href` 行）
   - `js-probe result=mtop-ready`（页面 mtop 就绪，JS 注入通道通）
5. 把日志截图/文件回传。出现闪退、活动页白屏、或日志无 `injected` 行，也截图回传（带上淘宝版本号）。

### 4.2 自动任务（只读探针通过后才开）

1. 在副本沙盒 `Documents/` 下放 `elm_troll_prefs.plist`（Filza 新建，XML 格式）：

```xml
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
    <key>ElmTrollEnabled</key><true/>
    <key>ElmTrollLogEnabled</key><true/>
    <key>ElmTrollAlertEnabled</key><false/>
    <key>ElmTrollAutoTask</key><true/>
    <key>ElmTrollMaxTasks</key><integer>3</integer>
    <key>ElmTrollLat</key><real>22.82</real>
    <key>ElmTrollLng</key><real>108.33</real>
</dict>
</plist>
```

   `ElmTrollLat` / `ElmTrollLng` 填你所在城市的经纬度（与青龙
   `ELM_LAT` / `ELM_LNG` 用同一组值即可；上面 22.82 / 108.33 只是
   南宁示例，改成你自己的）；**不填或填 0 时自动任务
   拒绝启动**，只记一行日志。`ElmTrollMaxTasks` 是单轮最多任务数，
   默认 3。
2. 杀掉副本重开，进闪购活动页，等一轮跑完（约 1–3 分钟）。
3. 看 `elm_troll.log` 里的 `auto-task` 行，预期：
   - `auto-task start ... maxTasks=3`
   - `auto-task mtop-ready`
   - `auto-task querytask ok tasks=N`（N 是清单任务数）
   - `auto-task signin ok`（或 `already`）
   - 每个任务一行 `callback accepted` / `claim ok`（或 `claim fail ret=...`）
   - `auto-task done signin=... total=... tried=... accepted=... claimed=... stop=none`
4. 把日志回传。重点看 `stop=` 的值：`stop-ret`（撞 VALIDATE / 风险码，
   当日已锁）、`405x2`（连续两次行为受限，当日已锁）、`none`（正常跑完）。

## 5. 开关与偏好

- `ElmTrollAutoTask=false`：回到只读探针模式（默认）。
- `ElmTrollEnabled=false`：插件完全停用（改完杀掉 App 重开生效）。
- `ElmTrollAlertEnabled=true`：命中活动页时弹窗「插件已注入 + 当前页面」（同一 URL 每次启动只弹一次）。
- 解除当日停止锁：删沙盒 `Documents/elm_troll_stop.lock`，重进活动页即可再跑（但撞 VALIDATE 后建议先等风险衰减，不要马上重跑）。
- 当天再跑一轮：删沙盒 `Documents/elm_troll_last_run`（每天最多 1 轮的标记）。
- 日志只记任务 ID、数量、ret 码；**不要把日志原文发到公开地方**（里面有你账号的任务 ID）。

## 6. 常见问题

- **装不上/闪退**：多半是 IPA 未解密或 dylib 架构不对。确认 IPA 是
  10.69.16 解密版、dylib 是 CI 产物（arm64/arm64e）。
- **日志没有 injected**：dylib 没注入成功，检查 ESign 注入步骤是否选对文件。
- **page-finished 全是 matched=NO**：活动页 URL 形态变了，把日志里的真实 URL 回传，我改匹配关键词。v0.2.1 已修一类：活动页在已加载的容器内经 SPA 路由切入（loading 不翻转），靠 URL 监听 + 5 秒复查 + 页内 href 复核发现；若 v0.2.1 日志里仍无 `url-changed` / `sweep-href` 行，说明活动页不在 WKWebView 里，回传日志再定。
- **js-probe 是 no-mtop**：页面结构变了或探针时机太早，回传日志再调。
- **auto-task skipped: stop-lock active**：当日已因风控停过一轮，
  删 `elm_troll_stop.lock` 才能再跑（建议先等衰减）。
- **auto-task skipped: already ran today**：当天已跑过一轮，
  删 `elm_troll_last_run` 可再跑一轮。
- **auto-task skipped: set ElmTrollLat/ElmTrollLng**：偏好里没填定位，
  按 4.2 节补填后杀掉重开。
- **auto-task mtop-not-ready**：页面 mtop 30 秒没就绪（页面没加载完
  或结构变了），回传日志。
- **任务 skip: no-callback-token**：当前会话取不到该任务的回调 token
  （任务对当前会话不可见），跳过是预期行为，不是 bug；需在 App 内
  手动做这类任务。
- **claim fail ret=...STAGE_NOT_FINISH...**：服务端翻阶段慢，领早了；
  下一轮重查时该任务若已是 FINISH 可再领。
