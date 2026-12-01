# S06 深浅档真机验收报告（alpha.66 / 2026-12-01）

设备 `4CY9K25614019980`；装前 65 → `hdc install -r` → `bm dump` 确认 **versionCode 66 / 1.0.0-alpha.66**（未 uninstall，会话保留）。

## ✅ 已验（数据级断言，非目视）
- 课表页 6 节真实课程全部渲染；5 门采样课的块底色均为 **8 位 `#AARRGGBB`**（非 7 位、非 `#RRGGBBAA`）。
- alpha 字节与**独立 Python FNV-1a 实现**从课名算出的档位逐课吻合：
  - 操作系统 shade=0 → `FF`（`#FFE7ECF3`）
  - 计算机系统导论 / 计算机视觉 / 汇编语言与接口技术 shade=3 → `DD`（`#DDE7ECF3`）
  - 强化学习 shade=5 → `C6`（`#C6E7ECF3`）
- 同族（默认 legacy 统色）下出现 3 档不同 alpha（`C6/DD/FF`）⇒ 深浅层次真机生效，不再是「一整屏一样」。
- 判据固化在 `check-shade-device.py`：11 条断言全 PASS；拆红（把 shade 恒置 0）EXIT=1（4 条红），恢复 byte-identical 后 EXIT=0，日志 `device-red-green.log`（含首轮假红说明）。
- 证据：`01-schedule.xml`（dumpLayout，`backgroundColor` 字段可直接读到 alpha）、`01-schedule.png`。

## ⚠️ 未验（如实标注，不写成 ✅）
- **文字/竖条视觉不淡化**：dumpLayout 未提供 fontColor / border 颜色字段，脚本 A4 只在「课名文本节点无 8 位 textColor」层面做了弱断言；真正的视觉对比未逐帧采样。静态代码守卫（`tools/test-s06-shade.mjs`）已锁住 ink/border 不得带 alpha，但这是静态证据不是真机像素证据。
- **调休 tint × alpha 叠加**：当前周（第 14 周）无放假/补课列，holiday/makeup 的真机叠加未验；单测已覆盖三级 tint 的 RGB/alpha 语义。
- **主题切换/深浅模式瞬态**：未在真机逐一切换主题观察首帧，不冒称。
- 中间版本（alpha.61~65）未逐版上机，本轮只证明最终包 alpha.66。
