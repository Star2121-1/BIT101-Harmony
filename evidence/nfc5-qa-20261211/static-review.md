# NFC5 增量实现 — QA 独立静态审查

- 仓库：`F:/Agent_Work/BIT-102/harmony/BIT101-harmony`，main，基线 HEAD `12d9de6`（alpha.71）
- 审查对象：NFC5 未提交工作区改动（`git status` 的 10 改 + 11 新增，`AppScope/app.json5` 已提到 72）
- 审查性质：**只读静态审查**。本轮未改任何源码/工具/工程师 evidence；无真机采集（设备非最终包）。
- 判据来源：`docs/nfc5-increment-prd.md`（A/B/C/D/E 判据）、`docs/nfc5-increment-arch.md`（接口与行为矩阵）、`docs/parity-gap/05-nfc.md`（红线）
- 机器可跑的单测结论（**复核后**，`node --experimental-transform-types`）：
  `test-nfctap` 78 条 PASS、`test-ndefshortcut` 75 条 PASS、`test-nfctapwire` 112 条 PASS、
  `test-settings-split` 589 条 PASS、`test-nfc`/`test-nfcwire`/`test-nfcdump`/`test-savedcard`/`test-uiconventions` PASS。
- ⚠️ **审查期间发生过一次并行修复**：本审查开始时 `test-nfctapwire` 是**红**的（详见 P0-1），
  工程师在审查进行中把它修好了（`tools/test-nfctapwire.mjs` 改为只查"值导入"，`NfcTapService.ts:212`
  的内联类型导入被显式豁免）。下面所有 file:line 已按复核时的内容核对过，结论以复核状态为准。

---

## 总览

| # | 审查要点 | 结论 |
|---|---|---|
| 1 | owner 三态互斥（不退回布尔） | **PASS**（含一处与派单措辞的冲突说明） |
| 2 | 登录口径与 `accountCardLabel` 一致 | **PASS** |
| 3 | `forgetCard` 不 touch `nfc_tap_*` | **PASS** |
| 4 | `decideTap` 互斥顺序（贴纸→卡→忽略） | **PASS** |
| 5 | N09 用原始 URI + 白名单外忽略 | **PASS** |
| 6 | 落点职责（service 无 router，Index 唯一执行者 + try/catch） | **PASS** |
| 7 | 设置卡 12 张 + 守卫改 12 + 唯一 + 已注册 | **已裁决闭环**（数量/唯一/注册全 PASS；「第 12 张」措辞由 PM 改 PRD，代码不动） |
| 8 | T03 只重排不重写 + 复制入口提到区块级 | **PASS（含 2 条待核）** |
| 9 | 红线栅栏命中数 = 0 | **PASS** |
| 10 | ArkTS 铁律 | **PASS（含 1 条既有例外说明）** |
| — | 追加：新增单测自身是否绿 | **已闭环**（审查开始时 `test-nfctapwire` 红，工程师并行修好，见 P0-1） |

---

## 1. owner 三态互斥 — PASS

- 三态类型与字段：`service/NfcService.ts:62`（`export type NfcReaderOwner = 'none' | 'page' | 'tap'`）、`:133`（`private static owner: NfcReaderOwner = 'none'`）。布尔 `running` 已不存在（`tools/test-nfctapwire.mjs:38` 钉住），未退回布尔。
- `startPage`（`:173`）：`owner==='page'` → 幂等 `true`（`:175-177`）；`owner==='tap'` → 先 `forceStop('page 抢占 tap')` 再注册（`:178-182`）。
- `startTap`（`:217`）：`owner==='tap'` → 幂等 `true`（`:218-220`）；`owner==='page'` → `warn` + **返回 false，不注册**（`:221-224`）——与「常驻监听不抢占用户正在用的诊断页」一致。
- `stop(by)`（`:620-633`）：`by='all'` 强制停；`owner==='none'` 静默返回（不抛 3100203）；`owner !== by` 只 `warn` 不停。
- 既有调用点仍工作，且**全部显式传参**（无隐式默认误用）：
  - `pages/NfcPage.ets:160` `stop('all')`（能力失效）、`:174` `stop('page')`（手动停止）、`:561` `stop('page')`（离页）、`:202` `startPage(...)`；
  - `service/NfcTapService.ts:186` `startTap(...)`、`:191` `stop('tap')`。
  - 全仓无其它 `NfcService.start*/stop*` 调用点（`grep -rn "NfcService\.\(start\|stop\|startPage\|startTap\)"` 仅上述 5 处 + 别名定义 `NfcService.ts:208`）。
