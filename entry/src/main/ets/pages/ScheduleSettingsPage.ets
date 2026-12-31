/**
 * G07-11 C3 课程表设置。
 * PRD §4 组3 项 3.1–3.4 + 组8 项 8.1–8.3 + 组9 项 9.2–9.3 → 本页
 *
 * 跨页单例只订阅：`STORAGE_TERM` 用 @StorageLink（不建本地副本）；
 * 课程配色族沿用 CourseColorFamilyStore，主题写入仍只在 C2。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { TermStore, STORAGE_TERM, splitTermsByRecentYears } from '../data/TermStore.ts';
import type { TermSplit } from '../data/TermStore.ts';
import { SchoolService } from '../service/SchoolService.ts';
import { TimeTableStore } from '../data/TimeTableStore.ts';
import {
  loadScheduleDisplay, saveScheduleDisplayFlag,
  ScheduleDisplayFlags, defaultScheduleDisplay,
  KEY_SHOW_BORDER, KEY_SHOW_DIVIDER, KEY_SHOW_SATURDAY, KEY_SHOW_SUNDAY,
  KEY_SHOW_HIGHLIGHT_TODAY, KEY_SHOW_CURRENT_TIME, KEY_SHOW_EXAM_INFO
} from '../data/ScheduleDisplayStore.ts';
import {
  CourseColorFamily, ALL_COURSE_FAMILIES, courseFamilyLabel, DEFAULT_COURSE_FAMILY
} from '../core/theme/CoursePalette.ts';
import { loadCourseFamily, saveCourseFamily } from '../data/CourseColorFamilyStore.ts';
import { PAGE_TIME_TABLE, PAGE_OVERLAY } from '../corelogic/SearchNav.ts';
import { switchA11y } from '../corelogic/A11yText.ts';
import { info, warn } from '../core/log/BitLog.ts';

/** 近期学期保留学年数（与搬迁前一致）。 */
const RECENT_TERM_YEARS: number = 3;

