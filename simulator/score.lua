-- The Spell Simulator's scores: what each fake spell came to (simulator/spells.lua's `record`), counted
-- by spell, by the dodge's answer, by the side it came from, by the warning it gave and by whether
-- the dodge gave its area up. simulator/spells.lua logs each spell as it is judged, and `summary`
-- logs these counts when the simulator is switched off. On screen, the scoreboard (`draw`): the
-- totals and each breakdown in a few rows; the spell by spell detail is in the log.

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
local ROWS = 5 -- spells the scoreboard lists, those that hit most first
local WHY_ROWS = 3 -- reasons for no way out it lists, the most common first
local WHY_LEN = 38 -- characters of a reason that fit its row
-- the Evade Weights, as the dodge names them, and as the scoreboard does
local WEIGHTS = { "retreat", "team", "cover", "momentum" }
local WEIGHT_NAME = { retreat = "Retreat", team = "Team", cover = "Cover", momentum = "Momentum" }
-- the answers that sent something, and the two that sent nothing: those are scored by how seldom
-- they come up, not by how many of their spells were dodged (few are, by their nature)
local ANSWERED = { "walk", "dash", "spell", "counterspell" }
local UNANSWERED = { "none", "no plan" }
local OFTEN = 0.25 -- the share of all spells left unanswered that reads full red
local FIT = 0.94 -- the share of the screen's height the scoreboard may take: taller, it is drawn smaller
local TEXT, DIM = Color(220, 220, 225), Color(150, 150, 160)
local GOOD, BAD = Color(90, 230, 130), Color(255, 85, 85) -- dodges, hits

local font, bold -- the scoreboard's fonts: nil when they don't load, and it isn't drawn
do
  local flag = Enum and Enum.FontCreate and Enum.FontCreate.FONTFLAG_ANTIALIAS or 16
  local ok, h = pcall(Render.LoadFont, "Tahoma", flag, 400)
  if ok then font = h end

  ok, h = pcall(Render.LoadFont, "Tahoma", flag, 700)
  if ok then bold = h end
end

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

-- red at `f` 0 to green at 1
local function rate_color(f)
  return Color(math.floor(BAD.r + (GOOD.r - BAD.r) * f), math.floor(BAD.g + (GOOD.g - BAD.g) * f),
    math.floor(BAD.b + (GOOD.b - BAD.b) * f), 255)
end

