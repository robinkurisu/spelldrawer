-- Headless test suite: run with `lua tests/run.lua` from the repository root (stock Lua 5.4,
-- no game client). Each spec gets a table of assertions and returns nothing; failures are caught
-- per test so one broken check does not hide the others.

local here = arg[0]:match("^(.*)[/\\][^/\\]+$") or "."
local root = here:match("^(.*)[/\\]tests$")
if not root then
  root = here == "tests" and "." or here
end

-- allow running from inside tests/ as well as `lua tests/run.lua` from the repository root
local probe = io.open(root .. "/spelldrawer.lua", "rb")
if not probe and root ~= ".." then
  root = ".."
elseif probe then
  probe:close()
end

package.path = root .. "/?.lua;" .. package.path

-- Minimal stand-ins for the game globals some modules touch at load time. Real globals win if the
-- suite is ever run inside the game.
Enum = Enum or {
  FontCreate = { FONTFLAG_ANTIALIAS = 16 },
  ButtonCode = { KEY_NONE = 0 },
  GroupSide = {},
}
Render = Render or { LoadFont = function() return 1 end }
Color = Color or function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
Vector = Vector or function(x, y, z) return { x = x, y = y, z = z } end
Vec2 = Vec2 or function(x, y) return { x = x, y = y } end
HERO_LIB = HERO_LIB or {
  get_stamina = function() return 100 end,
  is_same_team = function() return false end,
  get_hero_id = function() return 0 end,
}

local tests = {}
local function test(name, fn)
  tests[#tests + 1] = { name = name, fn = fn }
end

local function fmt(v)
  if type(v) == "string" then
    return ("%q"):format(v)
  end

  return tostring(v)
end

local function deep_equal(a, b)
  if a == b then
    return true
  end

  if type(a) ~= "table" or type(b) ~= "table" then
    return false
  end

  for k, v in pairs(a) do
    if not deep_equal(v, b[k]) then
      return false
    end
  end

  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end

  return true
end

local function ok(v, msg)
  if not v then
    error(msg or ("expected truthy, got " .. fmt(v)), 2)
  end
end

local function eq(actual, expected, msg)
  if not deep_equal(actual, expected) then
    error((msg and msg .. ": " or "") .. "expected " .. fmt(expected) .. ", got " .. fmt(actual), 2)
  end
end

local function near(actual, expected, tol, msg)
  tol = tol or 1e-6
  if type(actual) ~= "number" or math.abs(actual - expected) > tol then
    error((msg and msg .. ": " or "") .. "expected " .. fmt(expected) .. " +/- " .. tostring(tol)
      .. ", got " .. fmt(actual), 2)
  end
end

local function contains(haystack, needle, msg)
  if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
    error((msg and msg .. ": " or "") .. fmt(haystack) .. " does not contain " .. fmt(needle), 2)
  end
end

local function matches(str, pattern, msg)
  if type(str) ~= "string" or not str:match(pattern) then
    error((msg and msg .. ": " or "") .. fmt(str) .. " does not match " .. fmt(pattern), 2)
  end
end

local function read_file(path)
  local f, err = io.open(path, "rb")
  if not f then
    error("cannot read " .. path .. ": " .. tostring(err), 2)
  end

  local data = f:read("a")
  f:close()
  return data
end

local function exists(path)
  local f = io.open(path, "rb")
  if f then
    f:close()
    return true
  end

  return false
end

local t = {
  root = root, test = test, ok = ok, eq = eq, near = near, contains = contains,
  matches = matches, read_file = read_file, exists = exists,
}

local specs = {
  "spell_registry",
  "changelog",
  "detect_predict",
  "dispel_rules",
  "utils_helpers",
  "data_integrity",
  "simulator_record",
  "simulator_score",
  "simulator_spells",
  "simulator_handlers",
  "evade_common",
  "evade_core",
  "evade_plan",
  "evade_zones",
  "auto_update",
  "repo_checks",
}

for _, name in ipairs(specs) do
  local path = root .. "/tests/spec/" .. name .. ".lua"
  local chunk, err = loadfile(path)
  if not chunk then
    error("cannot load " .. path .. ": " .. tostring(err))
  end

  chunk()(t)
end

local passed, failed = 0, 0
for _, item in ipairs(tests) do
  local ok_run, err = pcall(item.fn)
  if ok_run then
    passed = passed + 1
    io.write("ok " .. item.name .. "\n")
  else
    failed = failed + 1
    io.write("FAIL " .. item.name .. ": " .. tostring(err) .. "\n")
  end
end

io.write(("%d passed, %d failed\n"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
