/**
 * NFC 前台读卡（M16-2）：唯一直接碰 `@kit.ConnectivityKit` 的地方。
 *
 * ## 只读
 * 本服务只读 UID / technology / NDEF；**没有写卡、没有 HCE、没有支付**。
 * 后续 APDU/Classic 读卡也会走这里，但写路径永远不会加进来。
 *
 * ## 生命周期
 * 页面 `aboutToAppear` 后调 `start`，`aboutToDisappear` 必须 `stop`。
 * `tag.on('readerMode')` 同一 elementName 重复注册会报 3100202（真机待验），
 * 所以服务内部做幂等，页面不需要自己防重。
 *
 * ## ⚠️ readerMode 只有**一个注册位**，所以必须记「谁占着」（owner 三态）
 * 后注册会顶掉先注册，任一方 `off` 会一起关掉。只用一个布尔 `running` 表达不了
 * 「谁占着」，症状是：贴卡监听已注册时，页面调 `start()` 拿到 `true` 却**一个回调都收不到**
 * （静默假成功，极难排查）。所以这里用 `owner: 'none' | 'page' | 'tap'`：
 * - `startPage` 可**抢占** tap（用户点「开始读卡」是显式意图，必须生效）；
 * - `startTap` **不抢占**页面（常驻监听是背景行为，不能把用户正在用的诊断页顶掉）；
 * - `stop(by)` 只有 owner 与 `by` 匹配才真停（`by='all'` 除外）。
 *
 * | 当前 owner | `startPage()` | `startTap()` | `stop('page')` | `stop('tap')` | `stop('all')` |
 * |---|---|---|---|---|---|
 * | `none` | 注册 → `page`，true | 注册 → `tap`，true | 无操作 | 无操作 | 无操作 |
 * | `page` | 已注册 → true（幂等） | **false，不动** | 真停 → `none` | 无操作 + warn | 真停 → `none` |
 * | `tap` | 先强停再注册 → `page`，true | 已注册 → true | 无操作 + warn | 真停 → `none` | 真停 → `none` |
 *
 * ## 线程
 * 回调里只做纯解析 + NDEF 读取；APDU 等阻塞操作后续放异步链，不在这里做。
 */

import { tag, nfcController } from '@kit.ConnectivityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { bundleManager } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BUNDLE_NAME, ENTRY_ABILITY } from '../corelogic/NotifyDeepLink.ts';
import { quickScan, firstRoundSteps } from '../corelogic/CardProbeLogic.ts';
import { runQuickProbe } from '../corelogic/CardProbeRunner.ts';
import type { ProbeLine } from '../corelogic/CardProbeRunner.ts';
import { runDeepScan } from '../corelogic/DeepScanLogic.ts';
import type { DumpLine } from '../corelogic/DeepScanLogic.ts';
import { runClassicScan, defaultBlocksPerSector } from '../corelogic/ClassicScanLogic.ts';
import type { ClassicLine } from '../corelogic/ClassicScanLogic.ts';
import {
  gateProbeSteps, analyzeGate, formatObservation, probeIsReadOnly
} from '../corelogic/AuthGateLogic.ts';
import type { GateObservation, GateReport } from '../corelogic/AuthGateLogic.ts';
import {
  capabilityFrom,
  cardKindOf,
  decodeUriPayload,
  hasTech,
  ndefRecordText,
  summarizeTag,
  techListText
} from '../corelogic/NfcLogic.ts';
import type { CardKind, NfcCapability } from '../corelogic/NfcLogic.ts';
import { decode as decodeShortcut } from '../corelogic/NdefShortcutLogic.ts';
import type { NfcTagInfoLike } from '../corelogic/NfcModels.ts';
import { info, warn } from '../core/log/BitLog.ts';

/** 谁占着唯一的 readerMode 注册位。 */
export type NfcReaderOwner = 'none' | 'page' | 'tap';

/** `stop` 的作用域：`'page'`/`'tap'` 只停自己，`'all'` 强制停（仅能力失效时用）。 */
export type NfcStopScope = 'page' | 'tap' | 'all';

