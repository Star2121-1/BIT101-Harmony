/**
 * 《一格 GRID · 纸墨》token 层回归测试
 * =========================================================
 * 2026-12-18 UI 重设计（方案「C 为骨 + A/B 克制」）：token 层**有意偏离** Android 原版——
 * 从「三张 palette × 30 字段」的彩色皮肤，收敛为「一张纸墨中性表 + 三个强调色」。
 * 本文件是**新基线**（不再逐值对照 Android 原值），断言：
 *   1. 明暗中性表 + 语义色 + 三强调色逐值对齐 GridTokens.ts 的新表；
 *   2. 三套 palette 只差强调色，纸 / 面 / 线 / 墨完全相同；
 *   3. 关键前景/背景对比度 ≥ 4.5（亮暗各档，含容器对）；
 *   4. 语义收敛：secondaryContainer = surface2、surfaceElevated = surface、surfaceVariant = surface2；
 *   5. getPaletteName 收敛 / 缺档 fail-fast / allGridTokens 6 档 / num 三档。
 *
 * 跑法（与 tools/test-colors.mjs 同源）：
 *   node --experimental-transform-types --experimental-loader ./tools/node-loader.mjs tools/test-gridtokens.mjs
 */

import { gridTokens, allGridTokens, getPaletteName } from '../entry/src/main/ets/core/theme/GridTokens.ts';
import { contrastRatio } from '../entry/src/main/ets/core/theme/AppColors.ts';

let failed = 0;
let passed = 0;

function eq(actual, expected, msg) {
  const a = String(actual).toUpperCase();
  const e = String(expected).toUpperCase();
  if (a === e) {
    passed++;
  } else {
    failed++;
    console.log('FAIL ' + msg + '：实际 ' + actual + ' ≠ 新基线 ' + expected);
  }
}

function rate(ratio, min, msg) {
  const c = ratio >= min;
  console.log((c ? 'PASS ' : 'FAIL ') + msg + ' = ' + ratio.toFixed(2) + ' (需 ≥' + min + ')');
  if (c) passed++; else failed++;
}

// ── 新基线：中性表 + 语义色（三套 palette 共用）──
const EXPECTED_LIGHT = {
  background: '#F5F2EC', surface: '#FFFFFF', surfaceVariant: '#EDEAE3', surface2: '#EDEAE3', surface3: '#E5E1D8',
  onSurface: '#1F1D1A', onBackground: '#1F1D1A', onSurfaceVariant: '#57534C',
  outline: '#B5AEA2', outlineVariant: '#E0DBD1', disabledBg: '#E8E4DC', skeleton: '#EDEAE3',
  textPlaceholder: '#6E6960', textDisabled: '#9A948A', inverseSurface: '#2A2723', inverseOnSurface: '#F5F2EC',
  success: '#2F7D5A', successContainer: '#DFEAE2', onSuccessContainer: '#1F4B37',
  accent: '#E8A317', accentText: '#8A5A1E', accentContainer: '#F3E9D6', onAccentContainer: '#6A4410',
  infoContainer: '#E3E9ED', onInfoContainer: '#1F3A4C',
  stateCalm: '#1F1D1A', stateAttention: '#8A5A1E', stateUrgent: '#B3261E',
  error: '#B3261E', onError: '#FFFFFF', errorContainer: '#F7E4DE', onErrorContainer: '#7C2110',
  secondary: '#57534C', onSecondary: '#FFFFFF', secondaryContainer: '#EDEAE3', onSecondaryContainer: '#1F1D1A',
  tertiary: '#8A5A1E', onTertiary: '#FFFFFF', tertiaryContainer: '#F7E6C4', onTertiaryContainer: '#6A4410',
};

const EXPECTED_DARK = {
  background: '#171614', surface: '#1E1C19', surfaceVariant: '#26231F', surface2: '#26231F', surface3: '#2D2A25',
  onSurface: '#ECE7DD', onBackground: '#ECE7DD', onSurfaceVariant: '#B6AFA4',
  outline: '#6B655C', outlineVariant: '#322F2A', disabledBg: '#2A2723', skeleton: '#26231F',
  textPlaceholder: '#948D82', textDisabled: '#6F6A62', inverseSurface: '#E8E2D8', inverseOnSurface: '#1F1D1A',
  success: '#7FDCB4', successContainer: '#17382A', onSuccessContainer: '#A9E2C6',
  accent: '#F2BE55', accentText: '#F2BE55', accentContainer: '#3A2E12', onAccentContainer: '#F2BE55',
  infoContainer: '#24343F', onInfoContainer: '#C7D9E3',
  stateCalm: '#ECE7DD', stateAttention: '#D9B87A', stateUrgent: '#FFB3A7',
  error: '#FFB3A7', onError: '#5C0E0A', errorContainer: '#571310', onErrorContainer: '#FFB3A7',
  secondary: '#B6AFA4', onSecondary: '#1F1D1A', secondaryContainer: '#26231F', onSecondaryContainer: '#ECE7DD',
  tertiary: '#D9B87A', onTertiary: '#3D2A00', tertiaryContainer: '#3A2E12', onTertiaryContainer: '#F2BE55',
};

