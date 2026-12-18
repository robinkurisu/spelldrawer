-- Shared state and helpers for the drawing modules: the spell being drawn, the two Draw switches,
-- and the danger areas handed to Evade.

local U = require("utils.all")
local ui = require("menu.controls").ui

local S = U.state

local PULSE_PERIOD = 1.2 -- seconds per shockwave

local state = { -- what the current draw pass is drawing:
  drawing = nil, -- the spell: its danger sets line thickness and its zones' danger
}

-- Landing Marker: whether areas on the ground (landings, rings, cones, the ring on you) are shown.
-- Each Draw switch only hides the drawing: the danger area is still handed to Evade first.
local function areas()
  return ui.sp_land:Get()
end

-- Trajectory: whether paths (lobs, lanes, a dash's lane, the line from a caster to you) are shown
local function paths()
  return ui.sp_arc:Get()
end

-- whether `spell` is ticked in the list its row `key` is in (menu/controls' LISTS); nil when it has
-- no such row or it doesn't read. Cached per (spell, S.now) so multi-zone spells read each list once
local tick_t, tick_cache = nil, {}

local function spell_ticks(spell)
  if not spell then
    return nil
  end

  if tick_t ~= S.now then
    tick_t, tick_cache = S.now, {}
  end

  local c = tick_cache[spell]
  if c then
    return c
  end

  local function read(key)
    local ctl = spell[key]
    if not ctl then
      return nil
    end

    local ok, on = pcall(ctl.Get, ctl, spell.name)
    if ok and type(on) == "boolean" then
      return on
    end
  end

  c = {
    items = read("ui_items"),
    escape = read("ui_escape"),
    marked = read("ui_danger"),
    deadly = read("ui_deadly"),
    dodge = read("ui_dodge"),
  }
  tick_cache[spell] = c
  return c
end

-- A danger area as drawn, for the dodge: "circle" (x, y, z, radius r), "lane" (centre line from x,
-- y, z to bx, by, bz, half-width r) or "cone" (from x, y, z, reach r, aim yaw, half angle half).
-- When it hits, where known: `at`, the S.now it goes off, or for a lane the shot's position now
-- (px, py), its `speed` in units/s and, for a wind-up, the `delay` before it leaves. Neither: it is
-- a danger for as long as it is drawn, and `urgent` when that can be any moment now. A circle with
-- `grow` (units/s) is a wave rolling out from its centre, at its edge at `at`. Each carries its
-- spell's `danger` level, 1 to 5 (spells.lua), for escape spells kept for the worst.
-- Its spell's ticks in the Spells tab's lists, read here once a spell per tick: `dodge`, `items`
-- and `escape` false when unticked in Dodge's, Items' or Escapes', `marked` the Dangerous list's
-- and `deadly` the Extreme list's (nil: unread).
local function zone(z)
  local spell = state.drawing
  local t = spell_ticks(spell)
  z.danger = spell and spell.danger or 1
  z.cc = spell and spell.cc -- crowd control, for Unstoppable
  z.name = spell and spell.name -- for Debug Mode's lines: which spell a plan answers, or hit you
  if t then
    z.items, z.escape, z.marked, z.deadly, z.dodge = t.items, t.escape, t.marked, t.deadly, t.dodge
  end

  table.insert(S.zones, z)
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
  state = state,
  areas = areas,
  paths = paths,
  zone = zone,
  duration = duration,
  on_me = on_me,
}
