/**
 * Grid 共享组件「状态矩阵」忠实度测试（Node 侧，可红）。
 * =========================================================
 * 原版 Android 把「状态 → 颜色/尺寸」写死在 Composable 内无法单测；
 * 这里断言抽出来的纯函数 `resolveCardStyle / resolveButtonStyle / resolveChipStyle /
 * resolveTabStyle / desaturate` 与原版 §5.1–§5.5 的状态矩阵逐条一致。
 *
 * 任意一处不一致 → 进程非零退出（CI/本地都能立刻报警），符合项目铁律「每条判断要能被证伪」。
 *
 * 跑法（与 test-gridtokens.mjs 同 harness）：
 *   node --experimental-transform-types --experimental-loader ./tools/node-loader.mjs tools/test-gridcomponents.mjs
 */

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { gridTokens } from '../entry/src/main/ets/core/theme/GridTokens.ts';
import {
  resolveCardStyle,
  resolveButtonStyle,
  resolveChipStyle,
  resolveTabStyle,
  desaturate,
  resolveRingStyle,
  resolveSheetMetaStyle,
  resolveSkeletonStyle,
  resolveSnackbarStyle,
  resolveTextFieldStyle,
  resolveTopBannerStyle,
  TOP_BANNER_COMPACT_HEIGHT,
  TOP_BANNER_HEIGHT,
} from '../entry/src/main/ets/core/theme/components/gridStyle.ts';

let pass = 0;
let fail = 0;
const fails = [];

function eq(actual, expected, msg) {
  if (actual === expected) {
    pass++;
  } else {
    fail++;
    fails.push(`✗ ${msg}\n    期望: ${expected}\n    实际: ${actual}`);
  }
}

