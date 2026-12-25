---@meta
-- Generated file. Do not edit.

---CTabSection metatable
---@class CTabSection
CTabSection = {}

---Returns tab's name.
---@return string
function CTabSection:Name() end

---Returns tab's parent.
---@return CFirstTab
function CTabSection:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CTabSection:Type() end

---Opens parent tabs.
---@return nil
function CTabSection:Open() end

---Creates new `CSecondTab`.
---@param tabName string Name of the new tab.
---@return CSecondTab
function CTabSection:Create(tabName) end

---Finds the `CSecondTab` by name.
---@param tabName string Name of the tab to find.
---@return CSecondTab?
function CTabSection:Find(tabName) end
