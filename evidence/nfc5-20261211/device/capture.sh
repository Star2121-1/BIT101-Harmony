#!/usr/bin/env bash
# 真机采集小工具：一次调用 = 一屏 layout + 一段 hilog 追加。
#
#   bash capture.sh seg1-quickread
#   → evidence/nfc5-20261211/device/layout-<name>.json
#   → evidence/nfc5-20261211/device/hilog-nfc5.log（追加，含时间戳分隔）
#
# 为什么单独写：hdc 不在 PATH、dumpLayout 走 /data/local/tmp 中转、
# hilog 要按 tag 过滤再追加 —— 手敲容易漏一步，导致证据缺口（缺证据= PENDING）。
set -u
# Git Bash 会把 /data/local/tmp/... 当成 Windows 本地路径改写（实测 recv 报 E:/WorkBuddy/...），
# 必须关掉 MSYS 的路径转换，否则 dumpLayout 中转文件永远收不下来。
export MSYS_NO_PATHCONV=1

HDC="F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/sdk/default/openharmony/toolchains/hdc.exe"
DIR="$(cd "$(dirname "$0")" && pwd)"
NAME="${1:-snapshot}"
STAMP="$(date '+%Y-%m-%d %H:%M:%S')"

"$HDC" shell "uitest dumpLayout -p /data/local/tmp/cap_${NAME}.json" >/dev/null 2>&1
cd "$DIR" || exit 1
"$HDC" file recv "/data/local/tmp/cap_${NAME}.json" "layout-${NAME}.json" 2>&1 | tail -1
"$HDC" shell "rm -f /data/local/tmp/cap_${NAME}.json" >/dev/null 2>&1

{
  echo ""
  echo "===== [$NAME] $STAMP ====="
  "$HDC" shell "hilog -x" 2>/dev/null | grep -E "A000CC/cn\.bit101\.next/BIT101" | sed -E 's/^[0-9-]+ [0-9:.]+ +[0-9]+ +[0-9]+ //'
} >> "$DIR/hilog-nfc5.log"

echo "captured: layout-${NAME}.json  (+ hilog 追加)"
ls -l "$DIR/layout-${NAME}.json" 2>/dev/null | awk '{print "  size:", $5}'
grep -c "NfcTapService\|NfcService reader" "$DIR/hilog-nfc5.log" 2>/dev/null | sed 's/^/  累计 Nfc 日志行: /'
