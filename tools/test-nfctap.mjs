/**
 * 「贴卡即用」判据（N36-a）单测 —— `NfcTapLogic` 全分支 + 存储静态守卫。
 *
 * 判据：
 * ① UID 归一化三种写法同卡（A8）；
 * ② 任一侧 UID 为空一律 false（不「默契放行」）；
 * ③ `decideTap` 六行真值表逐行覆盖，且**判定顺序固定**：贴纸 → 我的卡 → 忽略（Q4 互斥）；
 * ④ 登录口径与 `SessionStore.accountCardLabel` 一致（A4 反例：只有 JWT 不算登录）；
 * ⑤ `tapAction` 五条件缺一不可（A1/A5/A6/A7）；
 * ⑥ `NfcTapStore` 键前缀 `nfc_tap_`、无凭据字段；`forgetCard()` 不碰 `nfc_tap_*`（B5/B6）；
 * ⑦ 两个 corelogic 文件 `@kit` / `@ohos` 命中数 = 0（分层铁律）。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  TAP_DEFAULT_CONTENT, TAP_LOGIN_MARK, STORAGE_NFC_TAP, STORAGE_NFC_STICKER,
  normalizeUid, isMyCard, target, isLoggedIn, tapAction, decideTap, storageKeyOf
} from '../entry/src/main/ets/corelogic/NfcTapLogic.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const code = (p) => readFileSync(join(root, p), 'utf8');

let pass = 0;
const eq = (a, b, m) => { assert.equal(a, b, m); pass++; };
const deep = (a, b, m) => { assert.deepEqual(a, b, m); pass++; };
const ok = (c, m) => { assert.ok(c, m); pass++; };

/** 六行真值表的公共输入（各用例只改要测的字段）。 */
const baseInput = (over) => Object.assign({
  shortcut: '',
  savedUid: '77 75 F0 7B',
  tagUid: '77 75 F0 7B',
  loggedIn: true,
  chosenTarget: 'seat'
}, over);

console.log('=== 0. 常量口径（哨兵/键名/默认落点）===');
eq(TAP_DEFAULT_CONTENT, 'schedule', '默认落点 = shellNav.DEFAULT_MODULE');
eq(TAP_LOGIN_MARK, '@login', '登录哨兵以 @ 开头（不可能是 contentId）');
eq(STORAGE_NFC_TAP, 'ui_nfc_tap', '贴卡落点键名冻结');
eq(STORAGE_NFC_STICKER, 'ui_nfc_sticker', '贴纸落点键名冻结');

console.log('\n=== 1. normalizeUid：三种写法同卡（A8）===');
eq(normalizeUid('77 75 F0 7B'), '7775F07B', '空格分隔 → 连续大写');
eq(normalizeUid('77:75:F0:7B'), '7775F07B', '冒号分隔 → 连续大写');
eq(normalizeUid('7775f07b'), '7775F07B', '小写无分隔 → 连续大写');
eq(normalizeUid('7775F07B'), '7775F07B', '已是标准写法 → 原样');
eq(normalizeUid(' 77-75-F0-7B '), '7775F07B', '连字符与首尾空白一并忽略');
eq(normalizeUid(null), '', 'null → 空串');
eq(normalizeUid(''), '', '空串 → 空串');
eq(normalizeUid('::  --'), '', '只有分隔符 → 空串');

console.log('\n=== 2. isMyCard：任一侧为空一律 false ===');
ok(isMyCard('77 75 F0 7B', '7775f07b'), '两种写法视为同一张卡');
ok(isMyCard('7775F07B', '77:75:F0:7B'), '冒号写法也命中');
ok(!isMyCard('77 75 F0 7B', 'AA BB CC DD'), '不同 UID ⇒ false');
ok(!isMyCard(null, '77 75 F0 7B'), '没存过卡 ⇒ false（不默契放行）');
ok(!isMyCard('77 75 F0 7B', ''), '贴上来读不到 UID ⇒ false');
ok(!isMyCard('', ''), '两侧都空 ⇒ false');

