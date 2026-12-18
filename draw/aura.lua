-- "aura" spells: a self buff, drawn as a pulsing double ring round the hero while its modifier is
-- on; for a dash (`dash_range`), with the rest of its lane on the floor.

local U = require("utils.all")
local debugging = require("menu.controls").debugging
local C = require("draw.common")
local D = require("draw.shapes")

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle
local fmt = U.fmt
local WHITE = D.WHITE

-- Debug Mode: how far and how fast an aura dash really goes, against its vdata speed
local function log_dash(v, o, from, spell, speed)
  v.dash_log = S.now
  local moved = math.sqrt((o.x - from.x) ^ 2 + (o.y - from.y) ^ 2) / CFG.UNITS_PER_M
  U.log("%s dash: %.1f m from where first seen, %.2f s on%s", spell.name, moved,
    S.now - v.dash_t0,
    speed and fmt(" (DashSpeed covers that in %.2f s)", moved * CFG.UNITS_PER_M / speed) or "")
end

-- An "aura" dash (`dash_range`): the rest of the dash on the floor, a lane as wide as the ring that
-- rides on him, from just behind him to a ring's radius past where it ends. The range counts from
-- where the dash began, so the far end stays put while he travels.
local function draw_dash_lane(rec, v, o, range, spell, r)
  v.dash_from = v.dash_from or Vector(o.x, o.y, o.z)
  v.dash_t0 = v.dash_t0 or S.now
  local from = v.dash_from

  -- once he has moved, the way he went; until then where he aims (a targeted dash goes at its
  -- target)
  local dx, dy = o.x - from.x, o.y - from.y
  if dx * dx + dy * dy < CFG.UNITS_PER_M ^ 2 then
    local f = U.aim_dir(rec.caster)
    if not f then
      return
    end

    dx, dy = f.x, f.y
  end

  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.01 then
    return
  end

  dx, dy = dx / len, dy / len
  -- still to go, to where the slash is centred `land_offset` past the dash's end
  local togo = math.max(0, range - ((o.x - from.x) * dx + (o.y - from.y) * dy))
    + (spell.land_offset or 0) * CFG.UNITS_PER_M

  -- the slash rides along the rest of the dash: the lane reaches you at her dash speed after any
  -- wind-up left; without a speed there is no time to get out of its way
  local speed = spell.dash_speed
  C.zone({
    kind = "lane",
    x = o.x, y = o.y, z = o.z,
    bx = o.x + dx * togo, by = o.y + dy * togo, bz = o.z,
    r = r,
    px = o.x, py = o.y,
    speed = speed,
    at = not speed and S.now or nil,
    delay = rec.fires_at and math.max(0, rec.fires_at - S.now),
  }, spell)

  if debugging() and S.now - (v.dash_log or -1) >= 0.1 then
    log_dash(v, o, from, spell, speed)
  end

  if not C.paths() then
    return -- hidden, but Evade still dodges it
  end

  C.queue(spell, function()
    D.floor_strip(o, dx, dy, -r, togo + r, r, o.z + 4, o.z + 4, WHITE)
  end)
end

-- whether an aura is over: its modifier unseen for 2 scans (more than SCAN_EVERY * 1.5, so it can't
-- clip TAIL_GRACE: a sighting is up to a scan stale), or, for a dash (`dash_speed`), its flight by
-- vdata done. Returns whether over, and the dash range when read.
local function aura_over(rec, owner, spell)
  if S.now - (rec.mod_at or -math.huge) > CFG.SCAN_EVERY * 2 then
    return true
  end

  local range = (spell.dash_range_prop or spell.dash_range)
    and U.ability_value(owner, spell, spell.dash_range_prop, spell.dash_range)
  if not spell.dash_speed then
    return false, range
  end

  local over = math.max(rec.mod_at, rec.first + (spell.windup or 0) + range / spell.dash_speed)
  return S.now > over + CFG.TAIL_GRACE, range
end

-- When the aura goes off, and whether it is still there after (`lingers`). false when there is
-- nothing to draw now: a delayed effect between its ends, or a blast that has gone off.
local function aura_fires(rec, owner, spell)
  local fires
  if spell.show_last then
    -- a delayed effect: only its end, counted from when the modifier was first seen
    local dur = C.duration(owner, spell) or math.huge
    local elapsed = S.now - rec.first
    if elapsed < dur - spell.show_last then
      return false
    end

    fires = rec.first + dur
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
local function draw_aura_rings(o, r, reach, fires, spell)
  if reach > 0 then
    D.world_ring(o, r + reach, D.rgba(WHITE, 110), 1.5, 64)
  end

  local p = (S.rt / C.PULSE_PERIOD) % 1
  if fires and fires > S.now then
    p = ((fires - S.now) / C.PULSE_PERIOD) % 1
  end

  D.glow_stroke(D.ring_pts(o, r, 48), WHITE)
  D.world_ring(Vector(o.x, o.y, o.z + CFG.HEAD), r * 0.8, D.rgba(WHITE, 160), 1.5, 40)
  D.world_ring(o, r * (1 + 0.4 * p), D.rgba(WHITE, 200 * (1 - p)), 2, 48)
  D.world_label(o, spell.name, WHITE, r * 0.2 + 8, 4)
end

-- "aura" spells: the ring on the hero while its modifier is on, and its danger area.
local function draw_aura(rec, owner, spell)
  local over, dash_range = aura_over(rec, owner, spell)
  if over then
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
  local v = C.view(rec)
  if spell.flat then
    if v.flat_at ~= rec.charge_at then
      v.flat_at, v.flat_z = rec.charge_at, o.z
    end

    o = Vector(o.x, o.y, math.min(o.z, v.flat_z))
  end

  local r = U.ability_value(owner, spell, spell.radius_prop, spell.radius or CFG.AURA_RADIUS)
  if dash_range then
    draw_dash_lane(rec, v, o, dash_range, spell, r)
  end

  -- `drift`: she steers the ring after you until it goes off, so it reaches as far as she can still
  -- get
  local reach = spell.drift and fires
    and spell.drift * CFG.UNITS_PER_M * math.max(0, fires - S.now) or 0
  -- `hit_modifier` on you: it already has you (Singularity's lift), no dash or walk gets you out
  if not (spell.hit_modifier and C.on_me(spell.hit_modifier)) then
    C.zone({
      kind = "circle",
      x = o.x, y = o.y, z = o.z,
      r = r + reach,
      at = fires,
      lingers = lingers,
      big = spell.big_area,
      prep = spell.prepare,
    }, spell)
  end

  if not C.areas() then
    return -- hidden, but Evade still dodges it
  end

  C.queue(spell, function()
    draw_aura_rings(o, r, reach, fires, spell)
  end)
end

return {
  draw_aura = draw_aura,
}
