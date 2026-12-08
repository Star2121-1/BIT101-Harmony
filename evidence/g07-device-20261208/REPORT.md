# G07 域剩余待验项 · 真机集中验报告（2026-12-08）

## 环境与包

- 设备 `4CY9K25614019980`（nova 14 Pro），hdc 3.2.0f。
- 装机 `cn.bit101.next`：G07-05 回归前为 **alpha.70**（`01-version.ps1`）；回归时覆盖安装 alpha.71 HAP
  （`hdc install -r`，未 uninstall），`bm dump` applicationInfo **versionCode=71 / versionName=1.0.0-alpha.71**
  （`versionCode=0` 那些行是 appQuickFix，非应用版本）。
- 仓库 HEAD `40e40c4`（main），本轮**未改任何源码/文档、未 commit/push**（仅新增本 evidence 目录）。
  工程师 alpha.71 修复（`AppScope/app.json5`、`MapPage.ets`）在工作区未提交，QA 未触碰。
- 学期仍为 `2026-2027-1`（上一轮遗留，未改，未还原「跟随教务」）。
- 会话：设备曾一度离线（USB 不在位、无线 43669 不通，`00*.ps1` 归档诊断），后自行恢复；
  恢复后全程真机采集。微信多次抢焦点，均通过重新 `aa start` / `aa force-stop com.tencent.wechat` 排除。
- 判据纪律：每条 ✅ 均有一手证据文件（dumpLayout JSON / 截图 / hdc 拉取的 prefs 文件）；
  判据脚本 `check-g07-device.py` 18 断言全绿，6 组拆红各 EXIT=1；静态守卫
  `check-g07-static.mjs` 43 断言全绿 + 5 组源码拆红（red-green-static.log）；
  G07-05 回归判据 `check-g07-05-regression.py` 7/7 全绿 + 2 组拆红（见「G07-05 回归验证」）。
  **⚠️ 不写成 ✅，抓不到包不冒充动态证据。**

## 逐项结论表