- 日志判据：`:254` `NfcService reader started owner=…`、`:647` `NfcService reader stopped owner=… reason=…`（A5/A6 可检索前缀保留）。
- ⚠️ **与派单措辞的一处冲突 → 已裁决（派单笔误）**：派单第 1 条写「`startPage` 在 owner=tap 时拒绝」，而 `docs/nfc5-increment-arch.md:452-461` 的行为矩阵明确规定 `tap` 行 `startPage` = **先 forceStop 再注册 → page, true**，并给了理由（用户点「开始读卡」是显式意图，`startTap` 静默假成功是主要风险）。实现与 ARCH 一致。**主理人已裁决以 ARCH 为准**：`startPage` 可抢占 tap（先 forceStop 再注册）、`startTap` 不抢占 page；后续 **A5 / A7 互斥判据也按此口径解释**，不再按原派单的「startPage 拒绝」判。

## 2. 登录口径一致 — PASS

- 判据：`corelogic/NfcTapLogic.ts:106-111` → `s.hasSchoolCookies && s.studentId.length > 0`；`hasToken` 刻意不参与（`:103-105` 注释写明理由）。
- 设置页口径：`data/SessionStore.ts:47-52` `accountCardLabel()` → `!s.hasSchoolCookies || s.studentId.length === 0` 判未登录。**两条判据逐字同构**（合取项、取反方向都相同）。
- 输入来源同一：`SessionStore.snapshot()`（`:90-101`）里 `hasSchoolCookies: await SchoolCookieStore.hasSession()`（`:96`）、`studentId: await SessionStore.getStudentId()`（`:97`）。
- 贴卡侧取值：`service/NfcTapService.ts:224-230`，贴卡**那一刻**现读 `snapshot()`（不缓存 init 快照），异常回落 `loggedIn=false`（`:233`，宁可多走一次登录页，不越权）。
- 单测反例已钉住：`tools/test-nfctap.mjs:76-77`「只有 JWT、没有教务会话 ⇒ 未登录」。今日实跑 PASS。

## 3. `forgetCard` 边界 — PASS

- `data/SavedCardStore.ts:67-74`：逐键 `remove` 六个 `card_*`（`KEY_NAME/KEY_STUDENT_ID/KEY_SID_CONFIRMED/KEY_CARD_NO/KEY_UID/KEY_SAVED_AT`），**函数体内无 `nfc_tap`、无 `KEY_TAP`、无 `KEY_STUDENT_INPUT`**。
- `data/NfcTapStore.ts:25,27`：键名 `nfc_tap_enabled` / `nfc_tap_target`，前缀独立于 `card_*`。
- 「忘掉这张卡」调用链：`pages/NfcPage.ets:425-434` → `forgetCard()` → 只把 `savedCard` 置 null + `refreshTap()`；`this.studentIdInput` 不动（`:390` 才回填）。
- 静态守卫：`tools/test-nfctap.mjs:149-155`（两侧都断言）。今日实跑 PASS。

## 4. `decideTap` 互斥顺序 — PASS

- `corelogic/NfcTapLogic.ts:194-209`：① `shortcut.length > 0` → `sticker` 立即 return（`:196-198`）；② `isMyCard(...)` → `content`/`login`（`:200-206`）；③ 其余 `ignore`（`:208`）。单一 `return` 出口，**一次贴卡只产一种 outcome**，不可能同时 sticker + content。
- `isMyCard`（`:65-72`）任一侧归一化后为空即 `false`（不默契放行）。
- 单测：`tools/test-nfctap.mjs:129-131`（`shortcut='ddl'` 且是自己的卡 ⇒ 只有 sticker）。今日实跑 PASS。
- 消费侧一致：`service/NfcTapService.ts:254-257` `ignore` 只 `info(...)` 后 return，零 toast / 零震动 / 零 UI（A3）。

## 5. N09 原始 URI 与白名单 — PASS

