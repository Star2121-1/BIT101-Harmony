/**
 * G07-11 C1 账号设置。
 * PRD §4 组2 项 2.1–2.3 → 本页
 *
 * ## 登出的边界（重要，从原 SettingsPage 文件头原样迁入）
 * 只清 **cookie + JWT**，**不清课表缓存**。
 * 理由是用户登出后仍应能离线看课表（那是他已经看到的公开数据），
 * 而「无 cookie 但有缓存」正好是自习卡 nologin 降级态的真实场景。
 *
 * 副作用 R4：登出唯一入口在 doLogout()，只在「退出登录」点击回调里调用。
 * 账号卡脱敏文案唯一格式化点在 `SessionStore.accountCardLabel()` / `maskStudentId()`。
 */

import { router } from '@kit.ArkUI';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { SessionStore, accountCardLabel, maskStudentId } from '../data/SessionStore.ts';
import type { SessionSnapshot } from '../data/SessionStore.ts';
import { PAGE_LOGIN } from '../corelogic/SearchNav.ts';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct AccountSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State studentId: string = '';
  @State loggedIn: boolean = false;
  /** 局部 busy：只锁本页按钮，不共享给其他二级页（Q4）。 */
  @State busy: boolean = false;
  @State accountCardText: string = '未登录 / 去登录';
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.refresh();
  }

  /** 账号切片只读本地快照，不发网络、不改会话。 */
  private async refresh(): Promise<void> {
    try {
      const snap: SessionSnapshot = await SessionStore.snapshot();
      this.studentId = snap.studentId;
      this.loggedIn = snap.hasSchoolCookies;
      this.accountCardText = accountCardLabel(snap);
    } catch (e) {
      warn('AccountSettings refresh fail: ' + JSON.stringify(e));
    }
  }

  /** 学号打码只做委派，脱敏规则仍在 data 层唯一实现。 */
  private maskedId(): string {
    return maskStudentId(this.studentId);
  }

  /** R4：唯一登出入口，点击才触发（Q5：不加二次确认）。 */
  private async doLogout(): Promise<void> {
    this.busy = true;
    try {
      await SessionStore.logoutAll();
      this.loggedIn = false;
      this.studentId = '';
      this.accountCardText = '未登录 / 去登录';
      this.toast = '已退出登录（课表缓存保留，仍可离线查看）';
      info('AccountSettings logout done (course cache kept)');
    } catch (e) {
      this.toast = '退出失败：' + (e as Error).message;
      warn('AccountSettings logout fail: ' + JSON.stringify(e));
    }
    this.busy = false;
  }

  private openLogin(): void {
    router.pushUrl({ url: PAGE_LOGIN }).catch((e: Error) => {
      this.toast = '跳转失败：' + JSON.stringify(e);
    });
  }

  @Builder
  groupTitle(text: string) {
    Text(text)
      .fontSize(11).fontColor(this.p().textPlaceholder).letterSpacing(0.6)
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
        Text('账号设置')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('账号')
          Column() {
            Row() {
              Text('学号').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.maskedId()).fontSize(13).fontColor(this.p().onSurfaceVariant)
            }.width('100%').padding({ bottom: 8 })

            Row() {
              Text('状态').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.loggedIn ? '已登录' : '未登录')
                .fontSize(13)
                .fontColor(this.loggedIn ? this.p().onSurfaceVariant : this.p().stateAttention)
            }.width('100%').padding({ bottom: 10 })

            Text('本版只提供学号/状态/登录登出，无昵称签名编辑（与 Android 的差异如实说明）')
              .fontSize(11).fontColor(this.p().textPlaceholder).width('100%').padding({ bottom: 10 })

            if (this.loggedIn) {
              // 纸墨重设计 2026-12-26：次按钮 → 文字钮（13/Medium，44 高热区）；退出语义色保留 error。
              Button('退出登录').fontSize(13).fontWeight(FontWeight.Medium).height(44).width('100%')
                .backgroundColor(Color.Transparent).fontColor(this.p().error).borderRadius(10)
                .enabled(!this.busy)
                .onClick(() => { this.doLogout(); })
            } else {
              // 去登录是主 CTA → 主按钮（primary 底 onPrimary 字，高 44，r10，14/Medium）。
              Button('去登录').fontSize(14).fontWeight(FontWeight.Medium).height(44).width('100%')
                .backgroundColor(this.p().primary).fontColor(this.p().onPrimary).borderRadius(10)
                .enabled(!this.busy)
                .onClick(() => { this.openLogin(); })
            }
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
