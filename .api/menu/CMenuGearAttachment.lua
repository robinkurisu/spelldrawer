---@meta
-- Generated file. Do not edit.

---CMenuGearAttachment metatable.
---@class CMenuGearAttachment
CMenuGearAttachment = {}

---Returns widget's name.
---@return string
function CMenuGearAttachment:Name() end

---Returns widget's parent.
---@return CMenuSwitch|CMenuSliderInt|CMenuSliderFloat|CMenuMultiComboBox|CMenuLabel|CMenuInputBox|CMenuComboBox|CMenuBind
function CMenuGearAttachment:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuGearAttachment:Type() end

---Opens parent tabs.
---@return nil
function CMenuGearAttachment:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuGearAttachment:ForceLocalization(newText) end

---Finds the widget by name.
---@param widgetName string Name of the widget to find.
---@return CMenuSwitch|CMenuBind|CMenuSliderFloat|CMenuSliderInt|CMenuColorPicker|CMenuComboBox|CMenuMultiComboBox|CMenuMultiSelect|CMenuInputBox|CMenuLabel|nil
function CMenuGearAttachment:Find(widgetName) end

---Creates new `CMenuSwitch`.
---@param switchName string Name of the new switch.
---@param defaultValue? boolean Initial switch state. Default: false.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuSwitch
function CMenuGearAttachment:Switch(switchName, defaultValue, imageIcon) end

---Creates new `CMenuBind`.
---@param bindName string Name of the new bind.
---@param defaultValue? Enum.ButtonCode Initial bound key. Default: Enum.ButtonCode.BUTTON_CODE_INVALID.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuBind
function CMenuGearAttachment:Bind(bindName, defaultValue, imageIcon) end

---Creates new `CMenuSliderInt` or `CMenuSliderFloat` depents on arg types. `minValue`, `maxValue` and `defaultValue` should be integer to create `CMenuSliderInt`.
---@param sliderName string Name of the new slider.
---@param minValue integer Lower bound of the range.
---@param maxValue integer Upper bound of the range.
---@param defaultValue integer Initial value.
---@param format? string|fun(value: integer):string Format string or function to format value. See example. Default: "%d".
---@return CMenuSliderInt
---@overload fun(this: CMenuGearAttachment, sliderName: string, minValue: number, maxValue: number, defaultValue: number, format: string|fun(value: number):string): CMenuSliderFloat
function CMenuGearAttachment:Slider(sliderName, minValue, maxValue, defaultValue, format) end

---Creates new `CMenuColorPicker`.
---@param colorPickerName string Name of the new color picker.
---@param color Color Initial color.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuColorPicker
function CMenuGearAttachment:ColorPicker(colorPickerName, color, imageIcon) end

---Creates new `CMenuButton`.
---@param buttonName string Name of the new button.
---@param callback function `func(this: CMenuButton):nil` function to call on button click.
---@param altStyle? boolean Use alternative button style. Default: false.
---@param widthPercent? number Button width in percents. [0.0, 1.0] Default: 1.0.
---@return CMenuButton
function CMenuGearAttachment:Button(buttonName, callback, altStyle, widthPercent) end

---Creates new `CMenuComboBox`.
---@param comboName string Name of the new combo box.
---@param items string[] Selectable item labels, in display order.
---@param defaultValue? integer Index of default item. (starts from 0) Default: 0.
---@return CMenuComboBox
function CMenuGearAttachment:Combo(comboName, items, defaultValue) end

---Creates new `CMenuMultiComboBox`.
---@param multiComboName string Name of the new multi-combo box.
---@param items string[] Selectable item labels, in display order.
---@param enabledItems string[] table of enabled items
---@return CMenuMultiComboBox
function CMenuGearAttachment:MultiCombo(multiComboName, items, enabledItems) end

---Creates new `CMenuMultiSelect`.
---@param multiSelectName string Name of the new multi-select.
---@param items multiselect_item[] See example.
---@param expanded? boolean false if you want to create MultiSelect in collapsed state. Default: false.
---@return CMenuMultiSelect
function CMenuGearAttachment:MultiSelect(multiSelectName, items, expanded) end

---Creates new `CMenuInputBox`.
---@param inputName string Name of the new input box.
---@param defaultValue? string Initial text. Default: "".
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuInputBox
function CMenuGearAttachment:Input(inputName, defaultValue, imageIcon) end

---Creates new `CMenuLabel`.
---@param labelText string Text displayed on the label.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuLabel
function CMenuGearAttachment:Label(labelText, imageIcon) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuGearAttachment): boolean
function CMenuGearAttachment:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuGearAttachment): boolean
function CMenuGearAttachment:Disabled(value) end
