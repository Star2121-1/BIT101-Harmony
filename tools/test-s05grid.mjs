/**
 * S05 静态布局不变量栅栏（T02/T03）—— 只读源码，不跑 UI。
 *
 * 判据（可证伪，A1~A5 / E3 / INV-1~4）：
 * 1. **INV-1 / E3**：`buildColumn(` / `columnBg(` / `headerCell(` / `courseBlock(` / `blockKey(`
 *    的**实参**不得出现 `i + 1` 形态（列身份只能来自 `col.dow`）；
 * 2. **INV-2**：`this.visibleDays()` 恰好 2 次（表头 + 网格）；`ForEach(DAY_LABELS` = 0；
 *    页面不再声明第二份星期表；
 * 3. **INV-3**：`showHighlightToday` 全文件**恰好 1 次**（闸门那一行），
 *    且该行同时含 `isCurrentWeek()`（三处调用点一个字不改的前提）；
 * 4. **X-1**：读屏文本用 `DAY_LABEL[dayIndex - 1]`；
 * 5. **T03**：`setInterval` 只有 1 处且周期 60000、`clearInterval` 有收尾、
 *    `aboutToDisappear` 存在、覆盖层 `hitTestBehavior(HitTestMode.None)`、
 *    时间线不参与布局（无 `.position(`）、`CELL_H` 与块高度公式零改动。
 *
 * ⚠️ 所有计数都先**剥掉注释**再数：否则「把闸门注释掉」也能骗过栅栏（本批拆红第 ② 组）。
 *
 * 跑法：node --experimental-transform-types tools/test-s05grid.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import { visibleDaysOf } from '../entry/src/main/ets/corelogic/VisibleDays.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function ok(cond, name) { assert.ok(cond, name); pass++; }
function eq(a, b, name) { assert.deepEqual(a, b, name); pass++; }
function count(src, needle) { return src.split(needle).length - 1; }

/** 去掉 `//` 行注释与 `/* *\/` 块注释（保留字符串内容）。 */
function stripComments(src) {
  let out = '';
  let i = 0;
  let state = 'code';
  while (i < src.length) {
    const c = src[i];
    const n = src[i + 1];
    if (state === 'code') {
      if (c === '/' && n === '/') { state = 'line'; i += 2; continue; }
      if (c === '/' && n === '*') { state = 'block'; i += 2; continue; }
      if (c === "'") { state = 'sq'; out += c; i++; continue; }
      if (c === '"') { state = 'dq'; out += c; i++; continue; }
      if (c === '`') { state = 'bq'; out += c; i++; continue; }
      out += c; i++; continue;
    }
    if (state === 'line') {
      if (c === '\n') { state = 'code'; out += c; }
      i++; continue;
    }
    if (state === 'block') {
      if (c === '*' && n === '/') { state = 'code'; i += 2; } else { i++; }
      continue;
    }
    if (c === '\\') { out += c + (n === undefined ? '' : n); i += 2; continue; }
    if ((state === 'sq' && c === "'") || (state === 'dq' && c === '"') || (state === 'bq' && c === '`')) {
      state = 'code';
    }
    out += c; i++;
  }
  return out;
}

/** 取方法体（从签名后第一个 `{` 起配对到大括号结束）。 */
function bodyOf(src, signature) {
  const at = src.indexOf(signature);
  if (at < 0) return '';
  const start = src.indexOf('{', at);
  if (start < 0) return '';
  let depth = 0;
  for (let i = start; i < src.length; i++) {
    if (src[i] === '{') depth++;
    else if (src[i] === '}') {
      depth--;
      if (depth === 0) return src.slice(start, i + 1);
    }
  }
  return '';
}

/** 取某个调用表达式的实参文本（`name(` 起，配对到 `)`）。 */
function argsOf(src, name) {
  const out = [];
  let from = 0;
  for (;;) {
    const at = src.indexOf(name + '(', from);
    if (at < 0) break;
    let depth = 0;
    let end = -1;
    for (let i = at + name.length; i < src.length; i++) {
      if (src[i] === '(') depth++;
      else if (src[i] === ')') {
        depth--;
        if (depth === 0) { end = i; break; }
      }
    }
    if (end < 0) break;
    out.push(src.slice(at + name.length + 1, end));
    from = end + 1;
  }
  return out;
}

const rawPage = readFileSync(join(root, 'entry/src/main/ets/pages/SchedulePage.ets'), 'utf8');
const page = stripComments(rawPage);

console.log('\n=== S05 静态布局不变量栅栏 ===');

