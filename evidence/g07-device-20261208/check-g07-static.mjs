/**
 * G07 剩余项「静态接线守卫」——只证明源码接线/常量/判据存在且自洽，
 * 绝不代表真机已验。真机项一律以 dumpLayout/截图/日志一手证据为准。
 *
 * 每项都可证伪：改坏任一源码接线 → 对应断言 EXIT=1；恢复 sha256 一致 → EXIT=0。
 * 用法：node check-g07-static.mjs
 */
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
let pass = 0;
const fails = [];
function ok(v, msg) {
  if (v) { pass++; return; }
  fails.push(msg);
}
function src(p) { return readFileSync(join(root, p), 'utf8'); }
function group(name) { console.log('=== ' + name + ' ==='); }

// ---- G07-05 缩放倍率持久化 ----
group('G07-05 缩放倍率持久化（静态）');
{
  const s = src('entry/src/main/ets/data/MapSettingsStore.ts');
  ok(s.includes("'ui_map_scale'"), 'key=ui_map_scale');
  ok(/loadMapScale[\s\S]*loadMapScale/.test(s + s), '有 loadMapScale');
  ok(s.includes('await Prefs.putNumber'), '写盘用 Prefs.putNumber（跨进程）');
  ok(s.includes('normalizeScale'), '写前归一化');
  const page = src('entry/src/main/ets/pages/MapPage.ets');
  ok(page.includes('this.loadScale()'), 'aboutToAppear 读回');
  ok(page.includes('saveMapScale(value)'), '滑杆 onChange 写盘');
  ok(page.includes('.onChange((value: number) => this.onScaleChange(value))'), 'Slider 绑定 onChange');
  // G07-05 布局回归守卫：面板底边必须贴内容区底边向上展开，不能向下伸进 BottomNavBar。
  // 旧写法 position y:'100%' + markAnchor y:0 把面板左上角钉在内容区底边，
  // 面板整体落到 [2587,2674] 被后渲染的底栏 [2604,2760] 覆盖 ⇒ Slider 真机 0 命中。
  const badAnchor = /\.position\(\{ x: 0, y: '100%' \}\)\s*\.markAnchor\(\{ x: 0, y: 0 \}\)/;
  const goodAnchor = /\.position\(\{ x: 0, y: '100%' \}\)\s*\.markAnchor\(\{ x: 0, y: '100%' \}\)/;
  ok(!badAnchor.test(page), '底部设置栏不再用 y:100%+anchor 0 错误锚点（防回退）');
  ok(goodAnchor.test(page), '底部设置栏锚点=自身底边：贴内容区底边向上展开');
  const cache = src('entry/src/main/ets/corelogic/CacheIndex.ts');
  ok(!cache.includes('ui_map_scale'), '清缓存白名单不含 ui_map_scale');
}

// ---- G07-03 瓦片磁盘缓存（策略声明，非强制配额）----
group('G07-03 瓦片磁盘缓存策略（静态，非真机配额）');
{
  const p = src('entry/src/main/ets/corelogic/MapTileCachePolicy.ts');
  ok(p.includes('7 * 24 * 60 * 60 * 1000'), 'TTL=7天常量');
  ok(p.includes('10 * 1024 * 1024'), '上限=10MB常量');
  ok(p.includes('evictKeys'), 'LRU 淘汰函数存在');
  const html = src('entry/src/main/resources/rawfile/map.html');
  ok(html.includes('https://map.bit101.flwfdd.xyz/tile/'), '瓦片 URL 同源');
  ok(!/cache-buster|Math\.random|\?t=Date/.test(html), '瓦片 URL 无随机参数（HTTP 缓存 key 稳定）');
  const page = src('entry/src/main/ets/pages/MapPage.ets');
  ok(page.includes('.cacheMode(CacheMode.Default)'), 'ArkWeb 磁盘缓存开启');
  ok(page.includes('.domStorageAccess(true)'), 'domStorage 开启');
}

