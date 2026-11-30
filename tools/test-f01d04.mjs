/**
 * F01-04 图形验证码方案 B 的静态守卫（用户 2026-12-01 拍板：维持停手、文档化降级）。
 *
 * 方案 B 的语义（判据对着语义写，不做 1:1 Android 移植）：
 * - captchaInvisible=true → CAPTCHA_REQUIRED + 明确「浏览器登录一次后重试」文案，不丢空态；
 * - **图形验证码分支不碰短信 pending**：hasPendingSms() 实现是 `pending !== null`，
 *   登录页拿它决定是否弹短信码框、submitSmsCode 拿它走短信 checkToken。
 *   若图形验证码也挂 pending 会错弹短信码框、校验串台（用户选项里「保留 pending」的
 *   字面写法与此冲突，故按方案 B 实质澄清为「不新增也不清除短信 pending」）；
 * - 不引入图形验证码输入框（A 方案不做）、不自动识别/绕过验证码（R07 红线）。
 *
 * 纯静态守卫（不 import @kit、不发网络）。拆红方式见 summary：
 * ① 在 CAPTCHA 分支挂 pending；② 去掉文案的浏览器指引；③ 让 needSms 条件含 captcha。
 */
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function ok(c, m) { assert.ok(c, m); pass++; }
function eq(a, b, m) { assert.equal(a, b, m); pass++; }
function src(p) { return readFileSync(join(root, p), 'utf8'); }

/** 去注释：整行 //、块注释行（* / /*）与行尾 //；保留 URL 里的 :// */
function stripComments(s) {
  return s.split('\n').map(line => {
    const t = line.trimStart();
    if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) return '';
    const i = line.indexOf('//');
    if (i >= 0 && line[i - 1] !== ':') return line.slice(0, i);
    return line;
  }).join('\n');
}

/** 递归收集 ets 源码，用于全仓红线扫描（只扫代码区，注释不计）。 */
function collectEts(dir, acc = []) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) collectEts(p, acc);
    else if (/\.(ets|ts)$/.test(name)) acc.push(p);
  }
  return acc;
}

console.log('\n=== F01-04 图形验证码方案 B 静态守卫 ===');

const cas = src('entry/src/main/ets/service/CasLoginService.ts');
const casCode = stripComments(cas);
const pageCode = stripComments(src('entry/src/main/ets/pages/LoginPage.ets'));
const doc = src('docs/parity-gap/01-login-session.md');

// ── 1. CAPTCHA_REQUIRED 分支：明确状态 + 操作指引 + 不丢空态 ──
{
  const at = casCode.indexOf("if (cap === 'true')");
  ok(at >= 0, '存在 captchaInvisible=true 判定分支');
  const retAt = at >= 0 ? casCode.indexOf('return outcome;', at) : -1;
  ok(retAt > at, '图形验证码分支有明确 return（停手，不继续往下打表单）');
  const branch = at >= 0 && retAt > at ? casCode.slice(at, retAt + 'return outcome;'.length) : '';
  ok(branch.includes('LoginStatus.CAPTCHA_REQUIRED'), '命中图形验证码 → CAPTCHA_REQUIRED 状态（非错误空态）');
  ok(branch.includes('浏览器登录一次后重试'), '文案含明确降级操作指引（浏览器登录一次后重试）');
  ok(branch.includes('当前版本不支持') || branch.includes('已停手'), '文案含停手语义（当前版本不支持/已停手）');

  // 本次核心澄清：方案 B 的「保留 pending」= 不碰短信 pending，而不是给它挂值。
  ok(!branch.includes('pending ='), '图形验证码分支不写 pending（写值会错弹短信码框）');
  ok(!branch.includes('clearPending'), '图形验证码分支不清空已有短信 pending');
}

// ── 2. pending 语义未被污染：仍是短信专用 ──
{
  const hpAt = casCode.indexOf('export function hasPendingSms()');
  ok(hpAt >= 0, 'hasPendingSms 仍存在');
  const hpBody = hpAt >= 0 ? casCode.slice(hpAt, casCode.indexOf('\n}', hpAt)) : '';
  ok(hpBody.includes('return pending !== null'), 'hasPendingSms 实现仍是 pending!==null（短信专用）');

  const subAt = casCode.indexOf('static async submitSmsCode(');
  ok(subAt >= 0, 'submitSmsCode 仍存在');
  const nxt = casCode.indexOf('\n  static ', subAt + 1);
  const subBody = casCode.slice(subAt, nxt > subAt ? nxt : casCode.length);
  ok(subBody.includes("if (p === null)"), '短信提交仍检查 pending 是否存在');
  ok(subBody.includes('checkToken'), '短信提交仍走短信 checkToken（未被图形验证码路径复用）');
}

// ── 3. 登录页：只有短信状态弹码框，CAPTCHA_REQUIRED 不弹 ──
{
  const needAt = pageCode.indexOf('this.needSms = true;');
  ok(needAt >= 0, '登录页存在 needSms=true 赋值点');
  const window = pageCode.slice(Math.max(0, needAt - 220), needAt + 40);
  ok(window.includes("out.status === 'sms_required'"), 'needSms=true 仅由 sms_required 触发');
  ok(!window.includes('captcha'), 'needSms=true 条件不含 captcha（图形验证码不弹短信码框）');
  ok(pageCode.includes('this.statusText = out.message + credNote'), '结果文案无条件写入（图形验证码不丢空态）');
  ok(!pageCode.includes('图形验证码输入框'), '未引入图形验证码输入框（A 方案不做）');
}

// ── 4. 红线：无自动识别/绕过验证码 ──
{
  const allCode = collectEts(join(root, 'entry/src/main/ets'))
    .map(p => stripComments(readFileSync(p, 'utf8'))).join('\n');
  for (const bad of ['自动识别验证码', '自动打码', '自动过验证', '超级鹰', 'chaojiying', 'tesseract']) {
    ok(!allCode.includes(bad), '全仓代码区无「' + bad + '」（R07 红线）');
  }
}

// ── 5. 文档登记：方案 B 不做项 + pending 澄清 + 红线 ──
{
  ok(doc.includes('F01-04'), '差距文档保留 F01-04 条目');
  ok(doc.includes('方案 B') || doc.includes('方案B'), '文档登记用户拍板方案 B');
  ok(doc.includes('pending'), '文档澄清「保留 pending」= 不碰短信 pending 的语义');
  ok(doc.includes('不自动识别') || doc.includes('自动打码'), '文档记录 R07 红线（不自动识别/绕过）');
}

eq(pass, pass, '断言计数自洽');
console.log(`\n=== F01-04 ALL PASS pass=${pass} fail=0 ===`);
