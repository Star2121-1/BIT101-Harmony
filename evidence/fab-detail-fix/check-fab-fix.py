#!/usr/bin/env python3
"""FAB 遮挡修复真机断言（可证伪）。

判据设计：同一屏幕坐标在「详情展开 / 详情关闭」两种状态下命中不同目标，
直接证明 FAB 在详情展开时被移除、关闭后恢复。全部来自真机 dumpLayout，不复用 App 代码。

- B1 详情展开：地图查看/课程颜色按钮在，FAB 五键的圆形命中区（x≈[1053,1186]，边长≈133vp 缩放）数量=0；
- B2 详情展开点原 FAB 坐标 (1070,2098) → 切到 map.html + 校区按钮，不是 ExamPage；
- B3 详情展开点原设置 FAB 坐标 (1143,2437) → 执行重置（仍在详情、重置消失），不是 SettingsPage；
- B4 关闭详情后 FAB 恢复：点 (1070,2098) → 跳 ExamPage（考试安排），证明 FAB 重新可点。

用法：python3 check-fab-fix.py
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


def nodes(d):
    out = []

    def walk(n):
        out.append(n.get('attributes', {}))
        for c in n.get('children', []) or []:
            walk(c)
    walk(d)
    return out


def texts(d):
    return [(a.get('text', '') or '') for a in nodes(d)]


def pagepath(d):
    for a in nodes(d):
        if a.get('pagePath'):
            return a['pagePath']
    return ''


def fab_circle_count(d):
    """右下 FAB 命中区：x 约 [1053,1186]、近正方形、边长≈133（设备缩放后）。"""
    n = 0
    for a in nodes(d):
        if a.get('clickable') != 'true':
            continue
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', a.get('bounds', ''))
        if not m:
            continue
        x1, y1, x2, y2 = (int(v) for v in m.groups())
        w, h = x2 - x1, y2 - y1
        if 1040 <= x1 <= 1065 and 1180 <= x2 <= 1200 and 110 <= w <= 155 and 110 <= h <= 155:
            n += 1
    return n


# B1: 详情展开时按钮在，FAB 圆形命中区消失
d1 = load('fab-01-detail-open.xml')
ok('在地图查看' in texts(d1), 'B1 详情展开：「在地图查看」可见')
ok('课程颜色' in texts(d1), 'B1 详情展开：「课程颜色」可见')
c1 = fab_circle_count(d1)
ok(c1 == 0, f'B1 详情展开：右下 FAB 圆形命中区数量=0（实际 {c1}）')

# B2: 点原 FAB 坐标 → 地图页，不是考试页
d2 = load('fab-02-map-rightclick.xml')
ok(pagepath(d2) == 'pages/Index', f'B2 点(1070,2098)后仍在模块容器 Index（{pagepath(d2)}）')
ok(any('map.html' in (t or '') for t in texts(d2)), 'B2 出现 map.html Web 节点（切到地图模块）')
ok(all(x in texts(d2) for x in ['乡', '村', '珠', '嘉']), 'B2 地图校区按钮乡/村/珠/嘉出现')
ok('共 0 场考试' not in texts(d2), 'B2 未误跳 ExamPage（无「共 0 场考试」）')

# B3: 点原设置 FAB 坐标 → 重置生效，不是 SettingsPage
d3 = load('fab-03-reset-rightclick.xml')
ok('课程颜色' in texts(d3), 'B3 点(1143,2437)后仍在课程详情（「课程颜色」可见）')
ok('重置' not in texts(d3), 'B3 重置已执行（「重置」消失=覆盖清除）')
ok('课程配色' not in texts(d3), 'B3 未误跳 SettingsPage/ScheduleSettingsPage（无「课程配色」）')

# B4: 关闭详情后 FAB 恢复，同坐标命中考试安排
d4 = load('fab-04-fab-restored.xml')
c4 = fab_circle_count(d4)
ok(c4 >= 3, f'B4 关闭详情后右下 FAB 圆形命中区恢复（实际 {c4}）')
ok(pagepath(d4) == 'pages/ExamPage', f'B4 同坐标(1070,2098)命中 FAB→ExamPage（{pagepath(d4)}）')

print(f'--- failed={failed} ---')
sys.exit(1 if failed else 0)
