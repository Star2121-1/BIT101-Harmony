/**
 * 《一格 GRID》骨架屏（F09，对齐 Android GridSkeleton §5.8）。
 *
 * - 底 `tokens.skeleton`，1.4s 微光循环（shimmer=false 时静态）；
 * - 圆角跟随被占位组件（卡片 12 / 行 12 / Chip 8）；
 * - **不响应任何交互**（无 onClick / 无按压反馈），防误触。
 */

import { gridTokens, getPaletteName } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import type { SkeletonStyle } from './gridStyle.ts';
import { resolveSkeletonStyle } from './gridStyle.ts';

@Component
export struct GridSkeleton {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  @Prop cornerRadius: number = 12;
  @Prop shimmer: boolean = true;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private skeleton(): SkeletonStyle {
    return resolveSkeletonStyle(this.tk(), this.shimmer);
  }

  build() {
    Row()
      .width('100%')
      .height(48)
      .borderRadius(this.cornerRadius)
      .backgroundColor(this.skeleton().color)
      .opacity(this.skeleton().shimmer ? 0.7 : 1)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityText('加载中')
  }
}
