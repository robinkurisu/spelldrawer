---@meta
-- Generated file. Do not edit.

---A single historical pose snapshot of an entity, as returned by backtrack.records.
---@class BacktrackRecord
BacktrackRecord = {}

---Returns the server tick this record was captured at.
---@return integer # Tick number, 0 when the record holds no data.
---@nodiscard
function BacktrackRecord:tick() end

---Returns the entity's simulation time at the moment this record was captured.
---@return number # Simulation time in seconds, 0 when the record holds no data.
---@nodiscard
function BacktrackRecord:simtime() end

---Reports whether this record is still recent enough to be used against the local player right now.
---@return boolean # True when the record is still usable, false once it has aged out or when there is no local player pawn.
---@nodiscard
function BacktrackRecord:is_valid() end

---Returns the entity's velocity at the moment this record was captured.
---@return Vector # Velocity in units per second, zero when the record holds no data.
---@nodiscard
function BacktrackRecord:velocity() end

---Returns the entity's world position at the moment this record was captured.
---@return Vector # World position, zero when the record holds no data.
---@nodiscard
function BacktrackRecord:abs_origin() end

---Returns the world position of one of the entity's hitboxes at the moment this record was captured.
---@param index integer Hitbox index, as used by the entity's other hitbox lookups.
---@return Vector # World position of the hitbox, zero when the record holds no data or index is out of range.
---@nodiscard
function BacktrackRecord:hitbox_pos(index) end

backtrack = {}

---Returns the recorded pose history for an entity.
---@see BacktrackRecord
---@param entity entity Entity to look up.
---@return BacktrackRecord[] # History for the entity, ordered oldest to newest. Empty when the entity is invalid or has no recorded history.
---@nodiscard
function backtrack.records(entity) end
