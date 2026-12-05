#!/usr/bin/env python3
"""从 uitest dumpLayout 的 JSON 中提取可见 text / description 及设备坐标 bounds。
用法: python dump.py <layout.xml> [过滤关键字]
"""
import json
import sys

path = sys.argv[1]
kw = sys.argv[2] if len(sys.argv) > 2 else None
data = json.load(open(path, encoding='utf-8'))

rows = []


def walk(node):
    a = node.get('attributes', {})
    text = a.get('text', '') or ''
    desc = a.get('description', '') or ''
    shown = text or desc
    if shown.strip():
        b = a.get('bounds', '')
        click = a.get('clickable', '')
        rows.append((shown, b, click, a.get('type', '')))
    for c in node.get('children', []) or []:
        walk(c)


walk(data)
for shown, b, click, typ in rows:
    if kw and kw not in shown:
        continue
    print(f'{shown!r:50} bounds={b:24} click={click:5} type={typ}')
if not kw:
    print(f'--- total {len(rows)} visible texts ---')
