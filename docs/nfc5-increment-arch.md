# NFC 域剩余 5 项 —— 增量架构设计与任务分解

> 性质：**增量设计**。只覆盖 N36 / N37 / N09 / N31-R / N35-R，不重述已完成项（N01–N35）。
> 上游：`docs/nfc5-increment-prd.md`（定稿 PRD）、`docs/parity-gap/05-nfc.md`（v1.x 审计与进度）。
> 基线：`BIT101-harmony` main @ `12d9de6`（alpha.71）。本文件**不含实现代码**，也不改源码。
> 语言：中文。每条设计都写成「工程师照着就能写、照着就能验」的粒度。
>
> ⚠️ 与派单格式的一处偏差（有意为之）：图文件按批次命名 `docs/nfc5-class-diagram.mermaid` /
> `docs/nfc5-sequence-diagram.mermaid`，不占用通用名 `docs/class-diagram.mermaid`。
> 理由：本仓库后续还有其它域批次，通用名会被下一批覆盖，图与设计文档就对不上了。

---

## 0. 结论摘要（先看这 8 行）

1. 真正的新增能力集中在**三条**：`NfcTapLogic`（纯判据）、`NfcTapService`（监听裁决）、`NdefShortcutLogic`（贴纸解析）。
2. **最大的技术风险不是 NFC，是 readerMode 的「单注册」约束**：现有 `NfcService.running`（`NfcService.ts:100`、`:133`）只做布尔幂等，**没有 owner 概念**——页面在 tap 已注册时调 `start()` 会拿到 `true` 却一个回调都收不到（静默假成功）。必须先给 `NfcService` 加 **owner 互斥**，否则 A5/A7 一定失败，且现象极难排查。
3. 页面重组**不新建第二个 NFC 路由**：`pages/NfcPage` 仍是唯一 `@Entry`，只把 805 行的顺序内容重排为 5 区块，并把 ③⑤ 两个区块抽成两个哑组件（纯入参 + 回调）。
4. 落点执行**全部留在 UI 层**：`NfcTapService` 只「算结论 + 写 AppStorage」，`Index.ets` 用 `@StorageLink + @Watch` 消费并执行 router 动作。service 里不 import router（可测、无 UI 依赖）。
5. 贴纸（N09）**只做读方向**，且必须用**原始 payload** 解 URI（`ndefRecordText` 的 `URI：xxx` 展示串永远匹配不上，PRD N09-c 已点明），所以 `NfcService.readTag` 要**新增** `uris` / `shortcut` 两个字段。
6. 「忘掉这张卡」与开关的边界靠**键名命名空间**：名片 `card_*`、贴卡即用 `nfc_tap_*`；`forgetCard()` 逐键删 `card_*`，永不 touch `nfc_tap_*`。
7. 本批**零新增第三方依赖**，零新增页面路由（`pages/NfcPage` 已在 `main_pages.json`）。
8. 5 个任务、约 4.0 人天；依赖链 `T01→T02→{T03,T04}`、`T03→T05`。

---

## 1. 实现方案与分层

### 1.1 三个技术难点与对策

| # | 难点 | 为什么难 | 对策（本设计的选择） |
|---|---|---|---|
| D1 | **readerMode 只有一个注册位** | 鸿蒙 `tag.on('readerMode', elementName, …)` 同 elementName 重复注册报 3100202，且**后注册顶掉先注册、任一方 `off` 会一起关掉**（`NfcService.ts:8-11` 已记录；Android `NfcTapWatcher.kt` 头部注释是同一个坑）。现有 `running` 布尔不足以表达「谁占着」 | 给 `NfcService` 加 **owner 三态**（`'none' \| 'page' \| 'tap'`）：`startPage` 可抢占、`startTap` 不可抢占页面、`stop(by)` 只有 owner 匹配才真停。裁决函数下沉为纯函数 `NfcTapLogic.tapAction()`，可用 Node 单测钉住「谁该开谁该关」 |
| D2 | **贴纸载荷要用原始 payload** | `ndefRecordText()`（`NfcLogic.ts:148-160`）产出的是展示串 `URI：bit101://…`；URI 记录的 payload 首字节是**前缀码**（`decodeUriPayload`，`NfcLogic.ts:124-131` 已处理）。拿展示串去 `decode` 永远不匹配，且编译不报错 | `NfcService.readTag` 在拼展示串的同时，**额外**对 `tnf===1 && rtdType[0]===0x55` 的记录调 `decodeUriPayload(payload)` 得到原始 URI，再喂 `NdefShortcutLogic.decode()`，结果放进新字段 `shortcut` |
| D3 | **贴卡即用是常驻监听，不能吵** | 贴公交卡/门禁卡/别人的卡都必须**零反应**（A3）。任何 toast/震动都变骚扰；反过来「命中却不动」也查不出来 | 判据全纯函数（`decideTap`），四种结果 `ignore / sticker / content / login` 各自有明确出口；`ignore` 分支只写日志不写任何 UI 状态 |

### 1.2 分层与依赖方向（本批新增代码必须遵守）

```
pages/*.ets            只 UI：不读 Prefs、不算判据、不碰 @kit.ConnectivityKit 之外的 IO
   │  只能 import ↓
components/nfc/*.ets   哑组件：纯入参 + 回调，自持零业务状态
   │
service/NfcTapService.ts   只编排：读设置/读名片 → 调纯判据 → 启停监听 → 写 AppStorage
service/NfcService.ts      唯一碰 @kit.ConnectivityKit 的地方（既有铁律，不破）
   │
data/NfcTapStore.ts    只读写 Prefs（键前缀 nfc_tap_*）
   │
corelogic/NfcTapLogic.ts、NdefShortcutLogic.ts、Debounce.ts
                       纯逻辑，**零 @kit 依赖**，Node 直接 import 断言
```

红线（评审可直接判红）：
- `corelogic/NfcTapLogic.ts`、`corelogic/NdefShortcutLogic.ts`、`corelogic/Debounce.ts` 里出现任何 `@kit.` / `import ... from '@ohos.*'` ⇒ 拆红。
- `pages/NfcPage.ets` 直接 `import { tag } from '@kit.ConnectivityKit'` ⇒ **保持现状**（既有写法是 `import('@kit.ConnectivityKit').tag.TagInfo` 内联类型，属类型位置，可接受）；新增的组件文件**一律不许**引入 `tag`。
- `service/NfcTapService.ts` 不许 `import { router }`（router 只在页面层）。

### 1.3 架构模式

- 沿用既有 **纯逻辑内核 + 薄胶水层 + 哑视图** 三层（与 `SavedCardLogic`/`SavedCardStore`/`NfcPage` 同一套路），不引入任何新框架、不引入状态管理库。
- 「贴卡即用」的运行时本质是一个 **三输入状态机**：`foreground × pageActive × (enabled ∧ hasSavedCard ∧ capability)` → `start/stop/none`。状态机做成**纯函数**放在 corelogic，服务只持有三个布尔并调用它。

---

## 2. 文件清单

### 2.1 新增（11 个）

