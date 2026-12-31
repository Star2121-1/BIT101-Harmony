/**
 * G07-11 零丢失 / 副作用隔离静态守卫（G-1 ~ G-6）。
 *
 * 纯逻辑 + 源码静态检查：只读源码，不 import 任何 @kit.*，裸 Node 可跑。
 * 登记在 tools/run-tests.sh 的 suites 中；读源码统一用 /\r?\n/ 切行，
 * CRLF / LF 两种工作副本都能跑。
 *
 * 用法：node --experimental-transform-types tools/check-settings-split.mjs
 */

import { readFileSync, readdirSync } from 'node:fs';
import { SETTING_CARDS } from '../entry/src/main/ets/corelogic/SettingIndexCards.ts';
import * as Nav from '../entry/src/main/ets/corelogic/SearchNav.ts';

const ROOT = 'entry/src/main/ets/pages/';
const MAIN_PAGES = 'entry/src/main/resources/base/profile/main_pages.json';

let passed = 0;
const failures = [];

function ok(cond, name) {
  if (cond) {
    passed++;
  } else {
    failures.push(name);
    console.error('FAIL: ' + name);
  }
}

function src(file) {
  return readFileSync(file, 'utf8').split(/\r?\n/).join('\n');
}

function lines(file) {
  return readFileSync(file, 'utf8').split(/\r?\n/);
}

function countOf(haystack, needle) {
  return haystack.split(needle).length - 1;
}

function unique(items) {
  return new Set(items).size === items.length;
}

function page(file) {
  return src(ROOT + file + '.ets');
}

function pageLines(file) {
  return lines(ROOT + file + '.ets');
}

/** 取生命周期方法体（按花括号配对），用于断言副作用调用不在加载路径内。 */
function lifecycleBody(text, name) {
  const marker = name + '(): void {';
  const start = text.indexOf(marker);
  if (start < 0) {
    return '';
  }
  let depth = 0;
  let opened = false;
  for (let i = start + marker.length - 1; i < text.length; i++) {
    const ch = text.charAt(i);
    if (ch === '{') {
      depth++;
      opened = true;
    } else if (ch === '}') {
      depth--;
      if (opened && depth === 0) {
        return text.substring(start, i + 1);
      }
    }
  }
  return text.substring(start);
}

