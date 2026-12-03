-- The dodge's keys, every command (steer, on_createmove): walks the plan's path with your movement
-- keys, taps the dash, the parry (a Counterspell plan's, and a heavy melee's or guardian's by
-- itself) and the escape spell, holds your own spell keys back during a dodge, and with no plan
-- keeps your keys from walking you into an area.
--
-- Your hero only moves while a movement key is down (the analog values alone only steer), so the
-- keys are held for it: press holds for this tick, so it is called every tick, and every other
-- movement key is let go, yours included. A plan that can't escape sends nothing.

local U = require("utils.all")
local ui = require("menu.controls").ui

local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local camera_yaw = require("evade.hero").camera_yaw
local pinned = require("evade.hero").pinned
local IN = require("evade.keys").IN
local DASH_KEY = require("evade.keys").DASH_KEY
local MOVE_KEYS = require("evade.keys").MOVE_KEYS
local buttons = require("evade.keys").buttons
local key_names = require("evade.keys").key_names
local log_presses = require("evade.keys").log_presses
local note_command = require("evade.keys").note_command
local channeling = require("evade.casting").channeling
local casting = require("evade.casting").casting
local read_wind = require("evade.casting").read_wind
local winding = require("evade.casting").winding
local own_spells = require("evade.spellkeys").own_spells
local parry = require("evade.parry").parry
local parry_melee = require("evade.parry").parry_melee
local cast = require("evade.escape").cast
local guard = require("evade.guard").guard

local ARRIVE = 20 -- units from a path point that count as having reached it
local PARRY_ROOT = 0.42 -- no dash goes before this far into a parry (from its tap): it fails until then

local held = nil -- the direction keys the last command held for the dodge
local steer_logged_at = -math.huge -- when Debug Mode last logged the walk
local stun_told = false -- whether Debug Mode told of this stun yet

-- The speed your own cast holds you to, for the walk's timing (S.crawl): your run as update samples
-- it, 0.1 s apart, once a movement key has been down 0.25 s of it (so no sample has your standing
-- start in it); the faster of the last two, as a turn in the walk dips one.
-- shortcut: a wall you are held against reads as a crawl too
local function sample_crawl(cmd)
  local c = S.crawl
  if not c or abs(S.now - c.at) > 0.1 then
    c = {} -- a new cast
    S.crawl = c
  end

  c.at = S.now
  local moving = held or buttons(cmd) & MOVE_KEYS ~= 0
  c.since = moving and (c.since or S.now) or nil
  local motion, track = frame.motion, frame.track
  if c.since and S.now - c.since >= 0.25 and motion and track and c.rt ~= track.rt then
    local v = sqrt(motion.x ^ 2 + motion.y ^ 2)
    c.rt, c.v, c.last = track.rt, math.max(20, v, c.last or 0), v -- 20: never 0, walks are timed by it
  end
end

-- The keys that walk you to the plan's next path point, whatever way you are looking: forward along
-- the camera, left across it (+y is left of +x), snapped to the 8 key directions. Returns the keys,
-- the analog values as a keyboard sends them, and the camera yaw (degrees) with its source; nil
-- when there, or with no camera.
local function path_keys(cmd, p, o)
  local path = p.path
  while p.k < #path and (path[p.k].x - o.x) ^ 2 + (path[p.k].y - o.y) ^ 2 < ARRIVE * ARRIVE do
    p.k = p.k + 1
  end

  local n = path[p.k]
  local dx, dy = n.x - o.x, n.y - o.y
  local yaw, yaw_src = camera_yaw(cmd)
  if dx * dx + dy * dy < 1 or not yaw then
    return nil
  end

  local r = math.rad(yaw)
  local f = dx * math.cos(r) + dy * math.sin(r)
  local l = dy * math.cos(r) - dx * math.sin(r)
  local m = math.max(abs(f), abs(l))
  -- a key is held when its axis is within 22.5 deg of the way to go
  local function key(v)
    return v > 0.414 * m and 1 or v < -0.414 * m and -1 or 0
  end

  f, l = key(f), key(l)
  local keys = (f > 0 and IN.IN_FORWARD or f < 0 and IN.IN_BACK or 0)
    | (l > 0 and IN.IN_MOVELEFT or l < 0 and IN.IN_MOVERIGHT or 0)
  return keys, f, l, yaw, yaw_src
end

