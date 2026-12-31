/**
 * 版本与更新说明页（M10-4）。
 *
 * ## 三条边界（照 ROADMAP 判据）
 * 1. **显示版本**：`versionName (versionCode)` 从 `bundleManager` 读（不写死 ——
 *    写死的版本号在发版时必然忘记改）；
 * 2. **显示更新说明**：`rawfile/changelog.json`，解析失败就只显示版本块，
 *    不显示半截乱码（`VersionLogic.parseChangelog` 会把坏条目丢掉）；
 * 3. **更新引导去应用市场，绝不自下载**：本页没有任何下载/安装动作 ——
 *    自助更新要处理签名、渠道、降级、部分包校验，做不好就是安全问题。
 *
 * 关于许可：本工程是 AGPL-3.0（见仓库 LICENSE）。这里如实写，不粉饰成 MIT。
 */

import { bundleManager, Context } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import util from '@ohos.util';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import type { ChangelogEntry } from '../corelogic/VersionLogic.ts';
import { hasNewerNotes, parseChangelog, versionLine } from '../corelogic/VersionLogic.ts';
import type { UpdateDecision } from '../corelogic/UpdateCheckLogic.ts';
import { checkForUpdate } from '../service/VersionCheckService.ts';
import { loadAutoCheckUpdate, saveAutoCheckUpdate } from '../data/UpdateSettings.ts';
import { warn, info } from '../core/log/BitLog.ts';
import { PAGE_WEB_SERVICES } from '../corelogic/SearchNav.ts';

const CHANGELOG_RAWFILE: string = 'changelog.json';

