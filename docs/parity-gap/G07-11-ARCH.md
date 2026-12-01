# G07-11 架构设计 · 设置页入口卡 + 二级页拆分

> 状态：ARCH（架构师产出，**未改任何 `.ets` / `.ts` / `run-tests.sh` / `app.json5` / 上游文档，未跑构建，未做 git 操作**）
> 基线：`G07-11-PRD.md`（PM 产出，377 行）+ team-lead 已拍板的 Q1–Q6 + 架构师本轮一手核验的源码事实。
> 交付原则：满足 PRD 全部 P0；**不改变已拍板方向**（11 卡 = 9 新建二级页 + 2 复用；话廊不设卡；Q3 去自动路径但要给等价用户路径）。
> ⚠️ 本文件是团队约定的**唯一可写交付物**；本角色默认的三件套（`system_design.md` + 两份 `.mermaid`）按 team-lead 约束合并内嵌于本文 §2.3 / §3，不另建文件。

---

## 0. 一手核验补充（架构师本轮实读，PRD 之外的新增事实）

| # | 事实 | 证据 | 对设计的影响 |
| --- | --- | --- | --- |
| A1 | `pages/SettingsPage` 被 **6 处外部 `pushUrl`** 引用，并被通知深链白名单收录 | `MePage.ets:337`、`DdlPage.ets:302/373`、`EclassActivityPage.ets:141`、`ClassroomPage.ets:435`、`SchedulePage.ets:874`、`corelogic/NotifyDeepLink.ts:36` | **决定：不新建 `SettingsIndexPage`，直接改造原 `SettingsPage` 当索引页并保留路由名**。改路由名会牵动 7 处引用，风险与收益不匹配 |
| A2 | `EclassLoginPage` 只有自带的「‹ 返回」→ `router.back()`，登录成功后**不自动返回** | `EclassLoginPage.ets:127-130` | Q3 等价路径必须靠「返回后的显式提示条 + 重新检查按钮」，不能指望登录成功自动回跳触发 |
| A3 | `LoginPage` 登录成功后确实 `router.back()`（两条路径） | `LoginPage.ets:174, 362` | 账号卡回刷可用索引页 `onPageShow` 兜底，登录→返回→回首页路径成立 |
| A4 | `KEY_DEFAULT_CAMPUS` / `KEY_DEFAULT_CAMPUS_NAME` 定义在 `SettingsPage.ets:70-71` 且**无任何外部 import** | 全仓 Grep：仅 `SettingsPage.ets` 内部使用；`ClassroomPage.ets:182` 直接用字面量 `'default_campus_code'` | 这两个常量可安全迁出巨型页→ `data/ClassroomSettings.ts`（数据层归位），C7 从数据层 import |
| A5 | `SessionStore.snapshot()` 只读本地 Prefs + `SchoolCookieStore.hasSession()`，**无外网** | `SessionStore.ts:68-80` | 索引页 `onPageShow` 里调它只算「本地快照读」，不违反 R1–R6 副作用红线 |
| A6 | 原 `busy`（`:98`）被出分检查/校区/诊断/登出共用；原 `eclassChecking`/`eclassReloginPending` 是 `private`（非 `@State`） | `SettingsPage.ets:98, 120, 122, 213, 302, 510, 598, 614` | `busy` 必须每页局部；`eclassReturnHint` 若需驱动 UI 必须改 `@State`，否则静默丢提示 |
| A7 | `AboutPage` 已有 `项目主页`(:243)、`非官方声明`(:149)、版本块(:143)，且带 G07-09 自动检查更新（`:50-64`） | `AboutPage.ets` 全文 | C11 只补「网页服务」一行，**不重复渲染**已有两项；自动检查更新是复用页既有行为，不算本次引入的副作用 |

---

## 1. Implementation Approach（实现路径与核心判断）

### 1.1 核心难点

1. **路由契约稳定性 vs 结构拆分**：入口卡要新建，但索引页路由名 `pages/SettingsPage` 已被 7 处引用（A1）。拆分的价值在"二级页"，不在"改索引页文件名"。
2. **零副作用自动路径**：原页 `aboutToAppear` 一次拉 8 个 async（含 R3 `checkEclassSession` 真实网络），拆分必须按页归属拆开且索引页 `aboutToAppear` 零 async；同时 Q3 要求不能把"登录返回复查"功能静默弄丢。
3. **异步快照 vs 同步首屏**：账号卡文案要显示登录态，但 `SessionStore.snapshot()` 是 async，索引页 `aboutToAppear` 禁 async。
4. **跨页单例不被复制**：`ThemeStore` / `STORAGE_TERM` / `STORAGE_DDL_EPOCH` 是跨页广播的唯一真相，二级页只能订阅/沿用。
5. **零丢失可验证**：45 + 7 + 2 项必须能被静态守卫机器校验，而非肉眼。

### 1.2 架构决策（一句话版）

| 决策点 | 结论 | 理由 |
| --- | --- | --- |
| 索引页形态 | **改造原 `SettingsPage` 为索引页，保留 `pages/SettingsPage` 路由名**（不新建 `SettingsIndexPage`） | A1：7 处引用零改动；PRD §11 本就要求保留原顶栏 |
| 二级页数量 | 9 新建 + 2 复用（C6 `NotifySettingsPage` 零改动、C11 `AboutPage` +1 行） | PRD §3 定稿 |
| 共享层 | 抽**纯数据 + 纯常量 + 纯文案函数**到 `corelogic/` 与 `data/`；**UI `@Builder` 保持每页局部** | ArkUI 跨文件 @Builder 的 by-value/by-ref + `this.p()` token 依赖风险；项目已有"不用带 lambda 的 @Builder"约定（`NotifySettingsPage.ets:13`） |
| 状态粒度 | 每页局部 `busy`；跨页 store 只订阅不复制 | Q4 + PRD §6.2.3 |
| 副作用 | R1–R6 全部"点击触发"；索引页 `aboutToAppear` 直接不实现 | PRD §6.1 + Q3 |
| 账号回刷 | 索引页 `@State accountCardText` + `onPageShow()` 内**一次本地只读 snapshot** | A3/A5；`aboutToAppear` 保持零 async，见 §6 |
| 回退策略 | 按页增量填充 stub，逐页可回落 | §9 |

### 1.3 架构模式

沿用现有原生 ArkUI 单仓模式：`@Entry @Component struct` 页面 + `corelogic/`（纯逻辑，零 `@kit`）+ `data/`（Prefs 读写）+ `service/`（网络 I/O）。本次**不引入任何新框架、新依赖、新构建配置**。

---

## 2. 文件清单（验收点 1）

### 2.1 新建文件（10 个）

