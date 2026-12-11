/**
 * S05-a 纯逻辑单测：可见天列 `visibleDaysOf` + 两条人话提示。
 *
 * 判据（可证伪）：
 * 1. INV-1：**只关周六 ⇒ dow 序列 [1,2,3,4,5,7]，第 6 个元素必须是 7 不是 6**
 *    —— 这是「关周末后所有课错位一天」唯一能被机器直接抓住的点；
 * 2. 7 种开关组合的 dow 序列 + 长度 ∈ [1,7] 永不为空（A2/A4/A7）；
 * 3. 两键独立（只关周日 ⇒ dow 6 仍在）；
 * 4. 补课强制显示：隐藏列 + 有补课 ⇒ 出现且 forced=true，位置仍按 dow 自然序（Q1）；
 * 5. `hiddenTodayNote` 全部 '' 分支 + 命中分支文案（A6）；
 * 6. `forcedMakeUpNote` 单列/多列 '、' 连接 + 空数组 ''；
 * 7. 静态：本模块 @kit 命中数 = 0（Node 可直连的前提）。
 *
 * 跑法：node --experimental-transform-types tools/test-visibledays.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  DAY_LABEL, visibleDaysOf, forcedDowsOf, hiddenTodayNote, forcedMakeUpNote
} from '../entry/src/main/ets/corelogic/VisibleDays.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function eq(a, b, name) { assert.deepEqual(a, b, name); pass++; }
function ok(cond, name) { assert.ok(cond, name); pass++; }
function src(rel) { return readFileSync(join(root, rel), 'utf8'); }
function dowsOf(cols) { return cols.map((c) => c.dow); }

console.log('\n=== S05-a 可见天列（VisibleDays）===');

// ── 1. 单字表（全仓唯一一份）────────────────────────────────────────────
eq(DAY_LABEL, ['一', '二', '三', '四', '五', '六', '日'], 'DAY_LABEL 是周一..周日');
eq(DAY_LABEL.length, 7, 'DAY_LABEL 长度 7');

// ── 2. 7 种组合的 dow 序列 ─────────────────────────────────────────────
const TT = visibleDaysOf(true, true, []);
const FT = visibleDaysOf(false, true, []);   // 只关周六
const TF = visibleDaysOf(true, false, []);   // 只关周日
const FF = visibleDaysOf(false, false, []);  // 两个都关

eq(dowsOf(TT), [1, 2, 3, 4, 5, 6, 7], '都开 ⇒ 7 列');
eq(dowsOf(FT), [1, 2, 3, 4, 5, 7], '只关周六 ⇒ [1,2,3,4,5,7]');
eq(dowsOf(TF), [1, 2, 3, 4, 5, 6], '只关周日 ⇒ [1..6]（周六仍在）');
eq(dowsOf(FF), [1, 2, 3, 4, 5], '两个都关 ⇒ 只剩工作日 5 列');

// INV-1 的唯一直测点：索引 5 的 dow 必须是 7（不是 6）
eq(FT.length, 6, '只关周六 ⇒ 长度 6');
eq(FT[5].dow, 7, 'INV-1：第 6 个元素 dow 必须是 7（不是 6，否则整体错位一天）');
eq(FT[5].label, '日', 'INV-1：第 6 个元素 label 必须是「日」');
eq(TF[5].dow, 6, '只关周日：第 6 个元素 dow = 6');
eq(FF[4].dow, 5, '两个都关：第 5 个元素 dow = 5');

// 长度永不为空（a-5「至少留一天」由结构保证，不需要互锁）
for (const cols of [TT, FT, TF, FF]) {
  ok(cols.length >= 1 && cols.length <= 7, '列数 ∈ [1,7]：' + cols.length);
}

// label 与 dow 一一对应；未强制时 forced 全 false
for (const cols of [TT, FT, TF, FF]) {
  let consistent = true;
  let noForced = true;
  for (const c of cols) {
    if (c.label !== DAY_LABEL[c.dow - 1]) consistent = false;
    if (c.forced) noForced = false;
  }
  ok(consistent, 'label = DAY_LABEL[dow-1]');
  ok(noForced, '无补课时 forced 全 false');
}

// ── 3. 补课强制显示（Q1）─────────────────────────────────────────────────
const forcedSat = visibleDaysOf(false, true, [6]);
eq(dowsOf(forcedSat), [1, 2, 3, 4, 5, 6, 7], '关周六但有补课 ⇒ 周六列回来（自然序 6）');
eq(forcedSat[5].dow, 6, '强制列位置仍按 dow 自然序（不跳到末尾）');
eq(forcedSat[5].forced, true, '强制列 forced = true');
eq(forcedSat[4].forced, false, '工作日的 forced 仍是 false');

const forcedSun = visibleDaysOf(true, false, [7]);
eq(dowsOf(forcedSun), [1, 2, 3, 4, 5, 6, 7], '关周日但有补课 ⇒ 周日列回来');
eq(forcedSun[6].forced, true, '周日列 forced = true');

const forcedBoth = visibleDaysOf(false, false, [6, 7]);
eq(dowsOf(forcedBoth), [1, 2, 3, 4, 5, 6, 7], '两个都关但两天都有补课 ⇒ 7 列全在');
eq(forcedBoth.filter((c) => c.forced).map((c) => c.dow), [6, 7], '两天都标 forced');

// 开关开着时「补课」不构成强制（本来就没隐藏）
const noNeedForced = visibleDaysOf(true, true, [6]);
eq(noNeedForced[5].forced, false, '周六本来就在 ⇒ forced 仍 false');

// 工作日补课不改变列集合（对当前开关是无操作，但不会写错）
eq(dowsOf(visibleDaysOf(false, false, [3])), [1, 2, 3, 4, 5], '工作日补课不影响可见列');

// forcedDowsOf 与 DayCol.forced 同源
eq(forcedDowsOf(false, true, [6]), [6], 'forcedDowsOf 只关周六 + 补课周六 ⇒ [6]');
eq(forcedDowsOf(true, true, [6]), [], '未隐藏 ⇒ 不强制');
eq(forcedDowsOf(false, false, [6, 7]), [6, 7], '两个都隐藏且都补课 ⇒ [6,7]（升序）');
eq(forcedDowsOf(false, false, []), [], '没补课 ⇒ []');

// ── 4. hiddenTodayNote（A6）────────────────────────────────────────────
eq(hiddenTodayNote(6, true, false, true), '今天是周六，周末列已按你的设置隐藏',
  '今天周六 + 周六被隐藏 ⇒ 必须明说');
eq(hiddenTodayNote(7, true, true, false), '今天是周日，周末列已按你的设置隐藏',
  '今天周日 + 周日被隐藏 ⇒ 必须明说');
eq(hiddenTodayNote(6, true, true, true), '', '周六没被隐藏 ⇒ 不提示');
eq(hiddenTodayNote(7, false, false, false), '', '非本周 ⇒ 不提示');
eq(hiddenTodayNote(3, true, false, false), '', '工作日 ⇒ 不提示');
eq(hiddenTodayNote(0, true, false, false), '', 'todayDow=0（未知）⇒ 不提示');
eq(hiddenTodayNote(-1, true, false, false), '', 'todayDow=-1 ⇒ 不提示');
eq(hiddenTodayNote(8, true, false, false), '', 'todayDow=8（越界）⇒ 不提示');

// ── 5. forcedMakeUpNote（Q1）──────────────────────────────────────────
eq(forcedMakeUpNote([6]), '本周六有补课安排，已强制显示该列', '单列文案');
eq(forcedMakeUpNote([7]), '本周日有补课安排，已强制显示该列', '单列文案（周日）');
eq(forcedMakeUpNote([6, 7]), '本周六、周日有补课安排，已强制显示该列', '多列用「、」连接');
eq(forcedMakeUpNote([]), '', '空数组 ⇒ 空串（调用方不渲染）');
eq(forcedMakeUpNote([0, 9]), '', '越界 dow 全部被忽略 ⇒ 空串');

// ── 6. 静态栅栏：corelogic 禁 @kit ─────────────────────────────────────
const modSrc = src('entry/src/main/ets/corelogic/VisibleDays.ts');
eq((modSrc.match(/@kit\./g) || []).length, 0, 'VisibleDays 零 @kit（Node 可直连）');
ok(modSrc.indexOf("'一', '二', '三', '四', '五', '六', '日'") >= 0, 'DayCol 单字表只在本模块定义');

console.log('ALL PASS  pass=' + pass);
