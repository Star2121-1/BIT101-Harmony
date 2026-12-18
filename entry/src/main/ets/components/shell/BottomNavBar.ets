/**
 * BottomNavBar —— 底部 6 模块导航（2026-12-18 纸墨重设计：去胶囊、白面 + 顶条）。
 *
 * 形态（方案「C 为骨 + A/B 克制」——导航学拉姆斯：去彩色胶囊）：
 * - 整条高 56vp + 底部安全区，底 `surface`（白面，不再用随主色漂的 `surfaceElevated`），
 *   上边 1vp 细线 `outlineVariant`；
 * - 单项：顶部 2vp × 18vp 短条（选中 = `primary`）+ 图标 22 + 文字 11 上下排；
 * - 选中：图标/文字 `primary`、字重 Medium；未选：`textPlaceholder`；
 * - 旧版 56×30 `secondaryContainer` 胶囊已删（第二套选中语言 + 薄荷/蓝灰杂色来源）。
 *
 * 图标 = Material Rounded 24px 矢量（`rawfile/icons/nav_*.svg`），用 `.fillColor()` 上色。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, STORAGE_BOTTOM_INSET, STORAGE_RIGHT_INSET,
  getPalette } from '../../data/ThemeStore.ts';
import { moduleFullName } from '../../corelogic/shellNav.ts';
import type { ShellModule } from '../../corelogic/shellNav.ts';

@Component
export struct BottomNavBar {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';
  /** 底部安全区（系统导航栏）。底栏背景铺到导航栏下，图标文字上抬让位。 */
  @StorageLink(STORAGE_BOTTOM_INSET) private bottomInset: number = 0;
  /** 右侧安全区：横屏/折叠展开时导航栏可能落到右侧，底栏右端要让位。 */
  @StorageLink(STORAGE_RIGHT_INSET) private rightInset: number = 0;

  /** 模块列表（顺序即布局，来自 `shellNav.NAV_MODULES`；常量，不需要 @Prop）。 */
  items: ShellModule[] = [];
  /**
   * 当前选中模块 key。
   * ⚠️ **必须是 `@Prop`**：未装饰的成员只在创建时取一次父组件值，父组件后续变化不同步
   * （2026-10-26 真机实证：点「图」后内容切了、高亮仍是「卷」）。
   */
  @Prop selectedKey: string = '';
  /** 点击回调（传 key，不传下标）。 */
  onSelect: (key: string) => void = () => {};

  private tk() {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  private tint(key: string): string {
    return key === this.selectedKey ? this.tk().primary : this.tk().textPlaceholder;
  }

  build() {
    // 外层 Column 负责底部避让 + 把 surface 铺到系统导航栏下（背景铺满含 inset 的整块，
    // 图标文字在导航栏之上）。
    Column() {
      Row() {
        ForEach(this.items, (m: ShellModule) => {
          Column() {
            // 顶部 2vp 短条：选中 = 强调色（唯一「选中」语言：短条，不是胶囊）
            Row()
              .width(18)
              .height(2)
              .borderRadius(1)
              .backgroundColor(m.key === this.selectedKey ? this.tk().primary : Color.Transparent)
              .margin({ bottom: 4 })
            Image($rawfile('icons/' + m.icon))
              .width(22)
              .height(22)
              .fillColor(this.tint(m.key))
              .draggable(false)
            Text(m.label)
              .fontSize(11)
              .fontWeight(m.key === this.selectedKey ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.tint(m.key))
              .margin({ top: 2 })
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(56)
          .justifyContent(FlexAlign.Center)
          // 底栏只有单字（卷/图/网/话/我/座），读屏念单字等于没念 —— 给全名
          .accessibilityText(moduleFullName(m.key) + (m.key === this.selectedKey ? '，当前页' : ''))
          .onClick(() => {
            this.onSelect(m.key);
          })
        }, (m: ShellModule) => m.key)
      }
      .width('100%')
      .height(56)
    }
    .width('100%')
    .padding({ bottom: this.bottomInset, right: this.rightInset })
    .backgroundColor(this.tk().surface)
    .border({ width: { top: 1 }, color: this.tk().outlineVariant })
  }
}
