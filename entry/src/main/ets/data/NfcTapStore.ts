/**
 * 「贴卡即用」设置持久化（N36-b）。只做 Prefs 读写，不做任何判断。
 *
 * ## 键命名空间（冻结契约，改动即红）
 * | 键 | 值 | 归属 | 「忘掉这张卡」是否删 |
 * |---|---|---|---|
 * | `card_name` / `card_student_id` / `card_sid_confirmed` / `card_card_no` / `card_uid` / `card_saved_at` | — | `SavedCardStore` | **删** |
 * | `card_student_input` | — | `SavedCardStore` | **不删**（学号输入框） |
 * | `nfc_tap_enabled` | bool | **本文件** | **不删** |
 * | `nfc_tap_target` | string | **本文件** | **不删** |
 *
 * 为什么必须分命名空间：`forgetCard()` 只应清「我的卡」，顺手清掉开关 = 用户莫名失去设置
 * （Android `NfcTapStore.kt` 用**单开 prefs 文件**达到同一目的；鸿蒙 `Prefs` 是单库
 * `bit101_prefs`，没有多库参数，所以这里用**键前缀 + 逐键 remove**，
 * 效果等价且不改 `Prefs` 的库结构——改库结构会动全仓 40+ 个 store）。
 *
 * ## ⚠️ 本文件不含任何登录凭据类字段
 * 静态守卫（`tools/test-nfctap.mjs`）检索「凭据三词」（口令 / 令牌 / 会话票据）命中数必须 = 0。
 * 这里只存两个本地偏好：开关与目标页。
 */

import { Prefs } from './Prefs.ts';

/** 「贴卡即用」是否开启（键前缀 `nfc_tap_`）。 */
const KEY_TAP_ENABLED: string = 'nfc_tap_enabled';
/** 用户选的目标页 contentId（键前缀 `nfc_tap_`）；空串 = 未选。 */
const KEY_TAP_TARGET: string = 'nfc_tap_target';

/** 贴卡即用的两份设置。 */
export interface NfcTapSettings {
  /** 默认 `false`：常驻监听是耗电行为，不经用户同意不默认开（N36-b）。 */
  enabled: boolean;
  /** 用户选的目标页 contentId；`''` = 未选（由 `NfcTapLogic.target` 退回 `schedule`）。 */
  target: string;
}

/** 读两份设置；读失败由 `Prefs` 内部兜底（返回默认值），不抛。 */
export async function loadTapSettings(): Promise<NfcTapSettings> {
  const enabled: boolean = await Prefs.getBool(KEY_TAP_ENABLED, false);
  const target: string = await Prefs.getString(KEY_TAP_TARGET, '');
  const out: NfcTapSettings = { enabled: enabled, target: target };
  return out;
}

/** 写开关并落盘（调用方随后必须让 `NfcTapService` 立即重新评估监听）。 */
export async function saveTapEnabled(value: boolean): Promise<void> {
  await Prefs.putBool(KEY_TAP_ENABLED, value);
}

/** 写目标页并落盘（传空串表示「未选」，由判据回落 `schedule`）。 */
export async function saveTapTarget(value: string): Promise<void> {
  await Prefs.putString(KEY_TAP_TARGET, value);
}
