# ElmTroll v0.1.0 → v0.2.0 自动任务版升级完成报告

- 日期：2026-12-08
- 状态：**离线完成，未推送、未触发 CI、未真机验证**
- 前提：Rxsume/trollstore-elm 仍 404（2026-12-08 12:12 复核），
  以下所有改动只在本地 `~/workspace/trollstore-elm/`，等仓库通后按 §5 推送。

## 1. 改了什么（按文件）

| 文件 | 改动 |
|---|---|
| `control` | Version 0.1.0 → **0.2.0**；Description 改为自动任务版 |
| `ElmTroll.plist` | 注入过滤加 `com.taobao.taobao4iphone`（保留 `me.ele`） |
| `src/Tweak.xm` | 见 §2 |
| `src/elm_auto_task.js` | **新增**：自动任务 JS（§3），页面上下文里运行 |
| `src/elm_auto_task_js.h` | **新增**：由 `tools/embed_js.py` 从 .js 生成的嵌入副本（勿手改，`--check` 已验字节一致） |
| `tools/embed_js.py` | **新增**：.js → .h 生成器 + `--check` 往返校验 |
| `README.md` | 目标改为淘宝 App（10.69.16 解密版）、两种模式、工程结构、构建说明 |
| `INSTALL.md` | 淘宝路径全改写：解密 IPA → ESign/Azule 注入 → 共存副本 → 先只读探针、再开自动任务；偏好示例、停轮锁/每日一轮的解除方法、常见问题 |
| `docs/AUTO_TASK.md` | **新增**：设计、限制、真机验证清单、首次验证最可能出问题的地方 |
| `Makefile` / `.github/` | **未动**（CI 仍是编译步骤；Makefile 照旧从 control 读版本号） |

## 2. src/Tweak.xm 改动

- 版本默认 0.2.0；`%ctor` 日志加 `autoTask=YES/NO`。
- 新偏好（默认关/3）：`ElmTrollAutoTask`（默认 NO）、`ElmTrollMaxTasks`
  （默认 3）、`ElmTrollLat` / `ElmTrollLng`（默认 0；自动任务要求
  非零定位，未填拒绝启动）。
- 只读探针**原样保留**（injected / webview-attached / page-finished
  matched / js-probe 四行标准不变）。
- 新增 engage-hub 识别（`tb.ele.me` + `engage-hub`），自动任务只在
  该页触发；同一页面不重复注入。
- 新增 `elmTroll` script message handler（同一 userContentController
  只注册一次）：JS 回传 `log` 行记日志；`done` 汇总记一行，遇
  `stop-ret` / `405x2` 写当日停止锁（`Documents/elm_troll_stop.lock`），
  真正跑过一轮才记当日已跑（`Documents/elm_troll_last_run`）。
  mtop 未就绪 / querytask 失败这类未开轮的情况不写锁、不记已跑，可重试。
- 停止锁与每日一轮均可删文件解除（见 INSTALL.md §5）。

## 3. src/elm_auto_task.js 流程

等 mtop 就绪（30 秒超时）→ querytask 只读拿 3112 清单记数 → 签到
（recordsignin 为主，失败试 signinandreceive；已签/失败不停轮）→
只跑 THIRD 任务（PAGEVIEW / ORDER / P2P 全跳过）：trigger（v1.1）→
callback（v1.0，token 只从本轮清单任务 ext 跳转链接取，取不到定向
querytask 再取一次，仍无则跳过；plat 按 tagType → alipay_task →
secondfish 试）→ 回调接受后等 5 秒立即 receiveprize 领一次（即领，
count 用阶段 stageCount，不做轮末重查）→ 任务间隔随机 3–8 秒；
单轮最多 3 个，10 分钟预算，每天最多 1 轮。

停轮：任一返回含 `FAIL_SYS_USER_VALIDATE` / `FAIL_BIZ_USER_RISK`，
或连续 2 次 405。

设计要点（与 B2 桥的区别）：**不改 `lib.mtop.config`**（页面 config
已是淘宝渠道正确值）；data 里**不带 platform / product / prodVersion /
ttid**（由页面中间件按当前渠道补）；launchChannels 传字符串 `"[]"`。
日志只记任务 ID、数量、ret 码；代码与日志里没有任何 Cookie / token /
x5sec / wua 值。

## 4. 验证结果（离线，Linux VM）

| 检查 | 结果 |
|---|---|
| `ElmTroll.plist` | OpenStep 格式结构通过（括号平衡、含两 bundle；与 v0.1.0 同格式，plistlib 只读 XML 故用结构校验） |
| `.github/workflows/build.yml` | YAML 解析通过（`build ElmTroll dylib`，macos-14） |
| `.github/scripts/*.sh` | `bash -n` 通过 |
| `src/elm_auto_task.js` | `node --check` 通过；`new Function` 解析通过 |
| `tools/embed_js.py --check` | .h 与 .js 字节一致（15,696 字节） |
| `src/Tweak.xm` | 大括号 61/61、圆括号 163/163 平衡；`%hook`/`%end` 各 1；control 版本 0.2.0 与 .xm 默认一致；无凭据值 |
| `Makefile` | 未动，仍从 control 读版本号 |

## 5. 仍未测试（需真机 + CI）

- **iOS 编译**：本地无 iOS SDK，无法编译；编译步骤在 CI（macOS runner + Theos）。
- **真机全部行为**：注入、活动页识别、mtop 就绪、querytask 形态、
  trigger/callback 接受、即领结果、停止锁、每日一轮。验证清单见
  `docs/AUTO_TASK.md` §4；最可能出问题的 5 点见该文件 §5
  （querytask data 缺字段、签到缺 actCode 等、回调 plat、领奖 count、
  页面导航中断）。
- **不降低账号风险分**：见 `docs/AUTO_TASK.md` §3。

## 6. 仓库通后推送（只列命令，**不要现在跑**）

```bash
cd ~/workspace/trollstore-elm
git add -A
git commit -m "ElmTroll v0.2.0: auto-task mode for Taobao engage-hub (THIRD-only + inline claim, default read-only probe)"
git push origin main
```

推完在 GitHub Actions 看 `build ElmTroll dylib` 跑出
`ElmTroll-0.2.0-<run>` artifact，再按 `INSTALL.md` 走手机注入验证。
仓库仍 404 时不要跑上面任何一条（remote 不存在会直接失败）。
