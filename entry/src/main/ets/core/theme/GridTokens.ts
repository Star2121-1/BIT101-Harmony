/**
 * 《一格 GRID · 纸墨》设计 token 层 · 鸿蒙 ArkTS 版
 * =========================================================
 * 2026-12-18 UI 重设计（方案「C 为骨 + A/B 克制」，见
 * `ui-review/redesign/compare.html`）：
 *
 * **一张纸 × 三种墨**——
 * 1. 纸 / 面 / 线 / 文字 / 语义色：三套 palette **共用同一张中性表**
 *    （`NEUTRAL_LIGHT` / `NEUTRAL_DARK` + `SEMANTIC_LIGHT` / `SEMANTIC_DARK`）；
 * 2. 只有「强调色」随 palette 变（`ACCENTS`：brand 北理蓝 / classic 朱 / warm 松绿）；
 *    存储键值 `brand / classic / warm` 与默认 `brand` 是发布后冻结的数据契约，不动；
 * 3. `surfaceElevated` 不再是 `mix(primary, surface, 8.24%)` 的「第三张脸」，
 *    直接等于 `surface`（底栏 = 白面 + 1vp 细线）。
 *
 * ⚠️ 与 Android 原版（`features/theme/GridTokens.kt`）**有意偏离**：
 *    原版是「三张 palette 各 30 字段」的彩色皮肤，本版收敛为「纸墨 + 一个强调色」。
 *    `tools/test-gridtokens.mjs` 的基线已同步改写为下表，不再逐值对照 Android。
 *
 * 取用入口只有 `gridTokens(isDark, paletteName)`——禁止各页面另立第二份色值。
 * 深浅与 palette 都由调用方传入（来自 `@StorageLink('ui_dark')` / `@StorageLink('ui_palette')`，
 * 持久化与收敛在 `data/ThemeStore.ts`）。
 *
 * 关于 ArkTS 严格性：本文件不引入 `any` / `unknown` / `as const`，
 * 纯 `interface` + 常量对象 + 函数，可被 `.ets` 页面直接 import。
 */

import { courseColors } from './CoursePalette.ts';
import type { CourseColors } from './CoursePalette.ts';

/** 数字排版档（§8.7：字阶自带 tabular 等宽，不是可选工具类）。 */
export interface NumericStyle {
  /** 字号（vp）。 */
  fontSize: number;
  /** 行高（vp）。 */
  lineHeight: number;
  /** 字重（400/600/700，对应 Regular/SemiBold/Bold）。 */
  fontWeight: number;
  /** ArkUI `.fontFeature('tnum')` 用的特性串——等宽数字，防位数抖动（9:58 → 10:02 跳宽）。 */
  fontFeature: string;
}

/**
 * 一套《一格 GRID · 纸墨》语义 token（明暗两档共用同一份字段名与语义；
 * 值由 `gridTokens(isDark, paletteName)` 组装派发）。
 */
export interface GridTokens {
  // ── 语义色（跨 palette 共享）──
  /** Success 主色（--success）。 */
  success: string;
  /** Success 容器底。 */
  successContainer: string;
  /** Success 容器上的文字。 */
  onSuccessContainer: string;

  /**
   * Accent 银杏金（亮 `#E8A317` / 暗 `#F2BE55`）：**仅作填充**；
   * 文字与 <24px 图标一律用 [accentText]（原版 §0 红线）。
   */
  accent: string;
  /** Accent 上的文字/图标安全档（土金 `#8A5A1E` / 暗 `#F2BE55`）。 */
  accentText: string;
  /** Accent 容器底。 */
  accentContainer: string;
  /** Accent 容器上的文字。 */
  onAccentContainer: string;

  /** Info 容器底（信息提示条）。 */
  infoContainer: string;
  /** Info 容器上的文字。 */
  onInfoContainer: string;

  // ── 状态语义层（§8.8：颜色 + 非颜色线索，attention 档强制额外线索）──
  /** 倒计时 >30min｜流量 ≤90%｜借阅 >3 天。 */
  stateCalm: string;
  /** 倒计时 ≤30min｜流量 >90%｜**必须**配「即将开始」Chip/图标/「已用 N%」文案。 */
  stateAttention: string;
  /** 倒计时 ≤10min｜流量 >100%｜借阅 ≤3 天（含逾期）。 */
  stateUrgent: string;

  // ── error 族 ──
  error: string;
  onError: string;
  errorContainer: string;
  onErrorContainer: string;

