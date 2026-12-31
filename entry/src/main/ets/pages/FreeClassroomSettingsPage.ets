/**
 * G07-11 C7 空教室查询设置。
 * PRD §4 组10 项 10.1–10.3 → 本页
 *
 * R6：`loadCampuses()`（只读联网取校区列表）只在点「空教室默认校区」时调用；
 * 进页 `loadLocalPrefs()` 只读本机偏好与本地会话快照，未登录时保留 toast 拦截。
 * 校区偏好键从 data/ClassroomSettings.ts 读写，不在页面直接操作裸键。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { Prefs } from '../data/Prefs.ts';
import { SessionStore } from '../data/SessionStore.ts';
import type { SessionSnapshot } from '../data/SessionStore.ts';
import { SchoolService } from '../service/SchoolService.ts';
import { CampusInfo } from '../core/model/SchoolModels.ts';
import {
  KEY_DEFAULT_CAMPUS, KEY_DEFAULT_CAMPUS_NAME,
  loadHideBusyClassroom, saveHideBusyClassroom, loadFreeMinutes, saveFreeMinutes,
  normalizeFreeMinutes
} from '../data/ClassroomSettings.ts';
import { DEFAULT_FREE_MINUTES, DEFAULT_HIDE_BUSY } from '../corelogic/ClassroomFree.ts';
import { switchA11y } from '../corelogic/A11yText.ts';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
struct FreeClassroomSettingsPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';
  @State campusName: string = '';
  @State campusCode: string = '';
  @State campusList: CampusInfo[] = [];
  @State pickerOpen: boolean = false;
  @State loggedIn: boolean = false;
  @State hideBusyClassroom: boolean = DEFAULT_HIDE_BUSY;
  @State freeMinutes: number = DEFAULT_FREE_MINUTES;
  @State minutesPickerOpen: boolean = false;
  @State minutesDraft: string = String(DEFAULT_FREE_MINUTES);
  @State busy: boolean = false;
  @State toast: string = '';

  private p(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    void this.loadLocalPrefs();
  }

  /** 只做本地读取：校区名字/码 + 两项偏好 + 登录态快照（无外网）。 */
  private async loadLocalPrefs(): Promise<void> {
    try {
      this.campusCode = await Prefs.getString(KEY_DEFAULT_CAMPUS, '');
      this.campusName = await Prefs.getString(KEY_DEFAULT_CAMPUS_NAME, '');
      this.hideBusyClassroom = await loadHideBusyClassroom();
      this.freeMinutes = await loadFreeMinutes();
      this.minutesDraft = String(this.freeMinutes);
    } catch (e) {
      warn('FreeClassroomSettings read local prefs fail: ' + JSON.stringify(e));
    }
    try {
      const snap: SessionSnapshot = await SessionStore.snapshot();
      this.loggedIn = snap.hasSchoolCookies;
    } catch (e) {
      this.loggedIn = false;
    }
  }

  /** R6：点击「默认校区」行才调用；未登录仍是原来的 toast 拦截。 */
  private async loadCampuses(): Promise<void> {
    if (!this.loggedIn) {
      this.toast = '登录后才能设置默认校区';
      return;
    }
    if (this.campusList.length > 0) {
      this.pickerOpen = true;
      return;
    }
    this.busy = true;
    try {
      const ctx: Context = getContext(this) as Context;
      const list: CampusInfo[] = await SchoolService.getCampuses(ctx);
      this.campusList = list;
      this.pickerOpen = true;
      if (list.length === 0) {
        this.toast = '教务没有返回校区列表';
        this.pickerOpen = false;
      }
    } catch (e) {
      this.toast = '取校区失败：' + (e as Error).message;
      warn('FreeClassroomSettings loadCampuses fail: ' + JSON.stringify(e));
    }
    this.busy = false;
  }

  private async pickCampus(c: CampusInfo): Promise<void> {
    this.campusCode = c.code;
    this.campusName = c.displayName;
    this.pickerOpen = false;
    try {
      await Prefs.putString(KEY_DEFAULT_CAMPUS, c.code);
      await Prefs.putString(KEY_DEFAULT_CAMPUS_NAME, c.displayName);
      this.toast = '默认校区已设为 ' + c.displayName;
    } catch (e) {
      this.toast = '保存失败：' + (e as Error).message;
    }
  }

  /** 恢复默认（清掉偏好，回到「未设置 = 良乡」）。 */
  private async resetCampus(): Promise<void> {
    this.campusCode = '';
    this.campusName = '';
    this.pickerOpen = false;
    try {
      await Prefs.remove(KEY_DEFAULT_CAMPUS);
      await Prefs.remove(KEY_DEFAULT_CAMPUS_NAME);
      this.toast = '已恢复默认（良乡）';
      info('FreeClassroomSettings campus reset to default');
    } catch (e) {
      this.toast = '恢复失败：' + (e as Error).message;
      warn('FreeClassroomSettings resetCampus fail: ' + JSON.stringify(e));
    }
  }

  private async toggleHideBusy(on: boolean): Promise<void> {
    this.hideBusyClassroom = on;
    try {
      await saveHideBusyClassroom(on);
      this.toast = on ? '已隐藏当前不空闲的教室' : '已显示全部教室';
    } catch (e) {
      this.toast = '保存失败：' + (e as Error).message;
      warn('FreeClassroomSettings save hideBusy fail: ' + JSON.stringify(e));
    }
  }

  private async saveMinutes(): Promise<void> {
    const parsed: number = Number(this.minutesDraft);
    const value: number = normalizeFreeMinutes(parsed);
    try {
      await saveFreeMinutes(value);
      this.freeMinutes = value;
      this.minutesDraft = String(value);
      this.minutesPickerOpen = false;
      this.toast = '空闲时段阈值已设为 ' + value + ' 分钟';
    } catch (e) {
      this.toast = '保存失败：' + (e as Error).message;
      warn('FreeClassroomSettings save freeMinutes fail: ' + JSON.stringify(e));
    }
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
        Text('空教室查询设置')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.p().onSurface)
          .layoutWeight(1).margin({ left: 2 })
          .textAlign(TextAlign.Start)
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          this.groupTitle('空教室')
          Column() {
            Row() {
              Text('空教室默认校区').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.campusName.length > 0 ? this.campusName : '未设置（默认良乡）')
                .fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').onClick(() => { this.loadCampuses(); })

            if (this.pickerOpen) {
              Column() {
                if (this.campusCode.length > 0) {
                  Row() {
                    Text('恢复默认（良乡）').fontSize(13)
                      .fontColor(this.p().textPlaceholder).layoutWeight(1)
                  }.width('100%').padding({ top: 8, bottom: 8 })
                  .border({ width: { bottom: 0.5 }, color: this.p().outlineVariant })
                  .onClick(() => { this.resetCampus(); })
                }
                ForEach(this.campusList, (c: CampusInfo) => {
                  Row() {
                    Text(c.displayName).fontSize(13)
                      .fontColor(c.code === this.campusCode ? this.p().primary : this.p().onSurface)
                      .layoutWeight(1)
                    if (c.code === this.campusCode) {
                      Text('✓').fontSize(13).fontColor(this.p().primary)
                    }
                  }.width('100%').padding({ top: 8, bottom: 8 })
                  .border({ width: { bottom: 0.5 }, color: this.p().outlineVariant })
                  .onClick(() => { this.pickCampus(c); })
                }, (c: CampusInfo) => 'c_' + c.code)
              }.width('100%').margin({ top: 8 })
            }

            Row() {
              Text('隐藏当前不空闲的教室').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Toggle({ type: ToggleType.Checkbox, isOn: this.hideBusyClassroom })
                .accessibilityText(switchA11y('隐藏当前不空闲的教室', this.hideBusyClassroom))
                .onChange((on: boolean) => { this.toggleHideBusy(on); })
            }.width('100%').padding({ top: 10 })
            .border({ width: { top: 0.5 }, color: this.p().outlineVariant })

            Row() {
              Text('空闲时段阈值').fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(this.p().onSurface).layoutWeight(1)
              Text(this.freeMinutes + ' 分钟').fontSize(13).fontColor(this.p().textPlaceholder)
              Text(' ›').fontSize(13).fontColor(this.p().textPlaceholder)
            }.width('100%').padding({ top: 10 })
            .border({ width: { top: 0.5 }, color: this.p().outlineVariant })
            .onClick(() => {
              this.minutesDraft = String(this.freeMinutes);
              this.minutesPickerOpen = !this.minutesPickerOpen;
            })
            if (this.minutesPickerOpen) {
              Row() {
                Text('不大于此值的空闲时段将被忽略')
                  .fontSize(11).fontColor(this.p().onSurfaceVariant).layoutWeight(1)
                // 纸墨重设计 2026-12-26：输入框按 R6（surface2 底、r8、高 44、无边框、14 号）。
                TextInput({ text: this.minutesDraft }).width(72).height(44).fontSize(14)
                  .type(InputType.Number)
                  .backgroundColor(this.p().surface2).borderRadius(8)
                  .onChange((v: string) => { this.minutesDraft = v; })
                // 「保存」→ 文字钮（primary 13/Medium，44 高热区）；saveMinutes 回调原样不动。
                Text('保存').fontSize(13).fontWeight(FontWeight.Medium)
                  .fontColor(this.p().primary)
                  .height(44).padding({ left: 12, right: 4 }).textAlign(TextAlign.Center)
                  .onClick(() => { this.saveMinutes(); })
              }.width('100%').padding({ top: 8 })
            }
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