// ── 新基线：三强调色（唯一随 palette 变的部分）──
const EXPECTED_ACCENTS = {
  brand: {
    light: { primary: '#1B4F9C', onPrimary: '#FFFFFF', primaryContainer: '#DCE7F7', onPrimaryContainer: '#0E2F63', pressed: '#173F7E', pressedHeld: '#123466' },
    dark: { primary: '#A8C6F5', onPrimary: '#10315E', primaryContainer: '#2A4A75', onPrimaryContainer: '#D6E2F5', pressed: '#C2D8F9', pressedHeld: '#D6E5FC' },
  },
  classic: {
    light: { primary: '#B82E19', onPrimary: '#FFFFFF', primaryContainer: '#F7DFD8', onPrimaryContainer: '#5C1B10', pressed: '#9E2614', pressedHeld: '#8A2010' },
    dark: { primary: '#FF8A6E', onPrimary: '#5A1408', primaryContainer: '#4A1F16', onPrimaryContainer: '#F7D9D2', pressed: '#FFA58E', pressedHeld: '#FFB8A5' },
  },
  warm: {
    light: { primary: '#1E6B55', onPrimary: '#FFFFFF', primaryContainer: '#D7EAE1', onPrimaryContainer: '#0F4033', pressed: '#175843', pressedHeld: '#124636' },
    dark: { primary: '#58C2A0', onPrimary: '#06352A', primaryContainer: '#164033', onPrimaryContainer: '#C7E6DA', pressed: '#7AD4B6', pressedHeld: '#94DFC6' },
  },
};

const EXPECTED_NUM = {
  numLg: { fontSize: 44, lineHeight: 52, fontWeight: 700 },
  numMd: { fontSize: 28, lineHeight: 36, fontWeight: 700 },
  numSm: { fontSize: 15, lineHeight: 22, fontWeight: 600 },
};

console.log('=== 中性表 + 语义色逐值比对（light，brand）===');
const light = gridTokens(false, 'brand');
for (const k of Object.keys(EXPECTED_LIGHT)) {
  eq(light[k], EXPECTED_LIGHT[k], 'light.' + k);
}
console.log('\n=== 中性表 + 语义色逐值比对（dark，brand）===');
const dark = gridTokens(true, 'brand');
for (const k of Object.keys(EXPECTED_DARK)) {
  eq(dark[k], EXPECTED_DARK[k], 'dark.' + k);
}

console.log('\n=== 三强调色逐值比对（brand / classic / warm × 明暗）===');
for (const name of ['brand', 'classic', 'warm']) {
  for (const isDark of [false, true]) {
    const t = gridTokens(isDark, name);
    const exp = EXPECTED_ACCENTS[name][isDark ? 'dark' : 'light'];
    for (const k of Object.keys(exp)) {
      eq(t[k], exp[k], name + '.' + (isDark ? 'dark' : 'light') + '.' + k);
    }
  }
}

console.log('\n=== 数字排版档（num*）===');
for (const k of Object.keys(EXPECTED_NUM)) {
  eq(light[k].fontSize, EXPECTED_NUM[k].fontSize, k + '.fontSize');
  eq(light[k].lineHeight, EXPECTED_NUM[k].lineHeight, k + '.lineHeight');
  eq(light[k].fontWeight, EXPECTED_NUM[k].fontWeight, k + '.fontWeight');
  eq(light[k].fontFeature, 'tnum', k + '.fontFeature');
}

console.log('\n=== 语义收敛（纸墨方案的三条折叠契约）===');
eq(light.surfaceElevated, light.surface, 'light surfaceElevated = surface');
eq(dark.surfaceElevated, dark.surface, 'dark surfaceElevated = surface');
eq(light.secondaryContainer, light.surface2, 'light secondaryContainer = surface2（旧薄荷/蓝灰卡退成中性浅面）');
eq(dark.secondaryContainer, dark.surface2, 'dark secondaryContainer = surface2');
eq(light.surfaceVariant, light.surface2, 'light surfaceVariant = surface2');
eq(dark.surfaceVariant, dark.surface2, 'dark surfaceVariant = surface2');
eq(light.onSecondaryContainer, light.onSurface, 'light onSecondaryContainer = onSurface');
eq(dark.onSecondaryContainer, dark.onSurface, 'dark onSecondaryContainer = onSurface');
eq(dark.tertiaryContainer, dark.accentContainer, 'dark tertiaryContainer = accentContainer');
eq(light.stateCalm, light.onSurface, 'light stateCalm = onSurface');
eq(dark.stateCalm, dark.onSurface, 'dark stateCalm = onSurface');