/** 一次读卡结果（页面直接用）。 */
export interface NfcScanResult {
  uid: string;
  techs: string;
  apdu: boolean;
  classic: boolean;
  ndef: string[];
  /** 取 NDEF 失败时的可读原因；正常为空串。 */
  ndefError: string;
  /** NDEF URI 记录解出的**原始 URI**（诊断/导出用；不含 `URI：` 前缀）。 */
  uris: string[];
  /** 首个命中白名单的贴纸目标 contentId；`''` = 不是我们的贴纸。 */
  shortcut: string;
  /** 卡大类（与 `NfcLogic.cardKindOf` 同一判据，避免页面另写一份）。 */
  cardKind: CardKind;
}

/** APDU 快速读的一次完整结果（#152）。 */
export interface NfcProbeResult {
  uid: string;
  lines: ProbeLine[];
  /** 探测过程的可读错误（掉卡/无 IsoDep 等）；正常为空串。 */
  error: string;
}

/** 深度只读扫描的一次结果（#170）。 */
export interface DeepScanResult {
  uid: string;
  lines: DumpLine[];
  error: string;
}

/** Mifare Classic 全扇区只读 dump 的一次结果（#153）。 */
export interface ClassicScanResult {
  uid: string;
  lines: ClassicLine[];
  error: string;
}

/** 认证门研究的一次结果（#168）。 */
export interface AuthGateResult {
  uid: string;
  report: GateReport | null;
  /** 归档文本（逐行观察）。 */
  lines: string[];
  error: string;
}

function emptyResult(): NfcScanResult {
  return {
    uid: '', techs: '', apdu: false, classic: false, ndef: [], ndefError: '',
    uris: [], shortcut: '', cardKind: 'unknown'
  };
}

/**
 * 真机 GBK 解码器：util.TextDecoder 官方支持 gbk（@ohos.util 文档列出）。
 * 解不出或运行时不支持时抛错，由 decodeGbkText 捕获后只显示 hex。
 */
function gbkDecoder(bytes: number[]): string {
  const dec: util.TextDecoder = util.TextDecoder.create('gbk');
  return dec.decodeToString(new Uint8Array(bytes));
}

export class NfcService {
  /** 当前占着 readerMode 注册位的是谁（三态，不可退化成布尔）。 */
  private static owner: NfcReaderOwner = 'none';
  private static element: bundleManager.ElementName = {
    bundleName: BUNDLE_NAME,
    abilityName: ENTRY_ABILITY,
    moduleName: 'entry'
  };
  private static callback: ((err: BusinessError, info: tag.TagInfo) => void) | null = null;

  /** 当前 owner（`NfcTapService` 据此判断 tap 是否已在跑）。 */
  static currentOwner(): NfcReaderOwner {
    return NfcService.owner;
  }

  /** 三态能力检测；不抛。 */
  static capability(): NfcCapability {
    let hasCore: boolean = false;
    try {
      hasCore = canIUse('SystemCapability.Communication.NFC.Core');
    } catch (e) {
      hasCore = false;
    }
    if (!hasCore) {
      return 'unsupported';
    }
    try {
      return capabilityFrom(true, nfcController.isNfcOpen());
    } catch (e) {
      warn('NfcService isNfcOpen fail: ' + JSON.stringify(e));
      return 'unsupported';
    }
  }

  /**
   * 开始**页面**读卡（原 `start` 的更名；`start` 保留为同义别名，既有调用点不必改）。
   *
   * owner 三态行为：`page` → 幂等 true；`tap` → 先强停再注册（显式意图优先）；
   * `none` → 直接注册。
   *
   * @returns false = 注册失败/无 NFC 能力；调用方要显示明确文案。
   */
  static startPage(onResult: (r: NfcScanResult) => void,
    onCard?: (tagInfo: tag.TagInfo, r: NfcScanResult) => void): boolean {
    if (NfcService.owner === 'page') {
      return true;
    }
    if (NfcService.owner === 'tap') {
      // 用户点「开始读卡」是显式意图，必须生效；正常情况下 NfcTapService 早已让位，
      // 这里只是兜底（防「拿到 true 却收不到回调」的静默假成功）。
      NfcService.forceStop('page 抢占 tap');
    }
    const cb = (err: BusinessError, info: tag.TagInfo): void => {
      if (err) {
        warn('NfcService reader callback err: ' + JSON.stringify(err));
        return;
      }
      if (!info) {
        return;
      }
      NfcService.readTag(info).then((r: NfcScanResult) => {
        onResult(r);
        if (onCard !== undefined) {
          onCard(info, r);
        }
      }).catch((e: Error) => {
        const r: NfcScanResult = emptyResult();
        r.ndefError = '读取失败：' + e.message;
        onResult(r);
      });
    };
    return NfcService.attach('page', cb);
  }

