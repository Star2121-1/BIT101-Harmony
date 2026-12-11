# 安全区遮挡修复（顶部状态栏/前摄 + 底部导航栏）—— 架构设计与任务分解

> 性质：**缺陷修复的增量设计**。范围 = 让全部 `@Entry` 页面避开顶部状态栏/前摄与底部系统导航栏，底栏 `BottomNavBar` 不再被系统导航键压住。
> 触发：用户真机报告「顶部前置摄像头和状态栏会遮挡，导致**部分页面**看不到信息或点不到按钮；屏幕底部也被导航栏遮挡」。
> 设备：`4CY9K25614019980`（nova 14 Pro，1224×2776 px，density≈3.4）。状态栏 y∈[0,195]；系统导航栏 root `[274,2674][949,2776]`。
> 本文**不改源码、不碰设备、不 commit/push**。版本：`AppScope/app.json5` 73 → **74** / `1.0.0-alpha.74`。
> 与 S05 的边界：**只在页面根节点加安全区 padding**，`SchedulePage` 的 `visibleDays()` / 列身份 / 时间线与考试覆盖层坐标**一个字都不动**。

---

## 0. 结论摘要（先看这 12 行）

1. **原版是全屏沉浸（edge-to-edge）**：`MainActivity.kt` 调 `WindowCompat.setDecorFitsSystemWindows(window, false)`；主题 `Theme.BIT101` 无任何 translucent/statusBar 标志。**不是非全屏**。
2. 原版的避让**全部靠组件级 inset**：M3 `TopAppBar` 自带 `windowInsets = systemBars.only(Horizontal+Top)`（顶栏背景铺到状态栏下、标题在状态栏下）；M3 `NavigationBar` 自带 `windowInsets = navigationBars`（底栏背景铺到导航栏下、图标文字在导航栏上）；`Scaffold` 默认 `contentWindowInsets = systemBars`；非 Scaffold 的顶层路由额外手包 `Box(navigationBarsPadding())`（`MainApp.kt:155-213`）。
3. **推荐方案 B**：保持全屏，新增 `STORAGE_BOTTOM_INSET`，47 个 `@Entry` 根节点统一追加**同一段两行属性**（`padding(this.safePadding())` + `expandSafeArea(TOP,BOTTOM)`）。**不包装容器**（见 §3.3 的决定性理由）。
4. **为什么不包装 `SafeAreaContainer`**：包装后 padding 区域归容器所有，**容器不知道页面背景色** ⇒ 状态栏/导航栏处露窗口底色；而内联只需给 **12 个根节点补一行 `backgroundColor`**（审计见 §1.3：37/49 根已有背景，12 个没有）。"给 12 页补一行" vs "给 49 页传背景色"——内联明显更省且不引入新父容器。
5. **47 页 = 48 条 `main_pages.json` 路由 − `Index`**。`WidgetPage` 不在 `main_pages.json`（它是桌面卡片的 `src`，见 `form_config.json`）⇒ **天然不在名单内**，且必须显式禁止加避让。
6. **8 个页面是"双模式"**（既被 `Index` 内嵌、又在 `main_pages.json` 里可 `pushUrl`）：`SchedulePage / DdlPage / EclassActivityPage / ClassroomPage / ShuttlePage / MePage / SeatPage / CommunityPage`。内嵌时 `Index` 已经避让 ⇒ **必须用 `isEmbedded` 门控，否则双重下压**。前 7 个已有 `isEmbedded` 成员，`CommunityPage` 需补一个。
7. **底栏由 `BottomNavBar` 自己避让**：`Row` 保持 56，外层 `Column` 加 `.padding({ bottom: bottomInset })` ⇒ 背景铺到导航栏下、内容上抬（与原版 M3 `NavigationBar` 完全同构）。**`Index` 根节点不加 bottom padding**（否则底栏背景不铺满 + 内容区双重压缩）。
8. **根节点审计结论（已跑脚本核实）**：45 个根是 `Column()`、4 个是 `Stack({ alignContent: Alignment.BottomEnd })`；**全部**带显式 `.width('100%').height('100%')` 与 `backgroundColor`；**没有任何根节点已有 `padding`/`expandSafeArea`**（除 `Index`）⇒ 追加两行不会与既有属性冲突。
9. **"不再各自漏"靠机器不靠人**：新增 `tools/test-safepage.mjs`，名单**从 `main_pages.json` 生成**（不手抄），逐页断言两个 `@StorageLink` + 根节点那一段固定字符串 + 双模式门控 + **根节点必须有 `backgroundColor`**（G11）；漏一页即红。
10. **最大回归面**：47 页可用高度各减少 ≈87vp（顶 57 + 底 30），长列表/地图/座位图视口变短——这是修复的必然结果，但需逐页确认没有"恰好一屏"的假设与写死高度（§10 给了清单）。
11. **一个必须真机先答的前置问题**：`getWindowAvoidArea(TYPE_SYSTEM).bottomRect` 在这台设备上是否非 0。若为 0，bottomInset 永远是 0、bug 不会好 ⇒ 必须改读 `TYPE_NAVIGATION`（T01 先打全量避让区日志，判据 **B0**）。
12. 零新增第三方依赖、零新增路由、零改 `ScheduleTint`/S05 网格逻辑。

---

## 1. 现状核实（本设计的证据链）

### 1.1 顶部：只有 `Index` 避让

| 事实 | 证据 |
|---|---|
| 窗口全屏（内容延伸到状态栏/前摄下） | `EntryAbility.ets:187` `await win.setWindowLayoutFullScreen(true)` |
| 透明状态栏 + 白色图标（浅色主题另设深色图标） | `EntryAbility.ets:189-193` `setWindowSystemBarProperties({ statusBarColor: '#00000000', statusBarContentColor: '#FFFFFFFF' })` |
| 只发布**顶部** inset | `EntryAbility.ets:205-222` `publishTopInset()`：读 `TYPE_SYSTEM.topRect` 与 `TYPE_CUTOUT.topRect`，取较大者 → `AppStorage.setOrCreate(STORAGE_TOP_INSET, top)`；**未读 `bottomRect`** |
| 键定义 | `data/ThemeStore.ts:42` `STORAGE_TOP_INSET = 'ui_top_inset'` |
| **全仓唯一消费点** | `pages/Index.ets:65` `@StorageLink(STORAGE_TOP_INSET) topInset` + `:404` `.padding({ top: this.topInset }).expandSafeArea([SYSTEM, CUTOUT], [SafeAreaEdge.TOP])` |
| 后果 | 其余 `@Entry` 页 `topInset` 恒为 0；设置索引页标题 bounds `[80,152][1124,204]` 落在状态栏 y<195 内 |

> 补充核实（本次新增）：`grep -rn "STORAGE_TOP_INSET"` 全仓命中 **4 处**（定义 1 + EntryAbility 写 1 + Index 读 2），**确认 48 个子页零引用**。

### 1.2 底部：全仓零避让

