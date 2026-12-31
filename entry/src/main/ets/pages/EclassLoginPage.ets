/**
 * 延河课堂（eclass）登录页（M4-1）。
 *
 * 形态照搬 Android：用户在 Web 组件里完成 Keycloak + CAS broker 登录，
 * App 抽 cookie 灌进 rcp 罐，之后 `/api/` 只读请求全走 rcp。
 *
 * 验收判据（ROADMAP §4 M4-1，可证伪）：
 *  1. 能拿到 eclass 会话 cookie —— syncFromWeb 条数 > 0；
 *  2. 拿到后 `/api/user/recently-visited-courses` 返回 200 且有 visited_courses；
 *  3. 失败时打出 **hop 轨迹**（每一次 onPageBegin/onPageEnd 的 URL 都上屏 + 进 hilog）。
 *
 * ⚠️ 本页不碰任何凭据：账号密码/验证码由用户在学校页面上自己输。
 * ⚠️ SameSite 风险 R8：Keycloak broker 的 cookie 能否被 fetchCookie 抽到、
 *    灌进 rcp 后能否过服务端校验——**只有真机能证伪**，单测证明不了。
 */

import { webview } from '@kit.ArkWeb';
import { router } from '@kit.ArkUI';
import { ECLASS_HOME, EclassService } from '../service/EclassService.ts';
import { EclassSyncService, SyncStats } from '../service/EclassSyncService.ts';
import { EclassCookieStore } from '../data/EclassCookieStore.ts';
import { DdlStore } from '../data/DdlStore.ts';
import { info, warn } from '../core/log/BitLog.ts';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import {
  STORAGE_DARK, STORAGE_PALETTE, getPalette,
  STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET
} from '../data/ThemeStore.ts';

/** hop 轨迹最多保留条数（防无限增长）。 */
const MAX_HOPS: number = 40;