  /** `startPage` 的同义别名（保留旧名，既有调用点零改动）。 */
  static start(onResult: (r: NfcScanResult) => void,
    onCard?: (tagInfo: tag.TagInfo, r: NfcScanResult) => void): boolean {
    return NfcService.startPage(onResult, onCard);
  }

  /**
   * 开始**贴卡监听**（N36-c）。**不抢占页面**：`owner==='page'` 时返回 false
   * 且不注册，由调用方下次 `sync()` 重试（用户返回诊断页后自然会重算）。
   *
   * ⚠️ 这条路径只读 UID / tech / NDEF，**绝不跑 APDU**（贴一下就走，不能卡几百毫秒）。
   */
  static startTap(onTap: (tagInfo: tag.TagInfo, r: NfcScanResult) => void): boolean {
    if (NfcService.owner === 'tap') {
      return true;
    }
    if (NfcService.owner === 'page') {
      warn('NfcService startTap refused: owner=page（诊断页正在读卡，等它让位）');
      return false;
    }
    const cb = (err: BusinessError, tagInfo: tag.TagInfo): void => {
      if (err) {
        warn('NfcService tap callback err: ' + JSON.stringify(err));
        return;
      }
      if (!tagInfo) {
        return;
      }
      NfcService.readTag(tagInfo).then((r: NfcScanResult) => {
        onTap(tagInfo, r);
      }).catch((e: Error) => {
        warn('NfcService tap readTag fail: ' + e.message);
      });
    };
    return NfcService.attach('tap', cb);
  }

  /** 真正注册 readerMode；调用前必须已确认 owner 允许（三态判断在调用方）。 */
  private static attach(owner: NfcReaderOwner,
    cb: (err: BusinessError, info: tag.TagInfo) => void): boolean {
    if (NfcService.capability() !== 'enabled') {
      return false;
    }
    try {
      tag.on('readerMode', NfcService.element, [
        tag.NFC_A, tag.NFC_B, tag.NFC_F, tag.NFC_V
      ], cb);
      NfcService.callback = cb;
      NfcService.owner = owner;
      info('NfcService reader started owner=' + owner);
      return true;
    } catch (e) {
      warn('NfcService start fail owner=' + owner + ': ' + JSON.stringify(e));
      return false;
    }
  }

  /**
   * 对一张已发现的卡跑 APDU 快速读（#152）。
   *
   * ⚠️ 只读：transmit 前由 CardProbeRunner 逐条过 isReadOnly 闸门；
   * 这里绝不做写块/卡模拟/支付。读失败/掉卡保留已收到的流水。
   *
   * @param studentId 用户填的学号（填了只核对、不填则猜）；传 null 表示不填。
   */
  static async probeApdu(tagInfo: tag.TagInfo, studentId: string | null,
    onProgress?: (lines: ProbeLine[]) => void): Promise<NfcProbeResult> {
    const uid: string = NfcService.uidHex(tagInfo.uid);
    if (!hasTech(tagInfo.technology, tag.ISO_DEP)) {
      return { uid: uid, lines: [], error: '这张卡不支持 APDU（非 CPU 卡）' };
    }
    let iso: tag.IsoDepTag;
    try {
      iso = tag.getIsoDep(tagInfo);
      iso.connect();
    } catch (e) {
      warn('NfcService probe connect fail: ' + JSON.stringify(e));
      return { uid: uid, lines: [], error: '连接卡片失败：' + (e as Error).message };
    }
    const transmit = async (apdu: number[]): Promise<number[]> => {
      return await iso.transmit(apdu);
    };
    let lines: ProbeLine[] = [];
    const collected: ProbeLine[] = [];
    let err: string = '';
    try {
      lines = await runQuickProbe(quickScan(), {
        studentId: studentId,
        decodeGbk: gbkDecoder,
        transmit: transmit,
        onLine: (line: ProbeLine) => {
          collected.push(line);
          if (onProgress !== undefined) {
            onProgress(collected.slice());
          }
        }
      });
      info('NfcService probe done uid=' + uid + ' steps=' + lines.length);
    } catch (e) {
      err = '读卡中断：' + (e as Error).message;
      warn('NfcService probe fail: ' + JSON.stringify(e));
    } finally {
      try {
        iso.resetConnection();
      } catch (e) {
        warn('NfcService iso.resetConnection fail: ' + JSON.stringify(e));
      }
    }
    return { uid: uid, lines: lines, error: err };
  }