/** 调用点必须在点击链路内：直接 onClick，或 onClick 调用的私有方法。 */
function calledOnlyInClick(file, token) {
  const ls = pageLines(file);
  let found = 0;
  for (let i = 0; i < ls.length; i++) {
    if (!ls[i].includes(token) || ls[i].includes('private async')) {
      continue;
    }
    found++;
    let nearClick = false;
    const near = ls.slice(Math.max(0, i - 12), i + 1).join('\n');
    if (near.includes('.onClick(')) {
      nearClick = true;
    }
    if (!nearClick) {
      // 间接链路：找出调用点所在方法，再确认该方法只由 onClick 触发。
      let enclosing = '';
      for (let j = i - 1; j >= 0; j--) {
        const m = ls[j].match(/^\s*(?:private\s+)?(?:async\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(/);
        if (m !== null) {
          enclosing = m[1];
          break;
        }
      }
      if (enclosing.length > 0) {
        for (let j = 0; j < ls.length; j++) {
          if (!ls[j].includes('.onClick(')) {
            continue;
          }
          const win = ls.slice(j, Math.min(ls.length, j + 6)).join('\n');
          if (win.includes('this.' + enclosing + '(')) {
            nearClick = true;
            break;
          }
        }
      }
    }
    ok(nearClick, file + ': ' + token + ' 只在点击链路内（第 ' + (i + 1) + ' 行）');
  }
  return found;
}

/** 本次拆分涉及的页面（守卫只对这些页面做“不复制/带 catch”约束）。 */
const SPLIT_PAGES = ['SettingsPage', 'AccountSettingsPage', 'AppearanceSettingsPage',
  'ScheduleSettingsPage', 'DdlSettingsPage', 'ScoreSettingsPage',
  'FreeClassroomSettingsPage', 'PageEntriesPage', 'CampusServicesPage',
  'StorageDiagnosticsPage', 'AboutPage'];

// ── G-1：卡目录 12 张（NFC 域批次追加第 12 张），唯一且路由已注册 ──
{
  ok(SETTING_CARDS.length === 12, 'G-1 SETTING_CARDS 恰好 12 张卡');
  ok(unique(SETTING_CARDS.map((c) => c.title)), 'G-1 卡标题唯一');
  ok(unique(SETTING_CARDS.map((c) => c.subtitle)), 'G-1 卡副标题唯一');
  ok(unique(SETTING_CARDS.map((c) => c.route)), 'G-1 卡路由唯一');
  const catalog = src('entry/src/main/ets/corelogic/SettingIndexCards.ts');
  const registered = new Set(JSON.parse(readFileSync(MAIN_PAGES, 'utf8')).src);
  for (const card of SETTING_CARDS) {
    ok(catalog.includes("'" + card.title + "'"), 'G-1 卡目录含标题 ' + card.title);
    ok(registered.has(card.route), 'G-1 卡路由已注册 ' + card.route);
  }
  const expected = [
    'AccountSettingsPage', 'AppearanceSettingsPage', 'ScheduleSettingsPage',
    'DdlSettingsPage', 'ScoreSettingsPage', 'FreeClassroomSettingsPage',
    'PageEntriesPage', 'CampusServicesPage', 'StorageDiagnosticsPage'
  ];
  for (const name of expected) {
    ok(registered.has('pages/' + name), 'G-1 main_pages.json 注册 ' + name);
    const body = page(name);
    ok(body.includes('@Entry') && body.includes('struct ' + name),
      'G-1 三处一致：文件名 / @Entry / struct ' + name);
  }
}

// ── G-2：关键字符串逐页（PRD §4 零丢失映射）──
{
  const required = {
    SettingsPage: ['SETTING_CARDS', 'onPageShow', 'accountCardLabel', 'pushCard', 'card.title',
      'card.subtitle'],
    AccountSettingsPage: ['学号', '已登录', '未登录', '退出登录', '去登录', '课表缓存保留',
      '无昵称签名编辑'],
    AppearanceSettingsPage: ['深浅色', '跟随系统', '浅色', '深色', '强调色', '北理蓝',
      '朱', '松绿', '只改变强调色'],
    ScheduleSettingsPage: ['当前学期', '跟随教务', '重新读取学期列表', '课程卡边框',
      '网格分隔线', '课程配色', '作息时间', '手动改课表'],
    DdlSettingsPage: ['延河课堂', '本地新增', '乐学', '本版不提供', '重新拉取作业',
      '会话状态', '重新检查', '刚从延河课堂登录页返回', '作业（DDL）', '课程动态',
      '先同步 Web 里的会话'],
    ScoreSettingsPage: ['成绩查询', '出分提醒', '开关在提醒设置里', '立即检查一次', '最近'],
    FreeClassroomSettingsPage: ['默认校区', '良乡', '恢复默认', '隐藏当前不空闲的教室',
      '空闲时段阈值'],
    PageEntriesPage: ['搜索', '图书馆借阅', '一卡通', '校园网', 'NFC 校园卡'],
    CampusServicesPage: ['教学安排调整', '校园楼栋', '48'],
    StorageDiagnosticsPage: ['清理本地缓存', '诊断信息', '开发者选项', '跑一遍',
      '教务接口诊断', '403', 'R1 风险闸', '延河课堂登录', '裸协议探针', '座位 wire 探针'],
    AboutPage: ['网页服务']
  };
  for (const name of Object.keys(required)) {
    const body = page(name);
    for (const needle of required[name]) {
      ok(body.includes(needle), 'G-2 ' + name + ' 含关键字符串「' + needle + '」');
    }
  }
  // 卡标题/副标题集中在 SettingIndexCards.ts（唯一真相），索引页只 ForEach 它。
  const catalog = src('entry/src/main/ets/corelogic/SettingIndexCards.ts');
  for (const card of SETTING_CARDS) {
    ok(catalog.includes("'" + card.title + "'"), 'G-2 目录含卡标题 ' + card.title);
    ok(catalog.includes("'" + card.subtitle + "'"), 'G-2 目录含卡副标题 ' + card.title);
  }
  const idx = page('SettingsPage');
  ok(!idx.includes('groupTitle('), 'G-2 索引页不再内联 13 组 groupTitle');
  const diag = page('StorageDiagnosticsPage');
  ok(!diag.includes('来自真实请求'), 'G-2 组6.3 说明只在 C4，不在 C10');
  const about = page('AboutPage');
  ok(countOf(about, '项目主页') === 1, 'G-2 项目主页只出现 1 次（A7 不重复渲染）');
  ok(countOf(about, '非官方') === 1, 'G-2 非官方声明只出现 1 次（A7 不重复渲染）');
  const entries = page('PageEntriesPage');
  ok(countOf(entries, 'this.push(PAGE_NFC)') === 1 && !entries.includes('NfcWrite'),
    'G-2 NFC 入口只有 1 条只读诊断深链，不扩展写卡/HCE');
}

// ── G-3：索引页零 async 加载路径 ──
{
  const idx = page('SettingsPage');
  ok(!/aboutToAppear\s*\([^)]*\)\s*(?::[^{]+)?\{/.test(idx),
    'G-3 索引页不实现 aboutToAppear（零 async 加载）');
  const forbidden = ['loadDisplayFlags(', 'loadTermList(', 'loadScoreLine(', 'loadDdlSource(',
    'loadCacheLine(', 'checkEclassSession(', 'loadVersion(', 'refresh('];
  for (const name of forbidden) {
    ok(!idx.includes(name), 'G-3 索引页不含原 async 方法 ' + name);
  }
  ok(idx.includes('void this.refreshAccountCard();'), 'G-3 onPageShow 只做本地快照刷新');
}

// ── G-4：副作用单点 + 仅点击触发（R1–R6）──
{
  const checks = [
    ['DdlSettingsPage', 'this.checkEclassSession()', 1, 'R3'],
    ['DdlSettingsPage', 'this.pullEclassDdl()', 1, 'R2'],
    ['ScoreSettingsPage', 'this.runScoreCheckNow()', 1, 'R1'],
    ['FreeClassroomSettingsPage', 'this.loadCampuses()', 1, 'R6'],
    ['StorageDiagnosticsPage', 'this.runDiag()', 1, 'R5'],
    ['AccountSettingsPage', 'SessionStore.logoutAll()', 1, 'R4']
  ];
  for (const [file, token, expected, tag] of checks) {
    const found = calledOnlyInClick(file, token);
    ok(found === expected, 'G-4 ' + tag + ' ' + token + ' 调用次数 = ' + expected + '（实际 ' + found + '）');
  }
  const ddl = page('DdlSettingsPage');
  ok(!lifecycleBody(ddl, 'aboutToAppear').includes('checkEclassSession('),
    'G-4 R3 不在 C4 aboutToAppear');
  ok(!lifecycleBody(ddl, 'onPageShow').includes('checkEclassSession('),
    'G-4 R3 不在 C4 onPageShow（Q3 去自动路径）');
  ok(ddl.includes('eclassReturnHint') && ddl.includes('刚从延河课堂登录页返回'),
    'G-4 Q3 等价路径：@State 提示条保留');
  ok(ddl.includes('@State eclassReturnHint'), 'G-4 eclassReturnHint 是 @State 而非 private');
  const allPages = readdirSync(ROOT).filter((f) => f.endsWith('.ets'));
  for (const file of allPages) {
    const body = src(ROOT + file);
    const life = lifecycleBody(body, 'aboutToAppear') + lifecycleBody(body, 'onPageShow');
    for (const danger of ['ScoreCheckRunner.check(', 'EclassSyncService.sync(',
      'EclassService.isSessionAlive(', 'JxzxProbe.run(', 'logoutAll(', 'getCampuses(']) {
      ok(!life.includes(danger), 'G-4 ' + file + ' 加载路径不含副作用 ' + danger);
    }
  }
}

// ── G-5：跨页单例不复制 / busy 局部 ──
{
  for (const name of SPLIT_PAGES) {
    const file = name + '.ets';
    const body = src(ROOT + file);
    if (name === 'ScheduleSettingsPage') {
      ok(body.includes('@StorageLink(STORAGE_TERM)'), 'G-5 STORAGE_TERM 仅在 C3 以 @StorageLink 订阅');
    } else {
      ok(!body.includes('STORAGE_TERM'), 'G-5 ' + file + ' 不重复 STORAGE_TERM');
    }
    if (name !== 'DdlSettingsPage') {
      ok(!body.includes('STORAGE_DDL_EPOCH'), 'G-5 ' + file + ' 不重复 STORAGE_DDL_EPOCH');
    }
    ok(!/AppStorage\.[A-Za-z]+\([^)]*busy/i.test(body), 'G-5 ' + file + ' 无全局 busy');
    ok(!body.includes('****'), 'G-5 ' + file + ' 不重复实现学号脱敏规则');
  }
  const classroom = src('entry/src/main/ets/data/ClassroomSettings.ts');
  ok(countOf(classroom, 'export const KEY_DEFAULT_CAMPUS:') === 1,
    'G-5 KEY_DEFAULT_CAMPUS 只在 data 层定义一次');
  const session = src('entry/src/main/ets/data/SessionStore.ts');
  ok(countOf(session, 'export function accountCardLabel(') === 1,
    'G-5 账号卡文案唯一格式化点只在 SessionStore');
}

// ── G-6：路由可达 + 每页返回栏 + pushUrl 带 .catch ──
{
  const registered = new Set(JSON.parse(readFileSync(MAIN_PAGES, 'utf8')).src);
  const newPages = ['AccountSettingsPage', 'AppearanceSettingsPage', 'ScheduleSettingsPage',
    'DdlSettingsPage', 'ScoreSettingsPage', 'FreeClassroomSettingsPage', 'PageEntriesPage',
    'CampusServicesPage', 'StorageDiagnosticsPage'];
  for (const name of newPages) {
    const body = page(name);
    ok(body.includes('router.back()'), 'G-6 ' + name + ' 有返回动作');
    // 2026-12-31 纸墨第三轮：返回栏从 Text('‹ 返回') 改为 ‹ 24 号放 44×44 热区 + a11y「返回」，
    // 断言改成查「热区 + 读屏文案」，不再钉旧字面量（否则注释里写旧文案就能骗过守卫）。
    ok(body.includes("Text('‹')") && body.includes("accessibilityText('返回')"),
      'G-6 ' + name + ' 有返回栏（‹ 44 热区 + a11y 返回）');
  }
  const allPages = readdirSync(ROOT).filter((f) => f.endsWith('.ets'));
  for (const file of allPages) {
    const ls = src(ROOT + file).split('\n');
    for (let i = 0; i < ls.length; i++) {
      if (!ls[i].includes('router.pushUrl(')) {
        continue;
      }
      const match = ls[i].match(/url:\s*([A-Za-z_][A-Za-z0-9_]*|'[^']+')/);
      if (match === null) {
        continue;
      }
      const token = match[1];
      let route = '';
      if (token.startsWith("'")) {
        route = token.substring(1, token.length - 1);
      } else if (Object.prototype.hasOwnProperty.call(Nav, token)) {
        route = Nav[token];
      }
      if (route.length > 0) {
        ok(registered.has(route), 'G-6 ' + file + ' 深链路由已注册 ' + route);
      }
    }
  }
  // .catch 约束只针对本次拆分涉及的页面（历史页面沿用既有写法，不在本次范围）。
  for (const name of SPLIT_PAGES) {
    const file = name + '.ets';
    const ls = src(ROOT + file).split('\n');
    for (let i = 0; i < ls.length; i++) {
      if (!ls[i].includes('router.pushUrl(')) {
        continue;
      }
      let nearCatch = false;
      for (let j = i; j < Math.min(ls.length, i + 6); j++) {
        if (ls[j].includes('.catch(')) {
          nearCatch = true;
          break;
        }
      }
      ok(nearCatch, 'G-6 ' + file + ' pushUrl 带 .catch（第 ' + (i + 1) + ' 行）');
    }
  }
}

console.log('pass=' + passed + ' fail=' + failures.length);
if (failures.length > 0) {
  console.error('G07-11 守卫失败 ' + failures.length + ' 条');
  process.exit(1);
}
console.log('ALL PASS  G07-11 六道守卫 pass=' + passed + ' fail=0');
