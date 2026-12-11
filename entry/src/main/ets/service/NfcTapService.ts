/**
 * 「贴卡即用」的**监听裁决与生命周期接线**（N36-c/d/g）。
 *
 * ## 职责边界（别越界）
 * - 本服务**只编排**：读设置 / 读名片 → 调纯判据 `NfcTapLogic` → 启停监听 → 写 `AppStorage`。
 * - **不 import `router`**：router 属 UI 层。service 里调 router 会让「谁执行导航」有两个答案，
 *   也让整条链路无法离线单测。唯一出口是 `AppStorage`，`Index.ets` 是**唯一执行者**。
 * - 不碰 `@kit.ConnectivityKit`：所有 readerMode 注册都在 `NfcService` 里。
 *
 * ## 三输入状态机
 * ```
 * foreground × pageActive × (enabled ∧ hasSavedCard ∧ capability)  →  start / stop / none
 * ```
 * 判据下沉为纯函数 `NfcTapLogic.tapAction()`，本服务只持有那几个布尔并调用它。
 *
 * ## ⚠️ 两个「不许」的来由
 * 1. **退后台必须 stop**（R-11）：鸿蒙后台任务受限，本服务**不申请任何长时任务**，
 *    前台标志由 `core/AppForegroundState.ts` 统一驱动（`EntryAbility` 已接线），
 *    这里只是多一个订阅者 —— 所以「后台零监听」是白拿的。
 * 2. **命中要静默**（A3/N36-f）：贴公交卡、门禁卡、别人的卡都必须**零反应**——
 *    零 toast、零震动、零页面变化。常驻监听任何提示都会变成骚扰。
 */

import { NfcService } from './NfcService.ts';
import type { NfcReaderOwner, NfcScanResult } from './NfcService.ts';
import { loadCard } from '../data/SavedCardStore.ts';
import { loadTapSettings, saveTapEnabled, saveTapTarget } from '../data/NfcTapStore.ts';
import type { NfcTapSettings } from '../data/NfcTapStore.ts';
import { SessionStore } from '../data/SessionStore.ts';
import type { SessionSnapshot } from '../data/SessionStore.ts';
import {
  decideTap, isLoggedIn, storageKeyOf, tapAction
} from '../corelogic/NfcTapLogic.ts';
import type {
  LoginSnapshot, TapAction, TapConditions, TapDecisionInput, TapOutcome
} from '../corelogic/NfcTapLogic.ts';
import { AppForegroundState, isForegroundNow } from '../core/AppForegroundState.ts';
import type { SavedCard } from '../corelogic/SavedCardLogic.ts';
import type { NfcCapability } from '../corelogic/NfcLogic.ts';
import { info, warn } from '../core/log/BitLog.ts';

/** 运行态快照（只读，供页脚显示「监听中/已停」与排障日志）。 */
export interface TapRuntimeState {
  inited: boolean;
  foreground: boolean;
  pageActive: boolean;
  enabled: boolean;
  target: string;
  owner: NfcReaderOwner;
}

export class NfcTapService {
  private static inited: boolean = false;
  private static foreground: boolean = true;
  private static pageActive: boolean = false;
  private static enabled: boolean = false;
  private static target: string = '';
  /** 正在跑 sync 时再被要求 sync ⇒ 置脏，跑完再来一轮（避免并发互相覆盖）。 */
  private static syncing: boolean = false;
  private static pendingSync: boolean = false;

  /**
   * 幂等初始化。`Index.aboutToAppear` 调一次：
   * 订阅前台状态 → 重读设置 → `sync()`。
   */
  static init(): void {
    if (NfcTapService.inited) {
      return;
    }
    NfcTapService.inited = true;
    NfcTapService.foreground = isForegroundNow();
    AppForegroundState.get().onChange(() => {
      NfcTapService.foreground = isForegroundNow();
      NfcTapService.sync().catch((e: Error) => {
        warn('NfcTapService foreground sync fail: ' + JSON.stringify(e));
      });
    });
    NfcTapService.refresh().catch((e: Error) => {
      warn('NfcTapService init refresh fail: ' + JSON.stringify(e));
    });
    info('NfcTapService init done fg=' + (NfcTapService.foreground ? 1 : 0));
  }

