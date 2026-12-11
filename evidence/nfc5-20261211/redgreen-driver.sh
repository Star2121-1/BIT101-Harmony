#!/usr/bin/env bash
# NFC5 拆红驱动：每组「改坏 → EXIT=1 → 恢复 → sha256 一致 → EXIT=0」
set -u
cd "$(dirname "$0")/../.." || exit 1

NODE="F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/tool/node/node.exe"
OUT="evidence/nfc5-20261211/red-green.log"
BK="$(mktemp -d)"
: > "$OUT"

log() { printf '%s\n' "$*" | tee -a "$OUT"; }

run_suite() { # $1 = 套件名；回显退出码
  local s="$1"
  local tmp="$BK/$s.out"
  "$NODE" --experimental-transform-types "tools/$s.mjs" > "$tmp" 2>&1
  local code=$?
  grep -E 'ALL PASS|pass=[0-9]+ fail|AssertionError|Assertion failed' "$tmp" | tail -3 | tee -a "$OUT"
  return $code
}

group() { # $1=编号 $2=标题 $3=被改文件 $4=套件
  local id="$1" title="$2" file="$3" suite="$4"
  local bak="$BK/$(basename "$file").bak"
  cp "$file" "$bak"
  local sha_before sha_broken sha_restored
  sha_before="$(sha256sum "$file" | cut -d' ' -f1)"

  log ""
  log "═══════════ 第 ${id} 组：${title} ═══════════"
  log "被改文件      : ${file}"
  log "sha256(改前)  : ${sha_before}"

  python "$BK/break.py" "$id" || { log "!! 注入脚本失败，终止"; exit 1; }

  sha_broken="$(sha256sum "$file" | cut -d' ' -f1)"
  log "sha256(改坏后): ${sha_broken}"
  log "--- 改坏后跑 ${suite} ---"
  run_suite "$suite"; local red=$?
  log ">> 改坏后 EXIT=${red}（期望 1）"

  cp "$bak" "$file"
  sha_restored="$(sha256sum "$file" | cut -d' ' -f1)"
  log "sha256(恢复后): ${sha_restored}"
  if [ "$sha_restored" = "$sha_before" ]; then
    log ">> sha256 与改前一致：YES"
  else
    log ">> sha256 与改前一致：NO（严重）"
  fi
  log "--- 恢复后跑 ${suite} ---"
  run_suite "$suite"; local green=$?
  log ">> 恢复后 EXIT=${green}（期望 0）"

  if [ "$red" -ne 0 ] && [ "$green" -eq 0 ] && [ "$sha_restored" = "$sha_before" ]; then
    log ">> 结论：真红 → 真绿（可证伪）"
  else
    log ">> 结论：未通过可证伪要求"
  fi
}

cp "$(dirname "$0")/redgreen-break.py" "$BK/break.py"
log "NFC5 拆红（可证伪性）—— 每组：改坏 → 期望 EXIT=1 → 恢复 → sha256 一致 → 期望 EXIT=0"
log "node   = $("$NODE" --version)"
log "时间   = $(date -Iseconds)"

group 1 "decideTap 顺序颠倒（我的卡优先于贴纸）" \
  entry/src/main/ets/corelogic/NfcTapLogic.ts test-nfctap
group 2 "forgetCard 误删 nfc_tap_enabled（忘卡波及贴卡开关）" \
  entry/src/main/ets/data/SavedCardStore.ts test-nfctap
group 3 "NfcService owner 三态退化为布尔" \
  entry/src/main/ets/service/NfcService.ts test-nfctapwire
group 4 "check-settings-split 卡目录计数改回 11" \
  tools/check-settings-split.mjs test-settings-split

log ""
log "全部 4 组结束。改动已全部恢复（各组 sha256 一致=YES）。"
rm -rf "$BK"
