-- The Spell Simulator's scoreboard: simulator/score.lua's counts on screen, the totals and each
-- breakdown in a few rows; the spell by spell detail is in the log.

local U = require("utils.all")
local scores = require("simulator.score")

local CFG = U.CFG
local fmt = U.fmt
local most_hit = scores.most_hit
local MODE_NAME = scores.MODE_NAME
local WARN_NAME = scores.WARN_NAME
local WEIGHTS = scores.WEIGHTS

local ROWS = 5 -- spells the scoreboard lists, those that hit most first
local WHY_ROWS = 3 -- reasons for no way out it lists, the most common first
local WHY_LEN = 38 -- characters of a reason that fit its row
-- the Evade Weights, as the scoreboard names them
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
  local score = scores.current()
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
    local moved_n = score.ways[2].n
    bucket("Moved by Weights", score.ways[2])
    row("Moved on Average", fmt("%.1f m", score.apart_sum / moved_n / m))
    row("Out Later By", fmt("%.2f s   (most %.2f s)", score.late_sum / moved_n, score.late_max))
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
  if not (font and bold) or not simulating and scores.current().n == 0 then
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
  draw = draw,
}
