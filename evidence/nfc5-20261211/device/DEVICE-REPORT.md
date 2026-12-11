# NFC5 增量 · 真机验收报告（alpha.72）

> 判据脚本：`evidence/nfc5-qa-20261211/check-nfc5-device.py`（32 条：A1–A9 / B1–B6 / C1–C7 / D1–D6 / E1–E4）
> 证据目录：`evidence/nfc5-20261211/device/`
> **结果：25 PASS ／ 0 FAIL ／ 7 PENDING** → 脚本退出码 **2**（有 PENDING，**不等于通过**）

图例：✅ PASS（有证据）／⏳ PENDING（**没验到，不写成通过**）／❌ FAIL（判据不成立，本轮 **0 条**）

## 1. 环境与版本

| 项 | 值 |
|---|---|
| 设备 | `4CY9K25614019980`（hdc 3.2.0f，屏 1224×2776） |
| HAP | `entry-default-signed.hap` 6,212,444 B / MD5 `a234627fcd3e49c3d078798ab0e16292` |
| 安装 | `hdc install -r`（**未 uninstall**，用户数据保留）→ `install bundle successfully` |
| 装后版本 | `bm dump -n cn.bit101.next` → **applicationInfo.versionCode = 72 / 1.0.0-alpha.72** ✓（非 appQuickFix 的 0） |
| hdc 路径 | `F:\Agent_Work\BIT-102\harmony\clt\command-line-tools\sdk\default\openharmony\toolchains\hdc.exe`（**不在 PATH**） |
| 被测卡 | 校园卡 UID `77:75:**:**`，`IsoDep / NfcA / MifareClassic / NdefFormatable`，双界面 CPU 卡 |

### 环境坑（下一轮直接照用）

1. **y∈[2674,2776] 中央三个按钮是系统导航栏**（x 274–949）；App 自己的底栏在 **y≈2604-2674**（x 中心 102/306/510/714/918/1122）。点底栏必须落在 2604-2674。
2. `uitest dumpLayout` **不暴露 NfcPage 顶栏标题**（Row 里只有「‹ 返回」「刷新」两个 Button，中间那个 `Text('NFC 校园卡')` 不在树里）→ 判"同一页"只能靠五区块 + 开关态。
3. `hdc shell` 是 **uid=2000(shell)、无 root**，读不到应用沙箱 Preferences → A1/B5/B6/E1 按 PRD 的 **UI 判据**判，prefs 仅作可选交叉验证。
4. **卡片在场时 `停止读卡 → 开始读卡` 会重新注册 readerMode 并再次投递** —— 这是本轮能"自己驱动"全部读卡模式的关键（`drive_mode.py`）。
5. `hilog -r` **只在流程开头清一次**：中途清会丢落点日志（第一轮 A2/A6 就是因此没留证，后来重跑才补上）。
6. hdc 控制台把中文 label 显示成 `璇捐〃`（课表）是 **GBK 显示问题**，同一条日志的 `Index nfc tap -> timetable` 是正确的，**不是源码 bug**。

## 2. 逐条结果（32 条）