| 事实 | 证据 |
|---|---|
| 无 `bottomInset` 键 | `data/ThemeStore.ts` 只有 `STORAGE_TOP_INSET` |
| `Index` 的 `expandSafeArea` 只给 TOP | `Index.ets:404` `[SafeAreaEdge.TOP]` |
| 底栏固定 56 高、贴窗口底边 | `components/shell/BottomNavBar.ets` 根 `Row().height(56)` |
| 后果 | 底栏 Tab Column `[0,2604][204,2760]`、图标 `[69,2621][137,2689]`、文字「卷」`[83,2715][121,2759]`；系统导航栏 `[274,2674][949,2776]` ⇒ **文字行整段落在导航栏内** |

### 1.3 根节点审计（本次新跑，结论决定方案形态）

对 49 个 `@Entry` 的 `build()` 根节点做了脚本审计：

| 项 | 结果 |
|---|---|
| 根节点类型 | `Column()` × 45；`Stack({ alignContent: Alignment.BottomEnd })` × 4（`ClassroomPage` / `DdlPage` / `EclassActivityPage` / `SchedulePage`） |
| 显式尺寸 | **49/49** 都有 `.width('100%').height('100%')`（其中 9 个设置子页把属性写在闭合行 `}.width('100%').height('100%').backgroundColor(...)` 上） |
| **根背景** | **37/49 有**；**12 个没有**（见下表）——这 12 页必须补根背景，否则 padding 区域会露出窗口底色 |
| 根上已有 `padding` | **仅 `Index`**（`{ top: this.topInset }`） |
| 根上已有 `expandSafeArea` | **仅 `Index`** |
| 根上已有 `position` | **0** |
| 未注册在 `main_pages.json` 的 `@Entry` | **仅 `WidgetPage`**（它是桌面卡片 `src`，见 `resources/base/profile/form_config.json`） |

**12 个根节点无 `backgroundColor` 的页面**（审计逐页核过）：

| 类别 | 页面 | 现状 | 处置 |
|---|---|---|---|
| Stack 根，背景在**内层 Column** | `ClassroomPage`（内层 `:705-706`）、`DdlPage`（内层 `:437`）、`EclassActivityPage`、`SchedulePage`（内层 `:1529-1530`） | 根 Stack 只有 `.width('100%').height('100%')` | **根上补一行同色 `backgroundColor`**，内层不动（最小改动） |
| Column 根，**整页无背景** | `CardLoginPage`、`CasLoginProbe`、`CasProbePage`、`EclassLoginPage`、`LibLoginPage`、`LoginPage`、`SeatProbePage`、`WebShellPage` | 根只有 `.width('100%').height('100%')` | 根上补 `backgroundColor(this.p()/this.tk().background)` |

> ⚠️ 第二类 8 页补背景是**用户可见的观感变化**（原先透出窗口底色，现在铺主题背景色）——这正是"背景铺满"的要求（对齐原版 edge-to-edge），但必须写进 alpha 说明并在 SA-3 里逐页截图确认。


⇒ **追加两行属性不会与任何既有根属性冲突**；也**不需要**引入新父容器。

### 1.4 双模式页（本次新核实的关键约束）

`Index.ets` 内嵌了 10 个页面，其中 **8 个同时注册在 `main_pages.json` 且被 `pushUrl` 过**：

| 页面 | `Index` 内嵌 | 在 `main_pages.json` | 被 push 次数 | 已有 `isEmbedded` |
|---|---|---|---|---|
| `SchedulePage` | ✅ `:314` | ✅ | 10 | ✅ `:108` |
| `MePage` | ✅ `:358` | ✅ | 9 | ✅ `:58` |
| `DdlPage` | ✅ `:326` | ✅ | 5 | ✅ `:54` |
| `SeatPage` | ✅ `:370` | ✅ | 4 | ✅ `:74` |
| `EclassActivityPage` | ✅ `:334` | ✅ | 4 | ✅ `:47` |
| `ClassroomPage` | ✅ `:342` | ✅ | 2 | ✅ `:83` |
| `ShuttlePage` | ✅ `:350` | ✅ | 0（仍注册） | ✅ `:87` |
| `CommunityPage` | ✅ `:385` | ✅ | 1 | ❌ **需新增** |
| `MapPage` / `WorldWebPage` | ✅ | ❌ 不注册、无 `@Entry` | — | 不涉及（**不改**） |

> ⚠️ `data/ThemeStore.ts:44-50` 已有明确警告：**"@Entry 页加 @Prop 有运行时警告"**（`SeatPage` 的注释）。所以 `isEmbedded` 必须保持**无装饰器的普通成员**（现状），本设计**不给任何 @Entry 页新增 `@Prop`**；`@StorageLink` 在双模式 @Entry 页上已被 `SeatPage` 实证可用（`STORAGE_SEAT_RETRY`）。

---

## 2. Android 原版对照（外貌特征，逐条可核）

### 2.1 是不是全屏沉浸

**是。** `features/.../MainActivity.kt`：

```kotlin
WindowCompat.setDecorFitsSystemWindows(window, false)   // = edge-to-edge，内容延伸到状态栏/导航栏下
```

- **没有** `enableEdgeToEdge()`（用的是等价的 `WindowCompat` 写法）。
- 主题 `features/common/src/main/res/values/themes.xml`：`Theme.BIT101` 继承 `android:Theme.Material.Light.NoActionBar`，**只设 `android:windowBackground`**，**没有** `windowTranslucentStatus` / `statusBarColor` / `navigationBarColor` / `windowDrawsSystemBarBackgrounds` ⇒ 系统栏颜色交给 Compose 侧的 edge-to-edge 默认（透明）。
- 结论：**原版 = 全屏沉浸 + 透明系统栏 + 组件级 inset 避让**，与鸿蒙现状（`setWindowLayoutFullScreen(true)` + 透明状态栏）**方向一致**。

### 2.2 状态栏 / 导航栏是"透明延伸"还是"让位"

**透明延伸（背景铺满），可交互内容让位。** 版本已核：`features/common/build.gradle:62` `material3:1.2.0-rc01`（该版本起 `ScaffoldDefaults.contentWindowInsets = WindowInsets.systemBars`、`TopAppBarDefaults.windowInsets = systemBars.only(Horizontal + Top)`、`NavigationBarDefaults.windowInsets = WindowInsets.navigationBars`）。

| 原版位置 | 做法 | 外貌特征 |
|---|---|---|
| 顶栏（`SettingPage.kt:34-45` `Scaffold(topBar = { TopAppBar(...) })`，注释直接写「沉浸式状态栏」） | `TopAppBar` 默认吃掉 `statusBars` inset | **顶栏背景一路铺到状态栏下**，标题与返回键在状态栏**下方**；状态栏区域看到的是顶栏/页面背景色，不是黑条 |
| 底栏（`IndexScreen.kt:118-128` `Scaffold(bottomBar = { IndexScreenNavBar() })`，用 M3 `NavigationBar`） | `NavigationBar` 默认 `windowInsets = navigationBars`，内部 `Row` 加 `windowInsetsPadding`，**`Surface` 背景铺满含 inset 的整块** | **底栏背景一路铺到屏幕底边（导航栏下方）**，图标与文字在导航栏**上方**；导航栏区域看到的是底栏底色（`surfaceContainer`），不是黑条 |
| 内容区 | `Scaffold` 默认 `contentWindowInsets = systemBars`；`IndexScreen.kt:130` 显式取 `paddingValues.calculateBottomPadding()` 喂给 `NavHost.padding(bottom = …)` | 内容不进入系统栏区域 |
| 非 Scaffold 的顶层路由 | `MainApp.kt:155-213` 逐个 `Box(modifier = Modifier.navigationBarsPadding())`（`UserScreen/PosterScreen/PostEditScreen/ReportScreen/CampusServiceScreen/StudySpotDetailScreen/ScoreScreen/MessageScreen/MyFollowListScreen`） | 这些页**只避让底部**；顶部靠各自顶栏组件 |
| 贴底工具栏 | `SeatMapScreen.kt:366/417` `Modifier.navigationBarsPadding().padding(horizontal=16, vertical=10)` | 工具栏内容上抬，背景贴底 |
| 顶部提示条 | `IndexScreen.kt:186` `Bit101DegradedBanner` 用 `.statusBarsPadding()` | 提示条在状态栏下方 |
| 自定义底栏组件 | `features/common/.../NavigationBars.kt`（M3 源码拷贝）：`Surface { Row(Modifier.windowInsetsPadding(windowInsets).height(80.dp)) }`，`windowInsets` 默认 `NavigationBarDefaults.windowInsets` | 与 M3 同构：**背景含 inset、内容不含** |

