# 课表显示开关 S05 —— 增量架构设计与任务分解

> 性质：**增量设计**。只覆盖 `showSaturday` / `showSunday` / `showHighlightToday` / `showCurrentTime` / `showExamInfo` 五个**未消费**键，外加两个相邻缺陷 X-1 / X-2 与假开关栅栏升级。
> 上游（权威）：`docs/s05-increment-prd.md`（逐键核实到 file:line）、`docs/parity-gap/02-schedule-ddl.md:43`（对照表 #9）、`:105`（S05 条目）。
> 基线：`BIT101-harmony` main `12d9de6`（alpha.71）；本机工作区 `AppScope/app.json5` 为 `versionCode 72 / 1.0.0-alpha.72`，本批收到 **73**。
> 本文**不含实现代码**、不改源码、不碰设备、不 commit/push。语言：中文。
>
> ⚠️ 图文件按批次命名：`docs/s05-class-diagram.mermaid`、`docs/s05-sequence-diagram.mermaid`（不占用通用名，理由同上批 `nfc5-*`）。

---

## 0. 结论摘要（先看这 10 行）

1. **本批不是"给页面加 5 个 if"，是一次网格结构的收敛**：7 列硬编码 → 单一 `visibleDays(): DayCol[]` 数据源，表头与网格两处 `ForEach` 都改成遍历它，每列身份只用 `col.dow`。
2. **最高危单点是 INV-1（静默错位一天）**：`buildColumn(dayIndex)`（`SchedulePage.ets:545-602`）同一个参数干两件事——筛课 `c.SKXQ !== sourceDay`（`:570`）与查教学调整 `dayEpochOf/planOn`（`:514`、`:522`）。列一隐藏，`i + 1` 与真实星期脱钩，**全部课程整体错位且不抛错**。定案：**列身份唯一来自 `col.dow`，全页禁止 `i + 1`**，由静态栅栏 `test-s05grid.mjs` 守住。
3. **INV-2（表头/网格双源）**：现在 `:1026` 与 `:1053` 是两处独立 `ForEach(DAY_LABELS)`，Android 是同一个 `columns.forEachIndexed`（`CourseScheduleCalendar.kt:232-240`）。定案：两处都 `ForEach(this.visibleDays())`，**同一方法调用、同一返回数组**。
4. **INV-3（今日高亮三处同进同出）**：闸门只加在 `isToday()`（`:610-612`）内部一行；`columnBg`（`:645`）、表头字重（`:752`）、表头底色（`:774`）三处调用点**一个字都不改**。
5. `showCurrentTime` 是**新渲染**（现在整页零时间线）：`sections` 权重累加纯函数 `lineWeight` + **覆盖层**（不参与布局，INV-4）+ 60s ticker（仅 `active ∧ foreground` 时跑）。默认 `true` ⇒ **默认观感会多一条线**，必须写进 alpha 说明（PRD §0.2）。
6. `showExamInfo` 是**先造对象再谈开关**：`buildColumn` 只筛 `CourseRow`，网格里没有考试块。定案：**不改 `buildColumn`**（N-6），考试块走**独立覆盖层序列**（pad/exam 槽位法），解析全部复用 `NotifyAdapter.examDateOf/examTimeOfMinutes` + `StudySpotLogic.sectionFor`。
7. **考试开关只管格子**：页面只 `ExamCache.load(term)`，**永不 `ExamCache.save`**（d-5 的机器可验版，栅栏 `ExamCache.save` 命中数必须 = 0）。
8. X-1（读屏念错一天，`:1276`）与 X-2（`:67-71` 无 catch）**随批修**，各带独立验据。
9. 栅栏升级为**逐键断言 + 静态布局不变量 + 拆红自证**三件套；`test-scheduledisplay.mjs:67-69` 那条"页面 import 了 store"的假绿断言**删除**。
10. **零新增第三方依赖**、零新增页面路由、零改 `SettingIndexCards`（12 张卡不动）。5 个任务、约 5.25 人天，关键路径 `T01 → T02 → {T03, T04} → T05`。

---

## 1. 方案总览与分层

### 1.1 五个键分别在哪一层消费（一张表说清）

| 键 | 消费层 | 消费点（文件:方法） | 纯函数？ | 破坏哪个不变量 | 任务 |
|---|---|---|---|---|---|
| `showSaturday` / `showSunday` | **页内派生** | `SchedulePage.visibleDays()` → 表头 `ForEach` + 网格 `ForEach` 两处 | 过滤逻辑下沉 `VisibleDays.visibleDaysOf`（纯） | INV-1 / INV-2 | T02 |
| `showHighlightToday` | **单点闸门** | `SchedulePage.isToday()` 内部一行 | 不需要（就地一行） | INV-3 | T02 |
| `showCurrentTime` | **覆盖层 + ticker** | `SchedulePage.timeLineTop()` → 网格外层 `Stack` 的覆盖子节点 | `CurrentTimeLine.lineWeight/lineTopVp`（纯，Node 单测） | INV-4（不得参与布局） | T03 |
| `showExamInfo` | **新数据进网格（覆盖层）** | `SchedulePage.examSlotsFor(dow)` → 每列 `Stack` 的覆盖子节点 | `ExamBlocks.planExamBlocks/examSlotsOf`（纯） | INV-4 / INV-5（点击靠 dow） | T04 |
| `showBorder` / `showDivider` | **不重做** | `:1269-1272`（块边框）、`:1064`（空格线）**字字不动** | — | R1 逐像素一致 | — |

### 1.2 三个结构性风险的定案（这是本批成败关键）

| 风险 | 为什么会发生 | 定案（工程师照此写，没有商量余地） | 机器怎么拦住它 |
|---|---|---|---|
| **INV-1 静默错位** | `buildColumn(dayIndex)` 一个参数两种语义：①筛课 `c.SKXQ !== sourceDay`；②`dayEpochOf(dayIndex)/planOn(dayIndex)` 定教学调整。`i + 1` 一旦不等于 dow，**所有课整体错一天且不报错** | 全页列身份只允许来自 `col.dow`（1..7 绝对星期）。`buildColumn(` / `columnBg(` / `headerCell(` / `courseBlock(` / `blockKey(` 的星期实参**禁止**出现 `i + 1` 形态。`recountWeek()`（`:493`）保持 `for (day = 1..7)`——它遍历的就是 dow，本来就对 | `test-s05grid.mjs` 正则静态断言 5 个调用点实参不含 `i + 1`；`test-visibledays.mjs` 用「只关周六 → 列是 `[1,2,3,4,5,7]`，索引 5 的 dow 必须是 **7 不是 6**」把映射钉死 |
| **INV-2 表头/网格双源** | 现在两处各写一遍 `ForEach(DAY_LABELS)`；Android 是**同一个循环**同时画列头与课块 | 表头与网格都 `ForEach(this.visibleDays(), (col: DayCol) => …, (col: DayCol) => 'h_'/ 'g_' + col.dow)`。`DAY_LABELS` 常量从页面删除，改从 `corelogic/VisibleDays.ts` 导入 `DAY_LABEL`（全仓唯一一份） | `test-s05grid.mjs`：`this.visibleDays()` 在页面出现**恰好 2 次**（表头一次 + 网格一次）、`ForEach(DAY_LABELS` 命中数 = 0 |
| **INV-3 今日高亮半吊子** | `isToday()` 被 `:645`（列底）、`:752`（字重）、`:774`（表头底色）三处无条件调用 | `isToday()` 内部改为 `displayFlags.showHighlightToday && dow === todayDow && isCurrentWeek()`。**三处调用点不动**。判据 `dow === todayDow && week === currentWeekNum` 的语义**逐字保留**（N-8：不许改成 `date == today`） | `test-s05grid.mjs`：`showHighlightToday` 在 `SchedulePage.ets` 全文件出现**恰好 1 次**（即闸门那一行）；大于 1 就说明有人在调用点重复判断 → 红 |

### 1.3 分层与依赖方向

