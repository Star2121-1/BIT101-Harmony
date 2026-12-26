/**
 * G07-11 · 设置一级索引页（入口卡列表）。
 *
 * 改造自原 1566 行巨型设置页；13 组 + 开发者选项已按 PRD §4 拆到 9 张新建二级页
 * 与 2 张复用页。本页**只做展示 + pushUrl**：
 * - 不实现 aboutToAppear —— 因此不存在任何进页自动取数/网络/会话路径（R1–R6 红线）；
 * - onPageShow 内只做一次本地只读 snapshot（无外网），用于账号卡文案回刷；
 * - 卡片目录来自 corelogic/SettingIndexCards.ts（唯一真相），本页不再维护第二份清单。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { SessionStore, accountCardLabel } from '../data/SessionStore.ts';
import type { SessionSnapshot } from '../data/SessionStore.ts';
import { SETTING_CARDS } from '../corelogic/SettingIndexCards.ts';
import type { SettingCard } from '../corelogic/SettingIndexCards.ts';
import { warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  /** 账号卡文案（显示态，不是会话真相；只在本页 onPageShow 重算）。 */
  @State accountCardText: string = '未登录 / 去登录';
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 每次页面显示重读本地快照：登录/登出返回后账号卡当场更新（PRD T4）。 */
  onPageShow(): void {
    void this.refreshAccountCard();
  }

  private async refreshAccountCard(): Promise<void> {
    try {
      const snap: SessionSnapshot = await SessionStore.snapshot();
      this.accountCardText = accountCardLabel(snap);
    } catch (e) {
      warn('SettingsPage account card fail: ' + JSON.stringify(e));
      this.accountCardText = '未登录 / 去登录';
    }
  }

  /** 卡片点击：无参数 push；失败给一行可见提示，不静默吞掉。 */
  private pushCard(route: string): void {
    router.pushUrl({ url: route }).catch((e: Error) => {
      warn('SettingsPage push fail: ' + JSON.stringify(e));
      this.toast = '打不开这个页面，请稍后重试';
    });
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
      // 页头（纸墨重设计 2026-12-19）：返回 ‹ 24 号 primary 放 44×44 热区；
      // 标题 24/700 左对齐（不再 16 居中），去掉右侧占位 Text。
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
        Text('设置')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          ForEach(SETTING_CARDS, (card: SettingCard) => {
            Column() {
              Row() {
                Column() {
                  Text(card.title)
                    .fontSize(15).lineHeight(22).fontWeight(FontWeight.Medium)
                    .fontColor(this.p().onSurface)
                    .width('100%')
                  Text(card.subtitle)
                    .fontSize(12).fontColor(this.p().onSurfaceVariant)
                    .width('100%').margin({ top: 3 })
                  if (card.route === 'pages/AccountSettingsPage') {
                    Text(this.accountCardText)
                      .fontSize(12).fontColor(this.p().textPlaceholder)
                      .width('100%').margin({ top: 3 })
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text('›')
                  .fontSize(13).fontColor(this.p().textPlaceholder)
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .margin({ bottom: 8 })
            .backgroundColor(this.p().surface)
            .border({ width: 1, color: this.p().outlineVariant })
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              this.pushCard(card.route);
            })
          }, (card: SettingCard) => card.route)

          if (this.toast.length > 0) {
            Text(this.toast)
              .fontSize(11).fontColor(this.p().stateAttention)
              .width('100%').padding({ top: 6, bottom: 6 })
          }

          Text('')
            .height(24)
        }
        .width('100%').padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%').height('100%')
    .backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