| 路径（相对 `entry/src/main/`） | 类型 | 承载 |
| --- | --- | --- |
| `ets/pages/AccountSettingsPage.ets` | `@Entry` 页 | C1：学号脱敏 + 状态 + 登出/去登录 |
| `ets/pages/AppearanceSettingsPage.ets` | `@Entry` 页 | C2：深浅色 3 chip + 配色 3 chip |
| `ets/pages/ScheduleSettingsPage.ets` | `@Entry` 页 | C3：学期 + 课表显示 + 作息/手改课表入口 |
| `ets/pages/DdlSettingsPage.ets` | `@Entry` 页 | C4：两来源开关 + 拉作业 + 会话检查 + 深链 |
| `ets/pages/ScoreSettingsPage.ets` | `@Entry` 页 | C5：成绩入口 + 出分提醒说明 + 立即检查 |
| `ets/pages/FreeClassroomSettingsPage.ets` | `@Entry` 页 | C7：默认校区 + 隐藏不空闲 + 空闲阈值 |
| `ets/pages/PageEntriesPage.ets` | `@Entry` 页 | C8：5 个页面入口（纯 push） |
| `ets/pages/CampusServicesPage.ets` | `@Entry` 页 | C9：教学安排 + 校园楼栋（纯 push） |
| `ets/pages/StorageDiagnosticsPage.ets` | `@Entry` 页 | C10：缓存/诊断 + 开发者选项折叠区 |
| `ets/corelogic/SettingIndexCards.ts` | 纯数据 | `interface SettingCard` + `SETTING_CARDS`（11 卡目录，唯一真相，供索引页渲染 + 静态守卫） |

### 2.2 修改文件（6 个）

| 路径 | 改动 |
| --- | --- |
| `ets/pages/SettingsPage.ets` | **重写为一级索引页**：删除 13 组 + 开发者选项的全部 UI 和方法，仅保留顶栏 + Scroll + 11 张卡 + `onPageShow` 账号快照刷新。保留文件头注释中"登出边界"说明（迁移到 C1 页头更好） |
| `ets/corelogic/SearchNav.ts` | 新增 9 个新页路由常量 + 复用/深链页常量（见 §3.3） |
| `ets/data/SessionStore.ts` | 新增纯函数 `export function accountCardLabel(s: SessionSnapshot): string`（账号卡文案唯一格式化点，索引页与 C1 共用脱敏规则） |
| `ets/data/ClassroomSettings.ts` | 接收从 `SettingsPage.ets` 迁出的 `KEY_DEFAULT_CAMPUS` / `KEY_DEFAULT_CAMPUS_NAME`（A4，无外部 import，安全） |
| `resources/base/profile/main_pages.json` | `src` 数组新增 9 条（见 §3.2） |
| `ets/pages/AboutPage.ets` | C11 补 1 行「网页服务」入口 → `pages/WebServicesPage`；不重复渲染项目主页/非官方声明（A7） |

> **复用零改动**：`NotifySettingsPage.ets`（C6）不改任何字节。

### 2.3 共享 Builder / 组件的取舍（明确回答）

| 候选抽取物 | 是否抽 | 落点 / 理由 |
| --- | --- | --- |
| 卡片数据结构 + 11 卡目录 | ✅ **必须抽** | `corelogic/SettingIndexCards.ts`。纯数据、零 `@kit`、裸 Node 可 import 断言；索引页渲染与零丢失守卫共用同一份目录 |
| 账号卡文案格式化（脱敏 + 状态） | ✅ **必须抽** | `data/SessionStore.ts` 的 `accountCardLabel(snap)`。索引页和 C1 共用，杜绝两处脱敏规则分叉 |
| 路由字符串常量 | ✅ **必须抽** | 扩展现有 `corelogic/SearchNav.ts`（项目"导航契约"单一真相） |
| `settingTopBar()` / `settingCard()` / `groupTitle()` 跨文件 `@Builder` | ❌ **不抽** | 三个硬理由：① 这些 builder 依赖本页 `this.p()` 的 `GridTokens` 与 `@StorageLink` 主题态，跨文件要传 token/callback，ArkUI 的 by-value/by-ref 与 lambda 陷阱易踩；② 项目已有明确约定"不用带 lambda 的 @Builder"（`NotifySettingsPage.ets:13`）；③ 顶栏 ~12 行 × 11 页复制成本远低于调试跨文件 builder 的成本。每页保留局部 `p()` + 局部 `topBar()` + 复用 `groupTitle()` 写法 |
| 通用 `toast` 单行 | ❌ **不抽** | 每页各自保留一行 `@State toast`（PRD §4 页面级零件：组件销毁不得吞提示） |

> P2 可选（不进本任务）：若后续真机验证主题切换在 11 页一致性良好，可再抽一个**无状态子组件** `SettingTopBar`（`@Prop title` + `@Prop isDark/paletteName`，内部算 token 并 `router.back()`）。子组件比跨文件 @Builder 稳，但不是 P0 前置条件。

### 2.4 数据结构与接口（classDiagram）

```mermaid
classDiagram
    class SettingCard {
        <<interface>>
        +title: string
        +subtitle: string
        +route: string
    }
    class SettingIndexCards {
        <<corelogic 纯数据>>
        +SETTING_CARDS: SettingCard[]
    }
    class SettingsPage {
        <<index @Entry>>
        -isDark: StorageLink~boolean~
        -paletteName: StorageLink~string~
        -accountCardText: State~string~
        -p() GridTokens
        -pushCard(route: string) void
        -onPageShow() void
        -refreshAccountCard() Promise~void~
    }
    class AccountSettingsPage {
        -studentId: State~string~
        -loggedIn: State~boolean~
        -busy: State~boolean~
        -accountCardText: State~string~
        -refresh() Promise~void~
        -maskedId() string
        -doLogout() Promise~void~
    }
    class AppearanceSettingsPage {
        -mode: State~string~
        -isDark: StorageLink~boolean~
        -paletteName: StorageLink~string~
        -changeMode(m) Promise~void~
        -changePalette(p) Promise~void~
    }
    class ScheduleSettingsPage {
        -termOverride: StorageLink~string~
        -termList: State~string[]~
        -termBusy: State~boolean~
        -termMsg: State~string~
        -displayFlags: State~ScheduleDisplayFlags~
        -courseFamily: State~CourseColorFamily~
        -ttCustom: State~boolean~
        -loadTermList() Promise~void~
        -loadDisplayFlags() Promise~void~
        -changeTerm(v) Promise~void~
    }
    class DdlSettingsPage {
        -ddlEclass: State~boolean~
        -ddlLocal: State~boolean~
        -eclassState: State~number~
        -eclassReturnNotice: State~string~
        -eclassReturnHint: State~boolean~
        -eclassSyncBusy: State~boolean~
        -loadDdlSource() Promise~void~
        -checkEclassSession() Promise~void~
        -pullEclassDdl() Promise~void~
        -bumpDdlEpoch() void
        -openEclassLogin() void
    }
    class ScoreSettingsPage {
        -scoreLine: State~string~
        -busy: State~boolean~
        -loadScoreLine() Promise~void~
        -runScoreCheckNow() Promise~void~
    }
    class FreeClassroomSettingsPage {
        -campusName: State~string~
        -campusCode: State~string~
        -campusList: State~CampusInfo[]~
        -hideBusyClassroom: State~boolean~
        -freeMinutes: State~number~
        -minutesDraft: State~string~
        -busy: State~boolean~
        -loadCampuses() Promise~void~
        -saveMinutes() Promise~void~
    }
    class PageEntriesPage {
        -push(url: string) void
    }
    class CampusServicesPage {
        -push(url: string) void
    }
    class StorageDiagnosticsPage {
        -cacheLine: State~string~
        -devOpen: State~boolean~
        -diagText: State~string~
        -busy: State~boolean~
        -loadCacheLine() Promise~void~
        -runDiag() Promise~void~
    }
    class NotifySettingsPage {
        <<reuse 零改动>>
    }
    class AboutPage {
        <<reuse +1 行>>
        +webServicesRow() void
    }
    class SessionStore {
        <<data 单例>>
        +snapshot() Promise~SessionSnapshot~
        +logoutAll() Promise~void~
        +accountCardLabel(s) string
    }
    class ThemeStore {
        <<data 单例>>
        +setMode(ctx, m) Promise~void~
        +setPalette(ctx, p) Promise~void~
    }
    class SearchNav {
        <<corelogic 常量>>
        +PAGE_* : string
    }

    SettingIndexCards o-- SettingCard : 11 项
    SettingsPage --> SettingIndexCards : ForEach 渲染
    SettingsPage --> SearchNav : pushCard(route)
    SettingsPage ..> SessionStore : onPageShow 本地快照
    AccountSettingsPage ..> SessionStore : refresh / logoutAll
    AppearanceSettingsPage ..> ThemeStore : 点击写入
    ScheduleSettingsPage ..> SearchNav : 深链
    DdlSettingsPage ..> SearchNav : 深链 + epoch
    ScoreSettingsPage ..> SearchNav : 深链
    FreeClassroomSettingsPage ..> SearchNav : 深链
    PageEntriesPage --> SearchNav : 5 个 push
    CampusServicesPage --> SearchNav : 2 个 push
    StorageDiagnosticsPage --> SearchNav : 8 个 push
    AboutPage --> SearchNav : WebServices push
    SettingsPage ..> NotifySettingsPage : 卡 C6 push
    SettingsPage ..> AboutPage : 卡 C11 push
```

