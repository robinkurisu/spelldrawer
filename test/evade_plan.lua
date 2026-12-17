-- Evade plan behavior: stale motion resets, quick-dash exit slack, dynamic reach through update,
-- and conservative standing-plan invalidation. Each test loads the real planner against a private
-- stub graph and restores package.loaded before returning.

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
    local S = { now = 100, rt = 100, zones = {}, me = "me", mods = {} }
    local env = {
      CFG = CFG, S = S, O = { x = 0, y = 0, z = 0 }, DEBUG = false,
      note_calls = 0, dash_calls = 0, dash_spot_ok = true, walk_ui = 1, dash_ui = 0,
    }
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
    ui.sp_walk = { Get = function() return env.walk_ui end, IsDown = function() return false end }
    ui.sp_dash = { Get = function() return env.dash_ui end, IsDown = function() return false end }
    env.ui = ui

    local function fraction_stub(a, b)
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
    package.loaded["evade.debuglog"] = {
      plan_log_due = function() return false end,
      mark_logged = function() end,
      note_areas = function() env.note_calls = env.note_calls + 1 end,
      log_health_loss = function() return 1 end,
      log_dash_check = function() end,
      log_stats = function() end,
      log_dodge_over = function() end,
      log_block = function() end,
      log_given_up = function() end,
      log_spell_change = function() end,
      log_plan = function() end,
    }

    local ok, err = pcall(function()
      local common = require("evade.common")
      common.fraction = fraction_stub
      env.common = common
      env.zones = require("evade.zones")
      env.hazards = require("evade.hazards")
      env.escape = require("evade.escape")
      env.search = require("evade.search")

      -- the planner captures these when loaded; keep decisions deterministic in these tests
      env.escape.dash_out = function(o, hit, goal)
        env.dash_calls = env.dash_calls + 1
        if not env.dash_spot_ok then
          return nil, "stub no dash"
        end
        return { x = env.O.x + 300, y = env.O.y, z = env.O.z, time = 0.2, dur = 0.25, v = 700 }
      end
      env.escape.blink_out = function() return nil, "stub no blink" end
      env.plan = require("evade.plan")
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

  t.test("sample_run resets stale track and rejects impossible speed", function()
    with_env(function(env)
      local S, frame = env.S, env.common.frame
      local sample_run = upvalue(env.plan.update, "sample_run")
      t.ok(sample_run ~= nil, "sample_run exposed")

      S.now, S.rt = 100, 100
      frame.track, frame.motion = nil, nil
      sample_run({ x = 0, y = 0, z = 0 })
      sample_run({ x = 70, y = 0, z = 0 })
      S.rt, S.now = 100.2, 100.2
      sample_run({ x = 140, y = 0, z = 0 })
      t.ok(frame.motion ~= nil, "valid run samples motion")
      t.near(frame.motion.x, 700, 1e-6)

      S.rt, S.now = 100.4, 100.4
      sample_run({ x = 100140, y = 0, z = 0 })
      t.eq(frame.motion, nil, "impossible speed is rejected")
      t.near(frame.track.x, 100140, 1e-6)

      S.now, S.rt = 102, 102
      sample_run({ x = 200, y = 0, z = 0 })
      t.eq(frame.motion, nil, "game-time gap resets")
      t.near(frame.track.x, 200, 1e-6)

      S.now, S.rt = 104, 102.2
      sample_run({ x = 200, y = 0, z = 0 })
      t.eq(frame.motion, nil, "wall-clock gap resets")

      sample_run(nil)
      t.eq(frame.track, nil, "no origin clears stale track")
      t.eq(frame.motion, nil)
    end)
  end)

  t.test("note_areas is called only in Debug Mode", function()
    with_env(function(env)
      local S, frame = env.S, env.common.frame
      S.dodge, S.now, S.rt = nil, 200, 200
      frame.track, frame.motion = nil, nil
      S.zones = {}
      env.hazards.around.hazards, env.hazards.around.eyes = {}, {}
      env.hazards.around.home, env.hazards.around.lean, env.hazards.around.toward = nil, nil, nil

      env.note_calls = 0
      env.DEBUG = false
      env.plan.update()
      t.eq(env.note_calls, 0, "Debug Mode off skips note_areas")

      env.DEBUG = true
      S.now, S.rt = 201, 201
      env.plan.update()
      t.eq(env.note_calls, 1, "Debug Mode on feeds note_areas")
    end)
  end)

  t.test("standing plans invalidate on zones, earlier hits and unsafe paths with hysteresis", function()
    with_env(function(env)
      local S, O, common = env.S, env.O, env.common
      local plan_stands = upvalue(env.plan.update, "plan_stands")
      local zone_sig = upvalue(plan_stands, "zone_sig")
      t.ok(plan_stands and zone_sig, "plan standing internals exposed")

      local function reset_stand(zone)
        S.now, S.rt = 300, 300
        O.x, O.y, O.z = 0, 0, 0
        S.me = "me"
        S.zones = zone and { zone } or {}
        common.frame.zones = zone and { zone } or {}
        common.frame.aside, common.frame.targets = {}, {}
        common.frame.walk, common.frame.dash = true, true
        common.tuning.react = 0.2
        common.tuning.margin = 0
        common.tuning.replan = 10
      end

      local ring = { kind = "circle", x = 0, y = 0, z = 0, r = 70, at = 310, danger = 1 }
      local o0 = { x = 0, y = 0, z = 0 }
      local goal0 = { x = 80, y = 0, z = 0, from = { x = 0, y = 0, z = 0 } }
      reset_stand(ring)
      local p0 = {
        mode = "walk", goal = goal0, path = { { x = 0, y = 0, z = 0 }, goal0 },
        at = S.now, t = 10, hit_at = S.now + 10, sig = zone_sig(),
      }
      t.eq(plan_stands(p0, 10, o0), true, "fresh plan stands")

      local move_zone = { kind = "circle", x = 0, y = 0, z = 0, r = 70, at = S.now + 0.425 }
      common.frame.zones = { move_zone }
      local p_move = {
        mode = "walk", goal = goal0, path = { { x = 0, y = 0, z = 0 }, goal0 },
        at = S.now, t = 0.425, hit_at = S.now + 0.425, sig = zone_sig(),
      }
      t.eq(plan_stands(p_move, 0.425, { x = 30, y = 0, z = 0 }), true,
        "moved walk revalidates its remaining path")
      common.frame.zones = { ring }
      p0.sig = zone_sig()

      ring.x = 1
      t.eq(plan_stands(p0, 10, o0), true, "drift inside the signature quantum keeps the plan")

      ring.x = -25
      t.eq(plan_stands(p0, 10, o0), true, "zone change waits through SIG_GRACE")
      S.now = 300.12
      t.eq(plan_stands(p0, 10, o0), false, "zone change invalidates after SIG_GRACE")

      reset_stand(ring)
      p0.at, p0.sig, p0.hit_at = S.now, zone_sig(), S.now + 5
      t.eq(plan_stands(p0, 4, o0), false, "an earlier hit invalidates immediately")

      reset_stand(ring)
      p0.at, p0.sig, p0.hit_at = S.now, zone_sig(), S.now + 10
      common.frame.zones = { { kind = "circle", x = 80, y = 0, z = 0, r = 20, at = 310 } }
      t.eq(plan_stands(p0, 10, o0), false, "unsafe goal invalidates")

      reset_stand({ kind = "circle", x = 100, y = 0, z = 0, r = 50, at = 300.1 })
      common.frame.zones = { { kind = "circle", x = 100, y = 0, z = 0, r = 50, at = 300.1 } }
      local p_far = {
        mode = "walk", goal = { x = 200, y = 0, z = 0, from = { x = 0, y = 0, z = 0 } },
        path = { { x = 0, y = 0, z = 0 }, { x = 200, y = 0, z = 0 } },
        at = S.now, t = 0.1, hit_at = S.now + 0.1, sig = zone_sig(),
      }
      t.eq(plan_stands(p_far, 0.1, o0), false, "unsafe path invalidates")
    end)
  end)

  t.test("dynamic reach lets the planner walk out of a wide ring", function()
    with_env(function(env)
      local S, O, common = env.S, env.O, env.common
      O.x, O.y, O.z = 0, 0, 0
      S.me = "me"
      S.dodge, S.now, S.rt = nil, 400, 400
      common.frame.track, common.frame.motion = nil, nil
      common.tuning.react = 0.2
      common.tuning.margin = 0
      common.tuning.replan = 0.15
      common.frame.zones = {}
      env.hazards.around.hazards, env.hazards.around.eyes = {}, {}
      env.hazards.around.home, env.hazards.around.lean, env.hazards.around.toward = nil, nil, nil
      env.hazards.around.friends = {}
      local wide = { kind = "circle", x = 0, y = 0, z = 0, r = 800, at = 405, danger = 4 }
      S.zones = { wide }
      env.walk_ui = 1
      env.dash_spot_ok = true

      env.plan.update()
      local p = S.dodge
      t.ok(p and p.mode == "walk", "wide ring is walked out")
      t.ok(p.goal and math.sqrt(p.goal.x ^ 2 + p.goal.y ^ 2) >= 800,
        "goal is outside the wide ring")
      t.eq(p.reach, 32, "search reach expanded to the wide-ring cap")
    end)
  end)

  t.test("quick dash uses exit slack rather than full path length", function()
    with_env(function(env)
      local S, O, common = env.S, env.O, env.common
      local function run_quick(hit_in)
        O.x, O.y, O.z = 0, 0, 0
        S.me = "me"
        S.dodge, S.now, S.rt = nil, 500, 500
        common.frame.track, common.frame.motion = nil, nil
        common.tuning.react = 0.2
        common.tuning.margin = 0
        common.frame.zones = {}
        env.hazards.around.hazards, env.hazards.around.eyes = {}, {}
        env.hazards.around.home, env.hazards.around.lean, env.hazards.around.toward = nil, nil, nil
        env.hazards.around.friends = {}
        S.zones = {
          { kind = "circle", x = 0, y = 0, z = 0, r = 70, at = S.now + hit_in, danger = 4 },
        }
        env.walk_ui, env.dash_ui = 1, 1
        env.dash_calls = 0
        env.dash_spot_ok = true
        env.plan.update()
        return S.dodge, env.dash_calls
      end

      -- exit time = 0.2 reaction + 70/700 = 0.30; hit at 0.425 leaves 0.125 s slack (> 0.12)
      -- though the 80-unit goal path reads as 0.314 s + 0.12 > 0.425
      local p_walk, calls_walk = run_quick(0.425)
      t.ok(p_walk and p_walk.mode == "walk", "enough exit slack keeps the walk")
      t.eq(calls_walk, 0, "dash_out is not called with enough exit slack")

      local p_dash, calls_dash = run_quick(0.35)
      t.ok(p_dash and p_dash.mode == "dash", "under WALK_SLACK exit slack quick-dashes")
      t.eq(calls_dash, 1, "quick dash evaluates dash_out once")
    end)
  end)

  t.test("past lingering area still yields a walk rather than none", function()
    with_env(function(env)
      local S, O, common = env.S, env.O, env.common
      O.x, O.y, O.z = 0, 0, 0
      S.me = "me"
      S.dodge, S.now, S.rt = nil, 600, 600
      common.frame.track, common.frame.motion = nil, nil
      common.tuning.react = 0.2
      common.tuning.margin = 0
      common.frame.zones = {}
      env.hazards.around.hazards, env.hazards.around.eyes = {}, {}
      env.hazards.around.home, env.hazards.around.lean, env.hazards.around.toward = nil, nil, nil
      env.hazards.around.friends = {}
      S.zones = {
        { kind = "circle", x = 0, y = 0, z = 0, r = 70, at = 599, lingers = true, danger = 4 },
      }
      env.walk_ui = 1
      env.dash_spot_ok = false

      env.plan.update()
      t.ok(S.dodge and S.dodge.mode == "walk", "past lingering area is walked out, not none")
    end)
  end)
end
