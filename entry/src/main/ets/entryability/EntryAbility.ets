/*
 * Copyright (c) 2026 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { runProbe } from '../corelogic/compile-probe.ts';
import { setProbeCreds } from '../probe/CasProbe.ts';
import { Prefs } from '../data/Prefs.ts';
import { ThemeStore, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET,
  STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { TermStore } from '../data/TermStore.ts';
import { ReminderScheduler } from '../service/ReminderScheduler.ts';
import { ScoreCheckRunner } from '../service/ScoreCheckRunner.ts';
import { setDumpDir } from '../core/log/DebugDump.ts';
import { JxzxProbe } from '../service/JxzxProbe.ts';
import { setForeground } from '../core/AppForegroundState.ts';
import { sanitizeContentId, KEY_CARD_CONTENT, STORAGE_OPEN_CONTENT,
  sanitizeFocusKey, KEY_CARD_FOCUS, STORAGE_OPEN_FOCUS,
  sanitizeQuickReserveTaskId, KEY_CARD_RESERVE, STORAGE_OPEN_RESERVE } from '../corelogic/WidgetDeepLink.ts';
import { sanitizePage, KEY_NOTIFY_PAGE, STORAGE_OPEN_PAGE } from '../corelogic/NotifyDeepLink.ts';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  /** 测试期常亮用的主窗口句柄（onWindowStageCreate 时取得）。 */
  private mainWindow: window.Window | undefined = undefined;
  /** 避让区变化（旋转/折叠/展开）→ 重新发布四边 inset。保存引用以便 off 取消。 */
  private readonly onAvoidAreaChange = (_opts: window.AvoidAreaOptions): void => {
    const win = this.mainWindow;
    if (win !== undefined) {
      this.publishInsets(win);
    }
  };
  /** 窗口尺寸变化（折叠屏展开/收起、旋转）→ 同样重新发布。 */
  private readonly onWindowSizeChange = (_size: window.Size): void => {
    const win = this.mainWindow;
    if (win !== undefined) {
      this.publishInsets(win);
    }
  };

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    // M0 编译探针：真正触发 13 个算法模块被 ArkTS 编译器吃一遍（防 dead-code 假通过）
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate; probe=' + runProbe());
    // M2：本地存储初始化（幂等；所有读写都会 await 同一个 promise，页面不会抢跑）
    // ⚠️ 主题初始化必须排在 Prefs 之后：它要读回用户上次选的三档模式。
    Prefs.init(this.context.getApplicationContext())
      .then(() => ThemeStore.init(this.context))
      // 学期偏好同样要读回（设置页切过学期 ⇒ 冷启动仍用那个学期，不闪回教务默认）
      .then(() => TermStore.init(this.context))
      .then(() => {
        // M7-2：冷启动重排代理提醒（对照 Android「每次开 App 重排」）。
        // reminderAgent 是系统托管：排好即弹，App 退不退都弹 ⇒ 满足「锁屏/App 退出也弹」。
        // 全程不抛：通知开关没开会回报原因，由「我」页/通知列表引导开启。
        return ReminderScheduler.reschedule(this.context);
      })
      .then((r) => {
        hilog.info(DOMAIN, 'testTag', 'reminder rescheduled published=%{public}d reason=%{public}s',
          r.published, r.reason);
        // M7-3/M10-2：出分提醒的自动检查。12h 闸门 + 双开关 + 有无保存凭据，
        // 三道闸门全过才会真的打网络；全程不抛（启动路径不该被它拖住）。
        return ScoreCheckRunner.autoOnStart(this.context);
      })
      .catch((e: Error) => {
        hilog.error(DOMAIN, 'testTag', 'Prefs/Theme/reminder init failed: %{public}s', JSON.stringify(e));
      });
    // 诊断落盘目录（接口返回非 JSON 时把正文写这里，供 hdc 拉取；不含任何凭据）
    setDumpDir(this.context.filesDir);
    hilog.info(DOMAIN, 'testTag', 'dumpDir=%{public}s', this.context.filesDir);
    // 裸协议探针阶段 B：凭据经 `aa start --ps` 运行时传入，只进进程内存，绝不落文件。
    // ⚠️ 只打"是否收到"，绝不打值。
    try {
      const params: Record<string, object> = want.parameters ?? {};
      const u: string = String(params['probe_user'] ?? '');
      const p: string = String(params['probe_pass'] ?? '');
      if (u.length > 0 && p.length > 0) {
        setProbeCreds(u, p);
        hilog.info(DOMAIN, 'testTag', 'probe creds received (userLen=%{public}d passLen=%{public}d)',
          u.length, p.length);
      } else {
        hilog.info(DOMAIN, 'testTag', 'probe creds absent (userLen=%{public}d passLen=%{public}d)',
          u.length, p.length);
      }
      // 诊断开关：`--ps probe_jxzx 1` ⇒ 启动后自动跑一次教务接口矩阵（结果写沙箱文件）
      if (String(params['probe_jxzx'] ?? '') === '1') {
        JxzxProbe.requestAutoRun();
        hilog.info(DOMAIN, 'testTag', 'probe_jxzx auto-run armed');
      }
      // M8-6 卡片深链：卡片点条目时带 `bit101Content`，落到对应页签。
      // ⚠️ 只认已知内容 id（脏值丢掉，不回落 —— 卡片 payload 来自 JSON）。
      const wantContent: string = String(params[KEY_CARD_CONTENT] ?? '');
      if (wantContent.length > 0) {
        const safe: string = sanitizeContentId(wantContent);
        if (safe.length > 0) {
          AppStorage.setOrCreate<string>(STORAGE_OPEN_CONTENT, safe);
          hilog.info(DOMAIN, 'testTag', 'card deep link content=%{public}s', safe);
        } else {
          hilog.warn(DOMAIN, 'testTag', 'card deep link ignored: %{public}s', wantContent);
        }
      }
      // F03 卡片条目级定位：want 带 bit101Focus → AppStorage，由目标页消费一次。
      const wantFocus: string = String(params[KEY_CARD_FOCUS] ?? '');
      if (wantFocus.length > 0) {
        const safeFocus: string = sanitizeFocusKey(wantFocus);
        if (safeFocus.length > 0) {
          AppStorage.setOrCreate<string>(STORAGE_OPEN_FOCUS, safeFocus);
          hilog.info(DOMAIN, 'testTag', 'card deep link focus=%{public}s', safeFocus);
        } else {
          hilog.warn(DOMAIN, 'testTag', 'card deep link focus ignored: %{public}s', wantFocus);
        }
      }
      // F06 卡片一键预约：只把**已校验的本地任务 id**写成待确认目标。
      // ⚠️ 这里绝不预约、不发任何网络请求；用户本人到座位页再点「确认预约」才触发。
      const wantReserve: string = String(params[KEY_CARD_RESERVE] ?? '');
      if (wantReserve.length > 0) {
        const safeTaskId: string = sanitizeQuickReserveTaskId(wantReserve);
        if (safeTaskId.length > 0) {
          AppStorage.setOrCreate<string>(STORAGE_OPEN_RESERVE, safeTaskId);
          hilog.info(DOMAIN, 'testTag', 'card reserve target accepted (len=%{public}d)', safeTaskId.length);
        } else {
          hilog.warn(DOMAIN, 'testTag', 'card reserve target ignored: invalid task id');
        }
      }
      // 通知深链：独立页（成绩/考试/教学调整）。白名单在 sanitizePage 里，
      // 这里只负责写下目标；Index 可见时消费并 pushUrl。
      const wantPage: string = String(params[KEY_NOTIFY_PAGE] ?? '');
      if (wantPage.length > 0) {
        const page: string = sanitizePage(wantPage);
        if (page.length > 0) {
          AppStorage.setOrCreate<string>(STORAGE_OPEN_PAGE, page);
          hilog.info(DOMAIN, 'testTag', 'notify deep link page=%{public}s', page);
        } else {
          hilog.warn(DOMAIN, 'testTag', 'notify deep link ignored: %{public}s', wantPage);
        }
      }
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'probe param read failed: %{public}s', JSON.stringify(err));
    }
  }

  /**
   * 系统深浅色切换（用户在系统设置里改、或定时深色生效时）。
   * 只有 `auto` 模式才跟随；手动选了浅/深的用户不该被系统设置顶掉。
   */
  onConfigurationUpdate(newConfig: Configuration): void {
    hilog.info(DOMAIN, 'testTag', 'onConfigurationUpdate colorMode=%{public}d',
      newConfig.colorMode ?? -1);
    ThemeStore.onSystemChange(this.context);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      if (JxzxProbe.shouldAutoRun()) {
        const ctx = this.context;
        setTimeout(() => {
          JxzxProbe.run(ctx).then((r: string) => {
            hilog.info(DOMAIN, 'testTag', 'jxzx probe auto done, lines=%{public}d', r.split('\n').length);
          }).catch((e: Error) => {
            hilog.error(DOMAIN, 'testTag', 'jxzx probe auto fail: %{public}s', JSON.stringify(e));
          });
        }, 1500);
      }
    });

    // 测试期常亮 + 沉浸式（对齐 BIT101-S：内容延伸到状态栏/前摄，背景铺满，
    // 可交互内容由各页用 STATUS_BAR_TOP 下压避让）。
    windowStage.getMainWindow()
      .then(async (win: window.Window) => {
        this.mainWindow = win;
        this.keepScreenOn(true);
        try {
          await win.setWindowLayoutFullScreen(true);
          // 透明状态栏；图标白色（深色主题）。浅色主题由 onConfigurationUpdate 另设深色图标。
          await win.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            statusBarContentColor: '#FFFFFFFF',
          });
          // 横屏时系统把三键导航变成右侧的浮动导航条（FloatingNavigation 窗口），
          // 它的避让区（TYPE_FLOAT_NAVIGATION）默认关闭、读出来恒为 0 ⇒ 必须显式开启。
          // API 26 起可用；旧设备/不支持时 catch 忽略（退化为只避让上下）。
          try {
            await win.setFloatNavigationAvoidAreaEnabled(true);
          } catch (e) {
            hilog.warn(DOMAIN, 'testTag', 'float nav avoid area unsupported: %{public}s', JSON.stringify(e));
          }
          this.publishInsets(win);
          // 旋转 / 折叠屏展开收起都会改避让区与窗口尺寸：必须动态跟随，
          // 否则横屏时挖孔与导航栏落到左右两侧，页面只避让上下会被侧边压住。
          win.on('avoidAreaChange', this.onAvoidAreaChange);
          win.on('windowSizeChange', this.onWindowSizeChange);
        } catch (e) {
          hilog.error(DOMAIN, 'testTag', 'immersive setup fail: %{public}s', JSON.stringify(e));
        }
      })
      .catch((err: Error) => {
        hilog.error(DOMAIN, 'testTag', 'getMainWindow fail: %{public}s', JSON.stringify(err));
      });
  }

  /**
   * 读取状态栏 + 前摄挖孔高度，写入 AppStorage 供各页 padding。
   * 取 SYSTEM 与 CUTOUT 的较大值：有挖孔时用挖孔高度，无挖孔时退到状态栏高度。
   * 底部同理（系统导航栏 / 底部挖孔），写入 STORAGE_BOTTOM_INSET。
   */
  /**
   * 读取四边避让区（vp），写入 AppStorage 供各页 padding。
   * - 顶部：状态栏 / 前摄挖孔取较大值；
   * - 底部：**必须读 TYPE_NAVIGATION_INDICATOR** —— 实测 TYPE_SYSTEM.bottomRect 恒为 0；
   * - 左右：横屏或折叠屏展开时挖孔/导航栏会落到侧边，只处理上下会漏掉侧边遮挡。
   * 旋转与折叠由 avoidAreaChange / windowSizeChange 触发本方法重算。
   */
  private publishInsets(win: window.Window): void {
    try {
      const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const sysIgn = win.getWindowAvoidAreaIgnoringVisibility(window.AvoidAreaType.TYPE_SYSTEM);
      const navInd = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const navIgn = win.getWindowAvoidAreaIgnoringVisibility(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      // 横屏三键导航在右侧以浮动导航条呈现：必须读 TYPE_FLOAT_NAVIGATION，
      // 否则 right 恒为 0，FAB 会被右侧导航键压住（已真机复现）。
      const floatNav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_FLOAT_NAVIGATION);
      // 浮动导航在侧边（横屏）时，navInd 仍会返回 bottom=28 的残留值——但底部并没有系统栏，
      // 留着会让底栏多垫 28vp 空白、挤压课表（已真机复现）。此时底部只认 floatNav。
      const floatLeftPx: number = floatNav.leftRect.width;
      const floatRightPx: number = floatNav.rightRect.width;
      const sideFloatNav: boolean = floatLeftPx > 0 || floatRightPx > 0;
      const navBottom: number = sideFloatNav
        ? px2vp(floatNav.bottomRect.height)
        : Math.max(px2vp(navInd.bottomRect.height), px2vp(navIgn.bottomRect.height));

      const top: number = Math.max(px2vp(sys.topRect.height),
        cutout.visible ? px2vp(cutout.topRect.height) : 0,
        px2vp(floatNav.topRect.height));
      const bottom: number = Math.max(px2vp(sys.bottomRect.height), px2vp(sysIgn.bottomRect.height),
        navBottom,
        cutout.visible ? px2vp(cutout.bottomRect.height) : 0,
        px2vp(floatNav.bottomRect.height));
      const left: number = Math.max(px2vp(sys.leftRect.width), px2vp(sysIgn.leftRect.width),
        px2vp(navInd.leftRect.width), px2vp(navIgn.leftRect.width),
        cutout.visible ? px2vp(cutout.leftRect.width) : 0,
        px2vp(floatNav.leftRect.width));
      const right: number = Math.max(px2vp(sys.rightRect.width), px2vp(sysIgn.rightRect.width),
        px2vp(navInd.rightRect.width), px2vp(navIgn.rightRect.width),
        cutout.visible ? px2vp(cutout.rightRect.width) : 0,
        px2vp(floatNav.rightRect.width));

      AppStorage.setOrCreate<number>(STORAGE_TOP_INSET, top);
      AppStorage.setOrCreate<number>(STORAGE_BOTTOM_INSET, bottom);
      AppStorage.setOrCreate<number>(STORAGE_LEFT_INSET, left);
      AppStorage.setOrCreate<number>(STORAGE_RIGHT_INSET, right);
      hilog.info(DOMAIN, 'testTag', 'insets top=%{public}d bottom=%{public}d left=%{public}d right=%{public}d',
        Math.round(top), Math.round(bottom), Math.round(left), Math.round(right));
      hilog.info(DOMAIN, 'testTag', 'floatNav L=%{public}d R=%{public}d T=%{public}d B=%{public}d vis=%{public}d',
        Math.round(px2vp(floatNav.leftRect.width)), Math.round(px2vp(floatNav.rightRect.width)),
        Math.round(px2vp(floatNav.topRect.height)), Math.round(px2vp(floatNav.bottomRect.height)),
        floatNav.visible ? 1 : 0);
      hilog.info(DOMAIN, 'testTag', 'raw sysB=%{public}d sysR=%{public}d navIndB=%{public}d navIndR=%{public}d cutVis=%{public}d cutL=%{public}d cutR=%{public}d',
        Math.round(px2vp(sys.bottomRect.height)), Math.round(px2vp(sys.rightRect.width)),
        Math.round(px2vp(navInd.bottomRect.height)), Math.round(px2vp(navInd.rightRect.width)),
        cutout.visible ? 1 : 0, Math.round(px2vp(cutout.leftRect.width)), Math.round(px2vp(cutout.rightRect.width)));
    } catch (e) {
      // 拿不到避让区就退回 0：各页 padding 为 0，至少不崩（不会比改之前更差）
      AppStorage.setOrCreate<number>(STORAGE_TOP_INSET, 0);
      AppStorage.setOrCreate<number>(STORAGE_BOTTOM_INSET, 0);
      AppStorage.setOrCreate<number>(STORAGE_LEFT_INSET, 0);
      AppStorage.setOrCreate<number>(STORAGE_RIGHT_INSET, 0);
      hilog.warn(DOMAIN, 'testTag', 'get avoid area fail: %{public}s', JSON.stringify(e));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
    const win = this.mainWindow;
    if (win !== undefined) {
      try {
        win.off('avoidAreaChange', this.onAvoidAreaChange);
        win.off('windowSizeChange', this.onWindowSizeChange);
      } catch (e) {
        hilog.warn(DOMAIN, 'testTag', 'off avoid/size listener fail: %{public}s', JSON.stringify(e));
      }
    }
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    this.keepScreenOn(true);
    // M9-8 前台监控生命周期：App 回到前台，解除监控暂停
    setForeground(true);
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    // 退后台就交还系统正常休眠，避免整机耗电
    this.keepScreenOn(false);
    // M9-8 前台监控生命周期：App 退后台，监控轮询必须暂停（鸿蒙限制 + 铁律 0.6 禁止后台抢座）
    setForeground(false);
  }

  /** 常亮开关（测试辅助）。仅作用于主窗口，前后台自动切换。
   *  窗口句柄在 onWindowStageCreate 时已取得并存到 this.mainWindow。 */
  private keepScreenOn(on: boolean): void {
    const win = this.mainWindow;
    if (win === undefined) {
      hilog.warn(DOMAIN, 'testTag', 'keepScreenOn skipped: mainWindow not ready (on=%{public}s)', on ? 'on' : 'off');
      return;
    }
    win.setWindowKeepScreenOn(on);
    hilog.info(DOMAIN, 'testTag', 'keepScreenOn=%{public}s', on ? 'on' : 'off');
  }
}