  /** 重读设置 + 重算启停。页面改开关 / 读完卡 / 忘卡 / 点「刷新」后必须调。 */
  static async refresh(): Promise<void> {
    const s: NfcTapSettings = await NfcTapService.loadSettings();
    NfcTapService.enabled = s.enabled;
    NfcTapService.target = s.target;
    await NfcTapService.sync();
  }

  /**
   * 诊断页让位 / 交还。
   * `true` 立即停 tap；`false` **按当前设置重新评估**（不缓存旧状态）。
   */
  static setPageActive(active: boolean): void {
    NfcTapService.pageActive = active;
    NfcTapService.sync().catch((e: Error) => {
      warn('NfcTapService setPageActive fail: ' + JSON.stringify(e));
    });
  }

  /** 页面写开关：落盘 + 立即 refresh（**不许只改内存**，否则重启回到旧值）。 */
  static async setEnabled(value: boolean): Promise<void> {
    await saveTapEnabled(value);
    NfcTapService.enabled = value;
    await NfcTapService.sync();
  }

  /** 页面写目标页：落盘 + refresh（目标页不参与启停判据，但保持日志与状态一致）。 */
  static async setTarget(contentId: string): Promise<void> {
    await saveTapTarget(contentId);
    NfcTapService.target = contentId;
    await NfcTapService.sync();
  }

  /** 读设置（页面回填用；不改变内部状态）。 */
  static async loadSettings(): Promise<NfcTapSettings> {
    try {
      return await loadTapSettings();
    } catch (e) {
      warn('NfcTapService loadSettings fail: ' + JSON.stringify(e));
      const fallback: NfcTapSettings = { enabled: false, target: '' };
      return fallback;
    }
  }

  /** 只读运行态快照。 */
  static debugState(): TapRuntimeState {
    const st: TapRuntimeState = {
      inited: NfcTapService.inited,
      foreground: NfcTapService.foreground,
      pageActive: NfcTapService.pageActive,
      enabled: NfcTapService.enabled,
      target: NfcTapService.target,
      owner: NfcService.currentOwner()
    };
    return st;
  }

  /** 串行化入口：跑完若期间又被要求 sync，则再跑一轮（不丢最后一次条件变化）。 */
  private static async sync(): Promise<void> {
    if (NfcTapService.syncing) {
      NfcTapService.pendingSync = true;
      return;
    }
    NfcTapService.syncing = true;
    try {
      do {
        NfcTapService.pendingSync = false;
        await NfcTapService.syncOnce();
      } while (NfcTapService.pendingSync);
    } finally {
      NfcTapService.syncing = false;
    }
  }

  /** 单轮：现读条件 → 调纯判据 → 启停监听 → 打一行判据日志。 */
  private static async syncOnce(): Promise<void> {
    // 1. 前台标志现读（订阅只负责触发，值以单一来源为准）
    NfcTapService.foreground = isForegroundNow();
    // 2. 能力三态
    const cap: NfcCapability = NfcService.capability();
    // 3. 名片现读：读完卡 / 忘卡后无需别处通知，这里天然拿到最新值
    let hasSavedCard: boolean = false;
    try {
      const card: SavedCard = await loadCard();
      hasSavedCard = card.uid !== null && card.uid.length > 0;
    } catch (e) {
      warn('NfcTapService loadCard fail: ' + JSON.stringify(e));
      hasSavedCard = false;
    }
    // 4. tap 是否已在跑（以 owner 为准，不看内存布尔）
    const running: boolean = NfcService.currentOwner() === 'tap';
    // 5. 纯判据
    const cond: TapConditions = {
      foreground: NfcTapService.foreground,
      pageActive: NfcTapService.pageActive,
      enabled: NfcTapService.enabled,
      hasSavedCard: hasSavedCard,
      capability: cap
    };
    const action: TapAction = tapAction(cond, running);
    // 6. 执行
    if (action === 'start') {
      const ok: boolean = NfcService.startTap(NfcTapService.handleTag);
      if (!ok) {
        warn('NfcTapService startTap refused owner=' + NfcService.currentOwner());
      }
    } else if (action === 'stop') {
      NfcService.stop('tap');
    }
    // 7. 判据日志（A5/A6/A7 就靠这行，字段顺序别改）
    info('NfcTapService sync fg=' + (NfcTapService.foreground ? 1 : 0) +
      ' page=' + (NfcTapService.pageActive ? 1 : 0) +
      ' enabled=' + (NfcTapService.enabled ? 1 : 0) +
      ' card=' + (hasSavedCard ? 1 : 0) +
      ' cap=' + cap +
      ' owner=' + NfcService.currentOwner() +
      ' action=' + action);
  }

