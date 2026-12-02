-- The spell simulator: casts the enabled spells of the registry at you, one at a time, `Interval`
-- apart (Debug tab, Simulator card), from a random spot and angle round you. Each is a stand-in
-- group the real drawing code draws, so it becomes a danger zone like a real spell and Evade takes
-- over; each is scored dodged, countered or hit. A shot with a `windup` aims for that long before
-- it flies, as in the game.
--
-- simulator/
--   handlers.lua  this file: what spelldrawer.lua calls (update), cast, and the score
--   line.lua      "line": a lane, with its wind-up or held charge
--   arc.lua       "arc": a lob, or a dive
--   hero.lua      "cone" and "aura": a swing or ring on the caster, and an aura dash at you
--   target.lua    "target": cast at you, it hits unless parried
--   wall.lua      "wall": a line of hands laid across your way
--   common.lua    where a spell is cast from and aimed at, the stand-in caster, distances

local U = require("utils.all")
local SPELLS = require("spells.all")
local ui = require("menu.controls").ui

local S = U.state
local sqrt = math.sqrt

local UPM = require("simulator.common").UPM
local start = require("simulator.common").start
local line = require("simulator.line")
local arc = require("simulator.arc")
local hero = require("simulator.hero")
local target = require("simulator.target")
local wall = require("simulator.wall")

local score = { dodged = 0, hit = 0, countered = 0 } -- the spells so far, by how they ended
local next_at = 0 -- S.rt the next spell is cast at

-- how a spell is shaped when cast: an aura that dashes (`dash_range`) is a dash at you; an arc with
-- a modifier that dives (`aim_land`, `dive_min_speed`) is a dive
local function shape_of(spell)
  local m = spell.motion
  if m == "aura" and (spell.dash_range or spell.dash_range_prop) then
    return hero.shape_dash
  end

  if m == "target" then
    return target.shape
  end

  if m == "wall" then
    return wall.shape
  end

  if m == "cone" or m == "aura" then
    return hero.shape_area
  end

  if m == "arc" and (spell.aim_land or spell.dive_min_speed) and spell.modifier then
    return arc.shape_dive
  end

  if m == "arc" then
    return arc.shape_lob
  end

  return line.shape
end

local STEPS = { -- each `motion` and how its stand-in moves and is scored each frame
  line = line.step,
  arc = arc.step,
  target = target.step,
  wall = wall.step,
  cone = hero.step,
  aura = hero.step,
}

-- One frame of `rec` against you at `o`: moves it on, and once it has gone off says "hit" or
-- "dodged"; nil while it is still coming.
local function step(rec, o)
  return STEPS[rec.spell.motion](rec, o)
end

-- `spell` cast at you standing at `o`, run for its first frame so the frame it is cast already
-- draws whole: drawn unstepped, a shot's wind-up had no delay yet, and the dodge planned on the
-- bare flight
local function cast(o, spell)
  local rec, a, aim = start(o, spell)
  shape_of(spell)(o, spell, rec, a, aim)
  step(rec, o)
  return rec
end

-- A spell that went off: scored and logged. A Counterspell parry the dodge tapped for it, open as
-- it lands, blocks it; with Item Cooldowns on, the block's cooldown is held here, as the game only
-- puts the item down on a real hit (off, every test spell meets a ready Counterspell).
local function finish(rec, result, o)
  local pw = S.parry
  if result == "hit" and pw and pw.from >= rec.first and S.now <= pw.to then
    result = "countered"
    if ui.sp_sim_cd:Get() then
      S.counter_until = S.now + (pw.cooldown or 0)
    end
  end

  score[result] = score[result] + 1
  local from = sqrt((rec.from.x - o.x) ^ 2 + (rec.from.y - o.y) ^ 2) / UPM
  U.log("sim: %s (%s) from %.1f m: %s. %d dodged, %d countered, %d hit", rec.spell.name,
    rec.spell.motion, from, result, score.dodged, score.countered, score.hit)
end

-- the spells in the air go on, and those that went off are scored; `Interval` after the last is
-- over, the next is due
local function run(o)
  local left = {}
  for _, rec in ipairs(S.sims) do
    local result = step(rec, o)
    if result then
      finish(rec, result, o)
    else
      table.insert(left, rec)
    end
  end

  S.sims = left
  if #left == 0 then
    next_at = S.rt + ui.sp_sim_gap:Get()
  end
end

-- casts a random one of the enabled spells at you; with none enabled, says so every 5 s
local function cast_next(o)
  local on = {}
  for _, s in ipairs(SPELLS) do
    if s.motion and (not s.ui or s.ui:Get(s.name)) then
      table.insert(on, s)
    end
  end

  if #on == 0 then
    next_at = S.rt + 5
    U.log("sim: no spell enabled to cast; turn some on in the hero rows")
    return
  end

  S.sims = { cast(o, on[math.random(#on)]) }
end

-- Once a frame: the spells in the air go on (S.sims holds more than one, for when several are cast
-- at once); `Interval` after the last is over, the next is cast.
local function update()
  local o = ui.sp_sim:Get() and S.me and U.try(S.me, "get_origin")
  if not o then
    S.sims = {}
    return
  end

  if #S.sims > 0 then
    run(o)
    return
  end

  if S.rt >= next_at then
    cast_next(o)
  end
end

return {
  cast = cast,
  update = update,
  score = score,
}