```
pages/SchedulePage.ets            只 UI + 页内派生（visibleDays / isToday / timeLineTop / examSlotsFor / hintLines）
   │  ├─ 读 @kit / data / service（既有）
   │  └─ 调 ↓ 纯函数（只传值，不在 UI 里算业务）
corelogic/VisibleDays.ts          DayCol 类型 + 过滤 + 两条人话提示（零 @kit，Node 可 import）
corelogic/CurrentTimeLine.ts      权重插值 + vp 换算（零 @kit）
corelogic/ExamBlocks.ts           考试行 → 本周色块规格 → 槽位序列（零 @kit；复用 NotifyAdapter / StudySpotLogic）
data/ExamCache.ts                 只 load，**禁 save**（d-5）
corelogic/ScheduleDisplayLogic.ts 7 键定义与默认值（既有，本批**一字不改**）
```

红线（评审可直接判红）：

- 三个新 `corelogic/*.ts` 里出现任何 `@kit.` / `@ohos.*` ⇒ 拆红。
- `SchedulePage.ets` 里出现 `ExamCache.save` ⇒ 拆红（d-5 / N-10）。
- `ScheduleTint.ts`、`showBorder`/`showDivider` 两个既有消费点、`buildColumn` 的筛课与教学调整语义**一律零改动**。
- 时间线/考试块**不得**改 `CELL_H`、不得改 `ForEach(buildColumn().blocks)` 的块高度、不得用 `.height()` 影响兄弟布局。

### 1.4 与 PRD §8 交付顺序的一处**有意偏差**（必须先说清）

PRD §8 建议：`a-1/a-2` → `b` → `e`（设置页 UI）+ `f-1`（逐键栅栏）→ `a-4` → `c` → `d`。

本设计把**设置页 UI 与逐键栅栏一起挪到最后（T05）**，理由：

- `f-1` 要求"7 键每个都必须在 `SchedulePage.ets` 有消费点"。`showCurrentTime`（T03）、`showExamInfo`（T04）的消费点在 §8 的第 5、6 步才落地 ⇒ 若按 §8 在第 3 步就上"7 键逐键断言"，**测试会连续红两个任务**。仓库铁律是每个任务提交时必须全绿。
- PRD §8 第 1 步担心的是"看不清是结构错还是开关没接"。该担心用**另一个办法**解决，且更彻底：T02 完成结构后，**先不接设置页**，用**代码内临时置 `false`**（改一行、跑一遍、改回来）验 A1/A2/A5；这样结构正确性与开关持久化完全解耦，比"先上 UI"更干净。
- 代价：A7（两键存储独立、重启保持）与 E1（拆红自证）只能在 T05 验——它们本来就是"接线"级判据，与网格结构无关，不会互相掩盖。

> 若主理人要求严格照 §8 顺序，则 `f-1` 需拆成"5 键版（T03 落地）→ 7 键版（T05 补齐）"两段，本设计已把该选项列在 §9-3。

---

## 2. `visibleDays()` 的确定设计

### 2.1 签名与类型

```ts
// corelogic/VisibleDays.ts（零 @kit）

/** 全仓唯一一份「周X」单字表（页面原来的 DAY_LABELS 常量搬到这里，不再有第二份）。 */
export const DAY_LABEL: string[] = ['一', '二', '三', '四', '五', '六', '日'];

export interface DayCol {
  label: string;    // '一'..'日'
  dow: number;      // 1..7 绝对星期 —— 列的**唯一身份**
  forced: boolean;  // true = 本应被开关隐藏，因「当天有补课」强制显示
}

export function visibleDaysOf(showSaturday: boolean, showSunday: boolean, makeUpDows: number[]): DayCol[];
```

页面侧页内派生（**唯一入口**，两处 `ForEach` 都必须调它）：

```ts
// pages/SchedulePage.ets
private visibleDays(): DayCol[] {
  return visibleDaysOf(this.displayFlags.showSaturday, this.displayFlags.showSunday, this.makeUpDows());
}

/** 显示周里「有补课安排」的星期集合（1..7）。为 visibleDaysOf 供料。 */
private makeUpDows(): number[];   // for dow 1..7：planOn(dow) 非空且 kind === 'MakeUp' → push(dow)
```

### 2.2 `dow` 的来源（三层，缺一不可）

1. **枚举**：`visibleDaysOf` 内部 `for (let dow = 1; dow <= 7; dow++)`，dow 就是循环量本身（不是索引）。
2. **过滤**：`hidden = (dow === 6 && !showSaturday) || (dow === 7 && !showSunday)`；`hidden && makeUpDows.indexOf(dow) < 0 ⇒ 跳过`。
3. **透传**：每列的 `dow` 直接塞进 `DayCol.dow`，页面从 `col.dow` 取用，**任何地方不再出现 `i + 1`**。

> 判据级例子（写进单测）：只关周日 → 返回 dow 序列 `[1,2,3,4,5,6]`；只关周六 → `[1,2,3,4,5,7]`——**第 6 个元素的 dow 必须是 7**。这正是 INV-1 的"错位一天"会被抓出来的地方。

### 2.3 补课强制显示怎么并入（Q1 定案的落地形态）

- **不进 `visibleDaysOf` 的过滤规则里做特例**，而是把"必须看见的星期"作为**入参** `makeUpDows` 传进来。好处：`visibleDaysOf` 保持纯函数、可单测；"哪天有补课"（依赖 `adjustments`/`week`/`firstEpochDay`）留在页面（`makeUpDows()`）。
- 命中时该列 `forced: true`，**位置仍按 dow 自然序**（周六永远是第 6 个可见位置之前的那一格），不插到末尾——顺序稳定，用户不会看到列"跳位"。
- 标记复用既有能力：列头角标 `headerBadge(dow)`（`:625-634`）已经会吐「按周四」，**不需要新增角标**（Q6 不加角标，这里也不加）。
- 额外一条人话提示（`forcedMakeUpNote`）：`本周六有补课安排，已强制显示该列`。理由：用户自己关了周六却看见周六，不解释就是"设置失效"。
- **边界**：只对周末两列做强制（工作日列本来不会被隐藏）；`makeUpDows` 里若出现 1..5 也照样并入（对当前开关是无操作，但不会写错）。

### 2.4 表头与网格如何共用（INV-2 的落地形态）

```ts
// 表头（替换 :1026-1030）
ForEach(this.visibleDays(), (col: DayCol) => {
  Column() { this.headerCell(col.label, col.dow) }.layoutWeight(1)
}, (col: DayCol) => 'h_' + col.dow)

// 网格（替换 :1053-1082）
ForEach(this.visibleDays(), (col: DayCol) => {
  Stack({ alignContent: Alignment.Center }) {
    Column() {
      ForEach(this.buildColumn(col.dow).blocks, (b: Block, idx: number) => { … },
        (b: Block, idx: number) => SchedulePage.blockKey(col.dow, idx, b))
    }.width('100%')
    // 覆盖层（T04）：考试块槽位序列
  }
  .layoutWeight(1)
  .backgroundColor(this.columnBg(col.dow))
}, (col: DayCol) => 'g_' + col.dow)
```

要点：

- **两处 `ForEach` 数据源是同一次方法调用的返回结构**；ArkUI 每帧各调一次 `visibleDays()`，两次结果按 dow 一一对应。列数相等是**结构保证**，不靠人记得改两处。
- `blockKey` 的第一个参数从渲染索引 `i` 改成 **`col.dow`**（`:1076`）——否则列集合一变，空单元格/课块的 key 会错位复用（`:1401-1406` 记着 2026-10-20 那次"数据到位但网格不渲染"就是 key 惹的）。
- `headerCell(label, day)` 签名不变，内部把 `Text('周' + day)` 改为 `Text('周' + label)`：输出**逐字相同**（label 与 day 一一对应），但让这个一直没用的形参终于有意义，消灭"形参是 label、实际用 day"的歧义。
- 时间列（`:1038-1050`，13 节 + 时间文本）**完全不动**，仍是 `Row` 的第一个子节点、`.width(40)`。

### 2.5 明确禁止（写了就是拆红）

