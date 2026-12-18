-- Spells fired as bullets: the game gives the exact start and direction as one fires, so
-- its lane is laid at once and needs no tracking.

local U = require("utils.all")
local SPELLS = require("spells.all")
local P = require("detect.predict")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local valid = U.valid
local handle = U.handle
local log = U.log
local M = CFG.UNITS_PER_M
local dist = P.dist

local enabled = require("detect.common").enabled
local debugging = require("detect.common").debugging
local resolve_owner = require("detect.caster").resolve_owner
local add_shot = require("detect.groups").add_shot

local BULLET_LAG = 0.04 -- s: a bullet event comes this long after it left
local SINGLE_YAW = { 0 }

local bullet_matches = {} -- weapon name -> the entries its bullets can be, worked out once

-- the entries a weapon's bullets can be, in registry order
local function bullet_candidates(weapon)
  if bullet_matches[weapon] then
    return bullet_matches[weapon]
  end

  local list = {}
  local wname = weapon:lower()
  for _, s in ipairs(SPELLS) do
    local key = s.bullet or s.ability
    local fired = s.motion == "line" or s.motion == "arc" and s.speed
    if fired and key and wname:find(key:lower(), 1, true) then
      table.insert(list, s)
    end
  end

  bullet_matches[weapon] = list
  return list
end

-- the enabled entry a weapon's bullets are, if any
local function bullet_spell(weapon)
  for _, s in ipairs(bullet_candidates(weapon)) do
    if enabled(s) then
      return s
    end
  end

  return nil
end

-- a lob fired as a bullet (Jar of the Dead): its arc at `speed` along its direction
local function fire_lob(d, spell, owner)
  local o, dir = d.start_pos, d.direction
  local v = Vector(dir.x * spell.speed, dir.y * spell.speed, dir.z * spell.speed)
  local land, path = P.predict_arc(o, v, spell, owner)
  if not land or not path then
    return
  end

  local flight = (#path - 1) * CFG.ARC_DT
  if S.last_shot then
    S.last_shot.land = land
    S.last_shot.lands_at = S.now + flight
    S.last_shot.path = path
  end

  -- `stays`: a field it leaves where it lands
  add_shot(spell, owner, land, path, S.now + flight + (spell.stays or 0), S.now + flight)

  if debugging() then
    log("bullet %s -> %s: lands %.1f m off in %.2f s", d.weapon_name, spell.name,
      dist(land, o, true) / M, flight)
  end
end

-- whether `owner` already fired a volley of `spell` in the last 0.1 s
local function volley_laid(spell, owner)
  local h = handle(owner)
  for _, g in pairs(S.groups) do
    if g.shot and g.spell == spell and S.now - g.first < 0.1 and handle(g.owner) == h then
      return true
    end
  end

  return false
end

-- lays a bullet's lane `yaw` degrees off its direction; returns its end
local function fire_lane(d, spell, owner, range, yaw)
  local o, dir = d.start_pos, d.direction
  local c, s = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
  local dx, dy = dir.x * c - dir.y * s, dir.x * s + dir.y * c
  local v = Vector(dx * 1000, dy * 1000, dir.z * 1000)

  -- the shooter is ignored, or the trace stops on his own hitbox at the muzzle
  local land, path = P.predict_line(o, v, owner, o, range)
  if land then
    local flight = spell.speed and dist(land, o) / spell.speed or 0
    add_shot(spell, owner, land, path, S.now + flight, nil, S.rt - BULLET_LAG)
  end

  return land
end

-- A spell fired as a bullet: the game gives its exact start and direction as it fires, so its
-- lane is known before it flies and needs no tracking.
local function track_bullet(d)
  if not d or type(d.weapon_name) ~= "string" or not d.start_pos or not d.direction then
    return
  end

  local spell = bullet_spell(d.weapon_name)
  if not spell then
    if debugging() then
      debug_log.unmatched_bullet(d)
    end

    return
  end

  local owner = resolve_owner(d.shooter) or d.shooter
  if not valid(owner) then
    return
  end

  if debugging() then
    S.last_shot = { spell = spell, from = d.start_pos, t = S.now }
  end

  if spell.motion == "arc" then
    fire_lob(d, spell, owner)
    return
  end

  local range = U.line_range(owner, spell)

  -- `scatter` (Crow Familiar): every bullet of a volley comes with the bare aim, so the first
  -- lays a lane per offset and the rest add nothing
  local yaws = SINGLE_YAW
  if spell.scatter then
    if volley_laid(spell, owner) then
      return
    end

    yaws = spell.scatter
  end

  local land
  for _, yaw in ipairs(yaws) do
    local l = fire_lane(d, spell, owner, range, yaw)
    if l and (yaw == 0 or not land) then
      land = l
    end
  end

  if land and debugging() then
    debug_log.bullet(d, spell, owner, d.start_pos, land)
  end
end

return {
  track_bullet = track_bullet,
}
