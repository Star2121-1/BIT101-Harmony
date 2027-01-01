# BIT101-S 鸿蒙版迁移路线图（唯一进度权威）

> **2027-01-01 alpha.81~83（versionCode 80→83）UI 重设计「纸墨」：token 折叠、壳换皮、全 51 页收口（⚠️ 真机未验）**：
> - 起因：用户「UI 就是堆砌、不太好看」→ 三位设计提案（拉姆斯 / 原研哉 / 当代系统化，`ui-review/redesign/{rams,muji,modern}`，对比页 `compare.html`）→ 用户选「C 为骨 + A/B 克制」。
> - Token（`GridTokens.ts`，一次改全局）：三张 30 字段 palette → 一张纸墨中性表 + 三强调色（brand 北理蓝 `#1B4F9C` / classic 朱 `#B82E19` / warm 松绿 `#1E6B55`）；纸 `#F5F2EC` / 面 `#FFF` / 墨 `#1F1D1A` / 细线 `#E0DBD1` 三套共用；`secondaryContainer=surface2`、`surfaceElevated=surface`、`surfaceVariant=surface2`；亮色 `tertiaryContainer` `#F7E6C4`；`numMd` 28/36/700。**有意偏离 Android 逐值**，`test-gridtokens / test-gridcontrast / test-scheduletint / test-s06-shade` 基线按新契约重写（并解释原因）。
> - 壳：`TopTabBar` 药丸→下划线页签（48 高，a11y「已选中」）；`BottomNavBar` 去胶囊→白面 + 顶 1vp 细线 + 选中 2vp 短条；`FabColumn` 次按钮 48 描边圆 / 主按钮 56 实心圆；`gridStyle` BUTTON_RADIUS 10 / CHIP_HEIGHT 36 / SNACKBAR_RADIUS 8。
> - 第一轮主屏：课表（嵌入态周导航条 ‹ › ⋯ + 单颗主 FAB「改课表」；课块柔化 45% + 4vp 课程色条 + 墨字；今日列主色圆日期；去渐变带；时间线改 primary）；我（左对齐身份 + 48 热区图标 + 无底色双栏大数字 + 细线行；自习卡白面细线）；交通（纸面 hero 44 号墨字 + 下划线分段 + 时刻表固定列宽 + 已发车改实色修 2.4:1）；空教室（三层色卡 → 缩进行 + 1vp 细线 + 空闲 3vp 绿条）；外观设置「配色方案」→「强调色」（北理蓝/朱/松绿）。
> - 第二轮 6 页：DDL（卡片左缘 3vp 紧急度竖条 `cardStripe` + 3 FAB→1 主 FAB + ⋯ 菜单）、设置、话廊（模式 tab 下划线）、成绩（不及格 error + GPA 口径块去染色）、座位（SeatChip 下划线 / SeatMapChip 实心）、座位图页顶栏。
> - 第三轮长尾 36 页（`ROUND3-SPEC.md`）：独立页全部 R1 页头（‹ 24 号 primary 放 44×44 热区 + a11y「返回」+ 24/700 左对齐标题，替换 `Button('‹ 返回')` 与 28 号返回 + 17/18 粗标题两种旧式）；整块染色卡 → `surface` + 1vp `outlineVariant` + r12；默认 `Button` → 主按钮 44 r10 或文字钮；选中态两套（分段下划线 / 筛选 chip 实心）；探针 3 页补返回与取色函数；`SmsChallengeDialog` `surfaceElevated`→`surface`。
> - 守卫修正：`tools/check-settings-split.mjs` G-6 由 `body.includes('‹ 返回')` 改为 `Text('‹') && accessibilityText('返回')`（旧断言钉旧文案，被「往注释里写旧文案」绕过）。
> - 坑：Windows 上 Python 文本模式写文件 → 22 个页面变 CRLF（仓库 `eol=lf`），`test-p1batch` / `test-weektext` 静态断言匹配 `\n` 假红；统一回 LF 后恢复。**以后写仓库文件用二进制或 `newline='\n'`**。
> - 提交：`e8827f9` alpha.81 + `319cb2b` 班车下划线改 Text 底边 + `4d2ca26` 第二轮 + `8089c4a` 第三轮 + `e8ab449` 第三轮补漏 + `d2c3f07` README 标 HarmonyOS 7 · API 26。
> - 门：全测 **120/120 套件 6529 断言**、hvigor BUILD SUCCESSFUL；QA 两轮独立验收 PASS；静态扫描 pages（剥注释）`secondaryContainer / surfaceVariant / surfaceElevated / withAlpha( / '‹ 返回'` 全部 = 0。
> - `f458c20` 收尾：课表放假列底色 `surfaceVariant@0.35` → `outlineVariant@0.30`（surfaceVariant 折叠成 surface2 后混 0.35 与纸底色差只剩 9、看不见放假列；新配方亮/暗色差 ≈21，与今日列 ≈20 同级）；`test-scheduletint` 加 4 条守卫并拆红验证。
> - ⚠️ **真机未验**：设备全程未接入（`hdc list targets` 空），alpha.81~83 无一张截图；R1 观感、44 热区手感、窄屏下划线分段与徽标并排、对比度实测均待上机。落地记录 `ui-review/redesign/IMPLEMENTED.md`。

> **2026-12-18 alpha.80（versionCode 79→80）子组件响应式修复：chip 高亮不跟随 + `@Builder` 值参数不刷新（全仓排查，真机验）**：
> - 症状：交通页点「发车站点 / 时刻表版本」chip、座位页点 tab/日期/校区/楼层/区域 chip，内容切了但**按钮高亮不变**。
> - 根因①：子组件 `@Component` 用**普通成员**（无 `@Prop`）收父组件动态值 —— ArkUI 只在创建时取一次。修 `ShuttleChip` / `SeatChip` / `SeatMapChip` 的 `selected` / `label` 为 `@Prop`；`FabColumn.actions` 同样问题（空教室页「回到顶部」滚动后永远不出现）改 `@Prop`（回调保留，真机点齿轮 FAB 进设置页验过）；未用的 `GridChip/GridButton/GridCard/GridBottomTab` 一并补 `@Prop` 防复发。
> - 根因②（同族）：`@Builder` **按值传参**不随状态刷新 —— 交通页「今日班次（… · 共 N 班）」切周末后标题仍「工作日 · 共 39 班」、DDL 页「已完成 · N」勾选后不更新；两处改内联 `Text`。
> - 守卫：新增 `tools/test-propbind.mjs`（自检可证伪 + 全仓扫描 + 点名回归，已登记）；全测 **120/120 套件 6602 断言**；BUILD SUCCESSFUL。
> - 真机（alpha.80）：chip 背景 `#FFDEE4EE ↔ #FFF7F9FC` 正确切换；标题变「周末及节假日 · 共 50 班」；座位 tab 切换；空教室滚动后 FAB 1→2。证据 `evidence/propbind-20261218/`。

> **2026-12-18 alpha.76~79（versionCode 75→79）横屏旋转适配收口（真机验）**：
> - **alpha.76** 课程表设置页「考试色块」标题被长说明挤成竖排（40px 宽）→ 说明移到下一行（真机标题恢复 1049px）。
> - **alpha.77** `module.json5` 加 `"orientation": "auto_rotation_restricted"` —— 不配时默认 `unspecified` 不跟传感器，手机横过来屏幕不动（真机复现）。
> - **alpha.78** 横屏三键导航变右侧浮动导航条：`TYPE_FLOAT_NAVIGATION` 默认关闭，须 `setFloatNavigationAvoidAreaEnabled(true)` 才读得到（right=30vp）；`Index` 内容区补左右 inset（内嵌页 `safePadding()` 返回 0，须外壳避让）→ FAB 不再被导航键压住。
> - **alpha.79** 横屏下 `navInd.bottomRect=28` 残留导致底栏多垫 28vp（底栏 81.5→56vp）；侧边浮动导航时底部只认 floatNav。真机日志：竖屏 `top=45 bottom=30 left=0 right=0`；横屏 `top=0 bottom=0 left=0 right=30`；转回竖屏恢复。
> - 另验：alpha.74 深色模式（外观设置 / 课程表设置两个无根背景页）无白条；其余 45 页未逐页截图；折叠形态直板机无法验。证据 `evidence/safe-area-20261211/ROTATION-REPORT.md`。

> **2026-12-15 alpha.75（versionCode 74→75）旋转/折叠屏避让区动态跟随（真机待验）**：
> - 四边 inset：新增 `STORAGE_LEFT_INSET` / `STORAGE_RIGHT_INSET`，47 子页 `safePadding()` 返回四边（横屏/折叠展开时挖孔与导航栏落到左右两侧，只处理上下会漏侧边遮挡）；`BottomNavBar` 右侧也让位。
> - 动态跟随：`EntryAbility` 监听 `avoidAreaChange` + `windowSizeChange` 重算并重新发布四边 inset；`onWindowStageDestroy` 用保存的回调引用 `off` 取消监听。
> - 门：全测 119/119 套件 6590 断言、BUILD SUCCESSFUL 0 编译错误。
> - ⚠️ **真机未验（2026-12-18 已随 alpha.78/79 补验：竖屏 45/30/0/0、横屏 0/0/0/30 均实测；折叠形态该直板机仍无法验）**：装包时设备离线（`hdc list targets` 空），竖屏四边实测值 / 横屏旋转跟随 / 折叠形态（该机为直板机，折叠仅靠代码逻辑）均未采集。

> **2026-12-11 alpha.74（versionCode 73→74）系统栏遮挡修复：47 子页顶/底避让 + 底栏铺到导航栏下（已验 2 页）**：
> - 根因：全屏窗口下 49 个 `@Entry` 页仅 `Index` 做了顶部避让（`STORAGE_TOP_INSET`），48 子页无；且全仓无底部避让（`publishTopInset` 只读 `topRect`）。
> - 方案（对齐 Android 原版 edge-to-edge）：加 `STORAGE_BOTTOM_INSET`，47 页根节点统一 `.padding(safePadding())` + `.expandSafeArea([SYSTEM,CUTOUT],[TOP,BOTTOM])`；`BottomNavBar` 外层 Column 铺 `surfaceElevated` 到导航栏下、图标文字上抬；`CommunityPage` 补 `isEmbedded` 并由 Index 传 `isEmbedded: true`。
> - **关键实测**：`TYPE_SYSTEM.bottomRect` 恒为 0；`TYPE_NAVIGATION` 不存在于 SDK；正确的底部读法是 `TYPE_NAVIGATION_INDICATOR`（=28vp）。若按原方案直接铺开 47 页，底部遮挡完全不会好。
> - ✅ 真机量化（课表页 / 设置索引页，`evidence/safe-area-20261211/REPORT.md`）：设置页标题 y=184..247（修复前与状态栏内容 y=50..131 同行）；底栏 6 Tab 文字 y=2621..2665（修复前 y=2715..2759 整段落在导航栏 2674..2776 内）；设置页末卡 y=2558..2667（修复前 2688..2732）。全测 119/119、6590 断言；`test-community` 断言改带参后拆红验证（占位→EXIT=127，恢复→EXIT=0）。
> - ⚠️ 未验：其余 45 页只靠统一脚本 + 编译 + 全测保证，未逐页截图；22 页根节点无背景色（padding 区露窗口底色，深色主题未验）。既有坑：根节点 `.padding()` 与 `.expandSafeArea()` 组合会被抵消；`height(0)` 占位行首次渲染被优化掉不会复活。

> **2026-12-11 alpha.73（versionCode 72→73）S05 课表显示开关：7 键全部消费，真机重点验证通过（36 条判据未全跑）**：
> - 背景：7 个显示键里只有 `show_border` / `show_divider` 被消费，其余 5 项「键读了不用」——而旧 `test-scheduledisplay` 只断言「页面 import 了 store」，所以读而不用也全绿（**假绿**）。本轮先修栅栏再接功能。
> - ✅ **消除 INV-1「静默错位一天」**：新增 `corelogic/VisibleDays.ts`，`visibleDaysOf(showSat, showSun, makeUpDows)` 内部 `for dow=1..7` 枚举，**dow 就是循环量本身**；表头与网格由两处独立 `ForEach(DAY_LABELS)` 收敛为**同一 `visibleDays()`**（INV-2）；`buildColumn/columnBg/headerCell/courseBlock/blockKey` 五处实参全部 `col.dow`，`blockKey` 首参由 `i` 改 `dow`（否则 key 错位复用）。单测钉死：只关周六 ⇒ dow 序列 `[1,2,3,4,5,7]`，**第 6 个元素必须是 7 不是 6**。
> - ✅ **S05-a/b 周末列 + 今日高亮**：今日高亮闸门放在 `isToday()` **内部单点**（INV-3，避免三个调用点各加一个导致「底色没了字还粗」）。
> - ✅ **S05-c 当前时间线**：`corelogic/CurrentTimeLine.ts` 纯插值 + 60s ticker，**仅「页面可见 ∧ App 前台 ∧ 开关开」时跑**（接 `core/AppForegroundState`，因为 `active` 只反映页签可见、退后台不变）；覆盖层用精确像素垫 + Blank（**不用 `.position()`**）并 `hitTestBehavior(HitTestMode.None)`（漏了会吞掉全部课块点击）；**仅本周显示**（历史周画线是错误信息，与 Android 的差异已记录）。本页原先无 `aboutToDisappear`，本轮新增并停表；`tick()` 顺手重算 `todayDow/currentWeekNum`（修跨零点不更新的既有缺陷）。
> - ✅ **S05-d 考试色块**：复用 `NotifyAdapter.examDateOf/examTimeOfMinutes` + `sectionFor`，不另写解析、不加角标、不动 `ScheduleTint`；`ExamCache` **只读不 save**（栅栏：代码级 `ExamCache.save` 命中 0，唯一 1 处是注释）——关色块绝不能把考试列表清空。
> - ✅ **四类提示行必须上屏**：①今天属于被隐藏的周末列（不许静默）②补课日落在被隐藏列 ⇒ 强制显示并标「按周X」（Q1，2026-09-29 缺课事故同一场景）③本周有考试时刻解析不出 ⇒ 不画块但明说 ④考试落在被隐藏列 ⇒ 不强制显示但说明「考试」页仍完整。
> - ✅ **设置页 7 开关 + X-2**：`ScheduleSettingsPage` 补至 7 个 Toggle，「显示周六｜显示周日」合一行；`saveScheduleDisplayFlag` 加 catch（原先写盘失败仍弹「已保存」）。
> - ✅ **X-1 读屏念错一天**：`accessibilityText` 用 `DAY_LABEL[dayIndex - 1]`（原 `DAY_LABELS[dayIndex]` 少 `-1` ⇒ 周一读成周二、周日念 undefined）；星期单字表收敛为 `VisibleDays.ts` 的 `DAY_LABEL` 唯一一份。
> - 门：**119/119 套件、6590 断言**（114→119，新增 test-visibledays / test-currenttimeline / test-examblocks / test-s05grid / test-s05exam）；`assembleHap` **BUILD SUCCESSFUL**；**4 组拆红**（dow 改按索引 / 今日闸门注释掉 / 覆盖层去 hitTest / 加 `ExamCache.save`）均「改坏 EXIT=1 → 恢复 EXIT=0」。
> - ⚠️ **36 条判据（`evidence/s05-qa-20261211/check-s05-device.py`）未全跑，不判全 ✅**：已做真机重点验证（`evidence/s05-device-20261211/REPORT.md`）：**A2 关周六后 6 列课名逐列与 7 列基线完全一致（无错位）**；时间线仅本周（切上一周消失 / 切回恢复）；开关独立（关时间线不影响今日高亮）；状态条「本周 5 节」口径不变；X-3 实测确认 20px（≈6vp）表头/网格差异。**未验**：考试色块（本周无考试数据）、补课强制显示、今日被隐藏提示、跨零点重算、今日高亮关闭态、R 系列回归截图 diff。采集须挑**无周末补课**的周，且**切列一律用网格列容器 x 区间、不用表头**（表头有 6vp 内边距、网格没有，用表头切会把边缘列课名切到区间外 → 假 FAIL）。
> - ⚠️ **X-3 表头/网格 6vp 内边距差（本批不修）**：`SchedulePage.ets:1310` 表头 `.padding({left:6,right:6})` vs `:1381` 网格无 padding ⇒ 表头时间列右移 6vp、天列窄 `12/n`。既存差异非本批引入，改它会动 R1「边框/分隔线逐像素不变」的区域；观感待真机截图评估。
> - 详见 `docs/s05-increment-arch.md`、`docs/s05-increment-prd.md`（v1.3，含 X-3 与取数口径约束）、`evidence/s05-increment-20261211/`、`evidence/s05-qa-20261211/`。

> **2026-12-11 全仓个人标识脱敏（非功能变更）**：本仓库为公开仓库，历史证据与文档中曾含真实姓名/学号/卡号/卡 UID。已统一替换为合成值（姓名 `张小明`、学号 `2020241355`、UID `12 34 56 FA`），GBK/BCD/ASCII 派生十六进制同步重算并自洽。**只改标识值，不改 APDU 序列、状态字、行数统计、布局坐标、判据结论**；替换后重跑 `check-nfc5-device.py` 仍 25 PASS/0 FAIL/7 PENDING。范围与不变项见 `evidence/REDACTION-NOTICE.md`。⚠️ 历史提交（`da16a00` 及更早）中仍含原值，彻底清除需改写 git 历史（未做，需另行决策）。

> **2026-12-11 alpha.72（versionCode 71→72）NFC 域增量迁移：贴卡即用 + NFC 设置页 + NDEF 贴纸（3 真缺口 + 2 收尾）**：
> - 背景：2026-11-26 审计的 NFC 缺口清单已过期——**N34「我的校园卡」、N35 学号持久化、N31 诊断结果增强主体其实早已落地**（`SavedCardLogic/SavedCardStore` + `NfcPage` 接线；`NfcDump` + 「仅看有数据/展开全部/复制诊断文本」）。本轮先逐行核实代码，把真实范围收敛为 3 真缺口 + 2 收尾，没有重复实现。
> - ✅ **N36 贴卡即用**：`corelogic/NfcTapLogic.ts`（`tapAction` 三输入状态机 + `decideTap` 单出口，顺序**贴纸→我的卡→忽略**）、`data/NfcTapStore.ts`（`nfc_tap_*` 独立命名空间，`forgetCard()` 只删 `card_*` 永不波及开关）、`service/NfcTapService.ts`（不 import router，只写 `AppStorage('ui_nfc_tap'/'ui_nfc_sticker')`）、`NfcService` 由布尔 `running` 改 **owner 三态**（`none|page|tap`，`startPage` 可抢占 tap、`startTap` 不抢占 page）。仅前台监听、默认关、未存卡置灰、目标白名单 = `NAV_MODULES`(6)+`SCHEDULE_TABS`(5) 不含成绩页、**贴卡不参与任何认证判定**。
> - ✅ **N37 NFC 设置页**：`NfcPage` 重组为 5 区块（能力/我的卡/贴卡即用/读卡诊断/贴纸快捷），**只重排不重写**——5 个读卡模式（快速读/6982/深度 365/Classic 80/基础轮）与去重、折叠逻辑全保留；入口挂设置索引第 11 卡 +「页面与查找」，两处同一页（「关于」保持第 12/最后）。
> - ✅ **N09 NDEF 贴纸解析（只读方向）**：`corelogic/NdefShortcutLogic.ts`，用 `decodeUriPayload` 的**原始 URI**（不是展示串 `URI：xxx`），白名单外静默忽略，忽略 `v=2` 等附加参数；命中后「显示目标名 + 一次显式点击」，不静默跳转。
> - ✅ **N31-R**：「复制诊断文本」从 `if (deepMode)` 里提到区块级，只跑快速读时也能复制；**N35-R**：学号回填回归通过（`Debounce` 三重兜底）。
> - ✅ **真机 25 PASS / 0 FAIL / 7 PENDING**（`evidence/nfc5-20261211/device/`，设备 `4CY9K25614019980`，装后 `bm dump` **72 / 1.0.0-alpha.72**）：B4 五模式零回退（快速读姓名/学号已核对、6982 三段、深度 365、Classic 80、PSE 9000/PPSE 6A82）；A2 同一张卡两个落点（seat/timetable）；A6 前后台 stop/start；A3 第二张卡（UID `E7 1B 9E 5D`）两次投递均 `tap ignored`、零跳转零 toast 零震动；B5 忘卡不清开关/学号；B6 杀进程重启名片/开关/目标全保持；D1/D4/D6 复制导出分项取证。
> - ⚠️ **7 条 PENDING（如实，不写成通过）**：A4 未登录贴卡（要登出清会话，代价大，不做）｜A8 UID 归一化（`hdc shell` 无 root 写不进沙箱，`test-nfctap` 78 条含 `12:34:56:FA→123456FA` 已覆盖）｜B3 无 NFC 机型（只有一台带 NFC 真机）｜C4/C5 贴纸解析（**无 NDEF 贴纸**，靠 C1-C3 单测 + C6 栅栏）｜E2 写盘次数（不可观测，E1 间接证明）｜D5「读得到但认不出身份」场景（缺物料）。
> - 门：114/114 套件 **6339 断言**（111→114，新增 test-nfctap 78 / test-ndefshortcut 75 / test-nfctapwire 112）；BUILD SUCCESSFUL 0 ERROR；**9 组拆红**（A1/B2/C7/E1/A2/B4/D4/B6/A3）每组只让点名那条变红；红线栅栏代码级命中 0（`0x82` 仅 1 处注释、基线既有）。
> - ⚠️ **待修 UX（不阻断）**：③/⑤ 目标清单「课表」重复两次（模块默认页签与课表页签同名），提交后单独修。设备已还原干净态（开关关、忘卡、学号保留）。详见 `evidence/nfc5-20261211/device/DEVICE-REPORT.md`。

> **2026-12-08/09 alpha.71（versionCode 70→71）G07 域剩余项真机集中验 + G07-05 缩放滑杆布局修复**：
> - ✅ **G07 真机集中验（6 项）**：设备 `4CY9K25614019980`，一手证据 `evidence/g07-device-20261208/`。G07-04「已定位到」只弹一次 ✅（切走切回不再弹，补上此前遗留动态项）；G07-14 ODbL 署名点击拉起系统浏览器 ✅；G07-06 外链策略 ✅（内部域不踢浏览器、外部交系统）；G07-01 空教室「隐藏不空闲」开关 UI 默认值+落盘 ✅；G07-02 阈值 UI 初值 5 分钟 ✅；G07-09 关于页自动检查开关 UI/落盘/自动检查行为 ✅。`check-g07-device.py` 18/18 + 6 组拆红真红；静态守卫 43 断言 + 5 组源码拆红。
> - 🔧 **真机发现 G07-05 缺陷并修复**：`MapPage.ets` 底部设置栏 `.position({x:0,y:'100%'}) + .markAnchor({x:0,y:0})` 把面板锚在内容区底边（y≈2587），落进 `BottomNavBar`（设备 y∈[2604,2760]）被覆盖，Slider 在 dumpLayout 全树 0 命中、倍率无法调到 3.0。改 `.markAnchor({x:0,y:'100%'})` 让面板底边贴内容区底边、整体上移，Slider 命中 `[67,2385][1157,2520]`（下界 2520 < 底栏 2604）。
> - ✅ **G07-05 真机回归（alpha.71）**：`check-g07-05-regression.py` R1~R5 共 7/7 PASS（滑杆可见可交互、拖到 3.0、prefs 落盘 `ui_map_scale=3.0`、切 Tab 保持、`aa force-stop` 重启保持）；GREEN 日志 + 两层拆红（`--red R1` 判据级、证据级反转 R2）均恰好 1 条 FAIL 真红、恢复 sha256 一致。G07-05 ⚠️→✅。
> - 门：静态守卫 43→**45 断言**（新增 2 条防回退锚点组合），拆红 `red-green-g07-05-layout.log`；全测 111/111 套件 6049 断言；编译 BUILD SUCCESSFUL；装前 70→`install -r`（未 uninstall）→ `bm dump` applicationInfo **71 / 1.0.0-alpha.71**。
> - ⚠️ **未验，不判 ✅**：G07-03 断网重进瓦片可见（无可靠断网开关，7天/10MB 是应用层策略常量非强制配额）；G07-01/02 列表级过滤效果（教务会话过期）；G07-09 真实 `GET /version/` 抓包（用「关闭后进页不再出检查完成」作可见代理判据）。设备开关已还原默认 true/true；**地图缩放倍率停在测试值 3.0**（被测持久化结果，属正常用户设置，如需还原 1.0 可在地图设置面板拖回）。学期仍 `2026-2027-1` 未还原。详见 `evidence/g07-device-20261208/REPORT.md`。

> **2026-12-07 alpha.70（versionCode 69→70）修复「在地图查看」连续点击失效（alpha.69 遗留项根因定位并修复）**：
> - ✅ **根因已定位，不是 alpha.69 的 FAB 改动回归，也不是按钮点击失效**：切模块中转键 `ui_map_nav` 原写入固定 `'map'`；一次请求若没被 `Index.@Watch('onMapNav')` 消费就残留，之后同值写入不再触发 `@Watch` ⇒ 按钮永久失效、杀进程才恢复。定位链：①alpha.68/69 按钮 dump 节点与源码 diff 均一致；②alpha.69 点按钮无跳转但手动点底栏「图」后出现「已定位到文萃楼I」⇒ `onClick`/匹配/pending 都正常；③`aa force-stop` 重启后第一次点击立刻成功 ⇒ 进程内残留是必要条件。
> - 改动：`corelogic/MapTarget.ts` 新增 `MAP_NAV_PREFIX='map#'` / `nextMapNavRequest()`（递增，保证每次值不同）/ `isMapNavRequest()`（兼容历史裸 `'map'`）；`SchedulePage` 写递增请求值；`Index.onMapNav` 改前缀识别（仍先判空再清空）。
> - ✅ **真机已验（连续两次点击）**：`evidence/map-nav-fix-20261207/` — `check-map-nav-fix.py` A1~A6 全 PASS（两次都自动进 `map.html` + 显示「已定位到文萃楼I」），R1 用 alpha.69 旧证据做红对照可证伪；首轮用错返回坐标时 A3/A4 真红、拦下 A5/A6 假绿后修正重采。判据反转 A5 → `EXIT_RED=1`、恢复 → `EXIT_GREEN=0`。设备 `4CY9K25614019980`，`bm dump` **70 / 1.0.0-alpha.70**，HAP MD5 `6689C04155BD55AB1F52F96C4748EF57`，`BUILD SUCCESSFUL / EXIT=0`。
> - 静态门：`test-mapparity.mjs` 87→**97 断言**（请求值唯一性 + 接线守卫）；两次独立拆红（写回固定 `'map'`、请求值退化为常量）均真红，恢复 sha256 一致后全绿（`red-a.log` / `red-b.log` / `red-green.log`）。全测 **111/111 套件 6049 断言 EXIT=0**。
> - ⚠️ 边界：真机学期仍是上一轮切到的 `2026-2027-1`（未还原「跟随教务」）；「已定位到」一次性 consume 的切走切回动态项本轮未复验（此前受微信抢焦点干扰）；中间版本未逐版上机。详见 `evidence/map-nav-fix-20261207/REPORT.md`。

> **2026-12-06 alpha.69（versionCode 68→69）修复课程详情 FAB 遮挡**：
> - 一行改动 `SchedulePage.ets:1218`：`if (this.isEmbedded)` → `if (this.isEmbedded && this.selected === null)`；详情展开时 FabColumn 不渲染，不再压住「在地图查看」/「重置」。
> - ✅ **FAB 遮挡真机已验**：装 69（`bm dump` 确认，`install -r` 未卸载），详情展开时右下 FAB 命中区=0（修复前 5）；`check-b1.py` 4/4 PASS + 拆红真红；截图见 `evidence/fab-detail-fix/`。静态门 `test-scheduledisplay` 24/24、全测 111/111 / 6039 断言、QA 独立复核 PASS、编译 BUILD SUCCESSFUL。
> - ⚠️ **同版新暴露（当时根因未定位；2026-12-07 alpha.70 已定位并修复，见顶部条目）**：详情「在地图查看」按钮真机点后无跳转/无 toast，两门课复现；当时已排除焦点、点击工具、地图模块、代码回归（`git diff HEAD` 仅 FAB 一行）。B2/B3/B4 判据在该版未取到真机证据，不冒充通过。后经判别实验确认是 `ui_map_nav` 固定值残留使 `@Watch` 不再触发，非 onClick 失效。详见 `evidence/fab-detail-fix/REPORT.md` 与 `evidence/map-nav-fix-20261207/REPORT.md`。
> - 顺带修 `test-message-center.mjs` 陈旧版本断言（基线 68 却硬编码 67）→ 改 `>=67` 且名码一致；QA 确认非掩盖回归，但不再能检出 68→67 回退，如实记。
> - ⚠️ 真机学期被切到 `2026-2027-1` 读缓存（焦点干扰未稳定还原「跟随教务」），用户知悉。

