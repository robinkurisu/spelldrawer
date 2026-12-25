---@meta
-- Generated file. Do not edit.

entity_list = {}

---Team relation filter accepted by entity_list.by_class_name.
---@enum entity_list.team_filter
entity_list.team_filter = {
    enemy = 0,
    friend = 1,
    both = 2,
}

---Returns every entity currently tracked by the client.
---@return entity[] # Every known entity, empty when none are tracked.
---@nodiscard
function entity_list.get_all() end

---Class names of the player pawns, which are by far the most common argument to entity_list.by_class_name. The alias exists for completion only: the function accepts any class name, so a class not listed here is still valid.
---@alias pawn_class_name "C_CitadelPlayerPawn" | "C_BasePlayerPawn" | "CCitadelFamiliarClonePlayerPawn"

---Returns every entity of a given class, optionally filtered by team relative to the local player.
---@param class_name pawn_class_name|string Class to match, compared exactly. Pawn class names are offered as completions; any other class name is equally valid.
---@param team_filter? entity_list.team_filter Restricts the result to enemies, friends, or all matching entities. Enemy and friend filtering require a local player pawn; without one they return an empty list. Default: entity_list.team_filter.both.
---@return entity[] # Matching entities, empty when nothing matches.
---@nodiscard
function entity_list.by_class_name(class_name, team_filter) end

---Returns the entity at a given entity-list index.
---@param index integer Entity index to look up, as returned by entity:get_index.
---@return entity? # Entity at that index, nil when the index is empty or out of range.
---@nodiscard
function entity_list.by_index(index) end

---Returns the entity for a given entity handle.
---@param handle integer Entity handle to look up, as returned by entity:get_handle.
---@return entity? # Entity for that handle, nil when the handle does not resolve to a live entity.
---@nodiscard
function entity_list.by_handle(handle) end

---Returns the local player's pawn.
---@return player_pawn? # Local pawn, nil when it is not currently available.
---@nodiscard
function entity_list.local_pawn() end

---Returns the local player's controller entity.
---@return entity? # Local controller, nil when it is not currently available.
---@nodiscard
function entity_list.local_controller() end
