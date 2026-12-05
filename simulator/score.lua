-- The Spell Simulator's scores: what each fake spell came to (simulator/handlers.lua's `record`),
-- counted by spell, by the dodge's answer, by the side it came from, by the warning it gave and by
-- whether the dodge gave its area up. simulator/handlers.lua logs each spell as it is judged, and
-- `summary` logs these counts when the simulator is switched off. simulator/board.lua shows them on
-- screen.

local U = require("utils.all")

local CFG = U.CFG
local S = U.state
local fmt = U.fmt

-- the sides a spell comes from, clockwise from where you look; 0 is one dropped on you
local SECTORS = { "Front", "Front Right", "Right", "Behind Right", "Behind", "Behind Left", "Left", "Front Left" }
-- the dodge's answers (a plan's `mode`), in the order listed, and how each reads
local MODES = { "walk", "dash", "spell", "counterspell", "none", "no plan" }
local MODE_NAME = { walk = "walk", dash = "dash", spell = "escape spell",
  counterspell = "Counterspell", none = "no way out", ["no plan"] = "no plan" }
-- the warning rows: the seconds a spell gave you from showing to hitting, split at WARNS
local WARNS = { 0.3, 0.6, 1 }
local WARN_NAME = { "under 0.3 s", "0.3 to 0.6 s", "0.6 to 1 s", "over 1 s" }
local CLIP = 0.5 * CFG.UNITS_PER_M -- units: a hit less deep in your body than this only clipped you
local SPELLS_MAX = 15 -- spells the summary lists, those that hit most first
local WHYS_MAX = 8 -- reasons for no way out it lists, the most common first
-- the Evade Weights, as the dodge names them
local WEIGHTS = { "retreat", "team", "cover", "momentum" }

local score -- the counts since the simulator was last switched on

