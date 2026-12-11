# S05 课表显示开关 —— 静态审查清单（代码定稿后逐条打勾）

> **这不是审查报告**。S05 实现仍在工作区（未提交），本文件是**待核清单 + 已知高危点**：
> 每条给出「怎么查（命令）→ 期望什么 → 破了会怎样」。工程师交付后按顺序打勾，
> 全部 `[x]` 才能进真机验收（`check-s05-device.py`）。
>
> - 基线：`main` @ `982a8c6`，工作区含 T01–T05 未提交改动（`SchedulePage.ets` /
>   `ScheduleSettingsPage.ets` / `corelogic/{VisibleDays,CurrentTimeLine,ExamBlocks}.ts` /
>   `tools/test-*.mjs` / `run-tests.sh`）。
> - **行号一定会漂**：一律按**符号锚定**，行号只作"快照参考（2026-12-11 14:0x）"。
> - 所有命令在仓库根 `F:/Agent_Work/BIT-102/harmony/BIT101-harmony` 下跑（Git Bash）。
> - 命中数里的「参考值」是**当前快照实测**，不是结论；打勾时以你自己跑出来的为准。

## 0. 一句话使用法

```bash
# 0.1 先跑既有套件（工程师应已登记这 5 个）
bash tools/run-tests.sh                      # 期望：全部通过，无「失败套件」

# 0.2 五个必跑的静态/单测套件
node --experimental-transform-types tools/test-scheduledisplay.mjs
node --experimental-transform-types tools/test-visibledays.mjs
node --experimental-transform-types tools/test-currenttimeline.mjs
node --experimental-transform-types tools/test-s05grid.mjs
node --experimental-transform-types tools/test-s05exam.mjs

# 0.3 剥注释计数（本仓库的注释里大量写着"禁止 X"/"永不 X"，裸 grep 会把注释算成命中）
#     用法：node /tmp/s05count.mjs <文件> <正则> [期望次数，默认 0]
#     退出码 0 = 命中数等于期望；1 = 不等（可直接当栅栏用）
cat > /tmp/s05count.mjs <<'EOF'
import { readFileSync } from 'node:fs';
const [file, pattern, wantRaw] = process.argv.slice(2);
const want = wantRaw === undefined ? 0 : Number(wantRaw);
const src = readFileSync(file, 'utf8')
  .replace(/\/\*[\s\S]*?\*\//g, '').replace(/^\s*\/\/.*$/gm, '');
const n = (src.match(new RegExp(pattern, 'g')) || []).length;
console.log(file + '  /' + pattern + '/  =>  ' + n + '（期望 ' + want + '）');
process.exit(n === want ? 0 : 1);
EOF
```

> 下文凡标「**剥注释**」的计数都用这条；标「裸 grep」的只作定位用。
> 栅栏绿 ≠ 没问题：下面 11 组是**栅栏覆盖不到 / 覆盖得不够**的地方，必须人眼过。

---

## 1. INV-1：列身份只能来自 `col.dow`，五处调用点不许出现 `i + 1`

**为什么是第一高危**：`buildColumn(dayIndex)` 一个参数干两件事（筛课 `c.SKXQ`、查教学调整
`dayEpochOf/planOn`）。列一隐藏，`i + 1` 与真实星期脱钩 ⇒ **所有课整体错位一天且不报错**，
只有 A2 逐列比对能抓到。

```bash
F=entry/src/main/ets/pages/SchedulePage.ets

# 1.1 五处渲染调用点 + recountWeek 的 1 处（剥注释后 = 6，下面 1.1b 直接断言）
grep -n "this.buildColumn(\|this.columnBg(\|this.headerCell(\|this.courseBlock(\|SchedulePage.blockKey(" $F
node /tmp/s05count.mjs $F "this\.buildColumn\(|this\.columnBg\(|this\.headerCell\(|this\.courseBlock\(|SchedulePage\.blockKey\(" 6

# 1.2 残留的 i + 1（剥注释后 = 1，且在 firstWeekOf() 里，合法）
grep -n "i + 1" $F
node /tmp/s05count.mjs $F "i \+ 1" 1

# 1.3 两处 ForEach 的 key 必须含 dow（剥注释后 = 2）
node /tmp/s05count.mjs $F "'h_' \+ col\.dow|'g_' \+ col\.dow" 2
```

