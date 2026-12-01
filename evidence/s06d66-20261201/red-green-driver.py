"""S06 拆红-恢复驱动：4 组故意改坏 → 跑 test-s06-shade → 恢复 → 再跑确认绿。

每组都校验「修改真的应用了」「恢复后文件逐字相同」，避免假红/假绿。
日志输出：evidence/s06d66-20261201/red-green.log
"""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
NODE = r'F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/tool/node/node.exe'
TEST = ROOT / 'tools' / 'test-s06-shade.mjs'
LOG = Path(__file__).resolve().parent / 'red-green.log'

TINT = 'entry/src/main/ets/corelogic/ScheduleTint.ts'
COLOR = 'entry/src/main/ets/core/theme/colorUtil.ts'
PAGE = 'entry/src/main/ets/pages/SchedulePage.ets'

MUTATIONS = [
    (
        'M1 alpha 误加到 ink',
        TINT,
        '    ink: tinted.ink,\n',
        '    ink: withAlpha(tinted.ink, fillAlphaOf(title)),\n',
        'ink must stay opaque',
    ),
    (
        'M2 反序：fill 取未 tint 的色再叠 alpha（tint 未作用于 RGB）',
        TINT,
        '  const tinted: CourseColors = tintedScheduleColors(isDark, tint, paletteName, family, courseIndex);\n',
        "  const tinted: CourseColors = tintedScheduleColors(isDark, 'normal', paletteName, family, courseIndex);\n",
        'tint order must be tint-then-alpha',
    ),
    (
        'M3 格式陷阱：withAlpha 改成 #RRGGBBAA',
        COLOR,
        "  return '#' + toHex(a) + hex.substring(1);\n",
        "  return '#' + hex.substring(1) + toHex(a);\n",
        'alpha byte must be first (#AARRGGBB)',
    ),
    (
        'M4 注入 .opacity(0.6) 到 courseBlock 块容器',
        PAGE,
        '    .backgroundColor(this.blockColors(b, dayIndex).fill)\n',
        '    .backgroundColor(this.blockColors(b, dayIndex).fill)\n    .opacity(0.6)\n',
        'no .opacity on block container',
    ),
]


def run_test():
    proc = subprocess.run(
        [NODE, '--experimental-transform-types', str(TEST)],
        cwd=ROOT, capture_output=True, text=True, encoding='utf-8', errors='replace')
    out = (proc.stdout or '') + (proc.stderr or '')
    fail = ''
    for line in out.splitlines():
        if 'AssertionError' in line or line.startswith('FAIL') or 'Error:' in line:
            fail = line.strip()
            break
    tail = ''
    for line in out.splitlines():
        if 'ALL PASS' in line or line.startswith('=== 8.'):
            tail = line.strip()
    return proc.returncode, fail, tail, out


def main():
    lines = ['S06 red-green log (alpha.66)', '=' * 72, '']
    baseline_code, _, baseline_tail, _ = run_test()
    lines.append(f'BASELINE exit={baseline_code} ({baseline_tail})')
    if baseline_code != 0:
        lines.append('BASELINE NOT GREEN — abort')
        LOG.write_text('\n'.join(lines) + '\n', encoding='utf-8')
        return 1

    for name, rel, old, new, criterion in MUTATIONS:
        path = ROOT / rel
        original = path.read_text(encoding='utf-8')
        if old not in original:
            lines += ['', f'!! {name}: mutation anchor NOT FOUND — abort', '']
            break
        mutated = original.replace(old, new, 1)
        path.write_text(mutated, encoding='utf-8')
        applied = path.read_text(encoding='utf-8') == mutated

        red_code, red_fail, _, red_out = run_test()
        path.write_text(original, encoding='utf-8')
        restored = path.read_text(encoding='utf-8') == original
        green_code, _, green_tail, _ = run_test()

        lines += [
            '',
            f'--- {name} ---',
            f'judge: {criterion}',
            f'mutation applied={applied} ({rel})',
            f'RED   exit={red_code} first-failure: {red_fail}',
            f'RESTORE byte-identical={restored}',
            f'GREEN exit={green_code} ({green_tail})',
        ]
        # 关键：红必须来自退出码非 0，绿必须来自退出码 0，且恢复逐字相同。
        if not (applied and restored and red_code != 0 and red_code != green_code and green_code == 0):
            lines.append('!! INVALID red/green — see above')
        # 记录红的那一条断言上下文（实际/期望），便于判据归因。
        ctx = [l.strip() for l in red_out.splitlines()
               if l.strip().startswith(('actual:', 'expected:', "AssertionError"))][:4]
        for c in ctx:
            lines.append('  ' + c)

    LOG.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    print('\n'.join(lines))
    return 0


if __name__ == '__main__':
    sys.exit(main())