console.log('\n=== 容器对比度自检（容器底 vs 容器上文字，应 ≥4.5）===');
rate(contrastRatio(light.onSuccessContainer, light.successContainer), 4.5, 'light onSuccessContainer on successContainer');
rate(contrastRatio(light.onErrorContainer, light.errorContainer), 4.5, 'light onErrorContainer on errorContainer');
rate(contrastRatio(light.onAccentContainer, light.accentContainer), 4.5, 'light onAccentContainer on accentContainer');
rate(contrastRatio(light.onInfoContainer, light.infoContainer), 4.5, 'light onInfoContainer on infoContainer');
rate(contrastRatio(light.onSecondaryContainer, light.secondaryContainer), 4.5, 'light onSecondaryContainer on secondaryContainer');
rate(contrastRatio(light.onTertiaryContainer, light.tertiaryContainer), 4.5, 'light onTertiaryContainer on tertiaryContainer');
rate(contrastRatio(dark.onSuccessContainer, dark.successContainer), 4.5, 'dark onSuccessContainer on successContainer');
rate(contrastRatio(dark.onErrorContainer, dark.errorContainer), 4.5, 'dark onErrorContainer on errorContainer');
rate(contrastRatio(dark.onAccentContainer, dark.accentContainer), 4.5, 'dark onAccentContainer on accentContainer');
rate(contrastRatio(dark.onInfoContainer, dark.infoContainer), 4.5, 'dark onInfoContainer on infoContainer');
rate(contrastRatio(dark.onSecondaryContainer, dark.secondaryContainer), 4.5, 'dark onSecondaryContainer on secondaryContainer');
rate(contrastRatio(dark.onTertiaryContainer, dark.tertiaryContainer), 4.5, 'dark onTertiaryContainer on tertiaryContainer');

console.log('\n=== 正文级对比度自检（纸 / 面 / 细线语义，≥4.5）===');
rate(contrastRatio(light.onSurface, light.background), 4.5, 'light 墨 / 纸');
rate(contrastRatio(light.onSurfaceVariant, light.background), 4.5, 'light 次墨 / 纸');
rate(contrastRatio(light.textPlaceholder, light.background), 4.5, 'light 淡墨 / 纸');
rate(contrastRatio(light.textPlaceholder, light.surface), 4.5, 'light 淡墨 / 面');
rate(contrastRatio(light.onSurface, light.surface), 4.5, 'light 墨 / 面');
rate(contrastRatio(light.onSurfaceVariant, light.surface), 4.5, 'light 次墨 / 面');
rate(contrastRatio(light.onSurfaceVariant, light.surface2), 4.5, 'light 次墨 / 面2');
rate(contrastRatio(light.stateAttention, light.background), 4.5, 'light 提醒土金 / 纸');
rate(contrastRatio(light.stateUrgent, light.background), 4.5, 'light 紧急红 / 纸');
rate(contrastRatio(dark.onSurface, dark.background), 4.5, 'dark 墨 / 纸');
rate(contrastRatio(dark.onSurfaceVariant, dark.background), 4.5, 'dark 次墨 / 纸');
rate(contrastRatio(dark.textPlaceholder, dark.background), 4.5, 'dark 淡墨 / 纸');
rate(contrastRatio(dark.textPlaceholder, dark.surface), 4.5, 'dark 淡墨 / 面');
rate(contrastRatio(dark.onSurface, dark.surface), 4.5, 'dark 墨 / 面');
rate(contrastRatio(dark.onSurfaceVariant, dark.surface2), 4.5, 'dark 次墨 / 面2');
rate(contrastRatio(dark.stateAttention, dark.background), 4.5, 'dark 提醒土金 / 纸');
rate(contrastRatio(dark.stateUrgent, dark.background), 4.5, 'dark 紧急红 / 纸');

console.log('\n=== 强调色对比度自检（三 palette × 明暗：onPrimary/primary、onPrimaryContainer/primaryContainer）===');
for (const name of ['brand', 'classic', 'warm']) {
  for (const isDark of [false, true]) {
    const t = gridTokens(isDark, name);
    const tag = name + '.' + (isDark ? 'dark' : 'light');
    rate(contrastRatio(t.onPrimary, t.primary), 4.5, tag + ' onPrimary / primary');
    rate(contrastRatio(t.onPrimaryContainer, t.primaryContainer), 4.5, tag + ' onPrimaryContainer / primaryContainer');
    rate(contrastRatio(t.primary, isDark ? t.background : t.surface), 4.5, tag + ' primary / 面（链接文字级）');
  }
}