> **2026-12-05 alpha.68（versionCode 67→68）S01/S02 单课改色 + G07-04 教室定位——真机验收（本轮不改功能代码，只提版本出验证包）**：
> - 背景：两项功能代码早完成（S01/S02 alpha.51、G07-04 alpha.62），状态一直是「代码完成+静态绿，真机待验」。本轮装机 alpha.68 集中真机验，判据固化。
> - ✅ **真机已验**：① S01 切族——设置页选「莫兰迪 12 色」后课表 6 门课块呈 5 种可区分柔和色，详情 12 色块背景两两不同且 8 位 `#AARRGGBB`；初始 Legacy 族 12 块全 `#FFE7ECF3`（即用户「配色肉眼无区别」成因）。② S02 改色——点色块后详情出现「重置」=`hasOverride` 真，关详情重进「重置」仍在=覆盖落盘保持。③ G07-04——点课程详情「在地图查看」切到 `map.html` + 校区按钮，截图显示定位到文萃楼I + 提示条「已定位到文萃楼I」。设备 `4CY9K25614019980`，装前 67→`install -r`（未 uninstall）→`bm dump` 确认 **68 / 1.0.0-alpha.68**，HAP MD5 `18BAB3AD19E445B02D5B1A4F35CA1082`。
> - 静态门：`test-coursefamily` 101 / `test-s06-shade` 156 / `test-mapparity` 87 均绿；真机断言 `check-device.py` 9/9 PASS，拆红（去掉「重置」串）A2 真红、恢复 byte-identical 全绿；编译 `BUILD SUCCESSFUL in 1m27s / 33 tasks / EXIT=0`。证据 `evidence/s02-g04-device-20261205/`（REPORT.md）。
> - ⚠️ **未验，不判 ✅**：改色块底色像素级精确色号（dump 无课块底色节点字段）、「重置」按钮真机点击（坐标与悬浮 FAB 重叠点到设置页）、「已定位到」提示只弹一次（切走切回被微信抢焦点未稳定复验）。课表数据为缓存（教务 cookie 过期），三项功能均本地操作，缓存数据足以验收。
> - 🔧 **真机交互缺陷（alpha.68 发现 → alpha.69 已修）**：课程详情「在地图查看」与右侧悬浮 FAB 坐标重叠（点右半区命中 FAB 跳考试页/设置页）→ alpha.69 详情展开时不渲染 FAB，真机确认消失（`check-b1.py` 4/4）。另 alpha.69 曾暴露点后不跳，根因已于 alpha.70 定位修复（见顶部条目）。详见 `evidence/fab-detail-fix/REPORT.md`。
> - 构建两次失败如实记录（非源码缺陷）：首次 `tail` 管道吞进度 11 分钟无产出（TaskStop）；次次漏设 `DEVECO_SDK_HOME` 报 00303217（本工程裸调 hvigorw 必须显式设，README:226）；第三次带正确变量 1m27s 成功。见 `build-attempts.md`。

> **2026-12-03 alpha.67（versionCode 66→67）G06-P0-1/2/3 社区消息中心——代码完成 + 静态绿，真机待验**：
> - 改动：新增 `corelogic/MessageLogic.ts`（四类白名单、逐条丢脏、四类求和、actionText/objLabel/readableTime、shouldLoad/nextMessagePage/mergeMessages，零 @kit.*）、`service/MessageService.ts`（**只发 GET**：`/messages?type=&last_id=`、`/messages/unread_nums`，走 `CommunityAuthService.getWithAuth`，禁任何写请求）、`pages/MessagePage.ets`（4 tab 具名 @State 缓存 + 列表 + 四类徽标 + `.onReachEnd` last_id 分页 + 空/失败/需登录三态分离 + 深链本地路由）；入口按主理人修订的「改指 + 通知迁移」落地：`MePage` 顶栏 `ic_bell` 保留 `accessibilityText('消息')` 仅把 pushUrl 改指 MessagePage（零新增图标/零布局变动），body 服务区新增精确串 `accessibilityText('通知')` 行指向 NotifyListPage，`CommunityPage` 原顶栏入口已撤销；`main_pages.json` 同时登记两页；`AppScope/app.json5` 66→67 / `1.0.0-alpha.67`（先提版本再构建）。**不碰 `MessageDeepLink.ts`、NotifyListPage 逻辑、CommunityPage 加载逻辑**，零写操作。
> - 深链：`MessageDeepLink`（历史 alpha.54 已完成纯逻辑）本轮只接线——`messageTarget→pageOfTarget`，poster→WebShellPage（`params.url` = `https://bit101.flwfdd.xyz/posters/<白名单id>`，与 CommunityPage 详情对齐）、user→CommunityPage（`params.fromUser` = 白名单 id）、空落点停留消息页；点击只本地路由。⚠️ CommunityPage.aboutToAppear 当前未消费 fromUser，user 落点真机表现待验，本轮不改其加载逻辑。
> - 单测：新增 `tools/test-message-center.mjs`（**144 断言**：Android 四类/文案独立硬编码参照、`sumUnread(1,2,3,4)=10` 且无单数 `unread_num` 请求、缓存与 loading 门闩、id 去重、深链脏值与 FOLLOW 兜底、只读/ArkTS 静态守卫、三态文案互异；入口按 PM 防假绿要求做 A1 精确串唯一 + A2 ic_bell 双特征定位 + A3 图标块只指 MessagePage、B1 精确串唯一 + B2 指 NotifyListPage + B3 两入口不顶替、C 双路由、D 两页职责不串台），登记在 `run-tests.sh` suites 末尾。全测 **111/111 套件 6037 断言 EXIT=0**（`evidence/g06-msg-20261203/full-tests.log`）；`test-messagedeelink` 26、`test-community` 45、`test-message-center` 144 均绿。首轮曾因新页 `params.url` 被 `test-routes` 误判为导航目标而红，改用具名 `PosterParams` 后全绿；另一次全测 `test-netalert` 29/29 断言全过但 Node 退出 127（UV_HANDLE_CLOSING 环境偶发），串行重跑全绿。
> - 拆红：**4/4 真红绿**（①求和漏 follow → 「Android 独立参照 ⇒ 10」红；②注入 `POST /messages/system` → 「禁 /messages/system」红；③body 通知入口改指 MessagePage → B2/B3 红；④顶栏消息图标改回 NotifyListPage → **仅 A3 红**，临时屏蔽 A3 两条断言后其余 142 条全绿，证明 B/C/D 未连带假绿）。每组 `mutation_applied=YES`、恢复后 sha256 与备份一致、恢复后 144 断言绿、无 QA MUTATION 残留，日志 `evidence/g06-msg-20261203/red-green.log`。
> - 编译门：`assembleHap` **BUILD SUCCESSFUL、EXIT=0、0 ERROR**，33 tasks（17 executed / 16 up-to-date，58 s 151 ms，最终源码态），日志 `evidence/g06-msg-20261203/compile.log`。期间多次增量构建遇瞬时 `10311009 Failed to execute es2abc`（EXIT=127、无源码错误行，源码未变），加 `--stacktrace` 重试通过；如实记录于 `evidence/g06-msg-20261203/compile-retries.md`。
> - ⚠️ **真机未验，不判 ✅**：四类 tab 真实数据/徽标数字、触底第 2 页追加与连续触底不重页、切 tab 本地清未读的刷新同步、poster/user 点击落点（尤其 fromUser 未消费）、顶栏「消息」与 body「通知」两个入口的语义区分（NotifyListPage 排期提醒真值需真实数据，本轮不改造，相关项标 ⚠️ 不写 ✅）。差距文档域 06 §2.3 六行 ⚫→✅（均标真机待验）、§6 三行 ❌/⚠️ 订正，索引 06 摘要同步。

> **2026-12-01 alpha.66（versionCode 65→66）S06 深浅档接入课表块渲染——代码完成 + 静态绿 + 真机数据级验（部分），视觉/调休叠加待验**：
> - 改动：`corelogic/ScheduleTint.ts` 新增纯函数 `shadedScheduleColors`（只调一次 `tintedScheduleColors`，再按 **title** 取 `fillAlphaOf`，只给 `fill` 拼 8 位 `#AARRGGBB`；`ink`/`mark` 原样透传，空 title 直接返回 tint 结果不施深浅）；`SchedulePage.ets:blockColors` 改调该函数并传 title，`courseColorOf` 仍只算 idx。调休 tint 仍在 alpha 之前；页面未用 `.opacity()`，文字与 4px 竖条保持不透明。`AppScope/app.json5` 65→66 / `1.0.0-alpha.66`（先提版本再构建）。不改色族算法与 `tintedScheduleColors` 既有契约。
> - 单测：新增 `tools/test-s06-shade.mjs`（**156 断言**，含 Android Kotlin 独立 JS 参照逐值对照、9 档值域 min=0.64/max=1.0、12 门课 ≥4 档、fill-only alpha、调休叠序、空块、alpha 前两位格式陷阱、UI 静态守卫），登记在 `run-tests.sh` suites 末尾。
> - 拆红：**4/4 真红绿**（alpha 误加 ink → 「ink 仍 7 位不透明」红；反序取未 tint 色 → 「holiday fill RGB = tint 后的色」红；`#RRGGBBAA` → 「块底 alpha 字节 = 参照值」红；注入 `.opacity(0.6)` → 「块容器链禁 .opacity()」红）；每组校验 mutation applied + restore byte-identical，日志 `evidence/s06d66-20261201/red-green.log`（首轮 M4 恢复后 Node 退出阶段偶发 3221226505，重跑全组 GREEN exit=0，已如实记录）。
> - 全测：`110/110 套件 5884 断言 EXIT=0`（`evidence/s06d66-20261201/full-tests-rerun.log`）；`test-scheduletint` 113 / `test-p1batch3` 64 / `test-coursefamily` 101 / `test-s06-shade` 156 均绿。首轮与编译并行时 `test-netalert` 29 断言全过但 Node 退出码 127（`UV_HANDLE_CLOSING` 环境偶发），串行重跑全绿，非断言失败。
> - 编译门：`assembleHap` **BUILD SUCCESSFUL、EXIT=0、0 ERROR**（33 tasks）。首次全量构建 1 min 42 s 968 ms（24 executed / 9 up-to-date，`evidence/s06d66-20261201/build.log`）；QA 独立增量复核 6 s 487 ms（14 executed / 19 up-to-date，缓存命中，耗时差异非矛盾）。
> - ✅ **真机数据级验（2026-12-01，设备 4CY9K25614019980，alpha.65→66 装机、`bm dump` versionCode 66 确认、未 uninstall）；一手证据 `evidence/s06-device-20261201/`**：课表页 5 门真实课程的块底色均为 8 位 `#AARRGGBB`，alpha 字节与**独立 Python FNV-1a** 从课名算出的档位逐课吻合（`FF/DD/DD/DD/C6`，shade 0/3/3/3/5）；同族出现 3 档 alpha ⇒ 层次真机生效。`check-shade-device.py` 11 断言 PASS；拆红（shade 恒 0）EXIT=1（4 条红）、恢复 EXIT=0，首轮假红如实记入 `device-red-green.log`。
> - ⚠️ **真机未验，不判 ✅**：文字与 4px 竖条的视觉不淡化（dumpLayout 无 fontColor/border 字段，仅静态守卫 + 弱断言）、放假/补课列 tint×alpha 叠加（本周无调休列）、主题切换首帧瞬态；代码/静态层不倒推这些项。差距文档域 02 表 2/3/4 与 §7.3、域 08 第 9 行/§3.1/§133 的过时 ❌ 已订正。

> **2026-12-01 alpha.65（versionCode 64→65）G07-11 设置页入口卡 + 二级页拆分——代码完成、真机集中验（部分项）**：
> - 用户拍板按实际做 10-12 卡；本轮定为 **11 卡 = 9 张新建二级页 + 2 张复用**（C6 `NotifySettingsPage` 零改动、C11 `AboutPage` 只补「网页服务」一行）。Android 实际 **8 卡**，鸿蒙原 **13 组 + 开发者选项 7 项**，订正了文档里过时的「12 卡 / 15 组」说法；话廊无我方内容，**不设空卡**。
> - 一级 `SettingsPage` 重写为纯索引：`corelogic/SettingIndexCards.ts` 是 11 卡唯一真相；**不实现 `aboutToAppear`**，`onPageShow` 只做一次本地只读 `SessionStore.snapshot()` 刷新账号卡（无外网）。R1–R6 副作用全部改为点击触发：出分检查 / EC 拉作业 / **EC 会话检查（去自动路径）** / 诊断 / 取校区 / 登出；Q3 用 `@State eclassReturnHint` + 返回提示条 + 「重新检查」按钮保留等价用户路径。`busy` 每页局部，跨页 store 只订阅不复制。
> - `tools/check-settings-split.mjs` 六道守卫（卡目录 / 关键字符串 / 零 async 索引 / 副作用单点 / 单例不复制 / 路由可达+返回栏）登记进全测；故意拆红验过，红绿日志见 `evidence/g07d11-20261201/`。**全测与编译门结果以本轮交付报告为准。**
> - ✅ **真机集中验（2026-12-01，设备 4CY9K25614019980，alpha.54→65 装机、`bm dump` versionCode 65 确认、未 uninstall）；完整报告 `evidence/a65-device-20261201/REPORT.md`，一手证据同目录**：
>   - **T1 卡布局 ✅**：11 卡一屏全见、无空卡重复；**T2 进入/返回 ✅**：11 卡逐张进对应二级页、页头文本一一对应，逐张返回，抽查 3 张均回设置首页。
>   - **T3 深浅色 × 三 palette ✅（本轮补齐）**：`T3P-{light,dark}-{classic,warm,fresh}-C01..C11.xml` 共 **6 组合 × 11 页 = 66 个二级页**逐页 dumpLayout，页归属全对；`check-t3-colors.py` 数据断言 A1~A5 全 PASS（每组跨页统一底色、六组两两不同、浅亮度 0.974~0.978 / 深 0.076、深暖深青与深经典不同、精确色值回归锁）。**拆红改 A5 期望值 EXIT=1、恢复 EXIT=0**（`t3-red-green.log`）；视觉佐证 `T3P-shot-dark-fresh-*.png` 无白块；已恢复跟随系统+经典。**未逐帧录屏，「跳页不闪白」瞬态未捕捉**。
>   - **T6 状态文案 ✅**：学期「取不到…cookie 已过期」、成绩「还没检查过」、EC「未确认」均如实上屏。
>   - **历史欠账补验 ✅**：社区页「已登录」真数据；触底加载换出整屏新帖（`.onReachEnd` 真机生效）。
> - ⚠️ **部分验，不判 ✅**：**T5** 进 C4/C5/C10 无忙碌态、文案与「进页不发请求」一致，**未做网络抓包**；**T7** 13 组+开发者选项映射逐页提取文本核对，D0–D5 与关于页底部「网页服务」均在，**「重新读取学期列表」取数失败时不显示**——源码条件与搬迁前 `SettingsPage.ets` 逐字相同，属既有行为非回归（D6 为跑后结果文字）。**T4 登录态退出→再登录闭环未验**（需清会话+用户本人密码，未代做）。
> - 边界：装前 54→装后 65 跨 11 版未逐版上机；本轮只证明**最终包**上述项，不倒推中间版本。F01-06 摘要缓存 / F01-04 风控降级 / NFC 贴卡 / 短信二验 / 成绩真会话仍 ⚠️ 未验。

> **2026-12-01 alpha.64（versionCode 63→64）F01-04 图形验证码——用户拍板方案 B 定案**：
> - 用户明确选 B：维持停手、文档化降级，**不增加验证码输入框、不自动识别/绕过验证码**（R07 红线）。现有文案 `CasLoginService.ts:155` 已含「已停手，请到浏览器登录一次后重试」，满足判据①③。
> - **判据③「保留 pending」按实质澄清、不照字面**：`hasPendingSms()` = `pending !== null`，登录页用它决定是否弹**短信**码框、`submitSmsCode` 用它走短信校验；图形验证码分支若挂 pending 会错弹短信码框、校验串台（制造 bug）。故落地为「图形验证码分支不新增也不清除短信 pending」（现状即如此），用户浏览器登录一次后回 App 重新登录即可继续。差距文档 §7.4 已写明澄清理由。
> - `tools/test-f01d04.mjs` 登记进全测，静态守卫覆盖状态/文案/pending 语义/needSms 条件/无自动打码/文档登记；拆红三条（分支挂 pending / 去浏览器指引 / needSms 含 captcha）真红绿，证据 `evidence/f01d04-20261201/`。⚠️ 代码完成 + 静态绿，**真机风控弹出时表现待验，不判 ✅**。

> **2026-11-30 alpha.63（versionCode 62→63）F01-06 社区摘要缓存 + 轻量优先链**：
> - **用户拍板我方方案，Android 无等价实现**：只补 `communityPasswordDigest` 等价摘要缓存 + 轻量优先链，**明确不碰 `webVpnVerify`**（服务端代做 CAS 放大风控）；Android 当前 `loginBIT101` 实走 webVpnVerify→register，无摘要缓存可照搬，故非 1:1 移植。
> - 新增 `data/CommunityDigestStore.ts`（`bit101_community_digest_v1`，只存社区成功那次的 md5 摘要 + 学号，运行期格式闸门拒绝明文密码；**Prefs 落盘比密钥库弱的风险已在差距文档 §7.3 如实标注**）；`CommunityAuthService.renew()` 摘要优先换票、失败/为空才回落明文凭据，`need_user` 不回落、401 仍只刷一次；`LoginPage` 短信路径改走 `renew()`；`SessionStore.logoutAll()` 补清摘要。
> - `tools/test-f01d06.mjs` 登记进全测（57 断言）；静态守卫确认「无明文密码写入社区摘要」「全仓无 webVpnVerify / 代做 CAS」。QA 独立验证发现纯函数层有 need_user 不回落守卫、但 `renew()` 集成层无守卫（删掉 `return viaDigest;` 仍全绿）⇒ 已补方法体切片守卫（校验 gate→return→凭据读取顺序），删除该 return 后拆红 EXIT=1、恢复绿，红线可证伪。共 5 组拆红真红绿。**全测 107/107 套件 5123 断言 EXIT=0；assembleHap BUILD SUCCESSFUL、ERROR=0**；证据 `evidence/f01d06-20261130/`。⚠️ 代码完成 + 静态绿，**真机待验，不判 ✅**。

> **2026-11-30 alpha.62（versionCode 61→62）剩余项批次 C（卡片三件套 / Grid 组件 / NFC 只读基础轮与诊断导出 / 社区分页与 tags）**：
> - **T01 卡片 F06/F07/F12**：`WidgetPage` 渲染 `actionOf()` 动作栏；F07 因卡片源禁用滚动 API（ArkTS 11706006，Round1 编译出现 9 处），最终用 `shownLines()` + `page.items.slice(from)` 数据裁剪让目标行落在首屏——**不是真滚动**，不冒称；F12 刷新按钮走 `postCardAction action:'message'`，`FormExtension.onFormEvent` 复用 `WidgetRefreshLogic.decide()` 的 30min/50 次配额闸门不绕过，2×2 用等分宽度/小字号/省略号防溢出（鸿蒙无 `onAppWidgetOptionsChanged` 等价回调）。`EntryAbility` 读 `bit101QuickReserve` 经 `sanitizeQuickReserveTaskId`（`[A-Za-z0-9_-]` ≤64，脏值丢弃）写 AppStorage，**只进座位页显示待确认态，绝不代用户预约**。
> - **T02 组件 F09**：补 `GridProgressRing/GridSheet/GridSkeleton/GridSnackbar/GridTextField/GridTopBanner` 六个 `.ets`；`GridTokens` 补 inverseSurface/inverseOnSurface（3 palette×明暗 6 组），`gridStyle` 补 6 组 resolve 函数；ArkTS 无 TextField 用 TextInput、Sheet 用 PanGesture。
> - **T03/T04 NFC F05-03/04/06**：`CardProbeLogic` 补 `tlvTextOf/firstRoundSteps/readRecordBySfi`（P2=(SFI<<3)|4、INS=B2）；`DeepScanLogic` 遇 tag `4F` 追加最多 3 个去重 AID 的只读 `SELECT by DF name`（5~16 字节，仍过 `isReadOnly`，不递归）；`NfcDump.dumpText/hasDumpData` 导出诊断文本，日期一律「疑似」、`studentIdHit` 说明与 `guessedStudentId` 分行不写成确定结论；NfcPage 基础轮独立按钮 + 复制诊断文本 + 默认只看有数据行。**红线不变**：无 `0x82`/写 INS、不写 NDEF、不试第二密钥、不猜 6982 门后。
> - **T05 社区 G06-P2-6/P2-8**：`CommunityPage` 用 `.onReachEnd(` 触底加载（曾误写 `onReachEnded` 编译红，已修），`nextCommunityPage` 纯逻辑 + `loadingMore` 门闩防重复页；发帖 tags 输入/添加/删除 chips，`normalizeTags` 去空/去重/限长/最多 5 个，**发布仍只在用户本人点「发布」时触发**。
> - **验证（QA 稳态 Round2）**：工程师最后改动 16:46:47、文件 mtime 零变化后启动——`assembleHap` BUILD SUCCESSFUL、EXIT=0、零 ERROR（Round1 的 11 错全消）；全测 **106/106 套件 5066 断言** EXIT=0；拆红 **21/21 真实红绿**（F12 配额闸门、F07 slice、onReachEnd API 名、ScrollDirection 反守卫均抽查）；反守卫确认卡片代码区无禁用滚动 API。证据 `evidence/batchc-20261130/`（qa-round2-compile.log / qa-round2-full.log / red-green.log）。**⚠️ 真机待集中验，不判 ✅**。
> - alpha.61（批次 B）与本批一并提交、未单独出包，故上述全测数字覆盖两批全部改动。

> **2026-11-27 alpha.61（versionCode 60→61）剩余项批次 B（中等 UI/逻辑，无副作用，与 alpha.62 同批提交、未单独出包）**：
> - **S06** `CourseColorLogic` 加 `SHADE_STEPS=9/shadeOf/fillAlphaOf`（对齐 Android，哈希高位取档，同课永远同档）；⚠️ 只落可测纯逻辑，**未接课表块渲染**（涉网格+真机对照，不冒称 UI 完成）。
> - **G07-14** ODbL 署名从不可点文本改为可点链接，`MapPage` 复用 G07-06 外链策略交系统浏览器（去掉 target=_blank 确保被主框架导航拦截捕获）。
> - **G07-17** 版本失败提示既有实现核实登记；**G06-P2-7** 搜索契约未实证前保留本地兜底过滤；**S09** 教学调整合并无契约，登记为真机补验不臆造。
> - `test-p1batch3` 64 断言 + 拆红反证（深浅档全平即红，`evidence/p1batch3-20261127/`）。真机留最后集中验。

> **2026-11-27 alpha.60（versionCode 59→60）剩余项批次 A（纯逻辑/文档低风险）**：
> - **F05-11** `techListText` 展示去重（对齐 Android `.distinct()`，部分 ROM 重复枚举 tech）；能力判定 `hasTech/supportsApdu` 不受影响。
> - **F05-07** `NfcLogic.cardKindOf/cardKindLabel` 对齐 Android `CardKind`（IsoDep 优先于 Classic，真卡 `[IsoDep,...,MifareClassic,...]` 必须判 CPU 卡，防掐断唯一安全 APDU 通道）；页面已有 apdu/classic 双徽章，未动真机已验 UI。
> - **G-06** 空表带 `EMPTY_TABLE_NOTE` 文案（逐字对齐 Android `ScoreCachePolicy.kt:30-32`），仍不写基线；ScorePage 按 count=0+detail 显示，不谎报「0 门课」。
> - **F13** SettingsPage 三处 Toggle 加 `switchA11y` 读屏文案；**G07-15** 订正 ClassroomPage 过时注释（实为 `fabActions()` 已实现两颗 FAB，不造伪证据）。
> - **S-01** 分罐等价性文档说明（守卫 test-sso §2 已存在）；**S-07** 乐学源结论「无契约不接回」登记；**S-08/S-10** 保持现状/平台不做登记。
> - `test-p1batch2` 31 断言 + 拆红反证（颠倒 CardKind 优先级即红，`evidence/p1batch2-20261127/`）；全测 **104/104 套件 4701 断言绿**；BUILD SUCCESSFUL。**真机待集中验**。

> **2026-11-27 alpha.59（versionCode 58→59）Android↔鸿蒙差距 P1 低风险批次（5 条，纯本地/只读/配置/UI）**：
> - **F01-05** 登出补清座位预约任务：`SeatTaskRepository.clearAll()`（清内存 + Prefs 落盘），`SessionStore.logoutAll()` 经仓库单例调用，仍不清课表缓存/TermStore（对齐 Android `SessionCleanup.kt:42`）。
> - **G-04** 成绩筛选补学期/课程性质两维：新增 `corelogic/ScoreFilterLogic.ts`（三维 AND 谓词 + 选项抽取 + 清空 + 空态文案，课名/编号忽略大小写），复用 G-01 的 `term`/`category`/`courseNumber`；`ScorePage` 两组 chip + 清空入口。**关键坑已防**：清空入口按筛选态判、不绑统计门数，筛到 0 门仍能退出（Android `ScorePage.kt:195` 踩过）。顺带同步成绩页两处 F01-02 遗留旧文案。
> - **G07-09** 关于页自动检查更新开关：`data/UpdateSettings.ts` 默认开（对齐 Android initial=true），`aboutToAppear` 串行（先取版本号再检查，防竞态），关闭则不发 GET，手动按钮保留。
> - **F08** 卡片 `form_metadata.json` colorMode `default`→`auto`（与 form_config/FormExtension 跟随系统口径一致）；**F10** GridCard/GridChip 选中态 `accessibilityText`。
> - `test-p1batch` 54 断言 + 两组拆红-恢复（`evidence/p1batch-20261127/`：删性质维筛选红、删登出 clearAll 红）。**真机待集中验**（按用户要求留到最后）。

> **2026-11-27 alpha.58（versionCode 57→58）Android↔鸿蒙差距 P0 第 10 条：座位短信二验就地码框（S-02）**：
> - 核对确认 S-01（seat 限流 30s/5min）与 S-03（无条件存密码）已随第9条 F01-01/02 落地，本批只补唯一缺口 S-02。
> - `SeatPage.authorizeSeat` 的 `need_user + hasPendingSms` 分支改为就地弹 `SmsChallengeDialog`（对齐 Android 座位页顶层 `SmsCodeDialog`），不再跳登录页、不重输学号密码；成功走 `afterSmsSuccess()` 换 seatlib JWT + 重试取数，取消 clearPending，超时报「验证码输入超时，请重新授权」。5min 上限对齐 Android `SeatSmsChallengeHub.WAIT_CODE_TIMEOUT_MS`。
> - 判定收口到纯逻辑 `corelogic/SeatSmsChallengeLogic.ts`：`seatSmsRoute` 只在 `need_user+pending` 走码框（图形验证码/密码错/节流仍跳登录页，防误引）；`smsWaitExpired`/`smsCodeSubmittable`/`smsTimeoutMessage` 可单测。`SmsChallengeDialog` 加可选 `timeoutMs`（默认 0，向后兼容一卡通/图书馆老用法），一次性定时器 aboutToAppear/Disappear 管理。
> - 红线：4 处 `authorizeSeat` 入口全在用户 `.onClick`（静态守卫），自动路径绝不发短信；不代收不猜码、不发第二条。`test-seatsms` 47 断言 + 两组拆红-恢复（`evidence/seatsms-20261127/`：删就地路由分支红、删码框分支 return 红）。**真机待集中验**（真实短信二验需学校风控触发）。

> **2026-11-27 alpha.57（versionCode 56→57）Android↔鸿蒙差距 P0 第 9 条：登录会话三件套对齐（F01-01/02/03）**：
> - **F01-01 两套限流口径**：`AutoReloginLogic.ts` 重写——身份模式按 Android `LoginRetryPolicy` 24h→48h→96h→192h 封顶，座位模式按 `SeatAutoLogin` 成功 30s / 失败 5min；`parseRetryAfter` 支持秒数与 RFC1123 并取本地/服务端较大值（**守卫抓到真 bug**：`-5` 曾被 `Date.parse` 误解析为年份，已显式拒绝）；`retryAtMs` 落盘重启不绕过闸门；`need_user`/`no_credential`/`skipped` 不计数不冷却（红线，已拆红反证）。`SeatPage.authorizeSeat` 显式授权传 `'seat'` 模式，自动取数路径不变。
> - **F01-02 无条件存凭据（用户拍板 B，对齐 Android）**：`LoginPage.doLogin` 登录成功即存（不再看 remember 勾选），文案如实告知「登录即在本机密钥库保存凭据」，勾选框退化为只读；仍落 `AssetStoreKit` 系统密钥库，密码不打印/不进 steps/不拼 URL。风险评审见 `docs/parity-gap/01-login-session.md` §7.1。
> - **F01-03 短信二验就地续输**：新增 `components/SmsChallengeDialog.ets`——自动重登 `need_user + hasPendingSms` 时一卡通/图书馆页就地弹码框，凭已有 pending 续输，不重输学号密码；错误不重试不发第二条短信，取消 `clearPending`；`SeatPage` 显式授权路径不变。对话框本身不发短信、不代收、不猜码。
> - **编译门**：`LibBorrowResult` 加 `smsPending` 后 `LibLoginPage`/`MePage` 排除法窄化失效（`.records` 不存在），已改显式判 ok + 补 smsPending 分支；证据 `evidence/session-parity-20261127/build-success-20261127.log`。全量 **101/101 套件 4560 断言绿**，assembleHap BUILD SUCCESSFUL。**真机待集中验**（按用户要求留到最后）：密钥库落盘/登出清除、真实短信二验、限流重启生效均未上机。

