# 子组件响应式修复真机验证报告（alpha.80 / 2026-12-18）

> 用户报告：交通页点「发车站点 / 时刻表版本」按钮，下面时刻表切了，**点中的按钮自己没反应**；座位页同样。
> 排查后确认这是 ArkUI 状态管理的一类通病，全仓扫描并修掉 4 个在用组件 + 2 个 `@Builder` 动态文案，并加静态守卫。

## 一、根因

| # | 问题 | 根因 | 修复 |
|---|---|---|---|
| 1 | 交通页 / 座位页 / 座位图 chip 高亮不跟随 | 子组件 `@Component` 用**普通成员**（无 `@Prop`）接收父组件动态值 —— ArkUI 只在创建时取一次，父状态变化不同步 | `ShuttleChip` / `SeatChip` / `SeatMapChip` 的 `selected` / `label` 改 `@Prop` |
| 2 | 空教室页「回到顶部」FAB 滚动后不出现（同族） | `FabColumn.actions` 也是普通成员；`fabActions()` 依赖 `showBackTop` | `FabColumn.actions` 改 `@Prop`（回调保留，真机点 FAB 验过） |
| 3 | 交通页「今日班次（… · 共 N 班）」切周末后标题仍显示「工作日 · 共 39 班」 | `@Builder sectionLabel(text, topMargin)` 按值传参 —— ArkUI 的 Builder 值参数不随状态刷新 | 动态标题内联 `Text`；静态标题仍用 Builder |
| 4 | DDL 页「已完成 · N」勾选后可能不更新（同族） | `@Builder sectionTitle(text, topMargin)` 同样按值传参 | 内联 `Text`，删除不再使用的 `sectionTitle` |
| 5 | 未使用的设计系统组件同样隐患 | `GridChip` / `GridButton` / `GridCard` / `GridBottomTab` 的 `selected` / `label` 等是普通成员 | 一并补 `@Prop` 防未来使用踩坑 |

**全仓扫描口径**：75 个非 `@Entry` 的 `@Component` struct，逐一检查「父组件传 `this.` 动态表达式、子组件声明为普通成员 / `@State` 且非回调」；修后残留 0。

## 二、守卫（可证伪）

新增 `tools/test-propbind.mjs`（已登记 `tools/run-tests.sh`）：

- 自检：坏样本（普通成员收动态值 / Builder 传动态表达式）必须被检出；好样本（@Prop / 静态值）必须放行
- 全仓扫描：非响应式子组件传值 = 0；`@Builder` 按值传动态表达式 = 0
- 点名回归：ShuttleChip/SeatChip/SeatMapChip 的 `selected`/`label`、FabColumn.actions 必须是 `@Prop`

## 三、真机验证（alpha.80，设备 `4CY9K25614019980`）

| 步骤 | 证据 | 结果 |
|---|---|---|
| 交通页初始：图书馆 chip 选中（`#FFDEE4EE`），地铁 chip 未选（`#FFF7F9FC`） | `01-shuttle-before.json` / `.png` | 基线 |
| 点「良乡大学城北（地铁站）」→ 地铁 chip 变 `#FFDEE4EE`，图书馆变 `#FFF7F9FC` | `02-shuttle-stop-metro.json` / `.png` | ✅ 高亮跟随 |
| 点「周末及节假日」→ 该 chip 变选中；标题变「今日班次（周末及节假日 · 共 50 班）」 | `03-shuttle-weekend.json` / `.png`、`04-shuttle-weekend-fixed.json` | ✅ 高亮 + 标题都更新 |
| 座位页：点「列表」→ 预约 `#FFDEE4EE→#FFE4E9F1`、列表 `#FFE4E9F1→#FFDEE4EE` | `05-seat-before.json`、`06-seat-list.json` / `.png` | ✅ 高亮跟随 |
| 课表页点齿轮 FAB → 进入设置索引页（「设置」「账号设置」） | `08-schedule-tab.json`、`09-after-fab-click.json` / `.png` | ✅ `@Prop actions` 没破坏回调 |
| 空教室页滚动前 1 个 FAB → 滚动后 2 个（「回到顶部」出现） | `10-classroom-top.json`、`11-classroom-scrolled.json` | ✅ 动态 FAB 生效 |

## 四、质量门

- 全量测试：**120/120 套件、6602 断言**（新增 `test-propbind` 12 条）
- `assembleHap` **BUILD SUCCESSFUL**，0 编译错误
- 版本：`AppScope/app.json5` 79→**80** / `1.0.0-alpha.80`，装机后 `bm dump` 确认

## 五、未验 / 说明

- DDL 页「已完成 · N」只做了静态修复与守卫，**未真机操作勾选验证**（改动与交通页同型，且已内联）。
- 座位页的日期/校区/楼层/区域 chip 与「预约/列表」同一组件，未逐个点（同一 `@Prop` 修复）。
- `GridChip/GridButton/GridCard/GridBottomTab` 当前全仓无引用，未真机验证（只做了 `@Prop` 声明）。
