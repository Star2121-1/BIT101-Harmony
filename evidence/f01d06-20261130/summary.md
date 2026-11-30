# F01-06 证据索引（2026-11-30）

| 项 | 结果 | 日志 |
|---|---|---|
| 新套件（含 isCommunityDigest 明文/大写/非 32 位/带盐串断言） | pass=56 EXIT=0 | `green-f01d06.log` |
| 全量单测 | 107/107 套件、5122 条断言 EXIT=0 | `green-full-suite.log` |
| 拆红 1：把明文密码传给 `CommunityDigestStore.save` | 红 EXIT=1（只保存成功那次的 digest）→ 恢复绿 | `red-plaintext-to-digest.log` |
| 拆红 2：`shouldFallbackToCredential` 恒 true（需验证码也回落） | 红 EXIT=1（需验证码绝不回落）→ 恢复绿 | `red-needuser-fallback.log` |
| 拆红 3：`isCommunityDigest` 恒 true（明文可通过） | 红 EXIT=1（大写十六进制拒绝）→ 恢复绿 | `red-iscommunitydigest.log` |
| 拆红 4：删掉 `CommunityDigestStore.save` 内的格式校验 | 红 EXIT=1（save 方法体内校验摘要格式）→ 恢复绿 | `red-digest-format-guard.log` |
| 拆红 5：从 `logoutAll` 删掉 `CommunityDigestStore.clear()` | 红 EXIT=1（logoutAll 方法体内清社区摘要）→ 恢复绿 | `red-logout-clear.log` |
| 编译门 `assembleHap`（受管 node + 仓库外 clt 工具链） | BUILD SUCCESSFUL、EXIT=0、0 ERROR | `compile.log` |

命令：

```bash
NODE_BIN=/c/Users/asus/.workbuddy/binaries/node/versions/22.23.4-6/node bash tools/run-tests.sh
NODE="F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/tool/node/node.exe"
DEVECO_SDK_HOME="F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/sdk" \
  "$NODE" "F:/Agent_Work/BIT-102/harmony/clt/command-line-tools/hvigor/bin/hvigorw.js" \
  --no-daemon assembleHap --mode module -p product=default -p module=entry@default buildMode=debug
```

⚠️ 真机未验（按用户要求留到最后集中验）：摘要命中后不读密钥库、登出/换账号清摘要、摘要失效回落提示。
