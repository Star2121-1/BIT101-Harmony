/**
 * 通知列表（M7-1：历史通知 + 分类型筛选）。
 *
 * 数据来源 = NotifyRecordStore（排期时写入，触发后回填 firedMillis）。
 * 列表里只放**当时的事实**（标题/正文/排期时刻/是否已发），
 * 相对时间（「还剩 N 分钟」）不存 —— 未发条目的「还剩」现算。
 *
 * 入口在「我」页（M5-5）。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { NotifyRecord, kindLabel, dedupeByKey } from '../corelogic/NotifyRecordLogic.ts';
import { NotifyRecordStore } from '../data/NotifyRecordStore.ts';
import { NotifySeenStore } from '../data/NotifySeenStore.ts';
import { GroupSpan, groupSpans, badgeText, clearConfirmText, compareNewestFirst } from '../corelogic/NotifyGroupLogic.ts';
import {
  NotifyReadSnapshot,
  firedKeys,
  seedSnapshotFromLegacy,
  unreadFromSnapshot
} from '../corelogic/NotifyReadLogic.ts';
import { ReminderKind } from '../corelogic/NotifyLogic.ts';
import { warn } from '../core/log/BitLog.ts';

interface TabItem {
  kind: ReminderKind | null;
  label: string;
}

@Entry
@Component
struct NotifyListPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State tabs: TabItem[] = [];
  @State activeTab: number = 0;
  @State records: NotifyRecord[] = [];
  @State busy: boolean = false;
  @State emptyMsg: string = '';
  @State unread: number = 0;
  @State spans: GroupSpan[] = [];
  @State clearing: boolean = false;
  /** reload 代次：并发时只让最后一次的结果落状态，防旧结果覆盖新结果。 */
  private reloadSeq: number = 0;

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    this.tabs = NotifyRecordStore.filterTabs();
    // ⚠️ 这里原来也调 this.reload()，与 onPageShow 的那次并发：两次各自读 seen 算 unread，
    // 只有 onPageShow 那次会 markSeen。竞态下若这次的 load() 在 markSeen 之后完成，
    // 就用「新的 seen」把未读算成 0 ⇒ 徽标消失。改为只让 onPageShow 那次带 markSeen，
    // 且把 markSeen 收进同一次 reload 内（算完 unread 立刻标记），顺序不再跨调用。
    this.reload(false);
  }

  onPageShow(): void {
    this.reload(true);
  }

  /** 清空要二次确认，且说清「不影响提醒设置」。 */
  private confirmClear(): void {
    AlertDialog.show({
      title: '清空提醒记录',
      message: clearConfirmText(this.records.length),
      primaryButton: {
        value: '取消',
        action: () => {
        },
      },
      secondaryButton: {
        value: '清空',
        fontColor: this.tk().error,
        action: () => {
          this.doClear();
        },
      },
    });
  }

  private async doClear(): Promise<void> {
    if (this.clearing) {
      return;
    }
    this.clearing = true;
    try {
      await NotifyRecordStore.clear();
      await this.reload();
    } catch (e) {
      warn('NotifyListPage clear fail: ' + JSON.stringify(e));
    }
    this.clearing = false;
  }

  /** 现算「还剩 N 分钟 / 已过 N 分钟」（未发条目才显示）。 */
  private remainText(rec: NotifyRecord, nowMs: number): string {
    const diffMin: number = Math.round((rec.atMillis - nowMs) / 60000);
    if (diffMin > 0) {
      return '还剩 ' + diffMin + ' 分钟';
    }
    if (diffMin === 0) {
      return '即将触发';
    }
    return '已过 ' + (-diffMin) + ' 分钟';
  }

  private async reload(markSeenAfter: boolean = false): Promise<void> {
    const seq: number = ++this.reloadSeq;
    this.busy = true;
    try {
      const all: NotifyRecord[] = await NotifyRecordStore.load();
      const tab: TabItem | null = this.tabs.length > this.activeTab ? this.tabs[this.activeTab] : null;
      const kind: ReminderKind | null = tab !== null ? tab.kind : null;
      // 未读与分组：全量算一次（不按 tab 算 —— 徽标要反映「所有没看的」，不是当前 tab 的）
      // M15-B3：优先用已读键快照；没有快照时把旧时间戳语义迁一次，迁完不再依赖时钟。
      const snapshot: NotifyReadSnapshot | null = await NotifySeenStore.loadSnapshot();
      const legacySeen: number = snapshot === null ? await NotifySeenStore.loadLegacySeen() : 0;
      const effective: NotifyReadSnapshot = snapshot !== null
        ? snapshot
        : seedSnapshotFromLegacy(all, legacySeen);
      const unread: number = unreadFromSnapshot(all, effective);
      // ⚠️ 先算 unread、再标记已读：顺序反了就会把本次该显示的徽标自己清成 0。
      // 只标记「已发出」的键；排期中/永远不会发的不是未读。
      if (markSeenAfter) {
        try {
          await NotifySeenStore.markKeys(firedKeys(all));
        } catch (e) {
          warn('NotifyListPage markKeys fail: ' + JSON.stringify(e));
        }
      }
      // 过期结果（有更新的 reload 已发起）直接丢弃，不写 @State
      if (seq !== this.reloadSeq) {
        return;
      }
      // 分组函数要求新→旧；`byKind` 返回旧→新，必须显式转序（否则同标签区间重复，
      // ForEach 的 label key 会撞键）。再按 key 去重兜住老数据里的重复行。
      const filtered: NotifyRecord[] = NotifyRecordStore.byKind(all, kind);
      filtered.sort(compareNewestFirst);
      this.records = dedupeByKey(filtered);
      this.unread = unread;
      this.spans = groupSpans(this.records, Date.now(), -new Date().getTimezoneOffset() * 60000);
      if (this.records.length === 0) {
        this.emptyMsg = kind === null
          ? '还没有排入提醒。开课后第一次打开「我」页会生成。'
          : '这一类还没有提醒记录。';
      }
    } catch (e) {
      warn('NotifyListPage reload fail: ' + JSON.stringify(e));
      if (seq === this.reloadSeq) {
        this.emptyMsg = '读取记录失败。';
      }
    }
    if (seq === this.reloadSeq) {
      this.busy = false;
    }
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
      // 顶部：返回 + 标题 + 刷新
      // ── 页头（纸墨重设计 2027-01-01）：‹ 24 号 primary 放 44×44 热区；标题 24/700 左对齐；
      //    清空 / 刷新 改文字钮（13/500，高 44 热区）。徽标与 a11y 文案原样保留 ──
      Row() {
        Column() {
          Text('‹').fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('通知')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .margin({ left: 2 })
        if (this.unread > 0) {
          Text(badgeText(this.unread))
            .fontSize(10).fontColor(this.tk().onError)
            .backgroundColor(this.tk().error)
            .borderRadius(8).padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .margin({ left: 6 })
            .accessibilityText(String(this.unread) + ' 条未读')
        }
        Text('')
          .layoutWeight(1)
        if (this.records.length > 0) {
          Text('清空')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().error)
            .height(44).padding({ left: 10, right: 10 }).textAlign(TextAlign.Center)
            .accessibilityText('清空提醒记录')
            .onClick(() => this.confirmClear())
        }
        Text('刷新')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
          .height(44).padding({ left: 10, right: 6 }).textAlign(TextAlign.Center)
          .onClick(() => this.reload())
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.tk().background)

      // 类型 tab（纸墨重设计 2027-01-01）：同级切换用下划线分段 —— 选中 onSurface + Medium + 底边 2vp primary，
      // 未选 textPlaceholder，高 44 整块可点；各分类宽度不一，横向可滚不折行
      Scroll() {
        Row() {
          ForEach(this.tabs, (t: TabItem) => {
            Text(t.label)
              .fontSize(14)
              .fontWeight(this.activeTab === this.tabs.indexOf(t) ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.activeTab === this.tabs.indexOf(t) ? this.tk().onSurface : this.tk().textPlaceholder)
              .height(44)
              .padding({ left: 10, right: 10 })
              .border({ width: { bottom: 2 }, color: this.activeTab === this.tabs.indexOf(t) ? this.tk().primary : Color.Transparent })
              .onClick(() => {
                this.activeTab = this.tabs.indexOf(t);
                this.reload();
              })
          }, (t: TabItem) => (t.kind === null ? 'all' : t.kind))
        }
        .height(44)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ left: 6, right: 6 })
      .backgroundColor(this.tk().background)

      // 列表
      if (this.busy) {
        Text('正在读记录…')
          .fontSize(13).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding(24)
      } else if (this.records.length === 0) {
        Text(this.emptyMsg)
          .fontSize(13).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding(24)
      } else {
        Scroll() {
          Column() {
            ForEach(this.spans, (span: GroupSpan) => {
              Text(span.label)
                .fontSize(11).fontColor(this.tk().textPlaceholder).letterSpacing(0.6)
                .width('100%').padding({ top: 12, bottom: 6 })
              ForEach(this.records.slice(span.start, span.end), (rec: NotifyRecord) => {
              Column() {
                Row() {
                  Text(kindLabel(rec.kind))
                    .fontSize(11)
                    .fontColor(this.tk().onPrimary)
                    .backgroundColor(this.tk().primary)
                    .borderRadius(4).padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  Text(rec.title)
                    .fontSize(15).fontWeight(FontWeight.Medium)
                    .fontColor(this.tk().onSurface)
                    .margin({ left: 8 }).layoutWeight(1)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.width('100%')

                Text(rec.text)
                  .fontSize(13).fontColor(this.tk().onSurfaceVariant)
                  .margin({ top: 6 }).width('100%')

                Row() {
                  Text(NotifyRecordStore.fmtAt(rec))
                    .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                    .fontFeature('tnum')
                  if (rec.firedMillis > 0) {
                    Text(' · 已发')
                      .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  } else {
                    Text(' · ' + this.remainText(rec, Date.now()))
                      .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                      .fontFeature('tnum')
                  }
                }
                .width('100%').margin({ top: 6 })
              }
              .width('100%').padding(14)
              .backgroundColor(this.tk().surface)
              .border({ width: 1, color: this.tk().outlineVariant })
              .borderRadius(12).margin({ bottom: 8 })
              .accessibilityText(kindLabel(rec.kind) + '，' + rec.title + '，' + rec.text +
                (rec.firedMillis > 0 ? '，已发出' : '，' + this.remainText(rec, Date.now())))
              }, (rec: NotifyRecord) => rec.key)
            }, (span: GroupSpan) => span.label + '#' + span.start)
          }
          .width('100%').padding({ left: 16, right: 16 })
        }
        .width('100%').layoutWeight(1)
        // ⚠️ 顶对齐必须挂 Scroll 自身：加在内层 Column 上不生效（内容不足一屏会被垂直居中）
        .align(Alignment.Top)
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