@Entry
@Component
export struct AboutPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  @State versionName: string = '';
  @State versionCode: number = 0;
  @State notes: ChangelogEntry[] = [];
  @State note: string = '';
  // 联网检查更新（只读；不下载不安装）
  @State checking: boolean = false;
  @State updateDecision: UpdateDecision | null = null;
  /** G07-09：自动检查开关（默认开，对齐 Android AboutSettings）。 */
  @State autoCheck: boolean = true;

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    this.loadNotes();
    // G07-09：开关开启才自动发只读 GET；关闭则进页不请求。手动按钮始终可用。
    // ⚠️ 串行：必须等 loadVersion 拿到版本号再检查（doCheckUpdate 要用 versionName/Code），
    //    否则并发会拿空版本号去打 /version（审计判据要求带当前版本）。
    void loadAutoCheckUpdate().then(async (on: boolean) => {
      this.autoCheck = on;
      await this.loadVersion();
      if (on) {
        await this.doCheckUpdate();
      }
    }).catch((e: Error) => {
      warn('AboutPage autoCheck fail: ' + JSON.stringify(e));
    });
  }

  private async loadVersion(): Promise<void> {
    try {
      const info: bundleManager.BundleInfo =
        await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      this.versionName = info.versionName;
      this.versionCode = info.versionCode;
    } catch (e) {
      warn('AboutPage version fail: ' + JSON.stringify(e));
      this.note = '取不到版本号（bundleManager 不可用）';
    }
  }

  private async loadNotes(): Promise<void> {
    try {
      const bytes: Uint8Array = await getContext(this).resourceManager.getRawFileContent(CHANGELOG_RAWFILE);
      const raw: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      this.notes = parseChangelog(raw);
    } catch (e) {
      // 没有 changelog.json 也能正常显示版本块 —— 更新说明是附加信息
      warn('AboutPage changelog fail: ' + JSON.stringify(e));
      this.note = '没有内置更新说明（changelog.json 缺失或不可读）';
    }
  }

  /**
   * 联网检查更新（#158）：只读 GET /version，结果仅提示去应用市场。
   * 失败/坏数据一律"无需提示"，不弹错误吓人；本方法没有任何下载/安装动作。
   */
  private async doCheckUpdate(): Promise<void> {
    this.checking = true;
    this.updateDecision = null;
    try {
      const ctx: Context = getContext(this) as Context;
      const decision: UpdateDecision = await checkForUpdate(ctx, {
        versionName: this.versionName,
        versionCode: this.versionCode
      });
      this.updateDecision = decision;
      info('AboutPage checkUpdate level=' + decision.level);
    } catch (e) {
      warn('AboutPage checkUpdate fail: ' + JSON.stringify(e));
      this.updateDecision = null;
    } finally {
      this.checking = false;
    }
  }

  /** G07-11 C11：组13.2「网页服务」入口（复用页只补这一行，不重复渲染主页/声明）。 */
  private openWebServices(): void {
    router.pushUrl({ url: PAGE_WEB_SERVICES }).catch((e: Error) => {
      warn('AboutPage web services push fail: ' + JSON.stringify(e));
    });
  }

  /** 提示「说明里有比当前更新的版本」——只是文案，不代表能下载。 */
  private newerHint(): string {
    if (this.notes.length === 0 || this.versionName.length === 0) {
      return '';
    }
    return hasNewerNotes(this.versionName, this.notes)
      ? '内置说明里有比当前更新的版本，请到应用市场更新（本应用不自行下载安装包）'
      : '';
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
            .fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('关于')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          // ── 版本块 ──
          Column() {
            Text('BIT101 鸿蒙版')
              .fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
              .width('100%')
            Text(versionLine(this.versionName, this.versionCode))
              .fontSize(13).fontColor(this.tk().onSurfaceVariant)
              .width('100%').margin({ top: 4 })
            Text('非官方客户端，与学校无关。')
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
              .width('100%').margin({ top: 6 })

            Row() {
              // 纸墨重设计 2026-12-26：默认灰底胶囊按钮 → 主按钮（primary 底 onPrimary 字，高 44，r10，14/Medium）。
              Button(this.checking ? '检查中…' : '检查更新')
                .fontSize(14).fontWeight(FontWeight.Medium).height(44)
                .padding({ left: 12, right: 12 })
                .backgroundColor(this.tk().primary)
                .fontColor(this.tk().onPrimary)
                .borderRadius(10)
                .enabled(!this.checking)
                .onClick(() => { this.doCheckUpdate(); })
            }.width('100%').margin({ top: 10 })

            // G07-09：自动检查更新开关（默认开；关闭后进页不发 /version 请求）
            Row() {
              Text('自动检查更新')
                .fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.tk().onSurface).layoutWeight(1)
              Toggle({ type: ToggleType.Checkbox, isOn: this.autoCheck })
                .selectedColor(this.tk().primary)
                .onChange((v: boolean) => {
                  this.autoCheck = v;
                  void saveAutoCheckUpdate(v).catch((e: Error) => {
                    warn('AboutPage saveAutoCheck fail: ' + JSON.stringify(e));
                  });
                })
            }.width('100%').margin({ top: 8 })

            if (this.updateDecision !== null && this.updateDecision.level !== 'none') {
              Column() {
                Text(this.updateDecision.message)
                  .fontSize(12).fontColor(this.tk().stateAttention).width('100%')
                if (this.updateDecision.latestName.length > 0) {
                  Text('最新版 ' + this.updateDecision.latestName)
                    .fontSize(11).fontColor(this.tk().onSurfaceVariant).width('100%').margin({ top: 3 })
                }
                if (this.updateDecision.note.length > 0) {
                  Text(this.updateDecision.note)
                    .fontSize(11).fontColor(this.tk().onSurfaceVariant).width('100%').margin({ top: 3 })
                }
                Text('本应用不自行下载安装包，请到应用市场更新。')
                  .fontSize(11).fontColor(this.tk().onSurfaceVariant).width('100%').margin({ top: 5 })
              }
              .width('100%').padding(10).margin({ top: 8 })
              .backgroundColor(this.tk().surface2).borderRadius(8)
              .alignItems(HorizontalAlign.Start)
            } else if (this.updateDecision !== null && !this.updateDecision.checked) {
              Text('检查失败（网络或服务不可用），请稍后重试')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').margin({ top: 6 })
            } else if (this.updateDecision !== null && this.updateDecision.checked) {
              Text('检查完成。服务端公告针对 Android 版，鸿蒙版更新请到应用市场。')
                .fontSize(11).fontColor(this.tk().onSurfaceVariant)
                .width('100%').margin({ top: 6 })
            }
          }
          .width('100%').padding(16).margin({ top: 6 })
          .backgroundColor(this.tk().surface).borderRadius(12)
          .border({ width: 1, color: this.tk().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          if (this.note.length > 0) {
            Text(this.note)
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
              .width('100%').margin({ top: 8 })
          }
          if (this.newerHint().length > 0) {
            Text(this.newerHint())
              .fontSize(11).fontColor(this.tk().stateAttention)
              .width('100%').margin({ top: 6 })
          }

          // ── 更新说明 ──
          if (this.notes.length > 0) {
            Text('更新说明')
              .fontSize(11).fontColor(this.tk().textPlaceholder).letterSpacing(0.6)
              .width('100%').padding({ top: 18, bottom: 6 })

            ForEach(this.notes, (n: ChangelogEntry) => {
              this.noteBlock(n)
            }, (n: ChangelogEntry) => 'v_' + n.version)
          }

          // ── 开源与许可 ──
          Text('开源与许可')
            .fontSize(11).fontColor(this.tk().textPlaceholder).letterSpacing(0.6)
            .width('100%').padding({ top: 18, bottom: 6 })

          Column() {
            Row() {
              Text('许可证').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.tk().onSurface).layoutWeight(1)
              Text('AGPL-3.0').fontSize(13).fontColor(this.tk().onSurfaceVariant)
            }
            .width('100%').padding({ bottom: 8 })

            // G07-11：从原设置页组13「关于」迁入的唯一新增行。
            Row() {
              Text('网页服务').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.tk().onSurface).layoutWeight(1)
              Text('校园常用网站').fontSize(11).fontColor(this.tk().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.tk().textPlaceholder)
            }
            .width('100%').padding({ bottom: 8 })
            .onClick(() => { this.openWebServices(); })

            Row() {
              Text('项目主页').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.tk().onSurface).layoutWeight(1)
              Text('github.com/Star2121-1/BIT101-Harmony')
                .fontSize(11).fontColor(this.tk().textPlaceholder)
            }
            .width('100%').padding({ bottom: 8 })

            Text('本应用不含任何统计 / 广告 SDK；成绩与课表只存在本机沙箱。')
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
              .width('100%')
          }
          .width('100%').padding(16)
          .backgroundColor(this.tk().surface).borderRadius(12)
          .border({ width: 1, color: this.tk().outlineVariant })
          .alignItems(HorizontalAlign.Start)

          Text('')
            .height(24)
        }
        .width('100%').padding({ left: 16, right: 16 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      // ⚠️ 顶对齐必须挂 Scroll 自身（写在子 Column 上不生效）
      .align(Alignment.Top)
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  /** 一条版本说明。 */
  @Builder
  noteBlock(n: ChangelogEntry) {
    Column() {
      Row() {
        Text(n.version)
          .fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(this.tk().onSurface)
          .layoutWeight(1)
        Text(n.date)
          .fontSize(11).fontColor(this.tk().onSurfaceVariant)
      }
      .width('100%')

      ForEach(n.items, (it: string, idx: number) => {
        Text('· ' + it)
          .fontSize(12).fontColor(this.tk().onSurfaceVariant)
          .width('100%')
          .margin({ top: idx === 0 ? 6 : 4 })
      }, (it: string) => n.version + '|' + it)
    }
    .width('100%').padding(14).margin({ bottom: 8 })
    .backgroundColor(this.tk().surface).borderRadius(12)
    .border({ width: 1, color: this.tk().outlineVariant })
    .alignItems(HorizontalAlign.Start)
  }
}
