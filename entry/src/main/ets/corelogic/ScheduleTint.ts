/**
 * 课表调休 tint：1:1 照搬 Android
 * `features/schedule/.../course/ScheduleItemColor.kt` + `CourseScheduleCalendar.kt` 的调休变体。
 *
 * ## 为什么要有它（源码注释的忠实转述）
 * 学校调休时某天的意义和平时不一样，光靠列头角标（放假 / 按周X）容易看漏：
 * - **放假**那天：课表上原本有课，但**不上**。直接把课藏掉会让人以为「本来就没课」，
 *   所以**照常显示，只是换成灰调** —— 一眼就是「不作数」。
 * - **补课**那天：装的是**别的星期几**的课（10/10 周六按周四上课）。座位、老师、进度
 *   都跟标注的那天对不上，用主题第三色标出来，与提示条呼应。
 *
 * ⚠️ 色调只影响**观感**，不改变数据。
 * ⚠️ 靠拢程度刻意给得不低（源码注释原话：「淡一点就看不出来了，那这个功能就白做」）。
 *
 * blend 口径（Kotlin `ScheduleItemColor.tinted` 内私有 blend）：
 *   out = from*(1-ratio) + to*ratio，**保留 from 的 alpha**。
 * 即「朝 to 靠拢 ratio」。用本仓 mixHex(c1,c2,r)=c1*r+c2*(1-r) 表达：
 *   out = mixHex(to, from, ratio)（to 占 ratio）。
 * 本端口径：fill → container；ink/mark → onContainer。
 */

import type { CourseColors, CourseColorFamily } from '../core/theme/CoursePalette.ts';
import { courseColorsOf } from '../core/theme/CoursePalette.ts';
import type { PaletteName } from '../core/theme/GridTokens.ts';
import { mixHex, withAlpha } from '../core/theme/colorUtil.ts';
import { gridTokens, getPaletteName } from '../core/theme/GridTokens.ts';
import { fillAlphaOf } from './CourseColorLogic.ts';

/** 调休色调档（源码 CourseScheduleCalendar.kt:419-420 私有常量）。 */
export const HOLIDAY_TINT: number = 0.85;
export const MAKEUP_TINT: number = 0.6;

/** 一列的调休状态：平常 / 放假 / 补课。 */
export type ScheduleTint = 'normal' | 'holiday' | 'makeup';

/**
 * 课块配色 = 按族+色号取到的课程色 + 调休变体（S01 全量移植）。
 *
 * ⚠️ 2026-10-31 曾改成「恒 secondaryContainer 统色」对齐当时原版默认观感。
 * 2026-11-27 全量移植 Android 五族（S01）：族决定课程色表——
 * legacy（默认）12 支同值（固定色，不随 palette，保住默认观感统一）；
 * classic/morandi/brand 按色号取 12 色；auto 按 palette 解析。
 * 色号由调用方给（课名哈希 or 单课覆盖），本文件只查表 + 调休混合。
 *
 * @param family 课程配色族（默认 legacy）
 * @param courseIndex 课程色号 0..11
 */
export function tintedScheduleColors(isDark: boolean, tint: ScheduleTint,
  paletteName: string = 'brand', family: CourseColorFamily = 'legacy',
  courseIndex: number = 0): CourseColors {
  const pName: PaletteName = getPaletteName(paletteName) as PaletteName;
  const base: CourseColors = courseColorsOf(family, courseIndex, isDark, pName);
  if (tint === 'normal') {
    return base;
  }
  const t = gridTokens(isDark, pName);
  let ratio: number;
  let container: string;
  let onContainer: string;
  if (tint === 'holiday') {
    ratio = HOLIDAY_TINT;
    // 纸墨（2027-01-02）：holiday 去饱和朝 `surface2` 靠 —— 原 `surfaceVariant` 已折叠成
    // `surface2`（逐值相同），改叫真名，避免以后又有人把别名当独立语义去用。
    container = t.surface2;
    onContainer = t.onSurfaceVariant;
  } else {
    ratio = MAKEUP_TINT;
    container = t.tertiaryContainer;
    onContainer = t.onTertiaryContainer;
  }
  return {
    fill: mixHex(container, base.fill, ratio),
    ink: mixHex(onContainer, base.ink, ratio),
    mark: mixHex(onContainer, base.mark, ratio),
  };
}

/**
 * S06：课块最终配色 = 调休 tint 之后再给**块底**叠深浅档透明度。
 *
 * 顺序必须与 Android `CourseScheduleItem.kt:52` 一致：
 *   `fillAlpha = fillAlphaOf(item.title)`；`containerColor.copy(alpha = fillAlpha)`，
 *   contentColor / stripeColor 一律不动。
 * 因此这里只调一次 `tintedScheduleColors()`（不重复 tint，不写第二份哈希），
 * 把 8 位 alpha 只拼到 `fill` 上；`ink`/`mark` 原样透传（仍是不透明 #RRGGBB）。
 *
 * ⚠️ alpha 取 **title**（与 Android 同口径），与取色用的 courseIndex/单课覆盖解耦：
 *    单课改色只换色相，深浅仍由课名哈希高位决定，同课重进不闪。
 * ⚠️ 空标题（占位块 b.course===null）不做深浅：alpha=1.0，避免空白网格被打斑。
 *
 * @param courseIndex 课程色号 0..11（由族/单课覆盖决定，见调用方 blockColors）
 * @param title 课名（深浅档的唯一输入，空串表示占位块）
 */
export function shadedScheduleColors(isDark: boolean, tint: ScheduleTint,
  paletteName: string, family: CourseColorFamily, courseIndex: number,
  title: string): CourseColors {
  const tinted: CourseColors = tintedScheduleColors(isDark, tint, paletteName, family, courseIndex);
  if (title.length === 0) {
    return tinted;
  }
  return {
    fill: withAlpha(tinted.fill, fillAlphaOf(title)),
    ink: tinted.ink,
    mark: tinted.mark,
  };
}

/**
 * 纸墨重设计（2026-12-18）：课块底「柔化 45%」——把课程 fill 朝 `surface` 混 45%
 * （= 45% 课程色 + 55% 面白），降低饱和、保留色相；`ink` / `mark` 原样不动
 * （左竖条与课名仍用课程墨色，颜色继续标记课程身份）。
 *
 * 入参 fill 可能是 8 位 `#AARRGGBB`（`shadedScheduleColors` 已叠深浅档）：
 * 拆出 alpha 字节，只混 RGB，再把 alpha 拼回去（不丢深浅档）。
 * ⚠️ `mixHex` 只吃 7 位 `#RRGGBB`，不能直接喂 8 位。
 */
export function softenFill(colors: CourseColors, surface: string): CourseColors {
  const f: string = colors.fill;
  if (f.length === 9) {
    const a: string = f.substring(1, 3);
    const rgb: string = '#' + f.substring(3);
    return { fill: '#' + a + mixHex(rgb, surface, 0.45).substring(1), ink: colors.ink, mark: colors.mark };
  }
  return { fill: mixHex(f, surface, 0.45), ink: colors.ink, mark: colors.mark };
}
