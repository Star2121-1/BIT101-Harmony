/**
 * F05-06：NFC 只读诊断文本导出单测。
 *
 * 判据对准隐私/诚实红线：
 * - 日期一律「卡上日期（疑似）」，不写「有效期」；
 * - studentIdHit（核对说明）与 studentId（核对后的学号）分两行，说明绝不顶替学号；
 * - guessedStudentId 只写「疑似学号（未核对）」；
 * - 各流水都进导出，认证门 unknown 如实保留。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dumpText, hasDumpData } from '../entry/src/main/ets/corelogic/NfcDump.ts';

let pass = 0;
function ok(cond, name) { assert.ok(cond, name); pass++; }
function eq(a, b, name) { assert.equal(a, b, name); pass++; }

const baseLine = {
  label: 'SELECT 文件 0016', apdu: '00 A4 02 00 02 00 16', sw: '9000', swText: '成功',
  data: 'B8 DF CC EC CF E8', note: '', text: null, studentIdHit: null,
  guessedStudentId: null, guessedStudentIdNote: null, dates: [], bytes: []
};
const input = {
  uid: '77 75 F0 7B', techs: 'NfcA, IsoDep', apdu: true, classic: true,
  ndef: ['NDEF text'], error: '',
  identity: {
    name: '高天翔', studentId: '1120241355',
    studentIdNote: '0016 第 2 段与填入学号核对命中',
    guessedStudentId: null, guessedStudentIdNote: null,
    dates: ['2026.10.01'], cardNo: '7775F07B', cardNoNote: 'UID 小端解读'
  },
  probeLines: [{
    ...baseLine,
    studentIdHit: '0016 第 2 段匹配填入学号',
    dates: ['2026.10.01']
  }],
  firstRoundLines: [{ ...baseLine, label: 'READ RECORD SFI 1 · 记录 1', apdu: '00 B2 01 0C 00' }],
  deepLines: [
    {
      context: 'MF', target: 'FID 0016', op: 'READ BINARY', apdu: '00 B0 00 00 20',
      sw: '9000', swText: '成功', data: 'B8 DF CC EC CF E8', note: '', allZero: false
    },
    {
      context: 'MF', target: 'FID 0017', op: 'READ BINARY', apdu: '00 B0 00 00 20',
      sw: '9000', swText: '成功', data: '00 00 00 00', note: '填充', allZero: true
    }
  ],
  classicLines: [{
    sector: 0, block: 0, op: 'READ BLOCK', status: 'ok', data: '77 75 F0 7B',
    allZero: false, note: '制造商块'
  }],
  authReport: {
    kind: 'challenge', conclusion: '支持质询-应答，但本次未提交密钥',
    known: ['GET CHALLENGE 回随机字节'], unknown: ['门后内容未知'], observations: []
  }
};

console.log('=== dumpText 内容与红线 ===');
const text = dumpText(input);
ok(text.indexOf('UID: 77 75 F0 7B') >= 0, '导出 UID');
ok(text.indexOf('technology: NfcA, IsoDep') >= 0, '导出 technology');
ok(text.indexOf('NDEF text') >= 0, '导出 NDEF');
ok(text.indexOf('学号（已核对）: 1120241355') >= 0, '核对后的学号独立成行');
ok(text.indexOf('学号核对说明: 0016 第 2 段与填入学号核对命中') >= 0, '汇总说明单独成行');
ok(text.indexOf('学号核对说明: 0016 第 2 段匹配填入学号') >= 0, '流水里的 studentIdHit 单独成行');
ok(text.indexOf('学号（已核对）: 0016') < 0, '绝不把核对说明当学号');
ok(text.indexOf('卡上日期（疑似）: 2026.10.01') >= 0, '日期标「疑似」');
ok(text.indexOf('有效期') < 0, '绝不把卡上日期写成有效期');
ok(text.indexOf('[快速读（只读 APDU） · 1 步]') >= 0, '快速读流水进导出');
ok(text.indexOf('[基础轮（只读 APDU） · 1 步]') >= 0, '基础轮流水进导出');
ok(text.indexOf('[深度只读 dump · 2 条]') >= 0, '深度流水进导出');
ok(text.indexOf('[Mifare Classic 只读 dump · 1 条]') >= 0, 'Classic 流水进导出');
ok(text.indexOf('[认证门研究]') >= 0 && text.indexOf('门后内容未知') >= 0,
  '认证门 unknown 如实保留');
ok(text.indexOf('不写卡') >= 0, '导出尾部写明只读边界');

console.log('=== 疑似学号与已核对互斥 ===');
const guessed = dumpText({
  ...input,
  identity: {
    ...input.identity,
    studentId: null, studentIdNote: null,
    guessedStudentId: '1120241355', guessedStudentIdNote: '0016 BCD 段推断'
  }
});
ok(guessed.indexOf('疑似学号（未核对）: 1120241355') >= 0, '未核对学号标「疑似」');
ok(guessed.indexOf('学号（已核对）: 1120241355') < 0, '没有核对结果就不写「已核对」');
ok(guessed.indexOf('疑似学号推断说明: 0016 BCD 段推断') >= 0, '推断说明独立成行');
ok(guessed.indexOf('疑似学号（未核对）: 0016 BCD 段推断') < 0, '推断说明不当学号');

console.log('=== hasDumpData：空/全零折叠 ===');
eq(hasDumpData(input.deepLines[0]), true, '有非零数据 → 展示');
eq(hasDumpData(input.deepLines[1]), false, '全零 → 默认折叠');
eq(hasDumpData({ ...input.deepLines[0], data: '' }), false, '空数据 → 折叠');
eq(hasDumpData({ ...input.deepLines[0], data: 'ZZ' }), false, '非法 hex → 折叠（不猜）');

console.log('=== NfcPage 接线静态守卫 ===');
const page = readFileSync('entry/src/main/ets/pages/NfcPage.ets', 'utf8');
ok(page.indexOf('pasteboard.createData') >= 0, '复制走系统剪贴板');
ok(page.indexOf('showAllProbe: boolean = false') >= 0, '默认只列有数据');
ok(page.indexOf('ForEach(this.shownDeepLines()') >= 0, '展开后条数 == deepLines.length');
ok(page.indexOf('dumpText(this.dumpInput())') >= 0, '导出复用纯逻辑');
ok(page.indexOf('copyDump()') >= 0, '复制只在用户点击回调里触发');

console.log('\nALL PASS  pass=' + pass + ' fail=0');
