-- "wall" spells: a line laid on the ground (Grasping Hands), drawn where its hands are: its ground
-- particles' own spots, joined neighbour to neighbour, `width` each side, so it follows the wall as
-- it lies. No hit time: a danger for as long as it is up.

local U = require("utils.all")
local debugging = require("menu.controls").debugging
local C = require("draw.common")
local D = require("draw.shapes")

local CFG, S, handle = U.CFG, U.state, U.handle
local M, WHITE = CFG.UNITS_PER_M, D.WHITE

local WALL_MIN = 3 -- spots before a wall is drawn
local WALL_GAP = 3 -- meters between neighbouring spots that are still one wall (hands are 1 m apart)
local WALL_APART = 0.5 -- seconds: hands seen this close after the last are the same cast's

-- the two spots furthest apart, and how far apart they are
local function wall_axis(pts)
  local a, b, span = pts[1], pts[1], 0
  for i = 1, #pts do
    for j = i + 1, #pts do
      local d = (pts[i].x - pts[j].x) ^ 2 + (pts[i].y - pts[j].y) ^ 2
      if d > span then a, b, span = pts[i], pts[j], d end
    end
  end

  return a, b, math.sqrt(span)
end

-- each segment as a strip on the floor, `w` each side of the wall's axis (ux, uy)
local function draw_segments(segs, ux, uy, w)
  local nx, ny = -uy * w, ux * w
  local fill_col, edge_col = D.rgba(WHITE, 40), D.rgba(WHITE, 220)
  for _, sg in ipairs(segs) do
    local p, q = sg[1], sg[2]
    local l1 = D.project(Vector(p.x + nx, p.y + ny, p.z + 4))
    local l2 = D.project(Vector(q.x + nx, q.y + ny, q.z + 4))
    local r1 = D.project(Vector(p.x - nx, p.y - ny, p.z + 4))
    local r2 = D.project(Vector(q.x - nx, q.y - ny, q.z + 4))
    D.quad(l1, l2, r2, r1, fill_col)
    D.line(l1, l2, edge_col, 2)
    D.line(r1, r2, edge_col, 2)
  end
end

-- One wall's spots `pts`, in order along its axis; `rec` holds its Debug Mode log timer.
local function draw_hands(pts, rec, spell, owner)
  local a, b, span = wall_axis(pts)
  local len = owner and spell.wall_length
    and U.ability_value(owner, spell, spell.wall_length_prop, spell.wall_length) or 0
  local ok = #pts >= WALL_MIN and span <= math.max((spell.wall_max or 26) * M, len * 1.15)
  local ux = ok and (b.x - a.x) / math.max(1, span) or 0
  local uy = ok and (b.y - a.y) / math.max(1, span) or 0
  if ok then
    table.sort(pts, function(p, q)
      return (p.x - a.x) * ux + (p.y - a.y) * uy < (q.x - a.x) * ux + (q.y - a.y) * uy
    end)
  end

  if debugging() then
    local v = C.view(rec)
    if S.now - (v.wall_log or -math.huge) > 1 then
      v.wall_log = S.now
      local off = 0
      for _, p in ipairs(pts) do
        off = math.max(off, math.abs((p.x - a.x) * uy - (p.y - a.y) * ux))
      end

      local why = ok and "" or (#pts < WALL_MIN and ", too few to draw" or ", too long to be one: not drawn")
      U.log("%s wall: %d spots, %.1f m end to end, up to %.1f m off a straight line%s", spell.name,
        #pts, span / M, off / M, why)
    end
  end

  if not ok then return end

  local w, segs, max_gap2 = (spell.width or CFG.LANE_WIDTH) * M, {}, (WALL_GAP * M) ^ 2
  for i = 2, #pts do
    local p, q = pts[i - 1], pts[i]
    if (q.x - p.x) ^ 2 + (q.y - p.y) ^ 2 <= max_gap2 then
      segs[#segs + 1] = { p, q }
      C.zone({ kind = "lane", x = p.x, y = p.y, z = p.z, bx = q.x, by = q.y, bz = q.z, r = w,
        wall = true }, spell)
    end
  end

  if not C.areas() then return end

  local mid = pts[math.ceil(#pts / 2)]
  C.queue(spell, function()
    draw_segments(segs, ux, uy, w)
    D.world_label(mid, spell.name, WHITE)
  end)
end

-- The groups' hands sorted into walls, one a cast, timed from its first hand.
local function sort_walls(groups)
  table.sort(groups, function(p, q) return (p.first or S.now) < (q.first or S.now) end)

  local walls, cur = {}, nil
  for _, g in ipairs(groups) do
    local t = g.first or S.now
    local w
    if not g.aimed and cur and t - cur.last <= WALL_APART then
      w = cur
    else
      w = { first = t, last = t, pts = {}, rec = g, aimed = g.aimed }
      walls[#walls + 1] = w
      if not g.aimed then cur = w end
    end

    w.last = t
    for _, p in ipairs(g.particles or {}) do
      for _, cp in ipairs(p.control_points or {}) do
        if (cp.cp or 0) == 0 then w.pts[#w.pts + 1] = cp.origin end
      end
    end
  end

  return walls
end

-- whether a wall laid from her clip (`aimed`) has given way to real hands seen after its clip
local function clip_wall_replaced(w, walls, spell)
  for _, v in ipairs(walls) do
    if not v.aimed and v.first >= w.first and #v.pts >= WALL_MIN then
      if debugging() and not (w.rec.view and w.rec.view.compared) then
        C.view(w.rec).compared = true
        local mx, my = 0, 0
        for _, p in ipairs(v.pts) do mx, my = mx + p.x / #v.pts, my + p.y / #v.pts end
        local c = w.rec.wall_mid
        U.log("%s: its hands came %.2f s after her clip, their middle %.1f m from the clip's wall's",
          spell.name, v.first - w.first, c and math.sqrt((mx - c.x) ^ 2 + (my - c.y) ^ 2) / M or -1)
      end

      return true
    end
  end

  return false
end

-- "wall" spells: each of the caster's walls while its hands are up (`duration_prop`).
local function draw_wall(_, owner, spell, seen)
  local oh = handle(owner)
  local key = spell.id .. tostring(oh)
  if seen[key] then return end
  seen[key] = true

  local groups = {}
  for _, g in pairs(S.groups) do
    if g.spell == spell and handle(g.owner) == oh then groups[#groups + 1] = g end
  end

  local walls = sort_walls(groups)
  local dur = C.duration(owner, spell)
  for _, w in ipairs(walls) do
    if (not dur or S.now - w.first <= dur)
      and not (w.aimed and clip_wall_replaced(w, walls, spell)) then
      draw_hands(w.pts, w.rec, spell, owner)
    end
  end
end

return {
  draw_wall = draw_wall,
}