| # | 相对路径 | 作用 |
|---|---|---|
| 1 | `entry/src/main/ets/corelogic/NfcTapLogic.ts` | 贴卡判据纯逻辑：`normalizeUid` / `isMyCard` / `isLoggedIn` / `target` / `tapAction` / `decideTap` + 四个 `AppStorage`/哨兵常量 |
| 2 | `entry/src/main/ets/corelogic/NdefShortcutLogic.ts` | 贴纸载荷解析 + 白名单（派生自 `shellNav`）+ `labelOf` |
| 3 | `entry/src/main/ets/corelogic/Debounce.ts` | N35-R-1 尾触发防抖（`push/flush/cancel`），纯逻辑、可单测 |
| 4 | `entry/src/main/ets/data/NfcTapStore.ts` | `nfc_tap_enabled` / `nfc_tap_target` 读写（独立键命名空间） |
| 5 | `entry/src/main/ets/service/NfcTapService.ts` | 监听裁决与生命周期接线；只算结论 + 写 `AppStorage` |
| 6 | `entry/src/main/ets/components/nfc/NfcSectionTitle.ets` | 5 区块统一标题（序号 + 标题 + 一句说明） |
| 7 | `entry/src/main/ets/components/nfc/NfcTapSection.ets` | ③「贴卡即用」区块：开关（置灰逻辑）/ 目标页 chips / 风险文案，**哑组件** |
| 8 | `entry/src/main/ets/components/nfc/NfcStickerSection.ets` | ⑤「贴纸快捷」区块：目标名 + 「仅前台可用」+ 无写入口说明，**哑组件** |
| 9 | `tools/test-nfctap.mjs` | `NfcTapLogic` 全分支 + `NfcTapStore` 静态守卫（键前缀/无凭据字段/忘卡不删开关） |
| 10 | `tools/test-ndefshortcut.mjs` | `decode` 逐条反例 + **白名单漂移守卫**（C3）+ `encode` 不存在（写方向为零） |
| 11 | `tools/test-nfctapwire.mjs` | `NfcService`/`NfcTapService` 源码级守卫：owner 互斥存在、tap 路径不跑 APDU、`writeNdef\|NdefFormatable.format\|pendingWrite` 命中数 = 0 |

### 2.2 修改（8 个）

| # | 相对路径 | 改动要点 |
|---|---|---|
| 12 | `entry/src/main/ets/service/NfcService.ts` | 加 `owner` 三态 + `startTap()` + `stop(by)`；`NfcScanResult` 增 `uris: string[]`、`shortcut: string`；`emptyResult()` 同步；`readTag` 补原始 URI 解析 |
| 13 | `entry/src/main/ets/pages/NfcPage.ets` | 5 区块重组（N37）；③⑤ 挂哑组件；进/离页 `setPageActive`；复制入口提到 ④ 区块级（N31-R-1）；折叠扩到快速读流水（N31-R-2）；Classic 汇总行（N31-R-3）；学号防抖（N35-R-1） |
| 14 | `entry/src/main/ets/pages/Index.ets` | `NfcTapService.init()`（`aboutToAppear`）；两个 `@StorageLink+@Watch` 消费落点；贴纸提示条（banner）UI |
| 15 | `entry/src/main/ets/corelogic/SettingIndexCards.ts` | 追加第 12 张卡「NFC 校园卡 / 只读诊断与贴卡即用」，route = `PAGE_NFC` |
| 16 | `entry/src/main/ets/pages/PageEntriesPage.ets` | 副标题「只读诊断」→「只读诊断与贴卡即用」，`accessibilityText` 同步 |
| 17 | `entry/src/main/ets/corelogic/NfcDump.ts` | `DumpInput` 增 `cardKindLabel`/`shortcut`/`uris`/`dualInterface`；新增 `hasProbeData(line)`、`classicSummaryText(lines)` |
| 18 | `entry/src/main/ets/data/SavedCardStore.ts` | **仅头注释**：明文化存储边界（学号存明文偏好不是凭据；`card_*` 与 `nfc_tap_*` 互不影响）—— N35-R-2 |
| 19 | `tools/check-settings-split.mjs` | G-1 `SETTING_CARDS.length === 11` → `=== 12`（不改则本批提交后该守卫必红） |
| 20 | `tools/run-tests.sh` | `suites` 追加 `test-nfctap test-ndefshortcut test-nfctapwire` |
| 21 | `docs/nfc5-class-diagram.mermaid`、`docs/nfc5-sequence-diagram.mermaid` | 图文件（与本文件第 3、4 节同源） |

> 共 21 个文件（11 新增 + 8 修改 + 2 图）。**没有**新建页面路由、没有改 `main_pages.json`（`pages/NfcPage` 已注册，见 `main_pages.json` 第 30 项）。

---

## 3. 数据结构与接口

### 3.1 类图

```mermaid
classDiagram
    direction TB

    class NfcTapLogic {
        <<pure, no @kit>>
        +TAP_DEFAULT_CONTENT: string = "schedule"
        +TAP_LOGIN_MARK: string = "@login"
        +STORAGE_NFC_TAP: string = "ui_nfc_tap"
        +STORAGE_NFC_STICKER: string = "ui_nfc_sticker"
        +normalizeUid(raw: string|null) string
        +isMyCard(savedUid: string|null, tagUid: string|null) boolean
        +target(chosenContentId: string, loggedIn: boolean) string
        +isLoggedIn(s: LoginSnapshot) boolean
        +tapAction(c: TapConditions, running: boolean) TapAction
        +decideTap(input: TapDecisionInput) TapOutcome
        +storageKeyOf(kind: TapOutcomeKind) string
    }

    class NdefShortcutLogic {
        <<pure, no @kit>>
        +SHORTCUT_PREFIX: string = "bit101://nfc/shortcut?"
        +SHORTCUT_PARAM: string = "to"
        +targets() ShortcutTarget[]
        +whitelist() string[]
        +isSupported(contentId: string) boolean
        +decode(payload: string) string
        +labelOf(contentId: string) string
    }

    class Debounce {
        <<pure>>
        +createDebouncer(delayMs: number, run: (v: string)=>void) Debouncer
    }

    class NfcTapStore {
        <<data, Prefs only>>
        -KEY_TAP_ENABLED: string = "nfc_tap_enabled"
        -KEY_TAP_TARGET: string = "nfc_tap_target"
        +loadTapSettings() NfcTapSettings
        +saveTapEnabled(v: boolean) void
        +saveTapTarget(v: string) void
    }

    class NfcTapService {
        <<service, orchestration>>
        -inited: boolean
        -foreground: boolean
        -pageActive: boolean
        -enabled: boolean
        -target: string
        +init() void
        +refresh() Promise~void~
        +setPageActive(active: boolean) void
        +setEnabled(v: boolean) Promise~void~
        +setTarget(id: string) Promise~void~
        +loadSettings() Promise~NfcTapSettings~
        +debugState() TapRuntimeState
        -sync() Promise~void~
        -handleTag(tagInfo: TagInfo, r: NfcScanResult) void
        -publish(outcome: TapOutcome) void
    }

    class NfcService {
        <<service, only @kit.ConnectivityKit>>
        -running: boolean
        -owner: NfcReaderOwner
        +capability() NfcCapability
        +startPage(onResult, onCard?) boolean
        +startTap(onTap, onCard?) boolean
        +stop(by: NfcStopScope) void
        +currentOwner() NfcReaderOwner
        +probeApdu(...) NfcProbeResult
        +readTag(tagInfo) NfcScanResult
    }

    class NfcScanResult {
        +uid: string
        +techs: string
        +apdu: boolean
        +classic: boolean
        +ndef: string[]
        +ndefError: string
        +uris: string[]
        +shortcut: string
    }

    class TapConditions {
        +foreground: boolean
        +pageActive: boolean
        +enabled: boolean
        +hasSavedCard: boolean
        +capability: NfcCapability
    }

    class TapDecisionInput {
        +shortcut: string
        +savedUid: string|null
        +tagUid: string
        +loggedIn: boolean
        +chosenTarget: string
    }

    class TapOutcome {
        +kind: TapOutcomeKind
        +contentId: string
        +label: string
    }

    class SavedCard {
        +name: string|null
        +studentId: string|null
        +sidConfirmed: boolean
        +cardNo: string|null
        +uid: string|null
        +savedAt: number
    }

    class NfcPage {
        <<@Entry page, 5 sections>>
        -cap: NfcCapability
        -savedCard: SavedCard
        -tapEnabled: boolean
        -tapTarget: string
        -showAllProbe: boolean
        -studentIdInput: string
        +aboutToAppear()
        +aboutToDisappear()
        +shownProbeLines() ProbeLine[]
        +shownDeepLines() DumpLine[]
        +copyDump() void
    }

    class Index {
        <<@Entry shell>>
        -tapTarget: string
        -stickerHint: string
        +onNfcTap() void
        +onNfcSticker() void
        +aboutToAppear()
    }

    class AppForegroundState {
        +isForeground() boolean
        +onChange(cb) ()=>void
    }

    NfcTapService ..> NfcTapLogic : 判据
    NfcTapService ..> NfcTapStore : 读写设置
    NfcTapService ..> NfcService : startTap/stop
    NfcTapService ..> SavedCardStore : loadCard()
    NfcTapService ..> AppForegroundState : onChange
    NfcService ..> NfcLogic : decodeUriPayload
    NfcService ..> NdefShortcutLogic : decode
    NfcService ..> NfcScanResult : 产出
    NfcTapLogic ..> shellNav : isKnownTab/isKnownModule
    NfcTapLogic ..> WidgetDeepLink : sanitizeContentId
    NdefShortcutLogic ..> shellNav : NAV_MODULES/SCHEDULE_TABS/moduleFullName
    NfcPage ..> NfcTapService : setPageActive/setEnabled/setTarget
    NfcPage ..> NdefShortcutLogic : labelOf
    Index ..> NfcTapService : init()
    Index ..> NfcTapLogic : STORAGE_NFC_TAP/STORAGE_NFC_STICKER
    Index ..> shellNav : shellStateOf
```

