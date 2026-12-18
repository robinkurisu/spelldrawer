-- The landing marker: the ring where a spell lands, a countdown filling it until it goes off; and
-- the shockwave some roll out from there.

local U = require("utils.all")
local C = require("draw.common")
local D = require("draw.shapes")

local CFG = U.CFG
local S = U.state
local pi = math.pi
local WHITE = D.WHITE

-- the countdown: an inner disc growing from the centre, at the edge as the area goes off
local function draw_countdown(land, radius, steps, at, first)
  local done = math.max(0, math.min(1, (S.now - first) / (at - first)))
  local inner = D.ring_pts(land, radius * done, math.ceil(steps * 0.75))
  D.fill_fan(D.project(land), inner, WHITE, 40)
  D.stroke(inner, D.rgba(WHITE, 180), 1.5)
end

-- The ring where a spell lands, and its danger area. `at`: the S.now it goes off, when known;
-- `first`: the S.now its countdown began; `r`: units, in place of the spell's radius (where a
-- grenade would touch you, `contact`); `pad`: units the dodge keeps clear of it past the ring.
local function draw_marker(land, owner, spell, at, first, r, pad)
  local radius = r or U.ability_value(owner, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  C.zone({ kind = "circle", x = land.x, y = land.y, z = land.z, r = radius + (pad or 0), at = at })
  if not C.areas() then
    return -- hidden, but Evade still dodges it
  end

  -- segments by size, ~6 a meter of radius, 16 to 64: many big rings at 64 were slow to draw
  local steps = math.max(16, math.min(64, math.floor(radius / CFG.UNITS_PER_M * 6)))
  -- `outline`: a ring alone, no disc or countdown (for spells with many rings at once)
  if spell.outline then
    return D.world_ring(land, radius, D.rgba(WHITE, 230), 2, steps)
  end

  D.ground_fan(land, radius, 0, 2 * pi, steps, WHITE, 28) -- tinted ground disc
  if at and first and at > first then
    draw_countdown(land, radius, steps, at, first)
  end

  D.world_label(land, spell.name .. " landing", WHITE)
end

-- A shockwave rolling out from where it landed (`wave_radius`), at its edge `wave_time` after the
-- landing: an outer ring round `rec.wave` (where it lands and when it is at its edge), kept up
-- after the landing's own tell is gone. `grow`, units/s: it passes you before it gets to the edge.
local function draw_wave(rec, owner, spell)
  local w = rec.wave
  if not w or S.now > w.at + CFG.TAIL_GRACE then
    return
  end

  -- also called with its tell gone, not through draw_motion: the zone's danger is this spell's
  C.state.drawing = spell
  local r = U.ability_value(owner, spell, spell.wave_radius_prop, spell.wave_radius)
  C.zone({ kind = "circle", x = w.x, y = w.y, z = w.z, r = r, at = w.at, grow = r / spell.wave_time })
  if C.areas() then
    D.world_ring(w, r, D.rgba(WHITE, 200), 2, 64)
  end
end

return {
  draw_marker = draw_marker,
  draw_wave = draw_wave,
}
