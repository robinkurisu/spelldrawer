---@meta
-- Generated file. Do not edit.

---entity metatable
---@class entity
entity = {}

---Returns the entity index.
---@return integer
function entity:get_index() end

---Returns the entity handle.
---@return integer
function entity:get_handle() end

---Returns whether the entity is valid.
---@return boolean
function entity:valid() end

---Returns the entity class name.
---@return string
function entity:get_class_name() end

---Returns the entity name.
---@return string
function entity:get_name() end

---Returns the entity absolute origin.
---@return Vector?
function entity:get_origin() end

---Returns the entity velocity.
---@return Vector?
function entity:get_velocity() end

---Returns the entity absolute angles.
---@return Angle?
function entity:get_angles() end

---Returns the entity bone position.
---@param bone_name string The bone name.
---@return Vector?
function entity:get_bone_pos(bone_name) end

---Returns the entity bones.
---@return string[]
function entity:get_bones() end

---Returns the minimum FOV angle from camera_pos to any whitelisted bone.
---@param camera_pos Vector The camera position.
---@param only_yaw? boolean If true, ignore pitch component. Default: false.
---@return number # Minimum FOV in degrees (999 if no bones found).
function entity:get_min_fov_to_bones(camera_pos, only_yaw) end

---Returns the entity attachment position.
---@param attachment_name string The attachment name.
---@return Vector?
function entity:get_attachment(attachment_name) end

---Returns whether the entity is alive.
---@return boolean
function entity:is_alive() end

---Returns whether the entity is dormant.
---@return boolean
function entity:is_dormant() end

---Returns the entity max health.
---@return integer
function entity:get_max_health() end

---Searches for the entity modifier by name.
---@param name string The modifier name.
---@return modifier? # Matching modifier, or nil when absent or the entity is invalid.
function entity:get_modifier(name) end

---Returns the first live modifier for each requested ID.
---Supply at least one Lua integer in [0, 4294967295]. Strings, floats, and out-of-range values raise an error. Results follow argument order; duplicate IDs produce duplicate results, and missing results remain nil, including the last result. Disabled modifiers are not excluded. Compute IDs with utils.subclass_id once before per-frame callbacks.
---@see utils.subclass_id
---@param id integer Modifier ID from utils.subclass_id.
---@param ... integer Additional modifier IDs.
---@return modifier? # One result per ID; nil when absent or the entity is invalid.
---@nodiscard
function entity:get_modifier_by_id(id, ...) end

---Returns the first live modifier from the specified caster for each requested ID.
---Caster handles and IDs must be Lua integers in [0, 4294967295]. Supply at least one modifier ID. Results preserve argument order, duplicate IDs, and missing nil values, including trailing nil values. Disabled modifiers are included; caster handles include their serial. Compute IDs with utils.subclass_id before per-frame callbacks.
---@see entity.get_modifier_by_id
---@param caster_handle integer Full caster handle from entity:get_handle.
---@param id integer Modifier ID from utils.subclass_id.
---@param ... integer Additional modifier IDs.
---@return modifier? # One matching modifier or nil per requested ID.
---@nodiscard
function entity:get_modifier_by_id_from(caster_handle, id, ...) end

---Returns the entity modifiers.
---@return modifier[]
function entity:get_modifiers() end

---Returns whether the entity has the modifier.
---@param name string The modifier name.
---@return boolean
function entity:has_modifier(name) end

---Returns whether each requested modifier ID has a live match.
---Supply at least one Lua integer in [0, 4294967295]. Strings, floats, and out-of-range values raise an error. Returns one boolean per ID in argument order, including duplicates; this is not an OR query. Disabled modifiers are not excluded. Compute IDs with utils.subclass_id once before per-frame callbacks.
---@see utils.subclass_id
---@param id integer Modifier ID from utils.subclass_id.
---@param ... integer Additional modifier IDs.
---@return boolean # One result per ID; false when absent or the entity is invalid.
---@nodiscard
function entity:has_modifier_by_id(id, ...) end

