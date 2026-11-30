-- World-space drawing of the detected spells: each group in S.list drawn by its spell's `motion`,
-- its danger area handed to Evade (S.zones) as it is drawn, so a drawing hidden by the Draw
-- switches is still dodged.
--
-- Names in backticks (`motion`, `contact`, ...) are fields of a spell entry in
-- spelldrawer_spells.lua.
--
-- draw/
--   handlers.lua  this file: what spelldrawer.lua calls
--   line.lua      "line": a shot's or dash's lane as a box, and an aura dash's lane on the floor
--   arc.lua       "arc": a lob's or leap's path and where it comes down
--   aura.lua      "aura": the ring on a hero
--   cone.lua      "cone": the fan in front of a hero
--   wall.lua      "wall": Grasping Hands' walls
--   target.lua    "target": the line from the caster to you and the ring on you
--   marker.lua    the landing marker, and a shockwave rolling out from it
--   dodge.lua     Evade Path: the dodge's plan, drawn
--   shapes.lua    drawing tools: points on screen, lines, rings, fans, text
--   common.lua    the spell being drawn, the Draw switches, and the danger areas for Evade

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle
local fmt = U.fmt

local state = require("draw.common").state
local on_me = require("draw.common").on_me
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local world_cross = require("draw.shapes").world_cross
local world_pin = require("draw.shapes").world_pin
local text = require("draw.shapes").text
local draw_wave = require("draw.marker").draw_wave
local draw_line = require("draw.line").draw_line
local draw_arc = require("draw.arc").draw_arc
local draw_aura = require("draw.aura").draw_aura
local draw_cone = require("draw.cone").draw_cone
local draw_wall = require("draw.wall").draw_wall
local draw_target = require("draw.target").draw_target
local draw_dodge = require("draw.dodge").draw_dodge

local COLOR = Color(255, 255, 255) -- every enemy spell
local DRAWERS = { -- each `motion` and its drawer; any other is drawn as an "arc"
  line = draw_line,
  aura = draw_aura,
  cone = draw_cone,
  wall = draw_wall,
  target = draw_target,
}

local err_at = -math.huge -- when report last logged a failure

-- Drawing runs every frame: log a failure at most once a second. Debug Mode or not: the dodge
-- plans on the areas drawn here, so a failure is a spell not dodged.
local function report(ok, err)
  if ok or S.rt - err_at < 1 then
    return
  end

  err_at = S.rt
  U.log("draw error: %s", err)
end

-- draws a group by its spell's `motion`
local function draw_motion(rec, owner, spell, color)
  state.drawing = spell
  local draw = DRAWERS[spell.motion] or draw_arc
  return draw(rec, owner, spell, color)
end

-- A thrown projectile (not a hero) that has gone: it has landed and gone off. Its group is still
-- kept for CLEAR_DELAY, which drew a landing past its blast.
local function projectile_gone(rec)
  if rec.mod then
    return false
  end

  if rec.landing_ent then
    return not valid(rec.landing_ent)
  end

  -- a projectile's own particle, else a ground tell with nothing flying (Disengaging Sigil): gone
  -- with its particle, not when its kept event and group expire
  local idx = rec.landing_ev or rec.warning_ev
  if not idx then
    return false
  end

  local ev = S.events[idx]
  -- or its index taken over by another spell's particle
  return not ev or ev.dead ~= nil or ev.spell ~= rec.spell
end

-- Whether Visible Only or Dodge Arc hides the cast: a caster you can't see, or one behind or beside
-- you past that angle of where you look. Once it has been in sight, or in view, it stays shown: a
-- jar thrown in view still lands after he steps behind cover, and a dodge under way isn't dropped
-- as you turn. A mark you wear (`worn`) is on you wherever its caster is, so neither applies.
local function filtered(rec, owner, spell, worn)
  if worn then
    return false
  end

  -- a carried ring (`carried`) is seen where its carrier is
  local seen_by = spell.carried and valid(rec.caster) and rec.caster or owner
  if ui.sp_fog and ui.sp_fog:Get() then
    rec.in_sight = rec.in_sight or U.in_sight(seen_by, ui.sp_debug:Get())
    if not rec.in_sight then
      return true
    end
  elseif ui.sp_debug:Get() then
    U.in_sight(owner, true) -- off, the three are still logged, to see what they say
  end

  local fov = ui.sp_fov and ui.sp_fov:Get()
  if fov and fov < 360 then
    rec.in_view = rec.in_view or U.in_view(seen_by, fov)
    if not rec.in_view then
      return true
    end
  end

  return false
end

-- where a group is: its entity, its warning, its first control point, or its landing (a bullet
-- shot has no entity or particles, only its lane)
local function group_origin(rec)
  local e = rec.ent or rec.caster
  local o = valid(e) and try(e, "get_origin") or nil
  if not o then
    o = rec.warning
  end

  if not o then
    local first = rec.particles and rec.particles[1]
    local cp = first and first.control_points and first.control_points[1]
    o = cp and cp.origin
  end

  return o or rec.land
end

