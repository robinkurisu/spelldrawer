---@meta
-- Generated file. Do not edit.

---CMenuMultiComboBox metatable.
---@class CMenuMultiComboBox
CMenuMultiComboBox = {}

---Returns widget's name.
---@return string
function CMenuMultiComboBox:Name() end

---Updates the multicombo values.
---@param items string[] Selectable item labels, in display order.
---@param enabledItems string[] table of enabled items
---@return nil
function CMenuMultiComboBox:Update(items, enabledItems) end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuMultiComboBox:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuMultiComboBox:Type() end

---Opens parent tabs.
---@return nil
function CMenuMultiComboBox:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuMultiComboBox:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuMultiComboBox):string
function CMenuMultiComboBox:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuMultiComboBox): boolean
function CMenuMultiComboBox:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuMultiComboBox): boolean
function CMenuMultiComboBox:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuMultiComboBox): boolean
function CMenuMultiComboBox:Unsafe(value) end

---Returns enable state of the item in combo box.
---@param itemId string Item id to query.
---@return boolean
function CMenuMultiComboBox:Get(itemId) end

---Sets a new value for the item by itemId or sets a new list of enabled items
---@param enabledItems string[] A table of enabled items; other items will be disabled.
---@overload fun(this: CMenuMultiComboBox, itemId: string, value: boolean):nil
function CMenuMultiComboBox:Set(enabledItems) end

---Returns array of itemIds.
---@return string[]
function CMenuMultiComboBox:List() end

---Returns array of enabled itemIds.
---@return string[]
function CMenuMultiComboBox:ListEnabled() end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuMultiComboBox:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuMultiComboBox:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuMultiComboBox):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuMultiComboBox:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuMultiComboBox):nil function to be removed from widget's callbacks.
---@return nil
function CMenuMultiComboBox:UnsetCallback(callback) end

---Creates `CMenuColorPickerAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param color Color Default color.
---@return CMenuColorPickerAttachment
function CMenuMultiComboBox:ColorPicker(name, color) end

---Creates `CMenuGearAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param gearIcon? string Gear FontAwesome icon. Default: "\uf013".
---@param useSmallFont? boolean Use small font for gear icon. Default: true.
---@return CMenuGearAttachment
function CMenuMultiComboBox:Gear(name, gearIcon, useSmallFont) end
