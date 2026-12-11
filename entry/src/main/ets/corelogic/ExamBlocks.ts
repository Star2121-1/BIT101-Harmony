/**
 * 考试色块纯逻辑（S05-d）：考试行 → 本周色块规格 → 每列的槽位序列。
 *
 * 为什么**不并进 `buildColumn`**：`buildColumn` 是「节次槽位分配器」，
 * 塞考试进去要重写冲突/跨节逻辑（N-6，2026-09-29 事故的同一段路）。
 * 这里用**覆盖层序列法**：`ExamBlocks` 产出「pad/exam 连续槽位」，
 * 页面把它铺在课块 Column **之上**，`buildColumn` 零改动（INV-4）。
 *
 * 解析**全部复用**既有能力，不新写一套（d-1 / N-7）：
 * - 日期：`NotifyAdapter.examDateOf(KSSJMS, KSRQ)`
 * - 时刻：`NotifyAdapter.examTimeOfMinutes(KSSJMS)`
 * - 节次：`StudySpotLogic.sectionFor(table, minutes)`（1-based）
 *
 * ⚠️ 本模块零 `@kit`：Node 可直接 import 断言。
 * ⚠️ 解析不出 ⇒ **不画**并计数（d-3），绝不「默认塞到第 1 节」。
 */

import type { ExamRow } from '../core/model/SchoolModels.ts';
import type { TimeTable } from './timeutil.ts';
import { dayOfWeekMon1 } from './timeutil.ts';
import { examDateOf, examTimeOfMinutes } from './NotifyAdapter.ts';
import { sectionFor } from './StudySpotLogic.ts';
import { DAY_LABEL } from './VisibleDays.ts';

/** 考试块标题前缀（对齐 Android `title = "(考试)\n名称"`；不加角标 = Q6）。 */
const EXAM_TITLE_PREFIX: string = '（考试）';

/** 一个可上屏的考试块（本显示周内、节次可定）。 */
export interface ExamBlockSpec {
  /** '（考试）' + KCM —— 前缀区分课程块，不加角标（Q6） */
  title: string;
  /** JASMC，可空 */
  room: string;
  /** 考试日期（epoch day） */
  epochDay: number;
  /** 1..7，**由日期算**（dayOfWeekMon1），不由列索引算 */
  dow: number;
  /** 1-based */
  beginSection: number;
  /** 1-based（>= beginSection） */
  endSection: number;
  beginMinutes: number;
  endMinutes: number;
}

/** 本周考试的规划结果（块 + 三种「没画出来」的计数，都必须能上屏或可查）。 */
export interface ExamPlan {
  /** 仅「本显示周」内、可定节次的考试（按 epochDay / beginSection 升序） */
  blocks: ExamBlockSpec[];
  /** 本周内、时刻或节次解析不出 ⇒ 不画（d-3），只计数 */
  unparsed: number;
  /** 本周内、与前一场时段重叠被丢弃（同列保前一场） */
  overlap: number;
  /** 日期都解析不出（无法判断属哪一周）⇒ 不计入 unparsed 提示，只记日志 */
  undated: number;
}

/** 空规划（开关关 / 开学日未知 / 无考试）。 */
function emptyPlan(): ExamPlan {
  return { blocks: [], unparsed: 0, overlap: 0, undated: 0 };
}

/**
 * 考试行 → 本周块。步骤是确定性的（照实现走，不自由发挥）：
 *
 * 1. `day = examDateOf(KSSJMS, KSRQ)`；`null` ⇒ `undated++`，跳过。
 * 2. `offset = day − weekStartEpochDay`；`offset < 0 || offset > 6` ⇒ 跳过（**跨周不画**，d-2）。
 * 3. `dow = dayOfWeekMon1(day)`（与 `offset + 1` 必等；**以前者为准**）。
 * 4. `t = examTimeOfMinutes(KSSJMS)`；`null` ⇒ `unparsed++`，跳过（**不猜时刻**）。
 * 5. `beginSection = sectionFor(table, t.begin)`；`null` ⇒ `unparsed++`。
 *    `endSection = sectionFor(table, t.end − 1)`；`null` ⇒ `unparsed++`。
 *    （`− 1` 是为了「结束时刻正好压在节次边界」时归到刚结束那一节：
 *     12:20 结束 → 第 5 节，而不是第 6 节。）
 *    `endSection < beginSection` ⇒ 取 `beginSection`（半节考试塞进一节；不丢、不猜）。
 * 6. 同 `dow` 内按 `beginSection` 升序后**去重叠**：`beginSection <= prevEnd` ⇒
 *    `overlap++`，丢弃后一场（保先开始的），**不静默堆叠**（INV-4）。
 *
 * @param weekStartEpochDay 「本显示周」周一的 epoch day；`< 0`（开学日未知）⇒ 只统计 undated
 * @param table 当前作息（决定节次折算）
 */