### 2.3 结论（对鸿蒙的硬要求）

1. **不改窗口模式**（保持全屏沉浸）—— 否则与原版外貌不符。
2. **顶/底背景必须铺到系统栏下**，只有可交互内容让位。
3. **底栏 = 背景铺到导航栏下 + 图标文字在导航栏上**（不是"底栏整体上移、下面留一条页面背景"）。
4. 鸿蒙现有差异（不在本批）：底栏高 56（鸿蒙）vs M3 默认 80（原版）；底栏底色 `surfaceElevated`（鸿蒙）vs `surfaceContainer`（原版）——**本批不动配色与高度**，只做安全区。

---

## 3. 方案选型

### 3.1 三条路对比

| | A. 改非全屏（去掉 `setWindowLayoutFullScreen(true)`） | **B. 保持全屏 + `bottomInset` + 所有页统一 padding（推荐）** | C. `expandSafeArea` + 组件级 safeArea API |
|---|---|---|---|
| 修好顶部 | ✅ 系统自动让位 | ✅ 每页根节点 padding | ❌ **不成立**：`expandSafeArea` 是"向外扩"的反向操作；ArkUI 通用组件**没有**"自动避让安全区"的属性（`safeAreaPadding` 只存在于 `Navigation`/`NavDestination` 这类容器，本仓 router 页面用不上；本次未能在本地 SDK 声明里核实，见 §12-3） |
| 修好底部 | ✅ | ✅ 底栏自己 padding-bottom | ❌ 同上 |
| 与原版外貌 | ❌ **顶部/底部会出现系统栏色带**，背景不再铺到状态栏下；`statusBarColor:'#00000000'` 失去意义；**推翻 `Index` 已实现的 `expandSafeArea(TOP)`** | ✅ 与原版同构（背景延伸 + 内容让位） | — |
| 改动面 | 1 行（看似最小） | 47 页 × 同一段（机械、可用脚本 + 栅栏兜住） | — |
| 风险 | **全 App 49 页视觉同时变化**；且鸿蒙非全屏时系统栏区域取窗口底色，深浅主题下可能出现黑/白条（未验，风险不可控） | 视口高度变化（§10 回归面），但语义正确、可逐页验 | — |
| 兼容性 | 与 `Index` 现有实现冲突 | **与 `Index` 现有实现同构**（同一段代码，已在这台真机验过"背景延伸 + 内容下压"） | — |

### 3.2 结论：**选 B**

理由（按权重）：

1. **与原版一致**（§2）：原版就是 edge-to-edge + 组件级 inset 让位；A 会把鸿蒙改成另一种形态。
2. **与既有实现同构、风险已知**：`Index.ets:404` 的 `padding + expandSafeArea` 组合**已经在这台设备上验过**；B 只是把同一段复制到 47 个根节点，不引入新机制。
3. **A 的风险不可控且收益为负**：49 页视觉同时变、状态栏透明设置失效、深浅主题可能出现色带；而且它"改 1 行"省下的工作量，会在"逐页验视觉"上全部还回来。
4. **C 无法独立成立**（组件级自动避让 API 在 router 页面模型下不可用）。

### 3.3 B 的两种落地形态：内联 vs 包装容器 —— **选内联**

| | 内联（在原根节点追加两行属性）**✅** | 包装（`SafeAreaContainer { 原根节点 }`） |
|---|---|---|
| 背景铺到系统栏下 | ✅ padding 区域仍属根节点：37 页零成本；**12 页补一行 `backgroundColor`** | ❌ padding 区域属容器，**容器不知道页面背景色** ⇒ 49 页都要把背景色传进去（多一行、且同样可能漏） |
| 根节点语义 | 不变（仍是 `Column` / `Stack`） | 根变成自定义组件，父容器类型与对齐需重新确认 |
| 每页改动 | 2 行属性 + 2 个 `@StorageLink` + 1 个 `safePadding()` 方法（+ 12 页各 1 行背景） | 1 行包裹 + 背景色入参 + 可选 prop |
| 栅栏难度 | 低（查固定字符串） | 低 |

**决定性证据**：包装方案的"省事"是假的——它把"12 页缺背景"变成"49 页必须传背景"；而内联方案里 padding 区天然由根节点自己的 `backgroundColor` 覆盖。

---

## 4. 统一接入方式

### 4.1 键与读取（I/O 只在 `EntryAbility`）

```ts
// data/ThemeStore.ts（既有文件，追加一个键；不改 STORAGE_TOP_INSET）
/** AppStorage 键：底部安全区高度（vp）= 系统导航栏高度。由 EntryAbility 写入。 */
export const STORAGE_BOTTOM_INSET: string = 'ui_bottom_inset';
```

```ts
// entryability/EntryAbility.ets —— publishTopInset 升级为 publishInsets
private publishInsets(win: window.Window): void {
  try {
    const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
    const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
    const sysTop: number = px2vp(sys.topRect.height);
    const cutTop: number = cutout.visible ? px2vp(cutout.topRect.height) : 0;
    const sysBottom: number = px2vp(sys.bottomRect.height);
    const cutBottom: number = cutout.visible ? px2vp(cutout.bottomRect.height) : 0;
    const top: number = Math.max(sysTop, cutTop);
    const bottom: number = Math.max(sysBottom, cutBottom);
    AppStorage.setOrCreate<number>(STORAGE_TOP_INSET, top);
    AppStorage.setOrCreate<number>(STORAGE_BOTTOM_INSET, bottom);
    // ⚠️ B0 判据靠这行：sysBottom 必须 > 0，否则改读 TYPE_NAVIGATION（见 §12-1）
    hilog.info(DOMAIN, 'testTag',
      'insets sysTop=%{public}d cutTop=%{public}d sysBottom=%{public}d cutBottom=%{public}d use top=%{public}d bottom=%{public}d',
      Math.round(sysTop), Math.round(cutTop), Math.round(sysBottom), Math.round(cutBottom),
      Math.round(top), Math.round(bottom));
  } catch (e) {
    // 拿不到就退回 0：至少不比改之前差（顶部已生效的那部分保持不变）
    AppStorage.setOrCreate<number>(STORAGE_TOP_INSET, 0);
    AppStorage.setOrCreate<number>(STORAGE_BOTTOM_INSET, 0);
    hilog.warn(DOMAIN, 'testTag', 'get avoid area fail: %{public}s', JSON.stringify(e));
  }
}
```