@Entry
@Component
struct ScheduleSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @StorageLink(STORAGE_TERM) termOverride: string = '';
  @State termList: string[] = [];
  @State termBusy: boolean = false;
  @State termMsg: string = '';
  @State termExpanded: boolean = false;
  @State displayFlags: ScheduleDisplayFlags = defaultScheduleDisplay();
  @State courseFamily: CourseColorFamily = DEFAULT_COURSE_FAMILY;
  @State familyPickerOpen: boolean = false;
  @State ttCustom: boolean = false;
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.loadDisplayFlags();
    void this.loadTermList();
    void this.loadLocalCourseFamily();
    void this.loadTtCustom();
  }

  private async loadDisplayFlags(): Promise<void> {
    try {
      this.displayFlags = await loadScheduleDisplay();
    } catch (e) {
      warn('ScheduleSettings display flags fail: ' + JSON.stringify(e));
    }
  }

  /**
   * 写单个显示开关（**唯一写通路**，e-2：不新增第二个存储入口）。
   *
   * ⚠️ X-2：原来没有 try/catch —— 写盘失败时 toast 仍显示「已保存」，用户以为生效了。
   *    现在失败如实说「没生效」，并**回读真实值**：`loadDisplayFlags()` 整体替换
   *    `@State displayFlags`（新对象）⇒ 该行重建 ⇒ `Toggle.isOn` 按真实值重新初始化，
   *    复选框视觉回弹，不会停在假状态。
   */
  private async toggleDisplayFlag(key: string, value: boolean): Promise<void> {
    try {
      await saveScheduleDisplayFlag(key, value);
      await this.loadDisplayFlags();
      this.toast = '已保存，切回课表生效';
    } catch (e) {
      this.toast = '保存失败，这次切换没生效：' + (e as Error).message;
      await this.loadDisplayFlags();   // 回读真实值：让 Checkbox 回弹，不停在假状态
      warn('ScheduleSettings save flag fail: ' + JSON.stringify(e));
    }
  }

  private async loadLocalCourseFamily(): Promise<void> {
    try {
      this.courseFamily = await loadCourseFamily();
    } catch (e) {
      warn('ScheduleSettings course family fail: ' + JSON.stringify(e));
    }
  }

  private async loadTtCustom(): Promise<void> {
    try {
      this.ttCustom = await TimeTableStore.isCustom();
    } catch (e) {
      this.ttCustom = false;
    }
  }

  /** 拉学期列表：进页一次 + 用户点「重新读取学期列表」；异步失败如实上屏。 */
  private async loadTermList(): Promise<void> {
    if (this.termBusy) {
      return;
    }
    this.termBusy = true;
    this.termMsg = '';
    try {
      const ctx: Context = getContext(this) as Context;
      const list: string[] = await SchoolService.getTermList(ctx);
      this.termList = list;
      if (list.length === 0) {
        this.termMsg = '教务没有返回任何学期';
      }
      info('ScheduleSettings termList=' + list.length);
    } catch (e) {
      this.termMsg = '取不到学期列表（' + (e as Error).message + '）';
      warn('ScheduleSettings termList fail: ' + JSON.stringify(e));
    }
    this.termBusy = false;
  }

  /** 切学期（'' = 跟随教务）；只写共享 TermStore，AppStorage 广播课表页自重载。 */
  private async changeTerm(value: string): Promise<void> {
    if (value === this.termOverride) {
      return;
    }
    try {
      const ctx: Context = getContext(this) as Context;
      await TermStore.set(ctx, value);
      this.termMsg = value.length > 0 ? '已切到 ' + value : '已恢复跟随教务';
      info('ScheduleSettings term -> ' + (value.length > 0 ? value : '(follow)'));
    } catch (e) {
      this.termMsg = '保存学期失败（' + (e as Error).message + '）';
      warn('ScheduleSettings changeTerm fail: ' + JSON.stringify(e));
    }
  }

  private termSplit(): TermSplit {
    return splitTermsByRecentYears(this.termList, RECENT_TERM_YEARS);
  }

  private visibleTerms(): string[] {
    const split: TermSplit = this.termSplit();
    const collapsed: string[] = split.recent.slice();
    if (this.termOverride.length > 0 && !split.recent.includes(this.termOverride)) {
      collapsed.push(this.termOverride);
    }
    return this.termExpanded ? split.recent.concat(split.old) : collapsed;
  }

  private oldTermCount(): number {
    return this.termSplit().old.length;
  }

  private async pickCourseFamily(f: CourseColorFamily): Promise<void> {
    this.courseFamily = f;
    this.familyPickerOpen = false;
    try {
      await saveCourseFamily(f);
      this.toast = '课程配色：' + courseFamilyLabel(f);
    } catch (e) {
      this.toast = '保存失败：' + (e as Error).message;
      warn('ScheduleSettings save course family fail: ' + JSON.stringify(e));
    }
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

  @Builder
  termChip(label: string, value: string) {
    // 纸墨重设计 2026-12-26：筛选项 chip 按 R4（选中 primary 底 onPrimary 字 / 未选 surface2 底 onSurfaceVariant 字，
    // r8 高 32 左右 12 无描边）。selected 判定与 changeTerm 回调原样不动。
    Text(label).fontSize(13)
      .fontColor(this.termOverride === value ? this.p().onPrimary : this.p().onSurfaceVariant)
      .backgroundColor(this.termOverride === value ? this.p().primary : this.p().surface2)
      .borderRadius(8).height(32).padding({ left: 12, right: 12 })
      .margin({ right: 8, bottom: 8 })
      .onClick(() => { this.changeTerm(value); })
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
        Text('课程表设置')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('学期')
          Column() {
            Row() {
              Text('当前学期').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.termOverride.length > 0 ? this.termOverride : '跟随教务')
                .fontSize(13).fontColor(this.p().textPlaceholder)
              if (this.termBusy) {
                LoadingProgress().width(16).height(16)
                  .color(this.p().primary).margin({ left: 6 })
              }
            }.width('100%').padding({ bottom: 10 })

            if (this.termList.length > 0) {
              Flex({ wrap: FlexWrap.Wrap }) {
                this.termChip('跟随教务', '')
                ForEach(this.visibleTerms(), (t: string) => {
                  this.termChip(t, t)
                }, (t: string) => 'term_' + t)
              }.width('100%')
              if (this.oldTermCount() > 0) {
                Text(this.termExpanded
                  ? '收起旧学期'
                  : '展开旧学期（更早的 ' + this.oldTermCount().toString() + ' 个）')
                  .fontSize(11).fontColor(this.p().primary)
                  .width('100%').margin({ top: 6 })
                  .onClick(() => { this.termExpanded = !this.termExpanded; })
              }
            } else {
              Text(this.termMsg.length > 0 ? this.termMsg : '正在读取学期列表…')
                .fontSize(11).fontColor(this.p().onSurfaceVariant).width('100%')
            }
            if (this.termList.length > 0 && this.termMsg.length > 0) {
              Text(this.termMsg).fontSize(11).fontColor(this.p().onSurfaceVariant)
                .width('100%').padding({ top: 4 })
            }
            if (this.termList.length === 0 && !this.termBusy && this.termMsg.length === 0) {
              Button('重新读取学期列表').fontSize(14).fontWeight(FontWeight.Medium)
                .height(44).margin({ top: 6 })
                .width('100%').backgroundColor(this.p().primary)
                .fontColor(this.p().onPrimary).borderRadius(10)
                .onClick(() => { this.loadTermList(); })
            }
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          this.groupTitle('课表显示')
          Column() {
            Row() {
              Text('课程卡边框').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('课程块四周细边框，默认关').fontSize(11).fontColor(this.p().textPlaceholder)
              Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showBorder })
                .accessibilityText(switchA11y('课程卡边框', this.displayFlags.showBorder))
                .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_BORDER, on); })
            }.width('100%').padding({ bottom: 10 })
            Row() {
              Text('网格分隔线').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('空格的横竖细线，默认开').fontSize(11).fontColor(this.p().textPlaceholder)
              Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showDivider })
                .accessibilityText(switchA11y('网格分隔线', this.displayFlags.showDivider))
                .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_DIVIDER, on); })
            }.width('100%')

            // ── S05-e：课表显示 4 行（周末两键同行 + 今日/时间线/考试各一行）──
            // ⚠️ 周末两枚 Checkbox **必须独立**（a-3 / A7）：合并成「显示周末」写两键会与
            //    Android 数据语义分叉（用户在 Android 只关周日，鸿蒙读出来会被覆盖成两天都关）。
            Row() {
              Row() {
                Text('显示周六').fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showSaturday })
                  .accessibilityText(switchA11y('显示周六', this.displayFlags.showSaturday))
                  .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_SATURDAY, on); })
              }.layoutWeight(1)
              Row() {
                Text('显示周日').fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().onSurface).layoutWeight(1)
                Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showSunday })
                  .accessibilityText(switchA11y('显示周日', this.displayFlags.showSunday))
                  .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_SUNDAY, on); })
              }.layoutWeight(1)
            }.width('100%').padding({ top: 10 })
            Text('两个开关独立；关掉的列不出现在网格里（默认都开）')
              .fontSize(11).fontColor(this.p().textPlaceholder).width('100%').padding({ top: 2 })

            Row() {
              Text('高亮今天').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('今天那列加底色，默认开').fontSize(11).fontColor(this.p().textPlaceholder)
              Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showHighlightToday })
                .accessibilityText(switchA11y('高亮今天', this.displayFlags.showHighlightToday))
                .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_HIGHLIGHT_TODAY, on); })
            }.width('100%').padding({ top: 10 })

            Row() {
              Text('当前时间线').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('网格里一条横线标出现在上到哪儿，默认开').fontSize(11).fontColor(this.p().textPlaceholder)
              Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showCurrentTime })
                .accessibilityText(switchA11y('当前时间线', this.displayFlags.showCurrentTime))
                .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_CURRENT_TIME, on); })
            }.width('100%').padding({ top: 10 })

            Row() {
              Text('考试色块').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Toggle({ type: ToggleType.Checkbox, isOn: this.displayFlags.showExamInfo })
                .accessibilityText(switchA11y('考试色块', this.displayFlags.showExamInfo))
                .onChange((on: boolean) => { this.toggleDisplayFlag(KEY_SHOW_EXAM_INFO, on); })
            }.width('100%').padding({ top: 10 })
            // 说明文字单独一行：与「显示周六」行同写法。若留在 Row 里，长文案会把标题
            // 挤成一字一行的竖排（实测 40px 宽，标题被压成 4 行）。
            Text('本周考试画成色块；关掉不影响「考试」页列表，默认开')
              .fontSize(11).fontColor(this.p().textPlaceholder).width('100%').padding({ top: 2 })

            Row() {
              Text('课程配色').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(courseFamilyLabel(this.courseFamily)).fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .border({ width: { top: 0.5 }, color: this.p().outlineVariant })
            .onClick(() => { this.familyPickerOpen = !this.familyPickerOpen; })
            if (this.familyPickerOpen) {
              Column() {
                ForEach(ALL_COURSE_FAMILIES, (f: CourseColorFamily) => {
                  Row() {
                    Text(courseFamilyLabel(f)).fontSize(13)
                      .fontColor(f === this.courseFamily ? this.p().primary : this.p().onSurface)
                      .layoutWeight(1)
                    if (f === this.courseFamily) {
                      Text('✓').fontSize(13).fontColor(this.p().primary)
                    }
                  }.width('100%').padding({ top: 8, bottom: 8 })
                  .border({ width: { bottom: 0.5 }, color: this.p().outlineVariant })
                  .onClick(() => { this.pickCourseFamily(f); })
                }, (f: CourseColorFamily) => 'cf_' + f)
              }.width('100%').margin({ top: 8 })
            }
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          this.groupTitle('查找')
          Column() {
            Row() {
              Text('作息时间').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.ttCustom ? '自定义' : '学校官方').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ bottom: 10 })
            .onClick(() => { this.push(PAGE_TIME_TABLE); })

            Row() {
              Text('手动改课表').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('改 / 藏 / 新增').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%')
            .onClick(() => { this.push(PAGE_OVERLAY); })
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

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
