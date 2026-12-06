/**
 * 社区消息中心单测（G06-P0-1/2/3）。
 *
 * 判据全部可证伪：Android 参照独立硬编码（不复用本方常量当期望值）、
 * 纯逻辑逐值断言、源码静态守卫（只读/入口/三态/ArkTS 纪律）、
 * 深链脏值与 FOLLOW 兜底。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  MESSAGE_TYPES, MSG_EMPTY, MSG_FAILED, MSG_NEED_LOGIN,
  parseMessages, parseUnreadNums, sumUnread, unreadBadge, typeLabel,
  actionText, objLabel, readableTime, shouldLoad, nextMessagePage, mergeMessages
} from '../entry/src/main/ets/corelogic/MessageLogic.ts';
import {
  parseTarget, messageTarget, pageOfTarget, NO_TARGET
} from '../entry/src/main/ets/corelogic/MessageDeepLink.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
const ok = (cond, name) => { assert.ok(cond, name); pass++; };
const eq = (a, b, name) => { assert.equal(a, b, name); pass++; };
const deep = (a, b, name) => { assert.deepEqual(a, b, name); pass++; };
const code = (rel) => readFileSync(join(root, rel), 'utf8');

const LOGIC = 'entry/src/main/ets/corelogic/MessageLogic.ts';
const SERVICE = 'entry/src/main/ets/service/MessageService.ts';
const PAGE = 'entry/src/main/ets/pages/MessagePage.ets';
const COMMUNITY = 'entry/src/main/ets/pages/CommunityPage.ets';
const ME = 'entry/src/main/ets/pages/MePage.ets';
const PAGES_JSON = 'entry/src/main/resources/base/profile/main_pages.json';
const APP_JSON = 'AppScope/app.json5';

console.log('=== 1. Android 独立参照（硬编码，不复用本方常量当期望值）===');
// 来源：Android MessageViewModel.messageTypes / MessageViewModel.kt:44-55,100-109
const ANDROID_TYPES = ['LIKE', 'COMMENT', 'FOLLOW', 'SYSTEM'];
eq(MESSAGE_TYPES.length, ANDROID_TYPES.length, '四类 tab 数量 = Android messageTypes');
eq(MESSAGE_TYPES.join(','), ANDROID_TYPES.map((s) => s.toLowerCase()).join(','),
  '四类顺序 = Android LIKE/COMMENT/FOLLOW/SYSTEM');

// 来源：Android MessageScreen.actionText（逐一硬编码，独立期望值）
const ANDROID_ACTION = {
  LIKE: '赞了你的', COMMENT: '评论了你的', FOLLOW: '关注了你', SYSTEM: '系统消息'
};
for (const t of ANDROID_TYPES) {
  eq(actionText(t.toLowerCase()), ANDROID_ACTION[t],
    'actionText ' + t + ' = Android 文案');
}
eq(actionText('junk'), '', '未知 type 动作文案为空');
eq(actionText(' LIKE '), '赞了你的', '动作文案容忍空白与大小写');

// 来源：Android MessageScreen.objLabel
const ANDROID_OBJ = { poster: '帖子', comment: '评论', user: '用户' };
for (const k of Object.keys(ANDROID_OBJ)) {
  eq(objLabel(k + '123'), ANDROID_OBJ[k], 'objLabel ' + k + ' = Android 文案');
}
eq(objLabel('junk123'), '', '未知 obj 前缀不显示');
eq(objLabel(''), '', '空 obj 不显示');
eq(typeLabel('like'), '点赞', 'tab 文案：点赞');
eq(typeLabel('system'), '系统', 'tab 文案：系统');

console.log('\n=== 2. 四类未读求和（不请求总数 unread_num）===');
eq(sumUnread(1, 2, 3, 4), 10, 'Android 独立参照 like=1/comment=2/follow=3/system=4 ⇒ 10');
eq(sumUnread(0, 0, 0, 0), 0, '全零 = 0');
eq(sumUnread(-5, 2, NaN, 3), 5, '负/NaN 脏值归零，不污染总数');
eq(sumUnread('7', 2, 3, 4), 16, '字符串数字可归一');
eq(unreadBadge(0), '', '0 不显示徽标');
eq(unreadBadge(9), '9', '小计数直显');
eq(unreadBadge(100), '99+', '大计数折叠 99+');

const svc = code(SERVICE);
const page = code(PAGE);
ok(!/\/messages\/unread_num(?!s)/.test(svc), '服务无单数 unread_num 请求串');
ok(!/\/messages\/unread_num(?!s)/.test(page), '页面无单数 unread_num 请求串');
ok(svc.includes("'/messages/unread_nums'"), '服务请求四类分开计数 /messages/unread_nums');
ok(page.includes('sumUnread('), '页面总数由四类求和得出');
ok(page.includes('this.totalUnread()'), '页面展示求和后的总数');

console.log('\n=== 3. 纯逻辑：解析 / 门闩 / 分页 / 去重 / 时间 ===');
{
  const body = JSON.stringify([
    {
      id: 11, fromUser: { id: 7, nickname: '小明' }, linkObj: 'poster22', obj: 'poster22',
      text: '给个赞', updateTime: '2026-12-03 10:00:00'
    },
    {
      id: '12', fromUser: { id: '8', username: 'bob' }, linkObj: '', obj: 'user9',
      text: '关注你', updateTime: '2026-12-02 09:00:00'
    }
  ]);
  const items = parseMessages(body);
  eq(items.length, 2, '两条消息解析成功');
  eq(items[0].id, 11, '数字 id 保持');
  eq(items[1].id, 12, '字符串 id 归一成数字');
  eq(items[0].fromUser.name, '小明', 'nickname 优先');
  eq(items[1].fromUser.name, 'bob', '无 nickname 回落 username');
  eq(items[0].linkObj, 'poster22', 'linkObj 保留');

  const dirty = JSON.stringify([
    null, 'junk', { id: 0, text: 'bad' }, { id: 'abc', text: 'bad' },
    { id: 13, text: 'ok', fromUser: { id: 3 } }
  ]);
  eq(parseMessages(dirty).length, 1, '坏条目逐条丢（null/串/id=0/非数字/缺 user 不影响好条目）');
  eq(parseMessages(dirty)[0].id, 13, '保留的是好条目');
  eq(parseMessages('not json').length, 0, '坏 JSON 返回空');
  eq(parseMessages('{}').length, 0, '非数组返回空');
  eq(parseMessages('{"msg":"请先登录awa"}').length, 0, '错误响应体不误判成消息');

  const unread = parseUnreadNums('{"like":1,"comment":"2","follow":3,"system":-4,"extra":99}');
  deep(unread, { like: 1, comment: 2, follow: 3, system: 0 },
    '四类未读解析（字符串归一、负数归零、不读 extra）');
  eq(sumUnread(unread.like, unread.comment, unread.follow, unread.system), 6,
    '解析结果求和正确');
  deep(parseUnreadNums('bad json'), { like: 0, comment: 0, follow: 0, system: 0 },
    '坏未读响应返回全零');
}

{
  ok(shouldLoad('like', false), '未加载的 LIKE 需要拉数');
  ok(shouldLoad('system', false), '未加载的 SYSTEM 需要拉数');
  ok(!shouldLoad('like', true), '已加载 tab 不重拉（缓存命中）');
  ok(!shouldLoad('bogus', false), '非白名单 type 不拉数');
  ok(!shouldLoad('', false), '空 type 不拉数');

  eq(nextMessagePage({ lastId: 42, loading: false, hasMore: true }), 42, '触底返回末项 id');
  eq(nextMessagePage({ lastId: 42, loading: true, hasMore: true }), null, 'loading 门闩拦重复请求');
  eq(nextMessagePage({ lastId: 42, loading: false, hasMore: false }), null, '无更多不取');
  eq(nextMessagePage({ lastId: 0, loading: false, hasMore: true }), null, '无锚点不取');
  eq(nextMessagePage({ lastId: -3, loading: false, hasMore: true }), null, '脏锚点不取');
  eq(nextMessagePage({ lastId: 2.9, loading: false, hasMore: true }), 2, '小数锚点截断');

  const a = { id: 1, fromUser: { id: '1', name: 'a' }, linkObj: '', obj: '', text: '', updateTime: '' };
  const b = { id: 2, fromUser: { id: '2', name: 'b' }, linkObj: '', obj: '', text: '', updateTime: '' };
  const dup = { id: 1, fromUser: { id: '1', name: 'new' }, linkObj: '', obj: '', text: '', updateTime: '' };
  deep(mergeMessages([a], [dup, b]).map((m) => m.id), [1, 2], '按 id 去重保序（旧在前新在后）');
  deep(mergeMessages([], [b, dup, b]).map((m) => m.id), [2, 1], '新页内部也去重');
  eq(mergeMessages([a], [dup])[0].fromUser.name, 'a', '重复 id 保留先到者');
}

{
  const now = new Date(2026, 11, 3, 10, 30, 0).getTime();
  eq(readableTime('2026-12-03 10:29:30', now), '刚刚', '一分钟内的相对时间');
  eq(readableTime('2026-12-03 10:00:00', now), '30分钟前', '分钟级相对时间');
  eq(readableTime('2026-12-03 08:00:00', now), '2小时前', '小时级相对时间');
  eq(readableTime('2026-12-02 09:00:00', now), '昨天', '昨天的相对时间');
  eq(readableTime('2026-11-01 09:00:00', now), '11-01', '更早显示月日');
  eq(readableTime('', now), '', '空时间不显示');
  eq(readableTime('junk-long-string-value', now), 'junk-long-string', '脏时间截断回显不崩');
}

console.log('\n=== 4. 深链脏值与 FOLLOW 兜底（复用 MessageDeepLink，独立断言）===');
deep(parseTarget('poster_abc'), NO_TARGET, 'poster_abc → 空落点');
deep(parseTarget('poster-1'), NO_TARGET, '负数 → 空落点');
deep(parseTarget('poster0'), NO_TARGET, 'poster0 → 空落点');
deep(parseTarget('user_abc'), NO_TARGET, 'user_abc → 空落点');
deep(messageTarget('follow', null, null, '55'), { kind: 'user', id: '55' },
  'FOLLOW → fromUser.id 兜底');
deep(messageTarget('FOLLOW', '', '', '66'), { kind: 'user', id: '66' },
  'FOLLOW 大写也兜底');
deep(messageTarget('follow', 'junk', 'junk', 'abc'), NO_TARGET,
  'FOLLOW 但 fromUser 脏 → 不跳');
deep(messageTarget('like', null, null, '77'), NO_TARGET,
  'LIKE 无 obj 不用 fromUser 兜底');
eq(pageOfTarget({ kind: 'poster', id: '123' }), 'pages/WebShellPage', '帖子 → Web 壳');
eq(pageOfTarget({ kind: 'user', id: '456' }), 'pages/CommunityPage', '用户 → 社区页');
eq(pageOfTarget(NO_TARGET), '', '空落点 → 停留消息页');
ok(page.includes('messageTarget(') && page.includes('pageOfTarget('),
  '页面接线深链纯逻辑（不重写解析）');
ok(page.includes("url: 'https://bit101.flwfdd.xyz/posters/' + target.id"),
  'poster 深链 URL 与 CommunityPage 详情对齐');
ok(page.includes('params: { fromUser: target.id }'),
  'user 深链带白名单 id（CommunityPage 当前未消费，真机待验）');

console.log('\n=== 5. 只读静态守卫（禁写服务调用 / ArkTS 纪律）===');
for (const rel of [SERVICE, PAGE]) {
  const s = code(rel);
  ok(!/postWithAuth/.test(s), rel + ' 禁 postWithAuth');
  ok(!/messages\/system/.test(s), rel + ' 禁 /messages/system');
  ok(!/\bPOST\b/.test(s), rel + ' 禁任何写请求字面量');
  ok(!/CommunityWriteService|markRead|sendSms|sendSmsCode|reportPost|likePoster/.test(s),
    rel + ' 禁写服务调用');
}
ok(svc.includes('CommunityAuthService.getWithAuth('), '消息服务走鉴权 GET 封装');
ok(page.includes('MessageService.list(') && page.includes('MessageService.unreadNums('),
  '页面只调两个只读服务方法');
ok(!/Object\.assign/.test(page), '页面禁 Object.assign');
ok(!/:\s*Record<string/.test(page), '页面禁动态 Record 类型注解');
ok(page.includes('.onReachEnd(') && !page.includes('onReachEnded'),
  '列表触底挂 onReachEnd（ArkUI 正确 API）');
ok(page.includes('nextMessagePage({'), '翻页门闩由纯函数判定');
ok(page.includes('mergeMessages('), '翻页追加按 id 去重');

// build() 内禁 const/let：从 build() 起做大括号配对切片
{
  const start = page.indexOf('  build() {');
  ok(start > 0, '页面存在 build() 方法');
  const open = page.indexOf('{', start);
  let depth = 0;
  let end = -1;
  for (let i = open; i < page.length; i++) {
    if (page[i] === '{') {
      depth++;
    } else if (page[i] === '}') {
      depth--;
      if (depth === 0) {
        end = i;
        break;
      }
    }
  }
  ok(end > open, 'build() 大括号配对成功');
  const buildBody = page.slice(start, end);
  ok(!/\b(const|let)\b/.test(buildBody), 'build() 内禁 const/let');
  ok(buildBody.includes('ForEach(MESSAGE_TYPES,'), '四个 tab 条件渲染（不用 Tabs 懒加载）');
  ok(buildBody.includes('this.curList()'), '列表绑定具名 getter 缓存');
}

console.log('\n=== 6. 具名 @State 与入口守卫 ===');
{
  const names = [
    'likeItems', 'commentItems', 'followItems', 'systemItems',
    'likeLoaded', 'commentLoaded', 'followLoaded', 'systemLoaded',
    'likeUnread', 'commentUnread', 'followUnread', 'systemUnread',
    'activeType', 'lastId', 'loading', 'hasMore', 'stateKind', 'msg'
  ];
  for (const n of names) {
    ok(page.includes('@State ' + n + ':'), '具名 @State ' + n);
  }
  ok(page.includes('private curList()') && page.includes('private curLoaded(type: string)'),
    'getter 内 switch 取缓存字段');

  // A1：精确串全文唯一，防「随便匹配一个 accessibilityText('消息') 就假绿」
  const me = code(ME);
  const msgHits = me.match(/accessibilityText\('消息'\)/g) || [];
  eq(msgHits.length, 1, "A1 accessibilityText('消息') 精确串全文唯一");
  const msgAt = me.indexOf("accessibilityText('消息')");
  ok(msgAt > 0, 'A1 定位消息入口');

  // A2：从精确串回溯到最近的 ic_bell 图标，双特征锁定图标块
  const bellAt = me.lastIndexOf("Image($rawfile('icons/ic_bell.svg'))", msgAt);
  ok(bellAt > 0 && bellAt < msgAt, 'A2 消息入口锚定 ic_bell 图标');
  const nextImageAt = me.indexOf("Image($rawfile(", msgAt);
  const bellBlock = me.slice(bellAt, nextImageAt > msgAt ? nextImageAt : msgAt + 600);
  const msgNav = bellBlock.match(/router\.pushUrl\(\{\s*url:\s*'([^']+)'/);
  const msgTarget = msgNav === null ? '' : msgNav[1];
  // A3：图标块内只指向 MessagePage，不含 NotifyListPage
  eq(msgTarget, 'pages/MessagePage', 'A3 消息图标 pushUrl → MessagePage');
  ok(!bellBlock.includes('pages/NotifyListPage'), 'A3 消息图标块不含 NotifyListPage');

  // B1：通知入口精确串唯一（源码注释里有多处「通知」字样，宽松 includes 会假绿）
  const notifyHits = me.match(/accessibilityText\('通知'\)/g) || [];
  eq(notifyHits.length, 1, "B1 accessibilityText('通知') 精确串全文唯一");
  const notifyAt = me.indexOf("accessibilityText('通知')");
  ok(notifyAt > 0, 'B1 定位通知入口');
  const notifyBlock = me.slice(notifyAt, notifyAt + 500);
  const notifyNav = notifyBlock.match(/router\.pushUrl\(\{\s*url:\s*'([^']+)'/);
  const notifyTarget = notifyNav === null ? '' : notifyNav[1];
  // B2：通知入口仍指向 NotifyListPage
  eq(notifyTarget, 'pages/NotifyListPage', 'B2 通知入口 pushUrl → NotifyListPage');
  // B3：通知入口不指向消息页；与 A3  conjunction 证明两入口不顶替。
  // 注意：这里不反向依赖 A 块目标，保证「只改坏 A3」时 B/C/D 仍绿（独立可证伪）。
  ok(notifyTarget !== 'pages/MessagePage', 'B3 通知入口不指向消息页（两入口不顶替）');

  const routes = JSON.parse(readFileSync(join(root, PAGES_JSON), 'utf8'));
  const list = routes.src || [];
  ok(list.includes('pages/MessagePage'), 'MessagePage 已登记路由');
  ok(list.includes('pages/NotifyListPage'), 'NotifyListPage 路由保留');
  ok(list.includes('pages/CommunityPage') && list.includes('pages/WebShellPage'),
    '深链落点页均在路由白名单');

  // D：消息页/通知页职责不串台
  ok(page.includes('getMessages'), 'D MessagePage 对齐 Android getMessages');
  for (const label of ['点赞', '评论', '关注', '系统']) {
    ok(page.includes(label), 'D MessagePage 四类 tab 文案：' + label);
  }
  const notifyPage = code('entry/src/main/ets/pages/NotifyListPage.ets');
  ok(!notifyPage.includes('getMessages'), 'D NotifyListPage 无 getMessages');
  ok(!notifyPage.includes('/messages'), 'D NotifyListPage 无 /messages');

  const app = readFileSync(join(root, APP_JSON), 'utf8');
  const vc = Number(/\"versionCode\"\s*:\s*(\d+)/.exec(app)?.[1] ?? 0);
  ok(vc >= 67, 'versionCode >= 67（G06 落地基线，只增不减）');
  const vn = /\"versionName\"\s*:\s*\"1\.0\.0-alpha\.(\d+)\"/.exec(app);
  ok(vn !== null && Number(vn[1]) === vc, 'versionName alpha.N 与 versionCode 一致');
}

console.log('\n=== 7. 三态文案分离 ===');
{
  ok(MSG_EMPTY === '暂无消息', '空态文案');
  ok(MSG_FAILED === '消息取数失败', '失败态文案');
  ok(MSG_NEED_LOGIN === '社区会话已失效，请登录', '需登录态文案');
  ok(MSG_EMPTY !== MSG_FAILED && MSG_FAILED !== MSG_NEED_LOGIN && MSG_EMPTY !== MSG_NEED_LOGIN,
    '三态文案互不相同');
  for (const name of ['MSG_EMPTY', 'MSG_FAILED', 'MSG_NEED_LOGIN']) {
    ok(page.includes(name), '页面引用 ' + name);
  }
  const logic = code(LOGIC);
  ok(logic.includes("'暂无消息'") && logic.includes("'消息取数失败'") &&
    logic.includes("'社区会话已失效，请登录'"), '三态常量在纯逻辑层定义');
}

console.log('\nALL PASS pass=' + pass + ' fail=0');
process.exit(0);
