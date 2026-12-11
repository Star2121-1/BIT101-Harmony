/**
 * 课表「可见天列」纯逻辑（S05-a）：把 7 天硬编码收敛成**唯一数据源**。
 *
 * 为什么必须是一个纯函数：
 * - 页面原来在表头与网格各写一遍 `ForEach(DAY_LABELS)`（两处独立），
 *   隐藏周末后改一处漏一处 ⇒ 表头 5 列 / 网格 7 列（INV-2）。
 *   收敛成 `visibleDays()` 后，两处遍历的是**同一次调用的返回结构**。
 * - 列的**身份**是绝对星期 `dow`（1..7），**不是渲染索引**。
 *   `buildColumn(dayIndex)` 同一个参数既筛课（`c.SKXQ !== sourceDay`）又查教学调整
 *   （`dayEpochOf/planOn`），一旦 `i + 1` 与 dow 脱钩，**所有课整体错位一天且不抛错**
 *   （INV-1，本批最高风险单点）。
 *
 * ⚠️ 本模块零 `@kit`、零页面状态：Node 可直接 import 断言。
 * ⚠️ 纯函数不读系统时间、不读 Prefs：开关值与补课日由调用方显式传入。
 */

/** 全仓唯一一份「周X」单字表（页面原来的 DAY_LABELS 常量搬到这里，不再有第二份）。 */
export const DAY_LABEL: string[] = ['一', '二', '三', '四', '五', '六', '日'];

/**
 * 一列（= 一天）的身份。
 *
 * ⚠️ `dow` 是 **1..7 绝对星期**（与 `CourseRow.SKXQ`、`dayOfWeekMon1`、
 * `java.time.DayOfWeek.getValue` 同口径），**不是渲染索引**——任何地方不得与之互推。
 */
export interface DayCol {
  /** '一'..'日' */
  label: string;
  /** 1..7 绝对星期 —— 列的**唯一身份** */
  dow: number;
  /** true = 本应被开关隐藏，因「当天有补课」强制显示 */
  forced: boolean;
}

/** 该星期是否被周末开关隐藏（1..5 永不被隐藏 ⇒ 「至少留一天」由结构保证）。 */
function isHidden(dow: number, showSaturday: boolean, showSunday: boolean): boolean {
  if (dow === 6) {
    return !showSaturday;
  }
  if (dow === 7) {
    return !showSunday;
  }
  return false;
}

/**
 * 被强制显示（「本应隐藏但有补课」）的星期集合，升序。
 *
 * 与 `visibleDaysOf()` 的 `DayCol.forced` **同源**（后者直接调本函数），
 * 保证「列上真的出现了」与「提示行真的说要出现」永远是同一份判据。
 */
export function forcedDowsOf(showSaturday: boolean, showSunday: boolean,
  makeUpDows: number[]): number[] {
  const out: number[] = [];
  for (let dow = 1; dow <= 7; dow++) {
    if (!isHidden(dow, showSaturday, showSunday)) {
      continue;
    }
    if (makeUpDows.indexOf(dow) >= 0) {
      out.push(dow);
    }
  }
  return out;
}

/**
 * 可见天列（按 dow 升序，长度 1..7，**永不为空**）。
 *
 * - `hidden = (dow === 6 && !showSaturday) || (dow === 7 && !showSunday)`；
 * - 隐藏但「当天有补课」（`makeUpDows` 含该 dow）⇒ 仍然出现，且 `forced = true`；
 * - 强制显示的列**位置仍按 dow 自然序**（不插到末尾），用户不会看到列「跳位」。
 *
 * @param showSaturday 显示周六
 * @param showSunday 显示周日
 * @param makeUpDows 显示周里「有补课安排」的星期（1..7）
 */
export function visibleDaysOf(showSaturday: boolean, showSunday: boolean,
  makeUpDows: number[]): DayCol[] {
  const forced: number[] = forcedDowsOf(showSaturday, showSunday, makeUpDows);
  const out: DayCol[] = [];
  for (let dow = 1; dow <= 7; dow++) {
    const hidden: boolean = isHidden(dow, showSaturday, showSunday);
    const isForced: boolean = forced.indexOf(dow) >= 0;
    if (hidden && !isForced) {
      continue;
    }
    out.push({ label: DAY_LABEL[dow - 1], dow: dow, forced: isForced });
  }
  return out;
}

/**
 * 「今天是周末、但那列被你的设置隐藏了」的提示；不该提示时返回 `''`。
 *
 * 调用方只在 `length > 0` 时渲染（不留空行）。⚠️ 隐藏了今天**必须说出来**：
 * 用户看到 5 列找不到今天，会以为 App 崩了（A6，不许静默）。
 *
 * 规则：`!isCurrentWeek` → `''`；`todayDow ∉ [1..7]` → `''`；
 * `todayDow` 未被隐藏（工作日 / 开关开着）→ `''`。
 */
export function hiddenTodayNote(todayDow: number, isCurrentWeek: boolean,
  showSaturday: boolean, showSunday: boolean): string {
  if (!isCurrentWeek) {
    return '';
  }
  if (todayDow < 1 || todayDow > 7) {
    return '';
  }
  if (!isHidden(todayDow, showSaturday, showSunday)) {
    return '';
  }
  return '今天是周' + DAY_LABEL[todayDow - 1] + '，周末列已按你的设置隐藏';
}

/**
 * 「被强制显示的补课列」提示；空数组 → `''`。
 * 例：`'本周六有补课安排，已强制显示该列'`；多列用 `'、'` 连接。
 */
export function forcedMakeUpNote(forcedDows: number[]): string {
  const labels: string[] = [];
  for (let i = 0; i < forcedDows.length; i++) {
    const dow: number = forcedDows[i];
    if (dow < 1 || dow > 7) {
      continue;
    }
    labels.push('周' + DAY_LABEL[dow - 1]);
  }
  if (labels.length === 0) {
    return '';
  }
  // '本' + '周六' ⇒ '本周六…'；多列 ⇒ '本周六、周日…'
  return '本' + labels.join('、') + '有补课安排，已强制显示该列';
}
