/**
 * TopTabBar —— 「卷」模块顶部 5 页签（2026-12-18 纸墨重设计：下划线索引页签）。
 *
 * 形态（方案「C 为骨 + A/B 克制」——导航学拉姆斯：去彩色胶囊）：
 * - 整行高 48vp，页签等宽（`layoutWeight(1)`，保留原版「5 个页签 1.3 倍字体
 *   不能退化成 …」的等宽格子决定）；底边一条 1vp 细线（`outlineVariant`）；
 * - 选中项：字 `onSurface` + Medium，底部一条 2vp × 20vp 的强调色短条；
 * - 未选：字 `textPlaceholder`，无底无框；
 * - 不再用 `primaryContainer` 药丸（旧版选中块叠在纸上对比 ≈1.2:1，几乎看不出是胶囊）。
 *
 * ⚠️ build() 根部不声明局部变量（编译器只认根节点起手）⇒ 取色走 `tk()` 行内调用。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../../data/ThemeStore.ts';
import type { ShellTab } from '../../corelogic/shellNav.ts';

@Component
export struct TopTabBar {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';

  /** 页签列表（顺序即布局，来自 `shellNav.SCHEDULE_TABS`；常量，不需要 @Prop）。 */
  tabs: ShellTab[] = [];
  /**
   * 当前选中页签 key。
   * ⚠️ **必须是 `@Prop`**：未装饰的成员只在创建时取一次父组件值，之后父组件状态变了
   * 也不会同步（2026-10-26 真机实证：点了「图」，内容切过去了，底栏高亮还停在「卷」）。
   */
  @Prop selectedKey: string = '';
  /** 点击回调（传 key，不传下标）。 */
  onSelect: (key: string) => void = () => {};

  private tk() {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  build() {
    Row() {
      ForEach(this.tabs, (tab: ShellTab) => {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            Text(tab.label)
              .fontSize(13)
              .fontWeight(tab.key === this.selectedKey ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(tab.key === this.selectedKey ? this.tk().onSurface : this.tk().textPlaceholder)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(48)
          .justifyContent(FlexAlign.Center)

          Row()
            .width(20)
            .height(2)
            .borderRadius(1)
            .backgroundColor(tab.key === this.selectedKey ? this.tk().primary : Color.Transparent)
        }
        .layoutWeight(1)
        .height(48)
        // 读屏要念出选中态（旧版没有，只能靠颜色/胶囊猜）
        .accessibilityText(tab.label + (tab.key === this.selectedKey ? '，已选中' : ''))
        .onClick(() => {
          this.onSelect(tab.key);
        })
      }, (tab: ShellTab) => tab.key)
    }
    .width('100%')
    .height(48)
    .backgroundColor(this.tk().background)
    .border({ width: { bottom: 1 }, color: this.tk().outlineVariant })
  }
}