| # | 判据 | 结果 | 一手证据 |
|---|---|---|---|
| A1 | 全新装：开关默认关 + 未存卡置灰 + 下一步指引 | ✅ | `layout-03-nfcpage-top.json`：Toggle `enabled=false`、文案「已关闭」、指引「还没认下你的卡：先到下面『读卡诊断』点『开始读卡』…」；存卡后 `layout-seg2-saved-top.json` 里 Toggle 变 `enabled=true` 且仍「已关闭」（默认关但可点） |
| A2 | 同一张卡、不同目标两次贴卡落不同页 | ✅ | 目标 `seat` → `layout-a2-land-seat.json`「座位预约」+ `hilog: content=seat`；目标 `timetable` → `layout-a2-2-land-timetable.json`「课表」+ `hilog: content=timetable`（**≥2 个不同 contentId**） |
| A3 | 非本卡零反应 | ✅ | 第二张卡（公交卡/门禁卡）**UID `E7:1B:**:**`**（≠ 本人卡 `77:75:**:**`）。两次独立投递（首次离页注册 + Home/回前台重新注册）都只见 `NfcTapService tap ignored uid=E7:1B:**:**`，**没有** `Index nfc tap ->` 行（全日志 10 条跳转行都在该卡出现之前，行号 80–209 < 247）；两次贴后 dump 仍停在原页（`layout-a3-1-after-foreign.json` / `layout-a3-2-after-foreign-2nd.json`，都在「账号设置」索引页）。零 toast / 零震动另有静态支撑：`service/NfcTapService.ts`+`NfcService.ts` 内 `showToast|promptAction` 命中 0，全仓 `vibrator|startVibration` 命中 0 |
| A4 | 未登录先落登录页 | ⏳ | 主理人裁决**不做**：需登出清教务会话 + JWT，之后无法代登录 |
| A5 | 与诊断页互斥 stop(tap)→start(tap) | ✅ | 进页 `reader stopped owner=tap reason=stop(tap)` + `sync fg=1 page=1 enabled=1 card=1 owner=none action=stop`；离页 `stopped owner=page` → `reader started owner=tap` + `action=start`；**页内读卡照常**（50 步 / 365 条 / 80 条都读到） |
| A6 | 退后台 stop / 回前台 start | ✅ | `layout-a6-1-background.json` + `hilog: fg=0 … action=stop` + `stopped owner=tap`；回前台 `fg=1 … action=start` + `reader started owner=tap` + 立即命中（`content=timetable`）；后台窗口内**无任何 tap 记录**（卡片全程在场） |
| A7 | 关开关不监听、贴卡无反应 | ✅ | `layout-seg4-toggle-off.json`「已关闭」；`hilog: sync fg=1 page=1 enabled=0 card=1 owner=none action=none`，返回首页后卡片仍在场但**零跳转** |
| A8 | UID 归一化（带分隔写法仍命中） | ⏳ | 需写沙箱 prefs，`hdc shell` 无 root 写不进；归一化由 `test-nfctap` 78 条（含 `'77:75:**:**' → '7775****'`）覆盖 |
| A9 | 风险文案真机可见 | ✅ | `layout-03`：「卡号（UID）是公开值…这是图方便，不是加安全，不跳过任何登录验证」 |
| B1 | 两入口同一页 | ✅ | 设置索引入口（`layout-03`+`layout-04`）vs 页面与查找入口（`layout-06`+`layout-09`）：五区块齐全、③ 开关态一致（标题不被 dumpLayout 暴露，已注明） |
| B2 | 五区块 ①②③④⑤ 顺序 | ✅ | 拼接遍历序 `[12, 22, 31, 59, 210]`（整节点相等匹配；子串匹配会被 ③ 指引里提到的「读卡诊断」误导） |
| B3 | 无 NFC 机型 5 区块仍渲染 | ⏳ | 只有一台带 NFC 真机，无无-NFC 设备可验（主理人裁决 PENDING） |
| B4 | 读卡能力零回退（五模式） | ✅ | 快速读：姓名 **高**** / 学号 **1120****55（已核对）** / 卡上日期**（疑似）**偏移24：2028-08-30、偏移16：2026-03-22 11:08:43 / 卡号候选 2004****79 / `共 50 条命令，其中 6 条拿到了数据`；6982：`判定=质询-应答型` + 已知 3 条 + 未知 3 条（`layout-seg2-authgate-detail.json`）；深度 `lines=365`；Classic `lines=80`；基础轮 `PSE→9000` + `PPSE→6A82`（`layout-seg2-firstround-detail.json`） |
| B5 | 忘卡：② 空态但 ④ 学号仍在 | ✅ | `layout-seg5-after-forget.json`：「还没认下你的卡」+ 输入框仍在 `1120****55` + ③ Toggle 重新置灰 + **③ 目标页仍是 `timetable`**（顺带证明 `forgetCard` 没碰 `nfc_tap_*`） |
| B6 | 重启后名片/学号/开关/目标页保持 | ✅ | `layout-b6-relaunch.json`（force-stop 后重启）：② 已认下的卡：高** · 学号 1120****55 · 卡号 2004****79、③「已开启（仅 App 在前台时监听）」、③ 当前落点：timetable、④ 输入框 `1120****55` |
| C1 | 单测：decode 正例 | ✅ | 独立跑 node（**不读**工程师的用例）：`to=schedule|seat` → `schedule|seat` |
| C2 | 单测：反例一律空串 | ✅ | 6 条反例（外部 URL／缺 to／空 to／非白名单／别路径／空载荷）全 `''` |
| C3 | 单测：白名单漂移守卫 | ✅ | `whitelist()` == `NAV_MODULES+SCHEDULE_TABS`（11 项逐项相等） |
| C4 | 真机：贴纸目标名正确 | ⏳ | 用户确认**没有 NDEF 贴纸**，缺实物（主理人裁决 PENDING；N09 靠 C1–C3 + C6 撑） |
| C5 | 外部 URL 贴纸无跳转 | ⏳ | 同上，缺第二张贴纸 |
| C6 | 写方向栅栏 + ⑤ 无写按钮 | ✅ | 源码 `writeNdef|writeNdefMessage|NdefFormatable.format|pendingWrite` 命中 **0**；⑤ 只有「本应用只读贴纸：不写贴纸、不格式化贴纸」 |
| C7 | 页面明写「仅前台可用」 | ✅ | `layout-04`：「贴纸快捷仅在 App 前台可用：App 没运行时，系统不会把贴纸交给本应用」 |
| D1 | 仅快速读时复制入口可见 | ✅ | `layout-seg1-quickread.json` 有「复制诊断文本」；点后剪贴板确实拿到完整导出（见 D4 的粘贴取证） |
| D2 | 深度展开后 M == N | ✅ | 默认「显示 20/365 条」→ 点「展开全部」→ **「显示 365/365 条」**（`layout-seg2-deep-expanded.json`） |
| D3 | 快速读折叠带具体条数 | ✅ | 「共 50 条命令，其中 6 条拿到了数据（只读，不写卡）」 |
| D4 | 导出：日期疑似 / 说明与学号分行 | ✅ | `dump-text.txt`（复制→粘贴回输入框取出，5680 字）：`学号（已核对）: 1120****55` 与 `学号核对说明: 分段形式（3 段，2 个分隔符），偏移 10` **分两行**；`卡上日期（疑似）`；学号位置无说明文字 |
| D5 | 读不到卡时显式「未识别 / —」 | ⏳ | 需要一张"读得到但认不出身份"的卡/空贴纸；本轮校园卡必认得出（姓名/学号都在），构造不出该场景 |
| D6 | 认证门未知项照抄、无猜测 | ✅ | `dump-text-authgate.txt`：`[认证门研究]` 结论 + 已知 3 条 + `未知: 门后的数据内容：本次不认证，无法读，保持未知；认证所需的密钥：不猜、不试、不破；认证算法…本次不推断` |
| E1 | 学号杀进程后回填 | ✅ | 输入 `1120****55` → `aa force-stop` → 重启 → `layout-08-relaunch.json` / `layout-b6-relaunch.json` 输入框回填 |
| E2 | 写盘防抖 ≤2 次且不丢尾值 | ⏳ | 无埋点、读不到 prefs，写盘次数不可观测；「不丢最后一位」由 E1 间接证明（主理人裁决 PENDING） |
| E3 | 忘卡后学号输入框仍在 | ✅ | 同 B5：`layout-seg5-after-forget.json` 输入框仍在 |
| E4 | 两个 store 无凭据 + 边界写明 | ✅ | `NfcTapStore.ts` / `SavedCardStore.ts` 无 `password|token|cookie`；头注释写明「学号不是凭据」 |