// ── 两套 token 都验（明暗各自独立对照原版）──
for (const isDark of [false, true]) {
  const t = gridTokens(isDark);
  const tag = isDark ? '暗' : '亮';

  // ── GridCard §5.1 ──
  const cardDef = resolveCardStyle(t, { selected: false, disabled: false, courseColorIndex: -1, courseInk: null });
  eq(cardDef.container, t.surface, `[${tag}] Card 默认容器=surface`);
  eq(cardDef.content, t.onSurface, `[${tag}] Card 默认正文=onSurface`);
  eq(cardDef.border, null, `[${tag}] Card 默认无描边`);
  eq(cardDef.stripe, null, `[${tag}] Card 无竖条时 stripe=null`);
  eq(cardDef.showCheck, false, `[${tag}] Card 默认不显示勾选`);

  const cardSel = resolveCardStyle(t, { selected: true, disabled: false, courseColorIndex: -1, courseInk: null });
  eq(cardSel.container, t.primaryContainer, `[${tag}] Card 选中容器=primaryContainer`);
  eq(cardSel.content, t.onSurface, `[${tag}] Card 选中正文=onSurface`);
  eq(cardSel.border, t.primary, `[${tag}] Card 选中描边=primary`);
  eq(cardSel.showCheck, true, `[${tag}] Card 选中显示勾选`);

  const cardDis = resolveCardStyle(t, { selected: false, disabled: true, courseColorIndex: -1, courseInk: null });
  eq(cardDis.container, t.disabledBg, `[${tag}] Card 禁用容器=disabledBg`);
  eq(cardDis.content, t.textDisabled, `[${tag}] Card 禁用正文=textDisabled`);
  eq(cardDis.showCheck, false, `[${tag}] Card 禁用不显示勾选`);

  // 竖条：courseColorIndex≥0 取 ink；禁用时降饱和 50%
  const inkLight = '#112369'; // 0 号课程亮色 ink
  const cardStripe = resolveCardStyle(t, { selected: false, disabled: false, courseColorIndex: 0, courseInk: inkLight });
  eq(cardStripe.stripe, inkLight, `[${tag}] Card 竖条=课程 ink`);
  const cardStripeDis = resolveCardStyle(t, { selected: false, disabled: true, courseColorIndex: 0, courseInk: inkLight });
  eq(cardStripeDis.stripe, desaturate(inkLight, 0.5), `[${tag}] Card 禁用竖条=ink 降饱和50%`);

  // ── GridButton §5.2 ──
  const bFilled = resolveButtonStyle(t, 'filled', { enabled: true, selected: false });
  eq(bFilled.container, t.primary, `[${tag}] Button Filled 容器=primary`);
  eq(bFilled.content, t.onPrimary, `[${tag}] Button Filled 文字=onPrimary`);
  eq(bFilled.border, null, `[${tag}] Button Filled 无描边`);

  const bOutlined = resolveButtonStyle(t, 'outlined', { enabled: true, selected: false });
  eq(bOutlined.container, '#00000000', `[${tag}] Button Outlined 容器=透明`);
  eq(bOutlined.content, t.primary, `[${tag}] Button Outlined 文字=primary`);
  eq(bOutlined.border, t.primary, `[${tag}] Button Outlined 描边=primary`);

  const bText = resolveButtonStyle(t, 'text', { enabled: true, selected: false });
  eq(bText.container, '#00000000', `[${tag}] Button Text 容器=透明`);
  eq(bText.content, t.primary, `[${tag}] Button Text 文字=primary`);

  const bSel = resolveButtonStyle(t, 'outlined', { enabled: true, selected: true });
  eq(bSel.container, t.surface2, `[${tag}] Button 选中容器=surface2`);
  eq(bSel.content, t.onSurface, `[${tag}] Button 选中文字=onSurface`);
  eq(bSel.border, t.primary, `[${tag}] Button 选中描边=primary`);

  const bDisFilled = resolveButtonStyle(t, 'filled', { enabled: false, selected: false });
  eq(bDisFilled.container, t.disabledBg, `[${tag}] Button 禁用Filled 容器=disabledBg`);
  eq(bDisFilled.content, t.textDisabled, `[${tag}] Button 禁用文字=textDisabled`);

  const bDisOutlined = resolveButtonStyle(t, 'outlined', { enabled: false, selected: false });
  eq(bDisOutlined.container, '#00000000', `[${tag}] Button 禁用Outlined 容器=透明`);
  eq(bDisOutlined.content, t.textDisabled, `[${tag}] Button 禁用Outlined 文字=textDisabled`);
  eq(bDisOutlined.border, t.outlineVariant, `[${tag}] Button 禁用Outlined 描边=outlineVariant`);

  // ── GridChip §5.3 ──
  const cDef = resolveChipStyle(t, { enabled: true, selected: false });
  eq(cDef.container, t.surface2, `[${tag}] Chip 默认容器=surface2`);
  eq(cDef.content, t.onSurfaceVariant, `[${tag}] Chip 默认文字=onSurfaceVariant`);
  eq(cDef.border, null, `[${tag}] Chip 默认无描边`);
  eq(cDef.showCheck, false, `[${tag}] Chip 默认不显示勾选`);

  const cSel = resolveChipStyle(t, { enabled: true, selected: true });
  eq(cSel.container, t.primaryContainer, `[${tag}] Chip 选中容器=primaryContainer`);
  eq(cSel.content, t.onPrimaryContainer, `[${tag}] Chip 选中文字=onPrimaryContainer`);
  eq(cSel.border, t.primary, `[${tag}] Chip 选中描边=primary`);
  eq(cSel.showCheck, true, `[${tag}] Chip 选中显示勾选`);

  const cDis = resolveChipStyle(t, { enabled: false, selected: false });
  eq(cDis.container, t.disabledBg, `[${tag}] Chip 禁用容器=disabledBg`);
  eq(cDis.content, t.textDisabled, `[${tag}] Chip 禁用文字=textDisabled`);
  eq(cDis.showCheck, false, `[${tag}] Chip 禁用不显示勾选`);

  // ── GridBottomTab §5.5 ──
  const tabSel = resolveTabStyle(t, { enabled: true, selected: true });
  eq(tabSel.tint, t.primary, `[${tag}] Tab 选中 tint=primary`);
  eq(tabSel.indicator, t.primary, `[${tag}] Tab 选中指示条=primary`);

  const tabDef = resolveTabStyle(t, { enabled: true, selected: false });
  eq(tabDef.tint, t.onSurfaceVariant, `[${tag}] Tab 未选 tint=onSurfaceVariant`);
  eq(tabDef.indicator, t.surface, `[${tag}] Tab 未选指示条=surface（视觉隐藏）`);

  const tabDis = resolveTabStyle(t, { enabled: false, selected: false });
  eq(tabDis.tint, t.textDisabled, `[${tag}] Tab 禁用 tint=textDisabled`);

  // ── F09 / GridProgressRing §5.9 ──
  const ringNormal = resolveRingStyle(t, 'Normal', 0.62);
  eq(ringNormal.progress, t.primary, `[${tag}] Ring 正常=primary`);
  eq(ringNormal.showProgressArc, true, `[${tag}] Ring 正常画进度弧`);
  eq(ringNormal.indeterminate, false, `[${tag}] Ring 有值不扫掠`);
  const ringAttention = resolveRingStyle(t, 'Normal', 0.91);
  eq(ringAttention.progress, t.stateAttention, `[${tag}] Ring >0.9 attention`);
  const ringUrgent = resolveRingStyle(t, 'Normal', 1.2);
  eq(ringUrgent.progress, t.stateUrgent, `[${tag}] Ring >1 urgent`);
  const ringLoading = resolveRingStyle(t, 'Normal', null);
  eq(ringLoading.indeterminate, true, `[${tag}] Ring progress=null 扫掠`);
  eq(ringLoading.centerText, '', `[${tag}] Ring 加载中心不是「—」`);
  const ringNotOnline = resolveRingStyle(t, 'NotOnline', null);
  eq(ringNotOnline.centerText, '—', `[${tag}] Ring NotOnline 中心「—」`);
  eq(ringNotOnline.showProgressArc, false, `[${tag}] Ring NotOnline 只画满轨`);
  eq(ringNotOnline.indeterminate, false, `[${tag}] Ring 不可用态不扫掠`);
  eq(ringNotOnline.progress, t.surface3, `[${tag}] Ring 不可用轨色=surface3`);
  const ringFailed = resolveRingStyle(t, 'Failed', 0.5);
  eq(ringFailed.centerText, '—', `[${tag}] Ring Failed 中心「—」`);
  eq(ringFailed.showProgressArc, false, `[${tag}] Ring Failed 不画进度`);

  // ── F09 / GridSheet 元信息 §5.6 ──
  const metaOk = resolveSheetMetaStyle(t, '  李明轩  ', false);
  eq(metaOk.display, '李明轩', `[${tag}] Sheet 值去空白`);
  eq(metaOk.valueColor, t.onSurface, `[${tag}] Sheet 有值=onSurface`);
  const metaEmpty = resolveSheetMetaStyle(t, null, false);
  eq(metaEmpty.display, '—', `[${tag}] Sheet 缺值显示「—」`);
  eq(metaEmpty.valueColor, t.textPlaceholder, `[${tag}] Sheet 缺值=textPlaceholder`);
  eq(metaEmpty.rowHeight, 44, `[${tag}] Sheet 行高 44`);
  const metaLoading = resolveSheetMetaStyle(t, null, true);
  eq(metaLoading.loading, true, `[${tag}] Sheet loading 骨架`);

  // ── F09 / GridSkeleton §5.8 ──
  const sk = resolveSkeletonStyle(t, true);
  eq(sk.color, t.skeleton, `[${tag}] Skeleton 底=skeleton`);
  eq(sk.shimmer, true, `[${tag}] Skeleton 微光开`);
  eq(sk.durationMs, 1400, `[${tag}] Skeleton 1.4s`);
  eq(resolveSkeletonStyle(t, false).shimmer, false, `[${tag}] Skeleton 微光关`);

  // ── F09 / GridSnackbar §5.7 ──
  const snack = resolveSnackbarStyle(t, isDark, true, false);
  eq(snack.container, t.inverseSurface, `[${tag}] Snackbar 底=inverseSurface`);
  eq(snack.content, t.inverseOnSurface, `[${tag}] Snackbar 字=inverseOnSurface`);
  eq(snack.actionColor, t.inverseOnSurface, `[${tag}] Snackbar 动作可用=前景`);
  eq(snack.showAction, true, `[${tag}] Snackbar 显示动作`);
  const snackDis = resolveSnackbarStyle(t, isDark, false, false);
  eq(snackDis.actionColor, t.textDisabled, `[${tag}] Snackbar 禁用动作=textDisabled`);
  const snackLoad = resolveSnackbarStyle(t, isDark, true, true);
  eq(snackLoad.showAction, false, `[${tag}] Snackbar 加载时不显示动作`);
  eq(snackLoad.showProgress, true, `[${tag}] Snackbar 加载时出进度`);
  eq(snackLoad.container, t.inverseSurface, `[${tag}] Snackbar 底色 100% 不透明`);

  // ── F09 / GridTextField §5.4 ──
  const fieldDef = resolveTextFieldStyle(t, true, false, false);
  eq(fieldDef.container, t.surface, `[${tag}] Field 默认底=surface`);
  eq(fieldDef.border, t.outlineVariant, `[${tag}] Field 默认描边=outlineVariant`);
  eq(fieldDef.borderWidth, 1, `[${tag}] Field 默认描边 1dp`);
  const fieldFocus = resolveTextFieldStyle(t, true, true, false);
  eq(fieldFocus.border, t.primary, `[${tag}] Field 聚焦描边=primary`);
  eq(fieldFocus.borderWidth, 1.5, `[${tag}] Field 聚焦 1.5dp`);
  const fieldErr = resolveTextFieldStyle(t, true, false, true);
  eq(fieldErr.border, t.error, `[${tag}] Field 错误描边=error`);
  eq(fieldErr.labelColor, t.error, `[${tag}] Field 错误标签=error`);
  const fieldDis = resolveTextFieldStyle(t, false, true, false);
  eq(fieldDis.container, t.disabledBg, `[${tag}] Field 禁用底=disabledBg`);
  eq(fieldDis.content, t.textDisabled, `[${tag}] Field 禁用字=textDisabled`);
  eq(fieldDis.border, t.outlineVariant, `[${tag}] Field 禁用无聚焦态`);

  // ── F09 / GridTopBanner §3.6 ──
  const banner = resolveTopBannerStyle(t, false, false);
  eq(banner.container, t.surface2, `[${tag}] Banner 底=surface2`);
  eq(banner.textColor, t.onSurface, `[${tag}] Banner 常规字=onSurface`);
  eq(banner.height, TOP_BANNER_HEIGHT, `[${tag}] Banner 标准高`);
  const bannerEm = resolveTopBannerStyle(t, true, false);
  eq(bannerEm.textColor, t.stateAttention, `[${tag}] Banner emphasis=stateAttention`);
  const bannerCompact = resolveTopBannerStyle(t, false, true);
  eq(bannerCompact.height, TOP_BANNER_COMPACT_HEIGHT, `[${tag}] Banner compact=32`);
}

