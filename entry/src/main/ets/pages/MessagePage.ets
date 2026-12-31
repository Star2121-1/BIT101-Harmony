/**
 * 社区消息中心（G06-P0-1/2）——4 tab + 列表 + 四类未读徽标 + last_id 触底分页。
 * 对齐 Android `getMessages(type,lastID)` + MessageScreen 四类 tab（点赞/评论/关注/系统）。
 *
 * ## 只读红线
 * - 本页**只发 GET**：`MessageService.list` / `MessageService.unreadNums`；
 *   没有任何写请求，系统消息已读等写能力本轮不接。
 * - 切 tab 清未读只是**本地 UI 态**，不回写服务端。
 * - 点击消息只做本地路由（MessageDeepLink 白名单），不触发任何写操作。
 *
 * ## 状态纪律
 * - 四个列表 / 四个 loaded / 四个 unread 全部用具名 @State（ArkTS 禁动态字典、
 *   禁整体对象复制）；getter 内 switch 返回对应字段引用，切 tab 缓存不重拉。
 * - build() 内禁 const/let、禁对象字面量作类型注解。
 * - 三态文案（空/失败/需登录）分离，不把失败伪装成「暂无消息」。
 */

import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { gridTokens } from '../core/theme/GridTokens.ts';
import type { GridTokens } from '../core/theme/GridTokens.ts';
import { STORAGE_DARK, STORAGE_PALETTE, getPalette, STORAGE_TOP_INSET, STORAGE_BOTTOM_INSET, STORAGE_LEFT_INSET, STORAGE_RIGHT_INSET } from '../data/ThemeStore.ts';
import { MessageService, MessageListResult, UnreadResult } from '../service/MessageService.ts';
import {
  MESSAGE_TYPES, MSG_EMPTY, MSG_FAILED, MSG_NEED_LOGIN,
  actionText, mergeMessages, nextMessagePage, objLabel, readableTime,
  shouldLoad, sumUnread, typeLabel, unreadBadge,
  type MessageItem
} from '../corelogic/MessageLogic.ts';
import { messageTarget, pageOfTarget } from '../corelogic/MessageDeepLink.ts';
import { warn } from '../core/log/BitLog.ts';

/** Web 壳参数（具名类型，避免动态字典；也让路由守卫只扫到真正的页面路径）。 */
interface PosterParams {
  url: string;
}

@Entry
@Component
export struct MessagePage {
  @StorageLink(STORAGE_DARK) isDark: boolean = false;
  @StorageLink(STORAGE_PALETTE) paletteName: string = 'brand';

  // 四类缓存：列表 + 是否已成功加载过 + 本地未读徽标（全部具名，禁动态 Record）
  @State likeItems: MessageItem[] = [];
  @State commentItems: MessageItem[] = [];
  @State followItems: MessageItem[] = [];
  @State systemItems: MessageItem[] = [];
  @State likeLoaded: boolean = false;
  @State commentLoaded: boolean = false;
  @State followLoaded: boolean = false;
  @State systemLoaded: boolean = false;
  @State likeUnread: number = 0;
  @State commentUnread: number = 0;
  @State followUnread: number = 0;
  @State systemUnread: number = 0;

  @State activeType: string = MESSAGE_TYPES[0];
  /** 触底锚点：列表末项 id；0 = 首页（不传 last_id）。 */
  @State lastId: number = 0;
  @State loading: boolean = false;
  @State hasMore: boolean = true;
  @State stateKind: string = 'idle'; // idle | ok | needLogin | failed
  @State msg: string = '';

  private tk(): GridTokens {
    return gridTokens(this.isDark, getPalette(this.paletteName));
  }

  /** 按类型取列表引用（getter 内 switch，避免动态索引 @State）。 */
  private listOf(type: string): MessageItem[] {
    switch (type) {
      case 'comment': return this.commentItems;
      case 'follow': return this.followItems;
      case 'system': return this.systemItems;
      default: return this.likeItems;
    }
  }

  private setList(type: string, items: MessageItem[]): void {
    switch (type) {
      case 'comment': this.commentItems = items; break;
      case 'follow': this.followItems = items; break;
      case 'system': this.systemItems = items; break;
      default: this.likeItems = items; break;
    }
  }

