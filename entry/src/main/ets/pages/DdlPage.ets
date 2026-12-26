/**
 * 作业页（#88 UI 迁移：1:1 对齐原版 BIT101 `DDLSchedule` / ref-02-ddl.png）。
 *
 * 结构口径（原版 DDLSchedule.kt + DDLScheduleItem.kt）：
 *  - **分区标题**「未完成 · N」「已完成 · N」（labelLarge + onSurfaceVariant），
 *    单列表滚动（原版不是 tab 切换）；
 *  - 卡片：底/字色按紧急度现算（cardColors：done ⇒ secondaryContainer@0.5；
 *    否则 surfaceVariant→errorContainer 混色），M3 medium 12dp 圆角；
 *    左：标题（titleMedium）+ 课程副文本（bodySmall）+ 倒计时（bodyMedium，remainTime 现算）；
 *    右：勾选框（M3 Checkbox，选中 primary / 未选 outline）。
 *
 * 功能件保留（鸿蒙自有，验收判据 ROADMAP §4 M4-3）：
 *  1. 点卡片 = 勾选/取消切换（done 落库，杀进程回来还在）；
 *  2. 重新同步保留手动完成状态（合并规则在 corelogic/DdlRules.ts，有单测）；
 *  3. 空库且无 eclass 会话 ⇒ 给登录入口，不给空白。
 *
 * 数据来源：DdlStore（同步落库）。本页不发同步以外的请求。
 * ⚠️ 倒计时/卡片色现算不缓存（铁律 0.8）；派生列表走 DdlSortLogic 的 sortPending/sortDone
 * （1:1 Android DdlListOrder，corelogic/DdlListLogic.ts 有单测）。
 */

import { Context } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { FabColumn, FabAction } from '../components/shell/FabColumn.ets';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { DdlStore, STORAGE_DDL_EPOCH } from '../data/DdlStore.ts';
import { STORAGE_OPEN_FOCUS } from '../corelogic/WidgetDeepLink.ts';
import { DdlSourceStore } from '../data/DdlSourceStore.ts';
import type { DdlSourcePrefs } from '../corelogic/DdlSourceLogic.ts';
import { DEFAULT_DDL_SOURCE, noneEnabled, visibleEntries } from '../corelogic/DdlSourceLogic.ts';
import { EclassSyncService } from '../service/EclassSyncService.ts';
import { EclassService } from '../service/EclassService.ts';
import { DdlEntry } from '../corelogic/DdlRules.ts';
import { diffMinutes, isOverdue, remainTime } from '../corelogic/DdlFormat.ts';
import {
  DdlSortMode, DEFAULT_DDL_SORT, parseSortMode, sortPending, sortDone,
  sortLabel, nextSortMode
} from '../corelogic/DdlSortLogic.ts';
import type { DateTime } from '../corelogic/timeutil.ts';
import { isoDate, parseISODate, parseHM } from '../corelogic/timeutil.ts';
import { Prefs } from '../data/Prefs.ts';
import { info, warn } from '../core/log/BitLog.ts';

/** 排序档位的存储键（值就是 DdlSortMode 的字符串）。 */
const KEY_DDL_SORT: string = 'ddl_sort_mode';