  // ── 强调色（随 palette：brand 北理蓝 / classic 朱 / warm 松绿）──
  /** 强调色：主按钮、主 FAB、选中态、下一班/此刻等「唯一主色预算」。 */
  primary: string;
  /** 强调色上的文字（填充按钮白字）。 */
  onPrimary: string;
  /** 强调色容器底（选中底 / 唯一 hero 块）。 */
  primaryContainer: string;
  /** 强调色容器上的文字。 */
  onPrimaryContainer: string;
  /** 面（卡片/面板底）。亮=纯白 `#FFFFFF`，暗=`#1E1C19`。 */
  surface: string;
  /** 旧「抬升面」字段：纸墨方案下 = `surface`（底栏不再随主色漂，靠 1vp 细线分界）。 */
  surfaceElevated: string;
  /** 面之上的正文（墨）。 */
  onSurface: string;
  /** 面之上的次要文字（次墨）。 */
  onSurfaceVariant: string;
  /** 面色（次级分割、放假列底）。= `surface2`。 */
  surfaceVariant: string;
  /** 页面底（纸）。亮=`#F5F2EC`，暗=`#171614`。 */
  background: string;
  /** 页面底之上的正文（与 onSurface 同值）。 */
  onBackground: string;
  /** 描边（控件轮廓）。 */
  outline: string;
  /** 描边变体（1vp 细线 / 发丝线）。 */
  outlineVariant: string;
  /** 次级色：并入中性墨（旧青绿/蓝灰第二强调色已取消）。 */
  secondary: string;
  /** 次级色上的文字。 */
  onSecondary: string;
  /** 次级容器底：= `surface2`（旧「薄荷/蓝灰卡」全部退成中性浅面）。 */
  secondaryContainer: string;
  /** 次级容器上的文字：= `onSurface`。 */
  onSecondaryContainer: string;
  /** 第三色：并入提醒土金（调休/补课 tint 目标）。 */
  tertiary: string;
  /** 第三色上的文字。 */
  onTertiary: string;
  /** 第三色容器底（调课横幅）。 */
  tertiaryContainer: string;
  /** 第三色容器上的文字。 */
  onTertiaryContainer: string;
  /** 反色面（Snackbar 底）：亮=墨底纸字，暗=纸底墨字。 */
  inverseSurface: string;
  /** 反色面上的文字/图标（Snackbar 前景）。 */
  inverseOnSurface: string;

  // ── 面色族 + 文字档 + 按压档 ──
  /** 次级面（Chip 未选底、提示条底、选中底）。 */
  surface2: string;
  /** 三级面（分割线、空态图标底、热度条底）。 */
  surface3: string;
  /** 禁用态容器底（禁用不得仅靠颜色，须同时换容器底）。 */
  disabledBg: string;
  /** 骨架屏底色。 */
  skeleton: string;
  /** 三级可读（占位符 / 弱读数 / 组标题 / 缺值「—」/ 已发车分钟）。 */
  textPlaceholder: string;
  /** 仅禁用控件文字/图标。 */
  textDisabled: string;
  /** 按压 80ms 过渡档（填充按钮按下过渡目标）。 */
  pressed: string;
  /** 按压保持档（填充按钮按住不放的底色）。 */
  pressedHeld: string;

  // ── 数字排版档（§8.7）──
  /** num-lg：44/52/700（hero 大数字，如下一班时刻 / 倒计时分钟）。 */
  numLg: NumericStyle;
  /** num-md：28/36/700（余额 / 流量 / 空教室数）。 */
  numMd: NumericStyle;
  /** num-sm：15/22/600（时刻表分钟 / 时间线时刻 `08:00` / 倒计时分段）。 */
  numSm: NumericStyle;
}

/**
 * palette 名 = Android `AppPalette.value`（`name.lowercase()`），**冻结契约**。
 * 展示名（设置页「强调色」）：Brand = 北理蓝（默认）/ Classic = 朱 / Warm = 松绿。
 */
export type PaletteName = 'classic' | 'warm' | 'brand';

/** 默认 palette：**Brand**（对齐 BIT101-S 1.12.0 `SettingDataStore.SETTING_APP_PALETTE` = "brand"）。 */
export const DEFAULT_PALETTE: PaletteName = 'brand';

/** 全部 palette（UI 展示序：Brand 在前）。 */
export const ALL_PALETTES: PaletteName[] = ['brand', 'classic', 'warm'];

// ── 数字排版档（跨 palette 共享）──