  private loadedOf(type: string): boolean {
    switch (type) {
      case 'comment': return this.commentLoaded;
      case 'follow': return this.followLoaded;
      case 'system': return this.systemLoaded;
      default: return this.likeLoaded;
    }
  }

  private setLoaded(type: string, value: boolean): void {
    switch (type) {
      case 'comment': this.commentLoaded = value; break;
      case 'follow': this.followLoaded = value; break;
      case 'system': this.systemLoaded = value; break;
      default: this.likeLoaded = value; break;
    }
  }

  private unreadOf(type: string): number {
    switch (type) {
      case 'comment': return this.commentUnread;
      case 'follow': return this.followUnread;
      case 'system': return this.systemUnread;
      default: return this.likeUnread;
    }
  }

  /** 本地清徽标（无网络写操作）。 */
  private zeroUnread(type: string): void {
    switch (type) {
      case 'comment': this.commentUnread = 0; break;
      case 'follow': this.followUnread = 0; break;
      case 'system': this.systemUnread = 0; break;
      default: this.likeUnread = 0; break;
    }
  }

  /** 当前 tab 的列表引用——build() 里只调这个方法。 */
  private curList(): MessageItem[] {
    return this.listOf(this.activeType);
  }

  /** 当前 tab 是否已加载（供 shouldLoad 门闩使用）。 */
  private curLoaded(type: string): boolean {
    return this.loadedOf(type);
  }

  /** 总数 = 四类求和，不单独请求 unread_num。 */
  private totalUnread(): number {
    return sumUnread(this.likeUnread, this.commentUnread, this.followUnread, this.systemUnread);
  }

  private unreadTextOf(type: string): string {
    return unreadBadge(this.unreadOf(type));
  }

  private tabText(type: string): string {
    return typeLabel(type);
  }

  aboutToAppear(): void {
    this.ensureLoaded();
  }

  onPageShow(): void {
    // 回到本页只刷新四类未读，不重拉已缓存的列表（对齐 MessageViewModel 缓存语义）
    this.reloadUnread();
  }

  /** 首次进入默认 tab：门闩命中才拉。 */
  private ensureLoaded(): void {
    const type: string = this.activeType;
    if (!shouldLoad(type, this.curLoaded(type)) || this.loading) {
      return;
    }
    this.load(type, true);
  }

  /** 切 tab：命中缓存则不请求；未读徽标本地清零。 */
  private selectType(type: string): void {
    if (type === this.activeType || MESSAGE_TYPES.indexOf(type) < 0) {
      return;
    }
    this.activeType = type;
    this.lastId = 0;
    this.stateKind = 'idle';
    this.msg = '';
    this.zeroUnread(type);
    if (shouldLoad(type, this.curLoaded(type))) {
      this.load(type, true);
    }
  }

  /** 刷新：lastId=null（0）重新拉当前 tab，随后 reload 四类未读。 */
  private async refresh(): Promise<void> {
    await this.load(this.activeType, true);
    await this.reloadUnread();
  }

  /** 首屏/切 tab/刷新：重置锚点并按 type 拉第一页。 */
  private async load(type: string, reset: boolean): Promise<void> {
    if (this.loading) {
      return;
    }
    this.loading = true;
    this.stateKind = 'idle';
    this.msg = '';
    if (reset) {
      this.lastId = 0;
      this.hasMore = true;
      this.setList(type, []);
    }
    try {
      const ctx: Context = getContext(this) as Context;
      const res: MessageListResult = await MessageService.list(ctx, type, this.lastId);
      if (res.kind !== 'ok') {
        this.stateKind = res.kind;
        this.msg = res.message;
        this.hasMore = false;
        return;
      }
      const before: MessageItem[] = this.listOf(type);
      const items: MessageItem[] = reset ? res.items : mergeMessages(before, res.items);
      this.setList(type, items);
      this.setLoaded(type, true);
      if (items.length > 0) {
        this.lastId = items[items.length - 1].id;
      }
      this.hasMore = res.items.length > 0;
      this.stateKind = 'ok';
    } catch (e) {
      warn('message page load fail: ' + JSON.stringify(e));
      this.stateKind = 'failed';
      this.msg = MSG_FAILED;
    } finally {
      this.loading = false;
    }
  }