// ── 0. INV-1 行为级对照（静态栅栏的「活体」证明：若 visibleDaysOf 用索引当 dow，
//      页面即便一字不改也会整体错位一天 ⇒ 这条必须跟着红）────────────────────────
const invCols = visibleDaysOf(false, true, []);
eq(invCols.map((c) => c.dow), [1, 2, 3, 4, 5, 7], 'INV-1 行为：只关周六 ⇒ dow = [1,2,3,4,5,7]');
eq(invCols[5].dow, 7, 'INV-1 行为：第 6 个元素 dow = 7（不是 6 ⇒ 不整体错位一天）');

// ── 1. INV-1 / E3：5 个调用点的实参不许出现 `i + 1` ──────────────────────
const callSites = ['this.buildColumn', 'this.columnBg', 'this.headerCell', 'this.courseBlock',
  'SchedulePage.blockKey'];
for (const site of callSites) {
  const args = argsOf(page, site);
  ok(args.length > 0, site + ' 至少有一个调用点');
  const bad = args.filter((a) => /\bi\s*\+\s*1\b/.test(a));
  eq(bad, [], site + ' 的实参不含 i + 1（INV-1）');
}
// blockKey 首参必须是 dow，不是渲染索引 i
const blockKeyArgs = argsOf(page, 'SchedulePage.blockKey');
ok(blockKeyArgs.length > 0 && blockKeyArgs.every((a) => a.trim().startsWith('col.dow')),
  'blockKey 首参是 col.dow（不是 i）');