const NUM_LG: NumericStyle = { fontSize: 44, lineHeight: 52, fontWeight: 700, fontFeature: 'tnum' };
const NUM_MD: NumericStyle = { fontSize: 28, lineHeight: 36, fontWeight: 700, fontFeature: 'tnum' };
const NUM_SM: NumericStyle = { fontSize: 15, lineHeight: 22, fontWeight: 600, fontFeature: 'tnum' };

// ── 第一层：中性表（纸 / 面 / 线 / 墨，三套 palette 共用）──

/** 中性表字段（明暗各一档）。 */
interface NeutralScheme {
  background: string;
  surface: string;
  surfaceVariant: string;
  surface2: string;
  surface3: string;
  onSurface: string;
  onBackground: string;
  onSurfaceVariant: string;
  outline: string;
  outlineVariant: string;
  disabledBg: string;
  skeleton: string;
  textPlaceholder: string;
  textDisabled: string;
  inverseSurface: string;
  inverseOnSurface: string;
}

/** 纸墨 · 亮色：暖纸 `#F5F2EC` + 白面 + 墨 `#1F1D1A` + 1vp 细线 `#E0DBD1`。 */
const NEUTRAL_LIGHT: NeutralScheme = {
  background: '#F5F2EC',
  surface: '#FFFFFF',
  surfaceVariant: '#EDEAE3',
  surface2: '#EDEAE3',
  surface3: '#E5E1D8',
  onSurface: '#1F1D1A',
  onBackground: '#1F1D1A',
  onSurfaceVariant: '#57534C',
  outline: '#B5AEA2',
  outlineVariant: '#E0DBD1',
  disabledBg: '#E8E4DC',
  skeleton: '#EDEAE3',
  textPlaceholder: '#6E6960',
  textDisabled: '#9A948A',
  inverseSurface: '#2A2723',
  inverseOnSurface: '#F5F2EC',
};

/** 纸墨 · 暗色：石墨纸 `#171614` + 面 `#1E1C19` + 纸墨字 `#ECE7DD` + 细线 `#322F2A`。 */
const NEUTRAL_DARK: NeutralScheme = {
  background: '#171614',
  surface: '#1E1C19',
  surfaceVariant: '#26231F',
  surface2: '#26231F',
  surface3: '#2D2A25',
  onSurface: '#ECE7DD',
  onBackground: '#ECE7DD',
  onSurfaceVariant: '#B6AFA4',
  outline: '#6B655C',
  outlineVariant: '#322F2A',
  disabledBg: '#2A2723',
  skeleton: '#26231F',
  textPlaceholder: '#948D82',
  textDisabled: '#6F6A62',
  inverseSurface: '#E8E2D8',
  inverseOnSurface: '#1F1D1A',
};

// ── 第二层：语义色（跨 palette 共享）──

/** 语义色字段（明暗各一档）。 */
interface SemanticScheme {
  success: string;
  successContainer: string;
  onSuccessContainer: string;
  accent: string;
  accentText: string;
  accentContainer: string;
  onAccentContainer: string;
  infoContainer: string;
  onInfoContainer: string;
  stateCalm: string;
  stateAttention: string;
  stateUrgent: string;
  error: string;
  onError: string;
  errorContainer: string;
  onErrorContainer: string;
  secondary: string;
  onSecondary: string;
  secondaryContainer: string;
  onSecondaryContainer: string;
  tertiary: string;
  onTertiary: string;
  tertiaryContainer: string;
  onTertiaryContainer: string;
}

const SEMANTIC_LIGHT: SemanticScheme = {
  success: '#2F7D5A',
  successContainer: '#DFEAE2',
  onSuccessContainer: '#1F4B37',

  accent: '#E8A317',
  accentText: '#8A5A1E',
  accentContainer: '#F3E9D6',
  onAccentContainer: '#6A4410',

  infoContainer: '#E3E9ED',
  onInfoContainer: '#1F3A4C',

  stateCalm: '#1F1D1A',
  stateAttention: '#8A5A1E',
  stateUrgent: '#B3261E',

  error: '#B3261E',
  onError: '#FFFFFF',
  errorContainer: '#F7E4DE',
  onErrorContainer: '#7C2110',

  // 旧的第二强调色（青绿/蓝灰）取消：并入中性墨与浅面
  secondary: '#57534C',
  onSecondary: '#FFFFFF',
  secondaryContainer: '#EDEAE3',
  onSecondaryContainer: '#1F1D1A',

  // 第三色并入提醒土金（调休/补课 tint 用更饱和一点的琥珀底，与中性放假灰拉开）
  tertiary: '#8A5A1E',
  onTertiary: '#FFFFFF',
  tertiaryContainer: '#F7E6C4',
  onTertiaryContainer: '#6A4410',
};