@Entry
@Component
export struct DdlPage {
  /** true = 被外壳（底部 tab）嵌入：不渲染返回键（原版这些是 pager 页签，没有页面级返回）。 */
  isEmbedded: boolean = false;

  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State entries: DdlEntry[] = [];
  @State status: string = '';
  @State busy: boolean = false;
  /** 有没有 eclass 会话（决定空态给「去登录」还是「去同步」）。 */
  @State hasSession: boolean = false;
  /** 下拉刷新指示器（原版 `PullToRefreshContainer` 的 ArkUI 对应物）。 */
  @State refreshing: boolean = false;
  /** 「＋ 新增」弹层是否打开。 */
  @State addOpen: boolean = false;
  @State dTitle: string = '';
  @State dText: string = '';
  @State dDate: string = '';
  @State dTime: string = '23:59';
  @State addErr: string = '';
  /** M4-5：来源开关（延河课堂 / 本地新增）。 */
  @State srcPrefs: DdlSourcePrefs = DEFAULT_DDL_SOURCE;
  /** 两个开关都关（空列表的原因是「没启用来源」而不是「没作业」，必须分开说）。 */
  @State noSource: boolean = false;
  /** 排序模式（M12-5）：按截止 / 按课程；落 Prefs，下次进来还是上次那档。 */
  @State sortMode: DdlSortMode = DEFAULT_DDL_SORT;
  /** 外部写库信号（设置页「重新拉取」同步完 +1）：嵌入壳里收不到 onPageShow，靠它重载。 */
  @StorageLink(STORAGE_DDL_EPOCH) @Watch('onDdlEpoch') ddlEpoch: number = 0;
  /** F03：卡片点 DDL 行带来的条目定位键（ddl:<uid>），消费一次清空。 */
  @StorageLink(STORAGE_OPEN_FOCUS) @Watch('onCardFocus') cardFocus: string = '';
  /** 命中焦点的条目 uid（高亮，供列表滚动定位）。 */
  @State focusedUid: string = '';

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 本地「现在」（展示层 impure 边界：文案现算）。 */
  private now(): DateTime {
    const d: Date = new Date();
    const offsetMs: number = d.getTimezoneOffset() * 60000;
    return {
      day: Math.floor((d.getTime() - offsetMs) / 86400000),
      minutes: d.getHours() * 60 + d.getMinutes()
    };
  }

  /** 未完成区（M12-5 起按用户选的模式排；默认仍是截止升序）。 */
  private pending(): DdlEntry[] {
    return sortPending(this.entries, this.sortMode);
  }

  /** 已完成区（截止倒序，与排序模式无关：刚划掉那条要留在最上面）。 */
  private done(): DdlEntry[] {
    return sortDone(this.entries);
  }

  /** 切换排序并按新档位重排（不联网、不重读库）。 */
  private toggleSort(): void {
    this.sortMode = nextSortMode(this.sortMode);
    Prefs.putString(KEY_DDL_SORT, String(this.sortMode)).catch((e: Error) => {
      warn('ddl sort save fail: ' + JSON.stringify(e));
    });
    info('ddl sort mode=' + this.sortMode);
  }

  private async reload(): Promise<void> {
    this.hasSession = await EclassService.hasSession();
    // M4-5 来源开关：过滤在展示层做，库里始终保存两源数据（切回来不用重新同步）
    this.srcPrefs = await DdlSourceStore.load();
    this.noSource = noneEnabled(this.srcPrefs);
    // 排序档位（读失败就用默认，不值得为此挡住列表）
    try {
      this.sortMode = parseSortMode(await Prefs.getString(KEY_DDL_SORT, ''));
    } catch (e) {
      this.sortMode = DEFAULT_DDL_SORT;
    }
    const all: DdlEntry[] = await DdlStore.load();
    this.entries = visibleEntries(all, this.srcPrefs);
  }

  /** 勾选/取消（卡片与勾选框共用；同一帧内双触发也幂等——目标值同取自重前的快照）。 */
  private async toggle(entry: DdlEntry): Promise<void> {
    const okDone: boolean = await DdlStore.setDone(entry.uid, !entry.done);
    if (!okDone) {
      this.status = '条目已不存在（可能刚被同步清理）';
      return;
    }
    await this.reload();
    info('ddl toggle ' + entry.uid + ' -> ' + (!entry.done));
  }

  /** 同步（M4-2 的 sync）。会话失效时错误原样上屏。 */
  private async sync(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = '正在同步作业…';
    try {
      const ctx: Context = getContext(this) as Context;
      const s = await EclassSyncService.sync(ctx);
      this.status = '同步完成：' + s.courses + ' 门课 / ' + s.items + ' 条作业' +
        '（新 ' + s.added + ' · 更 ' + s.updated + '）';
      await this.reload();
    } catch (e) {
      warn('ddl sync fail: ' + (e as Error).message);
      this.status = '⚠️ ' + (e as Error).message;
    }
    this.busy = false;
    // 下拉刷新的转圈必须收，否则指示器一直停在那儿（原版 PullToRefreshContainer 同理）
    this.refreshing = false;
  }