| 禁止 | 后果 | 拦住它的栅栏 |
|---|---|---|
| `buildColumn(i + 1)` / `columnBg(i + 1)` / `headerCell(label, i + 1)` / `courseBlock(b, i + 1)` / `blockKey(i, …)` | 关周末后所有课错位一天（A2 失败），且**不抛错** | `test-s05grid.mjs` 正则 |
| 表头用 `visibleDays()` 而网格仍用 `DAY_LABELS`（或反之） | 表头 5 列 / 网格 7 列 | `test-s05grid.mjs`（`visibleDays()` 命中数 = 2，`ForEach(DAY_LABELS` = 0） |
| 在 `columnBg` / 表头字重 / 表头底色三处之一加 `showHighlightToday` | 底色没了字还粗 | `test-s05grid.mjs`（`showHighlightToday` 全文件命中数 = 1） |
| 在 `visibleDaysOf` 里直接读 `adjustments` / `week` | 纯函数被污染，Node 单测跑不起来 | 评审 + `@kit`/import 栅栏（模块只允许 import `TeachingAdjustment` 的类型，不允许持有页面状态） |
| 把 `recountWeek()` 改成遍历 `visibleDays()` | 状态条「本周 M 节」会随开关变化（数据事实被显示偏好污染），且 R 系列回归出现无谓差异 | 见 §2.6 |

### 2.6 `recountWeek()` 为什么仍走 `day = 1..7`（有意为之，别"顺手优化"）

`recountWeek()`（`:493`）遍历 `for (let day = 1; day <= 7; day++) this.buildColumn(day)`：这里的 `day` **本来就是 dow**，隐藏列不影响它是"本周第几天"的事实。状态条文案是「本学期 N 门课记录 · **本周** M 节」（`:1102`），说的是"本周"而不是"当前可见"。

**定案**：保持 1..7 不改。若将来要在 5 列视图下显示"可见节数"，那是**新增第二个数字**并改写文案（"可见 X 节 / 本周 M 节"），属于文案决策，不在本批。

---

## 3. 文件清单

### 3.1 新增（8 个）

| # | 相对路径 | 作用 | 任务 |
|---|---|---|---|
| 1 | `entry/src/main/ets/corelogic/VisibleDays.ts` | `DAY_LABEL` / `DayCol` / `visibleDaysOf` / `hiddenTodayNote` / `forcedMakeUpNote` | T01 |
| 2 | `entry/src/main/ets/corelogic/CurrentTimeLine.ts` | `LINE_THICK_VP` / `minutesOfDayOf` / `lineWeight` / `lineTopVp` | T01 |
| 3 | `entry/src/main/ets/corelogic/ExamBlocks.ts` | `ExamBlockSpec` / `ExamPlan` / `ExamSlot` / `planExamBlocks` / `examSlotsOf` / `examUnparsedNote` / `hiddenExamNote` | T01 |
| 4 | `tools/test-visibledays.mjs` | INV-1/INV-2 单测：7 种开关组合的 dow 序列 + 强制显示 + 两条提示文案 | T01 |
| 5 | `tools/test-currenttimeline.mjs` | C1 全边界 + `lineTopVp` 换算 + 空表/越界 | T01（T03 扩充） |
| 6 | `tools/test-examblocks.mjs` | d-2/d-3 纯函数侧：跨周过滤、解析失败不画、槽位序列、重叠丢弃 | T01（T04 扩充） |
| 7 | `tools/test-s05grid.mjs` | **静态栅栏**：E3（禁 `i+1`）、INV-2（`visibleDays()` 恰好 2 次）、INV-3（`showHighlightToday` 恰好 1 次）、X-1、时间线/考试覆盖层约束 | T02（T03/T04 追加段落） |
| 8 | `tools/test-s05exam.mjs` | **静态栅栏**：`showExamInfo` 消费点、`ExamCache.save` 命中 0、考试块点击目标、覆盖层 `hitTestBehavior` | T04 |

### 3.2 修改（7 个）

| # | 相对路径 | 改动要点 | 任务 |
|---|---|---|---|
| 9 | `entry/src/main/ets/pages/SchedulePage.ets` | ①删本地 `DAY_LABELS` 改 import `DAY_LABEL`；②`visibleDays()` + `makeUpDows()`；③表头/网格两处 `ForEach` 换源 + 全部 `col.dow` + `blockKey(dow,…)`；④`isToday()` 单点闸门 + 抽 `isCurrentWeek()`；⑤`hintLines()` 提示行（今日被隐藏 / 补课强制）；⑥X-1 `DAY_LABEL[dayIndex-1]`；⑦（T03）`nowMinutes` + ticker + 时间线覆盖层 + `aboutToDisappear`；⑧（T04）`loadExams()` + `examSlotsFor()` + 考试覆盖层 + 点击 | T02 / T03 / T04 |
| 10 | `entry/src/main/ets/pages/ScheduleSettingsPage.ets` | 「课表显示」组新增 4 行（周六/周日合一行 + 今日 + 时间线 + 考试）+ X-2 `catch` | T05 |
| 11 | `tools/test-scheduledisplay.mjs` | 删 `:67-69` 假绿断言，改 **7 键逐键断言**（消费点 + 开关点）+ X-2 `catch` 栅栏 | T05 |
| 12 | `tools/run-tests.sh` | `suites` 追加 5 个新套件（T01 三个、T02 一个、T04 一个） | T01 / T02 / T04 |
| 13 | `AppScope/app.json5` | `versionCode 72→73`、`versionName 1.0.0-alpha.73` | T05 |
| 14 | `docs/ROADMAP.md` | 追加 alpha.73 批次条目（含 §0.2 的"默认态变化如实写"） | T05 |
| 15 | `docs/parity-gap/02-schedule-ddl.md` | 对照表 #9 从 ⚠️ 改 ✅（逐键证据）+ S05 条目状态更新 | T05 |

### 3.3 明确**不动**（写进评审清单，动了就是回归）

`corelogic/ScheduleTint.ts`、`corelogic/ScheduleDisplayLogic.ts`（7 键定义与默认值）、`data/ScheduleDisplayStore.ts`、`corelogic/SettingIndexCards.ts`（仍是 12 张卡）、`main_pages.json`、`pages/ExamPage.ets`、`data/ExamCache.ts`、`buildColumn` 的筛课/教学调整语义、`:1064` 与 `:1269-1272` 两个既有开关消费点。

---

## 4. 数据结构与接口

### 4.1 类图

见 `docs/s05-class-diagram.mermaid`（与本文件同源）。要点：三个 `<<pure>>` 模块不持有任何页面状态；`SchedulePage` 只做"取数 → 调纯函数 → 铺 UI"；`ExamCache` 单向只读。

### 4.2 `corelogic/VisibleDays.ts`（签名级）

```ts
export const DAY_LABEL: string[];                       // ['一'..'日']，长度 7
export interface DayCol { label: string; dow: number; forced: boolean; }
export function visibleDaysOf(showSaturday: boolean, showSunday: boolean,
                              makeUpDows: number[]): DayCol[];

/** 今天是周末且该列被隐藏时的提示；不该提示时返回 ''（调用方 if 长度>0 才渲染）。 */
export function hiddenTodayNote(todayDow: number, isCurrentWeek: boolean,
                                showSaturday: boolean, showSunday: boolean): string;
// 例：'今天是周六，周末列已按你的设置隐藏'
// 规则：!isCurrentWeek → ''；todayDow ∉ [1..7] → ''；todayDow 未隐藏 → ''。

/** 被强制显示的补课列提示；空数组 → ''。 */
export function forcedMakeUpNote(forcedDows: number[]): string;
// 例：'本周六有补课安排，已强制显示该列'（多列用 '、' 连接：'本周六、周日…'）
```

**语义约束（写进单测）**

- 返回数组按 `dow` 升序，长度 ∈ [1, 7]，**永不为空**（1..5 永不被隐藏 ⇒ a-5"至少留一天"由结构保证，不需要互锁）。
- `forced === true` 当且仅当 `(dow === 6 || dow === 7) && 该列被开关隐藏 && makeUpDows 含 dow`。
- 两键**独立**：只关周日返回 `[1..6]`（dow 6 仍在），只关周六返回 `[1,2,3,4,5,7]`（a-3 / A7）。

### 4.3 `corelogic/CurrentTimeLine.ts`（签名级 + 坐标换算）

