/**
 * S06：9 档深浅接入课表块渲染（alpha.66）
 * =========================================================
 * 判据（可证伪）：
 * 1. shade/alpha 与 Android Kotlin `CourseColorLogic.kt:44-68` 的**独立 JS 参照**逐值相等
 *    ((fnv1a32 ushr 8) % 9、1 - shade*0.045)，期望值绝不取被测函数自身；
 * 2. 全 9 档 alpha ∈ [0.64,1.0]，min=0.64/max=1.0；12 门真实课 ≥4 档且重进可重算；
 * 3. alpha 只作用 fill（#AARRGGBB 8 位）：RGB 三通道 = tint 后色，ink/mark 仍 7 位且原样透传；
 * 4. 调休叠序：先 tint 后 alpha；fill RGB = 对应 tint 色，alpha 与无 tint 一致；
 * 5. 空块 title='' → alpha=1.0（FF）；alpha 字节在 hex **前两位**（真机 #AARRGGBB 口径）；
 * 6. 静态守卫：页面不得用 .opacity() 淡化块、不得给 fontColor/竖条加 alpha，
 *    withAlpha 只允许出现在 corelogic 合成函数的 fill 表达式。
 *
 * 跑法：node --experimental-transform-types tools/test-s06-shade.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  SHADE_STEPS, shadeOf, fillAlphaOf
} from '../entry/src/main/ets/corelogic/CourseColorLogic.ts';
import {
  shadedScheduleColors, tintedScheduleColors
} from '../entry/src/main/ets/corelogic/ScheduleTint.ts';
import { withAlpha } from '../entry/src/main/ets/core/theme/colorUtil.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function eq(a, b, msg) { assert.deepEqual(a, b, msg); pass++; }
function ok(v, msg) { assert.ok(v, msg); pass++; }
function src(p) { return readFileSync(join(root, p), 'utf8'); }

// ── 独立参照实现（第二条路：照 Kotlin 源码直写，不 import 被测函数）──
function refFnv1a32(input) {
  let h = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}
function refShade(name) { return (refFnv1a32(name) >>> 8) % 9; }
function refAlpha(name) { return 1 - refShade(name) * 0.045; }
function alphaByte(alpha) {
  const n = Math.round(Math.max(0, Math.min(1, alpha)) * 255);
  return n.toString(16).toUpperCase().padStart(2, '0');
}
function rgb(hex) { return hex.slice(1 + (hex.length === 9 ? 2 : 0)); }

const NAMES = ['操作系统', '计算机视觉', '计算机系统导论', '汇编语言与接口技术',
  '计算机新技术专题', '值班', '强化学习', '开源软件开发',
  '移动互联系统分析与设计', '数据结构 & 大学英语(三)', '高等数学A', '大学物理'];

console.log('=== 1. 独立参照逐值对照（Android CourseColorLogic.kt:44-68）===');
eq(SHADE_STEPS, 9, 'SHADE_STEPS=9 对齐 Android');
eq(refFnv1a32(''), 0x811c9dc5, '参照哈希空串锚点（证明参照实现本身没写错）');
eq(refFnv1a32('a'), 0xe40c292c, '参照哈希 "a" 锚点');
for (const n of NAMES) {
  eq(shadeOf(n), refShade(n), n + ' shadeOf 与 Kotlin 参照相等');
  eq(fillAlphaOf(n), refAlpha(n), n + ' fillAlphaOf 与 Kotlin 参照相等');
  const c = shadedScheduleColors(false, 'normal', 'brand', 'legacy', 0, n);
  eq(c.fill.slice(1, 3), alphaByte(refAlpha(n)), n + ' 块底 alpha 字节 = 参照值');
}

console.log('\n=== 2. 值域：全 9 档 min=0.64 / max=1.0 ===');
const byShade = new Map();
for (let k = 0; k < 4000 && byShade.size < SHADE_STEPS; k++) {
  const n = 'S06-probe-' + k;
  const s = refShade(n);
  if (!byShade.has(s)) { byShade.set(s, n); }
}
eq(byShade.size, SHADE_STEPS, '9 个深浅档全部可达');
const alphas = [...byShade.values()].map(refAlpha);
ok(alphas.every(a => a >= 0.64 - 1e-12 && a <= 1.0 + 1e-12), '全档 alpha ∈ [0.64,1.0]');
ok(Math.abs(Math.min(...alphas) - 0.64) < 1e-12, 'min=0.64（最淡档）');
ok(Math.max(...alphas) === 1.0, 'max=1.0（最实档）');
const bytes = new Set([...byShade.values()].map(n =>
  shadedScheduleColors(true, 'normal', 'brand', 'legacy', 0, n).fill.slice(1, 3)));
eq(bytes.size, SHADE_STEPS, '9 档对应 9 个不同 alpha 字节（防退化全平）');

console.log('\n=== 3. 12 门真实课 ≥4 档 + 重进可重算 ===');
const shades = NAMES.map(shadeOf);
ok(new Set(shades).size >= 4, '12 门课至少 4 档，实际 ' + new Set(shades).size);
for (const n of NAMES) {
  const a = shadedScheduleColors(false, 'normal', 'brand', 'classic', 3, n);
  const b = shadedScheduleColors(false, 'normal', 'brand', 'classic', 3, n);
  eq(b, a, n + ' 重进逐字段一致（无随机、不闪）');
}

console.log('\n=== 4. alpha 只作用 fill（RGB 不变 / ink+mark 原样）===');
for (const dark of [false, true]) {
  for (const family of ['legacy', 'classic', 'morandi', 'brand']) {
    const name = NAMES[2];
    const tinted = tintedScheduleColors(dark, 'normal', 'brand', family, 7);
    const shaded = shadedScheduleColors(dark, 'normal', 'brand', family, 7, name);
    ok(/^#[0-9A-F]{8}$/.test(shaded.fill), `${family}/${dark} fill 为 8 位 #AARRGGBB`);
    ok(/^#[0-9A-F]{6}$/.test(shaded.ink), `${family}/${dark} ink 仍 7 位不透明`);
    ok(/^#[0-9A-F]{6}$/.test(shaded.mark), `${family}/${dark} mark 仍 7 位不透明`);
    eq(shaded.ink, tinted.ink, `${family}/${dark} ink 原样透传`);
    eq(shaded.mark, tinted.mark, `${family}/${dark} mark 原样透传`);
    eq(rgb(shaded.fill), rgb(tinted.fill), `${family}/${dark} fill RGB 三通道等于 tint 后色`);
    eq(shaded.fill.slice(1, 3), alphaByte(refAlpha(name)), `${family}/${dark} fill alpha 与 family 无关`);
  }
}

console.log('\n=== 5. 调休叠序：先 tint，后 alpha ===');
for (const tint of ['normal', 'holiday', 'makeup']) {
  const base = tintedScheduleColors(false, 'normal', 'brand', 'classic', 5);
  const tinted = tintedScheduleColors(false, tint, 'brand', 'classic', 5);
  const shaded = shadedScheduleColors(false, tint, 'brand', 'classic', 5, NAMES[7]);
  eq(rgb(shaded.fill), rgb(tinted.fill), `${tint} fill RGB = tint 后的色（不是无 tint 原始色）`);
  eq(shaded.fill.slice(1, 3), alphaByte(refAlpha(NAMES[7])), `${tint} alpha 与无 tint 时一致`);
  eq(shaded.ink, tinted.ink, `${tint} ink = tint 后 ink（未二次处理）`);
  if (tint !== 'normal') {
    ok(rgb(tinted.fill) !== rgb(base.fill), `${tint} tint 本身确实改变了色（判据非空跑）`);
  }
}

console.log('\n=== 6. 空块 title=\'\' → alpha=1.0 ===');
for (const tint of ['normal', 'holiday', 'makeup']) {
  const tinted = tintedScheduleColors(true, tint, 'warm', 'legacy', 0);
  const shaded = shadedScheduleColors(true, tint, 'warm', 'legacy', 0, '');
  eq(shaded, tinted, `${tint} 空标题整包原样返回`);
  ok(shaded.fill.length === 7, `${tint} 空块不施 alpha（7 位 #RRGGBB = 隐式不透明）`);
  eq(withAlpha(shaded.fill, 1).slice(1, 3), 'FF', `${tint} 空块显式化 alpha 高位字节 FF`);
}

console.log('\n=== 7. 格式陷阱：alpha 是 hex 前两位（#AARRGGBB）===');
eq(withAlpha('#112369', 0.64), '#A3112369', 'withAlpha(0.64) 前两位 A3（不是末两位）');
ok(withAlpha('#112369', 0.64).slice(1, 3) !== withAlpha('#112369', 0.64).slice(7, 9),
  '前两位与末两位不同（若写成 #RRGGBBAA 此判据必红）');
const trapName = [...byShade.values()].find(n => refShade(n) === 8);
const trapFill = shadedScheduleColors(false, 'normal', 'brand', 'legacy', 0, trapName).fill;
eq(trapFill.slice(1, 3), 'A3', '最淡档 0.64 → 前两位 A3');
eq(trapFill.slice(7, 9), rgb(trapFill).slice(4), '末两位仍是蓝通道（alpha 没被写到尾巴）');

console.log('\n=== 8. 静态守卫：UI 不得绕过 blockColors 合成 ===');
const tintSrc = src('entry/src/main/ets/corelogic/ScheduleTint.ts');
// 注释里也提到函数名，计数前先剥注释，避免「注释即通过」的假绿。
const tintCode = tintSrc.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
eq((tintCode.match(/withAlpha\s*\(/g) || []).length, 1,
  'ScheduleTint 代码区只有 1 处 withAlpha 调用');
ok(/fill:\s*withAlpha\(tinted\.fill,\s*fillAlphaOf\(title\)\)/.test(tintSrc),
  'withAlpha 仅出现在 shadedScheduleColors 的 fill 表达式');
ok(!/ink:\s*withAlpha\(/.test(tintSrc) && !/mark:\s*withAlpha\(/.test(tintSrc),
  'ink/mark 表达式不得含 withAlpha');
eq((tintCode.match(/tintedScheduleColors\s*\(/g) || []).length, 2,
  '只定义 1 次调用 1 次 tintedScheduleColors（不重复 tint）');
const pageSrc = src('entry/src/main/ets/pages/SchedulePage.ets');
ok(!/tintedScheduleColors\s*\(/.test(pageSrc), '页面直接 import/调用 tintedScheduleColors 已移除');
ok(/shadedScheduleColors\(this\.isDark, this\.columnTint\(dayIndex\), this\.paletteName,\s*\n\s*this\.courseFamily, idx, title\)/.test(pageSrc),
  'blockColors 传 title 调用合成函数');
ok(/courseColorOf\(title\)/.test(pageSrc), '保留 courseColorOf 计算 idx');

const start = pageSrc.indexOf('courseBlock(b: Block, dayIndex: number) {');
const end = pageSrc.indexOf('课程块配色（S01/S02/S06）', start);
ok(start >= 0 && end > start, 'courseBlock 源码区间可定位');
const lines = pageSrc.slice(start, end).split(/\r?\n/);
const bgIdx = lines.findIndex(l => l.includes('.backgroundColor(this.blockColors(b, dayIndex).fill)'));
const borderIdx = lines.findIndex((l, i) => i > bgIdx && l.includes('.border({'));
ok(bgIdx >= 0 && borderIdx > bgIdx, '块容器 backgroundColor / border 可定位');
const rootChain = lines.slice(bgIdx, borderIdx + 1).join('\n');
ok(!/\.opacity\s*\(/.test(rootChain),
  '块容器链禁 .opacity()（会连带淡化文字与竖条）');
// 2026-12-18 纸墨重设计：教室名不再用 .opacity(0.75) 淡化（9fp × 0.75 叠底可读性差），
// 改实色 `onSurfaceVariant`；课名仍用 blockColors().ink（课程墨色）。
const opacityLines = lines.filter(l => l.includes('.opacity('));
eq(opacityLines.length, 0, '纸墨重设计：courseBlock 不再用 .opacity() 淡化任何文字');
const fontLines = lines.filter(l => l.includes('.fontColor('));
ok(fontLines.length >= 1, 'fontColor 行可定位');
for (const line of fontLines) {
  const arg = line.slice(line.indexOf('.fontColor(') + '.fontColor('.length);
  ok(!arg.includes('withAlpha') && !/#[0-9A-Fa-f]{8}\b/.test(arg), 'fontColor 实参不带 alpha');
  ok(arg.includes('this.blockColors(b, dayIndex).ink') || arg.includes('this.p().onSurfaceVariant'),
    'fontColor 实参 = blockColors().ink（课名）或 onSurfaceVariant（教室名）');
}
const borderChunk = lines.slice(borderIdx, borderIdx + 8);
const colorLine = borderChunk.find(l => l.trim().startsWith('color:'));
ok(colorLine !== undefined && colorLine.includes('this.blockColors(b, dayIndex).ink'),
  '竖条 border color = ink');
ok(colorLine !== undefined && !colorLine.includes('withAlpha') && !/#[0-9A-Fa-f]{8}\b/.test(colorLine),
  '竖条 border color 不叠 alpha（4px 竖条恒不透明）');

console.log('\nALL PASS pass=' + pass);
process.exit(0);
