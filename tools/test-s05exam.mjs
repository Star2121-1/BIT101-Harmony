/**
 * S05-d 静态栅栏（考试色块）—— 只读源码。
 *
 * 判据（可证伪，D1~D5 / d-4 / d-5 / INV-4）：
 * 1. `showExamInfo` 在课表页**恰好 1 次**（`examPlan()` 那个唯一闸门）；
 * 2. **d-5**：`SchedulePage.ets` 里 `ExamCache.save` 命中数 = 0（只读，关色块不许清列表）；
 * 3. 点击目标 = `pages/ExamPage`（与 FAB 同一目标，不新开详情页）；
 * 4. 覆盖层：pad 槽 `hitTestBehavior(HitTestMode.None)`、容器 `Transparent`（不吞课块点击）；
 * 5. 配色走既有 `shadedScheduleColors(..., 'normal', ...)`，**不新增第 4 套 tint**；
 * 6. 考试块高度 `CELL_H * slot.span - 2`（与课块同口径，INV-4）；
 * 7. 解析复用：页面不自己写 `KSSJMS` 正则、不自己拼「（考试）」前缀。
 *
 * 跑法：node --experimental-transform-types tools/test-s05exam.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function ok(cond, name) { assert.ok(cond, name); pass++; }
function eq(a, b, name) { assert.deepEqual(a, b, name); pass++; }
function count(src, needle) { return src.split(needle).length - 1; }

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

const page = stripComments(
  readFileSync(join(root, 'entry/src/main/ets/pages/SchedulePage.ets'), 'utf8'));
const tintSrc = readFileSync(join(root, 'entry/src/main/ets/corelogic/ScheduleTint.ts'), 'utf8');

console.log('\n=== S05-d 考试色块静态栅栏 ===');

// ── 1. 开关唯一消费点 ───────────────────────────────────────────────────
eq(count(page, 'showExamInfo'), 1, 'showExamInfo 在课表页恰好 1 次（唯一闸门）');
const planBody = bodyOf(page, 'private examPlan(');
ok(planBody.indexOf('displayFlags.showExamInfo') >= 0, '闸门写在 examPlan() 里');
ok(planBody.indexOf('planExamBlocks(') >= 0, 'examPlan() 调纯函数 planExamBlocks');
const slotsBody = bodyOf(page, 'private examSlotsFor(');
ok(slotsBody.indexOf('examSlotsOf(') >= 0, 'examSlotsFor() 调纯函数 examSlotsOf');
ok(slotsBody.indexOf('displayFlags.showExamInfo') < 0,
  'examSlotsFor() 不重复判开关（单点闸门）');

// ── 2. d-5：只读，永不 save ─────────────────────────────────────────────
eq(count(page, 'ExamCache.save'), 0, 'd-5：课表页永不 ExamCache.save（关色块不许清列表）');
eq(count(page, 'ExamCache.clearAll'), 0, 'd-5：课表页也不清考试缓存');
ok(page.indexOf('ExamCache.load(') >= 0, '只 ExamCache.load（只读）');
ok(bodyOf(page, 'private async loadExams(').indexOf('ExamCache.load(') >= 0,
  'loadExams() 是唯一读取点');

// ── 3. 点击目标与覆盖层命中 ─────────────────────────────────────────────
const examBlockBody = bodyOf(page, 'examBlock(slot: ExamSlot, dow: number)');
ok(examBlockBody.indexOf("url: 'pages/ExamPage'") >= 0,
  'd-4：点考试块 → pages/ExamPage（与 FAB 同目标）');
ok(examBlockBody.indexOf('router.pushUrl(') >= 0, '考试块是可点击元素');
assert.ok(/\.height\(CELL_H \* slot\.span\)\s*\.hitTestBehavior\(HitTestMode\.None\)/.test(page),
  'pad 槽 hitTestBehavior(HitTestMode.None)（不吃课块点击）');
pass++;
ok(/\.width\('100%'\)\s*\.hitTestBehavior\(HitTestMode\.Transparent\)/.test(page),
  '考试覆盖层容器 Transparent（pad 区域仍能点到课块）');

// ── 4. 配色：走既有通路，不新增 tint 档 ─────────────────────────────────
const colorsBody = bodyOf(page, 'private examBlockColors(');
ok(colorsBody.indexOf("shadedScheduleColors(") >= 0, '考试块走 shadedScheduleColors');
ok(colorsBody.indexOf("'normal'") >= 0, "考试块用 'normal' 档（Q6：不新增第 4 套 tint）");
ok(page.indexOf("shadedScheduleColors(this.isDark, 'holiday'") < 0,
  '没有为考试另开 holiday 档调用');
eq((tintSrc.match(/export type ScheduleTint/g) || []).length, 1, 'ScheduleTint 仍只有一处类型定义');
ok(tintSrc.indexOf("'normal' | 'holiday' | 'makeup'") >= 0, 'tint 仍是 3 档（未新增第 4 档）');

// ── 5. 高度与布局不变量 ─────────────────────────────────────────────────
eq(count(page, '.height(CELL_H * slot.span - 2)'), 1, '考试块高度 = CELL_H*span-2（与课块同口径）');
ok(page.indexOf('if (this.examSlotsFor(col.dow).length > 0)') >= 0,
  '无考试槽位时整层不渲染（不留空占位）');
ok(page.indexOf('private static examKey(') >= 0, '考试块 key 由内容派生');
const keyBody = bodyOf(page, 'private static examKey(');
ok(keyBody.indexOf('slot.exam.epochDay') >= 0 && keyBody.indexOf('slot.exam.beginSection') >= 0,
  'examKey 覆盖会变的显示字段（日期/起止节次）');

// ── 6. 解析复用（不另写一套）────────────────────────────────────────────
ok(page.indexOf('KSSJMS') < 0, '页面不碰 KSSJMS（解析全在 corelogic/ExamBlocks + NotifyAdapter）');
ok(page.indexOf('（考试）') < 0, '页面不自拼「（考试）」前缀（由 ExamBlocks 统一给）');
ok(page.indexOf('planExamBlocks') >= 0 && page.indexOf('examSlotsOf') >= 0,
  '页面只调纯函数，不自己算节次');

console.log('ALL PASS  pass=' + pass);
