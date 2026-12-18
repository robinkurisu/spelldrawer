-- Drawing tools: world points onto the screen, and the lines, rings, fans and text drawn through
-- them. Every drawer goes through these.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local cos = math.cos
local sin = math.sin
local pi = math.pi

local line_weight = 1 -- active spell's stroke multiplier, set only during on_draw

local OFF_SCREEN = 5000 -- pixels: a point further off than this is behind the camera, or far to the side
local BANDS = 6 -- rings a ground fan is filled in when its centre is off screen
local WHITE = Color(255, 255, 255) -- every enemy spell

local font = U.load_font(700) -- the label font (Tahoma, bold; nil when unavailable)

-- A world point on the screen, or nil. A point just off screen still gets coordinates past the
-- edge and is kept: the renderer clips a piece with a corner there, where dropping the piece cut
-- the drawing short. Past OFF_SCREEN it is behind the camera, or too far to the side.
local function project(o)
  if not o then
    return nil
  end

  local s, on_screen = Render.WorldToScreen(o)
  if on_screen then
    return s
  end

  if s and math.abs(s.x) < OFF_SCREEN and math.abs(s.y) < OFF_SCREEN then
    return s
  end

  return nil
end

-- color `c` with alpha `a`, clamped to 0-255
local function rgba(c, a)
  return Color(c.r, c.g, c.b, math.floor(math.max(0, math.min(255, a))))
end

-- Every filled triangle goes through here, turned clockwise on screen: the renderer softens a
-- counter-clockwise one's edges inward, and each join showed as a line.
local function tri(t, color)
  local a, b, c = t[1], t[2], t[3]
  if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) < 0 then
    t = { a, c, b }
  end

  Render.FilledTriangle(t, color)
end

-- a filled four-cornered piece, when all its corners are on screen
local function quad(p1, p2, p3, p4, color)
  if not (p1 and p2 and p3 and p4) then
    return
  end

  tri({ p1, p2, p3 }, color)
  tri({ p1, p3, p4 }, color)
end

-- the point `radius` out from `center` on the ground at angle `a`, on screen
local function ground_point(center, radius, a)
  return project(Vector(center.x + cos(a) * radius, center.y + sin(a) * radius, center.z))
end

-- screen points along a ground arc `r` out from `center`, from angle a0 to a1 in `steps`
local function arc_pts(center, r, a0, a1, steps)
  local pts = {}
  for i = 0, steps do
    pts[i + 1] = ground_point(center, r, a0 + (a1 - a0) * i / steps) or false
  end

  return pts
end

-- screen points around a ground circle; off-screen points are false, so strokes break there
local function ring_pts(center, radius, segments)
  return arc_pts(center, radius, 0, pi * 2, segments)
end

-- line thickness by the spell's danger level: 1 as written, 5 three times as thick
local function set_spell(spell)
  line_weight = spell and (1 + (spell.danger or 1)) / 2 or 1
end

local function weight()
  return line_weight
end

-- lines between consecutive screen points, skipping false ones
local function stroke(pts, color, thickness)
  thickness = thickness * weight()
  for i = 2, #pts do
    local a, b = pts[i - 1], pts[i]
    if a and b then
      Render.Line(a, b, color, thickness)
    end
  end
end

-- a ring on the ground
local function world_ring(center, radius, color, thickness, segments)
  stroke(ring_pts(center, radius, segments), color, thickness)
end

-- a 3D cross at `p`, `size` each way
local function world_cross(p, size, color, thickness)
  local axes = { { size, 0, 0 }, { 0, size, 0 }, { 0, 0, size } }
  for _, axis in ipairs(axes) do
    local a = project(Vector(p.x - axis[1], p.y - axis[2], p.z - axis[3]))
    local b = project(Vector(p.x + axis[1], p.y + axis[2], p.z + axis[3]))
    if a and b then
      Render.Line(a, b, color, thickness)
    end
  end
end

-- a pin at `o`: a line up to head height, and a breathing ring at its base
local function world_pin(o, color)
  local base = project(o)
  if not base then
    return
  end

  local top = project(Vector(o.x, o.y, o.z + CFG.HEAD))
  if top then
    Render.Line(base, top, rgba(color, 200), 1)
  end

  world_ring(o, 10 + 3 * sin(S.rt * 4), rgba(color, 150), 1.5, 20)
end

local SHADOW = Color(0, 0, 0, 220) -- the label shadow, one for every label

-- a label at screen point `pos`, with a drop shadow
local function text(pos, str, color)
  if not font or not str then
    return
  end

  Render.Text(font, 11, str, Vec2(pos.x + 1, pos.y + 1), SHADOW)
  Render.Text(font, 11, str, pos, color or WHITE)
end

-- a world-space label at `pos`, offset by `(dx, dy)` on screen; gated on Labels unless `always`
local function world_label(pos, str, color, dx, dy, always)
  if not (always or ui.sp_labels:Get()) then
    return
  end

  local c = project(pos)
  if c then
    text(Vec2(c.x + (dx or 8), c.y + (dy or -8)), str, color)
  end