- **写入时机**：① 现有 `setWindowLayoutFullScreen(true)` 之后立刻调一次（保持现状）；② **新增**：`windowStage.loadContent(...)` 的成功回调里再调一次（部分设备要等内容上屏才报避让区，幂等，值不变就不触发重渲染——`@StorageLink` 对同值写入不刷新）。
- **可选 P1**：`win.on('avoidAreaChange', cb)` 订阅，只在 `SYSTEM`/`CUTOUT` 变化时重发（旋转/折叠/分屏）。**不订阅键盘**（`TYPE_KEYBOARD` 不在 `SYSTEM` 里，且订阅键盘会引入"输入框被顶起"的新行为）。若该事件在目标 SDK 不可用 ⇒ 退化为"启动时读两次"，不影响本批正确性（§12-2）。
- **分层**：`EntryAbility` 是唯一 I/O 点；页面只 `@StorageLink` 消费；**`corelogic/` 不参与**（安全区读取是 I/O，不进纯逻辑层）。

### 4.2 页面侧统一片段（④ 两行 47 页逐字相同；⑤ 仅 12 页）

```ts
// ① import（与既有 ThemeStore import 合并成一行）
import { STORAGE_DARK, STORAGE_PALETTE, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, getPalette } from '../data/ThemeStore.ts';

// ② 成员（放在既有 @StorageLink 旁边；双模式页的 isEmbedded 保持无装饰器）
@StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
@StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;

// ③ 方法（页面里 build()/@Builder 禁局部变量 ⇒ 派生值走方法）
/** 安全区避让：背景由根节点 backgroundColor 铺到系统栏下，可交互内容让位。 */
private safePadding(): Padding {
  return { top: this.topInset, bottom: this.bottomInset };
}

// ④ build() 根节点属性链末尾追加**这两行，47 页逐字一致**
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

// ⑤ 仅 12 页（§1.3）：根节点**没有** backgroundColor 的，补一行（否则 padding 区域露窗口底色）
    .backgroundColor(this.p().background)   // 或 this.tk().background，与该页既有语义色一致
```

> ⑤ 的 12 页 = 4 个 Stack 根（背景在内层 Column，根上补同色）+ 8 个整页无背景的 Column 根。**内层节点的背景一律不动**（最小改动）。

**双模式页（8 个）的唯一差异**在方法体：

```ts
private safePadding(): Padding {
  // 内嵌在 Index 里时 Index 已经避让（顶部 padding + 底栏 bottomInset），不能再叠一次
  if (this.isEmbedded) {
    return { top: 0, bottom: 0 };
  }
  return { top: this.topInset, bottom: this.bottomInset };
}
```

> 根节点那两行**仍然是逐字相同的字符串** ⇒ 栅栏只需要一个匹配串。

**退化方案（若 `Padding` 返回类型在 ArkTS 编译不过）**：把方法换成内联字面量，栅栏白名单接受两个字符串之一：
- 纯路由页：`.padding({ top: this.topInset, bottom: this.bottomInset })`
- 双模式页：`.padding({ top: this.isEmbedded ? 0 : this.topInset, bottom: this.isEmbedded ? 0 : this.bottomInset })`

（`Index.ets:404` 的 `.padding({ top: this.topInset })` 已证明**内联字面量可用**；`Padding` 作为 `padding(value: Padding)` 的形参类型也是公开 interface，返回它不违反"禁对象字面量作类型注解"——那条铁律禁的是 `let x: {a: number}` 这种匿名类型注解。）

### 4.3 为什么"不会漏"（三道保障）

1. **名单由机器生成**：`tools/test-safepage.mjs` 读 `entry/src/main/resources/base/profile/main_pages.json`（48 条）→ 去掉 `pages/Index` → **47 条**。不手抄清单，**新增路由自动进名单**（以后加页面忘了避让，测试立刻红）。
2. **匹配串唯一**：每页只需命中两个固定字符串（`.padding(this.safePadding())` 与 `expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])`）+ 两个 `@StorageLink` + 一个 `private safePadding()`。**命中数必须恰好 1**（多了说明重复挂）。
3. **反向断言**：`pages/WidgetPage.ets` **不得**出现 `safePadding` / `STORAGE_BOTTOM_INSET`（卡片窗口由系统布局）；`pages/Index.ets` **不得**出现 `.padding({ top: this.topInset, bottom:`（底部避让归底栏，Index 根不加 bottom padding）。

### 4.4 栅栏 `tools/test-safepage.mjs` 断言清单

| # | 断言 | 对象 |
|---|---|---|
| G1 | `data/ThemeStore.ts` 导出 `STORAGE_BOTTOM_INSET = 'ui_bottom_inset'` | ThemeStore |
| G2 | `EntryAbility.ets` 里 `STORAGE_BOTTOM_INSET` 写入存在、`bottomRect` 被读取、`publishInsets` 被调用 ≥1 次 | EntryAbility |
| G3 | `main_pages.json` 逐条（除 `Index`）对应文件含 2 个 `@StorageLink` + `private safePadding()` + 根节点两行（命中数各 = 1） | 47 页 |
| G4 | 8 个双模式页的 `safePadding()` 方法体内含 `isEmbedded` | 8 页 |
| G5 | `CommunityPage.ets` 有 `isEmbedded` 成员，且 `Index.ets` 构造它时传 `isEmbedded: true` | 2 文件 |
| G6 | `WidgetPage.ets` 不含 `safePadding` / `STORAGE_BOTTOM_INSET` | WidgetPage |
| G7 | `Index.ets` 仍有 `.padding({ top: this.topInset })` + `expandSafeArea(..., [SafeAreaEdge.TOP])`，且**没有** bottom padding | Index |
| G8 | `BottomNavBar.ets` 含 `@StorageLink(STORAGE_BOTTOM_INSET)` 且根 `Column` 有 `.padding({ bottom: this.bottomInset })`、内层 `Row` 仍 `.height(56)` | BottomNavBar |
| G9 | 47 页里**没有**任何页把 `expandSafeArea` 的 edges 写成只有 TOP（防漏改一半） | 47 页 |
| G10 | `SchedulePage.ets` 的 `visibleDays` / `buildColumn(col.dow)` / 时间线 `lineWeight` 相关行**未被改动**（对比基线特征串：`visibleDaysOf(`、`buildColumn(col.dow)`、`timeLineTop`） | S05 回归 |
| **G11** | 47 页的**根节点属性链**里必须有 `backgroundColor`（原本没有的 12 页必须已补） | 47 页 |

> 栅栏是**静态源码断言**（Node 直接读文件，不碰设备），与本仓既有 `test-*` 同一套路；登记进 `tools/run-tests.sh` 的 `suites`。

---

## 5. 底栏处理

### 5.1 目标外貌（对齐原版 M3 `NavigationBar`）

- 底栏**背景**（`surfaceElevated`）一路铺到屏幕底边（导航栏之下）。
- 图标/文字在导航栏**之上**，不被 `◁ ○ □` 压住。
- 上边 0.5vp `outlineVariant` 细线位置不变。