---

## 3. 路由设计（验收点 2）

### 3.1 11 张卡 → `pushUrl` 目标与参数

| 卡 | 目标页（路由常量） | 目标页文件 | `pushUrl` 参数 | 进页可做 |
| --- | --- | --- | --- | --- |
| C1 账号设置 | `PAGE_ACCOUNT_SETTINGS` | 新建 `AccountSettingsPage` | 无 | `aboutToAppear` → `refresh()`（本地 snapshot，合法） |
| C2 外观设置 | `PAGE_APPEARANCE_SETTINGS` | 新建 `AppearanceSettingsPage` | 无 | 无 async（mode 从 `ThemeStore.mode()` 同步读） |
| C3 课程表设置 | `PAGE_SCHEDULE_SETTINGS` | 新建 `ScheduleSettingsPage` | 无 | `loadDisplayFlags()` + `loadTermList()` + `TimeTableStore.isCustom()`（读；沿用原进页行为，非新增自动路径） |
| C4 作业与 DDL | `PAGE_DDL_SETTINGS` | 新建 `DdlSettingsPage` | 无 | 仅 `loadDdlSource()`（本地读）；**不调 `checkEclassSession`** |
| C5 成绩 | `PAGE_SCORE_SETTINGS` | 新建 `ScoreSettingsPage` | 无 | 仅 `loadScoreLine()`（读 `lastStatus()`） |
| C6 提醒设置 | `PAGE_NOTIFY_SETTINGS` | 复用 `NotifySettingsPage` | 无 | 复用页既有行为 |
| C7 空教室查询设置 | `PAGE_FREE_CLASSROOM_SETTINGS` | 新建 `FreeClassroomSettingsPage` | 无 | 仅读已存校区名/码 + 两项偏好；**不调 `loadCampuses`** |
| C8 页面与查找 | `PAGE_PAGE_ENTRIES` | 新建 `PageEntriesPage` | 无 | 纯 push，无 async |
| C9 校园服务 | `PAGE_CAMPUS_SERVICES` | 新建 `CampusServicesPage` | 无 | 纯 push，无 async |
| C10 存储与诊断 | `PAGE_STORAGE_DIAGNOSTICS` | 新建 `StorageDiagnosticsPage` | 无 | 仅 `loadCacheLine()`（本地 measure，无外网） |
| C11 关于 | `PAGE_ABOUT` | 复用 `AboutPage` +1 行 | 无 | 复用页既有行为 |

> **统一结论：11 张卡全部无 `params`。账号登录态变化不走路由参数**（见 §6），避免"参数快照过期"问题。所有 `router.pushUrl({ url: ... })` 必须带 `.catch((e: Error) => { this.toast = ... })`，沿用原页写法。

### 3.2 二级页深链（迁入时逐条保留，均已在册）

| 目的页 | 深链目标（页面） | 备注 |
| --- | --- | --- |
| C3 | `TimeTablePage`（作息时间）、`OverlayPage`（手动改课表） | PRD §4 组9 项 9.2/9.3 |
| C4 | `DdlPage`（作业）、`EclassActivityPage`（课程动态）、`EclassLoginPage`（去登录） | 组6/组9 项 9.4/9.5 |
| C5 | `ScorePage`（成绩查询） | 组4 项 4.1 |
| C8 | `SearchPage`、`LibBorrowPage`、`CardPage`、`NetPage`、`NfcPage` | 组9 项 9.1/9.6–9.9；**NFC 只读诊断红线不放松** |
| C9 | `TeachingAdjustmentPage`、`CampusMapPage` | 组11 |
| C10 | `CacheCleanPage`、`DiagnosticsPage`、`CasLoginProbe`、`EclassLoginPage`、`CasProbePage`、`SeatProbePage`；`runDiag()` 点击 | 组12 + 开发者选项 D1–D5 |
| C11 | `WebServicesPage`（**本次新增 1 行**） | 组13.2 |

以上页面**全部已注册**在 `main_pages.json`（`:3-40`），无需新增。

### 3.3 `main_pages.json` 新增的 9 条（准确条目）

在 `"pages/SettingsPage",`（现 `:12`）之后插入：

```json
    "pages/AccountSettingsPage",
    "pages/AppearanceSettingsPage",
    "pages/ScheduleSettingsPage",
    "pages/DdlSettingsPage",
    "pages/ScoreSettingsPage",
    "pages/FreeClassroomSettingsPage",
    "pages/PageEntriesPage",
    "pages/CampusServicesPage",
    "pages/StorageDiagnosticsPage",
```

> 注册名与文件名、`@Entry struct` 名三者必须**逐字一致**（PascalCase，Q6）。复用页 `NotifySettingsPage` / `AboutPage` 已在册，不重复添加。

### 3.4 `SearchNav.ts` 新增常量（明确回答"是否新增"：✅ 是）

扩展现有 `corelogic/SearchNav.ts`（保持"纯常量 + 零依赖"性质，不 import 任何 `@kit.*`）：

