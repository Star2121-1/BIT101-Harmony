#!/usr/bin/env python3
"""B1 真机断言：详情展开时右下 FAB 命中区数量 = 0（本轮修复核心判据）。

只对**有真机证据**的 B1 做断言；B2/B3/B4 因设备上「在地图查看」onClick 不触发
未取到证据，不在此脚本判定，避免无证据文件的假结果。详见 REPORT.md。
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


def nodes(d):
    out = []

    def walk(n):
        out.append(n.get('attributes', {}))
        for c in n.get('children', []) or []:
            walk(c)
    walk(d)
    return out


d = json.load(open(os.path.join(BASE, 'fab-01-detail-open.xml'), encoding='utf-8'))
a = nodes(d)
texts = [x.get('text', '') for x in a]
ok(any('在地图查看' in (t or '') for t in texts), '详情展开：「在地图查看」可见')
ok('课程颜色' in texts, '详情展开：「课程颜色」可见')

fab = 0
for x in a:
    if x.get('clickable') != 'true':
        continue
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', x.get('bounds', ''))
    if not m:
        continue
    x1, y1, x2, y2 = (int(v) for v in m.groups())
    w, h = x2 - x1, y2 - y1
    if 1040 <= x1 <= 1065 and 1180 <= x2 <= 1200 and 110 <= w <= 155 and 110 <= h <= 155:
        fab += 1
ok(fab == 0, f'详情展开：右下 FAB 圆形命中区数量=0（实际 {fab}）')

# 对照：修复前同位置有 5 颗 FAB（alpha.68 证据）
pre = json.load(open(os.path.join(BASE, '../s02-g04-device-20261205/05-detail-again.xml'), encoding='utf-8'))
pre_fab = 0
for x in nodes(pre):
    if x.get('clickable') != 'true':
        continue
    m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', x.get('bounds', ''))
    if not m:
        continue
    x1, y1, x2, y2 = (int(v) for v in m.groups())
    w, h = x2 - x1, y2 - y1
    if 1040 <= x1 <= 1065 and 1180 <= x2 <= 1200 and 110 <= w <= 155 and 110 <= h <= 155:
        pre_fab += 1
ok(pre_fab >= 3, f'对照：修复前同位置 FAB 圆形命中区 >=3（实际 {pre_fab}）')

print(f'--- failed={failed} ---')
sys.exit(1 if failed else 0)
