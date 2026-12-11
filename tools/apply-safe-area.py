#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""给 main_pages.json 里除 Index 外的 @Entry 页面统一接入安全区。

做四件事（每页）：
  1) import 里补 STORAGE_TOP_INSET / STORAGE_BOTTOM_INSET
  2) struct 内补两个 @StorageLink 成员
  3) struct 内补 private safePadding() 方法（双模式页带 isEmbedded 门控）
  4) build() 根节点属性链末尾补 .padding(this.safePadding()) + .expandSafeArea(...)

用法：python tools/apply-safe-area.py [--dry]
"""
import io
import json
import pathlib
import re
import sys

ROOT = pathlib.Path('entry/src/main/ets')
MAIN_PAGES = pathlib.Path('entry/src/main/resources/base/profile/main_pages.json')

# 双模式页：既被 Index 内嵌、又能 router.pushUrl 独立打开
DUAL = {
    'pages/SchedulePage', 'pages/ClassroomPage', 'pages/ShuttlePage', 'pages/DdlPage',
    'pages/EclassActivityPage', 'pages/MePage', 'pages/SeatPage', 'pages/CommunityPage',
}

IMPORT_LINE = "import { STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET } from '../data/ThemeStore.ts';"

MEMBERS = """  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
"""

SAFE_PADDING_SINGLE = """  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    return { top: this.topInset, bottom: this.bottomInset };
  }
"""

SAFE_PADDING_DUAL = """  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    // 内嵌在 Index 里时外壳已避让，这里必须为 0，否则被压两次。
    if (this.isEmbedded) {
      return { top: 0, bottom: 0 };
    }
    return { top: this.topInset, bottom: this.bottomInset };
  }
"""

ROOT_ATTRS = """    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])"""


def find_build_close(lines, start):
    """从 start 行（build() {）起做括号匹配，返回 build 结束 '}' 的行下标。

    跳过字符串与注释，避免把 '‹ 返回' 这类文本里的符号算进去。
    """
    depth = 0
    started = False
    in_str = None
    in_line_comment = False
    in_block_comment = False
    for i in range(start, len(lines)):
        line = lines[i]
        j = 0
        in_line_comment = False
        while j < len(line):
            ch = line[j]
            nxt = line[j + 1] if j + 1 < len(line) else ''
            if in_block_comment:
                if ch == '*' and nxt == '/':
                    in_block_comment = False
                    j += 2
                    continue
                j += 1
                continue
            if in_line_comment:
                j += 1
                continue
            if in_str:
                if ch == '\\':
                    j += 2
                    continue
                if ch == in_str:
                    in_str = None
                j += 1
                continue
            if ch == '/' and nxt == '/':
                in_line_comment = True
                j += 2
                continue
            if ch == '/' and nxt == '*':
                in_block_comment = True
                j += 2
                continue
            if ch in ('"', "'", '`'):
                in_str = ch
                j += 1
                continue
            if ch == '{':
                depth += 1
                started = True
            elif ch == '}':
                depth -= 1
                if started and depth == 0:
                    return i
            j += 1
    return -1


def process(rel, dry):
    path = ROOT / (rel + '.ets')
    if not path.exists():
        return 'MISSING', None
    text = path.read_text(encoding='utf-8')
    if 'STORAGE_TOP_INSET' in text:
        return 'SKIP(已有)', None
    lines = text.split('\n')

    # ── 1) import ──
    # 单行 import：`import { a } from 'x';`
    # 多行 import：`import {` 换行若干行后 `} from 'x';` —— 只看开头会插进语句中间。
    imp_idx = None
    for i, l in enumerate(lines):
        if l.startswith('import ') and 'ThemeStore' in l and l.rstrip().endswith(';'):
            imp_idx = i
            break
    if imp_idx is not None:
        l = lines[imp_idx]
        m = re.match(r"^import \{([^}]*)\} from '([^']*)';$", l)
        if m:
            names = [n.strip() for n in m.group(1).split(',') if n.strip()]
            names += ['STORAGE_TOP_INSET', 'STORAGE_BOTTOM_INSET']
            lines[imp_idx] = "import { " + ', '.join(names) + " } from '" + m.group(2) + "';"
        else:
            lines.insert(imp_idx + 1, IMPORT_LINE)
    else:
        # 最后一个完整 import 语句的结束行（以 from '...'; 结尾，覆盖多行 import）
        last_imp = -1
        for i, l in enumerate(lines):
            if re.match(r"^\}?\s*from '[^']*';\s*$", l) or (
                    l.startswith('import ') and l.rstrip().endswith(';')):
                last_imp = i
        if last_imp < 0:
            return 'NO_IMPORT_ANCHOR', None
        lines.insert(last_imp + 1, IMPORT_LINE)

    # ── 2) build() 定位：必须取 @Entry 所在 struct 的 build() ──
    # 文件里可能有多个 struct（子组件在前），取第一个 build() 会改错对象。
    entry_idx = next((i for i, l in enumerate(lines) if l.strip() == '@Entry'), None)
    if entry_idx is None:
        return 'NO_ENTRY', None
    build_idx = next(
        (i for i in range(entry_idx, len(lines)) if re.match(r'^\s*build\(\)\s*\{', lines[i])),
        None)
    if build_idx is None:
        return 'NO_BUILD', None
    close_idx = find_build_close(lines, build_idx)
    if close_idx < 0:
        return 'NO_CLOSE', None

    # ── 3) 成员 + 方法插在 build() 之前 ──
    dual = rel in DUAL
    if dual and 'isEmbedded' not in text:
        members = MEMBERS + "  /** 是否被 Index 内嵌（内嵌时安全区由外壳负责）。 */\n  isEmbedded: boolean = false;\n"
    else:
        members = MEMBERS
    block = members + '\n' + (SAFE_PADDING_DUAL if dual else SAFE_PADDING_SINGLE) + '\n'
    lines[build_idx:build_idx] = block.split('\n')
    # build_idx 之后整体下移，重新定位 close
    shift = len(block.split('\n'))
    close_idx += shift

    # ── 4) 根节点属性 ──
    # 属性链末行偶尔带分号（如 `.margin({...});`），直接在它后面接 `.padding()` 会语法错误。
    prev = lines[close_idx - 1].rstrip()
    if prev.endswith(';') and not prev.endswith('};') and ')' in prev:
        lines[close_idx - 1] = prev[:-1]
    lines[close_idx:close_idx] = ROOT_ATTRS.split('\n')

    if dry:
        return 'DRY', '\n'.join(lines)
    path.write_text('\n'.join(lines), encoding='utf-8', newline='')
    return 'OK' + ('(dual)' if dual else ''), None


def main():
    dry = '--dry' in sys.argv
    srcs = json.loads(MAIN_PAGES.read_text(encoding='utf-8'))['src']
    counts = {}
    for s in srcs:
        if s == 'pages/Index':
            continue
        status, _ = process(s, dry)
        counts[status] = counts.get(status, 0) + 1
        if status not in ('OK', 'OK(dual)', 'SKIP(已有)', 'DRY'):
            print('  !!', s, status)
    print('统计:', counts)
    if dry:
        print('（--dry：未写盘）')


if __name__ == '__main__':
    main()
