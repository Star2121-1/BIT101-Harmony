# alpha.70 「在地图查看」连续点击失效修复 · 真机验收报告（2026-12-07）

## 结论

alpha.69 真机上「在地图查看」点后无跳转，**不是**按钮点击失效，也不是 alpha.69 的 FAB 改动引入的回归。
根因是切模块中转键 `ui_map_nav` 写入**固定字符串 `'map'`**：一次请求若没被 Index 的 `@Watch('onMapNav')` 消费就残留，
之后每次点击再写 `'map'` 属于**同值写入**，`@Watch` 不再触发 ⇒ 按钮表现为永久失效，只有杀进程才恢复。
alpha.70 改成带序号的一次性请求值后，连续两次点击均能自动跳到地图并显示定位提示。

## 设备与包

- 设备 `4CY9K25614019980`；装前 69 → `hdc install -r`（**未 uninstall**）→ `bm dump` 精确读
  `applicationInfo.versionCode=70 / versionName=1.0.0-alpha.70`。
- HAP `entry/build/default/outputs/default/entry-default-signed.hap`，MD5 `6689C04155BD55AB1F52F96C4748EF57`。
- 构建 `BUILD SUCCESSFUL in 1 min 35 s 660 ms / BUILD_EXIT=0`（`build-alpha70.log`）。
- 全测 **111/111 套件、6049 断言、EXIT=0**（`full-tests.log`）。

## 根因定位链（每步都可复核）

1. `git diff` alpha.68→69 在 `SchedulePage.ets` 只有 FAB 一行；两版 dumpLayout 里
   「在地图查看」节点同为 `[957,2075][1184,2122]`、`clickable=true`、祖先链一致 ⇒ 不是布局/命中差异。
2. alpha.69 真机点按钮后无跳转；但**手动点底栏「图」Tab 后出现「已定位到文萃楼I」**
   （`../map-click-recheck-20261207/09-map-tab-after-click.json`）⇒ `onClick` 执行了、
   `targetFromPlace` 匹配成功、`requestMapTarget` 写入成功，坏的只是自动切模块。
3. `aa force-stop` 后重启，第一次点击**立刻成功**自动跳地图并显示定位提示
   （`../map-click-recheck-20261207/12-first-click-fresh.json`）⇒ 进程内残留状态是必要条件，
   与「固定值同值写入不触发 @Watch」完全吻合。

## 修复

- `corelogic/MapTarget.ts`：新增 `MAP_NAV_PREFIX='map#'`、`nextMapNavRequest()`（进程内递增）、
  `isMapNavRequest()`（兼容历史裸 `'map'`）。
- `SchedulePage.ets:locateSelectedOnMap`：`'map'` → `nextMapNavRequest()`。
- `Index.ets:onMapNav`：`key === 'map'` → `isMapNavRequest(key)`，仍先判空再清空，无递归。

## 判据结果

### ✅ 真机 A1–A6 全绿（`check-map-nav-fix.py`，`check.log`）

| 判据 | 结果 | 证据 |
|---|---|---|
| A1 第一次点击自动切 `map.html` | PASS | `01-first-click.json` |
| A2 第一次显示「已定位到文萃楼I」 | PASS | 同上 |
| A3 点底栏回课表（防假绿） | PASS | `02-back-schedule.json`（无 map.html） |
| A4 第二次详情仍有「在地图查看」入口 | PASS | `03-second-detail.json` |
| A5 **第二次点击仍自动切地图**（修复核心） | PASS | `04-second-click.json` |
| A6 第二次仍显示定位提示 | PASS | 同上 |
| R1 旧包 alpha.69 同操作未进地图（红对照） | PASS | `../fab-detail-fix/17-y2085.xml` |

- 首轮采集用顶栏坐标 `y=225` 返回课表失败，`check.log` 当时 **A3/A4 真红**，A5/A6 是地图页残留造成的
  假绿；判据脚本拦住了这一轮，改为底栏 `y=2651` 重采后才全绿。未把假绿当通过。
- 判据拆红：反转 A5 期望 → `EXIT_RED=1`（`check-red.log`）；恢复 sha256 一致 → `EXIT_GREEN=0`（`check-green.log`）。

### ✅ 静态门（可证伪）

- `test-mapparity.mjs` 从 87 增至 **97 断言**：新增请求值唯一性、前缀识别、兼容旧值、拒绝空值/异模块，
  以及页面接线守卫（必须用 `nextMapNavRequest()`、禁止写回固定 `'map'`、Index 必须用 `isMapNavRequest`）。
- 两次独立拆红均真红：①`SchedulePage` 改回 `'map'` → `EXIT_A=1`（`red-a.log`）；
  ②`nextMapNavRequest` 退化为常量 → `EXIT_B=1`（`red-b.log`）。
  恢复后两个文件 sha256 与改动前一致，`EXIT_GREEN=0`（`red-green.log`）。

## ⚠️ 如实边界

- 真机学期仍是上一轮切到 `2026-2027-1` 的本地缓存状态，本轮未改；「跟随教务」未还原，需用户知悉
  （设置 → 课程表设置 → 学期 可改回）。
- 「已定位到」提示**一次性 consume** 的动态项（切走切回不重复弹）此前受微信抢焦点干扰未稳定复验，
  本轮只验证两次点击各自弹出，未验「切走再进不重复」。
- 本轮只证明 alpha.70 最终包；alpha.51~69 中间版本未逐版上机。
- 截图 `04-second-click.png` 已归档；一手判据以 dumpLayout JSON 为准（截图为缩放显示，点击一律用 dump 坐标）。
