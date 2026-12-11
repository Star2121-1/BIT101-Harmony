/**
 * 尾触发防抖（N35-R-1）——纯逻辑，零 `@kit` 依赖，Node 可直接 import 断言。
 *
 * ## 为什么需要
 * 学号输入框原来是「每敲一个字符就 `await Prefs.putString`」：11 位学号写 11 次盘，
 * 每次都 `flush()`。防抖后连续输入只在停手 300ms 后写**一次**。
 *
 * ## ⚠️ 防抖最怕「最后一次输入丢了」
 * 定时器还没到点用户就点了返回 / 失焦，尾值就永远写不进去。所以调用方必须做**三重兜底**：
 * 1. `TextInput.onBlur` → `flush()`；
 * 2. `aboutToDisappear` → `flush()`（无条件，不判断是否还有 pending）；
 * 3. 300ms 尾触发（本模块的定时器本身）。
 * `flush()` 在没有待写值时是**空操作**，重复调用安全。
 *
 * ## 为什么不用 `Promise` 串行化
 * `run` 由调用方注入（页面里就是 `saveStudentInput`），它自己 `catch` 自己的错误；
 * 本模块只负责「什么时候调」，不负责「调用失败怎么办」——混进来只会让定时器持有
 * 一个永远不 settle 的 Promise。
 */

/** 一个防抖器（`push` 推迟、`flush` 立刻写、`cancel` 丢弃）。 */
export interface Debouncer {
  /** 记下新值并重置计时；到期后把**最后一次**的值交给 `run`。 */
  push(value: string): void;
  /** 立刻把待写的值交出去（无待写值时空操作），并取消计时。 */
  flush(): void;
  /** 丢弃待写值并取消计时（**不**调用 `run`）。 */
  cancel(): void;
  /** 是否还有待写的值（供页面判断，不参与业务判据）。 */
  hasPending(): boolean;
}

/** 定时器句柄：无计时时为 -1（`setTimeout` 在 ArkTS/Node 都返回 number）。 */
const NO_TIMER: number = -1;

/**
 * 建一个尾触发防抖器。
 * @param delayMs 停手多久后触发（学号用 300ms）
 * @param run 真正落盘的动作（调用方负责 catch 自己的异常）
 */
export function createDebouncer(delayMs: number, run: (v: string) => void): Debouncer {
  let timer: number = NO_TIMER;
  let pending: string = '';
  let has: boolean = false;

  const clear = (): void => {
    if (timer !== NO_TIMER) {
      clearTimeout(timer);
      timer = NO_TIMER;
    }
  };

  const fire = (): void => {
    clear();
    if (!has) {
      return;
    }
    const value: string = pending;
    has = false;
    pending = '';
    run(value);
  };

  const debouncer: Debouncer = {
    push: (value: string): void => {
      pending = value;
      has = true;
      clear();
      timer = setTimeout(() => {
        timer = NO_TIMER;
        fire();
      }, delayMs);
    },
    flush: (): void => {
      fire();
    },
    cancel: (): void => {
      clear();
      has = false;
      pending = '';
    },
    hasPending: (): boolean => {
      return has;
    }
  };
  return debouncer;
}
