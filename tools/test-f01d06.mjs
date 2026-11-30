/**
 * F01-06 社区摘要缓存 + 轻量优先链：纯逻辑断言 + 源码静态守卫。
 *
 * 判据（差距文档 F01-06 原文）：
 * 1. 首次成功后再次自动连接走摘要轻量路径，不再依赖明文密码；
 * 2. 摘要为空时行为与当前一致（只提示不阻断）；
 * 3. 源码检索：不存在把学校密码明文当社区密码写入 communityPasswordDigest 的路径；
 * 4. 绝不引入 webVpnVerify / 服务端代做 CAS / 自动打码 / 绕过验证码。
 *
 *   node --experimental-transform-types tools/test-f01d06.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import {
  canRefresh, isCommunityDigest, shouldCacheCommunityDigest, shouldClearCommunityDigest,
  shouldFallbackToCredential
} from '../entry/src/main/ets/corelogic/CommunityAuthLogic.ts';

let pass = 0;
function ok(cond, name) { assert.ok(cond, name); pass++; }
function eq(a, b, name) { assert.equal(a, b, name); pass++; }
function code(rel) { return readFileSync(new URL(rel, import.meta.url), 'utf8'); }
function has(s, n) { return s.indexOf(n) >= 0; }
/** 守卫只看代码区：注释里写「不做 webVpnVerify」是文档，不算引入。 */
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/.*$/gm, '$1');
}

console.log('\n=== F01-06 社区摘要缓存 + 轻量优先链 ===');

// ── 1. 摘要格式闸门：明文密码进不来 ──
{
  eq(isCommunityDigest('0123456789abcdef0123456789abcdef'), true, '32 位小写十六进制是合法摘要');
  eq(isCommunityDigest('5f4dcc3b5aa765d61d8327deb882cf99'), true, '真实 md5 样例合法');
  eq(isCommunityDigest('0123456789ABCDEF0123456789ABCDEF'), false, '大写十六进制拒绝（md5Hex 输出小写）');
  eq(isCommunityDigest('0123456789abcdef'), false, '长度不足拒绝');
  eq(isCommunityDigest('0123456789abcdef0123456789abcdef00'), false, '长度超出拒绝');
  eq(isCommunityDigest('password'), false, '明文密码不是摘要');
  eq(isCommunityDigest('我的学号密码'), false, '中文明文不是摘要');
  eq(isCommunityDigest('0123456789abcdef0123456789abcdef' + 'salt'), false, '带盐串不是摘要');
  eq(isCommunityDigest('5f4dcc3b5aa765d61d8327deb882cf9'), false, '截断 md5 不是摘要');
  eq(isCommunityDigest('0123456789abcdef0123456789abcdeg'), false, '含 g 非十六进制不是摘要');
  eq(isCommunityDigest(''), false, '空串不是摘要');
}

// ── 2. 何时缓存 / 何时回落 / 何时清 ──
{
  eq(shouldCacheCommunityDigest('ok', true, true), true, '社区登录成功才缓存');
  eq(shouldCacheCommunityDigest('bad_cred', true, true), false, '社区凭据错不缓存');
  eq(shouldCacheCommunityDigest('ok', false, true), false, '无学号不缓存');
  eq(shouldCacheCommunityDigest('ok', true, false), false, '摘要格式非法不缓存');
  eq(shouldFallbackToCredential('bad_cred'), true, '摘要被拒 → 回落明文凭据');
  eq(shouldFallbackToCredential('failed'), true, '摘要网络失败 → 回落明文凭据');
  eq(shouldFallbackToCredential('no_cred'), true, '摘要无凭据 → 回落');
  eq(shouldFallbackToCredential('need_user'), false, '需验证码绝不回落（不绕过验证码）');
  eq(shouldFallbackToCredential('ok'), false, '摘要成功不回落');
  eq(shouldClearCommunityDigest('bad_cred'), true, '凭据被拒清摘要');
  eq(shouldClearCommunityDigest('failed'), false, '网络失败保留摘要（不是凭据错）');
  eq(shouldClearCommunityDigest('need_user'), false, '验证码场景不清摘要');
}

