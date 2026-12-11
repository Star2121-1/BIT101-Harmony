/**
 * 课表显示开关存储 + 逐键栅栏单测。判据：
 * - 7 个默认值严格对齐 Android SettingDataStore.kt:85-109；
 * - 读全部走注入的 BoolReader（离线，不碰 @kit）；
 * - 键名与 Android SharedPreferences key 逐字一致（真机老用户升级后值不丢）；
 * - 源码栅栏：默认 false 的只有 showBorder（对齐原版）；
 * - **E1 逐键断言（7 键）**：每个键必须 ① 在 `SchedulePage.ets` 有**消费点**
 *   （`displayFlags.<field>`）② 在 `ScheduleSettingsPage.ets` 有**开关点**（`KEY_<常量>`）
 *   ③ 设置页把该键绑到 Checkbox（`displayFlags.<field>`）。任一键只剩定义没有消费 ⇒ 红。
 *   ⚠️ 计数一律先剥注释：否则「把闸门注释掉」也能骗过栅栏（拆红第 ② 组）。
 * - X-2 栅栏：`toggleDisplayFlag` 必须有 catch + 如实提示 + 失败回读；
 * - FAB 遮挡栅栏：FabColumn 必须绑在 selected === null 的 if 块内，裸 isEmbedded 组合已消失。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  defaultScheduleDisplay, readScheduleDisplay,
  KEY_SHOW_SATURDAY, KEY_SHOW_SUNDAY, KEY_SHOW_BORDER, KEY_SHOW_HIGHLIGHT_TODAY,
  KEY_SHOW_DIVIDER, KEY_SHOW_CURRENT_TIME, KEY_SHOW_EXAM_INFO
} from '../entry/src/main/ets/corelogic/ScheduleDisplayLogic.ts';

let pass = 0;
function ok(cond, name) { assert.ok(cond, name); pass++; }
function eq(a, b, name) { assert.equal(a, b, name); pass++; }
function code(rel) { return readFileSync(new URL(rel, import.meta.url), 'utf8'); }

/** 去掉 `//` 行注释与 `/* *\/` 块注释（保留字符串内容）。 */
function stripComments(src) {
  let out = '';
  let i = 0;
  let state = 'code';
  while (i < src.length) {
    const c = src[i];
    const n = src[i + 1];
    if (state === 'code') {
      if (c === '/' && n === '/') { state = 'line'; i += 2; continue; }
      if (c === '/' && n === '*') { state = 'block'; i += 2; continue; }
      if (c === "'") { state = 'sq'; out += c; i++; continue; }
      if (c === '"') { state = 'dq'; out += c; i++; continue; }
      if (c === '`') { state = 'bq'; out += c; i++; continue; }
      out += c; i++; continue;
    }
    if (state === 'line') { if (c === '\n') { state = 'code'; out += c; } i++; continue; }
    if (state === 'block') {
      if (c === '*' && n === '/') { state = 'code'; i += 2; } else { i++; }
      continue;
    }
    if (c === '\\') { out += c + (n === undefined ? '' : n); i += 2; continue; }
    if ((state === 'sq' && c === "'") || (state === 'dq' && c === '"') || (state === 'bq' && c === '`')) {
      state = 'code';
    }
    out += c; i++;
  }
  return out;
}

function bodyOf(src, signature) {
  const at = src.indexOf(signature);
  if (at < 0) return '';
  const start = src.indexOf('{', at);
  if (start < 0) return '';
  let depth = 0;
  for (let i = start; i < src.length; i++) {
    if (src[i] === '{') depth++;
    else if (src[i] === '}') {
      depth--;
      if (depth === 0) return src.slice(start, i + 1);
    }
  }
  return '';
}

console.log('\n=== 课表显示开关 ===');

const d = defaultScheduleDisplay();
eq(d.showSaturday, true, '周六默认开（Android L85=true）');
eq(d.showSunday, true, '周日默认开（Android L89=true）');
eq(d.showBorder, false, '边框默认关（Android L93=false）');
eq(d.showHighlightToday, true, '高亮今日默认开（Android L97=true）');
eq(d.showDivider, true, '分隔线默认开（Android L101=true）');
eq(d.showCurrentTime, true, '当前时间线默认开（Android L105=true）');
eq(d.showExamInfo, true, '考试信息默认开（Android L109=true）');

// 键名逐字对齐 Android SharedPreferences key
eq(KEY_SHOW_SATURDAY, 'course_schedule_show_saturday', '周六键名');
eq(KEY_SHOW_SUNDAY, 'course_schedule_show_sunday', '周日键名');
eq(KEY_SHOW_BORDER, 'course_schedule_show_border', '边框键名');
eq(KEY_SHOW_HIGHLIGHT_TODAY, 'course_schedule_show_highlight_today', '高亮今日键名');
eq(KEY_SHOW_DIVIDER, 'course_schedule_show_divider', '分隔线键名');
eq(KEY_SHOW_CURRENT_TIME, 'course_schedule_show_current_time', '当前时间键名');
eq(KEY_SHOW_EXAM_INFO, 'course_schedule_show_exam_info', '考试信息键名');

