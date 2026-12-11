/**
 * 「贴卡即用」接线栅栏（N36-c/d/g）—— 源码结构断言。
 *
 * Node 里跑不了 readerMode，所以这里钉的是**结构与分层**：
 * ① `NfcService` 必须有 owner **三态**（退化成布尔就红）+ 3×5 行为矩阵的实现痕迹；
 * ② `startTap` 路径**不许跑 APDU**（贴一下就走，不能卡几百毫秒）；
 * ③ `NfcTapService` 不 import router（router 只在页面层）、不碰 `@kit`；
 * ④ 落点唯一出口是 `AppStorage`，`Index` 是唯一执行者；
 * ⑤ 诊断页与贴卡互斥接线（`setPageActive(true/false)` + `stop('page')`）；
 * ⑥ 红线栅栏：写 NDEF / `0x82` / HCE / 后台任务 命中数全 0；
 * ⑦ 判据日志格式字段顺序冻结（A5/A6/A7 靠它）。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const code = (p) => readFileSync(join(root, p), 'utf8');

let pass = 0;
const ok = (c, m) => { assert.ok(c, m); pass++; };
const eq = (a, b, m) => { assert.equal(a, b, m); pass++; };
const has = (s, n) => s.indexOf(n) >= 0;
/** 去掉注释行（红线词常出现在「不做 X」的说明里，只扫代码行）。 */
const codeOnly = (s) => s.split('\n').filter((l) => !/^\s*\*|^\s*\/\//.test(l)).join('\n');

const svc = code('entry/src/main/ets/service/NfcService.ts');
const tap = code('entry/src/main/ets/service/NfcTapService.ts');
const page = code('entry/src/main/ets/pages/NfcPage.ets');
const index = code('entry/src/main/ets/pages/Index.ets');
const tapStore = code('entry/src/main/ets/data/NfcTapStore.ts');
const logic = code('entry/src/main/ets/corelogic/NfcTapLogic.ts');

console.log('=== 1. NfcService：owner 三态（不是布尔）===');
ok(has(svc, "export type NfcReaderOwner = 'none' | 'page' | 'tap'"), 'owner 是三态联合类型');
ok(has(svc, 'private static owner: NfcReaderOwner'), 'owner 字段是三态类型');
ok(!has(svc, 'private static running'), '布尔 running 已移除（退化成布尔即红）');
ok(has(svc, 'static currentOwner(): NfcReaderOwner'), '暴露 currentOwner()');
ok(has(svc, "static startPage(onResult"), 'startPage 存在');
ok(has(svc, 'static start(onResult') && has(svc, 'return NfcService.startPage(onResult, onCard)'),
  'start 保留为 startPage 的同义别名（既有调用点零改动）');
ok(has(svc, 'static startTap(onTap'), 'startTap 存在');
ok(has(svc, "static stop(by: NfcStopScope = 'page')"), "stop 默认参数 'page'（保住既有语义）");
ok(has(svc, "export type NfcStopScope = 'page' | 'tap' | 'all'"), 'stop 作用域三值');

console.log('\n=== 2. 3×5 行为矩阵的实现痕迹 ===');
// none 行：stop 未启动时静默返回
ok(has(svc, "if (NfcService.owner === 'none') {\n      return;"), 'owner=none 时 stop 静默返回');
// page 行：startPage 幂等
ok(has(svc, "if (NfcService.owner === 'page') {\n      return true;"), 'owner=page 时 startPage 幂等 true');
// tap 行：startPage 抢占
ok(has(svc, "if (NfcService.owner === 'tap') {\n      // 用户点"), 'owner=tap 时 startPage 先强停再注册');
ok(has(svc, 'NfcService.forceStop('), '有 forceStop（内部无条件注销）');
// tap 行：startTap 幂等
ok(has(svc, "if (NfcService.owner === 'tap') {\n      return true;"), 'owner=tap 时 startTap 幂等 true');
// page 行：startTap 拒绝
ok(has(svc, 'NfcService startTap refused'), 'owner=page 时 startTap 拒绝并 warn');
// 不匹配 stop 只 warn
ok(has(svc, "warn('NfcService stop(' + by + ') ignored: owner='"), 'owner 不匹配的 stop 只 warn');

console.log('\n=== 3. startTap 路径不跑 APDU ===');
const tapBody = svc.slice(svc.indexOf('static startTap('), svc.indexOf('private static attach('));
ok(tapBody.length > 0, '截到 startTap 函数体');
for (const kw of ['probeApdu', 'probeDeep', 'probeClassic', 'probeAuthGate', 'probeFirstRound', 'transmit']) {
  ok(tapBody.indexOf(kw) < 0, 'startTap 内无 ' + kw);
}
ok(has(tapBody, 'NfcService.readTag(tagInfo)'), 'startTap 只做 readTag');

console.log('\n=== 4. NfcScanResult 新增字段与原始 payload 解析（C4）===');
ok(has(svc, 'uris: string[]') && has(svc, 'shortcut: string'), 'NfcScanResult 增 uris / shortcut');
ok(has(svc, "uris: [], shortcut: '', cardKind: 'unknown'"), 'emptyResult 同步补齐（不漏字段）');
ok(has(svc, 'decodeUriPayload(r.payload)'), '用**原始 payload** 解 URI（不是展示串）');
ok(has(svc, "r.tnf === 1 && r.rtdType.length > 0 && r.rtdType[0] === 0x55"), '只在 URI 记录上解析');
ok(has(svc, 'decodeShortcut(uri)'), '白名单校验走 NdefShortcutLogic.decode');
ok(has(svc, 'ndefRecordText(r.tnf, r.rtdType, r.payload)'), '展示串保留（N37-d 不许删）');
ok(has(svc, 'cardKindOf(tagInfo.technology)'), '卡大类复用 NfcLogic（不另写一份判据）');

console.log('\n=== 5. NfcTapService：分层与出口 ===');
ok(!has(tap, "from '@kit.ArkUI'") && !has(tap, 'router.pushUrl') && !has(tap, 'router.back'),
  'NfcTapService 不 import router / 不调 router（router 只在页面层）');
// ⚠️ ArkTS 比 TS 严格：回调**少形参**不能赋值给多形参的函数类型（编译报 10505001），
//    所以 handleTag 必须写满 (tagInfo, r)，TagInfo 只能走**内联类型导入**。
//    判据是「没有 @kit 的**值**导入 / 不调 @kit API」，类型位置引用不算破分层。
ok(!/^import[^;\n]*from '@kit\./m.test(codeOnly(tap)), 'NfcTapService 无 @kit 值导入（ConnectivityKit 只在 NfcService）');
ok(has(tap, "import('@kit.ConnectivityKit').tag.TagInfo"), 'TagInfo 只走内联类型导入（类型位置）');
ok(!has(tap, 'tag.on(') && !has(tap, 'tag.off(') && !has(tap, 'nfcController'),
  'NfcTapService 不直接碰 readerMode / nfcController API');
ok(has(tap, 'AppStorage.setOrCreate<string>(storageKeyOf(out.kind), out.contentId)'),
  '唯一出口：AppStorage + storageKeyOf');
ok(has(tap, "info('NfcTapService tap ignored uid=' + r.uid)"), '忽略分支只写日志（A3 零 UI）');
ok(has(tap, 'return;') && !has(tap, 'showToast'), 'NfcTapService 无任何 toast（不骚扰）');
ok(!has(tap, 'vibrat'), 'NfcTapService 无震动');
ok(has(tap, 'static init(): void') && has(tap, 'if (NfcTapService.inited)'), 'init 幂等');
ok(has(tap, 'static setPageActive(active: boolean): void'), 'setPageActive 存在（A5）');
ok(has(tap, 'static async setEnabled(value: boolean): Promise<void>') &&
  has(tap, 'await saveTapEnabled(value)'), 'setEnabled 先落盘再重算（A7）');
ok(has(tap, 'AppForegroundState.get().onChange('), '订阅前台状态（A6，不改 EntryAbility）');
ok(has(tap, 'await loadCard()'), 'sync 内现读名片（忘卡/换卡无需别处通知）');
ok(has(tap, 'SessionStore.snapshot()'), '登录态用 snapshot（仓库里没有 hasSchoolSession）');
ok(codeOnly(tap).indexOf('hasSchoolSession') < 0, '代码里不引用不存在的方法');
ok(has(tap, 'decideTap(input)'), '判据走纯函数');

console.log('\n=== 6. 判据日志格式（字段顺序冻结）===');
ok(has(tap, "'NfcTapService sync fg='"), 'sync 日志前缀');
const logAt = tap.indexOf("'NfcTapService sync fg='");
const logWin = tap.slice(logAt, logAt + 400);
const order = ['fg=', 'page=', 'enabled=', 'card=', 'cap=', 'owner=', 'action='];
let cursor = -1;
for (const key of order) {
  const at = logWin.indexOf(key);
  ok(at > cursor, '日志字段顺序 ' + key + ' 在预期位置');
  cursor = at;
}
ok(has(svc, "'NfcService reader started owner='"), 'started 日志保留可检索前缀（A5）');
ok(has(svc, "'NfcService reader stopped owner='"), 'stopped 日志保留可检索前缀（A5）');

console.log('\n=== 7. 页面接线：互斥 + 回填 + 复制入口 ===');
ok(has(page, 'NfcTapService.setPageActive(true)'), '进页让位（A5 第一段）');
ok(has(page, 'NfcTapService.setPageActive(false)'), '离页按当前设置恢复（A5 第二段）');
ok(has(page, "NfcService.stop('page')"), "离页 stop('page')（只停自己）");
ok(has(page, "NfcService.stop('all')"), "能力失效时 stop('all')");
ok(has(page, 'this.refreshTap()'), '读完卡/忘卡后让服务重算');
ok(has(page, 'NfcSectionTitle({'), '5 区块标题组件已接线');
ok(has(page, 'NfcTapSection({') && has(page, 'NfcStickerSection({'), '③⑤ 哑组件已接线');
ok(has(page, "marker: '1'") && has(page, "marker: '2'") && has(page, "marker: '3'") &&
  has(page, "marker: '4'") && has(page, "marker: '5'"), '①②③④⑤ 五个区块序号齐全');
ok(has(page, 'NfcTapService.init()'), '页面兜底 init（幂等）');
ok(has(page, 'this.sidDebouncer.push(v)'), '学号走防抖');
ok(has(page, '.onBlur(() => {'), 'onBlur 立刻 flush（三重兜底之一）');
ok(has(page, 'this.sidDebouncer.flush()'), 'aboutToDisappear 无条件 flush（三重兜底之二）');
ok(has(page, 'copyDump()') && has(page, 'if (this.canCopy())'), '复制入口提到区块级（N31-R-1）');
ok(has(page, 'this.shownProbeLines()'), '折叠也作用于快速读流水（N31-R-2）');
ok(has(page, 'this.classicSummary()'), 'Classic 汇总行（N31-R-3）');
ok(has(page, 'this.stickerIdOf()') && has(page, 'this.stickerLabelOf()'), '⑤ 显示上次贴纸指向');
// 5 个模式与去重逻辑必须原样保留（B4 零回退）
for (const kw of ['runProbe(', 'runFirstRound(', 'runAuthGate(', 'runDeep(', 'runClassic(']) {
  ok(has(page, kw), '5 模式之一保留：' + kw);
}
ok(has(page, 'lastProbedUid') && has(page, 'r.uid === this.lastProbedUid'), 'UID 去重保留');
ok(has(page, 'shownDeepLines()'), '深度过滤保留');
ok(has(page, 'TextInput({ text: this.studentIdInput'), '用 TextInput（无 TextField）');

console.log('\n=== 8. Index：唯一导航执行者 ===');
ok(has(index, '@StorageLink(STORAGE_NFC_TAP) @Watch('), '贴卡键 @StorageLink + @Watch');
ok(has(index, '@StorageLink(STORAGE_NFC_STICKER) @Watch('), '贴纸键 @StorageLink + @Watch');
ok(has(index, 'NfcTapService.init()'), 'Index.aboutToAppear 初始化服务');
ok(has(index, 'AppStorage.setOrCreate<string>(STORAGE_NFC_TAP, \'\')'), '读后立即清空（防递归）');
ok(has(index, 'raw === TAP_LOGIN_MARK') && has(index, 'PAGE_LOGIN'), '未登录分支去登录页（A4）');
ok(has(index, 'router.getState().index'), '先判栈深再弹回');
ok(has(index, 'Index nfc tap back fail'), 'router.back 包 try/catch（降级只切模块）');
ok(has(index, 'this.nfcStickerBanner()'), '贴纸提示条已接线');
ok(has(index, "Text('前往')") && has(index, "Text('忽略')"), '提示条有「前往 / 忽略」（一次显式点击）');
ok(has(index, 'shellStateOf(contentId)'), '落点走 shellNav（脏值内部回落）');

console.log('\n=== 9. 红线栅栏（命中数必须 0）===');
const all = [svc, tap, page, index, tapStore, logic,
  code('entry/src/main/ets/components/nfc/NfcTapSection.ets'),
  code('entry/src/main/ets/components/nfc/NfcStickerSection.ets'),
  code('entry/src/main/ets/components/nfc/NfcSectionTitle.ets'),
  code('entry/src/main/ets/corelogic/NdefShortcutLogic.ts')].map(codeOnly).join('\n');
const fences = [
  ['writeNdef', 'R-2 写 NDEF'],
  ['writeNdefMessage', 'R-2 写 NDEF 消息'],
  ['NdefFormatable', 'R-2 格式化贴纸'],
  ['pendingWrite', 'R-2 待写'],
  ['0x82', 'R-7 EXTERNAL AUTHENTICATE'],
  // ⚠️ 不检索 'EXTERNAL AUTHENTICATE' 字样：页面有面向用户的「不含 EXTERNAL AUTHENTICATE」
  //    说明文案（既有，alpha.62 起），判据是**不发**该命令（`0x82` 命中数 = 0），不是不提它。
  ['cardEmulation', 'R-3 HCE'],
  ['startHce', 'R-3 HCE'],
  ['HostApdu', 'R-3 HCE 通道'],
  ['requestSuspendDelay', 'R-11 长时任务'],
  ['backgroundTaskManager', 'R-11 后台任务']
];
for (const [needle, why] of fences) {
  const hits = all.split(needle).length - 1;
  eq(hits, 0, '栅栏 ' + needle + ' 命中数 = 0（' + why + '）');
}
// 凭据三词：只查两个 store
for (const [src, name] of [[tapStore, 'NfcTapStore'], [code('entry/src/main/ets/data/SavedCardStore.ts'), 'SavedCardStore']]) {
  for (const kw of ['password', 'token', 'cookie']) {
    eq(src.split(kw).length - 1, 0, name + ' 凭据词 ' + kw + ' 命中数 = 0（N35-R-2）');
  }
}

console.log('\n=== 10. 双入口与 SETTING_CARDS 同步 ===');
const cards = code('entry/src/main/ets/corelogic/SettingIndexCards.ts');
ok(has(cards, "title: 'NFC 校园卡'"), '设置索引有 NFC 卡');
ok(has(cards, "subtitle: '只读诊断与贴卡即用'"), '副标题统一');
ok(has(cards, 'route: PAGE_NFC'), 'route 取 SearchNav 常量');
const entries = code('entry/src/main/ets/pages/PageEntriesPage.ets');
ok(has(entries, "'只读诊断与贴卡即用'"), '「页面与查找」副标题同步（B1）');
ok(has(entries, 'NFC 校园卡，只读诊断与贴卡即用，点按打开'), 'accessibilityText 同步');

console.log('\n' + 'ALL PASS  pass=' + pass + ' fail=0');
process.exit(0);