### 3.2 关键接口（签名级，逐字段可核）

#### 3.2.1 `corelogic/NfcTapLogic.ts`（新增，纯逻辑）

```ts
/** 未选目标页时的默认落点（= shellNav.DEFAULT_MODULE，不另抄一份）。 */
export const TAP_DEFAULT_CONTENT: string = 'schedule';
/** AppStorage 里代表「该去登录页」的哨兵：不可能是任何 contentId（以 @ 开头）。 */
export const TAP_LOGIN_MARK: string = '@login';
/** 贴卡命中落地内容 id（Index 消费后立即清空）。 */
export const STORAGE_NFC_TAP: string = 'ui_nfc_tap';
/** 贴纸命中目标内容 id（Index 显示提示条，不自动跳）。 */
export const STORAGE_NFC_STICKER: string = 'ui_nfc_sticker';

/** 只留字母数字并大写：'77 75 F0 7B' / '77:75:F0:7B' / '7775f07b' → '7775F07B'。 */
export function normalizeUid(raw: string | null): string;

/** 贴上来的是不是我存过的那张卡。任一侧归一化后为空 ⇒ false（不「默契放行」）。 */
export function isMyCard(savedUid: string | null, tagUid: string | null): boolean;

/**
 * 贴卡后该去哪：未登录 → TAP_LOGIN_MARK；已登录 → 白名单内的所选，脏值/未选 → 'schedule'。
 * ⚠️ 白名单校验必须走 WidgetDeepLink.sanitizeContentId（版本升级删掉旧 route 时不跳错页）。
 */
export function target(chosenContentId: string, loggedIn: boolean): string;

/** SessionStore.snapshot() 的子集（只取判登录用得到的三个字段）。 */
export interface LoginSnapshot {
  hasToken: boolean;
  hasSchoolCookies: boolean;
  studentId: string;
}
/** 与 SessionStore.accountCardLabel 同一口径：有教务会话且有学号 ⇒ 已登录。 */
export function isLoggedIn(s: LoginSnapshot): boolean;

/** 状态机输入三态。 */
export interface TapConditions {
  foreground: boolean;
  pageActive: boolean;
  enabled: boolean;
  hasSavedCard: boolean;
  capability: NfcCapability;
}
/** 状态机输出：'start' 开监听 / 'stop' 关监听 / 'none' 维持现状。 */
export type TapAction = 'start' | 'stop' | 'none';

/**
 * 该开还是该关。
 * want = foreground ∧ ¬pageActive ∧ enabled ∧ hasSavedCard ∧ capability==='enabled'
 * want ∧ ¬running → 'start'；¬want ∧ running → 'stop'；其余 → 'none'。
 */
export function tapAction(c: TapConditions, running: boolean): TapAction;

export type TapOutcomeKind = 'ignore' | 'sticker' | 'content' | 'login';
export interface TapOutcome {
  kind: TapOutcomeKind;
  /** 'content'/'sticker' 时为白名单内 contentId；'login' 时为 TAP_LOGIN_MARK；'ignore' 为 ''。 */
  contentId: string;
  /** 人话目标名；'ignore' 为空串。 */
  label: string;
}
export interface TapDecisionInput {
  /** NfcService.readTag 解析出的贴纸目标；'' 表示不是我们的贴纸。 */
  shortcut: string;
  savedUid: string | null;
  tagUid: string;
  /** 贴卡**那一刻**的登录态（不是 init 时的快照）。 */
  loggedIn: boolean;
  /** NfcTapStore 里用户选的目标页；'' = 未选。 */
  chosenTarget: string;
}

/**
 * 一次贴卡的结论。**判定顺序固定**：贴纸 → 我的卡 → 忽略。
 * 一次贴卡只会走一条路（Q4「两者不能同时生效」）。
 */
export function decideTap(input: TapDecisionInput): TapOutcome;

/** 该结论写哪个 AppStorage 键：'sticker' → STORAGE_NFC_STICKER，其余 → STORAGE_NFC_TAP。 */
export function storageKeyOf(kind: TapOutcomeKind): string;
```

`decideTap` 真值表（工程师照此写 `if`，单测逐行覆盖）：

| # | shortcut | isMyCard(saved,tag) | loggedIn | kind | contentId | label |
|---|---|---|---|---|---|---|
| 1 | 非空 | — | — | `sticker` | shortcut | `NdefShortcutLogic.labelOf(shortcut)` |
| 2 | `''` | true | true | `content` | `target(chosen,true)` | `labelOf(...)` |
| 3 | `''` | true | false | `login` | `'@login'` | `''` |
| 4 | `''` | false | — | `ignore` | `''` | `''` |
| 5 | `''` | savedUid=`null` | — | `ignore` | `''` | `''` |
| 6 | `''` | true | true, chosen=`'admin'`(脏) | `content` | `'schedule'` | `labelOf('schedule')` |

#### 3.2.2 `corelogic/NdefShortcutLogic.ts`（新增，纯逻辑，**只读方向**）

```ts
export const SHORTCUT_SCHEME: string = 'bit101';
export const SHORTCUT_PREFIX: string = 'bit101://nfc/shortcut?';
export const SHORTCUT_PARAM: string = 'to';

export interface ShortcutTarget {
  contentId: string;
  /** 人话目标名（页签用 SCHEDULE_TABS.label，模块用 shellNav.moduleFullName） */
  label: string;
}

/** 白名单：NAV_MODULES(6) + SCHEDULE_TABS(5) = 11 项，**派生**、不手抄（N09-b）。 */
export function targets(): ShortcutTarget[];
/** targets().map(t => t.contentId)，仅供漂移守卫单测比对（C3）。 */
export function whitelist(): string[];
export function isSupported(contentId: string): boolean;

/**
 * 载荷 → contentId。以下任一情况返回 ''（不是 null：ArkTS 侧少一层可空判断）：
 * 不是 bit101 scheme / 不是 /nfc/shortcut / 缺 to / to 为空 / to 不在白名单。
 * Q5：忽略其它参数（'?v=2&to=schedule' 与 '?to=schedule&v=2' 都认）。
 */
export function decode(payload: string): string;

/** contentId → 人话名（'schedule'→'课表'、'seat'→'座位'、'ddl'→'DDL'）；未知 → ''。 */
export function labelOf(contentId: string): string;
```

