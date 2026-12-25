---@meta
-- Generated file. Do not edit.

---CMenuColorPicker metatable.
---@class CMenuColorPicker
CMenuColorPicker = {}

---Returns widget's name.
---@return string
function CMenuColorPicker:Name() end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuColorPicker:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuColorPicker:Type() end

---Opens parent tabs.
---@return nil
function CMenuColorPicker:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuColorPicker:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuColorPicker):string
function CMenuColorPicker:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuColorPicker): boolean
function CMenuColorPicker:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuColorPicker): boolean
function CMenuColorPicker:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuColorPicker): boolean
function CMenuColorPicker:Unsafe(value) end

---Returns widget's value.
---@return Color
function CMenuColorPicker:Get() end

---Sets widget's value.
---@param value Color New color.
function CMenuColorPicker:Set(value) end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuColorPicker:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuColorPicker:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuColorPicker):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuColorPicker:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuColorPicker):nil function to be removed from widget's callbacks.
---@return nil
function CMenuColorPicker:UnsetCallback(callback) end

---Gets or sets alpha bar state. Depends on argument.
---@param value boolean true to hide the alpha channel bar.
---@return nil
---@overload fun(this: CMenuColorPicker): boolean
function CMenuColorPicker:HideAlphaBar(value) end
