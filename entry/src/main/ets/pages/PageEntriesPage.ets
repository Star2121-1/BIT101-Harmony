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
    Text(text).fontSize(11).fontColor(this.p().textPlaceholder).letterSpacing(0.6)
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
      // 页头（纸墨重设计 2026-12-26）：返回 ‹ 24 号 primary 放 44×44 热区 + a11y「返回」；
      // 标题 24/700 左对齐（不再 16 居中），去掉右侧占位 Text。返回动作 router.back() 原样保留。
      Row() {
        Column() {
          Text('‹')
            .fontSize(24).fontColor(this.p().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('页面与查找')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('查找')
          // 入口列表（纸墨重设计 2026-12-26）：去染色整卡 → 白卡 + 1vp outlineVariant 边 + r12；
          // 每行 14 上下 padding（≈49 高，≥48 触控）+ 1vp 细线分隔（最后一行不留线）。
          Column() {
            Row() {
              Text('搜索').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('课程 / 作业 / 楼栋').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 14, bottom: 14 })
            .border({ width: { bottom: 1 }, color: this.p().outlineVariant })
            .accessibilityText('搜索课程、作业、楼栋')
            .onClick(() => { this.push(PAGE_SEARCH); })

            Row() {
              Text('图书馆借阅').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('我的借阅').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 14, bottom: 14 })
            .border({ width: { bottom: 1 }, color: this.p().outlineVariant })
            .onClick(() => { this.push(PAGE_LIB_BORROW); })

            Row() {
              Text('一卡通').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('余额与趋势').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 14, bottom: 14 })
            .border({ width: { bottom: 1 }, color: this.p().outlineVariant })
            .onClick(() => { this.push(PAGE_CARD); })

            Row() {
              Text('校园网').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('流量与余额').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 14, bottom: 14 })
            .border({ width: { bottom: 1 }, color: this.p().outlineVariant })
            .onClick(() => { this.push(PAGE_NET); })

            Row() {
              Text('NFC 校园卡').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('只读诊断与贴卡即用').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 14, bottom: 14 })
            .accessibilityText('NFC 校园卡，只读诊断与贴卡即用，点按打开')
            .onClick(() => { this.push(PAGE_NFC); })
          }.width('100%').padding({ left: 16, right: 16 })
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          Text('鸿蒙版本版没有设主页 / 排序 / 隐藏页面的能力，这里只列常用页面入口。')
            .fontSize(11).fontColor(this.p().textPlaceholder)
            .width('100%').padding({ top: 10 })

          if (this.toast.length > 0) {
            Text(this.toast).fontSize(11).fontColor(this.p().stateAttention)
              .width('100%').padding({ top: 8 })
          }
          Text('').height(24)
        }.width('100%').padding({ left: 16, right: 16 }).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