> **2026-11-24 alpha.48（versionCode 47→48）座位授权「点一下免输密码」（对齐 Android SeatAutoLogin.allowCredentials=true）**：用户诉求——每次 seatlib 会话失效都要跳登录页输密码太烦，想要像 Android 一样点一下授权就用存的一次凭据自动重登。根因：鸿蒙 `AutoReloginService.renew()` 基建早已存在（一卡通/图书馆在用）、登录页也有 opt-in「记住密码」勾选，唯独 `SeatPage.authorizeSeat()` 从没调它——cookie 静默续期失败就直接跳登录页。修复：`authorizeSeat()`（用户显式点击路径）改为两步——① cookie silentRenewJwt（无副作用）→ ② 失败则 `AutoReloginService.renew(ctx)`（用 opt-in 凭据走 CAS，短信二验停手交回用户），renewed 后再 silentRenewJwt 一次换 seatlib JWT 才算成功（不把半程当成功）；其余结果按 decision.message 跳登录页。红线：renew 只在 authorizeSeat 内，自动路径（loadSeats/confirmReserve/onAuthRetry/aboutToAppear）绝不走凭据直登（防学校风控短信无人输入）。新增 `SeatAutoReloginLogic.ts` 纯逻辑 + `test-seatautorelogin`（31 断言，拆红移除 renew 调用验红 EXIT=1、恢复绿，红/绿日志按 §2.4-A 归档 `evidence/autorenew-s3-20261124/`）。全量 **94/94 套件 4091 断言绿**，assembleHap 成功。**真机待验**：需 opt-in 已开，验「点去授权→自动重登→计数恢复」。

> **2026-11-23 alpha.47（versionCode 46→47）真机又抓到一个冷启动 bug**：alpha.46 装机后列表 tab 的额度副标题「每天最多可取消 2 次 · 今天还剩 2 次 · 座位需刷卡签到 · 刚刚更新」、任务区骨架（已结束/展开/清除/打开监控面板）都正常，但**之前创建的监控任务不显示**。根因：`SeatTaskRepository.init()`（从 Prefs 读回持久化任务）在 SeatPage 从未调用——任务只在同进程内存里活着，重启即"消失"（SeatMonitorPage 有调，但用户没先进那个页）。修复：`SeatPage.aboutToAppear` 里 `getTaskRepository().init().then(() => this.syncTasks())`；test-seatlist +1 守卫拆红验过。全量 **92/92 套件 4020 断言绿**，`assembleHap` 成功。

> **2026-11-23 alpha.46（versionCode 45→46）阶段4：列表 tab 补齐（座位迁移收尾）**：
> - **规则弹窗**：「查看座位预约规则」从跳网页改为本地要点弹窗（6 条 + 免责声明，源自 `/api/index/booking_rules`，对齐 Android SeatRulesDialog）；研讨间的网页预约入口保留（两类资源不同）。
> - **任务区**：进行中任务常显、终态收进可展开的「已结束」分组；每条显示模式/状态徽章/座位/日期时段/存活信息行（已等待·尝试次数·最近尝试），对齐 Android TaskCards + TaskListLogic。
> - **下拉刷新**：列表 tab 用 `Refresh` 包住 Scroll，`refreshAll()` 串行刷我的预约/违约/研讨间/额度并推进更新时间（对齐 Android PullToRefreshContainer）。
> - **取消额度明细**：新增 `CancelQuotaStore.ts`（Prefs 存 `day|used`），副标题显示「每天最多可取消 2 次 · 今天还剩 N 次 · 数据新鲜度」；取消成功后本地记账，跨天自动重置。⚠️ 与 Android 同口径：**只统计本 App 内取消，不冒充服务端权威额度**。
> - 新增 `SeatListLogic.ts` 纯逻辑（规则/额度/排序/徽章/相对时间）+ `test-seatlist` 57 断言（拆红验过），登记 `tools/run-tests.sh`；test-seatloop 的 refreshAll 守卫同步升级。全量 **92/92 套件 4019 断言绿**，`assembleHap` BUILD SUCCESSFUL（首次编译抓到 `taskStatusBadge(t)` 传参类型错，修为 `t.status` 后通过）。**真机待验**。

> **2026-11-23 alpha.45（versionCode 44→45）真机抓到并修复"进选座页要先选座"死结**：alpha.44 装机后真机验阶段3——单次预约入口→独立座位图页正常（信息条「中厅 / 2026-11-23 08:00-22:30 / 空闲 60/72」、72 个底图点位、点座位出现 ✓ + 底栏「已选 001」+ 当日 60 分钟签到提示 +「预约 001」）。但监控模式点「选择目标座位」**进不了图页**：`openSeatMap` 复用了 `validateForm(MONITOR,…)`，那条要求"先在图上点选目标座位"，而目标座位正是在图页里选的 ⇒ 自相矛盾。修复：新增 `validateMapEntry(hasArea)` 纯逻辑（进图页只要求选好区域），SeatPage 改用它；test-seatform +2 断言、test-seatmappage +1 源码守卫（改回旧写法拆红验过，退出码 1）。**未代点真实预约**（对外副作用，留用户本人）。

> **2026-11-23 座位模块分阶段全量对齐 Android（用户拍板：分阶段全量对齐 + 保留复用存量）**：
> - **差距盘点**（`evidence/seat-ui-parity-gap-20261123.md`）：鸿蒙座位页与 Android 是架构级差异，非小修。根因之一是照旧平板 ref-05 基准做，比 Android 1.12.0 落后（该基准连"我的预约"区块都没有）。用户"预约成功看不到结果"= 我的预约埋在 184 条座位底部（滚 20+ 次才见），数据其实正常。
> - **阶段1（alpha.42）我的预约置顶列表 tab**：对齐 Android TaskListScreen——① 从预约 tab 移除埋在座位列表底部的我的预约；② 列表 tab 顶部加 `myReservationSection()`（标题+条数+刷新+取消额度文案+卡片，失效态给去授权）；③ 预约成功后 `seatTab='list'` 自动跳过去（对齐 Android onNavigateToTasks）；④ 切列表 tab 刷新账号级数据（对齐 refreshAll）。test-seatloop +6 守卫拆红验过。
> - **阶段2（alpha.43）预约 tab 改 Android 新建预约表单**：预约 tab 从"三级选址+184条座位列表"改为纯表单：标题「新建预约」→ 模式 chip(单次/监控/优先) → 「选择日期」chip(今天/明天/服务端availableDays) → 三级选址(复用已验 chip) → 已选区域卡片 → 非单次的目标/偏好座位区 → 底部主按钮(选择座位/创建任务)。新增 `SeatFormLogic.ts` 纯逻辑(模式/日期/校验文案，test-seatform 31断言+拆红)、test-seatloop +9守卫(拆红验过)。原座位列表/底栏/confirmReserve 完整保留为 Builder，阶段3独立座位图页复用。选座入口当前给诚实提示"阶段3接入"，不假装能用。
> - **阶段3（alpha.44）独立座位图页 + 选座模式**：新增 `pages/SeatMapPage.ets`（已注册路由），把阶段2「选座页下一阶段接入」占位换成真页面。① 对齐 Android SeatMapScreen：40vp 蓝顶栏（标题随用途变）、信息条自动换行（区域/日期时段/空闲数/我的/换区域）、底图叠图 + 无底图方格兜底（按座位号数值排序）、贴底操作栏；② 三用途复用 FormMode（SINGLE=直接预约 / MONITOR=选目标座位，单选可反选 / PREFER=选偏好座位，按点选顺序=优先级），新增 `SeatMapPageLogic.ts` 纯逻辑 + `test-seatmappage` 67 断言（拆红验过）；③ `WireSeatStatus.MINE` 补上 Android `Seat.asMine()` 语义（`#2E7D32` + book 底图），「我的预约」交叉标记，图上可点用于取消（二次确认，铁律 0.6）；④ 选座结果以 `id|座位号;…` 串经 AppStorage 回传，SeatPage @Watch 回填表单；直接预约成功写 RESERVE_DONE/MSG → SeatPage 切列表 tab 并刷新；监控/优先主按钮补齐本地 `createTask` 闭环；⑤ 时段仍与查询同源（`resolveSeatSegment`），不扩大副作用。全量 **91/91 套件 3961 断言绿**，assembleHap 成功。**真机未验**（此前 hdc file 通道卡死，设备恢复后需验三用途入口/选座回填/预约成功跳列表）。
> - 后续阶段：④ 列表 tab 补齐（规则弹窗/任务区/下拉刷新/取消额度明细）。

> **2026-11-23 alpha.41 会话失效给重登入口**（versionCode 40→41）：
> - **问题（真机）**：alpha.40 底栏改造后，用户点座位→确认预约，seatlib 会话已死返回 10001，底栏只显示死文字「登录已失效，请重新登录」，**无重登入口，用户被卡住**。根因：唯一「授权座位系统」按钮绑在 `seatAuthExpired`，而该标志只在座位**查询**(免认证)返回 500 时置真；authed 接口 10001 不触发门禁。
> - **修复（对齐 Android `ensureSeatlibSession()` 失败提示"请重新授权"）**：底部栏 + 研讨间卡在识别「登录已失效」时各加「去授权」按钮，复用 `authorizeSeat()`（静默续期失败→跳登录页带 from=seat→回跳自动重试，死循环修复链路）。test-seatloop +5 守卫，拆红验过。全量 89/89 套件 3892 断言绿。

> **2026-11-23 alpha.40 预约确认交互对齐 Android**（versionCode 39→40）：
> - **问题（用户真机反馈）**：alpha.39 装机后手点座位「点我预约」，确认条不在附近弹出，而是塞在 Scroll 长列表**最底部**（"我的预约"之后），要滚到底才看得到——交互差。（此前自动化点击"没触发"的判断被推翻：点击其实生效了，只是确认条在视图外，dump 看不到 ⇒ 误判为 onClick 未调用；代码探针的"未触发"结论实为同一视图外原因，已纠正。）
> - **改造（对齐 Android SeatMapScreen.ReserveBottomBar）**：把预约确认从 Scroll 内搬到 **Scroll 外的底部固定操作栏** `reserveBottomBar()`：未选座位显示"点选空闲座位后在此确认"；选中后显示"已选座位 XXX + 签到提示（60分钟/次日9:00）+ 确认预约 XXX 按钮 + 取消选择"；点按钮才真调 confirmReserve（铁律 0.6 不变：点座位只选中、不自动预约）。新增 `reserveSeatNo` 字段反查座位展示号。删除旧 `reserveBlock()`。
> - 守卫：test-seatloop +9 断言锁死"底栏在 Scroll 之后 / 带签到文案 / 按钮带座位号 / 旧确认条已移除"，拆红验过。全量 + 编译见当批提交。真机待验。

> **2026-11-22 alpha.37 座位"未授权"根因修复 + 研讨间补齐**（versionCode 36→37）：
> - **根因重判（真机探针铁证，evidence/seat-unauth-rootcause-20261121.md）**：用户本人重登后仍"未授权"。应用内座位 wire 探针对同一把 JWT（len=513）实测：subscribe/reneges/seminar **全 200 code=1**（seminar 返回真实 booker=2020241355 的 9 条）⇒ JWT 有效、认证正常，**"未授权"是误判**。（renew 失败=PHPSESSID 死，但不影响 authed 端点。）真因：`SeatPage.loadSeats` 从不调 `fetchSeatDates`，segment 写死 `''`、时间写死 `00:00-24:00` ⇒ 契约 §2 空/非法 segment → HTTP 500 空 body，前端又把 500 一律判成"授权失效"。**此前 alpha.34/36 归因为"单会话互踢/token 失效"对此场景是错的**（单会话机制真实存在但非本次根因）。
> - **修复**：新增 `resolveSeatSegment`（corelogic 纯逻辑，对齐 Android `SeatViewModel.resolveSegmentParams`，test-seatsegment 11 断言 + 拆红验过）；loadSeats 先 `fetchSeatDates(build_id=selArea)` 拿真实时段再查座位；confirm 用同一时段；500 判据收紧为"用正确参数仍 500 才算失效"。test-seatloop 加 5 条守卫锁死"不再传空 segment"（拆红验过）。
> - **研讨间补齐**：真机探针证实 `/api/Member/seminar` 有 9 条真实数据，但旧代码只显示"接口未接通"占位。新增 `parseSeminarRecords`（wire→SeminarRecord，test-seminar 覆盖）；`SeatService.seminarReservations` 改返回 records；`seminarCard` 渲染真实列表（房间/时间/状态，status=2 才显取消，取消走二次确认 + cancelReservation `{id}`）。**顺带修正**：`buildCancelSeminarBody` 旧用 `{seminar_id}` 是错的（契约 §3 与座位共用 `/api/Space/cancel` body `{id}`），test-seminar 曾把错误字段锁成假守卫，已改对。
> - 全量 **89/89 套件 3885 断言绿**；assembleHap BUILD SUCCESSFUL。**真机验证待设备重连**（alpha.37 未装机）。
> - **签到提示补齐（同批）**：新增 `signInHintFor(reserveDay, today)` 纯逻辑（契约 §4 + Android SeatMapScreen）——当日"60 分钟内刷卡签到"、次日"次日 9:00 前刷卡签到"。SeatPage 加 `queryDay` 字段（loadSeats 记录实际查询日期），确认弹窗 + 预约成功提示都带准确文案（不再笼统"签到截止前"）。`test-seatreserve` +7 断言、`test-seatloop` +3 守卫，均拆红验过。
> - 未补（如实）：研讨间**发起预约**仍需网页（整间+时段+成员，与 Android 一致不在 App 内做）；`calcSignInDeadline` 死代码用 -15min 错误规则但无调用点，未动（展示统一走 signInHintFor）；监控任务的次日预约走独立链路（SeatServiceMonitorAdapter）不走 SeatPage 确认提示。

> **2026-11-21 夜 alpha.36 修复座位授权死循环（用户反馈「授权→登录→回课表→预约→又授权」，先查安卓再改）**：
> - **安卓闭环（BIT101-S 1.12.0 权威）**：① 登录页是座位流程内部状态开关（`showCasLogin` StateFlow，共用同一 ViewModel/SeatApi 单例，路由不变），成功写 token→`isLoggedIn` 从 `tokenFlow` 派生当场变真→回原座位页；② 三级续期 `renew(allowCredentials)` 第一步 cookie 静默、失败才凭据直登，`authed()` 对所有认证接口遇 TOKEN_EXPIRED 静默续期并自动重放；③ token 赋值即持久化（`seat_token` 加密存储），冷启动恢复。
> - **鸿蒙三处断裂**：① `authorizeSeat` pushUrl(LoginPage) 无来源参数、登录成功写死 `replaceUrl('pages/Index')` 回课表；② 三级选择是 SeatPage 组件内 @State，跳转后上下文丢失、无自动重试；③ **换票链用进程级单例 JAR_CAS 罐**（残留陈旧 phpCAS cookie），违反 `seatlib-contract.md §6「每次全量干净 jar」`——换到的 JWT 服务端不认 → 仍 500 → 门禁再现。
> - **修复**：③ 新增 `freshCasSession()`（clearRepoCookies(JAR_CAS) + createSession），login step6 / 短信 c3 两处换票链改用它（test-casjar 11 断言，拆红验过）；① `pushUrl` 带 `from=seat`，LoginPage 读来源成功则写 `seat_auth_retry` 计数 + `router.back()` 回座位页（非座位来源仍回 Index）；② SeatPage `@StorageLink(STORAGE_SEAT_RETRY) @Watch('onAuthRetry')` 回跳后自动 `loadSeats(false)` 重试（test-seatloop 18 断言，拆红验过）；预约遇「登录已失效」先 silentRenewJwt 再重放同一意图（红线：自动路径不碰账密/不发短信）。
> - 全量见下；versionCode 35→36。

> **2026-11-21 傍晚 alpha.35 修复「点击登录报结构异常」（用户真机反馈，commit aa45b84）**：
> - **症状**：点「授权座位系统」→ 登录页输学号密码 → 红字「登录页结构异常（未解析到 execution/croypto）」，step1 http=302 bodyLen=0，卡死无法登录。
> - **根因（真机实证）**：用户已有有效 CAS 会话（只座位 JWT 失效），带 sso cookie GET `cas/login` → **302 空 body + ticket**（curl 复现 Location=`seatlib/api/cas/cas?ticket=ST-...`；不带 cookie 才 200 表单）。鸿蒙 `autoRedirect=false`，step1 拿到 302 解析不到六锚点误报「结构异常」——**把「已登录」误判成「服务端改版」**。Android 不直连 cas/login，走 BIT101 认证主机 webVpnVerifyInit，不踩坑。
> - **修复**：step1 解析失败时若 `302 + Location 带 ticket` ⇒ 直接复用 ticket 走步骤6（`followForCasCode`→`exchangeJwt`）换 JWT，跳过密码表单步骤2~5；步骤7/8 照常。首次登录（200 表单）路径不变。`test-login302` 15 断言 + 故意拆红验过。
> - **真机验**：登录成功跳课表页（此前卡结构异常）；`seatlib_jwt_saved_at`/`fake_cookie_saved_at` 同刻更新=统一登录生效。座位重登后仍 500（单会话互踢 §5，需本人干净重登），门禁 UI 可见。versionCode 34→35，全量 86/86 套件 3876 断言绿。

> **2026-11-21 下午 alpha.34 座位 500 真正根因 + 授权门禁（用户提示查 BIT101-S，commit c03f66f）**：
> - **根因（权威实测，非推测）**：`BIT101-seat/docs/seatlib-contract.md` §1——带失效/伪造 token 打 `/api/Seat/seat` → **HTTP 500 + 空 body**；不带 token → 200。认证失败是 200+code 10001，**不是 401**（按 401 判失效永远不触发）。§5 seatlib **单会话互踢**——我们 prefs 里的 PHPSESSID 是 11-18 的，早已失效。§6 Android 靠 `SeatHttp.session` 常驻 phpCAS 会话 + `authenticateSeatlib()` 静默换 JWT；失败显示 `SeatAuthGate` 门禁 +「授权座位系统」按钮（用户点击才 allowCredentials=true）。
> - **鸿蒙缺口**：此前 500 只报「响应解析失败（HTTP 500）」看不懂，无门禁、无授权入口。
> - **修复**：SeatPage 识别 HTTP 500 → `seatAuthExpired` + 门禁 UI（文案对齐 SeatAuthGate.kt）+「授权座位系统」按钮 + 进行态。`authorizeSeat()` 先只读 silentRenewJwt（不发短信），失败跳 LoginPage 请本人重登。红线：授权只用户点击触发，自动路径只 cookie 续期（`test-seatauthgate` 12 断言锁死，故意拆红验过）。`test-seattree` 栅栏修正为方法体内比对（避免 authorizeSeat 新增调用造成假红）。
> - 全量 **85/85 套件 3876 断言绿** + assembleHap BUILD SUCCESSFUL，versionCode 34。**真机验**：门禁 UI（不再显示看不懂的 500）+ 按钮跳登录页均通过（a34-gate/a34-authorize.jpeg）；守卫故意拆红有效。
> - **最终验证需用户本人**：登录页输密码重登 → 新 seatlib 会话 → 再进座位页。若重登仍 500 ⇒ 服务端侧问题，非 App 可修。

> **2026-11-21 下午 alpha.33 真机验证（nv14Pro，versionCode 33 确认）**：
> - ✅ **我页账号区/帖子大超预期通过**：`/user/info/0` 真机契约成立——昵称 `BIT101-1b1da3de`+身份「普通用户」+签名+`UID：9597`+`2024-11-12加入` 全加载；「我的帖子」显示真态「还没有发帖」；校园网真数据 ¥20.01。
> - ✅ **课表默认态渲染通过**：左竖条+无整圈边框（边框默认关）+网格线可见（分隔线默认开）+今日列高亮⇒开关默认值读取生效。
> - ✅ **座位 A′ 落盘判据通过**：prefs 实测 `seatlib_cookies_v1` 1 条 `PHPSESSID`（32位 seatlib 域），`school_cookies_v1` 仍 10 条无 seatlib（不串罐守卫成立）。
> - ❌ **座位 A′ 行为判据失败**：点「5层中厅」仍 `响应解析失败（HTTP 500）`，但无「登录已失效」⇒静默续期路径已走通、服务端仍不认旧 phpCAS 会话。命中根因报告反证分支 ⇒ 转方案 B：需用户**本人重新登录**产生新 PHPSESSID 再验；若重登仍 500 则服务端侧问题，非 App 可修。
> - ❌ **课表开关切换交互未点验**：设置页齿轮三次点击坐标均未进（Image 单独 onClick hitTest 失效，alpha.28 也踩过）；默认值渲染已真机确认，切换生效靠单测+栅栏。
> - 证据 `evidence/device-alpha28/RESULT.md` + a33-me/schedule/seat-status.jpeg；含 cookie 值的 prefs 未入库。commit `f2be50a`。

> **2026-11-21 凌晨 alpha.33 第三批（用户拍板：批3 我页视觉 + 座位500方案A）**：
> - **我页账号区**：新增 `/user/info/0` 解析（CommunityUserLogic 49 断言）+ CommunityUserService 三态；补昵称/身份称号/签名/粉丝关注/UID/注册时间/认证勾，头像 72→78dp。**取不到一律隐藏不编造**；社区登录态（fake-cookie）独立于学校登录态，两套分别判断。
> - **我页我的帖子**：`CommunityService.listMyPosts`（`GET /posters?mode=search&uid=0&page=0`，对齐 Android `getPostersOfUserByUid`）；5 条摘要 + 0.5dp 分隔线 + Web 壳详情；三态文案（未登录/失败/空）如实区分。
> - **课表显示开关**：ScheduleDisplayLogic 7 开关默认值严格对齐 Android SettingDataStore（周末 true/边框 false/分隔线 true/当前时间 true/考试 true）；设置页「课表显示」组加边框+分隔线两个 Checkbox **真生效**，SchedulePage onWake 重读。⚠️ 周末列隐藏/当前时间线/考试信息**未接**（涉网格结构，不做假开关）。
> - **座位 500 方案 A′（用户拍板 A）**：采用**独立 key `seatlib_cookies_v1`** 而非并入 school_cookies_v1——登录步骤8/短信c5在原 `snapshotAndSave` 之后追加从 JAR_CAS 罐筛 seatlib 域 cookie 落盘；`silentRenewJwt` 恢复 school cookies 后再恢复 seatlib cookies；`logoutAll` 清空独立 key。**不串罐**：test-sso「只下沉 sso 域」/test-seat500rc「school_cookies_v1 无 seatlib」语义不破，源码栅栏锁死（test-seat500a 31 断言）。
> - 全量 **84/84 套件 3864 断言绿** + assembleHap BUILD SUCCESSFUL（5m51s，编译机负载高），versionCode 33，commit `d20ca2d` 已推 main。**未真机验**（设备未连）：社区两接口真机契约、座位续期生效判据（重登后 seatlib_cookies_v1 有 seatlib 域 + 座位页不再恒 500）全未上机。

> **2026-11-19 晚 alpha.32 第二轮 6 项诉求（versionCode 32，真机 nv14Pro 已验）**：
> - **地图轻微缩放变灰修复**：`rawfile/map.html` 引入 `tilePx=TILE*2^(zoom-z)`，统一可见瓦片范围与绘制尺寸（原浮点 zoom 与整数瓦片层级坐标不一致⇒缩放后取错瓦片变灰）；默认 mapScale 2→1、切校区沿用当前倍率。真机：默认显示完整良乡校区+周边道路+地铁线，瓦片全加载无灰。
> - **课程详情面板关闭**：`SchedulePage` 空格子 onClick 收起 + `onWake` 入口切任意页清 selected。真机验过点空白收起、切「图」再切回详情已自动关。
> - **课表/话廊版式**：课程卡左侧 4vp ink 竖条（对齐原版 `CourseScheduleItem.stripeColor`，去掉整圈 secondary 边框）；话廊帖子卡分隔线。
> - **我页文案对齐**：一卡通/校园网空态原文、校园网字号 15→20、双卡第三行「点开详情」、消息图标文案、自习卡文案。
> - **沉浸式顶部**：`EntryAbility` setWindowLayoutFullScreen(true)+透明状态栏+topInset 写 AppStorage；`Index` 外壳 padding(topInset)+expandSafeArea。真机：状态栏透明、背景延续顶部、5 页签未被前摄遮挡。
> - **统一登录一次全通**：`LoginPage` 成功分支用同一学号密码 best-effort 调 `CommunityAuthService.login` 换 fake-cookie（社区免二次登录）；短信分支仅 opt-in 凭据存在时补连；失败只提示不阻塞。正路径需用户本人输密码⇒未代验。
> - 全量 81/81 套件 3762 断言绿 + assembleHap BUILD SUCCESSFUL；证据 `evidence/device-alpha28/` RESULT.md + a32-*.jpeg。**未验**：统一登录正路径（需本人密码）、座位静默续期（500 根因需拍板方案）、地图连续缩放手势。

> **2026-11-19 下午 alpha.29→31 真机验证第一批 + 修地图浮层 bug（设备 4CY9K25614019980）**：
> - **装机**：alpha.28/29/30/31 逐版装机，`bm dump` 确认 versionCode（hdc 通道极不稳，多次需 kill 重置；钉钉反复抢前台）。**未卸载**，用户会话数据保留。
> - **真机验证通过 6 项**：①首屏课表 5 页签+6 底栏+深色 Brand 正确（会话过期诚实显示缓存不伪造）②「图」瓦片真实加载+乡/村/珠/嘉 5 钮+切换提示 ③「网」#FF9A57 状态栏+BIT101 站点头部加载（主体空白=后端现状）④话廊四流「关注/推荐/最新/最热」+默认推荐+真实帖 ⑤「我」页成绩入口（4 图标）⑥地图 ODbL 署名右下+提示条底部（bug 修复后）。证据 `evidence/device-alpha28/`（RESULT.md + 截图）。
> - **真机发现并修复的 bug**：地图浮层（署名/提示条）因 Stack 默认 TopStart 贴在左上角。提示条用 position+markAnchor 锚底部；署名改用 `rawfile/map.html` CSS absolute 定位（ArkUI 层 vp 换算在不同屏宽反复飘），alpha.31 复验通过。
> - **未验（如实）**：浅色态 Brand 配色（设备深色模式，设置页齿轮坐标在 hdc 坐标漂移+钉钉抢焦点下反复点不进）；地图缩放滑杆交互；村/珠/嘉校区切换（只验了默认乡）。
> - hdc 踩坑固化：Windows hdc 不认 `/f/`、`F:/` 绝对路径会拼到 cwd ⇒ cd 到目录用相对文件名；kill 后通道重建 ~3-4s；连续命令竞争通道 ⇒ 每动作独立脚本+探活+sleep。详见 `evidence/device-alpha28/RESULT.md`。

> **2026-11-19 版本 `1.0.0-alpha.28`（versionCode 28）— 按 Android 全面对齐第一批（用户拍板「一切以 BIT101-S 为准，UI/外观/配色/功能，肉眼无区别」）**：
> - **默认配色 warm → brand**：对齐 BIT101-S 1.12.0 `SettingDataStore.SETTING_APP_PALETTE="brand"`（此前鸿蒙全仓默认 warm，与用户手机主 App 首屏色系不符）。改 40 个文件首帧初值 + `GridTokens.DEFAULT_PALETTE` + `ThemeStore` + `FormExtension` + `ScheduleTint` 默认参数 + 测试断言。守卫 `test-gridtokens`/`test-scheduletint` 故意拆红验证（改回 warm 立刻 12 条红，恢复全绿）。
> - **「图」Tab 接自有瓦片地图**：新建 `MapPage.ets`（原生壳 + WebView 内联瓦片引擎 `rawfile/map.html`）+ `corelogic/MapTileMath.ts`（坐标换算，34 断言 `test-maptile`）。瓦片源 `map.bit101.flwfdd.xyz/tile/{z}/{col}/{row}.png` 与 Android 同源；ODbL 署名常驻；4 校区按钮 + 缩放滑杆 + ODbL 署名走 gridTokens。**未真机验**（本轮无设备）。
> - **「网」Tab 恢复 WebView**：新建 `WorldWebPage.ets`（`https://bit101.cn` + 顶部 #FF9A57 + onPageBegin 注入 theme_mode/fake_cookie 到 localStorage.store，对齐 Android WebScreen）。社区后端当前不可用，首页可能空白属服务端现状，如实呈现不伪造。
> - **低风险文案/结构对齐**：话廊四流顺序改「关注/推荐/最新/最热」+ 默认落推荐（Android initialPage=1）；我页顶栏补成绩入口（ic_school→ScorePage）；DDL 空态回 Android 原文；空教室空态补 QwQ+换行；动态空态补 UNAVAILABLE 第三态 +「打开延河课堂」按钮。
> - 验证：全量 **81/81 套件 3762 断言**（含新增 test-maptile），`assembleHap` BUILD SUCCESSFUL。**全部改动均未真机验证**（设备未连接，hdc/adb 无设备）——「肉眼无区别」需连真机逐页对照。
> - **明确未做（需单独排期，本轮不草率替换）**：设置页入口卡 + 二级子页结构（**Android 实际 8 卡 / 鸿蒙 10-12 卡我方方案，现为单页 13 组**；MIGRATION-BASELINE §9.3「有意取舍」原意保留）；座位抢座任务模式/日期选择；我页帖子列表；课表显示开关（周末/边框/时间线）；话廊设置子页。这些涉及数据层或大规模结构搬迁，需真机对照后再定。