```ts
/** 设置一级索引页。 */
export const PAGE_SETTINGS: string = 'pages/SettingsPage';

/** 入口卡二级页（9 张新建）。 */
export const PAGE_ACCOUNT_SETTINGS: string = 'pages/AccountSettingsPage';
export const PAGE_APPEARANCE_SETTINGS: string = 'pages/AppearanceSettingsPage';
export const PAGE_SCHEDULE_SETTINGS: string = 'pages/ScheduleSettingsPage';
export const PAGE_DDL_SETTINGS: string = 'pages/DdlSettingsPage';
export const PAGE_SCORE_SETTINGS: string = 'pages/ScoreSettingsPage';
export const PAGE_FREE_CLASSROOM_SETTINGS: string = 'pages/FreeClassroomSettingsPage';
export const PAGE_PAGE_ENTRIES: string = 'pages/PageEntriesPage';
export const PAGE_CAMPUS_SERVICES: string = 'pages/CampusServicesPage';
export const PAGE_STORAGE_DIAGNOSTICS: string = 'pages/StorageDiagnosticsPage';

/** 入口卡复用页（2 张）。 */
export const PAGE_NOTIFY_SETTINGS: string = 'pages/NotifySettingsPage';
export const PAGE_ABOUT: string = 'pages/AboutPage';

/** 二级页内深链 / 副作用落点。 */
export const PAGE_LOGIN: string = 'pages/LoginPage';
export const PAGE_ECLASS_LOGIN: string = 'pages/EclassLoginPage';
export const PAGE_SCORE: string = 'pages/ScorePage';
export const PAGE_DDL: string = 'pages/DdlPage';
export const PAGE_ECLASS_ACTIVITY: string = 'pages/EclassActivityPage';
export const PAGE_TIME_TABLE: string = 'pages/TimeTablePage';
export const PAGE_OVERLAY: string = 'pages/OverlayPage';
export const PAGE_LIB_BORROW: string = 'pages/LibBorrowPage';
export const PAGE_CARD: string = 'pages/CardPage';
export const PAGE_NET: string = 'pages/NetPage';
export const PAGE_NFC: string = 'pages/NfcPage';
export const PAGE_WEB_SERVICES: string = 'pages/WebServicesPage';
export const PAGE_CAS_LOGIN_PROBE: string = 'pages/CasLoginProbe';
export const PAGE_CAS_PROBE: string = 'pages/CasProbePage';
export const PAGE_SEAT_PROBE: string = 'pages/SeatProbePage';
```

> 已有 `PAGE_SEARCH` / `PAGE_CAMPUS_MAP` / `PAGE_TEACHING_ADJUSTMENT` / `PAGE_DIAGNOSTICS` / `PAGE_CACHE_CLEAN` 直接复用，不重复定义。

---

## 4. 状态 / 方法归属最终表（验收点 3）

> 以 PRD §7 为基线；`局部 busy` 与 `eclassReturnHint` 两处按团队决策与 A6 修正。`共享不变式`见 §4.2。

### 4.1 逐页归属

| 页面 | `@StorageLink`（订阅跨页单例） | `@State`（本页私有） | 迁移方法 | `aboutToAppear` 允许调用 |
| --- | --- | --- | --- | --- |
| **一级索引 `SettingsPage`（重写）** | `isDark`(STORAGE_DARK)、`paletteName`(STORAGE_PALETTE) — 仅取色 | `accountCardText` | `p()`、`pushCard(route)`、`onPageShow()`、`refreshAccountCard()` | **无 `aboutToAppear`（直接不实现）**；唯一 async 在 `onPageShow`：本地 `snapshot()` |
| **C1 `AccountSettingsPage`** | `isDark`、`paletteName` | `studentId`、`loggedIn`、`busy`、`toast`、`accountCardText` | `refresh()`（账号切片）、`maskedId()`、`doLogout()`、`openLogin()` | `refresh()`（本地 snapshot，合法） |
| **C2 `AppearanceSettingsPage`** | `isDark`、`paletteName` | `mode`、`toast` | `p()`、`changeMode()`、`changePalette()`、`modeChip()`、`paletteChip()` | 无 async（`mode = ThemeStore.mode()` 同步读） |
| **C3 `ScheduleSettingsPage`** | `isDark`、`paletteName`、**`termOverride`(STORAGE_TERM)** | `termList`、`termBusy`、`termMsg`、`termExpanded`、`displayFlags`、`courseFamily`、`familyPickerOpen`、`ttCustom`、`toast` | `p()`、`loadTermList()`、`changeTerm()`、`termSplit()`、`visibleTerms()`、`oldTermCount()`、`loadDisplayFlags()`、`toggleDisplayFlag()`、`pickCourseFamily()`、深链 push | `loadDisplayFlags()` + `loadTermList()` + `TimeTableStore.isCustom()`（读） |
| **C4 `DdlSettingsPage`** | `isDark`、`paletteName` | `ddlEclass`、`ddlLocal`、`eclassState`、`eclassSyncLine`、`eclassSyncBusy`、`eclassReturnNotice`、`eclassReturnHint`、`toast` | `p()`、`loadDdlSource()`、`toggleDdlSource()`、`checkEclassSession()`、`eclassStateText()`、`pullEclassDdl()`、`bumpDdlEpoch()`、`openEclassLogin()`、深链 push | **仅 `loadDdlSource()`**；`onPageShow` 只处理返回提示条（见 §5.3） |
| **C5 `ScoreSettingsPage`** | `isDark`、`paletteName` | `scoreLine`、`busy`、`toast` | `p()`、`loadScoreLine()`、`runScoreCheckNow()`、深链 push | 仅 `loadScoreLine()` |
| **C6 复用** | — | — | — | 复用页既有行为，0 改动 |
| **C7 `FreeClassroomSettingsPage`** | `isDark`、`paletteName` | `campusName`、`campusCode`、`campusList`、`pickerOpen`、`hideBusyClassroom`、`freeMinutes`、`minutesPickerOpen`、`minutesDraft`、`busy`、`toast` | `p()`、`loadLocalPrefs()`、`loadCampuses()`、`pickCampus()`、`resetCampus()`、`toggleHideBusy()`、`saveMinutes()` | 仅 `loadLocalPrefs()`（读已存值 + 两项偏好）；**`loadCampuses` 只在点校区时调** |
| **C8 `PageEntriesPage`** | `isDark`、`paletteName` | `toast` | `p()`、`push(url)` | 无 |
| **C9 `CampusServicesPage`** | `isDark`、`paletteName` | `toast` | `p()`、`push(url)` | 无 |
| **C10 `StorageDiagnosticsPage`** | `isDark`、`paletteName` | `cacheLine`、`devOpen=false`、`diagText`、`busy`、`toast` | `p()`、`loadCacheLine()`、`runDiag()`、深链 push、`devOpen` 折叠 | 仅 `loadCacheLine()`（本地 measure，无外网） |
| **C11 复用 +1 行** | — | — | `webServicesRow()` → `pushUrl(PAGE_WEB_SERVICES)` | 复用页既有行为 |

