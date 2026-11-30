/**
 * 批次C 拆红反证自动化：逐个故意改坏新纯逻辑/守卫 → 跑对应套件确认变红 → 恢复 → 确认回绿。
 * 产物：evidence/batchc-20261130/red-green.log（每个用例都留下红/绿退出码与关键输出）。
 * 任何用例「改坏后仍绿」或「恢复后仍红」脚本都会以非零退出，绝不假绿。
 */
import { readFileSync, writeFileSync, appendFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = join(HERE, '..', '..');
const LOG = join(HERE, 'red-green.log');
appendFileSync(LOG, '\n===== 批次C 拆红反证 ' + new Date().toISOString() + ' =====\n');

function log(s) {
  appendFileSync(LOG, s + '\n');
}

function runSuite(suite) {
  const r = spawnSync(process.execPath, ['--experimental-transform-types', 'tools/' + suite + '.mjs'], {
    cwd: ROOT, encoding: 'utf8', timeout: 120000,
  });
  const out = ((r.stdout || '') + (r.stderr || '')).split(/\r?\n/)
    .filter((l) => /FAIL|Error|ALL PASS|AssertionError/.test(l)).slice(0, 6).join(' | ');
  return { code: r.status === null ? -1 : r.status, out: out };
}

/** 一个反证用例：路径 + 原文 + 改坏文 + 目标套件 + 说明。 */
const CASES = [
  ['entry/src/main/ets/corelogic/WidgetDeepLink.ts',
    'if (!/^[A-Za-z0-9_-]+$/.test(s)) {', 'if (false) {',
    'test-widget', 'sanitizeQuickReserveTaskId 放行脏 taskId'],
  ['entry/src/main/ets/corelogic/CardProbeLogic.ts',
    "if (t.value.length === 1) {", 'if (false) {',
    'test-cardprobe', 'tlvTextOf 不输出 88=01'],
  ['entry/src/main/ets/corelogic/CardProbeLogic.ts',
    'for (let record = 1; record <= 3; record++)', 'for (let record = 1; record <= 2; record++)',
    'test-cardprobe', 'firstRoundSteps 少一条 READ RECORD'],
  ['entry/src/main/ets/corelogic/CardProbeLogic.ts',
    '((sfi << 3) | 4) & 0xff', '0x04',
    'test-cardprobe', 'readRecordBySfi 的 P2 写错'],
  ['entry/src/main/ets/corelogic/DeepScanLogic.ts',
    "'AID ' + hex", "'AIDX ' + hex",
    'test-deepscan', 'AID 流水 target 前缀写错'],
  ['entry/src/main/ets/corelogic/NfcDump.ts',
    "'  学号（已核对）: ' + textOf(id.studentId)", "'  学号（已核对）: ' + textOf(id.studentIdNote)",
    'test-nfcdump', 'dumpText 把核对说明当学号'],
  ['entry/src/main/ets/corelogic/NfcDump.ts',
    'return !isAllZero(bytes);', 'return true;',
    'test-nfcdump', 'hasDumpData 把全零当有效数据'],
  ['entry/src/main/ets/corelogic/CommunityWriteLogic.ts',
    'if (t.length === 0 || t.length > MAX_TAG_LENGTH) {', 'if (false) {',
    'test-communitywrite', 'normalizeTags 不去空/不限长'],
  ['entry/src/main/ets/corelogic/CommunityLogic.ts',
    'if (state.loading || !state.hasMore) {', 'if (false) {',
    'test-community', 'nextCommunityPage 不挡加载中/无更多'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    "centerText: unavailable ? '—' : ''", "centerText: ''",
    'test-gridcomponents', 'resolveRingStyle 不可用态丢掉「—」'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    "display: text.length === 0 ? '—' : text", 'display: text',
    'test-gridcomponents', 'resolveSheetMetaStyle 缺值不显示「—」'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    'color: t.skeleton,', 'color: t.surface,',
    'test-gridcomponents', 'resolveSkeletonStyle 换错底色'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    'container: t.inverseSurface,', 'container: t.surface,',
    'test-gridcomponents', 'resolveSnackbarStyle 丢掉反色底'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    'border: isError ? t.error : (activeFocus ? t.primary : t.outlineVariant),',
    'border: t.outlineVariant,',
    'test-gridcomponents', 'resolveTextFieldStyle 丢掉聚焦/错误描边'],
  ['entry/src/main/ets/core/theme/components/gridStyle.ts',
    'height: compact ? TOP_BANNER_COMPACT_HEIGHT : TOP_BANNER_HEIGHT',
    'height: TOP_BANNER_HEIGHT',
    'test-gridcomponents', 'resolveTopBannerStyle compact 失效'],
  ['entry/src/main/ets/core/theme/GridTokens.ts',
    "inverseSurface: '#2E2822',", "inverseSurface: '#000000',",
    'test-gridtokens', 'warm light inverseSurface 色值改坏'],
  // 静态链路守卫（非纯函数但同样是批次C新增判据）
  ['entry/src/main/ets/extensionability/FormExtension.ets',
    'const gate: RefreshDecision = await this.consumeQuota(false);',
    'const gate: RefreshDecision = await this.consumeQuota(true);',
    'test-widget', 'F12 手动刷新绕过配额闸门'],
  ['entry/src/main/ets/pages/WidgetPage.ets',
    'page.items.slice(from)', 'page.items',
    'test-widget', 'F07 删除 shownLines() 的 slice（首屏定位失效）'],
  ['entry/src/main/ets/pages/WidgetPage.ets',
    '.justifyContent(FlexAlign.SpaceAround)',
    '.justifyContent(FlexAlign.SpaceAround)\n          .scrollable(ScrollDirection.Horizontal)',
    'test-widget', '卡片源加回 ScrollDirection 反守卫'],
  ['entry/src/main/ets/pages/CommunityPage.ets',
    '.onReachEnd(() => {', '.onReachEnded(() => {',
    'test-community', 'G06 触底 API 名写错（编译门 10505001）'],
  ['entry/src/main/ets/pages/NfcPage.ets',
    'this.firstRoundMode = true;', 'this.firstRoundMode = false;',
    'test-nfcwire', '基础轮按钮不再独立启用'],
];

let failures = 0;
for (let i = 0; i < CASES.length; i++) {
  const [rel, from, to, suite, desc] = CASES[i];
  const abs = join(ROOT, rel);
  const original = readFileSync(abs, 'utf8');
  if (!original.includes(from)) {
    log(`CASE ${i + 1} SETUP-FAIL [${desc}] 找不到原文：${from}`);
    failures++;
    continue;
  }
  let red;
  try {
    writeFileSync(abs, original.replace(from, to));
    red = runSuite(suite);
  } finally {
    writeFileSync(abs, original);
  }
  const green = runSuite(suite);
  const redOk = red.code !== 0;
  const greenOk = green.code === 0;
  if (!redOk || !greenOk) {
    failures++;
  }
  log(`CASE ${i + 1} ${desc}`);
  log(`  mutation : ${rel} :: ${from} -> ${to}`);
  log(`  RED      : ${red.code === 0 ? '未变红 ✗' : '变红 ✓'} code=${red.code} ${red.out}`);
  log(`  RESTORED : 源码已恢复`);
  log(`  GREEN    : ${greenOk ? '回绿 ✓' : '仍红 ✗'} code=${green.code} ${green.out}`);
}

log(failures === 0
  ? `\nRESULT ALL RED/GREEN OK cases=${CASES.length}`
  : `\nRESULT HARNESS FAILED cases=${CASES.length} failures=${failures}`);
process.exit(failures === 0 ? 0 : 1);