const SEMANTIC_DARK: SemanticScheme = {
  success: '#7FDCB4',
  successContainer: '#17382A',
  onSuccessContainer: '#A9E2C6',

  accent: '#F2BE55',
  accentText: '#F2BE55',
  accentContainer: '#3A2E12',
  onAccentContainer: '#F2BE55',

  infoContainer: '#24343F',
  onInfoContainer: '#C7D9E3',

  stateCalm: '#ECE7DD',
  stateAttention: '#D9B87A',
  stateUrgent: '#FFB3A7',

  error: '#FFB3A7',
  onError: '#5C0E0A',
  errorContainer: '#571310',
  onErrorContainer: '#FFB3A7',

  secondary: '#B6AFA4',
  onSecondary: '#1F1D1A',
  secondaryContainer: '#26231F',
  onSecondaryContainer: '#ECE7DD',

  tertiary: '#D9B87A',
  onTertiary: '#3D2A00',
  tertiaryContainer: '#3A2E12',
  onTertiaryContainer: '#F2BE55',
};

// ── 第三层：强调色（唯一随 palette 变的部分）──

/** 强调色族字段（明暗各一档）。 */
interface AccentTokens {
  primary: string;
  onPrimary: string;
  primaryContainer: string;
  onPrimaryContainer: string;
  pressed: string;
  pressedHeld: string;
}

interface AccentPair {
  light: AccentTokens;
  dark: AccentTokens;
}

/**
 * 三套「墨」：
 * - brand   北理蓝 `#1B4F9C`（默认，原 BrandColor 的主色）
 * - classic 朱 `#B82E19`
 * - warm    松绿 `#1E6B55`
 */
const ACCENTS: Record<PaletteName, AccentPair> = {
  brand: {
    light: {
      primary: '#1B4F9C',
      onPrimary: '#FFFFFF',
      primaryContainer: '#DCE7F7',
      onPrimaryContainer: '#0E2F63',
      pressed: '#173F7E',
      pressedHeld: '#123466',
    },
    dark: {
      primary: '#A8C6F5',
      onPrimary: '#10315E',
      primaryContainer: '#2A4A75',
      onPrimaryContainer: '#D6E2F5',
      pressed: '#C2D8F9',
      pressedHeld: '#D6E5FC',
    },
  },
  classic: {
    light: {
      primary: '#B82E19',
      onPrimary: '#FFFFFF',
      primaryContainer: '#F7DFD8',
      onPrimaryContainer: '#5C1B10',
      pressed: '#9E2614',
      pressedHeld: '#8A2010',
    },
    dark: {
      primary: '#FF8A6E',
      onPrimary: '#5A1408',
      primaryContainer: '#4A1F16',
      onPrimaryContainer: '#F7D9D2',
      pressed: '#FFA58E',
      pressedHeld: '#FFB8A5',
    },
  },
  warm: {
    light: {
      primary: '#1E6B55',
      onPrimary: '#FFFFFF',
      primaryContainer: '#D7EAE1',
      onPrimaryContainer: '#0F4033',
      pressed: '#175843',
      pressedHeld: '#124636',
    },
    dark: {
      primary: '#58C2A0',
      onPrimary: '#06352A',
      primaryContainer: '#164033',
      onPrimaryContainer: '#C7E6DA',
      pressed: '#7AD4B6',
      pressedHeld: '#94DFC6',
    },
  },
};

/**
 * 把任意字符串收敛成合法 palette；**脏值回落显式默认 brand**
 * （对齐 BIT101-S 1.12.0 `AppPalette.getPalette`：默认 = brand = 展示序首位）。
 *
 * 纯函数（不碰 kit）：corelogic 层（如 ScheduleTint）与 ThemeStore 共用，
 * 保证「收敛规则只有一个实现」。ThemeStore.getPalette 是它的薄封装。
 */
export function getPaletteName(value: string): PaletteName {
  if (value === 'brand' || value === 'classic' || value === 'warm') {
    return value;
  }
  return DEFAULT_PALETTE;
}

/**
 * 按 palette 名取强调色；**缺档 fail-fast**（保留 Android `paletteSchemeByName` 的语义）。
 * 脏值（如旧包遗留的未知字符串）在此炸掉，而不是静默变成别的配色。
 */