// ── 3. 401 刷新次数不变 ──
{
  eq(canRefresh(true, 0), true, '首次 401 允许刷新');
  eq(canRefresh(true, 1), false, '第二次 401 不再刷新（未放宽）');
  eq(canRefresh(false, 0), false, '无凭据不自动刷新');
}

// ── 4. 摘要 store 源码守卫 ──
{
  const store = stripComments(code('../entry/src/main/ets/data/CommunityDigestStore.ts'));
  const saveAt = store.indexOf('static async save(');
  const saveEnd = store.indexOf('static async load()', saveAt + 1);
  const saveBody = store.slice(saveAt, saveEnd > 0 ? saveEnd : store.length);
  ok(has(store, "const KEY_DIGEST: string = 'bit101_community_digest_v1'"), '摘要键带 bit101 前缀与版本号');
  ok(has(saveBody, 'isCommunityDigest(digest)'), 'save 方法体内校验摘要格式（明文被挡）');
  ok(has(store, 'Prefs.putString(KEY_DIGEST, digest)'), '只把 digest 写入 Prefs');
  ok(!has(store, 'Prefs.putString(KEY_DIGEST, password)'), '绝不写 school password 进摘要键');
  ok(!has(store, 'md5Hex'), 'store 只读写，不做摘要派生（派生归 service）');
  ok(has(store, "' digestLen=' + digest.length"), '日志只记摘要长度不记内容');
  ok(has(store, 'static async clear()'), '提供 clear 供登出清');
}

// ── 5. service 轻量优先链守卫 ──
{
  const svc = stripComments(code('../entry/src/main/ets/service/CommunityAuthService.ts'));
  const digestAt = svc.indexOf('CommunityDigestStore.load()');
  const credAt = svc.indexOf('AutoLoginCredentialStore.load()');
  ok(digestAt >= 0, 'renew 读摘要缓存');
  ok(credAt > digestAt, '摘要读在明文凭据之前（轻量优先）');
  ok(has(svc, 'loginWithDigest(') && has(svc, 'cached.sid, cached.digest'),
    '摘要命中走专用轻量路径');
  ok(has(svc, 'JSON.stringify({ sid: sid.trim(), password: digest })'), 'POST body 用 digest 而非明文');
  ok(has(svc, 'CasCrypto.md5Hex(password)'), '用户密码路径仍先 md5');
  ok(has(svc, 'CommunityDigestStore.save(sid.trim(), digest)'), '只保存成功那次的 digest');
  ok(has(svc, 'shouldCacheCommunityDigest('), '缓存条件走纯函数判定');
  ok(has(svc, 'shouldFallbackToCredential('), '回落条件走纯函数判定');
  // 集成层红线：need_user/ok 必须在读明文凭据之前直接 return。
  // 只切 renew 方法体，不用全文件子串——否则删掉 return 也能在别处匹配到同名串而假绿。
  const renewAt = svc.indexOf('static async renew(');
  const renewEnd = svc.indexOf('\n  static ', renewAt + 1);
  const renewBody = renewAt < 0 ? '' :
    svc.slice(renewAt, renewEnd > renewAt ? renewEnd : svc.length);
  const gateAt = renewBody.indexOf('if (!shouldFallbackToCredential(viaDigest.kind))');
  const retAt = renewBody.indexOf('return viaDigest;');
  const credLoadAt = renewBody.indexOf('AutoLoginCredentialStore.load()');
  ok(gateAt >= 0 && retAt > gateAt && credLoadAt > retAt,
    'renew 内 need_user/ok 早于明文凭据读取直接 return（集成层红线）');
  ok(has(svc, 'res.status === 401') && has(svc, 'attempts + 1'), '401 刷新闸门未改');
  ok(!has(svc, 'webVpnVerify'), '不引入 webVpnVerify');
  ok(!has(svc, 'captcha'), '不碰验证码');
}