**小计：✅ 25 ／ ❌ 0 ／ ⏳ 7。**

## 3. PENDING 7 条的原因（**都不写成通过**）

| # | 原因 | 归属 |
|---|---|---|
| A4 | 需登出（清教务会话 + JWT），之后无法代登录，代价大于收益 | 主理人裁决不做 |
| A8 | 需写应用沙箱 Preferences；`hdc shell` uid=2000 无 root | 主理人裁决 PENDING（单测覆盖） |
| B3 | 只有一台带 NFC 真机，无无-NFC 设备 | 主理人裁决 PENDING |
| C4/C5 | 用户确认没有 NDEF 贴纸（只有两张卡） | 主理人裁决 PENDING（C1–C3 + C6 撑） |
| D5 | 需要一张"读得到但认不出身份"的卡/空贴纸，本轮构造不出 | 缺物料 |
| E2 | 无埋点、读不到 prefs，写盘次数不可观测 | 主理人裁决 PENDING |

## 4. `--red` 拆红自证（9 组，真实 alpha.72 证据，非 mock）

见 `red-proof.log`。每组都**只让被点名那条变红**，其余状态不变（PASS 数 24→23）：

| 命令 | 结果 |
|---|---|
| `--red A1` / `--red B2` / `--red C7` / `--red E1` | EXIT=1，各自 FAIL，其余不变 |
| `--red A2` / `--red B4` / `--red D4` / `--red B6` | EXIT=1，各自 FAIL，其余不变 |
| `--red A3`（第二张卡在场时） | EXIT=1，A3=FAIL，PASS 25→24，其余不变 |

