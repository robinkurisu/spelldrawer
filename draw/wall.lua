-- "wall" spells: a line laid on the ground (Grasping Hands), drawn where its hands are: its ground
-- particles' own spots, joined neighbour to neighbour, `width` each side, so it follows the wall as
-- it lies. What isn't a wall is not drawn: a wrong line would keep you from walking where you may.
-- No hit time: a danger for as long as it is up, and the guard keeps your keys from walking you
-- over it.

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui

local CFG = U.CFG
local S = U.state
local handle = U.handle
local M = CFG.UNITS_PER_M

local areas = require("draw.common").areas
local zone = require("draw.common").zone
local duration = require("draw.common").duration
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local quad = require("draw.shapes").quad
local stroke = require("draw.shapes").stroke
local text = require("draw.shapes").text

local WALL_MIN = 3 -- spots before a wall is drawn
local WALL_GAP = 3 -- meters between neighbouring spots that are still one wall (hands are 1 m apart)
local WALL_APART = 0.5 -- seconds: hands seen this close after the last are the same cast's

local wall_drawn = {} -- spell id .. caster -> the draw pass (its S.zones table) his walls were drawn in

-- the two spots furthest apart, and how far apart they are
local function wall_axis(pts)
  local a, b, span = pts[1], pts[1], 0
  for i = 1, #pts do
    for j = i + 1, #pts do
      local d = (pts[i].x - pts[j].x) ^ 2 + (pts[i].y - pts[j].y) ^ 2
      if d > span then
        a, b, span = pts[i], pts[j], d
      end
    end
  end

  return a, b, math.sqrt(span)
end

