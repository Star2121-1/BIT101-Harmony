#!/usr/bin/env python3
"""NFC5 增量（N36/N37/N09/N31-R/N35-R）真机判据检查器 —— 骨架 + 可证伪自检。

设计纪律（先读这 5 条）
-----------------------
1. **没验绝不写 PASS**：任何一条判据缺证据一律 ``PENDING``，不是 ``PASS``。
2. **可证伪**：``--red <判据号>`` 把一条本应 PASS 的判据**反转成 FAIL**，用来证明本脚本
   不是"永远打印绿"的摆设。若该条本来就 PENDING/FAIL，脚本会如实说明"无法反转"。
3. **退出码语义**（供 CI / 主理人判读）：
   - ``0`` 全部 PASS（无 PENDING、无 FAIL）
   - ``1`` 至少一条 FAIL（真机判据不成立 —— 这是要人处理的结果）
   - ``2`` 无 FAIL 但存在 PENDING（证据没采齐 —— **不等于通过**）
4. **只读**：本脚本只读证据目录 + 只读仓库源码 / 只跑仓库既有单测，绝不改源码、绝不装包。
5. **证据目录不预设**：默认取脚本所在目录（``evidence/nfc5-qa-20261211/``），
   可用 ``--evidence DIR`` 指向真实真机采集目录。

证据目录布局（真实采集时按此填；``manifest.json`` 是唯一索引）
-------------------------------------------------------------
::

    <evidence>/
      manifest.json              # 见 `--emit-manifest` 的模板
      layout-01-settings-fresh.json       # hdc shell uitest dumpLayout 原始输出（可多份）
      layout-02-seat.json
      layout-03-login.json
      layout-04-settings-nonfc.json
      layout-05-after-forget.json
      layout-06-relaunch.json
      layout-07-deep-expanded.json
      layout-08-settings-from-entries.json
      hilog-nfc5.log              # hilog 抓取（含 NfcService / NfcTapService 前缀行）
      prefs-fresh.json            # 偏好快照（可选，但 A1/B5/B6/E1 需要）
      prefs-configured.json
      prefs-after-forget.json
      prefs-relaunch.json
      dump-text.txt               # 「复制诊断文本」粘出来的内容（D1/D4/D6）
      dump-text-nocard.txt        # 读不到卡时复制出来的内容（D5）

``manifest.json`` 形状::

    {
      "layouts": {"settings_fresh": "layout-01-settings-fresh.json", "...": "..."},
      "logs": ["hilog-nfc5.log"],
      "prefs": {"fresh": "prefs-fresh.json", "configured": "...", "after_forget": "...",
                "relaunch": "..."},
      "dump_text": "dump-text.txt",
      "dump_text_nocard": "dump-text-nocard.txt",
      "observations": {"a3_no_toast": true, "b4_deep_lines": 365, "...": "..."}
    }

``observations`` 只收**dumpLayout 抓不到**的事实（有没有 toast / 有没有跳页 / 有没有震动 /
条数量级 / 点「展开全部」后是否逐条相等 / 写盘次数）。它们是人的旁证，脚本无法伪造，
所以凡是依赖 observations 的判据都会在输出里标 ``[obs]``，一眼看得出"这条靠旁证"。

两条证据形态约定（真机实测后加的）
---------------------------------
1. **一个 layout key 可以是文件数组**：NFC 设置页一屏装不下 5 个区块，所以
   ``"settings_fresh": ["layout-03-top.json", "layout-04-bottom.json"]`` 表示"同一页的
   滚动快照，按自上而下顺序拼接"。B2 的顺序判据就靠这个数组的顺序。
2. **prefs 快照是可选加分项**：A1/B5/B6/E1 的 PRD 判据本身都是**纯 UI 可观察**的
   （开关默认关、忘卡后输入框还在、重启后回填…）。真机上 `hdc shell` 是 shell 用户（无 root），
   读不到应用沙箱里的 Preferences，所以这几条在 prefs 缺失时**按 UI 判**并在 detail 里注明；
   能读到 prefs 时则一起判（多一道交叉验证，冲突就以 prefs 为准判 FAIL）。
   —— 这不是放宽判据，是把"证据可得性"和"判据强度"分开：UI 仍是硬证据。

用法
----
::

    python check-nfc5-device.py                        # 读默认证据目录
    python check-nfc5-device.py --evidence D:/real     # 指真实采集目录
    python check-nfc5-device.py --red A1               # 自证：A1 必须变 FAIL（其余不变）
    python check-nfc5-device.py --only A5,B4           # 只跑这几条（排障用）
    python check-nfc5-device.py --emit-manifest        # 打印 manifest 模板
    python check-nfc5-device.py --json                 # 附机器可读结果

判据覆盖（PRD `docs/nfc5-increment-prd.md` §4 全量，不只派单点名的 A1-A8/B1-B4/C1-C6）
------------------------------------------------------------------------------
A1..A9 / B1..B6 / C1..C7 / D1..D6 / E1..E4，共 32 条。
C1/C2/C3 是单测判据（PRD 原文即"单元测试"），本脚本**独立**跑 node 断言
（不读工程师的 test-ndefshortcut.mjs，避免"自己验自己"）。
C6 与 E4 是源码栅栏判据，本脚本自己做静态检索。

两条已定口径（验收时别搞反）
---------------------------
1. **A5/A7 的互斥方向**：按 ARCH `:452-461` 矩阵 —— `startPage` **可抢占** tap
   （先 forceStop 再注册）、`startTap` **不抢占** page。所以 A5 期望的日志序列是
   「`reader stopped owner=tap` → 之后 `reader started owner=tap`」，**不是**
   "startPage 被拒绝"。原派单的「startPage 在 owner=tap 时拒绝」已作废。
2. **C4 的取证顺序**：⑤ 区块与 `Index` 提示条**共用** `ui_nfc_sticker`，
   在 `Index` 点「前往/忽略」会清空该键、⑤ 退回空态。所以真机取证要
   **先截图/抓 ⑤ 区块的 layout，再点提示条**，否则 C4 会被误判成"没读到贴纸"。
   （B1 按「两入口同一个 NFC 页」判即可，不按"第几张卡"判 —— 主理人已裁决
   设置卡保持 NFC 第 11 位、`关于` 第 12 位，改的是 PRD 措辞。）
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

PASS = 'PASS'
FAIL = 'FAIL'
PENDING = 'PENDING'

HERE = Path(__file__).resolve()
REPO = HERE.parents[2]
DEFAULT_EVIDENCE = HERE.parent
SRC_ROOT = REPO / 'entry' / 'src' / 'main' / 'ets'

#: 需要 layout 才能判的判据（缺 layout 就 PENDING，绝不猜）
SECTION_TITLES = ['能力自检', '我的校园卡', '贴卡即用', '读卡诊断', '贴纸快捷']
RISK_COPY_KEYS = ['卡号（UID）是公开值', '不跳过任何登录验证']
FOREGROUND_ONLY_COPY = '贴纸快捷仅在 App 前台可用'


# ────────────────────────────── 证据装载 ──────────────────────────────
class Evidence:
    """证据目录的只读视图：缺失即 ``None``，永不"默认通过"。"""

    def __init__(self, root: Path) -> None:
        self.root = root
        self.manifest: dict = {}
        manifest_path = root / 'manifest.json'
        if manifest_path.is_file():
            try:
                self.manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
            except json.JSONDecodeError as exc:  # 证据坏了要显式说，不能当没证据
                self.manifest = {'__invalid__': str(exc)}
        self._layouts: dict[str, list | None] = {}
        self._prefs: dict[str, dict | None] = {}
        self._logs: str | None = None
        self._node_cache: dict[str, tuple[bool, str]] = {}

    # -- 基础路径 --
    def _path(self, section: str, key: str) -> Path | None:
        table = self.manifest.get(section)
        if not isinstance(table, dict):
            return None
        name = table.get(key)
        if not isinstance(name, str) or name == '':
            return None
        path = self.root / name
        return path if path.is_file() else None

    # -- layouts --
    def layout(self, key: str) -> list | None:
        """取一份 layout；**允许一个 key 对应多份文件**（一屏放不下时按滚动顺序拼接）。

        NFC 设置页一屏装不下 5 个区块（④ 有 5 个模式按钮 + 结果区），所以
        `settings_fresh` 这类 key 在 manifest 里可以写成 `["top.json","bottom.json"]`，
        这里按数组顺序把节点拼起来 —— 语义就是"同一页的多次滚动快照"，
        B2 的顺序判据因此仍按页面自上而下的真实顺序比对。
        """
        if key in self._layouts:
            return self._layouts[key]
        table = self.manifest.get('layouts')
        entry = table.get(key) if isinstance(table, dict) else None
        names: list[str] = []
        if isinstance(entry, str):
            names = [entry]
        elif isinstance(entry, list):
            names = [str(x) for x in entry]
        nodes: list | None = None
        if names:
            merged: list = []
            for name in names:
                path = self.root / name
                if not path.is_file():
                    continue
                try:
                    merged.extend(flatten(json.loads(path.read_text(encoding='utf-8'))))
                except json.JSONDecodeError:
                    continue
            nodes = merged if merged else None
        self._layouts[key] = nodes
        return nodes

    # -- prefs --
    def prefs(self, key: str) -> dict | None:
        if key in self._prefs:
            return self._prefs[key]
        data: dict | None = None
        path = self._path('prefs', key)
        if path is not None:
            try:
                loaded = json.loads(path.read_text(encoding='utf-8'))
                data = loaded if isinstance(loaded, dict) else None
            except json.JSONDecodeError:
                data = None
        self._prefs[key] = data
        return data

    # -- logs --
    @property
    def logs(self) -> str | None:
        if self._logs is not None:
            return self._logs
        names = self.manifest.get('logs')
        if not isinstance(names, list):
            self._logs = ''
            return None
        chunks: list[str] = []
        found = False
        for name in names:
            path = self.root / str(name)
            if path.is_file():
                found = True
                chunks.append(path.read_text(encoding='utf-8', errors='replace'))
        self._logs = '\n'.join(chunks) if found else ''
        return self._logs if found else None

    # -- 纯文本证据 --
    def doc(self, key: str) -> str | None:
        name = self.manifest.get(key)
        if not isinstance(name, str) or name == '':
            return None
        path = self.root / name
        if not path.is_file():
            return None
        return path.read_text(encoding='utf-8', errors='replace')

    # -- observations --
    @property
    def obs(self) -> dict:
        obs = self.manifest.get('observations')
        return obs if isinstance(obs, dict) else {}

    def flag(self, key: str) -> bool | None:
        """三态：True / False / None（没记录）。没记录 ≠ 通过。"""
        value = self.obs.get(key)
        if isinstance(value, bool):
            return value
        return None

    def num(self, key: str) -> float | None:
        value = self.obs.get(key)
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            return float(value)
        return None

    def text(self, key: str) -> str | None:
        value = self.obs.get(key)
        return value if isinstance(value, str) else None

    # -- node 单测（独立跑，不读工程师的用例） --
    def node_eval(self, expr: str) -> tuple[bool, str]:
        if expr in self._node_cache:
            return self._node_cache[expr]
        header = (
            "import { decode, whitelist } from "
            "'./entry/src/main/ets/corelogic/NdefShortcutLogic.ts';\n"
            "import { NAV_MODULES, SCHEDULE_TABS } from "
            "'./entry/src/main/ets/corelogic/shellNav.ts';\n"
        )
        cmd = ['node', '--experimental-transform-types', '--input-type=module',
               '-e', header + expr]
        try:
            proc = subprocess.run(cmd, cwd=str(REPO), capture_output=True,
                                  text=True, timeout=120)
        except (FileNotFoundError, subprocess.TimeoutExpired) as exc:
            result = (False, 'node 不可用：%s' % exc)
            self._node_cache[expr] = result
            return result
        if proc.returncode != 0:
            result = (False, 'node 退出码 %d：%s' % (proc.returncode,
                                                     (proc.stderr or '').strip()[-300:]))
            self._node_cache[expr] = result
            return result
        lines = [ln for ln in (proc.stdout or '').splitlines() if ln.strip()]
        if not lines:
            result = (False, 'node 无输出')
            self._node_cache[expr] = result
            return result
        result = (True, lines[-1])
        self._node_cache[expr] = result
        return result


# ────────────────────────────── layout 解析 ──────────────────────────────
def flatten(node, out: list | None = None) -> list:
    """把 dumpLayout 的嵌套 children 摊平成一维节点表（保持遍历顺序）。

    uitest dumpLayout 的节点形状是 ``{"attributes": {...}, "children": [...]}``；
    不同 SDK 版本字段略有出入，这里只取本脚本要用的那几项，缺失就当空。
    """
    if out is None:
        out = []
    if isinstance(node, dict):
        attrs = node.get('attributes')
        if isinstance(attrs, dict):
            out.append({
                'text': str(attrs.get('text', '') or ''),
                'type': str(attrs.get('type', '') or ''),
                'enabled': str(attrs.get('enabled', 'true')).lower(),
                'checked': str(attrs.get('checked', '')).lower(),
                'bounds': str(attrs.get('bounds', '') or ''),
            })
        for child in node.get('children') or []:
            flatten(child, out)
    elif isinstance(node, list):
        for child in node:
            flatten(child, out)
    return out


def texts(nodes: list) -> list[str]:
    return [n['text'] for n in nodes if n['text']]


def has_text(nodes: list, needle: str) -> bool:
    return any(needle in t for t in texts(nodes))


def has_any_text(nodes: list, needles: list[str]) -> bool:
    return any(needle in t for t in texts(nodes) for needle in needles)


def first_index(nodes: list, needle: str) -> int:
    for i, node in enumerate(nodes):
        if needle in node['text']:
            return i
    return -1


def first_exact_index(nodes: list, needle: str) -> int:
    """整节点文本相等才算命中（区块标题走这个）。

    为什么要区分：③ 的置灰指引里**提到**了「读卡诊断」（「先到下面『读卡诊断』…」），
    用子串匹配会把那句指引当成 ④ 区块标题，把顺序判据误判成乱序。
    """
    for i, node in enumerate(nodes):
        if node['text'].strip() == needle:
            return i
    return -1


def input_text(nodes: list) -> str | None:
    """取 ``TextInput`` 的当前文本；没有输入框返回 None。"""
    for node in nodes:
        if 'TextInput' in node['type']:
            return node['text']
    return None


def toggle_nodes(nodes: list) -> list:
    return [n for n in nodes if 'Toggle' in n['type'] or 'Switch' in n['type']]


def find_regex(nodes: list, pattern: str) -> list[tuple[str, re.Match]]:
    out = []
    for text in texts(nodes):
        match = re.search(pattern, text)
        if match is not None:
            out.append((text, match))
    return out


# ────────────────────────────── 判据实现 ──────────────────────────────
# 每条返回 (status, detail)。任何 ``None`` 证据都必须走 PENDING。
def _need(*values) -> bool:
    return all(v is not None for v in values)


def check_a1(ev: Evidence):
    layout = ev.layout('settings_fresh')
    if layout is None:
        return PENDING, '缺 settings_fresh layout（③ 区块那一屏）'
    # PRD 判据原文是纯 UI 可观察的（开关默认关 + 置灰 + 指引），
    # prefs 快照只是**加分交叉验证**：能读到就一起判，读不到（shell 无 root）不算缺证据。
    prefs = ev.prefs('fresh')
    problems = []
    if not has_text(layout, '贴卡即用'):
        problems.append('找不到「贴卡即用」区块')
    if not has_text(layout, '已关闭'):
        problems.append('开关未显示「已关闭」')
    if not has_text(layout, '还没认下你的卡'):
        problems.append('缺「先贴一次卡」的置灰指引文案')
    toggles = toggle_nodes(layout)
    if not toggles:
        problems.append('页面上找不到 Toggle 控件')
    elif any(t['enabled'] != 'false' for t in toggles):
        problems.append('Toggle 仍可点（enabled=%s）' % ','.join(t['enabled'] for t in toggles))
    if prefs is not None and prefs.get('nfc_tap_enabled') is True:
        problems.append('偏好里 nfc_tap_enabled 已为 true（全新安装不该是 true）')
    if problems:
        return FAIL, '；'.join(problems)
    tail = '' if prefs is not None else '（prefs 不可读，按 PRD 的 UI 判据判定）'
    return PASS, '默认关 + 置灰 + 指引文案齐全' + tail


def check_a2(ev: Evidence):
    logs = ev.logs
    seat = ev.layout('seat_after_tap')
    first = ev.flag('a2_tap_schedule_first')
    second = ev.flag('a2_tap_seat')
    if not _need(logs, seat):
        return PENDING, '缺 hilog 或 seat_after_tap layout'
    # 判据本质：**同一张卡 + 改目标 ⇒ 两次落到不同内容**。不写死具体 id
    # （实测用 seat 与 timetable 各落一次；写死 schedule 会把正确行为判成 FAIL）。
    hits = re.findall(r'NfcTapService tap kind=content content=([A-Za-z_]+)', logs)
    distinct = sorted(set(hits))
    problems = []
    if len(distinct) < 2:
        problems.append('日志里只出现 %d 个落点（%s），无法证明「改目标后落点跟着变」'
                        % (len(distinct), distinct or '无'))
    if first is not True:
        problems.append('缺少「第一次贴卡落 A 页」的旁证 [obs]')
    if second is not True:
        problems.append('缺少「改目标后贴卡落 B 页」的旁证 [obs]')
    if not has_any_text(seat, ['座位', '预约']):
        problems.append('座位页 layout 里看不到座位页特征文案')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '同一张卡两次贴卡落到不同内容：%s（日志 %d 次命中）' % (distinct, len(hits))


def check_a3(ev: Evidence):
    logs = ev.logs
    if logs is None:
        return PENDING, '缺 hilog'
    no_toast = ev.flag('a3_no_toast')
    no_nav = ev.flag('a3_no_nav')
    no_vib = ev.flag('a3_no_vibrate')
    if not _need(no_toast, no_nav, no_vib):
        return PENDING, '缺 a3_no_toast / a3_no_nav / a3_no_vibrate 旁证'
    problems = []
    if 'NfcTapService tap ignored uid=' not in logs:
        problems.append('日志里没有 ignore 分支记录（可能压根没监听到）')
    if not (no_toast and no_nav and no_vib):
        problems.append('旁证显示出现了 toast/跳转/震动（A3 判失败）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '非本卡走 ignore 分支，零 toast / 零跳转 / 零震动'


def check_a4(ev: Evidence):
    logs = ev.logs
    login = ev.layout('login_page')
    obs = ev.flag('a4_logged_out_tap_login')
    if not _need(logs, login, obs):
        return PENDING, '缺 hilog / login_page layout / a4 旁证'
    problems = []
    if 'NfcTapService tap kind=login content=@login' not in logs:
        problems.append('未登录贴卡没有走 login 分支')
    if not has_text(login, '登录'):
        problems.append('login_page layout 看不到登录页文案')
    if obs is not True:
        problems.append('旁证未确认「未登录贴卡先落登录页」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '未登录走 @login 哨兵并落登录页；贴卡不产生登录态'


def check_a5(ev: Evidence):
    logs = ev.logs
    read_ok = ev.flag('a5_inpage_read_ok')
    if not _need(logs, read_ok):
        return PENDING, '缺 hilog 或 a5_inpage_read_ok 旁证'
    stopped = logs.find('NfcService reader stopped owner=tap')
    started = logs.find('NfcService reader started owner=tap', stopped + 1 if stopped >= 0 else 0)
    problems = []
    if stopped < 0:
        problems.append('进诊断页没有 tap 监听 stop 记录')
    if started < 0:
        problems.append('离页没有重新 start tap 的记录（互斥/恢复没走）')
    if stopped >= 0 and started >= 0 and started < stopped:
        problems.append('start 出现在 stop 之前，顺序不符')
    if read_ok is not True:
        problems.append('旁证未确认页内「开始读卡」仍能读到卡')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, 'stop(tap) → start(tap) 各一次，页内读卡未被顶掉（单注册位未并存）'


def check_a6(ev: Evidence):
    logs = ev.logs
    bg_ok = ev.flag('a6_background_no_nav')
    if not _need(logs, bg_ok):
        return PENDING, '缺 hilog 或 a6 旁证'
    problems = []
    # 退后台：一条 fg=0 且 action=stop 的 sync 行（行首可能带 [traceid]，用 search 不锚行首）
    bg = re.search(r'NfcTapService sync fg=0\b[^\n]*action=stop', logs)
    if bg is None:
        problems.append('退后台没有 fg=0 + action=stop 的判定日志')
    # 回前台：**位置在退后台之后**出现 fg=1 + action=start
    tail = logs[bg.end():] if bg is not None else ''
    if re.search(r'NfcTapService sync fg=1\b[^\n]*action=start', tail) is None:
        problems.append('回前台没有 fg=1 + action=start 的恢复日志')
    if bg_ok is not True:
        problems.append('旁证未确认「后台贴卡不触发跳转」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '后台即 stop、前台即 start，后台贴卡无跳转'


def check_a7(ev: Evidence):
    logs = ev.logs
    obs = ev.flag('a7_switch_off_no_reaction')
    if not _need(logs, obs):
        return PENDING, '缺 hilog 或 a7 旁证'
    problems = []
    if not re.search(r'NfcTapService sync [^\n]*enabled=0[^\n]*action=(stop|none)', logs):
        problems.append('关开关后没有 enabled=0 的判定日志（或 action 不是 stop/none）')
    if obs is not True:
        problems.append('旁证未确认「关掉开关后贴卡无反应」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '关开关后 sync 判定 enabled=0 且不启动监听，贴卡无反应'


def check_a8(ev: Evidence):
    prefs = ev.prefs('configured')
    logs = ev.logs
    if not _need(prefs, logs):
        return PENDING, '缺 configured prefs 快照或 hilog'
    raw = prefs.get('card_uid')
    if not isinstance(raw, str) or raw.strip() == '':
        return PENDING, 'prefs 里没有 card_uid，无法证明归一化'
    normalized = re.sub(r'[^0-9A-Za-z]', '', raw).upper()
    problems = []
    if normalized == raw.strip().upper():
        problems.append('存的就是无分隔写法，无法区分"归一化生效"与"字符串直比"')
    if 'NfcTapService tap kind=content' not in logs:
        problems.append('人为改存带分隔写法后贴卡未命中（不满足归一化）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '存 %s → 归一化 %s 后仍命中' % (raw, normalized)


def check_a9(ev: Evidence):
    layout = ev.layout('settings_fresh')
    if layout is None:
        return PENDING, '缺 settings_fresh layout'
    missing = [k for k in RISK_COPY_KEYS if not has_text(layout, k)]
    if missing:
        return FAIL, '页面缺少风险文案：' + '、'.join(missing)
    return PASS, '风险文案（公开值 / 不提升安全 / 不跳过验证）真机可见'


def check_b1(ev: Evidence):
    a = ev.layout('settings_fresh')
    b = ev.layout('settings_from_entries')
    same = ev.flag('b1_same_page')
    if not _need(a, b, same):
        return PENDING, '缺两条入口的 layout 或 b1_same_page 旁证'
    problems = []
    notes = []
    for nodes, name in ((a, '设置索引入口'), (b, '页面与查找入口')):
        missing = [s for s in SECTION_TITLES if not has_text(nodes, s)]
        if missing:
            problems.append('%s 缺区块 %s' % (name, '、'.join(missing)))
    # 页面标题：实测 dumpLayout **不暴露** NfcPage 顶栏那个 Text（Row 里只有两个 Button），
    # 所以标题只做"能读到就比对"的软检查，身份判定靠「五区块一致 + ③ 开关态一致」。
    ta, tb = has_text(a, 'NFC 校园卡'), has_text(b, 'NFC 校园卡')
    if ta and tb:
        notes.append('两入口标题均为「NFC 校园卡」')
    elif not ta and not tb:
        notes.append('页面标题未被 dumpLayout 暴露（实测限制），改用五区块 + 开关态判同一页')
    else:
        problems.append('一条入口能读到标题「NFC 校园卡」、另一条读不到，可能不是同一页')
    # ③ 的开关态必须一致（同一份偏好、同一页）
    oa = [t['enabled'] for t in toggle_nodes(a)]
    ob = [t['enabled'] for t in toggle_nodes(b)]
    if oa and ob and oa != ob:
        problems.append('两入口的 ③ 开关态不一致（%s vs %s）' % (oa, ob))
    if same is not True:
        problems.append('旁证未确认「两入口是同一页」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '两入口同一页：五区块齐全 + 开关态一致' + ('；' + '；'.join(notes) if notes else '')


def check_b2(ev: Evidence):
    layout = ev.layout('settings_fresh')
    if layout is None:
        return PENDING, '缺 settings_fresh layout'
    # 优先「整节点文本相等」：避免 ③ 指引里的「读卡诊断」被当成 ④ 标题
    exact = [(title, first_exact_index(layout, title)) for title in SECTION_TITLES]
    if all(idx >= 0 for _, idx in exact):
        positions = exact
        how = '整节点相等'
    else:
        positions = [(title, first_index(layout, title)) for title in SECTION_TITLES]
        how = '子串匹配（该 dump 的标题节点不是独立文本，顺序仅供参考）'
    missing = [title for title, idx in positions if idx < 0]
    if missing:
        return FAIL, '缺区块标题：' + '、'.join(missing)
    order = [idx for _, idx in positions]
    if order != sorted(order):
        return FAIL, '五区块顺序不是 ①②③④⑤：%s' % positions
    return PASS, '五区块按 ①②③④⑤ 顺序出现（%s，遍历序 %s）' % (how, order)


def check_b3(ev: Evidence):
    layout = ev.layout('settings_nonfc')
    if layout is None:
        return PENDING, '缺 settings_nonfc layout（无 NFC 机型的采集）'
    problems = []
    missing = [s for s in SECTION_TITLES if not has_text(layout, s)]
    if missing:
        problems.append('无 NFC 时区块消失：' + '、'.join(missing))
    if not has_any_text(layout, ['本机 NFC 不可用', 'NFC 不可用', '本设备不支持 NFC']):
        problems.append('缺「NFC 不可用」的灰态说明')
    if not has_text(layout, '换一台带 NFC 的鸿蒙手机'):
        problems.append('缺「换一台带 NFC 的手机才能读卡」的说明')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '无 NFC 时 5 区块仍渲染，①②③ 有灰态说明与下一步'


def check_b4(ev: Evidence):
    need_flags = ['b4_quick_name', 'b4_quick_student_id', 'b4_gate_three_parts',
                  'b4_first_round_two_sw']
    missing = [k for k in need_flags if ev.flag(k) is None]
    deep = ev.num('b4_deep_lines')
    classic = ev.num('b4_classic_lines')
    if missing or deep is None or classic is None:
        return PENDING, '缺旁证：%s' % ('、'.join(missing + (['b4_deep_lines'] if deep is None else [])
                                            + (['b4_classic_lines'] if classic is None else [])))
    problems = []
    for key in need_flags:
        if ev.flag(key) is not True:
            problems.append('%s 未通过' % key)
    if deep < 300:
        problems.append('深度 dump 只有 %d 条（重构前是 365 量级）' % deep)
    if classic < 70:
        problems.append('Classic dump 只有 %d 条（重构前是 80 量级）' % classic)
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '快速读/6982 三段/深度 %d 条/Classic %d 条/基础轮两状态字 全部保留' % (deep, classic)


def check_b5(ev: Evidence):
    layout = ev.layout('settings_after_forget')
    if layout is None:
        return PENDING, '缺 settings_after_forget layout'
    # PRD 判据是 UI 可观察的；prefs 只做加分交叉验证（shell 无 root 时读不到）
    prefs = ev.prefs('after_forget')
    problems = []
    if not has_text(layout, '还没认下你的卡'):
        problems.append('「忘掉这张卡」后 ② 区块没回到空态')
    typed = input_text(layout)
    if typed is None or typed.strip() == '':
        problems.append('④ 学号输入框被清空了（B5 要求保留）')
    if prefs is not None:
        if prefs.get('card_uid'):
            problems.append('偏好里 card_uid 仍在（没真删）')
        if not isinstance(prefs.get('card_student_input'), str) or not prefs.get('card_student_input'):
            problems.append('偏好里 card_student_input 丢失')
        if prefs.get('nfc_tap_enabled') is not True:
            problems.append('忘卡把贴卡开关一起清了（应为 true 保持）')
    if problems:
        return FAIL, '；'.join(problems)
    tail = '' if prefs is not None else '（prefs 不可读，按 PRD 的 UI 判据判定）'
    return PASS, '忘卡只清名片：学号输入框仍在' + tail


def check_b6(ev: Evidence):
    layout = ev.layout('settings_relaunch')
    if layout is None:
        return PENDING, '缺 settings_relaunch layout（重启后那一屏）'
    prefs = ev.prefs('relaunch')  # 可选加分项
    problems = []
    if not has_text(layout, '已认下的卡'):
        problems.append('重启后 ② 名片不见了')
    typed = input_text(layout)
    if typed is None or typed.strip() == '':
        problems.append('重启后 ④ 学号输入框为空')
    want_target = ev.text('b6_target')
    if want_target is not None:
        if not has_text(layout, '当前落点：' + want_target):
            problems.append('重启后 ③ 未回填上次的目标页（期望「当前落点：%s」）' % want_target)
    elif not re.search(r'当前落点：[A-Za-z_]+', '\n'.join(texts(layout))):
        problems.append('重启后 ③ 未回填上次的目标页（仍显示未选态）')
    if prefs is not None and prefs.get('nfc_tap_enabled') is not True:
        problems.append('重启后开关没保持开启')
    if problems:
        return FAIL, '；'.join(problems)
    tail = '' if prefs is not None else '（prefs 不可读，按 PRD 的 UI 判据判定）'
    return PASS, '杀进程重启后：名片 / 学号输入框 / 目标页 全部保持' + tail


def check_c1(ev: Evidence):
    ok, out = ev.node_eval(
        "console.log(JSON.stringify([decode('bit101://nfc/shortcut?to=schedule'),"
        " decode('bit101://nfc/shortcut?to=seat')]));")
    if not ok:
        return PENDING, '无法执行单测：' + out
    try:
        got = json.loads(out)
    except json.JSONDecodeError:
        return PENDING, '单测输出不可解析：' + out
    if got == ['schedule', 'seat']:
        return PASS, "decode(to=schedule|seat) → schedule|seat"
    return FAIL, 'decode 正例不符：%s' % got


def check_c2(ev: Evidence):
    payloads = ['https://example.com/', 'bit101://nfc/shortcut', 'bit101://nfc/shortcut?to=',
                'bit101://nfc/shortcut?to=admin', 'bit101://other?to=schedule', '']
    ok, out = ev.node_eval(
        'const p = %s;\nconsole.log(JSON.stringify(p.map((x) => decode(x))));'
        % json.dumps(payloads, ensure_ascii=False))
    if not ok:
        return PENDING, '无法执行单测：' + out
    try:
        got = json.loads(out)
    except json.JSONDecodeError:
        return PENDING, '单测输出不可解析：' + out
    bad = [(p, g) for p, g in zip(payloads, got) if g != '']
    if bad:
        return FAIL, '非本应用载荷未被拒绝：%s' % bad
    return PASS, '%d 条反例全部返回空串（外部 URL / 缺 to / 空 to / 非白名单）' % len(payloads)


def check_c3(ev: Evidence):
    ok, out = ev.node_eval(
        'const exp = NAV_MODULES.map((m) => m.key).concat(SCHEDULE_TABS.map((t) => t.key));\n'
        'const w = whitelist();\n'
        'console.log(JSON.stringify({equal: JSON.stringify(w) === JSON.stringify(exp),'
        ' w: w, exp: exp}));')
    if not ok:
        return PENDING, '无法执行单测：' + out
    try:
        got = json.loads(out)
    except json.JSONDecodeError:
        return PENDING, '单测输出不可解析：' + out
    if got.get('equal') is True:
        return PASS, '白名单与 NAV_MODULES+SCHEDULE_TABS 逐项相等：%s' % got.get('w')
    return FAIL, '白名单漂移：%s vs %s' % (got.get('w'), got.get('exp'))


def check_c4(ev: Evidence):
    layout = ev.layout('settings_fresh')
    obs = ev.flag('c4_sticker_label_ok')
    if not _need(layout, obs):
        return PENDING, '缺 settings_fresh layout 或 c4 旁证'
    problems = []
    if not has_text(layout, '上次读到的贴纸指向：课表（schedule）'):
        problems.append('⑤ 区块没显示「贴纸指向：课表」（可能走了展示串而不是原始 payload）')
    if has_any_text(layout, ['乱码', 'URI：bit101']):
        problems.append('页面出现乱码 / 展示串形态的 URI（C4 判失败）')
    if obs is not True:
        problems.append('旁证未确认「贴纸目标名正确、无乱码」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '原始 payload 解出的贴纸目标正确显示为人话目标名'


def check_c5(ev: Evidence):
    jump = ev.flag('c5_external_no_jump')
    banner = ev.flag('c5_no_banner')
    if not _need(jump, banner):
        return PENDING, '缺 c5_external_no_jump / c5_no_banner 旁证'
    if jump is True and banner is True:
        return PASS, '外部 URL 贴纸：无跳转、无异常、不显示为可跳目标'
    return FAIL, '外部 URL 贴纸仍产生跳转或提示条（白名单被绕过）'


def check_c6(ev: Evidence):
    if not SRC_ROOT.is_dir():
        return PENDING, '仓库源码路径不存在：%s' % SRC_ROOT
    pattern = re.compile(r'writeNdef|writeNdefMessage|NdefFormatable\.format|pendingWrite')
    hits = []
    for path in SRC_ROOT.rglob('*.ts'):
        hits.extend(_scan_code(pattern, path))
    for path in SRC_ROOT.rglob('*.ets'):
        hits.extend(_scan_code(pattern, path))
    layout = ev.layout('settings_fresh')
    write_buttons = []
    if layout is not None:
        write_buttons = [t for t in texts(layout)
                         if ('写贴纸' in t or '格式化' in t) and '不写' not in t and '不格式' not in t]
    problems = []
    if hits:
        problems.append('源码仍有写 NDEF 调用 %d 处：%s' % (len(hits), hits[:5]))
    if write_buttons:
        problems.append('⑤ 区块出现写入口：%s' % write_buttons)
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '源码写方向命中 0；页面无写按钮（layout %s）' % (
        '已验证' if layout is not None else '未提供，仅验证源码栅栏')


def check_c7(ev: Evidence):
    layout = ev.layout('settings_fresh')
    if layout is None:
        return PENDING, '缺 settings_fresh layout'
    if has_text(layout, FOREGROUND_ONLY_COPY):
        return PASS, '页面明写「贴纸快捷仅在 App 前台可用」'
    return FAIL, '缺「仅前台可用」的如实说明（不得静默缺失）'


def check_d1(ev: Evidence):
    layout = ev.layout('settings_read')
    doc = ev.doc('dump_text')
    toast = ev.flag('d1_toast')
    if not _need(layout, doc, toast):
        return PENDING, '缺 settings_read layout / dump_text / d1 旁证'
    # 「UID」这个标签只在 uid 非空时渲染（NfcPage: if (this.uid.length > 0)），
    # 而「快速读名片」是模式按钮、恒在 —— 必须用前者判断"到底读过卡没有"。
    if not has_text(layout, 'UID'):
        return PENDING, '这一屏还没读到卡（UID 区未渲染），复制入口本就不该出现 —— 需贴卡后再验'
    problems = []
    if not has_text(layout, '复制诊断文本'):
        problems.append('只跑快速读时看不到「复制诊断文本」入口（回归失败）')
    if not ('UID' in doc and '快速读' in doc):
        problems.append('复制的文本缺 UID 或快速读流水')
    if toast is not True:
        problems.append('旁证未确认复制成功 toast')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '仅快速读时复制入口可见，粘出文本含 UID + 快速读流水'


def check_d2(ev: Evidence):
    layout = ev.layout('settings_deep_expanded')
    ok = ev.flag('d2_expanded_all')
    if not _need(layout, ok):
        return PENDING, '缺 settings_deep_expanded layout 或 d2 旁证'
    matches = find_regex(layout, r'显示\s*(\d+)\s*/\s*(\d+)\s*条')
    # 用区块标题「深度只读 dump（」而不是按钮名「深度 dump」——后者是模式按钮、恒在。
    if not matches and not has_text(layout, '深度只读 dump（'):
        return PENDING, '这一屏没有深度 dump 区块（尚未跑深度扫描）—— 需深度扫描后再验'
    problems = []
    if not matches:
        problems.append('深度区块找不到「显示 M/N 条」标题')
    else:
        shown, total = int(matches[0][1].group(1)), int(matches[0][1].group(2))
        if shown != total:
            problems.append('展开全部后仍显示 %d/%d（应逐条相等）' % (shown, total))
        if shown == 0:
            problems.append('M/N 都是 0，等同没读到内容')
    if ok is not True:
        problems.append('旁证未确认「展开后渲染行数 == N」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '展开全部后 M == N，逐条相等'


def check_d3(ev: Evidence):
    layout = ev.layout('settings_read')
    if layout is None:
        return PENDING, '缺 settings_read layout（读过卡那一屏）'
    matches = find_regex(layout, r'共\s*(\d+)\s*条命令，其中\s*(\d+)\s*条拿到了数据')
    # 同上：区块标题是「快速读（只读 APDU）」，模式按钮叫「快速读名片」，别混。
    if not matches and not has_text(layout, '快速读（只读 APDU）'):
        return PENDING, '这一屏还没有快速读流水（尚未读到卡）—— 需快速读后再验'
    if not matches:
        return FAIL, '快速读流水缺「共 N 条命令，其中 M 条拿到了数据」的折叠口径'
    total, data = int(matches[0][1].group(1)), int(matches[0][1].group(2))
    if data > total:
        return FAIL, 'M(%d) > N(%d)，统计口径不对' % (data, total)
    return PASS, '快速读折叠口径带具体条数（共 %d 条 / %d 条有数据）' % (total, data)


def check_d4(ev: Evidence):
    doc = ev.doc('dump_text')
    if doc is None:
        return PENDING, '缺 dump_text.txt'
    lines = [ln.strip() for ln in doc.splitlines()]
    problems = []
    if '疑似' not in doc:
        problems.append('日期没有标「疑似」')
    hit_lines = [ln for ln in lines if ln.startswith('学号核对说明')]
    id_lines = [ln for ln in lines if ln.startswith('学号（已核对）')]
    if not hit_lines or not id_lines:
        problems.append('「学号核对说明」与「学号（已核对）」缺其一')
    else:
        if hit_lines[0] == id_lines[0]:
            problems.append('两条说明挤在同一行')
        value = id_lines[0].split(':', 1)[-1]
        if '命中' in value or '在 0' in value:
            problems.append('把核对说明当成了学号：%s' % id_lines[0])
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '日期标疑似、核对说明与学号分行、学号位置无说明文字'


def check_d5(ev: Evidence):
    doc = ev.doc('dump_text_nocard')
    if doc is None:
        return PENDING, '缺 dump-text-nocard.txt（读不到卡时复制的文本）'
    problems = []
    if '未识别到姓名/学号' not in doc and 'UID: —' not in doc:
        problems.append('读不到卡时没有明确写「未识别 / —」')
    for line in doc.splitlines():
        if re.fullmatch(r'\s*(UID|technology|卡大类):\s*', line):
            problems.append('出现空值行：%r' % line)
    if 'None' in doc or 'null' in doc:
        problems.append('导出文本里出现 None/null（伪造或未兜底）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '读不到卡时显式写「未识别 / —」，无空行、无伪造值'


def check_d6(ev: Evidence):
    # 认证门段只在"跑过 6982 那一次"的导出里才有，所以优先用 dump_text_authgate；
    # 没提供时退回 dump_text（真机实测：快速读那次的导出里没有 [认证门研究]）。
    doc = ev.doc('dump_text_authgate') or ev.doc('dump_text')
    if doc is None:
        return PENDING, '缺 dump_text_authgate.txt / dump_text.txt'
    problems = []
    if '未知:' not in doc:
        problems.append('认证门区块没有照抄 unknown 列表')
    for word in ['猜测', '推测门后', '应该是']:
        if word in doc:
            problems.append('导出文本出现猜测性描述：%s' % word)
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '认证门未知项照抄 unknown，无门后内容猜测'


def check_e1(ev: Evidence):
    layout = ev.layout('settings_relaunch')
    if layout is None:
        return PENDING, '缺 settings_relaunch layout（重启后那一屏）'
    prefs = ev.prefs('relaunch')  # 可选加分项
    want = ev.text('e1_filled') or '1120****55'
    problems = []
    typed = input_text(layout)
    if typed is None:
        problems.append('页面没有输入框')
    elif typed.strip() != want:
        problems.append('重启后输入框是 %r（期望 %r）' % (typed, want))
    if prefs is not None and prefs.get('card_student_input') != want:
        problems.append('偏好里 card_student_input 不是 %r' % want)
    if problems:
        return FAIL, '；'.join(problems)
    tail = '' if prefs is not None else '（prefs 不可读，按 PRD 的 UI 判据判定）'
    return PASS, '学号 %s 杀进程后自动回填%s' % (want, tail)


def check_e2(ev: Evidence):
    count = ev.num('e2_write_count')
    last = ev.flag('e2_last_char_ok')
    if not _need(count, last):
        return PENDING, '缺 e2_write_count / e2_last_char_ok 旁证'
    problems = []
    if count > 2:
        problems.append('连续输入 11 位写盘 %d 次（应 ≤ 2）' % int(count))
    if last is not True:
        problems.append('离页前最后一位丢失（flush 兜底失效）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '写盘 %d 次（≤2）且最后一位未丢' % int(count)


def check_e3(ev: Evidence):
    layout = ev.layout('settings_after_forget')
    if layout is None:
        return PENDING, '缺 settings_after_forget layout'
    typed = input_text(layout)
    if typed is None:
        return FAIL, '页面没有输入框'
    if typed.strip() == '':
        return FAIL, '忘卡后学号输入框被清空（E3 回归失败）'
    return PASS, '忘卡后学号输入框内容仍在（%r）' % typed


def check_e4(ev: Evidence):
    if not SRC_ROOT.is_dir():
        return PENDING, '仓库源码路径不存在'
    problems = []
    for rel in ['data/NfcTapStore.ts', 'data/SavedCardStore.ts']:
        path = SRC_ROOT / rel
        if not path.is_file():
            problems.append('缺文件 %s' % rel)
            continue
        body = path.read_text(encoding='utf-8', errors='replace')
        for word in ['password', 'token', 'cookie']:
            if word in body.lower():
                problems.append('%s 出现凭据词 %s' % (rel, word))
    head = (SRC_ROOT / 'data' / 'SavedCardStore.ts')
    if head.is_file() and '不是凭据' not in head.read_text(encoding='utf-8', errors='replace'):
        problems.append('SavedCardStore 头注释没写明「学号不是凭据」')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '两个 store 无凭据字段；存储边界已明文化'


def _scan_code(pattern: re.Pattern, path: Path) -> list[str]:
    """只扫代码行：注释里的「不做 X」不算命中。"""
    hits = []
    try:
        body = path.read_text(encoding='utf-8', errors='replace')
    except OSError:
        return hits
    for i, line in enumerate(body.splitlines(), start=1):
        stripped = line.strip()
        if stripped.startswith('*') or stripped.startswith('//') or stripped.startswith('/*'):
            continue
        if pattern.search(line):
            hits.append('%s:%d' % (path.relative_to(REPO).as_posix(), i))
    return hits


CRITERIA = [
    ('A1', '全新安装：开关默认关 + 未存卡置灰 + 下一步指引', check_a1),
    ('A2', '同一张卡、不同目标两次贴卡落不同页', check_a2),
    ('A3', '非本卡零反应（无 toast/无跳转/无震动）', check_a3),
    ('A4', '未登录先落登录页；贴卡不产生登录态', check_a4),
    ('A5', '与诊断页互斥：stop(tap) → start(tap) 各一次', check_a5),
    ('A6', '退后台 stop、回前台 start', check_a6),
    ('A7', '关开关不监听、贴卡无反应', check_a7),
    ('A8', 'UID 归一化（带分隔写法仍命中）', check_a8),
    ('A9', '风险文案真机可见', check_a9),
    ('B1', '两入口同一页（标题/区块一致）', check_b1),
    ('B2', '五区块 ①②③④⑤ 顺序', check_b2),
    ('B3', '无 NFC 时 5 区块仍渲染 + 灰态说明', check_b3),
    ('B4', '读卡能力零回退（五模式条数量级）', check_b4),
    ('B5', '忘卡：② 空态但 ④ 学号仍在', check_b5),
    ('B6', '重启后名片/学号/开关/目标页保持', check_b6),
    ('C1', '单测：decode 正例', check_c1),
    ('C2', '单测：反例一律空串', check_c2),
    ('C3', '单测：白名单漂移守卫', check_c3),
    ('C4', '真机：贴纸目标名正确（原始 payload）', check_c4),
    ('C5', '外部 URL 贴纸无跳转无提示', check_c5),
    ('C6', '源码写方向栅栏命中 0 + 无写按钮', check_c6),
    ('C7', '页面明写「贴纸快捷仅前台可用」', check_c7),
    ('D1', '仅快速读时复制入口可见', check_d1),
    ('D2', '深度 dump 展开后 M == N', check_d2),
    ('D3', '快速读折叠带具体条数', check_d3),
    ('D4', '导出文本：日期疑似 / 说明与学号分行', check_d4),
    ('D5', '读不到卡时显式「未识别 / —」', check_d5),
    ('D6', '认证门未知项照抄、无猜测', check_d6),
    ('E1', '学号杀进程后回填', check_e1),
    ('E2', '写盘防抖 ≤2 次且不丢最后一位', check_e2),
    ('E3', '忘卡后学号输入框仍在', check_e3),
    ('E4', '两个 store 无凭据字段 + 边界写明', check_e4),
]

MANIFEST_TEMPLATE = {
    'layouts': {
        # 一屏装不下时可给数组（同一页的滚动快照，按自上而下顺序拼接）
        'settings_fresh': ['layout-01-settings-fresh-top.json',
                           'layout-02-settings-fresh-bottom.json'],
        'seat_after_tap': 'layout-02-seat.json',
        'login_page': 'layout-03-login.json',
        'settings_nonfc': 'layout-04-settings-nonfc.json',
        'settings_after_forget': 'layout-05-after-forget.json',
        'settings_relaunch': 'layout-06-relaunch.json',
        'settings_deep_expanded': 'layout-07-deep-expanded.json',
        'settings_from_entries': 'layout-08-settings-from-entries.json',
        # 「读过卡」那一屏（D1/D3 用；与 A1/B2 的未存卡态不是同一屏）
        'settings_read': 'layout-09-settings-read.json',
    },
    'logs': ['hilog-nfc5.log'],
    'prefs': {
        'fresh': 'prefs-fresh.json',
        'configured': 'prefs-configured.json',
        'after_forget': 'prefs-after-forget.json',
        'relaunch': 'prefs-relaunch.json',
    },
    'dump_text': 'dump-text.txt',
    # 跑过「研究 6982」之后复制出来的那份（D6 用；含 [认证门研究] 的未知项）
    'dump_text_authgate': 'dump-text-authgate.txt',
    'dump_text_nocard': 'dump-text-nocard.txt',
    'observations': {
        'a2_tap_schedule_first': False,
        'a2_tap_seat': False,
        'a3_no_toast': False,
        'a3_no_nav': False,
        'a3_no_vibrate': False,
        'a4_logged_out_tap_login': False,
        'a5_inpage_read_ok': False,
        'a6_background_no_nav': False,
        'a7_switch_off_no_reaction': False,
        'b1_same_page': False,
        'b4_quick_name': False,
        'b4_quick_student_id': False,
        'b4_gate_three_parts': False,
        'b4_deep_lines': 0,
        'b4_classic_lines': 0,
        'b4_first_round_two_sw': False,
        'c4_sticker_label_ok': False,
        'c5_external_no_jump': False,
        'c5_no_banner': False,
        'd1_toast': False,
        'd2_expanded_all': False,
        'e1_filled': '1120****55',
        'e2_write_count': 0,
        'e2_last_char_ok': False,
    },
}


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description='NFC5 真机判据检查器（无证据一律 PENDING，退出码 2≠通过）')
    parser.add_argument('--evidence', default=str(DEFAULT_EVIDENCE),
                        help='证据目录（默认脚本所在目录）')
    parser.add_argument('--red', default=None, metavar='ID',
                        help='把这条判据反转成 FAIL（自证可证伪）')
    parser.add_argument('--only', default=None, help='只跑这些判据（逗号分隔，如 A5,B4）')
    parser.add_argument('--json', action='store_true', help='附机器可读 JSON')
    parser.add_argument('--emit-manifest', action='store_true', help='打印 manifest 模板后退出')
    args = parser.parse_args(argv)

    if args.emit_manifest:
        print(json.dumps(MANIFEST_TEMPLATE, ensure_ascii=False, indent=2))
        return 0

    evidence = Evidence(Path(args.evidence))
    if '__invalid__' in evidence.manifest:
        print('⚠️ manifest.json 解析失败：%s' % evidence.manifest['__invalid__'])
        print('   —— 按"无证据"处理（全部 PENDING），绝不当作通过。\n')

    selected = None
    if args.only:
        selected = {x.strip().upper() for x in args.only.split(',') if x.strip()}

    rows = []
    countered = False
    for cid, title, fn in CRITERIA:
        if selected is not None and cid not in selected:
            continue
        try:
            status, detail = fn(evidence)
        except Exception as exc:  # 判据脚本自身崩了也不能算通过
            status, detail = PENDING, '判据执行异常（按未验证处理）：%r' % exc
        if args.red is not None and args.red.upper() == cid:
            countered = True
            if status == PASS:
                status = FAIL
                detail = '[--red 自证] 本条本应 PASS，被强制反转成 FAIL：' + detail
            elif status == PENDING:
                detail = '[--red 自证] 无证据，**无法反向证明**（先补齐证据再自证）：' + detail
            else:
                detail = '[--red 自证] 本条本就 FAIL，无法再反转：' + detail
        rows.append((cid, status, title, detail))

    width = max((len(r[0]) for r in rows), default=2)
    print('NFC5 真机判据检查 —— 证据目录：%s' % args.evidence)
    print('（PASS 必须有证据；PENDING = 没验，不等于通过；退出码 0/1/2）\n')
    for cid, status, title, detail in rows:
        print('%-*s  %-7s %s' % (width, cid, status, title))
        print('        %s' % detail)

    n_pass = sum(1 for r in rows if r[1] == PASS)
    n_fail = sum(1 for r in rows if r[1] == FAIL)
    n_pend = sum(1 for r in rows if r[1] == PENDING)
    print('\n合计：PASS %d / FAIL %d / PENDING %d' % (n_pass, n_fail, n_pend))

    if args.red is not None and not countered:
        print('⚠️ --red %s 没有匹配到判据号（可选：%s）'
              % (args.red, ','.join(c[0] for c in CRITERIA)))
        return 3

    if n_fail > 0:
        code = 1
        print('结果：存在 FAIL —— 真机判据不成立，必须修。')
    elif n_pend > 0:
        code = 2
        print('结果：无 FAIL，但存在 PENDING —— 证据没采齐，**不算通过**。')
    else:
        code = 0
        print('结果：全部 PASS（每条都有证据）。')

    if args.json:
        print('\n--- JSON ---')
        print(json.dumps({'rows': [{'id': c, 'status': s, 'title': t, 'detail': d}
                                   for c, s, t, d in rows],
                          'exit': code}, ensure_ascii=False, indent=2))
    return code


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
