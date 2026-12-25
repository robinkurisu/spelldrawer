---@meta
-- Generated file. Do not edit.

---CThirdTab metatable
---@class CThirdTab
CThirdTab = {}

---Returns tab's name.
---@return string
function CThirdTab:Name() end

---Returns tab's parent.
---@return CSecondTab
function CThirdTab:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CThirdTab:Type() end

---Opens parent tabs.
---@return nil
function CThirdTab:Open() end

---Creates new `CMenuGroup`.
---@param groupName string Name of the new group.
---@param side? Enum.GroupSide Column the group is placed in. Default: Enum.GroupSide.Default.
---@return CMenuGroup
function CThirdTab:Create(groupName, side) end

---Finds the `CMenuGroup` by name.
---@param groupName string Name of the group to find.
---@return CMenuGroup?
function CThirdTab:Find(groupName) end

---Sets tab's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CThirdTab:Image(imagePath, offset) end

---Sets tab's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CThirdTab:Icon(icon, offset) end
