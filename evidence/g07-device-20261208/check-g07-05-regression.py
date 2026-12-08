"""G07-05 缩放倍率持久化 · 回归判据骨架（可证伪，待 alpha.71 装机后采集证据）。

仅读一手证据文件（dumpLayout JSON / prefs），不读源码、不改源码、不登记 run-tests.sh。
纪律：证据文件缺失 = PENDING（未验），退出码 2；断言失败 = FAIL，退出码 1；
      全通过 = PASS，退出码 0。PENDING 绝不冒充 PASS。

预期证据文件（alpha.71 修复落地后按此命名采集）：
  g05r-panel.json         进「图」Tab 打开设置面板后的 dumpLayout（应含可见 Slider）
  g05r-scale3.json        拖动 Slider 到 3.0 后的 dumpLayout（应含「缩放倍率 3.0」）
  bit101_prefs.g05r       拖动后 hdc file recv 拉取的 preferences（应含 ui_map_scale=3）
  g05r-back.json          切到「网」Tab 再切回「图」Tab 后的 dumpLayout（仍 3.0）
  g05r-restart.json       aa force-stop 重启后再进「图」Tab 的 dumpLayout（仍 3.0）

用法：
  python check-g07-05-regression.py              # 采集齐后跑正式判据
  python check-g07-05-regression.py --red R1     # 反转某一期望值拆红（需先采集证据）
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
NAV_TOP = 2674          # 系统导航区上界，Slider 不得进入
BOTTOM_TAB_TOP = 2604   # 底部 Tab 栏上界，修复目标：Slider 在其之上可交互
BOUNDS_RE = re.compile(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]')

results = []   # (name, status, detail)  status in PASS/FAIL/PENDING
red = None


def exists(name):
    return os.path.exists(os.path.join(HERE, name))


def load(name):
    with open(os.path.join(HERE, name + '.json'), encoding='utf-8-sig') as f:
        return json.load(f)


def raw(name):
    with open(os.path.join(HERE, name), encoding='utf-8', errors='replace') as f:
        return f.read()


def nodes(root):
    out = []

    def walk(n):
        out.append(n.get('attributes', {}) or {})
        for c in n.get('children', []) or []:
            walk(c)

    walk(root)
    return out


def texts(root):
    return [a.get('text', '') for a in nodes(root) if a.get('text')]


def bundle_set(root):
    return set(a.get('bundleName') for a in nodes(root) if a.get('bundleName'))


def sliders(root):
    return [a for a in nodes(root)
            if (a.get('type') or '').lower() == 'slider']


def parse_bounds(value):
    """把 '[x1,y1][x2,y2]' 解析为 (x1,y1,x2,y2)，失败返回 None。"""
    if not value:
        return None
    m = BOUNDS_RE.search(str(value))
    if not m:
        return None
    return tuple(int(g) for g in m.groups())


def check(name, cond, detail):
    ok = bool(cond)
    results.append((name, 'PASS' if ok else 'FAIL', detail))
    print(('PASS' if ok else 'FAIL') + '  ' + name + '  ' + detail)
    return ok


def pending(name, evidence, detail):
    results.append((name, 'PENDING', detail))
    print('PENDING  ' + name + '  [' + evidence + '] ' + detail)


def prefs_map_scale():
    """从 prefs 文本中解析 ui_map_scale 数值，返回 float 或 None。"""
    if not exists('bit101_prefs.g05r'):
        return None
    text = raw('bit101_prefs.g05r')
    m = re.search(r'key="ui_map_scale"\s+value="([\d.]+)"', text)
    if not m:
        return None
    try:
        return float(m.group(1))
    except ValueError:
        return None


def show_scale(root):
    """从 dumpLayout 提取「缩放倍率 X」的展示值，返回 float 或 None。"""
    for t in texts(root):
        if '缩放倍率' in t:
            m = re.search(r'(\d+(?:\.\d+)?)', t)
            if m:
                return float(m.group(1))
    return None


def main():
    global red
    red = sys.argv[sys.argv.index('--red') + 1] if '--red' in sys.argv else None

    # --- R1: Slider 修复后可见、可交互（不再被底部 Tab 栏遮挡） ---
    if exists('g05r-panel.json'):
        panel = load('g05r-panel')
        sl = sliders(panel)
        b = parse_bounds(sl[0].get('bounds')) if sl else None
        if red == 'R1':
            check('R1 Slider 仍落在底栏遮挡区（RED 反转）',
                  b is not None and b[3] > BOTTOM_TAB_TOP and b[3] <= NAV_TOP,
                  'wrongly expect slider behind bottom tab')
        else:
            check('R1 Slider 节点在 dumpLayout 中命中',
                  len(sl) >= 1, 'slider count=%d' % len(sl))
            check('R1 Slider 在底部 Tab 栏之上可见可交互',
                  b is not None and b[3] <= BOTTOM_TAB_TOP,
                  'slider bounds=%s (bottom=%s, must<=%d)' %
                  (sl[0].get('bounds') if sl else None, b[3] if b else None, BOTTOM_TAB_TOP))
    else:
        pending('R1 Slider 可见可交互', 'g05r-panel.json',
                '未采集打开设置面板的 dumpLayout')

    # --- R2: 拖动到 3.0 后 UI 显示「缩放倍率 3.0」 ---
    if exists('g05r-scale3.json'):
        s3 = load('g05r-scale3')
        v = show_scale(s3)
        if red == 'R2':
            check('R2 拖动后倍率非 3.0（RED 反转）',
                  v is not None and abs(v - 3.0) > 0.01, 'wrongly expect scale != 3.0')
        else:
            check('R2 拖动到 3.0 后 UI 显示 3.0',
                  v is not None and abs(v - 3.0) < 0.01,
                  'scale shown=%s' % v)
            check('R2 仍停留在地图页（未被踢出）',
                  any('map.html' in t for t in texts(s3)) and 'cn.bit101.next' in bundle_set(s3),
                  'map page still in app')
    else:
        pending('R2 拖动到 3.0 后 UI', 'g05r-scale3.json',
                '未采集拖动后 dumpLayout')

    # --- R3: 3.0 跨进程落盘到 ui_map_scale ---
    mv = prefs_map_scale()
    if exists('bit101_prefs.g05r'):
        if red == 'R3':
            check('R3 ui_map_scale 非 3（RED 反转）',
                  mv is not None and abs(mv - 3.0) > 0.01, 'wrongly expect persisted != 3')
        else:
            check('R3 ui_map_scale=3 已落盘',
                  mv is not None and abs(mv - 3.0) < 0.01,
                  'on-disk ui_map_scale=%s' % mv)
    else:
        pending('R3 ui_map_scale 落盘', 'bit101_prefs.g05r',
                '未拉取拖动后的 preferences 文件')

    # --- R4/R5: 切走切回、重启后仍 3.0 ---
    for tag, stem, desc in (
        ('R4', 'g05r-back', '切到「网」Tab 再切回「图」Tab'),
        ('R5', 'g05r-restart', 'aa force-stop 重启后再进「图」Tab'),
    ):
        if exists(stem + '.json'):
            root = load(stem)
            v = show_scale(root)
            if red == tag:
                check(tag + ' 倍率非 3.0（RED 反转）',
                      v is not None and abs(v - 3.0) > 0.01, 'wrongly expect scale != 3.0')
            else:
                check(tag + ' ' + desc + '后仍 3.0',
                      v is not None and abs(v - 3.0) < 0.01,
                      'scale shown=%s' % v)
        else:
            pending(tag + ' ' + desc, stem + '.json', '未采集对应 dumpLayout')

    n_pass = sum(1 for _, s, _ in results if s == 'PASS')
    n_fail = sum(1 for _, s, _ in results if s == 'FAIL')
    n_pend = sum(1 for _, s, _ in results if s == 'PENDING')
    suffix = ('  RED_MODE=' + red) if red else ''
    print('\nSUMMARY total=%d passed=%d failed=%d pending=%d%s' %
          (len(results), n_pass, n_fail, n_pend, suffix))
    if n_fail:
        return 1
    if n_pend:
        return 2     # 未验：证据不齐，绝不冒充通过
    return 0


if __name__ == '__main__':
    sys.exit(main())
