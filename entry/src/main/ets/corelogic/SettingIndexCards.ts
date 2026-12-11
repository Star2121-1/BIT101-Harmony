/**
 * G07-11 · 设置一级索引的 **12** 张入口卡目录（唯一真相）。
 *
 * 为什么单列成纯数据：
 * - 索引页 ForEach 它，零丢失守卫 G-1 也 import 它，两者不可能分叉；
 * - 纯数据零 @kit 依赖，裸 Node 可直接 import 断言（分层铁律：corelogic 不做 I/O）。
 *
 * 每张卡对应 PRD §3 的 C1..C11；第 12 张是 NFC 域批次追加（N37-c），
 * 目标页路由一律取 SearchNav 常量，复用页（C6/C11）也在表内，索引页不需要为它们写特例。
 *
 * ⚠️ 改这张表**必须**同步 `tools/check-settings-split.mjs` 的 G-1 计数，
 * 否则全仓 CI 立刻红（这是设计好的守卫，不是障碍）。
 */

import {
  PAGE_ACCOUNT_SETTINGS,
  PAGE_APPEARANCE_SETTINGS,
  PAGE_SCHEDULE_SETTINGS,
  PAGE_DDL_SETTINGS,
  PAGE_SCORE_SETTINGS,
  PAGE_NOTIFY_SETTINGS,
  PAGE_FREE_CLASSROOM_SETTINGS,
  PAGE_PAGE_ENTRIES,
  PAGE_CAMPUS_SERVICES,
  PAGE_STORAGE_DIAGNOSTICS,
  PAGE_NFC,
  PAGE_ABOUT
} from './SearchNav.ts';

/** 一张入口卡：标题 + 副标题 + 目标路由（无参数）。 */
export interface SettingCard {
  title: string;
  subtitle: string;
  route: string;
}

/** 12 张入口卡，顺序与 PRD §3 定稿一致（Android 8 卡骨架 + 我方 4 特有卡 - 话廊空卡 + NFC 卡）。 */
export const SETTING_CARDS: SettingCard[] = [
  {
    title: '账号设置',
    subtitle: '个人信息及登录状态管理（鸿蒙仅学号/状态/登录登出，无昵称签名编辑）',
    route: PAGE_ACCOUNT_SETTINGS
  },
  {
    title: '外观设置',
    subtitle: '主题及暗黑模式',
    route: PAGE_APPEARANCE_SETTINGS
  },
  {
    title: '课程表设置',
    subtitle: '课程表数据及显示方式',
    route: PAGE_SCHEDULE_SETTINGS
  },
  {
    title: '作业与 DDL',
    subtitle: '日程数据及显示方式；含延河拉取与会话',
    route: PAGE_DDL_SETTINGS
  },
  {
    title: '成绩',
    subtitle: '成绩查询与出分提醒状态',
    route: PAGE_SCORE_SETTINGS
  },
  {
    title: '提醒设置',
    subtitle: '开关 / 提前量',
    route: PAGE_NOTIFY_SETTINGS
  },
  {
    title: '空教室查询设置',
    subtitle: '所在校区及显示方式',
    route: PAGE_FREE_CLASSROOM_SETTINGS
  },
  {
    title: '页面与查找',
    subtitle: '常用页面入口（鸿蒙无排序/隐藏能力）',
    route: PAGE_PAGE_ENTRIES
  },
  {
    title: '校园服务',
    subtitle: '教学安排 / 校园楼栋',
    route: PAGE_CAMPUS_SERVICES
  },
  {
    title: '存储与诊断',
    subtitle: '缓存清理与反馈信息',
    route: PAGE_STORAGE_DIAGNOSTICS
  },
  {
    title: 'NFC 校园卡',
    subtitle: '只读诊断与贴卡即用',
    route: PAGE_NFC
  },
  {
    title: '关于',
    subtitle: '关于 BIT101 鸿蒙版',
    route: PAGE_ABOUT
  }
];
