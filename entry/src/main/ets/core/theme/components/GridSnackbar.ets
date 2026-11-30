/**
 * 《一格 GRID》Snackbar（F09，对齐 Android GridSnackbar §5.7）。
 *
 * - 底 `inverseSurface` / 字 `inverseOnSurface`：**100% 不透明**（亮深卡、暗浅卡）；
 * - loading：替换动作为 20vp 环形进度，且不提供手动关闭；
 * - 禁用动作：转 `textDisabled`，点击无效；空 message 完全不渲染（不留高度）。
 *
 * 时序（入 180ms / 停留 4s / 出 140ms）由宿主负责，本组件只画内容。
 */

import { gridTokens, getPaletteName } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import type { SnackbarStyle } from './gridStyle.ts';
import { resolveSnackbarStyle } from './gridStyle.ts';

@Component
export struct GridSnackbar {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  @Prop isDark: boolean = false;
  @Prop message: string = '';
  @Prop actionLabel: string = '';
  onAction: () => void = () => {};
  @Prop actionEnabled: boolean = true;
  @Prop loading: boolean = false;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private snack(): SnackbarStyle {
    return resolveSnackbarStyle(this.tk(), this.isDark, this.actionEnabled, this.loading);
  }

  build() {
    if (this.message.length > 0) {
      Row() {
        Text(this.message)
          .fontSize(12)
          .fontColor(this.snack().content)
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.snack().showProgress) {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.snack().content)
            .margin({ left: 12 })
        } else if (this.snack().showAction && this.actionLabel.length > 0) {
          Text(this.actionLabel)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.snack().actionColor)
            .margin({ left: 12 })
            .opacity(this.actionEnabled ? 1 : 0.8)
            .onClick(() => {
              if (this.actionEnabled) {
                this.onAction();
              }
            })
        }
      }
      .width('100%')
      .padding({ left: this.snack().paddingH, right: this.snack().paddingH, top: 12, bottom: 12 })
      .backgroundColor(this.snack().container)
      .borderRadius(this.snack().radius)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('提示：' + this.message)
    }
  }
}
