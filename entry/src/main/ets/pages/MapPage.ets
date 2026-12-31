/**
 * 「图」页 —— 校园地图（1:1 对齐 BIT101-S 的 MapScreen / MapViewModel）。
 *
 * ## 实现形态
 * 原生 ArkUI 负责「壳」（左上 FAB 列 / 底部缩放栏 / ODbL 署名，配色走 gridTokens），
 * WebView 加载 rawfile/map.html 里的**内联瓦片引擎**负责「地图本身」：
 * - 瓦片源与 Android 完全同源：`https://map.bit101.flwfdd.xyz/tile/{z}/{col}/{row}.png`
 * - 坐标口径 = Web-Mercator 归一化 0..1，z15~z18（Android MapState(19, ...)）
 * - 拖拽 / 滚轮 / 双指缩放都在引擎里，经纬度换算见 corelogic/MapTileMath.ts
 *
 * ## 为什么不用系统地图 / 在线瓦片库
 * 用户拍板「按 Android 来、功能一样」——Android 就是自有瓦片地图 + 4 校区按钮。
 * 系统地图 `geo:` URI 只能跳出去、没有内嵌瓦片视野，做不到肉眼一致。
 *
 * ## ODbL 合规
 * 瓦片底图是 OpenStreetMap（自有服务只是反代，MapCampus.kt 注释实证），
 * ODbL 要求署名 ⇒ 右下角常驻「© OpenStreetMap contributors」（与 Android 一致）。
 */

import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette } from '../data/ThemeStore.ts';
import { CAMPUSES, findCampus } from '../corelogic/CampusCenters.ts';
import type { CampusCenter } from '../corelogic/CampusCenters.ts';
import { info, warn } from '../core/log/BitLog.ts';
import {
  scaleToZoom, normalizeScale, DEFAULT_MAP_SCALE, MAP_SCALE_MIN, MAP_SCALE_MAX, MAP_SCALE_STEP
} from '../corelogic/MapScaleLogic.ts';
import { loadMapScale, saveMapScale } from '../data/MapSettingsStore.ts';
import { consumeMapTarget } from '../corelogic/MapTarget.ts';
import type { MapTarget } from '../corelogic/MapTarget.ts';
import { shouldHandOff, isHttpUrl } from '../corelogic/WebNavPolicy.ts';

/** 倍率口径单一来源 corelogic/MapScaleLogic.ts（G07-05），这里只做本地别名。 */
const SCALE_MIN: number = MAP_SCALE_MIN;
const SCALE_MAX: number = MAP_SCALE_MAX;
const SCALE_STEP: number = MAP_SCALE_STEP;

