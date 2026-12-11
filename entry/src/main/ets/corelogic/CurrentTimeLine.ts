/**
 * 「当前时间线」纯逻辑（S05-c）：把当前时刻折算成 13 节网格里的纵向位置。
 *
 * 对标 Android `course/CourseScheduleCalendar.kt:147-176` 的 `topWeight` 逐节累加：
 * ```
 *   now > start ⇒ (now >= end ? +1 : +(now - start) / (end - start))
 * ```
 * 与 Kotlin `isBefore` **严格同口径**：`now === start` 不加分（第 6 节刚开始时
 * 线仍压在第 5/6 节边界上，不会先跳一格）。
 *
 * ⚠️ 本模块零 `@kit`、零系统时间：`now` 必须由调用方显式传入（timeutil 铁律 0.8），
 * 否则函数不可测、且会在缓存/测试里悄悄读真实时间。
 * ⚠️ 返回 `null` = **不画线**，调用方不许用 0 或猜测值补位（N-9 不伪造位置）。
 */

import type { TimeTable } from './timeutil.ts';

/** 线粗（vp）。**不参与布局**：它从偏移里减半，让线压在节次边界上。 */
export const LINE_THICK_VP: number = 2;

/** Date → 当天分钟数（0..1439）。读的是**本地**时分（课表作息是本地时间）。 */
export function minutesOfDayOf(d: Date): number {
  return d.getHours() * 60 + d.getMinutes();
}

/**
 * 当前时刻在 13 节网格里的相对位置（单位 = 节）。
 *
 * 返回 `null` 的三种情形：
 *  ① `weight <= 0` —— 早于（或正好等于）第一节开始（与 Android `topWeight == 0` 同口径）；
 *  ② `weight >= table.length` —— 晚于（或正好等于）最后一节结束
 *     （Android 用 `!=`，这里用 `>=`：用户自定义作息可能存在重叠表，
 *      `!=` 会算出 `weight > 13` 并画出界外线，`>=` 只会「不画」）；
 *  ③ `table.length === 0` 或 `nowMinutes ∉ [0, 1440)` —— 空表/非法输入，不编位置。
 *
 * @param table 当前作息（调用方传 `this.table`，不要传 FALLBACK，否则改作息不生效）
 * @param nowMinutes 当天分钟数（0..1439）
 */
export function lineWeight(table: TimeTable, nowMinutes: number): number | null {
  if (table.length === 0) {
    return null;
  }
  if (nowMinutes < 0 || nowMinutes >= 1440) {
    return null;
  }
  let weight: number = 0;
  for (let i = 0; i < table.length; i++) {
    const start: number = table[i].startMinutes;
    const end: number = table[i].endMinutes;
    if (nowMinutes > start) {
      if (nowMinutes >= end) {
        weight += 1;
      } else {
        weight += (nowMinutes - start) / (end - start);
      }
    }
  }
  if (weight <= 0) {
    return null;
  }
  if (weight >= table.length) {
    return null;
  }
  return weight;
}

/**
 * `weight`（节）× `CELL_H` − 线粗/2 ⇒ 线顶的 vp 偏移。
 *
 * 减半个线粗是为了让线**压在**节次边界上（不是骑在边界上方多出 2vp），
 * 否则 12:50 那条线会比时间列「5 / 11:35」这一行整体高 2vp（C2 目测就能看出来）。
 */
export function lineTopVp(weight: number, cellHVp: number): number {
  return weight * cellHVp - LINE_THICK_VP / 2;
}
