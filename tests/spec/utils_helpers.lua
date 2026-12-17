-- utils helpers: safe reads, text formatting, world geometry and sight, ability lookup and scaling,
-- and the unit list and blockers.

return function(t)
  local U = require("utils.all")
  local CFG = U.CFG
  local S = U.state

  local function with_globals(fn)
    local saved = {}
    for _, k in ipairs({ "trace", "entity_list", "utils", "HERO_LIB", "Vector" }) do
      saved[k] = rawget(_G, k)
    end
    local old_me, old_now = S.me, S.now
    local ok, err = pcall(fn)
    S.me, S.now = old_me, old_now
    for k, v in pairs(saved) do
      rawset(_G, k, v)
    end
    if not ok then
      error(err, 0)
    end
  end

  local function entity(fields, methods)
    local e = fields or {}
    for k, v in pairs(methods or {}) do
      e[k] = v
    end
    return e
  end

  t.test("access helpers contain errors and missing objects", function()
    t.eq(U.try(nil, "get_handle"), nil)
    t.eq(U.try({ get_handle = function() error("boom") end }, "get_handle"), nil)
    t.eq(U.try({ get_handle = function(_, x) return x * 2 end }, "get_handle", 21), 42)
    t.eq(U.field(nil, "x"), nil)
    t.eq(U.field({}, "x"), nil)
    t.eq(U.field(setmetatable({}, { __index = function() error("boom") end }), "x"), nil)
    t.eq(U.field({ x = 7 }, "x"), 7)

    t.eq(U.valid(nil), false)
    t.eq(U.valid({ valid = function() return false end }), false)
    t.eq(U.valid({ valid = function() return true end }), true)
    t.eq(U.valid({ valid = function() error("boom") end }), false)
    t.eq(U.handle({ get_handle = function() return 9 end }), 9)
    t.eq(U.handle(nil), nil)
  end)

  t.test("has_modifier matches lower-cased substrings and skips broken modifiers", function()
    local mods = {
      { get_name = function() return "Modifier_Citadel_Silenced" end },
      { get_name = function() error("boom") end },
      {},
      { get_name = function() return "Slow_Base" end },
    }
    local e = { get_modifiers = function() return mods end }
    t.eq(U.has_modifier(e, "citadel_silenced"), true)
    t.eq(U.has_modifier(e, "slow_base"), true)
    t.eq(U.has_modifier(e, "silenced"), true, "substring match")
    t.eq(U.has_modifier(e, "root"), false)
    t.eq(U.has_modifier({ get_modifiers = function() return nil end }, "slow"), false)
  end)

  t.test("short_name strips folder and extension and caps at 34 characters", function()
    t.eq(U.short_name("particles/abilities/foo.vpcf"), "abilities/foo")
    t.eq(U.short_name(nil), "?")
    t.eq(U.short_name("abc.vpcf"), "abc")
    local long = "particles/" .. ("x"):rep(40) .. ".vpcf"
    local short = U.short_name(long)
    t.eq(#short, 34)
    t.eq(short, ("x"):rep(34))
  end)

  t.test("newer compares version numbers component by component", function()
    t.eq(U.newer("1.3.10", "1.3.9"), true)
    t.eq(U.newer("1.3.9", "1.3.10"), false)
    t.eq(U.newer("1.6.6", "1.6.6"), false)
    t.eq(U.newer("2.0", "1.999"), true)
    t.eq(U.newer("1.0", "1.0.0"), false)
    t.eq(U.newer("1.0.1", "1.0"), true)
    t.eq(U.newer("abc", "abc"), false)
  end)

  t.test("dist_to_me measures from your hero and handles missing origins", function()
    with_globals(function()
      S.me = entity({}, {
        get_origin = function() return { x = 10, y = 20, z = 30 } end,
      })
      t.near(U.dist_to_me({ x = 13, y = 24, z = 30 }), 5)
      t.eq(U.dist_to_me(nil), nil)
      S.me = entity({}, { get_origin = function() error("boom") end })
      t.eq(U.dist_to_me({ x = 0, y = 0, z = 0 }), nil)
    end)
  end)

  t.test("aim_dir uses camera for you, eye angles for enemies, and body facing last", function()
    with_globals(function()
      rawset(_G, "Vector", function(x, y, z) return { x = x, y = y, z = z } end)
      local me = entity({ get_handle = function() return 1 end })
      local other = entity({
        get_handle = function() return 2 end,
        m_angEyeAngles = { pitch = 30, yaw = 0 },
      })
      S.me = me
      rawset(_G, "utils", {
        get_camera_angles = function() return { pitch = 0, yaw = 0 } end,
      })
      local dir, src = U.aim_dir(me)
      t.near(dir.x, 1)
      t.near(dir.y, 0)
      t.near(dir.z, 0)
      t.eq(src, "camera")

      local edir, esrc = U.aim_dir(other)
      t.near(edir.x, math.cos(math.rad(30)))
      t.near(edir.z, -0.5)
      t.eq(esrc, "eye angles")

      rawset(_G, "utils", {
        get_camera_angles = function() error("no camera") end,
      })
      local fallback = entity({
        get_handle = function() return 3 end,
        get_angles = function()
          return { GetForward = function() return { x = 3, y = 4, z = 99 } end }
        end,
      })
      local bdir, bsrc = U.aim_dir(fallback)
      t.near(bdir.x, 0.6)
      t.near(bdir.y, 0.8)
      t.near(bdir.z, 0)
      t.eq(bsrc, "body facing (no up/down)")

      t.eq(U.aim_dir(entity({
        get_handle = function() return 4 end,
        get_angles = function() return { GetForward = function() return { x = 0, y = 0, z = 0 } end } end,
      })), nil)
    end)
  end)

  t.test("in_view checks the angle around your camera and defaults true when unreadable", function()
    with_globals(function()
      rawset(_G, "Vector", function(x, y, z) return { x = x, y = y, z = z } end)
      local me = entity({
        get_handle = function() return 1 end,
        get_origin = function() return { x = 0, y = 0, z = 0 } end,
      })
      rawset(_G, "utils", {
        get_camera_angles = function() return { pitch = 0, yaw = 0 } end,
      })
      S.me = me
      local ahead = entity({ get_origin = function() return { x = 100, y = 0, z = 0 } end })
      local besides = entity({ get_origin = function() return { x = 0, y = 100, z = 0 } end })
      local behind = entity({ get_origin = function() return { x = -100, y = 0, z = 0 } end })
      t.eq(U.in_view(ahead, 90), true)
      t.eq(U.in_view(besides, 90), false, "90 degrees is outside a 90 degree arc")
      t.eq(U.in_view(besides, 200), true)
      t.eq(U.in_view(behind, 180), false)
      t.eq(U.in_view(behind, 360), true)
      t.eq(U.in_view(ahead, 360), true)
      t.eq(U.in_view(entity({}), 90), true, "missing origin counts as in view")
      t.eq(U.in_view(entity({ get_origin = function() return { x = 0, y = 0, z = 0 } end }), 90), true,
        "standing on you counts as in view")
    end)
  end)

  t.test("ahead extends the path's last segment and keeps height", function()
    with_globals(function()
      rawset(_G, "Vector", function(x, y, z) return { x = x, y = y, z = z } end)
      local p = { x = 10, y = 20, z = 30 }
      local path = { { x = 0, y = 0, z = 0 }, { x = 100, y = 0, z = 0 } }
      local out = U.ahead(p, path, 2)
      t.near(out.x, 10 + 2 * CFG.UNITS_PER_M)
      t.near(out.y, 20)
      t.near(out.z, 30)
      t.eq(U.ahead(p, path, 0), p)
      t.eq(U.ahead(p, path, nil), p)
      t.eq(U.ahead(p, { { x = 0, y = 0, z = 0 } }, 2), p)
      t.eq(U.ahead(p, { { x = 0, y = 0, z = 0 }, { x = 0.2, y = 0, z = 0 } }, 2), p,
        "a degenerate last segment is ignored")
    end)
  end)

  t.test("trace_line builds world and ignore filters without needless handle reads", function()
    with_globals(function()
      local saved_line = U.trace_line
      local saved_world = package.loaded["utils.world"]
      package.loaded["utils.world"] = nil
      require("utils.world")
      local ok, err = pcall(function()
        local seen = {}
        local filter
        rawset(_G, "trace", {
          line = function(a, b, with, exclude, as, object_set, group, f)
            seen = { a = a, b = b, with = with, exclude = exclude, as = as,
              object_set = object_set, group = group }
            filter = f
            return { fraction = 1 }
          end,
        })
        local a, b = { x = 0, y = 0, z = 0 }, { x = 10, y = 0, z = 0 }
        local skip = entity({}, { get_handle = function() return 11 end })
        local ent = entity({}, { get_handle = function() return 12 end })

        U.trace_line(a, b, skip, false)
        t.eq(seen.with, CFG.TRACE.with)
        t.eq(seen.group, CFG.TRACE.group)
        t.eq(filter(skip), false, "the ignored handle passes")
        t.eq(filter(ent), true, "other units stop the trace")

        U.trace_line(a, b, skip, true)
        t.eq(filter(skip), false)
        t.eq(filter(ent), false, "a world trace ignores every unit")

        U.trace_line(a, b, nil, false)
        t.eq(filter(ent), true, "with nothing to ignore every unit stops the trace")
      end)
      U.trace_line = saved_line
      package.loaded["utils.world"] = saved_world
      if not ok then
        error(err, 0)
      end
    end)
  end)

  t.test("in_sight requires visibility, dormancy and a clear wall trace, cached per frame", function()
    with_globals(function()
      local trace_calls = 0
      rawset(_G, "Vector", function(x, y, z) return { x = x, y = y, z = z } end)
      rawset(_G, "HERO_LIB", {
        is_same_team = function() return false end,
        get_hero_id = function() return 1 end,
      })
      S.me = entity({}, { get_origin = function() return { x = 0, y = 0, z = 0 } end })
      S.now = 700
      rawset(_G, "trace", {
        line = function()
          trace_calls = trace_calls + 1
          return { fraction = 1 }
        end,
      })

      local hero = entity({
        get_handle = function() return 501 end,
        get_origin = function() return { x = 100, y = 0, z = 0 } end,
        get_class_name = function() return "C_CitadelPlayerPawn" end,
      }, {
        is_visible = function() return true end,
        is_dormant = function() return false end,
      })

      hero.is_visible = function() return false end
      t.eq(U.in_sight(hero), false, "an invisible enemy is not in sight")
      t.eq(trace_calls, 1, "the wall trace is still made for a visible-range check")
      hero.is_visible = function() return true end
      t.eq(U.in_sight(hero), false, "same frame reuses the cached answer")

      S.now = 701
      trace_calls = 0
      t.eq(U.in_sight(hero), true)
      t.eq(trace_calls, 1)
      S.now = 702
      hero.is_dormant = function() return true end
      trace_calls = 0
      t.eq(U.in_sight(hero), false, "dormant means not sent")
      t.eq(trace_calls, 0, "dormant skips the wall trace")

      S.now = 703
      hero.is_dormant = function() return false end
      rawset(_G, "trace", {
        line = function() return { fraction = 0.5, hit_entity = function() return {} end } end,
      })
      t.eq(U.in_sight(hero), false, "a wall blocks sight")
    end)
  end)

  t.test("same_team prefers team numbers for pawns and falls back to HERO_LIB", function()
    with_globals(function()
      rawset(_G, "HERO_LIB", { is_same_team = function() return true end })
      S.me = entity({ m_iTeamNum = 2 })
      t.eq(U.same_team({ m_iTeamNum = 2 }, false), true)
      t.eq(U.same_team({ m_iTeamNum = 3 }, false), false)
      t.eq(U.same_team({}, false), true, "missing team numbers fall back")
      t.eq(U.same_team({ m_iTeamNum = 3 }, true), true, "heroes always use HERO_LIB")
      S.me = nil
      t.eq(U.same_team({ m_iTeamNum = 2 }, false), nil, "no hero of yours means unknown")
    end)
  end)

  t.test("units caches the map's units by class and omits dead or dormant ones", function()
    with_globals(function()
      rawset(_G, "HERO_LIB", {
        is_same_team = function(_, e) return e.m_iTeamNum == 2 end,
      })
      rawset(_G, "entity_list", {
        by_class_name = function(cls)
          if cls == "C_CitadelPlayerPawn" then
            return {
              entity({ m_iTeamNum = 2 }, {
                valid = function() return true end, is_alive = function() return true end,
                is_dormant = function() return false end, get_handle = function() return 1 end,
              }),
              entity({ m_iTeamNum = 2 }, {
                valid = function() return true end, is_alive = function() return false end,
                is_dormant = function() return false end, get_handle = function() return 2 end,
              }),
            }
          elseif cls == "C_NPC_Trooper" then
            return {
              entity({ m_iTeamNum = 2 }, {
                valid = function() return true end, is_alive = function() return true end,
                is_dormant = function() return false end, get_handle = function() return 3 end,
              }),
            }
          end
          return {}
        end,
      })
      S.me = entity({ m_iTeamNum = 2 })
      S.now = 800
      local units = U.units()
      t.eq(#units, 2, "only live, non-dormant units are listed")
      local by_kind = {}
      for _, u in ipairs(units) do
        by_kind[u.kind] = (by_kind[u.kind] or 0) + 1
        t.eq(u.mine, true)
      end
      t.eq(by_kind.hero, 1)
      t.eq(by_kind.trooper, 1)
      t.eq(U.units(), units, "within UNITS_KEEP the cached list is reused")
      S.now = 800 + CFG.UNITS_KEEP
      local again = U.units()
      t.ok(again ~= units, "after UNITS_KEEP the list is rebuilt")
    end)
  end)

  t.test("blockers filters by kind and side while omitting you and the caster", function()
    with_globals(function()
      rawset(_G, "HERO_LIB", {
        is_same_team = function(_, e) return e.m_iTeamNum == 2 end,
      })
      rawset(_G, "entity_list", {
        by_class_name = function(cls)
          local function e(team, h)
            return entity({ m_iTeamNum = team }, {
              valid = function() return true end, is_alive = function() return true end,
              is_dormant = function() return false end, get_handle = function() return h end,
            })
          end
          if cls == "C_CitadelPlayerPawn" then
            return { e(2, 2), e(2, 3), e(3, 4) } -- two allies, then the enemy caster
          elseif cls == "C_NPC_Trooper" then
            return { e(2, 5), e(3, 6) } -- your trooper, enemy trooper
          end
          return {}
        end,
      })
      local me = entity({ m_iTeamNum = 2 }, { get_handle = function() return 1 end })
      local caster = entity({ m_iTeamNum = 3 }, { get_handle = function() return 4 end })
      S.me = me
      S.now = 900
      local list = U.units()
      t.eq(#list, 5)
      local all = U.blockers(caster, { "hero", "trooper" })
      local handles = {}
      for _, u in ipairs(all) do handles[u.h] = u.kind end
      t.eq(handles[2], "hero", "allied heroes block when any hero does")
      t.eq(handles[3], "hero", "the second allied hero also blocks")
      t.eq(handles[5], "trooper", "your trooper blocks")
      t.eq(handles[4], nil, "caster hero is omitted")
      t.eq(handles[6], nil, "enemy trooper does not block")

      local only_ally = U.blockers(caster, { "ally" })
      local ally_handles = {}
      for _, u in ipairs(only_ally) do ally_handles[u.h] = true end
      t.eq(ally_handles[2], true)
      t.eq(ally_handles[3], true, "both allied heroes count")
      t.eq(ally_handles[4], nil, "caster is still omitted")
      t.eq(ally_handles[5], nil, "troopers are not allies for this filter")
    end)
  end)

  t.test("find_ability searches slots first, falls back to the full list, and caches", function()
    with_globals(function()
      S.now = 1000
      local calls = 0
      local slot_ab = entity({}, {
        get_name = function() return "ability_test_bolt" end,
      })
      local all_ab = entity({}, {
        get_name = function() return "ability_test_bolt_upgraded" end,
      })
      local slot_now = slot_ab
      local list_now = {}
      local owner = entity({ get_handle = function() return 601 end }, {
        get_ability_by_slot = function(_, slot)
          calls = calls + 1
          if slot == U.SLOTS[1] then return slot_now end
          return nil
        end,
        get_abilities = function()
          calls = calls + 1
          return list_now
        end,
      })

      t.eq(U.find_ability(owner, "test_bolt"), slot_ab)
      local cached_calls = calls
      t.eq(U.find_ability(owner, "test_bolt"), slot_ab, "cached slot re-reads")
      t.eq(calls, cached_calls + 1, "cache checks only the stored slot")

      -- move it to the full list: the cached slot fails its name check and the search runs again
      slot_now = nil
      list_now = { all_ab }
      t.eq(U.find_ability(owner, "test_bolt"), all_ab)

      local missing_calls = 0
      local missing = entity({ get_handle = function() return 602 end }, {
        get_ability_by_slot = function() missing_calls = missing_calls + 1 return nil end,
        get_abilities = function() missing_calls = missing_calls + 1 return {} end,
      })
      t.eq(U.find_ability(missing, "nothing"), nil)
      t.eq(missing_calls, 5)
      S.now = 1000.5
      t.eq(U.find_ability(missing, "nothing"), nil)
      t.eq(missing_calls, 5, "missing lookups stay cached within AB_KEEP")
      S.now = 1002
      t.eq(U.find_ability(missing, "nothing"), nil)
      t.eq(missing_calls, 10, "after AB_KEEP the lookup runs again")
    end)
  end)

  t.test("ability_number reads the live ability, then the game's scaled value", function()
    with_globals(function()
      S.now = 1100
      rawset(_G, "utils", {
        subclass_id = function(name)
          if name == "ability_scaled_test" then return 77 end
          return nil
        end,
        get_scaled_ability_property = function(owner, token, prop)
          if token == 77 and prop == "Range" then return 350 end
          if prop == "Zero" then return 0 end
          return nil
        end,
      })
      local ab = entity({}, {
        get_name = function() return "ability_scaled_test" end,
        get_scaled_property = function(_, prop)
          if prop == "Range" then return 500 end
          if prop == "Meter" then return 20 end
          return 0
        end,
      })
      local owner = entity({ get_handle = function() return 611 end }, {
        get_ability_by_slot = function(_, slot)
          if slot == U.SLOTS[1] then return ab end
          return nil
        end,
        get_abilities = function() return {} end,
      })

      local v, src = U.ability_number(owner, { ability = "ability_scaled_test" }, "Range")
      t.eq(v, 500)
      t.eq(src, "his ability")

      local v2, src2 = U.ability_number(owner, { ability = "ability_scaled_test" }, "Meter")
      t.eq(v2, 20)
      t.eq(src2, "his ability")

      local v3, src3 = U.ability_number(owner, { ability = "ability_scaled_test" }, "Other")
      t.eq(v3, nil)
      t.eq(src3, nil)

      local v4, src4 = U.ability_number(owner, { ability = "ability_scaled_test" }, "Zero")
      t.eq(v4, nil, "zero reads as missing")
      t.eq(src4, nil)

      local other = entity({ get_handle = function() return 612 end }, {
        get_ability_by_slot = function() return nil end,
        get_abilities = function() return {} end,
      })
      local v5, src5 = U.ability_number(other, { ability = "ability_scaled_test" }, "Range")
      t.eq(v5, 350, "falls back to the game's scaled value")
      t.eq(src5, "the game's scaled value for him")
    end)
  end)

  t.test("expansion reflects held items and ability_value handles meters and defaults", function()
    with_globals(function()
      S.now = 1200
      rawset(_G, "utils", {
        subclass_id = function(name)
          if name == "upgrade_tech_range" then return 88 end
          if name == "upgrade_magic_reach" then return 89 end
          return nil
        end,
        get_scaled_ability_property = function() return nil end,
      })
      local owner = entity({ get_handle = function() return 621 end }, {
        has_item_by_id = function(_, token) return token == 88 end,
        get_ability_by_slot = function() return nil end,
        get_abilities = function() return {} end,
      })
      local k, name = U.expansion(owner)
      t.eq(k, 1.3)
      t.eq(name, "Greater Expansion")
      t.eq(U.expansion(nil), 1)

      local none = entity({ get_handle = function() return 622 end }, {
        has_item_by_id = function() return false end,
        get_ability_by_slot = function() return nil end,
        get_abilities = function() return {} end,
      })
      t.eq(U.expansion(none), 1)

      local spell = { ability = "ability_scaled_test", range_prop = "Range", range = 10 }
      -- default in meters becomes units, widened by the expansion when no value reads
      t.near(U.ability_value(owner, spell, "Range", 10), 10 * 1.3 * CFG.UNITS_PER_M)
      t.near(U.ability_value(nil, spell, "Range", 10), 10 * CFG.UNITS_PER_M)

      -- a small read is taken as meters; a large one is already in units
      local ab = entity({}, {
        get_name = function() return "ability_scaled_test" end,
        get_scaled_property = function(_, prop)
          if prop == "Range" then return 20 end
          if prop == "Wide" then return 600 end
          return nil
        end,
      })
      local reader = entity({ get_handle = function() return 623 end }, {
        get_ability_by_slot = function(_, slot)
          if slot == U.SLOTS[1] then return ab end
          return nil
        end,
        get_abilities = function() return {} end,
      })
      t.near(U.ability_value(reader, spell, "Range", 10), 20 * CFG.UNITS_PER_M)
      t.near(U.ability_value(reader, spell, "Wide", 10), 600)

      local expanded_reader = entity({ get_handle = function() return 624 end }, {
        has_item_by_id = function(_, token) return token == 88 end,
        get_ability_by_slot = function(_, slot)
          if slot == U.SLOTS[1] then return ab end
          return nil
        end,
        get_abilities = function() return {} end,
      })
      t.near(U.ability_value(expanded_reader, spell, "Range", 10), 20 * CFG.UNITS_PER_M, 1e-6,
        "an Expansion only widens a default, not the game's own value")
    end)
  end)

  t.test("line_range adds the lunge and the width past the stab's range", function()
    with_globals(function()
      local plain = { range = 30, width = 1 }
      t.near(U.line_range(nil, plain), 30 * CFG.UNITS_PER_M)

      local lunge = { range = 30, lunge = 5, width = 1 }
      t.near(U.line_range(nil, lunge), (30 + 5 + 1) * CFG.UNITS_PER_M)
    end)
  end)
end
