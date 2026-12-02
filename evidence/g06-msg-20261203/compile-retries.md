# 编译门重试记录（alpha.67 / G06 消息中心）

- 第 1 次（完成后改 MessagePage  poster 参数前的全量构建）：`assembleHap` BUILD SUCCESSFUL、EXIT=0、0 ERROR，33 tasks（24 executed / 9 up-to-date），2 min 37 s 553 ms。日志被后续重试覆盖，未单独归档。
- 第 2 次（PosterParams 改动后的增量构建，紧接全测）：`10311009 ArkTS: ERROR — Failed to execute es2abc`，`COMPILE RESULT:FAIL {ERROR:1}`，BUILD FAILED in 4 s 493 ms，BUILD_EXIT=127；无源码级错误行。
- 第 3 次（原样重试）：同样 `Failed to execute es2abc`，BUILD FAILED in 37 s 631 ms，BUILD_EXIT=127；无源码级错误行。
- 第 4 次（同命令加 `--stacktrace`）：**BUILD SUCCESSFUL in 1 min 22 s 72 ms，EXIT=0，0 ERROR**，33 tasks（17 executed / 16 up-to-date）；日志见同目录 `compile.log`。

入口方案变更后的最终源码态：
- 全测首轮：`test-netalert` 29/29 断言全过但 Node 退出 127（`Assertion failed: !(handle->flags & UV_HANDLE_CLOSING)`），其余套件全过；串行重跑 `111/111 套件 6037 断言 EXIT=0`。
- 编译首轮/次轮：同样瞬时 `10311009 Failed to execute es2abc`（EXIT=127、无源码错误行、源码未变）。
- 最终：`assembleHap` BUILD SUCCESSFUL、EXIT=0、0 ERROR，33 tasks（17 executed / 16 up-to-date，58 s 151 ms），日志 `compile.log`。

结论：es2abc 与 Node UV_HANDLE_CLOSING 均为增量构建/测试环境瞬时故障（非源码错误，源码在重试之间未变）；串行重试通过。失败日志被后续重试覆盖，未留原始文件，如实登记。
