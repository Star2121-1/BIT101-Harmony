// 子组件响应式绑定守卫（源码级，不跑 ArkUI）
//
// 起因（2026-12-18 真机）：交通页点「发车站点 / 时刻表版本」chip，下面的时刻表切了，
// 但 chip 自己的高亮不变；座位页同样的 chip 也一样。根因：子组件用**普通成员**
// （没有 @Prop）接收父组件的动态值 —— ArkUI 里普通成员只在创建时取一次，父组件
// 后续状态变化不会同步到子组件。编译不报、逻辑单测抓不到，只有真机看得见。
//
// 这条守卫扫描所有非 @Entry 的 @Component：
//   父组件以 `Struct({ key: 动态表达式 })` 形式传入、而子组件把该 key 声明为
//   普通成员 / @State（非 @Prop/@Link/@ObjectLink）且不是回调类型（`=>`）→ FAIL。
//
//   node --experimental-transform-types tools/test-propbind.mjs
//
// 守卫自身可证伪：脚本内置「坏样本必须被检出 / 好样本必须放行」的自检。

import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, dirname, resolve, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const ETS_DIR = join(ROOT, 'entry/src/main/ets');

let passed = 0;
let failed = 0;
function ok(cond, msg) {
  if (cond) { passed++; console.log('PASS ' + msg); }
  else { failed++; console.log('FAIL ' + msg); }
}

function walkEts(dir, out) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) walkEts(p, out);
    else if (p.endsWith('.ets')) out.push(p);
  }
  return out;
}

/** 解析一个文件里所有非 @Entry 的 @Component struct 成员：name -> { dec, type } */
function parseComponents(text) {
  const out = {};
  const lines = text.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    if (!/^\s*@Component\b/.test(lines[i])) continue;
    if (i > 0 && /@Entry/.test(lines[i - 1])) continue;
    let j = i + 1;
    while (j < lines.length && !/^\s*(export\s+)?struct\s+\w+/.test(lines[j])) {
      if (j - i > 8) break;
      j++;
    }
    const m = /^\s*(?:export\s+)?struct\s+(\w+)/.exec(lines[j] || '');
    if (!m) continue;
    const name = m[1];
    const members = {};
    let k = j + 1;
    while (k < lines.length && !lines[k].startsWith('}')) {
      const st = lines[k].trim();
      if (st.startsWith('@')) {
        const dec = st.split(/\s+/)[0];
        let mm = /^@\w+(?:\([^)]*\))?\s+(?:private\s+|public\s+)?(\w+)\s*[:?]\s*(.*)$/.exec(st);
        if (!mm && k + 1 < lines.length) {
          mm = /^\s*(?:private\s+|public\s+)?(\w+)\s*[:?]\s*(.*)$/.exec(lines[k + 1]);
        }
        if (mm) members[mm[1]] = { dec, type: mm[2] || '' };
      } else {
        const mm = /^\s{2}(?:private\s+|public\s+)?(\w+)\s*[:?]\s*(.*)$/.exec(lines[k]);
        if (mm && !mm[1].includes('(')) members[mm[1]] = { dec: '(plain)', type: mm[2] || '' };
      }
      k++;
    }
    out[name] = members;
  }
  return out;
}