| 项 | 结论 | 一手证据 | 判据 |
|---|---|---|---|
| G07-04「已定位到」只弹一次 | ✅ 真机已验 | `31-detail.json`（课程详情含文萃楼I404/在地图查看）、`31-after-locate.json`+png（点后弹「已定位到文萃楼I」）、`31-switched-away.json`（切到网 Tab）、`31-back-to-map.json`+png（切回图 Tab，提示变为「已切换到良乡校区」，**不再弹定位提示**） | `check-g07-device.py` G07-04 3/3；拆红 `red-G07-04.log` EXIT=1 |
| G07-14 ODbL 署名可点击 | ✅ 真机已验 | `16-control-cun.json`（署名是 `type=link` 节点，地图页）；`16-after-attrib.json`+png（点署名后前台 bundle 变 `com.huawei.hmos.browser`，App bundle 消失，浏览器搜索框显示 `openstreetmap.org`）；打不开/打开均不崩、署名文字仍在 | G07-14 3/3；拆红 `red-G07-14.log` EXIT=1 |
| G07-06 外链策略 | ✅ 真机已验（内部不踢 + 外部交浏览器） | 内部：`30-net-tab.json`+png（「网」Tab 内 `type=Web` 节点 text=`https://bit101.cn`，bundle 仍 `cn.bit101.next`，无浏览器 bundle）。外部：复用 G07-14 的 `16-after-attrib.json`（openstreetmap.org 交系统浏览器）。内部学校域/bit101.cn/10.0.0.55 由 `check-g07-static.mjs` 纯函数守卫覆盖 | G07-06 2/2；拆红 `red-G07-06.log` EXIT=1 |
| G07-01 空教室「隐藏当前不空闲」开关 | ✅ 真机已验（UI 默认值 + 落盘） | `20-classroom-settings.json`+png（开关 UI 存在、Toggle `checked=true`）；`21-g01-toggled-off.json`（点后 false）；`bit101_prefs.before`（改前无该 key）→ `bit101_prefs.after_g01off`（`<bool key="classroom_hide_busy" value="false"/>`，force-stop 重启后仍在磁盘） | G07-01 3/3；拆红 `red-G07-01.log` EXIT=1 |
| G07-02 空闲时段阈值 | ✅ 真机已验（UI 初值；**阈值临界过滤效果未改值验证**） | `20-classroom-settings.json`+png（「空闲时段阈值」显示 **5 分钟**，对齐 Android 默认）；阈值 0 vs 5 的 `isFreeNow` 临界差异由既有纯函数单测 `test-classroomfree.mjs` 覆盖 | G07-02 1/1；拆红 `red-G07-02.log` EXIT=1 |
| G07-09 关于页自动检查更新开关 | ✅ 真机已验（UI/落盘/自动请求开关行为）；**未抓包，不声称验证了真实 HTTP 请求** | `23-about.json`（Toggle 默认 true，进页出现「检查完成」即自动检查已发生）；`bit101_prefs.after_g09off`（`<bool key="about_auto_check_update_v1" value="false"/>`）；`24-g09-after-restart.json`（重启后 Toggle 仍 false，**无「检查完成」文案**＝关闭后进页不再自动检查）；`25-g09-manual-click.json`（关闭态手动点「检查更新」后仍出「检查完成」＝按钮始终可用） | G07-09 6/6；拆红 `red-G07-09.log` EXIT=1 |
| G07-03 瓦片磁盘缓存 | ⚠️ 代码完成 + 静态守卫；**断网重进可见性未真机验** | `check-g07-static.mjs` 守卫：`MapPage` `.cacheMode(CacheMode.Default)` + `.domStorageAccess(true)`、瓦片 URL 无 cache-buster、ODbL 署名保留；`corelogic/MapTileCachePolicy.ts` 的 7天/10MB/LRU 是**应用层策略常量声明，不是强制配额**。真机侧 `05-map-initial.png` 仅证明在线瓦片可加载 | 未做断网操作（无可靠断网开关，且断网会干扰其他项），**不冒充已验缓存配额** |
| G07-05 缩放倍率持久化 | ✅ 真机已验（**alpha.71 修复布局后**；R1~R5 全过） | 修复：`MapPage.ets` `.markAnchor({y:'100%'})` 令面板整体上移，脱离底栏坐标区。R1 面板 `g05r-panel.json`+png：Slider 命中 `[67,2385][1157,2520]`，下界 2520≤2604 不再进底栏，`clickable=true`；R2 `g05r-scale3.json`+png：drag 一次 1.0→3.0，UI「缩放倍率 3.0」；R3 `bit101_prefs.g05r`：`<double key="ui_map_scale" value="3.000000"/>`（putNumber 底层为 double）；R4 `g05r-back.json`：切「网」Tab→切回仍 3.0；R5 `g05r-restart.json`：`force-stop` 重启后再进仍 3.0（跨进程读回） | `check-g07-05-regression.py` 7/7 EXIT=0；拆红 `--red R1` 恰好 1 FAIL EXIT=1 + 证据级反转 R2 真红；详见下方「G07-05 回归验证」 |

## G07-05 回归验证（alpha.71 布局修复后 · 已闭环）

- **背景**：alpha.70 真机上设置面板 Column `[0,2587][1224,2674]` 与底部 Tab 栏 `[0,2604][1224,2760]` 重叠，
  Slider 节点在 dumpLayout 全树 0 命中，用户无法操作倍率（`05/10/12/14/15-*.json`、`15-panel.png` 归档，对照 `14-control-campus.json` 排除焦点/工具问题）。
  工程师修复：`MapPage.ets` 设置栏 `.markAnchor({x:0,y:0})` → `.markAnchor({x:0,y:'100%'})`，面板整体上移贴内容区底边（alpha.71）。
- **回归环境**：`hdc install -r entry-default-signed.hap`（覆盖安装，未 uninstall），`bm dump` applicationInfo **versionCode=71 / versionName=1.0.0-alpha.71**
  （`versionCode=0` 为 appQuickFix）。
- **R1~R5 可证伪事实链**（均为一手证据）：
  1. **R1 滑杆可见可交互**：`g05r-panel.json`+png 命中 Slider 节点 `bounds=[67,2385][1157,2520]`、`clickable=true`，
     下界 2520 ≤ 底栏上界 2604（不再进 `[2604,2760]`），与修复前 0 命中形成对照；截图见面板与「缩放倍率 1.0」清晰在可视区。
  2. **R2 拖动生效**：`g05r-pre-drag.json`（1.0）→ `g05r-scale3.json`+png（drag 90,2452→612,2452 一次后 Slider `text=3.000000`、「缩放倍率 3.0」），仍在地图页、bundle=`cn.bit101.next`。
  3. **R3 跨进程落盘**：`bit101_prefs.g05r` 含 `<double key="ui_map_scale" value="3.000000"/>`
     （`Prefs.putNumber` 底层写为 double；判据 regex 不校验标签名故正确识别）。
  4. **R4 切 Tab 保持**：`g05r-switched-to-net.json`（has_map=False，确实切到网 Tab）→ `g05r-back.json`+png（切回重开面板仍 `3.000000`）。
  5. **R5 重启保持**：`g05r-05-restart.ps1` force-stop + 重启 → `g05r-restart.json`+png（重开面板仍 `3.000000`）。
