-- Spell registry schema: every entry has the fields its motion needs and no duplicates.

return function(t)
  local SPELLS = require("spells.all")

  local function is_name(v)
    return type(v) == "string" and v ~= ""
  end

  local function has_size(s)
    return s.radius or s.radius_prop or s.radius_cp
      or s.dash_range or s.dash_range_prop
  end

  t.test("registry loads a non-empty spell list", function()
    t.ok(type(SPELLS) == "table" and #SPELLS > 50, "expected the registry's spell list")
  end)

  t.test("every entry has required identity fields", function()
    for _, s in ipairs(SPELLS) do
      for _, field in ipairs({ "id", "name", "hero", "image", "motion" }) do
        t.ok(is_name(s[field]), ("%s: %s must be a non-empty string"):format(tostring(s.id), field))
      end
    end
  end)

  t.test("ids and names are unique", function()
    local ids, names = {}, {}
    for _, s in ipairs(SPELLS) do
      t.ok(not ids[s.id], "duplicate id " .. tostring(s.id))
      t.ok(not names[s.name], "duplicate name " .. tostring(s.name))
      ids[s.id], names[s.name] = true, true
    end
  end)

  t.test("motion and danger values are valid", function()
    local motions = { line = true, arc = true, aura = true, cone = true, target = true, wall = true }
    for _, s in ipairs(SPELLS) do
      t.ok(motions[s.motion], ("%s: unknown motion %s"):format(tostring(s.id), tostring(s.motion)))
      if s.danger ~= nil then
        t.ok(type(s.danger) == "number" and s.danger >= 1 and s.danger <= 5
          and s.danger == math.floor(s.danger), ("%s: danger must be an integer 1-5"):format(s.id))
      end
    end
  end)

  t.test("boolean flags and string properties have the right types", function()
    local bools = {
      "cc", "item", "dodge_off", "items_off", "untimed", "big_area", "carried", "flat",
      "follow_caster", "through", "around", "redirect", "steer", "turns", "click",
      "self", "solid", "dash", "shield", "late", "ally", "up", "block", "no_preview", "aim",
      "tracked",
    }
    local strings = {
      "ability", "modifier", "hit_modifier", "mark_modifier", "range_prop", "radius_prop",
      "angle_prop", "duration_prop", "wave_radius_prop", "wave_time_prop", "wall_length_prop",
      "lunge_prop", "dash_range_prop", "projectile", "warning", "cone_particle",
      "charge_particle", "release_anim", "release_particle", "wall_anim",
      "throw_anim", "cast_sound", "aim_anim", "dash_particle", "aim_particle",
    }
    for _, s in ipairs(SPELLS) do
      for _, k in ipairs(bools) do
        if s[k] ~= nil then
          t.ok(type(s[k]) == "boolean", ("%s: %s must be boolean"):format(s.id, k))
        end
      end

      for _, k in ipairs(strings) do
        if s[k] ~= nil then
          t.ok(type(s[k]) == "string" and s[k] ~= "", ("%s: %s must be a non-empty string"):format(s.id, k))
        end
      end

      -- animation tells may name one clip or map several clips to their seconds
      for _, k in ipairs({ "charge_anim", "lob_anim" }) do
        if s[k] ~= nil then
          local v = s[k]
          local valid = (type(v) == "string" and v ~= "") or (type(v) == "table" and next(v) ~= nil)
          t.ok(valid, ("%s: %s must be a clip name or a clip table"):format(s.id, k))
        end
      end

      if s.aim_gap ~= nil then
        t.ok(type(s.aim_gap) == "table" or type(s.aim_gap) == "number", s.id .. ": aim_gap must be a table or number")
      end

      if s.stays ~= nil then
        t.ok(type(s.stays) == "boolean" or (type(s.stays) == "number" and s.stays >= 0),
          s.id .. ": stays must be boolean or a non-negative duration")
      end

      for _, k in ipairs({ "particles", "skip", "classes", "blocked_by", "scatter" }) do
        if s[k] ~= nil then
          t.ok(type(s[k]) == "table", ("%s: %s must be a table"):format(s.id, k))
        end
      end

      if s.echo ~= nil then
        t.ok(type(s.echo) == "number", s.id .. ": echo must be a number")
      end
    end
  end)

  t.test("line entries have reach, width and something that moves or fires", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "line" then
        t.ok(s.range or s.range_prop, s.id .. ": line needs range or range_prop")
        t.ok(type(s.width) == "number" and s.width > 0, s.id .. ": line needs a positive width")
        t.ok(s.speed or s.modifier or s.untimed or s.redirect or s.release or s.charge_anim,
          s.id .. ": line needs a speed, modifier, untimed/redirect flag or release/charge")
        if s.speed ~= nil then
          t.ok(type(s.speed) == "number" and s.speed > 0, s.id .. ": speed must be positive")
        end
      end
    end
  end)

  t.test("arc entries have a size and a way to be followed", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "arc" then
        t.ok(has_size(s), s.id .. ": arc needs radius/radius_prop/radius_cp")
        t.ok(s.projectile or s.warning or s.modifier or s.speed or s.follow_caster or s.lob_anim,
          s.id .. ": arc needs a projectile, warning, modifier, speed or follow_caster")
      end
    end
  end)

  t.test("cone entries have reach, a hit time and a trigger", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "cone" then
        t.ok(s.range or s.range_prop, s.id .. ": cone needs range or range_prop")
        t.ok(s.aim or s.modifier or s.cone_particle or s.charge_anim,
          s.id .. ": cone needs aim, modifier, cone_particle or charge_anim")
        t.ok(type(s.cone_time) == "number", s.id .. ": cone needs cone_time")
      end
    end
  end)

  t.test("aura entries have a radius", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "aura" then
        t.ok(s.radius or s.radius_prop, s.id .. ": aura needs radius or radius_prop")
      end
    end
  end)

  t.test("target entries carry a tell and a valid hit delay", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "target" then
        if s.hit_delay ~= nil then
          t.ok(type(s.hit_delay) == "number" and s.hit_delay >= 0, s.id .. ": hit_delay must be >= 0")
        end

        t.ok(s.mark_modifier or s.particles or s.target_particles or s.hit_delay,
          s.id .. ": target needs mark_modifier, particles, target_particles or hit_delay")
      end
    end
  end)

  t.test("wall entries have geometry and duration", function()
    for _, s in ipairs(SPELLS) do
      if s.motion == "wall" then
        t.ok(type(s.width) == "number" and s.width > 0, s.id .. ": wall needs width")
        t.ok(s.range or s.range_prop, s.id .. ": wall needs range or range_prop")
        t.ok(s.duration or s.duration_prop, s.id .. ": wall needs duration or duration_prop")
        t.ok(s.wall_length or s.wall_length_prop, s.id .. ": wall needs wall_length or wall_length_prop")
      end
    end
  end)
end