console.log('\n=== 状态三档彼此区分 ===');
eq(light.stateCalm !== light.stateAttention, true, 'light stateCalm ≠ stateAttention');
eq(light.stateAttention !== light.stateUrgent, true, 'light stateAttention ≠ stateUrgent');
eq(dark.stateCalm !== dark.stateUrgent, true, 'dark stateCalm ≠ stateUrgent');

console.log('\n=== 分层正确性：纸/墨/线/语义色跨 palette 恒定（三套 palette 只差强调色）===');
const classicL = gridTokens(false, 'classic');
const classicD = gridTokens(true, 'classic');
const brandL = gridTokens(false, 'brand');
const brandD = gridTokens(true, 'brand');
for (const k of ['background', 'surface', 'surface2', 'surface3', 'outlineVariant', 'outline', 'onSurface',
  'onSurfaceVariant', 'textPlaceholder', 'success', 'error', 'stateAttention', 'secondaryContainer', 'accent',
  'numLg', 'numMd', 'numSm']) {
  eq(light[k], classicL[k], 'light vs classic.light 共享.' + k);
  eq(light[k], brandL[k], 'light vs brand.light 共享.' + k);
  eq(dark[k], classicD[k], 'dark vs classic.dark 共享.' + k);
  eq(dark[k], brandD[k], 'dark vs brand.dark 共享.' + k);
}

console.log('\n=== 分层正确性：强调色三套必须互不相同（否则等于没分层）===');
const warmL = gridTokens(false, 'warm');
const warmD = gridTokens(true, 'warm');
for (const k of ['primary', 'primaryContainer', 'onPrimaryContainer', 'pressed']) {
  eq(brandL[k] !== classicL[k] && classicL[k] !== warmL[k] && brandL[k] !== warmL[k],
    true, 'light brand / classic / warm 互异.' + k);
  eq(brandD[k] !== classicD[k] && classicD[k] !== warmD[k] && brandD[k] !== warmD[k],
    true, 'dark brand / classic / warm 互异.' + k);
}

console.log('\n=== inverse* 三 palette × 明暗六组（亮=墨底纸字，暗=纸底墨字）===');
for (const name of ['brand', 'classic', 'warm']) {
  for (const isDark of [false, true]) {
    const t = gridTokens(isDark, name);
    eq(t.inverseSurface, isDark ? EXPECTED_DARK.inverseSurface : EXPECTED_LIGHT.inverseSurface,
      name + '.' + (isDark ? 'dark' : 'light') + '.inverseSurface');
    eq(t.inverseOnSurface, isDark ? EXPECTED_DARK.inverseOnSurface : EXPECTED_LIGHT.inverseOnSurface,
      name + '.' + (isDark ? 'dark' : 'light') + '.inverseOnSurface');
    rate(contrastRatio(t.inverseOnSurface, t.inverseSurface), 4.5,
      name + '.' + (isDark ? 'dark' : 'light') + ' Snackbar 前景对比度');
    eq(isDark ? t.inverseSurface > t.inverseOnSurface : t.inverseSurface < t.inverseOnSurface,
      true, name + '.' + (isDark ? 'dark' : 'light') + ' 反色方向');
  }
}

console.log('\n=== palette 名收敛（getPaletteName：脏值回落显式默认 brand）===');
eq(getPaletteName('brand'), 'brand', '合法值 brand 恒等');
eq(getPaletteName('classic'), 'classic', '合法值 classic 恒等');
eq(getPaletteName('warm'), 'warm', '合法值 warm 恒等');
eq(getPaletteName('grid'), 'brand', '脏值 grid 回落 brand（BIT101-S 1.12.0 默认）');
eq(getPaletteName(''), 'brand', '空串回落 brand');
eq(getPaletteName('WARM'), 'brand', '大小写不宽容（WARM ≠ warm，回落默认 brand）');

console.log('\n=== 缺档 fail-fast（不许静默回退）===');
let threwRight = false;
try {
  gridTokens(false, 'dirty-palette');
} catch (e) {
  // 必须抛的是**缺档语义错误**（消息含「缺档」与 palette 名），不是随便什么 TypeError。
  threwRight = typeof e.message === 'string'
    && e.message.indexOf('缺档') >= 0
    && e.message.indexOf('dirty-palette') >= 0;
}
eq(threwRight, true, '脏 palette 抛「缺档」语义错（含 palette 名，不是随便什么 TypeError）');
eq(gridTokens(false).primary, brandL.primary, '不传 palette 默认 = brand 档');

console.log('\n=== 访问器契约 ===');
eq(allGridTokens().length, 6, 'allGridTokens 返回 3 palette × 明暗两档');

console.log('\n' + (failed === 0 ? 'ALL PASS' : 'FAILED') + '  pass=' + passed + ' fail=' + failed);
process.exit(failed === 0 ? 0 : 1);