> **2026-11-19 凌晨 座位接口 HTTP 500 根因定位（只读取证，不改核心登录）**：此前只知道"座位要独立登录、静默续期失败"，这次查清**为什么必然失败**。证据链：①真机 `school_cookies_v1` 10 条 cookie 全是 `sso.bit.edu.cn`/`jxzxehall*.bit.edu.cn` 域，**无 `seatlib.bit.edu.cn` 域**；②`silentRenewJwt`（CasLoginService.ts:416）把这些 cookie 恢复到 JAR_CAS 后直接打 seatlib `/api/cas/user`，跨域带不上 cookie ⇒ 换不到 token；③根子在登录步骤8 `snapshotAndSave(repo)` 抓的是 **JAR_LOGIN** repo，而 seatlib 域 phpCAS cookie 是 `followForCasCode(sessionC)` 在 **JAR_CAS** 罐种下的，从未落盘（`isSsoDomain` 设计上就排除 seatlib）。Android 原版用座位专用 `seatLoginStatus.token` + seatlib 域会话。报告 `evidence/seat-500-rootcause-20261119.md`，守卫 `test-seat500rc`（11 条，故意拆红验过）。**本轮不改核心登录**（test-sso 锁"只下沉 sso 域不串罐"，且设备 hilog 抓不到无法验效，避免假通过）。下一步选项 A 补 seatlib cookie 持久化 / B 加座位专用登录入口 / C 维持诚实报错——当前 C，待拍板。

> **2026-11-19 凌晨 真机走查"写了未验"页面（借活会话，全部渲染正常、无伪造）**：
> - **话廊**：已登录态，真实帖子列表加载（多条真实帖），发帖按钮 + 每条「♥赞/评/举报」按钮渲染正常；写操作正路径未点（会真发到社区，agent 不代发）。
> - **成绩页**（设置→成绩查询）：学号/密码输入、记住勾选、查询按钮、隐私说明、未查询提示均在；取数正路径需用户本人输密码（且已知成绩接口对该账号返 `[]`），未验；口径弹窗/CSV 在查询结果页，无数据未触发。
> - **教学安排调整**：真实数据 29 条（10/1~10/8 放假、10/10 补周四课），分类标签（补课/放假）正常——此前"真机未验"现补验。
> - **诊断信息**：版本 alpha.27、设备 nova 14 Pro/OpenHarmony-7.0.0.111、登录态已登录、学号脱敏 `112*****55`（不含密码/cookie/JWT/手机号）、缓存 3 项 11KB——补验。
> - **存储与清理**：课表缓存 5.2KB + 教学调整缓存 5.8KB，边界说明清晰（登录/主题/皮肤/学期/成绩基线不在范围），默认 0 选中（未点清理，避免副作用）——补验。
> - **通知**：全部分组 chip（全部/上课/作业/座位签到/考试/教学调整）+ 分组切换真生效（切「作业」高亮且空态文案随之变化）——补验；无通知数据，清空/已读未触发。
> - 未逐项验：Web 壳入口组、卡片有数据态（课程卡此前已验）。本轮只读走查，未改代码。

> **2026-11-18 深夜 版本 `1.0.0-alpha.27`（versionCode 27）— 话廊写操作（#155）落地**：用户要继续做。查 Android 契约后按"可证伪、不猜字段"实现：
> - `CommunityWriteLogic` 纯逻辑：obj 构造（`poster{id}`/`comment{id}`）、四类请求体、评论/举报/发帖校验、点赞/发帖响应解析、HTTP 三态分类；`CommunityWriteService` 薄封装（发帖/点赞/评论/举报），传输走 `CommunityAuthService.postWithAuth`（带 fake-cookie + 401 静默刷新一次重放）。
> - **发帖契约**：Android `PostEditViewModel.post` 默认值 `claimId=0 / plugins="[]" / 无图`，确认纯文字帖可发——鸿蒙按此发纯文字帖，图片上传与 H5 富文本不做（不是缺口，是 H5 专属）。**举报类型**调 `GET /manage/report_types` 动态取（假票据返回空 ⇒ 拿不到就禁用举报，不猜 typeId）。
> - ⚠️ **对外副作用红线**：写服务每个方法只由用户主动点击触发；源码栅栏锁死 `aboutToAppear/onPageShow` 不自动调写服务；详情页点击与写操作按钮分区隔离防误触。
> - UI：登录后才显示「发帖」按钮 → 纯文字发帖面板；列表项独立「♥赞 / 评 / 举报」按钮（点赞显示服务端返回的操作后状态，不本地猜）；评论/举报弹层（用户填内容才发）。
> - 验证：新增 `test-communitywrite` 58 条 + `test-community` 补举报类型解析 8 条；全量 **79/79 套件 3717 断言**绿；`assembleHap` 成功，MD5 `F8D0B8F781C8E3105C797E20BD75D351`（versionCode 27，`bm dump` 确认装机 27）。**真机（00:05）**：设备已有社区票据（显示「已登录」），「发帖」按钮出现，帖子列表真实加载（多条真实帖渲染正常），每条下方「♡赞/评/举报」按钮渲染正常、无崩溃。**写操作正路径未验**——发帖/点赞/评论/举报真会发到社区、无法撤回，agent 绝不代点，需用户本人点击验证。

> **2026-11-18 深夜 版本 `1.0.0-alpha.26`（versionCode 26）— 话廊（#154 只读）落地 + 纠正「票据」误判**：用户问「票据到底是什么」，查 Android 原版 `DefaultLoginRepo.loginBIT101` **纠正此前判断**：fake-cookie **不是用户手工提供的票据**，而是 `POST /user/login {sid, md5(password)}` 返回的 `fakeCookie` 字段，App 自己就能换。我方只读探测确认：假票据 ⇒ `/posters` 401「请先登录awa」；假凭据 ⇒ `/user/login` 500「用户名或密码错误Orz」；TLS 系统根证书即可。**此前挂起 #154 等用户票据是错的，已纠正并实现**：
> - `CommunityAuthLogic` 纯逻辑（401 只静默刷新一次 + 结果分类）；`FakeCookieStore`（票据存偏好、只记长度不记内容）；`CommunityAuthService`（md5→login 换票据 + 用已 opt-in 的 AutoLoginCredential 静默续期 + 401 重放）；`CommunityLogic`（snake_case 列表解析/匿名隐藏/多词与搜索）；`CommunityService`（四流列表）；`CommunityPage`（四流 chip + 搜索 + 登录入口，密码用户本人在 App 输、明文不落盘）。
> - 「话」Tab 从占位换成真实 `CommunityPage`；`logoutAll` 清社区票据。新增 `test-communityauth` 20 条 + `test-community` 23 条。
> - **边界**：只做只读列表/搜索；发帖/点赞/评论/举报（#155）未做。真机登录正路径未验（需用户本人输密码换票据，agent 不碰明文）。社区是 H5，详情走 Web 壳不解析 plugins。
> - **验证**：全量 **78/78 套件 3651 断言**绿，`assembleHap` 成功；签名 HAP MD5 `AA2D56354B34DB93E50C4D65F460427D`（versionCode 26，`bm dump` 确认装机 26）。**真机（23:46）**：「话」Tab 已从占位换成真实页——标题/登录按钮/四流 chip/搜索框正常渲染，未登录态显示「社区会话已失效或尚未登录 / 点右上角登录，用学号密码换社区票据」，诚实降级无假数据。真机登录换票据正路径未验（需用户本人输密码）。

> **2026-11-18 晚 版本 `1.0.0-alpha.25`（versionCode 25）— 真机抓到并修复座位树解析 bug（M9-2）**：用户重新登录后进座位页，所有楼层都显示「该楼层暂无区域」。根因不是没数据——真机 fixture（`tools/fixtures/seat/tree-20261022.json`，35 节点）里 type 全是**字符串** `"0"/"1"`，而鸿蒙 `SeatTreeRaw.type?: number` + `parseSeatTree` 用 `item.type ?? 0` 不转换，`groupTree` 的 `k.type === 1` 严格相等把字符串 "1" 全判成非区域 ⇒ 楼层靠 parentId 正常显示、区域全空。Android 原版是 `intOrZero("type")`，移植漏了。修：新增 `intOrZero()` 统一 number/string→number，`parseSeatTree` 走它。新增 `test-seattree`（真机 fixture 驱动，含 type 字符串保真断言 + 故意拆红验证过守卫有效）。
> **真机复验（alpha.24，2026-11-18 23:00）**：点「五层」后区域栏正确显示「5层中厅」——这是当前服务端唯一返回的区域（我方机器只读拉 `/api/Seat/tree` 对照：当前树仅五层下有 1 区域，其余楼层 children=0，服务端数据本身如此，非 App 吞数据）；若没修 type 转换，这唯一区域也会被吞成「暂无区域」。**type 修复真机生效**。
> ⚠️ **装机版本坑（教训固化）**：首次装机时 app.json5 仍是 versionCode 23，`install -r` 被系统静默拒（提示 success 但 `bm dump` 仍 23），导致几轮"真机验证"其实跑的都是旧代码。必须**先提 versionCode 再构建**，`bm dump -n cn.bit101.next` 确认版本号才算装上。这次 `install -r`（不 uninstall）保住了用户数据（凭据/会话/JWT 全在）。
> **alpha.25 另修**：座位取数失败（死 JWT 返 500，与网络故障同码）时先走 `CasLoginService.silentRenewJwt()`（只读取证、无密码/无短信/无风控）换 JWT，成功才重试一次（`allowRenew` 防递归），否则如实报错——此前 `silentRenewJwt` 只在探针用过，没接正常取数路径。全量 **76/76 套件 3606 断言**绿，`assembleHap` 成功，签名 HAP MD5 `929B498835F647D4DDDC315619A5FD6C`（versionCode 25，`bm dump` 确认装机 25）。**真机验证（alpha.25，23:13）**：点「5层中厅」后座位接口仍 HTTP 500（CAS cookie 换不到新 JWT，与既有结论一致），页面如实显示「响应解析失败（HTTP 500）」+「登录已失效，请重新登录」，**未假通过**。结论：座位业务接口需用户走座位专用登录（当前 App 无独立座位登录入口，JWT 与主登录共用但服务端不认）——记为产品缺口，非本次可安全修复（500 与网络故障同码，不能据它自动重登撞风控）。

> **2026-11-18 版本 `1.0.0-alpha.24`（versionCode 24，代码完成；⚠️ 首次装机发现 versionCode 未提升导致 `install -r` 被系统拒、装的仍是 alpha.23 旧代码，已把 app.json5 提到 24 重编重装；M16-6 的 opt-in 勾选此前只在旧包上点过 = 未真正生效）**：M16-6 **会话失效自动重登（对齐 BIT101_S / Android `DefaultLoginRepo.checkLogin`）**——解决用户报「登过一次后某个页面又要重登」。
> 根因：子系统 cookie（lib/card/eclass）与 CAS 域 cookie 有效期不同；Android 存了密码在 `checkLogin()` 静默重登续上，鸿蒙此前不存密码 ⇒ CAS 总钥匙过期后露出「未登录」（课表因 jxzxehall 域会话还在而存活）。
> 实现：①`AutoLoginCredentialStore`（**默认不存**，登录页 opt-in 勾选后密码入系统密钥库 AssetStoreKit / `DEVICE_FIRST_UNLOCKED`，独立 alias 不碰成绩那份）；②`AutoReloginLogic` 纯逻辑（`MIN_RETRY_MS=10min` 闸门 + 连续失败 3 次冻结 8h + 短信/验证码一律 `need_user` 停手 + 密码错清凭据）；③`AutoReloginService`（进程级去重 + 落盘节流 + 只在取数**确认失效**后触发，不定时探测）；④接线图书馆/一卡通（失效→重登→重试一次，`allowRenew` 防递归），登出 `logoutAll` 清凭据+节流。新增 `test-autorelogin` 49 条，全量 **75/75 套件 3567 断言**，`assembleHap` 成功（签名 HAP MD5 `20F306C23D668FEAC8E96039C6D4A90A`，4.76 MB）。
> **真机验证边界（如实）**：新包已装机、App 正常启动、课表从缓存渲染、opt-in 开关代码就位；**自动重登正路径未验**——需用户本人在登录页勾选并输一次密码后才能触发，agent 不代输；短信二验路径同样未触发。本次装机（先 uninstall 再 install）后「我」页数据仍在：学号 2020241355、余额 ¥154.22、流量 254.4/300 GB、图书馆在借 0 本；16:24 复查确认，用户说明数据是其本人刚登录产生。uninstall 未清掉本机应用数据。

> 建立：2026-10-20 ｜ 更新：**2026-11-18**
> 文档索引 → [`README.md`](README.md)（本目录）｜项目说明与截图 → [`../README.md`](../README.md)
>
> **当前状态（2026-10-31）**：M0/M1 ✅ ｜ M2 课表 **10/10 ✅**（M2-8 覆盖层已真机验）｜ M3 空教室/自习 5/5 ✅ ｜
> M4 DDL/动态 5/5 ✅（作业来源设置已做）｜ M5 班车 ✅、一卡通/校园网/图书馆代码完待真机 ｜ M6 设置 5/5 ✅ ｜
> M7 提醒（逻辑 + 设置页 + 通知列表）+ **出分取数管道**已建 ｜ M8 卡片 4×4 **真机已验**（点击深链 / 定时刷新已接，待真机验）｜
> M9 座位逻辑层全完 + UI 已建（提交需有效会话，未验）｜ M10 **成绩页 / 版本说明 / 网页服务**代码完成；**校园地图改设计为「楼栋索引」已实现** ｜
> **M11 新增（2026-10-28）**：全局搜索 / 通知分组与未读 / 通知点击深链 / 存储与清理 / 诊断页 / 无障碍（部分）。
> **M12 新增（2026-10-28 第二轮「只改代码」）**：课表左右滑动切周 / 通知免打扰时段 / 排期提醒点击深链（补齐 M11-3 遗留）/
> 无障碍文案统一层 + 成绩·考试·我页接入 / DDL 排序切换（按截止 · 按课程）/ 台账两处过期状态纠偏（课表离线缓存、卡片时间列）。
> 本轮新增 4 个纯逻辑模块（`WeekNav` / `QuietHoursLogic` / `A11yText` / `DdlSortLogic`）+ 2 个数据层（`QuietHoursStore` 等），
> **全部真机零验证**（用户明确要求先只改代码，后面统一 debug）。
> **UI 迁移 #81~#91 ✅**；2026-10-28 补齐 **DDL 三颗 FAB**（＋ 新增 / 学士帽 / ⚙）与**空教室回到顶部 + 下拉刷新**，
> 学期列表改为**近 3 学年 + 折叠旧学期**。全量单测 **74 套件 3528 断言绿**（2026-11-18，含 M14-A / M15-B3 / M16）；版本见下方版本行。
> **2026-11-18 版本 `1.0.0-alpha.23`**（versionCode 23）：剩余功能第一批（不依赖社区票据）——①#150 退出清空收拢到 `SessionStore.logoutAll()` 单一入口（7 处 clear 全收拢，课表缓存保留，`test-logout` 19 条栅栏）；②#158 版本检查：`UpdateCheckLogic` 纯逻辑 + `VersionCheckService`（只读 GET `/version`，坏数据不谎报、结果不含 APK url、无下载安装）+ AboutPage「检查更新」按钮，`test-updatecheck` 31 条；③#156 地图：`CampusCenters` 4 校区中心点（珠海/嘉兴经纬度来自 Android 可查证 WGS-84），无建筑索引校区诚实提示 + 系统地图定位，不编造建筑，`test-campuscenter` 20 条；④#157 一卡通页加流水边界说明（i北理查看，不伪造）。座位监控接口经核对：`confirmReservation` 2 参 / `getMyReservations` 空数组均为有意设计（监控流程用不到），非 bug，不制造改动。全量 **74/74 套件 3528 断言**，`assembleHap` 成功。真机验：地图切珠海校区显示「0 栋 + 暂无可信建筑坐标 + 系统地图定位按钮」（`a23-zhuhai.json`）；版本检查初版遇服务端 `/version` 回 **308** 重定向到 `/version/`，而 session `autoRedirect=false` 不跟 ⇒ 误显示「已是最新」（假通过）——已修：URL 带尾斜杠 + UpdateDecision 加 `checked` 字段区分「检查失败」与「确实最新」，拆红验证 URL 栅栏。真机复验修复版：`VersionCheck level=none remote=1.4.6`（拿到服务端真实数据、checked=true，非假通过）；因服务端是 Android 版公告、鸿蒙 versionCode 不同量纲，文案改为「检查完成，服务端公告针对 Android 版，鸿蒙更新请到应用市场」，不谎报鸿蒙最新。证据 `device-a23-round1-evidence.txt` / `a23f-updatecheck.json`。最终包 MD5 `5AB2B77DE2E226061DEB19E82A16995E`。**未验**：嘉兴校区 UI、退出清空真机（不重复要求用户登出）。CI run `44261718764` success。话廊 #154/#155 待用户提供社区票据后做。CI 见下方。
> **2026-11-18 版本 `1.0.0-alpha.22`**（versionCode 22）：M16-7 Mifare Classic 全扇区**只读** dump——NFC 页加「Classic dump」模式，用默认密钥 `FFFFFFFFFFFF` KeyA 逐扇区认证 + `readSingleBlock` 逐块读（卡上报真实扇区/块数，兼容 1K/4K）。新增 `ClassicScanLogic` + `test-classic` 20 条；全量 **71/71 套件 3438 断言**，`assembleHap` 成功（正式包 MD5 `8435C1696EDB94AF73EC3386F4C2AB8E`）。**真机已验**：80 条流水（16 扇区 × 5）、`classic scan done lines=80`、块0=制造商块 `12 34 56 FA 89 28 04 00 90 10 15 01 00 00 00 00`、块1 全零，与 Android 基线 §2 逐字节一致，已并入 `NFC-CARD-REGIONS.md` §2。**红线**：只用唯一默认密钥，认证失败跳过不换密钥（=不破密钥）；只读块，不写块、不写 NDEF（会重写扇区尾块无法恢复）。源码/接线栅栏拆红验证：写块调用、第二密钥均红。取证版曾加 CLASSICDUMP 逐条打印，提交前已移除重编为正式版。CI run `44252994249` success。
> **2026-11-18 版本 `1.0.0-alpha.21`**（versionCode 21）：M16-6 深度只读 dump——NFC 页加「深度 dump」模式，扫 MF 下 FID `0000~00FF` + 目录 `0010` 下钻（SFI 1~30 + FID `0000~0020`），命中文件逐段读到 `6B00`，`6981` 改读记录，`6982` 认证门记录后跳过。新增 `DeepScanLogic` + `test-deepscan` 21 条；全量 **70/70 套件 3431 断言**，`assembleHap` 成功（正式包 MD5 `15861F9FCFB6A54201E297D0AB547E3D`）。**真机已验**：365 条流水、零掉卡、约 6 秒跑完；认证门按红线跳过。逐字节 dump 归档 `device-a21-full-dump.txt`（20 行非零数据），已并入 `NFC-CARD-REGIONS.md` §3.5。**只读**：不认证、不破密钥、不猜门后内容。取证时用临时版（带 DEEPDUMP 日志打印，MD5 `C4DC98C2…`）导出流水，提交前已移除打印重编为正式版。CI run `44250103928` success。
> **2026-11-18 版本 `1.0.0-alpha.20`**（versionCode 20）：M16-5 认证门（6982）**只读研究**——NFC 页加「研究 6982 认证门」模式，跑 7 步只读探测（SELECT/READ/GET CHALLENGE，无 EXTERNAL AUTHENTICATE 82），判定锁的类型。新增 `AuthGateLogic` + `test-authgate` 26 条；全量 **69/69 套件 3406 断言**，`assembleHap` 成功（MD5 `51B7CCB6C46B973B88E0C075FBBBC243`）。**真机已验**：`SELECT 0004`(目录内)=9000、`READ`=6982、`GET CHALLENGE`=9000+8 字节随机数 ⇒ 判定为**质询-应答型门**（非权限位）。报告 `harmony/evidence/m14-alerts-20261116/AUTH-GATE-REPORT.md`。**不破密钥、不猜门后内容**。CI run `44246385723` success。
> **2026-11-18 版本 `1.0.0-alpha.19`**（versionCode 19）：M16-3 NFC APDU 快速读——移植 BIT101-seat 的 CardProbeLogic/StudentIdScan/BcdScan/CardIdentityLogic 纯逻辑，注入式 runner 跑 quickScan(0001~001F)，逐条过 isReadOnly 闸门，处理 6Cxx/61xx/6981；页面显示姓名/学号（核对与疑似分开）/疑似日期/卡号候选。新增 test-cardprobe 61 + test-cardid 44 + test-proberunner 25 + test-nfcwire 17 条，全量 **68/68 套件 3373 断言**，`assembleHap` 成功（签名包 MD5 `1456CE888EDA5BA381894618A24675D4`），CI run `44241620338` success。**真机已验（2026-11-18 13:08–13:10，4CY9K25614019980）**：贴卡 `probe done steps=50`，读出姓名「张小明」、学号（未填时标「疑似 2020241355」/填 2020241355 后标「已核对」）、卡上日期 `2028-08-30` 与 `2026-03-22 11:08:43`、卡号候选 `305420026`，深色渲染清晰无乱码。**GBK 解码器真机可用、IsoDep transmit 真机行为、学号分段匹配真机生效**——与 BIT101-seat 真卡实测完全吻合。证据 `device-63/64/67/69-a19-*`、`device-a19-probe-hilog.txt`。**已知小瑕疵**：填学号后软键盘不会自动收起，会挡住结果区（需按返回/完成收键盘），不影响数据。
> **2026-11-18 版本 `1.0.0-alpha.18`**（versionCode 18）：修真机发现的 NFC 两处瑕疵——①扫到卡后状态由「正在等卡」切到「已读到卡」；②重新读卡时清空上一次 UID/technology，避免「正在等卡」却显示旧值。`test-nfc` 42 条（新增绑定/清空两条栅栏，各故意拆红 1 条验证后恢复），全量 **64/64 套件 3226 断言**，`assembleHap` 成功（签名包 MD5 `F354134C6EE386FB37744FECA280816D`），CI run `44236348543` success。**两处修复均真机复验通过**（`device-55/56/57-v18-*`、`device-59/60/61-v18f-*`）。
> **2026-11-18 真机补验（4CY9K25614019980，深色模式，alpha.17 装机）**：NFC 诊断页三态检测显示「NFC 可用」、只读标签、深色渲染正常；点「开始读卡」日志 `NfcService reader started`（readerMode 真机注册成功，非仅编译过）；贴卡读出 UID `12 34 56 FA`、technology `IsoDep / NfcA / NfcA / MifareClassic / NdefFormatable`、`ndef=0`（该卡无 NDEF 内容，属正常），页面正确识别「CPU 卡（可 APDU）」+「Mifare Classic」两个能力标签，无 ForEach 撞键/错误页；「停止读卡」后按钮复原。**未验**：NDEF 贴纸的文本读取（当前卡无 NDEF 内容）、APDU 读学号（#152 未做）。**已知瑕疵**：扫到卡后顶部状态文案仍停留「正在等卡」，未切到「已读到卡」，不影响数据正确性。证据 `harmony/evidence/m14-alerts-20261116/device-49-v17-nfc*.png` / `device-51-v17-nfc-scan*` / `device-v17-sso-nfc-hilog.txt`。
> **2026-11-18 真机补验 SSO（同上设备）**：日志 `SsoCookieBroker seed jar=bit_lib / bit_card count=4` ⇒ 下沉确实执行；一卡通 CAS 会话失效时 `finalUrl=sso.bit.edu.cn/cas/login loggedIn=false`，页面明确「未登录 + 去一卡通登录」，未把失败伪装成余额 0；图书馆独立会话有效，`lib fetch ok ... n=0`、`lib page refresh cur=ok his=ok`，在借 0 本/历史 1 本。证据 `device-v17-sso-nfc-hilog.txt`。
> **2026-11-18 真机补验 SSO 成功路径（14:50–14:54，alpha.22，用户本人重新登录）**：用户在**一卡通专用登录页（CardLoginPage）**输入凭据登录后——①一卡通会话由 `loggedIn=false` 变 `loggedIn=true`（`finalUrl=dkykt.info.bit.edu.cn/home/openHomePage?openid=...`），页面显示余额 `¥154.22`、姓名/学号/有效期，且与 NFC 卡读到的有效期 `2028-08-30` 吻合；②`seed jar=bit_lib count=4` 把 CAS cookie 下沉到图书馆罐，进图书馆页 `lib fetch ok appId=1697337 ... n=1`（历史 1 本）+ `appId=1715437 ... n=0`（在借 0 本）、`lib page refresh cur=ok his=ok`，**未要求单独登录**；③`aa force-stop` 真杀进程后重启（新 PID 61750），教务 `SchoolService open ... final=200 restored=10`、一卡通 `loggedIn=true`、图书馆 `lib fetch ok` 全部从持久化恢复，**未 302 到 CAS**。证据 `device-sso-success-hilog.txt` + `after-login-page.json` / `lib-after-login2.json` / `me-after-reboot.json`。**验证边界（如实）**：登录走的是一卡通专用页，不是 CAS 主登录页 LoginPage；图书馆本来就有独立会话，故「图书馆活了」不能 100% 归功于本次下沉（要彻底证伪需先清 bit_lib 罐再验，但会要求用户二次登录，未做）。**短信二验路径仍未触发**（风控未触发，无法验）。

