---@meta
-- Generated file. Do not edit.

---Requests aim control for this command and returns the request status.
---DEFAULT or SILENT combined with MAGIC_BULLETS can steer toward a usable shot even when the target is not directly visible. Supply aim_pos without aim_angle or custom angle overrides to enable this behavior. A usable shot is not guaranteed for every obstacle; BLOCKED means no usable pose was found. AIMING means steering is in progress, not that firing is ready. mb_only replaces PSILENT with MAGIC_BULLETS but preserves DEFAULT or SILENT. Explicit angles and angle overrides remain authoritative. Supply ability_ent for ability casts, including casts confirmed with primary attack. A non-ability value or an ability that no longer exists returns INVALID; neither falls back to primary-weapon aiming.
---Context: The on_createmove callback.
---@param options aim_options
---@return aim.status # Status of the aim request.
function CUserCmd:aim(options) end

---Predicts the third-person camera pose that faces a world position.
---Context: The on_createmove callback.
---@param aim_pos Vector
---@return aim_camera_solution? # Nil when no valid pose can be solved.
function CUserCmd:predict_aim_camera(aim_pos) end

---Predicts a Magic Bullets command origin for a world position.
---Context: The on_createmove callback.
---@param aim_pos Vector
---@return Vector? # Origin in world units, nil when unavailable.
function CUserCmd:predict_magic_bullets_origin(aim_pos) end

---Sets the reference yaw for movement correction.
---Context: The on_createmove callback.
---@param yaw number
function CUserCmd:mark_aim_movement_frame(yaw) end

---Returns whether the last evaluated aim command was on target.
---Context: The on_createmove callback.
---@return boolean
function CUserCmd:is_on_target() end

---A single tick's movement, aim, and button input, passed to createmove callbacks.
---@see CUserCmd.is_on_target
---@class CUserCmd
---@field command_number integer Unique command sequence.
---@field legacy_command_number integer Legacy counter; use command_number for identification.
---@field client_tick integer Client tick this command was built for.
---@field viewangles Angle View angle for this tick.
---@field forwardmove number Forward movement input for this tick.
---@field leftmove number Leftward movement input for this tick.
---@field upmove number Movement input along the up axis for this tick.
---@field impulse integer Impulse command, 0 when none.
---@field weaponselect integer Weapon selection, 0 when no switch is requested.
---@field random_seed integer Shared random seed for this tick.
---@field mousedx integer Horizontal mouse delta for this tick.
---@field mousedy integer Vertical mouse delta for this tick.
---@field pawn_entity_handle integer Handle of the controlled pawn.
---@field consumed_server_angle_changes integer Number of applied server angle corrections.
---@field cmd_flags integer Bit flags carried with this command.
---@field vec_camera_position Vector Camera position for this tick.
---@field ang_camera_angles Angle View angle for this tick.
---@field execute_ability_indices integer Ability selection for this tick, 0 when none.
---@field in_shop boolean Whether the shop is open this tick.
---@field camera_roaming_speed number Roaming camera speed for this tick.
---@field using_free_cursor boolean Whether free-look cursor mode is active.
---@field enemy_hero_aimed_at integer Targeted enemy hero index, -1 when none.
---@field orig_vec_camera_position Vector Camera position before script changes.
---@field orig_ang_camera_angles Angle View angle before script changes.
CUserCmd = {}

---Returns ground-jump state for this command; all results are nil when unavailable.
---Context: callback.on_pre_createmove, callback.on_createmove, or callback.on_post_createmove.
---@return boolean? # Whether the local pawn is grounded.
---@return boolean? # Whether a ground jump is available.
---@return integer? # Command number associated with the source state.
---@return integer? # Tick associated with the readiness result.
---@nodiscard
function CUserCmd:get_ground_jump_state() end

---Returns dash-jump availability for this command; all results are nil when unavailable.
---Context: callback.on_pre_createmove, callback.on_createmove, or callback.on_post_createmove.
---@return boolean? # Whether a dash jump is available.
---@return integer? # Command number associated with the source state.
---@return integer? # Tick associated with the readiness result.
---@nodiscard
function CUserCmd:get_dash_jump_state() end