@Component
export struct MapPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State private currentCampus: string = '良乡校区';
  @State private showBottomBar: boolean = false;
  /** 默认 1 倍（用户拍板）：z15 视野最大；实际值从 Prefs 读回（G07-05）。 */
  @State private mapScale: number = DEFAULT_MAP_SCALE;
  @State private tip: string = '';

  private controller: webview.WebviewController = new webview.WebviewController();

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    this.currentCampus = CAMPUSES[0].name;
    this.loadScale();
  }

  /** 读回上次缩放倍率（G07-05：切 Tab / 杀进程重启都保持）。 */
  private async loadScale(): Promise<void> {
    this.mapScale = await loadMapScale();
  }

  /**
   * G07-14：ODbL 署名链接（openstreetmap.org/copyright）交系统浏览器。
   * 复用 G07-06 的 WebNavPolicy 判据（非内部域一律交出），不在 WebView 内打开。
   */
  private handOffExternal(url: string): boolean {
    if (!isHttpUrl(url) || !shouldHandOff(url)) {
      return false;
    }
    const ctx = getContext(this) as common.UIAbilityContext;
    ctx.startAbility({ action: 'ohos.want.action.viewData', uri: url })
      .catch((e: Error) => {
        warn('MapPage handoff fail: ' + JSON.stringify(e));
      });
    return true;
  }

  /**
   * WebView 加载完本地引擎后定位（G07-04）。
   * 优先消费课表/考试教室带来的定位目标（一次性），否则落到当前校区。
   */
  private onPageEnd(): void {
    const target: MapTarget | null = consumeMapTarget();
    if (target !== null) {
      this.currentCampus = target.campus;
      this.mapScale = normalizeScale(target.scale);
      this.gotoXY(target.x, target.y);
      this.tip = '已定位到' + target.name;
      info('MapPage focus target ' + target.name + ' z=' + scaleToZoom(this.mapScale).toFixed(2));
      return;
    }
    this.gotoCampus(this.currentCampus);
    const c: CampusCenter | null = findCampus(this.currentCampus);
    if (c !== null) {
      info('MapPage loaded, focus ' + c.name + ' (' + c.lon + ',' + c.lat + ')');
    }
  }

  /** 直接用归一化坐标驱动引擎（不查校区表，定位目标用）。 */
  private gotoXY(x: number, y: number): void {
    this.controller.runJavaScript('window.MapEngine && window.MapEngine.goto(' +
      x.toFixed(6) + ',' + y.toFixed(6) + ',' + scaleToZoom(this.mapScale).toFixed(2) + ')')
      .catch((e: Error) => warn('MapEngine.goto fail: ' + JSON.stringify(e)));
  }

  /** 切校区：记高亮 + 通知引擎滚过去 + 弹一次提示（对齐 Android snackbar）。 */
  private gotoCampus(name: string): void {
    const c: CampusCenter | null = findCampus(name);
    if (c === null) {
      warn('MapPage unknown campus: ' + name);
      return;
    }
    this.currentCampus = name;
    this.gotoXY(c.x, c.y);
    this.tip = '已切换到' + c.name;
  }

  /** 缩放滑杆 → 引擎层级（1..5 映射到 z15..18）。 */
  private onScaleChange(value: number): void {
    this.mapScale = value;
    saveMapScale(value).catch((e: Error) => warn('save map scale fail: ' + JSON.stringify(e)));
    const z: number = scaleToZoom(value);
    this.controller.runJavaScript('window.MapEngine && window.MapEngine.setZoom(' + z.toFixed(2) + ')')
      .catch((e: Error) => warn('MapEngine.setZoom fail: ' + JSON.stringify(e)));
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // ── 地图引擎（WebView 本地 HTML）──
      Web({
        src: $rawfile('map.html'),
        controller: this.controller,
      })
        .width('100%')
        .height('100%')
        // G07-03：瓦片走 ArkWeb 自身的 HTTP 磁盘缓存（与 Android OkHttp Cache 同构）
        .cacheMode(CacheMode.Default)  // ArkUI 全局枚举，无需 import
        .domStorageAccess(true)
        .javaScriptAccess(true)
        .zoomAccess(false)
        .onLoadIntercept((event: OnLoadInterceptEvent) => {
          return this.handOffExternal(event.data.getRequestUrl());
        })
        .onPageEnd(() => this.onPageEnd())

      // ── 左上 FAB 列（对齐 Android：设置 + 4 校区，50vp / 间距 10vp）──
      // 纸墨：浮在地图上的控件用白面 + 1vp 细线（不再铺 primaryContainer 整块染色）；选中仍用 primary 实底。
      Column({ space: 10 }) {
        Stack() {
          Image($rawfile('icons/ic_settings.svg'))
            .width(22).height(22)
            .fillColor(this.tk().primary)
        }
        .width(50).height(50).borderRadius(25)
        .backgroundColor(this.tk().surface)
        .border({ width: 1, color: this.tk().outlineVariant })
        .onClick(() => { this.showBottomBar = !this.showBottomBar; })

        ForEach(CAMPUSES, (c: CampusCenter) => {
          Button(c.short)
            .width(50).height(50).borderRadius(25)
            .fontSize(18).fontWeight(FontWeight.Medium)
            .fontColor(c.name === this.currentCampus ? this.tk().onPrimary : this.tk().primary)
            .backgroundColor(c.name === this.currentCampus ? this.tk().primary : this.tk().surface)
            .border({
              width: 1,
              color: c.name === this.currentCampus ? this.tk().primary : this.tk().outlineVariant
            })
            .onClick(() => this.gotoCampus(c.name))
        }, (c: CampusCenter) => c.name)
      }
      .margin({ left: 10, top: 20 })

      // ── ODbL 署名：在 map.html 里用 CSS 固定定位渲染（右下角，底栏之上）──
      // 不放 ArkUI 层的原因：Stack 子元素默认 TopStart，position/markAnchor 在不同
      // 屏宽 vp 换算下反复飘（真机 alpha.28/29 署名跑到屏幕外）；HTML 层 absolute
      // 定位最稳，且底栏是原生层不在 WebView 内，署名 bottom 抬离底栏即可。

      // ── 切换提示条（对齐 Android snackbar：底部居中）──
      // 纸墨 R9：条状提示 = surface2 底、无描边、r8、padding 10（不再铺 secondaryContainer 卡）。
      if (this.tip.length > 0) {
        Text(this.tip)
          .fontSize(13)
          .fontColor(this.tk().onSurface)
          .backgroundColor(this.tk().surface2)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .borderRadius(8)
          .position({ x: '50%', y: '100%' })
          .markAnchor({ x: '50%', y: 80 })
      }

      // ── 底部设置栏（缩放滑杆，对齐 Android 上滑面板）──
      // 纸墨：底部面板 = surface 底 + 顶部圆角 16 + 顶边 1vp 细线（不再用 surfaceElevated）。
      if (this.showBottomBar) {
        Column() {
          Row() {
            Text('缩放倍率 ' + this.mapScale.toFixed(1))
              .fontSize(15).fontWeight(FontWeight.Medium)
              .fontColor(this.tk().onSurface)
              .layoutWeight(1)
            Text('×')
              .fontSize(22).fontColor(this.tk().onSurface)
              .width(36).textAlign(TextAlign.Center)
              .onClick(() => { this.showBottomBar = false; })
          }
          .width('100%')
          .margin({ bottom: 16 })

          Slider({
            value: this.mapScale,
            min: SCALE_MIN,
            max: SCALE_MAX,
            step: SCALE_STEP,
          })
            .width('100%')
            .onChange((value: number) => this.onScaleChange(value))
        }
        .width('100%')
        .padding(20)
        .backgroundColor(this.tk().surface)
        .border({ width: { top: 1 }, color: this.tk().outlineVariant })
        .borderRadius({ topLeft: 16, topRight: 16 })
        // G07-05：锚点取面板自身右下角（markAnchor 百分比按组件自身尺寸解析），
        // 令面板底边贴齐 MapPage 内容区底边、整体向上展开；BottomNavBar 是 Index
        // 在内容区下方另渲染的兄弟组件，面板不再伸进它的坐标区，故不会被覆盖。
        .position({ x: 0, y: '100%' })
        .markAnchor({ x: 0, y: '100%' })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tk().background)
  }
}
