/**
 * NFC 只读诊断的**文本导出**（F05-06，纯逻辑，无 @kit）。
 *
 * ## 隐私与诚实纪律（改代码前先读）
 * 1. 日期一律写「卡上日期（疑似）」——真卡有有效期/交易时间/未知日期，
 *    没有可靠办法区分，绝不写成「有效期」；
 * 2. `studentIdHit` 是**核对说明**（怎么认出来的），`studentId` 才是核对后的学号；
 *    两者分行写，绝不把说明文字当学号；
 * 3. `guessedStudentId` 单独写「疑似学号（未核对）」，与「已核对」互斥；
 * 4. 只导出已经读到的 UID / technology / NDEF / APDU / Classic 流水，
 *    认证门未知项照抄 unknown，不猜门后内容。
 */

import type { CardIdentity } from './CardIdentityLogic.ts';
import type { ProbeLine } from './CardProbeRunner.ts';
import type { DumpLine, } from './DeepScanLogic.ts';
import { isAllZero } from './DeepScanLogic.ts';
import type { ClassicLine } from './ClassicScanLogic.ts';
import type { GateReport } from './AuthGateLogic.ts';
import { parseHex } from './CardProbeLogic.ts';

/** 导出输入：页面把已渲染的状态原样喂进来，本模块不读任何 IO。 */
export interface DumpInput {
  uid: string;
  techs: string;
  apdu: boolean;
  classic: boolean;
  ndef: string[];
  error: string;
  identity: CardIdentity | null;
  probeLines: ProbeLine[];
  firstRoundLines: ProbeLine[];
  deepLines: DumpLine[];
  classicLines: ClassicLine[];
  authReport: GateReport | null;
  /** 卡大类人话（`NfcLogic.cardKindLabel(cardKindOf(tech))` 的结果；页面算好传入）。 */
  cardKindLabel: string;
  /** 贴纸载荷目标 contentId；`''` = 这张卡/贴纸不是我们的快捷载荷。 */
  shortcut: string;
  /** NDEF URI 记录的**原始** URI（不含 `URI：` 前缀）。 */
  uris: string[];
  /** 双界面卡（同时具备 CPU 卡与 Mifare Classic 两层）。 */
  dualInterface: boolean;
}

/** 一条流水是否有可读数据：空串/全零都不算（全零多半是填充，展示时默认折叠）。 */
export function hasDumpData(line: DumpLine): boolean {
  if (line.data.length === 0) {
    return false;
  }
  const bytes: number[] | null = parseHex(line.data);
  if (bytes === null || bytes.length === 0) {
    return false;
  }
  return !isAllZero(bytes);
}

/**
 * 一条**快速读/基础轮**流水是否有可读数据（N31-R-2：折叠也要管到 probe 流水）。
 *
 * 与 `hasDumpData` 的差别：probe 流水的信息不一定在 `data` 里 ——
 * 解出的姓名文本、命中的学号、推断的疑似学号、卡上日期都算「有数据」。
 * 只看 `data` 会把「9000 但无数据、却认出了姓名」这种最有价值的行进折叠掉。
 */
export function hasProbeData(line: ProbeLine): boolean {
  if (line.text !== null && line.text.length > 0) {
    return true;
  }
  if (line.studentIdHit !== null) {
    return true;
  }
  if (line.guessedStudentId !== null) {
    return true;
  }
  if (line.dates.length > 0) {
    return true;
  }
  if (line.data.length === 0) {
    return false;
  }
  const bytes: number[] | null = parseHex(line.data);
  if (bytes === null || bytes.length === 0) {
    return false;
  }
  return !isAllZero(bytes);
}

/**
 * Classic 汇总一行（N31-R-3）：80 条流水里有意义的就几条，先给结论再给明细。
 *
 * 口径：`AUTH KeyA` 行统计扇区数与通过数；`READ BLOCK` + `ok` + `allZero` 统计空块。
 * 一个扇区都没通过时如实说「通不过、已全部跳过」，不粉饰成「0 个空块」。
 */
export function classicSummaryText(lines: ClassicLine[]): string {
  if (lines.length === 0) {
    return '';
  }
  let sectors: number = 0;
  let authed: number = 0;
  const emptyBlocks: number[] = [];
  for (let i = 0; i < lines.length; i++) {
    const l: ClassicLine = lines[i];
    if (l.op === 'AUTH KeyA') {
      sectors++;
      if (l.status === 'ok') {
        authed++;
      }
    } else if (l.op === 'READ BLOCK' && l.status === 'ok' && l.allZero) {
      emptyBlocks.push(l.block);
    }
  }
  if (authed === 0) {
    return '默认密钥在 ' + sectors + ' 个扇区上都通不过，已全部跳过（不试其他密钥）。';
  }
  const head: string = authed + ' 扇区认证通过（共 ' + sectors + ' 扇区，只用默认密钥）';
  if (emptyBlocks.length === 0) {
    return head + '，没有空块。';
  }
  const shown: string[] = [];
  const limit: number = emptyBlocks.length > 8 ? 8 : emptyBlocks.length;
  for (let i = 0; i < limit; i++) {
    shown.push(String(emptyBlocks[i]));
  }
  return head + '，空块 ' + emptyBlocks.length + ' 个：' + shown.join(',') +
    (emptyBlocks.length > limit ? '…' : '');
}

/** 通用空值文案：null/空白统一「—」，不伪造内容。 */
function textOf(value: string | null): string {
  if (value === null || value.trim().length === 0) {
    return '—';
  }
  return value.trim();
}

