-- Changelog layout and its agreement with spelldrawer.lua's VERSION and release/version.txt.

return function(t)
  local CHANGELOG = require("menu.changelog")

  local function semver(v)
    local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
    return a and { tonumber(a), tonumber(b), tonumber(c) }
  end

  local function newer_or_equal(x, y)
    if x[1] ~= y[1] then return x[1] > y[1] end
    if x[2] ~= y[2] then return x[2] > y[2] end
    return x[3] >= y[3]
  end

  local function source_version()
    local src = t.read_file(t.root .. "/spelldrawer.lua")
    local v = src:match('local VERSION = "([%d%.]+)"')
    t.ok(v, "spelldrawer.lua has no VERSION")
    return v, src
  end

  t.test("changelog is a newest-first list of semver entries", function()
    t.ok(type(CHANGELOG) == "table" and #CHANGELOG > 0, "expected changelog entries")
    local seen = {}
    local prev
    for i, entry in ipairs(CHANGELOG) do
      t.eq(type(entry), "table", "entry " .. i .. " must be a table")
      local ver, lines = entry[1], entry[2]
      t.ok(type(ver) == "string" and semver(ver), "entry " .. i .. " has invalid version " .. tostring(ver))
      t.ok(not seen[ver], "duplicate changelog version " .. ver)
      seen[ver] = true
      t.ok(type(lines) == "table" and #lines > 0, ver .. " has no lines")
      for j, line in ipairs(lines) do
        t.ok(type(line) == "string" and line ~= "", ("%s line %d must be a non-empty string"):format(ver, j))
      end

      if prev then
        t.ok(not newer_or_equal(semver(ver), semver(prev)),
          ("changelog order: %s must be older than %s"):format(ver, prev))
      end

      prev = ver
    end
  end)

  t.test("top changelog version matches spelldrawer.lua VERSION", function()
    local ver = source_version()
    t.eq(CHANGELOG[1][1], ver, "top changelog entry must match VERSION")
  end)

  t.test("release/version.txt is a size-matched build of a changelog version", function()
    local ver, src = source_version()
    t.contains(src, "local SHIPPED = false", "source must keep SHIPPED false")
    local text = t.read_file(t.root .. "/release/version.txt")
    local rver, size, sum = text:match("^%s*(%d+%.%d+%.%d+)%s+(%d+)%s*(%x*)%s*$")
    t.ok(rver, "release/version.txt has unexpected format: " .. text)
    t.ok(semver(rver), "release/version.txt has an invalid version")
    t.ok(t.exists(t.root .. "/release/evade.lua"), "release/evade.lua is missing")
    local code = t.read_file(t.root .. "/release/evade.lua")
    t.eq(#code, tonumber(size), "release size must match evade.lua")
    t.eq(code:sub(1, 4), "\27Lua", "release/evade.lua must be a Lua chunk")
    t.eq(code:byte(5), 0x66, "release/evade.lua must carry Umbrella's 0x66 version byte")
    t.eq(code:sub(6, 6), "\0", "release/evade.lua must have format byte 0")
    t.eq(code:sub(7, 12), "\25\147\13\10\26\10", "release/evade.lua must have Lua 5.4 LUAC_DATA")
    if sum and sum ~= "" then
      t.matches(sum, "^[0-9a-fA-F]+$", "release checksum must be hex")
    end

    local found = false
    for _, entry in ipairs(CHANGELOG) do
      if entry[1] == rver then
        found = true
        break
      end
    end
    t.ok(found, "release version " .. rver .. " must be in menu/changelog.lua")
    local function tuple(v)
      local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
      return { tonumber(a), tonumber(b), tonumber(c) }
    end
    if rver ~= ver then
      t.ok(not newer_or_equal(tuple(rver), tuple(ver)), "release cannot be newer than source VERSION")
    end
  end)
end
