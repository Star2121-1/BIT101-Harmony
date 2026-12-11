/**
 * G07-11 C9 校园服务。
 * PRD §4 组11 项 11.1–11.2 → 本页
 * 纯入口列表页，无 async；两个深链页均已在 main_pages.json 注册。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { PAGE_TEACHING_ADJUSTMENT, PAGE_CAMPUS_MAP } from '../corelogic/SearchNav.ts';

@Entry
@Component
struct CampusServicesPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  private push(url: string): void {
    router.pushUrl({ url: url }).catch((e: Error) => {
      this.toast = '跳转失败：' + JSON.stringify(e);
    });
  }

  @Builder
  groupTitle(text: string) {
    Text(text).fontSize(11).fontColor(this.p().textPlaceholder)
      .width('100%').padding({ left: 4, top: 18, bottom: 6 })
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
        Text('‹ 返回').fontSize(14).fontColor(this.p().primary).onClick(() => { router.back(); })
        Text('校园服务').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Text('    ').fontSize(14)
      }.width('100%').padding({ left: 12, right: 12, top: 10, bottom: 4 })

      Scroll() {
        Column() {
          this.groupTitle('校园')
          Column() {
            Row() {
              Text('教学安排调整').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('放假 / 补课').fontSize(11).fontColor(this.p().onSurfaceVariant)
              Text(' ›').fontSize(13).fontColor(this.p().onSurfaceVariant)
            }.width('100%').accessibilityText('教学安排调整，放假与补课')
            .onClick(() => { this.push(PAGE_TEACHING_ADJUSTMENT); })

            Row() {
              Text('校园楼栋').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('48 栋 · 按校区').fontSize(11).fontColor(this.p().onSurfaceVariant)
              Text(' ›').fontSize(13).fontColor(this.p().onSurfaceVariant)
            }.width('100%').padding({ top: 10 }).accessibilityText('校园楼栋索引')
            .onClick(() => { this.push(PAGE_CAMPUS_MAP); })
          }.width('100%').padding(12)
          .backgroundColor(this.p().surface).borderRadius(12)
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