> **2026-11-17 版本 `1.0.0-alpha.17`**（versionCode 17，**编译通过 + 2026-11-18 装机真机已验**）：M16-2 NFC 只读诊断——设置页新增「NFC 校园卡」，读 UID / technology / NDEF；`@kit.ConnectivityKit` 三态检测与前台 readerMode；页面明确不写卡、不模拟刷卡、不接支付/闸机。全量 **64/64 套件 3224 断言**，`assembleHap` 成功（签名包 MD5 `3D7083DF4A31E808A76EBA7580843F8C`）；GitHub CI run `43924442997` success。**真机未验**：设备仍未连接；需验目标机型下发哪些 technology、贴卡是否出 UID/NDEF。
> **2026-11-17 版本 `1.0.0-alpha.16`**（versionCode 16，**编译通过 + 2026-11-18 装机真机验到降级路径**）：M16-1 统一登录——CAS 会话下沉到图书馆/一卡通罐；图书馆无会话时走 `LOGIN_URL` 静默 CAS 引导；短信登录改为先建教务会话再落盘。全量 **63/63 套件 3182 断言**，`assembleHap` 成功（签名包 MD5 `DD62D035EB66C6328AC9365131C8277E`）。真机已验：`SsoCookieBroker seed jar=bit_lib/bit_card count=4` 下沉执行；CAS 失效时一卡通明确「未登录」、不误判余额 0。**成功路径未验**：账号 CAS cookie 已过期，待重新登录后验「登录一次后两页不再要求单独登录」、短信登录重启课表不 302。
> **2026-11-17 版本 `1.0.0-alpha.15`**（versionCode 15，**debug 已装机，深色通知页真机已验**）：修复 alpha.14 真机发现的 `ForEach` 撞键——通知页记录改为新→旧排序 + 按 key 去重 + 分组 key 带起始下标。全量 **62/62 套件 3157 断言**，`assembleHap` 成功（签名包 MD5 `AA44035CA6D0941F008E597BD6F5602E`）。真机深色模式确认：通知页正常渲染，分组「本周早些时候 → 昨天」、列表新→旧，日志无 `Duplicated index`；GitHub CI run `43916283109` success。**B3 已读标记路径未触发**：当前通知记录全是未发/无 `firedMillis`，`markKeys` 无键可标；未读清零/再进不复活仍只有单测覆盖。
> **2026-11-17 版本 `1.0.0-alpha.14`**（versionCode 14，**debug 已装机，B3 通知页真机未验**）：M15-B3 通知已读快照（见 §4 M15）。全量 **62/62 套件 3151 断言**，`assembleHap` 成功（签名包 MD5 `C3D968D22A1BE8C278FAF9CBF80A5247`）；新增 `test-notifyread` 40 条，栅栏「只标记已发键」故意拆红验证（2 条红，恢复后绿）；GitHub CI run `43914671925` success。**未验**：通知页进入后未读清零/再进不复活、旧时间戳迁移在真机上的实际表现（装机后设备前台被切到其它应用，未继续抓屏）。
> **2026-11-17 版本 `1.0.0-alpha.13`**（versionCode 13，**debug 已装机真机点验**）：M14-A 接通校园网费/流量与图书馆借阅到期即时通知（见 §4 M14）。全量 **61/61 套件 3110 断言**，`assembleHap` 成功（签名包 MD5 `53807B1392373F14CC698C27E1A7D94C`），GitHub CI run `43880757297` / `43880941087` 均 success。证据 `harmony/evidence/m14-alerts-20261116/`。新增栅栏经「故意传 null 拆红」验证（3 条红，恢复后绿）。
> **真机已验（2026-11-17 00:37–00:56，4CY9K25614019980）**：①提醒设置页两项新开关显示/默认开、点关→「关」、退出重进保留、恢复开，状态行是「即时提醒设置已保存（不影响已经排好的上课 / 考试提醒）」而不是「已重排 N 条」；②校园网详情页真机打开（235.2 GB / ¥20.01），日志 `ServiceAlertRunner net published=0 flow=none` ⇒ 接线确实执行且未误发；③图书馆页先验 `loggedOut` 守卫（runner 未触发），用户登录后复验 `cur=ok his=ok`、在借 0 本，日志 `lib alert ran=false published=0 reason=没有临期或逾期记录` ⇒ 成功取数路径与“无提醒对象不发”都正确。
> **仍未验**：真实阈值触发（余额 <10 / 流量 270·300）、通知实际弹出与点击落点、借阅有临期/逾期记录时的提醒、跨计费周期复位。设备当前无校园网超额数据、图书馆在借 0 本，无法证伪。
> **2026-11-16 版本 `1.0.0-alpha.12`**（versionCode 12，debug 已装机真机点验）：M13 安全/时序审查修复（见 §4 M13）。真机确认：搜索定位课程（周12→周4，四次迭代才修对）、我页登录态、探针 URL 去 query（`onPageEnd url=.../cas/login` 不再带 `service=`）。未验：未读徽标（本机无未读数据）、cookie 值分支（设备 R1 不通过触发不到，纯函数 23 断言已覆盖）、座位监控订阅泄漏。
> **2026-11-01 起版本 `1.0.0-alpha.11`**（versionCode 11）：卡片页签/配额/教学调整三修 + 课表刷新 + 我页登录态 +
> 无障碍扫尾；release 包 MD5 `C93BBF4BC34E8C689D50CAD8B3310B6C`，tag `h-v1.0.0-alpha.11`。
> **2026-10-30 复核**：main `ae2ee06` 与 tag `h-v1.0.0-alpha.10` 均已推远端，工作区干净。本机 Node 24 下
> `test-timetable` 曾因末尾 `process.exit()` 在退出瞬间触发 libuv 断言（`src\win\async.c:76`，28 条断言全过但退出码 127）
> 被记成假红；已改 `process.exitCode`，复跑 58/58、3017 断言、exit 0。§9 统计表按 §4 行首标记重算。
> **CI 自 2026-10-26 起连续红 20+ 次的根因（2026-10-30 定位）**：`test-uiconventions` 在 Ubuntu 报「违规 1 处」、
> 本机却绿 —— 本机 14 个 `.ets` 是 CRLF 工作副本（入库是 LF），扫描器按 `'\n'` 切后行尾残留 `\r`，`\{$` 匹配不上，
> **悄悄漏扫这些文件里的 `Scroll()`**。改成 `/\r?\n/` 后本机立刻复现出真 bug：`SeatMonitorPage.ets:345` 的 `Scroll`
> 有 `layoutWeight(1)` 缺 `.align(Alignment.Top)`（内容不足一屏会垂直居中）。已补 align；扫描器同时覆盖
> `Scroll(this.scroller)` 带参形态（覆盖 28→29 处），并做了「拆掉 align 看红」的负向对照。CI 注解 grep 补上明细行前缀。
> 修复提交 `050843e` 已推，CI `unit` 恢复绿（2026-10-30 08:14Z，之前最后一次绿是 2026-10-26 `82d2525`）；
> 本地 58/58、3017 断言、exit 0，debug HAP 编译成功。**教训**：栅栏读源码别按 `'\n'` 切，Windows 工作副本
> 可能是 CRLF（入库 LF）⇒ 本地绿、CI 红；本机绿不能替代跨平台复核。
> 证据：`harmony/evidence/ci-2026-10-30/`（单测日志 58/3017、构建日志、check-run JSON）。
> **2026-10-30 真机验证**（nova 14 Pro，USB `4CY9K25614019980`，装 16:12 debug 包）：`SeatMonitorPage` 顶对齐修复已验 ——
> `还没有监控任务` bounds 修复前 `[40,1604][1184,1655]` → 修复后 `[40,680][1184,731]`（状态条 bottom=459，贴顶）。
> 同机对照官方 `cn.bit101.android` 1.4.6 记录差异（待决策）：① 课表卡片文字截断（我方 `计算机系…`，官方同宽度列完整显示
> `计算机系统导论`）— 建议修；② 空教室开学日未知时标题仍显示「第 1 周 · 周一」（实际第 9 周 周5）— 建议修；
> ③ 座位预约「区域 / 座位状态」空标题 — 建议修；④ 「我」页顶部图标无可访问名 — 建议补。**未验**：成绩全链路 / 出分提醒 /
> 座位真实预约（教务 cookie 过期，显示缓存）。证据：`harmony/evidence/device-2026-10-30/`。
> **修复轮（2026-10-30 17:2x~21:0x）**：① 课表课名 12fp→10fp、span≥2 给 3 行（1 节块 1 行）——`计算机系统导论`
> 2 节块与官方同为 3 行，真机视觉 + dump（文本节点 120px vs 官方 125px）双验；② 空教室 `weekKnown=false` 标题改
> 「周次未知 · 周五 · 2026-10-30」✅ 已验；③ 座位预约未选楼层不渲染「区域」、未选区域不渲染「座位状态」✅ 已验；
> ④ 「我」页三图标补 `accessibilityText`（dumpLayout 不暴露该属性，读屏待实测）。单测 58/58 套件 3017 断言 exit 0，
> debug HAP 构建成功。⚠️ dump 的 `text` 永远是全文，判省略号要看节点高度/行数。
> **2026-10-31 第二轮（用户报「我页总是未登录」+ 同意收口课表观感）**：①「我」页恒未登录的根因是
> 壳内子组件收不到 `onPageShow`（那是 @Entry 页级钩子）⇒ `MePage.refresh()` 从未执行，
> 界面停在默认值；22:44 已登录、22:46 仍显示未登录即为此。改为 `aboutToAppear` + `@Prop @Watch active/epoch`
> （`Index.onPageShow` 自增 epoch 传下来），22:50 真机显示学号 `2020241355` + 校园网 `336.6 GB / 300.0 GB`，
> hilog `me refresh done loggedIn=true`。② 课表对齐官方 1.4.6：课块改**统一容器色**（原版只有
> 课程/考试/自定义三档，normal 恒 `secondaryContainer`，不按课名换色）、细边 `secondary@0.25` + 12 圆角；
> `CELL_H` 46→43 让 13 节一屏（修复前第 13 节被 Scroll 截断）；并修掉随之暴露的「2 节块 3 行课名压 2 行教室」
> （Stack 居中 → Column+Blank）。单测 58/58、3007 断言、exit 0。证据 `harmony/evidence/device-2026-10-31/`。
> **未验**：暗色/其它两套 palette 下的 13 节与块色、调休周 tint 视觉强度、我页 a11y 读屏。
> **2026-10-31 M2-8 覆盖层真机验收（B1）**：改教室→网格立即变、杀进程重启（联网重同步）仍保留改动、
> 隐藏只去掉目标那一节、新增本地课立刻上屏、逐条「恢复」后回到基线（14 门 · 8 节）。
> 过程中抓到并修掉**两个**「改了看不见」的真 bug：① `SchedulePage.onPageShow()` 在壳里永不触发
> （与「我」页同根因）⇒ 补 `aboutToAppear` + `@Prop @Watch active/epoch`，`Index` 传参；
> ② `ForEach` 的 `blockKey()` 不含 `JASMC`（教室）⇒ key 不变节点被复用，数据换了也不重绘（已把教室并入 key）。
> HIDE 优先由 `mergeOverlay()` 先过滤 HIDE 再套 EDIT 保证。单测 58/58、3007 断言、exit 0；
> 证据 `harmony/evidence/device-2026-10-31/overlay-*.jpeg`。**未验**：中文课名的新增（自动化输入受限）、
> 覆盖层在「切换学期」/多学期场景下的隔离。
> **2026-10-31 上游核查**（用户提示「BIT101-S 和原版都有更新」）：原版 `6d79f18`(1.4.0) → `ea3e6a6`
> （分支 feat/ddl-eclass-source）新增 ①eclass 课程中心 DDL 数据源（乐学停用导致 DDL 为空）、②DDL 设置页「延河课堂」组
> （会话状态 + 重新拉取）、③eclass 会话检查先同步 WebView cookie 并对瞬时失败重试。①我方**早已 1:1 移植**
> （`EclassSyncService` 走 `/api/user/recently-visited-courses` + 逐课程 activities，单门失败不拖垮），无需重做；
> ②③已于 2026-11-01 落地：设置页新增「延河课堂」组（重新拉取作业 + 真实会话检查 / 去登录），
> `EclassService.isSessionAlive()` 先同步 Web 会话、失败重试一次（无凭据时直接判否，不打两次必然 401 的请求）；
> 拉取写库后经 `ddl_data_epoch` 广播让壳内 DDL 页重载（嵌入页收不到 onPageShow）。真机负路径已验：
> 过期 cookie ⇒ hilog 两次 `session probe fail (1/2)(2/2)` ⇒ 显示「未确认（未登录或网络不可用）」；
> 拉取如实显示「没有可用的延河课堂会话」；点「去登录」进 Web 登录页、返回自动复查。证据
> `evidence/m4-settings-eclass-20261101.jpeg` / `evidence/m4-settings-eclass-fail-20261101.jpeg`。
> **未验**：真实登录后的「已登录 + 拉取成功 + DDL 列表自动刷新」正路径（需用户在学校页面输密码，无法自动化）。
> `BIT101-S-v1.12.0-arm64-release.apk` 是自家 Android 分支 `76dd44c`：
> 「校园账号 / BIT101 社区」双连接状态卡 + 登录文案统一 + arm64 瘦身；鸿蒙侧无社区账号，双状态暂不适用。
> **UI 迁移线（2026-10-23 起，用户确认顺序逐页对齐原版 BIT101）**：#81 GridTokens / #82 共享组件 / #83 首页 / #84 课表 / #85 空教室 / #86 班车 / #87 座位（含 M9-8 监控面板改 Material3 风 + 应用名/图标补齐）/ #88 作业·DDL（分区结构 + 紧急度混色卡）已完成（全量 34/34 套件 2029 断言绿）；剩 #90 框架 chrome。#89 落 **palette 轴**：GridTokens 三层化（共享段 + Classic/Warm/Brand 三表 1:1 Android palette/ 目录，缺档 fail-fast），ThemeStore 持久化 ui_palette，11 个页面/组件订阅，SettingsPage 外观组加「配色方案」三选一（Brand 标实验性），MePage 贴 ref-03（头像区 + 一卡通/校园网双卡 + 入口组）。另 `4585296` 修 AppScope 层图标占位（桌面灰块根因）、`055a66f` 升级 CI 图标守卫。**#90 外壳已落地**（`corelogic/shellNav.ts` + TopTabBar/BottomNavBar/FabColumn/ModulePlaceholder，Index.ets 改为底部 6 模块 + 卷内 5 页签容器，Stack 保活 + 访问白名单懒建；图标换 Material Rounded 矢量 rawfile/icons/ 16 张；自习卡从首页搬进「我」页；`tools/test-shell.mjs` 66 断言）。**FAB 组未接**（需页面内状态）。基准 `harmony/ui-ref/MIGRATION-BASELINE.md`（仓库外）；tag 仍 alpha.8（纯 UI 提交不 bump 版本）。⚠️ 各页真机渲染未验（鸿蒙手机 reboot 后 USB 未重连）。
> **2026-10-27 UI 对齐增量**（用户「对照原版改改里面的东西」）：桌面图标鸽子定档画布 **62%**（`tools/make-icon.py` + fixture 入库，可复现：`--percent 66` 重跑与旧包逐像素一致）；DDL 去页头、同步改下拉刷新；课表第 4 颗 FAB 改「＋ 改课表」（接 OverlayPage）；教学楼行双层 padding 叠加修掉（pitch 85→70vp，原版 64dp）。**学期切换已迁到设置页**（`TermStore` 单一来源 + `getCurrentTerm` 收口 + 课表 `@Watch` 重载；课表页 chips 行删除，栅栏 `test-termstore`），真机验过切学期/冷启动/恢复跟随三条路径。**学期列表折叠**（用户「保留近几年的，剩下的收缩可展开」）：默认只显示近 3 学年 + 「跟随教务」，更早的收进「展开旧学期（更早的 N 个）」；拆分抽成无 @kit 依赖的 `data/termUtil.ts` 纯函数（`splitTermsByRecentYears`），`test-termstore` 直接 import 真实函数跑算法断言（近期/脏值归旧/空列表/不足阈值 4 例）；选中的学期若落在旧区间则单列出来，防「选了旧学期却看不见、切不回」。
> **欠**：旧学期的周次语义未实证（无原版内部页可拍）；课表第 4 颗「＋」在原版里的语义未实证（当前接手动改课表）。
>
> **分工**：本文是**进度台账**（做什么、做到哪、怎么算做完）；范围与架构依据仍看 `harmony-plan-2026-10-19.md`（A 范围 / B 架构 / C 契约 / E 风险）。
> 两份冲突时：**范围看计划，进度看本文**。发现冲突请按「能被证伪」的方式提出，不要口头调和。
> ⚠️ **证据路径说明**：文中 `evidence/...` 一律指**工作区顶层** `harmony/evidence/`（与 Android 仓库物理隔离，**不在本仓库内**）；本仓库只放代码、测试与文档。要看证据的读者需本地有工作区。

---

## 0. 这份文档怎么用

**状态图例**（只有五种，别自创）

| 标记 | 含义 | 判定门槛 |
|---|---|---|
| ✅ 完成 | 真机验过，有可复核证据 | 证据路径已填，且判据能被人重跑 |
| 🔄 进行中 | 代码在写或部分验过 | 必须写明「差哪一步」 |
| ⬜ 待做 | 未开始 | 判据已写好，开工即知终点 |
| ⛔ 阻塞 | 等外部（设备/用户决策/账号） | 写明卡在谁身上 |
| 🚫 不做 | 已决策排除 | 理由已记录，防止反复讨论 |

**三条硬规矩**

1. **报 ✅ 必须带证据路径**。只写「已验证」不算——这是 Android 线栽过 11 次的坑（MEMORY 铁律 0.7b）。
2. **判据必须可证伪**。「能显示课表」不合格；「未登录时课表接口返回 302 而非数据」合格。
3. **降级路径必须真机核**。单测绿 ≠ 降级没坏（铁律 0.7）。

**更新方式**：每次干完一批活 → 改状态行 → 在「证据」列填路径 → 更新 §7 进度计数。不要新开文档。

---

## 1. 目标定义

### 1.1 「完整迁移」= 什么

**Android 版 1.12.0-alpha.12 的全部用户可见能力，减去 §1.2 的不做清单。**

不是「功能差不多」，是**逐屏对得上**：Android 有的页面，鸿蒙有对应页面；Android 有的提醒类型，鸿蒙有对应提醒；Android 组件有的 4 页，鸿蒙卡片有 4 页。差异必须有记录（平台限制导致），不能是遗漏。

### 1.2 不做清单（已决策，别反复讨论）

| 不做 | 理由 | 记录位置 |
|---|---|---|
| NFC 校园卡 | 鸿蒙无三方 NFC reader API | 调研 §2.9 |
| 话廊 / 发帖 / 举报 / 消息 | 社区功能，与校园能力无关，用户未要求 | 计划 A.2 |
| 后台抢座轮询 | 鸿蒙长时任务类型不含此场景 ⇒ 降级为「App 前台可监控」（M9-8 保留） | 调研 §3.3 |
| 应用内自更新 | AppGallery 是唯一正道；改为「公告 + 商店引导」 | 计划 A.2 |
| 一卡通流水 | 学校限定钉钉客户端，拿不到 | 计划 A.2 |

### 1.3 平台差异（不是遗漏，是适配）

| Android | 鸿蒙 | 影响 |
|---|---|---|
| WebView 登 CAS | **纯 HTTP 协议登录**（比 Android 更强，M1 已证） | 无 |
| Room | `@ohos.data.relationalStore` | 无迁移负担 |
| WorkManager 周期任务 | 延迟任务 backgroundTaskManager（≤2min/次） | 提醒排期需重新设计 |
| AppWidgetProvider + RemoteViews | ArkTS 服务卡片（Form Kit） | 卡片渲染方式全变 |
| Hilt | 手工单例 | 无 |
| Coil | `@ohos.multimedia.image` | 头像等图片待验 |

---

## 2. 现状盘点（2026-10-20 22:00）

### 2.1 已完成的能力（真机验过）

| 能力 | 证据 | 备注 |
|---|---|---|
| 纯 HTTP CAS 登录全链路 | `evidence/m1-5-http-probe/report-final-jwt-verified.md` | 302 ticket → phpCAS → seatlib JWT → 业务 code=1，且有反证（无 token → 10001） |
| 登录态持久化 + 静默恢复 | `evidence/m2-1-session/report.md` | 冷启动不注入凭据，靠 10 条 cookie 恢复 |
| 教务会话建立 | 同上 | `getAppConfig` 预热是关键（见 §7 教训） |
| 课表网格渲染 | `evidence/m2-1-session/sched2.jpeg` | 12 色、跨节块、今日高亮、第 8/21 周 |
| 会话失效错误态 | 同上 | 无会话时给「需要登录」，不是空课表 |
| 座位 JWT 换取 | M1 报告 | seatlib `code=1`（M9 的地基已通） |

### 2.2 已移植的纯逻辑（代码在，未接 UI/未接真实数据）

13 个文件约 3600 行，全部 1:1 移植并带同款规则注释：

`StudySpotLogic`(922) · `WidgetLogic`(780) · `NotifyLogic`(629) · `LibBorrowLogic`(322) · `CampusLocations`(254) · `EclassActivityLogic`(190) · `ShuttleLogic`(146) · `EclassDdlLogic`(126) · `TeachingAdjustment`(108) · `TimeTableLogic`(63) · `CourseWeekdayLogic`(50) · `CourseColorLogic`(44) · `timeutil`(169)

⚠️ **「逻辑已移植」≠「功能可用」**。这 13 个文件只解决「算得对」，不解决「取到数」和「显示出来」。下面的 TODO 表按后者计状态。

### 2.3 工程现状

**2026-10-30 实测**（`git ls-files entry/src/main/ets` + `wc -l`）：

- **186 个源文件 / 38,858 行**（`.ets` + `.ts`）
- **35 个页面**（`main_pages.json` 注册数；`pages/` 下 36 个 `.ets`，余 1 个不是页面）、**72 个纯逻辑模块**（`corelogic/*.ts`，全部可离线单测）
- 分层：`core/{crypto,net,model,theme,log}` + `data` + `service` + `corelogic` + `pages` + `components` + `extensionability`
- 存储：`Preferences`（会话 / 缓存 / 偏好），**缓存键按学期分键**；无 RDB（数据量不需要）
- 测试：`bash tools/run-tests.sh` → **74 套件 / 3528 断言**（2026-11-18 实测，exit 0）；CI 在所有分支 push 上跑

> 下面是 2026-10-28 记录的快照，保留作对照：
- 145 个源文件 / 31,025 行、28 个页面、48 个纯逻辑模块、46 套件 / 2509 断言

> 下面是 2026-10-20 建台账时的快照，保留作对照（当时只有 3 个页面）：
- 37 个源文件 9114 行（含 M1 探针 `probe/CasProbe.ts` 1178 行、`pages/CasProbePage.ets` 183 行，属诊断代码，M2 收尾后可删）
- 分层：`core/{crypto,net,model,theme,log}` + `data` + `service` + `corelogic` + `pages`
- 已有页面：`Index`（入口）· `LoginPage` · `SchedulePage` · `CasProbePage`（诊断）
- 缺口：**无 RDB**（课表在内存，冷启动每次重拉 20 秒）· 无 `features/` 分层 · 无单测框架（当前用 Node `--experimental-transform-types` 跑真源码）

---

## 3. 功能矩阵（Android 能力 × 鸿蒙状态）

> 这张表回答「还差什么」。Android 侧共 18 个 features 子模块 / 640 个 kt / 14 个顶层路由。

| # | Android 能力 | 鸿蒙状态 | 对应阶段 |
|---|---|---|---|
| 1 | 学校 CAS 登录 | ✅ 完成（纯 HTTP，强于 Android） | — |
| 2 | 短信二次验证 | 🔄 续跑代码在，**未触发验过** | M1-5 |
| 3 | 登出 | ✅ 已上线（含内存 cookie 罐清理） | M6-4 |
| 4 | 课表网格 | ✅ 完成 | — |
| 5 | 周次切换 | 🔄 代码在（`goWeek`），真机未点验 | M2-3 |
| 6 | 学期切换（多学期） | ✅ 设置页学期组（近 3 学年 + 折叠旧学期） | M2-3 |
| 7 | 课程详情 | ✅ 字段齐全 + 周次人话（`1-15周(单)`） | M2-5 |
| 8 | 考试列表 | ✅ 已上线（6 场，按日期升序） | M2-6 |
| 9 | 教学调整（放假/补课） | ✅ 课表角标 + 列表页（未来/过去分组） | **M2-7** |
| 10 | 手动改课表（覆盖层） | ✅ 真机全链路（改/藏/增/恢复；重同步不覆盖） | M2-8 |
| 11 | 课表落库/离线 | ✅ 已有（`CourseCache` 按学期分键 + 冷启动 cache-first，先上屏再后台刷新） | M2-4 |
| 12 | DDL（作业截止） | ✅ 已上线（两栏 + 杀进程保留 done，真机验收） | M4 |
| 13 | 动态（延河课堂） | ✅ 已上线（列表 + 点条目进 Web 壳，真机验收） | M4 |
| 14 | 空教室 | ✅ 已上线 | M3 |
| 15 | 交通（班车） | ✅ 已上线 | M5-4 |
| 16 | 自习卡（现在去哪儿自习） | ✅ 已上线 | M3-3 |
| 17 | 自习详情页 | ✅ 已上线 | M3-4 |
| 18 | 一卡通余额 | 🔄 代码完成，待真机 | M5-1 |
| 19 | 校园网流量 | 🔄 代码完成，待真机 | M5-2 |
| 20 | 图书馆借阅 | 🔄 代码完成，待真机 | M5-3 |
| 21 | 「我」页 | 🔄 代码完成，待真机 | M5-5 |
| 22 | 设置 | ✅ 已上线（含默认校区 / 作息 / 外观） | M6 |
| 23 | 深色模式 | ✅ 已上线（语义色 + WCAG 单测） | M6-3 |
| 24 | 通知中心（展示） | 🔄 代码完成，待数据 | M7-1 |
| 25 | 代理提醒（7 类） | 🔴 排期链路全部走通（取数→plan→裁剪→免打扰→publish→历史），但**本机 publish 全被系统拒（1700002，见 R10）**；考试时刻解析未验 | M7-2 |
| 26 | 出分提醒（异步挑战） | ✅ 取数管道已接（start→poll→fetch），12h 闸门 + 差分 + 通知不含分数；真实会话未验 | M7-3 |
| 27 | 网费/流量提醒 | 🔄 判定逻辑完成，待发送 | M7-4 |
| 28 | 桌面卡片（4 页） | ⬜ 逻辑已移植，Form Kit 未验 | M8 |
| 29 | 座位登录 | ✅ JWT 已通（M1） | — |
| 30 | 座位树/底图选座 | 🔄 树+契约+主页 UI+点位视图已建（欠底图 image 渲染） | M9-2/3 |
| 31 | 预约/取消/违约/研讨间 | 🔄 逻辑层+契约层全完；预约/取消交互已建（SeatPage 二次确认），欠违约/研讨间 UI | M9-4~7 |
| 32 | 前台监控 | ✅ 已做 | M9-8 |
| 33 | 校园地图 | 🔄 改为楼栋索引（48 栋 / 可搜索 / 系统地图打开），不做在线瓦片 | M10-1 |
| 34 | 成绩 | ✅ 成绩页 + 分组列表 + 凭据（可选存系统密钥库）；真机未验 | M10-2 |
| 35 | Web 壳 | ✅ 六个已验证入口（门户/教务/图书馆/一卡通/座位/SSO），学校域名不踢浏览器 | M10-3 |
| 36 | 版本说明 | ✅ AboutPage：版本 + 更新说明 + 许可；不自下载 | M10-4 |
| 37 | NFC 校园卡 | 🚫 不做 | — |
| 38 | 话廊/发帖/举报/消息 | 🚫 不做 | — |

**结论**：37 项能力里 ✅ 11 项、🔄 4 项、⬜ 20 项、🚫 2 项（2026-10-28 把成绩/Web 壳/版本说明/出分提醒管道从 ⬜🔄 推到 ✅）。排除不做项后，**还剩约 22 个未开始的功能块**。M9 的 8 项逻辑层 + 契约层已全部完成，座位主页 UI 已建（含预约/取消二次确认交互），M9-3 底图（裁图）与 M9-8 监控面板 UI（前台生命周期 + 状态条 + 任务卡 + 显式确认）也已落地；剩余缺口：M9-4 预约表单（依赖活 JWT 真机选座位）/ M9-6/7 违约研讨间 UI（wire 字段待真机核对，铁律 0.9）。

---

## 4. TODO 表（按阶段）

> 任务粒度：0.5~3 人日。超过 3 人日就拆。**验收判据全是「真机上能看到什么」**。

### M2 课表完整化（进行中）

| ID | 任务 | 依赖 | 验收判据（可证伪） | 状态 |
|---|---|---|---|---|
| M2-1 | 登录态正式化（cookie/JWT 落盘 + 静默恢复 + 错误态） | — | 冷启动不输密码出课表；无会话时给「需要登录」 | ✅ 完成 |
| M2-2 | 课表网格（周次/节次/今日/12 色/跨节块） | M2-1 | 截图里能看到课程名+教室+跨节块+今日列高亮 | ✅ 完成 |
| M2-3 | 周次切换 + 学期切换 | M2-2 | 点「‹」课程块随之变化；切学期后课表/开学日/门数全变（14 门 → 19 门） | ✅ 完成（`m2-3-terms/`） |
| M2-4 | **课表缓存 + 离线可读** | M2-2 | 冷启动先上缓存（日志 `cache hit age=N`）；刷新失败时不清屏、如实标「显示的是缓存」 | ✅ 完成（`evidence/m2-2-teaching/`） |
| M2-5 | 课程详情面板完善 | M2-2 | 学分/学时/性质/类别/单位/安排齐全，空字段不留空行；补课日标「本日按周X课表」 | ✅ 完成 + 2026-10-28：周次从 `[1][2][3]` 标记串改成**人话**（`1-16周` / `1-15周(单)` / `1-4,6-8周`）；装配收口到 `CourseDetailLogic`（与搜索副标题、无障碍共用，`test-weektext` 36 条） |
| M2-6 | 考试列表 | M2-2 | 列出 6 场真实考试的日期/时间/地点/座位/教师，按日期升序 | ✅ 完成（`m2-3-terms/exam-list.*`） |
| M2-7 | **教学调整（放假/补课）** ★正确性门 | M2-2 + M2-4 | 第 6 周真机：一~四列头「放假」、六列头「按周四」且装周四的课（与第 8 周周四列逐字一致）；状态条「放假 4 天 · 补课 1 天」 | ✅ 完成（`evidence/m2-2-teaching/`） |
| M2-7b | 教学调整**列表页** + 今日角标 | M2-7 | 未来按日升序、过去降序；补课点明「补周几」；脏周次丢弃 | ✅ 2026-10-28 代码完成：`TeachingAdjustmentPage` + 课表今日角标（只讲今天，点进看全量）；`TeachingAdjustmentView` 纯逻辑 33 条断言。**真机未验** |
| M2-8 | 手动改课表（覆盖层） | M2-4 | 改教室后网格显示新教室；重新同步课表**不覆盖**修改 | ✅ 完成（2026-10-31 真机：EDIT/HIDE/ADD/恢复全验；本页补 `active/epoch` 唤醒 + `blockKey` 并入教室，否则「改了看不见」）。`CourseOverlayLogic`/`CourseOverlayStore`/`OverlayPage` + 51 条单测；HIDE 优先；锚点与显示值分离（改时间仍匹配原课）；匹配不上不删数据 |
| M2-9 | 节次/周次边界自查 | M2-2 | 40 条断言全绿（1/13 节、越界、空 SKZC、[11] 不假命中 [1]、非法日期） | ✅ 完成（`tools/test-edges.mjs`） |

