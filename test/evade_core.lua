-- Evade core behavior: lingering/growing areas, bounded Cover scoring, spot sampling and reach.
-- Each test loads the real evade modules against a private stub graph and restores package.loaded
-- before returning, so it is deterministic and does not leak into other specs.

return function(t)
  local function with_env(fn)
    local saved = {}
    for k, v in pairs(package.loaded) do
      if k == "utils.all" or k == "menu.controls" or k:match("^evade%.") then
        saved[k] = v
      end
    end
    for k in pairs(saved) do
      package.loaded[k] = nil
    end

    local old_path = package.path
    package.path = t.root .. "/?.lua;" .. package.path
    local old_hero = rawget(_G, "HERO_LIB")
    local old_utils = rawget(_G, "utils")
    local old_vector = rawget(_G, "Vector")

    local function ctl(v)
      return { Get = function() return v end, IsDown = function() return false end }
    end

    local CFG = {
      UNITS_PER_M = 100, HERO_R = 35, BODY_Z = 70, HEAD = 75, HERO_KEEP = 5,
      DEFAULTS = {
        sp_margin = 0, sp_react = 0.2, sp_replan = 0.15, sp_dodge_gap = 0.25,
        sp_parry_lead = 0.4, sp_escape_mode = 0, sp_escape_time = 0,
        sp_walk = 0, sp_dash = 0, sp_retreat = 0.5, sp_team = 0.5,
        sp_cover = 0.5, sp_momentum = 0.5,
      },
    }
    local S = { now = 10, rt = 10, zones = {}, me = "me", mods = {} }
    local env = { CFG = CFG, S = S, O = { x = 0, y = 0, z = 0 }, DEBUG = false, trace_calls = 0 }
    local U = {
      CFG = CFG, state = S,
      trace_line = function() return nil end,
      field = function(tbl, k) return tbl and tbl[k] end,
      log = function() end,
      try = function(_, k)
        if k == "get_origin" then
          return { x = env.O.x, y = env.O.y, z = env.O.z }
        end
        return nil
      end,
      handle = function(h) return h end,
      units = function() return {} end,
      find_ability = function() return nil end,
      EVADE_SPELLS = {},
    }
    env.U = U

    local ui = { sp_guard = ctl(true), sp_danger_only = nil, sp_aggro = nil }
    for k, v in pairs(CFG.DEFAULTS) do
      ui[k] = ctl(v)
    end
    env.ui = ui

    local function fraction_stub(a, b)
      env.trace_calls = env.trace_calls + 1
      if a.x == b.x and a.y == b.y and b.z < a.z then
        return 0.25 -- flat floor for search.floor_at
      end
      return 1
    end
    env.fraction = fraction_stub

    rawset(_G, "HERO_LIB", {
      get_health_percent = function() return 1 end,
      is_any_dashing = function() return false end,
      get_stamina = function() return 10 end,
      is_ability_ready = function() return true end,
      cast_ability = function() end,
    })
    rawset(_G, "utils", { find_nearest_fov_enemy = function() return nil end })
    rawset(_G, "Vector", function(x, y, z) return { x = x, y = y, z = z } end)

    package.loaded["utils.all"] = U
    package.loaded["menu.controls"] = {
      ui = ui,
      debugging = function() return env.DEBUG end,
    }
    package.loaded["evade.hero"] = {
      camera_yaw = function() return 0 end,
      stat = function() return nil end,
      speed_stat = function() return 0 end,
      pinned = function() return nil end,
      airborne = function() return false end,
      notify_stale = function() end,
      walk_speed = function() return 700, 1, nil end,
    }
    package.loaded["evade.keys"] = { CLICK_KEY = 1, sync_react = function() end }
    package.loaded["evade.casting"] = {
      wind_up = function() return 0 end,
      may_release = function() return false end,
    }
    package.loaded["evade.parry"] = {
      counter_down = function() return nil, "" end,
      counterspell = function() return nil, "no parry" end,
      log_counter = function() end,
    }

    local ok, err = pcall(function()
      local common = require("evade.common")
      common.fraction = fraction_stub
      env.common = common
      env.zones = require("evade.zones")
      env.hazards = require("evade.hazards")
      env.escape = require("evade.escape")
      env.search = require("evade.search")
    end)
    if ok then
      ok, err = pcall(fn, env)
    end

    local clear = {}
    for k in pairs(package.loaded) do
      if k == "utils.all" or k == "menu.controls" or k:match("^evade%.") then
        clear[#clear + 1] = k
      end
    end
    for _, k in ipairs(clear) do
      package.loaded[k] = nil
    end
    for k, v in pairs(saved) do
      package.loaded[k] = v
    end
    package.path = old_path
    rawset(_G, "HERO_LIB", old_hero)
    rawset(_G, "utils", old_utils)
    rawset(_G, "Vector", old_vector)

    if not ok then
      error(err, 0)
    end
  end

  local function upvalue(fn, name)
    local i = 1
    while true do
      local n, v = debug.getupvalue(fn, i)
      if not n then
        return nil
      end
      if n == name then
        return v
      end
      i = i + 1
    end
  end

  t.test("growing wave timing uses final effective radius and margin", function()
    with_env(function(env)
      local S, zones, common = env.S, env.zones, env.common
      S.now = 10
      common.tuning.margin = 0
      local wave = { kind = "circle", x = 0, y = 0, z = 0, r = 500, at = 11, grow = 500 }
      t.near(zones.time_left(wave, { x = 0, y = 0, z = 0 }), 0, 1e-6,
        "wave starts at the centre r/grow before at")
      t.near(zones.time_left(wave, { x = 490, y = 0, z = 0 }), 0.98, 1e-6,
        "wave reaches the edge at at")

      common.tuning.margin = 50
      t.eq(zones.time_left(wave, { x = 560, y = 0, z = 0 }), false,
        "outside the final effective radius the wave never reaches you")
      t.near(zones.time_left(wave, { x = 540, y = 0, z = 0 }), 0.98, 1e-6,
        "margin extends the effective wave radius")
    end)
  end)

  t.test("past-hit areas keep danger only when they may linger", function()
    with_env(function(env)
      local S, zones, common = env.S, env.zones, env.common
      S.now = 10
      S.zones = {
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 9, lingers = false },
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 9, lingers = true },
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 9 },
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 10 },
        { kind = "target", x = 0, y = 0, z = 0, r = 100, at = 9 },
      }
      common.frame.aside, common.frame.zones, common.frame.targets = {}, {}, {}
      zones.pick_zones()
      t.eq(#common.frame.zones, 3, "lingering, untagged past and just-at-hit circles stay")
      t.eq(#common.frame.targets, 1, "target area stays until its own end")
      for _, zn in ipairs(common.frame.zones) do
        t.ok(zn.lingers ~= false, "a past lingers=false blast is dropped")
      end

      common.tuning.margin = 0
      common.frame.zones = {
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 9, lingers = true },
      }
      local hot, hit = zones.threat({ x = 0, y = 0, z = 0 })
      t.eq(hot, true, "past lingering area is still dangerous")
      t.eq(hit, nil, "past lingering area has no hit to time")
      t.eq(zones.answers({ x = 0, y = 0, z = 0 }, false, "items", 1, false, 1, 0), false,
        "past lingering area does not justify a dangerous-floor resource")
      t.eq(zones.answers({ x = 0, y = 0, z = 0 }, false, "items", nil, false, nil, 0), true,
        "it still counts when no floor is required")
      common.frame.zones = {}
      t.eq(zones.answers({ x = 0, y = 0, z = 0 }, false, "items", nil, false, nil, 0), true,
        "nothing left returns true with no floor")
      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 15 } }
      t.eq(zones.answers({ x = 0, y = 0, z = 0 }, false, "items", 1, false, 1, 0), false,
        "a hit after the block span is skipped")
    end)
  end)

  t.test("Cover tracing is bounded and seen() is memoized per frame", function()
    with_env(function(env)
      local S, hazards = env.S, env.hazards
      S.now = 20
      env.trace_calls = 0
      hazards.around.weight = { retreat = 0, team = 0, cover = 1, momentum = 0 }
      hazards.around.home, hazards.around.lean = nil, nil
      hazards.around.friends = {}
      hazards.around.eyes = { Vector(100, 100, 100) }
      hazards.seen({ x = 10, y = 10, z = 0 })
      t.eq(env.trace_calls, 1, "first sight trace")
      hazards.seen({ x = 10, y = 10, z = 0 })
      t.eq(env.trace_calls, 1, "same spot reuses this frame's sight result")

      local full = hazards.spot_score({ x = 10, y = 10, z = 0 })
      local skipped = hazards.spot_score({ x = 10, y = 10, z = 0 }, 0)
      t.ok(full > 0, "seen spot adds Cover cost")
      t.eq(skipped, 0, "a spot whose base score cannot beat the bound skips Cover tracing")
      local with_parts = hazards.spot_score({ x = 10, y = 10, z = 0 }, 0, {})
      t.eq(with_parts, full, "Debug parts still score Cover")

      S.now = 21
      env.trace_calls = 0
      local bounded = hazards.spot_score({ x = 10, y = 10, z = 0 }, 1000)
      t.eq(bounded, full, "bound that can win traces and returns the full score")
      t.eq(env.trace_calls, 1, "winning candidate traced once")

      S.now = 22
      env.trace_calls = 0
      local equal = hazards.spot_score({ x = 10, y = 10, z = 0 }, 0)
      t.eq(equal, 0, "base equal to the bound cannot improve on Cover")
      t.eq(env.trace_calls, 0, "equality skips Cover tracing")
    end)
  end)

  t.test("exit_along distinguishes never-in from still-inside; way_out handles deadlines", function()
    with_env(function(env)
      local S, common, escape = env.S, env.common, env.escape
      local exit_along = upvalue(escape.way_out, "exit_along")
      t.ok(exit_along ~= nil, "exit_along local exposed through way_out")
      S.now = 30
      common.tuning.margin = 0
      local z = { kind = "circle", x = 0, y = 0, z = 0, r = 100 }
      t.eq(exit_along(z, { { x = 300, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }), 0,
        "never inside")
      t.near(exit_along(z, { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }), 100, 5.1,
        "walks out at the edge")
      t.eq(exit_along(z, { { x = 200, y = 0, z = 0 }, { x = 0, y = 0, z = 0 } }), nil,
        "enters and ends inside is never out")
      t.eq(exit_along(z, {
        { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 }, { x = 0, y = 0, z = 0 },
      }), nil, "exits then re-enters and ends inside is never out")
      t.near(exit_along(z, {
        { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 }, { x = 300, y = 0, z = 0 },
      }), 100, 5.1, "exits and stays out")

      common.frame.zones = { z }
      local _, ok_end = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 50, y = 0, z = 0 } }, 1000)
      t.eq(ok_end, false, "path ending inside the area cannot get out")
      common.frame.zones = {}

      common.frame.zones = {
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 29, lingers = true },
      }
      local out, ok, slack = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }, 1000)
      t.ok(out > 0.1 and ok == true and slack == math.huge,
        "past deadline still exits, is ok and charges no slack")

      S.now = 30
      common.tuning.react = 0.1
      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 30.5 } }
      local out2, ok2, slack2 = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }, 1000)
      t.near(out2, 0.2, 1e-6)
      t.eq(ok2, true)
      t.near(slack2, 0.3, 1e-6)
      local _, ok3 = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }, 100)
      t.eq(ok3, false, "too slow misses a future deadline")

      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 29, grow = 100 } }
      local _, ok4, slack4 = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }, 1000)
      t.ok(ok4 == true and slack4 == math.huge, "past growing wave is deadline-less")

      S.now = 30
      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 31, grow = 100 } }
      local out5, ok5 = escape.way_out({ x = 0, y = 0, z = 0 },
        { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } }, 1000)
      t.ok(ok5 == true and out5 < 1, "future growing wave uses its edge deadline")
    end)
  end)

  t.test("flight_late keeps past lingering areas as needing a flight", function()
    with_env(function(env)
      local S, common, escape = env.S, env.common, env.escape
      local flight_late = upvalue(upvalue(escape.blink_out, "spell_out"), "flight_late")
      t.ok(flight_late ~= nil, "flight_late local exposed")
      S.now = 40
      local sp = { name = "Flight", cast = 0.1 }
      local o = { x = 0, y = 0, z = 0 }
      common.frame.zones = {
        { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 39, lingers = true },
      }
      t.eq(flight_late(sp, o, false, nil), nil, "past lingering area still needs flight")
      common.frame.zones = {}
      t.matches(flight_late(sp, o, false, nil) or "", "nothing left")
      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 40.05 } }
      t.matches(flight_late(sp, o, false, nil) or "", "flies in")
    end)
  end)

  t.test("blink and dash spots sample tighter angles and multiple radii", function()
    with_env(function(env)
      local S, common, hazards, escape = env.S, env.common, env.hazards, env.escape
      hazards.around.weight = { retreat = 0, team = 0, cover = 0, momentum = 0 }
      hazards.around.eyes = {}
      hazards.around.hazards = {}
      hazards.around.home, hazards.around.lean, hazards.around.toward = nil, nil, nil
      hazards.around.friends = {}
      common.tuning.margin = 0
      common.frame.zones, common.frame.aside, common.frame.targets = {}, {}, {}
      S.now = 50

      local spell_out = upvalue(escape.blink_out, "spell_out")
      local blink_spot = upvalue(spell_out, "blink_spot")
      local dash_spot = upvalue(spell_out, "dash_spot")
      local blink_radii = upvalue(blink_spot, "blink_radii")
      local dirs_for = upvalue(blink_spot, "dirs_for")
      t.ok(blink_spot and dash_spot and blink_radii and dirs_for, "sampling locals exposed")

      local radii = blink_radii(1000)
      t.eq(#radii, 3)
      t.near(radii[1], 400, 1e-6)
      t.near(radii[#radii], 1000, 1e-6)
      local short = blink_radii(30)
      t.ok(#short == 1 and short[1] == 30, "short blink uses one radius")
      t.eq(dirs_for(500), 16, "short ring minimum directions")
      t.eq(dirs_for(1400), 40, "long ring direction cap")
      t.ok(dirs_for(1000) > 16, "longer ring samples more angles")

      local sp = { range = 10, solid = false, dur = 0.5, cast = 0, name = "Blink", key = "x" }
      local spot = blink_spot(sp, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 }, nil)
      t.ok(spot ~= nil, "blink finds a spot")
      local d = math.sqrt(spot.x ^ 2 + spot.y ^ 2)
      t.near(d, 380, 1e-6, "inner radius can win when it is nearer the goal")

      common.frame.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 100, at = 60 } }
      local dspot = dash_spot({ range = 6, dur = 0.25, cast = 0, name = "Dash", key = "d" },
        { x = 0, y = 0, z = 0 }, { x = 300, y = 0, z = 0 })
      t.ok(dspot ~= nil and dspot.time and dspot.time > 0, "ability dash finds a clear spot")
      common.frame.zones = {}

      S.now = 51
      hazards.around.weight = { retreat = 0.5, team = 0, cover = 1, momentum = 0.5 }
      hazards.around.home = { x = -1, y = 0 }
      hazards.around.lean = { x = 0, y = 1 }
      hazards.around.eyes = { Vector(0, 0, 100) }
      local with_cover = blink_spot(sp, { x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 }, nil)
      t.ok(with_cover ~= nil and with_cover.x ~= nil, "blink scores with Cover active")
    end)
  end)

  t.test("dynamic reach escapes wide rings and detour_for scales with it", function()
    with_env(function(env)
      local S, common, hazards, search = env.S, env.common, env.hazards, env.search
      common.tuning.react = 0.1
      common.tuning.margin = 0
      common.frame.zones, common.frame.aside = {}, {}
      hazards.around.eyes, hazards.around.hazards = {}, {}
      hazards.around.home, hazards.around.lean, hazards.around.toward =
        nil, nil, nil
      hazards.around.friends = {}
      hazards.around.weight = { retreat = 0, team = 0, cover = 0, momentum = 0 }

      t.eq(search.reach_for({ x = 0, y = 0, z = 0 }, 1, 700), 18,
        "reach grows from hit time and walk speed")
      local wide_ring = { kind = "circle", x = 0, y = 0, z = 0, r = 800, at = 60 }
      common.frame.zones = { wide_ring }
      t.eq(search.reach_for({ x = 0, y = 0, z = 0 }, nil, 700), 22,
        "wide ring expands reach to its edge")
      t.eq(search.reach_for({ x = 0, y = 0, z = 0 }, 999, 7000), common.MAX_REACH,
        "reach caps at MAX_REACH")

      local narrow = search.search({ x = 0, y = 0, z = 0 }, 14)
      t.eq(narrow.goal, nil, "base reach cannot escape a 16 m ring")
      t.eq(narrow.near, nil)
      local wide = search.search({ x = 0, y = 0, z = 0 }, 22)
      t.ok(wide.goal ~= nil and wide.goal.hot == false, "dynamic reach finds the wide-ring goal")
      t.eq(wide.reach, 22)

      local detour_for = upvalue(search.search, "detour_for")
      t.ok(detour_for ~= nil, "detour_for exposed")
      hazards.around.toward = { x = 1000, y = 0 }
      t.eq(detour_for({ x = 0, y = 0, z = 0 }, 22), 14, "aggressive detour")
      hazards.around.toward = nil
      hazards.around.hazards = { { x = 0, y = 0, r = 2000 } }
      t.eq(detour_for({ x = 0, y = 0, z = 0 }, 22), 4,
        "huge turret inside dynamic reach uses the shallow detour")
    end)
  end)
end
