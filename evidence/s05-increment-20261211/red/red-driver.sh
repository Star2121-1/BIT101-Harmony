#!/usr/bin/env bash
# S05 拆红自证驱动（4 组）。
#
# 每组：记录 sha256 → 改坏一处 → 跑指定套件（**必须非零退出**）→ 原样恢复 →
#       sha256 必须与改坏前**逐字节一致** → 再跑一遍（必须零退出）。
#
# 用法：bash evidence/s05-increment-20261211/red/red-driver.sh
set -u
cd "$(dirname "$0")/../../.." || exit 1
RED="evidence/s05-increment-20261211/red"
NODE_BIN="${NODE_BIN:-node}"
PAGE="entry/src/main/ets/pages/SchedulePage.ets"
VIS="entry/src/main/ets/corelogic/VisibleDays.ts"
TMP="$(mktemp -d)"
mkdir -p "$RED"
FAILED=0

sha() { sha256sum "$1" | cut -d' ' -f1; }

# run_suite <suite> <log>  ⇒ 返回 node 退出码
run_suite() {
  "$NODE_BIN" --experimental-transform-types "tools/$1.mjs" >"$2" 2>&1
  echo $?
}

# case <编号> <标题> <目标文件> <python 补丁表达式> <期望红的套件…>
do_case() {
  local id="$1"; local title="$2"; local target="$3"; local patch="$4"; shift 4
  local suites="$*"
  echo ""
  echo "════════ 拆红 $id：$title ════════"
  local before; before="$(sha "$target")"
  cp "$target" "$TMP/$(basename "$target")"
  python - "$target" "$patch" <<'PY'
import io, sys
path, patch = sys.argv[1], sys.argv[2]
s = io.open(path, encoding='utf-8').read()
sep = '>>>'
old, new = patch.split(sep, 1)
assert old in s, 'PATCH ANCHOR NOT FOUND: ' + old[:60]
io.open(path, 'w', encoding='utf-8', newline='\n').write(s.replace(old, new, 1))
PY
  local log="$RED/$id.log"
  : >"$log"
  local any_green=0
  for s in $suites; do
    local code; code="$(run_suite "$s" "$TMP/$s.red.out")"
    {
      echo "──── suite: $s（期望：红）退出码=$code ────"
      cat "$TMP/$s.red.out"
    } >>"$log"
    if [ "$code" -eq 0 ]; then
      echo "  ✗ $s 本应变红却通过了！"
      any_green=1
    else
      echo "  ✓ $s 变红（退出码 $code）"
    fi
  done
  # 恢复 + 字节级校验
  cp "$TMP/$(basename "$target")" "$target"
  local after; after="$(sha "$target")"
  if [ "$before" = "$after" ]; then
    echo "  ✓ 恢复后 sha256 一致：$after"
  else
    echo "  ✗ 恢复后 sha256 不一致！before=$before after=$after"
    FAILED=1
  fi
  # 恢复后必须全绿
  for s in $suites; do
    local code2; code2="$(run_suite "$s" "$TMP/$s.green.out")"
    {
      echo "──── 恢复后 suite: $s（期望：绿）退出码=$code2 ────"
      cat "$TMP/$s.green.out"
    } >>"$log"
    if [ "$code2" -eq 0 ]; then
      echo "  ✓ 恢复后 $s 绿"
    else
      echo "  ✗ 恢复后 $s 仍红！"
      FAILED=1
    fi
  done
  if [ "$any_green" -ne 0 ]; then FAILED=1; fi
}

# ① 把 visibleDaysOf 的 dow 改成按渲染索引（i+1）⇒ 整体错位一天
do_case "1-dow-by-index" "visibleDaysOf 用索引当 dow" "$VIS" \
'    out.push({ label: DAY_LABEL[dow - 1], dow: dow, forced: isForced });>>>    out.push({ label: DAY_LABEL[out.length], dow: out.length + 1, forced: isForced });' \
  test-visibledays test-s05grid

# ② 注释掉 isToday() 里的「高亮今日」开关闸门
do_case "2-highlight-gate-off" "注释掉 isToday() 的开关闸门" "$PAGE" \
"    return this.displayFlags.showHighlightToday && dayIndex === this.todayDow && this.isCurrentWeek();>>>    // return this.displayFlags.showHighlightToday \&\& dayIndex === this.todayDow \&\& this.isCurrentWeek();" \
  test-s05grid test-scheduledisplay

# ③ 时间线覆盖层去掉 hitTestBehavior(None)（真机会吞掉整块网格的点击）
do_case "3-timeline-no-hittest" "时间线覆盖层去掉 hitTestBehavior(None)" "$PAGE" \
'            .width('"'"'100%'"'"').height(CELL_H * TOTAL_SECTIONS)
            .hitTestBehavior(HitTestMode.None)>>>            .width('"'"'100%'"'"').height(CELL_H * TOTAL_SECTIONS)' \
  test-s05grid

# ④ 课表页写一句 ExamCache.save（把考试列表交给「显示开关」摆布 = 用户丢数据）
do_case "4-examcache-save" "课表页出现 ExamCache.save" "$PAGE" \
'      const cached: CachedExams | null = await ExamCache.load(this.term);>>>      await ExamCache.save(this.term, []); // 拆红用：d-5 违规
      const cached: CachedExams | null = await ExamCache.load(this.term);' \
  test-s05exam test-examblocks

echo ""
echo "════════════════════════════════════"
if [ "$FAILED" -ne 0 ]; then
  echo "拆红自证失败（见上）"
  exit 1
fi
echo "拆红自证 4/4 全部成立：每组改坏必红、恢复必绿、sha256 逐字节一致"