### 5.2 改法（`components/shell/BottomNavBar.ets`）

```ts
import { STORAGE_DARK, STORAGE_PALETTE, STORAGE_BOTTOM_INSET, getPalette } from '../../data/ThemeStore.ts';

@Component
export struct BottomNavBar {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';
  /** 底部安全区（系统导航栏高度，vp）。背景铺到导航栏下，内容上抬。 */
  @StorageLink(STORAGE_BOTTOM_INSET) private bottomInset: number = 0;
  // …既有成员不变…

  build() {
    Column() {
      Row() {
        ForEach(this.items, (m: ShellModule) => { /* 既有单项，一字不改 */ }, (m: ShellModule) => m.key)
      }
      .width('100%')
      .height(56)                      // 既有高度不变
    }
    .width('100%')
    .padding({ bottom: this.bottomInset })   // ★ 背景含 padding 区 ⇒ 铺到导航栏下；内容上抬
    .backgroundColor(this.tk().surfaceElevated)
    .border({ width: { top: 0.5 }, color: this.tk().outlineVariant })
  }
}
```

要点：

- **只多一层 `Column` 包裹**（原根是 `Row`）。`Row` 的 `.height(56)`、单项 `layoutWeight(1)`、点击与无障碍文本**全部不动**。
- `.border({width:{top:0.5}})` 挂在 `Column` 上，仍然只画上边 ⇒ 细线位置不变。
- **`Index` 根节点不加 bottom padding**：`Index` 的内容区（`Stack().layoutWeight(1)`）会因为底栏变高而自动缩短 ⇒ 内嵌的 10 个页面自动避开导航栏，**不需要各自再处理**。
- `Index` 的 `expandSafeArea` **保持只有 TOP**（§4.4 G7 断言）：底栏背景铺满靠的是它自己的 `backgroundColor` + `padding`，不需要 `Index` 根再扩。

### 5.3 底栏判据

- 底栏文字 bounds 上界 **< 2674**（设备 px）。
- 底栏背景色块一直铺到 y=2776（截图：无黑边/白边，导航键浮在底栏底色上）。
- 选中胶囊、图标、细线位置与改前**逐像素一致**（仅整体上移 `bottomInset`）。

---

## 6. 文件清单

### 6.1 新增（3 个）

| # | 相对路径 | 作用 |
|---|---|---|
| 1 | `tools/test-safepage.mjs` | 静态栅栏 G1–G10（名单从 `main_pages.json` 生成） |
| 2 | `docs/safe-area-fix-arch.md` | 本文件 |
| 3 | `docs/safe-area-flow.mermaid` | inset 数据流图（与 §7 同源） |

### 6.2 修改（5 个 + 47 页）

| # | 相对路径 | 改动要点 |
|---|---|---|
| 1 | `entry/src/main/ets/data/ThemeStore.ts` | 追加 `STORAGE_BOTTOM_INSET`（**不动** `STORAGE_TOP_INSET`） |
| 2 | `entry/src/main/ets/entryability/EntryAbility.ets` | `publishTopInset` → `publishInsets`（读 `bottomRect`、写两个键、全量避让区日志）；`loadContent` 成功后再发一次；（P1）订阅 `avoidAreaChange` |
| 3 | `entry/src/main/ets/components/shell/BottomNavBar.ets` | 外层 `Column` + `.padding({ bottom: this.bottomInset })` |
| 4 | `tools/run-tests.sh` | `suites` 追加 `test-safepage` |
| 5 | `AppScope/app.json5` | `versionCode 73 → 74`、`versionName 1.0.0-alpha.74` |
| 6 | `docs/ROADMAP.md`、`docs/parity-gap/08-theme-widget-platform.md` | 批次条目 + 平台类对照项（安全区/沉浸式，状态由 ⚠️/❌ 改 ✅ 并附 file:line） |

### 6.3 47 个页面（改法一致：§4.2 的 ①②③④；其中 12 页另做 ⑤）

**A 类 · 纯路由页（39 个）**——`safePadding()` 直接返回两个 inset：

```
LoginPage ExamPage CasLoginProbe CasProbePage SpotDetailPage SettingsPage
AccountSettingsPage AppearanceSettingsPage ScheduleSettingsPage DdlSettingsPage
ScoreSettingsPage FreeClassroomSettingsPage PageEntriesPage CampusServicesPage
StorageDiagnosticsPage TimeTablePage EclassLoginPage WebShellPage LibBorrowPage
LibLoginPage CardPage CardLoginPage NetPage NfcPage OverlayPage NotifyListPage
NotifySettingsPage SeatMapPage SeatProbePage SeatMonitorPage ScorePage AboutPage
WebServicesPage SearchPage CampusMapPage TeachingAdjustmentPage DiagnosticsPage
CacheCleanPage MessagePage
```

**B 类 · 双模式页（8 个）**——`safePadding()` 带 `isEmbedded` 门控；`CommunityPage` 额外新增 `isEmbedded` 成员 + `Index.ets:385` 传 `isEmbedded: true`：

```
SchedulePage ClassroomPage ShuttlePage DdlPage EclassActivityPage MePage SeatPage CommunityPage
```

**C 类 · 需补根背景的 12 页**（在 A/B 类之上多做 §4.2 的第 ⑤ 步）：

```
Stack 根（背景在内层 Column，根上补同色）：ClassroomPage DdlPage EclassActivityPage SchedulePage
整页无背景（根上补主题背景色）：CardLoginPage CasLoginProbe CasProbePage EclassLoginPage
                              LibLoginPage LoginPage SeatProbePage WebShellPage
```

> 根节点类型提醒（4 个 `Stack` 根都在 B 类）：`ClassroomPage` / `DdlPage` / `EclassActivityPage` / `SchedulePage` 的根是 `Stack({ alignContent: Alignment.BottomEnd })`，追加的两行挂在**这个 Stack 的属性链末尾**（在 `.width('100%').height('100%')` 之后），FAB 仍在 `Stack` 内 `BottomEnd` ⇒ FAB 随内容区上移 `topInset`（正确行为）。

### 6.4 明确不改

`pages/Index.ets`（只复核，不改 top 逻辑）、`pages/WidgetPage.ets`（卡片窗口）、`pages/MapPage.ets` / `pages/WorldWebPage.ets`（仅内嵌、无 `@Entry`）、`corelogic/*`（全部）、`ScheduleTint`、`SchedulePage` 的 `visibleDays`/列身份/时间线与考试覆盖层坐标、`BottomNavBar` 的配色与 56 高度、`EntryAbility` 的 `setWindowSystemBarProperties`（状态栏图标深浅逻辑）、`module.json5` / `main_pages.json`。

---

## 7. 数据流与接口

