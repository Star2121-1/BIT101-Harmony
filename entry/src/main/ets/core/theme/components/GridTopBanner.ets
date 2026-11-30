/**
 * 《一格 GRID》顶部提示条（F09，对齐 Android GridTopBanner §3.6 / §F1）。
 *
 * - 统一入口：调休 / 未登录 / 离线 / 周次缺失只换文案和强调色，不新造行式；
 * - emphasis=true 用 `stateAttention`（**必须同时配文案/图标等非颜色线索**）；
 * - compact=true 32vp，标准 48vp（Android 原版标准 40dp；鸿蒙按架构拍板取 48vp）。
 */

import { gridTokens, getPaletteName } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import type { TopBannerStyle } from './gridStyle.ts';
import { resolveTopBannerStyle } from './gridStyle.ts';

@Component
export struct GridTopBanner {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  @Prop text: string = '';
  @Prop subText: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};
  @Prop emphasis: boolean = false;
  @Prop compact: boolean = false;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private banner(): TopBannerStyle {
    return resolveTopBannerStyle(this.tk(), this.emphasis, this.compact);
  }

  build() {
    if (this.text.length > 0) {
      Row() {
        Column() {
          Text(this.text)
            .fontSize(12)
            .fontColor(this.banner().textColor)
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.subText.length > 0) {
            Text(this.subText)
              .fontSize(10)
              .fontColor(this.banner().subColor)
              .width('100%')
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)

        if (this.actionText.length > 0) {
          Text(this.actionText)
            .fontSize(12)
            .fontColor(this.banner().textColor)
            .padding({ left: 8 })
            .onClick(() => {
              this.onAction();
            })
        }
      }
      .width('100%')
      .height(this.banner().height)
      .padding({ left: 12, right: 12 })
      .borderRadius(this.banner().radius)
      .backgroundColor(this.banner().container)
      .alignItems(VerticalAlign.Center)
      .accessibilityText(this.text + (this.subText.length > 0 ? '，' + this.subText : ''))
    }
  }
}
