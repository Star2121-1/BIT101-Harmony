# 推送与「已付学费」用法 README

> 这份 README 讲两件事：**本仓库怎么推送（含代理 502 怎么判、怎么绕）**，以及 **`ROADMAP.md` §7「已付学费」怎么读、怎么加**。
> 具体的 2026-12-15 推送经过与证据见 [`push-20261215.md`](push-20261215.md)。

---

## 一、这个推送是什么

- **事件**：2026-12-15 把本地积压的 6 个提交（`da16a00..2260d43`，183 文件 +11111/−355：脱敏、alpha.73 S05、alpha.74 安全区、alpha.75 旋转折叠避让、ROADMAP 回写）推到 `origin/main`；随后又推了复盘文档 2 个提交（`6c6adb3`、`64a6d27`）。
- **卡点**：普通 `git push` 报 `CONNECT tunnel failed, response 502`；去代理直连报 `Could not connect to github.com:443`；最后用**显式本地代理**一次通过。
- **结论**：不是权限/仓库问题，是本地代理到 `github.com:443` 的 CONNECT 隧道瞬时不可用。**另一条硬教训：代理端口随会话变化（64691 → 50142），禁止写死端口。**
- **完整记录**（现象表、7 步排查、环境快照、复核方式）→ [`push-20261215.md`](push-20261215.md)。

---

## 二、本仓库怎么推送

### 2.1 推送前（缺一不可）

```bash
cd /f/Agent_Work/BIT-102/harmony/BIT101-harmony
git status --short | head -20     # 看清改动，数条数
git log --oneline -3               # 确认要推哪些提交
```

- **禁 `git add -A`**：显式列路径再 `git add`（证据目录里被 `.gitignore` 的日志如 `build-*.log` 需要时用 `git add -f`，先 `git check-ignore -v` 确认）。
- **公开仓库纪律**：推送前扫一遍敏感信息（真实姓名/学号/卡号/UID/token 不进仓库）。
- 不 force push、不改写历史。

### 2.2 推送

```bash
# 首选：普通推送
git push origin HEAD:refs/heads/main
```

**如果报 502 / 代理不通，改用显式代理（端口从环境变量取，绝不写死）**：

```bash
P="${HTTPS_PROXY:-$HTTP_PROXY}"
echo "proxy=$P"                    # 先看清当前端口（每次会话可能不同）
git -c http.proxy="$P" -c https.proxy="$P" push origin HEAD:refs/heads/main
```

### 2.3 推送后必须复核（别只看退出码）

```bash
git status -sb | head -1           # 应显示 "## main...origin/main"，不能有 [ahead N]
git ls-remote origin refs/heads/main   # 远端 SHA 必须等于本地 git rev-parse HEAD
```

> `ls-remote` 本身也可能遇到瞬时 502（代理隧道抖动）——**重试**，或改用 API 只读复核：
> ```bash
> curl -sS -x "$P" "https://api.github.com/repos/Star2121-1/BIT101-Harmony/git/ref/heads/main" | grep -m1 '"sha"'
> ```
> 返回的 `object.sha` 等于本地 `git rev-parse HEAD` 即确认远端已到。

### 2.4 遇到 502 的判定顺序（一条一条来，别乱试）

| 步骤 | 命令 | 说明 |
|---|---|---|
| ① 看认证 | `gh auth status` | 已登录 `Star2121-1` ⇒ 不是凭据问题 |
| ② 看仓库地址 | `git remote -v` | `https://github.com/Star2121-1/BIT101-Harmony.git` |
| ③ 打 Git 端点 | `curl -sS -o /dev/null -w "%{http_code}\n" -x "$P" "https://github.com/Star2121-1/BIT101-Harmony.git/info/refs?service=git-upload-pack"` | 返回 `200` ⇒ 代理此刻可用，直接走 2.2 的显式代理命令 |
| ④ 才考虑其他 | — | 不要先改 remote、切 SSH、force push |
| ⑤ 环境代理持续 502 | 本机可能还监听了别的本地代理端口（`netstat -ano \| grep LISTENING` 找 `127.0.0.1:<port>`），逐个 `curl -x http://127.0.0.1:<port> -o /dev/null -w "%{http_code}\n" https://github.com` 测 | 返回 `200` 的那个可用 `-c http.proxy=http://127.0.0.1:<port> -c https.proxy=http://127.0.0.1:<port>` 临时推送（同样别写死端口） |

**不要做的事**：

