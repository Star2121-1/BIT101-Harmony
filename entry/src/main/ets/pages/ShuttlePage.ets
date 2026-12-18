/**
 * 校园班车时刻（2026-12-18 纸墨重设计）
 *
 * 逻辑全在 `corelogic/ShuttleLogic.ts`（1:1 移植，时刻表逐条抄自站牌实拍），本页只展示。
 *
 * 纸墨重设计要点（方案「C 为骨 + A/B 克制」）：
 * - 去掉整块浅橙 `primaryContainer` 的「下一班大卡」：改为纸面上的大字（44vp 墨字 +
 *   强调色「N 分钟后」），只用 1vp 细线收底 —— 一屏只允许一个主色实心，不靠大色块撑重点；
 * - 两行「描边胶囊 chip」→ 下划线分段（选中 = 2vp 强调色短条 + 墨字，未选 = 淡墨字），
 *   与顶栏页签同一套「选中」语言；
 * - 时刻表：小时列固定 42vp、分钟列固定 46vp（`tnum` 等宽对齐）；下一班分钟加粗 + 强调色；
 *   已发车分钟改用 `textPlaceholder` 实色（旧版 `onSurfaceVariant @ 0.45α` 实测对比 ≈2.4:1，不达标）；
 * - 免责说明保留全部原文，降为 11vp 淡墨 + 顶部 1vp 细线。
 *
 * 与原版的差异（如实记录）：原版是「课表」区内的顶部 tab，无页头；鸿蒙侧是 Index 内的页签，
 * 保留页头标题（嵌入态显示大标题「校园班车」）。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { joinA11y } from '../corelogic/A11yText.ts';
import type { HourGroup } from '../corelogic/ShuttleLogic.ts';
import {
  Stop, DayType,
  stopLabel, dayTypeLabel, dayTypeOf, timetable, nextDeparture, countdownText, fmtDeparture,
  groupByHour, minuteText
} from '../corelogic/ShuttleLogic.ts';

/**
 * 下划线分段项（纸墨重设计：替代原 M3 FilterChip 描边胶囊）。
 * - 选中：墨字 Medium + 底部 2vp 强调色短条；
 * - 未选：淡墨字，无底无框；
 * - 高 48（整块可点，触控 ≥48），宽度随文字。
 */
@Component
struct ShuttleChip {
  @StorageLink(STORAGE_DARK) private isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  /** ⚠️ 必须 @Prop：普通成员只在创建时取一次父组件值，父组件后续变化不同步 ——
   *  实测症状：点 chip 切换站点/版本后，下方时刻表变了，但 chip 高亮不变。 */
  @Prop label: string = '';
  @Prop selected: boolean = false;
  marginLeft: number = 0;
  onTap: () => void = () => {};

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Text(this.label)
          .fontSize(14)
          .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.selected ? this.p().onSurface : this.p().textPlaceholder)
          .maxLines(1)
      }
      .height(48)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 2, right: 2 })

      Row()
        .width('100%')
        .height(2)
        .borderRadius(1)
        .backgroundColor(this.selected ? this.p().primary : Color.Transparent)
    }
    .margin({ left: this.marginLeft })
    .stateStyles({
      pressed: {
        .opacity(0.6)
      }
    })
    .animation({ duration: 80, curve: Curve.EaseOut })
    // 选中态只说颜色读屏听不出来，必须念出来
    .accessibilityText(joinA11y([this.label, this.selected ? '已选中' : '未选中']))
    .onClick(() => {
      this.onTap();
    })
  }
}

@Entry
@Component
export struct ShuttlePage {
  /** true = 被外壳（底部 tab）嵌入：不渲染返回键（原版这些是 pager 页签，没有页面级返回）。 */
  isEmbedded: boolean = false;

