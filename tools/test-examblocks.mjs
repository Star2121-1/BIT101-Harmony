/**
 * S05-d 纯逻辑单测：考试块规划 `planExamBlocks` / 槽位序列 `examSlotsOf` / 两条提示。
 *
 * 判据（可证伪，D1/D4/D5 + d-2/d-3/d-5）：
 * 1. 只在「本显示周」内画（跨周跳过，offset ∉ [0,6]）；
 * 2. 日期/时刻解析不出 ⇒ **不画**且计数（`undated` / `unparsed`），绝不默认塞第 1 节；
 * 3. 节次折算复用 `TimeTableLogic` 官方作息：`08:00-09:35` ⇒ 第 1-2 节，
 *    `12:20` 结束 ⇒ 归第 5 节（`end − 1` 的边界口径）；
 * 4. 同列重叠 ⇒ 保先开始的，后一场丢弃并 `overlap++`（不静默堆叠）；
 * 5. `examSlotsOf` 的 `span` 总和**恒 = 13**（少一节网格就塌一行）；
 * 6. 静态：本模块 @kit 命中数 = 0；`SchedulePage.ets` 里 `ExamCache.save` 命中数 = 0（d-5）。
 *
 * 跑法：node --experimental-transform-types tools/test-examblocks.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  planExamBlocks, examSlotsOf, examUnparsedNote, hiddenExamNote
} from '../entry/src/main/ets/corelogic/ExamBlocks.ts';
import { FALLBACK_TIME_TABLE } from '../entry/src/main/ets/corelogic/TimeTableLogic.ts';
import { dayOfWeekMon1, parseISODate } from '../entry/src/main/ets/corelogic/timeutil.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const TOTAL = 13;
let pass = 0;
function eq(a, b, name) { assert.deepEqual(a, b, name); pass++; }
function ok(cond, name) { assert.ok(cond, name); pass++; }
function src(rel) { return readFileSync(join(root, rel), 'utf8'); }
function sumSpan(slots) { return slots.reduce((n, s) => n + s.span, 0); }

/** 去掉 `//` 行注释与 `/* *\/` 块注释（保留字符串内容）：
 *  栅栏只认**真代码**——注释里提一句 `ExamCache.save` 不算违规，
 *  但真写一句就必须变红（拆红第 ④ 组）。 */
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
    if (state === 'line') { if (c === '\n') { state = 'code'; out += c; } i++; continue; }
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

/** 造一条考试行（只填本批用到的字段）。 */
function exam(kcm, ksrq, kssjms, jasmc) {
  return {
    KCM: kcm, KSSJMS: kssjms, KSRQ: ksrq,
    JASMC: jasmc === undefined ? '' : jasmc,
    ZWH: '', KSMC: '集中考试', KCH: 'B' + kcm.length, ZJJSXM: ''
  };
}

console.log('\n=== S05-d 考试色块（ExamBlocks）===');

// 2026-11-02 是周一（本显示周的 weekStart）
const WEEK_START = parseISODate('2026-11-02');
ok(WEEK_START !== null, '2026-11-02 可解析');
eq(dayOfWeekMon1(WEEK_START), 1, '2026-11-02 是周一（weekStart 口径）');

// ── 1. 基本：一条本周考试 → 1 块，节次/星期/日期正确 ────────────────────
const p1 = planExamBlocks(
  [exam('高等数学', '2026-11-04 00:00:00', '星期三 08:00-09:35', '文萃楼I404')],
  WEEK_START, FALLBACK_TIME_TABLE);
eq(p1.blocks.length, 1, '本周考试 ⇒ 1 块');
eq(p1.unparsed, 0, '可解析 ⇒ unparsed 0');
eq(p1.overlap, 0, '无重叠 ⇒ overlap 0');
eq(p1.undated, 0, '日期可解析 ⇒ undated 0');
eq(p1.blocks[0].title, '（考试）高等数学', '标题带「（考试）」前缀（不加角标）');
eq(p1.blocks[0].room, '文萃楼I404', '考场原样带上');
eq(p1.blocks[0].dow, 3, '周三 ⇒ dow 3（由日期算，不由列索引算）');
eq(p1.blocks[0].epochDay, WEEK_START + 2, 'epochDay = weekStart + 2');
eq(p1.blocks[0].beginSection, 1, '08:00 ⇒ 第 1 节');
eq(p1.blocks[0].endSection, 2, '09:35 ⇒ 第 2 节（end 时刻归到刚结束那节）');

