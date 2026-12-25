---@meta
-- Generated file. Do not edit.

---CMenuGroup metatable
---@class CMenuGroup
CMenuGroup = {}

---Returns group's name.
---@return string
function CMenuGroup:Name() end

---Returns group's parent.
---@return CThirdTab
function CMenuGroup:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuGroup:Type() end

---Opens parent tabs.
---@return nil
function CMenuGroup:Open() end

---Finds the widget by name.
---@param widgetName string Name of the widget to find.
---@return CMenuSwitch|CMenuBind|CMenuSliderFloat|CMenuSliderInt|CMenuColorPicker|CMenuComboBox|CMenuButton|CMenuMultiComboBox|CMenuMultiSelect|CMenuInputBox|CMenuLabel|nil
function CMenuGroup:Find(widgetName) end

---Creates new `CMenuSwitch`.
---@param switchName string Name of the new switch.
---@param defaultValue? boolean Initial switch state. Default: false.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuSwitch
function CMenuGroup:Switch(switchName, defaultValue, imageIcon) end

---Creates new `CMenuBind`.
---@param bindName string Name of the new bind.
---@param defaultValue? Enum.ButtonCode Initial bound key. Default: Enum.ButtonCode.BUTTON_CODE_INVALID.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuBind
function CMenuGroup:Bind(bindName, defaultValue, imageIcon) end

---Creates new `CMenuSliderInt` or `CMenuSliderFloat` depents on arg types. `minValue`, `maxValue` and `defaultValue` should be integer to create `CMenuSliderInt`.
---@param sliderName string Name of the new slider.
---@param minValue integer Lower bound of the range.
---@param maxValue integer Upper bound of the range.
---@param defaultValue integer Initial value.
---@param format? string|fun(value: integer):string Format string or function to format value. See example. Default: "%d".
---@return CMenuSliderInt
---@overload fun(this: CMenuGroup, sliderName: string, minValue: number, maxValue: number, defaultValue: number, format: string|fun(value: number):string): CMenuSliderFloat
function CMenuGroup:Slider(sliderName, minValue, maxValue, defaultValue, format) end

---Creates new `CMenuColorPicker`.
---@param colorPickerName string Name of the new color picker.
---@param color Color Initial color.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuColorPicker
function CMenuGroup:ColorPicker(colorPickerName, color, imageIcon) end

---Creates new `CMenuButton`.
---@param buttonName string Name of the new button.
---@param callback function `func(this: CMenuButton):nil` function to call on button click.
---@param altStyle? boolean Use alternative button style. Default: false.
---@param widthPercent? number Button width in percents. [0.0, 1.0] Default: 1.0.
---@return CMenuButton
function CMenuGroup:Button(buttonName, callback, altStyle, widthPercent) end

---Creates new `CMenuComboBox`.
---@param comboName string Name of the new combo box.
---@param items string[] Selectable item labels, in display order.
---@param defaultValue? integer Index of default item. (starts from 0) Default: 0.
---@return CMenuComboBox
function CMenuGroup:Combo(comboName, items, defaultValue) end

---Creates new `CMenuMultiComboBox`.
---@param multiComboName string Name of the new multi-combo box.
---@param items string[] Selectable item labels, in display order.
---@param enabledItems string[] table of enabled items
---@return CMenuMultiComboBox
function CMenuGroup:MultiCombo(multiComboName, items, enabledItems) end

---Creates new `CMenuMultiSelect`.
---@param multiSelectName string Name of the new multi-select.
---@param items multiselect_item[] See example.
---@param expanded? boolean false if you want to create MultiSelect in collapsed state. Default: false.
---@return CMenuMultiSelect
function CMenuGroup:MultiSelect(multiSelectName, items, expanded) end

---Creates new `CMenuInputBox`.
---@param inputName string Name of the new input box.
---@param defaultValue string Initial text.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuInputBox
function CMenuGroup:Input(inputName, defaultValue, imageIcon) end

---Creates new `CMenuLabel`.
---@param labelText string Text displayed on the label.
---@param imageIcon? string Path to image or FontAwesome icon unicode. Default: "".
---@return CMenuLabel
function CMenuGroup:Label(labelText, imageIcon) end

---Gets or sets group's disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuGroup): boolean
function CMenuGroup:Disabled(value) end

---Gets or sets group's visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuGroup): boolean
function CMenuGroup:Visible(value) end

---Gets or sets group's search state. Depends on argument.
---@param value boolean New search-visibility state.
---@return nil
---@overload fun(this: CMenuGroup): boolean
function CMenuGroup:SearchHidden(value) end
