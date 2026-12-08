"""静态守卫拆红反证：故意改坏源码接线 → 守卫必须 EXIT=1；恢复 sha256 一致 → EXIT=0。
按字节读写（避免 CRLF/LF 转换污染），不改动真机逻辑。日志归档 red-green-static.log。
"""
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
CHECK = os.path.join(HERE, 'check-g07-static.mjs')


def sha(path):
    with open(path, 'rb') as f:
        return hashlib.sha256(f.read()).hexdigest()


def run_check():
    r = subprocess.run(['node', CHECK], cwd=ROOT, capture_output=True, text=True)
    return r.returncode, (r.stdout or '')


# (相对路径, 原串, 改成, 应触发的断言关键字)
MUTATIONS = [
    ('entry/src/main/ets/data/MapSettingsStore.ts',
     b"const KEY_MAP_SCALE: string = 'ui_map_scale';",
     b"const KEY_MAP_SCALE: string = 'ui_map_scale_BROKEN';",
     'key=ui_map_scale'),
    ('entry/src/main/ets/pages/MapPage.ets',
     b'this.loadScale();',
     b'this.loadScaleXX();',
     'aboutToAppear 读回'),
    ('entry/src/main/resources/rawfile/map.html',
     b'pointer-events: auto;',
     b'pointer-events: none;',
     '署名 pointer-events 可点'),
    ('entry/src/main/ets/data/UpdateSettings.ts',
     b'DEFAULT_AUTO_CHECK_UPDATE: boolean = true',
     b'DEFAULT_AUTO_CHECK_UPDATE: boolean = false',
     '默认开=true'),
    ('entry/src/main/ets/corelogic/ClassroomFree.ts',
     b'DEFAULT_FREE_MINUTES: number = 5',
     b'DEFAULT_FREE_MINUTES: number = 99',
     '阈值默认 5 分钟'),
]

log = []
rc, out = run_check()
log.append('BASELINE rc=%d' % rc)
if rc != 0:
    log.append('RESULT=FAILED (baseline not green)')
    print('\n'.join(log))
    sys.exit(1)

all_ok = True
for rel, old, new, keyword in MUTATIONS:
    path = os.path.join(ROOT, rel)
    before = sha(path)
    with open(path, 'rb') as f:
        content = f.read()
    if old not in content:
        log.append('SKIP %s (anchor not found)' % rel)
        all_ok = False
        continue
    mutated = content.replace(old, new, 1)
    try:
        with open(path, 'wb') as f:
            f.write(mutated)
        rc, out = run_check()
        red_ok = (rc == 1 and keyword in out)
        log.append('MUTATE %-55s rc=%d red_ok=%s keyword=%s' % (rel, rc, red_ok, keyword))
        if not red_ok:
            all_ok = False
    finally:
        with open(path, 'wb') as f:
            f.write(content)
    after = sha(path)
    restored = (after == before)
    log.append('RESTORE %-54s sha256_identical=%s' % (rel, restored))
    if not restored:
        all_ok = False

rc, out = run_check()
log.append('FINAL rc=%d' % rc)
if rc != 0:
    all_ok = False

text = '\n'.join(log) + '\nRESULT=' + ('RED_GREEN_OK' if all_ok else 'FAILED') + '\n'
print(text)
with open(os.path.join(HERE, 'red-green-static.log'), 'w', encoding='utf-8') as f:
    f.write(text)
sys.exit(0 if all_ok else 1)