/** 扫描所有文件，返回违规列表 */
function findViolations(files) {
  const comps = {};
  for (const [f, text] of Object.entries(files)) {
    Object.assign(comps, parseComponents(text));
  }
  const issues = [];
  for (const [f, text] of Object.entries(files)) {
    for (const [name, members] of Object.entries(comps)) {
      const re = new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\s*\\(\\s*\\{', 'g');
      let m;
      while ((m = re.exec(text)) !== null) {
        const seg = text.slice(m.index + m[0].length, m.index + m[0].length + 800);
        let depth = 1, idx = 0;
        while (idx < seg.length && depth > 0) {
          if (seg[idx] === '{') depth++;
          else if (seg[idx] === '}') depth--;
          idx++;
        }
        const body = seg.slice(0, idx);
        for (const [key, info] of Object.entries(members)) {
          const km = new RegExp('\\b' + key + '\\s*:\\s*([^,\\n}]+)').exec(body);
          if (!km) continue;
          const val = km[1].trim();
          const dynamic = val.includes('this.') || val.includes('?') || val.includes('()');
          if (!dynamic) continue;
          if (info.type.includes('=>') || info.type.includes('Function')) continue;
          if (['@Prop', '@Link', '@ObjectLink'].includes(info.dec)) continue;
          issues.push({
            file: relative(ROOT, f).replace(/\\/g, '/'),
            comp: name, key, dec: info.dec, val: val.slice(0, 50),
          });
        }
      }
    }
  }
  return issues;
}

/** 扫描 @Builder 按值传参却传了动态表达式（ArkUI 中 Builder 值参数不随状态刷新） */
function findBuilderIssues(files) {
  const issues = [];
  for (const [f, text] of Object.entries(files)) {
    const lines = text.split(/\r?\n/);
    const builders = {};
    for (let i = 0; i < lines.length; i++) {
      if (/^\s*@Builder\s*$/.test(lines[i]) && i + 1 < lines.length) {
        const m = /^\s*(?:private\s+)?(\w+)\s*\(([^)]*)\)/.exec(lines[i + 1]);
        if (m && m[2].trim().length > 0) builders[m[1]] = m[2].trim();
      }
    }
    for (const name of Object.keys(builders)) {
      const re = new RegExp('this\\.' + name + '\\s*\\(', 'g');
      let m;
      while ((m = re.exec(text)) !== null) {
        const seg = text.slice(m.index + m[0].length, m.index + m[0].length + 400);
        let depth = 1, idx = 0;
        while (idx < seg.length && depth > 0) {
          if (seg[idx] === '(') depth++;
          else if (seg[idx] === ')') depth--;
          idx++;
        }
        const args = seg.slice(0, idx);
        if (args.includes('this.')) {
          const line = text.slice(0, m.index).split(/\r?\n/).length;
          issues.push({
            file: relative(ROOT, f).replace(/\\/g, '/'),
            builder: name, line, args: args.replace(/\s+/g, ' ').slice(0, 60),
          });
        }
      }
    }
  }
  return issues;
}

// ── 0. 守卫自检（可证伪）──
{
  const bad = [
    ['@Component\nstruct Foo {\n  label: string = \'\';\n  selected: boolean = false;\n  build() { Text(this.label) }\n}',
      '@Entry\n@Component\nstruct Page {\n  @State cur: string = \'a\';\n  build() { Foo({ label: this.cur, selected: this.cur === \'a\' }) }\n}'],
  ];
  const good = [
    ['@Component\nstruct Foo {\n  @Prop label: string = \'\';\n  @Prop selected: boolean = false;\n  build() { Text(this.label) }\n}',
      '@Entry\n@Component\nstruct Page {\n  @State cur: string = \'a\';\n  build() { Foo({ label: this.cur, selected: this.cur === \'a\' }) }\n}'],
  ];
  const badIssues = findViolations(Object.fromEntries(bad.map((p, i) => ['bad' + i + '.ets', p.join('\n')])));
  const goodIssues = findViolations(Object.fromEntries(good.map((p, i) => ['good' + i + '.ets', p.join('\n')])));
  ok(badIssues.length === 2, '自检：普通成员接收动态值必须被检出（检出 ' + badIssues.length + ' 条）');
  ok(goodIssues.length === 0, '自检：@Prop 接收动态值必须放行（检出 ' + goodIssues.length + ' 条）');
  const bBad = findBuilderIssues({
    'x.ets': '@Component\nstruct P {\n  @State n: number = 0;\n  @Builder\n  title(t: string) {\n    Text(t)\n  }\n  build() { Column() { this.title(\'共 \' + this.n) } }\n}',
  });
  const bGood = findBuilderIssues({
    'y.ets': '@Component\nstruct P {\n  @State n: number = 0;\n  @Builder\n  title(t: string) {\n    Text(t)\n  }\n  build() { Column() { this.title(\'静态\') } }\n}',
  });
  ok(bBad.length === 1, '自检：@Builder 传动态表达式必须被检出（检出 ' + bBad.length + ' 条）');
  ok(bGood.length === 0, '自检：@Builder 传静态值必须放行（检出 ' + bGood.length + ' 条）');
}

// ── 1. 全仓扫描 ──
const files = {};
for (const f of walkEts(ETS_DIR, [])) files[f] = readFileSync(f, 'utf8');
const issues = findViolations(files);
if (issues.length > 0) {
  for (const it of issues) {
    console.log('  ✗ ' + it.file + ' :: ' + it.comp + '.' + it.key + ' (' + it.dec + ') <- ' + it.val);
  }
}
ok(issues.length === 0, '全仓无非响应式子组件传值（普通成员/@State 接收父组件动态值）');

const bIssues = findBuilderIssues(files);
if (bIssues.length > 0) {
  for (const it of bIssues) {
    console.log('  ✗ ' + it.file + ':' + it.line + ' :: this.' + it.builder + '(' + it.args + ')');
  }
}
ok(bIssues.length === 0, '全仓无 @Builder 按值传动态表达式（值参数不随状态刷新）');

// ── 2. 已修点的点名回归（2026-12-18 真机）──
const read = (p) => readFileSync(join(ETS_DIR, p), 'utf8');
const shuttle = read('pages/ShuttlePage.ets');
const seat = read('pages/SeatPage.ets');
const seatmap = read('pages/SeatMapPage.ets');
const fab = read('components/shell/FabColumn.ets');
ok(/struct ShuttleChip[\s\S]{0,600}@Prop selected: boolean/.test(shuttle), 'ShuttleChip.selected 必须是 @Prop');
ok(/struct ShuttleChip[\s\S]{0,600}@Prop label: string/.test(shuttle), 'ShuttleChip.label 必须是 @Prop');
ok(/struct SeatChip[\s\S]{0,600}@Prop selected: boolean/.test(seat), 'SeatChip.selected 必须是 @Prop');
ok(/struct SeatChip[\s\S]{0,600}@Prop label: string/.test(seat), 'SeatChip.label 必须是 @Prop');
ok(/struct SeatMapChip[\s\S]{0,600}@Prop label: string/.test(seatmap), 'SeatMapChip.label 必须是 @Prop');
ok(/@Prop actions: FabAction\[\]/.test(fab), 'FabColumn.actions 必须是 @Prop');

console.log('\n=== 结果：通过 ' + passed + ' 条，失败 ' + failed + ' 条 ===');
process.exit(failed > 0 ? 1 : 0);
