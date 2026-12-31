/**
 * 教学调整列表页（P3）：把「哪天放假、哪天补周几的课」一次说清。
 *
 * 数据源 `TeachingAdjustmentService`（免登录、独立 12h 缓存）。
 * 展示逻辑全在 `TeachingAdjustmentView`（未来升序 / 过去降序 / 补课点明周几 / 脏数据丢弃）。
 *
 * 为什么值得单独一页：课表顶部只放**今天**一条角标（顶栏不能变公告栏），
 * 而「下周三补周一的课」这种事用户需要提前知道 —— 那必须有一处能看到全量。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { TeachingAdjustmentService } from '../service/TeachingAdjustmentService.ts';
import { upcoming, past } from '../corelogic/TeachingAdjustmentView.ts';
import type { AdjustmentItem } from '../corelogic/TeachingAdjustmentView.ts';
import type { AdjustmentEntry } from '../corelogic/TeachingAdjustment.ts';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
export struct TeachingAdjustmentPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State future: AdjustmentItem[] = [];
  @State history: AdjustmentItem[] = [];
  @State status: string = '正在读取…';
  @State busy: boolean = true;

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    this.load(false);
  }

  private async load(force: boolean): Promise<void> {
    this.busy = true;
    try {
      const ta = await TeachingAdjustmentService.load(getContext(this), force);
      const entries: AdjustmentEntry[] = ta.entries;
      const d: Date = new Date();
      const today: number = Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86400000);
      this.future = upcoming(entries, today, 0);
      this.history = past(entries, today, 30);
      if (entries.length === 0) {
        this.status = '教务没有返回教学调整（可能本学期的还没发布）';
      } else {
        this.status = (ta.fromCache ? '来自缓存' : '刚更新') +
          ' · 共 ' + String(entries.length) + ' 条 · 未来 ' + String(this.future.length) + ' 条';
      }
      info('TeachingAdjustmentPage entries=' + entries.length + ' future=' + this.future.length);
    } catch (e) {
      this.status = '读取失败（网络或教务不可用）';
      warn('TeachingAdjustmentPage fail: ' + JSON.stringify(e));
    }
    this.busy = false;
  }

  @Builder
  sectionTitle(text: string) {
    // 纸墨 R3 栏目名：11vp 淡墨 + letterSpacing 0.6（原 12 primary）。
    Text(text)
      .fontSize(11).fontWeight(FontWeight.Medium).letterSpacing(0.6)
      .fontColor(this.tk().textPlaceholder)
      .width('100%').padding({ top: 16, bottom: 6 })
  }

  /**
   * 条目卡描边（纸墨重设计）：**不再整块染色**。
   * 补课/调课 → 白卡 + 左缘 3vp `error` 竖条（真正需要警示的那一类）；其余三边 1vp `outlineVariant`。
   * 放假 → 纯 1vp `outlineVariant` 细线白卡。区分靠「竖条 + 文字层级」，不靠整卡铺色。
   */
  private itemBorder(item: AdjustmentItem): BorderOptions {
    if (item.isMakeUp) {
      return {
        width: { left: 3, top: 1, right: 1, bottom: 1 },
        color: {
          left: this.tk().error,
          top: this.tk().outlineVariant,
          right: this.tk().outlineVariant,
          bottom: this.tk().outlineVariant
        }
      };
    }
    return { width: 1, color: this.tk().outlineVariant };
  }

  @Builder
  itemCard(item: AdjustmentItem) {
    Row() {
      Column() {
        Text(item.dateLabel)
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
        Text(item.title)
          .fontSize(13)
          .fontColor(item.isMakeUp ? this.tk().error : this.tk().onSurfaceVariant)
          .margin({ top: 2 })
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)
      Text(item.isMakeUp ? '补课' : '放假')
        .fontSize(10).fontWeight(FontWeight.Medium)
        .fontColor(item.isMakeUp ? this.tk().error : this.tk().onSurfaceVariant)
        .backgroundColor(this.tk().surface2)
        .borderRadius(6).padding({ left: 8, right: 8, top: 3, bottom: 3 })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .margin({ bottom: 8 })
    .backgroundColor(this.tk().surface)
    .borderRadius(12)
    .border(this.itemBorder(item))
    .accessibilityText(item.dateLabel + '，' + item.title)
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
      // 页头（纸墨重设计 R1）：返回 ‹ 24 号 primary 放 44×44 热区；标题 24/700 左对齐、56 高；
      // 「刷新」改文字钮（13/500 primary，44 高热区），不再用默认灰底胶囊按钮。
      Row() {
        Column() {
          Text('‹')
            .fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => router.back())
        Text('教学安排调整')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
        Column() {
          Text('刷新')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
        }
        .height(44).padding({ left: 12, right: 4 }).justifyContent(FlexAlign.Center)
        .accessibilityText('刷新教学调整')
        .onClick(() => {
          if (!this.busy) {
            this.load(true);
          }
        })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Text(this.status)
        .fontSize(11).fontColor(this.tk().onSurfaceVariant)
        .width('100%').padding({ left: 16, right: 16, bottom: 4 })

      Scroll() {
        Column() {
          if (this.busy) {
            Text('正在读取…')
              .fontSize(13).fontColor(this.tk().onSurfaceVariant)
              .width('100%').padding(24)
          } else {
            if (this.future.length > 0) {
              this.sectionTitle('接下来的调整')
              ForEach(this.future, (it: AdjustmentItem) => {
                this.itemCard(it)
              }, (it: AdjustmentItem) => 'f' + it.day)
            }
            if (this.history.length > 0) {
              this.sectionTitle('已经过去的')
              ForEach(this.history, (it: AdjustmentItem) => {
                this.itemCard(it)
              }, (it: AdjustmentItem) => 'p' + it.day)
            }
            if (this.future.length === 0 && this.history.length === 0) {
              Text('没有可显示的调整条目。')
                .fontSize(13).fontColor(this.tk().onSurfaceVariant)
                .width('100%').padding({ top: 24 })
            }
            Text('说明：放假与补课以教务发布为准；补课日的课表按「被指定那天的星期」上课。')
              .fontSize(10).fontColor(this.tk().textPlaceholder)
              .width('100%').padding({ top: 16, bottom: 24 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Auto)
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
