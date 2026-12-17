-- Data tables: escape spells, dispel items and debuff rows stay structurally valid and unique.

return function(t)
  local U = require("utils.all")
  local debuffs = require("dispel.debuffs")

  local function is_name(v)
    return type(v) == "string" and v ~= ""
  end

  local function is_int(v)
    return type(v) == "number" and v == math.floor(v)
  end

  t.test("escape spells have unique identity and valid timing and danger fields", function()
    local list = U.EVADE_SPELLS
    t.ok(type(list) == "table" and #list > 5, "expected the escape spell list")
    local keys, names = {}, {}
    for _, s in ipairs(list) do
      for _, field in ipairs({ "key", "name", "image", "hero" }) do
        t.ok(is_name(s[field]), ("%s: %s must be a non-empty string"):format(tostring(s.key), field))
      end
      if s.hero_image ~= nil then
        t.ok(is_name(s.hero_image), s.key .. ": hero_image must be a non-empty string")
      end
      t.ok(not keys[s.key], "duplicate escape key " .. s.key)
      t.ok(not names[s.name], "duplicate escape name " .. s.name)
      keys[s.key], names[s.name] = true, true

      t.ok(type(s.cast) == "number" and s.cast >= 0, s.key .. ": cast must be non-negative")
      t.ok(type(s.dur) == "number" and s.dur >= 0, s.key .. ": dur must be non-negative")
      if s.range ~= nil then
        t.ok(type(s.range) == "number" and s.range > 0, s.key .. ": range must be positive")
      end
      if s.danger ~= nil then
        t.ok(is_int(s.danger) and s.danger >= 1 and s.danger <= 5,
          s.key .. ": danger must be an integer 1-5")
      end
      for _, k in ipairs({ "block", "shield", "cc", "dash", "solid", "up", "click", "ally", "self", "late" }) do
        if s[k] ~= nil then
          t.eq(type(s[k]), "boolean", s.key .. ": " .. k .. " must be boolean")
        end
      end
      if s.block then
        t.ok(s.dur > 0, s.key .. ": a blocking escape needs a duration")
      end
      if s.up then
        t.ok(type(s.peak) == "number" and type(s.takeoff) == "number" and type(s.climb) == "number",
          s.key .. ": a rising escape needs peak, takeoff and climb")
      end
    end
    t.ok(keys.upgrade_warp_stone, "Warp Stone should be listed")
  end)

  t.test("dispel items have unique identity and the targeting fields their comments promise", function()
    local list = U.DISPEL_ITEMS
    t.ok(type(list) == "table" and #list >= 2)
    local keys, names = {}, {}
    for _, it in ipairs(list) do
      for _, field in ipairs({ "key", "name", "image" }) do
        t.ok(is_name(it[field]), ("%s: %s must be a non-empty string"):format(tostring(it.key), field))
      end
      t.ok(not keys[it.key], "duplicate dispel item key " .. it.key)
      t.ok(not names[it.name], "duplicate dispel item name " .. it.name)
      keys[it.key], names[it.name] = true, true
      if it.self then
        t.ok(is_name(it.buff), it.key .. ": an ally-castable dispel needs its buff modifier")
      end
    end
    t.ok(keys.upgrade_reduce_debuff_duration, "Dispel Magic should be listed")
    t.ok(keys.upgrade_divine_barrier, "Divine Barrier should be listed")
  end)

  t.test("debuff rows have valid modifier names, levels and stack rules", function()
    local rows, count = {}, 0
    for key, list in pairs(debuffs.DEBUFFS) do
      t.ok(is_name(key), "ability keys must be non-empty")
      t.ok(type(list) == "table" and #list > 0, key .. ": needs at least one debuff row")
      local seen = {}
      for _, row in ipairs(list) do
        local name, level, stacks = row[1], row[2], row[3]
        t.ok(is_name(name), key .. ": modifier name must be non-empty")
        t.ok(not seen[name], key .. ": duplicate modifier " .. tostring(name))
        seen[name] = true
        t.ok(is_int(level) and level >= 1 and level <= 3, name .. ": level must be 1-3")
        if stacks ~= nil then
          if type(stacks) == "number" then
            t.ok(is_int(stacks) and stacks > 1, name .. ": stack count must be an integer above 1")
          else
            t.ok(stacks == true, name .. ": stacks must be a number or true")
          end
        end
        rows[name] = true
        count = count + 1
      end
    end
    t.ok(count > 100, "expected the full debuff list to be present")

    for key, row in pairs(debuffs.GLOBAL) do
      t.eq(row[1], key, "a global row should name its own modifier")
      t.ok(is_int(row[2]) and row[2] >= 1 and row[2] <= 3, key .. ": level must be 1-3")
      rows[key] = true
    end
    t.ok(rows.modifier_citadel_silenced, "the common silence modifier should be listed")
    t.ok(rows.modifier_citadel_delayed_stun, "Knockdown's delayed stun should be listed")
  end)

  t.test("every debuff row resolves through dispel/rules find", function()
    local rules = require("dispel.rules")
    for key, list in pairs(debuffs.DEBUFFS) do
      for _, row in ipairs(list) do
        local found = rules.find(key .. "/" .. row[1])
        t.ok(found, ("%s/%s should resolve"):format(key, row[1]))
        t.eq(found[1], row[1])
        t.eq(found[2], row[2])
        t.eq(found[3], row[3])
        t.eq(found.key, key)
      end
    end
    for key, row in pairs(debuffs.GLOBAL) do
      local found = rules.find(key)
      t.ok(found, key .. " should resolve")
      t.eq(found[1], row[1])
      t.eq(found[2], row[2])
    end
  end)
end
