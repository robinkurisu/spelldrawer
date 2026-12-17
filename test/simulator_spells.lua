-- simulator/spells: gap, judge, area fields, seeded spawn, scenarios and ability scaling.

return function(t)
  local U = require("utils.all")
  local S = U.state
  local CFG = U.CFG
  local PAD = CFG.HERO_R
  local M = CFG.UNITS_PER_M
  local spells = require("simulator.spells")

  local function set_time(now, rt)
    S.now = now
    S.rt = rt or now
  end

  t.test("gap measures distance outside lanes, circles and cones", function()
    local lane = { kind = "lane", x = 0, y = 0, bx = 100, by = 0, len = 100, r = 10 }
    t.near(spells.gap(lane, 50, 25), 15)
    t.near(spells.gap(lane, 50, 5), -5)
    t.near(spells.gap(lane, 150, 30), 20, 1e-6, "a lane ignores its ends for gap")

    local circle = { kind = "circle", x = 0, y = 0, r = 50 }
    t.near(spells.gap(circle, 0, 0), -50)
    t.near(spells.gap(circle, 60, 0), 10)

    local cone = { kind = "cone", x = 0, y = 0, r = 100, yaw = 0, half = math.rad(30) }
    t.near(spells.gap(cone, 50, 0), -50)
    t.near(spells.gap(cone, 0, 50), 50 * math.sin(math.pi / 3), 1e-6)
  end)

  t.test("gap of a growing wave uses the front now and caps at its radius", function()
    set_time(10)
    local wave = { kind = "circle", x = 0, y = 0, r = 100, grow = 100, born = 10 }
    t.near(spells.gap(wave, 50, 0), 50)
    set_time(10.5)
    t.near(spells.gap(wave, 50, 0), 0)
    set_time(11)
    t.near(spells.gap(wave, 50, 0), -50)
    set_time(12)
    t.near(spells.gap(wave, 50, 0), -50, 1e-6, "reach stops at r")
  end)

  t.test("judge hits and dodges circles and cones when they go off", function()
    set_time(9)
    local circle = { kind = "circle", x = 0, y = 0, r = 50, at = 10 }
    t.eq(spells.judge(circle, { x = 0, y = 0 }), nil, "still to go off")

    set_time(10)
    local result, clear = spells.judge(circle, { x = 0, y = 0 })
    t.eq(result, "hit"); t.near(clear, PAD + 50)
    result, clear = spells.judge(circle, { x = 60, y = 0 })
    t.eq(result, "hit"); t.near(clear, 10)
    result, clear = spells.judge(circle, { x = 80, y = 0 })
    t.eq(result, "dodged"); t.near(clear, 10)

    local cone = { kind = "cone", x = 0, y = 0, r = 100, yaw = 0, half = math.rad(30), at = 10 }
    result, clear = spells.judge(cone, { x = 50, y = 0 })
    t.eq(result, "hit"); t.near(clear, PAD + 50)
    result, clear = spells.judge(cone, { x = 0, y = 50 })
    t.eq(result, "dodged"); t.near(clear, 50 * math.sin(math.pi / 3) - PAD)
  end)

  t.test("judge of a growing wave hits when its front reaches you", function()
    set_time(0.3)
    local wave = { kind = "circle", x = 0, y = 0, r = 100, grow = 100, born = 0, at = 1 }
    t.eq(spells.judge(wave, { x = 50, y = 0 }), nil, "front is at 30, body edge at 50-20=30? not yet")
    set_time(0.31)
    local result, clear = spells.judge(wave, { x = 50, y = 0 })
    t.eq(result, "hit"); t.near(clear, 1, 1e-6)
    set_time(1.1)
    result, clear = spells.judge(wave, { x = 150, y = 0 })
    t.eq(result, "dodged"); t.near(clear, 30)
  end)

  t.test("judge of a lingering area hits inside it until it ends", function()
    set_time(4)
    local zone = { kind = "circle", x = 0, y = 0, r = 50, at = 5, linger_until = 8 }
    t.eq(spells.judge(zone, { x = 0, y = 0 }), nil)
    set_time(5)
    local result, clear = spells.judge(zone, { x = 0, y = 0 })
    t.eq(result, "hit"); t.near(clear, PAD + 50)
    t.eq(spells.judge(zone, { x = 100, y = 0 }), nil, "outside while it still lingers")
    set_time(6)
    result, clear = spells.judge(zone, { x = 60, y = 0 })
    t.eq(result, "hit"); t.near(clear, 10, 1e-6, "walking in during the linger still hits")
    set_time(8.1)
    result, clear = spells.judge(zone, { x = 100, y = 0 })
    t.eq(result, "dodged"); t.near(clear, 30)
  end)

  t.test("judge of a lane catches a fast shot that jumps past you in one frame", function()
    local function lane()
      return {
        kind = "lane", x = 0, y = 0, bx = -200, by = 0, len = 200, r = 5,
        speed = 1000, rt0 = 0, delay = 0,
      }
    end

    set_time(10, 0.01)
    local sp = lane()
    t.eq(spells.judge(sp, { x = -50, y = 0 }), nil, "shot has not reached you yet")
    set_time(10, 0.02)
    t.eq(spells.judge(sp, { x = -50, y = 0 }), nil)
    set_time(10, 0.04)
    local result, clear = spells.judge(sp, { x = -50, y = 0 })
    t.eq(result, "hit"); t.near(clear, PAD + 5)
    set_time(10, 0.1)
    result, clear = spells.judge(sp, { x = -50, y = 0 })
    t.ok(result ~= nil, "already hit lane still judges")

    set_time(10, 0.2)
    local skipped = lane()
    result, clear = spells.judge(skipped, { x = -50, y = 0 })
    t.eq(result, "hit", "a single frame jump over the body still hits")

    set_time(10, 0.1)
    result, clear = spells.judge(lane(), { x = -50, y = 30 })
    t.eq(result, "dodged"); t.near(clear, 5)

    set_time(10, 0.05)
    result, clear = spells.judge(lane(), { x = 50, y = 0 })
    t.eq(result, "dodged"); t.eq(clear, nil, "behind the caster there is no near miss to measure")
  end)

  t.test("area emits planner fields for every shape", function()
    set_time(5, 5)
    local lane = spells.area({
      kind = "lane", x = 0, y = 0, z = 5, bx = 200, by = 0, bz = 5, r = 5, len = 200,
      speed = 700, rt0 = 5, delay = 0.2, urgent = true, spell = { name = "L", danger = 4, cc = true },
    })
    t.eq(lane.kind, "lane")
    t.eq(lane.cc, true)
    t.eq(lane.urgent, true)
    t.near(lane.delay, 0.2)
    t.near(lane.px, 0)

    local circle = spells.area({
      kind = "circle", x = 1, y = 2, z = 3, r = 50, at = 9, grow = 25, lingers = true,
      big = true, prep = 1.5, urgent = true, spell = { name = "C", danger = 5, cc = true },
    })
    t.eq(circle.cc, true)
    t.eq(circle.urgent, true)
    t.eq(circle.at, 9)
    t.eq(circle.grow, 25)
    t.eq(circle.lingers, true)
    t.eq(circle.big, true)
    t.eq(circle.prep, 1.5)
    t.eq(circle.yaw, nil)

    local cone = spells.area({
      kind = "cone", x = 1, y = 2, z = 3, r = 80, yaw = 0.5, half = 0.4, at = 9,
      spell = { name = "K", danger = 3, cc = true },
    })
    t.eq(cone.yaw, 0.5)
    t.eq(cone.half, 0.4)
    t.eq(cone.cc, true)
    t.eq(cone.at, 9)
  end)

  t.test("spawn is deterministic for a seed and varies across seeds", function()
    S.now = 5
    S.rt = 5
    local o = { x = 0, y = 0, z = 0 }
    local function run(seed)
      math.randomseed(seed)
      local out = {}
      for i = 1, 5 do
        local sp = spells.spawn(o, 0.7, 0.8, { scenarios = false })
        out[i] = table.concat({
          sp.spell.id, sp.kind, sp.scenario or "", ("%.4f"):format(sp.x), ("%.4f"):format(sp.y),
          ("%.4f"):format(sp.r), tostring(sp.sector), ("%.4f"):format(sp.warn),
        }, "|")
      end
      return out
    end

    local a, b, c = run(123), run(123), run(456)
    t.eq(a, b, "same seed must produce the same fake spells")
    t.ok(table.concat(a) ~= table.concat(c), "different seeds should differ")
  end)

  t.test("scenarios mix in growing waves and lingering areas when enabled", function()
    S.now = 5
    S.rt = 5
    local o = { x = 0, y = 0, z = 0 }
    math.randomseed(7)
    local grows, lingers = 0, 0
    local grow_sp, linger_sp
    for i = 1, 200 do
      local sp = spells.spawn(o, 0, 0.8)
      if sp.scenario == "grow" then
        grows = grows + 1
        grow_sp = grow_sp or sp
        t.ok(sp.grow and sp.grow > 0, "grow scenario has a growth rate")
        t.ok(sp.at > S.now, "wave edge time is in the future")
      elseif sp.scenario == "linger" then
        lingers = lingers + 1
        linger_sp = linger_sp or sp
        t.eq(sp.lingers, true)
        t.ok(sp.linger_until and sp.linger_until > sp.at, "linger window extends past its hit")
      end
    end

    t.ok(grows > 0, "seed should produce at least one grow scenario")
    t.ok(lingers > 0, "seed should produce at least one linger scenario")
    local gz = spells.area(grow_sp)
    t.ok(gz.grow and gz.grow > 0, "grow zone carries grow")
    local lz = spells.area(linger_sp)
    t.eq(lz.lingers, true, "linger zone carries lingers")

    math.randomseed(11)
    for i = 1, 50 do
      local sp = spells.spawn(o, 0, 0.8, { scenarios = false })
      t.eq(sp.scenario, nil, "legacy mode has no scenario spawns")
    end
  end)

  t.test("ability sizes use U.ability_value when scaled and an owner is given", function()
    S.now = 20
    S.rt = 20
    local o = { x = 0, y = 0, z = 0 }
    local seed, base
    for s = 1, 500 do
      math.randomseed(s)
      local sp = spells.spawn(o, 0, 1, { scaled = false, scenarios = false })
      if sp.spell.ability and (sp.spell.radius_prop or sp.spell.range_prop) then
        seed, base = s, sp
        break
      end
    end

    t.ok(seed, "registry should have a spawnable spell with a size property")
    local ability = {
      name = "test_prefix_" .. base.spell.ability,
      get_name = function(self) return self.name end,
      get_scaled_property = function() return 999 end,
    }
    local owner = {
      get_handle = function() return 424242 end,
      get_ability_by_slot = function(self, slot) if slot == 0 then return ability end end,
      get_abilities = function() return {} end,
      has_item_by_id = function() return false end,
    }

    math.randomseed(seed)
    local legacy = spells.spawn(o, 0, 1, { scaled = false, scenarios = false })
    math.randomseed(seed)
    local scaled = spells.spawn(o, 0, 1, { scaled = true, scenarios = false, owner = owner })
    t.eq(legacy.spell.id, scaled.spell.id, "same seed picks the same spell")
    t.ok(math.abs((legacy.len or 0) - (scaled.len or 0)) > 1
      or math.abs((legacy.r or 0) - (scaled.r or 0)) > 1,
      "ability scaling should change the fake spell's size")
  end)
end
