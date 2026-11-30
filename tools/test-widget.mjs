/**
 * 桌面卡片数据装配（M8）：本地源 → WidgetPage[] → 可 JSON 序列化 payload。
 *
 * 卡片是独立进程，只能经 formBindingData 收 JSON（读不了 Prefs），
 * 所以「映射对不对 + 结果能不能序列化」全在这一层证伪：
 * 1. 课程周次 01 串 → [n] 串（错则卡片里一周的课全错位）；
 * 2. 非渲染行（星期越界/节次倒挂）不进卡片；
 * 3. 整条 payload 必须可 JSON.stringify（不能出现 undefined/null 键洞）；
 * 4. 无课表时课程页走「登录引导 / 空态」兜底，不崩。
 */
import {
  coursesToSchedule,
  ddlsToSchedule,
  emptySeatSnapshot,
  assembleWidgetPages,
  isSerializablePayload
} from "../entry/src/main/ets/corelogic/WidgetData.ts";
import { seatPage, actionOf, PageKind } from "../entry/src/main/ets/corelogic/WidgetLogic.ts";
import {
  sanitizeQuickReserveTaskId, KEY_CARD_RESERVE, STORAGE_OPEN_RESERVE
} from "../entry/src/main/ets/corelogic/WidgetDeepLink.ts";
import { courseColors } from "../entry/src/main/ets/core/theme/CoursePalette.ts";
import { FALLBACK_TIME_TABLE } from "../entry/src/main/ets/corelogic/TimeTableLogic.ts";
import { parseISODate } from "../entry/src/main/ets/corelogic/timeutil.ts";
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

let passed = 0;
let failed = 0;
function eq(actual, expected, name) {
  const a = JSON.stringify(actual);
  const b = JSON.stringify(expected);
  if (a === b) { passed++; return; }
  failed++;
  console.error(`FAIL: ${name}\n  actual   = ${a}\n  expected = ${b}`);
}
function ok(cond, name) {
  if (cond) passed++; else { failed++; console.error("FAIL: " + name); }
}

function courseRow(over) {
  over = over || {};
  return {
    XNXQDM: over.XNXQDM ?? "2026-2027-1",
    KCM: over.KCM ?? "高等数学",
    SKJS: over.SKJS ?? "张三",
    JASMC: over.JASMC ?? "文萃楼I404",
    YPSJDD: "",
    SKZC: over.SKZC ?? "1111100000",
    SKXQ: over.SKXQ ?? 1,
    KSJC: over.KSJC ?? 1,
    JSJC: over.JSJC ?? 2,
    XXXQMC: over.XXXQMC ?? "良乡",
    KCH: over.KCH ?? "101",
    XF: 4, XS: 48,
    KCXZDM_DISPLAY: "", KCLBDM_DISPLAY: "", KKDWDM_DISPLAY: ""
  };
}

// ── 课程映射：周次 01→[n]，非渲染行剔除 ──
{
  const s = coursesToSchedule([courseRow()]);
  eq(s.length, 1, "一行进 1 条");
  eq(s[0].weeks, "[1][2][3][4][5]", "SKZC 01 串转 [n]");
  eq(s[0].weekday, 1, "星期直搬");
  eq(s[0].start_section, 1, "开始节次");
  eq(s[0].end_section, 2, "结束节次");
  eq(s[0].classroom, "文萃楼I404", "教室");
  eq(s[0].teacher, "张三", "教师");
}
{
  const s = coursesToSchedule([
    courseRow({ SKXQ: 0 }), courseRow({ SKXQ: 8 }),
    courseRow({ KSJC: 0 }), courseRow({ KCM: "好课" })
  ]);
  eq(s.length, 1, "越界/倒挂全剔，只留好行");
  eq(s[0].name, "好课", "保留的是好行");
}

// ── DDL 映射：字段同名直搬 ──
{
  const e = { uid: "eclass:1", group: "eclass", title: "第2章作业", text: "高等数学", day: 20500, minutes: 480, done: false };
  const s = ddlsToSchedule([e]);
  eq(s[0], { group: "eclass", uid: "eclass:1", title: "第2章作业", text: "高等数学", time: { day: 20500, minutes: 480 }, done: false }, "DDL 直搬");
}

// ── 空座位快照（M9 未做）──
{
  const snap = emptySeatSnapshot();
  eq(snap.lines, [], "空行");
  eq(snap.quickReserveTaskId, null, "无快捷预约");
}

