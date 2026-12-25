---@meta
-- Generated file. Do not edit.

---CMenuComboBox metatable.
---@class CMenuComboBox
CMenuComboBox = {}

---Returns widget's name.
---@return string
function CMenuComboBox:Name() end

---Update the combo box values.
---@param items string[] Selectable item labels, in display order.
---@param defaultValue? integer Index of default item. (starts from 0) Default: 0.
---@return nil
function CMenuComboBox:Update(items, defaultValue) end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuComboBox:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuComboBox:Type() end

---Opens parent tabs.
---@return nil
function CMenuComboBox:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuComboBox:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuComboBox):string
function CMenuComboBox:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuComboBox): boolean
function CMenuComboBox:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuComboBox): boolean
function CMenuComboBox:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuComboBox): boolean
function CMenuComboBox:Unsafe(value) end

---Returns index of the selected item. It starts from 0.
---@return integer
function CMenuComboBox:Get() end

---Sets widget's value.
---@param value integer Index of the item to select, starting from 0.
function CMenuComboBox:Set(value) end

---Returns array of the items.
---@return string[]
function CMenuComboBox:List() end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuComboBox:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuComboBox:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuComboBox):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuComboBox:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuComboBox):nil function to be removed from widget's callbacks.
---@return nil
function CMenuComboBox:UnsetCallback(callback) end

---Creates `CMenuColorPickerAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param color Color Default color.
---@return CMenuColorPickerAttachment
function CMenuComboBox:ColorPicker(name, color) end

---Creates `CMenuGearAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param gearIcon? string Gear FontAwesome icon. Default: "\uf013".
---@param useSmallFont? boolean Use small font for gear icon. Default: true.
---@return CMenuGearAttachment
function CMenuComboBox:Gear(name, gearIcon, useSmallFont) end
