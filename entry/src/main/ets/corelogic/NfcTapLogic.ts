/**
 * 「贴卡即用」（N36）的**判据内核**——纯逻辑，零 `@kit` 依赖，Node 可直接 import 断言。
 *
 * ## 这里只做四件事
 * 1. UID 归一化（`'77 75 F0 7B'` / `'77:75:F0:7B'` / `'7775f07b'` 都是同一张卡）；
 * 2. 「贴上来的是不是我自己那张卡」；
 * 3. 「贴一下该去哪」（未登录 → 登录页；已登录 → 白名单内的所选）；
 * 4. 两个状态机：**监听该开还是该关**（`tapAction`）、**这次贴卡的结论**（`decideTap`）。
 *
 * ## 一次贴卡的判定顺序是**固定的**：贴纸 → 我的卡 → 忽略
 * Q4 口径：两者对同一次贴卡**互斥**，不能同时生效。贴纸（N09）是外来输入，
 * 走「显示目标名 + 一次显式点击」；自己的卡（N36）是用户自己的身体延伸，直跳目标页。
 *
 * ## ⚠️ 红线（改代码前先读）
 * 卡号（UID）是**公开值**：任何带 NFC 的手机都能读出来，也能被复制成同号卡。
 * 贴卡即用只是**图方便**，不是加安全——它**不参与任何认证/授权判定**，
 * 不产生登录态、不跳过任何校验、不写卡、不做 HCE。本文件没有写路径。
 */

import { DEFAULT_MODULE } from './shellNav.ts';
import { sanitizeContentId } from './WidgetDeepLink.ts';
import { labelOf } from './NdefShortcutLogic.ts';
import type { NfcCapability } from './NfcLogic.ts';

/** 未选目标页时的默认落点（= `shellNav.DEFAULT_MODULE`，不另抄一份）。 */
export const TAP_DEFAULT_CONTENT: string = DEFAULT_MODULE;

/** `AppStorage` 里代表「该去登录页」的哨兵：不可能是任何 contentId（以 `@` 开头）。 */
export const TAP_LOGIN_MARK: string = '@login';

/** 贴卡命中落地内容 id（`Index` 消费后立即清空）。 */
export const STORAGE_NFC_TAP: string = 'ui_nfc_tap';

/** 贴纸命中目标内容 id（`Index` 显示提示条，**不自动跳**）。 */
export const STORAGE_NFC_STICKER: string = 'ui_nfc_sticker';

/**
 * UID 归一化：只留字母数字并大写。
 * `'77 75 F0 7B'` / `'77:75:F0:7B'` / `'7775f07b'` → `'7775F07B'`。
 *
 * ⚠️ 只用于**比较**；展示仍走 `NfcLogic.uidText`（空格分隔 `77 75 F0 7B`，
 * 与既有真机证据/文档一致）。两者不混用。
 */
export function normalizeUid(raw: string | null): string {
  if (raw === null || raw === undefined) {
    return '';
  }
  const out: string[] = [];
  for (let i = 0; i < raw.length; i++) {
    const ch: string = raw.charAt(i);
    const isDigit: boolean = ch >= '0' && ch <= '9';
    const isLower: boolean = ch >= 'a' && ch <= 'z';
    const isUpper: boolean = ch >= 'A' && ch <= 'Z';
    if (isDigit || isLower || isUpper) {
      out.push(ch.toUpperCase());
    }
  }
  return out.join('');
}

/**
 * 贴上来的是不是我存过的那张卡。
 * **任一侧归一化后为空 ⇒ false**（不「默契放行」：没存过卡时任何卡都不该命中）。
 */
export function isMyCard(savedUid: string | null, tagUid: string | null): boolean {
  const saved: string = normalizeUid(savedUid);
  const tag: string = normalizeUid(tagUid);
  if (saved.length === 0 || tag.length === 0) {
    return false;
  }
  return saved === tag;
}

/**
 * 贴卡后该去哪：未登录 → `TAP_LOGIN_MARK`；已登录 → 白名单内的所选，脏值/未选 → `'schedule'`。
 *
 * ⚠️ 白名单校验必须走 `WidgetDeepLink.sanitizeContentId`：版本升级删掉旧 route 时，
 * 存下来的旧 contentId 会回落默认，而不是跳到不存在的页。
 */
export function target(chosenContentId: string, loggedIn: boolean): string {
  if (!loggedIn) {
    return TAP_LOGIN_MARK;
  }
  const id: string = sanitizeContentId(chosenContentId);
  return id.length > 0 ? id : TAP_DEFAULT_CONTENT;
}

/** `SessionStore.snapshot()` 的子集（只取判登录用得到的三个字段）。 */
export interface LoginSnapshot {
  hasToken: boolean;
  hasSchoolCookies: boolean;
  studentId: string;
}

/**
 * 是否已登录——与 `SessionStore.accountCardLabel`（`SessionStore.ts:47`）**同一口径**：
 * 有教务会话（`SchoolCookieStore.hasSession()`）+ 有学号。
 *
 * ⚠️ 两处口径必须一致，否则会出现「设置里说已登录、贴卡却把我送去登录页」这种自相矛盾。
 * 改口径时两处必须同改；`tools/test-nfctap.mjs` 用反例钉住
 * （`hasToken=true` 但 `hasSchoolCookies=false` ⇒ 判**未**登录）。
 *
 * `hasToken` 刻意不参与判定：seatlib JWT 与教务会话是两套凭据，
 * 只看 JWT 会出现「有 JWT 但教务没登录」被判成已登录。
 */
