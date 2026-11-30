-- Evade Path, a debug view: every cell the dodge's search looked at, the path it chose, the safe
-- spot, and what it decided (walk, dash, parry or nothing) with the times.

local U = require("spelldrawer_util")

local S = U.state
local fmt = U.fmt

local PULSE_PERIOD = require("draw.common").PULSE_PERIOD
local state = require("draw.common").state
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local stroke = require("draw.shapes").stroke
local world_ring = require("draw.shapes").world_ring
local world_pin = require("draw.shapes").world_pin
local text = require("draw.shapes").text

local SAFE = Color(90, 230, 130) -- the dodge's safe spot and path
local BLOCKED = Color(160, 160, 160, 110) -- a cell you can't stand on or step to
local DASH = Color(90, 190, 255) -- a dash, where walking is too slow
local COUNTER = Color(190, 120, 255) -- a Counterspell parry, where no move gets you out
local HOT = Color(255, 85, 85) -- a cell in danger, and no escape: red, as white reads as the grey of BLOCKED

-- every cell the search looked at: red in danger, grey where you can't stand or step, green safe;
-- expanded cells bigger
local function draw_cells(plan)
  for _, c in ipairs(plan.cells) do
    local p = project(Vector(c.x, c.y, c.z + 4))
    if p then
      local color = c.blocked and BLOCKED or rgba(c.hot and HOT or SAFE, 120)
      Render.FilledCircle(p, c.done and 3 or 2, color)
    end
  end
end

-- the color of what the dodge decided: green to walk, blue to dash, purple to parry with
-- Counterspell, red when nothing works and nothing is sent
local function plan_color(plan)
  if plan.mode == "dash" or plan.mode == "spell" then
    return DASH
  end

  if plan.mode == "counterspell" then
    return COUNTER
  end

  if plan.mode == "none" then
    return HOT
  end

  return SAFE
end

-- seconds as "0.00 s", or "?" when not known
local function secs(t)
  return t and fmt("%.2f s", t) or "?"
end

-- what the dodge decided, and when the spell hits
local function plan_label(plan)
  if plan.mode == "dash" then
    return fmt("dash, hits in %s", secs(plan.t))
  end

  if plan.mode == "spell" then
    return fmt("%s, hits in %s", plan.spell.name, secs(plan.t))
  end

  if plan.mode == "counterspell" then
    return fmt("%s, hits in %s", plan.parried and "parried" or "Counterspell", secs(plan.t))
  end

  if plan.mode == "none" then
    return fmt("no escape, hits in %s: %s", secs(plan.t), plan.why or "?")
  end

  return fmt("walk %s, hits in %s", secs(plan.walk), secs(plan.t))
end

-- the path, the point it walks to now, and the safe spot, pulsing
local function draw_goal(plan, goal, col)
  local pts = {}
  for i, n in ipairs(plan.path) do
    pts[i] = project(Vector(n.x, n.y, n.z + 4)) or false
  end

  stroke(pts, rgba(col, 50), 7)
  stroke(pts, rgba(col, 230), 2)
  local aim = plan.path[plan.k]
  if aim then
    world_ring(Vector(aim.x, aim.y, aim.z + 4), 12, rgba(col, 255), 2, 16)
  end

  local at = Vector(goal.x, goal.y, goal.z + 4)
  local p = (S.rt / PULSE_PERIOD) % 1
  world_ring(at, 24, rgba(col, 230), 2, 32)
  world_ring(at, 24 + 24 * p, rgba(col, 200 * (1 - p)), 2, 32)
  world_pin(at, col)
end

-- Evade Path: the dodge's plan, drawn
local function draw_dodge(plan)
  state.drawing = nil -- the path is no spell's: drawn at its own thickness, not the last spell's
  draw_cells(plan)
  local col = plan_color(plan)
  local goal = plan.goal
  if goal then
    draw_goal(plan, goal, col)
  end

  local spot = goal or plan.from
  local c = spot and project(Vector(spot.x, spot.y, spot.z + 4))
  if c then
    text(Vec2(c.x + 8, c.y - 8), plan_label(plan), col)
  end
end

return {
  draw_dodge = draw_dodge,
}
