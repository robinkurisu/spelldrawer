-- simulator/handlers integration: logged seeds, complete settings logging, JSON settings and
-- per-spell machine records, without a game client or extra menu settings.

return function(t)
  local U = require("utils.all")
  local ui = require("menu.controls").ui
  local CFG = U.CFG
  local handlers = require("simulator.handlers")
  local S = U.state
  local M = CFG.UNITS_PER_M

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

  local function reset_ui(on, overrides)
    for k in pairs(ui) do ui[k] = nil end
    ui.sp_sim = ctl(on)
    ui.sp_sim_rate = ctl(100.0) -- one wave per run
    ui.sp_sim_burst = ctl(2)
    ui.sp_sim_warn = ctl(0.5)
    ui.sp_sim_board = ctl(false)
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

  local function with_clock(wall, fn)
    local saved = os.time
    os.time = function() return wall end
    local ok, a, b = pcall(fn)
    os.time = saved
    if not ok then
      error(a, 2)
    end
    return a, b
  end

  local function run_once(base, overrides)
    reset_ui(true, overrides)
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

  local function logged_seed(lines)
    local first = pick_log(lines, "sim run: ")[1]
    return first and tonumber(first:match("Seed (%d+)$"))
  end

  t.test("a run logs its internally picked seed, every setting and a settings JSON line", function()
    local lines = with_clock(123456, function() return run_once(1000) end)
    local seed = logged_seed(lines)
    t.ok(seed and seed >= 1 and seed <= 999999, "the logged seed must fit the internal range")
    local first = pick_log(lines, "sim run: ")[1]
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
    t.contains(settings, '"seed":' .. tostring(seed))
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
    local lines = with_clock(223456, function() return run_once(2000) end)
    local seed = logged_seed(lines)
    local records = pick_log(lines, "sim record: ")
    t.ok(#records >= 2, "expected a record for each spawned spell")
    for _, rec in ipairs(records) do
      t.contains(rec, '"v":1')
      t.contains(rec, '"seed":' .. tostring(seed))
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

  t.test("the same clock and tick reproduce the same record sequence", function()
    local function records(base, wall)
      return with_clock(wall, function()
        return strip_run(pick_log(run_once(base), "sim record: "))
      end)
    end
    local a = records(3000, 323456)
    local b = records(3000, 323456)
    t.ok(#a >= 2 and #b >= 2)
    t.eq(a, b, "same seed and settings must produce identical records")
    local c = records(3100, 323456)
    t.ok(table.concat(a) ~= table.concat(c), "a different seed should change the run")
  end)

  t.test("seed defaults internally to a fresh clock seed, with no menu slider", function()
    t.eq(CFG.DEFAULTS.sp_sim_seed, 0, "internal seed default must stay 0")
    local lines = run_once(6000)
    t.eq(ui.sp_sim_seed, nil, "there is no Seed control")
    local seed = logged_seed(lines)
    t.ok(seed and seed >= 1 and seed <= 999999, "seed 0 must resolve to a valid seed")
    local settings = pick_log(lines, "sim settings: ")[1]
    t.contains(settings, '"seed":' .. tostring(seed))
  end)

  t.test("ability sizes and scenarios stay on internally without menu controls", function()
    t.eq(CFG.DEFAULTS.sp_sim_real, true, "ability sizes must default on internally")
    t.eq(CFG.DEFAULTS.sp_sim_scenarios, true, "scenarios must default on internally")
    local lines = run_once(7000)
    t.eq(ui.sp_sim_real, nil, "there is no Ability Sizes control")
    t.eq(ui.sp_sim_scenarios, nil, "there is no Scenarios control")
    local input = pick_log(lines, "sim run, input: ")[1]
    t.contains(input, "Ability Sizes on")
    t.contains(input, "Scenarios on")
    local settings = pick_log(lines, "sim settings: ")[1]
    t.contains(settings, '"ability_sizes":true')
    t.contains(settings, '"scenarios":true')
  end)

  t.test("human-readable per-spell log line is preserved", function()
    local lines = run_once(8000)
    local spell = pick_log(lines, "sim: ")[1]
    t.ok(spell, "human sim line missing")
    t.contains(spell, "warning; in it as it showed:")
    t.contains(spell, "answer ")
    t.ok(#pick_log(lines, "sim summary:") >= 1, "summary should still log")
  end)
end
