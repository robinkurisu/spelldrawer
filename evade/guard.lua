-- The guard (Evade, while you stand clear): your own movement keys may not walk you into an area
-- that is still to hit, or the dodge walks you out and your keys walk you straight back in. Keys
-- that lead in within GUARD_LOOK of walking are let go; of a diagonal, the half that stays out is
-- kept, so you slide along the edge; any other way is yours.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local WALK_SPEED = require("evade.common").WALK_SPEED
local frame = require("evade.common").frame
local threatened = require("evade.zones").threatened
local camera_yaw = require("evade.hero").camera_yaw
local speed_stat = require("evade.hero").speed_stat
local IN = require("evade.keys").IN
local MOVE_KEYS = require("evade.keys").MOVE_KEYS
local buttons = require("evade.keys").buttons
local key_names = require("evade.keys").key_names
local axes = require("evade.keys").axes

local GUARD_LOOK = 0.15 -- seconds of walking ahead the guard checks: about how far you take to stop

local guard_logged_at = -math.huge -- when Debug Mode last logged the guard

-- Whether walking on `keys` (relative to the camera at `yaw`, radians; +y left of +x) leads from
-- `o` into an area within GUARD_LOOK, `ahead` units of walking, carried on by your run.
local function walks_into(o, yaw, run, ahead, keys)
  local f, l = axes(keys)
  if f == 0 and l == 0 then
    return false
  end

  local n = ahead / sqrt(f * f + l * l)
  local dx = (f * math.cos(yaw) - l * math.sin(yaw)) * n + run.x * GUARD_LOOK
  local dy = (f * math.sin(yaw) + l * math.cos(yaw)) * n + run.y * GUARD_LOOK
  return threatened(o.x + dx, o.y + dy, o.z)
end

-- Keeps your own movement keys from walking you into an area, while you stand clear of them all
-- (inside one already, your keys are your way out).
local function guard(cmd)
  local down = buttons(cmd) & MOVE_KEYS
  local o = down ~= 0 and U.try(S.me, "get_origin")
  local yaw = o and camera_yaw(cmd)
  if not yaw or threatened(o.x, o.y, o.z) then
    return
  end

  yaw = math.rad(yaw)
  -- your run carries you on GUARD_LOOK whatever keys you let go, and runs past EMaxMoveSpeed
  local run = frame.motion or { x = 0, y = 0 }
  local ahead = math.max(speed_stat("EMaxMoveSpeed", WALK_SPEED),
    sqrt(run.x * run.x + run.y * run.y)) * GUARD_LOOK
  if not walks_into(o, yaw, run, ahead, down) then
    return
  end

  local fb, lr = down & (IN.IN_FORWARD | IN.IN_BACK), down & (IN.IN_MOVELEFT | IN.IN_MOVERIGHT)
  local keep = 0
  if fb ~= 0 and lr ~= 0 then
    if not walks_into(o, yaw, run, ahead, fb) then
      keep = fb
    elseif not walks_into(o, yaw, run, ahead, lr) then
      keep = lr
    end
  end

  cmd:release(down & ~keep)
  cmd.forwardmove, cmd.leftmove = axes(keep)

  if debugging() and abs(S.now - guard_logged_at) > 0.5 then
    guard_logged_at = S.now
    U.log("dodge guard: let go of %s (it walks you into an area)%s", key_names(down & ~keep),
      keep ~= 0 and (", kept " .. key_names(keep)) or "")
  end
end

return {
  guard = guard,
}
