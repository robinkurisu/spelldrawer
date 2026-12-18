-- "cone" spells: a fan on the ground in front of the hero, turning with his aim while he winds up,
-- with a wave rolling out to its reach as it hits.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid

local PULSE_PERIOD = require("draw.common").PULSE_PERIOD
local areas = require("draw.common").areas
local zone = require("draw.common").zone
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local ground_point = require("draw.shapes").ground_point
local arc_pts = require("draw.shapes").arc_pts
local stroke = require("draw.shapes").stroke
local text = require("draw.shapes").text
local bands = require("draw.shapes").bands
local ground_fan = require("draw.shapes").ground_fan

local CONE_STEPS = 24 -- segments along a fan's edge

local cone_logged_at = -math.huge -- when Debug Mode last logged a cone

-- How long the fan has been up, when it hits, and whether a clip started it; nil when there is none
-- to draw. It runs while its trigger (swing particle, modifier or cast delay) is still being seen,
-- or from his clip (`charge_anim`) until it hits, and `cone_time` ends it as the spell goes off.
local function cone_timing(rec, spell)
  local charged = rec.charge_until and S.now < rec.charge_until
  -- a charge over is the cone over: read as a new swing past its end, it drew a second time
  if not charged and rec.charge_at then
    return nil
  end

  if not charged and S.now - (rec.cone_seen or rec.mod_at or -math.huge) > CFG.SCAN_EVERY * 1.5 then
    return nil
  end

  local since = S.now - (charged and rec.charge_at or rec.cone_at or rec.mod_at or -math.huge)
  local hit = charged and rec.hit_in or spell.cone_time
  if hit and since > hit then
    return nil
  end

  return since, hit, charged
end

-- Debug Mode: what aims the cone and how far it reaches ("default": the caster's ability didn't
-- read, so no upgrade is in the reach); once a second at most
local function log_cone(spell, owner, src, r)
  cone_logged_at = S.now
  U.log("%s cone aimed by %s, %.1f m (%s)", spell.name, src, r / CFG.UNITS_PER_M,
    U.ability_number(owner, spell, spell.range_prop) and "read" or "default")
end

-- the fan: filled, its two sides, and a wave rolling out to its reach, at its end as it hits when
-- that is known (it leaves him `sweep_from` s in); a timed fan fills up behind its wave
local function draw_cone_fan(o, feet, r, back, yaw, half, since, hit, spell, color)
  ground_fan(o, r, yaw - half, yaw + half, CONE_STEPS, color, 30, back)

  -- its two sides, in pieces, so they show with the caster off screen too
  for _, a in ipairs({ yaw - half, yaw + half }) do
    local side = {}
    local n = bands(r - back)
    for k = 0, n do
      side[k + 1] = ground_point(o, back + (r - back) * k / n, a) or false
    end

    stroke(side, rgba(color, 220), 2)
  end

  local p = (S.rt / PULSE_PERIOD) % 1
  local lead = spell.sweep_from or 0
  local timed = hit and hit > lead
  if timed then
    p = math.max(0, math.min(1, (since - lead) / (hit - lead)))
  end

  if timed and p > 0 then
    ground_fan(o, back + (r - back) * p, yaw - half, yaw + half, CONE_STEPS, color, 70, back)
  else
    local wave = arc_pts(o, back + (r - back) * p, yaw - half, yaw + half, CONE_STEPS)
    stroke(wave, rgba(color, timed and 230 or 210 * (1 - p)), 2)
  end

  if ui.sp_labels:Get() then
    local c = project(feet)
    if c then
      text(Vec2(c.x + 8, c.y - 8), spell.name, color)
    end
  end
end

-- "cone" spells: the fan in front of the hero, and its danger area.
local function draw_cone(rec, owner, spell, color)
  local since, hit, charged = cone_timing(rec, spell)
  if not since then
    return
  end

  -- a dive's fan (Ground Strike) lies where he will land, facing his aim, as detect last read them
  local hero = rec.caster
  local dive = charged and rec.dive
  local o = dive and dive.o or valid(hero) and try(hero, "get_origin")
  if not o then
    return
  end

  local f, src
  if dive then
    f, src = Vector(math.cos(dive.yaw), math.sin(dive.yaw), 0), "his aim through the dive"
  else
    f, src = U.aim_dir(hero)
  end

  if not f then
    return
  end

  local r = U.ability_value(owner, spell, spell.range_prop, spell.range or CFG.CONE_RANGE)
  -- abs: curtime restarts on each map
  if debugging() and math.abs(S.now - cone_logged_at) > 1 then
    log_cone(spell, owner, src, r)
  end

  o = Vector(o.x, o.y, o.z + 4) -- just above the floor, so it doesn't flicker into it
  local half = math.rad((U.ability_number(owner, spell, spell.angle_prop) or spell.angle
    or CFG.CONE_ANGLE) / 2)
  local yaw = math.atan(f.y, f.x) -- flat: a ground fan turns with his aim but doesn't tilt
  -- a wave already `base` m wide a side at him (Sand Blast): a fan whose point lies `back` behind
  -- him, cut off at him
  local back = spell.base and spell.base * CFG.UNITS_PER_M / math.tan(half) or 0
  local feet = o
  o = Vector(o.x - math.cos(yaw) * back, o.y - math.sin(yaw) * back, o.z)
  r = r + back
  zone({
    kind = "cone",
    x = o.x, y = o.y, z = o.z,
    r = r,
    yaw = yaw,
    half = half,
    near = back > 0 and back or nil,
    at = hit and S.now - since + hit,
  })

  if not areas() then
    return -- hidden, but Evade still dodges it
  end

  draw_cone_fan(o, feet, r, back, yaw, half, since, hit, spell, color)
end

return {
  draw_cone = draw_cone,
}
