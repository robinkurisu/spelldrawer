---@meta
-- Generated file. Do not edit.

---CMenuColorPickerAttachment metatable.
---@class CMenuColorPickerAttachment
CMenuColorPickerAttachment = {}

---Returns widget's name.
---@return string
function CMenuColorPickerAttachment:Name() end

---Returns widget's parent.
---@return CMenuSwitch|CMenuSliderInt|CMenuSliderFloat|CMenuMultiComboBox|CMenuLabel|CMenuInputBox|CMenuComboBox|CMenuBind
function CMenuColorPickerAttachment:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuColorPickerAttachment:Type() end

---Opens parent tabs.
---@return nil
function CMenuColorPickerAttachment:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuColorPickerAttachment:ForceLocalization(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuColorPickerAttachment): boolean
function CMenuColorPickerAttachment:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuColorPickerAttachment): boolean
function CMenuColorPickerAttachment:Disabled(value) end

---Returns widget's value.
---@return Color
function CMenuColorPickerAttachment:Get() end

---Sets widget's value.
---@param value Color New color.
function CMenuColorPickerAttachment:Set(value) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuColorPickerAttachment):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuColorPickerAttachment:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuColorPickerAttachment):nil function to be removed from widget's callbacks.
---@return nil
function CMenuColorPickerAttachment:UnsetCallback(callback) end
