/**
 * 社区消息中心纯逻辑（G06-P0-1/2）——零 @kit.* 依赖，可离线单测。
 *
 * 契约来自 Android：
 * - `api/.../MessageApiService.kt`：`GET /messages/unread_nums` → {like,comment,follow,system}、
 *   `GET /messages?type=&last_id=` → ResponseItem[]；本模块**不请求**总数 `unread_num`。
 * - `features/message/.../MessageViewModel.kt`：默认 LIKE tab；四类未读**求和**；
 *   `lastID` 触底分页，loading 门闩；切 tab 缓存不重拉。
 * - `features/message/.../MessageScreen.kt`：actionText / objLabel / readableTime。
 *
 * 红线：只读。本文件没有任何写请求、没有任何副作用 API。
 */

/** 四类消息（顺序即 UI tab 顺序，对齐 Android messageTypes）。 */
export const MESSAGE_TYPES: string[] = ['like', 'comment', 'follow', 'system'];

/** 三态文案（空 / 失败 / 需登录），互不相同，页面只引用常量不另造字符串。 */
export const MSG_EMPTY: string = '暂无消息';
export const MSG_FAILED: string = '消息取数失败';
export const MSG_NEED_LOGIN: string = '社区会话已失效，请登录';

/** 消息发起人（服务端 fromUser 收敛后的字段）。 */
export interface MessageUser {
  /** 字符串形式 id，交给 MessageDeepLink 白名单校验。 */
  id: string;
  /** 展示名：nickname 优先，回落 username；都没有则空串。 */
  name: string;
}

/** 单条消息（对齐 Android ResponseItem：fromUser/id/linkObj/obj/text/updateTime）。 */
export interface MessageItem {
  id: number;
  fromUser: MessageUser;
  linkObj: string;
  obj: string;
  text: string;
  updateTime: string;
}

/** 四类未读数（对齐 GET /messages/unread_nums 的返回字段）。 */
export interface UnreadCounts {
  like: number;
  comment: number;
  follow: number;
  system: number;
}

/** last_id 翻页门闩入参。 */
export interface MessagePageInput {
  lastId: number;
  loading: boolean;
  hasMore: boolean;
}

/** 非负整数归一：脏值一律 0，不让服务端脏数据把徽标算成负数/NaN。 */
function countOf(value: Object | undefined): number {
  if (typeof value === 'number') {
    const n: number = value as number;
    return Number.isFinite(n) && n > 0 ? Math.trunc(n) : 0;
  }
  if (typeof value === 'string') {
    const n: number = Number((value as string).trim());
    return Number.isFinite(n) && n > 0 ? Math.trunc(n) : 0;
  }
  return 0;
}

/** id 归一：服务端 id 可能是 number 或数字字符串，只收正整数。 */
function idOf(value: Object | undefined): number {
  if (typeof value === 'number') {
    const n: number = value as number;
    return Number.isSafeInteger(n) && n > 0 ? n : 0;
  }
  if (typeof value === 'string') {
    const s: string = (value as string).trim();
    if (!/^[0-9]+$/.test(s) || (s.length > 1 && s.charAt(0) === '0')) {
      return 0;
    }
    const n: number = Number(s);
    return Number.isSafeInteger(n) && n > 0 ? n : 0;
  }
  return 0;
}

/** 字符串字段归一（null / 非字符串一律空串，不让脏值进 UI）。 */
function textOf(value: Object | undefined): string {
  return typeof value === 'string' ? value as string : '';
}

/**
 * 解析消息数组响应体；坏 JSON / 非数组返回空；**逐条丢脏**，一条坏数据不毁整页。
 */
export function parseMessages(body: string): MessageItem[] {
  const out: MessageItem[] = [];
  let arr: Object[] = [];
  try {
    const parsed: Object = JSON.parse(body) as Object;
    if (!Array.isArray(parsed)) {
      return out;
    }
    arr = parsed as Object[];
  } catch (e) {
    return out;
  }
  for (const raw of arr) {
    if (raw === null || raw === undefined || typeof raw !== 'object' || Array.isArray(raw)) {
      continue;
    }
    const o: Record<string, Object> = raw as Record<string, Object>;
    const id: number = idOf(o['id']);
    if (id === 0) {
      continue;
    }
    const u: Object | undefined = o['fromUser'];
    let userId: string = '';
    let userName: string = '';
    if (u !== null && u !== undefined && typeof u === 'object') {
      const uo: Record<string, Object> = u as Record<string, Object>;
      const uid: number = idOf(uo['id']);
      userId = uid > 0 ? uid.toString() : '';
      userName = textOf(uo['nickname']);
      if (userName.length === 0) {
        userName = textOf(uo['username']);
      }
    }
    out.push({
      id: id,
      fromUser: { id: userId, name: userName },
      linkObj: textOf(o['linkObj']),
      obj: textOf(o['obj']),
      text: textOf(o['text']),
      updateTime: textOf(o['updateTime'])
    });
  }
  return out;
}

/**
 * 解析四类未读响应体；缺字段/脏值按 0 处理。**只读 like/comment/follow/system**，
 * 不读也不请求总数 unread_num（总数一律本地求和）。
 */
