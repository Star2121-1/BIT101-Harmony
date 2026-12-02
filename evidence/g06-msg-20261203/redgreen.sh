#!/usr/bin/env bash
# G06 消息中心拆红-恢复脚本（入口方案变更版）：四组改坏 → 跑单测确认红 → 恢复 → 绿。
# 每组先校验 mutation applied，再校验恢复后 sha256 与备份一致，防假红/假绿。
# 第 4 组额外做「临时屏蔽 A3 后全绿」验证，证明红只来自 A3，B/C/D 未连带。
set -u
cd "$(dirname "$0")/../.." || exit 1
NODE_BIN="F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/tool/node/node.exe"
LOG="evidence/g06-msg-20261203/red-green.log"
FIX="tools/test-message-center.mjs"
: > "$LOG"

run_suite() {
  "$NODE_BIN" --experimental-transform-types "$FIX" 2>&1
}

sha() { sha256sum "$1" | cut -d' ' -f1; }

echo "=== G06 消息中心拆红-恢复（入口改指版）/ $(date '+%Y-%m-%d %H:%M:%S') ===" | tee -a "$LOG"
echo "基线："; run_suite | tail -1 | tee -a "$LOG"

# ── 组 1：求和漏 follow（Android 四类求和期望 10 → 7）──
F1="entry/src/main/ets/corelogic/MessageLogic.ts"
cp "$F1" /tmp/g06-m1.bak
B1=$(sha /tmp/g06-m1.bak)
python -c "
import io
p='$F1'; s=io.open(p,encoding='utf-8').read()
old='countOf(follow as Object) + '
assert s.count(old)==1, 'mutation anchor not unique/found'
io.open(p,'w',encoding='utf-8').write(s.replace(old,'0 * countOf(follow as Object) + '))
"
grep -q '0 \* countOf(follow as Object)' "$F1"; A1=$?
echo -e "\n[组1] 求和改三类漏 follow / mutation_applied=$([ $A1 -eq 0 ] && echo YES || echo NO)" | tee -a "$LOG"
run_suite > /tmp/g06-m1.red 2>&1; R1=$?
grep -E 'AssertionError|⇒ 10' /tmp/g06-m1.red | head -3 | tee -a "$LOG"
echo "RED_EXIT=$R1（期望非 0）" | tee -a "$LOG"
cp /tmp/g06-m1.bak "$F1"; C1=$(sha "$F1")
echo "RESTORED=$([ "$B1" = "$C1" ] && echo YES || echo NO) sha256_before=$B1 sha256_after=$C1" | tee -a "$LOG"
run_suite | tail -1 | tee -a "$LOG"; echo "GREEN_EXIT=${PIPESTATUS[0]}" | tee -a "$LOG"

# ── 组 2：服务注入写请求 /messages/system ──
F2="entry/src/main/ets/service/MessageService.ts"
cp "$F2" /tmp/g06-m2.bak
B2=$(sha /tmp/g06-m2.bak)
printf '\n// QA MUTATION: POST /messages/system\n' >> "$F2"
grep -q 'QA MUTATION: POST /messages/system' "$F2"; A2=$?
echo -e "\n[组2] 注入 POST /messages/system / mutation_applied=$([ $A2 -eq 0 ] && echo YES || echo NO)" | tee -a "$LOG"
run_suite > /tmp/g06-m2.red 2>&1; R2=$?
grep -E 'AssertionError|禁 /messages/system|禁任何写请求' /tmp/g06-m2.red | head -3 | tee -a "$LOG"
echo "RED_EXIT=$R2（期望非 0）" | tee -a "$LOG"
cp /tmp/g06-m2.bak "$F2"; C2=$(sha "$F2")
echo "RESTORED=$([ "$B2" = "$C2" ] && echo YES || echo NO) sha256_before=$B2 sha256_after=$C2" | tee -a "$LOG"
run_suite | tail -1 | tee -a "$LOG"; echo "GREEN_EXIT=${PIPESTATUS[0]}" | tee -a "$LOG"

