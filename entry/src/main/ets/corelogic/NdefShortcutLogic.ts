/**
 * NDEF 贴纸快捷载荷的**只读**解析（N09，纯逻辑，零 `@kit` 依赖）。
 *
 * ## 载荷格式（与 Android 侧**逐字节兼容**，这样 Android 写好的贴纸在鸿蒙直接可用）
 * ```
 * bit101://nfc/shortcut?to=<contentId>
 * ```
 * 前缀 `bit101://nfc/shortcut?`、参数名 `to`。带额外参数（`v=2` 之类）**不拒绝**：
 * 只取第一个 `to=`，其余忽略（Q5 口径，与 Android `decode` 行为一致）。
 *
 * ## ⚠️ 只做读方向：本文件**没有**（也不许有）把 contentId 编成载荷的函数
 * Android 侧有一个「把 contentId 编成贴纸载荷」的函数（写贴纸时用），鸿蒙写方向是红线（R-2）：
 * 任何 NDEF 写入、格式化贴纸、待写队列的调用一律不得出现在源码里。
 * `tools/test-ndefshortcut.mjs` 有一条静态守卫盯着这里，手滑补上就会红。
 *
 * ## 为什么 `decode` 返回 `''` 而不是 `null`
 * ArkTS 侧少一层可空判断：调用方拿到空串就是「不是我们的贴纸」，不需要再 `=== null`。
 * **不要在别处对 `decode` 的返回值写 `=== null` 判断**（永远不会成立，是死分支）。
 *
 * ## 白名单**派生**，不手抄（N09-b）
 * 来源是 `shellNav.NAV_MODULES`(6 模块) + `shellNav.SCHEDULE_TABS`(5 页签)。
 * 手抄第二份清单一定会漂移，症状是「同样的动作卡片能跳、贴纸跳不了」——
 * `tools/test-ndefshortcut.mjs` 的 C3 漂移守卫专门钉这一点。
 * `pages/ScorePage` **刻意不在**白名单内（Q2：贴卡不产生登录态，跳成绩页大概率是空态）。
 */

import { NAV_MODULES, SCHEDULE_TABS, moduleFullName } from './shellNav.ts';

/** 本应用的私有 scheme（外部 URL 贴纸一律不认）。 */
export const SHORTCUT_SCHEME: string = 'bit101';
/** 完整前缀（含 `?`）：缺 `?` 就等于缺 `to`，直接判否。 */
export const SHORTCUT_PREFIX: string = 'bit101://nfc/shortcut?';
/** 目标参数名。 */
export const SHORTCUT_PARAM: string = 'to';

/** 白名单里的一项：内容 id + 人话目标名。 */
export interface ShortcutTarget {
  contentId: string;
  /** 人话目标名（页签取 `SCHEDULE_TABS.label`，模块取 `shellNav.moduleFullName`）。 */
  label: string;
}

/**
 * 白名单全量（**派生**，顺序 = 6 模块在前、5 页签在后）。
 * 顺序即 chips 渲染顺序，也是 `whitelist()` 的比对顺序。
 */
export function targets(): ShortcutTarget[] {
  const out: ShortcutTarget[] = [];
  for (let i = 0; i < NAV_MODULES.length; i++) {
    const key: string = NAV_MODULES[i].key;
    const item: ShortcutTarget = { contentId: key, label: moduleFullName(key) };
    out.push(item);
  }
  for (let i = 0; i < SCHEDULE_TABS.length; i++) {
    const key: string = SCHEDULE_TABS[i].key;
    const item: ShortcutTarget = { contentId: key, label: SCHEDULE_TABS[i].label };
    out.push(item);
  }
  return out;
}

/** `targets()` 的 contentId 投影，仅供漂移守卫单测比对（C3）。 */
export function whitelist(): string[] {
  const all: ShortcutTarget[] = targets();
  const out: string[] = [];
  for (let i = 0; i < all.length; i++) {
    out.push(all[i].contentId);
  }
  return out;
}

/** contentId 是否在白名单内。 */
export function isSupported(contentId: string): boolean {
  if (contentId.length === 0) {
    return false;
  }
  return whitelist().indexOf(contentId) >= 0;
}

/**
 * 载荷 → contentId。
 *
 * 以下任一情况返回 `''`（不是 `null`）：空载荷 / 不是 `bit101://nfc/shortcut?` /
 * 缺 `to` / `to` 为空 / `to` 不在白名单。
 *
 * 额外参数一律忽略（`?v=2&to=schedule` 与 `?to=schedule&v=2` 都认），
 * 多个 `to=` 时取**第一个**（与 Android 一致）。
 * 不做百分号解码：contentId 全是 ASCII 小写字母，解码只会引入差异。
 */
export function decode(payload: string): string {
  if (payload === null || payload === undefined) {
    return '';
  }
  const raw: string = payload.trim();
  if (raw.length <= SHORTCUT_PREFIX.length) {
    return '';
  }
  if (raw.substring(0, SHORTCUT_PREFIX.length) !== SHORTCUT_PREFIX) {
    return '';
  }
  // 只取 query 段：截到 '#' 之前，避免 fragment 里的同名参数被误读
  let query: string = raw.substring(SHORTCUT_PREFIX.length);
  const hashAt: number = query.indexOf('#');
  if (hashAt >= 0) {
    query = query.substring(0, hashAt);
  }
  const parts: string[] = query.split('&');
  for (let i = 0; i < parts.length; i++) {
    const pair: string = parts[i];
    const eqAt: number = pair.indexOf('=');
    if (eqAt <= 0) {
      continue;
    }
    const key: string = pair.substring(0, eqAt);
    if (key !== SHORTCUT_PARAM) {
      continue;
    }
    const value: string = pair.substring(eqAt + 1).trim();
    return isSupported(value) ? value : '';
  }
  return '';
}

/** contentId → 人话名（`'schedule'`→`'课表'`、`'seat'`→`'座位'`）；未知 → `''`。 */
export function labelOf(contentId: string): string {
  const all: ShortcutTarget[] = targets();
  for (let i = 0; i < all.length; i++) {
    if (all[i].contentId === contentId) {
      return all[i].label;
    }
  }
  return '';
}
