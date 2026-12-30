/**
 * 话廊只读页（#154）：四流列表 + 搜索 + 登录入口。
 *
 * ## 写操作红线（#155）
 * - 发帖/点赞/评论/举报都是**真实对外副作用**：只在用户主动点击按钮时调用
 *   CommunityWriteService，绝不在 aboutToAppear/load/任何自动路径触发。
 * - 本页做：发帖（纯文字）、点赞（列表即时反馈）、评论弹层、举报弹层。
 * - 详情正文走 Web 壳（社区是 H5），原生不解析 plugins。
 * - 登录：用户本人在本页输学号+密码，密码 md5 后进 `/user/login`，明文不落盘、不打印。
 * - 未登录/取数失败/空列表三态分离，不把失败伪装成「没有帖子」。
 * - 颜色一律 gridTokens（页面禁 import AppColors），档位进 @State 不进颜色。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { CommunityService, COMMUNITY_MODES, CommunityListResult, ReportType } from '../service/CommunityService.ts';
import { CommunityAuthService } from '../service/CommunityAuthService.ts';
import { CommunityWriteService } from '../service/CommunityWriteService.ts';
import { FakeCookieStore } from '../data/FakeCookieStore.ts';
import { posterSubtitle, nextCommunityPage, type CommunityPost } from '../corelogic/CommunityLogic.ts';
import { normalizeTags } from '../corelogic/CommunityWriteLogic.ts';
import { info, warn } from '../core/log/BitLog.ts';

@Entry
@Component
export struct CommunityPage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  /** 默认 index=1 =「推荐」（对齐 Android GalleryScreen initialPage=1）。 */
  @State modeIndex: number = 1;
  @State query: string = '';
  @State posts: CommunityPost[] = [];
  @State loading: boolean = false;
  /** G06-P2-6：分页从 0 起；hasMore 由「上一页非空」尽力推断（服务端无总数）。 */
  @State page: number = 0;
  @State hasMore: boolean = true;
  @State loadingMore: boolean = false;
  @State stateKind: string = 'idle'; // idle | ok | needLogin | failed
  @State msg: string = '';
  @State loggedIn: boolean = false;
  @State showLogin: boolean = false;
  @State inputSid: string = '';
  @State inputPwd: string = '';
  @State loginBusy: boolean = false;
  @State loginMsg: string = '';

  // 写操作 UI 状态（全部由用户点击驱动）
  @State showCompose: boolean = false;
  @State composeTitle: string = '';
  @State composeText: string = '';
  @State composeAnonymous: boolean = false;
  @State composePublic: boolean = true;
  /** G06-P2-8：标签只是本地编辑态，发布时才随 createPost 一起提交。 */
  @State composeTagInput: string = '';
  @State composeTags: string[] = [];
  @State composeBusy: boolean = false;
  @State actionMsg: string = '';
  @State showCommentFor: number = 0;      // 0 = 无；>0 = 对应该帖子 id
  @State commentText: string = '';
  @State showReportFor: number = 0;
  @State reportText: string = '';
  @State reportTypeId: number = 0;
  @State reportTypes: ReportType[] = [];
  // 点赞后的即时反馈：字符串 "id|like(0/1)|num"，整体替换数组触发 ArkUI 刷新（ArkTS 禁 Object.assign）
  @State likeRecords: string[] = [];

  /** 从点赞记录里取某帖子的状态；没有则返回 null（用列表原值）。 */
  private likeOf(id: number): string | null {
    const prefix: string = id + '|';
    for (const rec of this.likeRecords) {
      if (rec.indexOf(prefix) === 0) {
        return rec;
      }
    }
    return null;
  }

  /** 点赞按钮显示文案（build() 里禁 const，逻辑放方法里）。 */
  private likeLabel(p: CommunityPost): string {
    const rec: string | null = this.likeOf(p.id);
    const on: boolean = rec !== null ? rec.split('|')[1] === '1' : false;
    const num: string = rec !== null ? rec.split('|')[2] : String(p.likeCount);
    return (on ? '♥ ' : '♡ ') + num;
  }

  /** 当前是否已赞（决定颜色）。 */
  private likeIsOn(p: CommunityPost): boolean {
    const rec: string | null = this.likeOf(p.id);
    return rec !== null && rec.split('|')[1] === '1';
  }

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  aboutToAppear(): void {
    FakeCookieStore.has().then((on: boolean) => {
      this.loggedIn = on;
    });
    this.load();
  }

  private async load(): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    this.stateKind = 'idle';
    this.msg = '';
    // 切 tab / 搜索 / 发帖成功后都走 load()：重置分页并清空旧列表，避免混入上一查询
    this.page = 0;
    this.hasMore = true;
    this.loadingMore = false;
    this.posts = [];
    try {
      const ctx: Context = getContext(this) as Context;
      const mode: string = COMMUNITY_MODES[this.modeIndex];
      const res: CommunityListResult = await CommunityService.list(ctx, mode, this.page, this.query);
      this.stateKind = res.kind;
      this.posts = res.posts;
      if (res.kind === 'ok') {
        this.hasMore = res.posts.length > 0;
      }
      this.msg = res.message;
      this.loggedIn = await FakeCookieStore.has();
      info('community page state=' + res.kind + ' n=' + res.posts.length);
    } catch (e) {
      warn('community page load fail: ' + JSON.stringify(e));
      this.stateKind = 'failed';
      this.msg = '社区取数异常';
    }
    this.loading = false;
  }

  /**
   * G06-P2-6：触底加载下一页。加载中门闩由 nextCommunityPage 统一判定；
   * **只有成功后才 page++**，连续触底不会重复拉同一页。
   */
  private async loadMore(): Promise<void> {
    const next: number | null = nextCommunityPage({
      page: this.page, loading: this.loadingMore, hasMore: this.hasMore
    });
    if (next === null || this.loading) {
      return;
    }
    this.loadingMore = true;
    try {
      const ctx: Context = getContext(this) as Context;
      const mode: string = COMMUNITY_MODES[this.modeIndex];
      const res: CommunityListResult = await CommunityService.list(ctx, mode, next, this.query);
      if (res.kind !== 'ok') {
        this.stateKind = res.kind;
        this.msg = res.message;
        this.hasMore = false;
        return;
      }
      this.posts = this.posts.concat(res.posts);
      this.page = next;
      this.hasMore = res.posts.length > 0;
    } catch (e) {
      warn('community loadMore fail: ' + JSON.stringify(e));
      this.msg = '社区翻页失败';
      this.hasMore = false;
    } finally {
      this.loadingMore = false;
    }
  }

  /** G06-P2-8：标签只在本地编辑；这里不碰任何写服务。 */
  private addComposeTag(): void {
    const next: string[] = this.composeTags.slice();
    next.push(this.composeTagInput);
    this.composeTags = normalizeTags(next);
    this.composeTagInput = '';
    this.actionMsg = '';
  }

  /** 用户本人输密码登录；密码只在这个调用栈里，成功后立刻清 UI 状态。 */
  private async doCommunityLogin(): Promise<void> {
    if (this.loginBusy) {
      return;
    }
    const sid: string = this.inputSid.trim();
    const pwd: string = this.inputPwd;
    if (sid.length === 0 || pwd.length === 0) {
      this.loginMsg = '请填学号和密码';
      return;
    }
    this.loginBusy = true;
    this.loginMsg = '正在登录社区…';
    try {
      const ctx: Context = getContext(this) as Context;
      const out = await CommunityAuthService.login(ctx, sid, pwd);
      this.inputPwd = '';
      if (out.kind === 'ok') {
        this.loginMsg = '';
        this.showLogin = false;
        this.loggedIn = true;
        await this.load();
      } else {
        this.loginMsg = out.message;
      }
    } catch (e) {
      this.inputPwd = '';
      this.loginMsg = '社区登录异常';
    }
    this.loginBusy = false;
  }

  /**
   * 用户点「赞」——唯一的点赞触发入口。服务端返回操作后状态，据此更新列表。
   */
  private async doLike(p: CommunityPost): Promise<void> {
    if (!this.loggedIn) {
      this.actionMsg = '请先登录再点赞';
      return;
    }
    this.actionMsg = '';
    const ctx: Context = getContext(this) as Context;
    const out = await CommunityWriteService.like(ctx, 'poster', p.id);
    if (out.result.kind === 'needLogin') {
      this.loggedIn = false;
      this.actionMsg = out.result.message;
      return;
    }
    if (out.state === null) {
      this.actionMsg = out.result.message;
      return;
    }
    // 整体替换数组触发 ArkUI 刷新（ArkTS 禁 Object.assign / 动态 key 对象）
    const prefix: string = p.id + '|';
    const next: string[] = [];
    for (const rec of this.likeRecords) {
      if (rec.indexOf(prefix) !== 0) {
        next.push(rec);
      }
    }
    next.push(prefix + (out.state.like ? '1' : '0') + '|' + out.state.likeNum);
    this.likeRecords = next;
    if (out.result.kind !== 'ok') {
      this.actionMsg = out.result.message;
    }
  }

  /** 用户点「发帖」面板里的提交按钮。 */
  private async doCompose(): Promise<void> {
    if (this.composeBusy) {
      return;
    }
    if (this.composeTitle.trim().length === 0 && this.composeText.trim().length === 0) {
      this.actionMsg = '标题和正文不能都为空';
      return;
    }
    this.composeBusy = true;
    this.actionMsg = '';
    const ctx: Context = getContext(this) as Context;
    const out = await CommunityWriteService.createPost(ctx, this.composeTitle, this.composeText,
      this.composeAnonymous, this.composePublic, normalizeTags(this.composeTags));
    this.composeBusy = false;
    this.actionMsg = out.result.message;
    if (out.result.kind === 'needLogin') {
      this.loggedIn = false;
      return;
    }
    if (out.result.kind === 'ok') {
      this.composeTitle = '';
      this.composeText = '';
      this.composeTags = [];
      this.composeTagInput = '';
      this.showCompose = false;
      await this.load();
    }
  }

  /** 用户点评论弹层的发送按钮。 */
  private async doComment(): Promise<void> {
    if (this.showCommentFor <= 0) {
      return;
    }
    const ctx: Context = getContext(this) as Context;
    const out = await CommunityWriteService.comment(ctx, 'poster', this.showCommentFor,
      this.commentText, false, 0);
    this.actionMsg = out.message;
    if (out.kind === 'needLogin') {
      this.loggedIn = false;
    }
    if (out.kind === 'ok') {
      this.commentText = '';
      this.showCommentFor = 0;
      await this.load();
    }
  }

  /** 用户点举报弹层的提交按钮。 */
  private async doReport(): Promise<void> {
    if (this.showReportFor <= 0) {
      return;
    }
    const ctx: Context = getContext(this) as Context;
    const out = await CommunityWriteService.report(ctx, 'poster', this.showReportFor,
      this.reportText, this.reportTypeId);
    this.actionMsg = out.message;
    if (out.kind === 'needLogin') {
      this.loggedIn = false;
    }
    if (out.kind === 'ok') {
      this.reportText = '';
      this.showReportFor = 0;
    }
  }

  @StorageLink(STORAGE_TOP_INSET) topInset: number = 0;
  @StorageLink(STORAGE_BOTTOM_INSET) bottomInset: number = 0;
  @StorageLink(STORAGE_LEFT_INSET) leftInset: number = 0;
  @StorageLink(STORAGE_RIGHT_INSET) rightInset: number = 0;
  /** 是否被 Index 内嵌（内嵌时安全区由外壳负责）。 */
  isEmbedded: boolean = false;

  /** 全屏沉浸：顶/底背景延伸到系统栏下，可交互内容用 inset 让位。 */
  private safePadding(): Padding {
    // 内嵌在 Index 里时外壳已避让，这里必须为 0，否则被压两次。
    if (this.isEmbedded) {
      return { top: 0, bottom: 0, left: 0, right: 0 };
    }
    return { top: this.topInset, bottom: this.bottomInset, left: this.leftInset, right: this.rightInset };
  }


  build() {
    Column() {
      // ── 顶栏（纸墨重设计 2026-12-19）：大标题「话廊」+ 右侧状态 + 文字钮（发帖 / 换号|登录）──
      Row() {
        Text('话廊')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .layoutWeight(1).textAlign(TextAlign.Start)
        Text(this.loggedIn ? '已登录' : '未登录')
          .fontSize(12).fontColor(this.loggedIn ? this.tk().success : this.tk().stateAttention)
        if (this.loggedIn) {
          Text('发帖')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
            .height(44).padding({ left: 8, right: 4 }).textAlign(TextAlign.Center)
            .onClick(() => {
              this.showCompose = !this.showCompose;
              this.actionMsg = '';
            })
        }
        Text(this.loggedIn ? '换号' : '登录')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
          .height(44).padding({ left: 8, right: 2 }).textAlign(TextAlign.Center)
          .onClick(() => {
            this.showLogin = !this.showLogin;
          })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)

      // 写操作反馈条（点赞/发帖/评论/举报的如实结果）
      if (this.actionMsg.length > 0) {
        Text(this.actionMsg).fontSize(11).fontColor(this.tk().stateAttention)
          .width('100%').padding({ left: 16, right: 16, bottom: 4 })
      }

      // 登录面板（纸墨面板：surface 底 + 1vp outlineVariant + r12 内距 16；输入框 R6；按钮 44）
      if (this.showLogin) {
        Column() {
          Column({ space: 8 }) {
            Text('学号与密码只用于本次社区登录，明文不保存')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
            TextInput({ placeholder: '学号', text: this.inputSid })
              .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('社区学号输入框')
              .onChange((v: string) => {
                this.inputSid = v;
              })
            TextInput({ placeholder: '密码', text: this.inputPwd })
              .type(InputType.Password).height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('社区密码输入框')
              .onChange((v: string) => {
                this.inputPwd = v;
              })
            Button(this.loginBusy ? '登录中…' : '登录社区')
              .width('100%').height(44).borderRadius(10)
              .fontSize(14).fontWeight(FontWeight.Medium)
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .enabled(!this.loginBusy)
              .onClick(() => {
                this.doCommunityLogin();
              })
            if (this.loginMsg.length > 0) {
              Text(this.loginMsg).fontSize(11).fontColor(this.tk().error)
            }
          }
          .width('100%').padding(16)
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 8 })
      }

      // 发帖面板（纯文字帖；用户点「发帖」展开，提交按钮才触发写请求）
      // 纸墨面板：surface 底 + 1vp outlineVariant + r12；输入框 R6；标签 chip 用 R4 筛选样式。
      if (this.showCompose) {
        Column() {
          Column({ space: 8 }) {
            Text('发纯文字帖（图片/H5 富文本暂不支持）')
              .fontSize(12).fontColor(this.tk().onSurfaceVariant)
            TextInput({ placeholder: '标题（可留空）', text: this.composeTitle })
              .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('发帖标题输入框')
              .onChange((v: string) => {
                this.composeTitle = v;
              })
            TextInput({ placeholder: '正文', text: this.composeText })
              .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('发帖正文输入框')
              .onChange((v: string) => {
                this.composeText = v;
              })
            Text('标签（可选，最多 5 个；去空/去重/限长 24）')
              .fontSize(11).fontColor(this.tk().onSurfaceVariant)
            Row() {
              TextInput({ placeholder: '输入标签', text: this.composeTagInput })
                .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
                .fontSize(14).fontColor(this.tk().onSurface)
                .layoutWeight(1).accessibilityText('帖子标签输入框')
                .onChange((v: string) => {
                  this.composeTagInput = v;
                })
              Text('添加')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
                .height(44).padding({ left: 10, right: 2 }).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.addComposeTag();
                })
            }.width('100%').alignItems(VerticalAlign.Center)
            Row() {
              ForEach(this.composeTags, (tag: string, idx: number) => {
                Row() {
                  Text(tag).fontSize(12).fontColor(this.tk().onPrimary)
                  Text(' ×').fontSize(12).fontColor(this.tk().onPrimary)
                    .onClick(() => {
                      const next: string[] = this.composeTags.slice();
                      next.splice(idx, 1);
                      this.composeTags = next;
                    })
                }
                .height(32)
                .padding({ left: 12, right: 12 })
                .margin({ right: 6 })
                .borderRadius(8)
                .backgroundColor(this.tk().primary)
                .alignItems(VerticalAlign.Center)
              }, (tag: string, idx: number) => tag + '_' + idx)
            }.width('100%').alignItems(VerticalAlign.Center)
            Row() {
              Text('匿名').fontSize(12).fontColor(this.tk().onSurfaceVariant).onClick(() => {
                this.composeAnonymous = !this.composeAnonymous;
              })
              Toggle({ type: ToggleType.Checkbox, isOn: this.composeAnonymous })
                .onChange((on: boolean) => {
                  this.composeAnonymous = on;
                })
              Text('仅自己可见').fontSize(12).fontColor(this.tk().onSurfaceVariant)
                .margin({ left: 16 }).onClick(() => {
                  this.composePublic = !this.composePublic;
                })
              Toggle({ type: ToggleType.Checkbox, isOn: this.composePublic })
                .onChange((on: boolean) => {
                  this.composePublic = on;
                })
            }.width('100%')
            Button(this.composeBusy ? '发布中…' : '发布')
              .width('100%').height(44).borderRadius(10)
              .fontSize(14).fontWeight(FontWeight.Medium)
              .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
              .enabled(!this.composeBusy)
              .onClick(() => {
                this.doCompose();
              })
          }
          .width('100%').padding(16)
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 8 })
      }

      // 模式 tab（纸墨重设计 2026-12-19）：下划线分段 —— 选中墨字 Medium + 底边 2vp primary，
      // 未选淡墨字，高 44；逻辑仍是 COMMUNITY_MODES / modeIndex。
      Row() {
        ForEach(COMMUNITY_MODES, (m: string, i: number) => {
          Text(m === 'recommend' ? '推荐' : (m === 'latest' ? '最新' : (m === 'hot' ? '最热' : '关注')))
            .fontSize(14)
            .fontWeight(this.modeIndex === i ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.modeIndex === i ? this.tk().onSurface : this.tk().textPlaceholder)
            .height(44)
            .padding({ left: 2, right: 2 })
            .border({
              width: { bottom: 2 },
              color: this.modeIndex === i ? this.tk().primary : Color.Transparent
            })
            .margin({ right: 20 })
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.modeIndex = i;
              this.load();
            })
        }, (m: string, i: number) => m + '_' + i)
      }.width('100%').padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Bottom)

      // 搜索行：输入框 R6（surface 底、r8、高 44、1vp outlineVariant 边）；搜索改文字钮
      Row() {
        TextInput({ placeholder: '搜索话廊', text: this.query })
          .height(44).borderRadius(8)
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .fontSize(14).fontColor(this.tk().onSurface)
          .layoutWeight(1).accessibilityText('话廊搜索框')
          .onChange((v: string) => {
            this.query = v;
          })
        Text('搜索')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().primary)
          .height(44).padding({ left: 10, right: 2 }).textAlign(TextAlign.Center)
          .onClick(() => {
            this.load();
          })
      }.width('100%').padding({ left: 16, right: 16, bottom: 8 })
      .alignItems(VerticalAlign.Center)

      if (this.loading) {
        Text('正在加载…').fontSize(13).fontColor(this.tk().onSurfaceVariant).padding(16)
      } else if (this.stateKind === 'needLogin') {
        Column() {
          Text('社区会话已失效或尚未登录').fontSize(13).fontColor(this.tk().onSurfaceVariant)
          Text('点右上角「登录」，用学号密码换社区票据').fontSize(12)
            .fontColor(this.tk().onSurfaceVariant).margin({ top: 6 })
        }.padding(16)
      } else if (this.stateKind === 'failed') {
        Text(this.msg.length > 0 ? this.msg : '社区取数失败').fontSize(13)
          .fontColor(this.tk().error).padding(16)
      } else if (this.posts.length === 0) {
        Text('暂无帖子').fontSize(13).fontColor(this.tk().onSurfaceVariant).padding(16)
      } else {
        List() {
          Repeat<CommunityPost>(this.posts).each((row: RepeatItem<CommunityPost>) => {
            ListItem() {
              Column({ space: 4 }) {
                // 详情入口只挂文字区（打开 Web 壳），与下面的写操作按钮隔离，避免误触
                Column({ space: 4 }) {
                  Text(row.item.title.length > 0 ? row.item.title : '(无标题)')
                    .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                  Text(row.item.text.length > 80 ? row.item.text.substring(0, 80) + '…' : row.item.text)
                    .fontSize(13).fontColor(this.tk().onSurfaceVariant)
                }
                .width('100%')
                .onClick(() => {
                  // 详情走 Web 壳（社区是 H5），不在原生页解析 plugins
                  router.pushUrl({ url: 'pages/WebShellPage', params: { url: 'https://bit101.flwfdd.xyz/posters/' + row.item.id } })
                    .catch((e: Error) => {
                      warn('community open detail fail: ' + JSON.stringify(e));
                    });
                })

                Row() {
                  Text(posterSubtitle(row.item)).fontSize(11).fontColor(this.tk().textPlaceholder).layoutWeight(1)
                  // 点赞：用户点按钮才触发；显示用服务端返回的操作后状态覆盖列表原值
                  Text(this.likeLabel(row.item))
                    .fontSize(11)
                    .fontColor(this.likeIsOn(row.item) ? this.tk().primary : this.tk().textPlaceholder)
                    .padding({ left: 8, right: 8 })
                    .onClick(() => {
                      this.doLike(row.item);
                    })
                  Text('评 ' + row.item.commentCount).fontSize(11).fontColor(this.tk().textPlaceholder)
                    .padding({ left: 4, right: 4 })
                    .onClick(() => {
                      if (!this.loggedIn) {
                        this.actionMsg = '请先登录再评论';
                        return;
                      }
                      this.showCommentFor = row.item.id;
                      this.commentText = '';
                      this.actionMsg = '';
                    })
                  Text('举报').fontSize(11).fontColor(this.tk().textPlaceholder)
                    .padding({ left: 4 })
                    .onClick(async () => {
                      if (!this.loggedIn) {
                        this.actionMsg = '请先登录再举报';
                        return;
                      }
                      // 等待期间列表项可能被复用，先保存点击时的帖子 ID。
                      const postId: number = row.item.id;
                      // 真实类型列表才开弹层——拿不到就不猜 typeId
                      const ctx: Context = getContext(this) as Context;
                      const types: ReportType[] = await CommunityService.reportTypes(ctx);
                      if (types.length === 0) {
                        this.actionMsg = '举报类型暂不可用，请稍后再试';
                        return;
                      }
                      this.reportTypes = types;
                      this.reportTypeId = types[0].id;
                      this.showReportFor = postId;
                      this.reportText = '';
                      this.actionMsg = '';
                    })
                }.width('100%')
              }
              .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 })
            }
          })
          .key((p: CommunityPost, index: number) => p.id + '_' + index)
          .virtualScroll()
        }.layoutWeight(1)
        // G06-P2-6：触底翻页；门闩与页号推进都在 loadMore 里
        .onReachEnd(() => {
          this.loadMore();
        })
        // 原版 PostersTabPage.kt L113-119：每帖后 0.5dp 分隔线（纸墨：直接用 outlineVariant，不再叠 alpha）
        .divider({ strokeWidth: 0.5, color: this.tk().outlineVariant })
      }
      if (this.loadingMore) {
        Text('正在加载下一页…').fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').textAlign(TextAlign.Center).padding(6)
      } else if (!this.hasMore && this.posts.length > 0) {
        Text('没有更多帖子了').fontSize(11).fontColor(this.tk().textPlaceholder)
          .width('100%').textAlign(TextAlign.Center).padding(6)
      }

      // 评论面板（仅 loggedIn + 用户点「评」后出现；发送按钮才触发写请求）
      // 纸墨面板：surface 底 + 1vp outlineVariant + r12；输入框 R6；取消=文字钮，发送=主按钮 44。
      if (this.showCommentFor > 0) {
        Column() {
          Column({ space: 8 }) {
            Text('评论帖子 #' + this.showCommentFor)
              .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
            TextInput({ placeholder: '说点什么…', text: this.commentText })
              .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('评论内容输入框')
              .onChange((v: string) => {
                this.commentText = v;
              })
            Row({ space: 8 }) {
              Text('取消')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurfaceVariant)
                .height(44).padding({ left: 10, right: 10 }).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.showCommentFor = 0;
                  this.commentText = '';
                })
              Button('发送评论')
                .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10)
                .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
                .layoutWeight(1)
                .onClick(() => {
                  this.doComment();
                })
            }.width('100%').alignItems(VerticalAlign.Center)
          }
          .width('100%').padding(16)
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 8 })
      }

      // 举报面板（类型来自服务端 /manage/report_types，不猜 typeId）
      if (this.showReportFor > 0) {
        Column() {
          Column({ space: 8 }) {
            Text('举报帖子 #' + this.showReportFor)
              .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
            Row({ space: 6 }) {
              ForEach(this.reportTypes, (t: ReportType) => {
                // R4 筛选 chip：选中 primary 底 onPrimary 字；未选 surface2 底 onSurfaceVariant 字；r8 高 32
                Text(t.text).fontSize(12)
                  .fontColor(this.reportTypeId === t.id ? this.tk().onPrimary : this.tk().onSurfaceVariant)
                  .backgroundColor(this.reportTypeId === t.id ? this.tk().primary : this.tk().surface2)
                  .height(32).padding({ left: 12, right: 12 }).borderRadius(8)
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.reportTypeId = t.id;
                  })
              }, (t: ReportType) => t.id.toString())
            }.width('100%')
            TextInput({ placeholder: '补充说明（可留空）', text: this.reportText })
              .height(44).borderRadius(8).backgroundColor(this.tk().surface2)
              .fontSize(14).fontColor(this.tk().onSurface)
              .accessibilityText('举报说明输入框')
              .onChange((v: string) => {
                this.reportText = v;
              })
            Row({ space: 8 }) {
              Text('取消')
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurfaceVariant)
                .height(44).padding({ left: 10, right: 10 }).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.showReportFor = 0;
                  this.reportText = '';
                })
              Button('提交举报')
                .fontSize(14).fontWeight(FontWeight.Medium).height(44).borderRadius(10)
                .backgroundColor(this.tk().primary).fontColor(this.tk().onPrimary)
                .layoutWeight(1)
                .onClick(() => {
                  this.doReport();
                })
            }.width('100%').alignItems(VerticalAlign.Center)
          }
          .width('100%').padding(16)
          .backgroundColor(this.tk().surface)
          .border({ width: 1, color: this.tk().outlineVariant })
          .borderRadius(12)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%').padding({ left: 16, right: 16, bottom: 8 })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