# ── 组 3：body「通知」入口改指 MessagePage（B2/B3 应红）──
F3="entry/src/main/ets/pages/MePage.ets"
cp "$F3" /tmp/g06-m3.bak
B3=$(sha /tmp/g06-m3.bak)
python -c "
import io
p='$F3'; s=io.open(p,encoding='utf-8').read()
old=\"router.pushUrl({ url: 'pages/NotifyListPage' })\"
assert s.count(old)==1, 'notify entry anchor not unique/found'
io.open(p,'w',encoding='utf-8').write(s.replace(old,\"router.pushUrl({ url: 'pages/MessagePage' })\"))
"
grep -q "router.pushUrl({ url: 'pages/MessagePage' })" "$F3"; A3=$?
echo -e "\n[组3] body 通知入口改指 MessagePage / mutation_applied=$([ $A3 -eq 0 ] && echo YES || echo NO)" | tee -a "$LOG"
run_suite > /tmp/g06-m3.red 2>&1; R3=$?
grep -E 'AssertionError|B2|B3' /tmp/g06-m3.red | head -4 | tee -a "$LOG"
echo "RED_EXIT=$R3（期望非 0）" | tee -a "$LOG"
cp /tmp/g06-m3.bak "$F3"; C3=$(sha "$F3")
echo "RESTORED=$([ "$B3" = "$C3" ] && echo YES || echo NO) sha256_before=$B3 sha256_after=$C3" | tee -a "$LOG"
run_suite | tail -1 | tee -a "$LOG"; echo "GREEN_EXIT=${PIPESTATUS[0]}" | tee -a "$LOG"

# ── 组 4：顶栏「消息」图标 pushUrl 改回 NotifyListPage（应仅 A3 红）──
cp "$F3" /tmp/g06-m4.bak
B4=$(sha /tmp/g06-m4.bak)
python -c "
import io
p='$F3'; s=io.open(p,encoding='utf-8').read()
old=\"router.pushUrl({ url: 'pages/MessagePage' })\"
assert s.count(old)==1, 'bell entry anchor not unique/found'
io.open(p,'w',encoding='utf-8').write(s.replace(old,\"router.pushUrl({ url: 'pages/NotifyListPage' })\"))
"
grep -q "router.pushUrl({ url: 'pages/NotifyListPage' })" "$F3"; A4=$?
echo -e "\n[组4] 顶栏消息图标改回 NotifyListPage / mutation_applied=$([ $A4 -eq 0 ] && echo YES || echo NO)" | tee -a "$LOG"
run_suite > /tmp/g06-m4.red 2>&1; R4=$?
grep -E 'AssertionError|A3' /tmp/g06-m4.red | head -4 | tee -a "$LOG"
echo "RED_EXIT=$R4（期望非 0，首条失败须为 A3）" | tee -a "$LOG"

# 验证 B/C/D 未连带：临时屏蔽 A3 两条断言后再跑，应全绿
cp "$FIX" /tmp/g06-test.bak
BT=$(sha /tmp/g06-test.bak)
python -c "
import io
p='$FIX'; s=io.open(p,encoding='utf-8').read()
a=\"  eq(msgTarget, 'pages/MessagePage', 'A3 消息图标 pushUrl → MessagePage');\"
b=\"  ok(!bellBlock.includes('pages/NotifyListPage'), 'A3 消息图标块不含 NotifyListPage');\"
assert s.count(a)==1 and s.count(b)==1, 'A3 lines anchor not unique/found'
s=s.replace(a,'  // QA MUTATION: A3 eq skipped').replace(b,'  // QA MUTATION: A3 ok skipped')
io.open(p,'w',encoding='utf-8').write(s)
"
run_suite > /tmp/g06-m4.noa3 2>&1; S4=$?
grep -E 'ALL PASS|FAILED|AssertionError' /tmp/g06-m4.noa3 | tail -2 | tee -a "$LOG"
echo "A3_SKIPPED_EXIT=$S4（期望 0：证明仅 A3 检出该 mutation，B/C/D 仍绿）" | tee -a "$LOG"
cp /tmp/g06-test.bak "$FIX"; CT=$(sha "$FIX")
echo "TEST_RESTORED=$([ "$BT" = "$CT" ] && echo YES || echo NO) sha256_before=$BT sha256_after=$CT" | tee -a "$LOG"

cp /tmp/g06-m4.bak "$F3"; C4=$(sha "$F3")
echo "RESTORED=$([ "$B4" = "$C4" ] && echo YES || echo NO) sha256_before=$B4 sha256_after=$C4" | tee -a "$LOG"
run_suite | tail -1 | tee -a "$LOG"; echo "GREEN_EXIT=${PIPESTATUS[0]}" | tee -a "$LOG"

echo -e "\n汇总：红退出码 m1=$R1 m2=$R2 m3=$R3 m4=$R4（均期望 1）；mutation_applied=$A1/$A2/$A3/$A4（0 为已应用）；A3_SKIPPED_EXIT=$S4（期望 0）" | tee -a "$LOG"
echo "残留 QA MUTATION 检查："; grep -rn 'QA MUTATION' entry/src/main/ets/ tools/ || echo '无残留' | tee -a "$LOG"