```ts
export const LINE_THICK_VP: number;                      // = 2（线粗，不参与布局）

/** Date → 当天分钟数（0..1439）。显式传 Date，函数内不读系统时间（timeutil 铁律）。 */
export function minutesOfDayOf(d: Date): number;

/**
 * 当前时刻在「13 节网格」里的相对位置（单位 = 节），对齐
 * Android CourseScheduleCalendar.kt:147-176 的 topWeight 累加：
 *   now > start ⇒ (now >= end ? +1 : +(now-start)/(end-start))
 * 返回 null 的三种情形（后两种是本设计的加固，见 §9-1）：
 *   ① weight <= 0            —— 早于第一节（与 Android topWeight==0 同口径）
 *   ② weight >= table.length —— 晚于最后一节（Android 用 !=，改成 >= 防重叠表算出界）
 *   ③ table.length === 0 或 nowMinutes ∉ [0,1440)
 */
export function lineWeight(table: TimeTable, nowMinutes: number): number | null;

/** weight（节）× CELL_H − 线粗/2 ⇒ 线顶的 vp 偏移（让线**压在**节次边界上，不是骑在上面）。 */
export function lineTopVp(weight: number, cellHVp: number): number;
```

**数值对照（C1 可直接核）**，用 `FALLBACK_TIME_TABLE`（`TimeTableLogic.ts:26-40`）：

| 输入 | weight | 结论 |
|---|---|---|
| 07:00（420） | `null` | 早于第一节，不画（C1/C4） |
| 08:20（500） | `20 / 45 = 0.4444` | 第 1 节内插值（C1 的 ≈0.44） |
| 12:50（770） | `5.0` | 1..5 节全过 ⇐ 午休不是"节"，落点正好是第 5 节末 / 第 6 节初（唯一合法位置，见 §9-2） |
| 13:20（800） | `5.0` | 第 6 节刚开（`now > start` 为假，与 Android `isBefore` 严格同口径） |
| 22:00（1320） | `13.0 → null` | 晚于最后一节，不画（C1/C4） |
| 空表 / `now = -1` / `now = 1440` | `null` | 不编位置（N-9 / c-2） |

### 4.4 `corelogic/ExamBlocks.ts`（签名级）

```ts
import type { ExamRow } from '../core/model/SchoolModels.ts';

export interface ExamBlockSpec {
  title: string;        // '（考试）' + KCM —— 前缀区分课程块，不加角标（Q6）
  room: string;         // JASMC，可空
  epochDay: number;     // 考试日期（epoch day）
  dow: number;          // 1..7，**由日期算**（dayOfWeekMon1），不由列索引算
  beginSection: number; // 1-based
  endSection: number;   // 1-based（>= beginSection）
  beginMinutes: number;
  endMinutes: number;
}

export interface ExamPlan {
  blocks: ExamBlockSpec[];  // 仅「本显示周」内、可定节次的考试（按 epochDay/beginSection 升序）
  unparsed: number;         // 本周内、时刻或节次解析不出 ⇒ 不画（d-3），只计数
  overlap: number;          // 本周内、与前一场时段重叠被丢弃（同列保前一场）
  undated: number;          // 日期都解析不出（无法判断属哪一周）⇒ 不计入 unparsed 提示，只记日志
}

export function planExamBlocks(exams: ExamRow[], weekStartEpochDay: number,
                               table: TimeTable): ExamPlan;
// weekStartEpochDay < 0（开学日未知）⇒ { blocks: [], unparsed: 0, overlap: 0, undated: … }

export interface ExamSlot { kind: string;  // 'pad' | 'exam'
                            span: number;  // 占几节
                            exam: ExamBlockSpec | null; }
export function examSlotsOf(blocks: ExamBlockSpec[], dow: number,
                            totalSections: number): ExamSlot[];
// 输出 = 若干 pad + exam + pad 的**连续序列**，span 总和恒 = totalSections（=13）

export function examUnparsedNote(n: number): string;      // '有 N 场考试时间未能识别，请在「考试」页查看'
export function hiddenExamNote(n: number, dows: number[]): string;
// '本周六有 1 场考试，该列已按你的设置隐藏（「考试」页仍完整）'
```

**`planExamBlocks` 的确定性步骤**（照抄实现，别自由发挥）：

1. `day = examDateOf(e.KSSJMS, e.KSRQ)`；`null` ⇒ `undated++`，跳过。
2. `offset = day − weekStartEpochDay`；`offset < 0 || offset > 6` ⇒ 跳过（**d-2 跨周不画**）。
3. `dow = dayOfWeekMon1(day)`（与 `offset + 1` 必等；不等说明日期算错，记 warn）。
4. `t = examTimeOfMinutes(e.KSSJMS)`；`null` ⇒ `unparsed++`，跳过（**不猜时刻**）。
5. `beginSection = sectionFor(table, t.begin)`；`null` ⇒ `unparsed++`。
   `endSection = sectionFor(table, t.end − 1)`；`null` ⇒ `unparsed++`（`−1` 是为了"结束时刻正好压在节次边界"时归到刚结束那一节，例：`12:20` 结束 → 第 5 节，而不是第 6 节）。
   `endSection < beginSection` ⇒ 取 `beginSection`（半节考试塞进一节；不丢、不猜）。
6. 同 `dow` 内按 `beginSection` 排序后**去重叠**：`beginSection <= prevEnd` ⇒ `overlap++`，丢弃后一场（保先开始的），**不静默堆叠**（INV-4）。
7. `blocks` 与三个计数器一起返回。

### 4.5 页面新增/改动成员（`SchedulePage.ets`）

```ts
@State nowMinutes: number = -1;      // -1 = 未知 ⇒ 不画线（T03）
@State exams: ExamRow[] = [];        // 本周考试原始行，只读（T04）
private tickTimer: number = -1;      // -1 = 未启动（T03）
private foreground: boolean = true;  // 前台标志（T03；不进 @State，不做渲染依赖）
private unsubFg: (() => void) | null = null;  // T03

private visibleDays(): DayCol[];                       // §2.1
private makeUpDows(): number[];                        // §2.1
private isCurrentWeek(): boolean;                      // week === currentWeekNum
private isToday(dow: number): boolean;                 // 闸门（INV-3）
private hintLines(): string[];                         // 组装 4 条提示，'' 不进数组
private timeLineTop(): number;                         // -1 = 不画（T03）
private examSlotsFor(dow: number): ExamSlot[];         // [] = 不画（T04）
private examBlockColors(title: string): BlockColors;   // shadedScheduleColors(…, 'normal', …)（T04）
private async loadExams(): Promise<void>;              // ExamCache.load(this.term)，只读（T04）
private syncTicker(): void;  private tick(): void;     // T03
aboutToDisappear(): void;                              // **新增**：clearInterval + unsubFg
```

> `SchedulePage.ets` 目前**没有 `aboutToDisappear`**（已核：全文无此方法、无 `setInterval`）——T03 必须新增，否则 ticker 无处收尾。

---

## 5. 调用流程

完整时序见 `docs/s05-sequence-diagram.mermaid`。以下是要点与人话解释。

### 5.1 时间线 ticker 生命周期（Q4 / c-5 / C6 / C7）

```
aboutToAppear：
  computeToday(); loadDisplayFlags(); loadCourseColorSettings(); load();
  foreground = isForegroundNow();
  unsubFg = AppForegroundState.get().onChange(() => { foreground = isForegroundNow(); syncTicker(); });
  tick(); syncTicker();

loadDisplayFlags 成功后：syncTicker();      // 开关关了要立刻停；开了要立刻起
onWake（active / epoch 变化）：…既有…; syncTicker();
aboutToDisappear：clearInterval + tickTimer = -1; unsubFg() ; unsubFg = null;

syncTicker():
  need = active && foreground && displayFlags.showCurrentTime
  need && tickTimer < 0  ⇒ tick(); tickTimer = setInterval(tick, 60000)
  !need && tickTimer >= 0 ⇒ clearInterval(tickTimer); tickTimer = -1

tick(): nowMinutes = minutesOfDayOf(new Date()); info('…timeline tick now=' + nowMinutes)
```

