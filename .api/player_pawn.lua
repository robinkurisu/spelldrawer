---@meta
-- Generated file. Do not edit.

---A player's pawn: the entity a player controls in the world.
---Every entity method is available on a pawn as well.
---@class player_pawn : entity
player_pawn = {}

---Returns the entity vdata.
---@return ability[]
function player_pawn:get_abilities() end

---Searches for the entity ability by name.
---@param name string The ability name.
---@return ability?
function player_pawn:get_ability(name) end

---Returns the first live ability for each requested ID.
---Supply at least one Lua integer in [0, 4294967295]. Strings, floats, and out-of-range values raise an error. Results follow argument order; duplicate IDs produce duplicate results, and missing results remain nil, including the last result. Compute IDs with utils.subclass_id once before per-frame callbacks.
---@see utils.subclass_id
---@param id integer Ability ID from utils.subclass_id.
---@param ... integer Additional ability IDs.
---@return ability? # One result per ID; nil when absent or the pawn is invalid.
---@nodiscard
function player_pawn:get_ability_by_id(id, ...) end

---Returns whether each requested item ID is in the player's inventory.
---Works for other players even when no item entity is available. Supply at least one Lua integer in [0, 4294967295]. Results preserve argument order and duplicates. Presence does not imply proc readiness.
---@see utils.subclass_id
---@param id integer Item ID from utils.subclass_id.
---@param ... integer Additional item IDs.
---@return boolean? # One result per ID; nil when inventory data is unavailable.
---@nodiscard
function player_pawn:has_item_by_id(id, ...) end

---Returns the entity primary weapon.
---@return ability? # The primary weapon ability derived from CCitadel_Ability_PrimaryWeapon.
function player_pawn:get_primary_weapon() end

---Returns the entity ability by slot.
---@param slot EAbilitySlots_t Ability slot to read.
---@return ability?
function player_pawn:get_ability_by_slot(slot) end

---Returns the entity starting stat.
---@param stat EStatsType The stat enum.
---@return number
function player_pawn:get_starting_stat(stat) end

---Returns the entity scaling stat.
---@param stat EStatsType The stat enum.
---@return number
function player_pawn:get_scaling_stat(stat) end

---Returns the entity tech(magic) resist.
---@return number
function player_pawn:get_tech_resist() end

---Returns whether the entity is visible.
---@return boolean
function player_pawn:is_visible() end

---Simulate pawn's movement till your callback-arg returns `true`
---@param callback function `func(this: move_data_t):bool` simulation handler
function player_pawn:simulate_movement(callback) end

---Returns player controller entity.
---@return entity?
function player_pawn:get_player_controller() end

---Returns player currency by type
---@param currency_type ECurrencyType The currency type.
---@return integer
function player_pawn:get_currency(currency_type) end

---Returns the player's Steam account ID.
---This is the 32-bit account ID, not the full 64-bit Steam ID.
---@return integer # Account ID, or zero when it cannot be resolved.
function player_pawn:get_account_id() end

---Returns the current map district identifier.
---The identifier selects both the district and building shown for this pawn. Values depend on the map and are not a fixed enum.
---@return integer? # One-based district ID, or nil when the pawn is invalid or outside a mapped district.
---@nodiscard
function player_pawn:get_map_district_id() end