  /**
   * F05-04：独立「基础轮」只读探测（MF → PSE → SFI1 记录 1~3 → PPSE）。
   * ⚠️ 不并入 quickScan 自动路径：用户必须本人切到「基础轮」再开始读卡。
   * PSE 预期 9000、PPSE 预期 6A82；拿不到就如实显示，不伪造成功。
   */
  static async probeFirstRound(tagInfo: tag.TagInfo, studentId: string | null,
    onProgress?: (lines: ProbeLine[]) => void): Promise<NfcProbeResult> {
    const uid: string = NfcService.uidHex(tagInfo.uid);
    if (!hasTech(tagInfo.technology, tag.ISO_DEP)) {
      return { uid: uid, lines: [], error: '这张卡不支持 APDU（非 CPU 卡）' };
    }
    let iso: tag.IsoDepTag;
    try {
      iso = tag.getIsoDep(tagInfo);
      iso.connect();
    } catch (e) {
      warn('NfcService firstRound connect fail: ' + JSON.stringify(e));
      return { uid: uid, lines: [], error: '连接卡片失败：' + (e as Error).message };
    }
    const transmit = async (apdu: number[]): Promise<number[]> => await iso.transmit(apdu);
    const collected: ProbeLine[] = [];
    let err: string = '';
    try {
      await runQuickProbe(firstRoundSteps(), {
        studentId: studentId,
        decodeGbk: gbkDecoder,
        transmit: transmit,
        onLine: (line: ProbeLine) => {
          collected.push(line);
          if (onProgress !== undefined) {
            onProgress(collected.slice());
          }
        }
      });
      info('NfcService firstRound done uid=' + uid + ' steps=' + collected.length);
    } catch (e) {
      err = '基础轮中断：' + (e as Error).message;
      warn('NfcService firstRound fail: ' + JSON.stringify(e));
    } finally {
      try {
        iso.resetConnection();
      } catch (e) {
        warn('NfcService firstRound resetConnection fail: ' + JSON.stringify(e));
      }
    }
    return { uid: uid, lines: collected, error: err };
  }

  /**
   * 深度只读扫描（#170）：把卡内不设防区域的字节全 dump 出来。
   *
   * ⚠️ 只读：runDeepScan 内每条命令过 isReadOnly 闸门；6982 认证门记录后跳过。
   * 不认证、不破密钥、不猜门后内容、不写卡。掉卡时保留已收到的流水。
   */
  static async probeDeep(tagInfo: tag.TagInfo,
    onProgress?: (lines: DumpLine[]) => void): Promise<DeepScanResult> {
    const uid: string = NfcService.uidHex(tagInfo.uid);
    if (!hasTech(tagInfo.technology, tag.ISO_DEP)) {
      return { uid: uid, lines: [], error: '这张卡不支持 APDU（非 CPU 卡）' };
    }
    let iso: tag.IsoDepTag;
    try {
      iso = tag.getIsoDep(tagInfo);
      iso.connect();
    } catch (e) {
      warn('NfcService deep connect fail: ' + JSON.stringify(e));
      return { uid: uid, lines: [], error: '连接卡片失败：' + (e as Error).message };
    }
    const transmit = async (apdu: number[]): Promise<number[]> => await iso.transmit(apdu);
    const collected: DumpLine[] = [];
    let err: string = '';
    try {
      await runDeepScan({
        transmit: transmit,
        onLine: (l: DumpLine) => {
          collected.push(l);
          if (onProgress !== undefined) {
            onProgress(collected.slice());
          }
        }
      });
      info('NfcService deep scan done uid=' + uid + ' lines=' + collected.length);
    } catch (e) {
      err = '深度扫描中断：' + (e as Error).message;
      warn('NfcService deep scan fail: ' + JSON.stringify(e));
    } finally {
      try {
        iso.resetConnection();
      } catch (e) {
        warn('NfcService deep resetConnection fail: ' + JSON.stringify(e));
      }
    }
    return { uid: uid, lines: collected, error: err };
  }