- **为什么必须接 `AppForegroundState`**：`active` 来自外壳 `Index` 的页签可见性（`:114`），**App 退到后台时它不会变**。只判 `active` ⇒ 后台继续 tick，C7 必红、N-5 违反。`AppForegroundState` 由 `EntryAbility.onForeground/onBackground` 驱动（`core/AppForegroundState.ts:1-10`），纯逻辑零 `@kit`，`SeatMonitorPage:262` 已有同样用法。
- **每 tick 打一条 `info`**：C7 的取证方式就是"退后台后日志里 5 分钟无新 tick"，不打日志这条判据无法核。频率 60s，一次前台停留 10 分钟 ≈ 10 行，可接受。
- **回前台立即重算**：`syncTicker` 在启动前先 `tick()`，所以 C6（回来时位置按真实时间）自动满足，不依赖"上一 tick 的残值"。
- `foreground` 故意**不用 `@State`**：它只影响定时器开关，不影响任何像素；用 `@State` 会引入无意义的整页重建。

### 5.2 今日高亮闸门位置（INV-3 / b-1 / b-2）

```ts
private isCurrentWeek(): boolean { return this.week === this.currentWeekNum; }

private isToday(dow: number): boolean {
  return this.displayFlags.showHighlightToday && dow === this.todayDow && this.isCurrentWeek();
}
```

- 三处调用点（`:645` `columnBg`、`:752` 字重、`:774` 表头底色）**一行不改**，因此"三处同进同出"是结构保证。
- `isCurrentWeek()` 抽出来给 T03 的时间线复用（Q3"仅本周"）——同一语义只写一次。
- **等价性证明**（B3/B4 回归安全）：`currentWeekNum` 只在 `firstEpochDay` 可得时被赋值（`:361-366`），否则 `-1`；而 `week` 恒 ≥ 1 ⇒ `week === -1` 永假 ⇒ 抽函数前后**行为完全一致**，N-8 的 `date == today` 陷阱没被碰。

### 5.3 时间线覆盖层的结构与约束（c-3 / INV-4 / INV-6）

```
Scroll() {                                    // 既有，.align(Alignment.Top) 不动
  Stack({ alignContent: Alignment.TopStart }) {      // ★新增：只为放覆盖层，不参与行高计算
    Row() {                                           // 既有：时间列(40) + 各天列
      Column() { 13 节 }                              // 不动
      ForEach(this.visibleDays(), …)                  // 换源
    }.width('100%')
    if (this.timeLineTop() >= 0) {
      Column() {                                      // ★覆盖层：精确像素垫 + 2vp 线 + Blank
        Row().width('100%').height(this.timeLineTop())
        Row().width('100%').height(LINE_THICK_VP).backgroundColor(this.p().secondary)
        Blank()
      }
      .width('100%').height(CELL_H * TOTAL_SECTIONS)   // 与网格同高 ⇒ 覆盖而非撑开
      .hitTestBehavior(HitTestMode.None)               // ★不许吃掉课块点击
    }
  }.width('100%').height(CELL_H * TOTAL_SECTIONS)
}
```

- **为什么用"精确像素垫 + Blank"而不是 `.position()`**：`.position()` 在 ArkUI 的"是否仍占布局槽位"随容器而变，一旦仍占位会把 Stack 撑成两倍高（真机才看得见的坑）。垫 + Blank 是**普通流内布局**，高度确定，与 Android 的 `Spacer(weight)` 同构。
- **线粗 2vp 从偏移里减半**：`lineTopVp = CELL_H*weight − 1`，让线**压在**节次边界上。C2 的"与时间列 3 / 09:55 这一行纵向对齐"靠这一条。
- **整宽**（含 40vp 时间列）：与 Android 一致，也让 C2 的目测对齐有参照物。
- **`hitTestBehavior(HitTestMode.None)` 是硬要求**：覆盖层铺满整块网格，默认模式会吞掉所有课块点击（连详情面板都点不开），属于"编译过、真机全废"的一类。
- **不碰 `CELL_H`、不碰块高度** ⇒ INV-4。

### 5.4 考试块数据流（d-1~d-5 / INV-4 / INV-5）

```
applySchedule()（含缓存先上屏 + 联网刷新两条路）→ 结束处 void this.loadExams()
onWake()（active）→ void this.loadExams()
loadExams(): exams = (ExamCache.load(this.term) ?? {exams: []}).exams   // 只读！禁 save

渲染期（每列一次，无缓存、永远新鲜）：
  examSlotsFor(dow):
    if (!displayFlags.showExamInfo) return [];                 // ★开关唯一消费点
    if (firstEpochDay < 0) return [];                          // 开学日未知 ⇒ 无法定本周
    plan = planExamBlocks(this.exams, this.dayEpochOf(1), this.table);
    return examSlotsOf(plan.blocks, dow, TOTAL_SECTIONS);

每列 Stack 内（在课块 Column 之上）：
  ForEach(examSlotsFor(col.dow)) → 'pad' 槽：Row().height(CELL_H*span).hitTestBehavior(None)
                                 → 'exam' 槽：考试块（高 CELL_H*span − 2，配色走 'normal' 档）
```

- **为什么渲染期现算、不缓存进 `@State`**：缓存要在 5 个入口（`applySchedule` ×2、`onWake`、切周、改作息、改开关）同步失效，漏一处就是"网格显示旧考试"。现算成本 = ≤7 列 × 考场数（≤ 几十）× 常数，可忽略；且**永不陈旧**。
- **为什么不并进 `buildColumn`**：`buildColumn` 是"节次槽位分配器"，塞考试进去要重写冲突/跨节逻辑 ⇒ 触碰 N-6（2026-09-29 事故的同一段路）。覆盖层序列法把 conflict 逻辑留在 `ExamBlocks`（纯、可单测），`buildColumn` **零改动**。
- **点击**：`router.pushUrl({url: 'pages/ExamPage', params: {term}})`，与 FAB「考试安排」（`:858`）同目标，不新开详情页（d-4）。
- **配色**：`shadedScheduleColors(isDark, 'normal', paletteName, courseFamily, courseColorOf(title), title)`——**用 `'normal'` 档**，不新开第 4 套 tint，不动 `ScheduleTint`（Q6 / §1.3 红线）。这也是 R2 回归安全的理由：考试块只读取色函数，不改变它。
- **与课程块重叠**：考试块在上层（后渲染），课程被遮；这是 P2 最小可用的可接受取舍，已列 §9-4。

### 5.5 设置页写路径（e-1~e-3 / X-2）

4 行布局（Q5）：

| 行 | 内容 | 说明副标题 |
|---|---|---|
| 1 | `显示周六` ｜ `显示周日`（两枚 Checkbox 同行，各占 `layoutWeight(1)`） | 行下一行小字：`两个开关独立；关掉的列不出现在网格里（默认都开）` |
| 2 | `高亮今天` | `今天那列加底色，默认开` |
| 3 | `当前时间线` | `网格里一条横线标出现在上到哪儿，默认开` |
| 4 | `考试色块` | `本周考试画成色块；关掉不影响「考试」页列表，默认开` |

- 位置：插在「网格分隔线」行之后（`ScheduleSettingsPage.ets:250` 与 `:252` 的「课程配色」之间）。「课程配色」自带 `top` 边框（`:257`），插入不影响它当分隔线。
- 写通路：仍是 `toggleDisplayFlag(KEY_*, on)`（`:68`）→ `saveScheduleDisplayFlag`，**不新增第二个存储入口**（e-2）。
- 生效路径：依赖 `SchedulePage.onWake()` 的 `loadDisplayFlags()`（`:408`），不新增广播（e-3）。
- **X-2 修法**：

```ts
private async toggleDisplayFlag(key: string, value: boolean): Promise<void> {
  try {
    await saveScheduleDisplayFlag(key, value);
    await this.loadDisplayFlags();
    this.toast = '已保存，切回课表生效';
  } catch (e) {
    this.toast = '保存失败，这次切换没生效：' + (e as Error).message;
    await this.loadDisplayFlags();   // ★回读真实值：让 Checkbox 回弹，不停在假状态
    warn('ScheduleSettings save flag fail: ' + JSON.stringify(e));
  }
}
```

> `loadDisplayFlags()` 会整体替换 `@State displayFlags`（新对象）⇒ 该行重建 ⇒ `Toggle.isOn` 按真实值重新初始化，视觉回弹。这条"回弹是否真发生"只能在真机上验（见 §9-5）。