end

-- a glowing stroke: a wide faint stroke under a crisp one
local function glow_stroke(pts, color)
  color = color or WHITE
  stroke(pts, rgba(color, 45), 7)
  stroke(pts, rgba(color, 230), 2)
end

-- filled triangle fan from screen `center` to `edge` points
local function fill_fan(center, edge, color, alpha)
  if not center then
    return
  end

  local col = rgba(color or WHITE, alpha)
  for i = 2, #edge do
    if edge[i - 1] and edge[i] then
      tri({ center, edge[i - 1], edge[i] }, col)
    end
  end
end

-- a filled fan from `center` to `edge` (no fill without `center`), with a glowing edge
local function fan(center, edge, color, fill)
  fill_fan(center, edge, color, fill)
  glow_stroke(edge, color)
end

-- A lane flat on the floor, `r` each side of o + (dx, dy) * d for d from d0 to d1 ((dx, dy) a unit
-- vector), its height going from z0 to z1: filled, its edges glowing and ends stroked (`caps`).
local function floor_strip(o, dx, dy, d0, d1, r, z0, z1, color, steps, fill, caps)
  color = color or WHITE
  steps = steps or 16
  local left, right = {}, {}
  for i = 0, steps do
    local f = i / steps
    local d, z = d0 + (d1 - d0) * f, z0 + (z1 - z0) * f
    local x, y = o.x + dx * d, o.y + dy * d
    left[i + 1] = project(Vector(x - dy * r, y + dx * r, z)) or false
    right[i + 1] = project(Vector(x + dy * r, y - dx * r, z)) or false
  end

  local col = rgba(color, fill or 22)
  for i = 2, steps + 1 do
    quad(left[i - 1], left[i], right[i], right[i - 1], col)
  end

  if caps ~= false then
    glow_stroke(left, color)
    glow_stroke(right, color)
    local n = steps + 1
    stroke({ left[1], right[1] }, rgba(color, 230), 2)
    stroke({ left[n], right[n] }, rgba(color, 230), 2)
  else
    stroke(left, rgba(color, 230), 2)
    stroke(right, rgba(color, 230), 2)
  end
end

-- rings to fill a fan of `radius` in: at least BANDS, and one every 2 m for a long one, as a
-- piece is only drawn with every corner on screen
local function bands(radius)
  return math.max(BANDS, math.ceil(radius / (2 * CFG.UNITS_PER_M)))
end

-- fills a ground sector in rings out from `r0`, each piece where it is on screen: fan() can't
-- fill one whose centre (`c`, on screen) or part of whose `edge` is off screen
local function fill_rings(center, c, radius, a0, a1, steps, edge, color, fill, r0)
  local n = bands(radius - r0)
  local function ring_r(k)
    return r0 + (radius - r0) * k / n
  end

  local col = rgba(color, fill)
  local inner = arc_pts(center, ring_r(r0 > 0 and 0 or 1), a0, a1, steps)
  if r0 > 0 then
    stroke(inner, rgba(color, 230), 2)
  end

  -- the innermost ring, from the centre
  for i = 2, #inner do
    if r0 == 0 and c and inner[i - 1] and inner[i] then
      tri({ c, inner[i - 1], inner[i] }, col)
    end
  end

  for k = r0 > 0 and 1 or 2, n do
    local outer = k == n and edge or arc_pts(center, ring_r(k), a0, a1, steps)
    for i = 2, #edge do
      quad(inner[i - 1], outer[i - 1], outer[i], inner[i], col)
    end

    inner = outer
  end
end

-- A filled ground sector round `center` (world), `radius` out, from angle a0 to a1 in `steps`,
-- drawn as fan() draws it; filled in rings instead when its centre or part of its edge is off
-- screen (a caster between you and the camera, a long fan aimed at you). `r0`: it starts that far
-- out (a fan cut off short of its point), its near edge drawn. Returns the centre and edge on
-- screen, false where off it.
local function ground_fan(center, radius, a0, a1, steps, color, fill, r0)
  r0 = r0 or 0
  local c = project(center)
  local edge = arc_pts(center, radius, a0, a1, steps)

  local whole = c ~= nil and r0 == 0
  for i = 1, #edge do
    whole = whole and edge[i] ~= false
  end

  if not whole then
    fill_rings(center, c, radius, a0, a1, steps, edge, color, fill, r0)
  end

  fan(whole and c or nil, edge, color, fill)
end

return {
  BANDS = BANDS,
  WHITE = WHITE,
  project = project,
  rgba = rgba,
  quad = quad,
  ground_point = ground_point,
  ring_pts = ring_pts,
  arc_pts = arc_pts,
  set_spell = set_spell,
  weight = weight,
  stroke = stroke,
  glow_stroke = glow_stroke,
  fill_fan = fill_fan,
  floor_strip = floor_strip,
  world_ring = world_ring,
  world_cross = world_cross,
  world_pin = world_pin,
  text = text,
  world_label = world_label,
  bands = bands,
  ground_fan = ground_fan,
}
