---@meta
-- Generated file. Do not edit.

aim = {}

---Aim delivery flags. One angle mode and one origin mode may be combined.
---@enum aim.type
aim.type = {
    NONE = 0,
    DEFAULT = 1,
    SILENT = 2,
    PSILENT = 4,
    MAGIC_BULLETS = 8,
}

---Result of a script aim request.
---@enum aim.status
aim.status = {
    INVALID = 0,
    PENDING = 1,
    AIMING = 2,
    READY = 3,
    BUSY = 4,
    BLOCKED = 5,
}

---@class aim_options
---@field aim_pos Vector? World-space target position.
---@field trace_pos Vector? Visibility-check endpoint; defaults to aim_pos.
---@field aim_angle Angle? Explicit target angle.
---@field smooth number? Smoothing amount; defaults to 0.
---@field allowed_min_fov number? Ready threshold in degrees; defaults to 1.
---@field trace_radius number? Half-extent of the swept collision hull in world units; defaults to 0.
---@field target_ent entity? Expected target entity for visibility checks.
---@field ability_ent ability? Ability being aimed; omit or use nil for ordinary primary-weapon fire.
---@field aim_type aim.type Delivery flags.
---@field custom_ang_pitch number? Pitch override.
---@field custom_ang_yaw number? Yaw override.
---@field mb_only boolean? Require Magic Bullets delivery, preserving DEFAULT or SILENT steering.
---@field mb_foot Vector? Optional origin hint for DEFAULT or SILENT combined with MAGIC_BULLETS.
---@field on_aimed_callback function? Called synchronously only for READY.
---@field on_process_callback function? Called synchronously for PENDING, AIMING, BUSY, or BLOCKED.

---A predicted third-person camera pose.
---@class aim_camera_solution
---@field launch Vector Launch position in world units.
---@field angle Angle Camera angle that faces the target.
---@field pivot Vector Camera orbit pivot.
---@field cam_pos Vector Predicted camera position.