/** 快速读/基础轮共用的流水段落。 */
function probeSection(title: string, lines: ProbeLine[]): string[] {
  const out: string[] = ['[' + title + ' · ' + lines.length + ' 步]'];
  for (let i = 0; i < lines.length; i++) {
    const l: ProbeLine = lines[i];
    out.push('  ' + (i + 1) + '. ' + l.label + ' → ' + textOf(l.sw) +
      (l.swText === null ? '' : '（' + l.swText + '）'));
    out.push('     APDU: ' + textOf(l.apdu) + (l.data.length > 0 ? '  DATA: ' + l.data : ''));
    if (l.text !== null) {
      out.push('     文本: ' + l.text);
    }
    // 说明文字与值分开：核对说明永远不出现在「学号」那一行
    if (l.studentIdHit !== null) {
      out.push('     学号核对说明: ' + l.studentIdHit);
    }
    if (l.guessedStudentId !== null) {
      out.push('     疑似学号（未核对）: ' + l.guessedStudentId);
    }
    if (l.guessedStudentIdNote !== null) {
      out.push('     疑似学号推断说明: ' + l.guessedStudentIdNote);
    }
    if (l.dates.length > 0) {
      out.push('     卡上日期（疑似）: ' + l.dates.join('、'));
    }
    if (l.note.length > 0) {
      out.push('     备注: ' + l.note);
    }
  }
  return out;
}

/** 把页面状态拼成可复制的纯文本（不裁切、不改写原值）。 */
export function dumpText(input: DumpInput): string {
  const out: string[] = [];
  out.push('BIT101 NFC 只读诊断导出');
  out.push('UID: ' + textOf(input.uid));
  out.push('technology: ' + textOf(input.techs));
  out.push('卡大类: ' + textOf(input.cardKindLabel));
  out.push('CPU 卡(APDU): ' + (input.apdu ? '是' : '否') + '；Mifare Classic: ' + (input.classic ? '是' : '否'));
  if (input.dualInterface) {
    out.push('双界面卡: 是（CPU 卡层与 Mifare Classic 层同时在；本工具只读，不改任何一层）');
  }
  if (input.error.length > 0) {
    out.push('读取异常: ' + input.error);
  }
  if (input.ndef.length > 0) {
    out.push('[NDEF]');
    for (let i = 0; i < input.ndef.length; i++) {
      out.push('  ' + input.ndef[i]);
    }
  }
  if (input.uris.length > 0) {
    out.push('[NDEF 原始 URI]');
    for (let i = 0; i < input.uris.length; i++) {
      out.push('  ' + textOf(input.uris[i]));
    }
  }
  if (input.shortcut.length > 0) {
    out.push('贴纸载荷目标: ' + input.shortcut);
  }

  out.push('[身份汇总]');
  const id: CardIdentity | null = input.identity;
  if (id === null) {
    out.push('  未识别到姓名/学号');
  } else {
    out.push('  姓名: ' + textOf(id.name));
    // 已核对学号 = 用户填入且流水里核对命中；说明放在另一行
    out.push('  学号（已核对）: ' + textOf(id.studentId));
    out.push('  学号核对说明: ' + textOf(id.studentIdNote));
    out.push('  疑似学号（未核对）: ' + textOf(id.guessedStudentId));
    out.push('  疑似学号推断说明: ' + textOf(id.guessedStudentIdNote));
    out.push('  卡上日期（疑似）: ' + (id.dates.length > 0 ? id.dates.join('、') : '—'));
    out.push('  卡号候选: ' + textOf(id.cardNo) + (id.cardNoNote === null ? '' : '（' + id.cardNoNote + '）'));
  }

  const probe: string[] = probeSection('快速读（只读 APDU）', input.probeLines);
  for (let i = 0; i < probe.length; i++) {
    out.push(probe[i]);
  }
  const first: string[] = probeSection('基础轮（只读 APDU）', input.firstRoundLines);
  for (let i = 0; i < first.length; i++) {
    out.push(first[i]);
  }

  out.push('[深度只读 dump · ' + input.deepLines.length + ' 条]');
  for (let i = 0; i < input.deepLines.length; i++) {
    const l: DumpLine = input.deepLines[i];
    out.push('  ' + (i + 1) + '. ' + l.context + ' · ' + l.target + ' · ' + l.op +
      ' → ' + textOf(l.sw) + (l.swText === null ? '' : '（' + l.swText + '）'));
    out.push('     APDU: ' + textOf(l.apdu) + (l.data.length > 0 ? '  DATA: ' + l.data : ''));
    if (l.note.length > 0) {
      out.push('     备注: ' + l.note);
    }
  }

  out.push('[Mifare Classic 只读 dump · ' + input.classicLines.length + ' 条]');
  const classicHead: string = classicSummaryText(input.classicLines);
  if (classicHead.length > 0) {
    out.push('  汇总: ' + classicHead);
  }
  for (let i = 0; i < input.classicLines.length; i++) {
    const l: ClassicLine = input.classicLines[i];
    out.push('  ' + (i + 1) + '. 扇区 ' + l.sector + ' · 块 ' + l.block + ' · ' + l.op +
      ' → ' + l.status + (l.data.length > 0 ? '  DATA: ' + l.data : '') +
      (l.allZero ? '（全零）' : ''));
    if (l.note.length > 0) {
      out.push('     备注: ' + l.note);
    }
  }

  if (input.authReport !== null) {
    out.push('[认证门研究]');
    out.push('  结论: ' + input.authReport.conclusion);
    out.push('  已知: ' + (input.authReport.known.length > 0 ? input.authReport.known.join('；') : '—'));
    out.push('  未知: ' + (input.authReport.unknown.length > 0 ? input.authReport.unknown.join('；') : '—'));
  }

  out.push('说明：以上仅为只读诊断，不写卡、不模拟刷卡、不认证门后内容；卡上日期未经核对，一律标「疑似」。');
  return out.join('\n');
}