**M2 出口判据**：飞行模式能看课表；补课日显示正确课表；改课表不被同步覆盖。
**为什么 M2-7 排在这里**：补课日显示错课表**比不显示更糟**——这是正确性问题，不是功能问题（Android v1.9.46 的同款教训）。

### M3 空教室与自习

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M3-1 | 空教室数据层（分页 + 13 节状态） | M2-4 | 单栋 11 间、分页正常；20 栋 231 间总耗时 14.1 秒（串行需 40+） | ✅ 完成 |
| M3-2 | 空教室页（校区→楼→教室+忙闲节次） | M3-1 | 文萃楼B：11 间 / 空闲 10 间，逐间「3-4, 6-13 节占用」 | ✅ 完成（`m3-classroom/building-expanded.*`） |
| M3-3 | **自习卡**（接 StudySpotLogic） | M3-1 | 8 个候选、可「换一个」；`20 栋楼 / 231 间 / 14.1 秒` | ✅ 完成（`m3-classroom/study-spot.*`） |
| M3-4 | 自习详情页（全部候选） | M3-3 | 点「全部 8 个」进详情，8 个候选带排名/楼内剩余/口径说明 | ✅ 完成（`m3-spot-detail/normal-detail.jpeg`） |
| M3-5 | 自习卡降级态 | M3-3 | 断网时卡片仍在：课表照给 + 说明「查不了空教室」+ 标注学期未确认 | ✅ 完成（`m3-spot-detail/degraded-*`）；nologin 分支待用户配合 |

### M4 DDL 与动态

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M4-1 | eclass 登录链路（Keycloak broker） | M2-1 | 能拿到 eclass 会话 cookie；失败时打出 hop 轨迹 | ✅ 完成（`cd6aae8`；真机全链路 `evidence/m4-verify/report.md`）：负路径（未登录点验证 ⇒「Web 里还没有 eclass 会话」）；正路径用户在 Web 内登录 ⇒「✅ 会话就绪（6 门课）」；hop #1/#2 与契约一字不差；Keycloak 表单正常渲染（R1 空白未复现）；**R8 SameSite 已消除**（cookie 抽得到、rcp 罐服务端认账）；Web 会话二次进入直接落 `/user/index` |
| M4-2 | 作业同步 → DDL 落库 | M4-1 | 有作业的账号能同步出至少 1 条截止时间 | ✅ 完成（`852d4ab` + 真机）：6 门课 / 2 条作业；「剩余 18天 2小时 24分钟」口径 1:1 Android 且**倒计时在走**（现算生效）；逐课程拉取单课失败不拖垮整次 |
| M4-3 | DDL 页（未完成/已完成两栏） | M4-2 | 点条目在两侧切换；重新同步**保留**手动完成状态 | ✅ 完成（`1207a6d` + 真机）：点条目切换；**杀进程重启后 1/1 保留**；重新同步后仍 1/1（done 不被冲掉）；首页作业卡片 + 两种空态 |
| M4-4 | 动态页（延河课堂活动流） | M4-1 | 能列出活动标题/类型/时间 | ✅ 完成（`e56b729` + 真机）：9 条动态（1 门课取数失败仍列出，失败数如实上屏）；类型保守分类；点条目 ⇒ Web 壳带会话打开课程页（参考资料/章节/课件） |
| M4-5 | DDL 源设置（eclass/乐学） | M4-2 | 切源后列表内容随之变化 | ✅ 2026-10-28：设置页「作业来源」两个开关（延河课堂 / 本地新增），过滤在展示层做（库里两源都存，切回不需重同步），卡片同步遵守；**乐学显式标「本版不提供（接口未验证）」**，不假装支持。`DdlSourceLogic` 25 条断言。2026-11-01 增设「延河课堂」组：真实会话检查（先同步 Web cookie + 失败重试一次）+ 重新拉取作业（写库后广播 `ddl_data_epoch` 刷新 DDL 页）；真机负路径已验，正路径**未验**（需真实登录） |

### M5 校园服务

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M5-1 | 一卡通（余额 + 近 N 天趋势） | M2-1 | 登录后显示余额；判定看**最终 URL** 不看状态码 | 🔄 代码完成（`CampusCardLogic`/`CampusCardBalanceLogic`/`CampusCardService`/`CardPage`/`CardLoginPage` + 70 条单测，assembleHap 过）：`autoRedirect=true` 跟完 CAS 链后用 `resp.effectiveUrl` 判最终 URL 主机（与 OkHttp `resp.request.url` 同构）；趋势按 7 天窗口+样本不足如实降级；「请求失败 ≠ 未登录」单独一路；余额采样只记「已登录+解析出金额」。真机待设备恢复 |
| M5-2 | 校园网（流量/时长/余额） | M2-1 | 校内网显示本月流量；校外显示「不在校园网」而非报错 | 🔄 代码完成（`CampusNetLogic`/`CampusNetTrafficLogic`/`CampusNetService`/`NetPage` + 77 条单测，assembleHap 过）：CSV 字段映射 1:1；三态分离（online / not_online 给认证页入口 / 连不上说「不在校园网」）；流量趋势含**计费周期重置检测**（累计值变小 ⇒ 旧采样全废）+ 月末预测（自然月假设）。✅ 2026-10-21 本机实测接口在校园网内可达、字段位置未变；真机待验明文 http（风险 R4） |
| M5-3 | 图书馆借阅（在借 + 应还倒数） | M2-1 | 有借阅时列出书名与剩余天数；无借阅时也正常 | 🔄 代码完成（`LibBorrowService`/`LibLoginPage`/`LibBorrowPage` + 68 条单测，assembleHap 过）：四步顺序 1:1 Android（user-info 判登录 → sversion → data 接口 → 解析），「取不到/没有/未登录」三态分离；真机待用户在 App 内 Web 完成图书馆登录 |
| M5-4 | 交通班车时刻 | — | 两站 39/50 班；末班判定「今天已发完」；30 条断言钉住时刻表 | ✅ 完成（`m5-shuttle/`） |
| M5-5 | 「我」页装配（三卡摘要 + 登录态） | M5-1~3 | 三张卡常显摘要；未登录时给登录入口而非空白 | 🔄 代码完成（`MePage` + 首页「设置」按钮改为「我」，设置入口移入页内）：三卡**各自独立兜底**（一个挂了另外两张照常显示）；一卡通趋势仅在 hasChange 时显示（「无变化」不占一行）；作业/设置入口同页。真机待设备恢复 |

### M6 设置与外观

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M6-1 | 设置框架（分组入口） | — | 外观/账号/查找/关于/开发者五组，进出正常 | ✅ 完成（`m6-settings/settings-dark.jpeg`） |
| M6-2 | 时间表自定义 | M2-2 | 13 节可改，校验重叠/越界；课表时间列即时反映（注入 08:30 实测时间列变 08:30、08:00 消失）；`test-timetable.mjs` 28 条 | ✅ 完成（`m6-timetable/`） |
| M6-3 | **深色模式**（一次做对） | M2-2 | 课表/卡片/设置**四屏**深色实测；`tools/test-colors.mjs` **83 条**（含 24 个课程色组合）全绿，最低 4.83 | ✅ 完成 |
| M6-4 | 账号页 + 登出 | M2-1 | 登出后设置页「未登录」；课表页底部「未登录，显示的是上次缓存」+ 顶部「重登」；自习卡走 nologin 降级并给「去登录」；**三个 cookie 罐真被清** | ✅ 完成（`m6-settings/nologin-*`） |
| M6-5 | 空教室默认校区 | M3-2 | 设置页可选校区并落库，ClassroomPage 读 `default_campus_code` | ✅ 真机全链路验过（`evidence/m6-5-default-campus/`）：负路径（未登录→toast）；正路径选「中关村校区」→ 落库 → 杀进程重启仍保留 → 空教室页选中中关村且楼列表为中关村楼；**补「恢复默认（良乡）」入口**（点验时发现设过就改不回来的缺口）→ 还原后空教室页回落良乡楼 |

**⚠️ M6-3 为什么强调「一次做对」**：Android 侧 WIDGET-001 就栽在深色模式下白卡浅字（对比度 1.22~1.48:1），返工代价大。

### M7 通知中心

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M7-1 | 通知落库 + 列表（含已发记录） | — | 列表能显示历史通知，分类型筛选 | 🔄 代码完成（`NotifyRecordLogic`/`NotifyRecordStore`/`NotifyListPage` + 32 条单测，assembleHap 过）：排期时写记录（title/text/at 快照 + firedMillis 回填）；**已发不回滚**（重排只改显示字段）；旧表独有 key 保留（删课不蒸发记录）；14 天双锚点清理（已发看 fired、未发看 at）。入口在「我」页。写入挂在 M7-2 排期器 |
| M7-2 | **代理提醒排期（7 类）** | M2-7 · M5-2 · M7-1 | 设一个 2 分钟后的上课提醒，锁屏也弹；提前量改动生效 | 🔄 代码完成（`ReminderScheduler` + `NotifyAdapter` + `NotifyScheduleLogic` + 37 条单测，assembleHap 过）：本地离线取数（课表/DdlStore/ExamCache/教学调整缓存）→ `plan()` → 配额裁剪（≤30，R10）→ `reminderAgentManager` 日历提醒全量重建 → 落 M7-1 历史库。冷启动自动重排（对照 Android「每次开 App 重排」）。`PUBLISH_AGENT_REMINDER`（NORMAL+system_grant，三方可声明）+ 通知开关前置。⚠️ 三处 fail-closed 未验真机：通知开关没开整批不排 / 考试时刻解析不出跳过 / 教学调整拿不到按无调整排 |
| M7-3 | 出分提醒（异步挑战三步） | M7-2 | 有出分时通知弹出，**且不含分数**（隐私边界） | 🔄 **纯逻辑层完成**（`ScoreLogic` 解析+差分+隐私文案 / `ScoreQueryLogic` 轮询终止+12h限频 / `ScoreCheckLogic` 状态码+人话文案，82 条单测，经 compile-probe 过 assembleHap）：二维表按表头定位列（课程编号≠课程名）、首次只建基线不轰炸、**改分不重报**、文案**绝不含分数**（单测锁死）、AUTH_FAILED 不写「稍后重试」。**取数管道已于 2026-10-28 接上**（`ScoreService` 三步 + `ScoreCheckRunner` 12h 闸门/差分/通知，`ScoreFlowLogic`+`ScoreStoreLogic` 共 83 条断言）；真实会话下的取数未验 |
| M7-4 | 网费/流量提醒（270/300GB） | M5-2 | 造超限数据触发一次，文案与阈值对得上 | 🔄 **发送链路已接（M14-A）**：`ServiceAlertRunner.checkNet` 挂在 `NetPage` 取到 `online` 那一刻，`InstantNotify` 即时通知 + 点击进校园网页；网费用 `NotifySentStore` 按本地自然日去重，流量用 `InstantAlertStore` 按计费周期去重（累计值回落复位、两档只发一次）。`test-instantalerts` 48 条 + 源码栅栏，assembleHap 过。**真机未验**：需校园网内造阈值数据 |
| M7-5 | 提醒设置页（开关 + 提前量） | M7-2 | 关掉某类后不再排期；改提前量后排期时间变 | 🔄 代码完成（`NotifySettingsLogic` 纯逻辑 + `NotifySettingsStore` Prefs 薄壳 + `NotifySettingsPage` 内联开关/chip + 59 条单测，assembleHap 过）：13 项日程设置 1:1 Android（总开关/5 类/3 组提前量）；**每次改动即 save+reschedule**（对照 Android write 块，改了提前量立即生效）；总开关关 → cancelAll；提前量固定选项不给自由输入；教学调整只有开关无提前量。M14-A 另加 2 项即时提醒开关（`netAlertEnabled`/`libAlertEnabled`），**只落库不重排**，避免状态行谎报「已重排 N 条」。入口「我」页「提醒设置」行 |

**关键设计约束**：排期必须**看教学调整**——放假不排、补课按被指定那天排（错提醒比不发更糟）。`NotifyLogic` 已移植这条规则。

### M8 桌面卡片

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M8-1 | Form 框架 + 课程卡 | M2-7 | 卡片加到桌面显示当天完整行程 | ✅ 真机已验（2026-10-27，`evidence/m8-card-on-desktop-20261027.jpeg`）：4×4 卡上桌面，`assembleAndPush success len=882`，标题栏/Tab/页脚全走 gridTokens（Warm 棕，写死深绿已废）。修三处：①独立进程补 `Prefs.init`（缺=永久占位态）；②palette+深色由 FormExtension 读偏好随 binding data 下发；③学期统一 TermStore。⚠️ 预览实例 updateForm 报 401 属预期（无真 formId）。**欠**：课程缓存为空时「空闲」行时间列换行（36vp 窄）待修；4×4 布局排版未细调 |
| M8-2 | DDL 卡 | M4-2 | 显示未完成/已完成两栏 | 🔄 已集成进 WidgetPage（5页Tab中DDL页）。2026-10-31 真机：DDL 页正确显示「暂无待办」（App 内 DDL 两条均为已完成，卡片只列未完成 ⇒ 不造假数据），见 `evidence/m8-card-ddl-20261031.jpeg`。**未验**：有未完成 DDL 时的两栏渲染与条目点击（需 JWC 会话） |
| M8-3 | 动态卡 | M4-4 | 显示最新活动 | 🔄 已集成（空态）：2026-10-31 真机显示「暂无动态」，见 `evidence/m8-card-feed-20261031.jpeg`。卡片进程不碰网络、eclass 无本地缓存 ⇒ 有数据渲染仍未验 |
| M8-4 | 座位卡 | M9-5 | 显示我的下次预约 | 🔄 已集成（空态）：2026-10-31 真机显示「暂无预约」，见 `evidence/m8-card-seat-20261031.jpeg`。座位快照无本地来源（`seatLoggedIn=false`）⇒ 有预约渲染未验 |
| M8-5 | 刷新与配额 | M8-1 | 30min 自动刷新一次；不超 50 次/天 | ✅ 2026-10-28 逻辑完成（`WidgetRefreshLogic`：30min + 50 次/天 + 跨天重置 + 时钟回拨不锁死；44 条断言）。2026-10-31 真机修掉**配额被预览偷吃**：画廊预览也会走 `onAddForm`（formId 空、updateForm 报 401），旧逻辑照样计数 ⇒ 用户随后加卡到桌面，首个 `onUpdateForm` 被 `too_soon` 拦下、卡片停占位 ~30min。修法：空 formId 直接跳过、未推过数据的 formId 强制装配、`widget_delivered_ids` 记账、移除时销账。真机 hilog 对照：修前 `onUpdateForm skipped: too_soon` → 修后 `onAddForm preview (no formId), skip quota` + `onUpdateForm new form, force assemble` + `assembleAndPush success` + `next refresh in 29 min`。**未验**：超过 30min 的真实自动刷新与跨天配额重置（需长时间挂机） |
| M8-6 | 卡片点击跳转 | M8-1 | 点课程条目直接进课表详情（不是只开 App） | ✅ 2026-10-31 真机已验：①卡片课程页条目点击 → App 冷启动直接落在「课表」页签（`evidence/m8-card-deeplink-course-20261031.jpeg`）；②`aa start --ps bit101Content ddl` → 落「DDL」页签（`evidence/m8-deeplink-ddl-20261031.jpeg`）；③`classroom` → 落「空教室」（`evidence/m8-deeplink-classroom-20261031.jpeg`）。②③ 是 App 侧真实 want 链路（卡片侧 5 个 kind 映射由 `test-widgetrefresh.mjs` 断言锁死）。**未验**：DDL/动态/座位页签在**有数据行**时从卡片点行（今日设备无未完成 DDL/动态/预约） |

**2026-10-31 卡片三处真机修复（M8-2/3/4/5 一并验）**：
- **页签点了不切页**：`WidgetPage.currentPage()` 用 `shownPages().indexOf(page)` 求下标 —— `shownPages()` 每次现解析 JSON，元素是新对象，`indexOf` 恒 `-1` ⇒ 取到 `pages[-1]`（undefined）抛错，界面停在上一次内容。改法：用 `ForEach` 的 `index`，并给下标补「小于 0」守卫。
- **2×2 卡片页签溢出**：五个两字页签按内容宽度排，超出 ~160vp ⇒ 「座位」被切一半、「自习」整块跑到卡片外点不到。改法：`fontSize 10` + `layoutWeight(1)` + 居中 + 单行省略。真机五页签实测全部落在卡片内且可点（课程/DDL/动态/座位/自习）。
- **教学调整没喂给卡片**：`assemblePayload` 里 `adjustments` 写死空数组 ⇒ 放假/补课当正常上课日显示。改为 `TeachingAdjustmentService.readCacheOnly()`（只读本地缓存，卡片进程不联网）；本机缓存为空时日志 `教学调整缓存, count=0`。

### M9 座位

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M9-1 | 座位 JWT 换取 | — | seatlib 业务接口 `code=1`（M1 已证） | ✅ 完成 |
| M9-2 | 座位树/楼层/区域 | M9-1 | 能列出校区→楼→楼层→区域 | 🔄 逻辑层（SeatTreeModel + SeatTreeService + SeatLogic 75 条）+ **UI 已建**（SeatPage 三级选择 campus/floor/area，groupTree 分组；test-seatview 58 条）；真机未验 |
| M9-3 | 房间底图选座（5 张底图 + 百分比坐标） | M9-2 | 底图上座位点位与真实布局对得上，点选有反馈 | 🔄 **底图已实测**（2026-10-22 真机：`/api/seat/map` 免认证可通，data = free/book/close/leave/use 五张 1920×1080 URL）+ **裁图渲染已实现**（SeatPage free 图铺底 + 逐座位状态图裁片，缩放/偏移百分比由纯逻辑层算，test-seatapi +24 条；色块兜底不假态）；⚠️ 真机渲染验证待登录（座位列表 `/api/Seat/seat` 必须活 JWT，实测死 JWT/无 JWT 均 HTTP 500） |
| M9-4 | 预约提交（单次模式） | M9-3 | 真机提交后服务端「我的预约」里出现该记录 | 🔄 逻辑层完成（SeatReserveLogic 21 条 + buildSlotOptions/validateSlot 时段校验）；**契约层已对齐**（SeatApiLogic `buildConfirmBody` seat_id(int)+segment，铁律 0.9）；**预约交互已建**（SeatPage 点空闲座位行→二次确认→confirmSeat→刷新座位+我的预约，对称于取消，铁律 0.6 守门）；真机未验。⚠️ **隐患待清**：旧 `SeatReserveLogic.calcSignInDeadline`（开始**-15min**）与权威 `SeatApiLogic.signInDeadline`（当日=开始**+60min**/次日=09:00）方向相反，前者零业务引用（仅旧单测用），M9-4 接线时删 |
| M9-5 | 我的预约 / 取消 | M9-4 | 取消后列表消失，服务端也消失 | 🔄 逻辑层（SeatReservationLogic 22 条）+ **UI 已建**（SeatPage 我的预约列表 + 取消二次确认，铁律 0.6 守门；取消走 `/api/Space/cancel` 传 record.id 非座位 id，契约层 SeatApiLogic 对齐）；真机未验 |
| M9-6 | 违约计数（N/5 + 明细） | M9-1 | 显示「违约 N/5」，与图书馆接口一致 | 🔄 **违约 UI 已建**（SeatPage 拉 `/api/Member/reneges` type=1 → wire `RenegeRecord[]` 直出渲染，`renegeText` 纯函数组文案 + 8 条单测 + compile-probe，空态/加载/错误/列表四态齐备，不造假数据）；真机未验 |
| M9-7 | 研讨间（看/取消） | M9-1 | 研讨间预约与座位**分开**计数 | ⬜ 逻辑层完成（SeminarLogic 15 条 + seminarVMs）；**UI 暂缓**——研讨间 wire 字段（`/api/Member/seminar`）未真机核对（铁律 0.9），SeatPage 诚实标注「暂不渲染，不造假数据」，待真机核对字段后再做 |
| M9-8 | 前台监控（无后台轮询） | M9-4 | App 前台时能发现空位并提示；退到后台**明确提示不监控** | ✅ 完成（alpha.8）：逻辑层（SeatMonitorLogic + SeatMonitorPolicy 纯决策函数 `decideNext` 守卫「只 FOUND 不自动预约」+ SeatTask 模型 + SeatTaskStore + ISeatService 接口 + 新建 SeatServiceMonitorAdapter 补齐契约落地）+ UI 面板 SeatMonitorPage（状态条 / 任务卡 / 显式确认 / 取消 / 删除）+ 前台生命周期（EntryAbility 前后台回调 + AppForegroundState 单例驱动轮询暂停与状态条）。全量单测 29/29 套件 / 1378 断言绿；BUILD SUCCESSFUL |

**⚠️ M9 契约层（铁律 0.9，2026-10-22 补齐 + 真机验证）**：早期 SeatService 用臆造端点（`/api/Seat/schedule`、`/reserve`、`/cancel`）+ 自造 body，与 Android 权威契约不符，对真实服务端全挂。现已建 `SeatApiLogic`（纯函数：端点表 `/api/Seat/seat` `/confirm`、`/api/Space/cancel`、`/api/index/subscribe`、`/api/Seat/date`、`/api/seat/map`、`/api/Member/reneges` `/seminar` + body 1:1 + 状态码映射 1→AVAILABLE/2,10,11→RESERVED/6,8,9→IN_USE/7→LEAVE/3,4,5→UNAVAILABLE + 签到截止当日=开始+60min/次日=09:00，102 条单测），SeatService 降为薄 @kit 壳（session+TLS CA+JAR_SEAT 罐+认证头），端点/body/解析全委托。

**⚠️ 认证模型（2026-10-22 真机探针 + Android SeatApi.kt 核对，铁律 0.9）**：
- authed 端点**两头都发**：① 头 `Authorization: bearer<jwt>`（**小写 bearer、无空格**，不是 RFC 的 `Bearer <jwt>`）② 请求体 JSON 带 `authorization: bearer<jwt>` 字段。原实现 `Bearer <jwt>` 且体不带字段 ⇒ 真机全部 10001，已修。
- 免认证端点（tree/date/map）**完全不带 Authorization 键**——带空 `Bearer ` 反而 10001（服务端对「有头但无效」与「无头」两种处理）。
- `/api/Seat/seat` **必须活 JWT**：无 token 或死 token 均 HTTP 500 + 空 body（真机实测，推翻了「seat 也许免认证」的假设）。
- **JWT 会过期**：设备上 513 字符 JWT 是死 token；`silentRenewJwt`（只靠 phpCAS cookie）实测失败 ⇒ **需用户显式登录**（铁律 0.6：凭据登录必须用户发起）。证据：`harmony/evidence/m9-wire-probe/`。

**⚠️ M9-4/M9-5 红线**：有对外副作用的动作（提交预约/取消）**绝不上自动路径**，必须用户显式点击且参数必填（MEMORY 铁律 0.6）。

### M10 周边与上架

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M10-1 | 校园楼栋索引（原计划：OSM 瓦片 + 49 坐标） | — | 点课程教室能落在正确楼栋；匹配不到明说「暂未收录」 | ✅ **改设计并在 2026-10-28 实现**：OSM 坐标精度约 31 米，同栋不同翼（文萃楼 H/I/K/M）投影到画布只差 0.001px ⇒ 画成地理图是骗人。改为 `CampusMapPage` 楼栋目录（48 栋 / 两校区 / 可搜索 / 显示「本机课表在这栋楼上过什么课」/ 经纬度 + 系统地图 `geo:` 打开）+ ODbL 署名。**代价**：不做在线瓦片（配额 + 条款），因此没有「地图底图」。**2026-10-28 真机已验**，并抓到一个只有上真机才现形的 bug：`aboutToAppear` 里 `loadCourses()` 是 async 却没 await，紧跟着同步 `refresh()` ⇒ **每栋楼都显示「没有课」**，看着像匹配坏了，其实纯逻辑（28 条断言）全对。已改成 `init()` 里 `await loadCourses()` 后再 `refresh()`，并加**源码栅栏**（读 .ets 断言 await 存在且 refresh 在其后；故意拆红 3 条全红）。顺带把空态文案「本机课表无这门楼」改成「课表里没有这栋楼的课」。**两校区 34 栋（良乡）/ 中关村另算** 与数据一致 |
| M10-2 | 成绩（异步挑战 + 直链） | M2-1 | 能取到成绩列表；通知直链能进成绩页 | ✅ 2026-10-28 代码完成：`ScoreFlowLogic`（快照解析+决策+按学期分组）/`ScoreStoreLogic`（缓存与快照序列化）/`ScoreService`（start→poll→fetch，`login.bit101.flwfdd.xyz`）/`ScoreCheckRunner`（12h 闸门+差分+通知）/`ScorePage`（分组列表、下拉刷新、无凭据时内联输入）。凭据默认不存，勾选后进**系统密钥库**（`ScoreCredentialStore`）。**未验**：真实会话下的取数、成绩页真机渲染、通知点击直链（通知未挂 wantAgent） |
| M10-3 | Web 壳（学校门户/认证页） | — | 学校域名一律留在 App 内，不踢外部浏览器 | ✅ 2026-10-28：`WebEntryLogic`（`*.bit.edu.cn` 判定防后缀伪装）+ `WebServicesPage` 六个已验证入口（延河/教务/图书馆/一卡通/座位/统一身份认证）。非学校域名**不跳系统浏览器**，只提示 |
| M10-4 | 版本说明与更新引导 | — | 显示版本与更新说明，引导去商店而非自下载 | ✅ 2026-10-28：`AboutPage`（bundleManager 读版本、`rawfile/changelog.json` 更新说明、AGPL-3.0 与仓库地址）+ `VersionLogic`（预发布排序 `1.0.0` > `1.0.0-alpha.9`、坏条目逐条丢）。**页面内无任何下载/安装动作** |
| M11-1 | 全局搜索 | — | 输入课程/作业/楼栋能出结果；多词是与关系；空查询不猜推荐 | ✅ 2026-10-28 代码完成：`SearchLogic`（归一化含全角、打分前缀>包含>副标题>附加、分组顺序固定、空查询返回空）+ `SearchPage`（四类数据全来自本机缓存，不发请求）；课程结果 → 课表定位到该课所在周。36 条断言。**2026-10-28 真机已验**：输入「计算机」→「找到 8 个结果」，副标题是「综教B301 · 付莹 · 4-19周」（地点·教师·周次），空态诚实显示「当前可搜 64 条（全部来自本机缓存）」 |
| M11-2 | 通知分组 / 未读 / 清空 | — | 今天/昨天/本周/更早分组；未读只算已发出的 | ✅ 2026-10-28：`NotifyGroupLogic`（连续分组 + 未读 + `99+` 徽标）+ `NotifySeenStore`（已读位置单独存，清记录不丢阅读状态）+ 清空二次确认。59 条断言。真机未验 |
| M11-3 | 通知点击深链 | — | 点成绩通知进成绩页，点上课通知进课表 | ✅ 2026-10-28 代码完成：`NotifyDeepLink`（kind → 页签/独立页，页面**白名单**）+ `InstantNotify` 挂 `wantAgent` + `EntryAbility` 写 `ui_open_page` + `Index.onPageShow` 消费。⚠️ 排期提醒（reminderAgent）的深链未做。真机未验 |
| M11-4 | 存储与清理 | — | 只清缓存，不删设置与凭据 | ✅ 2026-10-28：`CacheIndex`（**白名单**，6 项；`score_snapshot`/`score_last_check`/凭据/主题/学期**不在**白名单）+ `CacheCleaner`（只删命中键）+ `CacheCleanPage`（勾选、含用户数据项二次确认、显示占用）。55 条断言（含「16 个敏感键一个都没被归入」）。真机未验 |
| M11-5 | 诊断信息页 | — | 一键复制环境信息，学号脱敏、不含凭据 | ✅ 2026-10-28：`DiagnosticsLogic`（10 行结构化 + `maskStudent`）+ `DiagnosticsPage`（复制到剪贴板）。⚠️ 单测抓到真 bug：5 位学号按 `len-5` 算星号会得到 0 个 ⇒ 等于没脱敏，已修为至少 1 位。真机未验 |
| M11-6 | 无障碍（可点元素可读） | — | 读屏能念出「课程/作业/底栏」的完整语义 | 🔄 2026-10-28 部分完成：课表块、DDL 卡、底栏、搜索行、楼栋卡、通知卡、缓存项已加 `accessibilityText`；**M12-4 补了成绩行 / 考试卡 / 我页三卡 + 统一文案层 `A11yText`**。2026-10-31 扫完最后四页：登录（三个输入框 + 底部返回）、座位（座位行「号码+空闲/状态」、底图点位「号码+可预约」、预约任务卡、筛选 chip 选中态）、班车（发车站/时刻表版本 chip 选中态）、空教室（校区卡「楼数+默认+已展开/已收起」、教学楼行展开态），文案一律走 `joinA11y` 跳空段。单测 58/58、构建过；真机四页渲染无回归。⚠️ **读屏朗读仍属未验**：`uitest dumpLayout` 不暴露 `accessibilityText`（`-e` 只支持 `uniqueId`），只能人工开读屏听 |
| M12-1 | 课表左右滑动切周 | M2-3 | 手往左=下一周、往右=上一周；竖着划/斜着划**不能**误切周 | ✅ 2026-10-28：`WeekNav`（`clampWeek` / `shiftWeek` / `swipeWeek` / `swipeDirFromAngle` / `weekLabel` / `weekA11y`）+ 网格 `SwipeGesture`；‹ › 按钮、右下角 FAB、滑动三处共用一份落点算法。**主逻辑之外的发现**：总周数未知时原写法会把「第 5 周」显示成「第 1 周」⇒ 改为只报当前周、不谈边界。53 条断言。**2026-10-28 真机已验**：左滑「周9→周10」、右滑回「周9」、竖直划动不切周（三条都实测）。**结论：SwipeGesture 没被 Scroll 吞掉** |
| M12-2 | 通知免打扰时段 | M7-2 | 静默期内的提醒不响；关闭时行为和以前一致；起止相同不等于全天静默 | ✅ 2026-10-28：`QuietHoursLogic`（跨零点窗口 `[start,24:00)∪[0,end)`、终点不含、`NaN` 窗口必须判无效）+ `QuietHoursStore`（与 `notify_settings_v1` **分存**）+ 设置页「免打扰」组（三档预设 + 解释文案）+ 排期器最后一道闸。**推迟而非丢弃**，但推迟后超过「事件仍成立」的预算就丢（迟到 8 小时的「还有 10 分钟上课」是假信息）。73 条断言（含「单测抓到 NaN 窗口会让午夜后整天静默」的真 bug）。**2026-10-28 真机已验**：开关打开后行内显示「23:00 – 07:00（次日）」、三档预设渲染、提示行「该时段内的提醒会推到 07:00，不会丢」；落库日志 `QuietHours saved enabled=true 1380-420` |
| M12-3 | 排期提醒点击深链（M11-3 遗留） | M11-3 | 点「上课提醒」进课表、点「考试提醒」进考试页 | ✅ 2026-10-28：`ReminderScheduler.toRequest` 里挂 `wantAgent`（`requestCode` 每条不同，同 code 会跳同一个落点），落点走 `routeOfKind` + `EntryAbility` 既有的白名单校验。⚠️ **SDK d.ts 有坑**：`ReminderRequest.wantAgent` 被标成遗留全局接口 `{pkgName, abilityName}`，新 API 的句柄静态类型对不上 ⇒ 用 `Object.assign` 绕，代码里有注释留证。挂不上只退化成「只开 App」，不影响发提醒。真机未验 |
| M12-4 | 无障碍文案统一 + 扫尾 | M11-6 | 布尔念中文；空字段不留「，，」；未读 0 说「没有未读」 | ✅ 2026-10-28：`A11yText`（`joinA11y` 跳空段 / `switchA11y` 布尔中文化 / `unreadA11y` 与 `99+` 同口径 / `moneyA11y` NaN 说「未知」不显示 0.00 / `progressA11y` 分母非法不编 / `chipA11y` / `spanA11y`）+ 成绩行、考试卡、我页三卡接入。33 条断言。2026-10-31 页面扫尾：登录/座位/班车/空教室全部接入（详见 M11-6 行）；四处新文案都走 `joinA11y`，没有手拼逗号 |
| M12-5 | DDL 排序切换（按截止 / 按课程） | M4-2 | 同一门课的作业能聚在一起；切换后记住档位 | ✅ 2026-10-28：`DdlSortLogic`（分区不变、已完成恒截止倒序、空课程名排最后、同截止按 `uid` 兜底保证不跳位）+ 未完成区标题右侧一个 chip（两档循环）。**中文课程名用 `localeCompare` 而非码点序**，所以单测只钉「聚拢/组内按截止/空名靠后/组次序=课程名排序结果」，不钉跨语言环境的具体次序。25 条断言。真机未验 |
| M10-5 | 备案 / 软著 / 上架 | 用户办 | 提交通过 | ⛔ 等用户 |