  /** 四类未读数（GET /messages/unread_nums），总数在 UI 侧求和。 */
  private async reloadUnread(): Promise<void> {
    try {
      const ctx: Context = getContext(this) as Context;
      const res: UnreadResult = await MessageService.unreadNums(ctx);
      if (res.kind !== 'ok') {
        return;
      }
      this.likeUnread = res.nums.like;
      this.commentUnread = res.nums.comment;
      this.followUnread = res.nums.follow;
      this.systemUnread = res.nums.system;
    } catch (e) {
      warn('message unread reload fail: ' + JSON.stringify(e));
    }
  }

  /** 触底分页：门闩由纯函数判定，成功后才推进 lastId。 */
  private async loadMore(): Promise<void> {
    const next: number | null = nextMessagePage({
      lastId: this.lastId, loading: this.loading, hasMore: this.hasMore
    });
    if (next === null) {
      return;
    }
    const type: string = this.activeType;
    this.loading = true;
    try {
      const ctx: Context = getContext(this) as Context;
      const res: MessageListResult = await MessageService.list(ctx, type, next);
      if (res.kind !== 'ok') {
        this.msg = res.message;
        this.hasMore = false;
        return;
      }
      const merged: MessageItem[] = mergeMessages(this.listOf(type), res.items);
      this.setList(type, merged);
      this.setLoaded(type, true);
      if (res.items.length > 0) {
        this.lastId = res.items[res.items.length - 1].id;
      }
      this.hasMore = res.items.length > 0;
    } catch (e) {
      warn('message loadMore fail: ' + JSON.stringify(e));
      this.msg = MSG_FAILED;
      this.hasMore = false;
    } finally {
      this.loading = false;
    }
  }

