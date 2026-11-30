# F01-04 方案 B 定案 — 证据索引（2026-12-01，alpha.64）

## 用户拍板
方案 B：维持停手 + 文档化降级，不增加验证码输入框、不自动识别/绕过验证码（R07 红线）。

## 关键澄清（判据③「保留 pending」）
`hasPendingSms()` = `pending !== null`，登录页用它决定是否弹**短信**码框、`submitSmsCode()` 用它走短信 `checkToken`。图形验证码分支若挂 pending 会错弹短信码框、校验串台（制造 bug），故不照字面。落地为「图形验证码分支既不新增也不清除短信 pending」（现状即如此），用户浏览器登录一次后回 App 重新登录即可继续。详见差距文档 §7.4。

## 变更
- 新增 `tools/test-f01d04.mjs`（28 断言静态守卫），登记进 `tools/run-tests.sh`。
- `tools/test-f01d06.mjs` 版本号锚点从硬编码 alpha.63 改为「不低于 alpha.63」语义断言（避免每次提版挂掉；降到 62 会红）。
- `AppScope/app.json5` 提到 alpha.64 / versionCode 64。
- `docs/parity-gap/01-login-session.md` §7.4 + `docs/ROADMAP.md` alpha.64 条目。
- 产品源码（CasLoginService / LoginPage）**零改动**——方案 B 的实质是现状已满足 + 文档化 + 守卫固化。

## 拆红反证（改坏 → EXIT=1 → 恢复 → EXIT=0）
| # | 注入坏法 | 红日志 | 恢复绿日志 |
|---|---|---|---|
| 1 | CAPTCHA 分支挂 `pending = null` | `red1-pending-in-captcha.log` | `green1.log` |
| 2 | 去掉文案「到浏览器登录一次后重试」 | `red2-no-browser-hint.log` | `green2.log` |
| 3 | `needSms=true` 条件加 `captcha_required` | `red3-needSms-captcha.log` | `green3.log` |

拆红只改测试所述源码，跑完逐一 `cp` 还原；`CasLoginService.ts` sha256=`33b433f5…`、`LoginPage.ets` sha256=`fc53157e…` 与备份一致；`grep "QA MUTATION" entry/src/main/ets/` 无残留。

## 门禁
- 全测：`tools/run-tests.sh` EXIT=0，**108/108 套件、5151 断言**（`full-green-final.log`）。
- 编译门：`assembleHap` EXIT=0、ERROR=0、**BUILD SUCCESSFUL in 3 min 14 s**（`compile.log`）。

## 边界
⚠️ 代码完成 + 静态绿，**真机待验**：风控实际弹 `captchaInvisible=true` 时的页面表现与浏览器登录回退路径。不判 ✅。不自动打码、不替用户过验证码。
