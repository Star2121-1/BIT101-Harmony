# 构建尝试记录（2026-12-05）

| 次 | 命令要点 | 结果 | 归因 |
|---|---|---|---|
| 1 | `tail -40` 管道 + 后台 | 11 min 无新 HAP，输出被 tail 全吞，无法诊断 | 可观测性问题；TaskStop 终止 |
| 2 | 直接落盘，但**漏设 `DEVECO_SDK_HOME`** | `BUILD FAILED in 1m35s`：00303217 Configuration Error - Invalid value of DEVECO_SDK_HOME | 工具用法遗漏（本工程裸调 hvigorw 必须显式设该变量，见 README.md:226）；非源码缺陷 |
| 3（进行中） | 落盘 + `DEVECO_SDK_HOME=.../clt/command-line-tools/sdk` | 待填 | — |

非断言失败、非功能缺陷，如实记录，不掩盖。