- 原始 payload 解析：`service/NfcService.ts:674-683` —— 只对 `r.tnf === 1 && r.rtdType[0] === 0x55` 的记录调 `decodeUriPayload(r.payload)`（`:675`），展示串 `ndefRecordText(...)`（`:672`）与原始 URI 分走两路，**没有把 `URI：xxx` 喂给 decode**。
- `decodeUriPayload`（`corelogic/NfcLogic.ts:124-131`）已处理首字节前缀码（`URI_PREFIXES[code]`）；`0x55`（'U'）判据与 NDEF URI RTD 一致。
- 白名单外一律忽略：`corelogic/NdefShortcutLogic.ts:90-122` —— 非 `bit101://nfc/shortcut?` / 缺 `to` / `to` 空 / `to` 不在白名单 → `''`；`:119` `return isSupported(value) ? value : ''`。调用方 `:677-682` 只在非空时写 `shortcut`，否则 `shortcut=''` → `decideTap` 落到 ②/③ 分支。
- 白名单派生不手抄：`:47-60` 由 `NAV_MODULES`(6) + `SCHEDULE_TABS`(5) 派生（`shellNav.ts:41-58`），`score`/`ScorePage` 不在内（Q2）。
- 单测 C1/C2/C3/Q5：`tools/test-ndefshortcut.mjs:37-60,63-67`。今日实跑 PASS（75 条）。

## 6. 落点职责 — PASS

- `service/NfcTapService.ts` 的 import 块（`:24-40`）**无 `router`、无 `@kit.ArkUI`**；唯一出口 `:263-267` `AppStorage.setOrCreate<string>(storageKeyOf(out.kind), out.contentId)`。
- 唯一导航执行者 `pages/Index.ets`：`@StorageLink(STORAGE_NFC_TAP) @Watch('onNfcTap')`（`:73`）、`@StorageLink(STORAGE_NFC_STICKER) @Watch('onNfcSticker')`（`:77`）。
- 降级 try/catch 齐备：`onNfcTap`（`:175-189`）先判空 → 先清键（`:180`，防递归）→ 登录分支 `pushUrl(...).catch`（`:182-184`）；`applyContent`（`:209-221`）`router.getState()` 与 `router.back()` 整个包在 `try`（`:214-220`），`catch` 只 `warn`，**先切状态后弹回**，弹不回也不会抛。
- 贴纸「只显示不跳」：`onNfcSticker`（`:192-196`）只写日志；`nfcStickerBanner()`（`:269-290`）只有「前往」（`:224-231`）会调 `applyContent`，「忽略」（`:234-236`）只清键。
- 冷启动兜底：`aboutToAppear`（`:155-159`）在 `init()` 后补消费一次 `nfcTapTarget`（`@Watch` 不覆盖初始赋值）。

## 7. 设置卡 12 张 — **已裁决闭环**（原判 FAIL 低危，主理人裁决「代码不动、改 PRD 措辞」）

- 数量与守卫：`corelogic/SettingIndexCards.ts:38-98` 恰好 12 张；`tools/check-settings-split.mjs:128` 已由 `=== 11` 改 `=== 12`；实跑 `test-settings-split` PASS（589 条）。
- 唯一性：标题/副标题/路由三项均唯一（`check-settings-split.mjs:129-131`；NFC 副标题 `只读诊断与贴卡即用` 与 `PageEntriesPage.ets:85` 一致）。
- 路由已注册：`route: PAGE_NFC`（`:92`）→ `SearchNav.ts:65` `'pages/NfcPage'` → `main_pages.json:32` 已注册。
- **原发现（留档）**：PRD `N37-c` 当时写「**追加第 12 张卡**『NFC 校园卡』」，判据 B1 也写「看到**第 12 张卡**」。实际 NFC 卡在**第 11 位**（`SettingIndexCards.ts:89-93`），`关于` 才是第 12 张（`:94-98`）。数量/唯一性/注册全对，只有「第几张」的字面口径对不上。
- **裁决（主理人，本轮定稿）**：**代码不动**（NFC 保持第 11 位、`关于` 收尾第 12 位，符合「关于放最后」的 UI 惯例）；由 PM 改 PRD 三处措辞为「新增第 11 张、关于顺延第 12」。
  - 因此本条**不再要求工程师改源码**；验收 B1 时按「两入口同一个 NFC 页（标题/区块/状态一致）」判，不按"第几张"判。
  - `check-nfc5-device.py` 的 B1 断言本来就是「两入口同一页（标题/区块一致）」，脚本内**没有**「第 12 张」字面，故**零改动**（对齐要求「只改描述文字、不改断言逻辑」）。
  - 遗留提醒：等 PM 改完 PRD 后，`docs/nfc5-increment-prd.md` 的 `N37-c` 与 §4.2 `B1` 两处措辞需一致，否则下批读 PRD 的人还会按"第 12 张"找。