  /** 订阅全局深浅色（由设置页切换、AppStorage 广播）。 */
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State stop: string = Stop.LIBRARY;
  /** 自动按星期推出来的日类型（未手动覆盖时用）。 */
  @State autoDayType: string = DayType.WORKDAY;
  /** 手动覆盖（空 = 用自动值；对齐原版 override == null）。 */
  @State manualDayType: string = '';
  /** 「现在」的快照：分钟数。倒计时、已发车淡色、还剩班次都基于同一份（同口径，不各算各的）。 */
  @State nowMinutes: number = 0;
  /** 下一班；-1 = 今天已发完。 */
  @State nextAt: number = -1;
  @State nextIn: number = 0;
  @State nextRemaining: number = 0;
  @State nextSeq: number = 0;
  @State totalCount: number = 0;
  @State hourGroups: HourGroup[] = [];

  private timer: number = -1;

  aboutToAppear(): void {
    this.refresh();
    // 原版 LaunchedEffect(active)：页面在场时每 20s 刷一次「现在」
    // （比整分钟细一点，切页回来也不会停太久）
    this.timer = setInterval(() => {
      this.refresh();
    }, 20000);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  /** 当前生效的日类型（手动优先）。 */
  private effectiveDayType(): DayType {
    return this.manualDayType.length > 0
      ? (this.manualDayType === DayType.WORKDAY ? DayType.WORKDAY : DayType.WEEKEND_HOLIDAY)
      : (this.autoDayType === DayType.WORKDAY ? DayType.WORKDAY : DayType.WEEKEND_HOLIDAY);
  }

  private refresh(): void {
    const d: Date = new Date();
    const todayEpoch: number =
      Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86400000);
    this.autoDayType = dayTypeOf(todayEpoch);
    const now: number = d.getHours() * 60 + d.getMinutes();
    this.nowMinutes = now;

    const st: Stop = this.stop === Stop.METRO ? Stop.METRO : Stop.LIBRARY;
    const dt: DayType = this.effectiveDayType();
    const list: number[] = timetable(st, dt);
    this.totalCount = list.length;

    const nx = nextDeparture(st, dt, now);
    if (nx === null) {
      this.nextAt = -1;
      this.nextIn = 0;
      this.nextRemaining = 0;
      this.nextSeq = 0;
    } else {
      this.nextAt = nx.at;
      this.nextIn = nx.inMinutes;
      this.nextRemaining = nx.remaining;
      this.nextSeq = nx.sequence;
    }

    // 按小时分组（提纯在 ShuttleLogic.groupByHour，有单测：同小时合并 + 组间升序）
    this.hourGroups = groupByHour(list);
  }

  private switchStop(s: string): void {
    this.stop = s;
    this.refresh();
  }

  /** 手动覆盖日类型；传 DayType.WORKDAY/WEEKEND_HOLIDAY 之外的即视为取消覆盖（回自动）。 */
  private switchDayType(dt: string): void {
    this.manualDayType = dt;
    this.refresh();
  }

  /**
   * 「自动 · 工作日」chip 的标签。
   * ⚠️ 口径：跟着**自动判定值**（autoDayType）走，不跟手动覆盖走 ——
   * 原版 `"自动 · ${autoDayType.label}"` 用的就是 autoDayType：用户手动切到周末时，
   * 这个 chip 仍显示「自动 · 工作日」，提示「不覆盖的话本来是工作日」。
   */
  private autoChipLabel(): string {
    return '自动 · ' + dayTypeLabel(this.autoDayType === DayType.WORKDAY
      ? DayType.WORKDAY : DayType.WEEKEND_HOLIDAY);
  }

  /**
   * 已发车分钟 = 淡墨实色 `textPlaceholder`（≥4.9:1），未发车 = 墨字；
   * 下一班 = 强调色 + 加粗（颜色之外的第二编码：字重）。
   * 判定与「下一班」同用 this.nowMinutes 一份快照 —— 不会出现「卡说还有 2 班、分钟行全灰」的分裂。
   */
  private minuteColor(t: number): string {
    const tk: GridTokens = this.p();
    if (t === this.nextAt) {
      return tk.primary;
    }
    return t < this.nowMinutes ? tk.textPlaceholder : tk.onSurface;
  }

