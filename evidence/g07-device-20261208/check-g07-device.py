"""G07 真机判据（可证伪）。全部读一手 dumpLayout JSON / prefs 文件，结构化解析，不读源码。
每项判据 reverse 一个期望值即可拆红；恢复后 EXIT=0。
用法：python check-g07-device.py  （红对照：python check-g07-device.py --red <ID>）
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
results = []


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


def has(root, s):
    return s in texts(root)


def check(name, cond, detail):
    ok = bool(cond)
    results.append((name, ok))
    print(('PASS' if ok else 'FAIL') + '  ' + name + '  ' + detail)
    return ok


def main():
    red = sys.argv[sys.argv.index('--red') + 1] if '--red' in sys.argv else None

    # ---- G07-14 ----
    before = load('16-control-cun')
    after = load('16-after-attrib')
    attrib_link = any(a.get('type') == 'link' and 'OpenStreetMap contributors' in (a.get('text') or '')
                      for a in nodes(before))
    if red == 'G07-14':
        check('G07-14 点署名拉起浏览器（RED 反转）',
              'cn.bit101.next' in bundle_set(after), 'wrongly expect app still foreground')
    else:
        check('G07-14 署名是 link 节点且在地图页',
              attrib_link and any('map.html' in t for t in texts(before)), 'attrib link present on map page')
        check('G07-14 点署名拉起系统浏览器',
              'com.huawei.hmos.browser' in bundle_set(after) and 'cn.bit101.next' not in bundle_set(after),
              'browser bundle present, app gone')
        check('G07-14 浏览器打开 openstreetmap.org',
              any('openstreetmap.org' in t for t in texts(after)), 'url shown in browser dump')

    # ---- G07-04 提示只弹一次 ----
    located = load('31-after-locate')
    back = load('31-back-to-map')
    if red == 'G07-04':
        check('G07-04 切回后仍弹定位提示（RED 反转）',
              any('已定位到文萃楼I' in t for t in texts(back)), 'wrongly expect tip repeated')
    else:
        check('G07-04 触发后显示「已定位到文萃楼I」',
              any('map.html' in t for t in texts(located)) and any('已定位到文萃楼I' in t for t in texts(located)),
              'located tip shown')
        check('G07-04 切走再切回地图仍在', any('map.html' in t for t in texts(back)), 'map shown after switch back')
        check('G07-04 切回后不再弹定位提示（一次性 consume）',
              not any('已定位到文萃楼I' in t for t in texts(back))
              and any('已切换到' in t for t in texts(back)),
              'located tip NOT repeated')

    # ---- G07-06 外链策略 ----
    net = load('30-net-tab')
    if red == 'G07-06':
        check('G07-06 内部域被踢浏览器（RED 反转）',
              'com.huawei.hmos.browser' in bundle_set(net), 'wrongly expect browser')
    else:
        web_internal = any(a.get('type') == 'Web' and 'https://bit101.cn' in (a.get('text') or '')
                           for a in nodes(net))
        check('G07-06 内部域 bit101.cn 留 App 内',
              web_internal and 'cn.bit101.next' in bundle_set(net)
              and 'com.huawei.hmos.browser' not in bundle_set(net),
              'Web(bit101.cn) in app, no browser')
        check('G07-06 外部域交系统浏览器（复用 G07-14）',
              'com.huawei.hmos.browser' in bundle_set(after)
              and any('openstreetmap.org' in t for t in texts(after)),
              'external url handed to browser')

    # ---- G07-01 ----
    cs = load('20-classroom-settings')
    cs_nodes = nodes(cs)
    toggle_default = [a for a in cs_nodes if a.get('type') == 'Toggle']
    prefs_off = raw('bit101_prefs.after_g01off')
    if red == 'G07-01':
        check('G07-01 开关默认 false（RED 反转）',
              any(t.get('checked') == 'false' for t in toggle_default), 'wrongly expect default off')
    else:
        check('G07-01 设置页有开关 UI',
              has(cs, '隐藏当前不空闲的教室') and len(toggle_default) >= 1, 'toggle UI present')
        check('G07-01 开关默认开（true）',
              any(t.get('checked') == 'true' for t in toggle_default), 'default checked=true')
        check('G07-01 关闭后落盘（跨进程）',
              'key="classroom_hide_busy" value="false"' in prefs_off, 'prefs on-disk false')

    # ---- G07-02 ----
    if red == 'G07-02':
        check('G07-02 阈值默认 0（RED 反转）', has(cs, '0 分钟'), 'wrongly expect 0')
    else:
        check('G07-02 阈值 UI 初值 5 分钟',
              has(cs, '空闲时段阈值') and has(cs, '5 分钟'), 'threshold=5 min')

    # ---- G07-09 ----
    about = load('23-about')
    g09_off = load('24-g09-after-restart')
    g09_manual = load('25-g09-manual-click')
    prefs_g09 = raw('bit101_prefs.after_g09off')
    about_toggles = [a for a in nodes(about) if a.get('type') == 'Toggle']
    off_toggles = [a for a in nodes(g09_off) if a.get('type') == 'Toggle']
    if red == 'G07-09':
        check('G07-09 关闭后仍自动检查（RED 反转）',
              any('检查完成' in t for t in texts(g09_off)), 'wrongly expect auto-check')
    else:
        check('G07-09 开关默认开',
              has(about, '自动检查更新') and any(t.get('checked') == 'true' for t in about_toggles),
              'toggle default true')
        check('G07-09 默认开时自动检查',
              any('检查完成' in t for t in texts(about)), 'auto-check ran')
        check('G07-09 关闭落盘（跨进程）',
              'key="about_auto_check_update_v1" value="false"' in prefs_g09, 'prefs on-disk false')
        check('G07-09 重启后开关仍关',
              any(t.get('checked') == 'false' for t in off_toggles), 'toggle false after restart')
        check('G07-09 关闭后进关于页不发自动检查',
              not any('检查完成' in t for t in texts(g09_off)), 'no auto-check result')
        check('G07-09 手动按钮始终可用',
              has(g09_manual, '检查更新') and any('检查完成' in t for t in texts(g09_manual)),
              'manual works with toggle off')

    failed = sum(1 for _, ok in results if not ok)
    print('\nSUMMARY total=%d passed=%d failed=%d%s' %
          (len(results), len(results) - failed, failed, ('  RED_MODE=' + red) if red else ''))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
