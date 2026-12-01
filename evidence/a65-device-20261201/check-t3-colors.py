#!/usr/bin/env python3
"""T3 真机配色一致性判据：6 组合 × 11 二级页 dumpLayout 颜色数据断言。

判据（可证伪）：
  A1 每组 11 页存在跨页统一底色（>=10/11 页出现）
  A2 6 组代表底色两两不同（三 palette 确实可区分）
  A3 浅色组亮度 >0.9、深色组 <0.15（深浅确实分离）
  A4 深色×暖棕/青绿 与 深色×经典 代表色不同（本轮补齐的缺口）

数据来源：本目录 T3P-{combo}-{card}.xml（真机 dumpLayout）。
"""
import json
import os
import re
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
CARDS = ['C01-account','C02-appearance','C03-schedule','C04-ddl','C05-score',
         'C06-notify','C07-classroom','C08-entries','C09-campus','C10-storage','C11-about']
COMBOS = ['light-classic','light-warm','light-fresh',
          'dark-classic','dark-warm','dark-fresh']
EXPECTED = {
    'light-classic':'#FFF7F9FC','light-warm':'#FFFFF8F5','light-fresh':'#FFFBF8F4',
    'dark-classic':'#FF101418','dark-warm':'#FF1A120D','dark-fresh':'#FF16130F',
}

def colors(path):
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    found = set()
    def walk(node):
        a = node.get('attributes', {})
        b = a.get('backgroundColor', '')
        if re.fullmatch(r'#FF[0-9A-Fa-f]{6}', b) and b not in ('#FF000000','#FFFFFFFF'):
            found.add(b.upper())
        for child in node.get('children', []) or []:
            walk(child)
    walk(data)
    return found

def lum(h):
    # Android/Harmony color format #AARRGGBB
    r, g, b = (int(h[i:i+2],16)/255 for i in (3,5,7))
    return 0.2126*r + 0.7152*g + 0.0722*b

def main():
    failures = []
    rep = {}
    for combo in COMBOS:
        sets = {}
        for card in CARDS:
            path = os.path.join(HERE, f'T3P-{combo}-{card}.xml')
            if not os.path.exists(path):
                failures.append(f'{combo}/{card}: MISSING dump')
                continue
            sets[card] = colors(path)
        cnt = Counter()
        for s in sets.values():
            for c in s:
                cnt[c] += 1
        uniform = [c for c, n in cnt.items() if n >= 10]
        if len(uniform) < 1:
            failures.append(f'{combo}: no uniform surface color in >=10/11 pages')
            continue
        rep[combo] = max(uniform, key=lambda c: cnt[c])
        print(f'{combo:15s} uniform={uniform} rep={rep[combo]} pages={len(sets)}')
        if len(sets) != 11:
            failures.append(f'{combo}: only {len(sets)} pages')
    # A2
    if len(rep) == 6:
        if len(set(rep.values())) != 6:
            failures.append('A2: group representative colors not distinct')
        # A3
        light = [lum(rep[c]) for c in COMBOS[:3]]
        dark = [lum(rep[c]) for c in COMBOS[3:]]
        if not (min(light) > 0.9 and max(dark) < 0.15):
            failures.append(f'A3: light/dark not separated {light} {dark}')
        # A4
        if not (rep['dark-warm'] != rep['dark-classic'] and
                rep['dark-fresh'] != rep['dark-classic'] and
                rep['dark-warm'] != rep['dark-fresh']):
            failures.append('A4: dark warm/fresh not distinct from classic')
        # A5 expected exact colors (regression lock)
        for combo, exp in EXPECTED.items():
            if rep.get(combo, '').upper() != exp:
                failures.append(f'A5: {combo} rep {rep.get(combo)} != expected {exp}')
    if failures:
        print('FAIL:')
        for f in failures:
            print(' -', f)
        return 1
    print('PASS: 6 combos x 11 pages, uniform/distinct/light-dark/dark-warm-fresh all verified')
    return 0

if __name__ == '__main__':
    sys.exit(main())
