-- "aura" spells: a self buff, drawn as a pulsing double ring round the hero while its modifier is
-- on; for a dash (`dash_range`), with the rest of its lane on the floor.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle

local PULSE_PERIOD = require("draw.common").PULSE_PERIOD
local areas = require("draw.common").areas
local zone = require("draw.common").zone
local duration = require("draw.common").duration
local on_me = require("draw.common").on_me
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local ring_pts = require("draw.shapes").ring_pts
local world_ring = require("draw.shapes").world_ring
local text = require("draw.shapes").text
local fan = require("draw.shapes").fan
local draw_dash_lane = require("draw.line").draw_dash_lane

-- whether an aura is over: its modifier unseen for 2 scans (more than SCAN_EVERY * 1.5, so it can't
-- clip TAIL_GRACE: a sighting is up to a scan stale), or, for a dash (`dash_speed`), its flight by
-- vdata done
local function aura_over(rec, owner, spell)
  if S.now - (rec.mod_at or -math.huge) > CFG.SCAN_EVERY * 2 then
    return true
  end

  if not spell.dash_speed then
    return false
  end

  local range = U.ability_value(owner, spell, spell.dash_range_prop, spell.dash_range)
  local over = math.max(rec.mod_at, rec.first + (spell.windup or 0) + range / spell.dash_speed)
  return S.now > over + CFG.TAIL_GRACE
end

-- When the aura goes off, and whether it is still there after (`lingers`). false when there is
-- nothing to draw now: a delayed effect between its ends, or a blast that has gone off.
local function aura_fires(rec, owner, spell)
  local fires
  if spell.show_first or spell.show_last then
    -- a delayed effect: only its ends, counted from when the modifier was first seen
    local dur = duration(owner, spell) or math.huge
    local elapsed = S.now - rec.first
    -- >=: with no first window, the frame it is first seen is not one either
    if elapsed >= (spell.show_first or 0) and elapsed < dur - (spell.show_last or 0) then
      return false
    end

    fires = elapsed < (spell.show_first or 0) and S.now or rec.first + dur
    -- still on him once it has gone off (Burrow's spin): a danger with no hit time; a blast
    -- (`lingers` false: Sticky Bomb) is over
    if elapsed > dur + CFG.TAIL_GRACE then
      if spell.lingers == false then
        return false
      end

      fires = nil
    end
  end

  -- a dash's ring, seen winding up: it goes off when she leaves
  fires = fires or rec.fires_at
  -- a wind-up seen by its clip (`charge_anim`): it goes off `release` into it, and is still there
  -- after (a parry outlasted: Singularity); a blast (Concussive Combustion) is then over
  if not fires and spell.release then
    if rec.charge_until and S.now < rec.charge_until then
      return (rec.charge_at or rec.first) + spell.release, spell.lingers ~= false
    elseif spell.lingers == false then
      return false
    end
  end

  return fires, nil
end

-- the ring on him: its pulse rolls out, or with a hit time closes in, to be on it as it goes off;
-- with `drift`, a ring as far as she can still bring it
local function draw_aura_rings(o, r, reach, fires, spell, color)
  if reach > 0 then
    world_ring(o, r + reach, rgba(color, 110), 1.5, 64)
  end

  local p = (S.rt / PULSE_PERIOD) % 1
  if fires and fires > S.now then
    p = ((fires - S.now) / PULSE_PERIOD) % 1
  end

  fan(nil, ring_pts(o, r, 48), color)
  world_ring(Vector(o.x, o.y, o.z + CFG.HEAD), r * 0.8, rgba(color, 160), 1.5, 40)
  world_ring(o, r * (1 + 0.4 * p), rgba(color, 200 * (1 - p)), 2, 48)
  local c = project(o)
  if ui.sp_labels:Get() and c then
    text(Vec2(c.x + r * 0.2 + 8, c.y + 4), spell.name, color)
  end
end

-- "aura" spells: the ring on the hero while its modifier is on, and its danger area.
local function draw_aura(rec, owner, spell, color)
  if aura_over(rec, owner, spell) then
    return
  end

  local fires, lingers = aura_fires(rec, owner, spell)
  if fires == false then
    return
  end

  -- carried by you (`carried`), it goes where you go: its mark on you is the spell cast at you
  -- instead
  if spell.carried and handle(rec.caster) == handle(S.me) then
    return
  end

  local o = valid(rec.caster) and try(rec.caster, "get_origin")
  if not o then
    return
  end

  -- `flat`: the ring stays on the floor her wind-up began on as she rises to stamp (Granny Long
  -- Legs)
  if spell.flat then
    if rec.flat_at ~= rec.charge_at then
      rec.flat_at, rec.flat_z = rec.charge_at, o.z
    end

    o = Vector(o.x, o.y, math.min(o.z, rec.flat_z))
  end

  local r = U.ability_value(owner, spell, spell.radius_prop, spell.radius or 1.5)
  if spell.dash_range_prop or spell.dash_range then
    draw_dash_lane(rec, o, owner, spell, r, color)
  end

  -- `drift`: she steers the ring after you until it goes off, so it reaches as far as she can still
  -- get
  local reach = spell.drift and fires
    and spell.drift * CFG.UNITS_PER_M * math.max(0, fires - S.now) or 0
  -- `hit_modifier` on you: it already has you (Singularity's lift), no dash or walk gets you out
  if not (spell.hit_modifier and on_me(spell.hit_modifier)) then
    zone({
      kind = "circle",
      x = o.x, y = o.y, z = o.z,
      r = r + reach,
      at = fires,
      lingers = lingers,
      big = spell.big_area,
      tall = spell.tall,
      prep = spell.prepare,
    })
  end

  if not areas() then
    return -- hidden, but Evade still dodges it
  end

  draw_aura_rings(o, r, reach, fires, spell, color)
end

return {
  draw_aura = draw_aura,
}
