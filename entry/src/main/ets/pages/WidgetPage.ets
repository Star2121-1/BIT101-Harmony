/**
 * 桌面卡片渲染页（M8）
 *
 * 对照 Android RemoteViews 渲染：
 * - 只使用基础组件：Column、Row、Text、List
 * - 数据经 formBindingData → LocalStorage 注入（官方模式：FormExtensionAbility 调
 *   `formBindingData.createFormBindingData({ widgetPayload: json })`，
 *   卡片页面用 `@LocalStorageProp('widgetPayload')` 收；API 12 起无 getFormBindingData）
 * - 5 页内容按 Tab 切换显示
 *
 * ⚠️ ArkTS 限制（2026-10-22 编译门实录）：
 * - UI 树中不允许局部变量声明（rollup 编译限制）⇒ 派生数据一律走取值方法现算
 * - ForEach 的 keyGenerator 只能单参（双参连环报错）⇒ index 用 indexOf 现取
 * - `Column`/`Row` 是 struct 不是类型，不能作方法返回类型 ⇒ UI 方法一律 @Builder
 * - WidgetLogic 的 WidgetPage（数据类型）与本 struct 同名 ⇒ import 重命名为 WidgetPageData
 */

import { WidgetPage as WidgetPageData, PageKind, ClassState, actionOf } from '../corelogic/WidgetLogic.ts';
import { type WidgetLine, type WidgetAction } from '../corelogic/WidgetLogic.ts';
import { gridTokens, getPaletteName } from '../core/theme/GridTokens.ts';
import { courseColors } from '../core/theme/CoursePalette.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { contentIdForKind } from '../corelogic/WidgetDeepLink.ts';
import { warn } from '../core/log/BitLog.ts';

/** 卡片的 router 动作参数（显式接口：ArkTS 不接受对象字面量当类型）。 */
interface CardRouterParams {
  bit101Content: string;
  /** F03：条目级定位键（DDL uid / 课程名 / 考试名 / 动态 id），无条目时省略。 */
  bit101Focus?: string;
  /** F06：座位页的任务 id（卡片点击只带目标，不直接预约）。 */
  bit101QuickReserve?: string;
}

/** `postCardAction` 的 router 动作。 */
interface CardRouterAction {
  action: string;
  bundleName: string;
  abilityName: string;
  params: CardRouterParams;
}

/** F12：message 动作的参数（显式 interface，ArkTS 不接受对象字面量当类型）。 */
interface CardMessageParams {
  refresh: string;
}

/** `postCardAction` 的 message 动作（F12：卡片上点「↻」请求一次受配额约束的刷新）。 */
interface CardMessageAction {
  action: string;
  params: CardMessageParams;
}

// ── 卡片主组件 ─────────────────────────────────────────────────────────────

@Entry
@Component
struct WidgetPage {
  // 卡片数据（FormExtensionAbility 经 formBindingData 注入 LocalStorage）
  @LocalStorageProp('widgetPayload') widgetPayload: string = '';
  /**
   * 主题（由 FormExtension 随 binding data 下发）。
   * ⚠️ 卡片是独立进程，读不到主进程的 `AppStorage`，所以 palette/深色必须由扩展
   *   算好传进来；以前这里写死深绿 #1A7F37 + 白底，和 App 的三套配色完全不搭
   *   （2026-10-27 真机对照后改）。
   */
  @LocalStorageProp('widgetPalette') widgetPalette: string = 'brand';
  @LocalStorageProp('widgetDark') widgetDark: boolean = false;
  /**
   * F12：卡片尺寸。⚠️ 平台差异如实说明：`form_dimension` 由 `onUpdateForm` 的 wantParams
   * 尽力而为读取，**部分机型/发行版不下发**，此时为空串 ⇒ 走标准（4*4）字号布局。
   * 2*2（值含 `2x2` / `2*2`）才启用小字号。ArkTS 卡片不支持 Scroll/Scroller，
   * 所以不做横向滚动兜底，改以「小字号 + 等分宽度 + 单行省略号」保证 2*2 不溢出。
   */
  @LocalStorageProp('widgetDimension') widgetDimension: string = '';
  @State private currentTabIndex: number = 0;
  /** F03：最近点中的条目键（行 onClick 先写它再 openApp，深链带上做条目级定位）。 */
  @State private tappedFocus: string = '';

