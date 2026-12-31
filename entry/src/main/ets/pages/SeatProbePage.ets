/**
 * 座位 wire 探针触发页（M9-3 底图 / M9-7 研讨间 / authed 回归）。可整删。
 * - 只读端点：tree / date / subscribe / reneges / seminar / map。
 * - 绝不触发 confirm / cancel（铁律 0.6：有对外副作用的动作只能用户显式点）。
 * - 原始响应落沙箱 `seatprobe-<name>.txt`，hdc file recv 拉回 evidence/。
 */
import { Context } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { SeatProbe, SeatProbeItem } from '../probe/SeatProbe.ts';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';

const DOMAIN: number = 0x00CE;
const TAG: string = 'BIT101SeatProbe';

@Entry
@Component
struct SeatProbePage {
  @State status: string = '尚未运行';
  @State items: SeatProbeItem[] = [];

  private async runProbe(): Promise<void> {
    this.status = '探针运行中（只读端点，约 10 秒）…';
    this.items = [];
    try {
      const ctx: Context = getContext(this) as Context;
      const out: SeatProbeItem[] = await new SeatProbe().run(ctx);
      this.items = out;
      let okCount: number = 0;
      for (let i = 0; i < out.length; i++) {
        if (out[i].ok) okCount++;
      }
      this.status = '探针完成：' + okCount + '/' + out.length + ' 个端点 bizCode=1';
      hilog.info(DOMAIN, TAG, 'probe done ok=%{public}d/%{public}d', okCount, out.length);
    } catch (e) {
      this.status = '❌ 探针异常（已停手，不重试）';
      hilog.error(DOMAIN, TAG, 'probe fatal: %{public}s', JSON.stringify(e));
    }
  }

  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  /** 当前配色（语义色见 core/theme/GridTokens.ts）。 */
  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    return { top: this.topInset, bottom: this.bottomInset, left: this.leftInset, right: this.rightInset };
  }


  build() {
    Column() {
      // 页头（纸墨重设计 2027-01-01 · 批次 D 补漏）：‹ 24 号 primary 放 44×44 热区 + a11y「返回」；
      // 标题 24/700 左对齐；右侧「跑座位探针」默认胶囊 → 文字钮（13/500，高 44 热区）。
      // 探针的只读请求 / 结果条目 / 落盘逻辑一行不动。
      Row() {
        Column() {
          Text('‹')
            .fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('座位 wire 探针')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
        Text('跑座位探针')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
          .height(44).padding({ left: 10, right: 10 }).textAlign(TextAlign.Center)
          .onClick(() => {
            this.runProbe();
          })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 4 })
      .alignItems(VerticalAlign.Center)

      Text('红线：只读端点（tree/date/subscribe/reneges/seminar/map/seat-anon），' +
        '绝不触发预约/取消。未登录时 authed 端点预期 bizCode=10001，这本身也是结论。')
        .fontSize(12).fontColor(this.tk().onSurfaceVariant)
        .padding({ left: 16, right: 16, bottom: 4 })

      Text(this.status).fontSize(13).fontColor(this.tk().onSurface)
        .padding({ left: 16, right: 16, bottom: 4 })

      Scroll() {
        Column() {
          ForEach(this.items, (item: SeatProbeItem) => {
            Column() {
              Text(item.name + ' · HTTP ' + item.httpStatus +
                ' · code ' + item.bizCode + ' · ' + (item.ok ? '✅' : '❌'))
                .fontSize(13).fontWeight(FontWeight.Medium)
              Text(item.note)
                .fontSize(11).fontColor(this.tk().textPlaceholder)
            }.align(Alignment.Start)
              .width('100%').padding({ left: 16, right: 16, top: 6, bottom: 6 })
          }, (item: SeatProbeItem) => item.name)
        }.align(Alignment.Top).width('100%')
      }.align(Alignment.Top).layoutWeight(1)

      Text('raw 全文：files 目录 seatprobe-<name>.txt（hdc file recv 拉回 evidence/）')
        .fontSize(11).fontColor(this.tk().textPlaceholder)
        .padding({ left: 16, right: 16, bottom: 12 })
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
