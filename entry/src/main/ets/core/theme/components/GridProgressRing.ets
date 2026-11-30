/**
 * 《一格 GRID》进度环（F09，对齐 Android GridProgressRing §5.9）。
 *
 * - 正常态画进度弧；progress=null 且 Normal ⇒ 不确定态扫掠；
 * - NotOnline / Failed 两种不可用态**只画满轨 + 中心「—」**，不扫掠、不画进度；
 * - 静态展示组件，不响应按压；课程色等语义色不从这里另立入口。
 *
 * ArkTS 纪律：build() 内无局部变量；派生状态一律走私有方法。
 */

import { gridTokens } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import { getPaletteName } from '../GridTokens.ts';
import type { GridRingState, RingStyle } from './gridStyle.ts';
import { resolveRingStyle } from './gridStyle.ts';

@Component
export struct GridProgressRing {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  @Prop progress: number | null = null;
  @Prop state: GridRingState = 'Normal';
  @Prop strokeWidth: number = 8;
  @Prop diameter: number = 96;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private ringStyle(): RingStyle {
    return resolveRingStyle(this.tk(), this.state, this.progress);
  }

  /** 0..100 给 ArkUI Progress；不写越界值，避免平台间渲染差异。 */
  private percent(): number {
    if (this.progress === null) {
      return 0;
    }
    const v: number = this.progress;
    return Math.round(Math.max(0, Math.min(1, v)) * 100);
  }

  build() {
    Stack() {
      if (!this.ringStyle().showProgressArc) {
        // 不可用态：只有满轨，中心由下面的 Text 给「—」
        Column()
          .width(this.diameter)
          .height(this.diameter)
          .border({ width: this.strokeWidth, color: this.ringStyle().track, radius: this.diameter / 2 })
      } else if (this.ringStyle().indeterminate) {
        LoadingProgress()
          .width(this.diameter)
          .height(this.diameter)
          .color(this.ringStyle().progress)
      } else {
        Progress({ value: this.percent(), total: 100, type: ProgressType.Ring })
          .width(this.diameter)
          .height(this.diameter)
          .color(this.ringStyle().progress)
          .backgroundColor(this.ringStyle().track)
          .style({ strokeWidth: this.strokeWidth })
      }
      if (this.ringStyle().centerText.length > 0) {
        Text(this.ringStyle().centerText)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.ringStyle().centerColor)
      }
    }
    .width(this.diameter)
    .height(this.diameter)
    .alignContent(Alignment.Center)
    .accessibilityText(this.state === 'Normal' ? '进度环' : '数据不可用')
  }
}
