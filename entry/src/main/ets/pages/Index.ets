/**
 * Index —— 应用外壳（App Shell）
 *
 * ## 对齐原版（`IndexScreen.kt` + `ScheduleScreen` 的 `TabPager`）
 * 原版**没有「首页」**：一进 App 就是「卷 · 课表」。所以这个文件不再是一个
 * 功能页，而是两层导航的容器：
 *   底部 6 模块（卷/图/网/话/我/座） → 其中「卷」内部再分 5 页签
 *   （课表/DDL/动态/空教室/交通）。
 * 旧版本这里是「4 个按钮 + 自习卡 + 作业卡」，那是自造结构，与原版无关 —— 已拆掉：
 * 自习卡搬进「我」页（原版就在那儿，ref-03），作业卡删掉（DDL 本来就是一个页签）。
 *
 * ## 保活策略（借鉴 `yang-kun-long/BIT101-HarmonyNext` 的 Stack + visibility）
 * 切页签不销毁页面 ⇒ 不重复打网络、不丢滚动位置。但**不能一次性建 7 页**
 * （冷启动会同时发 7 个请求），所以再叠一层「访问过才建」的白名单 `visited`。
 *
 * ⚠️ 状态用 key 不用下标：见 `corelogic/shellNav.ts` 的说明。
 * ⚠️ build() 根部不声明局部变量（编译器只认根节点起手）⇒ 派生值走私有方法。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { STORAGE_DARK, STORAGE_PALETTE, STORAGE_TOP_INSET,
  STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET, getPalette } from '../data/ThemeStore.ts';
import {
  NAV_MODULES,
  SCHEDULE_TABS,
  DEFAULT_MODULE,
  DEFAULT_TAB,
  contentIdOf,
  normalizeModule,
  normalizeTab,
  showsTopTabs,
  shellStateOf,
} from '../corelogic/shellNav.ts';
import type { ShellSelection } from '../corelogic/shellNav.ts';
import { STORAGE_OPEN_CONTENT } from '../corelogic/WidgetDeepLink.ts';
import { STORAGE_OPEN_PAGE, sanitizePage } from '../corelogic/NotifyDeepLink.ts';
import { STORAGE_MAP_NAV, isMapNavRequest } from '../corelogic/MapTarget.ts';
import {
  STORAGE_NFC_TAP, STORAGE_NFC_STICKER, TAP_LOGIN_MARK
} from '../corelogic/NfcTapLogic.ts';
import { labelOf as shortcutLabelOf } from '../corelogic/NdefShortcutLogic.ts';
import { PAGE_LOGIN } from '../corelogic/SearchNav.ts';
import { NfcTapService } from '../service/NfcTapService.ts';
import { TopTabBar } from '../components/shell/TopTabBar.ets';
import { BottomNavBar } from '../components/shell/BottomNavBar.ets';
import { ModulePlaceholder } from '../components/shell/ModulePlaceholder.ets';
import { SchedulePage } from './SchedulePage.ets';
import { DdlPage } from './DdlPage.ets';
import { EclassActivityPage } from './EclassActivityPage.ets';
import { ClassroomPage } from './ClassroomPage.ets';
import { ShuttlePage } from './ShuttlePage.ets';
import { MePage } from './MePage.ets';
import { SeatPage } from './SeatPage.ets';
import { CommunityPage } from './CommunityPage.ets';
import { MapPage } from './MapPage.ets';
import { WorldWebPage } from './WorldWebPage.ets';

@Entry
@Component
struct Index {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  /** 顶部安全区（状态栏/前摄），内容下压避让、背景由 expandSafeArea 延伸。 */
  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  /** 左右安全区：横屏时三键导航以浮动导航条落在右侧（挖孔也可能在侧边），
   *  内嵌页的 safePadding() 返回 0，必须由外壳统一避让，否则 FAB 被导航键压住。 */
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;
  /** G07-04：课表教室点「在地图查看」写 'map'，这里切模块后清空（一次性）。 */
  @StorageLink(STORAGE_MAP_NAV) @Watch('onMapNav') mapNav: string = '';

  /**
   * N36：贴卡命中落点（`NfcTapService` 写，这里消费后**立即清空**）。
   * ⚠️ `Index` 是**唯一**导航执行者：service 里不 import router，只写这个键。
   */
  @StorageLink(STORAGE_NFC_TAP) @Watch('onNfcTap') nfcTapTarget: string = '';
  /**
   * N09：贴纸命中目标（只显示提示条，**不自动跳** —— 外来输入要用户点一下）。
   */
  @StorageLink(STORAGE_NFC_STICKER) @Watch('onNfcSticker') nfcStickerTarget: string = '';

  /** 当前模块 key（卷/图/网/话/我/座）。 */
  @State private moduleKey: string = DEFAULT_MODULE;
  /** 当前「卷」内页签 key（其余模块保持上次值，切回来不丢位置）。 */
  @State private tabKey: string = DEFAULT_TAB;
  /** 已访问过的内容标识（懒建白名单，避免冷启动同时建 7 页）。 */
  @State private visited: string[] = [DEFAULT_TAB];
  /**
   * 外壳重新可见的序号：从登录页/详情页 back 回来时自增，
   * 传给「我」页与课表页触发刷新 —— 壳里的页是保活的，收不到 onPageShow（2026-10-31）。
   */
  @State private epoch: number = 0;

  private tk() {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 当前该渲染哪个内容（= 页签 key 或模块 key）。 */
  private currentId(): string {
    return contentIdOf(this.moduleKey, this.tabKey);
  }

  /** 该内容是否已建过（没建过就不渲染，触发懒建）。 */
  private isVisited(id: string): boolean {
    return this.visited.indexOf(id) >= 0;
  }

  /** 内容可见性：只有当前内容可见，其余保留状态但隐藏。 */
  private visOf(id: string): Visibility {
    return this.currentId() === id ? Visibility.Visible : Visibility.None;
  }

  /** 记一次访问（幂等）。 */
  private markVisited(id: string): void {
    if (this.visited.indexOf(id) < 0) {
      const next: string[] = this.visited.slice();
      next.push(id);
      this.visited = next;
    }
  }

  /** 切页签（仅「卷」内）。 */
  private selectTab(key: string): void {
    this.tabKey = normalizeTab(key);
    this.markVisited(contentIdOf('schedule', this.tabKey));
  }

  /** 切模块。 */
  private selectModule(key: string): void {
    this.moduleKey = normalizeModule(key);
    this.markVisited(contentIdOf(this.moduleKey, this.tabKey));
  }

  /**
   * G07-04：课表教室「在地图查看」触发的切模块请求。
   * 目标坐标由 MapTarget 的 pending 携带，地图页进来时消费；这里只负责切模块。
   * ⚠️ 清空会再触发一次 Watch，必须先判空避免递归。
   */
  private onMapNav(): void {
    if (this.mapNav.length === 0) {
      return;
    }
    const key: string = this.mapNav;
    this.mapNav = '';
    if (isMapNavRequest(key)) {
      this.selectModule('map');
    }
  }

  /**
   * M8-6：卡片深链落点。
   * `EntryAbility.onCreate` 把卡片带来的内容 id 写进 AppStorage，这里消费一次就清空
   * （否则每次回首页都会被它拽回同一页）。
   *
   * N36：同时初始化贴卡即用服务（幂等），并补一次 `@Watch` 覆盖不到的情况
   * （冷启动瞬间贴卡：键在挂载前就已有值，`@Watch` 不会为初始赋值触发）。
   */
  aboutToAppear(): void {
    NfcTapService.init();
    if (this.nfcTapTarget.length > 0) {
      this.onNfcTap();
    }
    const raw: string | undefined = AppStorage.get<string>(STORAGE_OPEN_CONTENT);
    if (raw === undefined || raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>(STORAGE_OPEN_CONTENT, '');
    const sel: ShellSelection = shellStateOf(raw);
    this.moduleKey = sel.module;
    this.tabKey = sel.tab;
    this.markVisited(contentIdOf(this.moduleKey, this.tabKey));
  }

  /**
   * N36：贴卡命中。**顺序不能变**：先判空 → 先清键（防递归）→ 再执行导航。
   * 未登录 ⇒ 只 push 登录页，**不自动续跳**（登录页自己 back 回原栈，避免二次跳转落错页）。
   */
  private onNfcTap(): void {
    const raw: string = this.nfcTapTarget;
    if (raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>(STORAGE_NFC_TAP, '');
    if (raw === TAP_LOGIN_MARK) {
      router.pushUrl({ url: PAGE_LOGIN }).catch((e: Error) => {
        warn('Index nfc tap to login fail: ' + JSON.stringify(e));
      });
      return;
    }
    info('Index nfc tap -> ' + raw);
    this.applyContent(raw);
  }

  /** N09：贴纸命中只记一行日志，提示条由 `nfcStickerBanner()` 按值渲染（不改导航状态）。 */
  private onNfcSticker(): void {
    if (this.nfcStickerTarget.length > 0) {
      info('Index nfc sticker hint -> ' + this.nfcStickerTarget);
    }
  }

  /** 贴纸提示条上的人话目标名（未知回落 contentId 本身，不编名字）。 */
  private nfcStickerLabel(): string {
    const label: string = shortcutLabelOf(this.nfcStickerTarget);
    return label.length > 0 ? label : this.nfcStickerTarget;
  }

  /**
   * 切到某个内容（贴卡与贴纸共用）。
   * 先切状态、再 try 弹回外壳：`router.back` 在鸿蒙上未必稳定，
   * 弹不回就降级为「只切模块」（用户自己返回即见），**绝不抛**。
   */
  private applyContent(contentId: string): void {
    const sel: ShellSelection = shellStateOf(contentId);
    this.moduleKey = sel.module;
    this.tabKey = sel.tab;
    this.markVisited(contentIdOf(sel.module, sel.tab));
    try {
      if (router.getState().index >= 1) {
        router.back({ url: 'pages/Index' });
      }
    } catch (e) {
      warn('Index nfc tap back fail: ' + JSON.stringify(e));
    }
  }

  /** 贴纸提示条「前往」：读完即清，再按 content 分支走与贴卡相同的落点。 */
  private goSticker(): void {
    const raw: string = this.nfcStickerTarget;
    if (raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>(STORAGE_NFC_STICKER, '');
    this.applyContent(raw);
  }

  /** 贴纸提示条「忽略」：只清键，不改变任何导航状态。 */
  private dismissSticker(): void {
    AppStorage.setOrCreate<string>(STORAGE_NFC_STICKER, '');
  }

  /**
   * 通知深链带来的独立页（`bit101Page`）：读完清空再 pushUrl。
   * 路径已在 `NotifyDeepLink.sanitizePage` 过白名单，这里不重复判断（但清空是必须的）。
   */
  private consumeOpenPage(): void {
    const raw: string | undefined = AppStorage.get<string>(STORAGE_OPEN_PAGE);
    if (raw === undefined || raw.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>(STORAGE_OPEN_PAGE, '');
    const page: string = sanitizePage(raw);
    if (page.length === 0) {
      return;
    }
    router.pushUrl({ url: page }).catch((e: Error) => {
      warn('Index open page fail: ' + JSON.stringify(e));
    });
  }

  onPageShow(): void {
    // 通知点击进来时 App 可能已在运行 ⇒ 每次可见都消费一次（读完即清）
    this.consumeOpenPage();
    // 从登录页/详情页回来：「我」页要重读会话（壳内子组件收不到 onPageShow）
    this.epoch = this.epoch + 1;
  }

  /**
   * N09 贴纸提示条。文案纪律：**只有「前往」会跳**，提示条出现本身不改变任何导航状态。
   * ⚠️ @Builder 内不声明局部变量（与 build() 同一条铁律）。
   */
  @Builder
  nfcStickerBanner() {
    Row() {
      Text('贴纸指向：' + this.nfcStickerLabel() + '（' + this.nfcStickerTarget + '）')
        .fontSize(12).fontColor(this.tk().onSurface)
        .layoutWeight(1)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text('前往')
        .fontSize(12).fontColor(this.tk().primary).margin({ left: 8 })
        .onClick(() => {
          this.goSticker();
        })
      Text('忽略')
        .fontSize(12).fontColor(this.tk().onSurfaceVariant).margin({ left: 12 })
        .onClick(() => {
          this.dismissSticker();
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(this.tk().surface2)
    .border({ width: { bottom: 1 }, color: this.tk().outlineVariant })
    .accessibilityText('贴纸指向 ' + this.nfcStickerLabel() + '，点前往或忽略')
  }

  build() {
    Column() {
      // ── N09 贴纸提示条：只在命中时出现，一次显式点击才跳 ──
      if (this.nfcStickerTarget.length > 0) {
        this.nfcStickerBanner()
      }

      // ── 顶部 5 页签：只有「卷」有（座位页自带「预约/列表」双 chip，不共用这行）──
      if (showsTopTabs(this.moduleKey)) {
        TopTabBar({
          tabs: SCHEDULE_TABS,
          selectedKey: this.tabKey,
          onSelect: (key: string) => {
            this.selectTab(key);
          },
        })
      }

      // ── 内容区：Stack + visibility 保活 ──
      Stack() {
        if (this.isVisited('timetable')) {
          Column() {
            SchedulePage({
              isEmbedded: true,
              active: this.currentId() === 'timetable',
              epoch: this.epoch,
            })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('timetable'))
        }

        if (this.isVisited('ddl')) {
          Column() {
            DdlPage({ isEmbedded: true })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('ddl'))
        }

        if (this.isVisited('feed')) {
          Column() {
            EclassActivityPage({ isEmbedded: true })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('feed'))
        }

        if (this.isVisited('classroom')) {
          Column() {
            ClassroomPage({ isEmbedded: true })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('classroom'))
        }

        if (this.isVisited('transport')) {
          Column() {
            ShuttlePage({ isEmbedded: true })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('transport'))
        }

        if (this.isVisited('mine')) {
          Column() {
            MePage({
              isEmbedded: true,
              active: this.currentId() === 'mine',
              epoch: this.epoch,
            })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('mine'))
        }

        if (this.isVisited('seat')) {
          Column() {
            SeatPage({ isEmbedded: true })
          }
          .width('100%').height('100%')
          .visibility(this.visOf('seat'))
        }

        // 图：自有瓦片地图 + 4 校区按钮（1:1 对齐 BIT101-S MapScreen，ODbL 署名常驻）
        if (this.currentId() === 'map') {
          MapPage()
        }
        // 网：App 内 WebView 打开 bit101.cn（对齐 BIT101-S WebScreen）
        if (this.currentId() === 'web') {
          WorldWebPage()
        }
        if (this.currentId() === 'gallery') {
          CommunityPage({ isEmbedded: true })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(this.tk().background)
      // 横屏左右避让（见 leftInset 注释）：只作用于内容区，底栏自己已避让右侧。
      .padding({ left: this.leftInset, right: this.rightInset })

      // ── 底部 6 模块 ──
      BottomNavBar({
        items: NAV_MODULES,
        selectedKey: this.moduleKey,
        onSelect: (key: string) => {
          this.selectModule(key);
        },
      })
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP])
    .backgroundColor(this.tk().background)
  }
}