// ── 装配：有课表 ⇒ 6 页 + 可序列化（F02：EXAM 页追加在末尾，老页号不变）──
{
  const now = { day: parseISODate("2026-12-01"), minutes: 480 };
  const pages = assembleWidgetPages({
    courses: coursesToSchedule([courseRow()]),
    ddls: ddlsToSchedule([{ uid: "e", group: "eclass", title: "作业", text: "t", day: now.day, minutes: 1200, done: false }]),
    activities: [],
    adjustments: [],
    firstDay: "2026-09-01",
    timeTable: FALLBACK_TIME_TABLE,
    now: now
  });
  eq(pages.length, 6, "6 页（课程/DDL/动态/座位/自习/考试，EXAM 追加末尾）");
  eq(pages[5].kind, "EXAM", "第 6 页 = EXAM（追加不改老页号）");
  ok(isSerializablePayload(pages), "整条 payload 可 JSON 序列化（卡片独立进程前提）");
  // 课程页标题存在
  eq(pages[0].title.length > 0, true, "课程页有标题");
}

// ── 装配：无课表（firstDay 空）⇒ 不崩，走兜底 ──
{
  const now = { day: parseISODate("2026-12-01"), minutes: 480 };
  const pages = assembleWidgetPages({
    courses: [],
    ddls: [],
    activities: [],
    adjustments: [],
    firstDay: "",
    timeTable: FALLBACK_TIME_TABLE,
    now: now
  });
  eq(pages.length, 6, "无数据仍 6 页（各页走空态/登录引导，不崩）");
  ok(isSerializablePayload(pages), "空数据 payload 也可序列化");
}

// ── 序列化红线：payload 里绝不出现 undefined（否则 formBindingData 拿到脏 JSON）──
{
  const now = { day: parseISODate("2026-12-01"), minutes: 480 };
  const pages = assembleWidgetPages({
    courses: coursesToSchedule([courseRow()]),
    ddls: [], activities: [], adjustments: [],
    firstDay: "2026-09-01", timeTable: FALLBACK_TIME_TABLE, now: now
  });
  const s = JSON.stringify(pages);
  ok(s.indexOf("undefined") < 0, "序列化结果不含 undefined");
  ok(s.indexOf('"null"') < 0 || s.indexOf(":null") >= 0, "null 值走合法 JSON 而非字符串 'null'");
}

// ── F01（GAP 08）：卡片首帧 palette 必须取全局默认 brand，不再写死 warm ──
{
  const root = join(dirname(fileURLToPath(import.meta.url)), '..');
  const ext = readFileSync(join(root, 'entry/src/main/ets/extensionability/FormExtension.ets'), 'utf8');
  const tok = readFileSync(join(root, 'entry/src/main/ets/core/theme/GridTokens.ts'), 'utf8');
  ok(ext.indexOf("widgetPalette: 'warm'") < 0, 'F01: FormExtension 不再出现写死 warm 的首帧');
  ok((ext.match(/widgetPalette: DEFAULT_PALETTE/g) || []).length >= 2,
    'F01: 预览与真卡首帧都引用 DEFAULT_PALETTE 单一来源');
  ok(ext.includes('getPaletteName, DEFAULT_PALETTE'), 'F01: DEFAULT_PALETTE 已从 GridTokens 导入');
  ok(tok.includes("export const DEFAULT_PALETTE: PaletteName = 'brand'"), 'F01: 全局默认仍是 brand（未偷改）');
  ok(tok.indexOf('默认 Warm，脏值回落也必须显式 Warm') < 0,
    'F01: GridTokens 文件头历史「默认 Warm」错误注释已订正');
}

// ── 批次C / F06：卡片一键预约只带「待确认目标」，不自动下单 ──
{
  eq(KEY_CARD_RESERVE, 'bit101QuickReserve', 'F06 want 键');
  eq(STORAGE_OPEN_RESERVE, 'ui_open_seat_quick', 'F06 AppStorage 键');
  eq(sanitizeQuickReserveTaskId('task_abc-123'), 'task_abc-123', '合法任务 id 放行');
  eq(sanitizeQuickReserveTaskId('  task_1  '), 'task_1', '任务 id 去空白');
  eq(sanitizeQuickReserveTaskId('bad id!'), '', '空格/标点脏值丢弃');
  eq(sanitizeQuickReserveTaskId('<script>'), '', '注入样式脏值丢弃');
  eq(sanitizeQuickReserveTaskId('x'.repeat(65)), '', '超 64 位丢弃');
  eq(sanitizeQuickReserveTaskId(''), '', '空串丢弃');

  const snapshot = { lines: [], quickReserveTaskId: 'task_abc-123', activeNotice: null };
  const page = seatPage(snapshot);
  eq(page.kind, PageKind.SEAT, '构造 payload 的座位页');
  const act = actionOf(page);
  eq(act !== null && act.label, '一键预约', 'actionOf 出现「一键预约」按钮');
  eq(act === null ? '' : act.quickReserveTaskId, 'task_abc-123', '动作携带合法 taskId');
  const noTarget = seatPage({ lines: [], quickReserveTaskId: null, activeNotice: null });
  const noAct = actionOf(noTarget);
  eq(noAct === null ? '' : noAct.quickReserveTaskId, null, '无源时 taskId 恒 null（不伪造）');
  eq(noAct !== null && noAct.label, '立即预约', '无源时只显示「立即预约」');
}