console.log('\n=== 3. target：未登录先登录页；已登录走白名单 ===');
eq(target('seat', false), '@login', '未登录 ⇒ 登录哨兵（A4）');
eq(target('', false), '@login', '未登录且未选 ⇒ 仍是登录哨兵');
eq(target('seat', true), 'seat', '已登录 ⇒ 所选模块');
eq(target('ddl', true), 'ddl', '已登录 ⇒ 所选页签');
eq(target('', true), 'schedule', '已登录但未选 ⇒ 默认 schedule');
eq(target('admin', true), 'schedule', '脏值（不在白名单）⇒ 回落 schedule');
eq(target('ScorePage', true), 'schedule', 'ScorePage 刻意不在白名单（Q2）');

console.log('\n=== 4. isLoggedIn：与 accountCardLabel 同一口径 ===');
ok(isLoggedIn({ hasToken: true, hasSchoolCookies: true, studentId: '1120****55' }),
  '教务会话 + 学号 ⇒ 已登录');
ok(!isLoggedIn({ hasToken: true, hasSchoolCookies: false, studentId: '1120****55' }),
  '只有 JWT、没有教务会话 ⇒ **未**登录（A4 反例，防「设置说已登录、贴卡送我去登录页」）');
ok(!isLoggedIn({ hasToken: false, hasSchoolCookies: true, studentId: '' }),
  '有教务会话但没学号 ⇒ 未登录（与 accountCardLabel 同口径）');
ok(!isLoggedIn({ hasToken: false, hasSchoolCookies: false, studentId: '' }), '全空 ⇒ 未登录');

console.log('\n=== 5. tapAction：五条件缺一不可 ===');
const cond = (over) => Object.assign({
  foreground: true, pageActive: false, enabled: true, hasSavedCard: true, capability: 'enabled'
}, over);
eq(tapAction(cond({}), false), 'start', '五条全满足且未跑 ⇒ start');
eq(tapAction(cond({}), true), 'none', '五条全满足且已在跑 ⇒ none（幂等）');
eq(tapAction(cond({ foreground: false }), true), 'stop', '退后台 ⇒ stop（A6）');
eq(tapAction(cond({ foreground: false }), false), 'none', '后台且未跑 ⇒ none');
eq(tapAction(cond({ pageActive: true }), true), 'stop', '诊断页占位 ⇒ stop（A5 第一段）');
eq(tapAction(cond({ pageActive: true }), false), 'none', '诊断页占位且未跑 ⇒ none');
eq(tapAction(cond({ enabled: false }), true), 'stop', '开关关掉 ⇒ stop（A7）');
eq(tapAction(cond({ enabled: false }), false), 'none', '开关关掉且未跑 ⇒ 不启动（A7）');
eq(tapAction(cond({ hasSavedCard: false }), false), 'none', '没存过卡 ⇒ 不启动（A1 置灰依据）');
eq(tapAction(cond({ capability: 'disabled' }), true), 'stop', 'NFC 关掉 ⇒ stop');
eq(tapAction(cond({ capability: 'unsupported' }), false), 'none', '无 NFC 能力 ⇒ 不启动');

console.log('\n=== 6. decideTap：六行真值表（顺序固定：贴纸 → 我的卡 → 忽略）===');
const r1 = decideTap(baseInput({ shortcut: 'schedule' }));
eq(r1.kind, 'sticker', '行1 贴纸非空 ⇒ sticker（即使同时是自己的卡，也走贴纸）');
eq(r1.contentId, 'schedule', '行1 contentId = 载荷目标');
eq(r1.label, '课表', '行1 label 是人话名');

const r2 = decideTap(baseInput({}));
eq(r2.kind, 'content', '行2 我的卡 + 已登录 ⇒ content');
eq(r2.contentId, 'seat', '行2 落到所选目标');
eq(r2.label, '座位', '行2 label = 座位');