  /** 5 个页面名称（对应 PageKind） */
  private readonly tabLabels: string[] = ['课程', 'DDL', '动态', '座位', '自习'];

  private tk(): GridTokens {
    return gridTokens(this.widgetDark, getPaletteName(this.widgetPalette));
  }

  /**
   * 现取现解析（铁律 0.8：卡片数据可能晚于 aboutToAppear 到达，不缓存派生）。
   * 解析失败或空 ⇒ 空态（卡片界面保持干净，不报错）。
   */
  private shownPages(): WidgetPageData[] {
    if (this.widgetPayload.length === 0) {
      return [];
    }
    try {
      const parsed: WidgetPageData[] = JSON.parse(this.widgetPayload);
      if (Array.isArray(parsed)) {
        return parsed;
      }
    } catch (e) {
      // 解析失败按空处理
    }
    return [];
  }

  /** 当前页（越界返回 null，由调用方兜底）。 */
  private currentPage(): WidgetPageData | null {
    const pages: WidgetPageData[] = this.shownPages();
    const idx: number = this.currentTabIndex;
    // ⚠️ 下标必须同时挡负数：2026-10-31 真机实锤，页签点击曾把下标写成 -1，
    //    这里只挡了「大于等于长度」，于是返回 undefined ⇒ 内容区更新时抛错、停在上一次的页面。
    if (idx < 0 || idx >= pages.length) {
      return null;
    }
    return pages[idx];
  }

  /**
   * F07：卡片渲染环境不支持 Scroller/Scroll（编译门 11706006），
   * 改用**数据裁剪**实现「首屏定位当前时段」：课程页从逻辑层算好的
   * `page.scrollTo` 下标起切片，让当前时段排首行；其余页原样。
   * 逻辑层 WidgetLogic.scrollTo 字段与语义不变，卡片只消费它。
   */
  private shownLines(): WidgetLine[] {
    const page: WidgetPageData | null = this.currentPage();
    if (page === null) {
      return [];
    }
    if (page.kind !== PageKind.COURSE) {
      return page.items;
    }
    const from: number = page.scrollTo;
    if (from <= 0 || from >= page.items.length) {
      return page.items;
    }
    return page.items.slice(from);
  }

  /** 当前页空态文案（页自带 emptyText 优先，否则「暂无数据」）。 */
  private currentEmptyText(): string {
    const page: WidgetPageData | null = this.currentPage();
    if (page !== null && page.emptyText.length > 0) {
      return page.emptyText;
    }
    return '暂无数据';
  }

  /** 当前页页脚（null/空串都不渲染）。 */
  private currentFooter(): string | null {
    const page: WidgetPageData | null = this.currentPage();
    if (page === null) {
      return null;
    }
    return page.footer;
  }

  /** 当前页页脚文本（无页脚 = 空串；UI 判长度用，避免可空串进 Text）。 */
  private currentFooterText(): string {
    const footer: string | null = this.currentFooter();
    if (footer !== null && footer.length > 0) {
      return footer;
    }
    return '';
  }

  /** 当前页底部动作（登录/一键预约/立即预约）；逻辑层 actionOf 是唯一判据，UI 不再另判。 */
  private action(): WidgetAction | null {
    const p: WidgetPageData | null = this.currentPage();
    return p === null ? null : actionOf(p);
  }

  /** 动作按钮文案（无动作返回空串，UI 判长度）。 */
  private actionLabel(): string {
    const a: WidgetAction | null = this.action();
    return a === null ? '' : a.label;
  }