## 8. T03 只重排不重写 — PASS（含 2 条待核）

- 5 个读卡模式逐条在：`runProbe` `pages/NfcPage.ets:248`、`runFirstRound` `:289`、`runAuthGate` `:313`、`runDeep` `:336`、`runClassic` `:358`；模式分派链 `:218-233` 与既有语义一致（Classic 优先看 `r.classic`，其余看 `r.apdu`）。
- `lastProbedUid` 去重保留：`:91`（字段）、`:219-222`（`r.uid === this.lastProbedUid` 即 return）、`:201`（重新开始读卡时清空）。
- `shownDeepLines()` 保留：`:519-530`（`hasDumpData` 过滤），标题 `显示 M/N 条` 在 `:985`。
- 「复制诊断文本」已从 `if (deepMode)` 提出：`:789-804` 由 `canCopy()`（`:488-491`，UID/快速读/基础轮/深度/Classic/认证门任一有内容即为真）控制，**与 `deepMode` 无关**；N31-R-2 折叠也扩到 `probeLines`（`:505-516` + 文案 `:903-906`）；N31-R-3 Classic 汇总 `:1017-1025`。
- 学号防抖与三重兜底：`:118-122`（300ms 尾触发）、`:761-763`（`onBlur` flush）、`:560`（`aboutToDisappear` 无条件 flush）。
- 5 区块顺序与序号：`marker: '1'..'5'`（`:665,685,726,742,1060`），标题 `①②③④⑤` 顺序正确。
- **待核 8-1**：④ 区块的学号输入框与 5 个模式按钮整块包在 `if (this.cap === 'enabled')`（`:752-780`）里，无 NFC 时 ④ 只剩标题 + 一行灰字说明（`:746-751`）。B3 字面要求「④⑤ 依然渲染（不消失）」——**区块标题确实渲染了**，但「5 个模式」在无 NFC 机型上完全不可见。请主理人确认 B3 口径：若要求「模式按钮也灰态可见」，需把 `:752` 的 `if` 降级为逐控件 `.enabled(false)`。
- **待核 8-2**：⑤ 区块「上次读到的贴纸指向」与 Index 提示条**共用同一个 AppStorage 键**（`NfcPage.ets:61` `@StorageLink(STORAGE_NFC_STICKER)`、`:538-540` `stickerIdOf()`；`Index.ets:229/235` 清键）。用户在 Index 点「前往/忽略」后，⑤ 区块会退回空态。属设计内取舍（arch §8.2 接受该限制），但**真机 C4 验收时请先看 ⑤ 再点提示条**，否则会被误判成"没读到贴纸"。

## 9. 红线栅栏 — PASS（逐命令 + 计数）

全部在 `entry/src/main/ets` 下执行，`code` 列为**剔除注释行后**的命中数（红线词大量出现在「不做 X」的说明注释里，判据是代码里不存在）：

| 红线 | 命令 | 原始命中 | 代码命中 |
|---|---|---|---|
| R-1/R-2 写 NDEF | `grep -rn "writeNdef\|writeNdefMessage\|NdefFormatable\.format\|pendingWrite" entry/src/main/ets \| wc -l` | 0 | 0 |
| R-7 `0x82` | `grep -rn "0x82" entry/src/main/ets \| wc -l` | 1（`corelogic/CardProbeLogic.ts:208` 仅注释） | **0** |
| R-3 HCE | `grep -rn "cardEmulation\|startHce\|HostApdu" entry/src/main/ets \| wc -l` | 0 | 0 |
| R-11 后台任务 | `grep -rn "requestSuspendDelay\|backgroundTaskManager" entry/src/main/ets/service/NfcTapService.ts \| wc -l` | 0 | 0 |
| N35-R-2 凭据三词 | `grep -rn "password\|token\|cookie" entry/src/main/ets/data/NfcTapStore.ts \| wc -l` | 0 | 0 |
| 写方向 `encode` | `grep -rn "encode" entry/src/main/ets/corelogic/NdefShortcutLogic.ts \| wc -l` | 0 | 0 |

补充：`EXTERNAL AUTHENTICATE` 字样全仓 7 处，**全部是注释/面向用户的说明文案**（`AuthGateLogic.ts:11,70`、`DeepScanLogic.ts:13`、`CardProbeLogic.ts:208`、`NfcPage.ets:311,979`、`NfcService.ts:477`），无一处构造/发送；`0x82` 唯一的 1 处也是注释。⑤ 区块无写按钮（`NfcStickerSection.ets:74` 只写「不写贴纸、不格式化贴纸」）。

