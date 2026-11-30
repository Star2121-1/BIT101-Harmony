/**
 * 卡片点击 → App 内的落点（M8-6）。
 *
 * ## 为什么不能只「打开 App」
 * 用户看一眼卡片上的第 3 节课，点进去却落在课表首页还要自己找 —— 那就白点了。
 * 所以卡片把「当前页对应哪个内容」作为参数带进 want，App 起来后直接落到那个页签。
 *
 * ## 形状
 * 卡片侧：`postCardAction(this, { action:'router', bundleName, abilityName, params:{ bit101Content:'ddl' } })`
 * App 侧：`EntryAbility.onCreate` 读到参数 → `AppStorage['ui_open_content']` → `Index` 消费。
 *
 * ⚠️ 参数值只允许落在**已知内容 id** 上（未知值一律丢掉，不回落）：
 * 卡片 payload 来自 JSON 解析，脏值不能被当成导航指令。
 */

import { isKnownModule, isKnownTab, normalizeModule } from './shellNav.ts';

/** 卡片页 kind（与 `WidgetLogic.PageKind` 的字符串值一致）→ 内容 id。 */
export function contentIdForKind(kind: string): string {
  if (kind === 'COURSE') {
    return 'timetable';
  }
  if (kind === 'DDL') {
    return 'ddl';
  }
  if (kind === 'ACTIVITY') {
    return 'feed';
  }
  if (kind === 'SEAT') {
    return 'seat';
  }
  if (kind === 'STUDY') {
    return 'classroom';
  }
  // 认不出的 kind：落回课表（默认落地页），但仍然是个**明确**的值
  return 'timetable';
}

/**
 * 校验外来参数是否为合法内容 id。
 * @returns 合法则返回规范化后的值，非法返回空串（调用方据此忽略）
 */
export function sanitizeContentId(raw: string): string {
  const s: string = raw.trim();
  if (s.length === 0) {
    return '';
  }
  if (isKnownTab(s)) {
    return s;
  }
  if (isKnownModule(s)) {
    return normalizeModule(s);
  }
  return '';
}

/** 卡片动作用的 param 键（卡片侧与 App 侧两个常量必须一致，单独抽出来防手写错）。 */
export const KEY_CARD_CONTENT: string = 'bit101Content';

/** F03：卡片条目级定位键（want 参数）。 */
export const KEY_CARD_FOCUS: string = 'bit101Focus';
/** `AppStorage` 里传递条目级定位目标的键（EntryAbility 写、目标页读并清空）。 */
export const STORAGE_OPEN_FOCUS: string = 'ui_open_focus';

/**
 * 校验 focusKey：只认 `ddl:<uid>`、`course:<课名>`、`exam:<课名>`、`activity:<id>` 四种前缀，
 * 长度上限 200（卡片 payload 来自 JSON，脏值不能被当导航指令）。
 */
export function sanitizeFocusKey(raw: string): string {
  const s: string = raw.trim();
  if (s.length === 0 || s.length > 200) {
    return '';
  }
  const colon: number = s.indexOf(':');
  if (colon <= 0) {
    return '';
  }
  const prefix: string = s.substring(0, colon);
  if (prefix !== 'ddl' && prefix !== 'course' && prefix !== 'exam' && prefix !== 'activity') {
    return '';
  }
  return s;
}

/** `AppStorage` 里传递深链目标的键（EntryAbility 写、Index 读并清空）。 */
export const STORAGE_OPEN_CONTENT: string = 'ui_open_content';

/**
 * F06：卡片「一键预约」的 want 参数键。
 * ⚠️ 卡片点击**不等于**下单：只把本地任务 id 带进 App，目标页必须再让用户本人确认。
 */
export const KEY_CARD_RESERVE: string = 'bit101QuickReserve';
/** `AppStorage` 里传递一键预约目标任务的键（EntryAbility 写、SeatPage @Watch 读）。 */
export const STORAGE_OPEN_RESERVE: string = 'ui_open_seat_quick';

/**
 * 校验卡片带来的座位任务 id：只允许 `[A-Za-z0-9_-]`，1~64 位。
 * 卡片 payload 来自 JSON，脏值不能变成导航/预约指令；非法一律返回空串。
 */
export function sanitizeQuickReserveTaskId(raw: string): string {
  const s: string = raw.trim();
  if (s.length === 0 || s.length > 64) {
    return '';
  }
  if (!/^[A-Za-z0-9_-]+$/.test(s)) {
    return '';
  }
  return s;
}