  /**
   * Mifare Classic 全扇区**只读** dump（#153）。
   *
   * ⚠️ 红线：只用出厂默认密钥 FFFFFFFFFFFF 作 KeyA 认证，认证失败即跳过、
   * 绝不试第二个密钥（=不破密钥）；只调 readSingleBlock，绝不写块/写 NDEF/
   * 增值/减值（写这张卡的 Classic 层会重写扇区尾块且无厂商密钥恢复）。
   *
   * 默认密钥全通、除 UID 块外全零是 Android 基线的已知结论，
   * 这里在鸿蒙真机复验同一事实。
   */
  static async probeClassic(tagInfo: tag.TagInfo,
    onProgress?: (lines: ClassicLine[]) => void): Promise<ClassicScanResult> {
    const uid: string = NfcService.uidHex(tagInfo.uid);
    if (!hasTech(tagInfo.technology, tag.MIFARE_CLASSIC)) {
      return { uid: uid, lines: [], error: '这张卡没有 Mifare Classic 兼容层' };
    }
    let mc: tag.MifareClassicTag;
    try {
      mc = tag.getMifareClassic(tagInfo);
      mc.connect();
    } catch (e) {
      warn('NfcService classic connect fail: ' + JSON.stringify(e));
      return { uid: uid, lines: [], error: '连接 Classic 层失败：' + (e as Error).message };
    }
    const collected: ClassicLine[] = [];
    let err: string = '';
    try {
      await runClassicScan({
        sectorCount: mc.getSectorCount(),
        blocksPerSector: (sector: number): number => mc.getBlockCountInSector(sector),
        authenticate: async (sector: number, key: number[], isKeyA: boolean): Promise<boolean> => {
          try {
            await mc.authenticateSector(sector, key, isKeyA);
            return true;
          } catch (e) {
            return false;
          }
        },
        readBlock: async (block: number): Promise<number[]> => await mc.readSingleBlock(block),
        onLine: (l: ClassicLine) => {
          collected.push(l);
          if (onProgress !== undefined) {
            onProgress(collected.slice());
          }
        }
      });
      // 默认块数口径供对照（本方法用卡上报的真实块数，兼容 1K/4K）
      info('NfcService classic scan done uid=' + uid + ' lines=' + collected.length +
        ' defaultBlocks=' + defaultBlocksPerSector());
    } catch (e) {
      err = 'Classic 扫描中断：' + (e as Error).message;
      warn('NfcService classic scan fail: ' + JSON.stringify(e));
    } finally {
      try {
        mc.resetConnection();
      } catch (e) {
        warn('NfcService classic resetConnection fail: ' + JSON.stringify(e));
      }
    }
    return { uid: uid, lines: collected, error: err };
  }

