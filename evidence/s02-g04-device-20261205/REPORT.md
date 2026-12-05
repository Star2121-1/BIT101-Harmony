# S01/S02 单课改色 + G07-04 教室定位 真机验收报告（alpha.68 / 2026-12-05）

设备 `4CY9K25614019980`（nova 14 Pro）。装前 versionCode 67 → `hdc install -r`（**未 uninstall**）→ `bm dump` 确认 **versionCode 68 / 1.0.0-alpha.68**；HAP MD5 `18BAB3AD19E445B02D5B1A4F35CA1082`；编译 `BUILD SUCCESSFUL in 1m27s / 33 tasks / EXIT=0`（两次失败归因见 `build-attempts.md`：tail 管道吞输出 + 漏设 DEVECO_SDK_HOME，均非源码缺陷）。

> 课表数据为**缓存**（状态条如实显示「刷新失败（教务 cookie 已过期），显示的是缓存」）。本轮三项功能均为**本地 UI/持久化/摩卡定位**操作，不依赖教务会话，故缓存数据足以验收。

## ✅ 已验（一手证据在本目录）

### S01 课程配色族五档
- 初始「课程配色 = 原版统色（Legacy）」：12 色块全为 `#FFE7ECF3`（`16-detail-color.xml`），课表 6 门课块颜色肉眼一致（`08-now-small.png`）——**这正是用户口径「配色肉眼无区别」的成因**。
- 设置 → 课程表设置 → 课程配色 → 选「莫兰迪 12 色」（`21-coursesettings.xml` / `22-family-picker.xml` / `23-family-selected.xml`），设置页显示「课程配色：莫兰迪 12 色」。
- 回课表截图 `25-schedule-morandi-small.png`：操作系统=灰褐、计算机视觉=灰蓝、计算机系统导论=灰青、汇编语言与接口技术=青灰、强化学习=淡黄绿，**五块颜色肉眼可区分**。
- 课程详情 12 色块背景两两不同、均 8 位 `#AARRGGBB`（`26-detail-morandi.xml`：`#FFD9DCE1/#FFE3D9CF/#FFCFDCD3/...` 12 值全异）。
- 判据 `check-device.py` A1 三条 PASS。

### S02 单课改色 + 重置 + 重进保持
- 改色前详情无「重置」（`16-detail-color.xml`）；点色块后详情出现「重置」（`18-after-color.xml`）⇒ `hasOverride()` 为真，覆盖已记录。
- 关闭详情 → 重进同一课程，「重置」仍在（`19-reenter-color.xml`）⇒ 覆盖落盘持久化，重进保持（对齐 A:itemColorIndex 判据）。
- 判据 A2/A3 PASS；拆红：把「重置」替换为「重置X」→ A2 真红（failed=1），恢复 byte-identical 后全绿（`red-green.log`）。

### G07-04 教室 → 地图定位
- 课程详情「地点：文萃楼I404（良乡校区）」行含可点「在地图查看 ›」（`11-detail.xml`，bounds [957,2075][1184,2122]）。
- 点其避让区（x=1005,y=2098，避开右侧悬浮 FAB 重叠区）后：界面切到 `map.html` Web 节点 + 校区按钮 乡/村/珠/嘉（`12-map-avoid.xml`），确认切到「图」模块。
- 截图 `13-map-shot-small.png`：地图定位到**文萃楼 I**（良乡校区建筑块高亮），底部提示条 **「已定位到文萃楼I」** 明确显示。
- 判据 A4/A5 PASS（`check-device.py` 共 9/9）。

## ⚠️ 未验 / 边界（不写成 ✅）

- **「已定位到」提示只弹一次（一次性 consume）**：真机切走再切回时设备被微信抢焦点，未能稳定复验「重进不重复弹」。纯逻辑层 `test-mapparity` 87 断言 + consume 拆红反证已覆盖，真机动态项标 ⚠️。
- **改色后课表块像素级精确色号**：dumpLayout 不提供课块底色节点字段，像素采样点易落在文字/竖条上，无法给出「块底色 = 所选色块精确值」的像素级确证；改色生效以「重置出现 + 重进保持」为判据，块色变化以切族截图佐证。
- **重置按钮点击**：坐标与右侧悬浮 FAB 重叠，真机点到 FAB 跳到设置页（`20-after-reset.xml` = SettingsPage），未直接验到「重置后重置按钮消失」。重置逻辑静态守卫已在 `test-schedule` 覆盖，真机该项标 ⚠️。
- **真机交互缺陷（新发现，非本轮功能）**：课程详情底部「在地图查看」[957,2075][1184,2122] 与右侧悬浮操作列 FAB [1053,2032][1186,2165] **坐标重叠**，点右半区会命中 FAB（跳考试页/设置页），只有点左半区 x∈[957,1053] 才命中正确按钮。建议后续单独修 z 序/边距，不在本轮功能范围。
- 中间版本（alpha.51~67）未逐版上机，本轮只证明最终包 alpha.68。

## 证据清单

`check-device.py`（9 断言）/ `red-green.log`（拆红-恢复）/ `build.log` + `build-attempts.md` + `build-first-attempt.md`（编译）/ `00-now.png` `08-now-small.png`（Legacy 基线）/ `11-detail.xml` `12-map-avoid.xml` `13-map-shot.png`（定位）/ `16-detail-color.xml` `18-after-color.xml` `19-reenter-color.xml` `20-after-reset.xml` `21..23-*.xml`（设置/族）/ `25-schedule-morandi.png` `26-detail-morandi.xml`（莫兰迪）/ 各 `dump.py` 解析输出。
