/**
 * ⑤「贴纸快捷」区块（N09-e / C7）—— **哑组件**：纯入参，自持零业务状态。
 *
 * ## 本区块只读，且必须如实说明两件事
 * 1. **仅在 App 前台可用**：本批只做 `readerMode` 一路，没有做系统级的
 *    `NDEF_DISCOVERED` 冷启动派发（Q3）。所以 App 没运行时贴贴纸不会有任何反应——
 *    这句必须写在页面上，**不许**静默缺失，也不许伪造一个不存在的入口。
 * 2. **不写贴纸**：源码层不存在任何 NDEF 写入/格式化调用（R-2 红线）。
 *    所以这里不出现「写贴纸」「格式化」按钮，也不出现「暂不支持写」这种暗示性文案
 *    （暗示 = 承诺以后会有，而这是永久红线）。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import type { GridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../../data/ThemeStore.ts';
import { targets } from '../../corelogic/NdefShortcutLogic.ts';
import type { ShortcutTarget } from '../../corelogic/NdefShortcutLogic.ts';

@Component
export struct NfcStickerSection {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';

  /** 最近一次读到的贴纸目标 contentId；空串 = 还没读到过。 */
  @Prop stickerId: string = '';
  /** 该目标的人话名（父组件算好传进来，避免组件里再判一次）。 */
  @Prop stickerLabel: string = '';
  /** NFC 能力三态。 */
  @Prop capability: string = 'unsupported';

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 白名单人话名，一行列出（让用户知道哪些目标会被认出来）。 */
  private supportedLine(): string {
    const all: ShortcutTarget[] = targets();
    const names: string[] = [];
    for (let i = 0; i < all.length; i++) {
      names.push(all[i].label);
    }
    return names.join(' / ');
  }

  /** 当前贴纸指向的一行文案。 */
  private targetLine(): string {
    if (this.stickerId.length === 0) {
      return '还没读到过本应用的贴纸。贴一张写有本应用快捷载荷的贴纸试试。';
    }
    const name: string = this.stickerLabel.length > 0 ? this.stickerLabel : this.stickerId;
    return '上次读到的贴纸指向：' + name + '（' + this.stickerId + '）';
  }

  build() {
    Column() {
      Text(this.targetLine())
        .fontSize(12).fontColor(this.tk().onSurface)
        .width('100%')

      if (this.capability !== 'enabled') {
        Text('本机 NFC 不可用，贴纸现在读不到。')
          .fontSize(11).fontColor(this.tk().stateAttention)
          .width('100%').padding({ top: 8 })
      }

      Text('贴纸快捷仅在 App 前台可用：App 没运行时，系统不会把贴纸交给本应用。')
        .fontSize(11).fontColor(this.tk().onSurfaceVariant)
        .width('100%').padding({ top: 10 })

      Text('可识别的目标：' + this.supportedLine())
        .fontSize(11).fontColor(this.tk().onSurfaceVariant)
        .width('100%').padding({ top: 8 })

      Text('本应用只读贴纸：不写贴纸、不格式化贴纸。')
        .fontSize(11).fontColor(this.tk().onSurfaceVariant)
        .width('100%').padding({ top: 8 })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.tk().surface)
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }
}
