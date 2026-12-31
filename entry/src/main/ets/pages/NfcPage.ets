/**
 * NFC 校园卡设置页（N37：5 区块重组）。
 *
 * ## 页面结构（顺序即判据 B2，别调）
 * ① 能力自检 → ② 我的校园卡 → ③ 贴卡即用 → ④ 读卡诊断 → ⑤ 贴纸快捷
 *
 * ⚠️ **只重排、不重写**：`runProbe / runFirstRound / runAuthGate / runDeep / runClassic`
 * 五个读卡模式、`lastProbedUid` 去重、`shownDeepLines()` 过滤逻辑全部原样搬运 ——
 * 这些行为已在 alpha.17–62 真机验过，动它们要按 B4 全量重验。
 *
 * ## 只读
 * UID / technology / NDEF / APDU 快速读 / 深度 dump / Classic dump / 6982 门只读研究。
 * 明确不做写卡、写 NDEF、HCE、模拟刷卡、支付、闸机，也不试第二密钥、不猜门后内容。
 *
 * ## 与「贴卡即用」的互斥（A5）
 * 进页 `NfcTapService.setPageActive(true)` 让出唯一 readerMode 注册位，
 * 离页 `setPageActive(false)` 按**当前**设置重新评估（不缓存旧状态）。
 */