// ── desaturate 算法对照（原版 GridCard.desaturate 同式）──
// #FF0000, amount=0.5 → l=0.299, r=1+(0.299-1)*0.5≈0.6495→0xA6, g=b=0+(0.299)*0.5≈0.1495→0x26
eq(desaturate('#FF0000', 0.5), '#a62626', 'desaturate(#FF0000,0.5)=#a62626');
// amount=0 → 不变
eq(desaturate('#112369', 0), '#112369', 'desaturate(amount=0) 不变');
// 非法输入原样返回
eq(desaturate('nothex', 0.5), 'nothex', 'desaturate 非法输入原样返回');

// ── F09 六个组件落地 + ArkTS 禁语法静态守卫 ──
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const componentNames = [
  'GridProgressRing', 'GridSheet', 'GridSkeleton', 'GridSnackbar', 'GridTextField', 'GridTopBanner',
];
for (const name of componentNames) {
  const rel = join(root, 'entry/src/main/ets/core/theme/components', name + '.ets');
  let text = '';
  try {
    text = readFileSync(rel, 'utf8');
  } catch (e) {
    fail++;
    fails.push(`✗ ${name}.ets 不存在`);
    continue;
  }
  pass++;
  eq(text.includes('export struct ' + name), true, `${name} 导出 struct`);
  eq(/TextField\s*\(/.test(text), false, `${name} 无 ArkUI TextField（只用 TextInput）`);
  eq(text.includes('Object.assign'), false, `${name} 无 Object.assign`);
  eq(/Record\s*</.test(text), false, `${name} 无动态 Record`);
  const at = text.indexOf('build()');
  const buildBody = at >= 0 ? text.substring(at, text.indexOf('\n  }', at)) : '';
  eq(/\bconst\s+/.test(buildBody), false, `${name} build() 内无 const`);
}

// 六个状态函数都要真实存在（防止只加 .ets 不加纯逻辑）
for (const fn of [
  'resolveRingStyle', 'resolveSheetMetaStyle', 'resolveSkeletonStyle',
  'resolveSnackbarStyle', 'resolveTextFieldStyle', 'resolveTopBannerStyle',
]) {
  const styleSrc = readFileSync(join(root, 'entry/src/main/ets/core/theme/components/gridStyle.ts'), 'utf8');
  eq(styleSrc.includes('export function ' + fn), true, fn + ' 已导出');
}

if (fail > 0) {
  console.error(`\n❌ Grid 组件状态矩阵测试失败：pass=${pass} fail=${fail}`);
  for (const f of fails) {
    console.error(f);
  }
  process.exit(1);
} else {
  console.log(`\n✅ ALL PASS · Grid 组件状态矩阵 pass=${pass} fail=${fail}`);
}
