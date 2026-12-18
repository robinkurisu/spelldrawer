-- The landing marker: the ring where a spell lands, a countdown filling it until it goes off; and
-- the shockwave some roll out from there.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local pi = math.pi

local state = require("draw.common").state
local areas = require("draw.common").areas
local zone = require("draw.common").zone
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local tri = require("draw.shapes").tri
local ring_pts = require("draw.shapes").ring_pts
local stroke = require("draw.shapes").stroke
local world_ring = require("draw.shapes").world_ring
local text = require("draw.shapes").text
local ground_fan = require("draw.shapes").ground_fan

-- the countdown: an inner disc growing from the centre, at the edge as the area goes off
local function draw_countdown(land, center, radius, steps, color, at, first)
  local done = math.max(0, math.min(1, (S.now - first) / (at - first)))
  local inner = ring_pts(land, radius * done, math.ceil(steps * 0.75))
  if center then
    for i = 2, #inner do
      if inner[i - 1] and inner[i] then
        tri({ center, inner[i - 1], inner[i] }, rgba(color, 40))
      end
    end
  end

  stroke(inner, rgba(color, 180), 1.5)
end

-- The ring where a spell lands, and its danger area. `at`: the S.now it goes off, when known;
-- `first`: the S.now its countdown began; `r`: units, in place of the spell's radius (where a
-- grenade would touch you, `contact`); `pad`: units the dodge keeps clear of it past the ring.
local function draw_marker(land, owner, spell, color, at, first, r, pad)
  local radius = r or U.ability_value(owner, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  zone({ kind = "circle", x = land.x, y = land.y, z = land.z, r = radius + (pad or 0), at = at })
  if not areas() then
    return -- hidden, but Evade still dodges it
  end

  -- segments by size, ~6 a meter of radius, 16 to 64: many big rings at 64 were slow to draw
  local steps = math.max(16, math.min(64, math.floor(radius / CFG.UNITS_PER_M * 6)))
  -- `outline`: a ring alone, no disc or countdown (for spells with many rings at once)
  if spell.outline then
    return world_ring(land, radius, rgba(color, 230), 2, steps)
  end

  ground_fan(land, radius, 0, 2 * pi, steps, color, 28) -- tinted ground disc
  local center
  if (at and first and at > first) or ui.sp_labels:Get() then
    center = project(land)
  end

  if at and first and at > first then
    draw_countdown(land, center, radius, steps, color, at, first)
  end

  if ui.sp_labels:Get() and center then
    text(Vec2(center.x + 8, center.y - 8), spell.name .. " landing", color)
  end
end

-- A shockwave rolling out from where it landed (`wave_radius`), at its edge `wave_time` after the
-- landing: an outer ring round `rec.wave` (where it lands and when it is at its edge), kept up
-- after the landing's own tell is gone. `grow`, units/s: it passes you before it gets to the edge.
local function draw_wave(rec, owner, spell, color)
  local w = rec.wave
  if not w or S.now > w.at + CFG.TAIL_GRACE then
    return
  end

  -- also called with its tell gone, not through draw_motion: the zone's danger is this spell's
  state.drawing = spell
  local r = U.ability_value(owner, spell, spell.wave_radius_prop, spell.wave_radius)
  zone({ kind = "circle", x = w.x, y = w.y, z = w.z, r = r, at = w.at, grow = r / spell.wave_time })
  if areas() then
    world_ring(w, r, rgba(color, 200), 2, 64)
  end
end

return {
  draw_marker = draw_marker,
  draw_wave = draw_wave,
}
