/**
 * 一卡通详情页（M5-1）：余额 + 趋势 + 解析出的全部字段。
 *
 * 验收判据（ROADMAP §4 M5-1，可证伪）：
 *  1. 登录后显示余额；**登录判定看最终 URL 不看状态码**（CampusCardLogic.parse）；
 *  2. 「今日 / 近 N 天」趋势现算（ CampusCardBalanceLogic ），
 *     算不出来时给「记录中…」占位而不是让整行消失；
 *  3. **取不到 / 未登录 / 确实没有余额字段** 三态分明 —— 请求失败要说
 *     「重试」，说「未登录」会让用户白去登一次（2026-09-25 Android 踩过）。
 *
 * 数据来源：CampusCardService.fetchSnapshot（同步 Web cookie → GET 首页 →
 * 按最终 URL 解析）；趋势历史在 CampusCardStore（每次成功取数记一笔）。
 */

import { Context } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { CampusCardService } from '../service/CampusCardService.ts';
import { CampusCardStore } from '../data/CampusCardStore.ts';
import { CardEntry, CardSnapshot, balanceText } from '../corelogic/CampusCardLogic.ts';
import { BalanceTrend, emptyTrend, trendRowText } from '../corelogic/CampusCardBalanceLogic.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { SmsChallengeDialog } from '../components/SmsChallengeDialog.ets';

@Entry
@Component
struct CardPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State snap: CardSnapshot | null = null;
  @State busy: boolean = false;
  @State loaded: boolean = false;
  @State trend: BalanceTrend = emptyTrend();
  /** F01-03：自动重登触发短信二验时，就地弹验证码框（不重输学号密码）。 */
  @State private smsShow: boolean = false;

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 三态码：'none' | 'ok' | 'loggedOut' | 'failed'（UI 树里不能声明局部变量，绕一层）。 */
  private stateKind(): string {
    if (this.snap === null) return 'none';
    if (this.snap.failed) return 'failed';
    if (!this.snap.loggedIn) return 'loggedOut';
    return 'ok';
  }

  /** 解析出的条目（未登录/失败时为空）。 */
  private entries(): CardEntry[] {
    return this.snap !== null && !this.snap.failed && this.snap.loggedIn ? this.snap.entries : [];
  }

  /** 余额摘要（口径与 Android balanceText 1:1；详情页的未登录文案是「点下方按钮」）。 */
  private balanceLine(): string {
    return balanceText(this.snap, this.busy && !this.loaded, this.loaded, '未登录，点下方按钮登录');
  }

  /** 从快照取余额数值（记采样用）；取不到返回 null —— 不猜。 */
  private parsedAmount(): number | null {
    if (this.snap === null || this.snap.failed || !this.snap.loggedIn) return null;
    if (this.snap.entries.length === 0) return null;
    const raw: string = this.snap.entries[0].value.replace(/,/g, '');
    if (raw.length === 0) return null;
    const v: number = Number(raw);
    return Number.isFinite(v) ? v : null;
  }

  private async refresh(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const ctx: Context = getContext(this) as Context;
      const snap: CardSnapshot = await CampusCardService.fetchSnapshot(ctx);
      this.snap = snap;
      // F01-03：自动重登触发短信二验 → 就地弹框（短信已由学校发过一次，不重发）
      this.smsShow = snap.smsPending === true;
      // 只有「已登录 + 解析出金额」才记采样：未登录页面上那几个数字是登录页里的，
      // 记进去会污染趋势（Android 原注释同款纪律）
      this.trend = await CampusCardStore.record(this.parsedAmount());
      this.loaded = true;
      info('card page refresh kind=' + this.stateKind() + ' amount=' + this.parsedAmount());
    } catch (e) {
      warn('card page refresh fail: ' + (e as Error).message);
      this.snap = { entries: [], htmlSnippet: '', loggedIn: false, failed: true };
      this.loaded = true;
    }
    this.busy = false;
  }

  onPageShow(): void {
    // 从登录页返回时会再次触发 —— 会话刚建立，必须重取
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
        Text('一卡通').fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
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

      Scroll() {
        Column() {
          // ── 余额大数 ──
          Text(this.balanceLine())
            .fontSize(28).fontWeight(FontWeight.Bold)
            .fontFeature('tnum')
            .fontColor(this.stateKind() === 'ok' ? this.tk().onSurface : this.tk().onSurfaceVariant)
            .width('100%').padding({ left: 16, right: 16, top: 8 })

          // ── 趋势行（详情页恒定显示：算不出来也有「记录中…」解释） ──
          Text(trendRowText(this.trend))
            .fontSize(12).fontColor(this.tk().onSurfaceVariant)
            .width('100%').padding({ left: 16, right: 16, top: 4 })

          // ── 三态处置 ──
          if (this.stateKind() === 'failed') {
            // 取不到：如实说取不到，给重试
            Text('⚠️ 暂时取不到一卡通数据（网络或接口问题）')
              .fontSize(12).fontColor(this.tk().error).width('100%').padding(16)
            Button('重试')
              .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10).margin({ top: 8 })
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .onClick(() => {
                this.refresh();
              })
          } else if (this.stateKind() === 'loggedOut') {
            // 未登录：可处置状态 —— 给登录入口
            Text('一卡通会话未建立。登录后即可查看余额。')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
            Button('去一卡通登录')
              .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10).margin({ top: 8 })
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .onClick(() => {
                router.pushUrl({ url: 'pages/CardLoginPage' }).catch((e: Error) => {
                  warn('card -> login fail: ' + JSON.stringify(e));
                });
              })
          } else if (this.stateKind() === 'none') {
            Text('还没有数据，点右上角刷新。')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
          } else if (this.entries().length === 0) {
            // 已登录但解析不到余额字段：如实说，不显示成「¥」空值
            Text('已登录，但未在首页识别到余额字段（页面可能已改版）')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant).width('100%').padding(16)
          } else {
            // keyGenerator 单参（本编译器唯一编译得过的写法）
            ForEach(this.entries(), (entry: CardEntry) => {
                Row() {
                  Text(entry.label)
                    .fontSize(13).fontColor(this.tk().onSurfaceVariant).layoutWeight(1)
                  Text('¥' + entry.value)
                    .fontSize(13).fontColor(this.tk().onSurface).fontFeature('tnum')
                }
                .width('100%').padding(14).margin({ top: 8 })
                .backgroundColor(this.tk().surface)
                .border({ width: 1, color: this.tk().outlineVariant })
                .borderRadius(12)
              }, (entry: CardEntry) => entry.label + '=' + entry.value)
          }

          // ── 流水边界说明（#157：Android 探针已证 Web 端 302 到充值页，不伪造原生流水） ──
          Column() {
            Text('消费流水 / 明细')
              .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface).width('100%')
            Text('学校的一卡通流水只在 i北理（钉钉）客户端提供，网页端会跳到充值页。这里只显示余额与趋势，不提供流水入口，也不伪造明细。')
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
              .width('100%').margin({ top: 4 })
          }
          .width('100%').padding(16).margin({ top: 16 })
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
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
}
