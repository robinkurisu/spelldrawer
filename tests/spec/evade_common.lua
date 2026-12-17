-- evade/common: per-frame menu caching, Use On floor/off readings, Dodge card floors, timing text
-- and trace fractions.

return function(t)
  local U = require("utils.all")
  local S = U.state

  local function with_common(fn)
    local old_common = package.loaded["evade.common"]
    local old_menu = package.loaded["menu.controls"]
    package.loaded["evade.common"] = nil

    local ui = {}
    package.loaded["menu.controls"] = { ui = ui, debugging = function() return false end }

    local ok, common = pcall(require, "evade.common")
    if ok then
      ok, common = pcall(fn, common, ui)
    end

    package.loaded["evade.common"] = old_common
    package.loaded["menu.controls"] = old_menu
    if not ok then
      error(common, 0)
    end
  end

  local function ctl(value)
    return { Get = function() return value end }
  end

  t.test("ticked reads a multi-select once per key and frame, defaulting unreadable to on", function()
    with_common(function(common, ui)
      local calls = 0
      ui.sp_test = {
        Get = function(_, item)
          calls = calls + 1
          if item == "bad" then
            error("cannot read")
          end
          return item == "on"
        end,
      }
      S.now = 10
      t.eq(common.ticked("sp_test", "on"), true)
      t.eq(common.ticked("sp_test", "on"), true)
      t.eq(calls, 1, "the same key in the same frame is cached")
      t.eq(common.ticked("sp_test", "off"), false)
      t.eq(calls, 2, "a different key is read separately")
      t.eq(common.ticked("sp_test", "bad"), true, "an unreadable choice counts as on")
      t.eq(calls, 3)

      S.now = 11
      t.eq(common.ticked("sp_test", "on"), true)
      t.eq(calls, 4, "a new frame reads again")
      common.forget_cache()
      t.eq(common.ticked("sp_test", "on"), true)
      t.eq(calls, 5, "forget_cache drops the frame's readings")
      t.eq(common.ticked("sp_missing", "anything"), true, "a missing control counts as on")
    end)
  end)

  t.test("tuned reads numeric sliders with a fallback and caches per frame", function()
    with_common(function(common, ui)
      local calls = 0
      ui.sp_val = {
        Get = function()
          calls = calls + 1
          return 2.5
        end,
      }
      ui.sp_bad = {
        Get = function()
          return "not a number"
        end,
      }
      ui.sp_boom = { Get = function() error("boom") end }
      S.now = 20
      t.eq(common.tuned("sp_val", 1), 2.5)
      t.eq(common.tuned("sp_val", 1), 2.5)
      t.eq(calls, 1)
      S.now = 21
      t.eq(common.tuned("sp_val", 1), 2.5)
      t.eq(calls, 2)
      t.eq(common.tuned("sp_bad", 1.25), 1.25, "a non-number falls back")
      t.eq(common.tuned("sp_boom", 7), 7, "a throwing getter falls back")
      t.eq(common.tuned("sp_missing", 9), 9)
    end)
  end)

  t.test("use_off and use_floor read the Use On dropdown or the escape's own danger", function()
    with_common(function(common, ui)
      S.now = 30
      local plain = { danger = 4 }
      t.eq(common.use_off(plain), false, "an escape with no dropdown stays on")
      t.eq(common.use_floor(plain), 4, "its danger is its floor")

      local off = { danger = 4, use_ui = ctl(0) }
      t.eq(common.use_off(off), true)
      t.eq(common.use_floor(off), nil, "Off gives no floor")

      local everything = { danger = 5, use_ui = ctl(1) }
      t.eq(common.use_off(everything), false)
      t.eq(common.use_floor(everything), nil, "Everything gives no floor")

      local dangerous = { danger = 5, use_ui = ctl(2) }
      t.eq(common.use_off(dangerous), false)
      t.eq(common.use_floor(dangerous), 4, "Dangerous is floor 4")

      local extreme = { danger = 4, use_ui = ctl(3) }
      t.eq(common.use_floor(extreme), 5, "Extreme is floor 5")

      local calls = 0
      local unread = {
        danger = 3,
        use_ui = { Get = function() calls = calls + 1 return nil end },
      }
      S.now = 31
      t.eq(common.use_off(unread), false)
      t.eq(common.use_floor(unread), 3, "a nil reading falls back to danger")
      t.eq(calls, 1, "the dropdown is cached for the frame")

      local broken = { danger = 2, use_ui = { Get = function() error("boom") end } }
      t.eq(common.use_off(broken), false)
      t.eq(common.use_floor(broken), 2, "a broken dropdown falls back to danger")
    end)
  end)

  t.test("move_floor maps Walking and Dashing settings to danger floors", function()
    with_common(function(common, ui)
      local function check(value)
        S.now = S.now + 1
        ui.sp_walk = ctl(value)
        return common.move_floor("sp_walk")
      end
      S.now = 40
      t.eq(check(0), false, "Off disables the move")
      t.eq(check(1), 1, "Everything")
      t.eq(check(2), 4, "Dangerous")
      t.eq(check(3), 5, "Extreme")
      t.eq(check(nil), 1, "an unreadable setting falls back to the default")
    end)
  end)

  t.test("secs formats timings and fraction treats failed traces as blocked", function()
    with_common(function(common)
      t.eq(common.secs(nil), "no hit time")
      t.eq(common.secs(0.123), "0.12 s")
      t.eq(common.secs(2), "2.00 s")

      local old_trace = U.trace_line
      local seen_world = nil
      U.trace_line = function(_, _, _, world)
        seen_world = world
        return { fraction = 0.25 }
      end
      local ok, err = pcall(function()
        t.near(common.fraction({ x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 }, true), 0.25)
        t.eq(seen_world, true)
        U.trace_line = function() return { fraction = "bad" } end
        t.eq(common.fraction({}, {}), 0, "a non-number fraction counts as blocked")
        U.trace_line = function() return nil end
        t.eq(common.fraction({}, {}), 0, "a failed trace counts as blocked")
      end)
      U.trace_line = old_trace
      if not ok then
        error(err, 0)
      end
    end)
  end)
end
