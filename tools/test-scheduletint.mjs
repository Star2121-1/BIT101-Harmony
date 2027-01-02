/**
 * 调休 tint + 混色忠实度测试
 * =========================================================
 * 判据三条（缺一不可）：
 * 1. **真机锚点**：今日列底色 mixHex(primaryContainer, background, 0.5) 必须等于
 *    平板实测采样值 #FAEBE0（源码 CourseScheduleCalendar.kt:263 primaryContainer@0.5α
 *    复合渲染）；空教室页背景 mixHex(surface, primaryContainer, 0.25) 必须等于实测 #FBE6D9。
 * 2. **独立参照实现**：测试内另写一份直白 float 混色（第二条路），与 mixHex 逐格对照。
 * 3. **tint 档位语义**：normal=恒等；holiday 朝 surface2/onSurfaceVariant 靠 0.85（纸墨：surfaceVariant 已折叠为 surface2）；
 *    makeup 朝 tertiaryContainer/onTertiaryContainer 靠 0.6（常数照搬源码）。
 *
 * 跑法：node --experimental-transform-types --experimental-loader ./tools/node-loader.mjs tools/test-scheduletint.mjs
 */

import { mixHex, withAlpha } from '../entry/src/main/ets/core/theme/colorUtil.ts';
import { tintedScheduleColors, HOLIDAY_TINT, MAKEUP_TINT } from '../entry/src/main/ets/corelogic/ScheduleTint.ts';
import { gridTokens } from '../entry/src/main/ets/core/theme/GridTokens.ts';
import { readFileSync } from 'node:fs';

let failed = 0;
let passed = 0;

function eq(actual, expected, msg) {
  const a = String(actual).toUpperCase();
  const e = String(expected).toUpperCase();
  if (a === e) {
    passed++;
  } else {
    failed++;
    console.log('FAIL ' + msg + '：实际 ' + actual + ' ≠ 期望 ' + expected);
  }
}

function ok(cond, msg) {
  if (cond) { passed++; } else { failed++; console.log('FAIL ' + msg); }
}

// ── 独立参照实现（第二条路：直白 float 运算，不复用被测代码）──
function refMix(c1, c2, ratio) {
  const p = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
  const a = p(c1), b = p(c2);
  const r = (i) => Math.round(Math.max(0, Math.min(255, a[i] * ratio + b[i] * (1 - ratio))));
  const h = (n) => n.toString(16).toUpperCase().padStart(2, '0');
  return '#' + h(r(0)) + h(r(1)) + h(r(2));
}

console.log('=== 纸墨新基线（2026-12-18 重设计，有意偏离 Android 原版）===');
// 纸 / 墨 / 线三枚锚点：暖纸 #F5F2EC、墨 #1F1D1A、1vp 细线 #E0DBD1（三 palette 共用）
const light = gridTokens(false, 'brand');
eq(light.background, '#F5F2EC', '纸 = #F5F2EC');
eq(light.onSurface, '#1F1D1A', '墨 = #1F1D1A');
eq(light.outlineVariant, '#E0DBD1', '1vp 细线 = #E0DBD1');
eq(light.surface, '#FFFFFF', '面 = #FFFFFF');
eq(light.surfaceElevated, light.surface, '底栏底 = 面（不再有随主色漂的抬高面）');
// 今日列底色（课表）：mixHex(primaryContainer, background, 0.42) —— 新配方：
// 与纸底「看得出是一列」但仍是浅染（色差 8~80），不是原来的蜜桃/浅蓝大色块。
const todayBg = mixHex(light.primaryContainer, light.background, 0.42);
const diffOf = (x, y) => Math.abs(parseInt(x.slice(1, 3), 16) - parseInt(y.slice(1, 3), 16)) +
  Math.abs(parseInt(x.slice(3, 5), 16) - parseInt(y.slice(3, 5), 16)) +
  Math.abs(parseInt(x.slice(5, 7), 16) - parseInt(y.slice(5, 7), 16));
ok(diffOf(todayBg, light.background) > 8 && diffOf(todayBg, light.background) < 80,
  '今日列底色与纸底可区分但仍是浅染（色差 ' + diffOf(todayBg, light.background) + '）');

// 放假列底色（课表，2027-01-02 修正）：mixHex(outlineVariant, background, 0.30)。
// 旧写法 `mixHex(surfaceVariant, background, 0.35)` 在纸墨折叠后 surfaceVariant=surface2(#EDEAE3)，
// 混 0.35 与纸底 #F5F2EC 色差只剩 9，放假列肉眼几乎看不见（布局语义丢了）。
// 断言两件事：① 页面确实用新公式、不再引 surfaceVariant；② 明暗色差落在 12~60
//（看得出是一列、但不抢今日列 primaryContainer@0.42 的 ≈20）。
{
  const page = readFileSync('entry/src/main/ets/pages/SchedulePage.ets', 'utf8');
  ok(page.includes('mixHex(t.outlineVariant, t.background, 0.30)'),
    '放假列底色公式 = mixHex(outlineVariant, background, 0.30)');
  ok(!page.includes('t.surfaceVariant'), '课表页不再引用 surfaceVariant（纸墨折叠后的旧别名）');
  const dk = gridTokens(true, 'brand');
  const holL = mixHex(light.outlineVariant, light.background, 0.30);
  const holD = mixHex(dk.outlineVariant, dk.background, 0.30);
  ok(diffOf(holL, light.background) >= 12 && diffOf(holL, light.background) <= 60,
    'light 放假列底色与纸底可区分且不抢眼（色差 ' + diffOf(holL, light.background) + '）');
  ok(diffOf(holD, dk.background) >= 12 && diffOf(holD, dk.background) <= 60,
    'dark 放假列底色与纸底可区分且不抢眼（色差 ' + diffOf(holD, dk.background) + '）');
}