### 4.2 跨页单例（只能沿用原 store，**严禁**在二级页建本地副本）

| 单例 | 键 / 入口 | 订阅/写入约定 |
| --- | --- | --- |
| `ThemeStore` | `@StorageLink('ui_dark')` / `@StorageLink('ui_palette')` | 所有页订阅取色；**写入只在 C2** 的 `changeMode()` / `changePalette()` → `ThemeStore.setMode/setPalette`（点击触发）。C2 本地只存 `mode` 镜像用于 chip 高亮，不是第二真相 |
| `STORAGE_TERM` | `'ui_term_override'`，`TermStore` | **仅 C3 用 `@StorageLink(STORAGE_TERM)`**；课表页已有同一订阅。C3 的 `termOverride` 不得改成 `@State` 再手工同步 |
| `STORAGE_DDL_EPOCH` | `'ddl_data_epoch'`，`DdlStore.ts:32` | **仅 C4 `bumpDdlEpoch()`** 用 `AppStorage.get/setOrCreate` 递增；不得在 C4 建本地 epoch 状态 |
| `SessionStore`（JWT/cookie） | `snapshot()` / `logoutAll()` | 登录写入在 `LoginPage`（既有），登出**唯一入口**在 C1 `doLogout()` → `SessionStore.logoutAll()`；课表缓存保留边界（`SettingsPage.ets:14-17` 文件头）迁移到 C1 页头注释并保持不变 |
| `ClassroomSettings` 偏好键 | `KEY_HIDE_BUSY_CLASSROOM` / `KEY_FREE_MINUTES` / 迁入的 `KEY_DEFAULT_CAMPUS(_NAME)` | C7 通过 `data/ClassroomSettings.ts` 的 `load*/save*` 读写，不直接写 Prefs 键 |
| `busy` | 每页一个局部 `@State busy` | C1/C5/C7/C10 各自持有；C4 的拉作业用 `eclassSyncBusy`，检查用 `private eclassChecking`（不驱动 UI 可保留 private）。**禁止 AppStorage 全局 busy** |

---

## 5. 副作用隔离设计（验收点 4）

### 5.1 R1–R6 触发点总表

| 编号 | 动作 | 新落点 | 触发方式 | 进页自动加载允许做什么 |
| --- | --- | --- | --- | --- |
| R1 | `runScoreCheckNow()`（网络+认证重试） | C5 | **「立即检查一次」点击** | C5 `aboutToAppear` 只调 `loadScoreLine()`（读 `lastStatus()`，无网络） |
| R2 | `pullEclassDdl()`（拉取+写库+广播） | C4 | **「重新拉取作业」点击** | 不得进任何加载路径 |
| R3 | `checkEclassSession()`（真实网络） | C4 | **「重新检查」点击**（唯一调用点） | C4 `aboutToAppear` 与 `onPageShow` **均无此调用**（Q3） |
| R4 | `doLogout()`（清会话） | C1 | **「退出登录」点击**（Q5 不加二次确认） | 课表缓存保留边界不改 |
| R5 | `runDiag()`（网络探针+写沙箱文件） | C10 开发者选项 | **「跑一遍」点击** | `devOpen=false` 默认收起；探针入口只 push 不执行 |
| R6 | `loadCampuses()`（只读联网） | C7 | **点「默认校区」行时调用** | 未登录 toast 拦截（原 `:510-513`）保留；`aboutToAppear` 只读已存校区名/码 |
| R7 | 偏好写入（学期/主题/配色/配色族/隐藏/阈值/来源） | C2/C3/C7/C4 | 各自点击 | 均不得出现在 `aboutToAppear` |

### 5.2 索引页 `aboutToAppear` 零 async 的保证机制

- **结构性保证**：`SettingsPage` 重写后**根本不实现 `aboutToAppear`**。原 `:160-169` 的 8 个 async 按下表拆走，索引页无任何取数方法：

| 原 8 个 async | 新归属 | 是否进页自动 |
| --- | --- | --- |
| `loadDisplayFlags()` | C3 | ✅ C3 进页读 |
| `refresh()` | 拆为 C1（账号）、C3（作息/学期）、C7（校区/空教室偏好）、C2（mode 同步） | 各页只读切片 |
| `loadVersion()` | **不迁**（C11 复用 `AboutPage` 已有 `loadVersion()`，`AboutPage.ets:66-76`） | 复用页既有 |
| `loadTermList()` | C3 | ✅ C3 进页读 |
| `loadScoreLine()` | C5 | ✅ C5 进页读 |
| `loadDdlSource()` | C4 | ✅ C4 进页读 |
| `loadCacheLine()` | C10 | ✅ C10 进页读 |
| `checkEclassSession()` | C4「重新检查」点击 | ❌ 不进任何加载路径（Q3） |

- **守卫保证**：静态检查脚本断言 `SettingsPage.ets` 中 `aboutToAppear` 不存在，且上述 8 个方法名不出现在该文件（§7）。

### 5.3 Q3：`eclassReloginPending` 的等价用户路径（关键验收点）

**问题**：现状 `openEclassLogin()` 置 `eclassReloginPending=true` → push `EclassLoginPage` → 用户点其「‹ 返回」(`EclassLoginPage.ets:129`) → 回 C4 → `onPageShow` 自动 `checkEclassSession()`。Q3 要去掉这条自动网络路径，但**不能静默丢失"登录完回来看会话是否就绪"这个功能**。

**设计（去自动、留可感知）**：

1. C4 保留 `private eclassChecking`（防重入，非 UI 态）；把 `eclassReloginPending` 升级为 `@State eclassReturnHint: boolean = false`（A6：需驱动 UI 提示必须是 `@State`）。
2. `openEclassLogin()`：`this.eclassReturnHint = true` → `pushUrl(PAGE_ECLASS_LOGIN).catch(...)`（失败时清 hint + toast）。
3. C4 `onPageShow()`：**不网路请求**。仅当 `eclassReturnHint === true` 时：`eclassReturnHint=false`，并置 `@State eclassReturnNotice = '刚从延河课堂登录页返回，请点「重新检查」确认会话是否就绪'`。提示条常驻直到用户点「重新检查」后清空。
4. 「重新检查」按钮（会话状态行内，原 `:984-1009`）：`onClick → void this.checkEclassSession()`；点击后清空 `eclassReturnNotice`，`eclassState=0（检查中…）` → 真实请求 → `eclassStateText()` 显示结果。
5. **等价性论证**：用户从登录页返回后，能「看见」一条明确提示 + 一个可点的「重新检查」按钮，一键得到与旧自动路径完全相同的结果（真实请求 + 状态文案 + 失败重试语义在 `EclassService.isSessionAlive` 内不变）。功能不丢，只是从"隐式自动"变为"显式用户触发"，正好符合用户"发网络必须点击才触发"红线。
6. 状态文案 `eclassStateText()` 原样迁移（0 检查中 / 1 已登录 / 2 未确认），组6.3「来自真实请求：先同步 Web 里的会话，失败自动重试一次」说明原样保留（A2/A3 不影响该说明的准确性）。