```mermaid
flowchart TD
    A["EntryAbility.onWindowStageCreate"] --> B["win.setWindowLayoutFullScreen(true)"]
    B --> C["win.setWindowSystemBarProperties(透明状态栏)"]
    C --> D["publishInsets(win)"]
    D --> E["getWindowAvoidArea(TYPE_SYSTEM / TYPE_CUTOUT)"]
    E --> F["top = max(sys.topRect, cutout.topRect)<br/>bottom = max(sys.bottomRect, cutout.bottomRect)"]
    F --> G["AppStorage: ui_top_inset / ui_bottom_inset"]
    G --> H["@StorageLink 订阅（47 页 + Index + BottomNavBar）"]
    H --> I["页面根节点 .padding(this.safePadding())<br/>+ .expandSafeArea(TOP, BOTTOM)"]
    H --> J["BottomNavBar 外层 Column<br/>.padding({ bottom: bottomInset })"]
    I --> K["背景铺到系统栏下（根 backgroundColor 覆盖 padding 区）<br/>可交互内容让位"]
    J --> L["底栏背景铺到导航栏下<br/>图标文字在导航栏上"]
    D -.P1.-> M["win.on('avoidAreaChange') 旋转/折叠时重发（不订阅键盘）"]
    M --> G
```

**接口（签名级）**

```ts
// data/ThemeStore.ts
export const STORAGE_TOP_INSET: string = 'ui_top_inset';       // 既有，不改
export const STORAGE_BOTTOM_INSET: string = 'ui_bottom_inset'; // 新增

// entryability/EntryAbility.ets（私有，仅本类用）
private publishInsets(win: window.Window): void;

// 47 页 + Index + BottomNavBar
@StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
@StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
private safePadding(): Padding;   // 纯路由页：{top: topInset, bottom: bottomInset}；双模式页：isEmbedded ? 0 : …
```

**不变量（跨文件约定）**

- 单位一律 **vp**（`px2vp` 在 `EntryAbility` 里换算一次，页面不再换算）。
- 两个键**只由 `EntryAbility` 写**；页面只读。
- 页面**不得**用 `AppStorage.get` 同步读（会丢响应式）；必须 `@StorageLink`。
- `bottomInset` **不含键盘高度**（本批不订阅 `TYPE_KEYBOARD`）。

---

## 8. 任务列表（按实现顺序，5 个）

> 每任务结束时 `bash tools/run-tests.sh` 必须全绿；**不碰设备**（真机判据由 QA 执行，本文档给编号与命令口径）。

### T01 —— 底座：inset 发布 + 栅栏骨架（P0，0.5 天，无依赖）

- **源文件**
  - 修改 `entry/src/main/ets/data/ThemeStore.ts`（加 `STORAGE_BOTTOM_INSET`）
  - 修改 `entry/src/main/ets/entryability/EntryAbility.ets`（`publishInsets` + `loadContent` 后再发一次 + 全量避让区日志）
  - 新增 `tools/test-safepage.mjs`（先实现 G1/G2/G6/G7/G8 + 名单生成；G3/G4/G5/G9/G10 先按"已知缺口"标红并 `TODO` 注释，**T03/T04 完成后再去掉**）
  - 修改 `tools/run-tests.sh`（登记 `test-safepage`）
- **依赖**：无
- **验收判据**：**B0**（真机日志 `sysBottom>0`；若为 0 按 §12-1 改读 `TYPE_NAVIGATION`）；栅栏 G1/G2 绿；`AppScope/app.json5` **本任务不动**（版本在 T05 统一改）。
- **风险点**：`px2vp` 换算必须只做一次；`loadContent` 回调里再发一次是**幂等**的（同值不触发刷新），不要用 `setOrCreate` 之外的写法。

### T02 —— 底栏 + 2 页试点（P0，0.75 天，依赖 T01）

- **源文件**
  - 修改 `entry/src/main/ets/components/shell/BottomNavBar.ets`（外层 `Column` + bottom padding）
  - 修改 `entry/src/main/ets/pages/SettingsPage.ets`（**有根背景**的纯路由页代表，且是用户点名的遮挡现场）
  - 修改 `entry/src/main/ets/pages/LoginPage.ets`（**无根背景**的纯路由页代表 ⇒ 顺带验证第 ⑤ 步补背景）
  - 修改 `tools/test-safepage.mjs`（G8 + G11 骨架 + 2 页纳入 G3 白名单）
- **依赖**：T01
- **验收判据**：**SA-1 / SA-2 / SA-3 / SA-4 / SA-11**（真机，QA）；**SA-8**（卡片不变）；栅栏 G8 绿。
- **风险点**：**这一步要回答"只加 `padding` 够不够、`expandSafeArea` 是否必需"**（§12-4）。若真机显示只加 padding 背景就已铺满，则 47 页统一**保留两行**（与 `Index` 一致，避免两套写法分叉）；若 `expandSafeArea` 造成某页高度异常，则改为按页处理并在文档记差异。**试点必须覆盖"有背景"与"无背景"各一页**，否则第 ⑤ 步的问题会拖到 45 页铺开之后才暴露。

### T03 —— 铺开剩余 45 页 + 12 页补背景（P0，1.0 天，依赖 T02）

- **源文件**
  - 修改 37 个 A 类纯路由页（39 − T02 已做的 2 个）
  - 修改 8 个 B 类双模式页（**同批带 `isEmbedded` 门控**，不留中间态）
  - 12 个 C 类页补根背景（4 个 Stack 根 + 8 个无背景 Column 根）
  - 修改 `tools/test-safepage.mjs`（G3 全量、G4、G9、G11）
- **依赖**：T02
- **验收判据**：栅栏 G3/G4/G9/G11 全绿；**SA-1 逐页**、**SA-3 逐页截图**（QA 按 §9 清单）。
- **风险点**：**用脚本生成改动再人工复核**，不要手敲 45 次（易漏 `import` 或把属性挂到内层节点）。改动必须是"根节点属性链末尾追加"，**不得**改动任何内层节点；双模式页的门控必须在同一次改动里落地（否则内嵌态会双重避让）。

### T04 —— 复核与收口（P1，0.75 天，依赖 T03）

- **源文件**
  - 修改 `entry/src/main/ets/pages/CommunityPage.ets`（新增 `isEmbedded` 成员）+ `entry/src/main/ets/pages/Index.ets`（`:385` 传 `isEmbedded: true`）
  - 修改 `entry/src/main/ets/pages/CardPage.ets`、`pages/LibBorrowPage.ets`、`pages/SeatPage.ets`（**只复核** `.position({x:0,y:0})` 全屏遮罩在 padding 后的表现，按 §10.2 决定是否调整）
  - 修改 `tools/test-safepage.mjs`（G5、G10）
  - 扫描 47 页的 `onAreaChange` / `onSizeChange`（§10.1-2 的人工复核项），把结论写进 `docs/safe-area-verify.md`
- **依赖**：T03
- **验收判据**：**SA-5**（内嵌态不重复避让：嵌入时顶部第一行 bounds 与改前一致）；**SA-10**（S05 网格/时间线坐标不变）；栅栏 G5/G10 绿。
- **风险点**：**`CommunityPage` 的 `isEmbedded` 必须是普通成员（不带 `@Prop`）**——`ThemeStore.ts:44-50` 已记录"@Entry 页加 @Prop 有运行时警告"。

### T05 —— 版本、文档与验收清单（P1，0.5 天，依赖 T04）

- **源文件**
  - 修改 `AppScope/app.json5`（`73 → 74` / `1.0.0-alpha.74`）
  - 修改 `docs/ROADMAP.md`（alpha.74 批次条目）
  - 修改 `docs/parity-gap/08-theme-widget-platform.md`（平台类对照项：安全区/沉浸式，附 Android 与鸿蒙 file:line）
  - 新增 `docs/safe-area-verify.md`（真机验收清单：47 页逐页 bounds 检查表 + 判据编号 + 截图对照位）
  - （P1 可选）`EntryAbility.ets` 订阅 `avoidAreaChange`（旋转/折叠跟随）
