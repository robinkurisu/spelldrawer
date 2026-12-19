-- Evade Path, a debug view: every cell the dodge's search looked at, the path it chose, the safe
-- spot, and what it decided (walk, dash, parry or nothing) with the times.

local U = require("utils.all")
local C = require("draw.common")
local D = require("draw.shapes")

local S, fmt = U.state, U.fmt

local SAFE = Color(90, 230, 130) -- the dodge's safe spot and path
local BLOCKED = Color(160, 160, 160, 110) -- a cell you can't stand on or step to
local DASH = Color(90, 190, 255) -- a dash, where walking is too slow
local COUNTER = Color(190, 120, 255) -- a Counterspell parry, where no move gets you out
local HOT = Color(255, 85, 85) -- a cell in danger, and no escape
local HOT_CELL, SAFE_CELL = D.rgba(HOT, 120), D.rgba(SAFE, 120)
local MODE_COLOR = { dash = DASH, spell = DASH, counterspell = COUNTER, none = HOT }

-- every cell the search looked at: red in danger, grey blocked, green safe; expanded cells bigger
local function draw_cells(plan)
  for _, c in pairs(plan.cells) do
    local p = D.project(Vector(c.x, c.y, c.z + 4))
    if p then
      Render.FilledCircle(p, c.done and 3 or 2, c.blocked and BLOCKED or c.hot and HOT_CELL or SAFE_CELL)
    end
  end
end

local function secs(t)
  return t and fmt("%.2f s", t) or "?"
end

-- what the dodge decided, and when the spell hits
local function plan_label(plan)
  local m = plan.mode
  local head = m == "dash" and "dash"
    or m == "spell" and plan.spell.name
    or m == "counterspell" and (plan.parried and "parried" or "Counterspell")
    or m == "none" and "no escape"
    or "walk " .. secs(plan.walk)
  return fmt("%s, hits in %s%s", head, secs(plan.t), m == "none" and ": " .. (plan.why or "?") or "")
end

-- the path, the point it walks to now, and the safe spot, pulsing
local function draw_goal(plan, goal, col)
  local pts = {}
  for i, n in ipairs(plan.path) do
    pts[i] = D.project(Vector(n.x, n.y, n.z + 4)) or false
  end

  D.glow_stroke(pts, col)
  local aim = plan.path[plan.k]
  if aim then
    D.world_ring(Vector(aim.x, aim.y, aim.z + 4), 12, D.rgba(col, 255), 2, 16)
  end

  local at = Vector(goal.x, goal.y, goal.z + 4)
  local p = (S.rt / C.PULSE_PERIOD) % 1
  D.world_ring(at, 24, D.rgba(col, 230), 2, 32)
  D.world_ring(at, 24 + 24 * p, D.rgba(col, 200 * (1 - p)), 2, 32)
  D.world_pin(at, col)
end

-- Evade Path: the dodge's plan, drawn
local function draw_dodge(plan)
  draw_cells(plan)
  local col = MODE_COLOR[plan.mode] or SAFE
  if plan.goal then draw_goal(plan, plan.goal, col) end
  local spot = plan.goal or plan.from
  if spot then
    D.world_label(Vector(spot.x, spot.y, spot.z + 4), plan_label(plan), col, 8, -8, true)
  end
end

return {
  draw_dodge = draw_dodge,
}