## 10. ArkTS 铁律 — PASS（含 1 条既有例外）

- `corelogic/` 零 `@kit`/`@ohos` **真 import**：`grep -rnE "^import .*(@kit|@ohos)|from '(@kit|@ohos)" entry/src/main/ets/corelogic/ | wc -l` = **0**（目录内另有 `@kit.` 字样，全部在注释里：`ClassicScanLogic.ts:18`、`NfcModels.ts:4`、`Redact.ts:2` 等）。本批三个新 corelogic 文件 0 命中。
- `build()` 内无 `const`/`let`：按花括号配对提取 `build()` 体逐行扫，`NfcPage.ets`（20343 字符）/`Index.ets`（3095）/`NfcTapSection.ets`（2443）/`NfcStickerSection.ets`（918）/`NfcSectionTitle.ets`（898）**全部 0 命中**。
- 无 `Object.assign` + 动态 `Record`：本批新/改文件命中 1 处，且是 `NfcTapLogic.ts:176` 的**注释**（「逐字段构造（禁 Object.assign…）」）；结构体一律逐字段构造（`:177-180`、`NfcTapStore.ts:41`、`NfcService.ts:116-119`）。
- `Toggle` 用法正确：`components/nfc/NfcTapSection.ets:95-100` `Toggle({ type: ToggleType.Switch, isOn: this.tapOn }).enabled(...).onChange((isOn: boolean) => …)`；全仓新增文件无 `Switch(` / `TextField(`（0 命中）。
- `.align(Alignment.Top)` 挂在 `Scroll` 自身：`NfcPage.ets:1076-1077`（`Scroll(){…}.layoutWeight(1).align(Alignment.Top)`）。
- 组件文件不引 `tag`：`grep -rn "@kit\.\|@ohos\." entry/src/main/ets/components/nfc/` = 0。`NfcPage.ets` 保留的 5 处 `import('@kit.ConnectivityKit').tag.TagInfo`（`:248,289,313,336,358`）属**类型位置**，与 ARCH §1.2 的既有豁免一致。

---

## 问题清单（按危害排序）

> 汇总：**未闭环的静态缺陷 0 条**。
> - P0-1（`test-nfctapwire` 红）已在审查期间由工程师修好 → 112 条 PASS（留档备查）；
> - P1-1（设置卡「第几张」措辞）由主理人裁决「代码不动、改 PRD 措辞」→ 闭环；
> - 另有 5 条待核（需一句话确认，见下），均不阻断。

### P0-1（**已闭环**，留档）`test-nfctapwire` 曾是红的

- 审查开始时的现象：`node --experimental-transform-types tools/test-nfctapwire.mjs` → **退出码 1**
  ```
  AssertionError [ERR_ASSERTION]: NfcTapService 代码零 @kit 依赖（ConnectivityKit 只在 NfcService）
    at tools/test-nfctapwire.mjs:82
  ```
- 成因：旧守卫断言 `codeOnly(tap).indexOf('@kit.') < 0`，而 `service/NfcTapService.ts:212` 有
  `private static handleTag(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo, r: NfcScanResult)` ——
  **类型位置**的内联导入（不产生运行时依赖），被字符串扫描当成了值依赖。
- 危害（当时）：`tools/run-tests.sh:30` 已登记 `test-nfctapwire`，整条 `run-tests.sh` 会红；
  工程师当时的 `evidence/nfc5-20261211/full-tests.log` 还没跑到这一套（"假绿"风险）。
- **现状（已复核）**：工程师已修，采用「只查值导入」的口径 ——
  `tools/test-nfctapwire.mjs:85` `!/^import[^;\n]*from '@kit\./m.test(...)`、
  `:86` 显式断言 `import('@kit.ConnectivityKit').tag.TagInfo` 只走内联类型位置。
  现在 `test-nfctapwire` **112 条 PASS / 退出码 0**。
- 遗留口径提醒（不影响结论，但验的时候要知道）：分层铁律现在是
  **「`@kit` 值导入 = 0，类型位置引用豁免」**，`NfcPage.ets:248/289/313/336/358` 与
  `NfcTapService.ts:212` 属同一豁免类。后续若有人按旧措辞"`@kit` 命中数=0"去 grep，
  会看到 5+1 处**类型位置**命中，别误判成破分层（值导入仍是 0）。
