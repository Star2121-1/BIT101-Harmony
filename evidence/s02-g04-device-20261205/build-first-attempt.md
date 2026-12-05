# 首次构建尝试异常记录（2026-12-05）

- 命令：`assembleHap --mode module -p product=default`，经 `tail -40` 管道 + run_in_background。
- 现象：跑 11 分钟无新 HAP（mtime 仍 2026-12-03），tail 缓冲吞掉全部进度，无法诊断卡点。
- 决策：TaskStop 终止，清理残留 hvigor worker（无残留），改为输出直接落盘重跑。
- 判定：**非断言失败、非源码错误**，属工具链/管道可观测性问题；不作为功能缺陷。
