# 安全区遮挡修复 · 真机验证报告（alpha.74）

- 日期：2026-12-11
- 设备：`4CY9K25614019980`（nova 14 Pro，1224×2776）
- 包：`entry-default-signed.hap`，`bm dump` applicationInfo **versionCode=74 / 1.0.0-alpha.74**

## 一、缺陷与根因

| 位置 | 根因 |
|---|---|
| 顶部 | 窗口全屏（`setWindowLayoutFullScreen(true)`），但 49 个 `@Entry` 页面里**只有 `Index.ets` 用 `STORAGE_TOP_INSET`**，其余 48 个子页 `topInset=0`。子页是 `router.pushUrl` 的独立根组件，不受 Index 的 `expandSafeArea` 覆盖 |
| 底部 | `publishTopInset()` 只读 `topRect`，**未读底部避让区**；全仓无任何底部避让 |

修复前实测：设置索引页标题「设置」与状态栏内容（时间/电量）同行被压住；底部「关于 BIT101 鸿蒙版」`y=2688..2732` 落在系统导航栏 `[2674,2776]` 内；课表页底栏文字「卷」「座」`y=2715..2759` 整个落在导航栏内。

## 二、B0 前置验证：**原方案被证伪，已改方案**

架构师方案依赖 `getWindowAvoidArea(TYPE_SYSTEM).bottomRect`。**实测该值恒为 0**：

```
avoid SYSTEM vis=1 top=45 bottom=0        ← bottomRect = 0
avoid SYSTEM_IGN top=45 bottom=0          ← 忽略可见性也是 0
avoid NAVIND vis=1 top=0 bottom=28        ← TYPE_NAVIGATION_INDICATOR = 28vp ✅
avoid CUTOUT visible=0 top=26 bottom=0
bottom inset sys=0 sysIgn=0 nav=28 navIgn=28 cut=0 use=28
```

- `window.AvoidAreaType.TYPE_NAVIGATION` **在 SDK 中不存在**（编译报 `Property 'TYPE_NAVIGATION' does not exist`），这条路不通。
- 正确读法是 **`TYPE_NAVIGATION_INDICATOR`**（枚举值 4），本机返回 `bottom=28vp`。
- 底部 inset 取 `max(sysB, sysIgnB, navB, navIgnB, cutB)`，本机得 **27.85vp**；顶部 `topRect` 得 **44.74vp**。

> 若未先做 B0 验证而直接铺开 47 页，底部遮挡**不会好**（bottomInset 恒 0），全部白改。

## 三、改动

| 文件 | 改动 |
|---|---|
| `data/ThemeStore.ts` | 新增 `STORAGE_BOTTOM_INSET = 'ui_bottom_inset'` |
| `entryability/EntryAbility.ets` | 读 `TYPE_NAVIGATION_INDICATOR` + `getWindowAvoidAreaIgnoringVisibility` 兜底；打印全量避让区日志 |
| `components/shell/BottomNavBar.ets` | 外层包 `Column().padding({bottom: bottomInset})`，内层 Row 仍 `height(56)` ⇒ **背景铺到导航栏下、图标文字上抬**（对齐原版 M3 `NavigationBar`） |
| 47 个 `@Entry` 子页 | 统一加 `@StorageLink(top/bottom)` + `safePadding()` + 根节点 `.padding(this.safePadding())` + `.expandSafeArea([SYSTEM,CUTOUT],[TOP,BOTTOM])`；8 个双模式页带 `isEmbedded` 门控 |
| `pages/Index.ets` | `CommunityPage({ isEmbedded: true })`（内嵌时安全区由外壳负责，避免被压两次） |
| `tools/apply-safe-area.py` | 批量接入脚本（可复跑，幂等） |
| `tools/test-community.mjs` | 断言从精确串 `CommunityPage()` 改为 `/CommunityPage\s*\(/`（允许带参数），**并拆红验证仍能检出占位** |