// ---- G07-14 ODbL 署名可点击 ----
group('G07-14 ODbL 署名可点击（静态）');
{
  const html = src('entry/src/main/resources/rawfile/map.html');
  ok(/<div id="attrib"><a href="https:\/\/www\.openstreetmap\.org\/copyright">/.test(html), '署名是<a>且指向版权页');
  ok(html.includes('© OpenStreetMap contributors'), '署名文字保留');
  ok(/pointer-events:\s*auto/.test(html), '署名 pointer-events 可点（非 none）');
  const page = src('entry/src/main/ets/pages/MapPage.ets');
  ok(page.includes('.onLoadIntercept('), 'MapPage 导航拦截');
  ok(page.includes('this.handOffExternal('), '署名链接交系统浏览器');
}

// ---- G07-06 外链策略 ----
group('G07-06 外链策略（静态）');
{
  const e = src('entry/src/main/ets/corelogic/WebEntryLogic.ts');
  ok(e.includes("isSchoolHost(host) || isBit101Host(host) || host === CAMPUS_NET_PORTAL_HOST"), '内部域=学校+bit101+10.0.0.55');
  const w = src('entry/src/main/ets/pages/WebServicesPage.ets');
  ok(w.includes('openExternal'), '外部链接交系统浏览器');
  ok(w.includes('没有可用的浏览器'), '无浏览器 toast 不崩');
  ok(!w.includes('本版不做外部浏览器跳转'), '旧「本版不跳」已移除');
  for (const p of ['entry/src/main/ets/pages/WorldWebPage.ets', 'entry/src/main/ets/pages/WebShellPage.ets']) {
    const s = src(p);
    ok(s.includes('.onLoadIntercept('), p + ' 有导航拦截');
    ok(s.includes('this.handOffExternal('), p + ' 拦下交系统');
  }
}

// ---- G07-09 关于页自动检查更新开关 ----
group('G07-09 自动检查更新开关（静态）');
{
  const u = src('entry/src/main/ets/data/UpdateSettings.ts');
  ok(u.includes('about_auto_check_update_v1'), '开关持久化 key');
  ok(u.includes('DEFAULT_AUTO_CHECK_UPDATE: boolean = true'), '默认开=true');
  const a = src('entry/src/main/ets/pages/AboutPage.ets');
  ok(a.includes('loadAutoCheckUpdate().then'), '进页读开关');
  ok(/if \(on\) \{[\s\S]*?await this\.doCheckUpdate\(\)/.test(a), '仅开时自动发检查');
  ok(a.includes("onClick(() => { this.doCheckUpdate(); })"), '手动按钮始终可用');
  ok(a.includes('saveAutoCheckUpdate(v)'), '切换落盘');
}

// ---- G07-01/G07-02 空教室开关与阈值 ----
group('G07-01/G07-02 空教室开关与阈值（静态）');
{
  const c = src('entry/src/main/ets/corelogic/ClassroomFree.ts');
  ok(/DEFAULT_FREE_MINUTES[^=]*=\s*5/.test(c), '阈值默认 5 分钟');
  ok(/DEFAULT_HIDE_BUSY[^=]*=\s*true/.test(c), '隐藏不空闲默认 true');
  const s = src('entry/src/main/ets/data/ClassroomSettings.ts');
  ok(s.includes('classroom_free_minutes'), '阈值持久化 key');
  const pg = src('entry/src/main/ets/pages/FreeClassroomSettingsPage.ets');
  ok(pg.includes('隐藏当前不空闲的教室'), '开关 UI 存在');
  ok(pg.includes('空闲时段阈值'), '阈值 UI 存在');
  ok(pg.includes('toggleHideBusy(on)'), '开关写盘');
  ok(pg.includes('saveMinutes()'), '阈值写盘');
}

// ---- G07-04 遗留动态项（consume 一次性，静态）----
group('G07-04 「已定位到」一次性 consume（静态）');
{
  const m = src('entry/src/main/ets/corelogic/MapTarget.ts');
  ok(/consumeMapTarget[\s\S]*?pending = null;[\s\S]*?return t;/.test(m), 'consume 取完清空 pending');
  const idx = src('entry/src/main/ets/pages/Index.ets');
  ok(idx.includes('onMapNav') || idx.includes('isMapNavRequest'), 'Index 消费导航请求');
}

const total = pass + fails.length;
if (fails.length) {
  console.log('\nFAIL=' + fails.length + '/' + total);
  fails.forEach(f => console.log('  ✗ ' + f));
  process.exit(1);
}
console.log('\nALL PASS  assertions=' + pass + '  (静态守卫，非真机证据)');
process.exit(0);