> ⚠️ 本文件**不得**存在 `encode()`。Android 有 `encode`（写贴纸用），鸿蒙写方向是红线（R-2）。
> 若将来有人手滑补上 `encode`，`tools/test-ndefshortcut.mjs` 的静态守卫会红。

#### 3.2.3 `data/NfcTapStore.ts`（新增，只读写）

```ts
export interface NfcTapSettings {
  /** 默认 false：常驻监听是耗电行为，不经用户同意不默认开（N36-b）。 */
  enabled: boolean;
  /** 用户选的目标页 contentId；'' = 未选（由 NfcTapLogic.target 退回 schedule）。 */
  target: string;
}

export async function loadTapSettings(): Promise<NfcTapSettings>;
export async function saveTapEnabled(value: boolean): Promise<void>;
export async function saveTapTarget(value: string): Promise<void>;
```

**键命名与「忘掉卡」边界（冻结契约，改动即红）**

| 键 | 值类型 | 归属 | `forgetCard()` 是否删 | 说明 |
|---|---|---|---|---|
| `card_name` / `card_student_id` / `card_sid_confirmed` / `card_card_no` / `card_uid` / `card_saved_at` | string/bool/number | `data/SavedCardStore.ts:11-16` | **删** | 名片六键（既有） |
| `card_student_input` | string | `SavedCardStore.ts:18` | **不删** | 学号输入框（既有口径，E3/B5） |
| `nfc_tap_enabled` | bool | 本文件 | **不删** | 「忘掉卡」只应清名片；顺手清开关 = 用户莫名失去设置 |
| `nfc_tap_target` | string | 本文件 | **不删** | 同上 |

- 为什么用**键前缀**而不是像 Android `NfcTapStore.kt:14` 那样单开 prefs 文件：鸿蒙 `Prefs`（`data/Prefs.ts:18`）是**单库 `bit101_prefs`**，没有多库参数；而 `forgetCard()`（`SavedCardStore.ts:57-64`）是**逐键 remove**、不是 `clear()`，所以「误删开关」这个 Android 需要防的坑在这里天然不存在。**结论：前缀 + 逐键删已足够，不改 `Prefs` 的库结构**（改库结构会动全仓 40+ 个 store，风险与本收益不成比例）。
- 静态守卫（`test-nfctap.mjs`）：① 两键都含 `nfc_tap_` 前缀；② `NfcTapStore.ts` 内 `password|token|cookie` 命中数 = 0；③ `SavedCardStore.forgetCard()` 函数体内出现 `KEY_TAP` / `nfc_tap` ⇒ 红。

#### 3.2.4 `service/NfcService.ts`（修改：owner 互斥 + 贴纸原 payload）

```ts
/** 谁占着唯一的 readerMode 注册位。 */
export type NfcReaderOwner = 'none' | 'page' | 'tap';
/** stop 的作用域：'page'/'tap' 只停自己，'all' 强制停（仅能力失效时用）。 */
export type NfcStopScope = 'page' | 'tap' | 'all';

export interface NfcScanResult {
  uid: string; techs: string; apdu: boolean; classic: boolean;
  ndef: string[];       // 展示串（既有，N37-d 不许删）
  ndefError: string;    // 既有
  uris: string[];       // 新增：NDEF URI 记录解出的**原始 URI**（诊断/导出用）
  shortcut: string;     // 新增：首个命中白名单的 contentId；'' = 不是我们的贴纸
}

class NfcService {
  static currentOwner(): NfcReaderOwner;
  /** 页面读卡（原 `start` 的更名；保留 `start` 为同义别名，减少既有调用点改动）。 */
  static startPage(onResult: (r: NfcScanResult) => void,
                   onCard?: (tagInfo: tag.TagInfo, r: NfcScanResult) => void): boolean;
  /** 贴卡监听：**不抢占页面**。owner==='page' 时返回 false（不注册），由调用方下次 sync 重试。 */
  static startTap(onTap: (tagInfo: tag.TagInfo, r: NfcScanResult) => void): boolean;
  /** 只有 owner 与 by 匹配才真停（by='all' 除外）；不匹配时写 warn 日志后返回。 */
  static stop(by: NfcStopScope = 'page'): void;
}
```

行为矩阵（`startPage` / `startTap` / `stop` 的实现依据，务必逐格实现）：

| 当前 owner | `startPage()` | `startTap()` | `stop('page')` | `stop('tap')` | `stop('all')` |
|---|---|---|---|---|---|
| `none` | 注册 → `page`，true | 注册 → `tap`，true | 无操作（不抛） | 无操作 | 无操作 |
| `page` | 已注册 → true（幂等） | **false，不动** | 真停 → `none` | 无操作 + warn | 真停 → `none` |
| `tap` | **先 forceStop 再注册 → `page`，true** | 已注册 → true | 无操作 + warn | 真停 → `none` | 真停 → `none` |

- `startPage` 抢占 tap 的理由：用户点「开始读卡」是**显式意图**，必须生效；而页面组件 `aboutToAppear` 已先调 `NfcTapService.setPageActive(true)`，正常情况下 tap 早已自行停下，抢占只是兜底（防「页面拿到了 true 却收不到回调」这种静默假成功）。
- `startTap` 不抢占页面的理由：常驻监听是**背景行为**，不能把用户正在用的诊断页顶掉（A5「页内开始读卡照常能读到卡」）。
- `readTag()` 增补（只读，两处都不许碰 `writeNdef`）：

```ts
if (hasTech(tech, tag.NDEF)) {
  const ntag = tag.getNdef(tagInfo);
  const msg = await ntag.readNdef();
  for (const r of msg.getNdefRecords()) {
    ndef.push(ndefRecordText(r.tnf, r.rtdType, r.payload));       // 既有展示串，保留
    if (r.tnf === 1 && r.rtdType.length > 0 && r.rtdType[0] === 0x55) {
      const uri: string = decodeUriPayload(r.payload);             // 原始 URI（前缀码已处理）
      uris.push(uri);
      if (shortcut === '') {
        const id: string = NdefShortcutLogic.decode(uri);          // 白名单校验在 corelogic
        if (id.length > 0) { shortcut = id; }
      }
    }
  }
}
```

#### 3.2.5 `service/NfcTapService.ts`（新增，编排）

```ts
export interface TapRuntimeState {
  inited: boolean;
  foreground: boolean;
  pageActive: boolean;
  enabled: boolean;
  target: string;
  owner: NfcReaderOwner;
}

class NfcTapService {
  /** 幂等。Index.aboutToAppear 调一次：读设置 → 订阅 AppForegroundState → sync()。 */
  static init(): void;

  /** 重读设置 + 重算启停。页面改开关/读完卡/忘卡/点「刷新」后必须调。 */
  static refresh(): Promise<void>;

  /** 诊断页让位 / 交还。true 立即停 tap；false **按当前设置重新评估**（不缓存旧状态）。 */
  static setPageActive(active: boolean): void;

  /** 页面写开关：落盘 + 立即 refresh（不许只改内存）。 */
  static setEnabled(value: boolean): Promise<void>;
  static setTarget(contentId: string): Promise<void>;
  static loadSettings(): Promise<NfcTapSettings>;
  /** 只读快照，供页脚显示「监听中/已停」与排障日志。 */
  static debugState(): TapRuntimeState;
}
```

内部流程（`sync()`，每次条件变化都走一遍）：

```
1. foreground ← AppForegroundState.isForegroundNow()
2. caps ← NfcService.capability()
3. savedCard ← await loadCard()          // 每次现读：读完卡/忘卡后无需别处通知
4. running ← NfcService.currentOwner() === 'tap'
5. action ← NfcTapLogic.tapAction({...}, running)
6. action==='start' → NfcService.startTap(handleTag)；失败只 warn（页面已灰态说明原因）
   action==='stop'  → NfcService.stop('tap')
   action==='none'  → 什么都不做
7. info('NfcTapService sync fg=%d page=%d enabled=%d card=%d cap=%s owner=%s action=%s')
   ← A5/A6/A7 的判据就靠这行日志，字段顺序别改
```

