/**
 * G07-11 C4 作业与 DDL。
 * PRD §4 组5 项 5.1–5.3 + 组6 项 6.1–6.3 + 组9 项 9.4–9.5 → 本页
 *
 * 副作用：R2「重新拉取作业」、R3「重新检查会话」只在点击回调触发（Q3）。
 * Q3 等价路径：去登录前点亮 @State eclassReturnHint，返回后 onPageShow 只显示
 * 一条提示条（**不联网**），用户点「重新检查」才发真实请求。
 * 跨页 `STORAGE_DDL_EPOCH` 只由本页 bumpDdlEpoch() 递增，不建本地副本。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { DdlSourceStore } from '../data/DdlSourceStore.ts';
import type { DdlSourcePrefs } from '../corelogic/DdlSourceLogic.ts';
import { STORAGE_DDL_EPOCH } from '../data/DdlStore.ts';
import { EclassService, EclassAuthError } from '../service/EclassService.ts';
import { EclassSyncService } from '../service/EclassSyncService.ts';
import type { SyncStats } from '../service/EclassSyncService.ts';
import {
  PAGE_DDL, PAGE_ECLASS_ACTIVITY, PAGE_ECLASS_LOGIN
} from '../corelogic/SearchNav.ts';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct DdlSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State ddlEclass: boolean = true;
  @State ddlLocal: boolean = true;
  /** 0=检查中 1=已登录 2=未确认；进页没有自动检查，默认如实显示「未确认」。 */
  @State eclassState: number = 2;
  @State eclassSyncLine: string = '';
  @State eclassSyncBusy: boolean = false;
  /** 从延河登录页返回后的显式提示条（Q3；必须 @State 才能驱动 UI）。 */
  @State eclassReturnHint: boolean = false;
  @State eclassReturnNotice: string = '';
  @State toast: string = '';
  /** 防重入，非 UI 态。 */
  private eclassChecking: boolean = false;

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.loadDdlSource();
  }

  /** Q3：只清提示标记 + 置文案，绝不在此处发网络请求。 */
  onPageShow(): void {
    if (this.eclassReturnHint) {
      this.eclassReturnHint = false;
      this.eclassReturnNotice = '刚从延河课堂登录页返回，请点「重新检查」确认会话是否就绪';
    }
  }

  private async loadDdlSource(): Promise<void> {
    try {
      const p: DdlSourcePrefs = await DdlSourceStore.load();
      this.ddlEclass = p.eclass;
      this.ddlLocal = p.local;
    } catch (e) {
      warn('DdlSettings load source fail: ' + JSON.stringify(e));
    }
  }

  private async toggleDdlSource(which: string): Promise<void> {
    const next: DdlSourcePrefs = { eclass: this.ddlEclass, local: this.ddlLocal };
    if (which === 'eclass') {
      next.eclass = !next.eclass;
    } else if (which === 'local') {
      next.local = !next.local;
    } else {
      return;
    }
    this.ddlEclass = next.eclass;
    this.ddlLocal = next.local;
    try {
      await DdlSourceStore.save(next);
    } catch (e) {
      this.toast = '保存作业来源失败：' + (e as Error).message;
    }
  }

  /** R3：唯一调用点由「重新检查」按钮点击触发；真实请求 + 失败重试语义在服务层不变。 */
  private async checkEclassSession(): Promise<void> {
    if (this.eclassChecking) {
      return;
    }
    this.eclassChecking = true;
    this.eclassState = 0;
    try {
      const ctx: Context = getContext(this) as Context;
      const alive: boolean = await EclassService.isSessionAlive(ctx);
      this.eclassState = alive ? 1 : 2;
      info('DdlSettings eclass session alive=' + alive);
    } catch (e) {
      this.eclassState = 2;
      warn('DdlSettings eclass session check fail: ' + JSON.stringify(e));
    }
    this.eclassChecking = false;
  }

  private eclassStateText(): string {
    if (this.eclassState === 0) {
      return '检查中…';
    }
    if (this.eclassState === 1) {
      return '已登录';
    }
    return '未确认（未登录或网络不可用）';
  }

  /** R2：拉取 + 写库 + 广播，只在点击回调调用。 */
  private async pullEclassDdl(): Promise<void> {
    if (this.eclassSyncBusy) {
      return;
    }
    this.eclassSyncBusy = true;
    this.eclassSyncLine = '正在拉取…';
    try {
      const ctx: Context = getContext(this) as Context;
      const s: SyncStats = await EclassSyncService.sync(ctx);
      if (s.courses === 0) {
        this.eclassSyncLine = '延河课堂返回 0 门课程（可能还没访问过课程，或接口变了）——未写入本地';
      } else {
        let line: string = '已同步：' + s.courses + ' 门课 / ' + s.items + ' 条作业（新 ' +
          s.added + ' · 更 ' + s.updated + '）';
        if (s.failedCourses > 0) {
          line = line + '；' + s.failedCourses + ' 门课失败';
        }
        this.eclassSyncLine = line;
      }
      this.eclassState = 1;
      this.bumpDdlEpoch();
      info('DdlSettings eclass pull ok ' + JSON.stringify(s));
    } catch (e) {
      const msg: string = (e as Error).message;
      if (e instanceof EclassAuthError) {
        this.eclassState = 2;
        this.eclassSyncLine = '拉取失败：没有可用的延河课堂会话，请先登录';
      } else {
        this.eclassSyncLine = '拉取失败：' + msg;
      }
      warn('DdlSettings eclass pull fail: ' + msg);
    }
    this.eclassSyncBusy = false;
  }

  private bumpDdlEpoch(): void {
    const cur: number | undefined = AppStorage.get<number>(STORAGE_DDL_EPOCH);
    AppStorage.setOrCreate<number>(STORAGE_DDL_EPOCH, (cur === undefined ? 0 : cur) + 1);
  }

  private openEclassLogin(): void {
    this.eclassReturnHint = true;
    router.pushUrl({ url: PAGE_ECLASS_LOGIN }).catch((e: Error) => {
      this.eclassReturnHint = false;
      this.toast = '跳转失败：' + JSON.stringify(e);
    });
  }

  private push(url: string): void {
    router.pushUrl({ url: url }).catch((e: Error) => {
      this.toast = '跳转失败：' + JSON.stringify(e);
    });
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
        Text('作业与 DDL')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('作业来源')
          Column() {
            Row() {
              Text('延河课堂').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.ddlEclass ? '开' : '关').fontSize(13)
                .fontColor(this.ddlEclass ? this.p().onPrimary : this.p().onSurfaceVariant)
                .backgroundColor(this.ddlEclass ? this.p().primary : this.p().surface2)
                .borderRadius(8).padding({ left: 12, right: 12, top: 6, bottom: 6 })
            }.width('100%').padding({ bottom: 8 })
            .onClick(() => { this.toggleDdlSource('eclass'); })

            Row() {
              Text('本地新增').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.ddlLocal ? '开' : '关').fontSize(13)
                .fontColor(this.ddlLocal ? this.p().onPrimary : this.p().onSurfaceVariant)
                .backgroundColor(this.ddlLocal ? this.p().primary : this.p().surface2)
                .borderRadius(8).padding({ left: 12, right: 12, top: 6, bottom: 6 })
            }.width('100%').padding({ bottom: 8 })
            .onClick(() => { this.toggleDdlSource('local'); })

            Row() {
              Text('乐学').fontSize(15).fontColor(this.p().onSurfaceVariant).layoutWeight(1)
              Text('本版不提供（接口未验证）').fontSize(11).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ bottom: 4 })
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          this.groupTitle('延河课堂')
          Column() {
            Row() {
              Column() {
                Text('重新拉取作业').fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().onSurface)
                Text(this.eclassSyncLine.length > 0 ? this.eclassSyncLine
                  : '从课程中心同步；已勾选的「已完成」会保留')
                  .fontSize(12).fontColor(this.p().onSurfaceVariant)
                  .width('100%').padding({ top: 2 })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              // 纸墨重设计 2026-12-26：默认灰底胶囊按钮 → 文字钮（primary 13/Medium，44 高热区；busy 用 textDisabled）。
              Button(this.eclassSyncBusy ? '拉取中…' : '拉取')
                .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                .backgroundColor(Color.Transparent)
                .fontColor(this.eclassSyncBusy ? this.p().textDisabled : this.p().primary)
                .enabled(!this.eclassSyncBusy).margin({ left: 8 })
                .onClick(() => { this.pullEclassDdl(); })
            }.width('100%').padding({ bottom: 10 })
            .accessibilityText('重新拉取延河课堂作业，' +
              (this.eclassSyncLine.length > 0 ? this.eclassSyncLine : '已完成状态会保留'))

            Row() {
              Column() {
                Text('会话状态').fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().onSurface)
                Text(this.eclassStateText()).fontSize(12).fontColor(this.p().onSurfaceVariant)
                  .width('100%').padding({ top: 2 })
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Button('重新检查')
                .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                .backgroundColor(Color.Transparent)
                .fontColor(this.eclassChecking ? this.p().textDisabled : this.p().primary)
                .enabled(!this.eclassChecking).margin({ left: 8 })
                .onClick(() => {
                  this.eclassReturnNotice = '';
                  this.checkEclassSession();
                })
              if (this.eclassState !== 1) {
                Button('去登录')
                  .fontSize(13).fontWeight(FontWeight.Medium).height(44)
                  .backgroundColor(Color.Transparent)
                  .fontColor(this.eclassChecking ? this.p().textDisabled : this.p().primary)
                  .enabled(!this.eclassChecking).margin({ left: 4 })
                  .onClick(() => { this.openEclassLogin(); })
              }
            }.width('100%').padding({ top: 6 })
            .accessibilityText('延河课堂会话状态：' + this.eclassStateText())

            if (this.eclassReturnNotice.length > 0) {
              Text(this.eclassReturnNotice).fontSize(11).fontColor(this.p().stateAttention)
                .width('100%').padding({ top: 8 })
            }
            Text('状态来自真实请求：先同步 Web 里的会话，失败自动重试一次')
              .fontSize(11).fontColor(this.p().textPlaceholder)
              .width('100%').padding({ top: 8 })
          }.width('100%').padding(16)
          .backgroundColor(this.p().surface).borderRadius(12)
          .border({ width: 1, color: this.p().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          this.groupTitle('查找')
          Column() {
            Row() {
              Text('作业（DDL）').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('延河课堂').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ bottom: 10 })
            .onClick(() => { this.push(PAGE_DDL); })

            Row() {
              Text('课程动态').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text('延河课堂').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%')
            .onClick(() => { this.push(PAGE_ECLASS_ACTIVITY); })
          }.width('100%').padding(16)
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
