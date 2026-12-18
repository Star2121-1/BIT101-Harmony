/**
 * FabColumn —— 页面右下角悬浮按钮组（2026-12-18 纸墨重设计）。
 *
 * 新规格（方案「C 为骨 + A/B 克制」）：
 * - **次按钮** 48vp 圆：白面 `surface` + 1vp `outline` 描边 + 墨色图标 `onSurfaceVariant`，
 *   无阴影、无半透明（旧版 `primaryContainer × 0.8` 零海拔在暖色下糊成肉粉）；
 * - **主按钮**（`primary: true`）56vp、圆角 18、`primary` 实心 + `onPrimary` 图标；
 *   每页最多一颗（课表页的「改课表」）；
 * - 按钮间距 12vp，离右 16vp、离底 20vp。
 *
 * 使用纪律：屏幕右下角不再成列挂 5 颗圆球盖内容——周切换/刷新/设置进页头，
 * 其余二级操作收进 `⋯` 菜单（GridSheet）；`FabColumn` 每页最多 1 颗主按钮。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../../data/ThemeStore.ts';

/** 一个悬浮按钮。 */
export interface FabAction {
  /** 图标文件（`rawfile/icons/` 下的文件名，Material 24px 矢量）。 */
  icon: string;
  /** 无障碍描述（原版 `PageFab(description=)`；鸿蒙侧用作 accessibleDescription）。 */
  label: string;
  /** 主按钮（强调色实心，每页最多一颗）。 */
  primary?: boolean;
  /** 点击。 */
  onTap: () => void;
}

/** 次按钮直径（vp）。 */
export const FAB_SIZE: number = 48;
/** 主按钮直径（vp）。 */
export const FAB_PRIMARY_SIZE: number = 56;

@Component
export struct FabColumn {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';

  /**
   * 自下而上排布（Column 的书写顺序即视觉顺序，从上到下）。
   * ⚠️ 必须 @Prop：空教室页的 actions 依赖 showBackTop（滚过一段才多出「回到顶部」），
   *    普通成员只在创建时取一次，后加的按钮永远不会出现。
   */
  @Prop actions: FabAction[] = [];

  private tk() {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  private fabSize(a: FabAction): number {
    return a.primary === true ? FAB_PRIMARY_SIZE : FAB_SIZE;
  }

  private fabBg(a: FabAction): string {
    return a.primary === true ? this.tk().primary : this.tk().surface;
  }

  private fabInk(a: FabAction): string {
    return a.primary === true ? this.tk().onPrimary : this.tk().onSurfaceVariant;
  }

  build() {
    Column({ space: 12 }) {
      ForEach(this.actions, (a: FabAction) => {
        Stack() {
          Image($rawfile('icons/' + a.icon))
            .width(a.primary === true ? 24 : 20)
            .height(a.primary === true ? 24 : 20)
            .fillColor(this.fabInk(a))
            .draggable(false)
        }
        .width(this.fabSize(a))
        .height(this.fabSize(a))
        .borderRadius(a.primary === true ? 18 : FAB_SIZE / 2)
        .backgroundColor(this.fabBg(a))
        .border(a.primary === true ? { width: 0, color: Color.Transparent } : { width: 1, color: this.tk().outline })
        .accessibilityText(a.label)
        .stateStyles({
          pressed: {
            .scale({ x: 0.96, y: 0.96 })
          }
        })
        .animation({ duration: 80, curve: Curve.EaseOut })
        .onClick(() => {
          a.onTap();
        })
      }, (a: FabAction, idx: number) => String(idx) + a.icon)
    }
    .alignItems(HorizontalAlign.End)
    .padding({ right: 16, bottom: 20 })
  }
}