-- The scoreboard's rows, top to bottom: { left, right, color, font }. The totals; the spells that
-- hit most; then the breakdowns (the log's summary has them all, and by side), a row for each of
-- its buckets with a spell in it, as "dodged / spells  share", green the more were dodged.
-- Unanswered counts the other way: its rows are how many spells got no answer, green the fewer
local function board_rows()
  local rows = {}
  local function row(left, right, color, strong)
    rows[#rows + 1] = { left, right, color or TEXT, strong and bold or font }
  end

  local function bucket(name, b)
    row(name, fmt("%d / %d   %d%%", b.n - b.hit, b.n, math.floor((b.n - b.hit) / b.n * 100 + 0.5)),
      rate_color((b.n - b.hit) / b.n))
  end

  local n, m = score.n, CFG.UNITS_PER_M
  row("Spell Simulator", n > 0 and fmt("%d%% dodged", math.floor((n - score.hit) / n * 100 + 0.5))
    or "no spells yet", TEXT, true)
  row("Dodged", tostring(n - score.hit - score.blocked), GOOD)
  row("Blocked", tostring(score.blocked), GOOD)
  row("Hit", fmt("%d   (%d clipped, %d square)", score.hit, score.clipped, score.square), BAD)
  row("Streak", fmt("%d   (best %d)", score.streak, score.best))
  row("Closest Call", score.close and fmt("%.1f m", score.close / m) or "-")
  row("Average Clearance", score.gap_n > 0 and fmt("%.1f m", score.gap_sum / score.gap_n / m) or "-")
  row("First Plan After", score.react_n > 0 and fmt("%.2f s", score.react_sum / score.react_n) or "-")

  local worst = most_hit(score.names)
  if #worst > 0 then
    row("Hit Most", "hits / spells", DIM, true)
  end

  for i, b in ipairs(worst) do
    if i > ROWS then
      break
    end

    -- the share that hit, red the more of them did
    row(b.key, fmt("%d / %d   %d%%", b.hit, b.n, math.floor(b.hit / b.n * 100 + 0.5)),
      rate_color((b.n - b.hit) / b.n))
  end

  if n == 0 then
    return rows
  end

  row("Answer", "dodged / spells", DIM, true)
  for _, k in ipairs(ANSWERED) do
    if score.modes[k] then
      bucket(MODE_NAME[k], score.modes[k])
    end
  end

  -- how often the dodge sent nothing, of every spell: green when seldom
  row("Unanswered", "spells / all", DIM, true)
  for _, k in ipairs(UNANSWERED) do
    local b = score.modes[k] or { n = 0 }
    row(MODE_NAME[k], fmt("%d / %d   %d%%", b.n, n, math.floor(b.n / n * 100 + 0.5)),
      rate_color(1 - math.min(1, b.n / n / OFTEN)))
  end

  row("Warning Time", "dodged / spells", DIM, true)
  for i, name in ipairs(WARN_NAME) do
    if score.warns[i] then
      bucket(name, score.warns[i])
    end
  end

  -- Evade Weights: the spells whose plan took the shortest way out against those the weights
  -- moved to another spot, how far off that was, and which weight moved it
  if score.ways[1] or score.ways[2] then
    row("Evade Weights", "dodged / spells", DIM, true)
  end

  if score.ways[1] then
    bucket("Shortest Way Out", score.ways[1])
  end

  if score.ways[2] then
    bucket("Moved by Weights", score.ways[2])
    row("Moved on Average", fmt("%.1f m", score.apart_sum / score.apart_n / m))
    row("Out Later By", fmt("%.2f s   (most %.2f s)", score.late_sum / score.apart_n, score.late_max))
    for _, k in ipairs(WEIGHTS) do
      if score.pulls[k] then
        bucket("by " .. WEIGHT_NAME[k], score.pulls[k])
      end
    end
  end

  if score.gave[2] then
    row("Given Up", "dodged / spells", DIM, true)
    bucket("for the others", score.gave[2])
  end

  local whys = most_hit(score.whys)
  if #whys > 0 then
    row("Why No Way Out", "hits", DIM, true)
  end

  for i, b in ipairs(whys) do
    if i > WHY_ROWS then
      break
    end

    row(#b.key > WHY_LEN and b.key:sub(1, WHY_LEN - 2) .. ".." or b.key, tostring(b.n), BAD)
  end

  return rows
end

-- Once a frame, from on_draw while the Scoreboard switch is on: the scoreboard, at the screen's top
-- left, drawn smaller when its rows would run off the bottom. With the simulator off (`simulating`
-- false) it stays up while it has scores to read, so not in a match after a fresh load.
-- shortcut: a fixed spot, not dragged; make it movable if it covers something
local function draw(simulating)
  if not (font and bold) or not simulating and score.n == 0 then
    return
  end

  local rows = board_rows()
  local ok, scale = pcall(Menu.Scale)
  local screen = Render.ScreenSize().y
  local s = math.min((ok and tonumber(scale) or 100) / 100, screen * FIT / (24 + #rows * 18))
  local w, pad, lh = 300 * s, 12 * s, 18 * s
  local x, y = 24 * s, screen * (1 - FIT) / 2
  local h = 2 * pad + #rows * lh
  Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), Color(18, 18, 22, 225), 8 * s)
  Render.Rect(Vec2(x, y), Vec2(x + w, y + h), Color(255, 255, 255, 25), 8 * s)
  for i, r in ipairs(rows) do
    local ry = y + pad + (i - 1) * lh
    Render.Text(r[4], 13 * s, r[1], Vec2(x + pad, ry), r[3])
    Render.Text(r[4], 13 * s, r[2], Vec2(x + w - pad - Render.TextSize(r[4], 13 * s, r[2]).x, ry), r[3])
  end
end

return {
  side_name = side_name,
  record = record,
  reset = reset,
  summary = summary,
  draw = draw,
}
