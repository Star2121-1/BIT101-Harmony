/**
 * G07-11 C5 成绩设置。
 * PRD §4 组4 项 4.1–4.4 → 本页
 *
 * 副作用 R1：`runScoreCheckNow()`（网络 + 学校认证重试）只在「开始」点击时调用；
 * 进页 `aboutToAppear` 只读 `ScoreCheckRunner.lastStatus()` 的最近状态文案。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { ScoreCheckRunner } from '../service/ScoreCheckRunner.ts';
import { statusText, ScoreCheckCode } from '../corelogic/ScoreCheckLogic.ts';
import { PAGE_SCORE } from '../corelogic/SearchNav.ts';
import { warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct ScoreSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State scoreLine: string = '';
  /** 局部 busy：检查中只锁本页按钮。 */
  @State busy: boolean = false;
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.loadScoreLine();
  }

  /** 只读上一次检查的状态（无网络），如实上屏。 */
  private async loadScoreLine(): Promise<void> {
    try {
      const st = await ScoreCheckRunner.lastStatus();
      this.scoreLine = statusText(st);
    } catch (e) {
      this.scoreLine = '最近检查状态不可用';
      warn('ScoreSettings loadScoreLine fail: ' + JSON.stringify(e));
    }
  }

  /**
   * 手动跑一次出分检查（force = 跳过 12h 闸门）。
   * 结果如实写进 scoreLine：几类失败的下步动作完全不同，不能都写成「失败」。
   */
  private async runScoreCheckNow(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.toast = '';
    try {
      const ctx: Context = getContext(this) as Context;
      const out = await ScoreCheckRunner.check(ctx, true, true);
      if (!out.ran) {
        this.scoreLine = out.reason;
      } else if (out.code === ScoreCheckCode.OK) {
        let t: string = '刚检查：' + out.count + ' 门课';
        if (out.newCount > 0) {
          t = t + '（新出分 ' + out.newCount + ' 门）';
        }
        this.scoreLine = t;
      } else if (out.code === ScoreCheckCode.AUTH_FAILED) {
        this.scoreLine = '学校未通过登录（重试无效，请确认学号密码）';
      } else if (out.code === ScoreCheckCode.NEED_SMS) {
        this.scoreLine = '学校要求短信验证，本次无法检查';
      } else if (out.code === ScoreCheckCode.NOT_LOGGED_IN) {
        this.scoreLine = '还没保存学号密码（去「成绩查询」里保存）';
      } else {
        this.scoreLine = '检查失败' + (out.detail === null ? '' : '：' + out.detail);
      }
    } catch (e) {
      this.toast = '检查异常：' + (e as Error).message;
    }
    this.busy = false;
  }

  @Builder
  groupTitle(text: string) {
    Text(text).fontSize(11).fontColor(this.p().textPlaceholder).letterSpacing(0.6)
      .width('100%').padding({ left: 4, top: 18, bottom: 6 })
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
        Text('成绩')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('成绩')
          Column() {
            Row() {
              Text('成绩查询').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('按学期查看').fontSize(12).fontColor(this.p().onSurfaceVariant)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').onClick(() => {
              router.pushUrl({ url: PAGE_SCORE }).catch((e: Error) => {
                this.toast = '跳转失败：' + JSON.stringify(e);
              });
            })

            Row() {
              Text('出分提醒').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('开关在提醒设置里').fontSize(11).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })

            Row() {
              Text('立即检查一次').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              // 纸墨重设计 2026-12-26：默认灰底胶囊按钮 → 文字钮（primary 13/Medium，44 高热区；busy 用 textDisabled）。
              Button(this.busy ? '检查中…' : '开始')
                .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                .backgroundColor(Color.Transparent)
                .fontColor(this.busy ? this.p().textDisabled : this.p().primary)
                .enabled(!this.busy)
                .onClick(() => { this.runScoreCheckNow(); })
            }.width('100%').padding({ top: 10 })

            Text(this.scoreLine).fontSize(12).fontColor(this.p().onSurfaceVariant)
              .width('100%').padding({ top: 8 })
          }
          .width('100%').padding(16)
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