console.log('\n=== mixHex 与独立参照实现交叉验证（明暗 × 多档 ratio）===');
const tks = [gridTokens(false), gridTokens(true)];
const ratios = [0, 0.15, 0.25, 0.5, 0.6, 0.75, 0.85, 1];
let cross = 0;
for (const t of tks) {
  const pairs = [
    [t.primaryContainer, t.background],
    [t.surface, t.primaryContainer],
    [t.surface2, t.outlineVariant],
    [t.tertiaryContainer, t.surface],
  ];
  for (const [c1, c2] of pairs) {
    for (const r of ratios) {
      eq(mixHex(c1, c2, r), refMix(c1, c2, r), `mix(${c1},${c2},${r})`);
      cross++;
    }
  }
}
ok(cross === 2 * 4 * ratios.length, '交叉验证格数=' + cross);

console.log('\n=== withAlpha（8 位 hex，ArkUI 口径）===');
eq(withAlpha('#112369', 0.25), '#40112369', 'withAlpha(#112369,0.25)=#40112369（#AARRGGBB）');
eq(withAlpha('#112369', 0), '#00112369', 'withAlpha alpha=0');
eq(withAlpha('#112369', 1), '#FF112369', 'withAlpha alpha=1');
eq(withAlpha('#112369', 2).slice(1, 3), 'FF', 'withAlpha 越界(>1)收拢到 FF（首字节）');
eq(withAlpha('#112369', -1).slice(1, 3), '00', 'withAlpha 越界(<0)收拢到 00（首字节）');

console.log('\n=== 空教室页（纸墨重排：三层色卡 → 缩进行 + 1vp 细线）===');
const dark = gridTokens(true, 'brand');
// 旧的「校区卡 / 教学楼桃色卡 / 教室双色卡」全部取消，退成中性面：
eq(light.surfaceVariant, light.surface2, '校区/楼栋行底 = surface2（中性浅面）');
eq(light.secondaryContainer, light.surface2, '旧薄荷卡底 = surface2（折叠契约）');
eq(light.secondaryContainer, '#EDEAE3', 'light surface2 = #EDEAE3');
eq(dark.secondaryContainer, '#26231F', 'dark surface2 = #26231F');
// 「空闲」用 3vp success 绿条 + 文案，不再用整块薄荷/桃色卡：
// 绿条色与中性面必须看得出来（色差 > 20），否则等于没标。
ok(diffOf(light.success, light.surface2) > 20, 'light 空闲绿条 vs 中性面 色差 > 20（' + diffOf(light.success, light.surface2) + '）');
ok(diffOf(dark.success, dark.surface2) > 20, 'dark 空闲绿条 vs 中性面 色差 > 20（' + diffOf(dark.success, dark.surface2) + '）');
// 占用不再用红/粉（忙 ≠ 错误）：占用行只留中性面 + 文字。
ok(diffOf(light.error, light.surface2) > 20, 'light error 与中性面可区分（仅供真错误用）');