- **依赖**：T04
- **验收判据**：**SA-6 / SA-7 / SA-9**；`bm dump` 版本 = 74 / `1.0.0-alpha.74`。
- **风险点**：文档里的证据必须写 **file:line**，不写"已实现"。

**总计**：约 3.5 人天；关键路径 `T01 → T02 → T03 → T04 → T05`。

---

## 9. 可证伪验收判据（真机，QA 执行）

| # | 判据 | 怎么量（设备 px，density≈3.4） |
|---|---|---|
| **B0** | 避让区读对了 | 启动日志 `insets sysTop=… cutTop=… sysBottom=… cutBottom=… use top=… bottom=…`；**`sysBottom > 0`**（若为 0 ⇒ 按 §12-1 改读 `TYPE_NAVIGATION`） |
| **SA-1** | 每个子页顶部不被状态栏遮 | 该页顶部**首个可交互元素/标题**的 bounds **下界 > 195**（状态栏下界）。设置索引页「账号设置」从 `[80,152][1124,204]` 变为下界 > 195 且完整可见 |
| **SA-2** | 底栏不被导航栏遮 | 底栏 6 个 Tab 的**文字** bounds **上界 < 2674**；图标同理；`◁ ○ □` 与「卷 图 网 话 我 座」**不再同行** |
| **SA-3** | 背景铺满 | 截图：顶部状态栏区域 = 该页背景色（不是黑/白条）；底部导航栏区域 = 底栏 `surfaceElevated`（不是黑条）。与原版截图并排对照。**12 个补过根背景的页面（§1.3）必须逐页截图**（它们改前透出的是窗口底色） |
| **SA-4** | 状态栏图标可读 | 浅色主题与深色主题各截一张，状态栏图标/时间可读；`setWindowSystemBarProperties` 与 `onConfigurationUpdate` 的深浅图标逻辑**未被改动**（改前改后一致） |
| **SA-5** | 内嵌页不双重避让 | `Index` 内嵌的 8 个双模式页：顶部第一行 bounds 与**改前完全一致**（没有多下一个 `topInset`）；切到这些页时内容区高度只少 `bottomInset`（底栏变高） |
| **SA-6** | 滚动区可滚到底 | 长列表页（`ExamPage` / `NotifyListPage` / `ScorePage` / `MessagePage` / `LibBorrowPage`）：滚到底，**最后一项完整可见且不被导航栏遮挡**；列表可见行数变少属预期 |
| **SA-7** | 键盘不引入新错乱 | 有输入框的页（`LoginPage` / `SearchPage` / `CardLoginPage` / `LibLoginPage`）：聚焦弹键盘时布局行为与改前一致（本批不订阅键盘，**不应**有新变化） |
| **SA-8** | 桌面卡片不变 | 桌面卡片（`WidgetPage`）外观与改前逐像素一致（它**不该**有任何安全区 padding） |
| **SA-9** | 旋转/折叠跟随（P1） | 若启用 `avoidAreaChange`：旋转后 inset 变化、页面跟随；若未启用：旋转后保持启动时的 inset（本批可接受，记为已知限制） |
| **SA-10** | S05 不回归 | 课表页：7 列/5 列的**列身份与课块位置不变**；时间线与考试覆盖层位置不变；仅整体下移 `topInset`、可视区变短。`test-s05grid` 全绿 |
| **SA-11** | 底栏本身不回归 | 选中胶囊、图标、上边 0.5vp 细线位置与改前逐像素一致（仅整体上移） |

---

## 10. 风险与回归面

### 10.1 通用回归面（47 页同时受影响）

1. **可用高度减少 ≈87vp**（顶 57 + 底 30）。后果：长列表可见行数变少；"恰好一屏"的页面可能出现滚动——**这是正确行为**（原来那部分被系统栏挡住）。需确认**没有页面把"一屏恰好放下"当作设计前提**（如登录页的 Web 区、座位图、`ShuttlePage` 的时刻表）。
2. **写死高度的容器**：根 padding 会让子容器按新高度布局。若某页在 `onAreaChange`/`onSizeChange` 里把高度写进 `@State` 后不再更新，可能出现一次性错位——**T04 需扫描 47 页的 `onAreaChange`/`onSizeChange` 并逐页结论**（本次未系统扫描）。
3. **12 页补根背景是观感变化**：`CardLoginPage` / `CasLoginProbe` / `CasProbePage` / `EclassLoginPage` / `LibLoginPage` / `LoginPage` / `SeatProbePage` / `WebShellPage` 改前整页透出**窗口底色**，改后铺主题背景色。符合"背景铺满"的要求，但必须写进 alpha 说明 + SA-3 逐页截图。
4. **`Scroll` + `.align(Alignment.Top)`**：本仓铁律是 `.align` 挂 `Scroll` 自身，**不受影响**（我们不动内层）。
5. **FAB / 悬浮层**：4 个 `Stack` 根页的 FAB 在 `Stack` 内 `BottomEnd`，padding 后随内容区上移——正确。
6. **不引入新绝对定位层**、不动 `Index` 的 FAB/详情互斥栅栏（`SchedulePage.ets` 根 Stack 内的 `if (this.isEmbedded && this.selected === null)`）。

### 10.2 硬编码/绝对定位清单（已全仓扫描 `.position(`，逐条结论）

| 位置 | 用法 | 安全区改动的影响 | 处置 |
|---|---|---|---|
| `CardPage.ets:209`、`LibBorrowPage.ets:264`、`SeatPage.ets:1003` | 全屏遮罩 `.width('100%').height('100%').backgroundColor('#66000000').position({x:0,y:0})` | 遮罩**只覆盖内容区**，状态栏/导航栏区域不再变暗 | **与原版一致**（原版 `Box(navigationBarsPadding())` 同样不覆盖导航栏）⇒ **不改**，记为 SA-1/SA-3 的观察项 |
| `SeatMapPage.ets:532/542/545`、`SeatPage.ets:1420/1425` | 座位标记 `.position({x: pm.leftPct, y: pm.topPct})`（容器内百分比） | **不受影响**（标记与底图同容器，容器等比缩小） | 不改；SA-6 顺带看一眼座位图是否仍完整可点 |
| `MapPage.ets:187/223` | `.position({x:'50%', y:'100%'})` / `{x:0, y:'100%'}`（仅内嵌页） | 底栏变高 ⇒ 内容区变短 ⇒ 贴底面板**上移**（正确：不再被导航栏压住） | 不改；SA-2 顺带看地图底部面板 |
| `MePage.ets:370` | `.position({x:56, y:56})`（头像内相对定位） | 不受影响 | 不改 |
| `SchedulePage.ets` 时间线/考试覆盖层 | **不用** `.position()`（S05 刻意选择，`:1385` 有注释） | padding 在根 ⇒ 网格 `Scroll` 视口变短；覆盖层在 `Scroll` 内容内、高度 `CELL_H*13` 固定 ⇒ **坐标不变** | **只加根 padding**，列身份/坐标一行不动（SA-10 + 栅栏 G10） |