-- empties the scores
local function reset()
  score = {
    since = S.now, -- when the run began
    n = 0, hit = 0, blocked = 0, -- spells judged; those that hit; those a Counterspell parry took
    streak = 0, best = 0, -- spells in a row that didn't hit, now and at most
    names = {}, modes = {}, sides = {}, -- { key, n, hit } by spell name, by answer, by sector
    warns = {}, gave = {}, -- by warning time (WARN_NAME's index); by whether its area was given up (1 no, 2 yes)
    whys = {}, -- by the reason no way out was found, hits only
    ways = {}, -- by where the plan went: 1 the shortest way out, 2 a spot the Evade Weights moved it to
    pulls = {}, -- the spells of `ways[2]`, by the weight that counted most for the spot taken
    apart_sum = 0, apart_n = 0, -- units between that spot and the shortest way out: summed, counted
    late_sum = 0, late_max = 0, -- seconds later it had you out than the shortest would: summed, the most
    clipped = 0, square = 0, -- hits less deep in your body than CLIP, and the rest
    gap_sum = 0, gap_n = 0, close = nil, -- units a dodged spell's edge was from your body: summed, counted, the least
    react_sum = 0, react_n = 0, -- seconds from a spell showing to the dodge's first plan
  }
end

reset()

-- the name of sector `k`
local function side_name(k)
  return SECTORS[k] or "On You"
end

-- counts one spell under `key` in `t`
local function bump(t, key, hit)
  local b = t[key]
  if not b then
    b = { key = key, n = 0, hit = 0 }
    t[key] = b
  end

  b.n, b.hit = b.n + 1, b.hit + (hit and 1 or 0)
end

-- which of WARN_NAME's rows a spell that gave you `t` seconds is in
local function warn_row(t)
  for i, edge in ipairs(WARNS) do
    if t < edge then
      return i
    end
  end

  return #WARNS + 1
end

-- Counts a hit's reasons for no way out: `why` is the dodge's, one for each escape it tried, joined
-- by ", ". One reason may hold commas of its own inside brackets ("Warp Stone not ready (in_cd
-- true, ...)"): split only outside them. Numbers read N, so one reason with other figures is one
-- row
local function count_whys(why)
  local depth, from = 0, 1
  local function count(to)
    local key = why:sub(from, to):gsub("%d+%.?%d*", "N")
    if key ~= "" then
      bump(score.whys, key, true)
    end
  end

  for i = 1, #why do
    local c = why:sub(i, i)
    if c == "(" then
      depth = depth + 1
    elseif c == ")" then
      depth = math.max(0, depth - 1)
    elseif c == "," and depth == 0 and why:sub(i + 1, i + 1) == " " then
      count(i - 1)
      from = i + 2
    end
  end

  count(#why)
end

-- A judged spell: `name`, `result` ("hit", "dodged" or "blocked"), `sector` it came from (0: on
-- you), the dodge's `mode` while it was up, `warn` (seconds it gave you from showing to hitting),
-- `gave` (a plan gave its area up to get out of the others), `weighted` (false: its plan took the
-- shortest way out; true: the Evade Weights took another spot, `apart` units off it, mostly for the
-- weight `pull`, out `late` seconds later; nil: a plan with no spot to choose), and when known `gap`
-- (units it missed your body by), `depth` (units a hit reached into your body), `react` (seconds
-- until the dodge's first plan) and `why` (a hit's reasons for no way out).
local function record(r)
  local hit = r.result == "hit"
  score.n = score.n + 1
  score.hit = score.hit + (hit and 1 or 0)
  score.blocked = score.blocked + (r.result == "blocked" and 1 or 0)
  score.streak = hit and 0 or score.streak + 1
  score.best = math.max(score.best, score.streak)
  bump(score.names, r.name, hit)
  bump(score.modes, r.mode, hit)
  bump(score.sides, r.sector, hit)
  bump(score.warns, warn_row(r.warn), hit)
  bump(score.gave, r.gave and 2 or 1, hit)
  if r.weighted ~= nil then
    bump(score.ways, r.weighted and 2 or 1, hit)
  end

  if r.weighted then
    score.apart_sum, score.apart_n = score.apart_sum + r.apart, score.apart_n + 1
    score.late_sum = score.late_sum + (r.late or 0)
    score.late_max = math.max(score.late_max, r.late or 0)
    if r.pull then
      bump(score.pulls, r.pull, hit)
    end
  end

  if hit and r.depth then
    local clipped = r.depth < CLIP
    score.clipped = score.clipped + (clipped and 1 or 0)
    score.square = score.square + (clipped and 0 or 1)
  end

  if hit and r.why then
    count_whys(r.why)
  end

  if r.gap then
    score.gap_sum, score.gap_n = score.gap_sum + r.gap, score.gap_n + 1
    score.close = math.min(score.close or math.huge, r.gap)
  end

  if r.react then
    score.react_sum, score.react_n = score.react_sum + r.react, score.react_n + 1
  end
end

-- "dodged/spells (share)" of bucket `b`
local function tally(b)
  return fmt("%d/%d (%d%%)", b.n - b.hit, b.n, math.floor((b.n - b.hit) / b.n * 100 + 0.5))
end

-- the buckets of `t` with a hit, those with most hits first
local function most_hit(t)
  local out = {}
  for _, b in pairs(t) do
    if b.hit > 0 then
      out[#out + 1] = b
    end
  end

  table.sort(out, function(a, b)
    if a.hit ~= b.hit then
      return a.hit > b.hit
    end

    if a.n ~= b.n then
      return a.n > b.n
    end

    return a.key < b.key
  end)

  return out
end

-- one summary line: `title`, then each of `t`'s buckets in the order of `keys`, named by `name`
local function log_buckets(title, t, keys, name)
  local out = {}
  for _, k in ipairs(keys) do
    if t[k] then
      out[#out + 1] = fmt("%s %s", name(k), tally(t[k]))
    end
  end

  U.log("sim summary, %s (dodged/spells): %s", title, table.concat(out, "; "))
end

-- Logs the run since the simulator was switched on, a line a breakdown; nothing with no spell
-- judged. Called as it is switched off
local function summary()
  local n, m = score.n, CFG.UNITS_PER_M
  if n == 0 then
    return
  end

  U.log("sim summary: %d spells in %.0f s: %d dodged (%d%%), %d blocked, %d hit (%d clipped, %d square);"
    .. " best streak %d", n, math.abs(S.now - score.since), n - score.hit - score.blocked,
    math.floor((n - score.hit) / n * 100 + 0.5), score.blocked, score.hit, score.clipped,
    score.square, score.best)
  U.log("sim summary, room and timing: closest call %s, average clearance %s, average first plan %s",
    score.close and fmt("%.2f m", score.close / m) or "none",
    score.gap_n > 0 and fmt("%.2f m", score.gap_sum / score.gap_n / m) or "none",
    score.react_n > 0 and fmt("%.2f s", score.react_sum / score.react_n) or "none")
  log_buckets("by warning time", score.warns, { 1, 2, 3, 4 }, function(k) return WARN_NAME[k] end)
  log_buckets("by given up", score.gave, { 1, 2 }, function(k) return k == 1 and "kept" or "given up" end)
  log_buckets("by answer", score.modes, MODES, function(k) return MODE_NAME[k] end)
  log_buckets("by side", score.sides, { 1, 2, 3, 4, 5, 6, 7, 8, 0 }, side_name)
  log_buckets("by evade weights", score.ways, { 1, 2 },
    function(k) return k == 1 and "the shortest way out" or "moved by the weights" end)
  if score.apart_n > 0 then
    log_buckets(fmt("those moved, %.1f m off the shortest and out %.2f s later on average (%.2f s at "
      .. "most), by the weight that moved them", score.apart_sum / score.apart_n / m,
      score.late_sum / score.apart_n, score.late_max), score.pulls, WEIGHTS, function(k) return k end)
  end

  local spells, whys = {}, {}
  for i, b in ipairs(most_hit(score.names)) do
    if i > SPELLS_MAX then
      break
    end

    spells[i] = fmt("%s %s", b.key, tally(b))
  end

  for i, b in ipairs(most_hit(score.whys)) do
    if i > WHYS_MAX then
      break
    end

    whys[i] = fmt("%s x%d", b.key, b.n)
  end

  if #spells > 0 then
    U.log("sim summary, hit most (dodged/spells): %s", table.concat(spells, "; "))
  end

  if #whys > 0 then
    U.log("sim summary, why no way out (hits): %s", table.concat(whys, "; "))
  end
end

-- the counts since the simulator was last switched on: a new table each run, so not one to keep
local function current()
  return score
end

return {
  side_name = side_name,
  record = record,
  reset = reset,
  summary = summary,
  current = current,
  most_hit = most_hit,
  MODE_NAME = MODE_NAME,
  WARN_NAME = WARN_NAME,
  WEIGHTS = WEIGHTS,
}