---

## 6. 任务列表（按实现顺序，5 个任务）

> 硬约束：≤5 个任务；每任务 ≥3 个文件；按模块/层次分组，不按单文件拆；**每个任务结束时 `bash tools/run-tests.sh` 必须全绿**。

### T01 —— 纯逻辑底座（P0，1.0 天，无依赖）

- **源文件**
  - 新增 `entry/src/main/ets/corelogic/VisibleDays.ts`
  - 新增 `entry/src/main/ets/corelogic/CurrentTimeLine.ts`
  - 新增 `entry/src/main/ets/corelogic/ExamBlocks.ts`
  - 新增 `tools/test-visibledays.mjs`
  - 新增 `tools/test-currenttimeline.mjs`
  - 新增 `tools/test-examblocks.mjs`
  - 修改 `tools/run-tests.sh`（`suites` 追加 `test-visibledays test-currenttimeline test-examblocks`）
- **依赖**：无
- **验收判据**：**E2、C1 全部**；`test-visibledays` 覆盖 7 种开关组合的 dow 序列（含"只关周六 ⇒ 第 6 个元素 dow=7"）与 `hiddenTodayNote/forcedMakeUpNote` 全部 '' 分支；`test-examblocks` 覆盖 d-2（跨周不画）、d-3（`"待定"` 不画且 `unparsed=1`）、重叠丢弃、`span` 总和恒 13；三个新模块 `@kit` 命中数 = 0。
- **风险点**：`lineWeight` 的边界（`now > start` 严格大于、`now >= end` 记满节）必须与 Kotlin `isBefore` 逐字对齐，否则 13:20 那个点会差一节；`examSlotsOf` 的 `span` 总和必须断言 = 13（少一节就是网格塌一行）。

### T02 —— 网格列身份收敛（P0，1.25 天，依赖 T01）★ 全批最高风险

- **源文件**
  - 修改 `entry/src/main/ets/pages/SchedulePage.ets`（`visibleDays()`/`makeUpDows()`、两处 `ForEach` 换源、全部 `col.dow`、`blockKey(dow,…)`、`isToday()` 闸门 + `isCurrentWeek()`、`hintLines()`、X-1 a11y 修正、删本地 `DAY_LABELS` 改 import `DAY_LABEL`）
  - 新增 `tools/test-s05grid.mjs`（E3 + INV-2 命中数 + INV-3 命中数 + X-1 断言）
  - 修改 `tools/run-tests.sh`（追加 `test-s05grid`）
- **依赖**：T01
- **验收判据**：**A1 / A2 / A3 / A5 / A6 / A7（临时置 false 验）/ B1–B4 / E3**；
  `test-s05grid` 4 条断言全绿（无 `i + 1`、`visibleDays()` 恰好 2 次、`ForEach(DAY_LABELS` = 0、`showHighlightToday` 恰好 1 次、`DAY_LABEL[dayIndex - 1]` 存在）；
  编译绿；R1/R2/R3 观感不变。
- **风险点**：**只改结构、先不接设置页 UI**。验 A1/A2 时用代码内临时 `showSaturday: false`（改一行、验完立刻改回，**不许留在提交里**）。A2 的验法是"关之前 / 关之后逐列比对课名"，不是看列数。
- **X-1 单独记一条验据**：真机开读屏点周一课块应念"周一"、点周日课块应念"周日"（不是 `undefined`）。

### T03 —— 当前时间线（P1，1.0 天，依赖 T01、T02）

- **源文件**
  - 修改 `entry/src/main/ets/pages/SchedulePage.ets`（`nowMinutes`/`tickTimer`/`foreground`/`unsubFg` + **新增 `aboutToDisappear`** + `syncTicker`/`tick` + `timeLineTop()` + `Stack` 包裹与覆盖层 + `loadDisplayFlags`/`onWake` 末尾 `syncTicker`）
  - 修改 `tools/test-currenttimeline.mjs`（补 `lineTopVp` 换算、`minutesOfDayOf`）
  - 修改 `tools/test-s05grid.mjs`（追加：`setInterval` 周期 = 60000 且仅 1 处、`clearInterval` 存在、覆盖层 `hitTestBehavior(HitTestMode.None)`、`showCurrentTime` 消费点在 `timeLineTop()` 内、含 `isCurrentWeek()`）
- **依赖**：T01、T02
- **验收判据**：**C2 / C3 / C4 / C5 / C6 / C7 / C8**（C1 已在 T01）。
- **风险点**：`active` 不响应 App 退后台（见 §5.1），漏接 `AppForegroundState` ⇒ C7 必红；覆盖层漏 `hitTestBehavior(None)` ⇒ 全网格点不动（编译不报错）。

### T04 —— 考试色块（P2，1.0 天，依赖 T01、T02；可与 T03 并行）

- **源文件**
  - 修改 `entry/src/main/ets/pages/SchedulePage.ets`（`exams`、`loadExams()`、`examSlotsFor()`、`examBlockColors()`、每列考试覆盖层、点击 → `ExamPage`、`hintLines()` 追加考试两条提示）
  - 修改 `tools/test-examblocks.mjs`（补 d-5 解耦静态守卫：`SchedulePage.ets` 里 `ExamCache.save` 命中数 = 0）
  - 新增 `tools/test-s05exam.mjs`（`showExamInfo` 消费点唯一性、点击目标 = `pages/ExamPage`、pad 槽 `hitTestBehavior(None)`、不新增 tint 档）
  - 修改 `tools/run-tests.sh`（追加 `test-s05exam`）
- **依赖**：T01、T02
- **验收判据**：**D1–D5**；其中 **D3 必须亲手验"关色块 → 考试列表仍完整"**（N-10 丢数据风险）。
- **风险点**：①顺手把 `ExamCache` 也按开关过滤 ⇒ D3 失败、用户丢考试；②`KSSJMS` 真实样本缺失（`NotifyAdapter.ts:67` 已标注），D4 的"待定"必须真的不画且提示；③考试块与课程块重叠时的层级（§9-4）。

### T05 —— 设置页 + 逐键栅栏 + 收尾（P0/P1，1.0 天，依赖 T03、T04）

- **源文件**
  - 修改 `entry/src/main/ets/pages/ScheduleSettingsPage.ets`（4 行 UI + X-2 `catch`）
  - 修改 `tools/test-scheduledisplay.mjs`（**删 `:67-69` 假绿断言**，改 7 键逐键断言 + X-2 `catch` 栅栏）
  - 修改 `tools/run-tests.sh`（如新增套件需登记）
  - 修改 `AppScope/app.json5`（`72 → 73`、`1.0.0-alpha.73`）
  - 修改 `docs/ROADMAP.md`、`docs/parity-gap/02-schedule-ddl.md`
  - 新增 `evidence/s05-increment-<日期>/red/fence-red.log`（**拆红自证归档**）
- **依赖**：T03、T04
- **验收判据**：**E1（含拆红）+ A7 + R6 + X-2**。
- **拆红自证步骤（必须留下日志，不许只写"已验证"）**：
  1. `bash tools/run-tests.sh` → 全绿，存 `green.log`；
  2. 把 `isToday()` 里的 `this.displayFlags.showHighlightToday &&` **注释掉**；
  3. 再跑 `node --experimental-transform-types tools/test-s05grid.mjs` → **必须非零退出**，输出存 `red/fence-red.log`；
  4. 改回去，再跑一遍全绿，存 `green-2.log`。
  > 同样的手法对 `test-scheduledisplay.mjs` 至少再做一次（注释掉 `SchedulePage` 里某键的消费点 → 该键断言变红），证明"逐键断言"不是又一层假绿。
- **风险点**：逐键断言的**匹配串**要写死到"消费点特征"而不是"字段名出现"，否则 `displayFlags.showExamInfo` 只要在别处出现一次就又假绿（本设计的做法见 §8.2）。

**总计**：约 5.25 人天；关键路径 `T01 → T02 → T03 → T05`（T04 可并行插在 T02 之后）。

---

## 7. 依赖包

**零新增。** 本批只用仓库已有的运行时与工具链：

