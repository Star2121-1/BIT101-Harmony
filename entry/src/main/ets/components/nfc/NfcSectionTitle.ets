/**
 * NFC 设置页的**区块标题**（N37-a）：序号徽章 + 标题 + 一句说明。
 *
 * 哑组件：纯入参，自持零业务状态。序号用「圆底数字」，视觉上就是 ①②③④⑤，
 * 但写成数字是为了让读屏念「第 3 区块 贴卡即用」而不是念一个圈。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import type { GridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../../data/ThemeStore.ts';

@Component
export struct NfcSectionTitle {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';

  /** 区块序号（`'1'`..`'5'`）。 */
  @Prop marker: string = '';
  /** 区块标题。 */
  @Prop title: string = '';
  /** 一句说明；空串则不渲染。 */
  @Prop desc: string = '';

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 读屏用的一整句（不念「圈 3」）。 */
  private a11yText(): string {
    const head: string = '第 ' + this.marker + ' 区块 ' + this.title;
    return this.desc.length > 0 ? head + '，' + this.desc : head;
  }

  build() {
    Column() {
      Row() {
        Row() {
          Text(this.marker)
            .fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.tk().onPrimary)
        }
        .width(18).height(18).borderRadius(9)
        .backgroundColor(this.tk().primary)
        .justifyContent(FlexAlign.Center)

        Text(this.title)
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 8 })
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')

      if (this.desc.length > 0) {
        Text(this.desc)
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 4, left: 26 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 20, bottom: 8 })
    .accessibilityText(this.a11yText())
  }
}
