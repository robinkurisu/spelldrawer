---@meta
-- Generated file. Do not edit.

---CSecondTab metatable
---@class CSecondTab
CSecondTab = {}

---Returns tab's name.
---@return string
function CSecondTab:Name() end

---Returns tab's parent.
---@return CTabSection
function CSecondTab:Parent() end

---Returns widget type.
---@return Enum.WidgetType
function CSecondTab:Type() end

---Opens parent tabs.
---@return nil
function CSecondTab:Open() end

---Creates new `CThirdTab`.
---@param tabName string Name of the new tab.
---@return CThirdTab
function CSecondTab:Create(tabName) end

---Finds the `CThirdTab` by name.
---@param tabName string Name of the tab to find.
---@return CThirdTab?
function CSecondTab:Find(tabName) end

---Sets tab's image.
---@param imagePath string Path to the image.
---@param offset? Vec2 Optional image offset. Default: {0.0, 0.0}.
---@return nil
function CSecondTab:Image(imagePath, offset) end

---Sets tab's icon. [Icons list](https://fontawesome.com/search?o=r&s=solid&f=classic)
---@param icon string icon unicode.
---@param offset? Vec2 Optional icon offset. Default: {0.0, 0.0}.
---@return nil
function CSecondTab:Icon(icon, offset) end

---Links tab to hero and attribute.
---@param heroId integer See `Engine.GetHeroIDByName`
---@param attribute integer Primary attribute this hero belongs to, for filtering: 0 strength, 1 agility, 2 intelligence, 3 all attributes. Any other value leaves the tab unlinked from the filter.
---@return nil
function CSecondTab:LinkHero(heroId, attribute) end