- ❌ `env -u HTTP_PROXY -u HTTPS_PROXY ... git push` 去代理直连 —— 本机直连 `github.com:443` 本身不通，只会换个报错。
- ❌ 切 SSH 兜底 —— 本机 `id_ed25519` 未注册到账号（`ssh -T git@github.com` 报 `Permission denied (publickey)`）。
- ❌ 把代理端口写死（例如 `127.0.0.1:64691`）—— 端口随会话变化，旧端口报 `Could not connect to server`。

---

## 三、`ROADMAP.md` §7「已付学费」怎么用

### 3.1 它是什么 / 不是什么

- ✅ 是**踩过的坑的沉淀**：会影响后续每一批做法的经验（平台陷阱、判据陷阱、流程陷阱），按编号累计，**只增不删**。
- ❌ 不是变更日志（变更看 `ROADMAP.md` 顶部批次条目和 `git log`）。
- ❌ 不是长篇复盘（长文放 `docs/` 独立文档，§7 只留 3~5 行短条目 + 链接）。

### 3.2 什么时候读

- **动手前**（尤其改页面/布局、写测试、上真机、推送）：先扫一遍 §7 相关条目。
- **遇到怪现象时**：先 `grep` §7 再开始排查（例如搜 `ForEach`、`CRLF`、`502`）。
- `docs/README.md` 的「ROADMAP 怎么读」第 3 步就是它。

### 3.3 什么时候写

满足任一条件就写：

- 同一个问题**第二次**踩到；
- 这个坑会**影响后面每一批的做法**；
- 已经浪费了一轮以上排查时间，且**下次还会遇到**。

一次性偶发（单次环境抖动本身）不写；写的是「**怎么认出来 + 怎么绕/怎么判**」。

### 3.4 怎么写（格式固定）

在 `docs/ROADMAP.md` §7 末尾按顺序追加，编号接续（当前最后一条是 **#29**，下一条从 **#30** 开始）：

```markdown
30. **[MM-DD] 一句话结论（带上可检索的关键词/报错原文）**：
    现象 → 根因 → 做法/判据（带具体命令、路径、数值）。
    需要展开时：详见 `docs/<文档>.md`。
```

要求：

1. **结论先行**：第一句就是「遇到 X 时怎么判/怎么做」，不要写成故事。
2. **可证伪**：给命令、返回值、路径、数值；不写「大概」「可能」这种没依据的话。
3. **如实**：根因证不了就写「无法证实」，不要编。
4. **不重复**：写之前 `grep` 一下 §7，已有同类条目就补充到那条里，不新开编号。
5. **不写敏感信息**：不留 token、密码、Cookie、学号姓名等。

### 3.5 实例拆解：第 29 条

第 29 条（12-15 推送 502）的结构正好是模板：

- **标题**：`[12-15] 推送报 CONNECT tunnel failed, response 502 时，先分清「代理隧道」还是「权限/仓库」` —— 给关键词 + 结论；
- **判定**：`gh auth status` 已登录 + `curl` 打 Git 端点返回 200 ⇒ 代理问题；
- **不能做**：去代理直连不通、SSH key 未注册；
- **解法**：显式代理 + 端口从 `$HTTPS_PROXY` 取 + 禁写死；
- **复核**：`git ls-remote` 对 SHA + `git status -sb` 无 `[ahead N]`；
- **链接**：`docs/push-20261215.md`。

### 3.6 与 `docs/README.md`「更新约定」的关系

| 你做了什么 | 落到哪 |
|---|---|
| 修掉一个**反复出现**的问题 | `ROADMAP.md` §7 追加一条（短） |
| 需要长篇经过/证据的复盘 | `docs/` 下独立文档（如 `push-20261215.md`） |
| 页面样式/布局变化 | `../ui-ref/MIGRATION-BASELINE.md` + 截图进 `../evidence/` |
| 完成一个里程碑 | `ROADMAP.md` 对应行状态 + 证据路径 |
| 新建/改动操作流程 | 改这份 `PUSH-README.md` 或相应文档 |

---

## 四、相关文件

| 文件 | 内容 |
|---|---|
| [`push-20261215.md`](push-20261215.md) | 2026-12-15 推送的完整经过：6 个提交清单、环境、7 步排查、根因、可复用命令、端口变化复现 |
| [`ROADMAP.md`](ROADMAP.md) §7 | 「已付学费」条目正文（当前 1~29 条） |
| [`ROADMAP.md`](ROADMAP.md) §8 | 版本号段与提交纪律 |
| [`README.md`](README.md) | 文档索引与更新约定 |