  /**
   * 卡片左缘 3vp 紧急度竖条颜色（纸墨重设计 2026-12-19：替代原 `cardColors` 整卡染色）。
   * 分档：已完成 → 淡墨；已截止或 ≤24h → error；≤72h → stateAttention；其余 → primary。
   * ⚠️ `DdlListLogic.cardColors` 保留不动（有单测），只是本页不再用整卡染色。
   */
  private cardStripe(e: DdlEntry): string {
    if (e.done) {
      return this.tk().textDisabled;
    }
    const due: DateTime = { day: e.day, minutes: e.minutes };
    const now: DateTime = this.now();
    const diff: number = diffMinutes(due, now);
    if (isOverdue(due, now) || diff <= 1440) {
      return this.tk().error;
    }
    if (diff <= 4320) {
      return this.tk().stateAttention;
    }
    return this.tk().primary;
  }

  /**
   * 卡片描边：深链聚焦时整圈 2vp primary；否则只画左缘 3vp 紧急度竖条。 */
  private cardBorder(e: DdlEntry): BorderOptions {
    if (e.uid === this.focusedUid) {
      return { width: 2, color: this.tk().primary };
    }
    return {
      width: { left: 3 },
      color: this.cardStripe(e)
    };
  }

  aboutToAppear(): void {
    this.reload();
  }

  /** 设置页写完库（重新拉取）后会 +1：重读列表，不必等用户下拉。 */
  private onDdlEpoch(): void {
    this.reload();
  }

  /** F03：消费卡片 DDL 行带来的 focusKey（ddl:<uid>）；非 DDL 前缀不认、读完即清。 */
  private onCardFocus(): void {
    const raw: string = this.cardFocus;
    if (raw.length === 0) {
      return;
    }
    this.cardFocus = '';
    if (!raw.startsWith('ddl:')) {
      return;
    }
    const uid: string = raw.substring(4);
    if (uid.length === 0) {
      return;
    }
    this.focusedUid = uid;
    // 卡片带 focus 进来时列表可能还没 reload；等 reload 完成后高亮仍在
    this.reload();
  }

  /** 今天（epoch day）——新增作业的默认截止日。 */
  private todayEpochDay(): number {
    const d: Date = new Date();
    return Math.floor(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86400000);
  }

  /** 打开「＋ 新增」：默认截止 = 今天 23:59（原版新增弹窗的默认口径）。 */
  private openAdd(): void {
    this.dTitle = '';
    this.dText = '';
    this.dDate = isoDate(this.todayEpochDay());
    this.dTime = '23:59';
    this.addErr = '';
    this.addOpen = true;
  }

  /** 保存本地作业：校验 → 落库 → 重载列表。校验失败如实上屏，不静默。 */
  private async saveAdd(): Promise<void> {
    const title: string = this.dTitle.trim();
    if (title.length === 0) {
      this.addErr = '标题不能为空';
      return;
    }
    const day: number | null = parseISODate(this.dDate.trim());
    if (day === null) {
      this.addErr = '日期格式应为 YYYY-MM-DD';
      return;
    }
    const minutes: number | null = parseHM(this.dTime.trim());
    if (minutes === null) {
      this.addErr = '时间格式应为 HH:MM';
      return;
    }
    try {
      await DdlStore.add(title, this.dText.trim(), day, minutes);
      this.addOpen = false;
      await this.reload();
    } catch (e) {
      this.addErr = '保存失败：' + (e as Error).message;
      warn('DdlPage add fail: ' + JSON.stringify(e));
    }
  }

  /** 长按本地条目 → 二次确认后删除（同步来的条目不给删，归教务管）。 */
  private confirmDeleteLocal(e: DdlEntry): void {
    if (!e.uid.startsWith('local_')) {
      return;
    }
    AlertDialog.show({
      title: '删除本地作业',
      message: e.title,
      primaryButton: {
        value: '取消',
        action: () => {
        },
      },
      secondaryButton: {
        value: '删除',
        fontColor: this.tk().error,
        action: () => {
          DdlStore.removeLocal(e.uid).then(() => {
            this.reload();
          });
        },
      },
    });
  }

  /** 作业平台（延河课堂 Web 壳）—— 原 FAB 第 2 颗，现从页头 ⋯ 菜单进（功能可达性不变）。 */
  private openEclassWeb(): void {
    router.pushUrl({
      url: 'pages/WebShellPage',
      params: { url: 'https://zy-eclass.bit.edu.cn/' },
    }).catch((e: Error) => {
      warn('open eclass web fail: ' + JSON.stringify(e));
    });
  }