  /**
   * readerMode 回调（贴卡）。
   *
   * ⚠️ 形参必须与 `NfcService.startTap` 的签名逐位一致（ArkTS 比 TS 严格：
   * 少一个形参**不能**赋值给多形参的函数类型，实测编译报 10505001）。
   * 这里用**内联类型导入**取 `TagInfo`（类型位置，不产生 `@kit` 的值导入），
   * 所以「唯一碰 `@kit.ConnectivityKit` 的地方」这条铁律仍然成立。
   * `tagInfo` 本路径不用（判据只看 `NfcScanResult`），保留形参只为对齐签名。
   */
  private static handleTag(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo,
    r: NfcScanResult): void {
    NfcTapService.decideAndPublish(r).catch((e: Error) => {
      warn('NfcTapService handleTag fail: ' + JSON.stringify(e));
    });
  }

  /** 现算登录态 → 调纯判据 → 命中才写 `AppStorage`（忽略分支零 UI）。 */
  private static async decideAndPublish(r: NfcScanResult): Promise<void> {
    // 1. 登录态**贴卡那一刻**现算（不缓存 init 时的快照）
    let loggedIn: boolean = false;
    try {
      const snap: SessionSnapshot = await SessionStore.snapshot();
      const login: LoginSnapshot = {
        hasToken: snap.hasToken,
        hasSchoolCookies: snap.hasSchoolCookies,
        studentId: snap.studentId
      };
      loggedIn = isLoggedIn(login);
    } catch (e) {
      warn('NfcTapService login snapshot fail: ' + JSON.stringify(e));
      loggedIn = false;  // 读不到登录态 ⇒ 按未登录处理（宁可多走一次登录页，不越权）
    }
    // 2. 名片现读（用户可能刚换卡）
    let savedUid: string | null = null;
    try {
      const card: SavedCard = await loadCard();
      savedUid = card.uid;
    } catch (e) {
      warn('NfcTapService loadCard on tap fail: ' + JSON.stringify(e));
      savedUid = null;
    }
    // 3. 纯判据（顺序：贴纸 → 我的卡 → 忽略）
    const input: TapDecisionInput = {
      shortcut: r.shortcut,
      savedUid: savedUid,
      tagUid: r.uid,
      loggedIn: loggedIn,
      chosenTarget: NfcTapService.target
    };
    const out: TapOutcome = decideTap(input);
    // 4. 忽略：只写一行日志，**零 toast / 零震动 / 零页面变化**（A3）
    if (out.kind === 'ignore') {
      info('NfcTapService tap ignored uid=' + r.uid);
      return;
    }
    // 5. 写出口键（唯一出口，Index 负责执行导航）
    NfcTapService.publish(out);
  }

  /** 把结论写进 `AppStorage`；`Index` 用 `@StorageLink + @Watch` 消费后立即清空。 */
  private static publish(out: TapOutcome): void {
    AppStorage.setOrCreate<string>(storageKeyOf(out.kind), out.contentId);
    info('NfcTapService tap kind=' + out.kind + ' content=' + out.contentId +
      ' label=' + (out.label.length > 0 ? out.label : '-'));
  }
}