@Entry
@Component
struct EclassLoginPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State status: string = '加载延河课堂…';
  @State hops: string = '';
  @State result: string = '';
  @State busy: boolean = false;
  /** 已验证成功过（成功过就不再自动重复验证，避免每帧都打接口）。 */
  private verified: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();

  private hopCount: number = 0;

  /** 纸墨重设计 2026-12-26：本页原先没有取色函数（全是默认灰底控件），补一个 p() 给页头/白卡/按钮取色用。 */
  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 记一跳（上屏 + hilog）。url 是唯一事实，不加工。 */
  private addHop(phase: string, url: string): void {
    this.hopCount += 1;
    const line: string = '#' + this.hopCount + ' ' + phase + ' ' + url;
    info('eclass hop ' + line);
    const lines: string[] = this.hops.length > 0 ? this.hops.split('\n') : [];
    lines.push(line);
    if (lines.length > MAX_HOPS) {
      lines.splice(0, lines.length - MAX_HOPS);
    }
    this.hops = lines.join('\n');
  }

  /** 抽 cookie + 真调一次接口验证（同步入口）。 */
  private async syncAndVerify(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = '正在同步 cookie…';
    try {
      const ctx = getContext(this) as Context;
      const n: number = await EclassService.syncFromWeb();
      if (n === 0) {
        this.status = 'Web 里还没有 eclass 会话（未登录或登录未完成）';
        this.busy = false;
        return;
      }
      this.status = '已抽到 ' + n + ' 条 cookie，正在验证…';
      const courses = await EclassService.getVisitedCourses(ctx);
      this.verified = true;
      this.result = '课程 ' + courses.length + ' 门：' +
        courses.slice(0, 5).map((c) => c.name).join('、') +
        (courses.length > 5 ? ' …' : '');
      this.status = '✅ eclass 会话就绪（' + courses.length + ' 门课）';
      info('eclass verify ok courses=' + courses.length);
    } catch (e) {
      const msg: string = (e as Error).message;
      warn('eclass sync/verify fail: ' + msg);
      this.status = '⚠️ 验证失败：' + msg;
    }
    this.busy = false;
  }

  /** 清 eclass 会话（Prefs + rcp 罐 + Web 存储三处）。 */
  private async clearSession(): Promise<void> {
    await EclassCookieStore.clear();
    this.verified = false;
    this.result = '';
    this.status = '已清除 eclass 会话（可重新登录）';
    this.controller.refresh();
  }

  /** 同步作业（M4-2）：课程 → 动态 → DDL 落库。会话失效会抛错。 */
  private async syncHomework(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = '正在同步作业…';
    try {
      const ctx = getContext(this) as Context;
      const s: SyncStats = await EclassSyncService.sync(ctx);
      this.status = '同步完成：' + s.courses + ' 门课 / ' + s.activities + ' 条动态 / ' +
        s.items + ' 条作业（新 ' + s.added + ' · 更 ' + s.updated +
        '，失败课程 ' + s.failedCourses + '）';
      const all = await DdlStore.load();
      this.result = '库内共 ' + all.length + ' 条，最近：' +
        all.slice(0, 3).map((d) => d.title + '@' + d.text).join('；');
      info('eclass homework sync ui ok total=' + all.length);
    } catch (e) {
      const msg: string = (e as Error).message;
      warn('eclass homework sync ui fail: ' + msg);
      this.status = '⚠️ 同步失败：' + msg;
    }
    this.busy = false;
  }

  aboutToAppear(): void {
    info('eclass login page open');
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
      // ── 顶栏 ──
      // 页头（纸墨重设计 2026-12-26）：改 ‹ 24 号 primary 放 44×44 热区 + a11y「返回」；
      // 标题 24/700 左对齐；右侧「验证」默认胶囊 → 文字钮。syncAndVerify 原样不动。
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
        Text('延河课堂登录')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
        Button('验证')
          .fontSize(13).fontWeight(FontWeight.Medium).height(44)
          .backgroundColor(Color.Transparent)
          .fontColor(this.p().primary)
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

          if (this.result.length > 0) {
            Text(this.result).fontSize(13).fontColor(this.p().success)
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

          // ── 操作行 ──
          // 「同步作业」「清除会话」→ 文字钮（onSurfaceVariant 13/Medium，44 高热区）。
          Row() {
            Button('同步作业')
              .fontSize(13).fontWeight(FontWeight.Medium).height(44)
              .backgroundColor(Color.Transparent).fontColor(this.p().onSurfaceVariant)
              .enabled(!this.busy)
              .onClick(() => {
                this.syncHomework();
              })
            Button('清除会话')
              .fontSize(13).fontWeight(FontWeight.Medium).height(44).margin({ left: 8 })
              .backgroundColor(Color.Transparent).fontColor(this.p().onSurfaceVariant)
              .onClick(() => {
                this.clearSession();
              })
          }
          .width('100%').margin({ top: 4 })
        }
        .width('100%').padding(14)
        .backgroundColor(this.p().surface).borderRadius(12)
        .border({ width: 1, color: this.p().outlineVariant })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%').padding({ left: 16, right: 16, top: 4 })

      // ── hop 轨迹 ──
      Text('跳转轨迹（每一次页面加载）：')
        .fontSize(11).fontColor(this.p().textPlaceholder).width('100%')
        .padding({ left: 16, right: 16, top: 10 })
      Scroll() {
        Text(this.hops.length > 0 ? this.hops : '（暂无）')
          .fontSize(10).fontColor(this.p().textPlaceholder).width('100%')
      }
      .layoutWeight(1)
      .padding({ left: 16, right: 16 })
      .align(Alignment.Top)

      // ── Web 壳 ──
      Web({
        src: ECLASS_HOME,
        controller: this.controller
      })
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .onPageBegin((e: OnPageBeginEvent) => {
          this.addHop('begin', e.url);
        })
        .onPageEnd((e: OnPageEndEvent) => {
          this.addHop('end  ', e.url);
          // 落回 eclass 本站且未验证过 ⇒ 登录链路大概走完了，自动试一次
          if (!this.verified && e.url.indexOf('zy-eclass.bit.edu.cn') >= 0) {
            this.syncAndVerify();
          }
        })
        .onErrorReceive((e: OnErrorReceiveEvent) => {
          const u: string = e.request ? e.request.getRequestUrl() : '';
          warn('eclass web error: ' + u);
          this.status = '⚠️ 页面资源加载出错：' + u;
        })
        .layoutWeight(2)
    }
    .width('100%').height('100%')
    .backgroundColor(this.p().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