-- A dash plan's dash, tapped once along with the direction keys, which went down a command before
-- so it goes the way they point; the plan is kept until it is done. Not while a parry roots you,
-- nor into your cast (`casting`, or the game reading you busy within 2 s of your own spell key),
-- nor while you are rooted.
local function try_dash(cmd, p, o, keys, was_held, charging, acting)
  if was_held ~= keys then
    return
  end

  -- a heavy melee's parry sets no S.parry: timed from its tap the same. abs: curtime restarts on
  -- each map
  local rooted = S.parry and S.now - S.parry.from < PARRY_ROOT
    and S.now < S.parry.to + tuning.parry_lag
  if rooted or abs(S.now - frame.melee_tap) < PARRY_ROOT then
    return
  end

  local busy = charging or casting(cmd, p.dire) or acting
  if busy then
    if ui.sp_debug:Get() and not p.cast_told then
      U.log("dodge: dash not tapped, you are casting (%s)", busy)
    end

    p.cast_told = true
    return
  end

  if pinned(frame.mods) then
    return
  end

  cmd:tap(DASH_KEY)
  p.dashed, p.dashed_at, p.dash_until = true, S.now, S.now + p.dash.dur + tuning.react
  frame.last_dash = { x = o.x, y = o.y, to = p.dash, rt = S.rt, t = S.now }
  if ui.sp_debug:Get() then
    U.log("dodge: dash tapped, holding %s", key_names(keys))
  end
end

-- Stunned, nothing you press goes out: no parry, dash or spell is spent on it, and each is tried
-- once it lets go if still in time. True while stunned.
local function stunned()
  if pinned(frame.mods) ~= "stunned" then
    stun_told = false
    return false
  end

  held = nil
  if ui.sp_debug:Get() and not stun_told and (S.dodge or next(S.melee or {})) then
    U.log("dodge: you are stunned, knocked down or dragged: nothing pressed until it lets go")
  end

  stun_told = true
  return true
end

-- an escape spell plan: nothing is walked, your keys stay yours. Not pressed into your cast, as a
-- parry isn't; once pressed it is its own
local function steer_spell(cmd, p, dodging, charging)
  local busy = dodging and not p.cast_at and (charging or casting(cmd, p.dire))
  if busy and ui.sp_debug:Get() and not p.cast_told then
    U.log("dodge: %s not pressed, you are casting (%s)", p.spell.name, busy)
  end

  p.cast_told = p.cast_told or busy
  if dodging and not busy then
    cast(cmd, p)
  end
end

-- walks the path, one cell centre after another, and taps a dash plan's dash
local function steer_walk(cmd, p, was_held, charging, acting)
  local o = U.try(S.me, "get_origin")
  if not o then
    return
  end

  local keys, f, l, yaw, yaw_src = path_keys(cmd, p, o)
  if not keys then
    return
  end

  local yours = buttons(cmd) & MOVE_KEYS & ~keys
  if yours ~= 0 then
    cmd:release(yours)
  end

  cmd:press(keys)
  cmd.forwardmove, cmd.leftmove = f, l
  if p.mode == "dash" and not p.dashed then
    try_dash(cmd, p, o, keys, was_held, charging, acting)
  end

  held = keys

  -- Debug Mode, twice a second: what went out, and whether you are actually moving
  if ui.sp_debug:Get() and abs(S.now - steer_logged_at) > 0.5 then
    steer_logged_at = S.now
    local v = U.try(S.me, "get_velocity")
    U.log("dodge move: hold %s%s, fwd %d left %d, yaw %.0f from %s, speed %.0f u/s",
      key_names(keys),
      yours ~= 0 and (", let go of " .. key_names(yours)) or "", f, l, yaw, yaw_src,
      v and sqrt(v.x * v.x + v.y * v.y) or -1)
  end
end

-- The dodge's keys for this command.
local function steer(cmd)
  S.evade_cmd = nil
  frame.mods = S.me and U.try(S.me, "get_modifiers")
  note_command(cmd)
  log_presses(cmd)
  read_wind()

  -- a charge being let go for this dodge: the dash or escape spell waits until it is over
  local charging = own_spells(cmd, S.dodge)
  charging = charging and charging .. ", being let go"
  -- busy after a spell key of yours (the dash waits on it)
  local st = EModifierState
  local acting = abs(S.now - (S.spell_key_at or -math.huge)) < 2 and st
    and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_BUSY_WITH_ACTION) == true
    and "busy after your spell key"
  if acting or winding() or channeling() then
    sample_crawl(cmd)
  end

  if stunned() then
    return
  end

  local dodging = ui.sp_dodge:Get()
  if dodging then
    parry_melee(cmd)
  end

  local was_held = held
  held = nil -- the direction keys this command holds for the dodge, if it gets to hold any
  local p = S.dodge
  -- also while a spell cast at you waits for its parry
  if (not p or p.targeted) and dodging then
    guard(cmd)
  end

  if not p then
    return
  end

  if p.mode == "counterspell" and dodging then
    parry(cmd, p)
    if p.parried or not p.path then
      return -- else walk away until it is tapped (`lingers`)
    end
  end

  if p.mode == "spell" then
    return steer_spell(cmd, p, dodging, charging)
  end

  if p.path and p.mode ~= "none" and dodging then
    steer_walk(cmd, p, was_held, charging, acting)
  end
end

return {
  steer = steer,
}
