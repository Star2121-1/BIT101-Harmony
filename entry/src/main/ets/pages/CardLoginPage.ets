/**
 * 一卡通登录页（M5-1）：用户在 Web 组件里走 CAS 登录一卡通首页，
 * App 抽 cookie 灌进 JAR_CARD，之后首页抓取只带 cookie。
 *
 * 链路（对照 Android DefaultCampusCardRepo）：
 *   GET dkykt.info.bit.edu.cn/home/openHomePageByCas
 *     → 302 sso.bit.edu.cn（CAS）→ 登录 → 302 回 dkykt（带 ticket）→ 200
 * 会话 cookie 落在 dkykt 域；登录判定看**最终 URL 主机**（ CampusCardLogic.parse）。
 *
 * ⚠️ 本页不碰任何凭据：学工号密码由用户在学校页面上自己输。
 */

import { webview } from '@kit.ArkWeb';
import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { HOME_URL, CampusCardService } from '../service/CampusCardService.ts';
import { CardCookieStore } from '../data/CardCookieStore.ts';
import { CampusCardStore } from '../data/CampusCardStore.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import {
  STORAGE_DARK, STORAGE_PALETTE, getPalette,
  STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET
} from '../data/ThemeStore.ts';

@Entry
@Component
struct CardLoginPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State status: string = '加载一卡通首页…';
  @State detail: string = '';
  @State busy: boolean = false;
  /** 已验证成功过（成功过就不再自动重复验证）。 */
  private verified: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();

  /** 纸墨重设计 2026-12-26：本页原先没有取色函数（全是默认灰底控件），补一个 p() 给页头/白卡/按钮取色用。 */
  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 抽 cookie + 抓一次首页验登录态（同步入口）。 */
  private async syncAndVerify(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = '正在同步 cookie…';
    try {
      const n: number = await CampusCardService.syncFromWeb();
      if (n === 0) {
        this.status = 'Web 里还没有一卡通会话（未登录或登录未完成）';
        this.busy = false;
        return;
      }
      this.status = '已抽到 ' + n + ' 条 cookie，正在验证…';
      const ctx: Context = getContext(this) as Context;
      const snap = await CampusCardService.fetchSnapshot(ctx);
      if (snap.failed) {
        // 请求失败 ≠ 未登录：说清楚是取数失败，别把用户指去登录
        this.status = '⚠️ 暂时取不到一卡通首页（网络或接口问题），稍后重试';
        this.busy = false;
        return;
      }
      if (!snap.loggedIn) {
        // 抽到了 cookie 但最终 URL 仍落在 sso ⇒ 会话没真正建立
        this.status = '⚠️ 已抽到 cookie 但服务端认为未登录（会话可能未完成）';
        this.busy = false;
        return;
      }
      this.verified = true;
      const first = snap.entries.length > 0 ? snap.entries[0] : null;
      this.detail = first !== null ? '余额 ¥' + first.value : '已登录，但未识别到余额字段';
      this.status = first !== null
        ? '✅ 一卡通会话就绪（余额 ¥' + first.value + '）'
        : '✅ 一卡通会话就绪（未识别到余额字段）';
      info('card verify ok entries=' + snap.entries.length);
    } catch (e) {
      warn('card sync/verify fail: ' + (e as Error).message);
      this.status = '⚠️ 验证失败：' + (e as Error).message;
    }
    this.busy = false;
  }

  /** 清除一卡通过会话（含落在 Web 组件里的登录态）。 */
  private async clearSession(): Promise<void> {
    await CardCookieStore.clear();
    await CampusCardStore.clear();
    this.verified = false;
    this.detail = '';
    this.status = '已清除一卡通过会话（Web 组件内的学校登录态一并清除，需重新登录）';
  }

  aboutToAppear(): void {
    info('card login page open');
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
    // ⚠️ build() 根部不声明局部变量（编译器只认根节点起手，2026-10-21 踩过）
    Column() {
      // 页头（纸墨重设计 2026-12-26）：改 ‹ 24 号 primary 放 44×44 热区 + a11y「返回」；
      // 标题 24/700 左对齐；右侧「验证」默认胶囊 → 文字钮。syncAndVerify / busy 语义原样不动。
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
        Text('一卡通登录')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
        Button('验证')
          .fontSize(13).fontWeight(FontWeight.Medium).height(44)
          .backgroundColor(Color.Transparent)
          .fontColor(this.busy ? this.p().textDisabled : this.p().primary)
          .enabled(!this.busy)
          .onClick(() => {
            this.syncAndVerify();
          })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      // 状态白卡（纸墨重设计 2026-12-26）：surface + 1vp outlineVariant + r12 + padding 14；左右留 16。
      Column() {
        Column() {
          Text(this.status).fontSize(13).fontColor(this.p().onSurfaceVariant).width('100%')

          if (this.detail.length > 0) {
            Text(this.detail).fontSize(13).fontColor(this.p().success)
              .width('100%').margin({ top: 4 })
          }

          Row() {
            // 「同步 cookie 并验证」是主 CTA → 主按钮（primary 底 onPrimary 字，高 44，r10，14/Medium）。
            Button('同步 cookie 并验证')
              .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10)
              .backgroundColor(this.p().primary)
              .fontColor(this.p().onPrimary)
              .enabled(!this.busy)
              .onClick(() => {
                this.syncAndVerify();
              })
            // 「清除会话」→ 文字钮（onSurfaceVariant 13/Medium，44 高热区）。
            Button('清除会话')
              .fontSize(13).fontWeight(FontWeight.Medium).height(44).margin({ left: 8 })
              .backgroundColor(Color.Transparent).fontColor(this.p().onSurfaceVariant)
              .enabled(!this.busy)
              .onClick(() => {
                this.clearSession();
              })
          }
          .width('100%').margin({ top: 10 })
        }
        .width('100%').padding(14)
        .backgroundColor(this.p().surface).borderRadius(12)
        .border({ width: 1, color: this.p().outlineVariant })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%').padding({ left: 16, right: 16, top: 4 })

      Web({
        src: HOME_URL,
        controller: this.controller
      })
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .onPageEnd((e: OnPageEndEvent) => {
          // 落回 dkykt 本站（不在 sso 上）且未验证过 ⇒ 登录链大概走完了，自动试一次
          if (!this.verified &&
            e.url.indexOf('dkykt.info.bit.edu.cn') >= 0 &&
            e.url.indexOf('sso.bit.edu.cn') < 0) {
            this.syncAndVerify();
          }
        })
        .layoutWeight(1)
    }
    .width('100%').height('100%')
    .backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
