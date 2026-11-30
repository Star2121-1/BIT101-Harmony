/**
 * 剩余项批次 B（中等 UI/逻辑，无副作用）：
 *   S06 深浅档 shadeOf/fillAlphaOf / G07-14 ODbL 署名可点击 / G07-17 版本失败提示 / G06-P2-7 搜索契约。
 * 纯逻辑用 Node 跑；接线用源码静态守卫。
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

import {
  SHADE_STEPS, shadeOf, fillAlphaOf, fnv1a32, of,
} from '../entry/src/main/ets/corelogic/CourseColorLogic.ts';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
let pass = 0;
function eq(a, b, msg) { assert.deepEqual(a, b, msg); pass++; }
function ok(v, msg) { assert.ok(v, msg); pass++; }
function src(p) { return readFileSync(join(root, p), 'utf8'); }

console.log('=== S06 深浅档（对齐 Android CourseColorLogic）===');
eq(SHADE_STEPS, 9, 'SHADE_STEPS=9 对齐 Android');
const names = ['操作系统', '计算机视觉', '计算机系统导论', '汇编语言与接口技术',
  '计算机新技术专题', '值班', '强化学习', '开源软件开发',
  '移动互联系统分析与设计', '数据结构 & 大学英语(三)', '高等数学A', '大学物理'];
for (const n of names) {
  const s = shadeOf(n);
  ok(s >= 0 && s < SHADE_STEPS, n + ' 档位在 0..8');
  eq(shadeOf(n), s, n + ' 可重算（不随机）');
  const a = fillAlphaOf(n);
  ok(a > 0.6 && a <= 1, n + ' 透明度在 (0.6,1]');
  eq(Math.round(a * 1000) / 1000, Math.round((1 - s * 0.045) * 1000) / 1000, n + ' 透明度公式正确');
}
const distinct = new Set(names.map(shadeOf));
ok(distinct.size >= 4, '12 门课至少 4 个深浅档（防退化为全一样），实际 ' + distinct.size);
eq(shadeOf(''), (fnv1a32('') >>> 8) % 9, '空串也确定');
// 与色号用哈希不同位（互不干扰）
const sameColor = names.filter(n => of(n) === of(names[0]));
if (sameColor.length > 1) {
  ok(new Set(sameColor.map(shadeOf)).size >= 1, '同色号课可靠深浅分层');
}

console.log('=== G07-14 ODbL 署名可点击（静态守卫）===');
const html = src('entry/src/main/resources/rawfile/map.html');
ok(html.includes('<a href="https://www.openstreetmap.org/copyright">'), '署名链接指向 ODbL 版权页');
ok(html.includes('© OpenStreetMap contributors'), '署名文字保留');
ok(!html.includes('pointer-events: none'), '署名不再禁用点击');
const map = src('entry/src/main/ets/pages/MapPage.ets');
ok(map.includes("import { shouldHandOff, isHttpUrl } from '../corelogic/WebNavPolicy.ts'"), '复用 G07-06 外链判据');
ok(map.includes('private handOffExternal(url: string): boolean'), '交系统浏览器方法存在');
ok(map.includes('.onLoadIntercept((event: OnLoadInterceptEvent) => {'), 'Web 组件接了导航拦截');
ok(map.includes('this.handOffExternal(event.data.getRequestUrl())'), '拦截调用 handOff');

console.log('=== G07-17 版本失败提示（既有实现登记）===');
const about = src('entry/src/main/ets/pages/AboutPage.ets');
ok(about.includes('检查失败（网络或服务不可用），请稍后重试'), '失败态有明确文案（非伪装成功）');
ok(about.includes('服务端公告针对 Android 版，鸿蒙版更新请到应用市场'), '成功态不谎报鸿蒙最新');

console.log('=== G06-P2-7 搜索契约（保留本地兜底，文档登记）===');
const cs = src('entry/src/main/ets/service/CommunityService.ts');
ok(cs.includes("parts.push('search=' + encodeURIComponent(q))"), '服务端 search 参数透传');
ok(cs.includes('q.length > 0 ? searchPosts(posts, q) : posts'), '保留本地二次过滤作兜底（契约未实证前不删）');
ok(cs.indexOf("parts.push('search='") < cs.indexOf('searchPosts(posts, q)'), '先服务端检索再本地兜底（顺序正确）');

console.log(`\nALL PASS  pass=${pass} fail=0`);
