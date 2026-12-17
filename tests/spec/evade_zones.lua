-- evade/zones: shape containment, danger levels, answer floors, timing, threat/dire checks, and
-- sorting the drawn areas into to-leave, targeted and set-aside lists.

return function(t)
  local U = require("utils.all")
  local S = U.state
  local CFG = U.CFG

  local function with_zones(fn)
    local saved = {
      zones = package.loaded["evade.zones"],
      menu = package.loaded["menu.controls"],
      common = package.loaded["evade.common"],
      hero = rawget(_G, "HERO_LIB"),
    }
    package.loaded["evade.zones"] = nil
    local old_me, old_now = S.me, S.now

    local frame = { zones = {}, targets = {}, aside = {}, low_health = false }
    local tuning = { margin = 0 }
    local guards = { Lines = true, Cones = true, Circles = true, Walls = true }
    local ui = { sp_danger_only = nil }
    local env = { frame = frame, tuning = tuning, guards = guards, ui = ui }

    package.loaded["menu.controls"] = { ui = ui, debugging = function() return false end }
    package.loaded["evade.common"] = {
      tuning = tuning,
      frame = frame,
      ticked = function(menu, item)
        if menu == "sp_guard" then
          return guards[item] ~= false
        end
        return true
      end,
    }
    rawset(_G, "HERO_LIB", {
      get_health_percent = function() return 1 end,
      is_same_team = function() return false end,
    })

    local ok, zones = pcall(require, "evade.zones")
    if ok then
      env.zones = zones
      ok, zones = pcall(fn, zones, env)
    end

    S.me, S.now = old_me, old_now
    rawset(_G, "HERO_LIB", saved.hero)
    package.loaded["evade.zones"] = saved.zones
    package.loaded["menu.controls"] = saved.menu
    package.loaded["evade.common"] = saved.common
    if not ok then
      error(zones, 0)
    end
  end

  local function circle(over)
    local zn = { kind = "circle", x = 0, y = 0, z = 0, r = 100 }
    for k, v in pairs(over or {}) do zn[k] = v end
    return zn
  end

  t.test("inside handles circles, cones, lanes, margins and height", function()
    with_zones(function(zones, env)
      env.tuning.margin = 0
      local c = circle()
      t.eq(zones.inside(c, 0, 0, 0), true)
      t.eq(zones.inside(c, 50, 0, 0), true)
      t.eq(zones.inside(c, 100, 0, 0), false)
      t.eq(zones.inside(c, 105, 0, 0), false)
      env.tuning.margin = 10
      t.eq(zones.inside(c, 105, 0, 0), true, "margin widens the area")
      t.eq(zones.inside(c, 111, 0, 0), false)
      t.eq(zones.inside(c, 0, 0, 140), true)
      t.eq(zones.inside(c, 0, 0, 200), false, "another floor is out of reach")
      env.tuning.margin = 0

      local cone = { kind = "cone", x = 0, y = 0, z = 0, r = 100, yaw = 0, half = math.rad(30) }
      t.eq(zones.inside(cone, 50, 0, 0), true)
      t.eq(zones.inside(cone, 50, 10, 0), true)
      t.eq(zones.inside(cone, 0, 50, 0), false, "outside the cone's angle")
      t.eq(zones.inside({ kind = "cone", x = 0, y = 0, z = 0, r = 100, yaw = 0, half = math.rad(30),
        near = 40 }, 20, 0, 0), false, "near cuts the tip off")
      t.eq(zones.inside({ kind = "cone", x = 0, y = 0, z = 0, r = 100, yaw = 0, half = math.rad(30),
        near = 40 }, 60, 0, 0), true)

      local lane = { kind = "lane", x = 0, y = 0, z = 0, bx = 100, by = 0, bz = 0, r = 10 }
      t.eq(zones.inside(lane, 50, 5, 0), true)
      t.eq(zones.inside(lane, 50, 15, 0), false)
      t.eq(zones.inside(lane, 105, 0, 0), true, "a lane reaches its radius past the end")
      t.eq(zones.inside(lane, 150, 0, 0), false, "a lane does not extend far past its box")
      t.eq(zones.inside({ kind = "lane", x = 0, y = 0, z = 0, bx = 100, by = 100, bz = 100, r = 10 },
        50, 50, 50), true, "lane height follows its slope")
    end)
  end)

  t.test("reach_over reports the height an area covers over your feet", function()
    with_zones(function(zones)
      t.near(zones.reach_over(circle(), { x = 0, y = 0, z = 0 }), 150)
      t.near(zones.reach_over(circle({ top = 80 }), { x = 0, y = 0, z = 50 }), 30)
      t.near(zones.reach_over(circle({ top = 80 }), { x = 0, y = 0, z = 100 }), -20, 1e-6,
        "an area whose top is below your feet reaches negative height")
      local lane = { kind = "lane", x = 0, y = 0, z = 0, bx = 100, by = 0, bz = 100, r = 10, top = 20 }
      t.near(zones.reach_over(lane, { x = 50, y = 0, z = 0 }), 70)
    end)
  end)

  t.test("level applies marked, deadly and low-health adjustments", function()
    with_zones(function(zones, env)
      env.frame.low_health = false
      t.eq(zones.level(circle()), 1)
      t.eq(zones.level(circle({ danger = 3 })), 3)
      t.eq(zones.level(circle({ danger = 3, marked = true })), 4)
      t.eq(zones.level(circle({ danger = 5, marked = false })), 3)
      t.eq(zones.level(circle({ danger = 4, deadly = true })), 5)
      t.eq(zones.level(circle({ danger = 5, deadly = false })), 4)

      env.frame.low_health = true
      t.eq(zones.level(circle({ danger = 2 })), 2)
      t.eq(zones.level(circle({ danger = 3 })), 4, "low health raises 3 to dangerous")
      t.eq(zones.level(circle({ danger = 4 })), 5, "low health raises 4 to deadly")
      t.eq(zones.level(circle({ danger = 5 })), 5)

      env.frame.low_health = false
      t.eq(zones.rank(circle({ danger = 3, cc = true })), 7)
      t.eq(zones.rank(circle({ danger = 4 })), 8)
    end)
  end)

  t.test("less removes the areas a plan gave up by shape and spot", function()
    with_zones(function(zones)
      local a = circle({ x = 0, y = 0, r = 100 })
      local b = { kind = "cone", x = 0, y = 0, z = 0, r = 100, yaw = 0, half = 0.5 }
      local c = circle({ x = 500, y = 0, r = 100 })
      local gave = { circle({ x = 30, y = 0, r = 100 }) } -- within 1 m, same radius band
      local left = zones.less({ a, b, c }, gave)
      t.eq(#left, 2)
      t.eq(left[1], b)
      t.eq(left[2], c, "a different kind or far spot is kept")
      t.eq(#zones.less({ a, b, c }, {}), 3)
    end)
  end)

  t.test("answers applies list, danger, cc and timing rules to areas and targets", function()
    with_zones(function(zones, env)
      S.now = 100
      local o = { x = 0, y = 0, z = 0 }
      local out = { x = 500, y = 0, z = 0 }
      env.frame.zones = { circle({ at = 105, danger = 4, cc = true, items = true }) }
      env.frame.targets = { circle({ kind = "target", at = 104, danger = 4, cc = false, items = true }) }

      t.eq(zones.answers(o, false, "items", nil, false, nil, nil), true)
      t.eq(zones.answers(o, false, "items", 5, false, nil, nil), false, "danger floor rejects")
      t.eq(zones.answers(o, false, "items", nil, true, nil, nil), true, "cc required and present")
      env.frame.zones[1].cc = false
      t.eq(zones.answers(o, false, "items", nil, true, nil, nil), false, "cc required but absent")
      env.frame.zones[1].escape = false
      t.eq(zones.answers(o, false, "escape", nil, false, nil, nil), false, "unticked in its list")
      env.frame.zones[1].escape = nil
      env.frame.zones[1].items = false
      t.eq(zones.answers(o, false, "items", nil, false, nil, nil), false, "unticked Items list")
      env.frame.zones[1].items = true

      t.eq(zones.answers(out, false, "items", nil, false, nil, nil), true, "nothing around you")
      t.eq(zones.answers(out, false, "items", 4, false, nil, nil), false,
        "a floor still needs an area to answer")
      t.eq(zones.answers(out, false, "items", nil, true, nil, nil), false,
        "cc still needs an area to answer")

      t.eq(zones.answers(out, true, "items", nil, false, nil, nil), true, "targeted uses frame.targets")
      env.frame.targets[1].items = false
      t.eq(zones.answers(out, true, "items", nil, false, nil, nil), false, "targeted list unticked")

      env.frame.targets = {}
      env.frame.zones = { circle({ at = 90, items = false }) }
      t.eq(zones.answers(o, false, "items", nil, false, 10, nil), true,
        "an area whose hit already landed is skipped when timing the answer")
      env.frame.zones = { circle({ at = 120, items = false }) }
      t.eq(zones.answers(o, false, "items", nil, false, 10, 5), true,
        "a hit beyond the block window is skipped")
      t.eq(zones.answers(o, false, "items", nil, false, 10, 20), false,
        "a hit inside the block window counts")

      env.frame.zones = {}
      t.eq(zones.answers(o, false, "items", nil, false, nil, nil), true,
        "no area lets an escape with no floor go")
      t.eq(zones.answers(o, false, "items", 4, false, nil, nil), false)
      t.eq(zones.answers(o, false, "items", nil, true, nil, nil), false)
    end)
  end)

  t.test("threat reports hot status, soonest hit and urgency", function()
    with_zones(function(zones, env)
      S.now = 200
      local o = { x = 0, y = 0, z = 0 }
      env.frame.zones = {
        circle({ at = 202 }),
        circle({ at = 201, urgent = true }),
        circle({ at = 190 }),
      }
      local hot, soonest, first, urgent = zones.threat(o)
      t.eq(hot, true)
      t.near(soonest, 1)
      t.eq(first.at, 201)
      t.eq(urgent, true)

      local hot_out = zones.threat({ x = 500, y = 0, z = 0 })
      t.eq(hot_out, false, "outside every area is not threatened")

      env.frame.zones = { circle({ at = 190 }) }
      local hot_past, soon = zones.threat(o)
      t.eq(hot_past, true, "a past hit is still hot")
      t.eq(soon, nil, "but has no hit time to parry")

      env.frame.zones = { circle() }
      local hot_untimed, soon2 = zones.threat(o)
      t.eq(hot_untimed, true)
      t.eq(soon2, nil)
    end)
  end)

  t.test("threatened checks guarded areas and ignores shots already past", function()
    with_zones(function(zones, env)
      S.now = 300
      env.frame.zones = { circle({ at = 310 }) }
      t.eq(zones.threatened(0, 0, 0), true)
      t.eq(zones.threatened(500, 0, 0), false)

      env.guards.Circles = false
      t.eq(zones.threatened(0, 0, 0), false, "an unguarded shape is not blocked")

      env.guards.Lines = true
      env.frame.zones = {
        { kind = "lane", x = 0, y = 0, z = 0, bx = 100, by = 0, bz = 0, r = 10,
          px = 120, py = 0, speed = 100 },
      }
      t.eq(zones.threatened(0, 0, 0), false, "a shot already past does not count")
    end)
  end)

  t.test("dire_now reports dangerous targets and areas holding you", function()
    with_zones(function(zones, env)
      S.now = 400
      S.me = { get_origin = function() return { x = 0, y = 0, z = 0 } end }
      env.frame.low_health = false
      env.frame.targets = { circle({ kind = "target", danger = 4 }) }
      t.eq(zones.dire_now(), true)
      env.frame.targets = { circle({ kind = "target", danger = 3 }) }
      t.eq(zones.dire_now(), false)

      env.frame.targets = {}
      env.frame.zones = { circle({ danger = 5 }) }
      t.eq(zones.dire_now(), true)
      env.frame.zones = { circle({ danger = 3 }) }
      t.eq(zones.dire_now(), false)
      env.frame.zones = { circle({ x = 500, y = 0, danger = 5 }) }
      t.eq(zones.dire_now(), false, "a dangerous area away from you is not now")
    end)
  end)

  t.test("pick_zones drops expired blasts and sorts targets and lingering areas", function()
    with_zones(function(zones, env)
      S.now = 500
      S.me = { get_origin = function() return { x = 0, y = 0, z = 0 } end }
      S.zones = {
        circle({ kind = "target", danger = 4 }),
        circle({ at = 499, lingers = false }),
        circle({ at = 499 }),
        circle({ at = 505 }),
      }
      zones.pick_zones()
      t.eq(#env.frame.targets, 1)
      t.eq(env.frame.targets[1].kind, "target")
      t.eq(#env.frame.zones, 2, "lingering and future circles stay")
      t.eq(env.frame.zones[1].at, 499, "the past hit that may linger is kept")
      t.eq(env.frame.zones[2].at, 505, "the future hit is kept")
      t.eq(#env.frame.aside, 0)
    end)
  end)

  t.test("pick_zones sets aside unguarded prep and big areas, and reads low health", function()
    with_zones(function(zones, env)
      S.now = 600
      S.me = { get_origin = function() return { x = 0, y = 0, z = 0 } end }
      env.guards.Circles = true
      env.guards.Cones = false
      S.zones = {
        circle({ x = 0, y = 0, r = 1000, big = true, at = 610, danger = 4 }),
        { kind = "cone", x = 0, y = 0, z = 0, r = 100, yaw = 0, half = 0.5, at = 605, prep = 2 },
      }
      zones.pick_zones()
      t.eq(#env.frame.zones, 1, "a guarded big ring is still left like any area")
      t.eq(#env.frame.aside, 1, "an early unguarded prep area is only set aside")

      env.guards.Circles = false
      S.zones = {
        circle({ x = 0, y = 0, r = 1000, big = true, at = 610, danger = 4 }),
        circle({ x = 5000, y = 0, r = 1000, big = true, at = 610, danger = 4 }),
      }
      zones.pick_zones()
      t.eq(#env.frame.targets, 1, "an unguarded big ring you stand in is only parried")
      t.eq(#env.frame.aside, 1, "one you stand outside of is set aside")
      t.eq(#env.frame.zones, 0)

      env.frame.low_health = false
      rawset(_G, "HERO_LIB", { get_health_percent = function() return 40 end })
      S.zones = {}
      zones.pick_zones()
      t.eq(env.frame.low_health, true, "a percent reading is normalized")

      rawset(_G, "HERO_LIB", { get_health_percent = function() return 0.8 end })
      zones.pick_zones()
      t.eq(env.frame.low_health, false)
    end)
  end)
end