`handleTag(tagInfo, r)`：

```
1. loggedIn ← NfcTapLogic.isLoggedIn(await SessionStore.snapshot())   // 贴卡那一刻现算，不缓存
2. settings ← 内存中的 enabled/target（init/refresh 时已读）
3. outcome ← NfcTapLogic.decideTap({ shortcut: r.shortcut, savedUid: card.uid,
                                     tagUid: r.uid, loggedIn, chosenTarget: settings.target })
4. outcome.kind==='ignore' → info('NfcTapService tap ignored uid=…') 后**直接返回**（零 UI、零 toast）
5. publish(outcome)：
   AppStorage.setOrCreate(NfcTapLogic.storageKeyOf(outcome.kind), outcome.contentId)
```

> 为什么不用「service 直接 router」：router 属 UI 层，service 里调会让 tap 逻辑无法单测、也让「谁执行导航」有两个答案。`AppStorage` 作唯一出口，`Index` 是唯一执行者。

**⚠️ 登录态的取值（已核源码，别照 PRD 的措辞写）**

PRD 里写的是 `SessionStore.hasSchoolSession()`，**这个方法在仓库里不存在**（`SessionStore.ts` 只有 `hasToken` / `getStudentId` / `snapshot` 等；`hasSession()` 在 `SchoolCookieStore.ts:73`）。本设计取：

```ts
// NfcTapService.handleTag 内
const snap = await SessionStore.snapshot();          // SessionStore.ts:90，纯读
const loggedIn = NfcTapLogic.isLoggedIn(snap);       // 纯函数，可单测
```

```ts
// corelogic/NfcTapLogic.ts 追加
export interface LoginSnapshot {
  hasToken: boolean;
  hasSchoolCookies: boolean;
  studentId: string;
}
/** 与 SessionStore.accountCardLabel（SessionStore.ts:44-50）**同一口径**：有教务会话且有学号。 */
export function isLoggedIn(s: LoginSnapshot): boolean;
```

口径必须与「设置页账号卡显示的已登录」一致（`accountCardLabel`，`SessionStore.ts:44-50`）——否则会出现
「设置里说已登录、贴卡却把我送去登录页」这种自相矛盾。改口径时两处必须同改，`test-nfctap.mjs` 用反例钉住
（`hasToken=true` 但 `hasSchoolCookies=false` ⇒ 判未登录）。

#### 3.2.6 `pages/Index.ets`（修改：唯一导航执行者）

```ts
@StorageLink(NfcTapLogic.STORAGE_NFC_TAP) @Watch('onNfcTap') nfcTapTarget: string = '';
@StorageLink(NfcTapLogic.STORAGE_NFC_STICKER) @Watch('onNfcSticker') nfcStickerTarget: string = '';

aboutToAppear(): void {
  // 既有：消费 STORAGE_OPEN_CONTENT（卡片深链）
  NfcTapService.init();      // 新增，幂等
}

private onNfcTap(): void                    // 见下方时序；读完立即把键清空
private onNfcSticker(): void                // 只显示提示条，不跳转（Q4）
private nfcTapLabel(): string               // 人话名，供提示条；@Builder 里不许声明局部变量
```

`onNfcTap()` 伪流程（**顺序不能变**）：

```
raw ← this.nfcTapTarget；若空则 return
AppStorage.setOrCreate(STORAGE_NFC_TAP, '')     // 先清，防递归（同 onMapNav 的既有做法，Index.ets:120-129）
if raw === TAP_LOGIN_MARK:
    router.pushUrl({ url: PAGE_LOGIN })          // 登录页自己 back() 回原栈，不自动续跳（N36-e）
    return
sel ← shellStateOf(raw)                          // 脏值内部已回落默认
this.moduleKey ← sel.module；this.tabKey ← sel.tab；markVisited(contentIdOf(...))
try { if (router.getState().index > 1) { router.back({ url: 'pages/Index' }) } }  // 从子页弹回外壳
catch { warn(...) }                              // 弹不回就只切模块（用户返回即见），绝不抛
```

`Index` 顶部提示条（贴纸 N09，`@Builder nfcStickerBanner()`）：

```
Row {
  Text('贴纸指向：' + nfcTapLabel() + '（' + this.nfcStickerTarget + '）')
  Text('前往').onClick(() => { 走与 onNfcTap 相同的 content 分支 })
  Text('忽略').onClick(() => { AppStorage.setOrCreate(STORAGE_NFC_STICKER, '') })
}
```
文案纪律：**只有「前往」会跳**；提示条出现本身不改变任何导航状态。

---

## 4. 调用流程

### 4.1 贴卡（前台，开关开，已存卡）—— N36 主链路

```mermaid
sequenceDiagram
    autonumber
    actor U as 用户
    participant SYS as 系统 NFC
    participant SVC as NfcService
    participant TAP as NfcTapService
    participant LOGIC as NfcTapLogic
    participant STORE as NfcTapStore / SavedCardStore
    participant AS as AppStorage
    participant IDX as Index.ets

    Note over TAP: 前置：init() 已订阅前台状态，owner='tap'
    U->>SYS: 贴校园卡
    SYS->>SVC: readerMode 回调 (TagInfo)
    SVC->>SVC: readTag()：UID / tech / NDEF(uris, shortcut)
    SVC->>TAP: onTap(tagInfo, NfcScanResult)
    TAP->>STORE: loadCard()
    STORE-->>TAP: SavedCard{uid:'77 75 F0 7B'}
    TAP->>TAP: SessionStore.snapshot() → NfcTapLogic.isLoggedIn(snap)
    TAP->>LOGIC: decideTap({shortcut:'', savedUid, tagUid, loggedIn, chosenTarget})
    alt 是贴纸（shortcut 非空）
        LOGIC-->>TAP: {kind:'sticker', contentId:'schedule'}
        TAP->>AS: setOrCreate('ui_nfc_sticker','schedule')
        AS->>IDX: @Watch onNfcSticker → 显示「贴纸指向：课表」+ 前往/忽略
    else 是我的卡 且 已登录
        LOGIC-->>TAP: {kind:'content', contentId: target(chosen,true)}
        TAP->>AS: setOrCreate('ui_nfc_tap','seat')
        AS->>IDX: @Watch onNfcTap → 清键 → 切模块/页签 → router.back 到 Index
    else 是我的卡 但 未登录
        LOGIC-->>TAP: {kind:'login', contentId:'@login'}
        TAP->>AS: setOrCreate('ui_nfc_tap','@login')
        AS->>IDX: @Watch onNfcTap → pushUrl(pages/LoginPage)
    else 不是我的卡 / 没存过卡
        LOGIC-->>TAP: {kind:'ignore'}
        Note over TAP: 只写一行日志，零 toast / 零震动 / 零页面变化（A3）
    end
```

### 4.2 与诊断页互斥 —— `strip stop / start`（A5 的核心）

```mermaid
sequenceDiagram
    autonumber
    actor U as 用户
    participant IDX as Index
    participant TAP as NfcTapService
    participant SVC as NfcService
    participant PAGE as NfcPage

    U->>IDX: 点「设置 → NFC 校园卡」
    IDX->>U: pushUrl(pages/NfcPage)
    PAGE->>PAGE: aboutToAppear()
    PAGE->>TAP: setPageActive(true)
    TAP->>TAP: sync() → pageActive=true ⇒ action='stop'
    TAP->>SVC: stop('tap')
    Note over SVC: owner: 'tap' → 'none'，日志 'reader stopped'（A5 第一段）
    U->>PAGE: 点「开始读卡」
    PAGE->>SVC: startPage(onResult, onCard)
    SVC-->>PAGE: true，owner='page'（页内读卡照常，未被顶掉）
    U->>PAGE: 返回
    PAGE->>PAGE: aboutToDisappear()
    PAGE->>SVC: stop('page')
    PAGE->>TAP: setPageActive(false)
    TAP->>TAP: sync() 重读设置（不缓存旧值）⇒ foreground∧enabled∧hasCard ⇒ action='start'
    TAP->>SVC: startTap(handleTag)
    Note over SVC: owner:'page' → 'tap'，日志 'reader started'（A5 第二段，只一套监听）
```

