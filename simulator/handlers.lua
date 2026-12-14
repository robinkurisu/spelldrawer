-- The Spell Simulator (Debug tab): fake copies of real spells fired at you on a timer, for the
-- dodge to answer. A fake spell (simulator/spells.lua) is only a danger area, handed to Evade as a
-- drawn spell's is (draw/common's zone), and a drawing. When it goes off it is judged a hit or a
-- dodge by where you stand, logged with the dodge's answer (simulator/answer.lua), and scored
-- (simulator/score.lua). The log is the record, a line a spell and a summary of the run when the
-- switch goes off; on screen, the fake spells and a small scoreboard (simulator/board.lua).

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local abs = math.abs
local atan = math.atan
local sqrt = math.sqrt

local state = require("draw.common").state
local zone = require("draw.common").zone
local tuned = require("evade.common").tuned
local ticked = require("evade.common").ticked
local tuning = require("evade.common").tuning
local walk_speed = require("evade.hero").walk_speed
local spells = require("simulator.spells")
local answer = require("simulator.answer")
local score = require("simulator.score")
local board = require("simulator.board")

local M = CFG.UNITS_PER_M

local live = {} -- the fake spells up now
local fired_at = -math.huge -- the S.now the last wave was fired
-- whether the switch was on the last frame update ran. Dead or with the script off no frame runs
-- it, so dying mid-run doesn't end the run
local running = false

-- a slider's value in the Spell Simulator card, its default when it doesn't read
local function num(k)
  return tuned(k, CFG.DEFAULTS[k])
end

-- whether switch `k` of the menu is on; off when it doesn't read
local function switched(k)
  local ctl = ui[k]
  if not ctl then
    return false
  end

  local ok, v = pcall(ctl.Get, ctl)
  return ok and v == true
end

-- whether the simulator's switch is on
local function on()
  return switched("sp_sim")
end

-- drops the fake spells up now, unjudged: the switch off, the script off, or you dead
local function stop()
  if #live > 0 then
    live = {}
  end
end

-- Scores judged spell `sp`, with you at `o` (`clear`: judge's units, into your body for a hit,
-- past it for a dodge) and logs it, hit or dodged: these lines are the data the dodge is tuned from.
local function finish(sp, result, clear, o)
  local dodged = result == "dodged"
  if result == "hit" and answer.blocking() then
    result = "blocked"
  end

  local mode = sp.mode or "no plan"
  local why = not dodged and sp.why or nil
  score.record({ name = sp.spell.name, result = result, sector = sp.sector, mode = mode,
    warn = sp.warn, gave = sp.gave, weighted = sp.weighted, apart = sp.apart, pull = sp.pull,
    late = sp.late,
    gap = dodged and clear or nil,
    depth = not dodged and clear or nil, react = sp.react, why = why })

  local room = "never reached you"
  if clear then
    room = U.fmt(dodged and "missed by %.2f m" or "%.2f m into you", clear / M)
  end

  U.log("sim: %s %s; %s from %s, danger %d, %.2f s warning; in it as it showed: %s, moved %.2f m, "
    .. "stamina %s; answer %s, first plan %s; %s%s", sp.spell.name, result,
    sp.kind, score.side_name(sp.sector), sp.spell.danger or 1, sp.warn,
    sp.within and "yes" or "no", sqrt((o.x - sp.ox) ^ 2 + (o.y - sp.oy) ^ 2) / M,
    sp.stamina and U.fmt("%.1f", sp.stamina) or "?", answer.text(sp),
    sp.react and U.fmt("after %.2f s", sp.react) or "none", room,
    why and "; why: " .. why or "")
end

-- A run's first line: the simulator's sliders and the dodge's settings it ran with, so two runs can
-- be told apart.
local function log_run()
  local guarded = {}
  for _, item in ipairs({ "Lines", "Circles", "Cones", "Walls" }) do
    if ticked("sp_guard", item) then
      guarded[#guarded + 1] = item
    end
  end

  local ok, speed = pcall(walk_speed)
  U.log("sim run: Interval %.1f s, %d a wave, Warning Time %.1f s; Reaction Time %.2f s, "
    .. "Safety Margin %.2f m, Hit Buffer %.2f s, Dodge Interval %.2f s, Path Refresh %.2f s, "
    .. "Auto Reaction Time %s; Escape Mode %s, Activation Time %.2f s; Block Entering %s; weights: "
    .. "momentum %.2f, retreat %.2f, team %.2f, cover %.2f; your speed %s",
    num("sp_sim_rate"), num("sp_sim_burst"), num("sp_sim_warn"), num("sp_react"), num("sp_margin"),
    num("sp_parry_lead"), num("sp_dodge_gap"), num("sp_replan"),
    switched("sp_react_auto") and "on" or "off",
    num("sp_escape_mode") == 1 and "Activation Time" or "Undodgeable", num("sp_escape_time"),
    #guarded > 0 and table.concat(guarded, ", ") or "nothing", num("sp_momentum"),
    num("sp_retreat"), num("sp_team"), num("sp_cover"),
    ok and tonumber(speed) and U.fmt("%.1f m/s", speed / M) or "?")
end

-- Once a frame, before the dodge plans: a new run as the switch comes on, its settings logged, and
-- its summary logged as it goes off; between, judges the fake spells up, then fires the next wave
-- when Interval is up.
local function update()
  if not on() then
    if running then
      running = false
      score.summary()
    end

    return stop()
  end

  if not running then
    running = true
    score.reset()
    log_run()
  end

  local o = U.try(S.me, "get_origin")
  if not o then
    return
  end

  answer.mark()

  -- `within`: whether you stood in it, as the dodge counts that (by the Safety Margin), the first
  -- frame it was up
  for _, sp in ipairs(live) do
    sp.frames = (sp.frames or 0) + 1
    if sp.within == nil then
      sp.within = spells.gap(sp, o.x, o.y) < tuning.margin
    end
  end

  for i = #live, 1, -1 do
    local sp = live[i]
    answer.note(sp, o, spells.gap(sp, o.x, o.y) < tuning.margin)
    local result, clear = spells.judge(sp, o)
    if result then
      finish(sp, result, clear, o)
    end

    -- born after now: curtime restarted on a new map, dropped unjudged
    if result or S.now < sp.born then
      table.remove(live, i)
    end
  end

  -- abs: curtime restarts on each map
  if abs(S.now - fired_at) < num("sp_sim_rate") then
    return
  end

  fired_at = S.now
  local f = U.aim_dir(S.me)
  local yaw = f and atan(f.y, f.x) or 0
  local warn = num("sp_sim_warn")
  for _ = 1, num("sp_sim_burst") do
    live[#live + 1] = spells.spawn(o, yaw, warn)
  end
end

-- Once a draw pass, after the real spells: each fake spell's area handed to Evade and drawn, then
-- the scoreboard. Off, no spell is up (update's stop), and the scoreboard still shows the last run.
local function draw()
  for _, sp in ipairs(live) do
    -- its danger and its ticks in the Spells tab: answered as the real spell is, by a walk, a
    -- dash, an item or an escape spell
    state.drawing = sp.spell
    local z = spells.area(sp)
    zone(z)
    sp.zone = z -- its danger and ticks as Evade got them, for why no plan was made
    spells.draw(sp, z)
  end

  state.drawing = nil
  if switched("sp_sim_board") then
    board.draw(on())
  end
end

return {
  update = update,
  draw = draw,
  stop = stop,
}
