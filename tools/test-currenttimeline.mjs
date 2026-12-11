/**
 * S05-c 纯逻辑单测：当前时间线 `lineWeight` / `lineTopVp` / `minutesOfDayOf`。
 *
 * 判据（可证伪，C1/C2/C4）：
 * 1. 07:00（420）→ null（早于第一节，不画）；
 * 2. 08:20（500）→ 20/45 ≈ 0.4444（第 1 节内插值）；
 * 3. 12:50（770）→ **恰好 5.0**（第 5 节末 / 第 6 节初的**边界**，不是「之间」，
 *    也不许编造 5.5 之类的中间位置 —— 见 PRD §9-2 定案）；
 * 4. 13:20（800）→ 5.0（第 6 节刚开始，`now > start` 为假，与 Kotlin `isBefore` 同口径）；
 * 5. 22:00（1320）→ null（晚于最后一节）；
 * 6. 空表 / now=-1 / now=1440 → null（不编位置）；
 * 7. `lineTopVp` = weight×CELL_H − 线粗/2（线**压在**边界上，不骑在上面）；
 * 8. 静态：本模块 @kit 命中数 = 0。
 *
 * 跑法：node --experimental-transform-types tools/test-currenttimeline.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  LINE_THICK_VP, minutesOfDayOf, lineWeight, lineTopVp
} from '../entry/src/main/ets/corelogic/CurrentTimeLine.ts';
import { FALLBACK_TIME_TABLE } from '../entry/src/main/ets/corelogic/TimeTableLogic.ts';
import { hm } from '../entry/src/main/ets/corelogic/timeutil.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const CELL_H = 43;
let pass = 0;
function eq(a, b, name) { assert.deepEqual(a, b, name); pass++; }
function ok(cond, name) { assert.ok(cond, name); pass++; }
function near(a, b, eps, name) {
  assert.ok(Math.abs(a - b) < eps, name + '（实际 ' + a + '，期望 ≈' + b + '）');
  pass++;
}

console.log('\n=== S05-c 当前时间线（CurrentTimeLine）===');

// ── 1. 常量与 Date → 分钟数 ────────────────────────────────────────────
eq(LINE_THICK_VP, 2, '线粗 = 2vp（不参与布局）');
eq(minutesOfDayOf(new Date(2026, 11, 11, 12, 50, 30)), 770, '2026-12-11 12:50 → 770');
eq(minutesOfDayOf(new Date(2026, 11, 11, 0, 0, 0)), 0, '00:00 → 0');
eq(minutesOfDayOf(new Date(2026, 11, 11, 23, 59, 0)), 1439, '23:59 → 1439');

// ── 2. 早于第一节 / 晚于最后一节 ⇒ null ────────────────────────────────
eq(lineWeight(FALLBACK_TIME_TABLE, hm(7, 0)), null, '07:00 早于第一节 ⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, hm(8, 0)), null, '08:00 正好第一节开始（now > start 为假）⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, hm(22, 0)), null, '22:00 晚于最后一节 ⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, hm(20, 55)), null, '20:55 正好最后一节结束 ⇒ null');

// ── 3. 节内插值 ───────────────────────────────────────────────────────
const w0820 = lineWeight(FALLBACK_TIME_TABLE, hm(8, 20));
ok(w0820 !== null, '08:20 在第 1 节内 ⇒ 有位置');
near(w0820, 20 / 45, 1e-9, '08:20 → 20/45 ≈ 0.4444（第 1 节内插值）');

const w0845 = lineWeight(FALLBACK_TIME_TABLE, hm(8, 45));
eq(w0845, 1, '08:45 第 1 节刚结束 ⇒ 权重 1（整节）');

const w0850 = lineWeight(FALLBACK_TIME_TABLE, hm(8, 50));
eq(w0850, 1, '08:50 正好第 2 节开始 ⇒ 仍是 1（严格大于才加分）');

const w0935 = lineWeight(FALLBACK_TIME_TABLE, hm(9, 35));
eq(w0935, 2, '09:35 第 2 节结束 ⇒ 2');

// ── 4. 12:50 的定案：恰好 5.0（第 5/6 节边界）────────────────────────────
const w1250 = lineWeight(FALLBACK_TIME_TABLE, hm(12, 50));
eq(w1250, 5, '12:50 ⇒ **恰好 5.0**（第 5 节末 / 第 6 节初的边界，不是「之间」）');
ok(w1250 > 0 && w1250 < FALLBACK_TIME_TABLE.length, '12:50 仍在网格内（0 < weight < 13）');
eq(w1250, 5, '不许拿 5.5 之类的中间位置顶替（午休不是「节」）');

// ── 5. 13:20 第 6 节刚开 ⇒ 仍是 5.0（与 Kotlin isBefore 同口径）─────────
eq(lineWeight(FALLBACK_TIME_TABLE, hm(13, 20)), 5, '13:20 第 6 节刚开始 ⇒ 5.0（不先跳一格）');
eq(lineWeight(FALLBACK_TIME_TABLE, hm(14, 5)), 6, '14:05 第 6 节结束 ⇒ 6');

// ── 6. 非法输入 / 空表 ⇒ null（不编位置）──────────────────────────────
eq(lineWeight([], hm(12, 50)), null, '空表 ⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, -1), null, 'now = -1 ⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, 1440), null, 'now = 1440（越界）⇒ null');
eq(lineWeight(FALLBACK_TIME_TABLE, 2000), null, 'now = 2000 ⇒ null');

// ── 7. 覆盖层像素换算（C2 对齐）────────────────────────────────────────
eq(lineTopVp(5, CELL_H), 5 * CELL_H - LINE_THICK_VP / 2, 'weight=5 ⇒ 5×43−1 = 214vp');
eq(lineTopVp(5, CELL_H), 214, '12:50 的线顶偏移 = 214vp');
near(lineTopVp(20 / 45, CELL_H), (20 / 45) * CELL_H - 1, 1e-9, '08:20 的线顶偏移 ≈ 18.11vp');
eq(lineTopVp(1, CELL_H), 42, 'weight=1 ⇒ 42vp（压在第 1/2 节边界上）');

// ── 8. 自定义作息生效（读传入的 table，不是写死 FALLBACK）─────────────────
const customTable = [
  { startMinutes: 9 * 60, endMinutes: 9 * 60 + 45 },   // 1: 09:00-09:45
  { startMinutes: 10 * 60, endMinutes: 10 * 60 + 45 }, // 2: 10:00-10:45
  { startMinutes: 11 * 60, endMinutes: 11 * 60 + 45 }  // 3: 11:00-11:45
];
eq(lineWeight(customTable, hm(9, 15)), 15 / 45, '自定义作息 09:15 ⇒ 第 1 节内 1/3');
eq(lineWeight(customTable, hm(8, 30)), null, '自定义作息下 08:30 早于第一节 ⇒ null');
eq(lineWeight(customTable, hm(11, 44)), 2 + 44 / 45, '自定义作息 11:44 ⇒ 第 3 节内插值');

// ── 9. 静态栅栏：corelogic 禁 @kit ─────────────────────────────────────
const modSrc = readFileSync(join(root, 'entry/src/main/ets/corelogic/CurrentTimeLine.ts'), 'utf8');
eq((modSrc.match(/@kit\./g) || []).length, 0, 'CurrentTimeLine 零 @kit（Node 可直连）');
ok(modSrc.indexOf("from './timeutil.ts'") >= 0, '只允许 import timeutil 类型');

console.log('ALL PASS  pass=' + pass);
