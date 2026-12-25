---@meta
-- Generated file. Do not edit.

---CFirstTab metatable
---@class CFirstTab
CFirstTab = {}

---Returns tab's name.
---@return string
function CFirstTab:Name() end

---Returns parent. It's `nil` for CFirstTab.
---@return nil
function CFirstTab:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CFirstTab:Type() end

---Opens parent tabs.
---@return nil
function CFirstTab:Open() end

---Creates new `CTabSection`.
---@param sectionName string Name of the new section.
---@return CTabSection
function CFirstTab:Create(sectionName) end

---Finds the `CTabSection` by name.
---@param sectionName string Name of the section to find.
---@return CTabSection?
function CFirstTab:Find(sectionName) end

---Sets the tab's Font Awesome icon.
---@param icon string Font Awesome icon Unicode character.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CFirstTab:Icon(icon, offset) end