---Returns the entity modifier value.
---@param modifier_value EModifierValue The modifier value enum.
---@param def_value boolean|number The default value if not found.
---@return boolean|number # Return def value if not found.
function entity:get_modifier_value(modifier_value, def_value) end

---Returns the entity sum of modifiers values.
---@param modifier_value EModifierValue The modifier value enum.
---@param def_value boolean|number The default value if not found.
---@return boolean|number # Return def value if not found.
function entity:get_sum_modifier_value(modifier_value, def_value) end

---Returns whether the entity has the modifier state.
---@param modifier_state EModifierState The modifier state enum.
---@return boolean
function entity:has_modifier_state(modifier_state) end

---Returns whether any requested modifier state is enabled.
---Supply at least one Lua integer in [0, 4294967295]. Strings, floats, and out-of-range values raise an error, even after an earlier match. Unknown state IDs do not match. Returns one boolean for the whole query.
---@param state EModifierState First state to check.
---@param ... EModifierState Additional states to check.
---@return boolean # True if any state is enabled; false for an invalid entity.
---@nodiscard
function entity:has_any_modifier_state(state, ...) end

---Returns the active modifier that best provides the requested state.
---@param modifier_state EModifierState The modifier state enum.
---@return modifier?
function entity:find_best_modifier_for_state(modifier_state) end

---Returns the best active modifier for every requested state in one container pass.
---@param modifier_states EModifierState[] Modifier states to query.
---@return table<EModifierState, modifier>
function entity:find_best_modifiers_for_states(modifier_states) end

---Returns the remaining duration of the modifier state.
---@param modifier_state EModifierState The modifier state enum.
---@return number # Remaining duration in seconds, or zero if absent or indefinite.
function entity:get_modifier_state_remaining_duration(modifier_state) end

---Returns the entity vdata class name.
---@return string
function entity:get_vdata_class_name() end

---Returns the entity vdata.
---@return CitadelAbilityVData|raw_ptr|nil # Ability vdata when the entity is an ability, otherwise an untyped handle to whatever vdata subtype the entity carries.
function entity:get_vdata() end

---Returns the entity model name.
---@return string
function entity:get_model_name() end

---Returns the entity model state.
---@return raw_ptr?
function entity:get_model_state() end

---Returns the entity skeleton instance.
---@return raw_ptr?
function entity:get_skeleton_instance() end

---Returns the entity anims table.
---@return lua_anim_data_t[]
function entity:get_anims() end

---An active particle effect placed on the entity.
---@class particle_effect
---@field name string Particle system name.
---@field control_points {cp: integer, origin: Vector}[] Control points currently active on the effect, with each point's world position.

---Returns every particle effect currently active on the entity.
---Note: Unavailable control points are omitted; a named effect may have an empty control_points array.
---@return particle_effect[] # Active particle effects, empty when the entity has none or is invalid.
function entity:get_particles() end

---Returns whether any of the named particle effects is active on the entity.
---@param path string Particle system name to match, compared exactly.
---@param ... string Additional particle system names to match.
---@return boolean # True when any name matches; false for an invalid entity.
function entity:has_particle(path, ...) end

---Returns the world position of a control point on an active particle effect.
---@param path string Particle system name to match, compared exactly.
---@param cp integer Control point index to read.
---@return Vector? # An owned position copy, or nil when the effect or control point is unavailable.
function entity:get_particle_position(path, cp) end

---Returns the world position the entity fires projectiles from.
---@param alt? boolean Selects an alternate fire port variant. Default: false.
---@return Vector? # Nil when the entity is invalid.
function entity:get_fireport_position(alt) end

---A single animation clip's playback state.
---@class lua_anim_data_t
---@field name string Animation sequence name.
---@field cycle number Normalized playback position, from 0 to 1.
---@field duration number Clip length in seconds.
lua_anim_data_t = {}