  /**
   * 认证门（SW=6982）的只读研究（#168）。
   *
   * ⚠️ 红线：只发只读白名单命令（SELECT/READ/GET CHALLENGE）。
   * 绝不发 EXTERNAL AUTHENTICATE(82)，不破密钥，不猜门后内容。
   * 目的是判定「这是哪种锁」，把已知/未知写清楚。
   */
  static async probeAuthGate(tagInfo: tag.TagInfo): Promise<AuthGateResult> {
    const uid: string = NfcService.uidHex(tagInfo.uid);
    const steps = gateProbeSteps();
    if (!probeIsReadOnly(steps)) {
      return { uid: uid, report: null, lines: [], error: '探测序列含非只读命令（被拒绝执行）' };
    }
    if (!hasTech(tagInfo.technology, tag.ISO_DEP)) {
      return { uid: uid, report: null, lines: [], error: '这张卡不支持 APDU' };
    }
    let iso: tag.IsoDepTag;
    try {
      iso = tag.getIsoDep(tagInfo);
      iso.connect();
    } catch (e) {
      return { uid: uid, report: null, lines: [], error: '连接卡片失败：' + (e as Error).message };
    }
    const observations: GateObservation[] = [];
    const lines: string[] = [];
    let err: string = '';
    try {
      for (let i = 0; i < steps.length; i++) {
        const step = steps[i];
        const apdu: number[] = step.apdu;
        if (!NfcService.isReadOnlyLocal(apdu)) {
          lines.push(step.label + ' | 被只读闸门拦下，未发出');
          continue;
        }
        let raw: number[];
        try {
          raw = await iso.transmit(apdu);
        } catch (e) {
          err = '第 ' + (i + 1) + ' 步 transmit 失败（可能掉卡）：' + (e as Error).message;
          break;
        }
        const r = NfcService.parseLocal(raw);
        const meaning: string = NfcService.meaningOf(step.label, r);
        const o: GateObservation = {
          label: step.label,
          apdu: NfcService.hexLocal(apdu),
          sw: r.sw,
          swText: r.swText,
          data: NfcService.hexLocal(r.data),
          meaning: meaning
        };
        observations.push(o);
        lines.push(formatObservation(o));
        info('AUTHGATE ' + formatObservation(o));
      }
    } finally {
      try {
        iso.resetConnection();
      } catch (e) {
        warn('NfcService authgate resetConnection fail: ' + JSON.stringify(e));
      }
    }
    const report: GateReport | null = observations.length > 0 ? analyzeGate(observations) : null;
    if (report !== null) {
      lines.push('=== 判定：' + report.conclusion + ' ===');
      lines.push('已知：' + report.known.join('；'));
      lines.push('未知：' + report.unknown.join('；'));
    }
    return { uid: uid, report: report, lines: lines, error: err };
  }

  /** 本地只读判断（与 CardProbeLogic.isReadOnly 同语义，避免 service 再 import 一堆）。 */
  private static isReadOnlyLocal(apdu: number[]): boolean {
    if (apdu.length < 4) {
      return false;
    }
    const cla: number = apdu[0] & 0xff;
    if (cla > 3) {
      return false;
    }
    const ins: number = apdu[1] & 0xff;
    return ins === 0xA4 || ins === 0xB0 || ins === 0xB2 || ins === 0xC0 || ins === 0xCA || ins === 0x84;
  }

  /** 本地状态字解析（简化：只取 SW1SW2 与数据）。 */
  private static parseLocal(raw: number[]): { sw: string; swText: string | null; data: number[] } {
    if (raw.length < 2) {
      return { sw: '', swText: null, data: raw.slice() };
    }
    const sw: string = NfcService.hexLocal([raw[raw.length - 2], raw[raw.length - 1]]).replace(/ /g, '');
    const texts: Record<string, string> = {
      '9000': '成功', '6982': '不满足安全条件（要认证）', '6A82': '找不到文件',
      '6D00': 'INS 不支持', '6A88': '找不到引用数据', '6985': '使用条件不满足',
      '6A81': '不支持该功能', '61': '还有数据', '6C': 'Le 不对'
    };
    let swText: string | null = texts[sw] || null;
    if (swText === null && sw.length >= 2) {
      swText = texts[sw.substring(0, 2)] || null;
    }
    return { sw: sw, swText: swText, data: raw.slice(0, raw.length - 2) };
  }

  /** 每步观察的机制说明（只描述，不猜门后内容）。 */
  private static meaningOf(label: string, r: { sw: string; data: number[] }): string {
    if (label.indexOf('GET CHALLENGE') >= 0) {
      if (r.sw === '9000' && r.data.length > 0) {
        return '返回 ' + r.data.length + ' 字节随机数 + 9000：卡支持质询-应答';
      }
      if (r.sw === '6D00' || r.sw === '6A88' || r.sw === '6985' || r.sw === '6A81') {
        return '回 ' + r.sw + '：该上下文不支持质询';
      }
      return '回 ' + r.sw + '：保持未知';
    }
    if (r.sw === '6982') {
      return '读权限被锁（认证门），非文件不存在';
    }
    if (r.sw === '9000') {
      return '命令成功';
    }
    return '状态 ' + r.sw;
  }

  /** 字节 → 大写 hex（空格分隔）。 */
  private static hexLocal(bytes: number[]): string {
    const out: string[] = [];
    for (let i = 0; i < bytes.length; i++) {
      const n: number = bytes[i] & 0xff;
      out.push((n < 16 ? '0' : '') + n.toString(16).toUpperCase());
    }
    return out.join(' ');
  }