  /** 点击消息 → 白名单本地路由；空落点停留消息页；全程无写请求。 */
  private openMessage(item: MessageItem): void {
    const target = messageTarget(this.activeType, item.linkObj, item.obj, item.fromUser.id);
    const path: string = pageOfTarget(target);
    if (path.length === 0) {
      return;
    }
    if (target.kind === 'poster') {
      // 帖子详情 URL 与 CommunityPage 列表详情对齐
      const posterParams: PosterParams = {
        url: 'https://bit101.flwfdd.xyz/posters/' + target.id
      };
      router.pushUrl({ url: path, params: posterParams }).catch((e: Error) => {
        warn('message -> poster fail: ' + JSON.stringify(e));
      });
      return;
    }
    // ⚠️ CommunityPage 当前未消费 fromUser 参数（本轮不改其加载逻辑）
    router.pushUrl({
      url: path,
      params: { fromUser: target.id }
    }).catch((e: Error) => {
      warn('message -> user fail: ' + JSON.stringify(e));
    });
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
      // 顶栏：标题 + 未读总数徽标 + 返回 + 刷新（纯本地取数，无写）
      // ── 页头（纸墨重设计 2027-01-01）：‹ 24 号 primary 放 44×44 热区；标题 24/700 左对齐；刷新改文字钮 ──
      Row() {
        Column() {
          Text('‹').fontSize(24).fontColor(this.tk().primary)
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .accessibilityText('返回')
        .onClick(() => {
          router.back();
        })
        Text('消息')
          .fontSize(24).fontWeight(FontWeight.Bold).fontColor(this.tk().onSurface)
          .margin({ left: 2 })
        if (this.totalUnread() > 0) {
          Text(this.totalUnread() > 99 ? '99+' : this.totalUnread().toString())
            .fontSize(10).fontColor(this.tk().onError)
            .backgroundColor(this.tk().error)
            .borderRadius(8).padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .margin({ left: 6 })
            .accessibilityText(this.totalUnread().toString() + ' 条未读')
        }
        Text('').layoutWeight(1)
        Text('刷新')
          .fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.loading ? this.tk().textDisabled : this.tk().primary)
          .height(44).padding({ left: 10, right: 6 }).textAlign(TextAlign.Center)
          .onClick(() => {
            this.refresh();
          })
      }
      .width('100%').height(56)
      .padding({ left: 16, right: 8 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.tk().background)

      // 四个 tab（纸墨重设计 2027-01-01）：同级切换用下划线分段 —— 选中 onSurface + Medium + 底边 2vp primary，
      // 未选 textPlaceholder；高 44 整块可点。条件渲染（不用 Tabs 懒加载，避免冲掉已缓存的列表）
      Row() {
        ForEach(MESSAGE_TYPES, (t: string) => {
          Row() {
            Text(this.tabText(t))
              .fontSize(14)
              .fontWeight(t === this.activeType ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(t === this.activeType ? this.tk().onSurface : this.tk().textPlaceholder)
            if (this.unreadOf(t) > 0) {
              Text(this.unreadTextOf(t))
                .fontSize(10).fontColor(this.tk().onError)
                .backgroundColor(this.tk().error)
                .borderRadius(8).padding({ left: 4, right: 4, top: 1, bottom: 1 })
                .margin({ left: 4 })
                .accessibilityText(this.unreadOf(t).toString() + ' 条未读')
            }
          }
          .layoutWeight(1).height(44)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .border({ width: { bottom: 2 }, color: t === this.activeType ? this.tk().primary : Color.Transparent })
          .onClick(() => {
            this.selectType(t);
          })
        }, (t: string) => t)
      }
      .width('100%').padding({ left: 16, right: 16, top: 4 })
      .backgroundColor(this.tk().background)

      // 三态分离：加载中 / 需登录 / 失败 / 空 / 列表
      if (this.loading && this.curList().length === 0) {
        Text('正在加载…')
          .fontSize(13).fontColor(this.tk().onSurfaceVariant)
          .width('100%').padding(24)
      } else if (this.stateKind === 'needLogin') {
        Column() {
          Text(MSG_NEED_LOGIN).fontSize(14)
          Text('社区互动消息需要社区票据，请先在话廊登录').fontSize(12)
            .fontColor(this.tk().onSurfaceVariant).margin({ top: 6 })
        }.width('100%').padding(24)
      } else if (this.stateKind === 'failed') {
        Text(this.msg.length > 0 ? this.msg : MSG_FAILED)
          .fontSize(13).fontColor(this.tk().error).width('100%').padding(24)
      } else if (this.curList().length === 0) {
        Text(MSG_EMPTY)
          .fontSize(13).fontColor(this.tk().onSurfaceVariant).width('100%').padding(24)
      } else {
        List() {
          ForEach(this.curList(), (m: MessageItem) => {
            ListItem() {
              Column({ space: 4 }) {
                Row() {
                  Text(m.fromUser.name.length > 0 ? m.fromUser.name : '用户')
                    .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.tk().onSurface)
                  Text(actionText(this.activeType))
                    .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                    .margin({ left: 4 })
                  if (objLabel(m.obj).length > 0) {
                    Text(objLabel(m.obj))
                      .fontSize(12).fontColor(this.tk().onSurfaceVariant)
                  }
                }.width('100%')
                if (m.text.length > 0) {
                  Text(m.text.length > 120 ? m.text.substring(0, 120) + '…' : m.text)
                    .fontSize(13).fontColor(this.tk().onSurface).width('100%')
                }
                Row() {
                  Text(readableTime(m.updateTime))
                    .fontSize(11).fontColor(this.tk().textPlaceholder).layoutWeight(1)
                  Text('›').fontSize(13).fontColor(this.tk().textPlaceholder)
                }.width('100%')
              }
              .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .onClick(() => {
                this.openMessage(m);
              })
            }
          }, (m: MessageItem) => m.id.toString())
        }
        .layoutWeight(1)
        // ArkUI 正确触底 API（与 CommunityPage 用法一致）
        .onReachEnd(() => {
          this.loadMore();
        })
        .divider({ strokeWidth: 1, color: this.tk().outlineVariant })
      }
      if (this.loading && this.curList().length > 0) {
        Text('正在加载下一页…').fontSize(11).fontColor(this.tk().onSurfaceVariant)
          .width('100%').textAlign(TextAlign.Center).padding(6)
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.tk().background)
    .padding(this.safePadding())
    .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