ok(/\bblockKey\(i\s*,/.test(page) === false, 'blockKey(i, …) 已不存在');

// 关键调用点逐个确认（防「函数改名后栅栏空转」）
ok(page.indexOf('this.buildColumn(col.dow)') >= 0, 'buildColumn(col.dow) 存在');
ok(page.indexOf('this.columnBg(col.dow)') >= 0, 'columnBg(col.dow) 存在');
ok(page.indexOf('this.headerCell(col.label, col.dow)') >= 0, 'headerCell(label, col.dow) 存在');
ok(page.indexOf('this.courseBlock(b, col.dow)') >= 0, 'courseBlock(b, col.dow) 存在');

// ── 2. INV-2：表头/网格同源 ─────────────────────────────────────────────
eq(count(page, 'this.visibleDays()'), 2, 'this.visibleDays() 恰好 2 次（表头 + 网格）');
eq(count(page, 'ForEach(DAY_LABELS'), 0, 'ForEach(DAY_LABELS 命中 0（双源已消灭）');
eq(count(page, 'DAY_LABELS: string[]'), 0, '页面不再声明第二份星期表');
ok(page.indexOf('visibleDaysOf') >= 0, '可见天列来自 corelogic/VisibleDays.visibleDaysOf');
ok(page.indexOf("'h_' + col.dow") >= 0, '表头列 key 由 dow 派生');
ok(page.indexOf("'g_' + col.dow") >= 0, '网格列 key 由 dow 派生');

// ── 3. INV-3：今日高亮单点闸门 ───────────────────────────────────────────
eq(count(page, 'showHighlightToday'), 1, 'showHighlightToday 全文件恰好 1 次（闸门那一行）');
const isTodayBody = bodyOf(page, 'private isToday(');
ok(isTodayBody.indexOf('displayFlags.showHighlightToday &&') >= 0, '闸门写在 isToday() 内部');
ok(isTodayBody.indexOf('isCurrentWeek()') >= 0, 'isToday() 复用 isCurrentWeek()');
ok(isTodayBody.indexOf('this.todayDow') >= 0, '判据仍是 dow === todayDow（N-8 不许改成 date）');
ok(count(page, 'isCurrentWeek()') >= 2, 'isCurrentWeek() 被今日高亮与时间线共用（≥2 处）');
const isCurrentWeekBody = bodyOf(page, 'private isCurrentWeek(');
ok(isCurrentWeekBody.indexOf('this.week === this.currentWeekNum') >= 0,
  'isCurrentWeek() = week === currentWeekNum（语义逐字保留）');

// ── 4. X-1：读屏星期不许错一天 ───────────────────────────────────────────
ok(page.indexOf('DAY_LABEL[dayIndex - 1]') >= 0, 'X-1：读屏用 DAY_LABEL[dayIndex - 1]');
ok(page.indexOf('DAY_LABEL[dayIndex]') < 0, 'X-1：DAY_LABEL[dayIndex] 已不存在');

// ── 5. T03：ticker 生命周期 ─────────────────────────────────────────────
eq(count(page, 'setInterval('), 1, 'setInterval 只有 1 处');
eq(count(page, '60000'), 1, 'ticker 周期 = 60000ms（60s，c-5/Q4）');
ok(count(page, 'clearInterval(') >= 2, 'clearInterval 在 syncTicker 与 aboutToDisappear 都有');
const disappearBody = bodyOf(page, 'aboutToDisappear(');
ok(disappearBody.indexOf('clearInterval(') >= 0, 'aboutToDisappear 清定时器（新增，本页原先没有）');
ok(disappearBody.indexOf('this.unsubFg()') >= 0, 'aboutToDisappear 退订前台监听');
ok(page.indexOf('AppForegroundState.get().onChange(') >= 0,
  'ticker 接 AppForegroundState（只判 active 会让后台继续 tick，C7 必红）');
const syncTickerBody = bodyOf(page, 'private syncTicker(');
ok(syncTickerBody.indexOf('this.active') >= 0 && syncTickerBody.indexOf('this.foreground') >= 0,
  'syncTicker 同时判 active ∧ foreground');
ok(syncTickerBody.indexOf('this.tick()') >= 0, 'syncTicker 启动前先 tick()（回前台立刻重算，C6）');
const tickBody = bodyOf(page, 'private tick(');
ok(tickBody.indexOf('this.computeToday()') >= 0, 'tick() 顺手重算今天（跨零点修复）');
ok(tickBody.indexOf('minutesOfDayOf(') >= 0, 'tick() 用 minutesOfDayOf 纯函数');
ok(tickBody.indexOf("info('SchedulePage timeline tick") >= 0, 'tick() 每条打 info（C7 靠日志取证）');

// 覆盖层：不参与布局 + 不吃点击
ok(page.indexOf('.position(') < 0, '覆盖层不用 .position()（会撑高 Stack）');
assert.ok(/\.height\(CELL_H \* TOTAL_SECTIONS\)\s*\.hitTestBehavior\(HitTestMode\.None\)/.test(page),
  '时间线覆盖层 hitTestBehavior(HitTestMode.None)');
pass++;
ok(page.indexOf('.height(CELL_H * TOTAL_SECTIONS)') >= 0, '覆盖层与网格显式同高（覆盖而非撑开）');
const timeLineTopBody = bodyOf(page, 'private timeLineTop(');
ok(timeLineTopBody.indexOf('displayFlags.showCurrentTime') >= 0,
  '时间线开关的消费点在 timeLineTop() 内');
ok(timeLineTopBody.indexOf('isCurrentWeek()') >= 0, '时间线仅本周显示（Q3/C5）');
ok(timeLineTopBody.indexOf('lineWeight(this.table') >= 0, '时间线读 this.table（C8，不是 FALLBACK）');
ok(timeLineTopBody.indexOf('lineTopVp(') >= 0, '时间线位置由 lineTopVp 换算');

// ── 6. INV-4：块高度与节次高度零改动 ─────────────────────────────────────
eq(count(page, 'height(CELL_H * b.span - 2)'), 1, '课程块高度公式零改动（CELL_H*span-2）');
eq(count(page, 'const CELL_H: number = 43'), 1, 'CELL_H 仍是 43');
eq(count(page, 'const TOTAL_SECTIONS: number = 13'), 1, 'TOTAL_SECTIONS 仍是 13');
ok(page.indexOf('for (let day = 1; day <= 7; day++)') >= 0,
  'recountWeek 仍遍历 dow 1..7（状态条「本周 M 节」口径不变）');

// ── 7. 既有开关消费点零改动（R1 的静态部分）────────────────────────────
eq(count(page, 'displayFlags.showDivider'), 1, 'showDivider 消费点仍是 1 处（不动）');
eq(count(page, 'displayFlags.showBorder'), 1, 'showBorder 消费点仍是 1 处（不重做）');

// ── 8. 提示行四条来源齐备 ───────────────────────────────────────────────
const hintBody = bodyOf(page, 'private hintLines(');
ok(hintBody.indexOf('hiddenTodayNote(') >= 0, '提示行含「今天被隐藏」（A6）');
ok(hintBody.indexOf('forcedMakeUpNote(') >= 0, '提示行含「补课强制显示」（Q1）');
ok(hintBody.indexOf('examUnparsedNote(') >= 0, '提示行含「考试时间未识别」（d-3）');
ok(hintBody.indexOf('hiddenExamNote(') >= 0, '提示行含「考试落在隐藏列」（搬砖第 3 项）');
ok(page.indexOf('if (this.hintLines().length > 0)') >= 0, "提示行为空时不渲染（'' 不进数组 ⇒ 不占位）");

console.log('ALL PASS  pass=' + pass);
