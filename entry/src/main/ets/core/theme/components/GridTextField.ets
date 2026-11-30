/**
 * 《一格 GRID》表单输入（F09，对齐 Android GridTextField §5.4）。
 *
 * - 默认 56vp / 圆角 12 / 1dp outlineVariant 边 / surface 底；
 * - 聚焦 1.5dp primary 边 + 标签上浮；错误 1.5dp error 边 + 下方文案；
 * - 禁用 disabledBg + textDisabled，无聚焦态；
 * - ArkTS 没有 `TextField` 组件，内部一律用 **TextInput**。
 */

import { gridTokens, getPaletteName } from '../GridTokens.ts';
import type { GridTokens } from '../GridTokens.ts';
import type { TextFieldStyle } from './gridStyle.ts';
import { resolveTextFieldStyle } from './gridStyle.ts';

@Component
export struct GridTextField {
  @Prop dark: boolean = false;
  @Prop palette: string = 'brand';
  @Prop value: string = '';
  onValueChange: (value: string) => void = () => {};
  @Prop label: string = '';
  @Prop placeholder: string = '';
  @Prop errorText: string = '';
  @Prop enabled: boolean = true;
  @State private focused: boolean = false;

  private tk(): GridTokens {
    return gridTokens(this.dark, getPaletteName(this.palette));
  }

  private field(): TextFieldStyle {
    return resolveTextFieldStyle(this.tk(), this.enabled, this.focused, this.errorText.length > 0);
  }

  /** 标签上浮条件与 Android 一致：聚焦过或已有值。 */
  private labelVisible(): boolean {
    return this.label.length > 0 && (this.focused || this.value.length > 0);
  }

  build() {
    Column() {
      if (this.labelVisible()) {
        Text(this.label)
          .fontSize(11)
          .fontColor(this.field().labelColor)
          .width('100%')
          .margin({ bottom: 4 })
      }

      TextInput({ text: this.value, placeholder: this.placeholder })
        .width('100%')
        .height(this.field().height)
        .fontSize(14)
        .fontColor(this.field().content)
        .placeholderColor(this.field().placeholderColor)
        .backgroundColor(this.field().container)
        .border({ width: this.field().borderWidth, color: this.field().border, radius: this.field().radius })
        .enabled(this.enabled)
        .accessibilityText(this.label.length > 0 ? this.label : this.placeholder)
        .onFocus(() => {
          this.focused = true;
        })
        .onBlur(() => {
          this.focused = false;
        })
        .onChange((v: string) => {
          this.onValueChange(v);
        })

      if (this.errorText.length > 0) {
        Text('⚠ ' + this.errorText)
          .fontSize(11)
          .fontColor(this.field().labelColor)
          .width('100%')
          .margin({ top: 4 })
          .accessibilityText('输入错误：' + this.errorText)
      }
    }
    .width('100%')
  }
}
