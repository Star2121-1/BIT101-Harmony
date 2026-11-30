/**
 * F01-06 社区登录摘要缓存（用户 2026-11-30 拍板我方方案；**Android 无等价实现可照搬**）。
 *
 * ## 摘要是什么（如实写，别粉饰）
 * 值 = 社区 `POST /user/login {sid, password}` 里那个 password 字段的 md5，
 * 也就是 `CasCrypto.md5Hex(学校密码)` 的结果。服务端契约不可改，而「后续 renew 不再读
 * 明文密码」要求缓存值能直接当 password 字段 POST，所以这是唯一自洽的摘要来源。
 *
 * ⚠️ **风险如实标注**：这个摘要是社区凭据等价物（拿到就能 replay /user/login，
 * pass-the-hash），落应用沙箱 Prefs 比 AutoLoginCredentialStore 的系统密钥库弱。
 * 缓解而不是消除：
 * - 只在**社区自己登录成功**（返回 fakeCookie）后才写，绝不在学校 CAS 成功后凭猜测写；
 * - `save` 只收 32 位小写十六进制（`isCommunityDigest` 运行期闸门），学校明文密码进不来；
 * - 登出 `SessionStore.logoutAll()` 立即清、换账号不残留；
 * - 日志只记长度，不记摘要内容。
 *
 * ## 红线
 * - 本 store **只存摘要与学号**，不存学校明文密码，也不存 fakeCookie；
 * - 本类只读写本地，不做任何网络动作；失败如实抛错/返回 null，不静默假装成功。
 */

import { Prefs } from './Prefs.ts';
import { isCommunityDigest } from '../corelogic/CommunityAuthLogic.ts';
import { info, mask } from '../core/log/BitLog.ts';

/** 摘要本身（带 bit101 前缀 + 版本号，换版本不继承旧格式）。 */
const KEY_DIGEST: string = 'bit101_community_digest_v1';
/** 配套学号（不敏感，与 AutoLoginCredentialStore 的学号同口径，普通偏好）。 */
const KEY_SID: string = 'bit101_community_digest_sid_v1';
/** 写入时间（排障用，不参与判定）。 */
const KEY_SAVED_AT: string = 'bit101_community_digest_saved_at_v1';

export interface CommunityDigestCredential {
  sid: string;
  digest: string;
}

export class CommunityDigestStore {
  /**
   * 保存「已由社区服务端验证过」的摘要。
   * @param sid 学号（社区登录用的那个）
   * @param digest 社区 /user/login 成功那次用的 md5 值，非明文密码
   * @throws 摘要格式非法（明文密码、大写、长度不对都在这里被挡住）
   */
  static async save(sid: string, digest: string): Promise<void> {
    const user: string = sid.trim();
    if (user.length === 0) {
      throw new Error('社区摘要必须带学号');
    }
    if (!isCommunityDigest(digest)) {
      throw new Error('社区摘要格式非法：只接受 32 位小写十六进制 md5 值');
    }
    await Prefs.putString(KEY_SID, user);
    await Prefs.putString(KEY_DIGEST, digest);
    await Prefs.putString(KEY_SAVED_AT, String(Date.now()));
    // 摘要等价登录凭据，只记长度；学号打码
    info('CommunityDigestStore saved sid=' + mask(user) + ' digestLen=' + digest.length);
  }

  /** 读摘要；任一半缺失或格式不对都返回 null（不猜、不降级成空串当成功）。 */
  static async load(): Promise<CommunityDigestCredential | null> {
    const user: string = await Prefs.getString(KEY_SID, '');
    const digest: string = await Prefs.getString(KEY_DIGEST, '');
    if (user.length === 0 || !isCommunityDigest(digest)) {
      return null;
    }
    return { sid: user, digest: digest };
  }

  /** 是否有可用的轻量路径凭据。 */
  static async has(): Promise<boolean> {
    return (await CommunityDigestStore.load()) !== null;
  }

  /** 清除（登出/换账号走 SessionStore.logoutAll 的唯一入口）。 */
  static async clear(): Promise<void> {
    await Prefs.remove(KEY_DIGEST);
    await Prefs.remove(KEY_SID);
    await Prefs.remove(KEY_SAVED_AT);
    info('CommunityDigestStore cleared');
  }
}