- [ ] 五处**渲染**实参依次是 `col.dow`（表头 `col.label, col.dow`；块 key `blockKey(col.dow, idx, b)`）
- [ ] 第 6 处命中是 `recountWeek()` 的 `buildColumn(day)`，`day` 来自 `for (day = 1..7)` —— 那是 dow 本身，**保持不改**
- [ ] `i + 1` 的**唯一**命中在 `firstWeekOf()`，不在任何列/块调用点
- [ ] `blockKey(dow, idx, b)` 第一参是 dow（2026-10-20「数据到位但网格不渲染」就是 key 错位）
- [ ] **反向自证**：临时把 `buildColumn(col.dow)` 改成 `buildColumn(1)`，`node tools/test-s05grid.mjs` 必须非零退出（栅栏有效），改回

> 破了的表现：6 列/5 列看着正常，**周一列装的是周二的课**；详情里的教室也对不上。

---

## 2. INV-2：表头与网格共用同一个 `visibleDays()`

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
node /tmp/s05count.mjs $F "this\.visibleDays\(\)" 2      # 表头 + 网格各一次
node /tmp/s05count.mjs $F "ForEach\(DAY_LABELS" 0        # 聚合写法已消失
node /tmp/s05count.mjs $F "DAY_LABELS" 0                 # 页面不再持有第二份常量表
grep -n  "export const DAY_LABEL" entry/src/main/ets/corelogic/VisibleDays.ts   # 全仓唯一一份
```

- [ ] `this.visibleDays()` 恰好 **2** 次（表头一次、网格一次），且都在 `build()` 的 ForEach 数据源位置
- [ ] 页面里 **0** 处 `DAY_LABELS` / `ForEach(DAY_LABELS`
- [ ] `visibleDays()` 是**方法**不是 `@State` 缓存（缓存要有失效点，本批刻意不缓存）
- [ ] `visibleDaysOf(...)` 的入参来自 `displayFlags.showSaturday/showSunday` + `makeUpDows()`，**没有**直接读 `adjustments/week`（纯函数被污染 ⇒ Node 单测跑不起来）

> 破了的表现：表头 5 列 / 网格 7 列（或反之），A1 直接红。

---

## 3. INV-3：今日高亮闸门只在 `isToday()` 内部（单点）

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
node /tmp/s05count.mjs $F "showHighlightToday" 1         # 恰好 1：只在 isToday() 内
node /tmp/s05count.mjs $F "this\.isToday\(" 3            # columnBg / 表头字重 / 表头底色
grep -n "private isToday" $F
```

- [ ] `showHighlightToday` 全文件 **1** 次，位置在 `isToday()` 的 return 表达式里
- [ ] `isToday()` 判据仍是 `dow === todayDow && isCurrentWeek()`，**没有**改成 `date == today`（N-8：改了会让 2026-10-20「翻周也高亮」复活）
- [ ] `isCurrentWeek()` 是 `week === currentWeekNum`（抽出后行为等价：`week ≥ 1` 恒真于 `currentWeekNum = -1`）
- [ ] 三个调用点**一个字都没改**（`git diff` 看这三处只有上下文、无 +/- 行）

> 破了的表现：底色关了、表头字还加粗（半吊子态），B1 失败。

---

## 4. 当前时间线覆盖层（c-3 / c-5 / INV-4 / INV-6）

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
grep -n "hitTestBehavior" $F
node /tmp/s05count.mjs $F "hitTestBehavior" 3            # 时间线 None ×1 + 考试 pad None ×1 + 考试层 Transparent ×1
node /tmp/s05count.mjs $F "setInterval" 1                # 只允许 ticker 那一处
node /tmp/s05count.mjs $F "\.position\(" 0               # 时间线不许用 position
node /tmp/s05count.mjs $F "align\(Alignment\.Top\)" 1    # 必须挂在 Scroll 自身
grep -n "aboutToDisappear\|clearInterval\|syncTicker\|AppForegroundState" $F
```

逐项：

- [ ] **`hitTestBehavior(HitTestMode.None)` 在时间线覆盖层上**（参考 :1395 附近）。漏了 ⇒ 覆盖层铺满整块网格、吞掉所有课块点击，**编译不报错、真机全废**
- [ ] 覆盖层结构是「精确像素垫 `Row().height(timeLineTop())` + 2vp 线 + `Blank()`」，**不是** `.position()`（`.position()` 在 ArkUI 里可能仍占布局槽位，把 Stack 撑成两倍高）
- [ ] 覆盖层 `.height(CELL_H * TOTAL_SECTIONS)` 与网格同高；`CELL_H` 与 `courseBlock` 高度 `CELL_H * b.span - 2` **零改动**（INV-4）
- [ ] 只有 `timeLineTop() >= 0` 才 `if` 渲染（关掉/不该画时**连透明占位都不留**，C3/C4）
- [ ] `timeLineTop()` 四道闸门齐全：`showCurrentTime` 关 → -1；`!isCurrentWeek()` → -1；`lineWeight === null` → -1；否则 `lineTopVp(weight, CELL_H)`
- [ ] `lineWeight(this.table, …)` 读的是 **`this.table`**，不是 `FALLBACK_TIME_TABLE`（C8）
- [ ] ticker：`need = active && foreground && displayFlags.showCurrentTime`，`setInterval(..., 60000)`，**仅一处** `setInterval`
- [ ] `AppForegroundState.get().onChange(...)` 已接（只判 `active` 不够：App 退后台时页签可见性不变 ⇒ 后台继续 tick，C7 红、违反 N-5）
- [ ] `aboutToDisappear()` **新增**且清 `clearInterval` + 退订 `unsubFg`（本页原先没有这个方法）
- [ ] `tick()` 里重算 `todayDow` 与 `currentWeekNum`（跨零点修复，主理人已并入），并打 `info('…timeline tick now=')`（C6/C7 的取证靠这条日志，不打就判不了）
- [ ] `foreground` 是**普通字段**不是 `@State`（用 `@State` 会引入无意义整页重建）

> 破了的表现：网格点不动（漏 None）/ 线画在错误周（漏 isCurrentWeek）/ 退后台仍在 tick（漏 foreground）/ 横线比时间列高 2vp（lineTopVp 没减半）。

---

## 5. d-5 丢数据栅栏：`SchedulePage.ets` 里 `ExamCache.save` 命中数 = 0

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
# 5.1 裸 grep 会命中 1 —— 那是 :688 注释（"本页永不 ExamCache.save"），别慌
grep -n "ExamCache.save" $F

# 5.2 剥注释后必须是 0
node /tmp/s05count.mjs $F "ExamCache\.save" 0

# 5.3 exams 有没有被"顺手按开关过滤"（比 save 更隐蔽的丢数据路径；剥注释参考 5 处）
grep -n "this.exams" $F
node /tmp/s05count.mjs $F "this\.exams" 5
```

- [ ] 剥注释后 **0** 命中
- [ ] 页面只 `ExamCache.load(this.term)`，赋给 `@State exams`，**没有任何按开关过滤 exams 的写法**（`exams.filter(... showExamInfo ...)` 之类 = d-5 破）
- [ ] 考试页 `pages/ExamPage.ets` **零改动**（`git diff --stat -- .../ExamPage.ets` 无输出）
- [ ] 反向自证：临时加一行 `// x` 无意义；改为**真的**把 `loadExams` 里 `this.exams` 置空并跑一次真机 → 考试页应仍完整（说明 ExamPage 自取数据），确认后改回

> 破了的表现：关掉「考试色块」→ 用户再也看不到考试（N-10 用户丢数据级）。

---

## 6. 逐键栅栏真伪：7 键必须各有「消费点 + 开关点」两个不同特征串

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
S=entry/src/main/ets/pages/ScheduleSettingsPage.ets

# 6.1 每键在课表页的消费点（剥注释后总 14 次；按符号看：sat/sun 各 4、highlight 1、
#     currentTime 2、exam 1、border 1、divider 1）
node /tmp/s05count.mjs $F "displayFlags\.show" 14
grep -n "displayFlags\.show" $F

# 6.2 设置页开关点（剥注释后 = 7，7 键各一次）
node /tmp/s05count.mjs $S "toggleDisplayFlag\(KEY_SHOW" 7

# 6.3 设置页 Checkbox 回显绑定（剥注释后 = 7）
node /tmp/s05count.mjs $S "isOn: this\.displayFlags" 7
```

> **E1 归属（2026-12-11 裁决）**：E1 = **两套栅栏各自的拆红都算** ——
> `test-scheduledisplay`（逐键 7 键）与 `test-s05grid`（INV-3 闸门命中数）任一拆红能证明
> 对应断言有效。两套拆红日志都要登记 `red_logs`（只登记一套也能过，但 detail 会写明缺口）。

- [ ] 7 个键**每个**都同时满足：① 课表页有 `displayFlags.<field>`（消费）② 设置页有 `toggleDisplayFlag(KEY_*, on)`（开关）③ 设置页 `isOn: this.displayFlags.<field>`（回显）
- [ ] 旧假绿断言已删：`test-scheduledisplay.mjs` 里**不再**有"页面 import 了 store / 调了 loadScheduleDisplay"这种单条断言
      （裸 grep 会命中 1 处**注释**——那句"旧版 :67-69 已删除"；`node /tmp/s05count.mjs tools/test-scheduledisplay.mjs "loadScheduleDisplay\|import 了 store"` 必须 0）
- [ ] 栅栏先**剥注释**再计数（否则"把闸门注释掉"也能骗过 —— 拆红第②组就是靠这个）
- [ ] **拆红自证归档**：注释掉 `isToday` 里的 `showHighlightToday` → `test-s05grid` **非零退出**；注释掉某键消费点 → `test-scheduledisplay` 非零退出；原始输出存 `evidence/s05-increment-<日期>/red/*.log`（不许手写"预期会红"）
- [ ] ⚠️ **已知残余弱点（P2，不阻塞本批）**：逐键断言只能证明"字段名在文件里出现过"，证明不了"消费点在渲染路径上"。极端情况：把 `showExamInfo` 留在没人调用的私有方法里，栅栏仍绿。**人眼确认**这 5 个消费点都在渲染链上（`visibleDays()` / `isToday()` / `timeLineTop()` / `syncTicker()` / `examPlan()`）

> 破了的表现：测试全绿、真机开关无效（这正是 PRD §0.3 要消灭的"假开关"）。

---

## 7. X-1：课程块无障碍文本的星期索引

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
node /tmp/s05count.mjs $F "DAY_LABEL\[dayIndex - 1\]" 1   # 正确写法恰好 1（courseBlock 的 a11y）
node /tmp/s05count.mjs $F "DAY_LABEL\[dayIndex\]" 0       # 旧错误写法：剥注释后必须 0
node /tmp/s05count.mjs $F "DAY_LABEL\[[^\]]*- 1\]" 5      # 全页正确写法共 5 处
```

- [ ] `courseBlock` 的 `accessibilityText` 用 `DAY_LABEL[dayIndex - 1]`
- [ ] 考试块的 a11y 也是 `DAY_LABEL[dow - 1]`
- [ ] 真机验据单列：开读屏点**周一**课块念「周一」、点**周日**课块念「周日」（不能是 `undefined`）

> 破了的表现：读屏把周一念成周二、周日念「undefined」（INV-1 做错时这个缺陷会更隐蔽地扩散）。

---

## 8. X-2：`saveScheduleDisplayFlag` 失败路径

```bash
grep -n -A12 "private async toggleDisplayFlag" entry/src/main/ets/pages/ScheduleSettingsPage.ets
```

- [ ] 有 `try { … } catch (e) { … }`
- [ ] 成功才 `toast = '已保存，切回课表生效'`
- [ ] catch 里：如实提示（含「没生效」）+ `await this.loadDisplayFlags()`（回读真实值让 Checkbox 回弹）+ `warn(...)`
- [ ] 只有**一处**写调用（`grep -n "saveScheduleDisplayFlag" ...` 参考 2：1 个 import + 1 个调用，e-2）
- [ ] 真机：注入写盘失败后复选框**回弹**且 toast 说没生效（§9-5 已标注只能真机验；不回弹的退路是给该行 ForEach key 加值参与）

> 破了的表现：写盘失败仍提示「已保存」，用户以为生效了。

---

## 9. 既有消费点未破：`showBorder` / `showDivider` 渲染路径零改动（R1 逐像素）

```bash
F=entry/src/main/ets/pages/SchedulePage.ets

# 9.1 两个既有消费点现在在哪（行号已漂：原 :1064 / :1269-1272；剥注释后各 1 次）
grep -n "showDivider" $F
grep -n "showBorder"  $F
node /tmp/s05count.mjs $F "showDivider" 1
node /tmp/s05count.mjs $F "showBorder" 1

# 9.2 与基线逐行比对这两段（只允许上下文移动，不允许改内容）
git diff 982a8c6 -- $F | grep -n "showDivider\|showBorder"
```

- [ ] `showDivider` 仍控制**空单元格**的 `border({ width: { bottom: 0.5, right: 0.5 } })`
- [ ] `showBorder` 仍控制 `{ left: 4, right: 1, top: 1, bottom: 1 }` / `{ left: 4, right: 0, top: 0, bottom: 0 }`
- [ ] `git diff` 里这两个符号的 +/- 行**只应出现在整段被移动**时（若 diff 显示值被改 ⇒ R1 破）
- [ ] `corelogic/ScheduleTint.ts` 零改动（`git diff --stat` 无输出）；考试块只**读** `shadedScheduleColors(..., 'normal', ...)`，没新增第 4 套 tint（R2）
- [ ] `SettingIndexCards.ts` 仍是 12 张卡、`main_pages.json` 未动、`pages/ExamPage.ets` 未动（架构 §3.3「明确不动」清单）

---

## 10. ArkTS 铁律（编译能过但真机错的那一类）

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
S=entry/src/main/ets/pages/ScheduleSettingsPage.ets
C="entry/src/main/ets/corelogic/VisibleDays.ts entry/src/main/ets/corelogic/CurrentTimeLine.ts entry/src/main/ets/corelogic/ExamBlocks.ts"

# 10.1 build()/@Builder 内禁 const/let（粗查：命中后人工确认是否真在 builder 体内）
grep -n "^\s*@Builder" $F
grep -n -A40 "@Builder" $F | grep -E "[0-9]+[-:]\s*(const|let) " || echo "0 命中"

# 10.2 corelogic 三个新模块零 @kit（注释里写着"零 @kit"，必须剥注释；剥注释后 = 0）
for f in $C; do node /tmp/s05count.mjs "$f" "@kit\.|@ohos\." 0; done

# 10.3 开关必须是 Toggle + Checkbox（剥注释后 = 7）
node /tmp/s05count.mjs $S "Toggle\(\{ type: ToggleType\.Checkbox" 7

# 10.4 Array.from({length}) 不可靠 —— 一律 SECTIONS / for 循环（剥注释后 = 0）
node /tmp/s05count.mjs $F "Array\.from" 0
for f in $C; do node /tmp/s05count.mjs "$f" "Array\.from" 0; done

# 10.5 三个新模块的 import 白名单（只许 timeutil / SchoolModels / NotifyAdapter / StudySpotLogic / VisibleDays）
for f in $C; do echo "-- $f"; grep -n "^import" "$f"; done
```

- [ ] `build()` / `@Builder` 体内**没有** `const`/`let`（派生值全做成私有方法，行内调用）
- [ ] 没有对象字面量作类型注解（返回 `DayCol` / `ExamSlot` / `Block` 用具名 interface）
- [ ] 没有 `Object.assign` / 动态 `Record`
- [ ] 三个新模块 import 只允许 `./timeutil.ts` / `./NotifyAdapter.ts` / `./StudySpotLogic.ts` / `../core/model/SchoolModels.ts`（`grep -n "^import" 三个文件`）
- [ ] `.align(Alignment.Top)` 仍挂在 **`Scroll` 自身**（新增的那层 `Stack` 上不许挂 align）
- [ ] `SECTIONS` 常量用于 1..13（没有 `Array.from({length:13})`）
- [ ] 时间线 line 粗 `LINE_THICK_VP = 2`，`lineTopVp = weight*CELL_H - LINE_THICK_VP/2`（减半：让线**压在**边界上，C2 目测才对得上）

---

## 11. 考试覆盖层（T04，独立高危点）

```bash
F=entry/src/main/ets/pages/SchedulePage.ets
node /tmp/s05count.mjs $F "examSlotsFor" 3        # 定义 1 + 调用 2
node /tmp/s05count.mjs $F "hitTestBehavior" 3     # 含考试 pad(None) 与考试层(Transparent)
node /tmp/s05count.mjs $F "router\.pushUrl\(\{ url: 'pages/ExamPage'" 3
# 3 处 = FAB 两个变体（内嵌/独立）+ 考试块；**考试块那处必须带 .catch**（pushUrl 失败要留日志）
grep -n -A2 "router.pushUrl({ url: 'pages/ExamPage'" $F
```
```

- [ ] `buildColumn` **零改动**（N-6：2026-09-29 事故同一段路）；考试块走独立覆盖层槽位序列
- [ ] 每个 `'pad'` 槽 `.hitTestBehavior(HitTestMode.None)`；外层容器 `Transparent`（否则 pad 吃掉课块点击）
- [ ] 考试块在课块**之后**渲染（z 序在上），且点击目标 = `pages/ExamPage`（不新开详情页）
- [ ] `planExamBlocks` 渲染期现算，**不缓存进 `@State`**（缓存要在 5 个入口失效，漏一处 = 显示旧考试）
- [ ] `examSlotsOf` 的 `span` 总和恒 = 13（否则网格塌一行/多一行）
- [ ] `showExamInfo` 关掉时**连考试提示也不出**（否则「该列已按你的设置隐藏」在没有色块时自相矛盾）

---

## 12. 已知高危点速查（按"破了会怎样"排序）

| # | 高危点 | 破了的表现 | 机器能否抓 | 看哪条 |
|---|---|---|---|---|
| 1 | 五处调用点用了 `i + 1` | 全部课错位一天，不报错 | `test-s05grid` + A2 逐列比对 | §1 / A2 |
| 2 | 时间线覆盖层漏 `HitTestMode.None` | 整个网格点不动（详情打不开） | 栅栏 grep + 真机点课块 | §4 |
| 3 | 表头/网格双源（一处 `DAY_LABELS`） | 表头 5 列 / 网格 7 列 | 命中数 = 2 / 0 | §2 / A1 |
| 4 | 高亮闸门加在调用点而非 `isToday` | 底色没了字还粗 | `showHighlightToday` 命中数 = 1 | §3 / B1 |
| 5 | `loadExams` 顺手按开关过滤 | 关色块后考试列表也没了（丢数据） | `ExamCache.save`=0 抓不到**过滤**，需人眼 | §5 / D3 |
| 6 | 只判 `active` 不接前台状态 | 退后台仍 tick，耗电 + C7 红 | grep `AppForegroundState` | §4 / C7 |
| 7 | `timeLineTop` 读 `FALLBACK_TIME_TABLE` | 改作息线不动 | C8 对比两次 layout | §4 / C8 |
| 8 | 忘记 `aboutToDisappear` | 离开页面定时器继续跑 | grep 方法存在 | §4 |
| 9 | 考试块 pad 槽没设 None/Transparent | 考试列整列点不动 | grep + 真机 | §11 |
| 10 | 逐键栅栏留成"字段名出现过" | 假绿 | 拆红自证 | §6 / E1 |

---

## 13. 判据 → 清单项 → 真机脚本 三方对照

| 判据 | 静态清单项 | 真机脚本（`check-s05-device.py`） |
|---|---|---|
| A1 / A2 / A3 / A5 / A7 / A8 | §1 §2 | A1（6 列）、A2（**逐列课名**）、A3、A5、A7、A8 |

> A1/A2 的"5/6 列"**只在无周末补课的周成立**（Q1 定案②会强制显示补课列）。采集时优先挑
> 无补课的周；只能在补课周采时，把强制显示的星期写进 `observations.a1_forced_dows` /
> `a2_forced_dows`，脚本会按「基础列 + 强制列」判并把补课列排除出课名比对。
>
> **A8 按裁决不排真机**（2026-12-11）：清 `firstDay` 会破坏用户真实学期数据，代价与收益
> 不成比例；该分支纯防御性，已由 `visibleDaysOf(null/0)` 单测覆盖。脚本对 A8 固定报
> PENDING 并在 detail 写明这条理由（不是"未验"）。
>
> **验收排期按架构（T05 收尾），不看 PRD §8。**
| A4 | §2（`layoutWeight(1)`） | A4（列宽比 + 课名不截断） |
| A6 | §4（`hintLines()` 在 Scroll 外） | A6（提示文案） |
| B1–B4 | §3 | B1（三处同消）、B2、B3、B4 |
| C1 / E2 | §10（纯函数边界） | C1（node 独立断言）、E2（套件日志） |
| C2–C8 | §4 | C2（第 3 节对齐）、C3、C4、C5、C6、C7、C8 |
| D1–D5 | §5 §11 | D1、D2、**D3（MANUAL 手验）**、D4、D5 |
| E1 / E3 | §1 §6 | E1（含拆红日志）、E3 |
| R1 / R2 | §9 | R1、R2（`[obs]`） |
| R3 | §11（教学调整零改动） | R3 |
| R4 / R5 / R6 | — | R4、R5、R6（`[obs]`） |
| X-1 / X-2 | §7 §8 | X-1、X-2（`[obs]`） |

---

## 14. 走查记录（工程师填；每条后面写"过/不过 + 证据命令输出摘要"）

| 组 | 内容 | 结论 | 证据（命令或文件:行） | 走查人/时间 |
|---|---|---|---|---|
| 1 | INV-1 五调用点 | ☐ | | |
| 2 | INV-2 单一数据源 | ☐ | | |
| 3 | INV-3 单点闸门 | ☐ | | |
| 4 | 时间线覆盖层 + ticker | ☐ | | |
| 5 | d-5 `ExamCache.save`=0 且无 exams 过滤 | ☐ | | |
| 6 | 逐键栅栏（含拆红归档） | ☐ | | |
| 7 | X-1 a11y 索引 | ☐ | | |
| 8 | X-2 失败路径 | ☐ | | |
| 9 | R1 既有消费点零改动 | ☐ | | |
| 10 | ArkTS 铁律 | ☐ | | |
| 11 | 考试覆盖层 | ☐ | | |

> 全部 `[x]` 之后才进真机：按 `python evidence/s05-qa-20261211/check-s05-device.py --emit-manifest`
> 的契约采集证据，`--evidence <采集目录>` 跑判据。**本轮（alpha.72 设备）不做真机采集。**