// ── 6. 全源码红线扫描：没有任何 save 调用把明文密码当摘要 ──
{
  const root = new URL('../entry/src/main/ets/', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
  const files = [];
  const walk = (dir) => {
    for (const ent of readdirSync(dir, { withFileTypes: true })) {
      const p = join(dir, ent.name);
      if (ent.isDirectory()) {
        walk(p);
      } else if (ent.name.endsWith('.ts') || ent.name.endsWith('.ets')) {
        files.push(p);
      }
    }
  };
  walk(root);
  ok(files.length > 100, '源码扫描覆盖 ' + files.length + ' 个 ts/ets 文件');
  const badSave = [];
  const badVpn = [];
  for (const f of files) {
    const text = stripComments(readFileSync(f, 'utf8'));
    const lines = text.split('\n');
    for (const line of lines) {
      if (has(line, 'CommunityDigestStore.save(') && has(line, 'password')) {
        badSave.push(f + ': ' + line.trim());
      }
    }
    if (/webvpnverify|webvpn|服务端代做\s*cas/i.test(text)) {
      badVpn.push(f);
    }
  }
  ok(badSave.length === 0, '无明文密码写入社区摘要的路径' + (badSave.length ? ' → ' + badSave[0] : ''));
  ok(badVpn.length === 0, '无 webVpnVerify / 服务端代做 CAS 源码' + (badVpn.length ? ' → ' + badVpn[0] : ''));
}

// ── 7. 登出清理与页面接线 ──
{
  const session = code('../entry/src/main/ets/data/SessionStore.ts');
  const logoutAt = session.indexOf('static async logoutAll()');
  const logoutEnd = session.indexOf('\n  static ', logoutAt + 1);
  const logoutBody = session.slice(logoutAt, logoutEnd > 0 ? logoutEnd : session.length);
  ok(logoutAt >= 0 && has(logoutBody, 'CommunityDigestStore.clear()'),
    'logoutAll 方法体内清社区摘要（换账号不残留）');
  ok(has(logoutBody, 'FakeCookieStore.clear()'),
    '摘要生命周期与 fakeCookie 一致：同一入口都清');
  const page = code('../entry/src/main/ets/pages/LoginPage.ets');
  ok(!has(page, 'autoConnectCommunity(ctx, cred.username, cred.password)'),
    '短信路径不再手取明文密码传给社区');
  ok(has(page, 'CommunityAuthService.renew(ctx)'), '短信路径走摘要优先 renew');
}

// ── 8. 登记 / 版本号 / 文档回写 ──
{
  const runner = code('./run-tests.sh');
  ok(has(runner, 'test-f01d06'), '新套件已登记进 run-tests.sh');
  const app = code('../AppScope/app.json5');
  // 语义锚点：F01-06 落地于 alpha.63，之后版本只增不减（避免每次提版都改这条）。
  const vc = /"versionCode":\s*(\d+)/.exec(app);
  const vn = /"versionName":\s*"1\.0\.0-alpha\.(\d+)"/.exec(app);
  ok(vc !== null && vn !== null && Number(vc[1]) >= 63 && Number(vn[1]) >= 63,
    '版本号不低于 alpha.63 / versionCode 63（F01-06 落地基线，只增不减）');
  const gap = code('../docs/parity-gap/01-login-session.md');
  ok(has(gap, '用户拍板我方方案，Android 无等价实现'), '差距文档写明方案来源');
  ok(has(gap, 'F01-06') && has(gap, '真机待验'), '差距文档 F01-06 进度条目标注真机待验');
  const road = code('../docs/ROADMAP.md');
  ok(has(road, 'alpha.63'), 'ROADMAP 有 alpha.63 条目');
}

console.log('\nALL PASS pass=' + pass + ' fail=0');
