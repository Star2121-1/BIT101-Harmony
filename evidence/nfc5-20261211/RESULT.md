# NFC 域剩余 5 项（N36 / N37 / N09 / N31-R / N35-R）—— 交付证据

- 批次：alpha.71 → **alpha.72**（`AppScope/app.json5` versionCode 71→72 / `1.0.0-alpha.72`）
- 工程：`F:/Agent_Work/BIT-102/harmony/BIT101-harmony`，基线 `12d9de6`
- 基线套件 111 → 现 **114**（+3：`test-nfctap` / `test-ndefshortcut` / `test-nfctapwire`）
- 性质：**代码完成 + 静态全绿 + 编译绿；真机未验**，不判 ✅

## 1. 编译门

| 文件 | 结果 |
|---|---|
| `compile-2.log` | BUILD SUCCESSFUL 2m46s（修掉 2 个 10505001 后） |
| `compile-3.log` | BUILD SUCCESSFUL 17s（增量，HAP 未重打包） |
| `compile-final.log` | **BUILD SUCCESSFUL 40s 365ms，0 ERROR**（最终源码态，HAP 重打包） |

最终产物：`entry/build/default/outputs/default/entry-default-signed.hap`
size = 6,212,444 B ／ mtime = 2026-12-11 01:22:32
sha256 = `5d7f8fad393877607d1e9e6081bcdb3354b30746c0c01afd2e2b9f17c6fbd246`

> 前两次失败的真实原因（已修，均非设计变更）：
> 1. `NfcTapService.handleTag(r)` 少形参 —— **ArkTS 比 TS 严格**，少形参不能赋值给
>    `(tagInfo, r) => void`，报 10505001。改为写满形参 + `TagInfo` 走**内联类型导入**。
> 2. `NfcTapSection` 用 `@Prop enabled: boolean` —— 撞 `CustomComponent` 内置属性方法
>    `.enabled()`，报 10505001。改名为 `@Prop tapOn`。

## 2. 全测门

`full-tests.log` / `full-tests-node24.log`：**114/114 套件、6339 条断言、ALL PASS、EXIT=0**

新增三套（单独断言数）：

| 套件 | 断言 | 覆盖 |
|---|---|---|
| `test-nfctap.mjs` | **78** | `NfcTapLogic` 全分支（UID 归一化/isMyCard/target/isLoggedIn/tapAction 五条件/decideTap 六行真值表）+ `NfcTapStore` 与 `forgetCard` 静态守卫 + corelogic 零 `@kit` |
| `test-ndefshortcut.mjs` | **75** | `decode` C1/C2/Q5、C3 白名单漂移守卫、`targets/labelOf`、R-2 写方向零容忍 |
| `test-nfctapwire.mjs` | **112** | owner 三态 + 3×5 矩阵痕迹、startTap 不跑 APDU、service 不 import router、`Index` 唯一执行者、互斥接线、日志字段顺序、红线栅栏、双入口同步 |

> **环境备注**：`test-netalert` 在 Node v24.14.1 + Windows 下**间歇**退出码 127 ——
> 自身已 `ALL PASS pass=29 fail=0`，随后 teardown 被 libuv 断言打断
> (`src\win\async.c:76`)。node22 连跑 3/3 稳定 EXIT=0；与 NFC 域零关系。
> 按主理人指示**不改其断言**，只如实记录。

## 3. 拆红（可证伪性）—— `red-green.log`

驱动：`redgreen-driver.sh` + `redgreen-break.py`（本目录，可复跑）

| # | 改坏点 | 目标套件 | 改坏后 | 恢复后 | sha256 一致 | 红在哪条断言 |
|---|---|---|---|---|---|---|
| ① | `decideTap` 把「我的卡」排到「贴纸」前 | `test-nfctap` | EXIT=1 | EXIT=0 | YES | 行1 贴纸非空 ⇒ sticker（即使同时是自己的卡） |
| ② | `forgetCard` 多删 `nfc_tap_enabled` | `test-nfctap` | EXIT=1 | EXIT=0 | YES | forgetCard 不出现 nfc_tap（忘卡不波及开关） |
| ③ | `NfcService.owner` 三态 → `boolean` | `test-nfctapwire` | EXIT=1 | EXIT=0 | YES | owner 字段是三态类型 |
| ④ | `check-settings-split` 卡数改回 `=== 11` | `test-settings-split` | EXIT=1（588/1） | EXIT=0（589/0） | YES | G-1 SETTING_CARDS 恰好 12 张卡 |

## 4. 红线栅栏 —— `redline-scan.log`

| 栅栏 | 模式 | 代码层命中 |
|---|---|---|
| R-2 写 NDEF / 格式化贴纸 / 待写队列 | `writeNdef\|writeNdefMessage\|NdefFormatable\.format\|pendingWrite` | **0** |
| R-7 `EXTERNAL AUTHENTICATE` | `0x82` | **0**（原始 1 处为基线 `CardProbeLogic.ts:208` 的 `*` 文档声明行，本批未改该文件） |
| R-3 HCE / 卡模拟 | `cardEmulation\|startHce` | **0** |
| R-11 后台任务 API | `requestSuspendDelay\|backgroundTaskManager\|startBackgroundRunning` | **0** |
| N09 写方向（编码函数） | `encode\(`（NdefShortcutLogic + 两个 service） | **0** |
| N35-R-2 凭据三词 | `password\|token\|cookie`（NfcTapStore / SavedCardStore） | **0** / **0** |

## 5. 真机待验（QA 装机 alpha.72 后）

见 `verify-checklist.md`（同目录）。核心：A1–A9 / B1–B6 / C1–C5(C7) / D1–D6 / E1–E4。
其中 C6 已由静态栅栏覆盖（无需上机）；C7 按 Q3 口径**只做前台**，页面已明写「仅前台可用」。