function accentByName(paletteName: PaletteName, isDark: boolean): AccentTokens {
  const pair: AccentPair | undefined = ACCENTS[paletteName];
  if (pair === undefined) {
    throw new Error(
      'GridTokens 缺档：palette=' + paletteName + '（isDark=' + (isDark ? 'dark' : 'light') +
      '）没有注册配色表——新增 palette 必须在 ACCENTS 登记；' +
      '静默回退会让「选了没效果」变幽灵 bug，故 fail-fast'
    );
  }
  return isDark ? pair.dark : pair.light;
}

// ── 第四层：组装入口 ──

/**
 * 取当前配色：中性表 + 语义表（明暗两档）+ 强调色（随 palette）+ num 三档。
 *
 * @param isDark 深浅（页面 `@StorageLink('ui_dark')`）
 * @param paletteName palette 名（页面 `@StorageLink('ui_palette')`，收敛在 ThemeStore）
 */
export function gridTokens(isDark: boolean, paletteName: PaletteName = DEFAULT_PALETTE): GridTokens {
  const n: NeutralScheme = isDark ? NEUTRAL_DARK : NEUTRAL_LIGHT;
  const s: SemanticScheme = isDark ? SEMANTIC_DARK : SEMANTIC_LIGHT;
  const a: AccentTokens = accentByName(paletteName, isDark);
  // 显式组装（不用对象展开）：ArkTS 编译器对 spread 支持有限，逐字段最稳，
  // 也保证「漏一个字段」是编译错误而不是运行期 undefined。
  return {
    // ── 语义色 ──
    success: s.success,
    successContainer: s.successContainer,
    onSuccessContainer: s.onSuccessContainer,
    accent: s.accent,
    accentText: s.accentText,
    accentContainer: s.accentContainer,
    onAccentContainer: s.onAccentContainer,
    infoContainer: s.infoContainer,
    onInfoContainer: s.onInfoContainer,
    stateCalm: s.stateCalm,
    stateAttention: s.stateAttention,
    stateUrgent: s.stateUrgent,
    error: s.error,
    onError: s.onError,
    errorContainer: s.errorContainer,
    onErrorContainer: s.onErrorContainer,

    // ── 强调色（随 palette）──
    primary: a.primary,
    onPrimary: a.onPrimary,
    primaryContainer: a.primaryContainer,
    onPrimaryContainer: a.onPrimaryContainer,
    pressed: a.pressed,
    pressedHeld: a.pressedHeld,

    // ── 中性表 ──
    surface: n.surface,
    surfaceElevated: n.surface,
    onSurface: n.onSurface,
    onSurfaceVariant: n.onSurfaceVariant,
    surfaceVariant: n.surfaceVariant,
    background: n.background,
    onBackground: n.onBackground,
    outline: n.outline,
    outlineVariant: n.outlineVariant,
    surface2: n.surface2,
    surface3: n.surface3,
    disabledBg: n.disabledBg,
    skeleton: n.skeleton,
    textPlaceholder: n.textPlaceholder,
    textDisabled: n.textDisabled,
    inverseSurface: n.inverseSurface,
    inverseOnSurface: n.inverseOnSurface,

    // ── 语义（旧第二/第三强调色并入中性/土金）──
    secondary: s.secondary,
    onSecondary: s.onSecondary,
    secondaryContainer: s.secondaryContainer,
    onSecondaryContainer: s.onSecondaryContainer,
    tertiary: s.tertiary,
    onTertiary: s.onTertiary,
    tertiaryContainer: s.tertiaryContainer,
    onTertiaryContainer: s.onTertiaryContainer,

    // ── 数字排版档（共享）──
    numLg: NUM_LG,
    numMd: NUM_MD,
    numSm: NUM_SM,
  };
}

/** 供单测遍历用：3 palette × 明暗两档（展示序 brand/classic/warm）。 */
export function allGridTokens(): GridTokens[] {
  const out: GridTokens[] = [];
  for (const name of ALL_PALETTES) {
    out.push(gridTokens(false, name));
    out.push(gridTokens(true, name));
  }
  return out;
}

/**
 * 按色号取课程色（委托 `CoursePalette`，越界按 mod 12 收拢，传 -1 也不崩）。
 * 与 Android `GridTokens.course(i)` 同一语义——这里不含哈希，哈希在 `:corelogic`。
 */
export function gridCourse(index: number, isDark: boolean): CourseColors {
  return courseColors(index, isDark);
}
