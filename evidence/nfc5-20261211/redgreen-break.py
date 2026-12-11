"""NFC5 拆红（可证伪性验证）—— 故意改坏一处，验证对应守卫真的会红。"""
import sys

BASE = 'entry/src/main/ets/'
GROUP = sys.argv[1]


def patch(path, old, new):
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if old not in s:
        raise SystemExit('ANCHOR NOT FOUND in ' + path)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s.replace(old, new, 1))


if GROUP == '1':
    # ① decideTap 顺序颠倒：把「我的卡」排到「贴纸」之前
    patch(BASE + 'corelogic/NfcTapLogic.ts',
          '  // \u2460 \u8d34\u7eb8\u4f18\u5148',
          """  // \u2460\u3010\u62c6\u7ea2\u3011\u6545\u610f\u628a\u300c\u6211\u7684\u5361\u300d\u6392\u5230\u300c\u8d34\u7eb8\u300d\u4e4b\u524d
  if (isMyCard(input.savedUid, input.tagUid)) {
    const toFirst: string = target(input.chosenTarget, input.loggedIn);
    if (toFirst === TAP_LOGIN_MARK) {
      return outcomeOf('login', TAP_LOGIN_MARK, '');
    }
    return outcomeOf('content', toFirst, labelOf(toFirst));
  }
  // \u2460 \u8d34\u7eb8\u4f18\u5148""")
elif GROUP == '2':
    # ② forgetCard 误删贴卡开关
    patch(BASE + 'data/SavedCardStore.ts',
          '  await Prefs.remove(KEY_SAVED_AT);\n}',
          "  await Prefs.remove(KEY_SAVED_AT);\n  await Prefs.remove('nfc_tap_enabled');\n}")
elif GROUP == '3':
    # ③ owner 三态退化为布尔
    patch(BASE + 'service/NfcService.ts',
          "  private static owner: NfcReaderOwner = 'none';",
          '  private static owner: boolean = false;')
elif GROUP == '4':
    # ④ 卡目录计数改回 11
    patch('tools/check-settings-split.mjs',
          'ok(SETTING_CARDS.length === 12,',
          'ok(SETTING_CARDS.length === 11,')
else:
    raise SystemExit('unknown group ' + GROUP)