export function parseUnreadNums(body: string): UnreadCounts {
  const zero: UnreadCounts = { like: 0, comment: 0, follow: 0, system: 0 };
  try {
    const o: Record<string, Object> = JSON.parse(body) as Record<string, Object>;
    if (o === null || typeof o !== 'object' || Array.isArray(o)) {
      return zero;
    }
    return {
      like: countOf(o['like']),
      comment: countOf(o['comment']),
      follow: countOf(o['follow']),
      system: countOf(o['system'])
    };
  } catch (e) {
    return zero;
  }
}

/** 四类求和（Android MessageViewModel 的 total = like+comment+follow+system）。 */
export function sumUnread(like: number, comment: number, follow: number, system: number): number {
  return countOf(like as Object) + countOf(comment as Object) +
    countOf(follow as Object) + countOf(system as Object);
}

/** tab 未读徽标文案：0 不显示，>99 折叠为 99+（与通知页徽标一致）。 */
export function unreadBadge(count: number): string {
  const n: number = countOf(count as Object);
  if (n === 0) {
    return '';
  }
  return n > 99 ? '99+' : n.toString();
}

/** tab 文案（对齐 Android messageTypes 的中文标签）。 */
export function typeLabel(type: string): string {
  switch (type) {
    case 'like': return '点赞';
    case 'comment': return '评论';
    case 'follow': return '关注';
    case 'system': return '系统';
    default: return '';
  }
}

/** 动作文案（Android actionText）：宾语由 objLabel 另给，拼起来即「赞了你的帖子」。 */
export function actionText(type: string): string {
  switch (type.trim().toLowerCase()) {
    case 'like': return '赞了你的';
    case 'comment': return '评论了你的';
    case 'follow': return '关注了你';
    case 'system': return '系统消息';
    default: return '';
  }
}

/** 宾语文案（Android objLabel）：只认前缀，脏值不显示，不拼接任意服务端串。 */
export function objLabel(obj: string): string {
  const s: string = (obj === null || obj === undefined) ? '' : obj.trim();
  if (s.indexOf('poster') === 0) {
    return '帖子';
  }
  if (s.indexOf('comment') === 0) {
    return '评论';
  }
  if (s.indexOf('user') === 0) {
    return '用户';
  }
  return '';
}

/**
 * 时间可读化。服务端 updateTime 形如 `2026-12-03 10:20:30`；
 * nowMs 显式入参便于离线单测（不读系统时钟就能断言）。无法解析则原样截断回显。
 */
export function readableTime(raw: string | null | undefined, nowMs: number = Date.now()): string {
  if (raw === null || raw === undefined) {
    return '';
  }
  const s: string = String(raw).trim();
  if (s.length === 0) {
    return '';
  }
  const m: RegExpMatchArray | null =
    s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?/);
  if (m === null) {
    return s.length <= 16 ? s : s.substring(0, 16);
  }
  const year: number = Number(m[1]);
  const month: number = Number(m[2]);
  const day: number = Number(m[3]);
  const hour: number = m[4] === undefined ? 0 : Number(m[4]);
  const minute: number = m[5] === undefined ? 0 : Number(m[5]);
  const second: number = m[6] === undefined ? 0 : Number(m[6]);
  const at: number = new Date(year, month - 1, day, hour, minute, second).getTime();
  if (!Number.isFinite(at)) {
    return s.substring(0, 16);
  }
  const diff: number = Math.max(0, (Number.isFinite(nowMs) ? nowMs : Date.now()) - at);
  if (diff < 60000) {
    return '刚刚';
  }
  if (diff < 3600000) {
    return Math.floor(diff / 60000).toString() + '分钟前';
  }
  if (diff < 86400000) {
    return Math.floor(diff / 3600000).toString() + '小时前';
  }
  if (diff < 172800000) {
    return '昨天';
  }
  const mm: string = month < 10 ? '0' + month.toString() : month.toString();
  const dd: string = day < 10 ? '0' + day.toString() : day.toString();
  return mm + '-' + dd;
}

/** 切 tab 门闩：只在白名单类型且本类未加载过时拉数（缓存命中不重拉）。 */
export function shouldLoad(type: string, loaded: boolean): boolean {
  return MESSAGE_TYPES.indexOf(type) >= 0 && !loaded;
}

/**
 * 触底翻页门闩：loading/无更多/无合法 lastId 一律不取；
 * 通过则返回**规范化后的 lastId**（页面据此请求 last_id）。
 */
export function nextMessagePage(input: MessagePageInput): number | null {
  if (input === null || input === undefined || input.loading || !input.hasMore) {
    return null;
  }
  const n: number = Math.trunc(input.lastId);
  if (!Number.isFinite(n) || n <= 0) {
    return null;
  }
  return n;
}

/** 追加分页并按 id 去重保序：旧列表顺序不变，新条目只追加未出现过的 id。 */
export function mergeMessages(oldItems: MessageItem[], freshItems: MessageItem[]): MessageItem[] {
  const out: MessageItem[] = [];
  const seen: number[] = [];
  const src: MessageItem[] = (oldItems === null || oldItems === undefined) ? [] : oldItems;
  const add: MessageItem[] = (freshItems === null || freshItems === undefined) ? [] : freshItems;
  for (const m of src) {
    if (m !== null && m !== undefined && m.id > 0 && seen.indexOf(m.id) < 0) {
      seen.push(m.id);
      out.push(m);
    }
  }
  for (const m of add) {
    if (m !== null && m !== undefined && m.id > 0 && seen.indexOf(m.id) < 0) {
      seen.push(m.id);
      out.push(m);
    }
  }
  return out;
}
