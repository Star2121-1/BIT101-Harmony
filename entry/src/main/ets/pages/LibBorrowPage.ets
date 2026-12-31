/**
 * 图书馆借阅页（M5-3）：当前在借 / 历史借阅两栏。
 *
 * 验收判据（ROADMAP §4 M5-3，可证伪）：
 *  1. 有借阅时列出书名与剩余天数（statusText 现算，不存展示串）；
 *  2. 无借阅时也正常显示「当前没有在借的书」；
 *  3. **未登录 / 取不到 / 确实没有** 三态分明 —— 把「取不到」显示成「0 本」
 *     会在真正该提醒的时候告诉用户「你没借书」（Android 原注释就是这个风险）。
 *
 * 数据来源：LibBorrowService（user-info 判登录 → sversion → data 接口 → 解析）。
 */

import { Context } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { LibBorrowService, LibBorrowResult } from '../service/LibBorrowService.ts';
import { BorrowRecord, cardSummary, statusText, dueText } from '../corelogic/LibBorrowLogic.ts';
import { ServiceAlertRunner } from '../service/ServiceAlertRunner.ts';
import type { DateTime } from '../corelogic/timeutil.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { SmsChallengeDialog } from '../components/SmsChallengeDialog.ets';

@Entry
@Component
struct LibBorrowPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  /** 'current' = 当前在借；'history' = 历史借阅。 */
  @State tab: string = 'current';
  @State current: LibBorrowResult | null = null;
  @State history: LibBorrowResult | null = null;
  @State busy: boolean = false;
  @State loaded: boolean = false;
  /** F01-03：自动重登触发短信二验时，就地弹验证码框（不重输学号密码）。 */
  @State private smsShow: boolean = false;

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

  private shown(): LibBorrowResult | null {
    return this.tab === 'current' ? this.current : this.history;
  }

  private shownRecords(): BorrowRecord[] {
    const r: LibBorrowResult | null = this.shown();
    return r !== null && r.kind === 'ok' ? r.records : [];
  }

  /**
   * 当前栏状态码（'none' | 'ok' | 'loggedOut' | 'failed'）。
   * ⚠️ 之所以绕这一层：UI 构建树里**不许声明局部变量**（本编译器直接拒
   * 「Only UI component syntax can be written here」），而多次调 this.shown()
   * 又没法做类型窄化 ⇒ 用字符串状态码绕开，判据仍然挂在同一个对象上。
   */
  private stateKind(): string {
    const r: LibBorrowResult | null = this.shown();
    return r === null ? 'none' : r.kind;
  }

  /** failed 态的原因文案。 */
  private failReason(): string {
    const r: LibBorrowResult | null = this.shown();
    return r !== null && r.kind === 'failed' ? r.reason : '';
  }

  /** 摘要行（当前栏才有意义；历史栏只报条数）。 */
  private summaryText(): string {
    if (this.tab === 'history') {
      const r: LibBorrowResult | null = this.history;
      if (r !== null && r.kind === 'ok') {
        return '历史共 ' + r.records.length + ' 条（纯展示，不参与提醒）';
      }
      return '';
    }
    const r: LibBorrowResult | null = this.current;
    if (r === null || r.kind !== 'ok') {
      return '';
    }
    return cardSummary(r.records, this.now());
  }

  private async refresh(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const ctx: Context = getContext(this) as Context;
      // 两个来源并行（与 Android CampusServiceViewModel 的 async 同款）
      const cur: Promise<LibBorrowResult> = LibBorrowService.fetchCurrent(ctx);
      const his: Promise<LibBorrowResult> = LibBorrowService.fetchHistory(ctx);
      this.current = await cur;
      this.history = await his;
      // F01-03：自动重登触发短信二验 → 就地弹框（短信已由学校发过一次，不重发）
      this.smsShow = this.current.kind === 'smsPending';
      this.loaded = true;
      info('lib page refresh cur=' + this.current.kind + ' his=' + this.history.kind);
      // ⚠️ 只有「当前在借且确实取到」才判；loggedOut/failed/历史栏一律不判，
      // 否则网络抖一下就会把该发的到期提醒静默吃掉（Android LibBorrowChecker 纪律）。
      if (this.current.kind === 'ok') {
        ServiceAlertRunner.checkLib(this.current.records).then((out) => {
          info('lib alert ran=' + out.ran + ' published=' + out.published + ' reason=' + out.reason);
        }).catch((e: Error) => {
          warn('lib alert fail: ' + JSON.stringify(e));
        });
      }
    } catch (e) {
      warn('lib page refresh fail: ' + (e as Error).message);
      this.current = { kind: 'failed', reason: (e as Error).message };
      this.loaded = true;
    }
    this.busy = false;
  }

  aboutToAppear(): void {
    this.refresh();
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
    // ⚠️ build() 根部不声明局部变量（编译器只认根节点起手）
    Column() {
      // ── 页头（纸墨重设计 2026-12-19）：‹ 24 号放 44×44 热区 + 24/700 左对齐标题 + 文字钮 ──
      Row() {
        Column() {
          Text('‹').fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('图书馆').fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
        Text('刷新')
          .fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.busy ? this.tk().textDisabled : this.tk().primary)
          .height(44).padding({ left: 10, right: 6 }).textAlign(TextAlign.Center)
          .onClick(() => {
            if (!this.busy) {
              this.refresh();
            }
          })
      }.width('100%').height(56).padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)

      // ── 两栏切换（纸墨：同级切换用下划线分段，选中墨字 Medium + 底边 2vp primary，高 44）──
      Row() {
        Text('当前在借')
          .fontSize(14).layoutWeight(1).textAlign(TextAlign.Center)
          .fontWeight(this.tab === 'current' ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tab === 'current' ? this.tk().onSurface : this.tk().textPlaceholder)
          .height(44)
          .border({ width: { bottom: 2 }, color: this.tab === 'current' ? this.tk().primary : Color.Transparent })
          .onClick(() => {
            this.tab = 'current';
          })
        Text('历史借阅')
          .fontSize(14).layoutWeight(1).textAlign(TextAlign.Center)
          .fontWeight(this.tab === 'history' ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tab === 'history' ? this.tk().onSurface : this.tk().textPlaceholder)
          .height(44)
          .border({ width: { bottom: 2 }, color: this.tab === 'history' ? this.tk().primary : Color.Transparent })
          .margin({ left: 8 })
          .onClick(() => {
            this.tab = 'history';
          })
      }.width('100%').padding({ left: 16, right: 16, top: 4 })

      if (this.summaryText().length > 0) {
        Text(this.summaryText())
          .fontSize(12).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding({ left: 16, right: 16, top: 8 })
      }

      // ── 列表 / 三态 ──
      // ⚠️ 整棵树里不声明任何局部变量（见 stateKind 注释）；分支判据用取值方法
      Scroll() {
        Column() {
          if (this.busy && !this.loaded) {
            Text('正在查借阅…')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
          } else if (this.stateKind() === 'none') {
            Text('还没有数据，点右上角刷新。')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
          } else if (this.stateKind() === 'loggedOut') {
            // 未登录：可处置状态 —— 给登录入口，**不是**「0 本」
            Text('图书馆会话未建立。登录后即可查看在借图书。')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
            Button('去图书馆登录')
              .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10).margin({ top: 8 })
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .onClick(() => {
                router.pushUrl({ url: 'pages/LibLoginPage' }).catch((e: Error) => {
                  warn('lib -> login fail: ' + JSON.stringify(e));
                });
              })
          } else if (this.stateKind() === 'failed') {
            // 取不到：如实说取不到，给重试 —— **绝不显示成「0 本」**
            Text('⚠️ 暂时取不到借阅数据：' + this.failReason())
              .fontSize(12).fontColor(this.tk().error).width('100%').padding(16)
            Button('重试')
              .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10).margin({ top: 8 })
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .onClick(() => {
                this.refresh();
              })
          } else if (this.shownRecords().length === 0) {
            Text(this.tab === 'current' ? '当前没有在借的书。' : '没有历史借阅记录。')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
          } else {
            // keyGenerator 单参（与 DdlPage 唯一编译得过的写法一致；
            // 双参 + 可选参在这个编译器下会连环报错）
            ForEach(this.shownRecords(), (rec: BorrowRecord) => {
                Column() {
                  Text(rec.title.length > 0 ? rec.title : '（无题名）')
                    .fontSize(15).fontWeight(FontWeight.Medium).layoutWeight(1)
                    .fontColor(this.tk().onSurface)
                  Text((rec.author.length > 0 ? rec.author + ' · ' : '') +
                    (rec.location.length > 0 ? rec.location : ''))
                    .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                    .width('100%').margin({ top: 2 })
                  Row() {
                    Text('应还 ' + dueText(rec))
                      .fontSize(11).fontColor(this.tk().onSurfaceVariant).fontFeature('tnum')
                      .layoutWeight(1)
                    Text(statusText(rec, this.now()))
                      .fontSize(11)
                      .fontColor(this.isOverdue(rec) ? this.tk().error : this.tk().onSurfaceVariant)
                  }
                  .width('100%').margin({ top: 2 })
                }
                .width('100%').padding(14).margin({ top: 8 })
                .backgroundColor(this.tk().surface)
                .border({ width: 1, color: this.tk().outlineVariant })
                .borderRadius(12)
                // 键内容派生：书名 + ISBN + 应还日（接口不给 id）
              }, (rec: BorrowRecord) => rec.key)
            }
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 16 })
      }
      .layoutWeight(1)
      // ⚠️ 顶对齐必须挂 Scroll 自身：加在内层 Column 上不生效（内容不足一屏会被垂直居中）
      .align(Alignment.Top)

      // F01-03：短信二验就地续输（覆盖层，居中）；成功即重取、取消即复位
      if (this.smsShow) {
        Stack() {
          SmsChallengeDialog({
            show: true,
            onSuccess: () => {
              this.smsShow = false;
              this.refresh();
            },
            onCancel: () => {
              this.smsShow = false;
              this.refresh();
            }
          })
        }
        .width('100%').height('100%')
        .backgroundColor('#66000000')
        .position({ x: 0, y: 0 })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 已逾期（状态文案标红用）。 */
  private isOverdue(rec: BorrowRecord): boolean {
    if (rec.dueAt === null) {
      return false;
    }
    return rec.dueAt.day < this.now().day;
  }
}
