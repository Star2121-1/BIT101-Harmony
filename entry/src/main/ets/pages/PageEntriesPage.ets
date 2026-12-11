/**
 * G07-11 C8 页面与查找。
 * PRD §4 组9 项 9.1/9.6–9.9 → 本页
 *
 * Q2：Android「页面设置」的语义近似映射——鸿蒙无设主页/排序/隐藏能力，
 * 本页只承载 5 个真实页面入口（副标题如实说明），不伪造能力。
 * NFC 红线：入口只到 NfcPage 只读诊断，不扩展写卡/HCE。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import {
  PAGE_SEARCH, PAGE_LIB_BORROW, PAGE_CARD, PAGE_NET, PAGE_NFC
} from '../corelogic/SearchNav.ts';

@Entry
@Component
struct PageEntriesPage {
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
        Text('页面与查找').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Text('    ').fontSize(14)
      }.width('100%').padding({ left: 12, right: 12, top: 10, bottom: 4 })

      Scroll() {
        Column() {
          this.groupTitle('查找')
          Column() {
            Row() {
              Text('搜索').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('课程 / 作业 / 楼栋').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ bottom: 10 })
            .accessibilityText('搜索课程、作业、楼栋')
            .onClick(() => { this.push(PAGE_SEARCH); })

            Row() {
              Text('图书馆借阅').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('我的借阅').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .onClick(() => { this.push(PAGE_LIB_BORROW); })

            Row() {
              Text('一卡通').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('余额与趋势').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .onClick(() => { this.push(PAGE_CARD); })

            Row() {
              Text('校园网').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('流量与余额').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .onClick(() => { this.push(PAGE_NET); })

            Row() {
              Text('NFC 校园卡').fontSize(14).fontColor(this.p().onSurface).layoutWeight(1)
              Text('只读诊断与贴卡即用').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .accessibilityText('NFC 校园卡，只读诊断与贴卡即用，点按打开')
            .onClick(() => { this.push(PAGE_NFC); })
          }.width('100%').padding(12)
          .backgroundColor(this.p().secondaryContainer).borderRadius(12)
          .alignItems(HorizontalAlign.Start)

          Text('鸿蒙版本版没有设主页 / 排序 / 隐藏页面的能力，这里只列常用页面入口。')
            .fontSize(11).fontColor(this.p().textPlaceholder)
            .width('100%').padding({ top: 10 })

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
