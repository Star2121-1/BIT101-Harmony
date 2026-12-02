/**
 * 社区消息中心只读服务（G06-P0-1/2）。
 *
 * 契约来自 Android `api/.../MessageApiService.kt`：
 * - `GET /messages/unread_nums` → {like,comment,follow,system}（四类分开计数）
 * - `GET /messages?type=&last_id=` → ResponseItem[]
 *
 * 红线：**本文件只发 GET，绝不发任何写请求**；系统消息已读等写能力本轮不接。
 * 总数不单独请求 `unread_num`，由 UI 对四类求和（对齐 MessageViewModel）。
 * 401 由 CommunityAuthService.getWithAuth 静默刷新一次处理，这里不重复。
 */

import { Context } from '@kit.AbilityKit';
import { CommunityAuthService } from './CommunityAuthService.ts';
import {
  MESSAGE_TYPES, MessageItem, UnreadCounts, parseMessages, parseUnreadNums
} from '../corelogic/MessageLogic.ts';
import { info, warn } from '../core/log/BitLog.ts';

export type MessageKind = 'ok' | 'needLogin' | 'failed';

export interface MessageListResult {
  kind: MessageKind;
  items: MessageItem[];
  message: string;
}

export interface UnreadResult {
  kind: MessageKind;
  nums: UnreadCounts;
  message: string;
}

function emptyNums(): UnreadCounts {
  return { like: 0, comment: 0, follow: 0, system: 0 };
}

export class MessageService {
  /**
   * 拉一页消息。type 必须是四类白名单之一（脏值回落 like，不让任意串进 URL）；
   * lastId<=0 表示首页（不传 last_id），>0 时作为触底锚点。
   */
  static async list(context: Context, type: string, lastId: number): Promise<MessageListResult> {
    const t: string = MESSAGE_TYPES.indexOf(type) >= 0 ? type : MESSAGE_TYPES[0];
    const parts: string[] = ['type=' + encodeURIComponent(t)];
    const anchor: number = Math.trunc(lastId);
    if (Number.isFinite(anchor) && anchor > 0) {
      parts.push('last_id=' + anchor.toString());
    }
    const path: string = '/messages?' + parts.join('&');
    try {
      const res = await CommunityAuthService.getWithAuth(context, path);
      if (res.status === 401) {
        return { kind: 'needLogin', items: [], message: '社区会话已失效，请登录' };
      }
      if (res.status < 200 || res.status >= 300) {
        warn('message list HTTP ' + res.status);
        return { kind: 'failed', items: [], message: '消息取数失败（HTTP ' + res.status + '）' };
      }
      const items: MessageItem[] = parseMessages(res.body);
      info('message list ok type=' + t + ' n=' + items.length);
      return { kind: 'ok', items: items, message: '' };
    } catch (e) {
      warn('message list fail: ' + JSON.stringify(e));
      return { kind: 'failed', items: [], message: '消息取数失败（网络或服务端）' };
    }
  }

  /** 四类分开未读数；失败/脏值一律返回全 0，不伪造徽标。 */
  static async unreadNums(context: Context): Promise<UnreadResult> {
    try {
      const res = await CommunityAuthService.getWithAuth(context, '/messages/unread_nums');
      if (res.status === 401) {
        return { kind: 'needLogin', nums: emptyNums(), message: '社区会话已失效，请登录' };
      }
      if (res.status < 200 || res.status >= 300) {
        warn('message unread_nums HTTP ' + res.status);
        return { kind: 'failed', nums: emptyNums(), message: '未读数取数失败（HTTP ' + res.status + '）' };
      }
      const nums: UnreadCounts = parseUnreadNums(res.body);
      info('message unread_nums ok');
      return { kind: 'ok', nums: nums, message: '' };
    } catch (e) {
      warn('message unread_nums fail: ' + JSON.stringify(e));
      return { kind: 'failed', nums: emptyNums(), message: '未读数取数失败（网络或服务端）' };
    }
  }
}
