/**
 * ③「贴卡即用」区块（N36-h / N36-i）—— **哑组件**：纯入参 + 回调，自持零业务状态。
 *
 * ## 为什么开关必须能置灰
 * 「开了也一定没反应」的开关是纯粹的骗人：没存过卡就认不出你的卡，NFC 不可用就注册不上。
 * 所以两种情况都置灰，并且**写出下一步**（用户不会自己想到「先贴一次卡」）。
 *
 * ## 风险文案必须常显，不能折叠
 * 卡号（UID）是公开值：任何带 NFC 的手机都能读出来，也能被复制成同号卡。
 * 这是「图方便」，不是「加安全」，它**不跳过任何登录验证**。用户有权在打开开关前就看到这句。
 *
 * ## 目标页 chips 从 `NdefShortcutLogic.targets()` 派生
 * 不在组件里手抄第二份清单（手抄必漂移）。`@Prop` 只收基本类型，不收数组对象。
 */

import { gridTokens } from '../../core/theme/GridTokens.ts';
import type { GridTokens } from '../../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../../data/ThemeStore.ts';
import { targets } from '../../corelogic/NdefShortcutLogic.ts';
import type { ShortcutTarget } from '../../corelogic/NdefShortcutLogic.ts';

@Component
export struct NfcTapSection {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) private paletteName: string = 'brand';

  /** 本机是否已存过名片（决定开关能否打开）。 */
  @Prop hasCard: boolean = false;
  /** NFC 能力三态（`'unsupported' | 'disabled' | 'enabled'`）。 */
  @Prop capability: string = 'unsupported';
  /**
   * 开关当前值。
   * ⚠️ 字段名**不能**叫 `enabled`：`CustomComponent` 自带同名属性方法 `.enabled()`，
   * `@Prop enabled: boolean` 会编译报 10505001（boolean 不能赋给 (value)=>CommonAttribute）。
   */
  @Prop tapOn: boolean = false;
  /** 已选目标页 contentId（空串 = 未选，落点默认 `schedule`）。 */
  @Prop targetId: string = '';
  /** 已存名片的一行摘要（只传字符串，不传 `SavedCard` 对象）。 */
  @Prop cardLineText: string = '';

  /** 用户拨动开关。 */
  onToggle: (value: boolean) => void = () => {};
  /** 用户点了某个目标页 chip。 */
  onPickTarget: (contentId: string) => void = () => {};

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 开关能否被操作：必须同时有卡、有 NFC。 */
  private switchable(): boolean {
    return this.hasCard && this.capability === 'enabled';
  }

  /** 置灰原因（同时就是「下一步该干什么」）。 */
  private blockedHint(): string {
    if (!this.hasCard) {
      return '还没认下你的卡：先到下面「读卡诊断」点「开始读卡」，贴一次你自己的校园卡，开关才能打开。';
    }
    if (this.capability !== 'enabled') {
      return '本机 NFC 不可用（未打开或系统不支持），现在打开也不会有反应。请先到「设置 → 更多连接 → NFC」打开。';
    }
    return '';
  }

  /** 目标页 chip 列表（派生，不手抄）。 */
  private chips(): ShortcutTarget[] {
    return targets();
  }

  /** 当前生效的落点（未选时说明默认值，不让用户以为「没选就不跳」）。 */
  private effectiveLine(): string {
    if (this.targetId.length === 0) {
      return '当前未选，贴卡会落到「课表」（默认落点）。';
    }
    return '当前落点：' + this.targetId + '。';
  }

  build() {
    Column() {
      // ── 开关行 ──
      Row() {
        Column() {
          Text('贴卡即用')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
            .width('100%')
          Text(this.tapOn ? '已开启（仅 App 在前台时监听）' : '已关闭')
            .fontSize(11).fontColor(this.tk().onSurfaceVariant)
            .width('100%').padding({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.tapOn })
          .enabled(this.switchable())
          .selectedColor(this.tk().primary)
          .onChange((isOn: boolean) => {
            this.onToggle(isOn);
          })
      }
      .width('100%')

      if (this.blockedHint().length > 0) {
        Text(this.blockedHint())
          .fontSize(11).fontColor(this.tk().stateAttention)
          .width('100%').padding({ top: 8 })
      }

      if (this.cardLineText.length > 0) {
        Text('已认下的卡：' + this.cardLineText)
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ top: 8 })
      }

      // ── 目标页 chips ──
      Text('贴卡落到哪一页')
        .fontSize(12).fontColor(this.tk().onSurface)
        .width('100%').padding({ top: 14 })
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.chips(), (item: ShortcutTarget) => {
          Text(item.label)
            .fontSize(11)
            .fontColor(item.contentId === this.targetId ? this.tk().onPrimary : this.tk().onSurface)
            .backgroundColor(item.contentId === this.targetId ? this.tk().primary : this.tk().surface2)
            .borderRadius(10)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .margin({ right: 6, top: 6 })
            .onClick(() => {
              this.onPickTarget(item.contentId);
            })
        }, (item: ShortcutTarget) => 'tap-target-' + item.contentId)
      }
      .width('100%')

      Text(this.effectiveLine())
        .fontSize(11).fontColor(this.tk().onSurfaceVariant)
        .width('100%').padding({ top: 8 })

      // ── 风险文案（常显，不折叠）──
      Text('卡号（UID）是公开值，任何带 NFC 的手机都能读出来、也能被复制成同号卡。' +
        '这是图方便，不是加安全，不跳过任何登录验证。')
        .fontSize(11).fontColor(this.tk().stateAttention)
        .width('100%').padding({ top: 12 })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.tk().surface)
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }
}