  /** F06：只有 actionOf 给出 quickReserveTaskId 时才带 want 参数；没有源绝不伪造 taskId。 */
  private openAppWithAction(): void {
    this.tappedFocus = '';
    const a: WidgetAction | null = this.action();
    if (a === null) {
      return;
    }
    const page: WidgetPageData | null = this.currentPage();
    const kind: string = page === null ? 'COURSE' : page.kind;
    const params: CardRouterParams = { bit101Content: contentIdForKind(kind) };
    if (this.tappedFocus.length > 0) {
      params.bit101Focus = this.tappedFocus;
    }
    if (a.quickReserveTaskId !== null && a.quickReserveTaskId.length > 0) {
      // 与 corelogic/WidgetDeepLink.KEY_CARD_RESERVE 同键（显式字段名避免动态下标）
      params.bit101QuickReserve = a.quickReserveTaskId;
    }
    const action: CardRouterAction = {
      action: 'router',
      bundleName: 'cn.bit101.next',
      abilityName: 'EntryAbility',
      params: params
    };
    try {
      postCardAction(this, action);
    } catch (e) {
      warn('widget action fail: ' + JSON.stringify(e));
    }
  }

  /** F07：header 行（「未完成 · 3」/调休说明）只做说明，不渲染成可点条目。 */
  private isHeader(line: WidgetLine): boolean {
    return line.header;
  }

  /** F07：课程行的 ink 只从 CoursePalette 取，非课程行走 onSurface。 */
  private lineInk(line: WidgetLine): string {
    if (line.colorIndex < 0) {
      return this.tk().onSurface;
    }
    return courseColors(line.colorIndex, this.widgetDark).ink;
  }

  /** F12：2*2 小卡片才缩小页签字号；平台不给 form_dimension 时按标准档。 */
  private isSmallWidget(): boolean {
    const d: string = this.widgetDimension.trim().toLowerCase();
    return d.indexOf('2x2') >= 0 || d.indexOf('2*2') >= 0;
  }

  /** F12：小卡片页签字号 8，其余 10（页签等分宽度，避免被挤出卡片）。 */
  private tabFontSize(): number {
    return this.isSmallWidget() ? 8 : 10;
  }

  /** F12：用户点标题栏「↻」→ message 动作；配额闸门在 FormExtension 内，不走这里。 */
  private requestRefresh(): void {
    const params: CardMessageParams = { refresh: '1' };
    const action: CardMessageAction = { action: 'message', params: params };
    try {
      postCardAction(this, action);
    } catch (e) {
      warn('widget refresh message fail: ' + JSON.stringify(e));
    }
  }

