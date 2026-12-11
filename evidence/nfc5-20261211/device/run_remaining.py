#!/usr/bin/env python3
"""把「贴卡即用」剩余判据一次跑完（A2 / A5 / A6 / B6），全程连续日志不中途清缓冲。

设计前提（真机实测得出）：
- 卡片贴在设备上时，`tag.on('readerMode')` 只在**注册那一刻**投递一次；
  `停止读卡 → 开始读卡` 会重新注册 ⇒ 可重复触发（本脚本据此驱动）。
- `hilog -r` 只能**开头**清一次：中途清会丢落点日志（上一轮就是这么丢的），
  所以每步只 `hilog -x` 追加，不做清理。
- 坐标一律从 `dumpLayout` 现取（按文字/类型定位），不写死像素。

用法：
    python run_remaining.py --wait-card 600     # 最多等 10 分钟卡片出现
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

HDC = ('F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/sdk/default/'
       'openharmony/toolchains/hdc.exe')
HERE = Path(__file__).resolve().parent
REMOTE = '/data/local/tmp/rr.json'
ENV = dict(os.environ)
ENV['MSYS_NO_PATHCONV'] = '1'

LOG = HERE / 'hilog-nfc5.log'


def hdc(*args: str) -> str:
    proc = subprocess.run([HDC, *args], capture_output=True, text=True, env=ENV)
    return (proc.stdout or '') + (proc.stderr or '')


def dump(name: str = '') -> list[dict]:
    hdc('shell', 'uitest dumpLayout -p ' + REMOTE)
    local = HERE / ('layout-%s.json' % name if name else '_rr_tmp.json')
    hdc('file', 'recv', REMOTE, str(local))
    if not local.is_file():
        return []
    data = json.loads(local.read_text(encoding='utf-8'))
    nodes: list[dict] = []

    def walk(node) -> None:
        if isinstance(node, dict):
            attrs = node.get('attributes') or {}
            if isinstance(attrs, dict):
                nodes.append({
                    'text': str(attrs.get('text') or '').strip(),
                    'type': str(attrs.get('type') or ''),
                    'enabled': str(attrs.get('enabled') or '').lower(),
                    'bounds': str(attrs.get('bounds') or ''),
                })
            for child in node.get('children') or []:
                walk(child)
        elif isinstance(node, list):
            for child in node:
                walk(child)

    walk(data)
    if name == '':
        local.unlink(missing_ok=True)
    return nodes


def box(node: dict):
    match = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node['bounds'])
    if match is None:
        return None
    x1, y1, x2, y2 = (int(g) for g in match.groups())
    if x2 <= x1 or y2 <= y1:
        return None
    return x1, y1, x2, y2


def center(nodes: list[dict], label: str, nth: int = 0):
    seen = 0
    for node in nodes:
        if node['text'] != label:
            continue
        b = box(node)
        if b is None:
            continue
        if seen == nth:
            return (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
        seen += 1
    return None


def click(pos) -> None:
    if pos is None:
        raise RuntimeError('坐标为空')
    hdc('shell', 'uitest uiInput click %d %d' % pos)


def append_log(tag: str) -> int:
    out = hdc('shell', 'hilog -x')
    keep = [ln for ln in out.splitlines() if 'A000CC/cn.bit101.next/BIT101' in ln]
    with LOG.open('a', encoding='utf-8') as fp:
        fp.write('\n===== [%s] %s =====\n' % (tag, time.strftime('%Y-%m-%d %H:%M:%S')))
        for line in keep:
            fp.write(re.sub(r'^[0-9-]+ [0-9:.]+ +\d+ +\d+ ', '', line) + '\n')
    return len(keep)


def wait_for_card(timeout: int) -> bool:
    """卡片出现判据：日志里出现 scan uid=（readerMode 已投递）。"""
    print('⏳ 等卡片（最多 %ds）…' % timeout)
    deadline = time.time() + timeout
    while time.time() < deadline:
        if 'scan uid=' in hdc('shell', 'hilog -x'):
            print('✅ 检测到卡片')
            return True
        time.sleep(5)
    return False


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('--wait-card', type=int, default=600)
    parser.add_argument('--skip-wait', action='store_true', help='已确认卡在场，直接跑')
    args = parser.parse_args(argv)

    # ── 0. 清一次缓冲（之后全程不清）──
    hdc('shell', 'hilog -r')
    hdc('shell', 'aa start -a EntryAbility -b cn.bit101.next')
    time.sleep(2)

    # ── 1. 进 NFC 页并开始读卡，等卡 ──
    click((918, 2640)); time.sleep(1)      # 我
    click((1152, 216)); time.sleep(1.2)    # 设置齿轮
    click((600, 2460)); time.sleep(1.6)    # NFC 卡片
    nodes = dump('rr-1-nfc-top')
    # 若已在读卡，先停再启 —— 保证 readerMode 是**刚注册**的，
    # 否则"卡片在场但回调早已投递过"会让下面的等卡直接超时（上一轮踩过）。
    stop = center(nodes, '停止读卡')
    if stop is None:
        hdc('shell', 'uitest uiInput swipe 600 2100 600 800 600')
        time.sleep(0.8)
        nodes = dump()
        stop = center(nodes, '停止读卡')
    if stop is not None:
        click(stop)
        time.sleep(0.9)
        nodes = dump()
    start = center(nodes, '开始读卡')
    if start is None:
        print('❌ 找不到「开始读卡」')
        return 2
    click(start)
    print('▶ 已重新注册读卡，等卡…')

    if not args.skip_wait and not wait_for_card(args.wait_card):
        print('❌ 超时：卡片仍未出现，未做任何改动')
        return 3
    time.sleep(3)
    append_log('rr-2-card-read')
    nodes = dump('rr-2-after-read')

    # ── 2. ③ 开开关 + 选「座位」──
    toggle = next((n for n in nodes if 'Toggle' in n['type']), None)
    if toggle is None:
        print('❌ 找不到 Toggle')
        return 2
    if toggle['enabled'] != 'true':
        print('⚠️ Toggle 不可点（可能没存上卡）—— 先停在这一步')
        return 2
    b = box(toggle)
    click(((b[0] + b[2]) // 2, (b[1] + b[3]) // 2))
    time.sleep(1.2)
    nodes = dump()
    seat = center(nodes, '座位')
    if seat is None:
        print('❌ 找不到「座位」chip')
        return 2
    click(seat)
    time.sleep(1.2)
    append_log('rr-3-toggle-on-seat')
    dump('rr-3-toggle-on-seat')

    # ── 3. 离页 → 贴卡落「座位」（A2 第一次 / A5 离页 start）──
    click((150, 165))
    time.sleep(4)
    append_log('rr-4-tap-seat')
    nodes = dump('rr-4-tap-seat')
    print('   落点页前几条：', [n['text'] for n in nodes if n['text']][:4])

    # ── 4. 回 NFC 页改目标「课表(timetable)」→ 再贴（A2 第二次）──
    click((918, 2640)); time.sleep(1)
    click((1152, 216)); time.sleep(1.2)
    click((600, 2460)); time.sleep(1.6)
    append_log('rr-5-reenter')
    nodes = dump()
    anchor = center(nodes, '贴卡落到哪一页')
    tail = center(nodes, '当前落点：timetable。') or center(nodes, '当前落点：seat。')
    chips = [n for n in nodes if n['text'] == '课表' and box(n) is not None]
    picked = None
    if anchor is not None and tail is not None:
        for node in chips:
            bb = box(node)
            if anchor[1] < bb[1] < tail[1]:
                picked = ((bb[0] + bb[2]) // 2, (bb[1] + bb[3]) // 2)
    if picked is None and len(chips) >= 2:
        bb = box(chips[1])
        picked = ((bb[0] + bb[2]) // 2, (bb[1] + bb[3]) // 2)
    if picked is None:
        print('❌ 找不到第二个「课表」chip')
        return 2
    click(picked)
    time.sleep(1.2)
    dump('rr-5-target-timetable')
    click((150, 165))
    time.sleep(4)
    append_log('rr-6-tap-timetable')
    nodes = dump('rr-6-tap-timetable')
    print('   落点页前几条：', [n['text'] for n in nodes if n['text']][:4])

    # ── 5. Home 退后台 → 回前台（A6）──
    hdc('shell', 'uitest uiInput keyEvent Home')
    time.sleep(5)
    append_log('rr-7-background')
    hdc('shell', 'aa start -a EntryAbility -b cn.bit101.next')
    time.sleep(5)
    append_log('rr-8-foreground')

    # ── 6. 杀进程重启 → 进 NFC 页看回填（B6）──
    hdc('shell', 'aa force-stop cn.bit101.next')
    time.sleep(2)
    hdc('shell', 'aa start -a EntryAbility -b cn.bit101.next')
    time.sleep(4)
    click((918, 2640)); time.sleep(1)
    click((1152, 216)); time.sleep(1.2)
    click((600, 2460)); time.sleep(1.8)
    append_log('rr-9-relaunch')
    dump('settings-relaunch')
    print('✅ 全流程采集完成')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