### 10.3 其它风险

| 风险 | 说明 | 缓解 |
|---|---|---|
| `bottomInset` 读到 0 | 若 `TYPE_SYSTEM.bottomRect` 在该设备为 0 | T01 先打日志（B0）；为 0 则改读 `TYPE_NAVIGATION`（§12-1） |
| 双重避让 | 双模式页内嵌时 `Index` 已避让 | `isEmbedded` 门控 + 栅栏 G4 + 真机 SA-5 |
| 卡片被误改 | `WidgetPage` 是卡片 `src`，不在 `main_pages.json` | 名单天然排除 + 栅栏 G6 反向断言 + SA-8 |
| `expandSafeArea` 副作用 | 47 页新增该属性，若某页出现高度异常 | T02 试点先验；异常则按页处理并记录 |
| `@Prop` 警告 | 双模式 @Entry 页加 `@Prop` 有运行时警告（`ThemeStore.ts:44-50` 已记录） | `isEmbedded` 保持无装饰器；新增的只有 `@StorageLink`（`SeatPage` 已实证可用） |
| 状态栏图标被破坏 | 改窗口属性时误动 `setWindowSystemBarProperties` | 本批**不改**该调用；SA-4 专测 |
| 测试假绿 | 栅栏只查"字符串出现过" | 命中数必须 = 1；G9 防"只改一半"；G10 防误伤 S05 |

---

## 11. ArkTS 铁律提醒（本批相关）

| # | 铁律 | 本批的具体坑 |
|---|---|---|
| 1 | `build()`/`@Builder` 内**禁局部变量** | `safePadding()` 必须是**私有方法**，`build()` 里只能 `.padding(this.safePadding())` |
| 2 | 禁对象字面量作类型注解 | `safePadding(): Padding` 是**具名 interface 返回类型**，合法；禁止写 `let p: {top:number}` |
| 3 | 禁 `Object.assign` + 动态 `Record` | 不需要（本批不构造动态对象） |
| 4 | `Toggle` 不是 `Switch`、无 `TextField` | 本批不涉及 |
| 5 | `.align(Alignment.Top)` 挂 `Scroll` 自身 | 本批**不动任何 `Scroll`**；新增的 padding 挂在**根节点** |
| 6 | `export { type X }` 不进本地作用域 | `Padding` 若需 import 用 `import type`；本批建议**不 import**（`Padding` 是全局 ArkUI 类型） |
| 7 | `corelogic/` 禁 `@kit` | 本批**不改 `corelogic/`**；安全区 I/O 只在 `EntryAbility` |
| 8 | `Array.from({length})` 不可靠 | 不涉及 |
| 9 | `@Entry` 页加 `@Prop` 有运行时警告 | 双模式页的 `isEmbedded` **保持无装饰器**（T04 的 `CommunityPage` 同理） |
| 10 | 页面只消费 AppStorage 值，不做 I/O | `getWindowAvoidArea` 只在 `EntryAbility`；页面不许出现 `@kit.ArkUI` 的 `window` |

---

## 12. 待明确事项

| # | 事项 | 本方默认决策 | 改起来多便宜 | 需谁定 |
|---|---|---|---|---|
| 1 | **`TYPE_SYSTEM.bottomRect` 是否已含系统导航栏**（本设备） | 默认**含**（OpenHarmony 文档口径：`TYPE_SYSTEM` = 状态栏 + 导航栏）。T01 打全量日志验证；若 `sysBottom === 0`，改读 `window.AvoidAreaType.TYPE_NAVIGATION` 的 `bottomRect`（注意：该枚举成员是否存在**未在本地 SDK 声明里核实**，引入前先确认，否则编译失败） | 3 行 | 工程师 + QA（B0 判据） |
| 2 | **`window.on('avoidAreaChange')` 在目标 SDK 是否可用** | 默认**先不做**（T05 的 P1 可选项）；不可用时退化为"启动时读两次"，不影响本批正确性 | 10 行 | 工程师（查 SDK 声明） |
| 3 | **ArkUI 是否有通用组件级"自动避让安全区"API**（如 `safeAreaPadding`/`avoidSafeArea`） | 本次**未能核实**（本地无 HarmonyOS SDK 声明文件：`~/AppData/Local/Huawei/Sdk` 只有 `productConfig.json`）。默认按"只有 `expandSafeArea`（反向）"处理 ⇒ 选方案 B。**若 SDK 实际提供通用避让属性，方案 C 可让 47 页的改动缩减为"每页一行属性"，且天然响应式** | 核实后可能省掉 `safePadding()` 方法（每页少 3 行） | 工程师（查 SDK d.ts） |
| 4 | **只加 `padding` 是否已足够让背景铺到系统栏下**（`expandSafeArea` 是否必需） | 默认**两行都加**（与 `Index` 已验证的组合一致，避免两套写法分叉）；T02 试点确认 | 若可省，47 页各少一行 | QA（SA-3 截图） |
| 5 | **原版外貌与鸿蒙现状冲突时以谁为准** | **以原版（Android）为准**：顶/底背景铺到系统栏下、内容让位；底栏背景铺到导航栏下。但**底栏高度（56 vs M3 80）与底色（`surfaceElevated` vs `surfaceContainer`）的既有差异不在本批**，避免把安全区修复与配色/尺寸对齐混在一起 | — | 主理人（如认为要一并对齐，另开一批） |
| 6 | **全屏遮罩是否应覆盖系统栏区域**（`CardPage`/`LibBorrowPage`/`SeatPage` 的 `.position({x:0,y:0})` 遮罩） | 默认**不覆盖**（与原版 `navigationBarsPadding()` 行为一致）；若产品要求"弹窗时整屏变暗"，需把遮罩移到根节点之外或改用 `Stack` 根 + `expandSafeArea` | 中（3 页） | 主理人 |
| 7 | **旋转/折叠跟随**是否本批做 | 默认 P1（T05 可选）；不做时旋转后保持启动时 inset（现状即如此） | 10 行 | 主理人 |

> 除上述 7 条，其余已明确。**未发现需要停下求助的设计冲突**：原版形态（edge-to-edge + 组件级 inset）与推荐方案 B 完全同向。

---

## 13. 判据 → 设计落点索引

| 判据 | 落在哪 | 任务 |
|---|---|---|
| B0 | §4.1 `publishInsets` 日志 | T01 |
| SA-1 | §4.2 页面根节点两行 | T02/T03 |
| SA-2 / SA-11 | §5.2 底栏 `Column` + bottom padding | T02 |
| SA-3 / SA-4 | §3.3 内联（保住根 `backgroundColor`）+ §1.3 的 12 页补背景 + 不动 `setWindowSystemBarProperties` | T02/T03 |
| SA-5 | §4.2 双模式 `isEmbedded` 门控 | T03/T04 |
| SA-6 / SA-7 | §10.1 视口变化说明 + 不订阅键盘 | T03 / T05 |
| SA-8 | §6.4 不改 `WidgetPage` + 栅栏 G6 | T02 |
| SA-9 | §4.1 可选 `avoidAreaChange` | T05 |
| SA-10 | §10.2 `SchedulePage` 只加根 padding + 栅栏 G10 | T04 |
| G1–G11 | §4.4 栅栏清单 | T01–T04 |