-- the distance from `me` to segment a-b
local function seg_dist(me, a, b)
  local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
  local dx, dy, dz = me.x - a.x, me.y - a.y, me.z - a.z
  local along = (dx * ex + dy * ey + dz * ez) / math.max(1, ex * ex + ey * ey + ez * ez)
  local t = math.max(0, math.min(1, along))
  return math.sqrt((dx - ex * t) ^ 2 + (dy - ey * t) ^ 2 + (dz - ez * t) ^ 2)
end

-- Whether all of a group is beyond Max Distance (`md`, meters) of you at `me`: its caster or
-- projectile, where it lands, and anywhere along its lane or arc.
-- shortcut: an area's radius isn't counted, so one centred just past Max Distance that reaches you
-- is dropped; add the spell's radius if low settings miss big areas
local function too_far(rec, o, me, md)
  local d = math.huge
  for _, p in pairs({ o, rec.land, rec.warning, rec.aim_spot }) do
    d = math.min(d, seg_dist(me, p, p))
  end

  local path = rec.path or {}
  for i = 2, #path do
    d = math.min(d, seg_dist(me, path[i - 1], path[i]))
  end

  return d / CFG.UNITS_PER_M > md
end

-- one particle's control points as crosses, counting on from `count` up to CFG.MAX_CP; its name at
-- its first when `name_it`. Returns the new count, and whether it was named
local function draw_cps(p, size, color, count, name_it)
  local named = false
  for _, cp in ipairs(p.control_points or {}) do
    if count >= CFG.MAX_CP then
      break
    end

    count = count + 1
    world_cross(cp.origin, size, rgba(color, 210), 1)
    if name_it and not named then
      named = true
      local sp = project(cp.origin)
      if sp then
        text(Vec2(sp.x + 6, sp.y - 6), U.short_name(p.name), color)
      end
    end
  end

  return count, named
end

-- Draw Points: a cross at each of the group's particle control points, the first three particles
-- named when Labels is on
local function draw_points(rec, color)
  local size = (ui.sp_size:Get() or CFG.DEFAULTS.sp_size) + 2
  local count, labels = 0, 0
  for _, p in ipairs(rec.particles or {}) do
    if count >= CFG.MAX_CP then
      break
    end

    local named
    count, named = draw_cps(p, size, color, count, ui.sp_labels:Get() and labels < 3)
    if named then
      labels = labels + 1
    end
  end
end

-- Draws one group, every frame: its spell by its `motion`, a pin and label on it, and its
-- particles' points; or nothing when it is yours or an ally's, or the filters hide it.
local function draw_entity(rec, lp)
  local owner, spell = rec.owner, rec.spell
  if not valid(owner) or not spell then
    return
  end

  if spell.motion == "arc" and projectile_gone(rec) then
    -- its tell is gone; its shockwave may still be rolling out (only ever set for an enemy's)
    if rec.wave then
      report(pcall(draw_wave, rec, owner, spell, COLOR))
    end

    return
  end

  -- enemy spells only, Debug Mode too: allies are still detected, so their casts aren't pinned on
  -- a nearby enemy, but never drawn
  if handle(owner) == handle(lp) or HERO_LIB.is_same_team(lp, owner) == true then
    return
  end

  -- a mark you wear (`mark_modifier`: Hotel Guest, Static Charge, Death Slam, ...) is on you
  -- wherever its caster is: past Max Distance or behind a wall, it still hits
  local worn = spell.mark_modifier and (rec.at_me or on_me(spell.mark_modifier))
  if filtered(rec, owner, spell, worn) then
    return
  end

  -- once an owner's shots of a line spell arrive as bullets, only those exact shots are drawn, not
  -- the particle-tracked copy of the same projectile, nor its tracer on a hero it caught. A wind-up
  -- (`mod`) has no shot yet, so it still draws
  local bullets = spell.bullet_owners
    and (spell.bullet_owners[handle(owner)] or next(spell.bullet_owners) and rec.caster)
  if bullets and not rec.shot and not rec.mod then
    return
  end

  local o = group_origin(rec)
  if not o then
    return
  end

  local md = ui.sp_dist:Get() or 0
  local me = md > 0 and not worn and S.me and try(S.me, "get_origin")
  if me and too_far(rec, o, me, md) then
    return
  end

  if spell.motion then
    report(pcall(draw_motion, rec, owner, spell, COLOR))
  end

  if ui.sp_boxes:Get() then
    world_pin(o, COLOR)
  end

  if ui.sp_labels:Get() then
    local base = project(o)
    if base then
      text(Vec2(base.x + 8, base.y - 10), fmt("%s %.1fs", spell.name, S.now - rec.first), COLOR)
    end
  end

  if ui.sp_points:Get() then
    draw_points(rec, COLOR)
  end
end

-- Spell Simulator: a simulated spell, drawn by the same code as a real one (so it is a danger zone
-- like one), with a pin where its caster stands; always shown, whatever the Draw switches say.
local function draw_sim(rec)
  state.sim = true
  local ok, err = pcall(draw_motion, rec, nil, rec.spell, COLOR)
  state.sim = false -- even on an error, or real spells would next draw past the switches
  if not ok then
    error(err, 0)
  end

  world_pin(rec.from, COLOR)
end

return {
  report = report,
  draw_entity = draw_entity,
  draw_sim = draw_sim,
  draw_dodge = draw_dodge,
}
