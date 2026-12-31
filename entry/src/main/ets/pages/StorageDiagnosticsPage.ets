/**
 * G07-11 C10 存储与诊断。
 * PRD §4 组12 项 12.1–12.2 + 开发者选项 D0–D6 → 本页
 *
 * R5：`runDiag()`（教务网络探针 + 写沙箱 jxzx_probe.txt）只在「跑一遍」点击时调用；
 * 开发者选项 default 收起（devOpen=false），探针入口只 push 不执行。
 * 进页 `loadCacheLine()` 是本地 measure，无外网。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { measure as measureCache } from '../data/CacheCleaner.ts';
import { totalBytes, sizeText } from '../corelogic/CacheIndex.ts';
import { JxzxProbe } from '../service/JxzxProbe.ts';
import {
  PAGE_CACHE_CLEAN, PAGE_DIAGNOSTICS, PAGE_CAS_LOGIN_PROBE,
  PAGE_ECLASS_LOGIN, PAGE_CAS_PROBE, PAGE_SEAT_PROBE
} from '../corelogic/SearchNav.ts';
import { warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct StorageDiagnosticsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State cacheLine: string = '';
  /** 开发者选项默认收起（D0）。 */
  @State devOpen: boolean = false;
  @State diagText: string = '';
  /** 局部 busy：只锁本页「跑一遍」。 */
  @State busy: boolean = false;
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.loadCacheLine();
  }

  /** 缓存占用：本地 measure，算不出来显示「未知」，不显示 0 B 骗人。 */
  private async loadCacheLine(): Promise<void> {
    try {
      const list = await measureCache(false);
      const values: number[] = [];
      let items: number = 0;
      for (let i = 0; i < list.length; i++) {
        values.push(list[i].bytes);
        items += list[i].keys.length;
      }
      this.cacheLine = items === 0 ? '暂无缓存' : items + ' 项 · ' + sizeText(totalBytes(values));
    } catch (e) {
      this.cacheLine = '未知';
      warn('StorageDiagnostics cache line fail: ' + JSON.stringify(e));
    }
  }

  /** R5：点击「跑一遍」才发网络探针 + 写沙箱文件（默认收起区内的显式动作）。 */
  private async runDiag(): Promise<void> {
    this.busy = true;
    this.diagText = '诊断中…';
    try {
      const ctx: Context = getContext(this) as Context;
      const report: string = await JxzxProbe.run(ctx);
      this.diagText = report.length > 400
        ? '完成，完整结果见沙箱 jxzx_probe.txt；下方为前 400 字。'
          + report.substring(0, 400) + '…'
        : report;
    } catch (e) {
      this.diagText = '失败：' + JSON.stringify(e);
    }
    this.busy = false;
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
        Text('存储与诊断')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('存储与诊断')
          Column() {
            Row() {
              Text('清理本地缓存').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.cacheLine).fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').accessibilityText('清理本地缓存，' + this.cacheLine)
            .onClick(() => { this.push(PAGE_CACHE_CLEAN); })

            Row() {
              Text('诊断信息').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('反馈问题用').fontSize(11).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 }).accessibilityText('诊断信息，可复制给开发者')
            .onClick(() => { this.push(PAGE_DIAGNOSTICS); })
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          // ── 开发者选项（D0：默认收起）──
          Row() {
            Text('开发者选项').fontSize(11).fontColor(this.p().textPlaceholder)
              .letterSpacing(0.6).layoutWeight(1)
            Text(this.devOpen ? '收起' : '展开')
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.p().primary)
          }.width('100%').height(44).padding({ left: 4, top: 10, bottom: 6 })
          .onClick(() => { this.devOpen = !this.devOpen; })

          if (this.devOpen) {
            Column() {
              Text('M1/M2 的验证件。日常用不到，排查接口问题时才打开。')
                .fontSize(11).fontColor(this.p().textPlaceholder).width('100%')

              Row() {
                Text('教务接口诊断（403 变体矩阵）').fontSize(13)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                // 纸墨重设计 2026-12-26：默认灰底胶囊按钮 → 文字钮（primary 13/Medium，44 高热区）。
                Button('跑一遍')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent)
                  .fontColor(this.busy ? this.p().textDisabled : this.p().primary)
                  .enabled(!this.busy)
                  .onClick(() => { this.runDiag(); })
              }.width('100%').margin({ top: 10 })

              Row() {
                Text('R1 风险闸（CAS 页 Web 组件探测）').fontSize(13)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Button('打开')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent).fontColor(this.p().primary)
                  .onClick(() => { this.push(PAGE_CAS_LOGIN_PROBE); })
              }.width('100%').margin({ top: 8 })

              Row() {
                Text('延河课堂登录（M4-1：Web 登录 → 抽 cookie → 验接口）').fontSize(13)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Button('打开')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent).fontColor(this.p().primary)
                  .onClick(() => { this.push(PAGE_ECLASS_LOGIN); })
              }.width('100%').margin({ top: 8 })

              Row() {
                Text('裸协议探针（阶段A：rcp + AES 自证）').fontSize(13)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Button('打开')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent).fontColor(this.p().primary)
                  .onClick(() => { this.push(PAGE_CAS_PROBE); })
              }.width('100%').margin({ top: 8 })

              Row() {
                Text('座位 wire 探针（map/seminar 字段实测）').fontSize(13)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Button('打开')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent).fontColor(this.p().primary)
                  .onClick(() => { this.push(PAGE_SEAT_PROBE); })
              }.width('100%').margin({ top: 8 })

              if (this.diagText.length > 0) {
                Text(this.diagText).fontSize(11).fontColor(this.p().textPlaceholder)
                  .width('100%').margin({ top: 8 })
              }
            }.width('100%').padding(16)
            .backgroundColor(this.p().surface).borderRadius(12)
            .border({ width: 1, color: this.p().outlineVariant })
            .alignItems(HorizontalAlign.Start)
          }

          if (this.toast.length > 0) {
            Text(this.toast).fontSize(11).fontColor(this.p().stateAttention)
              .width('100%').margin({ top: 10 })
          }
          Text('').height(24)
        }.width('100%').padding({ left: 16, right: 16 }).alignItems(HorizontalAlign.Start)
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
