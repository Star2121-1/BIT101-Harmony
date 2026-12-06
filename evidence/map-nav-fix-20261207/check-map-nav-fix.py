"""alpha.70「在地图查看」连续两次自动跳转判据（可证伪）。

输入全部来自真机 uitest dumpLayout，不读 App 源码。
关键判据 A3/A4：修复前 alpha.69 同设备同操作必失败（旧证据做红对照），
修复后连续两次点击都必须自动进入 map.html 并显示定位提示。
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OLD = os.path.join(HERE, '..', 'fab-detail-fix', '17-y2085.xml')


def texts(path):
    with open(path, encoding='utf-8-sig') as f:
        d = json.load(f)
    out = []

    def walk(n):
        a = n.get('attributes', {}) or {}
        t = a.get('text') or ''
        if t:
            out.append(t)
        for c in n.get('children', []) or []:
            walk(c)

    walk(d)
    return out


def has_map(ts):
    return any('map.html' in t for t in ts)


def has_located(ts):
    return any('已定位到文萃楼I' in t for t in ts)


def check(name, cond, detail):
    print(('PASS' if cond else 'FAIL') + '  ' + name + '  ' + detail)
    return bool(cond)


def main():
    results = []
    first = texts(os.path.join(HERE, '01-first-click.json'))
    back = texts(os.path.join(HERE, '02-back-schedule.json'))
    second_detail = texts(os.path.join(HERE, '03-second-detail.json'))
    second = texts(os.path.join(HERE, '04-second-click.json'))

    results.append(check('A1 第一次点击自动切到地图', has_map(first),
                         'map.html=' + str(has_map(first))))
    results.append(check('A2 第一次显示定位提示', has_located(first),
                         '已定位到文萃楼I=' + str(has_located(first))))
    results.append(check('A3 回到课表', not has_map(back) and any(t == '课表' for t in back),
                         'map.html=' + str(has_map(back))))
    results.append(check('A4 第二次详情可见入口', any('在地图查看' in t for t in second_detail),
                         'entry=' + str(any('在地图查看' in t for t in second_detail))))
    results.append(check('A5 第二次点击仍自动切地图（修复核心）', has_map(second),
                         'map.html=' + str(has_map(second))))
    results.append(check('A6 第二次仍显示定位提示', has_located(second),
                         '已定位到文萃楼I=' + str(has_located(second))))

    # 红对照：修复前 alpha.69 同坐标点击后仍在详情、没进地图 ⇒ 判据能区分真假
    if os.path.exists(OLD):
        old = texts(OLD)
        results.append(check('R1 旧包点击后未进地图（判据可证伪）', not has_map(old),
                             'alpha.69 map.html=' + str(has_map(old))))

    failed = results.count(False)
    print('SUMMARY total=%d passed=%d failed=%d' % (len(results), len(results) - failed, failed))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
