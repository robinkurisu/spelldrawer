---@meta
-- Generated file. Do not edit.

---Updates the slider values.
---@param minValue integer Lower bound of the range.
---@param maxValue integer Upper bound of the range.
---@param defaultValue integer Value to set after updating the range.
---@return nil
function CMenuSliderInt:Update(minValue, maxValue, defaultValue) end

---CMenuSliderInt metatable.
---@class CMenuSliderInt
CMenuSliderInt = {}

---Returns widget's name.
---@return string
function CMenuSliderInt:Name() end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuSliderInt:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuSliderInt:Type() end

---Opens parent tabs.
---@return nil
function CMenuSliderInt:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuSliderInt:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuSliderInt):string
function CMenuSliderInt:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuSliderInt): boolean
function CMenuSliderInt:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuSliderInt): boolean
function CMenuSliderInt:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuSliderInt): boolean
function CMenuSliderInt:Unsafe(value) end

---Returns widget's value.
---@return integer
function CMenuSliderInt:Get() end

---Sets widget's value.
---@param value integer New slider value.
---@return nil
function CMenuSliderInt:Set(value) end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuSliderInt:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuSliderInt:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuSliderInt):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuSliderInt:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuSliderInt):nil function to be removed from widget's callbacks.
---@return nil
function CMenuSliderInt:UnsetCallback(callback) end

---Creates `CMenuColorPickerAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param color Color Default color.
---@return CMenuColorPickerAttachment
function CMenuSliderInt:ColorPicker(name, color) end

---Creates `CMenuGearAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param gearIcon? string Gear FontAwesome icon. Default: "\uf013".
---@param useSmallFont? boolean Use small font for gear icon. Default: true.
---@return CMenuGearAttachment
function CMenuSliderInt:Gear(name, gearIcon, useSmallFont) end