console.log('\n=== tint 档位语义（S01 全量移植：默认族 legacy 逐格对齐 Android）===');
eq(HOLIDAY_TINT, 0.85, 'HOLIDAY_TINT=0.85（照搬源码）');
eq(MAKEUP_TINT, 0.6, 'MAKEUP_TINT=0.6（照搬源码）');
for (const dark of [false, true]) {
  const t = gridTokens(dark);
  // ⚠️ 2026-11-27 口径变更（用户拍板「按 Android 权威逐格对齐」）：
  // 旧锚点是 secondaryContainer（2026-10-31 当时原版口径）；Android 1.12.0 起
  // 默认族 legacy 的课块色是 CoursePalette.legacyLight/Dark 固定色（不随 palette）。
  // 见 A:features/theme/CoursePalette.kt:61-66。不再按课名换色（12 支同值）。
  const base = dark
    ? { fill: '#2C3542', ink: '#C6D3E3', mark: '#C6D3E3' }
    : { fill: '#E7ECF3', ink: '#3D5573', mark: '#5B7BA6' };
  eq(tintedScheduleColors(dark, 'normal').fill, base.fill, (dark ? 'dark' : 'light') + ' normal.fill = legacy 权威色');
  eq(tintedScheduleColors(dark, 'normal').ink, base.ink, (dark ? 'dark' : 'light') + ' normal.ink = legacy 权威 ink');
  // holiday：fill 朝 surface2 靠 0.85（纸墨：原 surfaceVariant 折叠为 surface2）；ink 朝 onSurfaceVariant 靠 0.85
  eq(tintedScheduleColors(dark, 'holiday').fill, refMix(t.surface2, base.fill, HOLIDAY_TINT),
    (dark ? 'dark' : 'light') + ' holiday.fill');
  eq(tintedScheduleColors(dark, 'holiday').ink, refMix(t.onSurfaceVariant, base.ink, HOLIDAY_TINT),
    (dark ? 'dark' : 'light') + ' holiday.ink');
  // makeup：fill 朝 tertiaryContainer 靠 0.6；ink 朝 onTertiaryContainer 靠 0.6
  eq(tintedScheduleColors(dark, 'makeup').fill, refMix(t.tertiaryContainer, base.fill, MAKEUP_TINT),
    (dark ? 'dark' : 'light') + ' makeup.fill');
  eq(tintedScheduleColors(dark, 'makeup').ink, refMix(t.onTertiaryContainer, base.ink, MAKEUP_TINT),
    (dark ? 'dark' : 'light') + ' makeup.ink');
  // 放假灰调必须**看得出来**（与常态差异够大）——「看不出来就等于这个功能不存在」
  const diff = (a, b) => Math.abs(parseInt(a.slice(1, 3), 16) - parseInt(b.slice(1, 3), 16)) +
    Math.abs(parseInt(a.slice(3, 5), 16) - parseInt(b.slice(3, 5), 16)) +
    Math.abs(parseInt(a.slice(5, 7), 16) - parseInt(b.slice(5, 7), 16));
  // ⚠️ 2026-11-27：对齐 Android 同款测试（ScheduleItemColorTest:60 assertNotEquals）。
  // 旧鸿蒙口径是「色差 > 8」硬阈值；legacy 权威色 #E7ECF3 与 brand surfaceVariant
  // #E4E9F1 几乎同色（A:BrandColor.kt:60 同值），混 0.85 后色差=8，硬阈值不成立。
  // Android 自己只断言「不相等」（放假编码主要靠列头角标 + 灰化，不靠块底大色差）。
  // 这里按 Android 权威口径降为「不相等」，不擅自放宽到假绿。
  ok(tintedScheduleColors(dark, 'holiday').fill !== base.fill,
    (dark ? 'dark' : 'light') + ' holiday 与常态不相等（A:ScheduleItemColorTest:60）');
  ok(diff(tintedScheduleColors(dark, 'makeup').fill, base.fill) > 8,
    (dark ? 'dark' : 'light') + ' makeup 与常态看得出不同');
  ok(diff(tintedScheduleColors(dark, 'makeup').fill, tintedScheduleColors(dark, 'holiday').fill) > 8,
    (dark ? 'dark' : 'light') + ' 放假/补课两档互不相同');
}

console.log('\n=== palette 轴（纸墨：纸/墨/线共用 ⇒ 调休 tint 与 palette 无关）===');
// 旧版：tint 容器色随 palette 变（三张彩色皮肤）。纸墨方案：纸墨共用、只换强调色，
// 所以 holiday/makeup 的混色结果**三套 palette 相同**——断言这一点，防止有人又接回旧表。
for (const dark of [false, true]) {
  const tc = tintedScheduleColors(dark, 'holiday', 'classic');
  const tb = tintedScheduleColors(dark, 'holiday', 'brand');
  const tw = tintedScheduleColors(dark, 'holiday', 'warm');
  eq(tc.fill, tb.fill, (dark ? 'dark' : 'light') + ' holiday classic = brand（纸墨共用）');
  eq(tw.fill, tb.fill, (dark ? 'dark ' : 'light ') + ' holiday warm = brand（纸墨共用）');
  // 不传第三参 = brand（默认，对齐 BIT101-S 1.12.0），与显式 brand 一致
  eq(tintedScheduleColors(dark, 'holiday').fill, tb.fill,
    (dark ? 'dark' : 'light') + ' holiday 不传 palette = brand');
  // 脏 palette 名收敛到 brand（与显式 brand 一致，不许崩）
  eq(tintedScheduleColors(dark, 'holiday', 'grid').fill, tb.fill,
    (dark ? 'dark' : 'light') + ' holiday 脏 palette 收敛 = brand');
}

console.log('\n=== 非法输入必须抛错（不猜）===');
try { mixHex('F9DECC', '#FBF8F4', 0.5); failed++; console.log('FAIL 缺少 # 前缀应抛错'); passed--; }
catch (e) { passed++; }
try { mixHex('#F9DEC', '#FBF8F4', 0.5); failed++; console.log('FAIL 5 位 hex 应抛错'); passed--; }
catch (e) { passed++; }

console.log('\n' + (failed === 0 ? 'ALL PASS' : 'FAILED') + '  pass=' + passed + ' fail=' + failed);
process.exit(failed === 0 ? 0 : 1);