### M12 交互断链与离线体验（2026-10-28 第二轮「只改代码」）

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M12-6 | 台账纠偏：课表离线缓存 | — | 冷启动无网络也能看到上次课表 | ✅ **其实早就做完了**（`CourseCache` cache-first + 联网刷新，`SchedulePage` 首屏先上屏缓存并标「离线缓存 · N 分钟前」）。本行原来挂 ⬜ 是台账过期，2026-10-28 核对代码后改正 —— 不是新写的 |
| M12-7 | 台账纠偏：卡片时间列换行 | M8-1 | 4×4 卡上时间列不折成两行 | ✅ 已修（36vp → **54vp** + `maxLines(1)`，注释里留了真机实拍证据）。台账原挂「待修」系过期 |
| M12-8 | 通知权限入口 + 排期文案统一 | M7-2 | 「没授权」不能被显示成「已重排 0 条」 | ✅ **2026-10-28 真机发现并修复**：①`ensureNotificationEnabled()` 写了但**全仓零引用** ⇒ 用户只看到一行「系统通知未开」的小字，没有任何入口去开；已接成页面上一颗「开启通知」按钮（点后弹系统授权框，允许后自动重排）。②两个入口（提醒设置 / 免打扰）各写一份 if-else，免打扰那边漏了 `user_disabled`/`notification_disabled` ⇒ **「系统没授权」被显示成「已重排 0 条」**。已抽成纯函数 `NotifyStatusText.scheduleStatusText()` 共用，单测钉「每个 reason 都有专属文案且不许出现『已重排』」。③按错误码 1700002 单独计数，全被系统拒时说「本机可能不支持代理提醒」而不是「N 条发布失败」。36 条断言。**真机已验**三条分支（关总开关 / 未授权 / 系统全拒） |
| M12-9 | 楼栋索引课表为空（时序竞态） | M10-1 | 每栋楼显示「本机课表 N 门」 | ✅ **2026-10-28 真机发现**：见 M10-1 行。修复后真机确认「文萃楼I → 本机课表 2 门」「综合教学大楼 → 5 门」。**源码栅栏**防回归（`test-campusdir` 28 断言，故意拆红 3 条全红） |

### M13 安全与时序审查（2026-11-16，三条并行审查线）

| ID | 发现 | 严重度 | 状态 |
|---|---|---|---|
| M13-1 | CAS 探针把**活 SSO cookie 前 60/80 字符**打进 hilog + 屏幕；302 跳转 URL 带 `ticket=ST-...` 原样进日志 | 高 | ✅ 已修：新增纯函数 `corelogic/Redact.ts`（`cookieNames` 只给名字、`stripQuery` 去 query），探针页只报「长度+名称」；日志 URL 全过 `stripQuery`。**23 断言，故意拆红 6 条全红** |
| M13-2 | 成绩凭据保存时完整学号明文进 hilog；教务非 JSON 响应（登录页/WAF 页）整段原文落沙箱（会回显 PII） | 中 | ✅ 已修：`ScoreCredentialStore` 学号过 `BitLog.mask`；`SchoolService.parseJson` 落盘前 + 日志头都过 `redactPii`（抹 10 位学号/11 位手机号/敏感 query 值，保正文骨架供排查 403） |
| M13-3 | Android 借阅异常日志注释写「脱敏后再打」实际只 `take(80)` 截断，学号原样进 logcat（release 也执行）；诊断日志一键导出无脱敏 | 中 | ✅ 已修：data 层 `PiiRedact` + setting 层 `LogRedact`（JWT/Bearer/Cookie/ticket/学号/手机号），`LogExporter` 导出前统一过闸。Kotlin 各 4 断言 |
| M13-4 | `SeatMonitorPage` 的 `repo.init()` 异步回调晚于组件销毁时仍写 @State + 注册永不释放的订阅 | 中 | ✅ 已修：`destroyed` 标志拦迟到回调，`aboutToDisappear` 置位；**源码栅栏** `test-lifecycle` 钉住，故意拆红 1 条红 |
| M13-5 | `NotifyListPage` 的 `aboutToAppear` 与 `onPageShow` 双 reload 并发，未读徽标可被算成 0 | 中 | ✅ 已修：`reload(markSeenAfter)` 把「算 unread → markSeen」收进同一次调用（顺序不再跨调用）+ `reloadSeq` 丢弃过期结果；栅栏同上 |
| M13-6 | 搜索定位课程失败：`focusCourse` token 在找到课**之前**就被清空，若 `@Watch` 在 `load()` 填充 courses 前触发则永久失效；`@Watch` 初始化绑定通常不触发 | 中 | ✅ **2026-11-16 真机四次迭代才修对**：初版把兜底放 `applyMerged` → 被 `applySchedule` 的「今天所在周」覆盖（week=4→12）；改放 load 末尾 → 日志仍显示旧实例 @Watch 抢先消费 token、新实例 token 已空；加 loading 守卫仍不行（旧实例 loading=false）。**根因**：点结果 `router.replaceUrl(Index)` 会销毁旧 SchedulePage、新建实例，@Watch 在旧实例上先触发并清空 token。终修：**去掉 @Watch**，改由新实例 `load()` 末尾 + 壳内保活 `onWake` 两处消费。真机确认「周12 → 周4」+ 课程卡计算机视觉 + 详情周三3-5节。栅栏 18 断言（含「不许挂 @Watch」「onWake 有消费」「applyMerged/applySchedule 不许消费」），拆红验证过 |
| M13-7 | `ScoreCheckLogic.parse` 的 `1e20` 等有限但超 Date 范围时刻导致「NaN-NaN」；负数门数显示「已同步 -3 门课」 | 中 | ✅ 已修：`parse` 加 `new Date(at).getTime()` 有效性校验 + count 钳非负；`fmtCheckTime` 入口挡无效 Date 说「时间未知」。+5 断言 |
| M13-8 | **`NetAlertLogic` 整模块零引用**（网费<10元/流量270·300GB 提醒完全不生效）、**研讨间预约全链路死代码**（无法查看/取消）——与已修的 `ensureNotificationEnabled` 同型断链 | 高（功能） | ✅ 前半已修（M14-A）：校园网/借阅通知接线 + 用户开关 + 去重 + 直达页，证据 `harmony/evidence/m14-alerts-20261116/`；**后半研讨间仍暂缓**：wire 字段未真机核对，取消属对外副作用，必须用户在场确认 |
| M13-9 | 数值层其余防御缺口（CampusNetTraffic `append(NaN)`、SeatLogic 预约时段 NaN、DdlFormat NaN、CampusNetLogic 格式化 NaN） | 低 | ⚠️ 未修：上游 `numOrNull`/`decode` 正则已挡 NaN，现实可达性低；留档备查 |

### M14 功能迁移（2026-11-16，从 MIGRATION-CANDIDATES 的 A 档挑第一批）

| ID | 任务 | 判据 | 状态 |
|---|---|---|---|
| M14-A1 | 网费 / 流量即时提醒 | 仅在 `NetPage` 取到 `online` 时判定；余额 <10 元按本地自然日一次，流量 270/300 GB 每计费周期各一次；换周期（累计值回落）复位且当轮不补发；通知点击进校园网 | 🔄 真机已验：校园网详情页打开（235.2 GB / ¥20.01），日志 `ServiceAlertRunner net published=0 flow=none` ⇒ 接线执行且未误发（`device-19-net-page-real.png` / `device-hilog.txt`）。**阈值触发与通知弹出未验**：设备未达阈值，无法证伪。证据 `harmony/evidence/m14-alerts-20261116/` |
| M14-A2 | 图书馆借阅到期即时提醒 | 仅在 `current=ok` 时判定；loggedOut/failed/历史栏一律不判；正文不含书名；同书键只提醒一次；通知点击进图书馆 | 🔄 真机已验两层：`loggedOut` 时 runner 未触发（`device-20-lib-page.png`）；登录后 `cur=ok his=ok`、在借 0 本，日志 `lib alert ran=false reason=没有临期或逾期记录` ⇒ 成功取数路径 + 无对象不发（`device-25-lib-loaded.png` / `device-hilog.txt`）。**有临期/逾期记录时触发与通知未验**：账号当前在借 0 本。证据同上 |
| M14-A3 | 两项用户开关 | 提醒设置页可单独关闭；关闭后连去重标记都不写；即时开关不触发日程重排、不显示「已重排 N 条」 | ✅ 真机验：默认开、点关→关、退出重进仍关、恢复开；状态行「即时提醒设置已保存（不影响已经排好的上课 / 考试提醒）」。证据 `device-11-instant-toggles.png` / `device-13-net-toggle-off.png` / `device-15-persist-check.json` / `device-16-restored.json` |
| M14-A+ | 座位违约通知（A3） | 活 JWT 下核对 wire 字段；首次建基线、新增才通知 | ⬜ 暂缓：后端不可验，不靠推理接线 |
| M14-B | 研讨间查看 / 取消（A4） | wire 字段真机核对；取消必须用户二次确认 | ⬜ 暂缓：同上 + 对外副作用 |

**M14-A 的关键取舍**：流量与借阅的去重状态**不复用** `NotifySentStore` —— 那个表 14 天 prune，
复用会把「每计费周期一次」悄悄改成「每 14 天一次」，也会让同一本未还的书重复提醒。
新增 `InstantAlertStore` 两枚键，语义对齐 Android `netflow_alert` / `lib_due_alert`，不设过期。

### M15 工程地基（B3 先落地）

| ID | 任务 | 判据 | 状态 |
|---|---|---|---|
| M15-B3 | 通知已读快照 | 已读只认显式 `NotifyRecord.key`，不再用「上次打开时刻」；晚到/重排带回来的旧消息不误判已读；旧时间戳只迁移一次；快照有版本、上限 1024、单键原子写 | 🔄 代码 + 43 条单测 + 全量 62/62 套件 3157 断言 + `assembleHap` 成功（alpha.15 已装机）。真机深色模式验了通知页正常渲染、分组/排序正确、无 `ForEach` 撞键（`device-34-notify-alpha15.png`）。**已读标记路径未触发**：当前记录全无 `firedMillis`，`markKeys` 无键可标；未读清零/再进不复活仍只有单测。证据 `unit-alpha15.log` / `build-alpha15.log` / `hap-alpha15-md5.txt`；另修 alpha.14 的排序/重复键 bug |

**M15-B3 的关键取舍**：快照只存「读过哪些 key」，不存时间戳。时间戳语义无法区分
「晚到但时刻更早」和「真的看过」，而 key 是稳定的（重排只改显示字段），
新一次提醒必然是新 key ⇒ 未读不会被旧逻辑吃掉。上限 1024 是全局的，不按分类拆：
记录本身 14 天清理，1024 足够覆盖；超出丢最旧，宁可多显示一条未读，也不把列表锁死。

### M16 全功能对齐（2026-11-17 起，范围见 `FULL-PARITY-PLAN.md`）

| ID | 任务 | 判据 | 状态 |
|---|---|---|---|
| M16-1 | 统一登录：CAS 会话下沉 + 短信顺序修复 | 只复制 `sso/login` 域 cookie 到图书馆/一卡通罐；lib 无会话时用 `LOGIN_URL` 静默走一次 CAS；短信登录先建 jxzx 再快照 | 🔄 代码 + `test-sso` 25 条 + 全量 63/63 套件 3182 断言 + `assembleHap` 成功（alpha.16，MD5 `DD62D035EB66C6328AC9365131C8277E`）。真机已验降级路径：下沉执行（`seed jar=bit_lib/bit_card count=4`）、CAS 失效时一卡通明确未登录且不伪装余额 0、图书馆有效会话取数正常（`lib fetch ok ... n=0`）。**成功路径已验（2026-11-18 14:50–14:54，用户本人登录一卡通专用页）**：一卡通 `loggedIn=false`→`true`（余额 ¥154.22）、CAS cookie 下沉 bit_lib `count=4`、图书馆取数 ok 未要求单独登录、`aa force-stop` 真重启后教务/一卡通/图书馆会话全部从持久化恢复未 302。证据 `device-sso-success-hilog.txt`。**边界**：登录走一卡通专用页非 CAS 主登录页；图书馆本有独立会话，不能完全归因下沉；短信二验未触发。事件 `device-v17-sso-nfc-hilog.txt` |
| M16-2 | NFC MVP：能力探测 + UID/technology 诊断 | `@kit.ConnectivityKit` 三态检测；前台 readerMode 读 UID/tech/NDEF；无 NFC 有明确降级；只读不写 | ✅ 代码 + `test-nfc` 40 条 + 全量 64/64 套件 3224 断言 + `assembleHap` 成功（alpha.17，MD5 `3D7083DF4A31E808A76EBA7580843F8C`）。真机已验（2026-11-18）：三态显示「NFC 可用」、readerMode 注册成功（`NfcService reader started`）、贴卡出 UID `12 34 56 FA` 与 `IsoDep/NfcA/MifareClassic/NdefFormatable`、能力标签「CPU 卡（可 APDU）」「Mifare Classic」正确、停止读卡复原、深色渲染无撞键。证据 `device-49-v17-nfc.png` / `device-51-v17-nfc-scan.png` / `device-v17-sso-nfc-hilog.txt`。**未验**：NDEF 贴纸文本读取（当前卡 ndef=0）。扫到卡后「正在等卡」文案、重开读卡残留旧 UID 两处瑕疵已在 alpha.18 修复并真机复验（`device-55/56/57-v18-*`） |
| M16-3 | NFC 校园卡 APDU + 学号 | 移植 CardProbeLogic/StudentIdScan/BcdScan/CardIdentity；只读 APDU quickScan(0001~001F)；逐条 isReadOnly 闸门；6Cxx/61xx/6981 跟进；姓名(GBK)/学号(核对+疑似)/疑似日期/卡号候选 | ✅ 全量 68/68 套件 3373 断言 + `assembleHap` 成功（alpha.19，MD5 `1456CE888EDA5BA381894618A24675D4`）。真机已验（2026-11-18）：`probe done steps=50`，姓名「张小明」、学号（空=疑似/填=已核对，均 2020241355）、日期 `2028-08-30`+`2026-03-22 11:08:43`、卡号 `305420026`，深色清晰无乱码。证据 `device-63/64/67/69-a19-*` / `device-a19-probe-hilog.txt`。小瑕疵：填学号后键盘不自动收起（需按完成），不影响数据 |
| M16-5 | 6982 认证门只读研究 | 7 步只读探测（SELECT/READ/GET CHALLENGE），判定锁类型；无 EXTERNAL AUTHENTICATE(82)、不破密钥、不猜门后内容 | ✅ 全量 69/69 套件 3406 断言 + `assembleHap` 成功（alpha.20，MD5 `51B7CCB6C46B973B88E0C075FBBBC243`）。真机已验：目录内 `SELECT 0004`=9000、`READ`=6982、`GET CHALLENGE`=9000+8 字节随机数 `8B C4 ED A3 73 A0 27 3E` ⇒ **质询-应答型门**（非权限位）。证据 `device-73-a20-authgate-result*` / `device-authgate-hilog.txt` / `AUTH-GATE-REPORT.md`。MF 下 `SELECT 0004`=6A82（只在目录内存在），与 Android 历史记录有差异，报告已如实并列 |
| M16-4 | 话廊只读 | 四流/搜索/详情/评论/用户/关注/消息 | ⬜ 未开始（待用户提供社区 fake-cookie 票据；契约已调研齐全，代码可先做） |
| M16-6 | 深度只读 dump | MF 下 FID 0000~00FF + 目录 0010 下钻；逐段读到 6B00；6981 改读记录；6982 认证门跳过 | ✅ 全量 70/70 套件 3431 断言 + `assembleHap` 成功（alpha.21 正式包 MD5 `15861F9FCFB6A54201E297D0AB547E3D`）。真机已验：365 条流水、零掉卡、约 6 秒；`test-deepscan` 21 条、认证门跳过栅栏拆红验证。逐字节 `device-a21-full-dump.txt` 已并入 `NFC-CARD-REGIONS.md` §3.5（20 行非零数据；身份在 MF 与目录各存一份；SFI5/6/7 拿到字节但语义未证）。**只读**：不认证、不破密钥、不猜门后内容 |
| M16-11 | 话廊写操作（原误标 M16-5） | 发帖/图片/点赞/评论/举报/关注 | ⬜ 未开始（待用户提供社区 fake-cookie 票据后真机验） |
| M16-8 | 退出清空收拢成单点（#150 子集） | SessionStore.logoutAll() 覆盖全部会话 + 跨账号数据；页面只调一个入口 | ✅ alpha.23：`test-logout` 19 条栅栏（覆盖 7 处 + 页面不再逐条清 + 重新登录前单子系统清理保留），拆红验证：页面逐条清/漏清 store 均红。全量 74/74 套件 3528 断言。纯重构不改行为 |
| M16-9 | 版本检查 + 地图补校区 + 一卡通边界（#158/#156/#157） | 只读检查更新不下载；4 校区中心点可查证、无建筑不编造；流水说明 i北理 | ✅ alpha.23：`UpdateCheckLogic`+`VersionCheckService`+AboutPage 按钮（`test-updatecheck` 31 条）；`CampusCenters` 4 校区 + 无索引诚实提示（`test-campuscenter` 20 条）；CardPage 流水说明。**未验**：版本检查联网真机、地图新校区 UI。座位监控接口经核对为有意设计非 bug，不改 |
| M16-10 | 支付/闸机合规边界（#159） | 不给支付入口、不做闸机模拟，只保留说明 | ✅ 结论已定（不做）：NFC 页已写明「写卡/模拟刷卡/过闸机/支付不在范围内」，FULL-PARITY §6 已记录合规禁止。无代码改动（不给入口即正确） |
| M16-7 | Mifare Classic 全扇区只读 dump | 默认密钥 KeyA 逐扇区认证 + readSingleBlock；认证失败跳过不换密钥 | ✅ alpha.22 正式包 MD5 `8435C1696EDB94AF73EC3386F4C2AB8E`：新增 `ClassicScanLogic` + `test-classic` 20 条 + 全量 71/71 套件 3438 断言 + `assembleHap` 成功。真机已验：80 条流水（16 扇区 ×5）、块0=制造商块 `12 34 56 FA 89 28 04 00 90 10 15 01 00 00 00 00`、块1 全零，与 Android 基线 §2 逐字节一致，并入 `NFC-CARD-REGIONS.md` §2。栅栏拆红：写块调用/第二密钥均红。**只读**：不写块、不写 NDEF、不试其他密钥。取证时临时版导出尝试因设备锁屏中断，页面逐块 readout 已核对首尾块 + 全 80 条计数；正式版无调试打印 |

### M1 遗留（挂在最后，不影响主线）

| ID | 任务 | 依赖 | 验收判据 | 状态 |
|---|---|---|---|---|
| M1-5 | 短信二次验证续跑 | 用户在场 | 触发二验后输码能继续登录成功 | 🔄 代码在，未触发 |

### UI 迁移（对齐原版 BIT101；用户 2026-10-23 确认的顺序）

| ID | 页面 | 基准 | 验收判据 | 状态 |
|---|---|---|---|---|
| UI-81 | GridTokens 设计 token 层 | WarmColor.kt 1:1 + 外观设置页实证「清新青绿」 | 色值与 Android 源逐项一致（112 断言） | ✅ 完成（`281a7e9`） |
| UI-82 | 共享组件（GridCard/GridButton） | 原版 §5.1 卡片形态 | 组件测 95 断言 | ✅ 完成（`281a7e9`） |
| UI-83 | 首页 | ref-03 + UserScreen.kt | 卡片/按钮全 token 化 + 暗色真机截图 `evidence/ui83-home.jpeg` | ✅ 完成（`281a7e9`） |
| UI-84 | 课表页 | ref-01 + CourseScheduleCalendar.kt | 12 色块 + ink 竖条 + 今日列 peach + 调休 tint（104 断言） | ✅ 完成（`3461efe`） |
| UI-85 | 空教室页 | ref-07 + FreeClassroomSearch.kt | 三级折叠卡片化 + 教室项双色 + 校区分组（52 断言） | ✅ 完成（`2f87e7e`，已推远端） |
| UI-86 | 班车页 | ref-08 + TransportScreen.kt | M3 chip 语义 + 下一班 primaryContainer 卡 + 按小时分组 + 已发车分钟淡色（+11 断言） | ✅ 完成（`786c2ad`，已推远端） |
| UI-87 | 座位页 | ref-04/05 | 双 chip 视图 + 三卡列表 + 状态色对齐 SeatColors；监控面板 iOS 风→GridTokens | ✅ 1c1cab3 |
| UI-88 | 作业/DDL 页 | ref-02 | 分区标题单列表 + 紧急度混色卡 + 右勾选框 | ✅ cc94b20 |
| UI-89 | 我/设置 | ref-03/09/10 | 头像账号区 + 一卡通/校园网双卡横排 + 入口组；**palette 轴三套配色 + 切换接线** | ✅ 见摘要 |
| UI-90 | 框架 chrome（顶部 5 tab + 底部 6 项 + 各页 FAB 组） | ref-01~10 | Index.ets 切共享骨架；课表 5 键 / 空教室 2 键 FAB 补齐 | ✅ **外壳 + 课表 / 动态 / 空教室 chrome 已对齐**（顶部 5 tab / 底部 6 模块 / 图·网·话 占位；课表拆学期行+周导航行、5 颗 FAB、列头「周N」；动态页 1:1 ref-06 + 下拉刷新；空教室去标题/刷新钮、日期缩成一行小字、FAB = 刷新 + ⚙）。🔧 另修 **Scroll 顶对齐挂错节点**（11 页内容被垂直居中，含 DDL / 我 / 空教室 / 课表网格 / 班车），新增栅栏 `test-uiconventions`。**欠**：~~DDL「+ 新增 / 学士帽」、空教室「↑ 回到顶部」~~ → **2026-10-28 已做**（DDL 三颗 FAB + 本地新增/删除；空教室回顶 FAB + 下拉刷新）。~~我页入口组精简~~ → **已做（#91）**：入口组整组删除（原版 ref-03 无此组），「提醒设置」唯一入口先迁设置页「提醒」组再拆；账号区拆白卡改居中铺背景（UID/签名/粉丝鸿蒙无数据源不编造）；11 个 push 子页旧配色迁移 → **已做**（§14，待真机） |

> 基准：`harmony/ui-ref/MIGRATION-BASELINE.md`（安卓平板 adb 截图 + PIL 像素采样 + 源码双证，Warm 默认皮肤实证）。
> 每页流程：读原版源码定公式 → 切 gridTokens → 编译门 + 可证伪单测 →（鸿蒙手机连回后）真机截图归档。
> ⚠️ 后端服务器被封 ⇒ 需活 JWT 的页面（座位）真机验证不可行，只保结构与配色对齐，未验项如实标注。

---

## 5. 依赖与关键路径

### 5.1 关键路径（决定总工期）

```
M2-4 落库 ─┬─▶ M2-7 教学调整 ──▶ M7-2 提醒排期 ──▶ M8-1 课程卡
M2-2 网格 ─┘                        ▲
M3-1 空教室 ──▶ M3-3 自习卡 ────────┤
M4-1 eclass ──▶ M4-2 DDL ──▶ M7-1 ──┘
M9-1 JWT ✅ ──▶ M9-2 树 ──▶ M9-3 底图 ──▶ M9-4 预约 ──▶ M8-4 座位卡
```

**最短路径 = M2-4 → M2-7 → M3 → M4 → M7 → M8**。M5/M6 是旁支（不阻塞任何东西），M9 是独立支线。

### 5.2 可并行的三组（同一轮可一起推）

| 组 | 内容 | 为什么能并 |
|---|---|---|
| A | M3（空教室/自习） ∥ M4（DDL/动态） | 两个不同接口域，互不依赖 |
| B | M5（校园服务） ∥ M6（设置/深色） | 一个取数一个 UI，无交集 |
| C | M9（座位） ∥ 其他全部 | 独立后端（seatlib），JWT 已通 |

### 5.3 一次会话干一批（按用户偏好：一次性批量推进）

| 批次 | 内容 | 判据 |
|---|---|---|
| **B1（下一批，建议）** | M2-4 落库 + M2-7 教学调整 + M2-3 点验 | 飞行模式能看课表 + 补课日正确 + 切周生效 |
| B2 | M3 全套（空教室 → 自习卡 → 详情） | 自习卡在三种降级态下都不消失 |
| B3 | M4 + M5（DDL/动态 + 校园服务） | DDL 有真实截止 + 三张卡有真实数据 |
| B4 | M6 + M7（设置/深色 + 通知） | 深色对比度达标 + 提醒锁屏能弹 |
| B5 | M8 + M9（卡片 + 座位） | 卡片 4 页 + 座位能预约 |

---

## 6. 风险与阻塞