// ── 批次C / F06 + F07 + F12：UI 消费链静态守卫 ──
{
  const root = join(dirname(fileURLToPath(import.meta.url)), '..');
  const read = (p) => readFileSync(join(root, p), 'utf8');
  const widget = read('entry/src/main/ets/pages/WidgetPage.ets');
  const ability = read('entry/src/main/ets/entryability/EntryAbility.ets');
  const seat = read('entry/src/main/ets/pages/SeatPage.ets');
  const ext = read('entry/src/main/ets/extensionability/FormExtension.ets');

  ok(widget.includes('bit101QuickReserve'), 'F06 卡片按钮 want 带 bit101QuickReserve');
  ok(widget.includes('a.quickReserveTaskId'), 'F06 只在 actionOf 给出 taskId 时带参');
  ok(widget.includes('this.action()'), 'F06 UI 消费 actionOf（不另立判据）');
  ok(ability.includes('KEY_CARD_RESERVE') && ability.includes('sanitizeQuickReserveTaskId(wantReserve)'),
    'F06 EntryAbility 校验链（删 sanitizeQuickReserveTaskId 即红）');
  ok(ability.includes('STORAGE_OPEN_RESERVE'), 'F06 EntryAbility 写 AppStorage');
  ok(seat.includes("@StorageProp(STORAGE_OPEN_RESERVE) @Watch('onCardQuickReserve')"),
    'F06 SeatPage @Watch 进入确认态');
  ok(seat.includes('confirmQuickReserve()'), 'F06 用户本人点确认才预约');
  ok(seat.includes('TaskStatus.FOUND'), 'F06 只消费本机 FOUND 态空位，不伪造座位');
  const watchBody = seat.substring(seat.indexOf('private onCardQuickReserve'), seat.indexOf('private clearQuickReserve'));
  ok(watchBody.indexOf('confirmReserve') < 0 && watchBody.indexOf('createPost') < 0,
    'F06 @Watch 内无对外副作用');

  ok(widget.includes('private isHeader('), 'F07 header 行独立判定');
  ok(widget.includes('this.tk().onSurfaceVariant'), 'F07 header 用 onSurfaceVariant');
  ok(widget.includes('courseColors(line.colorIndex, this.widgetDark).ink'), 'F07 课程 ink 唯一入口');
  ok(widget.includes('List({ space: 4 })'), 'F07 卡片用基础 List（不带 scroller）');
  ok(widget.includes('private shownLines()') && widget.includes('page.items.slice(from)'),
    'F07 shownLines() 从 page.scrollTo 裁剪课程页首屏');
  ok(widget.includes('page.kind !== PageKind.COURSE') && widget.includes('from >= page.items.length'),
    'F07 只裁剪课程页且越界时保持原样');
  ok(widget.includes('ForEach(this.shownLines()'), 'F07 currentPageView 渲染裁剪后的行');
  const widgetCode = widget.split(/\r?\n/)
    .filter((l) => !/^\s*\*|^\s*\/\//.test(l)).join('\n');
  ok(!/Scroller|scrollToIndex|ScrollAlign|ScrollDirection|\.scrollable\(|\.scrollBar\(/.test(widgetCode),
    'F07/F12 卡片源码无编译门禁止的滚动 API');
  ok(!widget.includes('ScrollDirection'), '卡片源不得出现 ScrollDirection（反守卫）');
  const ink = courseColors(0, false).ink;
  ok(typeof ink === 'string' && ink.length > 0, 'F07 课程 ink 有值（不是 mark）');

  ok(widget.includes("Text('↻')"), 'F12 标题栏刷新入口');
  ok(widget.includes("action: 'message'"), 'F12 message 动作');
  ok(ext.includes('onFormEvent'), 'F12 FormExtension 接 message');
  ok(ext.includes('const gate: RefreshDecision = await this.consumeQuota(false);'),
    'F12 手动刷新也过 30min/50 次闸门（不许 force）');
  ok(ext.includes('form_dimension'), 'F12 尽力读 form_dimension');
  ok(widget.includes('widgetDimension'), 'F12 卡片页消费尺寸');
  ok(widget.includes('this.tabFontSize()'), 'F12 小卡片缩字号（卡片不支持 Scroll，改用字号/内边距防溢出）');
}

console.log("\n" + (failed === 0 ? "ALL PASS" : "FAILED") + "  pass=" + passed + " fail=" + failed);
process.exit(failed > 0 ? 1 : 0);
