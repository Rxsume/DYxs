# 自动任务版（v0.2.1）设计与限制

- 日期：2026-12-09
- 状态：**v0.2.0 已真机验证（注入成功、autoTask=YES），但匹配失效；
  v0.2.1 离线完成，未真机验证。**代码在 Rxsume/DYxs 的
  `trollstore-elm/` 子目录（PR #145 已合并，CI 已出 ElmTroll.dylib
  0.2.0）。本地 Linux VM 无 iOS SDK，无法编译，以 CI 为准。

## 0. v0.2.1 修复：匹配失效（2026-12-09 真机）

- 现象：注入成功、autoTask=YES、webview-attached 正常，但
  page-finished 全是 matched=NO；用户截图证明幸运星任务页已打开，
  活动页 URL 一次都没出现在日志里。08:32 点悬浮活动进的是
  tb.ele.me/wow/alsc/mod/ 容器页，同样 matched=NO。
- 根因（最可能）：活动页在已加载的 mod 容器 webview 内经 SPA 路由
  切入，`loading` 不再翻转；v0.2.0 只在 KVO "loading" 变 NO 时检查
  一次 URL，路由切换全程无事件，探针/自动任务永不触发。次要可能：
  活动页在 iframe 内（顶层 URL 不变），同样无加载事件。
- 修复：KVO "URL"（SPA 路由）+ 每 5 秒复查已挂 webview 当前 URL +
  ele.me 页内 location.href 复核（容器/iframe 内页）；匹配关键词补
  "alsc"（日志里出现的容器页，仅探针用，自动任务仍只认
  engage-hub）；control 与 tweak 版本升 0.2.1。
- 验证看点：日志出现 `url-changed matched=YES` / `url-sweep
  matched=YES` / `sweep-href href=...engage-hub...` 任一即证明触发面
  已通；若仍全是 matched=NO 且无 `sweep-href` 行，说明活动页不在
  WKWebView 里，需另找容器形态。

## 1. 目标与形态

目标 App 改为**淘宝**（10.69.16 解密版已验证：cryptid=0，
Bundle ID `com.taobao.taobao4iphone`，最低 iOS 15.0）。闪购活动页
`tb.ele.me/app/TBTakeout/engage-hub/home` 在淘宝 App 内以 WebView
承载，页面自带 `lib.mtop`。

插件形态与 plan §3 路线 A 一致：hook `WKWebView`，页面加载完成后
把 `src/elm_auto_task.js` 注入页面上下文，所有业务请求都走页面自带
的 `lib.mtop.request`。签名、x-ele-check、心跳、token 全部由页面自己
生成；插件只拼业务 data，不碰 Cookie / token / 票据值。

与 VM 侧 B2 桥的关键区别（别照搬 B2 代码）：

| 项 | B2 桥（VM 浏览器） | 本插件（真 App 内页面） |
|---|---|---|
| `lib.mtop.config` | 临时改 subDomain=waimai-guide 等 | **不改**，页面 config 已是淘宝渠道正确值 |
| data 里的 platform / product / prodVersion / ttid | 脚本拼 H5 身份值 | **不带**，由页面中间件按当前渠道补 |
| querytask | 同接口 | 同接口，data 形态见 §2 |

## 2. 流程（src/elm_auto_task.js）

1. 等 `window.lib.mtop` 就绪，30 秒超时（超时记日志停手）。
2. querytask 只读拿 3112 清单并记任务数（data：bizScene=
   `interact_center`、accountPlan=`HAVANA_COMMON`、经纬度、
   locationInfos、missionCollectionId=`3112`、launchChannels=`"[]"`；
   launchChannels 必须是字符串，数组会报 FAIL_SYS_BIZPARAM_MISSED）。
3. 签到：先 `recordsignin`，报奖励模式错再试 `signinandreceive`；
   已签/失败只记日志不停轮。
4. 只跑 THIRD 任务（PAGEVIEW / ORDER / P2P 全跳过）：trigger
   （v1.1，bizScene=missionDefId，eventType=THIRD）→ callback
   （v1.0，bizScene=`INTERACT_CENTER`，token/source/plat/key1~3）。
   token 只从本轮清单里任务 ext 跳转链接取，取不到先定向 querytask
   （missionIds）再取一次，仍取不到就跳过该任务（不发回调——
   elmxyx 1.5.56 的教训：无 token 的回调发了也不翻阶段）。
   plat 按跳转链接 tagType → `alipay_task` → `secondfish` 顺序试。
5. 回调接受后等 5 秒，立即 `receiveprize` 领一次（即领；count 用
   阶段的 stageCount，不做轮末重查——支付宝通道即领修复的同款结论：
   轮末重查那一次请求正好撞上约第 9–10 次写请求的 VALIDATE 触发点）。
6. 任务间隔随机 3–8 秒；单轮最多 `ElmTrollMaxTasks` 个（默认 3）；
   10 分钟预算；每天最多 1 轮。

停止条件（任一即停整轮，tweak 写当日停止锁
`Documents/elm_troll_stop.lock`）：

- 任一返回含 `FAIL_SYS_USER_VALIDATE` 或 `FAIL_BIZ_USER_RISK`
- 连续 2 次 405（行为受限）

其余错误只记日志、跳过当前任务继续。

## 3. 限制（必须明说）

1. **不降低账号风险分。** B2 已实测：传输层全对，签到仍可回
   `FAIL_BIZ_USER_RISK`。本插件换的是请求形态，不是账号状态；
   风险分衰减靠时间与正常使用，自动化频率过高会反向加重。
