#!/usr/bin/env python3
"""S02 单课改色 + S01 切族 + G07-04 教室定位 真机数据断言。

判据（可证伪，全部来自真机 dumpLayout / 截图，不复用 App 代码）：
- A1 莫兰迪族下课程详情 12 色块背景色两两不同（族切换真生效，非 Legacy 统色）；
- A2 改色后详情出现「重置」（hasOverride 为真 = 覆盖已记录）；
- A3 关详情重进后「重置」仍在（覆盖落盘持久化，重进保持）；
- A4 点「在地图查看」后 pagePath 为 Index 且出现 map.html Web 节点 + 校区按钮（切到地图模块）；
- A5 地图截图含「已定位到文萃楼I」提示（视觉证据，由 REPORT 人工确认，本脚本只校验文件存在）。

用法：python3 check-device.py
"""
import json
import os
import re
import sys

BASE = os.path.dirname(os.path.abspath(__file__))
failed = 0


def ok(cond, msg):
    global failed
    if cond:
        print('PASS ' + msg)
    else:
        failed += 1
        print('FAIL ' + msg)


def load(name):
    return json.load(open(os.path.join(BASE, name), encoding='utf-8'))


def all_nodes(d):
    out = []

    def walk(n):
        out.append(n.get('attributes', {}))
        for c in n.get('children', []) or []:
            walk(c)
    walk(d)
    return out


def texts(d):
    return [(a.get('text', '') or '') for a in all_nodes(d)]


def pagepath(d):
    for a in all_nodes(d):
        if a.get('pagePath'):
            return a['pagePath']
    return ''


# A1: 莫兰迪族 12 色块背景色两两不同
d26 = load('26-detail-morandi.xml')
chips = []
for a in all_nodes(d26):
    b = a.get('bounds', '')
    m = re.match(r'\[(\d+),2474\]\[(\d+),2548\]', b)
    if m and a.get('clickable') == 'true':
        chips.append(a.get('backgroundColor', ''))
ok(len(chips) == 12, f'A1 课程详情 12 色块数量 = 12（实际 {len(chips)}）')
ok(len(set(chips)) == 12 and all(chips),
   f'A1 莫兰迪族 12 色块背景两两不同（实际不同色 {len(set(chips))}）')
ok(all(re.fullmatch(r'#[0-9A-Fa-f]{8}', c) for c in chips),
   'A1 色块颜色均为 8 位 #AARRGGBB')

# A2: 改色后出现重置
d18 = load('18-after-color.xml')
ok('重置' in texts(d18), 'A2 改色后详情出现「重置」（hasOverride 为真）')

# A3: 重进后重置仍在
d19 = load('19-reenter-color.xml')
ok('重置' in texts(d19), 'A3 关详情重进后「重置」仍在（覆盖落盘持久化）')

# A4: 点「在地图查看」后切到地图模块
d12 = load('12-map-avoid.xml')
ok(pagepath(d12) == 'pages/Index', f'A4 点定位后仍在 Index 模块容器（{pagepath(d12)}）')
blobs = [a.get('text', '') for a in all_nodes(d12)]
ok(any('map.html' in (t or '') for t in blobs),
   'A4 界面出现 map.html Web 节点（地图模块已加载）')
ok(all(x in texts(d12) for x in ['乡', '村', '珠', '嘉']),
   'A4 地图校区按钮 乡/村/珠/嘉 均出现')

# A5: 地图定位提示截图存在（视觉证据，REPORT 人工确认内容）
shot = os.path.join(BASE, '13-map-shot.png')
ok(os.path.exists(shot) and os.path.getsize(shot) > 10000,
   'A5 地图定位截图存在（含「已定位到文萃楼I」，人工确认见 REPORT）')

print(f'--- failed={failed} ---')
sys.exit(1 if failed else 0)