// ── 2. d-2 跨周不画 ───────────────────────────────────────────────────
const p2 = planExamBlocks(
  [exam('下周的课', '2026-11-10 00:00:00', '星期二 08:00-09:35')],
  WEEK_START, FALLBACK_TIME_TABLE);
eq(p2.blocks.length, 0, 'd-2：跨周考试不画');
eq(p2.unparsed, 0, '跨周不算 unparsed（它不是解析失败）');

const p2b = planExamBlocks(
  [exam('上周的课', '2026-10-27 00:00:00', '星期二 08:00-09:35')],
  WEEK_START, FALLBACK_TIME_TABLE);
eq(p2b.blocks.length, 0, '上周的考试也不画');

// ── 3. d-3 时刻解析不出 ⇒ 不画且计数 ───────────────────────────────────
const p3 = planExamBlocks(
  [exam('待定考试', '2026-11-05 00:00:00', '星期四 待定')],
  WEEK_START, FALLBACK_TIME_TABLE);
eq(p3.blocks.length, 0, 'd-3：时刻解析不出 ⇒ 不画块');
eq(p3.unparsed, 1, 'd-3：unparsed = 1（必须上屏提示）');
ok(p3.blocks.every((b) => b.beginSection !== 1 || b.beginMinutes !== 0),
  'd-3：绝不默认塞到第 1 节');

// ── 4. 日期解析不出 ⇒ undated（不计入 unparsed） ───────────────────────
const p4 = planExamBlocks(
  [exam('没日期的考试', '', '')],
  WEEK_START, FALLBACK_TIME_TABLE);
eq(p4.blocks.length, 0, '日期为空 ⇒ 不画');
eq(p4.undated, 1, 'undated = 1');
eq(p4.unparsed, 0, '日期都定不了 ⇒ 不计入 unparsed');

// ── 5. 同列重叠 ⇒ 保先开始的，后一场丢弃 ───────────────────────────────
const p5 = planExamBlocks([
  exam('先开始的', '2026-11-06 00:00:00', '星期五 08:00-10:00'),
  exam('后开始的', '2026-11-06 00:00:00', '星期五 09:00-11:00')
], WEEK_START, FALLBACK_TIME_TABLE);
eq(p5.blocks.length, 1, '重叠 ⇒ 只保留 1 块');
eq(p5.overlap, 1, 'overlap = 1');
eq(p5.blocks[0].title, '（考试）先开始的', '保「先开始的」那场');

// 不同天同一时段不算重叠
const p5b = planExamBlocks([
  exam('周一考', '2026-11-02 00:00:00', '星期一 08:00-10:00'),
  exam('周二考', '2026-11-03 00:00:00', '星期二 08:00-10:00')
], WEEK_START, FALLBACK_TIME_TABLE);
eq(p5b.blocks.length, 2, '不同天同一时段 ⇒ 两块都在');
eq(p5b.overlap, 0, '不同天不判重叠');

// ── 6. 开学日未知（weekStart < 0）⇒ 不画，只统计 undated ────────────────
const p6 = planExamBlocks([
  exam('A', '2026-11-04 00:00:00', '星期三 08:00-09:35'),
  exam('B', '', '')
], -1, FALLBACK_TIME_TABLE);
eq(p6.blocks.length, 0, 'weekStart < 0 ⇒ 一块都不画（定不了本周）');
eq(p6.undated, 1, 'weekStart < 0 时仍如实统计日期缺失');
eq(p6.unparsed, 0, 'weekStart < 0 时不把「定不了周」算成解析失败');

// ── 7. 排序：按 epochDay / beginSection 升序 ───────────────────────────
const p7 = planExamBlocks([
  exam('周五', '2026-11-06 00:00:00', '星期五 13:20-14:05'),
  exam('周一', '2026-11-02 00:00:00', '星期一 08:00-09:35')
], WEEK_START, FALLBACK_TIME_TABLE);
eq(p7.blocks.map((b) => b.dow), [1, 5], '块按日期升序');