// 注入 reader：全部缺省 → 等于默认
const emptyReader = {
  getBool: async (key, fallback) => fallback
};
const viaEmpty = await readScheduleDisplay(emptyReader);
eq(viaEmpty.showBorder, false, '缺省 reader 边框=false');
eq(viaEmpty.showDivider, true, '缺省 reader 分隔线=true');
eq(Object.keys(viaEmpty).length, 7, '读全 7 个开关');

// 注入 reader：用户存的边框=true、分隔线=false 应生效，且其它键走默认
const customReader = {
  getBool: async (key, fallback) => {
    if (key === KEY_SHOW_BORDER) return true;
    if (key === KEY_SHOW_DIVIDER) return false;
    return fallback;
  }
};
const custom = await readScheduleDisplay(customReader);
eq(custom.showBorder, true, '用户开边框生效');
eq(custom.showDivider, false, '用户关分隔线生效');
eq(custom.showSaturday, true, '未存的周六仍默认 true');

// 源码栅栏：只有边框默认 false，其余 true
const storeSrc = code('../entry/src/main/ets/corelogic/ScheduleDisplayLogic.ts');
ok(storeSrc.indexOf('showBorder: false') >= 0, '源码默认边框 false');

const scheduleSrc = stripComments(code('../entry/src/main/ets/pages/SchedulePage.ets'));
const settingsSrc = stripComments(code('../entry/src/main/ets/pages/ScheduleSettingsPage.ets'));

// ── E1 逐键断言：消费点（课表页） + 开关点（设置页） + 绑定（设置页）──────────
// 只断言「页面 import 了 store」是**假绿**（旧版 :67-69 那条已删除）：5 个键读了不用也全绿。
const keys = [
  { field: 'showSaturday', key: 'KEY_SHOW_SATURDAY' },
  { field: 'showSunday', key: 'KEY_SHOW_SUNDAY' },
  { field: 'showBorder', key: 'KEY_SHOW_BORDER' },
  { field: 'showHighlightToday', key: 'KEY_SHOW_HIGHLIGHT_TODAY' },
  { field: 'showDivider', key: 'KEY_SHOW_DIVIDER' },
  { field: 'showCurrentTime', key: 'KEY_SHOW_CURRENT_TIME' },
  { field: 'showExamInfo', key: 'KEY_SHOW_EXAM_INFO' }
];
for (const k of keys) {
  ok(scheduleSrc.indexOf('displayFlags.' + k.field) >= 0,
    'E1 消费点：课表页用到 displayFlags.' + k.field);
  ok(settingsSrc.indexOf(k.key) >= 0,
    'E1 开关点：设置页有 ' + k.key);
  ok(settingsSrc.indexOf('displayFlags.' + k.field) >= 0,
    'E1 绑定：设置页 Checkbox 读 displayFlags.' + k.field);
}

// ── X-2：写盘失败必须如实说，且回读真实值让 Checkbox 回弹 ────────────────────
const toggleBody = bodyOf(settingsSrc, 'private async toggleDisplayFlag(');
ok(toggleBody.length > 0, 'X-2：找到 toggleDisplayFlag 方法体');
ok(toggleBody.indexOf('try {') >= 0 && toggleBody.indexOf('} catch (e) {') >= 0,
  'X-2：写盘包在 try/catch 里（原先没有 catch，失败仍提示「已保存」）');
ok(toggleBody.indexOf('没生效') >= 0, 'X-2：失败提示如实说「没生效」');
ok(toggleBody.indexOf('loadDisplayFlags()') >= 0, 'X-2：失败后回读真实值');
ok(toggleBody.indexOf('warn(') >= 0, 'X-2：失败要留日志');

// ── FAB 遮挡修复栅栏：条件和 FabColumn 必须在同一个 if 块 ────────────────────
const fabCall = /FabColumn\(\{\s*actions:\s*this\.fabActions\(\)\s*\}\)\s*\}/;
const guardedFab = /if\s*\(\s*this\.isEmbedded\s*&&\s*this\.selected\s*===\s*null\s*\)\s*\{\s*/.source + fabCall.source;
ok(new RegExp(guardedFab).test(scheduleSrc),
  'FAB 只在课程详情关闭时渲染（if 与 FabColumn 同块）');
ok(!new RegExp(/if\s*\(\s*this\.isEmbedded\s*\)\s*\{\s*/.source + fabCall.source).test(scheduleSrc),
  '裸 isEmbedded 的 FabColumn 组合已不存在');

console.log('ALL PASS  pass=' + pass);
