-- simulator/handlers integration: seeded runs, complete settings logging, JSON settings and
-- per-spell machine records, without a game client.

return function(t)
  local U = require("utils.all")
  local ui = require("menu.controls").ui
  local handlers = require("simulator.handlers")
  local S = U.state
  local M = U.CFG.UNITS_PER_M

  local point = { x = 0, y = 0, z = 0 }
  local me = {
    get_origin = function() return point end,
    get_handle = function() return 777 end,
    valid = function() return true end,
    is_alive = function() return true end,
    get_modifiers = function() return {} end,
  }

  local function ctl(v)
    return { Get = function() return v end }
  end

  local logs = {}
  local old_log = U.log
  local function capture(f, ...)
    logs[#logs + 1] = U.fmt(f, ...)
  end

  local function reset_ui(on, seed, overrides)
    for k in pairs(ui) do ui[k] = nil end
    ui.sp_sim = ctl(on)
    ui.sp_sim_seed = ctl(seed or 0)
    ui.sp_sim_rate = ctl(100.0) -- one wave per run
    ui.sp_sim_burst = ctl(2)
    ui.sp_sim_warn = ctl(0.5)
    ui.sp_sim_board = ctl(false)
    ui.sp_sim_real = ctl(true)
    ui.sp_sim_scenarios = ctl(true)
    ui.sp_react_auto = ctl(false)
    ui.sp_guard = { Get = function(self, item) return item == "Lines" or item == "Cones" end }
    ui.sp_turrets = { Get = function(self, item) return true end }
    for k, v in pairs(overrides or {}) do
      ui[k] = v
    end
  end

  local function pick_log(list, prefix)
    local out = {}
    for _, line in ipairs(list) do
      if line:sub(1, #prefix) == prefix then
        out[#out + 1] = line
      end
    end
    return out
  end

  local function run_once(seed, base, overrides)
    reset_ui(true, seed, overrides)
    S.now, S.rt, S.prev_now = base, base, base
    S.me, S.dodge, S.parry, S.zones, S.list = me, nil, nil, {}, {}
    logs = {}
    handlers.stop()
    U.log = capture
    local ok, err = pcall(function()
      handlers.update() -- start the run and fire the first wave
      for i = 1, 160 do
        S.now = base + i * 0.05
        S.rt = S.now
        handlers.update()
      end
      ui.sp_sim = ctl(false)
      handlers.update() -- log the summary
    end)
    U.log = old_log
    if not ok then
      error(err, 2)
    end
    return logs
  end

  local function strip_run(lines)
    local out = {}
    for i, line in ipairs(lines) do
      out[i] = (line:gsub('"run":%d+,', '"run":0,'))
    end
    return out
  end

  t.test("a seeded run logs its seed, every setting and a settings JSON line", function()
    local lines = run_once(321, 1000)
    local first = pick_log(lines, "sim run: ")[1]
    t.ok(first, "run header should be logged")
    t.contains(first, "Seed 321")
    t.contains(first, "Interval 100.0 s")
    t.contains(first, "a wave", "Spells per Wave should be logged")
    t.ok(#pick_log(lines, "sim run, dodge: ") == 1, "dodge settings line missing")
    local dodge = pick_log(lines, "sim run, dodge: ")[1]
    t.contains(dodge, "Walking Everything")
    t.contains(dodge, "Dashing Everything")
    t.contains(dodge, "Max Distance")
    t.contains(dodge, "Dodge Arc")
    t.contains(dodge, "Visible Only")
    t.contains(dodge, "Unit Collision")
    t.contains(dodge, "Avoid Turrets Guardians, Walkers, Patron")
    local input = pick_log(lines, "sim run, input: ")[1]
    t.ok(input, "input settings line missing")
    t.contains(input, "Ability Sizes on")
    t.contains(input, "Scenarios on")
    t.ok(#pick_log(lines, "sim run, ticks Dodge ")[1] > 0, "Dodge ticks line missing")
    t.ok(#pick_log(lines, "sim run, ticks Items ")[1] > 0, "Items ticks line missing")
    t.ok(#pick_log(lines, "sim run, ticks Escapes ")[1] > 0, "Escapes ticks line missing")
    t.ok(#pick_log(lines, "sim run, ticks Dangerous ")[1] > 0, "Dangerous ticks line missing")
    t.ok(#pick_log(lines, "sim run, ticks Extreme ")[1] > 0, "Extreme ticks line missing")
    t.ok(#pick_log(lines, "sim run, use on: ")[1] > 0, "Use On line missing")

    local settings = pick_log(lines, "sim settings: ")[1]
    t.ok(settings, "machine-readable settings line missing")
    t.contains(settings, '"seed":321')
    t.contains(settings, '"walking":1')
    t.contains(settings, '"dashing":1')
    t.contains(settings, '"max_distance":60')
    t.contains(settings, '"dodge_arc":360')
    t.contains(settings, '"visible_only":false')
    t.contains(settings, '"unit_collision":false')
    t.contains(settings, '"avoid_turrets":["Guardians","Walkers","Patron"]')
    t.contains(settings, '"ability_sizes":true')
    t.contains(settings, '"scenarios":true')
    t.contains(settings, '"ticks":{')
    t.contains(settings, '"use_on":{')
  end)

  t.test("judged spells emit stable machine-readable records", function()
    local lines = run_once(321, 2000)
    local records = pick_log(lines, "sim record: ")
    t.ok(#records >= 2, "expected a record for each spawned spell")
    for _, rec in ipairs(records) do
      t.contains(rec, '"v":1')
      t.contains(rec, '"seed":321')
      t.contains(rec, '"spell":')
      t.contains(rec, '"result":')
      t.contains(rec, '"kind":')
      t.contains(rec, '"scenario":')
      t.contains(rec, '"sector":')
      t.contains(rec, '"warn":')
      t.contains(rec, '"mode":')
      t.matches(rec, '"result":"%a+"')
      t.ok(rec:find('"result":"hit"', 1, true) or rec:find('"result":"dodged"', 1, true)
        or rec:find('"result":"blocked"', 1, true), "unknown result in record: " .. rec)
    end
  end)

  t.test("same seed reproduces the same judgeable record sequence", function()
    local a = strip_run(pick_log(run_once(321, 3000), "sim record: "))
    local b = strip_run(pick_log(run_once(321, 4000), "sim record: "))
    t.ok(#a >= 2 and #b >= 2)
    t.eq(a, b, "same seed and settings must produce identical records")
    local c = strip_run(pick_log(run_once(654, 5000), "sim record: "))
    t.ok(table.concat(a) ~= table.concat(c), "a different seed should change the run")
  end)

  t.test("seed 0 picks and logs a seed that fits the slider", function()
    local lines = run_once(0, 6000)
    local first = pick_log(lines, "sim run: ")[1]
    local seed = first and tonumber(first:match("Seed (%d+)$"))
    t.ok(seed and seed >= 1 and seed <= 999999, "seed 0 must resolve to a slider-sized seed")
    local settings = pick_log(lines, "sim settings: ")[1]
    t.contains(settings, '"seed":' .. tostring(seed))
    local rec = pick_log(lines, "sim record: ")[1]
    t.contains(rec, '"seed":' .. tostring(seed))
  end)

  t.test("turning Ability Sizes and Scenarios off is recorded", function()
    local lines = run_once(123, 7000, {
      sp_sim_real = ctl(false), sp_sim_scenarios = ctl(false),
    })
    local input = pick_log(lines, "sim run, input: ")[1]
    t.contains(input, "Ability Sizes off")
    t.contains(input, "Scenarios off")
    local settings = pick_log(lines, "sim settings: ")[1]
    t.contains(settings, '"ability_sizes":false')
    t.contains(settings, '"scenarios":false')
    for _, rec in ipairs(pick_log(lines, "sim record: ")) do
      t.contains(rec, '"scenario":"normal"')
    end
  end)

  t.test("human-readable per-spell log line is preserved", function()
    local lines = run_once(321, 8000)
    local spell = pick_log(lines, "sim: ")[1]
    t.ok(spell, "human sim line missing")
    t.contains(spell, "warning; in it as it showed:")
    t.contains(spell, "answer ")
    t.ok(#pick_log(lines, "sim summary:") >= 1, "summary should still log")
  end)
end
