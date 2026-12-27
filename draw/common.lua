-- Shared state and helpers for the drawing modules: the per-frame draw queue, per-group view state,
-- the two Draw switches, the landing marker, and the danger areas handed to Evade.

local U = require("utils.all")
local ui = require("menu.controls").ui
local D = require("draw.shapes")

local CFG, S, WHITE = U.CFG, U.state, D.WHITE
local PULSE_PERIOD = 1.2 -- seconds per shockwave

-- Per-frame draw queue filled in on_frame and flushed in on_draw: parallel arrays avoid per-item
-- wrapper tables.
local draw_spells, draw_fns, draw_n = {}, {}, 0

local function clear_queue()
  for i = 1, draw_n do
    draw_spells[i], draw_fns[i] = nil, nil
  end

  draw_n = 0
end

local function queue(spell, fn)
  draw_n = draw_n + 1
  draw_spells[draw_n] = spell
  draw_fns[draw_n] = fn
end

local function render_queue()
  for i = 1, draw_n do
    D.set_spell(draw_spells[i])
    U.report("draw", pcall(draw_fns[i]))
  end

  D.set_spell(nil)
end

-- Per-group state owned by draw/ (filtering, collision cut, shockwaves, log timers). Kept in
-- rec.view so detect/groups' KEPT carries all of it across periodic scans in one slot.
local function view(rec)
  local v = rec.view
  if not v then
    v = {}
    rec.view = v
  end

  return v
end

-- Landing Marker / Trajectory: each Draw switch only hides drawing; the danger area still goes to Evade
local function areas() return ui.sp_land:Get() end
local function paths() return ui.sp_arc:Get() end

-- whether `spell` is ticked in the list its row `key` is in (menu/controls' LISTS); nil when it has
-- no such row or it doesn't read. Cached per (spell, S.now) so multi-zone spells read each list once
local tick_t, tick_cache = nil, {}

local function read_tick(spell, key)
  local on = U.try(spell[key], "Get", spell.name)
  if type(on) == "boolean" then return on end
end

local function spell_ticks(spell)
  if not spell then return nil end
  if tick_t ~= S.now then tick_t, tick_cache = S.now, {} end

  local c = tick_cache[spell]
  if c then return c end

  c = {
    items = read_tick(spell, "ui_items"),
    escape = read_tick(spell, "ui_escape"),
    marked = read_tick(spell, "ui_danger"),
    deadly = read_tick(spell, "ui_deadly"),
    dodge = read_tick(spell, "ui_dodge"),
  }
  tick_cache[spell] = c
  return c
end

-- A danger area as drawn, for the dodge: "circle", "lane", or "cone", tagged with its spell's
-- danger, cc, name, id, image, and Spells-tab ticks.
local function zone(z, spell)
  local t = spell_ticks(spell)
  z.danger = spell and spell.danger or 1
  z.cc = spell and spell.cc
  z.name = spell and spell.name
  z.id = spell and spell.id
  z.image = spell and spell.image
  if t then
    z.items, z.escape, z.marked, z.deadly, z.dodge = t.items, t.escape, t.marked, t.deadly, t.dodge
  end

  S.zones[#S.zones + 1] = z
end

-- The ring where a spell lands, and its danger area. `at`: when it goes off; `first`: when its
-- countdown began; `r`: units replacing the spell's radius; `pad`: extra dodge clearance.
local function draw_marker(land, owner, spell, at, first, r, pad)
  local radius = r or U.ability_value(owner, spell, spell.radius_prop, spell.radius or CFG.RADIUS)
  zone({ kind = "circle", x = land.x, y = land.y, z = land.z, r = radius + (pad or 0), at = at }, spell)
  if not areas() then return end

  -- segments by size, ~6 a meter of radius, 16 to 64: many big rings at 64 were slow to draw
  local steps = math.max(16, math.min(64, math.floor(radius / CFG.UNITS_PER_M * 6)))
  queue(spell, function()
    if spell.outline then
      return D.world_ring(land, radius, D.rgba(WHITE, 230), 2, steps)
    end

    D.ground_fan(land, radius, 0, 2 * math.pi, steps, WHITE, 28)
    if at and first and at > first then
      local done = math.max(0, math.min(1, (S.now - first) / (at - first)))
      local inner = D.ring_pts(land, radius * done, math.ceil(steps * 0.75))
      D.fill_fan(D.project(land), inner, WHITE, 40)
      D.stroke(inner, D.rgba(WHITE, 180), 1.5)
    end

    D.world_label(land, spell.name .. " landing", WHITE)
  end)
end

-- a spell's fuse or lifetime in seconds: its ability's `duration_prop`, else its own `duration`
local function duration(owner, spell)
  return U.ability_number(owner, spell, spell.duration_prop) or spell.duration
end

-- whether you wear a modifier whose name contains `key`
local function on_me(key)
  return U.has_modifier(S.me, key)
end

return {
  PULSE_PERIOD = PULSE_PERIOD,
  clear_queue = clear_queue,
  queue = queue,
  render_queue = render_queue,
  view = view,
  areas = areas,
  paths = paths,
  zone = zone,
  draw_marker = draw_marker,
  duration = duration,
  on_me = on_me,
}
