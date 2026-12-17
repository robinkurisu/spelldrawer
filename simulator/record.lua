-- The Spell Simulator's machine-readable output: a small deterministic JSON encoder, a seed
-- chooser, and the null sentinel the simulator's records use for missing figures.

local M = {}
M.null = setmetatable({}, { __tostring = function() return "null" end })

local MAX_SEED = 999999 -- the Seed slider's top: a logged seed can always be typed back in
M.MAX_SEED = MAX_SEED

-- a run's seed: `want` when the Seed slider was set, otherwise one from the clock and game time
-- that still fits the slider (so a fresh run can be repeated by entering its logged seed)
local function seed(want, now, wall)
  want = tonumber(want)
  if want and want > 0 and want <= MAX_SEED then
    return math.floor(want + 0.5)
  end

  wall = tonumber(wall) or 0
  now = tonumber(now) or 0
  local s = (math.floor(wall) * 37 + math.floor(now * 997)) % MAX_SEED
  return math.floor(math.abs(s)) + 1
end

M.seed = seed

-- '"', '\\', and control characters escaped for JSON
local ESCAPES = {
  ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
  ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
}

local function quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return ESCAPES[c] or ("\\u%04x"):format(c:byte())
  end) .. '"'
end

-- JSON numbers: integers without a decimal point, other finite numbers with four decimals and a
-- dot (string.format can follow a comma locale; JSON always wants a dot). Nan/inf become null.
local function number(v)
  if v ~= v or v == math.huge or v == -math.huge then
    return "null"
  end

  local i = math.tointeger(v)
  if i then
    return ("%d"):format(i)
  end

  local s = ("%.4f"):format(v)
  return (s:gsub(",", "."))
end

local function is_array(t)
  local n = #t
  if n == 0 then
    return false
  end

  local count = 0
  for k in pairs(t) do
    if type(k) ~= "number" or math.tointeger(k) == nil or k < 1 or k > n then
      return false
    end

    count = count + 1
  end

  return count == n
end

-- deterministic JSON: array order kept, object keys sorted, so two identical records encode alike
local function enc(v)
  if v == nil or v == M.null then
    return "null"
  end

  local ty = type(v)
  if ty == "boolean" then
    return v and "true" or "false"
  elseif ty == "number" then
    return number(v)
  elseif ty == "string" then
    return quote(v)
  elseif ty ~= "table" then
    return quote(tostring(v))
  end

  if is_array(v) then
    local parts = {}
    for i = 1, #v do
      parts[i] = enc(v[i])
    end

    return "[" .. table.concat(parts, ",") .. "]"
  end

  local keys = {}
  for k in pairs(v) do
    keys[#keys + 1] = tostring(k)
  end

  table.sort(keys)
  local parts = {}
  for i, k in ipairs(keys) do
    local val = v[k]
    if val == nil then
      val = v[tonumber(k)]
    end

    parts[i] = quote(k) .. ":" .. enc(val)
  end

  return "{" .. table.concat(parts, ",") .. "}"
end

function M.encode(value)
  return enc(value)
end

return M