### 5.4 程序调用流（sequenceDiagram）

```mermaid
sequenceDiagram
    participant U as 用户
    participant IX as SettingsPage(索引)
    participant C1 as AccountSettingsPage
    participant C4 as DdlSettingsPage
    participant EL as EclassLoginPage
    participant SS as SessionStore/服务

    Note over IX: aboutToAppear 不存在 → 零 async
    U->>IX: 进入设置
    IX->>IX: onPageShow() → refreshAccountCard()
    IX->>SS: snapshot()（本地只读，无外网）
    SS-->>IX: SessionSnapshot
    IX->>IX: accountCardText = accountCardLabel(snap)

    U->>IX: 点 C1 卡
    IX->>C1: pushUrl(PAGE_ACCOUNT_SETTINGS)
    C1->>SS: refresh() → snapshot()
    U->>C1: 点「退出登录」
    C1->>SS: logoutAll()（仅点击触发；课表缓存保留）
    C1->>C1: loggedIn=false, toast
    U->>C1: 点「‹ 返回」
    C1-->>IX: router.back()
    IX->>SS: onPageShow → snapshot() 再读
    IX->>IX: 账号卡当场变「未登录 / 去登录」

    U->>IX: 点 C4 卡
    IX->>C4: pushUrl(PAGE_DDL_SETTINGS)
    C4->>C4: aboutToAppear → loadDdlSource()（本地读）
    U->>C4: 点「去登录」
    C4->>C4: eclassReturnHint=true
    C4->>EL: pushUrl(PAGE_ECLASS_LOGIN)
    EL-->>C4: 用户点「‹ 返回」router.back()
    C4->>C4: onPageShow(): hint→false, eclassReturnNotice=提示条（无网络）
    U->>C4: 点「重新检查」
    C4->>SS: checkEclassSession() → EclassService.isSessionAlive（真实请求）
    SS-->>C4: alive? → eclassState
    C4->>C4: 清提示条, eclassStateText() 上屏
```

---

## 6. AccountSettingsPage 登录态回刷（验收点 5）

### 6.1 矛盾

`SessionStore.snapshot()` 是 async（`SessionStore.ts:69`），而一级索引页 `aboutToAppear` 必须零 async（PRD §6.1 + team-lead 额外事实）。若把 snapshot 塞进 `aboutToAppear` 会直接违反 P0。

### 6.2 选定方案：`@State` + `onPageShow` 本地快照（唯一刷新点）

| 元素 | 设计 |
| --- | --- |
| 索引页状态 | `@State accountCardText: string = '未登录 / 去登录'`（本地显示态，不是会话真相） |
| 索引页 `aboutToAppear` | **不实现**（零 async） |
| 索引页 `onPageShow()` | `void this.refreshAccountCard()`；`refreshAccountCard()` 内 `const snap = await SessionStore.snapshot(); this.accountCardText = accountCardLabel(snap);` |
| 文案格式化 | `data/SessionStore.ts` 的纯函数 `accountCardLabel(snap)`：`snap.hasSchoolCookies && snap.studentId.length>0 ? '已登录 · ' + mask(snap.studentId) : '未登录 / 去登录'`；脱敏规则与原 `maskedId()`（`:476-482`）一致 |
| C1 是否写共享键 | **不写**。C1 只维护自身 `@State`（`refresh()` / `doLogout()`）；索引页每次显示自己重算，单一写入者，避免"一个状态多个写入者"（铁律 0.5） |
| 为何成立 | A5：snapshot 只读本地 Prefs + cookie，**无外网**，不违反 R1–R6；A3：登录成功 `router.back()` 回 C1，用户再返回索引页时 `onPageShow` 必触发；A2/A4 不影响 |

### 6.3 真机验证点（PRD T4）

- C1 点「退出登录」→ 点「‹ 返回」→ 索引页账号卡**当场**变「未登录 / 去登录」。
- C1 点「去登录」→ `LoginPage` 登录成功 `router.back()` 回 C1 → 用户点 C1「‹ 返回」→ 索引页账号卡变「已登录 + 脱敏学号」。

### 6.4 备选方案（仅在真机发现 `onPageShow` 时序不满足时启用）

升级为 `@StorageLink(STORAGE_ACCOUNT_CARD_TEXT)`：由 C1 在 `refresh()` / `doLogout()` / `onPageShow()` 三处写 `AppStorage.setOrCreate(STORAGE_ACCOUNT_CARD_TEXT, accountCardLabel(snap))`，索引页只订阅、零 async。此方案多一个共享键、多三处写入，需接受铁律 0.5 的"派生缓存"定性；**默认不采用**，因为 §6.2 已足够覆盖所有回刷路径。

---

## 7. 零丢失保障机制（验收点 6）

> 建议工程师新增一个离线守卫脚本 `tools/check-settings-split.mjs`，并**按 `docs/README.md:42-43` 登记进 `tools/run-tests.sh` 的 `suites` 列表**（漏登记 = 永远不跑）。读源码用 `/\r?\n/` 切分，CRLF/LF 各跑一遍。

### 7.1 五道静态守卫

| 守卫 | 断言 | 覆盖 |
| --- | --- | --- |
| G-1 卡目录 | `SETTING_CARDS.length === 11`；title/subtitle/route 唯一；每卡 `route` 存在于 `main_pages.json` | P0#1、P0#5 |
| G-2 关键字符串 | 按 §7.2 表逐页断言源码含指定中文串（防止某页内容被"顺手简化"掉） | P0#2（45+7+2） |
| G-3 零 async 索引 | `SettingsPage.ets` 不含 `aboutToAppear`；不含 8 个原 async 方法名；只含 11 卡相关 push | P0#3 |
| G-4 副作用单点 | `checkEclassSession(` 在 C4 文件中**恰好 1 处调用**且不在 `aboutToAppear`/`onPageShow`；`runScoreCheckNow`/`pullEclassDdl`/`runDiag`/`loadCampuses`/`logoutAll` 各只在其归属页点击处理里出现 | P0#3 |
| G-5 单例不复制 | `STORAGE_TERM` 只在 C3 以 `@StorageLink` 出现；`STORAGE_DDL_EPOCH` 只在 C4 出现；无任何文件出现 `AppStorage.*busy` 或第二处 `KEY_DEFAULT_CAMPUS` 定义 | P0#4 |
| G-6 路由可达 | 全仓 `router.pushUrl({ url: 'pages/X' })` 的 X（含常量展开）均在 `main_pages.json`；每新页含 `router.back()` 的「‹ 返回」顶栏 | PRD T2 |

### 7.2 关键字符串表（G-2 依据，来自 PRD §4）