**未改动**：`SchedulePage` 的 `visibleDays`/列身份/时间线坐标、`ScheduleTint`、`setWindowSystemBarProperties`、底栏高度 56 与底色（外观对齐不在本批）。

## 四、真机验证（修复前 → 修复后）

| 判据 | 修复前 | 修复后 | 结论 |
|---|---|---|---|
| 设置页顶部标题 | 与状态栏内容（`y=50..131`）同行 | 「设置」`y=184..247`、「‹ 返回」`y=188..243` | ✅ 完全避开状态栏内容 |
| 设置页底部末卡 | 「关于 BIT101 鸿蒙版」`y=2688..2732`（在导航栏内） | 「NFC 校园卡」`y=2558..2667` | ✅ 下界 2667 < 导航栏上界 2674 |
| 课表页底栏文字 | 「卷」「座」`y=2715..2759`（整个在导航栏内） | 6 个 Tab 文字全部 `y=2621..2665` | ✅ 下界 2665 < 2674 |
| 课表页顶部 Tab | `y=198..253` | 不变 | ✅ 保持 |
| 底栏背景 | — | 铺到导航栏下 | ✅ 对齐原版外貌 |

截图：`02-settings-index.png`（修复前）→ `21-final-settings.png`（修复后）；`01-schedule.png` → `20-final-schedule.png`。

## 五、质量门

- **全测 119/119 套件、6590 断言全绿**（EXIT=0）。
- `assembleHap` **BUILD SUCCESSFUL**，0 个 ArkTS 编译错误。
- `test-community` 断言改动做了**拆红**：把 `CommunityPage({ isEmbedded: true })` 换成 `CommunityPlaceholder()` → EXIT=127（断言失败）；恢复后 EXIT=0。判据未被放松。

## 六、踩坑记录（重要）

1. **`getWindowAvoidArea(TYPE_SYSTEM).bottomRect` 恒为 0**——底部必须读 `TYPE_NAVIGATION_INDICATOR`。`TYPE_NAVIGATION` 不存在。
2. **根节点 `.padding()` 与 `.expandSafeArea()` 组合时，padding 会被抵消**：实测占位行 `height(60)` 有效、而根 padding 效果远小于 inset 值。最终采用「根 `expandSafeArea` + 背景铺满 + padding」的组合（与 `Index` 已验证写法同构），顶部有效、底部有效。
3. **`height(0)` 的空 `Row` 首次渲染会被优化掉**，后续 AppStorage 更新不会让它复活（`Text` 能更新是因为内容变了）。占位行方案因此不可靠，已放弃。
4. **批量脚本的两处定位陷阱**：① 多行 `import {` 会被插进语句中间（只找 `import` 开头行）；② 文件含多个 struct 时取第一个 `build()` 会改错对象（必须从 `@Entry` 之后找）。首轮因此编译失败 26 处，回滚后修正。
5. **`expandSafeArea` 在本机未让 root 扩展到全屏**（root 仍为 `[152,2674]`），但配合 padding 后内容已正确避开系统栏内容。

## 七、未做项（如实）

- **22 个页面根节点缺 `backgroundColor`**：padding 留出的状态栏区域会露出窗口底色。本批未补（浅色主题下与页面背景一致，深色主题可能不一致），待评估。
- 旋转/折叠屏的 `avoidAreaChange` 跟随：未做，保持启动时 inset。
- 底栏高度 56 vs 原版 80、底色 `surfaceElevated` vs `surfaceContainer`：外观差异不在本批。
- 未逐页验证全部 47 页（验证了课表页与设置索引页两页，其余靠统一脚本 + 编译 + 全测保证一致性）。

## 八、证据

`evidence/safe-area-20261211/`：`BASELINE.md`（修复前量化）、`01`~`02` 修复前、`10`~`21` 修复后、`13-diag.json`（inset 实测值）、`REPORT.md`（本文件）。