| 依赖 | 用途 | 状态 |
|---|---|---|
| `@kit.ArkUI`（`router` / `promptAction`） | 考试块点击、toast | 既有（`SchedulePage.ets:22`） |
| `@kit.AbilityKit`（`Context`） | 既有取数路径 | 既有（`:30`） |
| `@kit.ArkData`（经 `data/Prefs.ts`） | 开关与考试缓存读写 | 既有 |
| `core/AppForegroundState.ts` | 前台标志（ticker 闸门） | 既有纯逻辑，本批首次在课表页使用 |
| Node 22.7+（`--experimental-transform-types`） | 离线单测 | 既有（`tools/run-tests.sh:22-27`） |

无新增 npm 包、无新增系统 SDK、无新增权限、无新增路由（`pages/ExamPage` 已注册）。

---

## 8. 共享知识（跨文件约定，改一处必须同步）

### 8.1 类型与语义约定

| 约定 | 内容 |
|---|---|
| `DayCol.dow` | **1..7 绝对星期**，与 `java.time.DayOfWeek.getValue`、`CourseRow.SKXQ`、`dayOfWeekMon1` 同口径。**它不是渲染索引**，任何地方不得与之互推 |
| `DayCol.label` | `'一'..'日'`，来自 `DAY_LABEL[dow-1]`。页面**不再持有第二份**星期表 |
| 节次 | 一律 **1-based**（`sectionStart/sectionEnd/sectionFor/buildColumn/KSJC/JSJC` 全部 1-based）。考试块 `beginSection/endSection` 同为 1-based |
| 时刻 | 一律"当天分钟数"（`timeutil.ts` 口径）。纯函数**不读系统时间**，`now` 必须由调用方显式传入 |
| 日期 | epoch day（1970-01-01 = 0）。「本显示周」= `dayEpochOf(1)` 起 7 天 |
| 空值语义 | `lineWeight → null` = 不该画；`visibleDaysOf → []` **永不发生**；`planExamBlocks.unparsed > 0` = 必须上屏提示，不许静默 |
| `'（考试）'` 前缀 | 考试块标题固定 `'（考试）' + KCM`（对齐 Android `title = "(考试)\n名称"`），**不加角标**（Q6） |
| 键名/默认值 | **本批一字不改**（N-2）。任何"顺手统一"都是把老用户的值清掉 |

### 8.2 栅栏（测试）约定

| 约定 | 内容 |
|---|---|
| 逐键断言的匹配方式 | 每键断言**两个不同特征串**：①消费点 —— `SchedulePage.ets` 中出现 `displayFlags.<field>`（唯一消费点由 `test-s05grid`/`test-s05exam` 再收紧）；②开关点 —— `ScheduleSettingsPage.ets` 中出现 `KEY_<常量名>`。仅断言"字段名出现过"就是上一层假绿 |
| 静态栅栏不允许"MVP 放行" | 断言失败即退出码非零，不许 `console.warn` 了事 |
| 新增套件必须登记 | 新 `.mjs` 必须同时改进 `tools/run-tests.sh` 的 `suites`（未登记的套件永远不会跑，等于不存在） |
| 拆红日志 | 目录 `evidence/s05-increment-<日期>/red/`，内容是**真实非零退出**的原始输出，不许手写"预期会红" |

### 8.3 UI/渲染约定

| 约定 | 内容 |
|---|---|
| **覆盖层三条铁律** | ①不参与布局（高度与父级显式同高，用垫/`Blank` 而非 `.position()`）；②`hitTestBehavior(HitTestMode.None)` 的层不许挡点击（时间线）；③只给"真需要点击"的元素（考试块）保留命中 |
| z 序 | 同一 `Stack` 内**后渲染者在上层**：课块 Column → 考试覆盖层 → （外层）时间线覆盖层 |
| 列宽 | 每列 `layoutWeight(1)`，**不许写死宽度**——7 列→5 列变宽靠它自动分配（A4） |
| 纵向 | `CELL_H = 43` 恒定、13 节恒定；覆盖层的像素垫 = `CELL_H × 槽位跨度`，**不许**用百分比/权重混算（会与块高度差 1px，C2 目测就能看出来） |
| 提示行 | 统一走 `hintLines(): string[]` + `ForEach`，**放在表头之上、`Scroll` 之外**（不随网格滚走）；`''` 不进数组 ⇒ 不占位 |
| 颜色 | 只从 `this.p()`（`GridTokens`）与既有取色函数取；时间线用 `p().secondary`（对齐 Android `secondary`），考试块用 `'normal'` 档 |

### 8.4 版本与文档约定

- `AppScope/app.json5`：`versionCode 73` / `versionName 1.0.0-alpha.73`（**只在这一处**，`bm dump` 可核）。
- alpha 说明必须**如实**写两条默认态变化：「新增当前时间线（默认开）」「新增考试色块（默认开）」（PRD §0.2 / c-6）。
- `docs/ROADMAP.md` 与 `docs/parity-gap/02-schedule-ddl.md` 的证据列要写 **file:method**，不写"已实现"这种不可核的话。

---

## 9. 待明确事项（含本方默认决策与「改起来多便宜」）

| # | 事项 | 本方默认决策 | 改起来多便宜 | 需谁定 |
|---|---|---|---|---|
| 1 | `lineWeight` 用 `weight >= table.length` 而不是 Android 的 `!=` | **用 `>=`**。理由：某些自定义作息表可能存在节次重叠（用户可自定义 13 节），`!=` 会算出 `weight > 13` 并画出界外线；`>=` 只会"不画"。对合法表两者**行为完全一致** | 1 行 | 架构师（已决） |
| 2 | C1 的「12:50 → 落在第 5 节末与第 6 节初之间」实际值是 **恰好 5.0**（边界），不是"之间" | 按 Android 口径返回 5.0；单测断言 `weight === 5` 且 `0 < weight < 13`，**并注明"5.0 就是第 5/6 节边界"**。若按字面"落在之间"去写（例如放假想画在 5.5）就是**编造位置**（N-9） | 判据文案 | 主理人确认文案即可，代码不用改 |
| 3 | PRD §8 建议"设置页 UI 在第 3 步"，本设计挪到最后（§1.4） | 采纳本设计（原因：逐键栅栏要 7 键齐备才绿） | 若坚持 §8 顺序，`f-1` 需拆"5 键版（T03）→ 7 键版（T05）"两段，多约 0.25 天，且 T03 会短暂带一段将被替换的断言 | 主理人（默认采纳本设计） |
| 4 | 考试块与课程块**重叠**时怎么办（同一节既上课又考试） | 考试块在上层遮住课程块，课程块仍可通过未遮挡区域点击。理由：P2 最小可用；若要做"并排/缩小"，必须重写槽位分配 ⇒ 触碰 INV-4 | 中（0.5 天，改 `ExamBlocks` 槽位分配 + `buildColumn` 协同） | 主理人（默认按此） |
| 5 | X-2 的"Checkbox 视觉回弹"依赖 ArkUI 在 `@State` 对象替换后重新初始化 `Toggle.isOn` | 按此实现，并在 T05 真机验（判据：注入写盘失败后复选框回弹且 toast 说"没生效"）。若真机不回弹，退路是给该行 `ForEach` 加"值参与 key"强制重建（3 行） | 低 | 工程师真机确认 |
| 6 | **未修但已发现**：App 跨零点时 `todayDow`/`currentWeekNum` 不重算（只在 `aboutToAppear`/`applySchedule` 算） | **本批不修**（超出 S05 范围，且会牵动 B4 回归）。T03 的 ticker 偏偏让它变成"可达状态"（挂一夜后回来线在位、今日高亮不跟） | 低（`tick()` 里顺手 `computeToday()` 即可），但会新增一条回归面 | 主理人决定是否并入 |
| 7 | 考试排在**被隐藏的周末列**时的处理 | 默认：**不强制显示该列**（强制规则只给"有课"，避免 `visibleDays` 耦合考试数据、避免列集合随异步加载变化），但**必须上屏提示** `本周六有 1 场考试，该列已按你的设置隐藏（「考试」页仍完整）` | 低（提示已设计；若要强制显示，`visibleDays()` 入参加 `examDows`，约 10 行 + 1 条判据） | 主理人（默认按此） |
| 8 | 状态条「本周 M 节」在 5 列视图下**包含被隐藏列的课**（§2.6） | 保持"本周"口径不变。若主理人认为该改成"可见 X 节"，属文案 + 数字口径变更 | 低 | 主理人 |