// ── 8. examSlotsOf：span 总和恒 = 13 ──────────────────────────────────
eq(sumSpan(examSlotsOf([], 1, TOTAL)), TOTAL, '无考试 ⇒ 13 节全 pad');
eq(examSlotsOf([], 1, TOTAL).length, 1, '无考试 ⇒ 相邻 pad 合并成 1 段');

const blocksOne = p1.blocks; // 周三 第 1-2 节
const slots3 = examSlotsOf(blocksOne, 3, TOTAL);
eq(sumSpan(slots3), TOTAL, '周三 span 总和 = 13');
eq(slots3[0].kind, 'exam', '周三第 1 节起是 exam 槽');
eq(slots3[0].span, 2, 'exam 槽占 2 节');
eq(slots3[1].kind, 'pad', '其后是 pad');
eq(slots3[1].span, 11, 'pad 占 11 节');

// 别的列不画
eq(sumSpan(examSlotsOf(blocksOne, 4, TOTAL)), TOTAL, '周四 span 总和仍 = 13');
ok(examSlotsOf(blocksOne, 4, TOTAL).every((s) => s.kind === 'pad'), '周四全是 pad');

// 中段考试：第 5-6 节
const midExam = [{
  title: '（考试）中段', room: '', epochDay: WEEK_START, dow: 1,
  beginSection: 5, endSection: 6, beginMinutes: 0, endMinutes: 0
}];
const slotsMid = examSlotsOf(midExam, 1, TOTAL);
eq(slotsMid.map((s) => s.kind), ['pad', 'exam', 'pad'], '中段考试 ⇒ pad/exam/pad');
eq(slotsMid.map((s) => s.span), [4, 2, 7], '跨度 [4,2,7]');
eq(sumSpan(slotsMid), TOTAL, '中段考试 span 总和 = 13');

// 末节考试 + 越界钳制
const tailExam = [{
  title: '（考试）末节', room: '', epochDay: WEEK_START, dow: 7,
  beginSection: 13, endSection: 13, beginMinutes: 0, endMinutes: 0
}];
eq(examSlotsOf(tailExam, 7, TOTAL).map((s) => s.span), [12, 1], '末节考试 ⇒ [12,1]');
const overflowExam = [{
  title: '（考试）越界', room: '', epochDay: WEEK_START, dow: 2,
  beginSection: 12, endSection: 20, beginMinutes: 0, endMinutes: 0
}];
eq(sumSpan(examSlotsOf(overflowExam, 2, TOTAL)), TOTAL, 'endSection 越界 ⇒ 钳到 13，总和不变');
eq(examSlotsOf(overflowExam, 2, TOTAL).map((s) => s.span), [11, 2], '越界 exam 被钳成 2 节');

// ── 9. 两条提示文案 ───────────────────────────────────────────────────
eq(examUnparsedNote(2), '有 2 场考试时间未能识别，请在「考试」页查看', 'd-3 提示文案');
eq(examUnparsedNote(1), '有 1 场考试时间未能识别，请在「考试」页查看', 'd-3 提示（单场）');
eq(examUnparsedNote(0), '', 'd-3：0 场 ⇒ 空串（不渲染）');
eq(examUnparsedNote(-1), '', 'd-3：负数 ⇒ 空串');

eq(hiddenExamNote(1, [6]),
  '本周六有 1 场考试，该列已按你的设置隐藏（「考试」页仍完整）', '搬砖第 3 项：隐藏列考试提示');
eq(hiddenExamNote(2, [6, 7]),
  '本周六、周日有 2 场考试，该列已按你的设置隐藏（「考试」页仍完整）', '多列用「、」连接');
eq(hiddenExamNote(0, [6]), '', '没有考试 ⇒ 空串');
eq(hiddenExamNote(1, []), '', '没有隐藏列 ⇒ 空串');

// ── 10. 静态栅栏 ──────────────────────────────────────────────────────
eq((src('entry/src/main/ets/corelogic/ExamBlocks.ts').match(/@kit\./g) || []).length, 0,
  'ExamBlocks 零 @kit（Node 可直连）');
const pageSrc = stripComments(src('entry/src/main/ets/pages/SchedulePage.ets'));
eq((pageSrc.match(/ExamCache\.save/g) || []).length, 0,
  'd-5：课表页永不 ExamCache.save（关色块不许清空考试列表）');

console.log('ALL PASS  pass=' + pass);