  /** 当前配色（语义色见 core/theme/GridTokens.ts）。 */
  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 小节标题（11vp 淡墨 + 字距，栏目名语气）。 */
  @Builder
  sectionLabel(text: string, topMargin: number) {
    Column() {
      Text(text)
        .fontSize(11)
        .fontColor(this.p().textPlaceholder)
        .letterSpacing(0.6)
        .width('100%')
        .textAlign(TextAlign.Start)
        .padding({ bottom: 2 })
    }
    .width('100%')
    .margin({ top: topMargin })
  }

  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;

  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    // 内嵌在 Index 里时外壳已避让，这里必须为 0，否则被压两次。
    if (this.isEmbedded) {
      return { top: 0, bottom: 0, left: 0, right: 0 };
    }
    return { top: this.topInset, bottom: this.bottomInset, left: this.leftInset, right: this.rightInset };
  }


  build() {
    Column() {
      // ── 页头：大标题「校园班车」（独立页保留返回） ──
      Row() {
        if (!this.isEmbedded) {
          Column() {
            Text('‹')
              .fontSize(24).fontColor(this.p().primary)
          }
          .width(44).height(44).justifyContent(FlexAlign.Center)
          .accessibilityText('返回')
          .onClick(() => {
            router.back();
          })
        }
        Text('校园班车')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: this.isEmbedded ? 0 : 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56).padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          // ── 发车站点（下划线分段） ──
          this.sectionLabel('发车站点', 0)
          // ⚠️ 用 Flex + wrap：手机宽 408vp，「良乡大学城北（地铁站）」这种长标签
          // 在原版（平板 750vp）同一行放得下，手机上会顶出屏幕外（2026-10-26 实机）。
          Flex({ wrap: FlexWrap.Wrap }) {
            ShuttleChip({
              label: stopLabel(Stop.LIBRARY),
              selected: this.stop === Stop.LIBRARY,
              marginLeft: 0,
              onTap: () => {
                this.switchStop(Stop.LIBRARY);
              }
            })
            ShuttleChip({
              label: stopLabel(Stop.METRO),
              selected: this.stop === Stop.METRO,
              marginLeft: 16,
              onTap: () => {
                this.switchStop(Stop.METRO);
              }
            })
          }
          .width('100%')

          // ── 时刻表版本（站牌上就是两套） ──
          this.sectionLabel('时刻表版本（站牌上就是两套）', 12)
          Row() {
            ShuttleChip({
              label: this.autoChipLabel(),
              selected: this.manualDayType.length === 0,
              marginLeft: 0,
              onTap: () => {
                this.switchDayType('');
              }
            })
            ShuttleChip({
              label: dayTypeLabel(DayType.WORKDAY),
              selected: this.manualDayType === DayType.WORKDAY,
              marginLeft: 16,
              onTap: () => {
                this.switchDayType(DayType.WORKDAY);
              }
            })
            ShuttleChip({
              label: dayTypeLabel(DayType.WEEKEND_HOLIDAY),
              selected: this.manualDayType === DayType.WEEKEND_HOLIDAY,
              marginLeft: 16,
              onTap: () => {
                this.switchDayType(DayType.WEEKEND_HOLIDAY);
              }
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          // ── 下一班（纸面 hero：44 墨字 + 强调色倒计时；去掉了整块浅橙大卡） ──
          Column() {
            if (this.nextAt < 0) {
              Text('今天的车已发完')
                .fontSize(20).fontWeight(FontWeight.Bold)
                .fontColor(this.p().onSurface)
                .width('100%')
              Text('末班 ' + (this.stop === Stop.METRO ? '22:40' : '22:30') + ' 已过，明天见')
                .fontSize(13)
                .fontColor(this.p().onSurfaceVariant)
                .width('100%').margin({ top: 4 })
            } else {
              Text('下一班 · ' + stopLabel(this.stop === Stop.METRO ? Stop.METRO : Stop.LIBRARY))
                .fontSize(11)
                .fontColor(this.p().textPlaceholder)
                .letterSpacing(0.6)
                .width('100%')
              Row() {
                Text(fmtDeparture(this.nextAt))
                  .fontSize(44).fontWeight(FontWeight.Bold)
                  .fontFeature('tnum')
                  .fontColor(this.p().onSurface)
                Text(countdownText(this.nextIn))
                  .fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().primary)
                  .margin({ left: 12, bottom: 8 })
              }
              .width('100%')
              .margin({ top: 2 })
              .alignItems(VerticalAlign.Bottom)
              Text('今天还剩 ' + this.nextRemaining + ' 班 · 这是第 ' + this.nextSeq + ' 班')
                .fontSize(12)
                .fontColor(this.p().onSurfaceVariant)
                .width('100%').margin({ top: 4 })
            }
          }
          .width('100%')
          .padding({ top: 14, bottom: 14 })
          .margin({ top: 8 })
          .border({ width: { bottom: 1 }, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          // ── 今日班次（按小时分组 —— 跟站牌上的排法一致，比竖着列 39 行好扫） ──
          // ⚠️ 不能用 this.sectionLabel('今日班次（' + 状态 + '）')：@Builder 的按值参数
          //    在 ArkUI 里不随状态刷新 —— 实测切「周末及节假日」后 chip 高亮与下方班次都变了，
          //    标题仍停在「工作日 · 共 39 班」。动态文案必须内联（或读状态的 Builder）。
          Column() {
            Text('今日班次（' + dayTypeLabel(this.effectiveDayType()) +
              ' · 共 ' + this.totalCount + ' 班）')
              .fontSize(11)
              .fontColor(this.p().textPlaceholder)
              .letterSpacing(0.6)
              .width('100%')
              .textAlign(TextAlign.Start)
              .padding({ bottom: 4 })
          }
          .width('100%')
          .margin({ top: 14 })
          ForEach(this.hourGroups, (g: HourGroup) => {
            Row() {
              Text(g.hour + ' 时')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurfaceVariant)
                .width(42)
              ForEach(g.minutes, (t: number, idx: number) => {
                Text(minuteText(t))
                  .fontSize(15)
                  .fontFeature('tnum')
                  .fontWeight(t === this.nextAt ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.minuteColor(t))
                  .width(46)
              }, (t: number) => 'm_' + t)
            }
            .width('100%')
            .padding({ top: 3, bottom: 3 })
            .alignItems(VerticalAlign.Top)
          }, (g: HourGroup) => 'h_' + g.hour)

          // ── 数据来源与免责（站牌原文口径，一条不删） ──
          Text('数据来源：站点站牌（2026-09-27 抄录）。工作日 39 班 / 周末及节假日 50 班。\n' +
            '⚠️ 法定节假日与调休 App 判断不了，请手动切上面的版本；寒暑假发车时间可能调整，以 i北理 为准。\n' +
            '东校区南门可以中途上车，但那里没有固定发车时间，在门口等即可。\n' +
            '摆渡车刷校园卡免费，不需要预约。')
            .fontSize(11)
            .lineHeight(17)
            .fontColor(this.p().textPlaceholder)
            .width('100%')
            .margin({ top: 18 })
            .padding({ top: 12 })
            .border({ width: { top: 1 }, color: this.p().outlineVariant })
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 24 })
      }
      .layoutWeight(1)
      // ⚠️ 顶对齐必须挂 Scroll 自身：加在内层 Column 上不生效（内容不足一屏会被垂直居中）
      .align(Alignment.Top)
      .width('100%')
      .scrollBar(BarState.Auto)
    }
    .width('100%').height('100%')
    .backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
