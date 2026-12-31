/**
 * G07-11 C2 外观设置。
 * PRD §4 组1 项 1.1–1.3 → 本页
 *
 * 主题写入只在 C2：`ThemeStore.setMode/setPalette`（点击触发）；本页 `mode` 只是
 * chip 高亮的镜像，不是第二真相。深浅/palette 本身仍由 @StorageLink 订阅。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import type { PaletteName } from '../core/theme/GridTokens.ts';
import {
  ThemeStore, STORAGE_DARK, STORAGE_PALETTE, getPalette,
  MODE_AUTO, MODE_LIGHT, MODE_DARK,
  PALETTE_BRAND, PALETTE_CLASSIC, PALETTE_WARM
} from '../data/ThemeStore.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';

@Entry
@Component
struct AppearanceSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State mode: string = MODE_AUTO;
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    // 同步读，不发起任何 async 取数/网络；深浅与 palette 由 @StorageLink 直接驱动。
    this.mode = ThemeStore.mode();
  }

  private async changeMode(m: string): Promise<void> {
    const ctx: Context = getContext(this) as Context;
    await ThemeStore.setMode(ctx, m);
    this.mode = m;
    info('AppearanceSettings mode -> ' + m);
  }

  private async changePalette(v: string): Promise<void> {
    const name: PaletteName = v as PaletteName;
    if (name !== PALETTE_BRAND && name !== PALETTE_CLASSIC && name !== PALETTE_WARM) {
      return;
    }
    const ctx: Context = getContext(this) as Context;
    await ThemeStore.setPalette(ctx, name);
    this.paletteName = name;
    info('AppearanceSettings palette -> ' + name);
  }

  @Builder
  groupTitle(text: string) {
    Text(text).fontSize(11).fontColor(this.p().textPlaceholder)
      .width('100%').padding({ left: 4, top: 18, bottom: 6 })
  }

  @Builder
  modeChip(label: string, value: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.mode === value ? this.p().onPrimary : this.p().onSurfaceVariant)
      .backgroundColor(this.mode === value ? this.p().primary : this.p().background)
      .borderRadius(14)
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .margin({ right: 8 })
      .onClick(() => { this.changeMode(value); })
  }

  @Builder
  paletteChip(label: string, value: string, note: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor(this.paletteName === value ? this.p().onPrimary : this.p().onSurfaceVariant)
      if (note.length > 0) {
        Text(note).fontSize(10)
          .fontColor(this.paletteName === value ? this.p().onPrimary : this.p().textPlaceholder)
          .margin({ left: 6 })
      }
    }
    .backgroundColor(this.paletteName === value ? this.p().primary : this.p().surface2)
    .borderRadius(14)
    .padding({ left: 14, right: 14, top: 6, bottom: 6 })
    .margin({ right: 8, bottom: 8 })
    .onClick(() => { this.changePalette(value); })
  }

  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;

  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    return { top: this.topInset, bottom: this.bottomInset, left: this.leftInset, right: this.rightInset };
  }


  build() {
    Column() {
      Row() {
        Column() {
          Text('‹').fontSize(24).fontColor(this.p().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => { router.back(); })
        Text('外观设置').fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 }).textAlign(TextAlign.Start)
      }
      .width('100%').height(56).padding({ left: 16, right: 16 }).alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('外观')
          Column() {
            Row() {
              Text('深浅色').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.mode === MODE_AUTO ? '跟随系统' : (this.mode === MODE_DARK ? '深色' : '浅色'))
                .fontSize(12).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ bottom: 10 })

            Row() {
              this.modeChip('跟随系统', MODE_AUTO)
              this.modeChip('浅色', MODE_LIGHT)
              this.modeChip('深色', MODE_DARK)
            }.width('100%')

            Row() {
              Text('强调色').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.paletteName === PALETTE_BRAND ? '北理蓝'
                : (this.paletteName === PALETTE_CLASSIC ? '朱' : '松绿'))
                .fontSize(12).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 12, bottom: 10 })

            Column() {
              this.paletteChip('北理蓝', PALETTE_BRAND, '')
              this.paletteChip('朱', PALETTE_CLASSIC, '')
              this.paletteChip('松绿', PALETTE_WARM, '')
            }.width('100%').alignItems(HorizontalAlign.Start)

            Text('只改变强调色（选中态、主按钮、下一班）；纸墨底色与细线三套共用。')
              .fontSize(11).fontColor(this.p().textPlaceholder)
              .width('100%').padding({ top: 2 })
          }
          .width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          if (this.toast.length > 0) {
            Text(this.toast).fontSize(11).fontColor(this.p().stateAttention)
              .width('100%').padding({ top: 8 })
          }
          Text('').height(24)
        }.width('100%').padding({ left: 12, right: 12 }).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
