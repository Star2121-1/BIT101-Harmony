/**
 * 《一格 GRID》抽屉（F09，对齐 Android GridBottomSheet §5.6）。
 *
 * - 半展开 ≤55% 屏高（`SHEET_MAX_HEIGHT_RATIO`），顶部 24 圆角 + 32% scrim + 32×4 handle；
 * - 下滑关闭用 **PanGesture**（ArkTS 没有 SwipeGesture.distance 参数），
 *   位移 >120vp 或速度够快即在用户松手后调 onDismiss；
 * - 元信息行缺值显示「—」不隐藏；loading 时 3 行骨架由 GridSkeleton 复用。
 *
 * ArkTS 纪律：不禁用整页（内部按钮自己管 enabled）；build() 内无局部变量。
 */

import { gridTokens, getPaletteName } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import type { SheetMetaStyle } from './gridStyle.ts';
import {
  resolveSheetMetaStyle, SHEET_MAX_HEIGHT_RATIO, SHEET_HANDLE_W, SHEET_HANDLE_H,
  SHEET_DISMISS_THRESHOLD
} from './gridStyle.ts';

@Component
export struct GridSheet {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  /** 用户下滑松手 / 点 scrim 后回调；组件自己不决定业务动作。 */
  onDismiss: () => void = () => {};
  @BuilderParam content: () => void;
  /** 元信息值（null/空白显示「—」）。 */
  @Prop metaValue: string | null = null;
  @Prop metaLoading: boolean = false;
  /** 屏高由调用方传（组件不碰 @kit）；未传按 640vp 估算，半展开仍 ≤55%。 */
  @Prop screenHeight: number = 640;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private meta(): SheetMetaStyle {
    return resolveSheetMetaStyle(this.tk(), this.metaValue, this.metaLoading);
  }

  build() {
    Stack() {
      // scrim 32% 黑：拖动过程中不变
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#52000000')
        .onClick(() => {
          this.onDismiss();
        })

      Column() {
        Row()
          .width(SHEET_HANDLE_W)
          .height(SHEET_HANDLE_H)
          .borderRadius(2)
          .backgroundColor(this.tk().outlineVariant)
          .margin({ top: 8 })

        // 抽屉元信息行：缺值给「—」，不隐藏
        if (this.meta().loading) {
          Row()
            .width('100%')
            .height(this.meta().skeletonHeight)
            .borderRadius(this.meta().skeletonRadius)
            .backgroundColor(this.tk().skeleton)
            .margin({ top: 11, bottom: 11, left: 16, right: 16 })
        } else {
          Row() {
            Text('信息')
              .fontSize(12)
              .fontColor(this.meta().labelColor)
              .width(72)
            Text(this.meta().display)
              .fontSize(16)
              .fontColor(this.meta().valueColor)
              .layoutWeight(1)
          }
          .width('100%')
          .height(this.meta().rowHeight)
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
        }
        Row()
          .width('100%')
          .height(1)
          .backgroundColor(this.meta().divider)

        this.content()
      }
      .width('100%')
      .maxHeight(this.halfHeight())
      .backgroundColor(this.tk().surface)
      .borderRadius({ topLeft: 24, topRight: 24 })
      .align(Alignment.Top)
      .gesture(PanGesture({ direction: PanDirection.Down, distance: 12 })
        .onEnd((event: GestureEvent) => {
          if (event.offsetY > SHEET_DISMISS_THRESHOLD || Math.abs(event.velocityY) > 1500) {
            this.onDismiss();
          }
        }))
    }
    .width('100%')
    .height('100%')
    .alignContent(Alignment.Bottom)
  }

  /** 半展开高度：屏高由调用方给，组件只做 55% 约束。 */
  private halfHeight(): number {
    const h: number = this.screenHeight > 0 ? this.screenHeight : 640;
    return Math.round(h * SHEET_MAX_HEIGHT_RATIO);
  }
}
