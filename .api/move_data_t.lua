---@meta
-- Generated file. Do not edit.

---Per-tick movement state passed to the callback given to player_pawn:simulate_movement.
---Context: Inside the callback passed to player_pawn:simulate_movement.
---@class move_data_t
---@field tickcount integer Tick number this movement data corresponds to.
move_data_t = {}

---Returns the origin used by this movement data.
---@return Vector # Origin in world units.
function move_data_t:get_origin() end

---Returns the velocity used by this movement data.
---@return Vector # Velocity in world units per second.
function move_data_t:get_velocity() end
