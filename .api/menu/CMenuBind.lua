---@meta
-- Generated file. Do not edit.

---CMenuBind metatable.
---@class CMenuBind
CMenuBind = {}

---Returns widget's name.
---@return string
function CMenuBind:Name() end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuBind:Parent() end

---Returns widget's type.
---@return Enum.WidgetType
function CMenuBind:Type() end

---Opens parent tabs.
---@return nil
function CMenuBind:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuBind:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuBind):string
function CMenuBind:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuBind): boolean
function CMenuBind:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuBind): boolean
function CMenuBind:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuBind): boolean
function CMenuBind:Unsafe(value) end

---Returns widget's value. To get both of the buttons use `Buttons` method.
---@param idx? 0|1 index of the button to get value from Default: 0.
---@return Enum.ButtonCode
function CMenuBind:Get(idx) end

---Sets widget's value.
---@param key1 Enum.ButtonCode primary button code
---@param key2? Enum.ButtonCode secondary button code Default: Enum.ButtonCode.KEY_NONE.
---@return nil
function CMenuBind:Set(key1, key2) end

---Returns widget's buttons value.
---@return Enum.ButtonCode # first button code
---@return Enum.ButtonCode # second button code
function CMenuBind:Buttons() end

---Returns `true` when the key or both keys is down.
---@return boolean
function CMenuBind:IsDown() end

---Returns `true` when the key or both keys is pressed for the first time.
---@return boolean
function CMenuBind:IsPressed() end

---Bind stores it's toggle state and switches it when the key is pressed. This method returns this state.
---@return boolean
function CMenuBind:IsToggled() end

---Sets the toggle state manually.
---@param value boolean New toggle state.
function CMenuBind:SetToggled(value) end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuBind:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuBind:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuBind):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuBind:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuBind):nil function to be removed from widget's callbacks.
---@return nil
function CMenuBind:UnsetCallback(callback) end

---Sets widget's on key press/release callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuBind, key: Enum.ButtonCode, event: Enum.KeyEvent):nil function to be called on key press/release.
---@return nil
function CMenuBind:SetKeyCallback(callback) end

---Removes widget's on key press/release callback.
---@param callback fun(this: CMenuBind, key: Enum.ButtonCode, event: Enum.KeyEvent):nil function to be removed.
---@return nil
function CMenuBind:UnsetKeyCallback(callback) end

---Creates `CMenuColorPickerAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param color Color Default color.
---@return CMenuColorPickerAttachment
function CMenuBind:ColorPicker(name, color) end

---Creates `CMenuGearAttachment` and attaches it to the widget.
---@param name string Name of the attachment.
---@param gearIcon? string Gear FontAwesome icon. Default: "\uf013".
---@param useSmallFont? boolean Use small font for gear icon. Default: true.
---@return CMenuGearAttachment
function CMenuBind:Gear(name, gearIcon, useSmallFont) end

---Updates the properties of a widget for display in the bind list.
---@param name? string Overridden name to display in bind list. Default: nil.
---@param value? string Overridden value to display alongside the name in the bind list. This can be used to provide additional context about the bind. Default: nil.
---@param markAsToggle? boolean Indicates whether the bind should be marked as a toggle, which is particularly useful if the bind's functionality includes toggling states. Recommended to be used in conjunction with the IsToggled(). Default: false.
---@return nil
function CMenuBind:Properties(name, value, markAsToggle) end

---Gets or sets the visibility of the bind in the bind island.
---@param newStatus boolean New visibility state in the bind island.
---@return boolean
---@overload fun(this: CMenuBind):boolean
function CMenuBind:ShowInBindIsland(newStatus) end

---Gets or sets the ability to bind the mouse button.
---@param newStatus boolean true to allow binding a mouse button.
---@return boolean
---@overload fun(this: CMenuBind):boolean
function CMenuBind:MouseBinding(newStatus) end
