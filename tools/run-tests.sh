#!/usr/bin/env bash
# 跑全部离线单测。不需要 HarmonyOS SDK，不需要设备，纯 Node。
#
#   bash tools/run-tests.sh
#
# 断言条数由脚本自己统计（不手抄）：
#   - 套件在末行报告 `pass=N` 时取 N
#   - 否则数 `^PASS` 行
# 两个来源都只是「这个套件声明自己跑了几条」，真正的判据是退出码。

set -u
cd "$(dirname "$0")/.." || exit 1

NODE_BIN="${NODE_BIN:-node}"
if ! command -v "$NODE_BIN" >/dev/null 2>&1; then
  echo "找不到 node。需要 Node 22.7+（支持 --experimental-transform-types）" >&2
  echo "可用 NODE_BIN=/path/to/node bash tools/run-tests.sh 指定" >&2
  exit 1
fi

node_ver="$("$NODE_BIN" --version 2>/dev/null)"
# Node 22.7 起才有 --experimental-transform-types（strip-types 不支持 enum 等需代码生成的语法）
major="$(echo "$node_ver" | sed -E 's/^v([0-9]+).*/\1/')"
minor="$(echo "$node_ver" | sed -E 's/^v[0-9]+\.([0-9]+).*/\1/')"
if [ "${major:-0}" -lt 22 ] || { [ "${major:-0}" -eq 22 ] && [ "${minor:-0}" -lt 7 ]; }; then
  echo "Node 版本过低：$node_ver（需要 22.7+ 才支持 --experimental-transform-types）" >&2
  exit 1
fi

suites="test-splash test-uiconventions test-termstore test-gridcontrast test-pairstyle test-shell test-parser test-teaching test-edges test-shuttle test-colors test-gridtokens test-gridcomponents test-scheduletint test-campusgrouping test-classroomfree test-timetable test-eclass test-ddl test-libborrow test-routes test-card test-net test-overlay test-netalert test-notify test-schedule test-settings test-score test-seat test-seatapi test-seatmap test-seatreserve test-seatviolation test-seatreservation test-seatmonitor test-seminar test-seatview test-widget test-enums test-scoreflow test-scorestore test-widgetrefresh test-version test-weblinks test-ddlsource test-search test-weektext test-campusdir test-scoresummary test-notifygroup test-cacheindex test-weeknav test-quiethours test-a11ytext test-ddlsort test-notifystatus test-redact test-lifecycle test-appforeground test-instantalerts test-notifyread test-sso test-nfc test-cardprobe test-cardid test-proberunner test-nfcwire test-authgate test-deepscan test-classic test-logout test-updatecheck test-campuscenter test-autorelogin test-seattree test-communityauth test-community test-communityuser test-scheduledisplay test-seat500a test-seatauthgate test-login302 test-casjar test-seatloop test-seatsegment test-seatform test-communitywrite test-seat500rc test-maptile test-seatmappage test-seatlist test-seatsideeffect test-seatautorelogin test-coursefamily test-scoregpa test-savedcard test-messagedeelink test-mapparity test-widgetparity test-sessionparity test-seatsms test-p1batch test-p1batch2 test-p1batch3 test-nfcdump test-f01d06 test-f01d04 test-settings-split test-s06-shade test-message-center test-nfctap test-ndefshortcut test-nfctapwire test-visibledays test-currenttimeline test-examblocks test-s05grid test-s05exam test-propbind"
# 这个套件的 import 链会摸到 @kit.*（SeatTaskStore → Prefs），要靠 node-loader 重映射到 kit-stub。
# 不加 loader 时它以 ERR_INVALID_MODULE_SPECIFIER 直接崩，所以必须显式区分，别混在一起跑。
loader_suites=" test-appforeground "
total=0
passed=0
failed_suites=""

for s in $suites; do
  printf '\n──────── %s ────────\n' "$s"
  if [ "${loader_suites#* $s }" != "$loader_suites" ]; then
    out="$("$NODE_BIN" --experimental-transform-types --experimental-loader ./tools/node-loader.mjs "tools/$s.mjs" 2>&1)"
  else
    out="$("$NODE_BIN" --experimental-transform-types "tools/$s.mjs" 2>&1)"
  fi
  code=$?
  printf '%s\n' "$out"

  # 断言条数：优先取套件自报的 pass=N，否则数 PASS 行
  n="$(printf '%s\n' "$out" | grep -oE 'pass=[0-9]+' | tail -1 | cut -d= -f2)"
  if [ -z "$n" ]; then
    n="$(printf '%s\n' "$out" | grep -c '^PASS')"
  fi

  if [ "$code" -eq 0 ]; then
    passed=$((passed + 1))
    total=$((total + n))
    printf '→ 通过（%s 条）\n' "$n"
  else
    failed_suites="$failed_suites $s"
    printf '→ 失败（退出码 %s）\n' "$code"
  fi
done

printf '\n════════════════════════════════════\n'
if [ -n "$failed_suites" ]; then
  printf '失败套件:%s\n' "$failed_suites"
  printf '通过 %s/%s 套件，累计 %s 条断言\n' "$passed" "$(echo $suites | wc -w | tr -d ' ')" "$total"
  exit 1
fi
printf 'ALL PASS  通过 %s/%s 套件，累计 %s 条断言\n' \
  "$passed" "$(echo $suites | wc -w | tr -d ' ')" "$total"