const r3 = decideTap(baseInput({ loggedIn: false }));
eq(r3.kind, 'login', '行3 我的卡 + 未登录 ⇒ login');
eq(r3.contentId, '@login', '行3 contentId = 登录哨兵');
eq(r3.label, '', '行3 无 label');

const r4 = decideTap(baseInput({ savedUid: 'AA BB CC DD' }));
eq(r4.kind, 'ignore', '行4 不是我的卡 ⇒ ignore（A3 零反应）');
eq(r4.contentId, '', '行4 contentId 空');
eq(r4.label, '', '行4 label 空');

const r5 = decideTap(baseInput({ savedUid: null }));
eq(r5.kind, 'ignore', '行5 没存过卡 ⇒ ignore');
eq(r5.contentId, '', '行5 contentId 空');

const r6 = decideTap(baseInput({ chosenTarget: 'admin' }));
eq(r6.kind, 'content', '行6 脏目标仍算命中');
eq(r6.contentId, 'schedule', '行6 脏目标回落 schedule');
eq(r6.label, '课表', '行6 label = 课表');

// 互斥：同一次贴卡不可能既 sticker 又 content
const both = decideTap(baseInput({ shortcut: 'ddl' }));
eq(both.kind, 'sticker', '贴纸与自己的卡同时成立 ⇒ 只有 sticker（Q4 互斥）');
ok(both.kind !== 'content', '不会同时产出 content');

console.log('\n=== 7. storageKeyOf：贴纸与贴卡分键 ===');
eq(storageKeyOf('sticker'), 'ui_nfc_sticker', 'sticker ⇒ 贴纸键');
eq(storageKeyOf('content'), 'ui_nfc_tap', 'content ⇒ 贴卡键');
eq(storageKeyOf('login'), 'ui_nfc_tap', 'login ⇒ 贴卡键（登录页也是落点）');
eq(storageKeyOf('ignore'), 'ui_nfc_tap', 'ignore 理论上不写，键仍确定（不返回空）');

console.log('\n=== 8. NfcTapStore 静态守卫（键前缀 / 无凭据 / 忘卡不删开关）===');
const tapStore = code('entry/src/main/ets/data/NfcTapStore.ts');
ok(tapStore.includes("'nfc_tap_enabled'"), '开关键含 nfc_tap_ 前缀');
ok(tapStore.includes("'nfc_tap_target'"), '目标页键含 nfc_tap_ 前缀');
for (const kw of ['password', 'token', 'cookie']) {
  ok(tapStore.indexOf(kw) < 0, 'NfcTapStore 无 ' + kw + ' 字段');
}
ok(tapStore.includes('getBool(KEY_TAP_ENABLED, false)'), '开关默认 false（A1：不经同意不默认开）');
ok(tapStore.includes('export interface NfcTapSettings'), '设置结构有具名类型（不用对象字面量作注解）');

const cardStore = code('entry/src/main/ets/data/SavedCardStore.ts');
const forgetBody = cardStore.slice(cardStore.indexOf('export async function forgetCard'),
  cardStore.indexOf('export async function loadStudentInput'));
ok(forgetBody.length > 0, '找到 forgetCard 函数体');
ok(forgetBody.indexOf('nfc_tap') < 0, 'forgetCard 不出现 nfc_tap（忘卡不波及开关）');
ok(forgetBody.indexOf('KEY_TAP') < 0, 'forgetCard 不引用 KEY_TAP');
ok(forgetBody.indexOf('KEY_STUDENT_INPUT') < 0, 'forgetCard 不删学号输入框（B5/E3）');

console.log('\n=== 9. 分层铁律：corelogic 零 @kit / @ohos ===');
for (const f of ['entry/src/main/ets/corelogic/NfcTapLogic.ts',
  'entry/src/main/ets/corelogic/NdefShortcutLogic.ts']) {
  const src = code(f);
  ok(src.indexOf('@kit.') < 0, f + ' 无 @kit 依赖');
  ok(src.indexOf('@ohos.') < 0, f + ' 无 @ohos 依赖');
}

console.log('\n' + 'ALL PASS  pass=' + pass + ' fail=0');
process.exit(0);