> 除上述 8 条，其余需求项 PRD 已足够明确，**无其它待明确**。

---

## 10. ArkTS 铁律提醒 + 布局不变量落地检查表

### 10.1 ArkTS 铁律（写代码前逐条对照，违反必编译失败或真机错）

| # | 铁律 | 本批的具体坑 |
|---|---|---|
| 1 | `build()` / `@Builder` 内**禁局部变量**（`const/let`） | `visibleDays()`/`hintLines()`/`timeLineTop()`/`examSlotsFor()` 这类"派生值"必须做成**私有方法**，在 `@Builder` 里行内调用（页面既有写法同款：`headerCell` 内全部行内取） |
| 2 | 禁**对象字面量作类型注解** | 返回 `DayCol`/`ExamSlot`/`Block` 用具名 `interface`；`pages` 里不许出现 `let x: {a: number}` 这种写法 |
| 3 | 禁 `Object.assign` + 动态 `Record` | 需要多值返回就定义 `ExamPlan` / `ColumnResult` 这种具名结构（页面已有 `ColumnResult` 先例） |
| 4 | 无 `TextField`；`Toggle` 不是 `Switch` | 设置页新开关一律 `Toggle({ type: ToggleType.Checkbox, isOn: … })`（`:240` 同款） |
| 5 | `.align(Alignment.Top)` 必须挂 `Scroll` 自身 | 本批在 `Scroll` 里**再套一层 `Stack`**：`.align` 仍留在 `Scroll` 上（`:1088` 原样），不许移到 `Stack`/`Column` |
| 6 | `export { type X }` 的导出**不进本地作用域** | 三个新模块若需同时导出类型与函数，用 `export interface` + `export function` 分开写；页面 import 类型时用 `import type { DayCol }`（页面既有 `import type { TimeTable }` 先例 `:42`） |
| 7 | `corelogic/` 禁 import `@kit.*` | 三个新模块必须能被 `node --experimental-transform-types` 直接 import（`VisibleDays`/`CurrentTimeLine`/`ExamBlocks` 的 import 只允许 `./timeutil.ts`、`./NotifyAdapter.ts`、`./StudySpotLogic.ts`、`../core/model/SchoolModels.ts`） |
| 8 | `Array.from({length})` 不可靠 | 需要 `[1..13]` 用既有 `SECTIONS` 常量；需要 `[1..7]` 用 `for` 循环 push（`visibleDaysOf` 就是这样） |
| 9 | `ForEach` key 必须由内容派生、且**覆盖所有会变的显示字段** | 列 key 用 `'g_' + col.dow`（**不用索引**）；块 key 继续走 `blockKey(dow, idx, b)`（`:1407-1416` 的教训） |
| 10 | 定时器必须收尾 | `aboutToDisappear` 清 `setInterval` + 退订 `AppForegroundState`（本页**原先没有** `aboutToDisappear`，T03 必须新增） |

### 10.2 INV-1 ~ INV-7 落地检查表（T02 完成后逐条自检，评审逐条核）

| 不变量 | 落地手段 | 怎么核（命令级） | 谁负责 |
|---|---|---|---|
| **INV-1** 星期身份只来自 `dow` | `visibleDaysOf` 枚举 dow；页面全部 `col.dow`；`blockKey(dow,…)` | `node tools/test-s05grid.mjs`（无 `i + 1` 断言）；`node tools/test-visibledays.mjs`（只关周六 ⇒ 第 6 个 dow = 7） | T02 |
| **INV-2** 表头/网格同源 | 两处 `ForEach(this.visibleDays())` | `test-s05grid`：`this.visibleDays()` 命中数 = 2、`ForEach(DAY_LABELS` = 0 | T02 |
| **INV-3** 今日高亮三处同进同出 | 闸门只在 `isToday()` 内 | `test-s05grid`：`showHighlightToday` 全文件命中数 = 1 | T02 |
| **INV-4** 跨节块高度不受时间线/考试块影响 | 覆盖层垫 `CELL_H × span` + `Blank`，与父级同高；`CELL_H`/`height(CELL_H * b.span - 2)` 零改动 | 真机 A5 + 目测考试块与课块节次对齐；`test-s05grid`：`height(CELL_H` 相关行与基线逐字一致（diff 审核） | T02/T03/T04 |
| **INV-5** 点击身份来自 `b.course` 与 `col.dow` | `courseBlock(b, col.dow)`；详情角标走 `headerBadge(col.dow)` | 真机 A3（关周日后详情课名/教室/节次与关之前一致、补课列「按周X」正确） | T02 |
| **INV-6** FAB 与详情互斥不复活 | 新覆盖层都在 `Scroll` 内、不引入页面级绝对层；`:1218-1220` 的 `if (this.isEmbedded && this.selected === null)` **一字不改** | `test-scheduledisplay.mjs` 既有两条 FAB 栅栏（保留）+ 真机点课块后面板与 FAB 不叠 | T03/T04 |
| **INV-7** 调休/放假列语义不变 | `buildColumn`/`planOn`/`sourceDay`/`headerBadge` 零改动；隐藏只在"列是否渲染"这一层 | 真机 R3（**在关周末状态下**验：放假列转灰+「放假」、补课列装对应星期的课+「按周X」）；Q1 场景：关周六 + 10/10 周六按周四上课 ⇒ 周六列**必须出现**且标「按周四」 | T02 |

### 10.3 判据 → 设计落点索引（QA 可直接按这张表提测）

| 判据 | 落在哪 | 备注 |
|---|---|---|
| A1/A2/A4 | §2.4 两处 `ForEach` 换源 + `layoutWeight(1)` 自动分配 | A2 必须逐列比对课名 |
| A3/A5 | `col.dow` 全透传 + 覆盖层不参与布局 | — |
| A6 | `hiddenTodayNote` + `hintLines()` | 仅"本周"显示 |
| A7 | 设置页两枚独立 Checkbox（不合并成一键） | N-3 |
| A8 | `headerDate` 原有 `-1` 守卫不变 | 开学日缺失列仍在 |
| B1–B4 | §5.2 单点闸门 + `isCurrentWeek()` | B4 是回归 |
| C1 | `test-currenttimeline.mjs`（T01） | 见 §4.3 数值表 |
| C2/C3/C4 | §5.3 覆盖层 + `timeLineTop() >= 0` 才渲染（连透明占位都不留） | C3 的"不是变透明但仍占位"靠 `if` 包裹 |
| C5 | `isCurrentWeek()` 进闸门（Q3） | 与 Android 的可解释差异 |
| C6/C7 | `syncTicker` 启动前先 `tick()`；`AppForegroundState` 订阅 + 每条 tick 打 `info` | C7 靠日志取证 |
| C8 | `lineWeight(this.table, …)` 读 `this.table`（用户自定义作息） | 不许读 `FALLBACK_TIME_TABLE` |
| D1–D5 | §5.4 + `test-examblocks.mjs` | D3 必须真机手验 |
| E1 | T05 逐键断言 + 拆红日志 | §8.2 |
| E2 | T01 `test-currenttimeline` | — |
| E3 | T02 `test-s05grid` | — |
| R1 | `showBorder`/`showDivider` 两个消费点零改动 | 逐像素一致 |
| R2 | 考试块只"读"取色函数，`ScheduleTint` 零改动 | — |
| R3 | INV-7 表 + Q1 场景 | 关周末状态下验 |
| R4/R5 | 不受本批影响（`SwipeGesture` `:1092`、`onFocusCourseChanged` `:443` 未改） | 列数变化后仍可滑/可跳 |
| R6 | 键名与默认值零改动 + 设置页 4 行落盘 | 杀进程重启保持 |
| X-1 | `DAY_LABEL[dayIndex - 1]`（`:1276`） | 读屏单独记验据 |
| X-2 | §5.5 `catch` + 回读 + 如实 toast | 回弹见 §9-5 |
