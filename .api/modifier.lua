---@meta
-- Generated file. Do not edit.

---A single modifier attached to an entity.
---@class modifier
modifier = {}

---Returns the modifier's class name.
---@return string
function modifier:get_class_name() end

---Returns the class name of the modifier's vdata.
---Empty when the modifier has no vdata.
---@return string
function modifier:get_vdata_class_name() end

---Returns the modifier's vdata.
---@return raw_ptr? # Nil when the modifier has no vdata.
function modifier:get_vdata() end

---Returns the modifier's display name, read from its vdata.
---Empty when the modifier has no vdata.
---@return string
function modifier:get_name() end

---Returns the modifier lifetime remaining in seconds.
---Returns zero for permanent, expired, or invalid-duration modifiers.
---@return number # Remaining lifetime in seconds.
---@nodiscard
function modifier:get_remaining_duration() end

---Returns the ability that owns this modifier.
---@return ability? # Nil when the modifier has no owning ability.
function modifier:get_ability() end
