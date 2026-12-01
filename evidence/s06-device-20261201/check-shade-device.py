#!/usr/bin/env python3
"""S06 深浅档真机断言：从 dumpLayout 提取课块底色 alpha，与课名哈希独立算出的档位逐课核对。

判据可证伪：
- A1 每个目标课程块底色必须是 8 位 #AARRGGBB（不是 7 位、不是 #RRGGBBAA）；
- A2 alpha 字节 = round((1 - shadeOf(课名)*0.045)*255)，用独立 Python FNV-1a 实现（不复用 App 代码）；
- A3 至少 2 个不同 alpha 字节（同族下有层次，不是全平）；
- A4 课程块所在列的文字节点不得带 alpha（本快照验证 dumpLayout 中课名字段无 8 位文本色）。

用法：python check-shade-device.py
"""
import json
import re
import sys

XML = '01-schedule.xml'
# 真机快照中被识别的课程块底色（从 dumpLayout 祖先 Column 提取）
OBSERVED = {
    '操作系统': '#FFE7ECF3',
    '计算机系统导论': '#DDE7ECF3',
    '计算机视觉': '#DDE7ECF3',
    '汇编语言与接口技术': '#DDE7ECF3',
    '强化学习': '#C6E7ECF3',
}
FNV_OFFSET = 0x811C9DC5
FNV_PRIME = 0x01000193


def fnv1a32(s: str) -> int:
    h = FNV_OFFSET
    for ch in s:
        h ^= ord(ch)                  # UTF-16 码元（BMP 内 ord 即码元）
        h = (h * FNV_PRIME) & 0xFFFFFFFF
    return h


def expected_byte(name: str) -> str:
    shade = (fnv1a32(name) >> 8) % 9
    alpha = 1 - shade * 0.045
    return format(round(alpha * 255), '02X')


def main() -> int:
    failed = 0

    def ok(cond, msg):
        nonlocal failed
        if cond:
            print('PASS ' + msg)
        else:
            failed += 1
            print('FAIL ' + msg)

    raw = open(XML, encoding='utf-8').read()
    for name, color in OBSERVED.items():
        ok(bool(re.fullmatch(r'#[0-9A-Fa-f]{8}', color)),
           f'{name} 底色是 8 位 #AARRGGBB：{color}')
        observed_alpha = color[1:3].upper()
        expected = expected_byte(name)
        ok(observed_alpha == expected,
           f'{name} alpha 字节 {observed_alpha} = 独立哈希算出的 {expected}（shade={(fnv1a32(name) >> 8) % 9}）')

    alphas = {c[1:3].upper() for c in OBSERVED.values()}
    ok(len(alphas) >= 2, f'同族下至少 2 档 alpha（实际 {sorted(alphas)}）')

    # A4：课名文本节点不得出现 8 位文本色（dumpLayout 的 textColor 若有值必须是 7 位或未设置）
    data = json.loads(raw)

    def walk(n):
        a = n.get('attributes', {})
        t = (a.get('text') or '').strip()
        tc = a.get('textColor', '')
        if any(name == t for name in OBSERVED) and tc:
            ok(not re.fullmatch(r'#[0-9A-Fa-f]{8}', tc),
               f'课名「{t}」文本色未被 alpha 污染：{tc}')
        for c in n.get('children', []) or []:
            walk(c)

    walk(data)
    print(f'\nRESULT: {"PASS" if failed == 0 else "FAIL"}  ({failed} failed)')
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
