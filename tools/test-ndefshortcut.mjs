/**
 * NDEF 贴纸快捷载荷解析（N09，**只读方向**）单测。
 *
 * 判据：
 * C1 正例：`bit101://nfc/shortcut?to=schedule` → `'schedule'`；`to=seat` → `'seat'`；
 * C2 反例逐条：外部 URL / 缺 to / to 空 / to 不在白名单 / 只有 scheme；
 * C3 **漂移守卫**：白名单必须 == `NAV_MODULES.concat(SCHEDULE_TABS)` 的 key 序列
 *    （新增一个底栏页忘同步 ⇒ 本用例必红）；
 * Q5 额外参数（`v=2`）不拒绝，`to` 在前在后都认；
 * R-2 写方向零容忍：源码里不存在写 NDEF / 格式化贴纸的调用，也没有「编码」函数。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  SHORTCUT_SCHEME, SHORTCUT_PREFIX, SHORTCUT_PARAM,
  targets, whitelist, isSupported, decode, labelOf
} from '../entry/src/main/ets/corelogic/NdefShortcutLogic.ts';
import { NAV_MODULES, SCHEDULE_TABS, moduleFullName } from '../entry/src/main/ets/corelogic/shellNav.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const code = (p) => readFileSync(join(root, p), 'utf8');

let pass = 0;
const eq = (a, b, m) => { assert.equal(a, b, m); pass++; };
const deep = (a, b, m) => { assert.deepEqual(a, b, m); pass++; };
const ok = (c, m) => { assert.ok(c, m); pass++; };

console.log('=== 0. 契约常量（与 Android 逐字节兼容）===');
eq(SHORTCUT_SCHEME, 'bit101', 'scheme 冻结');
eq(SHORTCUT_PREFIX, 'bit101://nfc/shortcut?', '前缀含问号（冻结，与 Android 一致）');
eq(SHORTCUT_PARAM, 'to', '参数名冻结');

console.log('\n=== 1. C1 正例 ===');
eq(decode('bit101://nfc/shortcut?to=schedule'), 'schedule', 'to=schedule');
eq(decode('bit101://nfc/shortcut?to=seat'), 'seat', 'to=seat');
eq(decode('bit101://nfc/shortcut?to=timetable'), 'timetable', '页签 timetable');
eq(decode('bit101://nfc/shortcut?to=transport'), 'transport', '页签 transport');
eq(decode('  bit101://nfc/shortcut?to=ddl  '), 'ddl', '首尾空白不影响');

console.log('\n=== 2. C2 反例（一律空串，不是 null）===');
eq(decode('https://example.com/'), '', '外部 URL 不认');
eq(decode('bit101://nfc/shortcut'), '', '缺 to（连问号都没有）');
eq(decode('bit101://nfc/shortcut?'), '', '只有问号没有参数');
eq(decode('bit101://nfc/shortcut?to='), '', 'to 为空');
eq(decode('bit101://nfc/shortcut?to=admin'), '', 'to 不在白名单');
eq(decode('bit101://nfc/shortcut?to=ScorePage'), '', 'ScorePage 刻意不在白名单（Q2）');
eq(decode(''), '', '空载荷');
eq(decode('bit101://other?to=schedule'), '', '别的 bit101 路径不认');
eq(decode('BIT101://nfc/shortcut?to=schedule'), '', 'scheme 大小写敏感（不猜）');
eq(decode('bit101://nfc/shortcut?to=schedule&to=seat'), 'schedule', '多个 to 取第一个（与 Android 一致）');

console.log('\n=== 3. Q5 额外参数忽略（不因 v=2 拒绝）===');
eq(decode('bit101://nfc/shortcut?to=schedule&v=2'), 'schedule', 'to 在前，v 在后');
eq(decode('bit101://nfc/shortcut?v=2&to=schedule'), 'schedule', 'v 在前，to 在后');
eq(decode('bit101://nfc/shortcut?v=2&x=1&to=seat&y=3'), 'seat', '多个无关参数夹着 to');
eq(decode('bit101://nfc/shortcut?to=schedule#frag'), 'schedule', 'fragment 不影响');
eq(decode('bit101://nfc/shortcut?to=admin#to=schedule'), '', 'fragment 里的 to 不被误读（只认 query）');

console.log('\n=== 4. C3 白名单漂移守卫（新增底栏页忘同步就红）===');
const expected = NAV_MODULES.map((m) => m.key).concat(SCHEDULE_TABS.map((t) => t.key));
deep(whitelist(), expected, '白名单 == NAV_MODULES + SCHEDULE_TABS（逐项相等，含顺序）');
eq(whitelist().length, 11, '白名单 11 项（6 模块 + 5 页签）');
eq(new Set(whitelist()).size, 11, '白名单无重复项');
ok(whitelist().indexOf('ScorePage') < 0, 'ScorePage 不在白名单');
ok(isSupported('schedule') && isSupported('seat') && isSupported('classroom'), '已知项 isSupported 为真');
ok(!isSupported('admin') && !isSupported(''), '未知/空串 isSupported 为假');

console.log('\n=== 5. targets() / labelOf 人话名 ===');
const all = targets();
eq(all.length, 11, 'targets() 11 项');
deep(all.map((t) => t.contentId), expected, 'targets() 顺序与派生源一致');
for (const m of NAV_MODULES) {
  eq(labelOf(m.key), moduleFullName(m.key), '模块 ' + m.key + ' 用人话全名（不是底栏单字）');
}
for (const t of SCHEDULE_TABS) {
  eq(labelOf(t.key), t.label, '页签 ' + t.key + ' 用 SCHEDULE_TABS.label');
}
eq(labelOf('schedule'), '课表', 'schedule → 课表');
eq(labelOf('seat'), '座位', 'seat → 座位');
eq(labelOf('ddl'), 'DDL', 'ddl → DDL');
eq(labelOf('admin'), '', '未知 contentId → 空串（不编名字）');
eq(labelOf(''), '', '空串 → 空串');

console.log('\n=== 6. R-2 写方向零容忍（静态，只扫代码行）===');
/** 去掉注释行：红线词常出现在「不做 X」的说明里，判据是**代码**里不存在。 */
const codeOnly = (s) => s.split('\n').filter((l) => !/^\s*\*|^\s*\/\//.test(l)).join('\n');

const src = codeOnly(code('entry/src/main/ets/corelogic/NdefShortcutLogic.ts'));
for (const kw of ['writeNdef', 'writeNdefMessage', 'NdefFormatable', 'pendingWrite', 'format(']) {
  ok(src.indexOf(kw) < 0, 'NdefShortcutLogic 无 ' + kw);
}
ok(src.indexOf('encode') < 0, 'NdefShortcutLogic 无「编码」函数（写方向红线）');
ok(src.indexOf('@kit.') < 0 && src.indexOf('@ohos.') < 0, 'NdefShortcutLogic 零 @kit / @ohos');
ok(src.indexOf("from './shellNav.ts'") >= 0, '白名单来源是 shellNav（派生，不手抄）');

// 全仓写方向栅栏（service / 页面 / 组件）
for (const f of [
  'entry/src/main/ets/service/NfcService.ts',
  'entry/src/main/ets/service/NfcTapService.ts',
  'entry/src/main/ets/pages/NfcPage.ets',
  'entry/src/main/ets/components/nfc/NfcStickerSection.ets',
  'entry/src/main/ets/components/nfc/NfcTapSection.ets'
]) {
  const s = codeOnly(code(f));
  for (const kw of ['writeNdef', 'writeNdefMessage', 'NdefFormatable', 'pendingWrite']) {
    ok(s.indexOf(kw) < 0, f + ' 无 ' + kw);
  }
}

console.log('\n' + 'ALL PASS  pass=' + pass + ' fail=0');
process.exit(0);