-- Debug Mode: a wall's spots, length, and how far they stray from a straight line
local function log_wall(rec, pts, spell, span, ok, a, ux, uy)
  rec.wall_log = S.now
  local off = 0
  for _, p in ipairs(pts) do
    off = math.max(off, math.abs((p.x - a.x) * uy - (p.y - a.y) * ux))
  end

  local why = ""
  if not ok then
    why = #pts < WALL_MIN and ", too few to draw" or ", too long to be one: not drawn"
  end

  U.log("%s wall: %d spots, %.1f m end to end, up to %.1f m off a straight line%s", spell.name,
    #pts, span / M, off / M, why)
end

-- neighbouring spots close enough to be one wall, as segments, each a danger lane for the dodge
local function wall_segments(pts, w)
  local segs = {}
  for i = 2, #pts do
    local p, q = pts[i - 1], pts[i]
    if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= (WALL_GAP * M) ^ 2 then
      table.insert(segs, { p, q })
      zone({ kind = "lane", x = p.x, y = p.y, z = p.z, bx = q.x, by = q.y, bz = q.z, r = w,
        wall = true })
    end
  end

  return segs
end

-- each segment as a strip on the floor, `w` each side of the wall's axis (ux, uy)
local function draw_segments(segs, ux, uy, w, color)
  local nx, ny = -uy * w, ux * w
  for _, sg in ipairs(segs) do
    local p, q = sg[1], sg[2]
    local l1 = project(Vector(p.x + nx, p.y + ny, p.z + 4))
    local l2 = project(Vector(q.x + nx, q.y + ny, q.z + 4))
    local r1 = project(Vector(p.x - nx, p.y - ny, p.z + 4))
    local r2 = project(Vector(q.x - nx, q.y - ny, q.z + 4))
    quad(l1, l2, r2, r1, rgba(color, 40))
    stroke({ l1 or false, l2 or false }, rgba(color, 220), 2)
    stroke({ r1 or false, r2 or false }, rgba(color, 220), 2)
  end
end

-- One wall's spots `pts`, in order along its axis; `rec` holds its Debug Mode log timer. Not a wall
-- with fewer than WALL_MIN spots, or longer than `wall_max` m, or her own wall's length if that is
-- longer: it grows with her upgrades, and hands lie up to 1.08 times it.
local function draw_hands(pts, rec, spell, color, owner)
  local a, b, span = wall_axis(pts)
  local len = owner and spell.wall_length
    and U.ability_value(owner, spell, spell.wall_length_prop, spell.wall_length) or 0
  local ok = #pts >= WALL_MIN and span <= math.max((spell.wall_max or 26) * M, len * 1.15)
  local ux = ok and (b.x - a.x) / math.max(1, span) or 0
  local uy = ok and (b.y - a.y) / math.max(1, span) or 0
  table.sort(pts, function(p, q)
    return (p.x - a.x) * ux + (p.y - a.y) * uy < (q.x - a.x) * ux + (q.y - a.y) * uy
  end)

  if ui.sp_debug:Get() and S.now - (rec.wall_log or -math.huge) > 1 then
    log_wall(rec, pts, spell, span, ok, a, ux, uy)
  end

  if not ok then
    return
  end

  local w = (spell.width or 0.75) * M
  local segs = wall_segments(pts, w)
  if not areas() then
    return -- hidden, but Evade still dodges it
  end

  draw_segments(segs, ux, uy, w, color)
  local c = project(pts[math.ceil(#pts / 2)])
  if ui.sp_labels:Get() and c then
    text(Vec2(c.x + 8, c.y - 8), spell.name, color)
  end
end

-- The groups of `owner`'s walls of `spell`, or nil when they were drawn already this pass: each
-- hand is a group of its own, and her walls are all drawn once a pass. A pass is told by its own
-- S.zones table, as S.now holds still across the frames of one tick.
local function wall_groups(rec, owner, spell)
  if rec.sim then
    return { rec } -- a simulated wall is its own
  end

  local key = spell.id .. tostring(handle(owner))
  if wall_drawn[key] == S.zones then
    return nil
  end

  wall_drawn[key] = S.zones
  local groups = {}
  for _, g in pairs(S.list) do
    if g.spell == spell and handle(g.owner) == handle(owner) then
      table.insert(groups, g)
    end
  end

  return groups
end

-- a group's hand spots, into wall `w`: its particles' control point 0 (the others are not places)
local function add_hand_spots(w, g)
  for _, p in ipairs(g.particles or {}) do
    for _, cp in ipairs(p.control_points or {}) do
      if (cp.cp or 0) == 0 then
        table.insert(w.pts, cp.origin)
      end
    end
  end
end

-- The groups' hands sorted into walls, one a cast, timed from its first hand: hands within
-- WALL_APART of the last are the same cast's. A wall laid from her cast clip (`aimed`) is its own.
local function sort_walls(groups)
  table.sort(groups, function(p, q)
    return (p.first or S.now) < (q.first or S.now)
  end)

  local walls, cur = {}, nil
  for _, g in ipairs(groups) do
    local t = g.first or S.now
    if g.aimed or not (cur and t - cur.last <= WALL_APART) then
      local w = { first = t, last = t, pts = {}, rec = g, aimed = g.aimed }
      table.insert(walls, w)
      if not g.aimed then
        cur = w
      end
    end

    local w = g.aimed and walls[#walls] or cur
    w.last = t
    add_hand_spots(w, g)
  end

  return walls
end

-- Debug Mode: how long after her clip the real hands came, and how far from the clip's wall
local function log_clip_wall(w, v, spell)
  w.rec.compared = true
  local mx, my = 0, 0
  for _, p in ipairs(v.pts) do
    mx, my = mx + p.x / #v.pts, my + p.y / #v.pts
  end

  local c = w.rec.wall_mid
  U.log("%s: its hands came %.2f s after her clip, their middle %.1f m from the clip's wall's",
    spell.name, v.first - w.first, c and math.sqrt((mx - c.x) ^ 2 + (my - c.y) ^ 2) / M or -1)
end

-- whether a wall laid from her clip (`aimed`) has given way to real hands seen after its clip
local function clip_wall_replaced(w, walls, spell)
  for _, v in ipairs(walls) do
    if not v.aimed and v.first >= w.first and #v.pts >= WALL_MIN then
      if ui.sp_debug:Get() and not w.rec.compared then
        log_clip_wall(w, v, spell)
      end

      return true
    end
  end

  return false
end

-- "wall" spells: each of the caster's walls while its hands are up (`duration_prop`, from its
-- first hand: its particles fade out after).
local function draw_wall(rec, owner, spell, color)
  local groups = wall_groups(rec, owner, spell)
  if not groups then
    return
  end

  local walls = sort_walls(groups)
  local dur = duration(owner, spell)
  for _, w in ipairs(walls) do
    local up = rec.sim or not dur or S.now - w.first <= dur
    if w.aimed and clip_wall_replaced(w, walls, spell) then
      up = false
    end

    if up then
      draw_hands(w.pts, w.rec, spell, color, owner)
    end
  end
end

return {
  draw_wall = draw_wall,
}
