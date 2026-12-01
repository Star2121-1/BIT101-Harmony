/**
 * 页面之间的**导航契约**（纯常量 + 校验，零依赖）。
 *
 * 为什么单列：搜索页会往 `AppStorage` 写「要定位哪门课」，课表页读它。
 * 两个字符串写错一个，症状是「点了没反应」——最难查的一类 bug。
 * 键名集中在这里，页面只 import 常量。
 *
 * 脏值处理：`AppStorage` 是全局可写的（卡片深链、通知深链都会写），
 * 读到的字符串必须过一遍长度/空白校验，不能直接当年份/课程名用。
 */

/** 要定位的课程名（搜索 → 课表）。 */
export const STORAGE_FOCUS_COURSE: string = 'ui_focus_course';

/** 要定位的楼栋名（搜索/课程详情 → 楼栋索引页）。 */
export const STORAGE_FOCUS_BUILDING: string = 'ui_focus_building';

/** 搜索页路由。 */
export const PAGE_SEARCH: string = 'pages/SearchPage';

/** 楼栋索引页路由。 */
export const PAGE_CAMPUS_MAP: string = 'pages/CampusMapPage';

/** 教学调整页路由。 */
export const PAGE_TEACHING_ADJUSTMENT: string = 'pages/TeachingAdjustmentPage';

/** 诊断页路由。 */
export const PAGE_DIAGNOSTICS: string = 'pages/DiagnosticsPage';

/** 存储与清理页路由。 */
export const PAGE_CACHE_CLEAN: string = 'pages/CacheCleanPage';

// ── G07-11：设置页入口卡路由契约 ──
// 一级索引页路由名保持不变（外部 7 处引用），以下为二级页与深链目标。

/** 设置一级索引页。 */
export const PAGE_SETTINGS: string = 'pages/SettingsPage';

/** 入口卡二级页（9 张新建）。 */
export const PAGE_ACCOUNT_SETTINGS: string = 'pages/AccountSettingsPage';
export const PAGE_APPEARANCE_SETTINGS: string = 'pages/AppearanceSettingsPage';
export const PAGE_SCHEDULE_SETTINGS: string = 'pages/ScheduleSettingsPage';
export const PAGE_DDL_SETTINGS: string = 'pages/DdlSettingsPage';
export const PAGE_SCORE_SETTINGS: string = 'pages/ScoreSettingsPage';
export const PAGE_FREE_CLASSROOM_SETTINGS: string = 'pages/FreeClassroomSettingsPage';
export const PAGE_PAGE_ENTRIES: string = 'pages/PageEntriesPage';
export const PAGE_CAMPUS_SERVICES: string = 'pages/CampusServicesPage';
export const PAGE_STORAGE_DIAGNOSTICS: string = 'pages/StorageDiagnosticsPage';

/** 入口卡复用页（2 张）。 */
export const PAGE_NOTIFY_SETTINGS: string = 'pages/NotifySettingsPage';
export const PAGE_ABOUT: string = 'pages/AboutPage';

/** 二级页内深链 / 副作用落点。 */
export const PAGE_LOGIN: string = 'pages/LoginPage';
export const PAGE_ECLASS_LOGIN: string = 'pages/EclassLoginPage';
export const PAGE_SCORE: string = 'pages/ScorePage';
export const PAGE_DDL: string = 'pages/DdlPage';
export const PAGE_ECLASS_ACTIVITY: string = 'pages/EclassActivityPage';
export const PAGE_TIME_TABLE: string = 'pages/TimeTablePage';
export const PAGE_OVERLAY: string = 'pages/OverlayPage';
export const PAGE_LIB_BORROW: string = 'pages/LibBorrowPage';
export const PAGE_CARD: string = 'pages/CardPage';
export const PAGE_NET: string = 'pages/NetPage';
export const PAGE_NFC: string = 'pages/NfcPage';
export const PAGE_WEB_SERVICES: string = 'pages/WebServicesPage';
export const PAGE_CAS_LOGIN_PROBE: string = 'pages/CasLoginProbe';
export const PAGE_CAS_PROBE: string = 'pages/CasProbePage';
export const PAGE_SEAT_PROBE: string = 'pages/SeatProbePage';

/** 课程名最大长度（教务课名不会超过这个；超长视为脏值）。 */
const MAX_NAME_LEN: number = 80;

/** 校验课程名：去空白、限长；非法返回空串（调用方据此忽略）。 */
export function sanitizeCourseName(raw: string): string {
  const s: string = raw.trim();
  if (s.length === 0 || s.length > MAX_NAME_LEN) {
    return '';
  }
  return s;
}

/** 校验楼栋名（同规则；楼栋名更短，但共用一套校验避免各写一遍）。 */
export function sanitizeBuildingName(raw: string): string {
  return sanitizeCourseName(raw);
}