| 页面 | 必须出现的字符串（节选，守卫可按需扩全） |
| --- | --- |
| 索引 | 11 张卡标题；`C1` 副标题含「无昵称签名编辑」，`C8` 副标题含「排序」或「隐藏」差异说明（P1#8）；不含 13 个 `groupTitle` |
| C1 | `学号`、`已登录`、`未登录`、`退出登录`、`去登录`、`课表缓存保留` |
| C2 | `深浅色`、`跟随系统`、`浅色`、`深色`、`配色方案`、`经典`、`暖棕`、`清新青绿`、`1.12.0` |
| C3 | `当前学期`、`跟随教务`、`重新读取学期列表`、`课程卡边框`、`网格分隔线`、`课程配色`、`作息时间`、`手动改课表` |
| C4 | `延河课堂`、`本地新增`、`乐学`、`本版不提供`、`重新拉取作业`、`会话状态`、`重新检查`、`刚从延河课堂登录页返回`、`作业（DDL）`、`课程动态`、`先同步 Web 里的会话` |
| C5 | `成绩查询`、`出分提醒`、`开关在提醒设置里`、`立即检查一次`、`最近` |
| C7 | `默认校区`、`良乡`、`恢复默认`、`隐藏当前不空闲的教室`、`空闲时段阈值` |
| C8 | `搜索`、`图书馆借阅`、`一卡通`、`校园网`、`NFC 校园卡` |
| C9 | `教学安排调整`、`校园楼栋`、`48` |
| C10 | `清理本地缓存`、`诊断信息`、`开发者选项`、`跑一遍`、`教务接口诊断`、`403`、`R1 风险闸`、`延河课堂登录`、`裸协议探针`、`座位 wire 探针`（不含「来自真实请求」，该句属 C4） |
| C11 | `网页服务`；`项目主页`、`非官方` 各只出现 1 次（A7 不重复渲染） |

### 7.3 结构保证（不依赖脚本）

- 11 卡目录 `SETTING_CARDS` 是**唯一真相**：索引页 ForEach 它、G-1 断言它，两者不可能分叉。
- 每页源码顶部加一行归属注释：`// PRD §4 组X 项 X.Y–X.Z → 本页`（便于人工按 PRD §4 表逐行勾，配合 PRD T7 真机走查）。

---

## 8. ArkUI / ArkTS 约束复核（验收点 7）

### 8.1 分层铁律（`docs/README.md:45-52`）

| 层 | 约束 | 本设计符合性 |
| --- | --- | --- |
| `corelogic/` | 只依赖其它纯逻辑，**不许 import `@kit.*`** | `SettingIndexCards.ts` 纯数据；`SearchNav.ts` 纯常量 ✅ |
| `data/` | 只做「读→解码→写」 | `SessionStore.accountCardLabel` 是纯格式化；`ClassroomSettings` 承接常量 ✅ |
| `service/` | 只 I/O，判断交纯逻辑 | 本次不改 service；R1/R2/R3/R5 仍调既有 service ✅ |
| `pages/` | 只 UI；取色只能走 `gridTokens()`；颜色不进 `@State`；计算写方法不写进 `build()` | 每页局部 `p()` 返回 `GridTokens`；所有派生值走方法 ✅ |

### 8.2 明确禁止项

- ❌ `Object.assign` / 动态 `Record` / 对象字面量作类型注解：卡目录用 `const SETTING_CARDS: SettingCard[] = [ {title:'...', ...}, ... ]`（对象字面量作**值**可以，作**类型**不行）。
- ❌ `build()` 内声明 `const`/`let`：是否在 `build()` 里 `ForEach(SETTING_CARDS, ...)`，派生文本一律走 `accountCardLabel()` / `eclassStateText()` / `visibleTerms()` 等方法。
- ❌ `Switch` 组件：用 `Toggle({ type: ToggleType.Checkbox, isOn: ... })`（原代码全用 Toggle；PRD F25 表格里的 "Switch" 是 Android 侧叫法）。
- ❌ 颜色值进 `@State`：深浅/palette 走 `@StorageLink`，token 走 `p()`。
- ❌ `router.pushUrl` 不带 `.catch`。
- ❌ corelogic 里 `getContext(this)`：只在页面方法里用。

### 8.3 本拆分最容易踩的 6 个 ArkTS 坑（重点提醒工程师）

1. **路由名大小写/拼写**：`FreeClassroomSettingsPage`（不是 `FreeClassroomSettingPage`）、`PageEntriesPage`（复数）——三处（文件、`@Entry struct`、`main_pages.json`）必须逐字一致，否则构建或运行时白屏。
2. **跨文件 `@Builder`**：试图把 `topBar()` 抽到公共文件并传 `this.p()` token → by-value 捕获旧 token、主题切换不刷新。按 §2.3 保持局部。
3. **`build()` 内 `const cards = ...`**：直接编译报错；用导入的 `SETTING_CARDS` 常量或类字段。
4. **忘记 `@StorageLink`**：新页复制原页 UI 时只拷了 `p()` 却没拷 `isDark`/`paletteName` 两个订阅 → 该页主题不跟随（T3 会红）。
5. **`eclassReturnHint` 用 `private`**：提示条不刷新（A6）；必须 `@State`。
6. **`busy` 拷成单例**：从原页整段复制方法导致 C5/C7/C10 共享一个 `busy` → "A 页转圈锁住 B 页按钮"（PRD §6.2.3）。每页声明自己的。
7. **（附加）`ForEach` key**：沿用项目单参 key 约定，避免带 lambda 的 `@Builder`（`NotifySettingsPage.ets:13`）。

---

## 9. 风险与回退（验收点 8）

### 9.1 增量实施顺序（按页填充，不一次性重写）

> 关键：T01 先建 9 个**最小可编译 stub**（`@Entry` + 顶栏 + 占位文字），并同步完成 `main_pages.json` 注册；之后每个任务把 stub 填成完整页。**任何时刻主线都可编译**。

```
T01 → T02 ─┬→ T03 ─┬→ T05
           ├→ T04 ─┘
```

### 9.2 分步回落矩阵

| 故障场景 | 回落动作 | 影响面 |
| --- | --- | --- |
| 某新建页编译不过 | 该页退回 stub（`main_pages.json` 注册保留，点进去显示占位），其余页继续 | 单页 |
| 某页状态丢失 / 副作用跑飞 | 对照 §4.1 表补回该页 `@State`/方法；对照 §5.1 表把触发点从加载路径移回点击 | 单页 |
| 索引页 11 卡渲染异常 | 索引页单独回退到"顶栏 + 静态 11 行列表"（保留 pushUrl），不回退二级页 | 索引页 |
| Q3 真机发现提示条不出现 | 检查 `eclassReturnHint` 是否误写成 `private`（坑 5）；改为 `@State` 即可，不需回退自动网络 | C4 |
| 账号卡不刷新 | 检查索引页 `onPageShow` 是否实现、是否被误删；必要时启用 §6.4 备选方案 | 索引页 + C1 |
| 主题切换某页不跟随 | 检查该页两个 `@StorageLink`（坑 4）；不回退结构 | 单页 |
| **整体不可控** | 按提交粒度回退到 T01 后的 stub 状态（索引页 + 9 空页），重新逐页填；PRD §4 映射表未丢（在 stub 注释里） | 可控 |

> 建议工程师**每个任务一个 commit**（T01 stub 落地一个、每 2–3 页一个），使上表"按提交粒度回退"可执行。**架构师本轮不做任何 git 操作**。

