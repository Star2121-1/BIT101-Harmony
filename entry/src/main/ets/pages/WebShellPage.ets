/**
 * 通用 Web 壳（M4-4 点击动态跳课程页；M10-3 的 Web 壳雏形）。
 *
 * 为什么需要它而不是踢系统浏览器：eclass 会话 cookie 在**本 App 的 Web 组件**
 * 存储里（登录时留下的），系统浏览器不共享 ⇒ 踢过去 = 未登录状态看课程页。
 * App 内 Web 壳才能带着会话打开。
 *
 * 入参：router.pushUrl({ url: 'pages/WebShellPage', params: { url: 'https://…' } })
 * 只接受 http(s) 完整地址（契约：相对路径交给 Web 只会白屏）。
 */

import { webview } from '@kit.ArkWeb';
import { router, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { shouldHandOff, isHttpUrl } from '../corelogic/WebNavPolicy.ts';
import { warn } from '../core/log/BitLog.ts';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';

/** 默认页（拿不到入参时）：延河课堂首页。 */
const FALLBACK_URL: string = 'https://zy-eclass.bit.edu.cn/';

@Entry
@Component
struct WebShellPage {
  // 纸墨重设计：页头取色走 gridTokens（只影响壳的配色，Web 容器逻辑不变）。
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State pageUrl: string = FALLBACK_URL;
  @State title: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    try {
      const params = router.getParams() as Record<string, string> | undefined;
      if (params !== undefined && typeof params['url'] === 'string') {
        const u: string = (params['url'] as string).trim();
        if (u.startsWith('http://') || u.startsWith('https://')) {
          this.pageUrl = u;
        }
      }
    } catch (e) {
      // 拿不到参数就用默认页，不崩
    }
    if (this.title.length === 0) {
      this.title = this.pageUrl.indexOf('zy-eclass.bit.edu.cn') >= 0 ? '延河课堂' : '网页';
    }
  }

  /** G07-06：外部链接交系统浏览器；内部域（含 CAS/eclass）留在 WebView 保住会话。 */
  private handOffExternal(url: string): boolean {
    if (!isHttpUrl(url) || !shouldHandOff(url)) {
      return false;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    ctx.startAbility({ action: 'ohos.want.action.viewData', uri: url })
      .catch((e: Error) => {
        warn('WebShell handoff fail: ' + JSON.stringify(e));
        promptAction.showToast({ message: '没有可用的浏览器。地址：' + url });
      });
    return true;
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
      // 页头（纸墨重设计 R1）：返回 ‹ 24 号 primary 放 44×44 热区；标题 24/700 左对齐、56 高、底 1vp 细线；
      // 「刷新」改文字钮（13/500 primary、44 高热区），回调仍是 controller.refresh()，Web 容器逻辑一字未动。
      Row() {
        Column() {
          Text('‹')
            .fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text(this.title)
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Column() {
          Text('刷新')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
        }
        .height(44).padding({ left: 12, right: 4 }).justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.controller.refresh();
        })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .border({ width: { bottom: 1 }, color: this.tk().outlineVariant })

      Web({
        src: this.pageUrl,
        controller: this.controller
      })
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .onLoadIntercept((event: OnLoadInterceptEvent) => {
          return this.handOffExternal(event.data.getRequestUrl());
        })
        .layoutWeight(1)
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