import { router, promptAction } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { NfcService, NfcScanResult } from '../service/NfcService.ts';
import { NfcTapService } from '../service/NfcTapService.ts';
import type { NfcCapability, CardKind } from '../corelogic/NfcLogic.ts';
import { cardKindLabel } from '../corelogic/NfcLogic.ts';
import type { ProbeLine } from '../corelogic/CardProbeRunner.ts';
import type { GateReport } from '../corelogic/AuthGateLogic.ts';
import type { DumpLine } from '../corelogic/DeepScanLogic.ts';
import type { ClassicLine } from '../corelogic/ClassicScanLogic.ts';
import {
  summarize as summarizeIdentity, hasPerson, cardNoCandidates
} from '../corelogic/CardIdentityLogic.ts';
import type { CardIdentity } from '../corelogic/CardIdentityLogic.ts';
import {
  SavedCard, mergeCard, sameContent, isBlank, cardLine
} from '../corelogic/SavedCardLogic.ts';
import {
  loadCard, saveCard, forgetCard, loadStudentInput, saveStudentInput
} from '../data/SavedCardStore.ts';
import type { NfcTapSettings } from '../data/NfcTapStore.ts';
import { STORAGE_NFC_STICKER } from '../corelogic/NfcTapLogic.ts';
import { labelOf as shortcutLabelOf } from '../corelogic/NdefShortcutLogic.ts';
import { createDebouncer } from '../corelogic/Debounce.ts';
import type { Debouncer } from '../corelogic/Debounce.ts';
import { dumpText, hasDumpData, hasProbeData, classicSummaryText } from '../corelogic/NfcDump.ts';
import type { DumpInput } from '../corelogic/NfcDump.ts';
import { NfcSectionTitle } from '../components/nfc/NfcSectionTitle.ets';
import { NfcTapSection } from '../components/nfc/NfcTapSection.ets';
import { NfcStickerSection } from '../components/nfc/NfcStickerSection.ets';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct NfcPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  /** ⑤ 区块：最近一次命中白名单的贴纸目标（`NfcTapService` 写，这里只读）。 */
  @StorageLink(STORAGE_NFC_STICKER) stickerId: string = '';

  @State cap: NfcCapability = 'unsupported';
  @State scanning: boolean = false;
  @State gotCard: boolean = false;
  @State uid: string = '';
  @State techs: string = '';
  @State apdu: boolean = false;
  @State classic: boolean = false;
  @State cardKind: CardKind = 'unknown';
  @State ndef: string[] = [];
  /** NDEF URI 记录的原始 URI（诊断/导出用，N09 只读方向）。 */
  @State uris: string[] = [];
  /** 本次贴的是不是我们的贴纸（白名单内的 contentId）。 */
  @State shortcut: string = '';
  @State error: string = '';
  // APDU 快速读（M16-3）
  @State studentIdInput: string = '';
  /** F05-01：本机名片（读卡后合并落盘，重进页面仍在）。 */
  @State savedCard: SavedCard | null = null;
  @State probing: boolean = false;
  @State probeLines: ProbeLine[] = [];
  @State identity: CardIdentity | null = null;
  @State probeError: string = '';
  /** F05-04：独立「基础轮」只读探测（不并入 quickScan 自动路径）。 */
  @State firstRoundMode: boolean = false;
  @State firstRoundBusy: boolean = false;
  @State firstRoundLines: ProbeLine[] = [];
  @State firstRoundError: string = '';
  /** 同一张卡贴着会连续触发 readerMode，按 UID 去重，不重复跑几十条 APDU。 */
  private lastProbedUid: string = '';
  // 认证门研究（#168）
  @State authMode: boolean = false;
  @State authBusy: boolean = false;
  @State authLines: string[] = [];
  @State authReport: GateReport | null = null;
  @State authError: string = '';
  // 深度只读扫描（#170）
  @State deepMode: boolean = false;
  @State deepBusy: boolean = false;
  @State deepLines: DumpLine[] = [];
  @State deepError: string = '';
  /** F05-06 / N31-R-2：默认只列有数据的流水（**probe 与 deep 共用**）；展开后条数 == 总数。 */
  @State showAllProbe: boolean = false;
  // Mifare Classic 全扇区只读 dump（#153）
  @State classicMode: boolean = false;
  @State classicBusy: boolean = false;
  @State classicLines: ClassicLine[] = [];
  @State classicError: string = '';
  // ③ 贴卡即用（N36）
  @State tapEnabled: boolean = false;
  @State tapTarget: string = '';

  /**
   * N35-R-1：学号写盘防抖（尾触发 300ms）。
   * 三重兜底保证「最后一次输入不丢」：`onBlur` flush + `aboutToDisappear` flush + 尾触发。
   */
  private sidDebouncer: Debouncer = createDebouncer(300, (v: string): void => {
    saveStudentInput(v).catch((e: Error) => {
      warn('NFC save student input fail: ' + JSON.stringify(e));
    });
  });

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  private capTitle(): string {
    if (this.cap === 'enabled') return 'NFC 可用';
    if (this.cap === 'disabled') return 'NFC 已关闭';
    return '本设备不支持 NFC';
  }

  private capHint(): string {
    if (this.cap === 'enabled') {
      return '把校园卡或 NFC 贴纸贴在手机背面。只读 UID / technology / NDEF，不写卡、不模拟刷卡。';
    }
    if (this.cap === 'disabled') {
      return '系统报告有 NFC 能力，但现在关着。请到「设置 → 更多连接 → NFC」打开后再回来（应用无权替你打开）。';
    }
    return '系统没有报告 NFC 能力。模拟器不支持 NFC；换一台带 NFC 的鸿蒙手机才能读卡。';
  }

  /** 卡大类一行（复用 `NfcLogic.cardKindLabel`，不另写一份判据）。 */
  private cardKindText(): string {
    return cardKindLabel(this.cardKind);
  }

  private ndefText(): string {
    if (this.ndef.length === 0) {
      return '';
    }
    return this.ndef.join('\n');
  }

  private refreshCap(): void {
    this.cap = NfcService.capability();
    if (this.cap !== 'enabled') {
      // 能力失效时用 'all' 强制停（'page' 只停页面自己，停不掉 tap）
      NfcService.stop('all');
      this.scanning = false;
    }
  }

  /** 读完卡 / 忘卡 / 改开关后让贴卡服务重算一次（它自己现读名片与设置）。 */
  private refreshTap(): void {
    NfcTapService.refresh().catch((e: Error) => {
      warn('NFC tap refresh fail: ' + JSON.stringify(e));
    });
  }

  private toggleScan(): void {
    if (this.scanning) {
      NfcService.stop('page');
      this.scanning = false;
      return;
    }
    this.error = '';
    this.gotCard = false;
    // 重新读卡时清掉上次结果，避免「正在等卡」却显示旧 UID 误导（真机 2026-11-18 发现）
    this.uid = '';
    this.techs = '';
    this.apdu = false;
    this.classic = false;
    this.cardKind = 'unknown';
    this.ndef = [];
    this.uris = [];
    this.shortcut = '';
    this.probeLines = [];
    this.identity = null;
    this.probeError = '';
    this.firstRoundLines = [];
    this.firstRoundError = '';
    this.authLines = [];
    this.authReport = null;
    this.authError = '';
    this.deepLines = [];
    this.deepError = '';
    this.classicLines = [];
    this.classicError = '';
    this.lastProbedUid = '';
    const ok: boolean = NfcService.startPage((r: NfcScanResult) => {
      this.gotCard = true;
      this.uid = r.uid;
      this.techs = r.techs;
      this.apdu = r.apdu;
      this.classic = r.classic;
      this.cardKind = r.cardKind;
      this.ndef = r.ndef;
      this.uris = r.uris;
      this.shortcut = r.shortcut;
      this.error = r.ndefError.length > 0 ? ('NDEF 读取失败：' + r.ndefError) : '';
      info('NFC page scan uid=' + r.uid + ' tech=' + r.techs +
        ' shortcut=' + (r.shortcut.length > 0 ? r.shortcut : '-'));
    }, (tagInfo, r) => {
      // 快速读/深度/认证门要 CPU 卡(APDU)；Classic dump 只要有 Classic 层。
      // 同一 UID 贴着反复触发时只跑一次。
      const canRun: boolean = this.classicMode ? r.classic : r.apdu;
      if (!canRun || r.uid === this.lastProbedUid) {
        return;
      }
      this.lastProbedUid = r.uid;
      if (this.classicMode) {
        this.runClassic(tagInfo);
      } else if (this.firstRoundMode) {
        this.runFirstRound(tagInfo);
      } else if (this.deepMode) {
        this.runDeep(tagInfo);
      } else if (this.authMode) {
        this.runAuthGate(tagInfo);
      } else {
        this.runProbe(tagInfo);
      }
    });
    if (!ok) {
      this.error = '读卡启动失败：请确认 NFC 已打开，且本机支持 NFC。';
      this.refreshCap();
      return;
    }
    this.scanning = true;
  }

  /**
   * 跑 APDU 快速读并汇总名片（#152）。
   * 学号输入框留空则不填 —— 走「猜测」路径（结果标「疑似」）；
   * 填了则只做核对，不猜。
   */
  private runProbe(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo): void {
    this.probing = true;
    this.probeError = '';
    const sid: string | null = this.studentIdInput.trim().length > 0
      ? this.studentIdInput.trim() : null;
    NfcService.probeApdu(tagInfo, sid, (lines: ProbeLine[]) => {
      this.probeLines = lines;
    }).then((result) => {
      this.probeLines = result.lines;
      this.probeError = result.error;
      const uidNums: number[] = [];
      const parts: string[] = result.uid.split(' ');
      for (let i = 0; i < parts.length; i++) {
        const n: number = parseInt(parts[i], 16);
        if (!isNaN(n)) {
          uidNums.push(n);
        }
      }
      this.identity = summarizeIdentity(result.lines, cardNoCandidates(uidNums), sid);
      // F05-01：读卡成功后合并进本机名片并落盘（换卡整张替换，确认学号优先）。
      const id: CardIdentity | null = this.identity;
      const fresh: SavedCard = {
        name: id === null ? null : id.name,
        studentId: id === null ? null : id.studentId,
        sidConfirmed: id !== null && id.studentId !== null,
        cardNo: id === null ? null : id.cardNo,
        uid: result.uid.length > 0 ? result.uid : null,
        savedAt: Date.now()
      };
      this.persistCard(fresh);
      info('NFC page probe done lines=' + result.lines.length +
        ' person=' + (this.identity !== null && hasPerson(this.identity)));
    }).catch((e: Error) => {
      this.probeError = '快速读失败：' + e.message;
      warn('NFC page probe fail: ' + JSON.stringify(e));
    }).finally(() => {
      this.probing = false;
    });
  }

  /** F05-04：独立基础轮（不并入 quickScan），每一步仍过 NfcService 的只读闸门。 */
  private runFirstRound(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo): void {
    this.firstRoundBusy = true;
    this.firstRoundError = '';
    this.firstRoundLines = [];
    const sid: string | null = this.studentIdInput.trim().length > 0
      ? this.studentIdInput.trim() : null;
    NfcService.probeFirstRound(tagInfo, sid, (lines: ProbeLine[]) => {
      this.firstRoundLines = lines;
    }).then((result) => {
      this.firstRoundLines = result.lines;
      this.firstRoundError = result.error;
      info('NFC firstRound done lines=' + result.lines.length);
    }).catch((e: Error) => {
      this.firstRoundError = '基础轮失败：' + e.message;
      warn('NFC firstRound fail: ' + JSON.stringify(e));
    }).finally(() => {
      this.firstRoundBusy = false;
    });
  }

  /**
   * 认证门研究（#168）：跑 7 步只读探测，判定 6982 是哪种锁。
   * 全程不含 EXTERNAL AUTHENTICATE，不破密钥、不猜门后内容。
   */
  private runAuthGate(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo): void {
    this.authBusy = true;
    this.authError = '';
    this.authLines = [];
    this.authReport = null;
    NfcService.probeAuthGate(tagInfo).then((result) => {
      this.authLines = result.lines;
      this.authReport = result.report;
      this.authError = result.error;
      info('NFC page authgate done report=' + (result.report !== null ? result.report.kind : 'none') +
        ' lines=' + result.lines.length);
    }).catch((e: Error) => {
      this.authError = '认证门研究失败：' + e.message;
      warn('NFC page authgate fail: ' + JSON.stringify(e));
    }).finally(() => {
      this.authBusy = false;
    });
  }

  /**
   * 深度只读扫描（#170）：dump 卡内所有不设防区域的字节。
   * 认证门(6982)记录后跳过；不认证、不破密钥、不猜门后内容。
   */
  private runDeep(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo): void {
    this.deepBusy = true;
    this.deepError = '';
    this.deepLines = [];
    NfcService.probeDeep(tagInfo, (lines: DumpLine[]) => {
      this.deepLines = lines;
    }).then((result) => {
      this.deepLines = result.lines;
      this.deepError = result.error;
      info('NFC page deep done lines=' + result.lines.length);
    }).catch((e: Error) => {
      this.deepError = '深度扫描失败：' + e.message;
      warn('NFC page deep fail: ' + JSON.stringify(e));
    }).finally(() => {
      this.deepBusy = false;
    });
  }

  /**
   * Mifare Classic 全扇区只读 dump（#153）。
   * 只用默认密钥 KeyA，认证失败即跳过；不写块、不写 NDEF（红线）。
   */
  private runClassic(tagInfo: import('@kit.ConnectivityKit').tag.TagInfo): void {
    this.classicBusy = true;
    this.classicError = '';
    this.classicLines = [];
    NfcService.probeClassic(tagInfo, (lines: ClassicLine[]) => {
      this.classicLines = lines;
    }).then((result) => {
      this.classicLines = result.lines;
      this.classicError = result.error;
      info('NFC page classic done lines=' + result.lines.length);
    }).catch((e: Error) => {
      this.classicError = 'Classic 扫描失败：' + e.message;
      warn('NFC page classic fail: ' + JSON.stringify(e));
    }).finally(() => {
      this.classicBusy = false;
    });
  }

  aboutToAppear(): void {
    // ① 先让位：把唯一 readerMode 注册位从 tap 手里收回（A5 第一段）
    NfcTapService.setPageActive(true);
    // ② 幂等初始化（Index 已调过；这里兜底保证 enabled/target 已从盘里读出来）
    NfcTapService.init();
    this.refreshCap();
    this.loadSaved();
    this.loadTap();
  }

  /** F05-01：读回名片 + 学号输入框（读失败留空态，不阻塞诊断页）。 */
  private async loadSaved(): Promise<void> {
    try {
      this.savedCard = await loadCard();
      this.studentIdInput = await loadStudentInput();
    } catch (e) {
      warn('NFC load saved card fail: ' + JSON.stringify(e));
    }
  }

  /** ③ 回填：开关与目标页（N37-f：进页即从盘里读回，不是内存默认值）。 */
  private async loadTap(): Promise<void> {
    try {
      const s: NfcTapSettings = await NfcTapService.loadSettings();
      this.tapEnabled = s.enabled;
      this.tapTarget = s.target;
    } catch (e) {
      warn('NFC load tap settings fail: ' + JSON.stringify(e));
    }
  }

  /** F05-01：合并新读到的名片并落盘；内容没变就不写盘（sameContent 不含 savedAt）。 */
  private async persistCard(fresh: SavedCard): Promise<void> {
    const merged: SavedCard = mergeCard(this.savedCard, fresh, fresh.savedAt);
    if (sameContent(this.savedCard, merged)) {
      this.refreshTap();
      return;
    }
    try {
      await saveCard(merged);
      this.savedCard = merged;
      info('NFC saved card updated uid=' + (merged.uid === null ? 'none' : merged.uid));
    } catch (e) {
      warn('NFC save card fail: ' + JSON.stringify(e));
    }
    this.refreshTap();
  }

  /** F05-01：忘掉这张卡——名片清空，**学号输入框保留**；贴卡开关也不受影响。 */
  private async forgetSaved(): Promise<void> {
    try {
      await forgetCard();
      this.savedCard = null;
      info('NFC saved card forgotten');
    } catch (e) {
      warn('NFC forget card fail: ' + JSON.stringify(e));
    }
    this.refreshTap();
  }

  /** ③ 开关：先落盘再让服务重算（失败则回滚 UI，不留下「看起来开了」的假象）。 */
  private toggleTap(value: boolean): void {
    this.tapEnabled = value;
    NfcTapService.setEnabled(value).catch((e: Error) => {
      warn('NFC tap setEnabled fail: ' + JSON.stringify(e));
      this.tapEnabled = !value;
    });
  }

  /** ③ 目标页 chip。 */
  private pickTapTarget(contentId: string): void {
    this.tapTarget = contentId;
    NfcTapService.setTarget(contentId).catch((e: Error) => {
      warn('NFC tap setTarget fail: ' + JSON.stringify(e));
    });
  }

  /** 学号输入：先更新 UI，再进 300ms 尾触发防抖队列（不每字符写盘）。 */
  private onStudentIdChange(v: string): void {
    this.studentIdInput = v;
    this.sidDebouncer.push(v);
  }

  /** 失焦立刻落盘（防抖三重兜底之一）。 */
  private flushStudentId(): void {
    this.sidDebouncer.flush();
  }

  /** F05-06：导出文本只拼已读到的状态；不在此处触发任何读卡/写卡动作。 */
  private dumpInput(): DumpInput {
    const input: DumpInput = {
      uid: this.uid,
      techs: this.techs,
      apdu: this.apdu,
      classic: this.classic,
      ndef: this.ndef,
      error: this.error,
      identity: this.identity,
      probeLines: this.probeLines,
      firstRoundLines: this.firstRoundLines,
      deepLines: this.deepLines,
      classicLines: this.classicLines,
      authReport: this.authReport,
      cardKindLabel: cardKindLabel(this.cardKind),
      shortcut: this.shortcut,
      uris: this.uris,
      dualInterface: this.apdu && this.classic
    };
    return input;
  }

  /** N31-R-1：只要读到过任何东西，就允许复制（不再藏在深度 dump 分支里）。 */
  private canCopy(): boolean {
    return this.uid.length > 0 || this.probeLines.length > 0 || this.firstRoundLines.length > 0 ||
      this.deepLines.length > 0 || this.classicLines.length > 0 || this.authLines.length > 0;
  }

  /** 快速读流水里有数据的条数（N31-R-2 的 M）。 */
  private probeDataCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.probeLines.length; i++) {
      if (hasProbeData(this.probeLines[i])) {
        n++;
      }
    }
    return n;
  }

  /** 当前展示的快速读流水：默认只列有数据的，展开后全部。 */
  private shownProbeLines(): ProbeLine[] {
    if (this.showAllProbe) {
      return this.probeLines;
    }
    const out: ProbeLine[] = [];
    for (let i = 0; i < this.probeLines.length; i++) {
      if (hasProbeData(this.probeLines[i])) {
        out.push(this.probeLines[i]);
      }
    }
    return out;
  }

  /** 当前展示的深度流水：默认过滤全零/空数据，展开后全部。 */
  private shownDeepLines(): DumpLine[] {
    if (this.showAllProbe) {
      return this.deepLines;
    }
    const out: DumpLine[] = [];
    for (let i = 0; i < this.deepLines.length; i++) {
      if (hasDumpData(this.deepLines[i])) {
        out.push(this.deepLines[i]);
      }
    }
    return out;
  }

  /** N31-R-3：Classic 列表上方的一行汇总。 */
  private classicSummary(): string {
    return classicSummaryText(this.classicLines);
  }

  /** ⑤ 当前该显示的贴纸目标：本次贴的优先，否则用最近一次命中的。 */
  private stickerIdOf(): string {
    return this.shortcut.length > 0 ? this.shortcut : this.stickerId;
  }

  private stickerLabelOf(): string {
    return shortcutLabelOf(this.stickerIdOf());
  }

  /** 用户点「复制诊断文本」才写剪贴板（参考 DiagnosticsPage.copyAll）。 */
  private async copyDump(): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, dumpText(this.dumpInput()));
      await pasteboard.getSystemPasteboard().setData(data);
      promptAction.showToast({ message: 'NFC 诊断文本已复制' });
    } catch (e) {
      warn('NFC dump copy fail: ' + JSON.stringify(e));
      promptAction.showToast({ message: '复制失败（剪贴板不可用）' });
    }
  }

  aboutToDisappear(): void {
    // N35-R-1 三重兜底之二：离页无条件 flush，不丢最后一位学号
    this.sidDebouncer.flush();
    NfcService.stop('page');
    // A5 第二段：按当前设置重新评估是否恢复贴卡监听
    NfcTapService.setPageActive(false);
    info('NFC page disappear, reader stopped');
  }

  /** ④ 区块的 5 个读卡模式按钮（顺序与文案真机验过，别动）。 */
  @Builder
  modeButtons() {
    // 纸墨 R4 筛选 chip 样式：选中 primary 底 onPrimary 字；未选 surface2 底 onSurfaceVariant 字；r8、无描边。
    Column() {
      Row() {
        Button('快速读名片')
          .fontSize(11).layoutWeight(1).height(40).borderRadius(8)
          .backgroundColor(!this.authMode && !this.deepMode && !this.classicMode && !this.firstRoundMode
            ? this.tk().primary : this.tk().surface2)
          .fontColor(!this.authMode && !this.deepMode && !this.classicMode && !this.firstRoundMode
            ? this.tk().onPrimary : this.tk().onSurfaceVariant)
          .onClick(() => {
            this.authMode = false; this.deepMode = false; this.classicMode = false; this.firstRoundMode = false;
          })
        Button('研究 6982')
          .fontSize(11).layoutWeight(1).height(40).borderRadius(8).margin({ left: 4 })
          .backgroundColor(this.authMode ? this.tk().primary : this.tk().surface2)
          .fontColor(this.authMode ? this.tk().onPrimary : this.tk().onSurfaceVariant)
          .onClick(() => {
            this.authMode = true; this.deepMode = false; this.classicMode = false; this.firstRoundMode = false;
          })
      }.width('100%')
      Row() {
        Button('深度 dump')
          .fontSize(11).layoutWeight(1).height(40).borderRadius(8).margin({ top: 6 })
          .backgroundColor(this.deepMode ? this.tk().primary : this.tk().surface2)
          .fontColor(this.deepMode ? this.tk().onPrimary : this.tk().onSurfaceVariant)
          .onClick(() => {
            this.deepMode = true; this.authMode = false; this.classicMode = false; this.firstRoundMode = false;
          })
        Button('Classic dump')
          .fontSize(11).layoutWeight(1).height(40).borderRadius(8).margin({ top: 6, left: 4 })
          .backgroundColor(this.classicMode ? this.tk().primary : this.tk().surface2)
          .fontColor(this.classicMode ? this.tk().onPrimary : this.tk().onSurfaceVariant)
          .onClick(() => {
            this.classicMode = true; this.authMode = false; this.deepMode = false; this.firstRoundMode = false;
          })
      }.width('100%')
      Row() {
        // F05-04：独立基础轮按钮，绝不并入 quickScan 自动路径
        Button('基础轮（PSE/SFI）')
          .fontSize(11).layoutWeight(1).height(40).borderRadius(8).margin({ top: 6 })
          .backgroundColor(this.firstRoundMode ? this.tk().primary : this.tk().surface2)
          .fontColor(this.firstRoundMode ? this.tk().onPrimary : this.tk().onSurfaceVariant)
          .onClick(() => {
            this.firstRoundMode = true; this.authMode = false; this.deepMode = false; this.classicMode = false;
          })
      }.width('100%')
    }.width('100%').margin({ top: 12 })
  }

  /** ④ 区块的模式说明（文案真机验过，别动）。 */
  @Builder
  modeHints() {
    Column() {
      if (this.authMode) {
        Text('只读探测：看 0004 的 6982 是质询-应答门还是权限位门。不认证、不破密钥、不猜门后内容。')
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 8 })
      }
      if (this.firstRoundMode) {
        Text('基础轮只读探测：MF → PSE 1PAY.SYS.DDF01（预期 9000）→ SFI 1 记录 1~3 → PPSE（预期 6A82）。拿不到如实显示状态字，不递归下钻。')
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 8 })
      }
      if (this.deepMode) {
        Text('全空间只读 dump：FID 0000~00FF + 目录下钻，逐段读到文件末尾。认证门(6982)记录后跳过，不认证、不破密钥。贴卡时间较长，请贴稳。')
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 8 })
      }
      if (this.classicMode) {
        Text('Mifare Classic 全扇区只读 dump：只用出厂默认密钥 FFFFFFFFFFFF 作 KeyA 认证，认证失败即跳过、不试其他密钥；只读块，绝不写块或写 NDEF（会损坏卡片）。')
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 8 })
      }
    }.width('100%')
  }

  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;

  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    return { top: this.topInset, bottom: this.bottomInset, left: this.leftInset, right: this.rightInset };
  }


  build() {
    Column() {
      // 页头（纸墨重设计 R1）：返回 ‹ 24 号 primary 放 44×44 热区；标题 24/700 左对齐、56 高；
      // 「刷新」改文字钮（13/500 primary、44 高热区），回调（refreshCap + refreshTap）一字未动。
      Row() {
        Column() {
          Text('‹')
            .fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('NFC 校园卡')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Column() {
          Text('刷新')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
        }
        .height(44).padding({ left: 12, right: 4 }).justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.refreshCap();
          this.refreshTap();
        })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          // ══════════ ① 能力自检 ══════════
          NfcSectionTitle({
            marker: '1',
            title: '能力自检',
            desc: '本机能不能读卡，一眼看清'
          })
          Row() {
            Text(this.capTitle())
              .fontSize(15).fontWeight(FontWeight.Medium)
              .fontColor(this.cap === 'enabled' ? this.tk().primary : this.tk().error)
              .layoutWeight(1)
            Text(this.cap === 'enabled' ? '只读' : '不可用')
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          }
          .width('100%').padding(14)
          .backgroundColor(this.tk().surface).borderRadius(12)
          .border({ width: 1, color: this.tk().outlineVariant })
          Text(this.capHint())
            .fontSize(12).fontColor(this.tk().onSurfaceVariant)
            .width('100%').padding({ top: 8 })

          // ══════════ ② 我的校园卡 ══════════
          NfcSectionTitle({
            marker: '2',
            title: '我的校园卡',
            desc: '读一次就记住；换卡会整张替换，不拼成不存在的人'
          })
          if (!isBlank(this.savedCard)) {
            Column() {
              Row() {
                Text('已认下的卡').fontSize(13).fontWeight(FontWeight.Medium)
                  .fontColor(this.tk().onSurface).layoutWeight(1)
                Text('忘掉这张卡').fontSize(12).fontColor(this.tk().primary)
                  .onClick(() => { this.forgetSaved(); })
              }.width('100%')
              Text(cardLine(this.savedCard))
                .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                .width('100%').margin({ top: 6 })
              if (this.savedCard !== null && this.savedCard.savedAt > 0) {
                Text('更新于 ' + new Date(this.savedCard.savedAt).toLocaleString())
                  .fontSize(10).fontColor(this.tk().textPlaceholder)
                  .width('100%').margin({ top: 4 })
              }
              Text('「忘掉这张卡」只清名片，不清学号输入框，也不动贴卡即用的开关。')
                .fontSize(10).fontColor(this.tk().textPlaceholder)
                .width('100%').margin({ top: 6 })
            }
            .width('100%').padding(14)
            // 纸墨 R2：不再铺 secondaryContainer 整块染色 —— 已认下的卡 = 白卡 + 1vp 细线 + r12。
            .backgroundColor(this.tk().surface).borderRadius(12)
            .border({ width: 1, color: this.tk().outlineVariant })
          } else {
            Column() {
              Text('还没认下你的卡').fontSize(13).fontWeight(FontWeight.Medium)
                .fontColor(this.tk().onSurface).width('100%')
              Text('到下面「读卡诊断」点「开始读卡」，贴一次你自己的校园卡，就会记在这里。')
                .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                .width('100%').margin({ top: 6 })
            }
            .width('100%').padding(14)
            .backgroundColor(this.tk().surface).borderRadius(12)
            .border({ width: 1, color: this.tk().outlineVariant })
            .alignItems(HorizontalAlign.Start)
          }

          // ══════════ ③ 贴卡即用 ══════════
          NfcSectionTitle({
            marker: '3',
            title: '贴卡即用',
            desc: 'App 在前台时贴这张卡，直接落到你选的页面'
          })
          NfcTapSection({
            hasCard: !isBlank(this.savedCard),
            capability: this.cap,
            tapOn: this.tapEnabled,
            targetId: this.tapTarget,
            cardLineText: cardLine(this.savedCard),
            onToggle: (value: boolean) => { this.toggleTap(value); },
            onPickTarget: (contentId: string) => { this.pickTapTarget(contentId); }
          })

          // ══════════ ④ 读卡诊断 ══════════
          NfcSectionTitle({
            marker: '4',
            title: '读卡诊断',
            desc: '只读 UID / technology / NDEF / APDU，不写卡、不模拟刷卡'
          })
          if (this.cap !== 'enabled') {
            Text('读卡与诊断功能在这里，但本机现在读不到卡：换一台带 NFC 的鸿蒙手机，' +
              '或到「设置 → 更多连接 → NFC」打开后再回来。')
              .fontSize(11).fontColor(this.tk().stateAttention)
              .width('100%').padding({ bottom: 8 })
          }
          if (this.cap === 'enabled') {
            Text('学号（选填，填了才做核对；留空则自动识别并标「疑似」）')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding({ top: 6 })
            TextInput({ text: this.studentIdInput, placeholder: '如 2020241355' })
              .fontSize(14).width('100%').height(44)
              .backgroundColor(this.tk().surface2).borderRadius(8)
              .onChange((v: string) => {
                this.onStudentIdChange(v);
              })
              .onBlur(() => {
                this.flushStudentId();
              })

            this.modeButtons()
            this.modeHints()

            Button(this.scanning ? '停止读卡' : '开始读卡')
              .fontSize(14).fontWeight(FontWeight.Medium).width('100%').height(44).borderRadius(10).margin({ top: 14 })
              .backgroundColor(this.scanning ? this.tk().surface2 : this.tk().primary)
              .fontColor(this.scanning ? this.tk().onSurface : this.tk().onPrimary)
              .onClick(() => {
                this.toggleScan();
              })
            Text(this.scanning
              ? (this.gotCard ? '已读到卡：可继续贴其它卡，或点「停止读卡」' : '正在等卡：请把卡贴到手机背面（亮屏解锁状态）')
              : '点「开始读卡」后贴卡')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding({ top: 8 })
          }

          if (this.error.length > 0) {
            Text('⚠️ ' + this.error)
              .fontSize(12).fontColor(this.tk().error)
              .width('100%').padding({ top: 12 })
          }

          // N31-R-1：复制入口提到区块级 —— 只跑快速读时也一定看得到
          if (this.canCopy()) {
            Row() {
              Text('复制诊断文本').fontSize(12).fontColor(this.tk().primary)
                .onClick(() => {
                  this.copyDump();
                })
              Blank()
              if (this.probeLines.length > 0 || this.deepLines.length > 0) {
                Text(this.showAllProbe ? '只看有数据的' : '展开全部')
                  .fontSize(11).fontColor(this.tk().primary)
                  .onClick(() => {
                    this.showAllProbe = !this.showAllProbe;
                  })
              }
            }.width('100%').padding({ top: 12 })
          }

          if (this.uid.length > 0) {
            Text('UID')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding({ top: 14 })
            Text(this.uid)
              .fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
              .width('100%').padding({ top: 2 })

            Text('technology')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding({ top: 14 })
            Text(this.techs)
              .fontSize(13).fontColor(this.tk().onSurface)
              .width('100%').padding({ top: 2 })

            Row() {
              Text(this.apdu ? 'CPU 卡（可 APDU）' : '非 CPU 卡')
                .fontSize(11)
                .fontColor(this.apdu ? this.tk().onPrimary : this.tk().onSurfaceVariant)
                .backgroundColor(this.apdu ? this.tk().primary : this.tk().surface2)
                .borderRadius(8).padding({ left: 8, right: 8, top: 3, bottom: 3 })
              if (this.classic) {
                Text('Mifare Classic')
                  .fontSize(11).fontColor(this.tk().onSurface)
                  .backgroundColor(this.tk().surface2)
                  .borderRadius(8).padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .margin({ left: 8 })
              }
            }.width('100%').padding({ top: 12 })

            Text('卡大类  ' + this.cardKindText())
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding({ top: 8 })
            if (this.apdu && this.classic) {
              Text('双界面卡：CPU 卡层与 Mifare Classic 层同时在。本工具只读，不改任何一层。')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 4 })
            }

            if (this.ndefText().length > 0) {
              Text('NDEF')
                .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 18 })
              Text(this.ndefText())
                .fontSize(13).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 2 })
            }

            if (this.apdu && (this.probing || this.probeLines.length > 0 || this.probeError.length > 0)) {
              Text('快速读（只读 APDU）')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 18 })
              if (this.probing) {
                Text('正在读卡内文件，请保持贴卡…（' + this.probeLines.length + ' 步）')
                  .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              if (this.probeError.length > 0) {
                Text('⚠️ ' + this.probeError)
                  .fontSize(11).fontColor(this.tk().error)
                  .width('100%').padding({ top: 6 })
              }
              if (this.identity !== null && hasPerson(this.identity)) {
                Column() {
                  if (this.identity!.name !== null) {
                    Text('姓名  ' + this.identity!.name)
                      .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
                      .width('100%').padding({ top: 6 })
                  }
                  if (this.identity!.studentId !== null) {
                    Text('学号  ' + this.identity!.studentId + '（已核对）')
                      .fontSize(14).fontColor(this.tk().primary)
                      .width('100%').padding({ top: 6 })
                  }
                  if (this.identity!.guessedStudentId !== null) {
                    Text('疑似学号  ' + this.identity!.guessedStudentId + '（未核对，填学号可确认）')
                      .fontSize(14).fontColor(this.tk().onSurface)
                      .width('100%').padding({ top: 6 })
                  }
                  if (this.identity!.dates.length > 0) {
                    Text('卡上日期（疑似）  ' + this.identity!.dates.join('、'))
                      .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                      .width('100%').padding({ top: 6 })
                  }
                  if (this.identity!.cardNo !== null) {
                    Text('卡号候选  ' + this.identity!.cardNo)
                      .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                      .width('100%').padding({ top: 6 })
                  }
                }
                .width('100%').padding(14)
                .backgroundColor(this.tk().surface).borderRadius(12).margin({ top: 8 })
                .border({ width: 1, color: this.tk().outlineVariant })
              } else if (!this.probing) {
                Text('没认出姓名/学号。快速读只扫低区文件 0001~001F，换批次卡可能落在别处。')
                  .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              Text('共 ' + this.probeLines.length + ' 条命令，其中 ' + this.probeDataCount() +
                ' 条拿到了数据（只读，不写卡）')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 8 })
              ForEach(this.shownProbeLines(), (l: ProbeLine, idx: number) => {
                Column() {
                  Text(l.label + ' → ' + l.sw + (l.swText !== null ? '（' + l.swText + '）' : ''))
                    .fontSize(10).fontColor(this.tk().onSurface)
                  Text('APDU ' + l.apdu + (l.data.length > 0 ? '  DATA ' + l.data : ''))
                    .fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  if (l.note.length > 0) {
                    Text(l.note).fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  }
                }
                .width('100%').padding(6)
                .backgroundColor(this.tk().surface).borderRadius(8).margin({ top: 4 })
                .border({ width: 1, color: this.tk().outlineVariant })
              }, (l: ProbeLine, idx: number) => 'probe-' + idx + '-' + l.sw)
            }

            if (this.firstRoundMode &&
              (this.firstRoundBusy || this.firstRoundLines.length > 0 || this.firstRoundError.length > 0)) {
              Text('基础轮只读探测（' + this.firstRoundLines.length + ' 步）')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 20 })
              if (this.firstRoundBusy) {
                Text('正在跑 MF / PSE / SFI 1 记录 / PPSE，请保持贴卡…')
                  .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              if (this.firstRoundError.length > 0) {
                Text('⚠️ ' + this.firstRoundError)
                  .fontSize(11).fontColor(this.tk().error)
                  .width('100%').padding({ top: 6 })
              }
              ForEach(this.firstRoundLines, (l: ProbeLine, idx: number) => {
                Column() {
                  Text(l.label + ' → ' + l.sw + (l.swText !== null ? '（' + l.swText + '）' : ''))
                    .fontSize(10).fontColor(this.tk().onSurface)
                  Text('APDU ' + l.apdu + (l.data.length > 0 ? '  DATA ' + l.data : ''))
                    .fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                }
                .width('100%').padding(6)
                .backgroundColor(this.tk().surface).borderRadius(8).margin({ top: 4 })
                .border({ width: 1, color: this.tk().outlineVariant })
              }, (l: ProbeLine, idx: number) => 'first-' + idx + '-' + l.sw)
            }

            if (this.authMode && (this.authBusy || this.authLines.length > 0 || this.authError.length > 0)) {
              Text('认证门研究（6982）')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 20 })
              if (this.authBusy) {
                Text('正在只读探测 0004 / 目录 0010 …')
                  .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              if (this.authError.length > 0) {
                Text('⚠️ ' + this.authError)
                  .fontSize(11).fontColor(this.tk().error)
                  .width('100%').padding({ top: 6 })
              }
              if (this.authReport !== null) {
                Text(this.authReport!.conclusion)
                  .fontSize(13).fontColor(this.tk().primary)
                  .width('100%').padding({ top: 8 })
                Text('已知：' + this.authReport!.known.join('；'))
                  .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
                Text('未知：' + this.authReport!.unknown.join('；'))
                  .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              ForEach(this.authLines, (line: string, idx: number) => {
                Text(line)
                  .fontSize(10).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 4 })
              }, (line: string, idx: number) => 'auth-' + idx)
              Text('全程只发只读命令；不含 EXTERNAL AUTHENTICATE，不破密钥。')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 10 })
            }

            if (this.deepMode && (this.deepBusy || this.deepLines.length > 0 || this.deepError.length > 0)) {
              Text('深度只读 dump（显示 ' + this.shownDeepLines().length + '/' + this.deepLines.length + ' 条）')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 20 })
              if (this.deepBusy) {
                Text('正在逐段读卡内文件，请保持贴卡…（已收 ' + this.deepLines.length + ' 条）')
                  .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              if (this.deepError.length > 0) {
                Text('⚠️ ' + this.deepError)
                  .fontSize(11).fontColor(this.tk().error)
                  .width('100%').padding({ top: 6 })
              }
              ForEach(this.shownDeepLines(), (l: DumpLine, idx: number) => {
                Column() {
                  Text(l.context + ' · ' + l.target + ' · ' + l.op + ' → ' + l.sw +
                    (l.swText !== null ? '（' + l.swText + '）' : ''))
                    .fontSize(10).fontColor(this.tk().onSurface)
                  Text('APDU ' + l.apdu + (l.data.length > 0 ? '  DATA ' + l.data : ''))
                    .fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  if (l.note.length > 0) {
                    Text(l.note).fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  }
                }
                .width('100%').padding(6)
                .backgroundColor(this.tk().surface).borderRadius(8).margin({ top: 4 })
                .border({ width: 1, color: this.tk().outlineVariant })
              }, (l: DumpLine, idx: number) => 'deep-' + idx + '-' + l.sw)
              Text('只发只读命令；6982 认证门记录后跳过，不认证、不破密钥、不猜门后内容。')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 10 })
            }

            if (this.classicMode && (this.classicBusy || this.classicLines.length > 0 || this.classicError.length > 0)) {
              Text('Mifare Classic 全扇区只读 dump（' + this.classicLines.length + ' 条）')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                .width('100%').padding({ top: 20 })
              if (this.classicSummary().length > 0) {
                Text(this.classicSummary())
                  .fontSize(12).fontColor(this.tk().onSurface)
                  .width('100%').padding({ top: 6 })
              }
              if (this.classicBusy) {
                Text('正在逐扇区认证并读块，请保持贴卡…（已收 ' + this.classicLines.length + ' 条）')
                  .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  .width('100%').padding({ top: 6 })
              }
              if (this.classicError.length > 0) {
                Text('⚠️ ' + this.classicError)
                  .fontSize(11).fontColor(this.tk().error)
                  .width('100%').padding({ top: 6 })
              }
              ForEach(this.classicLines, (l: ClassicLine, idx: number) => {
                Column() {
                  Text('扇区 ' + l.sector + ' · ' + l.op + ' → ' + l.status +
                    (l.block >= 0 ? ' · 块 ' + l.block : ''))
                    .fontSize(10).fontColor(this.tk().onSurface)
                  if (l.data.length > 0) {
                    Text(l.data + (l.allZero ? '（全零）' : ''))
                      .fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  }
                  if (l.note.length > 0) {
                    Text(l.note).fontSize(9).fontColor(this.tk().onSurfaceVariant).padding({ top: 2 })
                  }
                }
                .width('100%').padding(6)
                .backgroundColor(this.tk().surface).borderRadius(8).margin({ top: 4 })
                .border({ width: 1, color: this.tk().outlineVariant })
              }, (l: ClassicLine, idx: number) => 'classic-' + idx + '-' + l.sector + '-' + l.block)
              Text('只用默认密钥 KeyA；认证失败跳过、不试其他密钥；只读块，不写块、不写 NDEF。')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 10 })
            }
          }

          // ══════════ ⑤ 贴纸快捷 ══════════
          NfcSectionTitle({
            marker: '5',
            title: '贴纸快捷',
            desc: '认得出写有本应用载荷的 NFC 贴纸'
          })
          NfcStickerSection({
            stickerId: this.stickerIdOf(),
            stickerLabel: this.stickerLabelOf(),
            capability: this.cap
          })

          Text('说明：这里只读 UID / technology / NDEF / Classic 块。写校园卡、模拟刷卡、过闸机、支付都不在本功能范围内。')
            .fontSize(11).fontColor(this.tk().onSurfaceVariant)
            .width('100%').padding({ top: 22, bottom: 12 })
        }
        .width('100%').padding({ left: 16, right: 16, top: 8 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
