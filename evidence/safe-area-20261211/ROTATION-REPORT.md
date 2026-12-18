# 横屏 / 旋转 / 深色 真机验证报告（alpha.76~79 / 2026-12-18）

> 收口 alpha.74/75 的验证欠账：竖屏基线、子页避让、深色模式、横屏旋转四边 inset。过程中发现并修了 3 个真问题（alpha.76~79）。

## 一、修掉的问题

| 版本 | 问题 | 根因 | 修复 |
|---|---|---|---|
| alpha.76 | 课程表设置页「考试色块」标题被挤成**一字一行的竖排**（宽仅 40px，其他行 263+px） | 说明文案太长，在 Row 里把 `layoutWeight(1)` 的标题挤没了 | 说明移到标题行下方（与「显示周六」行同写法）；真机验证标题恢复 1049px 整行宽（`37-schedulesettings-fixed.json` / `.png`） |
| alpha.77 | 手机横过来屏幕**不旋转** | `module.json5` 未配 `orientation`，默认 `unspecified` 不跟传感器 | `EntryAbility` 加 `"orientation": "auto_rotation_restricted"`（四向自动旋转、受系统旋转锁定开关控制，对齐原版） |
| alpha.78 | 横屏时右侧系统导航键（□○△）**压住 FAB**，且 `right` inset 恒 0 | 横屏三键导航是 `FloatingNavigation` 窗口，避让区类型 `TYPE_FLOAT_NAVIGATION` 默认关闭（读出来恒 0）；另 `Index` 外壳内容区没吃左右 inset（内嵌页 `safePadding()` 返回 0） | 窗口创建后 `setFloatNavigationAvoidAreaEnabled(true)`；四边计算并入 `TYPE_FLOAT_NAVIGATION`；`Index` 内容区加 `padding({left,right})` |
| alpha.79 | 横屏底栏太占高度（275px ≈ 81.5vp），中间课表被挤 | 横屏下 `navInd.bottomRect` 仍残留 28vp（底部实际无系统栏），底栏多垫一段空白 | 侧边浮动导航（floatNav 左/右 > 0）时底部只认 floatNav，不再用 navInd 残留值 |

## 二、真机 inset 实测（日志原文）

```
竖屏（alpha.78/79）: insets top=45 bottom=30 left=0 right=0   floatNav L=0 R=0 T=0 B=30 vis=1
横屏（alpha.78，修前）: insets top=0 bottom=28 left=0 right=30  floatNav L=0 R=30 T=0 B=0 vis=1
横屏（alpha.79，修后）: insets top=0 bottom=0 left=0 right=30
旋转回竖屏:           insets top=45 bottom=30 left=0 right=0
```

- 竖屏 `top=45`（状态栏/挖孔）、`bottom=30`（三键导航 floatNav）
- 横屏 `right=30`（浮动导航条，宽 102px / 3.375 = 30vp）、`top=0`、`bottom=0`
- 旋转回竖屏自动恢复 —— `avoidAreaChange` / `windowSizeChange` 动态跟随生效
- 辅助确认：`hidumper -s DisplayManagerService -a '-a'` 显示 `Rotation: 3 / ScreenRotation: 270`

## 三、其他验证

| 项 | 证据 | 结果 |
|---|---|---|
| 竖屏课表页基线 | `30-rot-portrait.json` / `.png` | 顶部 Tab y=198..253（状态栏内容 y≤131）、底栏文字 y=2621..2665（导航栏 2674 起） ✅ |
| 设置索引页 | `32-settings-index.json` / `.png` | 标题 y=184..247、底部文字下界 2667 ✅ |
| 深色模式（两个根节点无背景页：外观设置、课程表设置） | `33-appearance.png`、`34-appearance-dark.png`、`35-schedulesettings-dark.json` / `.png`、`36-restored-light.png` | 无白条，背景一致深色 ✅（已还原「跟随系统」） |
| 横屏修前：FAB 被右侧导航键压住 | `42-landscape.json` / `.png`、`42-land-right.jpg` | 复现（FAB x 2601..2743 与导航条 x 2674..2775 重叠） |
| 横屏修后：FAB 避开右侧导航条 | `43-landscape-fixed.json` / `.png` | FAB 右移到导航条左侧 ✅ |
| 横屏修后底栏高度 | 日志（无截图，见下） | `bottom=0`；底栏从 275px(81.5vp) → 189px(56vp)，内容区多约 86px ✅ |

## 四、未验 / 边界

- **折叠屏展开/收起**：本机是直板机（nova 14 Pro），折叠形态无法真机验证；代码路径走同一套 `avoidAreaChange` + `windowSizeChange` 监听。
- **alpha.79 横屏截图**：`bottom=0` 只留了 hilog 日志与用户目视确认（「可以了」），没有保存横屏截图。
- **其余 45 个子页**：alpha.74 的逐页避让仍只靠统一脚本 + 编译 + 全测保证，未逐页截图。
- **侧边挖孔**：横屏日志 `left=0 right=30`，挖孔避让未出现（该机横屏下 cutout visible=0）。
