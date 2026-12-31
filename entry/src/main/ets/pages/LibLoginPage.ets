/**
 * 图书馆登录页（M5-3）：用户在 Web 组件里走 CAS 登录 lib 门户，
 * App 抽 cookie 灌进 JAR_LIB，之后借阅接口只带 cookie。
 *
 * 契约：BIT101-seat/docs/lib-borrow-contract.md §2 ——
 * GET lib.bit.edu.cn/login → 302 login.bit.edu.cn（跳转站）→ 302 sso.bit.edu.cn（真实登录页）
 *   → POST → 302 lib.bit.edu.cn/sso/login/3rd?ticket=ST-… → 200（会话 cookie 落 lib 域）。
 *
 * ⚠️ 本页不碰任何凭据：学号密码由用户在学校页面上自己输。
 * ⚠️ SameSite/域风险：lib 门户 cookie 能否被 fetchCookie 抽到、灌进 rcp 后能否过
 *    服务端校验——只有真机能证伪（与 eclass R8 同性质）。
 */

import { webview } from '@kit.ArkWeb';
import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { LOGIN_URL, PAGE_URL, LibBorrowService, LibBorrowResult } from '../service/LibBorrowService.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import {
  STORAGE_DARK, STORAGE_PALETTE, getPalette,
  STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET
} from '../data/ThemeStore.ts';

@Entry
@Component
struct LibLoginPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State status: string = '加载图书馆登录页…';
  @State detail: string = '';
  @State busy: boolean = false;
  /** 已验证成功过（成功过就不再自动重复验证）。 */
  private verified: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();

  /** 纸墨重设计 2026-12-26：本页原先没有取色函数（全是默认灰底控件），补一个 p() 给页头/白卡/按钮取色用。 */
  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 抽 cookie + 用 user-info 验一次（同步入口）。 */
  private async syncAndVerify(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = '正在同步 cookie…';
    try {
      const n: number = await LibBorrowService.syncFromWeb();
      if (n === 0) {
        this.status = 'Web 里还没有图书馆会话（未登录或登录未完成）';
        this.busy = false;
        return;
      }
      this.status = '已抽到 ' + n + ' 条 cookie，正在验证…';
      const ctx: Context = getContext(this) as Context;
      const r: LibBorrowResult = await LibBorrowService.fetchCurrent(ctx);
      if (r.kind === 'loggedOut') {
        // 抽到了 cookie 但 uid 仍空 ⇒ 会话没真正建立（域不匹配/未完成登录）
        this.status = '⚠️ 已抽到 cookie 但服务端认为未登录（会话可能未完成）';
        this.busy = false;
        return;
      }
      if (r.kind === 'failed') {
        this.status = '⚠️ 验证失败：' + r.reason;
        this.busy = false;
        return;
      }
      if (r.kind === 'smsPending') {
        // 自动重登触发了学校短信二验：本页只做 Web 登录验证，不代收验证码；
        // 引导到「图书馆」页就地续输（短信已由学校发过，这里绝不重发）。
        this.status = '⚠️ 学校要求短信验证，请到「图书馆」页输入验证码完成验证';
        this.busy = false;
        return;
      }
      // F01-03：显式判 ok（不能靠排除法窄化——LibBorrowResult 多了 smsPending 分支）
      if (r.kind === 'ok') {
        this.verified = true;
        this.detail = '当前在借 ' + r.records.length + ' 本';
        this.status = '✅ 图书馆会话就绪（在借 ' + r.records.length + ' 本）';
        info('lib verify ok n=' + r.records.length);
      }
    } catch (e) {
      warn('lib sync/verify fail: ' + (e as Error).message);
      this.status = '⚠️ 验证失败：' + (e as Error).message;
    }
    this.busy = false;
  }

  aboutToAppear(): void {
    info('lib login page open');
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
        Text('图书馆登录')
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

          // 「同步 cookie 并验证」是主 CTA → 主按钮（primary 底 onPrimary 字，高 44，r10，14/Medium）。
          Button('同步 cookie 并验证')
            .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10)
            .width('100%').margin({ top: 10 })
            .backgroundColor(this.p().primary)
            .fontColor(this.p().onPrimary)
            .enabled(!this.busy)
            .onClick(() => {
              this.syncAndVerify();
            })
        }
        .width('100%').padding(14)
        .backgroundColor(this.p().surface).borderRadius(12)
        .border({ width: 1, color: this.p().outlineVariant })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%').padding({ left: 16, right: 16, top: 4 })

      Web({
        src: LOGIN_URL,
        controller: this.controller
      })
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .onPageEnd((e: OnPageEndEvent) => {
          // 落回 lib/mylib 本站且未验证过 ⇒ 登录链大概走完了，自动试一次
          if (!this.verified &&
            (e.url.indexOf('lib.bit.edu.cn') >= 0)) {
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
