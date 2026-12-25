---@meta
-- Generated file. Do not edit.

---CMenuMultiSelect metatable.
---@class CMenuMultiSelect
CMenuMultiSelect = {}

---Returns widget's name.
---@return string
function CMenuMultiSelect:Name() end

---Updates the multiselect values.
---@param items multiselect_item[] See `CMenuGroup:MultiSelect`.
---@param expanded? boolean false if you want to create MultiSelect in collapsed state. Default: false.
---@return nil
function CMenuMultiSelect:Update(items, expanded) end

---Gets or sets one item selection state. One item selection allows only one item to be selected. Depends on the argument.
---@param newState boolean New one-item-selection state.
---@return boolean
---@overload fun(this: CMenuMultiSelect):boolean
function CMenuMultiSelect:OneItemSelection(newState) end

---Gets or sets drag allowed state. Drag allows items to be ordered by cursor. Depends on the argument.
---@param newState boolean New drag-to-reorder state.
---@return boolean
---@overload fun(this: CMenuMultiSelect):boolean
function CMenuMultiSelect:DragAllowed(newState) end

---Returns widget's parent.
---@return CMenuGroup|CMenuGearAttachment
function CMenuMultiSelect:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CMenuMultiSelect:Type() end

---Opens parent tabs.
---@return nil
function CMenuMultiSelect:Open() end

---Changes text in the widget. The path to the widget is not affected. May be used for dynamic text customization or recolor.
---Note: Not recommended for use due to its complexity.
---@param newText string Replacement text shown instead of the widget's name.
---@return nil
function CMenuMultiSelect:ForceLocalization(newText) end

---Gets or sets tooltip. Tooltip is displayed when mouse cursor is over the widget. Depends on the argument.
---@param newText string Tooltip text shown while the cursor hovers over the widget.
---@return string
---@overload fun(this: CMenuMultiSelect):string
function CMenuMultiSelect:ToolTip(newText) end

---Gets or sets visible state. Depends on argument.
---@param value boolean New visibility state.
---@return nil
---@overload fun(this: CMenuMultiSelect): boolean
function CMenuMultiSelect:Visible(value) end

---Gets or sets disabled state. Depends on argument.
---@param value boolean New disabled state.
---@return nil
---@overload fun(this: CMenuMultiSelect): boolean
function CMenuMultiSelect:Disabled(value) end

---Gets or sets unsafe state. Unsafe widgets have warning sign. Depends on argument.
---@param value boolean New unsafe-warning state.
---@return nil
---@overload fun(this: CMenuMultiSelect): boolean
function CMenuMultiSelect:Unsafe(value) end

---Returns enable state of the item in multiselect.
---@param itemId string Item id to query.
---@return boolean
function CMenuMultiSelect:Get(itemId) end

---Sets a new value for the item by itemId or sets a new list of enabled items
---@param enabledItems string[] A table of enabled items; other items will be disabled.
---@overload fun(this: CMenuMultiSelect, itemId: string, value: boolean):nil
function CMenuMultiSelect:Set(enabledItems) end

---Returns array of itemIds.
---@return string[]
function CMenuMultiSelect:List() end

---Returns array of enabled itemIds.
---@return string[]
function CMenuMultiSelect:ListEnabled() end

---Sets widget's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CMenuMultiSelect:Image(imagePath, offset) end

---Sets widget's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CMenuMultiSelect:Icon(icon, offset) end

---Sets widget's on change callback.
---Note: Multiple callbacks could be set.
---@param callback fun(this: CMenuMultiSelect):nil function to be called on widget change.
---@param forceCall? boolean true if you want to call callback on widget creation. Default: false.
---@return nil
function CMenuMultiSelect:SetCallback(callback, forceCall) end

---Removes widget's on change callback.
---@param callback fun(this: CMenuMultiSelect):nil function to be removed from widget's callbacks.
---@return nil
function CMenuMultiSelect:UnsetCallback(callback) end

---Sets custom background colors for individual items, keyed by item id. Item ids left out of the table keep their default background color.
---@param colors table<string, Color> Map from item id to background color.
---@return nil
function CMenuMultiSelect:UpdateBackgroundColors(colors) end

---Sets custom image tint colors for individual items, keyed by item id. Item ids left out of the table keep their default image color.
---@param colors table<string, Color> Map from item id to image color.
---@return nil
function CMenuMultiSelect:UpdateImageColors(colors) end

---Sets tooltips for individual items, keyed by item id. Item ids left out of the table keep their previous tooltip.
---@param tooltips table<string, string> Map from item id to tooltip text.
---@return nil
function CMenuMultiSelect:UpdateToolTips(tooltips) end