### 4.3 退后台 / 回前台（A6）

```
EntryAbility.onBackground()  → setForeground(false)     [既有 EntryAbility.ets:243]
  → AppForegroundState 通知 → NfcTapService.sync() → action='stop' → NfcService.stop('tap')
EntryAbility.onForeground()  → setForeground(true)      [既有 EntryAbility.ets:234]
  → AppForegroundState 通知 → NfcTapService.sync() → action='start' → NfcService.startTap()
```
> 本批**不改 `EntryAbility.ets`**：前台标志已由 `core/AppForegroundState.ts` 统一驱动（`EntryAbility.ets:234`、`:243`），tap 服务只是多一个订阅者。这样「后台零监听」是白拿的，不需要新增任何后台任务声明（R-11）。

### 4.4 贴纸 readerMode 一路（N09，仅前台）

```
贴纸 → readerMode 回调 → NfcService.readTag()
  → hasTech(NDEF) 为真 → getNdef().readNdef()
  → 逐记录：展示串进 ndef[]；tnf==1 && rtdType[0]==0x55 时
      decodeUriPayload(payload) → uris[]        ← 原始 URI，不是 'URI：xxx'
      NdefShortcutLogic.decode(uri) → shortcut   ← 白名单校验
  → NfcScanResult{ uris, shortcut } 一起交给 onTap 回调
  → decideTap 命中 sticker → Index 提示条（不前台上静默跳转）
```
冷启动（App 未运行时的 NDEF_DISCOVERED 派发）**本批不做**（Q3），页面 ⑤ 区块必须明写
「贴纸快捷仅在 App 前台可用」，不伪造入口。

### 4.5 诊断页 5 区块与两个收尾（N37 / N31-R）

```
NfcPage.aboutToAppear
  ├─ refreshCap()                      ① 区块数据
  ├─ loadSaved()    → savedCard, studentIdInput   ② ④ 回填（N37-f：必须在首帧后立刻可见）
  ├─ loadTapSettings() → tapEnabled, tapTarget   ③ 回填
  └─ NfcTapService.setPageActive(true)            让位（4.2）

④ 区块内的读卡与结果（既有 5 模式逐条保留，一个不删 — N37-d）：
  快速读 / 研究 6982 / 深度 dump / Classic dump / 基础轮 → 各自 run*()
  ├─ 复制诊断文本（N31-R-1）：从 deepMode 分支提到 ④ 区块头，canCopy() 为真即出现
  ├─ 折叠（N31-R-2）：showAllProbe 同时作用于 probeLines 与 deepLines
  └─ Classic 汇总（N31-R-3）：列表上方一行「16 扇区认证通过，空块 N 个：5,6,7…」
```

---

## 5. 任务列表（按实现顺序，5 个任务）

> 硬约束：≤5 个任务；每任务 ≥3 个文件；按模块/层次分组，不按单文件拆。

### T01 —— 判据与存储底座（P0，0.5 天，无依赖）

- **源文件**：
  - 新增 `entry/src/main/ets/corelogic/NfcTapLogic.ts`
  - 新增 `entry/src/main/ets/corelogic/NdefShortcutLogic.ts`
  - 新增 `entry/src/main/ets/data/NfcTapStore.ts`
  - 新增 `tools/test-nfctap.mjs`（`NfcTapLogic` 6 行真值表 + `NfcTapStore` 静态守卫）
  - 新增 `tools/test-ndefshortcut.mjs`（C1/C2 全部反例 + **C3 漂移守卫** + 「无 encode」静态守卫）
  - 修改 `tools/run-tests.sh`（`suites` 追加两个套件）
- **依赖**：无
- **完成判据**：`node --experimental-transform-types tools/test-nfctap.mjs` 与 `test-ndefshortcut.mjs` 双绿；
  `NdefShortcutLogic.whitelist()` 与 `NAV_MODULES.concat(SCHEDULE_TABS)` 逐项相等（新增底栏页忘同步就红）；
  两个 corelogic 文件 `@kit` 命中数 = 0。
- **风险点**：`decode` 用「返回 `''` 而不是 `null`」——ArkTS 侧少一层可空判断，但要求工程师别在别处写 `=== null` 判断它。

### T02 —— 读卡服务改造 + 贴卡监听服务（P0，1.0 天，依赖 T01）

- **源文件**：
  - 修改 `entry/src/main/ets/service/NfcService.ts`（owner 三态 / `startTap` / `stop(by)` / `NfcScanResult.uris+shortcut` / `emptyResult` 同步）
  - 新增 `entry/src/main/ets/service/NfcTapService.ts`
  - 新增 `tools/test-nfctapwire.mjs`（源码守卫：owner 分支存在、`startTap` 内不调 `probeApdu`、写方向零命中、`NfcTapService` 内不 import router）
  - 修改 `tools/run-tests.sh`（追加 `test-nfctapwire`）
- **依赖**：T01
- **完成判据**：`test-nfcwire` / `test-nfc` 旧套件仍绿；hvigor 编译过；`test-nfctapwire` 的三条栅栏检索命中数 = 0。
- **风险点**：**这是全批最容易出错的一步**。`stop()` 默认参数改成 `'page'` 后，既有 `NfcPage.ets:110`、`:399` 的 `NfcService.stop()` 语义不变（默认值兜住），但必须逐个复核调用点，别让某处无意间传了 `'all'`。

### T03 —— NFC 设置页 5 区块重组（P0，1.25 天，依赖 T02）

- **源文件**：
  - 修改 `entry/src/main/ets/pages/NfcPage.ets`（5 区块 + `setPageActive` 接线 + N37-f 回填顺序）
  - 新增 `entry/src/main/ets/components/nfc/NfcSectionTitle.ets`
  - 新增 `entry/src/main/ets/components/nfc/NfcTapSection.ets`（③，纯入参 + 回调）
  - 新增 `entry/src/main/ets/components/nfc/NfcStickerSection.ets`（⑤，纯入参 + 回调）
- **依赖**：T02
- **完成判据**：B1–B6 逐条可验；B4「读卡能力零回退」（5 模式结果条数量级不变）；③ 在「未存卡」与「NFC 不可用」两种情况下均置灰且给出下一步；⑤ 无任何写按钮与「暂不支持写」暗示。
- **风险点**：**只重排、不重写**。`runProbe/runFirstRound/runAuthGate/runDeep/runClassic`、`lastProbedUid` 去重、`shownDeepLines()` 逻辑一律原样搬运；任何被重写的读卡分支都要按 B4 全量重测。

### T04 —— 外壳落点与双入口（P1，0.5 天，依赖 T01、T02）

- **源文件**：
  - 修改 `entry/src/main/ets/pages/Index.ets`（`init()` + 两个 `@Watch` + 贴纸提示条）
  - 修改 `entry/src/main/ets/corelogic/SettingIndexCards.ts`（第 12 张卡）
  - 修改 `entry/src/main/ets/pages/PageEntriesPage.ets`（副标题统一）
  - 修改 `tools/check-settings-split.mjs`（G-1 `11 → 12`）