  /** 设置页 —— 原 FAB 第 3 颗，现从页头 ⋯ 菜单进。 */
  private openSettings(): void {
    router.pushUrl({ url: 'pages/SettingsPage' }).catch((e: Error) => {
      warn('open settings fail: ' + JSON.stringify(e));
    });
  }

  /**
   * 悬浮按钮：纸墨规范每页最多 1 颗主 FAB ⇒ 只留「新增作业」。
   * 原「作业平台 / 设置」两颗已挪到页头 ⋯ 菜单（见 `openEclassWeb` / `openSettings`），不丢功能。
   */
  private fabActions(): FabAction[] {
    const list: FabAction[] = [
      {
        icon: 'ic_add.svg',
        label: '新增作业',
        primary: true,
        onTap: () => {
          this.openAdd();
        },
      },
    ];
    return list;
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
    Stack({ alignContent: Alignment.BottomEnd }) {
    // ⚠️ 不在 build() 根部声明任何局部变量：本编译器的 UI 描述只认「根节点起手」
    // （2026-10-21 编译失败两次，错误位置钉在声明行上）。派生列表走取值方法。
    Column() {
      // ── 页头（纸墨重设计 2026-12-19）──
      // 嵌入态：左侧大标题「作业」+ 右侧 ⋯ 菜单（原 FAB 的作业平台 / 设置挪进来，功能不丢）；
      // 独立页：返回 ‹ 44×44 热区 + 24/700 左对齐标题 + 文字钮「同步」。
      Row() {
        if (!this.isEmbedded) {
          Column() {
            Text('‹')
              .fontSize(24).fontColor(this.tk().primary)
          }
          .width(44).height(44).justifyContent(FlexAlign.Center)
          .accessibilityText('返回')
          .onClick(() => {
            router.back();
          })
        }
        Text('作业')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: this.isEmbedded ? 0 : 2 })
          .textAlign(TextAlign.Start)
        if (!this.isEmbedded) {
          Text('同步')
            .fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor(this.busy ? this.tk().textDisabled : this.tk().primary)
            .height(44).padding({ left: 10, right: 10 })
            .textAlign(TextAlign.Center)
            .accessibilityText('同步作业')
            .onClick(() => {
              if (!this.busy) {
                this.sync();
              }
            })
        } else {
          Column() {
            Text('⋯')
              .fontSize(20).fontColor(this.tk().onSurfaceVariant)
          }
          .width(44).height(44).justifyContent(FlexAlign.Center)
          .accessibilityText('更多：作业平台、设置')
          .bindMenu([
            {
              value: '作业平台',
              action: () => {
                this.openEclassWeb();
              }
            },
            {
              value: '设置',
              action: () => {
                this.openSettings();
              }
            }
          ])
        }
      }
      .width('100%').height(56)
      .padding({ left: 16, right: this.isEmbedded ? 4 : 8 })
      .alignItems(VerticalAlign.Center)

      if (this.status.length > 0) {
        Text(this.status)
          .fontSize(12).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ left: 16, right: 16, top: 2 })
      }

      // ── 列表（分区结构，1:1 ref-02） ──
      // 下拉刷新 = 原版 `PullToRefreshContainer`（去掉页头后「同步」的唯一入口，不能再丢）
      Refresh({ refreshing: this.refreshing }) {
      Scroll() {
        Column() {
          if (this.entries.length === 0) {
            // 空态分两种：没会话（引导登录）vs 有会话没数据（引导同步）。
            // 纸墨重设计 2026-12-19：去掉整块 secondaryContainer 卡 → 透明 + 居中文字 + 主按钮。
            Column() {
              Text(this.noSource
                ? '没有启用任何作业来源。去「设置 → 作业来源」打开延河课堂或本地新增。'
                : (this.hasSession
                  // 对齐 BIT101-S DDLSchedule.kt:158 空态原文
                  ? '怎么会有人没事儿了啊ヽ(｀Д´)ﾉ\n快去卷😭'
                  : '还没有作业数据。先在延河课堂登录，再同步。'))
                .fontSize(13).fontColor(this.tk().onSurfaceVariant)
                .width('100%').textAlign(TextAlign.Center)
              if (this.noSource) {
                Button('去设置')
                  .fontSize(14).fontWeight(FontWeight.Medium).height(44)
                  .borderRadius(10).margin({ top: 12 })
                  .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
                  .onClick(() => {
                    this.openSettings();
                  })
              } else if (!this.hasSession) {
                Button('去延河课堂登录')
                  .fontSize(14).fontWeight(FontWeight.Medium).height(44)
                  .borderRadius(10).margin({ top: 12 })
                  .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
                  .onClick(() => {
                    router.pushUrl({ url: 'pages/EclassLoginPage' }).catch((e: Error) => {
                      warn('ddl -> eclass login fail: ' + JSON.stringify(e));
                    });
                  })
              }
            }
            .width('100%').padding({ left: 16, right: 16, top: 40, bottom: 16 })
          } else {
            // 未完成区（原版：分区标题 + 条目；排序按用户选的档位）
            if (this.pending().length > 0) {
              Row() {
                Text('未完成 · ' + this.pending().length)
                  .fontSize(11).fontColor(this.tk().textPlaceholder)
                  .letterSpacing(0.6)
                  .layoutWeight(1).textAlign(TextAlign.Start)
                // 排序改文字钮（高 44 热区，无底无边）
                Text(sortLabel(this.sortMode))
                  .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
                  .height(44).padding({ left: 8, right: 4 })
                  .textAlign(TextAlign.Center)
                  .accessibilityText('排序方式，' + sortLabel(this.sortMode) +
                    '，点按改为' + sortLabel(nextSortMode(this.sortMode)))
                  .onClick(() => {
                    this.toggleSort();
                  })
              }
              .width('100%').padding({ top: 0, bottom: 2 })
              .alignItems(VerticalAlign.Center)
              ForEach(this.pending(), (e: DdlEntry) => {
                this.ddlCard(e)
              }, (e: DdlEntry) => e.uid)
            }
            // 已完成区（原版：分区标题 + 截止倒序条目）
            if (this.done().length > 0) {
              // ⚠️ 内联而非 @Builder 按值传参：Builder 值参数不随状态刷新，
              //    勾掉/取消一条后「已完成 · N」会停在旧数字（与交通页同类，2026-12-18）。
              Text('已完成 · ' + this.done().length)
                .fontSize(11).fontColor(this.tk().textPlaceholder)
                .letterSpacing(0.6)
                .width('100%').textAlign(TextAlign.Start)
                .padding({ top: this.pending().length > 0 ? 8 : 0, bottom: 2 })
              ForEach(this.done(), (e: DdlEntry) => {
                this.ddlCard(e)
              }, (e: DdlEntry) => e.uid)
            }
          }
        }
        .width('100%').padding({ left: 16, right: 16 })
      }
      .width('100%').height('100%')
      // ⚠️ 顶对齐必须挂 Scroll 自身：加在内层 Column 上不生效（内容不足一屏会被垂直居中）
      .align(Alignment.Top)
      }
      // ⚠️ onRefreshing 必须排在 layoutWeight 前面：`test-uiconventions` 规则 1 用
      //    「.align(Top) → } → .layoutWeight(1)」这个形状判「align 挂错层」，反过来写会被误判。
      .onRefreshing(() => {
        this.refreshing = true;
        this.sync();
      })
      .layoutWeight(1)
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)

      // 原版 DDL 是 3 颗（+ / 学士帽 / ⚙），现在齐了
      FabColumn({ actions: this.fabActions() })

      // 「＋ 新增」弹层（内联遮罩 + 卡片）
      if (this.addOpen) {
        this.addDialog()
      }
    }
    .width('100%').height('100%')
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 分区标题（1:1 DdlSectionTitle：labelLarge + onSurfaceVariant）。 */
  /**
   * 「＋ 新增」弹层（内联，不引 CustomDialog：本页只有一个弹层，Stack 里铺一层足够）。
   * 字段：标题（必填）/ 说明（可选）/ 截止日期 / 截止时间；校验失败在弹层内红字提示。
   */
  @Builder
  addDialog() {
    Column() {
      Column() {
        Text('新增作业')
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
          .width('100%')

        // 输入框按 R6：surface2 底、r8、高 44、无边框、14 号
        TextInput({ placeholder: '标题（必填）', text: this.dTitle })
          .fontSize(14).fontColor(this.tk().onSurface)
          .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
          .margin({ top: 12 })
          .onChange((v: string) => {
            this.dTitle = v;
          })

        TextInput({ placeholder: '课程 / 说明（可选）', text: this.dText })
          .fontSize(14).fontColor(this.tk().onSurface)
          .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
          .margin({ top: 8 })
          .onChange((v: string) => {
            this.dText = v;
          })

        Row() {
          TextInput({ placeholder: 'YYYY-MM-DD', text: this.dDate })
            .fontSize(14).fontColor(this.tk().onSurface)
            .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
            .layoutWeight(1)
            .onChange((v: string) => {
              this.dDate = v;
            })
          TextInput({ placeholder: 'HH:MM', text: this.dTime })
            .fontSize(14).fontColor(this.tk().onSurface)
            .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
            .width(96).margin({ left: 8 })
            .onChange((v: string) => {
              this.dTime = v;
            })
        }
        .width('100%').margin({ top: 8 })

        if (this.addErr.length > 0) {
          Text(this.addErr)
            .fontSize(11).fontColor(this.tk().error)
            .width('100%').margin({ top: 8 })
        }

        Row() {
          // 取消 = 文字钮（R7）；保存 = 主按钮 44
          Text('取消')
            .fontSize(13).fontWeight(FontWeight.Medium)
            .fontColor(this.tk().onSurfaceVariant)
            .height(44).padding({ left: 12, right: 12 })
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.addOpen = false;
            })
          Button('保存')
            .height(44).fontSize(14).fontWeight(FontWeight.Medium)
            .borderRadius(10)
            .backgroundColor(this.tk().primary)
            .fontColor(this.tk().onPrimary)
            .layoutWeight(1).margin({ left: 8 })
            .onClick(() => {
              this.saveAdd();
            })
        }
        .width('100%').margin({ top: 14 })
        .alignItems(VerticalAlign.Center)
      }
      .width('88%')
      .padding(16)
      .backgroundColor(this.tk().surface)
      .border({ width: 1, color: this.tk().outlineVariant })
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%').height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.Center)
  }

  /**
   * DDL 条目卡（纸墨重设计 2026-12-19）：`surface` 底 + 1vp `outlineVariant` 边，
   * **左缘 3vp 紧急度竖条**替代原整卡染色（`cardStripe`）；R8 字阶；
   * 右端 M3 勾选框。点卡片 = 勾选/取消（鸿蒙 M4-3 判据 1）。
   */
  @Builder
  ddlCard(e: DdlEntry) {
    Row() {
      Column() {
        Text(e.title)
          .fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor(e.done ? this.tk().textPlaceholder : this.tk().onSurface)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(e.text)
          .fontSize(12)
          .fontColor(this.tk().onSurfaceVariant)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(remainTime({ day: e.day, minutes: e.minutes }, this.now()))
          .fontSize(13)
          .fontFeature('tnum')
          .fontColor(e.done
            ? this.tk().textPlaceholder
            : (isOverdue({ day: e.day, minutes: e.minutes }, this.now())
              ? this.tk().error
              : this.tk().onSurfaceVariant))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%').margin({ top: 5 })
      }
      .layoutWeight(1)

      // 本地新增的条目给一个删除入口（教务同步来的不给删，归教务管）
      if (e.uid.startsWith('local_')) {
        Text('删')
          .fontSize(11).fontColor(this.tk().textPlaceholder)
          .padding({ left: 8, right: 6 })
          .onClick(() => {
            this.confirmDeleteLocal(e);
          })
      }

      Checkbox()
        .select(e.done)
        .selectedColor(this.tk().primary)
        .unselectedColor(this.tk().outline)
        .onChange(() => {
          this.toggle(e);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 6, top: 14, bottom: 14 })
    .margin({ top: 4, bottom: 4 })
    .backgroundColor(this.tk().surface)
    .borderRadius(12)
    // 深链聚焦的条目整圈 2vp primary；其余只画左缘 3vp 紧急度竖条
    .border(this.cardBorder(e))
    .alignItems(VerticalAlign.Center)
    // 无障碍：说清「哪门作业、什么时候交、完成没」，读屏只念标题等于没状态
    .accessibilityText(e.title + '，' + remainTime({ day: e.day, minutes: e.minutes }, this.now()) +
      (e.done ? '，已完成' : '，未完成') + '，双击切换完成状态')
    .onClick(() => {
      this.toggle(e);
    })
  }
}
