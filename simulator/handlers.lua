-- The Spell Simulator (Debug tab): fake copies of real spells fired at you on a timer, for the
-- dodge to answer. A fake spell (simulator/spells.lua) is only a danger area, handed to Evade as a
-- drawn spell's is (draw/common's zone), and a drawing. When it goes off it is judged a hit or a
-- dodge by where you stand, logged with the dodge's answer (simulator/answer.lua), and scored
-- (simulator/score.lua). The log is the record, a line a spell and a summary of the run when the
-- switch goes off; on screen, the fake spells and a small scoreboard (simulator/board.lua).

local U = require("utils.all")
local ui = require("menu.controls").ui
local SPELLS = require("spells.all")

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
local record = require("simulator.record")

local M = CFG.UNITS_PER_M

local live = {} -- the fake spells up now
local fired_at = -math.huge -- the S.now the last wave was fired
-- whether the switch was on the last frame update ran. Dead or with the script off no frame runs
-- it, so dying mid-run doesn't end the run
local running = false
local run_number = 0 -- runs started this session, for the machine-readable records
local current_seed = nil -- the seed of the run up now
local judged_count = 0 -- spells judged in the run up now, for record numbering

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

-- whether switch `k` is on, using its default when the control isn't there yet (default-on switches)
local function enabled(k)
  local ctl = ui[k]
  if not ctl then
    return CFG.DEFAULTS[k] == true
  end

  local ok, v = pcall(ctl.Get, ctl)
  if ok and type(v) == "boolean" then
    return v
  end

  return CFG.DEFAULTS[k] == true
end

-- names for the indexed dropdowns in the settings lines
local MOVE_NAME = { [0] = "Off", [1] = "Everything", [2] = "Dangerous", [3] = "Extreme" }
local CAST_NAME = { [0] = "None", [1] = "Dangerous", [2] = "Everything" }
local MODE_NAME = { [0] = "Undodgeable", [1] = "Activation Time" }
local USE_NAME = { [0] = "Off", [1] = "Everything", [2] = "Dangerous", [3] = "Extreme" }
local TICK_LISTS = {
  { key = "ui_dodge", label = "Dodge" },
  { key = "ui_items", label = "Items" },
  { key = "ui_escape", label = "Escapes" },
  { key = "ui_danger", label = "Dangerous" },
  { key = "ui_deadly", label = "Extreme" },
}
local TURRET_ITEMS = { "Guardians", "Walkers", "Patron" }