- **依赖**：T01、T02（与 T03 无依赖，可与 T03 并行）
- **完成判据**：B1 两入口进同一页、标题与状态一致；A2/A4 真机可观察；`test-settings-split` 绿；
  `@Watch` 回调里读完键**立即清空**（连贴两次不会回弹）。
- **风险点**：`router.back({url:'pages/Index'})` 在鸿蒙的可靠性（见 §8 待明确 3）；`@Watch` 在 Index 被覆盖时是否触发（见 §8 待明确 4）。

### T05 —— 诊断导出与输入收尾（P1/P2，0.75 天，依赖 T03）

- **源文件**：
  - 修改 `entry/src/main/ets/corelogic/NfcDump.ts`（`DumpInput` 四字段 + `hasProbeData` + `classicSummaryText`）
  - 新增 `entry/src/main/ets/corelogic/Debounce.ts`
  - 修改 `entry/src/main/ets/pages/NfcPage.ets`（复制入口提到 ④ 区块级 / 折叠扩到 probeLines / Classic 汇总行 / 学号防抖 + `onBlur` flush）
  - 修改 `entry/src/main/ets/data/SavedCardStore.ts`（仅头注释：存储边界明文化，N35-R-2）
  - 修改 `tools/test-nfcdump.mjs`（新增 `hasProbeData` / `classicSummaryText` / 导出四字段断言）
- **依赖**：T03
- **完成判据**：D1–D6、E1–E4 逐条可验（D1/E1/E3 为回归项）；只跑快速读时**一定**能看到复制入口。
- **风险点**：`TextInput.onBlur` 是否稳定触发（§8 待明确 7）；兜底要在 `aboutToDisappear` 里无条件 `flush()`。

**总计**：约 4.0 人天；关键路径 `T01 → T02 → T03 → T05`（T04 可并行插在 T02 之后）。

---

## 6. 依赖包

**零新增。** 本批只用仓库已有的运行时与工具链：

| 依赖 | 用途 | 状态 |
|---|---|---|
| `@kit.ConnectivityKit`（`tag` / `nfcController`） | readerMode / Ndef / IsoDep | 既有，`NfcService.ts:17` |
| `@kit.ArkUI`（`router`、`promptAction`） | 落点跳转、复制 toast | 既有 |
| `@kit.BasicServicesKit`（`pasteboard`、`BusinessError`） | 复制诊断文本 | 既有，`NfcPage.ets:9` |
| `@kit.ArkData`（`preferences`） | `nfc_tap_*` 落盘 | 既有，`data/Prefs.ts:14` |
| Node 22.7+ / `--experimental-transform-types` | 单测 | 既有，`tools/run-tests.sh:27-33` |

刻意**不引入**：状态管理库（不需要）、`@ohos.nfc.cardEmulation`（HCE 红线，R-3）、任何 NDEF 写入 API（R-2）。

---

## 7. 共享知识（跨文件约定，改一处必须同步）

1. **AppStorage 键（新增两个，全局唯一）**
   - `ui_nfc_tap`（`NfcTapLogic.STORAGE_NFC_TAP`）：写方 `NfcTapService`，读方 `Index`，**读完即清**。
     取值：白名单 contentId（`schedule/map/web/gallery/mine/seat/timetable/ddl/feed/classroom/transport`）或哨兵 `'@login'`。
   - `ui_nfc_sticker`（`NfcTapLogic.STORAGE_NFC_STICKER`）：写方 `NfcTapService`，读方 `Index`（提示条）与 `NfcPage` ⑤（「上次读到的贴纸指向」）。取值只可能是白名单 contentId。
   - 键常量**只准从 `NfcTapLogic` import**，页面里不许手写字符串（手写 = 漂移 + 「点了没反应」）。
2. **Prefs 键前缀**
   - `card_*` → 名片与学号输入框（`SavedCardStore`）
   - `nfc_tap_*` → 贴卡即用（`NfcTapStore`）
   - `forgetCard()` 只删 `card_*` 六键；开关/目标页永不被「忘掉卡」波及。
3. **状态机取值**：`TapAction = 'start' | 'stop' | 'none'`；`NfcReaderOwner = 'none' | 'page' | 'tap'`；`TapOutcomeKind = 'ignore' | 'sticker' | 'content' | 'login'`。三处**不新增同义值**（不许出现 `'running'`、`'idle'` 之类）。
4. **目标页名映射（单一来源）**：`NdefShortcutLogic.targets()` 由 `NAV_MODULES`(6) + `SCHEDULE_TABS`(5) 派生；
   人话名 = 页签取 `SCHEDULE_TABS.label`、模块取 `shellNav.moduleFullName()`（**不是**底栏那六个单字）。
   `pages/ScorePage` **不在**白名单（Q2：贴卡不产生登录态，跳成绩页大概率空态）。
5. **UID 归一化口径**：比较前一律 `normalizeUid`（只留字母数字 + 大写）；
   **展示**仍用 `NfcLogic.uidText`（空格分隔，`77 75 F0 7B`，与既有真机证据/文档一致），两者不混用。
6. **日志格式（真机判据依赖，字段顺序别改）**：
   - `NfcTapService sync fg=%d page=%d enabled=%d card=%d cap=%s owner=%s action=%s`
   - `NfcTapService tap ignored uid=…`
   - `NfcService reader started` / `NfcService reader stopped`（既有，A5 靠它看两段）
7. **单测登记**：新套件必须同时做两件事——① 新建 `tools/test-<name>.mjs`；② 加进 `tools/run-tests.sh` 的 `suites`。
   只有两件事都做，CI 才会真跑（只建文件不加清单 = 假绿）。
   `test-nfctap*` / `test-ndefshortcut` 都不 import `Prefs`，走普通 `suites`，**不要**放进 `loader_suites`。
8. **红线栅栏（每次提交前跑，全部要求命中数 = 0）**
   ```bash
   grep -rn "writeNdef\|writeNdefMessage\|NdefFormatable\.format\|pendingWrite" entry/src/main/ets   # R-2
   grep -rn "0x82\|EXTERNAL AUTHENTICATE" entry/src/main/ets                                          # R-7
   grep -rn "cardEmulation\|startHce\|HostApdu" entry/src/main/ets                                    # R-3
   grep -rn "password\|token\|cookie" entry/src/main/ets/data/NfcTapStore.ts                          # N35-R-2
   grep -rn "requestSuspendDelay\|backgroundTaskManager" entry/src/main/ets/service/NfcTapService.ts   # R-11
   grep -rn "encode" entry/src/main/ets/corelogic/NdefShortcutLogic.ts                                # 写方向零容忍
   ```
   （`writeShortcut`/`encode` 在 Android 侧存在，**不构成对齐理由**——见 PRD 第 5 节。）
9. **`SETTING_CARDS` 是唯一真相**：改它必须同步 `tools/check-settings-split.mjs` 的 G-1 计数，
   否则全仓 CI 立刻红（这是设计好的守卫，不是障碍）。
10. **页面入口唯一性**：NFC 只有 `pages/NfcPage` 一个 `@Entry`；`SettingIndexCards` 与
    `PageEntriesPage` 两条入口都指向它，副标题统一为「只读诊断与贴卡即用」。

---

## 8. 待明确事项（含本方默认决策与「改起来多便宜」）

