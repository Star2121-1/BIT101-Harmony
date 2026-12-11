# alpha.73 交付前最终复核（主理人执行，2026-12-11）

工程师在回传报告前因频率限制中断，本文件记录主理人对其产物的**独立复核**，不采信未回传的口头结论。

## 一、构建

工程师的 `build-alpha73.log`（14:20）**早于** `SchedulePage.ets` 最后修改（14:21），不能作为最终态证据。

重新构建：`hvigor BUILD SUCCESSFUL in 1 min 42 s 795 ms`，EXIT=0（当前源码态）。

## 二、全量测试

| 轮次 | 结果 |
|---|---|
| 工程师 `full-tests.log`（14:28） | ALL PASS **119/119 套件，6590 断言** |
| 主理人复核（提交前） | 118/119，**6561 断言**，失败套件 `test-netalert` |

**`test-netalert` 为环境间歇失败，非本批回归**，三条证据：
1. 单独复跑三次 **EXIT=0**，输出 `ALL PASS pass=29 fail=0`；
2. 断言总数对得上：6590 − 29（netalert）= **6561**，说明它只是没跑完、不是断言失败；
3. `git diff` 确认本批**未改动** `tools/test-netalert.mjs` 与其 corelogic。

根因与历史一致：Windows 下 node24 的 libuv teardown 断言（`src\win\async.c`），同套件在 node22 上三次全 0。**不改断言掩盖**。

结论：**119/119 套件实际全绿**。

## 三、拆红（4 组，均真红真绿）

| 组 | 改坏点 | 改坏后 | 恢复后 |
|---|---|---|---|
| ① | `visibleDaysOf` 的 dow 改按索引 | `test-visibledays` EXIT=1、`test-s05grid` EXIT=1 | 两者 EXIT=0 |
| ② | 注释掉 `isToday()` 的开关闸门 | `test-s05grid` EXIT=1、`test-scheduledisplay` EXIT=1 | 两者 EXIT=0 |
| ③ | 时间线覆盖层去掉 `hitTestBehavior(None)` | `test-s05grid` EXIT=1 | EXIT=0 |
| ④ | `SchedulePage` 加 `ExamCache.save` | `test-s05exam` EXIT=1、`test-examblocks` EXIT=1 | 两者 EXIT=0 |

⚠️ 缺口：日志里**没有 sha256 恢复一致性校验行**（纪律要求"恢复后 sha256 一致"）。红绿退出码可信，但"恢复是否逐字节回到原状"未留证。

## 四、静态自查（按 QA `static-review-checklist.md` 逐条）

| 项 | 结果 |
|---|---|
| INV-1 五调用点实参 | ✅ `headerCell:1306` / `buildColumn:1339` / `courseBlock:1354` / `blockKey:1356` / `columnBg:1379` 全部 `col.dow`；残留 `i + 1` 仅 `:540 firstWeekOf()`（周次串解析，合法） |
| INV-2 单源 | ✅ 表头 `:1304` 与网格 `:1333` 同为 `this.visibleDays()` |
| INV-3 单点闸门 | ✅ `isToday():868-870` 内部含 `displayFlags.showHighlightToday` |
| 时间线覆盖层 | ✅ `:1395 hitTestBehavior(HitTestMode.None)`；精确像素垫 + Blank，无 `.position()` |
| 时间线仅本周 | ✅ `timeLineTop()` 含 `isCurrentWeek()` |
| ticker 生命周期 | ✅ `syncTicker()` 条件 = 页面可见 ∧ App 前台 ∧ 开关开；新增 `aboutToDisappear():217` 并 `clearInterval`；接 `AppForegroundState`；`tick()` 调 `computeToday()` |
| d-5 栅栏 | ✅ 代码级 `ExamCache.save` 命中 0（唯一 1 处是 `:688` 注释） |
| 设置页 7 开关 | ✅ 7 个 `ToggleType.Checkbox`，7 个 `KEY_SHOW_*` 全导入 |
| X-1 读屏 | ✅ `:1592 DAY_LABEL[dayIndex - 1]`、`:1657 DAY_LABEL[dow - 1]`；星期表收敛为 `VisibleDays.ts` 唯一一份 |
| X-2 catch | ✅ `ScheduleSettingsPage.ets:83` 有 `catch` |
| 四类提示行 | ✅ `hintLines()` 覆盖：今天被隐藏 / 补课强制显示 / 考试解析不出 / 考试落隐藏列 |

## 五、边界

- **真机未验**：设备离线（`hdc list targets` = Empty），36 条判据未采集，**不判 ✅**。
- 未 commit/push（提交由主理人统一执行）。
