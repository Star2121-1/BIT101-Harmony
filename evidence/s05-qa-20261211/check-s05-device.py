#!/usr/bin/env python3
"""S05「课表显示开关」真机判据检查器 —— 骨架 + 可证伪自检。

本轮（2026-12-11）只交付**骨架**：设备上还是 alpha.72，不是目标包，所以没有任何真实
证据；本脚本在此状态下必须把 34 条判据**全部报 PENDING**，退出码 ``2``。
真机采集完成后按本文件 §输入契约 填 `manifest.json` 与证据文件，再跑一次才算数。

设计纪律（先读这 6 条）
-----------------------
1. **缺证据一律 PENDING**，不是 PASS。猜出来的绿比红更危险。
2. **PENDING ≠ 通过**。退出码：
   - ``0`` 全部 PASS（无 PENDING、无 FAIL、无 MANUAL）
   - ``1`` 至少一条 FAIL（真机判据不成立）
   - ``2`` 无 FAIL，但存在 PENDING / MANUAL（证据没采齐或需人眼确认 —— **不算通过**）
3. **可证伪**：``--red <判据号>`` 把一条 PASS 强制反转成 FAIL，用来证明本脚本不是
   "永远打印绿"的摆设；目标非 PASS 时如实说"无法反转"。
4. **MANUAL 是独立状态**：D3（关考试色块后考试列表仍完整）按架构师要求**必须手验**，
   脚本标 ``MANUAL`` 并打印手验步骤，不假装自动判。手验旁证落进 observations 后
   才会升级成 PASS（输出仍带 ``[obs]``）。
5. **只读**：只读证据目录与仓库源码 / 只跑纯函数 node 断言，绝不改源码、不装包、不碰设备。
6. **证据目录不预设**：默认取脚本所在目录，``--evidence DIR`` 指真实采集目录。

已定口径（验收时别搞反，按顺序读）
----------------------------------
1. **A2 是错位 bug 的唯一直接判据**：不能只看"列数变 6/5"。脚本会从两份 layout 里
   按表头 x 区间把课名分列，**逐列**比对「周一→周一、周二→周二…」；如果关周末后的
   周一列装的是原来的周二那批课，A2 判 FAIL 并明说"整体错位一天（INV-1）"。
   课名被省略号截断时按前缀兼容比对（`计算机系…` 与 `计算机系统导论` 视为同一门）。
2. **C1 的 12:50 是"恰好 5.0"**：12:50 = 770min 落在**第 5/6 节边界**（权重 5.0），
   不是"5 与 6 之间"的某个 5.5。脚本断言 ``weight == 5``，**不许**编造中间值。
3. **C5 的"仅本周"**：架构 §9 Q3 已定"时间线只在当前周画"。若主理人后续改回 Android
   口径（非本周也画），把 observations 的 ``c5_only_current_week`` 置 false，判据自动
   改判为"非本周也必须画线"。
4. **A1/A2 的"5/6 列"只在"无周末补课"的周成立**：Q1 定案②说"被隐藏列若有补课则强制显示"
   ⇒ 补课周关周六会多出 1 列。**A1/A2 必须挑无周末补课的周采集**；若只能在补课周采，
   把强制显示的星期写进 ``a1_forced_dows`` / ``a2_forced_dows``（如 ``[6]``），脚本按
   「基础列 + 强制列（按 dow 升序）」判，并把补课列从逐列课名比对里**排除**
   （它装的是别天的课，与 7 列基线逐列比对必然不等 —— 那不是错位）。
   （2026-12-11 主理人裁决：采纳此处理，PRD 将补一句「A1/A2 的列数指基础列，补课强制列另计」。）
5. **切列用"网格列容器"，绝不用表头 x 区间**（2026-12-11 主理人硬约束）：表头 Row 有
   `.padding({left:6,right:6})`、网格 Row 没有 ⇒ 表头整体右移约 6vp、天列宽差 `12/n` vp
   （1224px 屏约 20px）。用表头区间切网格文本会把**贴边的长课名**切到区间外，误判成
   "该列没课"→ A2 假 FAIL。实现：`grid_slices()` 先找网格列容器（`layoutWeight(1)` 的
   那列，带 `columnBg` 背景）；识别不到就退化成「网格 Row 的 bounds 减时间列 40vp 后
   按可见列等分」；两条都不通则 **PENDING**（不猜）。文本归属用**列中心最近邻**
   （阈值 0.6×列宽），方向上是"宁可不收也不硬塞"。
   ⚠️ 表头与网格这 6vp 差异**本批不修**（属既存差异，动了会碰 R1 的逐像素不变），
   已登记为 PRD §9 的 X-3。**A1/A2 判的是"列数与课名归属"，不是"表头是否与网格像素对齐"**
   —— 不要把对齐差异写成失败项。

已裁决的口径（2026-12-11，主理人；不要再改断言，只认这些口径）
----------------------------------------------------------------
* **A8 不排真机场景**：清 `firstDay` 会破坏用户真实学期数据，代价与收益不成比例；该分支是
  纯防御性（无开学日 + 关周末不崩），已由 `visibleDaysOf(null/0)` 单测覆盖。因此 A8 在
  **没有 `grid_no_firstday` 证据时固定报 PENDING，理由就是这句**（不是"未验"了事）。
  若某次采集碰巧带了该 layout，仍按实判 —— 保住"证据齐则可达 EXIT=0"的自洽性。
* **E1 = 两套栅栏各自的拆红都算**：`test-scheduledisplay`（逐键 7 键）与 `test-s05grid`
  （INV-3 闸门命中数）任一拆红能证明对应断言有效，都计入 E1；两套拆红日志都要登记进
  `red_logs`，只登记一套也能过，但 detail 会写明"另一套缺"。
* **C1 断言 `== 5`**（12:50 恰好第 5/6 节边界），PRD 文案已由 PM 同步为「权重 5.0」。
* **D5 必须有前置旁证** `observations.d5_other_week_exam_title`：先证明"那一周确实有非本周
  考试"，否则"没画出来"是空判据 → PENDING。
* **验收排期按架构（T05 收尾），不看 PRD §8**。

输入契约（`manifest.json` —— 唯一索引）
--------------------------------------
::

    {
      "device": {
        "serial": "…", "model": "…",
        "build_version": "1.0.0-alpha.73", "version_code": 73,
        "captured_at": "2026-12-11T15:02:00+08:00"
      },
      "layouts":  { "<key>": "layout-xx.json" | ["a.json", "b.json"] },
      "logs":     ["hilog-s05.log"],
      "prefs":    { "<key>": "prefs-xx.json" },
      "suites":   { "scheduledisplay": "logs/test-scheduledisplay.log",
                    "currenttimeline": "logs/test-currenttimeline.log",
                    "s05grid": "logs/test-s05grid.log",
                    "s05exam": "logs/test-s05exam.log" },
      "red_logs": { "scheduledisplay": "red/fence-red-scheduledisplay.log",
                    "s05grid": "red/fence-red-s05grid.log" },
      "observations": { "<flag>": <bool|number|string> },
      "notes": "采集人 / 设备 / 场景顺序的自由文本"
    }

``layouts`` 允许一个 key 写数组（同一屏的滚动快照，按自上而下顺序拼接）。
`dumpLayout` 抓不到的事实（toast / 跳页 / 眼判对齐 / 像素一致 / 手验）一律进
``observations``，凡依赖它们的判据输出带 ``[obs]`` 标记。

layout key 全表（缺哪个就哪条 PENDING，见每条 detail）
------------------------------------------------------
设置页：``settings_all_on`` / ``settings_weekend_off`` / ``settings_only_sunday_off`` /
``settings_relaunch``
网格（本周）：``grid_7col``（基线，高亮开/时间线关/考试关）、``grid_sat_off_6col``、
``grid_weekend_off_5col``、``grid_7col_scrolled``、``grid_weekend_off_scrolled``、
``grid_weekend_off_today_sat``、``grid_no_firstday``
今日高亮：``grid_hl_on`` / ``grid_hl_off`` / ``grid_hl_back_on`` /
``grid_week6_hl_off`` / ``grid_week6_hl_on``
时间线：``grid_timeline_on`` / ``grid_timeline_off`` / ``grid_timeline_back_on`` /
``grid_timeline_early`` / ``grid_timeline_late`` / ``grid_timeline_week6`` /
``grid_timeline_custom``
考试：``grid_exam_on`` / ``grid_exam_off`` / ``grid_exam_unparsed`` /
``grid_exam_other_week`` / ``exam_page_after_tap`` / ``exam_page_after_off``
详情/回归：``detail_before_off`` / ``detail_after_off`` /
``grid_weekend_off_makeup`` / ``grid_baseline_before``（alpha.72 采集，可选）

observations 全表（打印见 ``--emit-manifest``）
----------------------------------------------
A2 旁证（`a2_columns_match`）、A1/A2 补课强制列（`a1_forced_dows` / `a2_forced_dows`）、
A3 详情文本（`a3_detail_line` / `a3_makeup_badge`）、
A4 课名样本（`a4_course_name_sample`）、A6 提示文案（`a6_hint_text`）、
B1 今天列（`b1_today_label`）、B2 逐像素（`b2_pixel_identical`）、
C2 期望节次（`c2_expected_section`）、C5 口径（`c5_only_current_week`）、
C6 回前台时刻（`c6_return_now`）、C7 后台无 tick（`c7_bg_no_tick`）、
D1 考试（`d1_exam_title` / `d1_exam_dow` / `d1_begin_section` / `d1_end_section`）、
D2 跳页（`d2_jumped_to_exam_page`）、D3 手验（`d3_manual_exam_list_complete`）、
D4 未识别数（`d4_unparsed_count`）、D5 非本周考试标题（`d5_other_week_exam_title`）、R1/R2/R3/R4/R5/R6 回归旁证、
X-1 读屏（`x1_reader_monday` / `x1_reader_sunday`）、X-2 toast（`x2_fail_toast`）。

用法
----
::

    python check-s05-device.py                    # 读默认证据目录（当前应为全 PENDING，退出 2）
    python check-s05-device.py --evidence D:/real # 指真实采集目录
    python check-s05-device.py --red A2           # 自证：A2 必须变 FAIL（其余不动）
    python check-s05-device.py --only A2,C2       # 只跑这几条（排障用）
    python check-s05-device.py --emit-manifest    # 打印 manifest 模板
    python check-s05-device.py --json             # 附机器可读结果

判据覆盖（PRD `docs/s05-increment-prd.md` §5 全量）
--------------------------------------------------
A1–A8（周末列）/ B1–B4（今日高亮）/ C1–C8（当前时间线）/ D1–D5（考试色块）/
E1–E3（栅栏）/ R1–R6（跨项回归）= **34 条**，另加 2 条相邻缺陷验据 X-1 / X-2
（架构 §0-8 要求"各带独立验据"，标 ``附``，不计入 34 条）。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

PASS = 'PASS'
FAIL = 'FAIL'
PENDING = 'PENDING'
MANUAL = 'MANUAL'

HERE = Path(__file__).resolve()
REPO = HERE.parents[2]
DEFAULT_EVIDENCE = HERE.parent
SRC_ROOT = REPO / 'entry' / 'src' / 'main' / 'ets'

WEEK_LABELS = ['周一', '周二', '周三', '周四', '周五', '周六', '周日']

#: PRD §3.5 e-1 / Android SettingDataStore.kt:85-109 的 7 个默认值（N-2：本批不许改）
DEFAULT_FLAGS = {
    'course_schedule_show_saturday': True,
    'course_schedule_show_sunday': True,
    'course_schedule_show_border': False,
    'course_schedule_show_highlight_today': True,
    'course_schedule_show_divider': True,
    'course_schedule_show_current_time': True,
    'course_schedule_show_exam_info': True,
}


# ────────────────────────────── 证据装载 ──────────────────────────────
class Evidence:
    """证据目录的只读视图：缺失即 ``None``，永不"默认通过"。"""

    def __init__(self, root: Path) -> None:
        self.root = root
        self.manifest: dict = {}
        path = root / 'manifest.json'
        if path.is_file():
            try:
                self.manifest = json.loads(path.read_text(encoding='utf-8'))
            except json.JSONDecodeError as exc:
                # 证据坏了要显式说，不能当"没证据"以外的东西
                self.manifest = {'__invalid__': str(exc)}
        if not isinstance(self.manifest, dict):
            self.manifest = {'__invalid__': 'manifest.json 顶层不是对象'}
        self._layouts: dict[str, list | None] = {}
        self._prefs: dict[str, dict | None] = {}
        self._logs: str | None = None

    # -- 基础路径 --
    def _file(self, name) -> Path | None:
        if not isinstance(name, str) or name == '':
            return None
        path = self.root / name
        return path if path.is_file() else None

    def _table(self, section: str) -> dict:
        table = self.manifest.get(section)
        return table if isinstance(table, dict) else {}

    # -- layouts --
    def layout(self, key: str) -> list | None:
        """取一份 layout；允许一个 key 对应多份文件（同屏滚动快照按序拼接）。"""
        if key in self._layouts:
            return self._layouts[key]
        entry = self._table('layouts').get(key)
        names: list[str] = []
        if isinstance(entry, str):
            names = [entry]
        elif isinstance(entry, list):
            names = [str(x) for x in entry]
        merged: list = []
        for name in names:
            path = self._file(name)
            if path is None:
                continue
            try:
                merged.extend(flatten(json.loads(path.read_text(encoding='utf-8'))))
            except (json.JSONDecodeError, OSError):
                # 单份坏掉就跳过；全坏等价于没证据 → None
                continue
        nodes = merged if merged else None
        self._layouts[key] = nodes
        return nodes

    # -- prefs --
    def prefs(self, key: str) -> dict | None:
        if key in self._prefs:
            return self._prefs[key]
        data: dict | None = None
        path = self._file(self._table('prefs').get(key))
        if path is not None:
            try:
                loaded = json.loads(path.read_text(encoding='utf-8'))
                data = loaded if isinstance(loaded, dict) else None
            except (json.JSONDecodeError, OSError):
                data = None
        self._prefs[key] = data
        return data

    # -- logs --
    @property
    def logs(self) -> str | None:
        if self._logs is not None:
            return self._logs or None
        names = self.manifest.get('logs')
        if isinstance(names, str):
            names = [names]
        chunks: list[str] = []
        if isinstance(names, list):
            for name in names:
                path = self._file(name)
                if path is not None:
                    try:
                        chunks.append(path.read_text(encoding='utf-8', errors='replace'))
                    except OSError:
                        continue
        self._logs = '\n'.join(chunks)
        return self._logs or None

    # -- 既有套件日志 / 拆红日志 --
    def suite(self, key: str) -> str | None:
        path = self._file(self._table('suites').get(key))
        if path is None:
            return None
        try:
            return path.read_text(encoding='utf-8', errors='replace')
        except OSError:
            return None

    def red_log(self, key: str) -> str | None:
        path = self._file(self._table('red_logs').get(key))
        if path is None:
            return None
        try:
            return path.read_text(encoding='utf-8', errors='replace')
        except OSError:
            return None

    # -- observations --
    def flag(self, name: str):
        obs = self.manifest.get('observations')
        if not isinstance(obs, dict):
            return None
        return obs.get(name)


# ────────────────────────────── layout 解析 ──────────────────────────────
def parse_bounds(text) -> tuple[float, float, float, float] | None:
    """``"[x1,y1][x2,y2]"`` → (x1, y1, x2, y2)；形状不对返回 None。"""
    if not isinstance(text, str):
        return None
    match = re.match(r'^\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]$', text.strip())
    if match is None:
        return None
    x1, y1, x2, y2 = (float(g) for g in match.groups())
    return (x1, y1, x2, y2)


def flatten(node, out: list | None = None) -> list:
    """把 dumpLayout 的嵌套 children 摊平成一维节点表（保持遍历顺序）。

    uitest dumpLayout 的节点形状是 ``{"attributes": {...}, "children": [...]}``；
    不同 SDK 版本字段略有出入，这里只取本脚本要用的几项，缺失就当空。
    """
    if out is None:
        out = []
    if isinstance(node, dict):
        attrs = node.get('attributes')
        if isinstance(attrs, dict):
            bounds = parse_bounds(attrs.get('bounds'))
            out.append({
                'text': str(attrs.get('text', '') or ''),
                'type': str(attrs.get('type', '') or ''),
                'bg': str(attrs.get('backgroundColor', '') or ''),
                'checked': str(attrs.get('checked', '') or '').lower(),
                'enabled': str(attrs.get('enabled', '') or '').lower(),
                'desc': str(attrs.get('description', '') or ''),
                'bounds': bounds,
            })
        for child in node.get('children') or []:
            flatten(child, out)
    elif isinstance(node, list):
        for child in node:
            flatten(child, out)
    return out


def with_bounds(nodes: list) -> list:
    return [n for n in nodes if n['bounds'] is not None]


def cx_of(node: dict) -> float:
    return (node['bounds'][0] + node['bounds'][2]) / 2


def cy_of(node: dict) -> float:
    return (node['bounds'][1] + node['bounds'][3]) / 2


def text_nodes(nodes: list) -> list:
    return [n for n in nodes if n['text'].strip()]


def header_columns(nodes: list) -> list[dict] | None:
    """从表头行抓出「周一..周日」列，按 x 从左到右排序。

    做法：候选 = 文本**恰好**是周X 的节点；按 y1 聚簇（±12px），取点数最多的一簇
    （表头一行）；同一簇内按 x 排序、按标签去重。少于 2 列 ⇒ None（没表头不算有证据）。
    """
    candidates = [n for n in with_bounds(nodes) if n['text'].strip() in WEEK_LABELS]
    if len(candidates) < 2:
        return None
    groups: list[list[dict]] = []
    for node in sorted(candidates, key=lambda n: n['bounds'][1]):
        for group in groups:
            if abs(group[0]['bounds'][1] - node['bounds'][1]) <= 12:
                group.append(node)
                break
        else:
            groups.append([node])
    group = max(groups, key=len)
    if len(group) < 2:
        return None
    cols: list[dict] = []
    seen: set[str] = set()
    for node in sorted(group, key=cx_of):
        label = node['text'].strip()
        if label in seen:
            continue
        seen.add(label)
        cols.append({'label': label, 'x1': node['bounds'][0], 'x2': node['bounds'][2],
                     'y1': node['bounds'][1], 'y2': node['bounds'][3]})
    return cols if len(cols) >= 2 else None


def grid_box(nodes: list, cols: list[dict]) -> tuple[float, float, float, float] | None:
    """网格内容区：x 取表头左右边界，y 从**表头带底沿**到下沿。

    表头带 = 与"周X"同一行的所有节点（列头日期「10/8」就在这一带）。若只用周X文字的
    y2 当上沿，列头日期会被当成"课名"参与 A2 比对 —— 而日期本来就该逐列不同。
    """
    band_lo = min(c['y1'] for c in cols) - 20
    band_hi = max(c['y2'] for c in cols) + 20
    band_bottom = max(c['y2'] for c in cols) + 24
    band_nodes = [n for n in with_bounds(nodes)
                  if band_lo <= n['bounds'][1] <= band_hi
                  and n['bounds'][3] <= band_bottom]
    top = max([c['y2'] for c in cols] + [n['bounds'][3] for n in band_nodes])
    left = min(c['x1'] for c in cols)
    right = max(c['x2'] for c in cols)
    # 只看**落在网格横向范围内**的节点：整页 root / 页面容器（宽 0..屏宽）会把 bottom
    # 撑到屏幕底部，导致列容器被误判成"不足网格高度七成"。
    below = [n for n in with_bounds(nodes)
             if n['bounds'][3] > top + 2
             and n['bounds'][0] >= left - 2 and n['bounds'][2] <= right + 2]
    if not below:
        return None
    bottom = max(n['bounds'][3] for n in below)
    return (left, top, right, bottom)


def column_containers(nodes: list, cols: list[dict], box) -> list[dict] | None:
    """识别"每列容器"：高 ≥ 网格高度一半、宽 < 网格宽度 60% 的节点，按 x1 归并。

    这是 A1「表头列数 == 网格列数」的机器判法：列数变化时容器个数会跟着变，
    而只看表头是看不出"表头 5 列、网格 7 列"的。
    """
    if box is None:
        return None
    left, top, right, bottom = box
    grid_h = max(1.0, bottom - top)
    grid_w = max(1.0, right - left)
    found: list[dict] = []
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        h = y2 - y1
        w = x2 - x1
        if h < grid_h * 0.5 or w >= grid_w * 0.6 or w < grid_w * 0.05:
            continue
        if x2 < left - 2 or x1 > right + 2:
            continue
        if y1 < top - 2:
            continue
        merged = False
        for item in found:
            if abs(item['x1'] - x1) <= 8 and abs(item['w'] - w) <= max(8.0, w * 0.2):
                item['h'] = max(item['h'], h)
                merged = True
                break
        if not merged:
            found.append({'x1': x1, 'w': w, 'h': h, 'y1': y1})
    if len(found) < 2:
        return None
    return sorted(found, key=lambda i: i['x1'])


def column_bgs(nodes: list, cols: list[dict], box) -> dict[str, str] | None:
    """每列底色（A1/B 系列靠它判"列数"和"今日列有没有底色"）。

    取「高 ≥ 网格高度 70% 且 bg 非空」的容器，按 x 中心落到表头列区间。
    """
    if box is None:
        return None
    left, top, right, bottom = box
    grid_h = max(1.0, bottom - top)
    result: dict[str, str] = {}
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        if y2 - y1 < grid_h * 0.7 or node['bg'] == '':
            continue
        if x2 < left - 2 or x1 > right + 2:
            continue
        center = (x1 + x2) / 2
        for col in cols:
            if col['x1'] - 2 <= center <= col['x2'] + 2:
                # 同一列可能有多个容器（内层 Column 透明/外层 Stack 有色），取有色且最宽的
                prev = result.get(col['label'])
                if prev is None or prev == '':
                    result[col['label']] = node['bg']
                break
    return result or None


def header_bgs(nodes: list, cols: list[dict]) -> dict[str, str] | None:
    """表头列底色（B1 的"表头不再铺今日色"）。"""
    result: dict[str, str] = {}
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        if node['bg'] == '' or y2 - y1 > 200 or y2 - y1 < 8:
            continue
        center = (x1 + x2) / 2
        for col in cols:
            if not (col['y1'] - 24 <= y1 <= col['y2'] + 12):
                continue
            if col['x1'] - 2 <= center <= col['x2'] + 2:
                if col['label'] not in result:
                    result[col['label']] = node['bg']
                break
    return result or None


def section_rows(nodes: list, cols: list[dict], box) -> dict[int, dict] | None:
    """从时间列抓 1..13 节的纵向位置（时间列在表头 x1 左侧）。"""
    if box is None:
        return None
    left = box[0]
    rows: dict[int, dict] = {}
    for node in with_bounds(nodes):
        text = node['text'].strip()
        if not re.match(r'^\d{1,2}$', text):
            continue
        if cx_of(node) >= left:
            continue
        sec = int(text)
        if not 1 <= sec <= 13 or sec in rows:
            continue
        rows[sec] = {'y1': node['bounds'][1], 'y2': node['bounds'][3]}
    if len(rows) < 10:
        return None
    return rows


def cell_h_px(rows: dict[int, dict]) -> float | None:
    centers = sorted(((s, (r['y1'] + r['y2']) / 2) for s, r in rows.items()))
    if len(centers) < 3:
        return None
    gaps = [b[1] - a[1] for a, b in zip(centers, centers[1:]) if b[1] > a[1]]
    if not gaps:
        return None
    gaps.sort()
    return gaps[len(gaps) // 2]


TIMELINE_MIN_H = 1.0
TIMELINE_MAX_H = 9.0


def timeline_lines(nodes: list, cols: list[dict], box) -> list[dict] | None:
    """找时间线：宽 ≥ 网格宽 80%、高 1..9px、y 在网格内、底色非空的横条。"""
    if box is None:
        return None
    left, top, right, bottom = box
    grid_w = max(1.0, right - left)
    lines: list[dict] = []
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        w = x2 - x1
        h = y2 - y1
        if w < grid_w * 0.8 or not (TIMELINE_MIN_H <= h <= TIMELINE_MAX_H):
            continue
        if node['bg'] == '' or node['bg'].upper() in ('#00000000', 'TRANSPARENT'):
            continue
        if y2 < top - 2 or y1 > bottom + 2:
            continue
        lines.append({'y': (y1 + y2) / 2, 'h': h, 'w': w})
    return lines


NOISE = re.compile(
    r'^(\d{1,2}|\d{1,2}:\d{2}|\d{1,2}[/-]\d{1,2}|\d{1,2}月\d{1,2}日|周[一二三四五六日]|周\d+|第\s*\d+\s*节|'
    r'放假|补课|按周[一二三四五六日]|今天|无教学安排|考试)$'
)


def normalize_name(text: str) -> str:
    name = text.strip().replace('（考试）', '').replace('(考试)', '')
    name = re.sub(r'[.…]+$', '', name).strip()
    return name


def prefix_match(a: str, b: str) -> bool:
    """截断兼容：``计算机系``（省略号已剥）与 ``计算机系统导论`` 视为同一门。"""
    if not a or not b:
        return a == b
    short, long = (a, b) if len(a) <= len(b) else (b, a)
    return long.startswith(short) and (len(short) >= 2 or short == long)


def grid_row(nodes: list, cols: list[dict], box) -> dict | None:
    """找网格那条 Row（宽≈整行、高≈网格高、上沿与网格区对齐）。

    为什么要找它：**表头 Row 有 `padding{left:6,right:6}`，网格 Row 没有**（既存差异，
    已裁决本批不修、登记 X-3）。所以表头的 x 区间整体右移约 6vp 且列宽略窄，
    拿它切网格文本会把贴边的长课名切到区间外 → 假的"该列没课"。
    """
    if box is None or not cols:
        return None
    left, top, right, bottom = box
    grid_h = max(1.0, bottom - top)
    est_w = max(1.0, right - left)
    best: dict | None = None
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        if 'Row' not in node['type']:
            continue
        if y2 - y1 < grid_h * 0.5 or x2 - x1 < est_w * 0.8:
            continue
        if abs(y1 - top) > max(20.0, grid_h * 0.1):
            continue
        if best is None or (x2 - x1) > (best['x2'] - best['x1']):
            best = {'x1': x1, 'y1': y1, 'x2': x2, 'y2': y2}
    return best


def _time_column_width(nodes: list, row: dict, box) -> float | None:
    """网格 Row 里最左侧那条窄列（时间列 40vp）的宽度；找不到返回 None。"""
    if box is None:
        return None
    grid_h = max(1.0, box[3] - box[1])
    row_w = max(1.0, row['x2'] - row['x1'])
    widths: list[float] = []
    for node in with_bounds(nodes):
        x1, y1, x2, y2 = node['bounds']
        if abs(x1 - row['x1']) > 2:
            continue
        if y2 - y1 < grid_h * 0.5 or (x2 - x1) > row_w * 0.2:
            continue
        widths.append(x2 - x1)
    if not widths:
        return None
    widths.sort()
    return widths[len(widths) // 2]


def grid_slices(nodes: list, cols: list[dict], box) -> list[dict] | None:
    """列切分：**网格列容器优先**，退化到「网格 Row 减时间列后按可见列等分」。

    ⚠️ 一律**不用表头 x 区间**（表头有 6vp padding，网格没有；见 grid_row 注释）。
    两条路都走不通 ⇒ None（调用方按"定位不到网格"报 PENDING，绝不猜）。
    """
    if not cols or box is None:
        return None
    containers = column_containers(nodes, cols, box)
    if containers is not None and len(containers) == len(cols):
        return [{'label': col['label'], 'x1': item['x1'], 'x2': item['x1'] + item['w']}
                for col, item in zip(cols, containers)]
    row = grid_row(nodes, cols, box)
    if row is None:
        return None
    time_w = _time_column_width(nodes, row, box)
    if time_w is None:
        return None
    left = row['x1'] + time_w
    total = row['x2'] - left
    if total <= 0:
        return None
    width = total / len(cols)
    return [{'label': col['label'], 'x1': left + i * width, 'x2': left + (i + 1) * width}
            for i, col in enumerate(cols)]


def column_texts(nodes: list, cols: list[dict], box) -> dict[str, list[str]] | None:
    """把网格里的每条文本按**列中心最近邻**分到列，返回 {周一: [课名, 教室, …]}。

    距离阈值 0.6×列宽：超出即视为"不在网格列内"（时间列、屏外残片），直接丢弃 ——
    绝不硬塞给最近的列。排除项：节次号、时刻、列头日期、周X、放假/按周X 角标。
    """
    if box is None:
        return None
    slices = grid_slices(nodes, cols, box)
    if not slices:
        return None
    _, top, _, bottom = box
    widths = sorted(s['x2'] - s['x1'] for s in slices)
    col_w = widths[len(widths) // 2]
    centers = [((s['x1'] + s['x2']) / 2, s['label']) for s in slices]
    result: dict[str, list[str]] = {c['label']: [] for c in cols}
    for node in text_nodes(nodes):
        if node['bounds'] is None:
            continue
        _, y1, _, y2 = node['bounds']
        if y1 < top - 2 or y2 > bottom + 4:
            continue
        center = cx_of(node)
        label, dist = min(((lbl, abs(center - c)) for c, lbl in centers),
                          key=lambda pair: pair[1])
        if dist > col_w * 0.6:
            continue
        raw = node['text'].strip()
        if NOISE.match(raw):
            continue
        name = normalize_name(raw)
        if len(name) < 2:
            continue
        result[label].append(name)
    return result


def set_match(left: list[str], right: list[str]) -> tuple[bool, list[str]]:
    """两组文本按"前缀兼容"双向覆盖；返回 (是否匹配, 不匹配样本)。"""
    unmatched: list[str] = []
    for item in left:
        if not any(prefix_match(item, other) for other in right):
            unmatched.append(item)
    for item in right:
        if not any(prefix_match(item, other) for other in left):
            unmatched.append(item)
    return (len(unmatched) == 0, unmatched[:6])


def mismatch_columns(before: dict[str, list[str]], after: dict[str, list[str]],
                     labels: list[str]) -> list[str]:
    bad = []
    for label in labels:
        ok, sample = set_match(after.get(label, []), before.get(label, []))
        if not ok:
            bad.append('%s(差 %s)' % (label, '/'.join(sample) or '空集'))
    return bad


def highlighted_labels(bgs: dict[str, str] | None) -> list[str]:
    """底色与众不同的列（多数派 = 普通列）。"""
    if not bgs:
        return []
    counts: dict[str, int] = {}
    for color in bgs.values():
        counts[color] = counts.get(color, 0) + 1
    if len(counts) <= 1:
        return []
    normal = max(counts.items(), key=lambda kv: kv[1])[0]
    return [label for label, color in bgs.items() if color != normal]


def toggle_state_for(layout: list, label: str) -> bool | None:
    """设置页某一行开关的勾选态：找标签文本，取同一行（±24px）的 Toggle。"""
    anchors = [n for n in with_bounds(layout) if n['text'].strip() == label]
    toggles = [n for n in with_bounds(layout) if 'Toggle' in n['type'] or 'Switch' in n['type']]
    if not anchors or not toggles:
        return None
    anchor = anchors[0]
    same_row = [t for t in toggles if abs(cy_of(t) - cy_of(anchor)) <= 24]
    if len(same_row) != 1:
        return None
    return same_row[0]['checked'] == 'true'


def suite_exit(text: str | None) -> int | None:
    """从套件日志里读退出码：约定最后一行 ``EXIT=<n>``；否则找失败特征。"""
    if text is None:
        return None
    matches = re.findall(r'EXIT=(\d+)', text)
    if matches:
        return int(matches[-1])
    if re.search(r'失败套件|FAIL|AssertionError', text):
        return 1
    if re.search(r'通过\s+\d+/\d+|ALL PASS|全部通过', text):
        return 0
    return None


# ────────────────────────────── 判据实现 ──────────────────────────────
# 每条返回 (status, detail)。任何 None 证据都必须走 PENDING。
def _need(*values) -> bool:
    return all(v is not None for v in values)


def _forced(ev: Evidence, name: str) -> list[int]:
    """补课强制显示的星期（Q1 定案②）；缺失/非法一律当 ``[]``。"""
    raw = ev.flag(name)
    if not isinstance(raw, list):
        return []
    return sorted({int(x) for x in raw if isinstance(x, int) and 1 <= x <= 7})


def check_a1(ev: Evidence):
    """只关周六 → 表头 6 列、第 6 列是周日，且**网格列数**也必须是 6。

    ⚠️ 补课冲突：Q1 定案②「被隐藏列若有补课则强制显示」⇒ 补课周里关周六会多出 1 列（周六）。
    所以 A1/A2 **必须在"无周末补课"的周采集**；若确实在补课周采集，把被强制显示的星期
    写进 ``observations.a1_forced_dows``（如 ``[6]``），本判据按「基础列 + 强制列（按 dow 升序）」判，
    并在 detail 里写明排除。默认 ``[]``。
    """
    layout = ev.layout('grid_sat_off_6col')
    if layout is None:
        return PENDING, '缺 grid_sat_off_6col layout（只关周六后的课表网格）'
    cols = header_columns(layout)
    if cols is None:
        return PENDING, 'layout 里抓不到表头「周一..周日」（可能滚出屏/未进课表页）'
    box = grid_box(layout, cols)
    containers = column_containers(layout, cols, box)
    labels = [c['label'] for c in cols]
    forced = _forced(ev, 'a1_forced_dows')
    expect = sorted(set([1, 2, 3, 4, 5, 7] + forced))
    expect_labels = [WEEK_LABELS[d - 1] for d in expect]
    problems = []
    if labels != expect_labels:
        hint = ''
        if sorted(labels) != expect_labels:
            hint = '（若本周六有补课会被强制显示，请把 6 记进 a1_forced_dows）'
        problems.append('表头列序列 = %s（期望 %s）%s'
                        % (','.join(labels), ','.join(expect_labels), hint))
    if containers is None:
        return PENDING, ('网格里识别不出列容器（dump 可能只截了一屏/列容器太矮），'
                         '无法证明"表头列数==网格列数" —— 补一份完整网格 layout')
    if len(containers) != len(labels):
        problems.append('表头 %d 列 / 网格 %d 列（不等即 INV-2 破）'
                        % (len(labels), len(containers)))
    if problems:
        return FAIL, '；'.join(problems)
    tail = ''
    if forced:
        tail = '；含补课强制列 %s（已在期望里显式列出）' % ','.join(
            WEEK_LABELS[d - 1] for d in forced)
    return PASS, '表头与网格同为 %d 列，末列为%s（容器 %d）%s' % (
        len(labels), labels[-1], len(containers), tail)


def check_a2(ev: Evidence):
    """两周末都关 → 5 列，且**逐列**核对课名仍是"原来那一天的课"。

    补课强制列（Q1 定案②）会多出列、且装的是**别天**的课 —— 它们不可能与 7 列基线逐列相等，
    所以**排除**，并把被排除的星期写进 detail（``observations.a2_forced_dows``，默认 ``[]``）。
    """
    before = ev.layout('grid_7col')
    after = ev.layout('grid_weekend_off_5col')
    if not _need(before, after):
        return PENDING, '缺 grid_7col 与 grid_weekend_off_5col 两份 layout（A2 必须逐列比对）'
    cols_b = header_columns(before)
    cols_a = header_columns(after)
    if not _need(cols_b, cols_a):
        return PENDING, '至少一份 layout 抓不到表头（无法定位列）'
    labels = [c['label'] for c in cols_a]
    forced = _forced(ev, 'a2_forced_dows')
    expect = sorted(set([1, 2, 3, 4, 5] + forced))
    expect_labels = [WEEK_LABELS[d - 1] for d in expect]
    if labels != expect_labels:
        hint = ''
        if sorted(labels) != expect_labels:
            hint = '（若周末有补课会被强制显示，请把对应星期记进 a2_forced_dows）'
        return FAIL, '关周末后表头列序列 = %s（期望 %s）%s' % (
            ','.join(labels), ','.join(expect_labels), hint)
    texts_b = column_texts(before, cols_b, grid_box(before, cols_b))
    texts_a = column_texts(after, cols_a, grid_box(after, cols_a))
    if not _need(texts_b, texts_a):
        return PENDING, '至少一份 layout 定位不到网格内容区'
    base_labels = [WEEK_LABELS[d - 1] for d in (1, 2, 3, 4, 5)]
    if not any(texts_a.get(l) for l in base_labels) and not any(
            texts_b.get(l) for l in base_labels):
        return PENDING, '两份 layout 都抓不到任何课名（空周/截屏不含网格），逐列比对无意义'
    empty_both = [l for l in base_labels if not texts_a.get(l) and not texts_b.get(l)]
    bad = mismatch_columns(texts_b, texts_a, base_labels)
    if not bad:
        detail = '逐列课名一致（%s）' % '，'.join(
            '%s %d 条' % (l, len(texts_a.get(l, []))) for l in base_labels)
        if empty_both:
            detail += '；以下列两侧都无课名（空列，不构成证据）：' + ','.join(empty_both)
        if forced:
            detail += '；已排除补课强制列 %s（装的是别天的课）' % ','.join(
                WEEK_LABELS[d - 1] for d in forced)
        if ev.flag('a2_columns_match') is True:
            detail += '；[obs] 人工逐列比对亦一致'
        return PASS, detail
    # 错位一天：关周末后的第 N 列与关之前的第 N+1 列匹配
    shifted = []
    for i, label in enumerate(base_labels):
        nxt = WEEK_LABELS[i + 1] if i + 1 < len(WEEK_LABELS) else None
        if nxt is None:
            continue
        ok, _ = set_match(texts_a.get(label, []), texts_b.get(nxt, []))
        if ok and texts_b.get(nxt):
            shifted.append('%s→原%s' % (label, nxt))
    if len(shifted) >= 2:
        return FAIL, ('整体错位一天（INV-1 破）：%s；明细 %s'
                      % ('，'.join(shifted), '；'.join(bad)))
    return FAIL, '逐列课名不一致：' + '；'.join(bad)


def check_a3(ev: Evidence):
    """点课块 → 详情课名/教室/节次与关之前一致；补课列仍「按周X」。"""
    before = ev.layout('detail_before_off')
    after = ev.layout('detail_after_off')
    line_before = _detail_line(before)
    line_after = _detail_line(after)
    obs_line = ev.flag('a3_detail_line')
    problems = []
    if _need(line_before, line_after):
        if line_before.strip() != line_after.strip():
            problems.append('详情行不一致：关前「%s」/ 关后「%s」' % (line_before, line_after))
        detail = '详情行逐字一致：%s' % line_after
    elif isinstance(obs_line, str) and obs_line:
        detail = '[obs] 人工记录详情行：%s' % obs_line
    else:
        return PENDING, '缺 detail_before_off / detail_after_off（或 observations.a3_detail_line）'
    badge = ev.flag('a3_makeup_badge')
    makeup = ev.layout('grid_weekend_off_makeup')
    if isinstance(badge, str) and badge:
        if makeup is not None:
            texts = [n['text'] for n in text_nodes(makeup)]
            if not any(badge in t for t in texts):
                problems.append('补课列角标「%s」在 layout 里找不到' % badge)
            else:
                detail += '；补课角标「%s」在网格上可见' % badge
        else:
            detail += '；[obs] 补课角标「%s」（无 layout 交叉验证）' % badge
    else:
        problems.append('缺 a3_makeup_badge 旁证（补课列「按周X」是否正确）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, detail


def _detail_line(layout: list | None) -> str | None:
    if layout is None:
        return None
    for node in text_nodes(layout):
        if node['text'].strip().startswith('时间：周'):
            return node['text'].strip()
    return None


def check_a4(ev: Evidence):
    """关周末后列变宽、课名不再被截断（对比同一节课）。"""
    before = ev.layout('grid_7col')
    after = ev.layout('grid_weekend_off_5col')
    sample = ev.flag('a4_course_name_sample')
    problems = []
    detail = ''
    if _need(before, after):
        cols_b = header_columns(before)
        cols_a = header_columns(after)
        if not _need(cols_b, cols_a):
            return PENDING, 'layout 抓不到表头，无法算列宽（补一份含表头的完整网格）'
        w_b = (max(c['x2'] for c in cols_b) - min(c['x1'] for c in cols_b)) / len(cols_b)
        w_a = (max(c['x2'] for c in cols_a) - min(c['x1'] for c in cols_a)) / len(cols_a)
        ratio = w_a / w_b if w_b > 0 else 0.0
        detail = '列宽 %.0fpx → %.0fpx（×%.2f）' % (w_b, w_a, ratio)
        if ratio < 1.15:
            problems.append('列宽只变 ×%.2f（5/7 应在 ×1.3 以上）' % ratio)
    else:
        return PENDING, '缺 grid_7col / grid_weekend_off_5col（列宽对比）'
    if isinstance(sample, str) and sample:
        texts_a = [normalize_name(n['text']) for n in text_nodes(after)]
        exact = any(t == sample for t in texts_a)
        truncated = any(t != sample and prefix_match(t, sample) for t in texts_a)
        if exact:
            detail += '；课名「%s」完整显示' % sample
        elif truncated:
            problems.append('课名「%s」仍被截断（只匹配到前缀）' % sample)
        else:
            problems.append('关周末后的网格里找不到课名「%s」' % sample)
    else:
        detail += '；[obs] 无 a4_course_name_sample，未做"同一节课不再截断"比对'
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, detail


def check_a5(ev: Evidence):
    """纵向不变：13 节仍在、跨节块高度不随列数变、滚到底仍是第 13 节。

    取证要求：两份 layout 都**滚到底**。滚到底时上面几节会滚出屏，所以这里不要求
    两份都抓到 1..13 全部行，只要求：① 第 13 节在两份里都能定位；② 第 13 节 y 与
    网格下沿两侧一致（±2px）—— 列数变化若影响纵向，这两个数一定先歪。
    """
    full = ev.layout('grid_7col_scrolled')
    narrow = ev.layout('grid_weekend_off_scrolled')
    if not _need(full, narrow):
        return PENDING, '缺 grid_7col_scrolled / grid_weekend_off_scrolled（必须都滚到底）'
    sig = {}
    for name, layout in (('7列', full), ('5列', narrow)):
        cols = header_columns(layout)
        box = grid_box(layout, cols) if cols else None
        if not _need(cols, box):
            return PENDING, '%s layout 抓不到表头/网格区（补完整网格 dump）' % name
        rows = section_rows(layout, cols, box)
        if rows is None:
            return PENDING, '%s layout 抓不到时间列节次（时间列被滚出屏？）' % name
        sig[name] = {'rows': rows, 'box': box}
    problems = []
    if 13 not in sig['7列']['rows'] or 13 not in sig['5列']['rows']:
        problems.append('滚到底仍看不到第 13 节（7列=%s / 5列=%s）'
                        % (13 in sig['7列']['rows'], 13 in sig['5列']['rows']))
    if not problems:
        drift = abs(sig['7列']['rows'][13]['y1'] - sig['5列']['rows'][13]['y1'])
        if drift > 2:
            problems.append('第 13 节纵向漂移 %.0fpx（列数变化不该影响纵向）' % drift)
        b7, b5 = sig['7列']['box'][3], sig['5列']['box'][3]
        if abs(b7 - b5) > 2:
            problems.append('网格下沿不等（%.0f vs %.0f）' % (b7, b5))
    if problems:
        return FAIL, '；'.join(problems)
    count7 = len(sig['7列']['rows'])
    count5 = len(sig['5列']['rows'])
    tail = '（可见 %d/%d 节，滚到底只露下半段属正常）' % (count7, count5)
    return PASS, ('第 13 节 y=%.0f，网格下沿两侧一致（±2px）%s'
                  % (sig['5列']['rows'][13]['y1'], tail))


def check_a6(ev: Evidence):
    """今天=周六且关周六 → 必须出现"周末列已隐藏"的提示。"""
    layout = ev.layout('grid_weekend_off_today_sat')
    hint = ev.flag('a6_hint_text')
    if layout is None:
        return PENDING, '缺 grid_weekend_off_today_sat layout（今天周六 + 关周六的那一屏）'
    texts = [n['text'].strip() for n in text_nodes(layout)]
    pattern = re.compile(r'(今天是\s*周[六日].{0,20}(隐藏|设置))|(周末列已.{0,12}隐藏)')
    hit = next((t for t in texts if pattern.search(t)), None)
    if hit is None:
        return FAIL, '页面上看不到「今天是周X，周末列已隐藏」类提示（静默隐藏 = 用户以为今天不存在）'
    if isinstance(hint, str) and hint and not any(hint in t for t in texts):
        return FAIL, 'layout 里的提示「%s」与 observations.a6_hint_text「%s」不一致' % (hit, hint)
    return PASS, '[obs] 提示文案可见：%s' % hit


def check_a7(ev: Evidence):
    """两键独立：只关周日 → 重启后仍是"周六开 / 周日关"。"""
    prefs_off = ev.prefs('only_sunday_off_relaunch') or ev.prefs('only_sunday_off')
    settings_relaunch = ev.layout('settings_relaunch')
    sat = sun = None
    source = ''
    if prefs_off is not None:
        sat = prefs_off.get('course_schedule_show_saturday')
        sun = prefs_off.get('course_schedule_show_sunday')
        source = 'prefs'
    elif settings_relaunch is not None:
        sat = toggle_state_for(settings_relaunch, '显示周六')
        sun = toggle_state_for(settings_relaunch, '显示周日')
        source = '设置页开关态'
    if sat is None or sun is None:
        return PENDING, ('缺 only_sunday_off_relaunch 的 prefs 或 settings_relaunch layout'
                         '（且抓不到两枚 Toggle）')
    problems = []
    if sat is not True:
        problems.append('重启后「显示周六」= %r（期望 true，两键被合并即会变 false）' % sat)
    if sun is not False:
        problems.append('重启后「显示周日」= %r（期望 false）' % sun)
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '只关周日后重启：周六=true / 周日=false（来源：%s）' % source


def check_a8(ev: Evidence):
    """无开学日（firstDay 缺失）时关周末：不崩、列头日期为空但列仍在。

    ⚠️ 2026-12-11 主理人裁决：**不排真机场景** —— 清 `firstDay` 会破坏用户真实学期数据，
    代价与收益不成比例。该分支是纯防御性的，已由 `visibleDaysOf(null/0)` 单测覆盖。
    所以未采到 `grid_no_firstday` 时**固定 PENDING 并给出这句理由**（不是"未验"了事）；
    若碰巧采到，仍按实判，保住"证据齐可达 EXIT=0"。
    """
    layout = ev.layout('grid_no_firstday')
    if layout is None:
        return PENDING, ('按裁决不排真机场景：清 firstDay 会破坏用户真实学期数据，代价与收益'
                         '不成比例；该分支为纯防御性（无开学日 + 关周末不崩），已由 '
                         'visibleDaysOf(null/0) 单测覆盖。如需复核，可另建一次性测试学期'
                         '再采 grid_no_firstday。')
    cols = header_columns(layout)
    if cols is None:
        return FAIL, '无开学日时表头/列整块消失（应保留 5 列、仅日期为空）'
    labels = [c['label'] for c in cols]
    if labels != ['周一', '周二', '周三', '周四', '周五']:
        return FAIL, '无开学日时列序列 = %s（期望 周一..周五）' % ','.join(labels)
    date_like = [n['text'] for n in text_nodes(layout)
                 if n['bounds'] and n['bounds'][1] < max(c['y2'] for c in cols)
                 and re.match(r'^\d{1,2}[/-]\d{1,2}$', n['text'].strip())]
    if date_like:
        return FAIL, '无开学日却冒出列头日期：%s（应留空）' % ','.join(date_like[:4])
    return PASS, '5 列仍在、列头日期留空、无崩溃迹象'


def check_b1(ev: Evidence):
    """关高亮 → 列底 / 字重 / 表头底三处同时消失。"""
    on = ev.layout('grid_hl_on')
    off = ev.layout('grid_hl_off')
    today = ev.flag('b1_today_label')
    if not _need(on, off):
        return PENDING, '缺 grid_hl_on / grid_hl_off（本周，时间线关、考试关）'
    if not isinstance(today, str) or today not in WEEK_LABELS:
        return PENDING, '缺 observations.b1_today_label（今天列标签，如「周四」）'
    cols_on = header_columns(on)
    cols_off = header_columns(off)
    if not _need(cols_on, cols_off):
        return PENDING, 'layout 抓不到表头'
    bgs_on = column_bgs(on, cols_on, grid_box(on, cols_on))
    bgs_off = column_bgs(off, cols_off, grid_box(off, cols_off))
    if bgs_on is None or bgs_off is None:
        return PENDING, 'layout 里抓不到列底色（dump 不含 backgroundColor？补完整网格 dump）'
    hi_on = highlighted_labels(bgs_on)
    hi_off = highlighted_labels(bgs_off)
    problems = []
    if today not in hi_on:
        problems.append('高亮开着时 %s 列底色也看不出差别（先确认基线 layout 有效）' % today)
    if hi_off:
        problems.append('关高亮后仍有列底色不同：%s' % ','.join(hi_off))
    hb_on = header_bgs(on, cols_on) or {}
    hb_off = header_bgs(off, cols_off) or {}
    if hb_on.get(today) is not None and hb_off.get(today) == hb_on.get(today):
        problems.append('表头今日底色关高亮后没变（%s）' % hb_on.get(today))
    if ev.flag('b1_three_parts_gone') is not True:
        problems.append('[obs] 缺"三处同时消失"的人工旁证（字重 dump 抓不到）')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '[obs] 列底/字重/表头底三处同时回到普通态（底色已交叉验证）'


def check_b2(ev: Evidence):
    """再打开 → 三处同时恢复，与关之前逐像素一致。"""
    on = ev.layout('grid_hl_on')
    back = ev.layout('grid_hl_back_on')
    if not _need(on, back):
        return PENDING, '缺 grid_hl_on / grid_hl_back_on'
    cols_on = header_columns(on)
    cols_back = header_columns(back)
    if not _need(cols_on, cols_back):
        return PENDING, 'layout 抓不到表头'
    bg_on = column_bgs(on, cols_on, grid_box(on, cols_on))
    bg_back = column_bgs(back, cols_back, grid_box(back, cols_back))
    if bg_on is None or bg_back is None:
        return PENDING, 'layout 里抓不到列底色（补完整网格 dump）'
    problems = []
    if bg_on != bg_back:
        diff = [k for k in set(bg_on) | set(bg_back) if bg_on.get(k) != bg_back.get(k)]
        problems.append('列底色未恢复一致：%s' % ','.join(diff))
    hb_on = header_bgs(on, cols_on) or {}
    hb_back = header_bgs(back, cols_back) or {}
    if hb_on != hb_back:
        problems.append('表头底色未恢复一致')
    if ev.flag('b2_pixel_identical') is not True:
        problems.append('[obs] 缺"与关之前逐像素一致"的人工旁证')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '[obs] 三处恢复，且列底/表头底色与关之前完全一致'


def check_b3(ev: Evidence):
    """关高亮后翻到第 6 周 → 仍无任何列高亮。"""
    layout = ev.layout('grid_week6_hl_off')
    if layout is None:
        return PENDING, '缺 grid_week6_hl_off（第 6 周 + 高亮关）'
    cols = header_columns(layout)
    if cols is None:
        return PENDING, 'layout 抓不到表头'
    bgs = column_bgs(layout, cols, grid_box(layout, cols))
    if bgs is None:
        return PENDING, 'layout 里抓不到列底色（dump 不含 backgroundColor？补完整网格 dump）'
    hi = highlighted_labels(bgs)
    if hi:
        return FAIL, '第 6 周关闭高亮后仍有列高亮：%s（翻周路径绕过了开关）' % ','.join(hi)
    return PASS, '第 6 周关闭高亮：无任何列底色不同（%d 列同色）' % len(bgs)


def check_b4(ev: Evidence):
    """回归：高亮开着翻到非本周 → 无高亮（2026-10-20 修过，本批不得复活）。"""
    layout = ev.layout('grid_week6_hl_on')
    if layout is None:
        return PENDING, '缺 grid_week6_hl_on（第 6 周 + 高亮开）'
    cols = header_columns(layout)
    if cols is None:
        return PENDING, 'layout 抓不到表头'
    bgs = column_bgs(layout, cols, grid_box(layout, cols))
    if bgs is None:
        return PENDING, 'layout 里抓不到列底色（补完整网格 dump）'
    hi = highlighted_labels(bgs)
    if hi:
        return FAIL, '非本周仍有列高亮：%s（B4 回归破，翻周也高亮的老 bug 复活）' % ','.join(hi)
    return PASS, '非本周无列高亮（%d 列同色，既有行为未被本批破坏）' % len(bgs)


NODE_C1 = r'''
const m = await import(process.env.S05_CTL);
const t = await import(process.env.S05_TTL);
const T = t.FALLBACK_TIME_TABLE;
const cases = [
  ['07:00', 7 * 60, 'null'],
  ['22:00', 22 * 60, 'null'],
  ['08:20', 8 * 60 + 20, 'frac'],
  ['12:50', 12 * 60 + 50, 'five'],
  ['13:20', 13 * 60 + 20, 'five'],
];
const out = {cases: {}};
for (const [label, minutes, kind] of cases) out.cases[label] = m.lineWeight(T, minutes);
out.empty = m.lineWeight([], 600);
out.outOfRangeLow = m.lineWeight(T, -1);
out.outOfRangeHigh = m.lineWeight(T, 1440);
out.topVp = m.lineTopVp(5, 43);
console.log(JSON.stringify(out));
'''


def check_c1(ev: Evidence):
    """C1：lineWeight 的 5 个边界（单测，独立断言，不读工程师的测试文件）。"""
    if not ev.manifest:
        return PENDING, '缺 manifest.json（未进入验收集；本脚本不把"没有验收这回事"当通过）'
    ctl = REPO / 'entry/src/main/ets/corelogic/CurrentTimeLine.ts'
    ttl = REPO / 'entry/src/main/ets/corelogic/TimeTableLogic.ts'
    if not ctl.is_file() or not ttl.is_file():
        return PENDING, '源码缺 CurrentTimeLine.ts / TimeTableLogic.ts（纯函数还没落地）'
    env = {**os.environ, 'S05_CTL': ctl.as_uri(), 'S05_TTL': ttl.as_uri()}
    try:
        proc = subprocess.run(
            ['node', '--experimental-transform-types', '--no-warnings',
             '--input-type=module', '-e', NODE_C1],
            cwd=str(REPO), capture_output=True, text=True, timeout=90, env=env,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        return PENDING, 'node 跑不起来（%r），C1 无法自动断言' % exc
    if proc.returncode != 0:
        return PENDING, ('node 导入纯函数失败（源码可能 mid-flight）：%s'
                         % (proc.stderr.strip().splitlines() or [''])[-1][:160])
    try:
        data = json.loads(proc.stdout.strip().splitlines()[-1])
    except (json.JSONDecodeError, IndexError):
        return PENDING, 'node 输出不是 JSON，无法判读'
    cases = data.get('cases', {})
    problems = []
    if cases.get('07:00') is not None:
        problems.append('07:00 应为 null（早于第一节），实得 %r' % cases.get('07:00'))
    if cases.get('22:00') is not None:
        problems.append('22:00 应为 null（晚于最后一节），实得 %r' % cases.get('22:00'))
    frac = cases.get('08:20')
    if not isinstance(frac, (int, float)) or abs(frac - 20 / 45) > 0.01:
        problems.append('08:20 应 ≈0.4444（第 1 节内插值），实得 %r' % frac)
    for label in ('12:50', '13:20'):
        value = cases.get(label)
        if value != 5:
            problems.append('%s 应**恰好 5.0**（第 5/6 节边界），实得 %r' % (label, value))
    if data.get('empty') is not None:
        problems.append('空表应 null，实得 %r' % data.get('empty'))
    if data.get('outOfRangeLow') is not None or data.get('outOfRangeHigh') is not None:
        problems.append('now=-1/1440 应 null，实得 %r/%r'
                        % (data.get('outOfRangeLow'), data.get('outOfRangeHigh')))
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, ('07:00/22:00→null；08:20→%.4f；12:50 与 13:20→5.0（节边界）；'
                  '空表/越界→null；lineTopVp(5,43)=%.1f' % (frac, data.get('topVp', 0)))


def check_c2(ev: Evidence):
    """上午第三节时段：线上屏且落在第 3 节范围内（与时间列对齐）。"""
    layout = ev.layout('grid_timeline_on')
    if layout is None:
        return PENDING, '缺 grid_timeline_on（本周 + 时间线开）'
    cols = header_columns(layout)
    box = grid_box(layout, cols) if cols else None
    if not _need(cols, box):
        return PENDING, 'layout 抓不到表头/网格区'
    lines = timeline_lines(layout, cols, box) or []
    if not lines:
        return FAIL, '网格里找不到横向时间线（宽≥80% 网格、高 1..9px）'
    if len(lines) > 1:
        return FAIL, '找到 %d 条横线（应恰好 1 条）' % len(lines)
    rows = section_rows(layout, cols, box)
    if rows is None:
        return PENDING, '抓不到时间列 1..13 节，无法判"落在第 3 节"'
    expected = ev.flag('c2_expected_section')
    if not isinstance(expected, int):
        expected = 3
    if expected not in rows:
        return PENDING, '时间列缺第 %d 节' % expected
    y = lines[0]['y']
    row = rows[expected]
    ch = cell_h_px(rows) or 0
    if not (row['y1'] - max(2.0, ch * 0.15) <= y <= row['y2'] + max(2.0, ch * 0.15)):
        near = min(rows, key=lambda s: abs((rows[s]['y1'] + rows[s]['y2']) / 2 - y))
        return FAIL, '横线 y=%.0f 不在第 %d 节范围 [%.0f,%.0f]，更接近第 %d 节' \
                     % (y, expected, row['y1'], row['y2'], near)
    return PASS, '横线 y=%.0f 落在第 %d 节 [%.0f,%.0f]（时间列有参照物）' \
                 % (y, expected, row['y1'], row['y2'])


def check_c3(ev: Evidence):
    """关时间线 → 完全消失；重开 → 回来。"""
    off = ev.layout('grid_timeline_off')
    back = ev.layout('grid_timeline_back_on')
    if not _need(off, back):
        return PENDING, '缺 grid_timeline_off / grid_timeline_back_on'
    problems = []
    cols_off = header_columns(off)
    if cols_off is None:
        return PENDING, 'grid_timeline_off 抓不到表头/网格（补完整 dump）'
    lines_off = timeline_lines(off, cols_off, grid_box(off, cols_off)) or []
    if lines_off:
        problems.append('关掉后仍有 %d 条横线（不能"变透明但仍占位"）' % len(lines_off))
    cols_back = header_columns(back)
    if cols_back is None:
        return PENDING, 'grid_timeline_back_on 抓不到表头/网格'
    lines_back = timeline_lines(back, cols_back, grid_box(back, cols_back)) or []
    if not lines_back:
        problems.append('重新打开后横线没回来')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '关→无横线，开→横线回归'


def check_c4(ev: Evidence):
    """07:30 / 22:30：不画线，且不画在顶部/底部边缘。"""
    early = ev.layout('grid_timeline_early')
    late = ev.layout('grid_timeline_late')
    if not _need(early, late):
        return PENDING, '缺 grid_timeline_early / grid_timeline_late'
    problems = []
    for name, layout in (('07:30', early), ('22:30', late)):
        cols = header_columns(layout)
        box = grid_box(layout, cols) if cols else None
        if not _need(cols, box):
            return PENDING, '%s 的 layout 抓不到网格（补完整 dump）' % name
        lines = timeline_lines(layout, cols, box) or []
        if lines:
            y = lines[0]['y']
            where = '贴顶' if y - box[1] < 4 else ('贴底' if box[3] - y < 4 else '网格中部')
            problems.append('%s 仍画线（y=%.0f，%s）—— 节次表外应完全不画' % (name, y, where))
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '07:30 与 22:30 均无线（也不在边缘补位）'


def check_c5(ev: Evidence):
    """非本周 → 不画线（Q3 定案；若改回 Android 口径则期望相反）。"""
    layout = ev.layout('grid_timeline_week6')
    if layout is None:
        return PENDING, '缺 grid_timeline_week6（第 6 周 + 时间线开）'
    cols = header_columns(layout)
    box = grid_box(layout, cols) if cols else None
    if not _need(cols, box):
        return PENDING, 'layout 抓不到网格'
    lines = timeline_lines(layout, cols, box) or []
    only_current = ev.flag('c5_only_current_week')
    if only_current is False:
        if not lines:
            return FAIL, '口径已改为"按 Android 非本周也画"，但第 6 周没有横线'
        return PASS, '[obs] 口径=按 Android：非本周也画线（已有 1 条）'
    if lines:
        return FAIL, '第 6 周仍画线（Q3 定案"仅本周"，历史周上的线是错误信息）'
    return PASS, '非本周不画线（Q3 与 Android 的可解释差异已生效）'


def check_c6(ev: Evidence):
    """退后台 3 分钟回来 → 按回来时的真实时间重算。"""
    logs = ev.logs
    obs_now = ev.flag('c6_return_now')
    if logs is None and not isinstance(obs_now, str):
        return PENDING, '缺 hilog 与 observations.c6_return_now'
    ticks = _tick_values(logs) if logs else []
    if len(ticks) < 2:
        if isinstance(obs_now, str) and obs_now:
            return PENDING, ('[obs] 回前台时刻记录 %s，但 hilog 里 tick 记录不足 2 条，'
                             '无法证明"重算而不是冻住"' % obs_now)
        return PENDING, 'hilog 里 tick 记录不足 2 条（需前后台切换各留窗口）'
    if ticks[0] == ticks[-1]:
        return FAIL, '前后两次 tick 的 now 相同（%d），像是冻在退后台那一刻' % ticks[0]
    gap = ticks[-1] - ticks[0]
    if gap < 2:
        return FAIL, '前后两次 tick 只差 %d 分钟，不足以证明"3 分钟后重算"' % gap
    return PASS, 'tick now 从 %d → %d（差 %d 分钟，位置按回来时重算）' % (ticks[0], ticks[-1], gap)


def _tick_values(logs: str) -> list[int]:
    values = [int(x) for x in re.findall(r'timeline tick now=(\d{1,4})', logs)]
    return values


def check_c7(ev: Evidence):
    """退后台后 ticker 停（5 分钟内无新 tick）；回前台恢复。"""
    logs = ev.logs
    obs = ev.flag('c7_bg_no_tick')
    if logs is None:
        return PENDING, '缺 hilog（C7 只能靠 tick 日志取证）'
    values = _tick_values(logs)
    if len(values) < 2:
        return PENDING, 'hilog 里 tick 记录不足（需前台停留 ≥2 分钟再切后台）'
    if obs is not True:
        return PENDING, '[obs] 缺 c7_bg_no_tick 旁证（人工核对后台 5 分钟窗口无新 tick）'
    bg_marks = len(re.findall(r'onBackground|app background|退到后台', logs))
    fg_marks = len(re.findall(r'onForeground|app foreground|回到前台', logs))
    if bg_marks == 0 or fg_marks == 0:
        return PENDING, 'hilog 里没有前后台切换标记，无法把"无 tick"定位到后台窗口'
    return PASS, '[obs] 后台窗口内无新 tick（日志 %d 条 tick / %d 次前后台切换标记）' \
                 % (len(values), bg_marks + fg_marks)


def check_c8(ev: Evidence):
    """改自定义作息 → 横线位置跟着变（证明读 this.table 而不是 FALLBACK）。"""
    default = ev.layout('grid_timeline_on')
    custom = ev.layout('grid_timeline_custom')
    if not _need(default, custom):
        return PENDING, '缺 grid_timeline_on / grid_timeline_custom'
    problems = []
    ys = {}
    for name, layout in (('默认作息', default), ('自定义作息', custom)):
        cols = header_columns(layout)
        box = grid_box(layout, cols) if cols else None
        if not _need(cols, box):
            return PENDING, '%s 的 layout 抓不到网格（补完整 dump）' % name
        lines = timeline_lines(layout, cols, box) or []
        if not lines:
            if name == '默认作息':
                return PENDING, ('默认作息下没有横线 —— 先确认时间线开着且在本周、'
                                 '再抓 grid_timeline_custom（C8 要比较同一时刻的两条线）')
            problems.append('改自定义作息后横线消失（读表失败/越界，不是"位置变化"）')
            continue
        ys[name] = lines[0]['y']
    if problems:
        return FAIL, '；'.join(problems)
    drift = abs(ys['默认作息'] - ys['自定义作息'])
    if drift < 5:
        return FAIL, ('改作息后横线位置只差 %.0fpx —— 疑似仍读 FALLBACK_TIME_TABLE（C8）' % drift)
    return PASS, '改作息后横线 y 从 %.0f → %.0f（差 %.0fpx，读的是 this.table）' \
                 % (ys['默认作息'], ys['自定义作息'], drift)


def check_d1(ev: Evidence):
    """本周有考试 → 考试块出现在正确的列和节次。"""
    layout = ev.layout('grid_exam_on')
    title = ev.flag('d1_exam_title')
    dow = ev.flag('d1_exam_dow')
    begin = ev.flag('d1_begin_section')
    end = ev.flag('d1_end_section')
    if layout is None:
        return PENDING, '缺 grid_exam_on（本周 + 考试色块开）'
    if not isinstance(title, str) or not isinstance(dow, int):
        return PENDING, '缺 observations.d1_exam_title / d1_exam_dow'
    cols = header_columns(layout)
    box = grid_box(layout, cols) if cols else None
    if not _need(cols, box):
        return PENDING, 'layout 抓不到表头/网格'
    label = WEEK_LABELS[dow - 1] if 1 <= dow <= 7 else None
    col = next((c for c in cols if c['label'] == label), None)
    if col is None:
        return FAIL, '考试所在列 %s 不在可见列里（该列被隐藏或 dow 算错）' % label
    hits = [n for n in text_nodes(layout)
            if normalize_name(n['text']) == normalize_name(title) and n['bounds']]
    if not hits:
        return FAIL, '网格里找不到考试块「%s」' % title
    node = hits[0]
    if not (col['x1'] - 2 <= cx_of(node) <= col['x2'] + 2):
        near = min(cols, key=lambda c: abs((c['x1'] + c['x2']) / 2 - cx_of(node)))
        return FAIL, '考试块画在 %s 列（期望 %s，dayOfWeek 算错）' % (near['label'], label)
    if isinstance(begin, int) and isinstance(end, int):
        rows = section_rows(layout, cols, box)
        if rows is None or begin not in rows or end not in rows:
            return PENDING, '抓不到节次位置，无法判考试块的纵向范围'
        if not (rows[begin]['y1'] - 4 <= cy_of(node) <= rows[end]['y2'] + 4):
            return FAIL, '考试块纵向不在第 %d-%d 节（y=%.0f）' % (begin, end, cy_of(node))
        return PASS, '考试块「%s」在 %s 列、第 %d-%d 节' % (title, label, begin, end)
    return PASS, '考试块「%s」在 %s 列（未提供 begin/end，纵向未核）' % (title, label)


def check_d2(ev: Evidence):
    """点考试块 → 进考试页，且该场考试在列表里可见。"""
    layout = ev.layout('exam_page_after_tap')
    jumped = ev.flag('d2_jumped_to_exam_page')
    title = ev.flag('d1_exam_title')
    if layout is None:
        return PENDING, '缺 exam_page_after_tap layout'
    texts = [n['text'].strip() for n in text_nodes(layout)]
    if jumped is not True and not any('考试' in t for t in texts):
        return PENDING, '[obs] 缺 d2_jumped_to_exam_page 旁证'
    if not any('考试' in t for t in texts):
        return FAIL, '点击后没落到考试页（layout 里无「考试」页特征）'
    if isinstance(title, str) and title:
        short = normalize_name(title)
        if not any(short in t or t in short for t in texts if t):
            return FAIL, '考试页列表里看不到该场考试「%s」（与网格不同源）' % title
    return PASS, '[obs] 点考试块落到 pages/ExamPage，且列表含该场考试'


def check_d3(ev: Evidence):
    """关考试色块 → 网格无考试块，但考试页列表仍完整（d-5 / N-10）。

    ⚠️ 架构师标注：**必须手验**。脚本先做机器能做的部分（网格无考试块 +
    考试页列表非空），"列表是否完整"靠 observations.d3_manual_exam_list_complete。
    手验旁证缺失时返回 MANUAL，不假装通过。
    """
    grid_off = ev.layout('grid_exam_off')
    exam_page = ev.layout('exam_page_after_off')
    if grid_off is None:
        return PENDING, '缺 grid_exam_off（关考试色块后的网格）'
    stray = [n['text'] for n in text_nodes(grid_off) if '（考试）' in n['text']]
    if stray:
        return FAIL, '关掉考试色块后网格仍有考试块：%s' % ','.join(stray[:3])
    if exam_page is None:
        return MANUAL, ('网格已无考试块；但缺 exam_page_after_off layout，'
                        '无法证明「考试列表仍完整」—— 手验步骤见 --emit-manifest')
    texts = [n['text'].strip() for n in text_nodes(exam_page)]
    if not any('考试' in t for t in texts):
        return FAIL, '关色块后考试页是空页/没进去（d-5 破：列表被连带清空）'
    title = ev.flag('d1_exam_title') or ''
    short = normalize_name(title)
    has_item = any(short and (short in t or t in short) for t in texts if t)
    if not has_item:
        return FAIL, '关色块后考试页列表里找不到该场考试（违反 d-5 / N-10）'
    if ev.flag('d3_manual_exam_list_complete') is not True:
        return MANUAL, ('网格无考试块、考试页有该场考试；但"列表是否**完整**（不止这一条）"'
                        '必须人工确认 → 置 observations.d3_manual_exam_list_complete=true')
    return PASS, '[obs][MANUAL] 关色块后网格无考试块，考试页列表完整（人工确认）'


def check_d4(ev: Evidence):
    """KSSJMS 解析不出（如「待定」）→ 不画块 + 上方给 N 场未识别提示。"""
    layout = ev.layout('grid_exam_unparsed')
    if layout is None:
        return PENDING, '缺 grid_exam_unparsed（含一场 KSSJMS="待定" 的考试）'
    texts = [n['text'].strip() for n in text_nodes(layout)]
    problems = []
    if any('待定' in t for t in texts):
        problems.append('网格里出现了「待定」考试块（解析不出不许画）')
    note = next((t for t in texts if '考试时间未能识别' in t or '未能识别' in t), None)
    if note is None:
        problems.append('缺「有 N 场考试时间未能识别」提示（d-3 要求上屏明说）')
    else:
        count = ev.flag('d4_unparsed_count')
        if isinstance(count, int) and str(count) not in note:
            problems.append('提示里的条数与 observations.d4_unparsed_count=%d 不符：%s'
                            % (count, note))
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '无法解析的考试不画块，并给出提示：%s' % note


def check_d5(ev: Evidence):
    """非本周的考试不出现在本显示周网格里。"""
    layout = ev.layout('grid_exam_other_week')
    if layout is None:
        return PENDING, '缺 grid_exam_other_week（只应有非本周考试的那一周）'
    setup = ev.flag('d5_other_week_exam_title')
    if not isinstance(setup, str) or not setup:
        return PENDING, ('缺 observations.d5_other_week_exam_title：必须先证明"那一周确实有'
                         '非本周考试数据"，否则"没画出来"是空判据')
    stray = [n['text'] for n in text_nodes(layout) if '（考试）' in n['text']]
    if stray:
        return FAIL, '本显示周里出现了非本周的考试：%s' % ','.join(stray[:3])
    return PASS, '非本周考试「%s」未画进本显示周（跨周过滤生效）' % setup


def check_e1(ev: Evidence):
    """拆红自证：两套栅栏**任一**拆红能证明对应断言有效，都计入 E1。

    2026-12-11 主理人裁决：`test-scheduledisplay`（逐键 7 键）与 `test-s05grid`
    （INV-3 闸门命中数）各自的拆红都算；两套日志都要登记，只登记一套也能过，
    但 detail 会写明"另一套缺"。判定表（对每套）：
      绿日志存在且 EXIT≠0 → FAIL（栅栏本身没绿）
      红日志存在且 EXIT=0 → FAIL（拆红没红 = 假绿）
      绿=0 且 红≠0      → 该套有效
    """
    pairs = [
        ('scheduledisplay（逐键 7 键）', ev.suite('scheduledisplay'),
         ev.red_log('scheduledisplay')),
        ('s05grid（INV-3 闸门命中数）', ev.suite('s05grid'), ev.red_log('s05grid')),
    ]
    problems = []
    effective = []
    gaps = []
    any_green = False
    for name, green, red in pairs:
        if green is None:
            gaps.append('%s 缺绿日志' % name)
            continue
        any_green = True
        if suite_exit(green) != 0:
            problems.append('%s 绿日志 EXIT≠0（栅栏没绿）：%s' % (name, _tail(green)))
            continue
        if red is None:
            gaps.append('%s 缺拆红日志' % name)
            continue
        if suite_exit(red) == 0:
            problems.append('%s 拆红日志 EXIT=0 —— 改坏了也不红，栅栏仍是假绿' % name)
            continue
        effective.append(name)
    if problems:
        return FAIL, '；'.join(problems)
    if not any_green:
        return PENDING, '缺 suites.scheduledisplay / suites.s05grid 日志（node …; echo EXIT=$?）'
    if not effective:
        return PENDING, ('绿日志在，但两套都没有可用的拆红证据：' + '；'.join(gaps) +
                         '。拆红 = 注释掉某键消费点 / isToday 里的高亮闸门，跑对应套件应非零退出')
    key = ev.flag('e1_red_fence_key')
    if isinstance(key, str) and key:
        texts = [t for (_n, _g, t) in pairs if t is not None]
        if not any(key in t for t in texts):
            return FAIL, '拆红日志里没提到被注释的键「%s」，无法对应到具体断言' % key
    tail = '；缺口：' + '，'.join(gaps) if gaps else '；两套拆红齐备'
    return PASS, '拆红自证有效：%s%s' % ('，'.join(effective), tail)


def check_e2(ev: Evidence):
    """C1 单测套件在场且绿。"""
    log = ev.suite('currenttimeline')
    if log is None:
        return PENDING, '缺 suites.currenttimeline 日志'
    code = suite_exit(log)
    if code is None:
        return PENDING, '套件日志里读不出退出码（约定最后一行 EXIT=<n>）'
    if code != 0:
        return FAIL, 'test-currenttimeline 未通过：%s' % _tail(log)
    return PASS, 'test-currenttimeline 通过（覆盖 C1 全边界）'


def check_e3(ev: Evidence):
    """静态栅栏：五个调用点实参不含 ``i + 1``。"""
    log = ev.suite('s05grid')
    if log is None:
        return PENDING, '缺 suites.s05grid 日志（node tools/test-s05grid.mjs; echo EXIT=$?）'
    code = suite_exit(log)
    if code is None:
        return PENDING, '套件日志里读不出退出码'
    if code != 0:
        return FAIL, 'test-s05grid 未通过（可能又是 i+1 回到调用点）：%s' % _tail(log)
    return PASS, 'test-s05grid 通过（INV-1 静态栅栏绿）'


def check_r1(ev: Evidence):
    """边框/分隔线逐像素不变（本批范围外，动了就是回归）。"""
    if ev.flag('r1_border_divider_identical') is not True:
        return PENDING, '[obs] 缺 r1_border_divider_identical 旁证（边框/分隔线逐像素比对）'
    return PASS, '[obs] 边框（默认关）与分隔线（默认开）与改前逐像素一致'


def check_r2(ev: Evidence):
    """配色族 / 单课改色 / 深浅档：同一门课同色号同色。"""
    if ev.flag('r2_same_colors') is not True:
        return PENDING, '[obs] 缺 r2_same_colors 旁证（4 族 × 深浅档对比）'
    return PASS, '[obs] 4 个配色族 + 单课改色 + 深浅档取色一致（未绕过 blockColors）'


def check_r3(ev: Evidence):
    """教学调整：放假列转灰 + 补课列「按周X」，且**在关周末状态下**也正确。"""
    layout = ev.layout('grid_weekend_off_makeup')
    if layout is None:
        return PENDING, '缺 grid_weekend_off_makeup（关周末 + 放假列 + 补课列）'
    texts = [n['text'].strip() for n in text_nodes(layout)]
    cols = header_columns(layout)
    problems = []
    if not any(t == '放假' for t in texts):
        problems.append('没有「放假」列头（放假列语义丢了）')
    badge = next((t for t in texts if re.match(r'^按周[一二三四五六日]$', t)), None)
    if badge is None:
        problems.append('没有「按周X」角标（补课列语义丢了）')
    if cols is not None and '周六' not in [c['label'] for c in cols]:
        problems.append('补课落在周六但周六列没被强制显示（Q1 定案②）')
    if ev.flag('r3_holiday_gray') is not True:
        problems.append('[obs] 缺"放假列整套转灰"旁证')
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '[obs] 放假列「放假」+ 转灰；补课列「%s」且强制显示在关周末状态下' % badge


def check_r4(ev: Evidence):
    """左右滑动切周在 5 列与 7 列下都可用。"""
    five = ev.flag('r4_swipe_5col')
    seven = ev.flag('r4_swipe_7col')
    if five is None or seven is None:
        return PENDING, '[obs] 缺 r4_swipe_5col / r4_swipe_7col 旁证'
    if not (five and seven):
        return FAIL, '滑动切周失败（5列=%r / 7列=%r）' % (five, seven)
    return PASS, '[obs] 5 列与 7 列下左右滑动切周均可用'


def check_r5(ev: Evidence):
    """课程搜索定位在关周末状态下仍能跳到对应周并选中该课。"""
    ok = ev.flag('r5_search_jump_ok')
    if ok is None:
        return PENDING, '[obs] 缺 r5_search_jump_ok 旁证'
    if not ok:
        return FAIL, '关周末状态下搜索定位失败（跳到周/选中课不对）'
    return PASS, '[obs] 关周末状态下搜索仍跳到对应周并选中该课'


def check_r6(ev: Evidence):
    """杀进程重启：4 个开关保持，且 7 个默认值仍是 Android 那套。"""
    fresh = ev.prefs('fresh_install')
    relaunch = ev.prefs('relaunch')
    problems = []
    detail = []
    if fresh is not None:
        for key, expect in DEFAULT_FLAGS.items():
            actual = fresh.get(key)
            if actual is not None and actual != expect:
                problems.append('默认值 %s = %r（期望 %r，N-2 不许改）' % (key, actual, expect))
        detail.append('默认 7 键已核')
    if relaunch is not None:
        keys = ['course_schedule_show_saturday', 'course_schedule_show_sunday',
                'course_schedule_show_highlight_today', 'course_schedule_show_current_time',
                'course_schedule_show_exam_info']
        missing = [k for k in keys if k not in relaunch]
        if missing:
            problems.append('重启后 prefs 缺键：%s' % ','.join(missing))
        else:
            detail.append('重启后 5 键齐备')
    if not detail:
        return PENDING, '缺 prefs.fresh_install / prefs.relaunch'
    if ev.flag('r6_flags_kept') is not True:
        return PENDING, '[obs] 缺 r6_flags_kept 旁证（杀进程重启后 4 个开关的实际值）'
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '[obs] 重启后开关保持，%s' % '，'.join(detail)


# ── 附：相邻缺陷 X-1 / X-2（架构 §0-8 要求各带独立验据）──
def check_x1(ev: Evidence):
    """读屏念对星期：周一念「周一」、周日不能是 undefined。"""
    monday = ev.flag('x1_reader_monday')
    sunday = ev.flag('x1_reader_sunday')
    if monday is None or sunday is None:
        return PENDING, '[obs] 缺 x1_reader_monday / x1_reader_sunday（开读屏点周一周日课块）'
    problems = []
    if not isinstance(monday, str) or '周一' not in monday:
        problems.append('周一课块读成「%r」（应含「周一」）' % (monday,))
    if not isinstance(sunday, str) or '周日' not in sunday or 'undefined' in str(sunday):
        problems.append('周日课块读成「%r」（应含「周日」，不能是 undefined）' % (sunday,))
    if problems:
        return FAIL, '；'.join(problems)
    return PASS, '[obs] 读屏：周一课块念「%s」；周日课块念「%s」' % (monday, sunday)


def check_x2(ev: Evidence):
    """写盘失败必须如实说"没生效"，不能仍 toast「已保存」。"""
    toast = ev.flag('x2_fail_toast')
    if not isinstance(toast, str) or not toast:
        return PENDING, '[obs] 缺 x2_fail_toast（注入写盘失败后的 toast 文案）'
    if '已保存' in toast and '失败' not in toast:
        return FAIL, '写盘失败仍提示「%s」（用户会以为生效了）' % toast
    if '失败' not in toast and '未生效' not in toast:
        return FAIL, '失败路径的提示不够明确：%s' % toast
    return PASS, '[obs] 失败路径如实提示：%s' % toast


def _tail(text: str, lines: int = 3) -> str:
    parts = [ln.strip() for ln in text.strip().splitlines() if ln.strip()]
    return ' | '.join(parts[-lines:])[:240]


CRITERIA = [
    ('A1', '只关周六：表头与网格同为 6 列，第 6 列是周日', check_a1),
    ('A2', '关周末后基础 5 列，且**逐列**课名不位移（补课强制列另计）', check_a2),
    ('A3', '关周日后详情课名/教室/节次一致；补课列「按周X」正确', check_a3),
    ('A4', '关周末后列变宽，课名不再被截断', check_a4),
    ('A5', '纵向仍 13 节；第 13 节与网格下沿不漂移', check_a5),
    ('A6', '今天被隐藏时必须上屏提示（不许静默）', check_a6),
    ('A7', '周六/周日两键独立：只关周日，重启后仍是"六开日关"', check_a7),
    ('A8', '无开学日 + 关周末：按裁决不排真机（防御分支，记 PENDING）', check_a8),
    ('B1', '关高亮：列底/字重/表头底三处同时消失', check_b1),
    ('B2', '再开高亮：三处同时恢复且逐像素一致', check_b2),
    ('B3', '关高亮后翻第 6 周：仍无任何列高亮', check_b3),
    ('B4', '回归：高亮开着翻非本周也无高亮', check_b4),
    ('C1', 'lineWeight 边界：07:00/22:00→null，08:20≈0.44，12:50=5.0', check_c1),
    ('C2', '时间线上屏且落在第 3 节范围内（与时间列对齐）', check_c2),
    ('C3', '关时间线完全消失；重开回来', check_c3),
    ('C4', '07:30 / 22:30 不画线，也不贴边补位', check_c4),
    ('C5', '非本周不画线（Q3 定案）', check_c5),
    ('C6', '退后台 3 分钟回来：按真实时间重算', check_c6),
    ('C7', '退后台后 ticker 停（5 分钟无新 tick），回前台恢复', check_c7),
    ('C8', '改自定义作息后线位置跟着变（读 this.table）', check_c8),
    ('D1', '考试块落在正确的列与节次', check_d1),
    ('D2', '点考试块进考试页，列表含该场考试', check_d2),
    ('D3', '关考试色块：网格无块，考试列表仍完整（MANUAL）', check_d3),
    ('D4', 'KSSJMS 解析不出：不画块 + 明说 N 场未识别', check_d4),
    ('D5', '非本周考试不画进本显示周', check_d5),
    ('E1', '拆红自证：test-scheduledisplay / test-s05grid 任一有效即计入', check_e1),
    ('E2', 'test-currenttimeline 套件通过（C1 全边界）', check_e2),
    ('E3', '静态栅栏：五调用点无 i+1（test-s05grid）', check_e3),
    ('R1', '边框/分隔线逐像素不变', check_r1),
    ('R2', '配色族/单课改色/深浅档同色', check_r2),
    ('R3', '教学调整：放假转灰 + 补课「按周X」（关周末下也正确）', check_r3),
    ('R4', '左右滑动切周在 5/7 列下都可用', check_r4),
    ('R5', '搜索定位在关周末下仍可跳转选中', check_r5),
    ('R6', '杀进程重启开关保持；7 个默认值不变', check_r6),
    ('X-1', '附：读屏星期念对（周一/周日不 undefined）', check_x1),
    ('X-2', '附：写盘失败如实提示，不假报「已保存」', check_x2),
]

MANIFEST_TEMPLATE = {
    'device': {
        'serial': '',
        'model': '',
        'build_version': '1.0.0-alpha.73',
        'version_code': 73,
        'captured_at': '',
    },
    'layouts': {
        'settings_all_on': 'layout-settings-all-on.json',
        'settings_weekend_off': 'layout-settings-weekend-off.json',
        'settings_only_sunday_off': 'layout-settings-only-sunday-off.json',
        'settings_relaunch': 'layout-settings-relaunch.json',
        'grid_7col': 'layout-grid-7col.json',
        'grid_sat_off_6col': 'layout-grid-sat-off-6col.json',
        'grid_weekend_off_5col': 'layout-grid-weekend-off-5col.json',
        'grid_7col_scrolled': 'layout-grid-7col-scrolled.json',
        'grid_weekend_off_scrolled': 'layout-grid-weekend-off-scrolled.json',
        'grid_weekend_off_today_sat': 'layout-grid-weekend-off-today-sat.json',
        'grid_no_firstday': 'layout-grid-no-firstday.json',
        'grid_hl_on': 'layout-grid-hl-on.json',
        'grid_hl_off': 'layout-grid-hl-off.json',
        'grid_hl_back_on': 'layout-grid-hl-back-on.json',
        'grid_week6_hl_off': 'layout-grid-week6-hl-off.json',
        'grid_week6_hl_on': 'layout-grid-week6-hl-on.json',
        'grid_timeline_on': 'layout-grid-timeline-on.json',
        'grid_timeline_off': 'layout-grid-timeline-off.json',
        'grid_timeline_back_on': 'layout-grid-timeline-back-on.json',
        'grid_timeline_early': 'layout-grid-timeline-0730.json',
        'grid_timeline_late': 'layout-grid-timeline-2230.json',
        'grid_timeline_week6': 'layout-grid-timeline-week6.json',
        'grid_timeline_custom': 'layout-grid-timeline-custom.json',
        'grid_exam_on': 'layout-grid-exam-on.json',
        'grid_exam_off': 'layout-grid-exam-off.json',
        'grid_exam_unparsed': 'layout-grid-exam-unparsed.json',
        'grid_exam_other_week': 'layout-grid-exam-other-week.json',
        'exam_page_after_tap': 'layout-exam-page-after-tap.json',
        'exam_page_after_off': 'layout-exam-page-after-off.json',
        'detail_before_off': 'layout-detail-before-off.json',
        'detail_after_off': 'layout-detail-after-off.json',
        'grid_weekend_off_makeup': 'layout-grid-weekend-off-makeup.json',
        'grid_baseline_before': 'layout-alpha72-baseline.json',
    },
    'logs': ['hilog-s05.log'],
    'prefs': {
        'fresh_install': 'prefs-fresh-install.json',
        'only_sunday_off': 'prefs-only-sunday-off.json',
        'only_sunday_off_relaunch': 'prefs-only-sunday-off-relaunch.json',
        'weekend_off': 'prefs-weekend-off.json',
        'relaunch': 'prefs-relaunch.json',
    },
    'suites': {
        'scheduledisplay': 'logs/test-scheduledisplay.log',
        'currenttimeline': 'logs/test-currenttimeline.log',
        's05grid': 'logs/test-s05grid.log',
        's05exam': 'logs/test-s05exam.log',
    },
    'red_logs': {
        'scheduledisplay': 'red/fence-red-scheduledisplay.log',
        's05grid': 'red/fence-red-s05grid.log',
    },
    'observations': {
        'a1_forced_dows': [],
        'a2_forced_dows': [],
        'a2_columns_match': False,
        'a3_detail_line': '',
        'a3_makeup_badge': '按周四',
        'a4_course_name_sample': '',
        'a6_hint_text': '',
        'b1_today_label': '',
        'b1_three_parts_gone': False,
        'b2_pixel_identical': False,
        'c2_expected_section': 3,
        'c5_only_current_week': True,
        'c6_return_now': '',
        'c7_bg_no_tick': False,
        'd1_exam_title': '',
        'd1_exam_dow': 0,
        'd1_begin_section': 0,
        'd1_end_section': 0,
        'd2_jumped_to_exam_page': False,
        'd3_manual_exam_list_complete': False,
        'd4_unparsed_count': 0,
        'd5_other_week_exam_title': '',
        'e1_red_fence_key': 'showHighlightToday',
        'r1_border_divider_identical': False,
        'r2_same_colors': False,
        'r3_holiday_gray': False,
        'r4_swipe_5col': False,
        'r4_swipe_7col': False,
        'r5_search_jump_ok': False,
        'r6_flags_kept': False,
        'x1_reader_monday': '',
        'x1_reader_sunday': '',
        'x2_fail_toast': '',
    },
    'notes': ('采集纪律（2026-12-11 裁决）：'
              '① A1/A2 挑**无周末补课**的周；补课强制列若存在，记 a1_forced_dows/a2_forced_dows；'
              '② A8 不排真机场景（清 firstDay 会破坏用户学期数据），grid_no_firstday 可不采；'
              '③ D5 必须记 d5_other_week_exam_title，否则空判据；'
              '④ E1 两套拆红日志（test-scheduledisplay / test-s05grid）都登记进 red_logs；'
              '⑤ 套件日志末行写 EXIT=<n>（node …; echo EXIT=$?）；'
              '⑥ 验收排期按架构 T05 收尾，不看 PRD §8。'),
}

#: D3 手验步骤（`--emit-manifest` 与 PENDING/MANUAL 输出里都会带上）
D3_MANUAL_STEPS = [
    '1) 设置页关掉「考试色块」，回课表：网格里不得有任何「（考试）」块（layout grid_exam_off）；',
    '2) 课表 FAB「考试」进 ExamPage：列表必须仍有**全部**本周考试'
    '（逐条数给 observations.d3_manual_exam_list_complete=true）；',
    '3) 记录条数 N≥2（只有 1 条时说明"完整"无法与"只剩 1 条"区分，需换一周或补数据）；',
    '4) 反向自证：把 ExamCache.load 改成受开关过滤（临时），列表应变空 —— 若不变空，说明栅栏口径错。',
]


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description='S05 课表显示开关真机判据检查器（缺证据= PENDING，退出码 2≠通过）')
    parser.add_argument('--evidence', default=str(DEFAULT_EVIDENCE),
                        help='证据目录（默认脚本所在目录）')
    parser.add_argument('--red', default=None, metavar='ID',
                        help='把这条判据反转成 FAIL（自证可证伪）')
    parser.add_argument('--only', default=None, help='只跑这些判据（逗号分隔，如 A2,C2）')
    parser.add_argument('--json', action='store_true', help='附机器可读 JSON')
    parser.add_argument('--emit-manifest', action='store_true',
                        help='打印 manifest 模板 + D3 手验步骤后退出')
    args = parser.parse_args(argv)

    if args.emit_manifest:
        print(json.dumps(MANIFEST_TEMPLATE, ensure_ascii=False, indent=2))
        print('\n// D3 手验步骤（架构师要求：必须手验，不许自动判）')
        for step in D3_MANUAL_STEPS:
            print('// ' + step)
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
        if selected is not None and cid.upper() not in selected:
            continue
        try:
            status, detail = fn(evidence)
        except Exception as exc:  # 判据脚本自己崩了也不能算通过
            status, detail = PENDING, '判据执行异常（按未验证处理）：%r' % exc
        if args.red is not None and args.red.upper() == cid.upper():
            countered = True
            if status == PASS:
                status = FAIL
                detail = '[--red 自证] 本条本应 PASS，被强制反转成 FAIL：' + detail
            elif status == PENDING:
                detail = '[--red 自证] 无证据，**无法反向证明**（先补齐证据再自证）：' + detail
            elif status == MANUAL:
                detail = '[--red 自证] 本条是 MANUAL，无法反转（手验缺失）：' + detail
            else:
                detail = '[--red 自证] 本条本就 FAIL，无法再反转：' + detail
        rows.append((cid, status, title, detail))

    width = max((len(r[0]) for r in rows), default=2)
    print('S05 课表显示开关 —— 真机判据检查')
    print('证据目录：%s' % args.evidence)
    print('（PASS 必须有证据；PENDING/MANUAL = 没验，不等于通过；退出码 0/1/2）\n')
    for cid, status, title, detail in rows:
        print('%-*s  %-7s %s' % (width, cid, status, title))
        print('        %s' % detail)

    n_pass = sum(1 for r in rows if r[1] == PASS)
    n_fail = sum(1 for r in rows if r[1] == FAIL)
    n_pend = sum(1 for r in rows if r[1] == PENDING)
    n_manual = sum(1 for r in rows if r[1] == MANUAL)
    print('\n合计：PASS %d / FAIL %d / PENDING %d / MANUAL %d（共 %d 条）'
          % (n_pass, n_fail, n_pend, n_manual, len(rows)))

    if args.red is not None and not countered:
        print('⚠️ --red %s 没有匹配到判据号（可选：%s）'
              % (args.red, ','.join(c[0] for c in CRITERIA)))
        return 3

    if n_fail > 0:
        code = 1
        print('结果：存在 FAIL —— 真机判据不成立，必须修。')
    elif n_pend > 0 or n_manual > 0:
        code = 2
        print('结果：无 FAIL，但存在 PENDING/MANUAL —— 证据没采齐或待手验，**不算通过**。')
        if n_manual > 0:
            print('D3 手验步骤：')
            for step in D3_MANUAL_STEPS:
                print('  ' + step)
    else:
        code = 0
        print('结果：全部 PASS（每条都有证据）。')

    if args.json:
        print('\n--- JSON ---')
        print(json.dumps({'rows': [{'id': c, 'status': s, 'title': t, 'detail': d}
                                   for c, s, t, d in rows],
                          'counts': {'pass': n_pass, 'fail': n_fail,
                                     'pending': n_pend, 'manual': n_manual},
                          'exit': code}, ensure_ascii=False, indent=2))
    return code


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