export function isLoggedIn(s: LoginSnapshot): boolean {
  if (s === null || s === undefined) {
    return false;
  }
  return s.hasSchoolCookies && s.studentId.length > 0;
}

/** 状态机输入三态（+ 能力位）。 */
export interface TapConditions {
  foreground: boolean;
  pageActive: boolean;
  enabled: boolean;
  hasSavedCard: boolean;
  capability: NfcCapability;
}

/** 状态机输出：`'start'` 开监听 / `'stop'` 关监听 / `'none'` 维持现状。 */
export type TapAction = 'start' | 'stop' | 'none';

/**
 * 该开还是该关。
 *
 * ```
 * want = foreground ∧ ¬pageActive ∧ enabled ∧ hasSavedCard ∧ capability === 'enabled'
 * want ∧ ¬running → 'start'；¬want ∧ running → 'stop'；其余 → 'none'
 * ```
 *
 * ⚠️ 五个条件缺一不可：
 * - `foreground` 保证**后台零监听**（R-11，不申请长时任务）；
 * - `pageActive` 保证与诊断页**互斥**（A5，readerMode 只有一个注册位）；
 * - `enabled` 是用户显式开关（默认关，A1/A7）；
 * - `hasSavedCard` 保证「开了就一定认得出我的卡」（A1 的置灰依据）；
 * - `capability` 保证无 NFC / 未打开时不去注册。
 */
export function tapAction(c: TapConditions, running: boolean): TapAction {
  const want: boolean = c.foreground && !c.pageActive && c.enabled && c.hasSavedCard &&
    c.capability === 'enabled';
  if (want && !running) {
    return 'start';
  }
  if (!want && running) {
    return 'stop';
  }
  return 'none';
}

/** 一次贴卡的结论种类。 */
export type TapOutcomeKind = 'ignore' | 'sticker' | 'content' | 'login';

/** 一次贴卡的结论。 */
export interface TapOutcome {
  kind: TapOutcomeKind;
  /** `'content'`/`'sticker'` 为白名单内 contentId；`'login'` 为 `TAP_LOGIN_MARK`；`'ignore'` 为 `''`。 */
  contentId: string;
  /** 人话目标名；`'ignore'`/`'login'` 为空串。 */
  label: string;
}

/** `decideTap` 的输入。 */
export interface TapDecisionInput {
  /** `NfcService.readTag` 解析出的贴纸目标；`''` 表示不是我们的贴纸。 */
  shortcut: string;
  savedUid: string | null;
  tagUid: string;
  /** 贴卡**那一刻**的登录态（不是 init 时的快照）。 */
  loggedIn: boolean;
  /** `NfcTapStore` 里用户选的目标页；`''` = 未选。 */
  chosenTarget: string;
}

/** 逐字段构造（禁 `Object.assign` + 动态 `Record`）。 */
function outcomeOf(kind: TapOutcomeKind, contentId: string, label: string): TapOutcome {
  const out: TapOutcome = { kind: kind, contentId: contentId, label: label };
  return out;
}

/**
 * 一次贴卡的结论。**判定顺序固定**：贴纸 → 我的卡 → 忽略。
 *
 * | # | shortcut | isMyCard | loggedIn | kind | contentId |
 * |---|---|---|---|---|---|
 * | 1 | 非空 | — | — | `sticker` | shortcut |
 * | 2 | `''` | true | true | `content` | `target(chosen, true)` |
 * | 3 | `''` | true | false | `login` | `'@login'` |
 * | 4 | `''` | false | — | `ignore` | `''` |
 * | 5 | `''` | savedUid=null | — | `ignore` | `''` |
 * | 6 | `''` | true | true（chosen 脏） | `content` | `'schedule'` |
 */
export function decideTap(input: TapDecisionInput): TapOutcome {
  // ① 贴纸优先：外来输入，只显示目标名 + 一次显式点击（不静默跳）
  if (input.shortcut.length > 0) {
    return outcomeOf('sticker', input.shortcut, labelOf(input.shortcut));
  }
  // ② 我自己的卡：直落目标页（未登录先去登录页）
  if (isMyCard(input.savedUid, input.tagUid)) {
    const to: string = target(input.chosenTarget, input.loggedIn);
    if (to === TAP_LOGIN_MARK) {
      return outcomeOf('login', TAP_LOGIN_MARK, '');
    }
    return outcomeOf('content', to, labelOf(to));
  }
  // ③ 不是我的卡 / 没存过卡：零反应（A3：公交卡、门禁卡、别人的卡都不能有提示）
  return outcomeOf('ignore', '', '');
}

/** 该结论写哪个 `AppStorage` 键：`'sticker'` → `STORAGE_NFC_STICKER`，其余 → `STORAGE_NFC_TAP`。 */
export function storageKeyOf(kind: TapOutcomeKind): string {
  return kind === 'sticker' ? STORAGE_NFC_STICKER : STORAGE_NFC_TAP;
}