  /** UID 字节 → 大写 hex（空格分隔）。 */
  private static uidHex(uid: number[]): string {
    const out: string[] = [];
    for (let i = 0; i < uid.length; i++) {
      const n: number = uid[i] & 0xff;
      out.push((n < 16 ? '0' : '') + n.toString(16).toUpperCase());
    }
    return out.join(' ');
  }

  /**
   * 停止读卡。**只有 owner 与 `by` 匹配才真停**（`by='all'` 强制停，仅能力失效时用）。
   *
   * 默认参数 `'page'` 保住既有调用点（`NfcPage` 进/离页与能力失效）的语义不变。
   */
  static stop(by: NfcStopScope = 'page'): void {
    if (by === 'all') {
      NfcService.forceStop('stop(all)');
      return;
    }
    if (NfcService.owner === 'none') {
      return;  // 未启动时静默返回（不抛 3100203）
    }
    if (NfcService.owner !== by) {
      warn('NfcService stop(' + by + ') ignored: owner=' + NfcService.owner);
      return;
    }
    NfcService.forceStop('stop(' + by + ')');
  }

  /** 无条件注销 readerMode（内部用；不做 owner 判断）。 */
  private static forceStop(reason: string): void {
    if (NfcService.owner === 'none') {
      return;
    }
    const prev: NfcReaderOwner = NfcService.owner;
    try {
      if (NfcService.callback !== null) {
        tag.off('readerMode', NfcService.element, NfcService.callback);
      } else {
        tag.off('readerMode', NfcService.element);
      }
      info('NfcService reader stopped owner=' + prev + ' reason=' + reason);
    } catch (e) {
      warn('NfcService stop fail: ' + JSON.stringify(e));
    }
    NfcService.callback = null;
    NfcService.owner = 'none';
  }

  /** 读一张卡：UID/tech + 可选 NDEF（含原始 URI 与贴纸目标）。只读，不 connect IsoDep。 */
  private static async readTag(tagInfo: tag.TagInfo): Promise<NfcScanResult> {
    const like: NfcTagInfoLike = { uid: tagInfo.uid, technology: tagInfo.technology };
    const ndef: string[] = [];
    /** NDEF URI 记录的**原始** URI（不是 `URI：xxx` 展示串）。 */
    const uris: string[] = [];
    /** 首个命中白名单的贴纸目标。 */
    let shortcut: string = '';
    let ndefError: string = '';
    if (hasTech(tagInfo.technology, tag.NDEF)) {
      try {
        const ntag: tag.NdefTag = tag.getNdef(tagInfo);
        const msg = await ntag.readNdef();
        const records = msg.getNdefRecords();
        for (let i = 0; i < records.length; i++) {
          const r = records[i];
          // 既有展示串（`URI：xxx` / `文本：xxx`），N37-d 不许删
          ndef.push(ndefRecordText(r.tnf, r.rtdType, r.payload));
          // ⚠️ 贴纸匹配必须用**原始 payload**：展示串带 `URI：` 前缀，永远匹配不上。
          if (r.tnf === 1 && r.rtdType.length > 0 && r.rtdType[0] === 0x55) {
            const uri: string = decodeUriPayload(r.payload);
            uris.push(uri);
            if (shortcut.length === 0) {
              const id: string = decodeShortcut(uri);
              if (id.length > 0) {
                shortcut = id;
              }
            }
          }
        }
      } catch (e) {
        ndefError = (e as Error).message;
        warn('NfcService readNdef fail: ' + ndefError);
      }
    }
    const s = summarizeTag(like, ndef);
    info('NfcService scan uid=' + s.uid + ' tech=' + s.techs + ' ndef=' + ndef.length +
      ' uris=' + uris.length + ' shortcut=' + (shortcut.length > 0 ? shortcut : '-'));
    return {
      uid: s.uid,
      techs: techListText(tagInfo.technology),
      apdu: s.apdu,
      classic: s.classic,
      ndef: s.ndef,
      ndefError: ndefError,
      uris: uris,
      shortcut: shortcut,
      cardKind: cardKindOf(tagInfo.technology)
    };
  }
}