## 5. 本轮发现的问题（按危害排序）

### P2-1（UX，待修）③/⑤ 目标清单里「课表」重复两次

实测 chips：`课表 校园楼栋 网页服务 话廊 我 / 座位 课表 DDL 动态 空教室 交通` —— **两个都叫「课表」**。
成因：`NdefShortcutLogic.targets()` 按设计拼 `NAV_MODULES`(6) + `SCHEDULE_TABS`(5)，而 `moduleFullName('schedule')` = 「课表」、`SCHEDULE_TABS.timetable.label` 也 = 「课表」，但落点不同（模块默认页签 vs 课表页签）。
⑤ 的「可识别的目标：课表 / 校园楼栋 / … / 课表 / DDL / …」同样重复。
建议：`labelOf` 对撞名做区分（如 `课表（首页）` / `课表·本周`），或 chips 按 label 去重保留 `timetable`。**不阻断任何判据**。

### P2-2（工具限制）`dumpLayout` 不暴露 NfcPage 顶栏标题

B1 原设计靠"同标题"判同一页，实测拿不到 → 改为「五区块齐全 + ③ 开关态一致 + `b1_same_page` 旁证」，脚本已注明原因。

### P2-3（工具限制）prefs 不可读

A1/B5/B6/E1 的 PRD 判据本身是纯 UI 可观察的，脚本把 prefs 降为**可选加分项**（能读就交叉验证，读不到按 UI 判并在 detail 注明）。不是放宽判据。

### P2-4（非 bug）hilog 中文 label 乱码

`hilog` 里中文 label 显示成 `璇捐〃`（课表）是 hdc 控制台 GBK 显示问题；同一条日志的 `Index nfc tap -> timetable` 正确。**不是源码 bug**。

## 6. 判据脚本本轮的全部修正（都是真机跑出来的，不是纸面推演）

1. **一个 layout key 支持文件数组**（一屏装不下 5 区块，按滚动顺序拼接，B2 顺序仍按真实自上而下比）。
2. **prefs 可选**（见 P2-3）。
3. **修假 FAIL①**：`快速读名片`／`深度 dump` 是**模式按钮、恒在**，原先用按钮名判断"读过卡没有" → 改用只在有数据时才渲染的「UID」区、「快速读（只读 APDU）」、「深度只读 dump（」。
4. **修假 FAIL②**：A2 原写死 `schedule`+`seat` → 改成「日志出现 ≥2 个不同 contentId」（判据本质是"改目标就改落点"）。
5. **修假 FAIL③**：A6 正则不容忍 `[traceid]` 行首前缀 → 改成按位置关系搜索。
6. **拆 key**：D1/D3 从 `settings_fresh`（未存卡态）拆出 `settings_read`（读过卡那一屏），同一屏判两件事会互相污染。
7. **B6** 目标页不写死 `seat`，支持 `b6_target` 旁证。
8. **D6** 优先用 `dump_text_authgate`（认证门段只在跑过 6982 的那份导出里）。

## 7. 设备状态还原（已还原为干净态）

`layout-restore-clean.json` 为还原后的实时 dump，可直接核对：

| 项 | 状态 |
|---|---|
| ③ 贴卡即用开关 | **已关闭**（「已关闭」+ Toggle `enabled=false`） |
| ② 我的校园卡 | **已忘卡**（「还没认下你的卡」，`忘掉这张卡` 按钮消失） |
| ④ 学号输入框 | 保留 `1120****55`（用户本人学号；忘卡按设计不清理该框，见 B5/E3） |
| ③ 目标页 | 保留 `timetable`（忘卡不清 `nfc_tap_*`，见 B5 顺带证据） |
| hilog | 已 `hilog -r` 清空 |
| 设备临时文件 | 我已删自己的 `/data/local/tmp/*.json`；`a1-overlay-*` / `a11y-c*` 等属其它批次，未动 |

- 未 commit / 未 push（仓库只有工作区改动）。
- 全程未登录/未登出、未改系统设置、**未写任何 NFC 卡**、未安装/卸载其它应用。
- 第二张卡（`E7:1B:**:**`）**没有覆盖名片**：A3 期间日志只有 `NFC saved card updated uid=77:75:**:**`，忘卡前 dump `layout-restore-1.json` 里 ② 仍是「高** · 1120****55 · 2004****79」——B5/B6 的证据未被污染。