export function planExamBlocks(exams: ExamRow[], weekStartEpochDay: number,
  table: TimeTable): ExamPlan {
  const plan: ExamPlan = emptyPlan();
  if (weekStartEpochDay < 0) {
    // 开学日未知 ⇒ 无法判断属于哪一周；只统计「日期都解析不出」的场次，不画任何块
    for (let i = 0; i < exams.length; i++) {
      if (examDateOf(exams[i].KSSJMS, exams[i].KSRQ) === null) {
        plan.undated++;
      }
    }
    return plan;
  }

  const candidates: ExamBlockSpec[] = [];
  for (let i = 0; i < exams.length; i++) {
    const e: ExamRow = exams[i];
    const day: number | null = examDateOf(e.KSSJMS, e.KSRQ);
    if (day === null) {
      plan.undated++;
      continue;
    }
    const offset: number = day - weekStartEpochDay;
    if (offset < 0 || offset > 6) {
      continue; // d-2：跨周不画
    }
    const t: { begin: number; end: number } | null = examTimeOfMinutes(e.KSSJMS);
    if (t === null) {
      plan.unparsed++;
      continue;
    }
    const beginSection: number | null = sectionFor(table, t.begin);
    if (beginSection === null) {
      plan.unparsed++;
      continue;
    }
    const endRaw: number | null = sectionFor(table, t.end - 1);
    if (endRaw === null) {
      plan.unparsed++;
      continue;
    }
    const endSection: number = endRaw < beginSection ? beginSection : endRaw;
    candidates.push({
      title: EXAM_TITLE_PREFIX + e.KCM,
      room: e.JASMC,
      epochDay: day,
      dow: dayOfWeekMon1(day),
      beginSection: beginSection,
      endSection: endSection,
      beginMinutes: t.begin,
      endMinutes: t.end
    });
  }

  // 排序：日期升序（列内自然是 beginSection 升序）——去重叠与上屏顺序都依赖它
  candidates.sort((a: ExamBlockSpec, b: ExamBlockSpec) => {
    if (a.epochDay !== b.epochDay) {
      return a.epochDay - b.epochDay;
    }
    return a.beginSection - b.beginSection;
  });

  // 去重叠：同 dow 内保「先开始的」，后一场丢弃并计数（不静默堆叠）
  const lastEndByDow: number[] = [0, 0, 0, 0, 0, 0, 0, 0]; // 索引 = dow（1..7），0 号不用
  for (let i = 0; i < candidates.length; i++) {
    const c: ExamBlockSpec = candidates[i];
    const prevEnd: number = lastEndByDow[c.dow];
    if (c.beginSection <= prevEnd) {
      plan.overlap++;
      continue;
    }
    lastEndByDow[c.dow] = c.endSection;
    plan.blocks.push(c);
  }
  return plan;
}

/** 覆盖层的一个槽位：一段空白（pad）或一个考试块（exam）。 */
export interface ExamSlot {
  /** 'pad' | 'exam' */
  kind: string;
  /** 占几节 */
  span: number;
  /** kind === 'pad' 时为 null */
  exam: ExamBlockSpec | null;
}

/** 合并相邻 pad（少节点、仍保持连续序列）。 */
function pushPad(slots: ExamSlot[], span: number): void {
  if (span <= 0) {
    return;
  }
  const last: ExamSlot | null = slots.length === 0 ? null : slots[slots.length - 1];
  if (last !== null && last.kind === 'pad') {
    last.span += span;
    return;
  }
  slots.push({ kind: 'pad', span: span, exam: null });
}

/**
 * 某一列的槽位序列（**连续**：若干 pad + exam + pad …）。
 *
 * ⚠️ `span` 总和恒 = `totalSections`（= 13）：少一节网格就塌一行，多一节就撑出界。
 * ⚠️ 只取 `dow` 命中的块（块的 dow 由日期算，与列身份同口径 = INV-5）。
 */
export function examSlotsOf(blocks: ExamBlockSpec[], dow: number,
  totalSections: number): ExamSlot[] {
  const slots: ExamSlot[] = [];
  if (totalSections <= 0) {
    return slots;
  }
  let cursor: number = 1;
  for (let i = 0; i < blocks.length; i++) {
    const b: ExamBlockSpec = blocks[i];
    if (b.dow !== dow) {
      continue;
    }
    const begin: number = b.beginSection < cursor ? cursor : b.beginSection;
    const end: number = b.endSection > totalSections ? totalSections : b.endSection;
    if (end < begin) {
      continue;
    }
    pushPad(slots, begin - cursor);
    slots.push({ kind: 'exam', span: end - begin + 1, exam: b });
    cursor = end + 1;
  }
  pushPad(slots, totalSections - cursor + 1);
  return slots;
}

/** 「有 N 场考试时间未能识别」提示；`n <= 0` → `''`（调用方不渲染）。 */
export function examUnparsedNote(n: number): string {
  if (n <= 0) {
    return '';
  }
  return '有 ' + n + ' 场考试时间未能识别，请在「考试」页查看';
}

/**
 * 「本周考试落在被隐藏的周末列」提示；`n <= 0` 或 `dows` 为空 → `''`。
 * 例：`'本周六有 1 场考试，该列已按你的设置隐藏（「考试」页仍完整）'`
 *
 * 定案（拍板第 3 项）：**不强制显示该列**（强制规则只给「有补课」，
 * 避免列集合随异步加载的考试数据变化），但**必须上屏提示**，且指明「考试」页仍完整。
 */
export function hiddenExamNote(n: number, dows: number[]): string {
  if (n <= 0 || dows.length === 0) {
    return '';
  }
  const labels: string[] = [];
  for (let i = 0; i < dows.length; i++) {
    const dow: number = dows[i];
    if (dow < 1 || dow > 7) {
      continue;
    }
    labels.push('周' + DAY_LABEL[dow - 1]);
  }
  if (labels.length === 0) {
    return '';
  }
  // '本' + '周六' ⇒ '本周六…'；多列 ⇒ '本周六、周日…'
  return '本' + labels.join('、') + '有 ' + n +
    ' 场考试，该列已按你的设置隐藏（「考试」页仍完整）';
}