| # | 问题 | 本方默认决策 | 若要改，代价 |
|---|---|---|---|
| 1 | **Q4 口径张力**：PRD `N36-e`/判据 A2 要求「贴自己的卡 → **直落**目标页」，而主理人在 Q4 说「与 N36 统一为显示目标名 + 一次显式点击」 | 取「**N36 自己的卡直跳、N09 外来贴纸显式确认**」：卡是用户自己的身体延伸（买不到贴纸也能用，是核心卖点）；贴纸是外来输入，静默跳转对用户是惊吓。两者对同一次贴卡互斥（`decideTap` 判定顺序贴纸优先） | **极便宜**：只改 `Index.onNfcTap()` 一处分支（改成写 `STORAGE_NFC_STICKER` 而非直接导航）+ 提示条文案复用，约 20 行。请主理人一句话确认 |
| 2 | 贴纸提示条只在 **Index 可见时**看得见（用户停在 `SettingsPage` 等子页时贴纸，提示条被覆盖） | 接受该限制：提示条放 Index 顶部；同时 ⑤ 区块常显「上次读到的贴纸指向」，信息不丢失。**不**为此引入 window 级 dialog（成本远大于收益） | 中：改用 `promptAction`/自定义弹窗要新写一层 UI 生命周期，且与深色主题对齐需重做 |
| 3 | `router.back({ url: 'pages/Index' })` 在鸿蒙是否稳定弹回外壳 | 按「先切状态、再 try 弹回」写，失败只 `warn` 并降级为「只切模块」（用户自己返回即见） | 小：降级路径已内置，不改代码 |
| 4 | `@StorageLink + @Watch` 在 **Index 被其它页覆盖时**是否仍触发 | 认为会触发（Index 实例未销毁、`@Entry` 页面仅 visibility 变化）；真机 A2 验一遍 | 中：若不动，则 `NfcTapService` 需要自己持 router（会破分层）或改由子页各自监听（散） |
| 5 | 冷启动贴纸派发（`NDEF_DISCOVERED`）鸿蒙是否支持 | **本批不做**（Q3）：只做 readerMode 一路，⑤ 区块明写「仅前台可用」 | 大：需 `module.json5` 声明 + 真机验证 + EntryAbility 解 want，单独立项 |
| 6 | `NfcService.start` 更名 `startPage` 是否要保留旧名别名 | 保留 `start` 作同义别名（内部转调 `startPage`），既有 3 处调用点不必改 | 极小 |
| 7 | `TextInput.onBlur` 是否稳定触发（N35-R-1 flush 时机） | 三重兜底：`onBlur` flush + `aboutToDisappear` flush + 300ms 尾触发 | 极小：多写一行 flush |
| 8 | `nfc_tap_target` 存的是 contentId，未来若白名单项被删 | `NfcTapLogic.target()` 走 `sanitizeContentId` 回落 `schedule`；页面 chips 只渲染当前 `targets()` | 极小，已内建 |
| 9 | 粘 Kafka 无关项、合并顺序等工程性事项 | 不在本文范围 | — |

---

## 9. ArkTS 铁律提醒（写代码前逐条对照，违反必编译失败或真机错）

1. **`build()` 里不许声明 `const` / `let`**：派生值一律走私有方法（`Index.ets:16`、`:80-82` 既有做法）。
   新写的 `nfcTapLabel()`、`capHint()`、`countText()` 全是私有方法。
2. **没有 `TextField`**：输入框用 `TextInput`（`NfcPage.ets:461` 既有）；`TextInput` 的 `onChange` 不给 `event` 就用不到，别指望 `onSubmit` 兜底。
3. **不许用对象字面量当类型注解**：`{ uid: string, techs: string }` 这种内联类型要抽成 `interface`（本设计所有结构都已给 `interface`）。
   调用处写 `const input: DumpInput = { … }` 是允许的（有具名类型），直接 `let x: {a: number} = …` 不允许。
4. **禁 `Object.assign` + 动态 `Record` 拼对象**：`TapOutcome`、`NfcTapSettings`、`NfcScanResult` 一律逐字段构造（`NfcDump.ts:355-368` 既有写法）。
5. **`Toggle` 不是 `Switch`**：鸿蒙 ArkUI 的开关是 `Toggle({ type: ToggleType.Switch, isOn: … })`，`onChange((isOn: boolean) => {})`；
   **没有** Material 那个 `Switch`。③ 区块必须用 `Toggle`。
6. **`.align(Alignment.Top)` 挂在 `Scroll` 自身**，不是它的子 `Column`：
   `NfcPage.ets:798-800` 是正确形状；`tools/test-uiconventions.mjs` 会扫全仓，写错必红。
7. **`@Prop` 只传基本类型**：本设计把 ③⑤ 抽成哑组件时只传 `string` / `boolean` / 回调
   （`cardLineText: string`、`hasCard: boolean`、`enabled: boolean`、`targetId: string`、`onToggle: (v:boolean)=>void`），
   **不传** `SavedCard` / 数组对象——避免 `@Prop` 深拷贝与 `@Observed` 的观察语义坑。
8. **`ForEach` 必须有稳定 `keyGen`**：沿用既有形状 `(item, idx) => 'deep-' + idx + '-' + item.sw`
   （`NfcPage.ets:751`），改列表结构时别忘了改 key，否则展开/折叠后行会串。
9. **`@Watch` 回调里改被监听的值会再触发**：`Index.onNfcTap` 先判空再清键（`Index.ets:120-129` 的 `onMapNav` 就是同一处理），否则死循环。
10. **service/corelogic 里的 `Promise` 必须被 `await` 或 `.catch`**：`NfcTapService.sync()` 里所有 `await loadCard()` 都要在 try 里，存储异常不许冒到 readerMode 回调（会静默中断监听）。

---

## 10. 验收对照（本设计对 PRD 判据的落点索引）

| PRD 判据 | 落在哪个文件/接口 |
|---|---|
| A1 默认关 + 未存卡置灰 | `NfcTapSection.ets`（`enabled=false` 初值来自 `NfcTapStore`；`hasCard=false` ⇒ `Toggle.enabled(false)`） |
| A2 同卡不同目标 | `NfcTapLogic.decideTap` → `Index.onNfcTap` |
| A3 不同卡零反应 | `decideTap` 的 `ignore` 分支 + `NfcTapService.handleTag` 第 4 步 |
| A4 未登录先登录页 | `decideTap` 第 3 行 + `Index.onNfcTap` 的 `TAP_LOGIN_MARK` 分支 |
| A5 与诊断页互斥 | `NfcPage.aboutToAppear/aboutToDisappear` + `NfcTapService.setPageActive` + `NfcService` owner 三态 |
| A6 退后台 stop | `AppForegroundState` → `NfcTapService.sync`（不改 `EntryAbility`） |
| A7 关掉开关不监听 | `tapAction()` 的 `enabled` 项 + `NfcTapService.setEnabled` 立即 refresh |
| A8 UID 归一化 | `NfcTapLogic.normalizeUid` + `test-nfctap.mjs` 反例 |
| A9 风险文案 | `NfcTapSection.ets` 常显文案 + `NfcTapLogic.ts` 头注释 |
| B1 双入口同页 | `SettingIndexCards.ts` 第 12 卡 + `PageEntriesPage.ets` |
| B2 5 区块顺序 | `NfcPage.ets` + `NfcSectionTitle`（①②③④⑤） |
| B3 无 NFC 仍渲染 ④⑤ | `NfcPage.ets` 的区块不包在 `if (cap==='enabled')` 里 |
| B4 读卡零回退 | T03 完成判据（5 模式逐条搬运） |
| B5/B6 忘卡 / 重启保持 | `NfcTapStore` 键隔离 + `SavedCardStore` 不改合并规则 |
| C1/C2 解析正反例 | `NdefShortcutLogic.decode` + `test-ndefshortcut.mjs` |
| C3 白名单漂移守卫 | `NdefShortcutLogic.whitelist()` vs `NAV_MODULES+SCHEDULE_TABS` |
| C4 原始 payload | `NfcService.readTag` 的 `decodeUriPayload` 分支 |
| C6 写方向零命中 | `test-nfctapwire.mjs` 静态守卫（§7.8 六条 grep） |
| C7 仅前台 | `NfcStickerSection.ets` 明写文案 |
| D1–D6 | T05（`NfcDump` + `NfcPage` ④ 区块） |
| E1–E4 | T05（`Debounce` + `SavedCardStore` 头注释） |