### 9.3 已知风险登记

| 风险 | 等级 | 缓解 |
| --- | --- | --- |
| 全局 `@Builder` 抽取冲动导致主题 bug | 中 | §2.3 明令不抽；CR 检查 |
| `AboutPage` 自动检查更新（G07-09）在复用后与"进页不联网"验收口径混淆 | 低 | A7 已定性：复用页既有行为，非本次引入；QA 按 PRD T5 只验 C5/C4/C10 |
| NFC 入口被借机扩展写卡/HCE | 高 | §3.2 明令只到 `NfcPage` 只读诊断；G-2 断言无写卡串 |
| C8 副标题被写成"可排序/隐藏" | 中 | G-2 + P1#8 双重约束，副标题必须如实写差异 |
| 文档过时数字（12 卡/15 组）被误改回 | 低 | PRD §9 订正清单只在 PRD 内记录；本次不改上游文档，后续单列 |

---

## 10. Anything UNCLEAR（需 team-lead 拍板或 QA 真机确认，不自行改需求）

1. **索引页"零 async"的严格口径**：本文按 PRD §6.1/§6.3 理解为"`aboutToAppear` 零 async；`onPageShow` 可一次本地只读 snapshot"。若 team-lead 要求"整页连 `onPageShow` 都零 async"，则启用 §6.4 备选（`@StorageLink` + C1 三处写入）——**请确认口径**。
2. **全局 `SettingTopBar` 子组件（P2）**：真机 T3 通过后再决定是否抽；本任务不做。
3. **C8 副标题最终文案**：建议「常用页面入口（鸿蒙无排序/隐藏能力）」，需 PM/QA 确认措辞满足 P1#8（不谎称能力）。
4. **`docs/README.md` 测试套件登记**：G-1~G-6 守卫脚本新增后需同步更新 `tools/run-tests.sh` 的 `suites` 与测试数；本架构不改这些文件，需工程师执行（按 `README.md:42-43`）。
5. **PRD §9 文档订正**：本任务按 team-lead 指示**不改** `07-map-settings.md` / `00-INDEX.md` / `ROADMAP.md`；订正清单已固化在 PRD §9，后续单独排期。

---

## 11. Required Packages

**无需任何新依赖。** 全部使用现有原生能力：

- ArkUI：`@kit.ArkUI`（`router`、`Toggle`、`ForEach`、`@StorageLink` 等）
- 现有模块：`gridTokens`/`PaletteName`、`ThemeStore`、`SessionStore`、`TermStore`、`DdlStore`、`ClassroomSettings`、`ScoreCheckRunner`、`EclassService`、`EclassSyncService`、`SchoolService`、`TimeTableStore`、`DdlSourceStore`、`NotifyDeepLink`、`BitLog`

---

## 12. Task List（按依赖排序，≤5 个任务）

### T01 · 基础设施与索引骨架 【P0】
- **Source Files**：`corelogic/SearchNav.ts`（+常量）、`corelogic/SettingIndexCards.ts`（新建）、`data/SessionStore.ts`（+`accountCardLabel`）、`data/ClassroomSettings.ts`（+2 常量）、`resources/base/profile/main_pages.json`（+9）、`pages/SettingsPage.ets`（重写为索引页）、9 个新页 stub（`@Entry`+顶栏+占位）
- **Dependencies**：无
- **Priority**：P0
- **验收**：11 卡可见可点（stub）；索引页无 `aboutToAppear`；项目可编译

### T02 · 账号 + 外观 + 成绩三页 【P0】
- **Source Files**：`pages/AccountSettingsPage.ets`、`pages/AppearanceSettingsPage.ets`、`pages/ScoreSettingsPage.ets`
- **Dependencies**：T01
- **Priority**：P0
- **验收**：C1 登出/去登录 + 缓存边界、C2 双轴 chip、C5 `runScoreCheckNow` 仅点击

### T03 · 课表 + DDL + 空教室三页 【P0】
- **Source Files**：`pages/ScheduleSettingsPage.ets`、`pages/DdlSettingsPage.ets`、`pages/FreeClassroomSettingsPage.ets`
- **Dependencies**：T01
- **Priority**：P0
- **验收**：C4 Q3 提示条 + 单点检查；C3 学期/显示；C7 校区/阈值；R2/R3/R6 仅点击

### T04 · 页面入口 + 校园服务 + 存储诊断三页 【P0】
- **Source Files**：`pages/PageEntriesPage.ets`、`pages/CampusServicesPage.ets`、`pages/StorageDiagnosticsPage.ets`
- **Dependencies**：T01
- **Priority**：P0
- **验收**：C8 五入口/NFC 红线、C9 两入口、C10 开发者选项默认收起 + R5 仅点击

### T05 · 关于页补行 + 零丢失守卫 【P0】
- **Source Files**：`pages/AboutPage.ets`（+1 行网页服务）、`tools/check-settings-split.mjs`（新建 G-1~G-6）、`tools/run-tests.sh`（+suite 登记）
- **Dependencies**：T02、T03、T04
- **Priority**：P0（守卫本身按 `README` 登记后生效）
- **验收**：6 道守卫全绿；C11 网页服务可达且不重复渲染

---

## 13. Shared Knowledge（工程师必读）

- 所有新页路由名 = 文件名 = `@Entry struct` 名，**逐字一致**（PascalCase，Q6）。
- 所有 `router.pushUrl({ url: ... })` 带 `.catch`，`url` 用 `SearchNav.ts` 常量，不写裸字符串。
- 取色统一 `private p(): GridTokens { return gridTokens(this.isDark, getPalette(this.paletteName)); }`，两个 `@StorageLink` 缺一不可。
- 每页各自 `@State toast: string` 一行；`build()` 内无 `const`/`let`；Toggle 非 Switch。
- R1–R6 + R7 只在点击回调里触发；`aboutToAppear` 只允许 §5.1 表所列"只读加载"。
- 跨页 store 只订阅不复制：`STORAGE_TERM` 只在 C3、`STORAGE_DDL_EPOCH` 只在 C4、主题写入只在 C2；`busy` 每页局部。
- 账号卡文案唯一格式化点 `SessionStore.accountCardLabel()`；索引页不写任何会话状态，只在 `onPageShow` 本地重读。
- 每个新页头注释写明 `// PRD §4 组X 项 X.Y–X.Z → 本页`，便于零丢失走查。
- 不修改上游文档数字（PRD §9 清单另有排期）；不改 NFC 红线；不改更新交付形态；C1 不加二次确认。

---

## 14. Task Dependency Graph

```mermaid
graph LR
    T01[T01 基础设施与索引骨架] --> T02[T02 账号/外观/成绩]
    T01 --> T03[T03 课表/DDL/空教室]
    T01 --> T04[T04 页面入口/校园服务/存储诊断]
    T02 --> T05[T05 关于补行 + 零丢失守卫]
    T03 --> T05
    T04 --> T05
```

---

*v1.0 / G07-11 ARCH / 架构师产出 / 未改源码 / 未跑构建 / 未做 git 操作*