- 更干净的替代方案（可留到下次重构，非必须）：tap 回调根本不需要 `TagInfo`
  （`handleTag` 只用 `r`）。把 `NfcService.startTap` 改成 `startTap(onTap: (r: NfcScanResult) => void)`，
  这个内联类型导入与形参对齐隐患（`NfcTapService.ts:206-211` 提到的 10505001）会一起消失。

### P1-1（已裁决闭环）设置卡位置

原发现：NFC 卡是第 11 张、「关于」是第 12 张，与当时 PRD `N37-c` / 判据 B1 的「第 12 张」字面不一致。
**裁决（主理人）**：代码不动（`关于` 收尾符合 UI 惯例），由 PM 改 PRD 三处措辞为「新增第 11 张、关于顺延第 12」。
→ 本条**不再要求工程师改源码**；B1 验收按「两入口同一个 NFC 页」判。详见第 7 条。

### 待核清单（需主理人/工程师一句话确认，不影响本轮静态结论）

1. **B3 口径**：无 NFC 时 ④ 只渲染标题+灰字，学号框与 5 个模式按钮整块隐藏（`NfcPage.ets:752-780`）。要不要改成就地灰态？
2. **⑤ 与提示条共用键**：Index 点「前往/忽略」清 `ui_nfc_sticker` 后，⑤ 退回空态（`NfcPage.ets:61` / `Index.ets:229,235`）。**真机 C4 验收顺序：先看 ⑤ 区块，再点 Index 提示条**（已按主理人要求写进脚本说明与本案）。
3. **A1「置灰」的视觉强度**：`NfcTapSection.ets:96` 只用 `.enabled(false)` 禁点击，未加 `.opacity()`/灰字；文字上「已关闭」+「先贴一次卡」指引 + `stateAttention` 提示都在（`:88-111`），但**视觉上是否"看起来灰"**只能真机看。
4. **A2/A4 的隐性依赖**：`Index` 被子页覆盖时 `@StorageLink + @Watch` 是否仍触发（ARCH §8.4 自认未定）。静态不可判，`check-nfc5-device.py` 的 A2/A4 已把它列为必须留证的场景。
5. **`Debounce` 无单测**：ARCH 说它「纯逻辑、可单测」，本批没有 `tools/test-debounce.mjs`；E2 只能真机验。主理人已记下，**留作下批**，本轮不强求。

---

## 附：本轮实际执行过的验证命令（可复现）

```bash
# 新增/受影响单测（逐套跑，取退出码）—— 复核后全绿
node --experimental-transform-types tools/test-nfctap.mjs          # exit 0, pass=78
node --experimental-transform-types tools/test-ndefshortcut.mjs    # exit 0, pass=75
node --experimental-transform-types tools/test-nfctapwire.mjs      # exit 0, pass=112（审查开始时为 exit 1）
node --experimental-transform-types tools/check-settings-split.mjs # exit 0, pass=589
node --experimental-transform-types tools/test-nfc.mjs / test-nfcwire / test-nfcdump / test-savedcard / test-uiconventions  # 全 exit 0

# 红线栅栏 / 铁律（计数见第 9、10 条）
grep -rn "writeNdef\|writeNdefMessage\|NdefFormatable\.format\|pendingWrite" entry/src/main/ets | wc -l
grep -rn "0x82" entry/src/main/ets | wc -l
grep -rn "cardEmulation\|startHce\|HostApdu" entry/src/main/ets | wc -l
grep -rnE "^import .*(@kit|@ohos)|from '(@kit|@ohos)" entry/src/main/ets/corelogic/ | wc -l
```

真机判据骨架与自证见同目录：
- `check-nfc5-device.py`：**32 条**判据（A1–A9 / B1–B6 / C1–C7 / D1–D6 / E1–E4，超派单点名的 A1–A8/B1–B4/C1–C6），
  无证据 → 全 PENDING + `EXIT=2`（**没验绝不写 PASS**），`--red <判据号>` 可反转单条自证可证伪；
- `check-nfc5-device-selftest.log`：mock 证据 dry-run（无证据 PENDING/EXIT=2、mock 全绿/EXIT=0、
  `--red A1` 恰好 1 FAIL、5 个真实破坏证据的反例各命中 1 条、清理后 `git status` 无残留）——
  mock 全程放在**仓库外** `F:/tmp/nfc5-mock-evidence` 并已删除。

本轮**未做真机采集**（设备非最终包），脚本对真机证据的要求是"缺就 PENDING"，不能顶替采集。