- **判据与拆红**：`check-g07-05-regression.py` 7/7 `EXIT=0`（`check-g07-05-green.log`/`check-g07-05-green-final.log`）；
  `--red R1` 恰好 1 FAIL `EXIT=1`（`red-g07-05-R1.log`，脚本 sha256 前后一致）；
  证据级反转 R2（把 `g05r-scale3.json` 倍率改回 1.0）恰好 1 FAIL `EXIT=1`（`red-g07-05-R2-evidence.log`），恢复后证据 sha256 一致再绿。
- **结论**：G07-05 由 ⚠️ 升级为 ✅ 真机已验；修复有效，未引入新问题（切 Tab / 重启无回归）。

## 拆红日志（可证伪汇总）

- 真机判据 `check-g07-device.py`：`check-green.log` / `check-green-final.log` 18/18 EXIT=0；
  `red-G07-14.log`、`red-G07-04.log`、`red-G07-06.log`、`red-G07-01.log`、`red-G07-02.log`、`red-G07-09.log`
  各反转一项期望后 EXIT=1、恰好 1 条 FAIL（真红），恢复后全绿。
- 静态守卫 `check-g07-static.mjs`：`static-guard-green.log` 43 断言 EXIT=0；
  `red-green-static.py` 对 5 处源码接线（MapSettingsStore key / MapPage 读回 / map.html 署名 pointer-events /
  UpdateSettings 默认值 / ClassroomFree 阈值）逐个改坏 → EXIT=1，恢复后 sha256 逐文件一致 → EXIT=0，
  日志 `red-green-static.log`（RESULT=RED_GREEN_OK）。
- G07-05 回归 `check-g07-05-regression.py`：`check-g07-05-green.log`/`check-g07-05-green-final.log` 7/7 EXIT=0；
  `--red R1` 恰好 1 FAIL EXIT=1（`red-g07-05-R1.log`，脚本 sha256 前后一致）；
  证据级反转 R2（`red-g07-05-R2-evidence.log`，把倍率证据改回 1.0）恰好 1 FAIL EXIT=1，恢复后证据 sha256 一致。
- 拆红采用字节级读写，避免 CRLF/LF 转换污染；恢复后 `git status` 除本 evidence 目录外干净
  （工程师未提交的 `AppScope/app.json5`/`MapPage.ets` 为任务 #4 修复，非 QA 改动）。

## 边界与未验（如实）

- G07-09：**未抓包**。用「关闭后进关于页不再出现『检查完成』」作为不发请求的可见代理判据，
  并静态确认 `VersionCheckService` 只读 GET；不声称验证了 `GET /version/` 的真实网络报文。
- G07-02：只验了阈值 UI 初值 5 分钟；未真机改阈值后观察空教室列表过滤差异
  （设备教务 cookie 过期、滚动注入无效，历史已记录；本轮未做需真人会话的列表过滤验证）。
- G07-01：验了开关默认值与落盘；「关闭后占用教室仍列出/开启后被过滤」的列表效果同样受教务会话过期限制，
  未用真数据验证。
- G07-03：7天/10MB 是策略常量与纪律声明，不是 ArkWeb 内核强制配额；未做断网重进可见性验证。
- G07-05：alpha.70 上滑杆不可达（已归档）；**alpha.71 修复后 R1~R5 全过，跨 Tab/跨进程倍率保持已真机验**，此项已闭环。
- 微信抢焦点：G07-04 首轮曾受干扰，本轮 force-stop 微信后稳定复验；
  设备状态相关改动（G07-01/G07-09 开关）均已还原为默认值 true/true（`bit101_prefs.final2`，回归末 `bit101_prefs.g05r` 复核仍 true/true）。

## 路由建议

- **G07-05 已闭环**：工程师 alpha.71 布局修复经真机 R1~R5 回归验证有效（✅），无回归问题，无需再返工。
- 其余 ✅ 项无需返工；⚠️ 项（G07-03 断网可见、G07-01/02 列表过滤、G07-09 抓包）为环境/条件限制，非源码 bug。