  /** 一行的背景色（按高亮态；普通方法才能写分支语句，@Builder 里只放 UI 语法）。 */
  private lineBg(line: WidgetLine): string {
    if (line.highlight === ClassState.ONGOING) {
      // 纸墨三改（2026-12-27）：这是卡片自己的真实配色，不是页面壳 —— 只把旧名 `secondaryContainer`
      // 换成取值完全相同的 `surface2`（亮 #EDEAE3 / 暗 #26231F 两档逐值一致），视觉零变化。
      return this.tk().surface2;
    }
    if (line.highlight === ClassState.UPCOMING) {
      return this.tk().tertiaryContainer;
    }
    return this.tk().surface;
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('BIT101')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tk().onPrimary)
        Blank()
        Text(this.getCurrentDateText())
          .fontSize(11)
          .fontColor(this.tk().onPrimary)
          .opacity(0.8)
        // F12：手动刷新入口。只发 message 通知扩展进程；30min/50 次闸门在 FormExtension。
        Text('↻')
          .fontSize(14)
          .fontColor(this.tk().onPrimary)
          .padding({ left: 6, right: 2 })
          .onClick(() => {
            this.requestRefresh();
          })
      }
      .width('100%')
      .height(36)
      .backgroundColor(this.tk().primary)
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)

      // 页面内容区（5 页 Tab）
      if (this.shownPages().length > 0) {
        Column() {
          // Tab 切换栏（keyGenerator 单参：kind 每类一页，唯一）
          // F12：ArkTS 卡片不支持 Scroll/Scroller（编译门 11706006），2*2 改为
          //     「小字号 + 小内边距 + 等分宽度 + 单行省略号」防溢出；form_dimension 拿不到走标准档。
          Row() {
            ForEach(this.shownPages(), (page: WidgetPageData, index: number) => {
              Text(page.title)
                .fontSize(this.tabFontSize())
                .fontColor(index === this.currentTabIndex
                  ? this.tk().primary : this.tk().onSurfaceVariant)
                .fontWeight(index === this.currentTabIndex ? FontWeight.Bold : FontWeight.Normal)
                .padding({ left: 1, right: 1, top: 4, bottom: 4 })
                // ⚠️ 每个页签等分宽度：2×2 卡片只有 ~160vp 宽，五个两字页签按内容宽度排
                //    会溢出（2026-10-31 真机：座位被切掉一半、自习整块跑到卡片外点不到）。
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                // ⚠️ 不能用 shownPages().indexOf(page)：shownPages 每次现解析 JSON，
                //    数组元素是新对象，indexOf 恒为 -1（2026-10-31 真机实锤：点页签后
                //    内容区不切页、五个页签全变粗）。用 ForEach 给的下标。
                .onClick(() => {
                  this.currentTabIndex = index;
                })
            }, (page: WidgetPageData) => page.kind)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceAround)
          .border({ width: { bottom: 1 } })
          .borderColor(this.tk().outlineVariant)

          // 当前页内容
          this.currentPageView()

          // F06：actionOf 给出的动作键（登录/一键预约/立即预约）。只带目标进 App，
          // 真正的预约必须用户在座位页再点一次「确认」。
          if (this.actionLabel().length > 0) {
            Button(this.actionLabel())
              .width('100%')
              .height(28)
              .fontSize(11)
              .margin({ top: 6 })
              .backgroundColor(this.tk().primary)
              .fontColor(this.tk().onPrimary)
              .onClick(() => {
                this.openAppWithAction();
              })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding(8)
      } else {
        // 空态
        Column() {
          Text('BIT101')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tk().primary)
          Text('桌面卡片')
            .fontSize(12)
            .fontColor(this.tk().onSurfaceVariant)
            .margin({ top: 8 })
          Text('请打开 App 查看完整功能')
            .fontSize(11)
            .fontColor(this.tk().textPlaceholder)
            .margin({ top: 4 })
        }
        .width('100%')
        .height(120)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tk().background)
    .borderRadius(12)
  }

  /** 当前选中页的内容（@Builder：UI 不能作方法返回类型；体内只写 UI 语法，逻辑走方法）。 */
  @Builder
  currentPageView() {
    if (this.currentPage() === null) {
      Column() {
      }
      .width('100%')
      .height(0)
    } else {
      Column() {
        // 列表内容
        if (this.shownLines().length > 0) {
          // ArkTS 卡片只支持基础 List，不能带 scroller；F07 用 shownLines() 裁剪首屏
          List({ space: 4 }) {
            ForEach(this.shownLines(), (line: WidgetLine) => {
              ListItem() {
                this.widgetLine(line)
              }
            }, (line: WidgetLine) => line.lead + '-' + line.main + '-' + line.time)
          }
          .width('100%')
          .layoutWeight(1)
        } else {
          // 空态文本
          Text(this.currentEmptyText())
            .fontSize(11)
            .fontColor(this.tk().onSurfaceVariant)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 20 })
        }

        // 页脚
        if (this.currentFooterText().length > 0) {
          Text(this.currentFooterText())
            .fontSize(9)
            .fontColor(this.tk().textPlaceholder)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 4 })
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
  }

  /** 列表中的一行（@Builder：体内只写 UI 语法，背景色走 lineBg 方法）。 */
  @Builder
  widgetLine(line: WidgetLine) {
    Row() {
      // 时间列
      Column() {
        Text(line.time)
          .fontSize(9)
          .fontColor(this.tk().onSurfaceVariant)
          // ⚠️ 时间文本是 `09:55-12:20`（11 字符），36vp 放不下会折成两行
          //    （2026-10-27 真机卡片实拍：`08:00–2` / `0:55`）。这里钉单行 + 宽度给够。
          .maxLines(1)
          .textAlign(TextAlign.Center)
      }
      .width(54)
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)

      // 主体内容
      Column() {
        Row() {
          // 紧急标记
          if (line.urgent) {
            Text('🔥')
              .fontSize(10)
          }
          Text(line.main)
            .fontSize(12)
            // F07：header 行加粗 + onSurfaceVariant 且不可点；课程行只从 CoursePalette 取 ink。
            .fontColor(this.isHeader(line)
              ? this.tk().onSurfaceVariant
              : (line.muted ? this.tk().textPlaceholder : this.lineInk(line)))
            .fontWeight(this.isHeader(line) ? FontWeight.Bold : FontWeight.Normal)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // 副标题
        if (line.lead.length > 0 || line.trail.length > 0) {
          Text((line.lead.length > 0 ? line.lead : '') + ' ' + (line.trail.length > 0 ? line.trail : ''))
            .fontSize(9)
            .fontColor(this.tk().onSurfaceVariant)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 4, right: 4, top: 2, bottom: 2 })
    }
    .width('100%')
    .height(28)
    .backgroundColor(this.lineBg(line))
    .borderRadius(4)
    .padding({ left: 6 })
    // M8-6：点条目直接落到对应的 App 页签（不是只把 App 拉起来）
    // F03：带 focusKey 做条目级定位（header 行/空行不点，避免落到无关的条目）
    .onClick(() => {
      if (this.isHeader(line) || line.focusKey === null || line.focusKey.length === 0) {
        return;
      }
      this.tappedFocus = line.focusKey;
      this.openApp();
    })
  }

  /**
   * 卡片 → 主 App 的深链（M8-6）。
   *
   * 用 `postCardAction` 的 `router` 动作把「该落到哪个内容」作为参数带进 want；
   * App 侧在 `EntryAbility.onCreate` 读参数、`Index` 消费。
   * ⚠️ 不用 `action:'message'`：那要起 FormExtension 的事件通道，链路更长且预览态收不到。
   */
  private openApp(): void {
    const page: WidgetPageData | null = this.currentPage();
    const kind: string = page === null ? 'COURSE' : page.kind;
    const params: CardRouterParams = { bit101Content: contentIdForKind(kind) };
    if (this.tappedFocus.length > 0) {
      params.bit101Focus = this.tappedFocus;
    }
    const action: CardRouterAction = {
      action: 'router',
      bundleName: 'cn.bit101.next',
      abilityName: 'EntryAbility',
      params: params
    };
    try {
      postCardAction(this, action);
    } catch (e) {
      warn('widget openApp fail: ' + JSON.stringify(e));
    }
  }

  /** 获取当前日期文本（北京时间） */
  private getCurrentDateText(): string {
    const now = new Date();
    const utcMs = now.getTime() + now.getTimezoneOffset() * 60000;
    const bjMs = utcMs + 8 * 3600000;
    const bjDate = new Date(bjMs);
    const month = bjDate.getUTCMonth() + 1;
    const day = bjDate.getUTCDate();
    const weekdays: string[] = ['日', '一', '二', '三', '四', '五', '六'];
    const weekday = bjDate.getUTCDay();
    return month + '月' + day + '日 周' + weekdays[weekday];
  }
}