-- the Spells-tab ticks as a compact snapshot: for each list, whichever of ticked/unticked is
-- shorter, so the logged line fully describes the run's ticks without listing every spell
local function tick_snapshot()
  local out, lines = {}, {}
  for _, item in ipairs(TICK_LISTS) do
    local on, off, unread = {}, {}, 0
    for _, s in ipairs(SPELLS) do
      local ctl = s[item.key]
      local ok, v = false, nil
      if ctl then
        ok, v = pcall(ctl.Get, ctl, s.name)
      end

      if ok and type(v) == "boolean" then
        if v then
          on[#on + 1] = s.name
        else
          off[#off + 1] = s.name
        end
      else
        unread = unread + 1
      end
    end

    local listed, names
    if #on <= #off then
      listed, names = "on", on
    else
      listed, names = "off", off
    end

    out[item.key] = {
      on = #on, total = #SPELLS, unread = unread, listed = listed, names = names,
    }
    lines[#lines + 1] = ("%s %d/%d ticked%s%s"):format(item.label, #on, #SPELLS,
      unread > 0 and (" (%d unread)"):format(unread) or "",
      #names > 0 and ("; %s: %s"):format(listed, table.concat(names, ", ")) or "")
  end

  return out, lines
end

-- the Items/Escapes card Use On choices, as text and structured data
local function use_snapshot()
  local out, parts = {}, {}
  local function add(name, sp)
    local ctl = sp and sp.use_ui
    if not ctl then
      out[name] = "unread"
      return
    end

    local ok, v = pcall(ctl.Get, ctl)
    local i = ok and tonumber(v) or nil
    if i then
      local choice = USE_NAME[i] or tostring(i)
      out[name] = choice
      parts[#parts + 1] = name .. " " .. choice
    else
      out[name] = "unread"
    end
  end

  add("Counterspell", U.COUNTERSPELL)
  for _, sp in ipairs(U.EVADE_SPELLS or {}) do
    add(sp.name, sp)
  end

  return out, parts
end

local function guard_snapshot()
  local guarded = {}
  for _, item in ipairs({ "Lines", "Circles", "Cones", "Walls" }) do
    if ticked("sp_guard", item) then
      guarded[#guarded + 1] = item
    end
  end

  return guarded
end

local function turret_snapshot()
  local out = {}
  for _, item in ipairs(TURRET_ITEMS) do
    if ticked("sp_turrets", item) then
      out[#out + 1] = item
    end
  end

  return out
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
  local moved = sqrt((o.x - sp.ox) ^ 2 + (o.y - sp.oy) ^ 2) / M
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
    sp.within and "yes" or "no", moved,
    sp.stamina and U.fmt("%.1f", sp.stamina) or "?", answer.text(sp),
    sp.react and U.fmt("after %.2f s", sp.react) or "none", room,
    why and "; why: " .. why or "")

  judged_count = judged_count + 1
  local null = record.null
  U.log("sim record: %s", record.encode({
    v = 1, run = run_number, seed = current_seed, n = judged_count,
    spell = sp.spell.name, id = sp.spell.id, result = result, kind = sp.kind,
    scenario = sp.scenario or "normal", danger = sp.spell.danger or 1, cc = sp.spell.cc == true,
    sector = sp.sector, warn = sp.warn, within = sp.within, moved = moved,
    stamina = sp.stamina or null, mode = mode, gave = sp.gave, weighted = sp.weighted,
    apart = sp.apart or null, pull = sp.pull or null, late = sp.late or null,
    gap = dodged and clear or null, depth = not dodged and clear or null,
    react = sp.react or null, why = why or null,
  }))
end

-- A run's first lines: the simulator's sliders, the dodge's settings and the Spells-tab lists it
-- ran with, so two runs can be told apart; then the same snapshot as one JSON line.
local function log_run()
  local guarded = guard_snapshot()
  local ticks, tick_lines = tick_snapshot()
  local use_on, use_parts = use_snapshot()
  local turrets = turret_snapshot()
  local ok, speed = pcall(walk_speed)
  local speed_units = ok and tonumber(speed) or nil
  local speed_text = speed_units and U.fmt("%.1f m/s", speed_units / M) or "?"
  local walk, dash = num("sp_walk"), num("sp_dash")
  local block, release = num("sp_block"), num("sp_release")

  U.log("sim run: Interval %.1f s, %d a wave, Warning Time %.1f s; Reaction Time %.2f s, "
    .. "Safety Margin %.2f m, Hit Buffer %.2f s, Dodge Interval %.2f s, Path Refresh %.2f s, "
    .. "Auto Reaction Time %s; Escape Mode %s, Activation Time %.2f s; Block Entering %s; weights: "
    .. "momentum %.2f, retreat %.2f, team %.2f, cover %.2f; your speed %s; Seed %d",
    num("sp_sim_rate"), num("sp_sim_burst"), num("sp_sim_warn"), num("sp_react"), num("sp_margin"),
    num("sp_parry_lead"), num("sp_dodge_gap"), num("sp_replan"),
    switched("sp_react_auto") and "on" or "off",
    MODE_NAME[num("sp_escape_mode")] or tostring(num("sp_escape_mode")), num("sp_escape_time"),
    #guarded > 0 and table.concat(guarded, ", ") or "nothing", num("sp_momentum"),
    num("sp_retreat"), num("sp_team"), num("sp_cover"), speed_text, current_seed)
  U.log("sim run, dodge: Walking %s, Dashing %s, Max Distance %s m, Dodge Arc %s deg, "
    .. "Visible Only %s, Unit Collision %s, Avoid Turrets %s",
    MOVE_NAME[walk] or tostring(walk), MOVE_NAME[dash] or tostring(dash), num("sp_dist"),
    num("sp_fov"), switched("sp_fog") and "on" or "off",
    switched("sp_collide") and "on" or "off",
    #turrets > 0 and table.concat(turrets, ", ") or "nothing")
  U.log("sim run, input: Block Presses %s, Release Spells %s, Ability Sizes %s, Scenarios %s",
    CAST_NAME[block] or tostring(block), CAST_NAME[release] or tostring(release),
    enabled("sp_sim_real") and "on" or "off", enabled("sp_sim_scenarios") and "on" or "off")
  for _, line in ipairs(tick_lines) do
    U.log("sim run, ticks %s", line)
  end

  if #use_parts > 0 then
    U.log("sim run, use on: %s", table.concat(use_parts, "; "))
  else
    U.log("sim run, use on: unread")
  end

  U.log("sim settings: %s", record.encode({
    run = run_number, seed = current_seed,
    interval = num("sp_sim_rate"), burst = num("sp_sim_burst"), warning = num("sp_sim_warn"),
    reaction = num("sp_react"), safety_margin = num("sp_margin"),
    hit_buffer = num("sp_parry_lead"), dodge_interval = num("sp_dodge_gap"),
    path_refresh = num("sp_replan"), auto_reaction = switched("sp_react_auto"),
    escape_mode = num("sp_escape_mode"), escape_time = num("sp_escape_time"),
    block_enter = guarded, block_presses = block, release_spells = release,
    walking = walk, dashing = dash, max_distance = num("sp_dist"), dodge_arc = num("sp_fov"),
    visible_only = switched("sp_fog"), unit_collision = switched("sp_collide"),
    avoid_turrets = turrets, ability_sizes = enabled("sp_sim_real"),
    scenarios = enabled("sp_sim_scenarios"),
    weights = {
      momentum = num("sp_momentum"), retreat = num("sp_retreat"),
      team = num("sp_team"), cover = num("sp_cover"),
    },
    walk_speed = speed_units and speed_units / M or record.null,
    ticks = ticks, use_on = use_on,
  }))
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
    fired_at = -math.huge -- a new run fires its first wave at once, not on the old run's timer
    run_number = run_number + 1
    current_seed = record.seed(num("sp_sim_seed"), S.now, os and os.time and os.time() or 0)
    math.randomseed(current_seed)
    judged_count = 0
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
  local opts = {
    owner = nil, -- fake copies are baseline spells: the target's own items must not scale them
    scaled = enabled("sp_sim_real"),
    scenarios = enabled("sp_sim_scenarios"),
  }
  for _ = 1, num("sp_sim_burst") do
    live[#live + 1] = spells.spawn(o, yaw, warn, opts)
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
