#!/usr/bin/env python3
"""真机辅助：选一个读卡模式 → 重启读卡（触发 readerMode）→ 等待 → 采集。

为什么需要它：卡片是**贴在设备上**的（UID 77:75:**:** 一直在场），
`readerMode` 只在注册那一刻投递一次，所以每换一个模式都必须
`停止读卡 → 开始读卡` 重新注册，才能让新模式的回调拿到这张卡。
（`NfcPage.toggleScan()` 里 `lastProbedUid=''` 也会跟着重置，不会命中 UID 去重。）

用法：
    python drive_mode.py "研究 6982" --wait 12 --name seg2-authgate
    python drive_mode.py "深度 dump" --wait 75 --name seg2-deep
    python drive_mode.py "Classic dump" --wait 45 --name seg2-classic
    python drive_mode.py "基础轮（PSE/SFI）" --wait 15 --name seg2-firstround

它只点界面 + 抓屏 + 抓日志，不改任何数据。
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import time
from pathlib import Path

HDC = ('F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/sdk/default/'
       'openharmony/toolchains/hdc.exe')
HERE = Path(__file__).resolve().parent
REMOTE = '/data/local/tmp/drive.json'


def hdc(*args: str) -> str:
    env = {'MSYS_NO_PATHCONV': '1'}
    import os
    merged = dict(os.environ)
    merged.update(env)
    proc = subprocess.run([HDC, *args], capture_output=True, text=True, env=merged)
    return (proc.stdout or '') + (proc.stderr or '')


def dump() -> list[dict]:
    hdc('shell', 'uitest dumpLayout -p ' + REMOTE)
    local = HERE / '_drive_tmp.json'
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
                    'text': str(attrs.get('text') or ''),
                    'type': str(attrs.get('type') or ''),
                    'bounds': str(attrs.get('bounds') or ''),
                })
            for child in node.get('children') or []:
                walk(child)
        elif isinstance(node, list):
            for child in node:
                walk(child)

    walk(data)
    local.unlink(missing_ok=True)
    return nodes


def center(nodes: list[dict], label: str) -> tuple[int, int] | None:
    for node in nodes:
        if node['text'].strip() != label:
            continue
        match = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node['bounds'])
        if match is None:
            continue
        x1, y1, x2, y2 = (int(g) for g in match.groups())
        if x2 <= x1 or y2 <= y1:
            continue
        return (x1 + x2) // 2, (y1 + y2) // 2
    return None


def click(pos: tuple[int, int]) -> None:
    hdc('shell', 'uitest uiInput click %d %d' % pos)


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('label', help='模式按钮文字，如「研究 6982」')
    parser.add_argument('--wait', type=int, default=15, help='触发后等待秒数')
    parser.add_argument('--name', default='mode', help='采集文件名后缀')
    args = parser.parse_args(argv)

    nodes = dump()
    pos = center(nodes, args.label)
    if pos is None:
        print('❌ 找不到按钮「%s」，当前页可能不在 ④ 区块' % args.label)
        return 2
    click(pos)
    print('▶ 选中模式：%s @ %s' % (args.label, pos))
    time.sleep(0.8)

    # 重启读卡（重新注册 readerMode ⇒ 卡片在场时会再次投递）
    nodes = dump()
    stop = center(nodes, '停止读卡')
    if stop is not None:
        click(stop)
        print('  ⏹ 停止读卡')
        time.sleep(0.8)
        nodes = dump()
    start = center(nodes, '开始读卡')
    if start is None:
        print('❌ 找不到「开始读卡」')
        return 2
    click(start)
    print('  ▶ 开始读卡，等 %ds…' % args.wait)
    time.sleep(args.wait)

    hdc('shell', 'uitest dumpLayout -p ' + REMOTE)
    hdc('file', 'recv', REMOTE, str(HERE / ('layout-%s.json' % args.name)))
    log = hdc('shell', 'hilog -x')
    keep = [ln for ln in log.splitlines() if 'A000CC/cn.bit101.next/BIT101' in ln]
    with (HERE / 'hilog-nfc5.log').open('a', encoding='utf-8') as fp:
        fp.write('\n===== [%s] %s =====\n' % (args.name, time.strftime('%Y-%m-%d %H:%M:%S')))
        for line in keep:
            fp.write(re.sub(r'^[0-9-]+ [0-9:.]+ +\d+ +\d+ ', '', line) + '\n')
    print('✅ 采集完成：layout-%s.json（Nfc 日志 %d 行）' % (args.name, len(keep)))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