---Returns the combined button mask for this tick.
---@return integer|InputBitMask_t # Combined button mask.
---@nodiscard
function CUserCmd:get_buttons_mask() end

---Returns the button mask that finishes this tick down.
---@return integer|InputBitMask_t # Down button mask.
---@nodiscard
function CUserCmd:get_buttons_down_mask() end

---Adds buttons to the down mask for this tick.
---@param mask integer|InputBitMask_t Button bits to add.
function CUserCmd:add_buttons_down(mask) end

---Returns the mask of buttons whose down state changed this tick.
---@return integer|InputBitMask_t # Changed button mask.
---@nodiscard
function CUserCmd:get_buttons_changed_mask() end

---Adds buttons to the changed mask for this tick.
---@param mask integer|InputBitMask_t Button bits to add.
function CUserCmd:add_buttons_changed(mask) end

---Returns the wheel button mask for this tick.
---@return integer|InputBitMask_t # Wheel button mask.
---@nodiscard
function CUserCmd:get_buttons_wheel_mask() end

---Adds buttons to the wheel mask for this tick.
---@param mask integer|InputBitMask_t Button bits to add.
function CUserCmd:add_buttons_wheel(mask) end

---Clears mask from the changed button mask for this tick.
---@param mask integer|InputBitMask_t InputBitMask_t bit (e.g. InputBitMask_t.IN_ATTACK)
function CUserCmd:clear_buttons_changed_mask(mask) end

---Clears mask from the wheel button mask for this tick.
---@param mask integer|InputBitMask_t InputBitMask_t bit (e.g. InputBitMask_t.IN_ATTACK)
function CUserCmd:clear_buttons_wheel_mask(mask) end

---Clears mask from both the down and changed button masks.
---@param mask integer|InputBitMask_t InputBitMask_t bit (e.g. InputBitMask_t.IN_ATTACK)
function CUserCmd:clear_button_down_state(mask) end

---Clears mask from the down, changed, and wheel button masks.
---@param mask integer|InputBitMask_t InputBitMask_t bit (e.g. InputBitMask_t.IN_ATTACK)
function CUserCmd:clear_button_all_states(mask) end

---Holds the selected buttons for this tick; call each tick to keep holding.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons to hold down.
function CUserCmd:press(mask) end

---Keeps already-held buttons down without starting a new press.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons whose hold should be maintained.
function CUserCmd:maintain_hold(mask) end

---Sends a button pulse for this command.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons to pulse.
function CUserCmd:pulse(mask) end

---Releases the selected buttons.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons to release.
function CUserCmd:release(mask) end

---Requests a fresh press of the selected buttons, even if already held.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons to press.
function CUserCmd:fresh_press(mask) end

---Holds the selected buttons for two commands, then releases them automatically. Already-held buttons are released before the tap starts. One call is sufficient. Continuous calls coalesce into one tap; stop calling for at least one command to allow another tap after the current one finishes.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Buttons to tap.
function CUserCmd:tap(mask) end

---Returns whether the selected button was held on the previous command.
---Context: callback.on_createmove handlers.
---@param mask integer|InputBitMask_t Button to query.
---@return boolean # True when the button was down on the previous command.
function CUserCmd:was_button_down(mask) end

---Returns the combined button mask before script changes.
---@return integer|InputBitMask_t # Original combined button mask.
---@nodiscard
function CUserCmd:get_orig_buttons_mask() end

---Returns the down button mask before script changes.
---@return integer|InputBitMask_t # Original down button mask.
---@nodiscard
function CUserCmd:get_orig_buttons_down_mask() end

---Returns the changed button mask before script changes.
---@return integer|InputBitMask_t # Original changed button mask.
---@nodiscard
function CUserCmd:get_orig_buttons_changed_mask() end

---Returns the wheel button mask before script changes.
---@return integer|InputBitMask_t # Original wheel button mask.
---@nodiscard
function CUserCmd:get_orig_buttons_wheel_mask() end