2. **未真机验证。** 以下每项都要在真机日志里逐项核对后才算成立：
   见 §4 清单。离线能做的只有语法检查与干跑对齐，编译在 CI。
3. **App 更新需重注入。** 淘宝每次更新都要重新解密 IPA + 重注入
   dylib（约半小时/次，用户侧操作）；WebView 注入点大概率不变，
   但活动页改版仍可能要改 JS。
4. **每天最多 1 轮。** 标记文件 `Documents/elm_troll_last_run`；
   删掉可再跑一轮。停止锁 `Documents/elm_troll_stop.lock` 删掉可
   解除当日停轮锁定——但撞 VALIDATE 后建议先等风险衰减，不要马上重跑。
5. **半自动。** 真 App 无后台常驻能力，必须用户打开淘宝副本、进入
   活动页才触发；不是定时任务。
6. **只做 THIRD。** PAGEVIEW（405 重灾区）、ORDER（要下单）、P2P
   （要邀请）都不做；需回调 token 但当前会话取不到的 THIRD 会跳过，
   需在 App 内手动做。
7. **共存副本的代价。** 推送失效、支付跳转可能异常；日常下单购物
   继续用原淘宝 App，副本只做任务。

## 4. 真机验证清单（按顺序，每项以日志为准）

- [ ] 注入不闪退，活动页正常加载
- [ ] `injected version=0.2.1 ... autoTask=NO`（默认只读模式）
- [ ] `page-finished matched=YES url=...engage-hub...`（或 v0.2.1 的
      `url-changed` / `url-sweep` / `sweep-href` 任一命中）
- [ ] `js-probe result=mtop-ready`
- [ ] 开 `ElmTrollAutoTask` + 填定位后：`auto-task start`、
      `auto-task mtop-ready`
- [ ] `auto-task querytask ok tasks=N`（N 与页面显示的任务数一致）
- [ ] `auto-task signin ok` 或 `already`
- [ ] THIRD 任务 `callback accepted`（至少 1 个）
- [ ] `claim ok`（至少 1 个；若全是 `claim fail`，记下 ret 码）
- [ ] `auto-task done ... stop=none`（或 `stop-ret` / `405x2`，
      均属按设计的停轮，记下原因）
- [ ] 余额/星数变化与日志 claimed 数一致（用户在 App 内核对）

## 5. 首次验证最可能出问题的地方（离线已知的未验证点）

1. **querytask data 形态**：data 里没带 platform / product /
   prodVersion / ttid，赌的是页面中间件会按淘宝渠道补。若回
   `CLIENT_PARAM_ALADDIN_DEVICEINFO_ERROR` 或
   `FAIL_SYS_BIZPARAM_MISSED`，先对照本页自有调用的 data 补字段，
   再考虑退回 H5 身份值。
2. **签到 data**：只带了 bizScene + 定位；elmxyx 实测签到并领奖还
   需要 actCode / sceneCode / prizeMark / signInDay（取自首页奖励），
   本版没取首页，`signinandreceive` 可能报
   `FAIL_BIZ_REWARD_MODE_NOT_SIGNIN_AND_RECEIVE`。签到失败不停轮，
   任务照做；修签到是下一步。
3. **回调 plat**：只试了 tagType / alipay_task / secondfish 三档；
   若全报 400/500，记下 ret 码再补 plat 候选。
4. **领奖 count**：用触发前快照里第 1 个 RUNNING 阶段的 stageCount；
   若报 `STAGE_NOT_EXIST`，按 elmxyx 1.5.59 的兜底改用
   actionValue.finalStageCount 再领一次（本版未做，等实测）。
5. **页面导航**：任务跳转会切走 engage-hub 页的话，注入的 JS 随
   页面销毁而中断；本版 THIRD 只发 trigger/callback 不做真导航，
   预期不受影响，但若页面中途刷新，轮次会在原地结束（日志里只有
   部分任务行）。

## 6. 文件对照（v0.1.0 → v0.2.0 → v0.2.1）

| 文件 | 改动 |
|---|---|
| `control` | Version 0.1.0 → 0.2.0 → 0.2.1 |
| `src/Tweak.xm`（v0.2.1） | KVO "URL" + 5 秒复查 + 页内 href 复核；匹配关键词补 "alsc"；版本 0.2.1 |
| `README.md` / `INSTALL.md`（v0.2.1） | 验证说明补 url-changed / url-sweep / sweep-href；仓库改为 DYxs 子目录 |
| `ElmTroll.plist` | 注入过滤加 `com.taobao.taobao4iphone`（保留 `me.ele`） |
| `src/Tweak.xm` | 自动任务开关/偏好、engage-hub 识别、停止锁、每日一轮、JS 注入、elmTroll 消息 handler；只读探针原样保留 |
| `src/elm_auto_task.js` | 新增：自动任务 JS（签到 + THIRD-only + 即领 + 停止条件） |
| `src/elm_auto_task_js.h` | 新增：由 `tools/embed_js.py` 生成的嵌入副本（勿手改） |
| `tools/embed_js.py` | 新增：.js → .h 生成器 + `--check` 字节一致校验 |
| `README.md` / `INSTALL.md` | 目标改为淘宝 App（10.69.16 解密版）、共存副本步骤、自动任务开启与验证 |
| `docs/AUTO_TASK.md` | 新增：本文件 |
| `Makefile` / `.github/` | 未动（CI 仍是编译步骤） |