| # | 风险 | 现在状态 | 怎么验 | Plan B |
|---|---|---|---|---|
| R1 | CAS 登录页 Web 组件不渲染 | ✅ **已消除**（走纯 HTTP，比原方案更强） | — | — |
| R2 | seatlib TLS 只发叶证书 | ✅ 已解决（M1 用 CA 注入打通） | — | — |
| R3 | SSO 短信二验风控 | ⚠️ 未触发过 | 实测一次 | 用户去浏览器完成，等冷却 |
| R4 | `10.0.0.55` 校园网接口 | ✅ 开发机实测可达（2026-10-21，HTTP 200 + 真实 CSV）；⚠️ **手机侧明文 http 未验**（HarmonyOS 无 cleartext 开关，SDK 无相关配置项） | M5-2 真机连校园 Wi-Fi | 显示本月流量；断网显示「不在校园网」 |
| R5 | 卡片刷新配额（30min/50 次每天） | ⬜ 未验 | M8-5 观察 | `setFormNextRefreshTime` 最短 5min |
| R6 | 上架资质（备案/软著） | ⛔ 等用户 | 办理时知 | 先侧载自用 |
| R7 | AppGallery 是否要测试账号 | ❓ 无官方说法 | 提交时知 | 备只读演示账号 |
| R8 | eclass Keycloak broker 的 SameSite | ✅ **已消除**（2026-10-21 真机：抽得到 cookie、rcp 罐服务端认账，6 门课拿到） | — | — |
| R9 | 教务接口路径是黑盒 | 🔄 已部分破解（warmUp 是关键） | 逐接口验 | 对照 Android 抓包 |
| R10 | reminderAgent ≤30 条/应用 | 🔴 **2026-10-28 真机实测：这台机器上一条都排不进去**。8 条 publish 全报 `1700002 The number of reminders exceeds the limit`，但系统日志同时打出 `VerifyCloudCapability failed ... capability = reminder_capability` 与 `ReminderControl cn.bit101.next, notification not allowed`，上限被判成 `limit[0]` ⇒ **1700002 在这个机型上不等于「已满 30 条」，而是「本机不允许代理提醒」**。重启应用 / 重新授权通知后重试仍全失败（排除竞态与权限传播延迟） | M7-2 | 已做：UI 按错误码单独计数并如实说明「本机可能不支持代理提醒」；**待定**：是否改用 `notificationManager.publish` 定时降级（只能前台/定时任务触发，能力不等价，故未擅自实现） |
| R11 | Form Kit 能力边界（滚动列表） | ⚠️ 未验 | M8-1 | 降级为静态列表 |
| R12 | **USB 每 2~4 分钟掉线** | 🔄 已缓解 | — | 单次 shell 跑完整套 + `tools/run_*.sh` 重试脚本 |

**当前唯一硬阻塞**：无。设备在线（USB 不稳但可用），无等用户决策的事项。

---

## 7. 已付学费（别交第二次）

这几条是这轮真机踩出来的，写进路线图是因为它们会影响后面每一批的做法：

> 怎么读、什么时候该加一条、格式与编号规则 → [`docs/PUSH-README.md`](PUSH-README.md) §三（当前最后一条为 #29，下一条编 #30）。

1. **金智 jwapp 模块 API 在「应用配置未加载」时返回 403 而不是 401**。必须先 GET `getAppConfig` 做预热。判据陷阱：PC 无 cookie 是 401、带 cookie 是 403 —— 差一个「已认证但无权限」，只看状态码会误判成「会话过期」。
2. **`autoRedirect` 要按用途分**：phpCAS 链必须 `false`（code 藏在 302 Location 的 hash）；教务必须 `true`（index.do 首次就是 302→换票→回应用的正常链）。
3. **ForEach 用索引当键会复用旧空单元格**：首帧空列表 → 数据回来后前 N 个键没变 → ArkUI 复用空格子，而状态栏已经算出「本周 8 节」。键必须内容派生。
4. **hilog 单行会截断**（~1KB）：长正文写沙箱文件再 `file recv`。
5. **`MSYS_NO_PATHCONV=1` 时不能给 hdc 传 `/f/...` 绝对路径**，要 `cd` + 相对路径。
6. **[10-20] 「今日高亮」必须连周次一起判**：只比「星期几」时，翻到第 6 周周二那列也被高亮成今天。
   凡「今天相关」的渲染都要问一句：**用户现在看的是本周吗**。
7. **[10-20] 测试绿不等于被测到**：把表格补课正则拆坏后，`10/10 按周四` 仍绿 —— 因为正文文字兜底也能命中。
   ⇒ 有多条解析路径时，必须**为每条路径单独构造 fixture**（只留那条路径的输入），否则「拆坏看红不红」也测不出来。
8. **[10-20] 「当前学期」不能读「上次查看的学期」**：空教室页与自习卡都用课表缓存的 `loadLast()`
   推周次，用户看过 2025-2026-2 之后再进来，页面把今天算成「第 34 周」，查出来的空教室全错。
   ⇒ 缓存键必须带学期；**需要「当前学期」的地方一律现查 `getCurrentTerm`**，再用该学期的缓存省请求。
9. **[10-20] 降级路径用故障注入验，别用推理**：把接口路径临时改成不存在的 `.do`，真机确认「缓存不清屏 + 如实标注刷新失败」，验完还原。
   `svc wifi disable` 能关 Wi-Fi，但 `svc data` 不支持、`settings` 命令不存在 ⇒ **鸿蒙沙箱里无法完全断网**，故障注入是唯一可行手段。
10. **[10-20] ArkUI 的 `Scroll` 内容不足一屏时会**垂直居中**：不设 `.align(Alignment.Top)` 时，
    详情页标题下方会空出一大块（dump 实测差 419px）。凡「内容可能不满一屏」的滚动页都要显式顶对齐。
11. **[10-20] 降级态里 `card.detail` 与 `error` 常是同一句话**：两处都渲染就会在界面上重复一遍
    （真机看到「网络不通，查不了空教室」连着两次）。渲染前必须去重。
12. **[10-20] 颜色写死在页面里 ⇒ 深色模式无从下手**：130 处 `'#888888'` 这类字面量，
    上线前才做深色会变成全院重写 + 靠肉眼验。而且原有的 `#888888`(3.54:1)、`#AAAAAA`(2.19:1)
    在浅色下就**已经不达标**。⇒ 语义色 + WCAG 单测必须**先于**深色功能落地。
13. **[10-20] 课程色板有深浅两套，别写死 `false`**：`courseColors(index, isDark)` 被我固定成浅色板，
    深色模式下深底页面里冒出一片浅色块。它的 `ink` 字段本来就是配好的文字色，跟着主题走即可。
14. **[10-20] 登出只清 Prefs 是不够的**：`CookieRepository.create(id)` 是**进程级单例**，
    只删持久化数据时内存罐里的会话仍然有效 —— 真机表现：设置页显示「未登录」，自习卡却照样
    查出 `20 栋楼 / 231 间 / 14.6 秒`。它没有 delete API，只能把每条 cookie 覆盖成 `maxAge: 0`。
    ⇒ 三个罐（`bit_login`/`bit_cas`/`bit_school`）的 id 必须**统一到一处**，否则登出必漏。
15. **[10-20] 改一节作息要连隔壁一起看**：把第 1 节从 08:00-08:45 改成 08:30-**09:15**，
    就直接压到第 2 节（08:50 开始）⇒ 校验报「重叠」。这不是 bug 是约束，
    但**我的第一版测试数据就是这么写的** —— 校验器把它拦下来了，正说明它有效。
16. **[10-20] 「在本机能跑」≠「可重跑」**：`test-parser.mjs` 读仓库外的 `../../evidence/*.html`，
    原工作区恰好命中、`git clone` 出来必然红。⇒ **fixture 必须随仓库走**，且缺失时要明确 `exit 1`，不许静默跳过。
    判据只有一条：**在干净 clone 上跑一遍**。
17. **[10-21] `build()` 根部不许声明局部变量**：本编译器 UI 描述只认「根节点起手」——
    `const x = …` 写在 build() 第一行就报 `Rollup Error: Unexpected token` +
    「build method can have only one root node」，错误位置钉在声明行上。
    派生列表一律走取值方法（`shownList()`），`now` 在用到处现算。
18. **[10-21] 测试 fixture 的数字键必须带引号**：`JSON.stringify(0)` 产出 `0:` 不是合法 JSON，
    `JSON.parse` 直接失败（Android 侧 Kotlin 字符串 `"\"$index\":"` 天然带引号，搬测试时看不出来）。
    构造「真实响应」类 fixture 后要先 `JSON.parse` 自检一遍。
19. **[10-21] hdc 通道不跨 Bash 调用存活**（无线更明显，几分钟就 isDead）⇒ 每次调用先 `tconn`；
    `uitest dumpLayout` 的保存路径是**自动生成**的（`/data/local/tmp/layout_<ts>.json`），
    从输出里 grep 出来再 `file recv`；**recv 不能用 `/f/...` 绝对路径**（cd + 相对路径才行）。
20. **[10-21] 鸿蒙杀进程/重启 App**：`kill` 对 app 进程 `Operation not permitted`（shell 属主不同），
    要用 `aa force-stop <bundle-name>`；重启用 `aa start -a EntryAbility -b <bundle-name>`。
21. **[10-21] tap 后立刻 dump 可能还是旧页面**（切换动画 ~1-2s）⇒ dump 与点击放同一次调用序列，
    且每步 tap 后重新 dump 验证再点下一步；设置页开合面板时 Scroll 会位移，跨调用点必漂。
22. **[10-21] ⚠️⚠️ 没注册进 `main_pages.json` 的页面根本不参与编译 ⇒ `BUILD SUCCESSFUL` 是假绿**：
    M5-3 五个新文件（service/data/corelogic/两个 page）写完跑 `assembleHap` 报成功，实际 rollup
    只编译从入口可达的文件——页面没注册 = 不可达 = 一行都没编译过。装到真机点入口没反应，
    才发现 `router.pushUrl` 目标漏注册。⇒ ① **新增 .ets 页面必须同步注册并重新构建**；
    ② `tools/test-routes.mjs` 守卫（扫全部 pushUrl/replaceUrl 目标对照注册表 + 反向查文件存在），
    已注册进 run-tests.sh；③ **「构建成功」不等于「新代码被编译过」**，判据是守卫 + 真机点一遍。
23. **[10-21] 注释里不许出现 `*/*` 连写**：`Accept */*` 写在块注释里，`*/` 被当成注释结束符，
    后半截中文按代码解析，炸出一串 `Cannot find name 'X'` / `Unterminated regular expression`
    假错误（报错行号就在注释行）。字符串字面量里的 `*/*` 无害，只有注释里会中招。
24. **[10-21] ArkTS 的 JSON 处理只能走项目既有模式**：`unknown` 类型被禁（arkts-no-any-unknown），
    要用 `JsonValue`（SchoolModels.ts）+ `str/num/objOf/arrOf`；`Object.values` 没人用过（返回
    any[] 有风险），遍历 Record 用 `Object.keys` + 下标；`catch (e)` 后 `(e as Error).message`
    是既有写法；`in` 操作符项目里零使用，判字段存在用 `obj[k] === undefined`。
    **Node 单测（transform-types）证明不了这些**——测试照跑 68 条全绿，ArkTS 编译器照样拒。
25. **[10-21] ForEach 的 keyGenerator 只能单参**：`(rec, idx?) => …` 双参写法在本编译器下
    连环报 `';' expected`（报错位置还漂到几十行外的容器闭合处）。照 DdlPage 的
    `(e: DdlEntry) => e.uid` 单参写法即可。
26. **[10-22] ⚠️⚠️⚠️ 全仓 ArkTS 合规扫描（自检）：Node 单测全绿 ≠ 能编译**，一次性修掉 31 处错误级语法：
    本机无 DevEco（`AppData/Local/Huawei/Sdk` 只剩 productConfig.json 空壳）+ CI 只跑 Node ⇒
    **鸿蒙仓从来没有过一次可信的 ArkTS 编译门**。按官方《从 TypeScript 到 ArkTS 的适配规则》逐类扫 + 修：
    ① `unknown`/`any`（arkts-no-any-unknown，10605008）22+3 处 → JsonValue idiom（SchoolModels
    `str/num/objOf/arrOf`，与 LibBorrowLogic/ScoreLogic 一致）。⚠️ 两个坑：`Record<K,V>` 下标类型是
    `V | undefined`（标注必须带 `| undefined`，strictNullChecks 会拒）；typeof 守卫后**仍需 `as`**
    （不依赖编译器窄化）。② `delete`（arkts-no-delete）NotifySentStore.prune → 重建新 map。
    ③ 解构赋值（arkts-no-destruct-assignment，10605069）5 处 → 索引/临时变量。
    ④ `globalThis`（SeatTaskStore 的 prefs hack，ArkTS 禁 globalThis）→ Prefs 封装（顺带消灭 `as any`）。
    ⚠️ **基线 tag 反证**：`h-v1.0.0-alpha.1` 编译图里就带 14 处 unknown + 11 处 as const + 3 处解构，
    与「assembleHap 已实测通过」的历史记录**矛盾** ⇒ 那条「通过」不可信（大概先行于这些文件或未真编），
    **不能当编译门**。唯一判据仍是 DevEco/真机 assembleHap。
27. **[10-22] as const / 字面量类型清理（第 26 条续）**：`as const`（arkts-no-as-const，10605142）
    11 文件 19 处 + `(typeof X)[keyof typeof X]` 16 处 + 裸字面量联合（WireSeatStatus /
    CasLoginService.LoginStatus，arkts-no-string-literal-type）全改 **string/number enum**。
    ① **官方口径**：字面量联合 `"A"|"B"` 也禁（不止 as const）⇒ union 方案不可行，enum 是唯一正路。
    ② **Node 链切换**：`--experimental-strip-types` **不支持 enum**（实测两版本都报错）⇒
    全链改 `--experimental-transform-types`（22.7+，实测 string enum 运行时值 === 原字符串，
    旧测试传字符串照跑绿 ⇒ **行为零变化**，测试文件零修改）。③ **test-enums.mjs 88 条锁定每个
    enum 成员运行时值**（防 value drift；单测传字符串绿证明不了这个）。④ 消费方只有成员访问
    `X.A`（enum 语法兼容）+ 6 处字符串比较（SeatPage/EclassActivityPage/WidgetPage/SeatApiLogic 内部）。
    ⑤ ⚠️⚠️ **compile-probe 自己是假绿受害者**：原探针用字符串字面量喂 enum 参数
    （`isFree("AVAILABLE")`）——Node 跑得过、ArkTS 编译必拒 ⇒ 探针全部改 enum 成员传参。
    ⑥ ⚠️ **SeatReservationLogic/SeatMonitorLogic 零 import**（⇒ SeatModel/SeatTask 不在编译图，
    enum 改造不会被编译器验证）⇒ probe 补拉 SeatModel/SeatTask/SeatReservationLogic 进编译图
    （SeatMonitorLogic 依赖 SeatTaskStore→@kit 链，Node probe 吃不了，留待 M9-8 接线）。
28. **[10-30] ⚠️⚠️ 「本机单测绿」不等于「CI 绿」：先把栅栏的读法改成平台无关的**。
    `test-uiconventions` 按 `'\n'` 切源码，本机 14 个 `.ets` 是 CRLF 工作副本（入库是 LF）⇒
    行尾残留 `\r`、`\{$` 匹配不上 ⇒ **本机悄悄漏扫这些文件里的 `Scroll()`，Linux CI 全扫**。
    CI 因此从 10-26 红到 10-30（20+ 次，无人发现），本机却一路绿。改按 `/\r?\n/` 切后立刻复现真 bug：
    `SeatMonitorPage.ets:345` 的 `Scroll` 有 `layoutWeight(1)` 缺 `.align(Alignment.Top)`（第 10 条同类）。
    ⇒ ① 读源码的脚本一律 `/\r?\n/`；② 工作副本 CRLF ≠ 入库 LF，别拿本机绿当结论；
    ③ 拿两套换行各跑一遍，或用 CI 复核。**顺带**：本仓库 job 日志要 admin 权限才读得到（403），
    唯一能匿名取证的通道是 **check-run annotations**；CI 失败时必须 `echo "::error::…"` 把失败套件
    与明细行打出来（`.github/workflows/test.yml` 已接），否则远端红了只能干瞪眼。
29. **[12-15] 推送报 `CONNECT tunnel failed, response 502` 时，先分清「代理隧道」还是「权限/仓库」**：
    `gh auth status` 已登录 + `curl -x <本地代理> https://github.com/<owner>/<repo>.git/info/refs?service=git-upload-pack`
    返回 `200` ⇒ 就是代理到 `github.com:443` 的 CONNECT 隧道不稳，不是凭据问题；`env -u ...` 去代理直连也会
    `Could not connect to github.com:443`（本机直连本就不通），SSH 22/443 虽能握手但 `id_ed25519` 未注册
    （`Permission denied (publickey)`），别把它当兜底。**解法：显式给 git 指定当前本地代理重推** ——
    `P="${HTTPS_PROXY:-$HTTP_PROXY}"; git -c http.proxy="$P" -c https.proxy="$P" push origin HEAD:refs/heads/main`；
    ⚠️ **端口每次会话可能变（见过 64691→50142），禁止写死端口**，要从环境变量取。推完必须用
    `git ls-remote origin refs/heads/main` 对 SHA、`git status -sb` 确认无 `[ahead N]` 才算真推到。
    完整过程见 `docs/push-20261215.md`。

---

## 8. 版本管理（git）

**仓库位置**：`harmony/BIT101-harmony` 是**独立 git 仓库**（2026-10-20 建立）。
与 Android 的 `BIT101-seat` 物理隔离 —— 两条发布线、两套号段、两套 tag，互不影响。

**号段纪律（与 Android 完全隔离）**：

| | versionName | versionCode | tag |
|---|---|---|---|
| 鸿蒙线 | `1.0.0-alpha.N` | 自 1 起 | `h-v1.0.0-alpha.N` |
| Android 稳定线 | `1.11.x` | 92/93… | `v1.11.x` |
| Android 功能线 | `1.12.0-alpha.N` | 1001+ | `grid-alpha-N` |

⚠️ **每出一个包就 `versionCode +1`**，不分新功能还是修 bug（Android 线栽过：十批修复没改号，与已装包撞号）。

**已入库基线**：`h-v1.0.0-alpha.1`（`2df7790`，code=1）—— 真机可运行范围：登录 → 课表 → 空教室 → 自习卡 → 班车 → 考试。
`h-v1.0.0-alpha.9`（`a01d955`，code=9）—— 2026-10-27 发版：signed HAP 构建成功（1,329,839 bytes），单测 36/36 套件 2103 断言绿；内容含 #90 外壳 + 课表/动态/空教室 chrome 对齐 + Scroll 顶对齐等真机修复。⚠️ 发版当刻 USB 掉线（hdc `[Empty]`），真机安装验证未完成。

**提交纪律**：
- 显式列路径，禁 `git add -A`（除非是首次建仓，且已 `--dry-run` 核对清单）
- 提交前 `git status` 数条数；提交后 `git log --oneline -1` 复核
- **代码与证据分开**：`harmony/evidence/` 在仓库外（证据体积大、含截图），仓库只放源码 + 单测 fixture

**`.gitignore` 里两条不能想当然的规则**（都是差点埋雷的）：
- ❌ 不能忽略 `*.pem`：`entry/src/main/resources/rawfile/seatlib_tls_intermediate.pem` 是运行必需的 TLS
  中间证书，忽略了能编译通过、但 `loadCaPem` 静默降级空串 → TLS 握手失败（典型「降级后看起来也正常」）
- ❌ 不能用全局 `*.png`：`entry/src/main/resources/base/media/{startIcon,background,foreground}.png` 是 app 图标与启动图

**本地签名配置用 skip-worktree 挡着**（2026-10-21 补记）：本机 `build-profile.json5` 加了
`signingConfigs`（含 `.p12` 路径与口令，装真机必需），并对该文件设了
`git update-index --skip-worktree build-profile.json5` ⇒ `git status`/`git diff` 永远看不见它，
提交时不可能把凭证带进公开仓库。**远端与 `HEAD` 里 `signingConfigs: []`**。
⚠️ 换机器/重新 clone 后要重加签名配置并重设 skip-worktree；看到「status 干净但文件内容对不上」
先查 `git ls-files -v | grep '^S'`，别以为是 git 坏了。

**远端**：✅ 已配置 → **https://github.com/Star2121-1/BIT101-Harmony**（PUBLIC，默认分支 `main`）。
独立仓库，不塞进 `BIT101-S` 的分支 —— 两者源码结构完全不同，混在一个仓库会让 diff/review/CI 都变脏。

推送纪律：
- 日常 `git push origin main`；**`main` 之外还要显式 `git push origin --tags`**（`--push` 只推分支）
- 打 tag 前先确认它指向**能通过全部验收**的提交：`h-v1.0.0-alpha.1` 曾一度指向 fixture 修复之前的提交
  （那次 clone 出来 `test-parser` 必红），后来重打到修复提交上 —— **tag 是承诺，不是书签**
- 推前跑一遍敏感词扫描（学号/密码/真实 JWT/`ST-` 票据/私钥）；假票据 `ST-123456-abc` 属测试样例，可留

**CI（GitHub Actions，`.github/workflows/test.yml`）**：每次 push（**所有分支**，不只 main）跑两步：
1. `bash tools/run-tests.sh` 全部套件（当前 58 个 / 3017 条断言；断言条数由脚本自己统计，CI 不手抄）
   —— 不需要 HarmonyOS SDK，所以公开 runner 跑得动
2. **关键资源检查** —— TLS 中间证书在位；**图标三件套两处 × 三个全部验维度**（AppScope+entry，边长 ≥64；2026-10-24 堵 1x1 占位图漏检，见 `055a66f`）

> ⚠️ 原配置写成 `branches: [main]`，结果自检分支推上去压根不触发 CI，白等一轮。**功能分支也要跑**。
>
> **远端红了怎么查**：job 日志要仓库 admin 权限（匿名 `GET /actions/jobs/{id}/logs` → 403），
> 唯一匿名可读的是 **check-run annotations**（`GET /repos/{owner}/{repo}/check-runs/{id}/annotations`）。
> 所以单测 step 失败时会 `echo "::error::…"` 打出失败套件 + `FAIL`/`违规`/`entry/src/main/ets/` 明细行
> （`0bd93c1` + `050843e`）。**本机绿 ≠ CI 绿**：2026-10-30 的 CRLF 漏扫事故就是这么瞒了 4 天
> （详见 §7 第 28 条）。

**CI 守卫做过故意拆坏检验**（不然「CI 绿」可能只是检查写反了）：
开 `ci-selfcheck` 分支 → `.gitignore` 加 `*.pem` + `git rm --cached` 证书 → 推送：
单测 step `success`、**「关键资源」step `failure`**，日志 `❌ 缺 TLS 中间证书（运行期会静默降级）`。
验完即删该分支（远端 run 记录保留为失败，属于检验成本）。⇒ 守卫是真的，不是摆设。

**验收方式（唯一能证伪的办法）**：干净 `git clone` → 跑全部单测 → `assembleHap`。
2026-10-20 实测（本地 file:// clone 与 GitHub HTTPS clone 各一遍，结论一致）：
clone 出 88 个文件，`test-parser/teaching/edges/shuttle` 全 `exit=0`（31+50+40+30 = 151 条断言），
`BUILD SUCCESSFUL in 40s`，且 HAP 内 `resources/rawfile/seatlib_tls_intermediate.pem`（2926 bytes）在位。
GitHub clone 另验了行尾：`.sh`/`.ts` 均为 `w/lf`、0 个 CR（`.gitattributes` 生效，否则 Linux/CI 上 `bad interpreter: /bin/bash^M`）。

**本文件的位置**：已从 `harmony/ROADMAP.md` **移入仓库** → `docs/ROADMAP.md`（2026-10-20）。
一份文件、一个位置、一份历史；原路径只留一行指针文件，避免两边不同步。
`harmony/evidence/` 仍留在仓库外（体积大、含截图，属当次验证产物，不是源码）。

**文档分工**（记住这一条，别新开第四份）：

| 文件 | 作用 |
|---|---|
| `docs/ROADMAP.md`（本文） | **进度台账**：做什么、做到哪、怎么算做完 |
| `harmony/harmony-plan-2026-10-19.md`（仓库外） | **范围/架构/契约依据**：A 范围 / B 架构 / C 契约 / E 风险 |
| `README.md` | **对外门面**：这是什么、怎么构建、不支持什么 |

冲突时：**范围看计划，进度看本文**。

---

## 9. 进度统计

| 阶段 | 任务数 | ✅ | 🔄 | ⬜ | ⛔ | 完成率（不含⛔） |
|---|---|---|---|---|---|---|
| M1 遗留 | 1 | 0 | 1 | 0 | 0 | 0%（短信二验从未触发） |
| M2 课表 | 10 | 10 | 0 | 0 | 0 | 100%（M2-8 覆盖层 2026-10-31 真机验） |
| M3 空教室/自习 | 5 | 5 | 0 | 0 | 0 | 100%✅ |
| M4 DDL/动态 | 5 | 5 | 0 | 0 | 0 | 100%✅（M4-5 作业来源已做） |
| M5 校园服务 | 5 | 1 | 4 | 0 | 0 | 20%（4 项代码完、欠真机） |
| M6 设置/外观 | 5 | 5 | 0 | 0 | 0 | 100%✅ |
| M7 通知 | 5 | 0 | 5 | 0 | 0 | 0%（逻辑与管道全完，欠真机；代理提醒本机被禁） |
| M8 卡片 | 6 | 3 | 3 | 0 | 0 | 50%（M8-1/5/6 代码完，M8-2/3/4 页签空态） |
| M9 座位 | 8 | 2 | 5 | 1 | 0 | 25%（逻辑+契约+UI 全建；M9-7 研讨间 UI 暂缓） |
| M10 周边/上架 | 5 | 4 | 0 | 0 | 1 | 100%（不含 ⛔ 上架资质等用户） |
| M11 搜索/工具 | 6 | 5 | 1 | 0 | 0 | 83%（M11-6 文案已扫完，读屏朗读仍属未验） |
| M12 交互断链 | 9 | 9 | 0 | 0 | 0 | 100% |
| UI 迁移 | 10 | 10 | 0 | 0 | 0 | 100%（#81~#91，含子页细节欠账） |
| **合计** | **80** | **58** | **20** | **1** | **1** | **≈73%** |

> 统计时点 **2026-10-30**。数字由 §4 行首标记**直接计数**（脚本可复核），2026-10-30 起同时计入 M11/M12 新增行。
> ⚠️ **M14-A 三条（2026-11-17）暂不整体并入下表**：A3 开关已真机 ✅；A1/A2 已验「接线执行、成功取数、无对象不发、loggedOut 守卫」，
> 但阈值/临期触发与通知弹出缺数据不可证伪，仍按 🔄 计。别把「编译过了」或「没误发」当「完整验收」。
> M15-B3 验了通知页深色渲染/排序/无撞键，但“已读标记”因当前无已发记录未触发；全量套件数 **62/62 / 3157 断言**（见文首 alpha.15 行）。
> ⚠️ **口径警告**：本表 ✅ 只代表「代码 + 单测 + 编译完成」，**不代表真机已验**。§4 里至少 10 行 ✅ 的正文明确写着「真机未验」：
> M2-7b / M10-2 / M11-2 / M11-3 / M11-4 / M11-5 / M12-3 / M12-5 / UI-90（子页）；另有 M11-6（读屏朗读未验）、
> M10-3/M10-4（无真机记录）、M8-5（自动刷新节奏未观察）。真机欠账以行内文字为准，**不要拿本表的 ✅ 对外报喜**。

> 历史快照（2026-10-27 00:45，UI 迁移 #81~#90 完成时）：外壳 + 课表 + 动态页 1:1 ref-06 + 空教室去多余 chrome，**真机逐页验过**，截图 `harmony/evidence/ui-6x-*`。三个系统性修复：①**8 位 hex alpha 在前**（`#AARRGGBB`）；②**Scroll 顶对齐挂错节点**（13 页内容被垂直居中）；③**11 个二级页迁到 gridTokens**（此前切皮肤对二级页不生效）。栅栏新增 `test-uiconventions` / `test-gridcontrast` / `test-pairstyle`。另修**开屏（启动窗）**：原为「白色底 + 中间一个橙色方块」（`startIcon.png` 是不透明合成图、底色写死 `#FFFFFF`），改为全屏品牌橙 `#FF9A57` + 透明底抠图鸽子，栅栏 `test-splash`，已真机抓帧验。当时全量 39/39 套件 2232 断言绿。⚠️ **②③ 只在编译+静态栅栏层面验过，无真机截图**（手机取走）；待验清单见 MIGRATION-BASELINE §14.6。我页入口组已删 + 账号区拆白卡（#91，真机已验，`evidence/ui-91-*`）。

> 注：M0/M1/M2-1 已完成的工作（约 15 人日）在表里已折算进 M2-1/M2-2/M9-1 三行，不另计。
> 「完成率」按任务数算，**不按工作量算**——M2-4/2-7 这类任务的工作量远大于 M2-9。

---

*下次更新时：改 §4 对应行的状态 → 在「验收判据」旁补证据路径 → 重算 §9。不要新开文档，不要只在会话里说「已验」。*
