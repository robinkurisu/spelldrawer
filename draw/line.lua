-- "line" spells: a shot's or dash's lane, drawn as a 3D box along its straight path, cut short by a
-- unit in its way (Unit Collision), and the area it may end in; and an aura dash's lane on the
-- floor.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local fmt = U.fmt
local sin = math.sin

local state = require("draw.common").state
local areas = require("draw.common").areas
local paths = require("draw.common").paths
local zone = require("draw.common").zone
local on_me = require("draw.common").on_me
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local quad = require("draw.shapes").quad
local weight = require("draw.shapes").weight
local stroke = require("draw.shapes").stroke
local text = require("draw.shapes").text
local fan = require("draw.shapes").fan
local draw_marker = require("draw.marker").draw_marker

local BOX_STEPS = 16 -- segments per box edge, so edges still draw when one end is off screen
local BOX_DRAW_MAX = 80 -- meters: a lane's rails are drawn this far from its start, 5 m a step at most
local BOX_HALF_HEIGHT = 40 -- units: a projectile's box is at most this far above and below its path
local HERO_BOX_BELOW = 0.5 -- meters: a hero's lane reaches this far under his feet, like his hitbox
local HERO_BOX_HEIGHT = 2.5 -- meters above his feet, for spells without a `height`
local SCAN_SPEED = 0.7 -- box scan slice, box lengths per second, for spells without a `speed`
local DASH_STEPS = 16 -- segments per floor lane edge, so edges still draw when one end is off screen
local UNIT_R = CFG.HERO_R -- a unit's half-width

-- where the shot is now on the lane from `a` (`dx`, `dy`, `dz` to its end, `len3` long): a bullet
-- by its speed since firing, else where it was seen (`live`), else the lane's start
local function shot_pos(rec, spell, a, dx, dy, dz, len3, live)
  local p = live or a
  if rec.rt0 and spell.speed then
    local u = math.min(1, (S.rt - rec.rt0) * spell.speed / len3)
    -- a shot with `fires_at` (Slice and Dice's echo) waits at `a` until it leaves, then advances
    if rec.fires_at then
      u = math.max(0, u)
    end

    p = Vector(a.x + dx * u, a.y + dy * u, a.z + dz * u)
  end

  return p
end

-- how far the box reaches under and over its path, in units: its height doesn't grow with its
-- width, so a wide lane doesn't sink underground; a hero's dash from just under his feet (his path
-- runs at BODY_Z) to `height`
local function box_span(rec, spell, w)
  if rec.mod then
    return -CFG.BODY_Z - HERO_BOX_BELOW * CFG.UNITS_PER_M,
      (spell.height or HERO_BOX_HEIGHT) * CFG.UNITS_PER_M - CFG.BODY_Z
  end

  return -math.min(w, BOX_HALF_HEIGHT), math.min(w, BOX_HALF_HEIGHT)
end

-- The lane's danger area, for the dodge, from `a` to `b`, `w` each side.
local function lane_zone(rec, spell, w, a, b, live, len3)
  local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
  local p = shot_pos(rec, spell, a, dx, dy, dz, len3, live)

  -- a shot still winding up leaves `delay` from now, from the caster
  local delay = rec.fires_at and math.max(0, rec.fires_at - S.now)
  -- one that hurts a while after it is seen (`hit_after`: Threadsap's thread, on its way back)
  if spell.hit_after then
    delay = math.max(delay or 0, rec.first + spell.hit_after - S.now)
  end

  -- a dash still being charged (`charge_max`) leaves at its `release` into the charge, never
  -- sooner than now; without one it has no hit time
  if rec.charging and spell.release then
    local left = (rec.charge_at or rec.first) + spell.release - S.now
    delay = math.max(0, left)
    -- let go already, its shot not seen yet: it is that far along by now, not still on him
    if left < 0 and spell.speed then
      local u = math.min(1, -left * spell.speed / len3)
      p = Vector(a.x + dx * u, a.y + dy * u, a.z + dz * u)
    end
  end

  -- `hit_modifier` on you: it already has you (Abrams' drag), nothing left to dodge this cast
  if spell.hit_modifier and not rec.had_you and on_me(spell.hit_modifier) then
    rec.had_you = true
  end

  if rec.had_you then
    return
  end

  -- `urgent` from `release_from` into a charge, when he can let go any moment; once he has let go
  -- (`strike`) it lands all along the lane `at` then instead
  local urgent = rec.charging and spell.release_from and not rec.strike_at
    and S.now >= (rec.charge_at or rec.first) + spell.release_from
  zone({
    kind = "lane",
    x = a.x, y = a.y, z = a.z,
    bx = b.x, by = b.y, bz = b.z,
    r = w,
    top = select(2, box_span(rec, spell, w)), -- its drawn box's top over its path: what Flight clears
    px = p.x, py = p.y,
    speed = (not rec.charging or spell.release) and (spell.speed or rec.speed) or nil,
    around = spell.around,
    ahead = spell.ahead and spell.ahead * CFG.UNITS_PER_M,
    delay = delay,
    -- a charge with no flight (`release`, no `speed`: Power Slash) lands all along the lane as he
    -- lets go, so its `release` is its hit time until his let-go clip (`strike`) retimes it
    at = rec.charging and (rec.strike_at or not spell.speed and spell.release and S.now + delay) or nil,
    urgent = urgent or nil,
  })
end

-- the corners of the box's cross-section, as offsets from its path: bottom left, bottom right,
-- top right, top left
local function box_corners(rec, spell, w, dx, dy, len)
  local px, py = -dy / len * w, dx / len * w -- horizontal, square to the flight
  local lo, hi = box_span(rec, spell, w)
  return { { px, py, lo }, { -px, -py, lo }, { -px, -py, hi }, { px, py, hi } }
end

-- the box's cross-section `t` of the way from `a` along (dx, dy, dz), on screen, closed
local function box_slice(corners, a, dx, dy, dz, t)
  local pts = {}
  for k, c in ipairs(corners) do
    pts[k] = project(Vector(a.x + dx * t + c[1], a.y + dy * t + c[2], a.z + dz * t + c[3])) or false
  end

  pts[5] = pts[1]
  return pts
end

-- The box's four rails, filled between, fading in over the first quarter so a box starting at your
-- own camera doesn't fill the screen. Drawn up to BOX_DRAW_MAX from its start: a 600 m lane in 16
-- steps had every step behind the camera.
local function draw_rails(slice, len3, col)
  local rails = { {}, {}, {}, {} } -- rails[k][i]: corner k at step i
  local span = math.min(1, BOX_DRAW_MAX * CFG.UNITS_PER_M / len3)
  for i = 0, BOX_STEPS do
    local s = slice(i / BOX_STEPS * span)
    for k = 1, 4 do
      rails[k][i + 1] = s[k]
    end
  end

  for i = 2, BOX_STEPS + 1 do
    local ramp = math.min(1, (i - 1) / BOX_STEPS * 4)
    for k = 1, 4 do
      local r1, r2 = rails[k], rails[k % 4 + 1]
      quad(r1[i - 1], r1[i], r2[i], r2[i - 1], col(18 * ramp))
      if r1[i - 1] and r1[i] then
        Render.Line(r1[i - 1], r1[i], col(200 * ramp), 1.5 * weight())
      end
    end
  end
end

-- where on the lane (0-1) the slice riding with the shot is: for a bullet by its speed since
-- firing, else where it was seen; a hero's dash, whose lane starts on him, loops it
local function ride_t(rec, spell, along, len3)
  if rec.rt0 and spell.speed then
    return (S.rt - rec.rt0) * spell.speed / len3
  end

  if along and not rec.mod then
    return along
  end

  return (S.rt * (spell.speed and spell.speed / len3 or SCAN_SPEED)) % 1
end

-- The flight lane as a 3D box with half-size `w` round its straight path, and its danger area.
-- `body` draws the box, `cap` highlights the end where the projectile stops.
local function draw_box(rec, w, color, body, cap, spell)
  local path = rec.path
  local a, b = path[1], path[#path]

  -- how far along the lane the projectile or hero is this frame (the path moves only on a sample)
  local live = not rec.shot and rec.pos
  local along
  if live then
    local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
    along = ((live.x - a.x) * ex + (live.y - a.y) * ey + (live.z - a.z) * ez)
      / math.max(1, ex * ex + ey * ey + ez * ez)
    -- a hero's dash starts on him now, not where the last sample saw him
    if rec.mod and along < 1 then
      a = live
    end
  end

  local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
  local len = math.sqrt(dx * dx + dy * dy)
  if len < 1 then
    return
  end

  local len3 = math.sqrt(dx * dx + dy * dy + dz * dz)

  -- a bullet shot fades out over CLEAR_DELAY once it has landed (rec.last is its landing time):
  -- fading, it is drawn but no longer a danger
  local fade = 1
  if rec.shot then
    fade = math.max(0, math.min(1, (rec.last + CFG.CLEAR_DELAY - S.now) / CFG.CLEAR_DELAY))
  end

  if fade <= 0 then
    return
  end

  if fade >= 1 then
    lane_zone(rec, spell, w, a, b, live, len3)
  end

  if not (body or cap) then
    return -- hidden, but Evade still dodges it
  end

  local corners = box_corners(rec, spell, w, dx, dy, len)
  local function col(alpha)
    return rgba(color, alpha * fade)
  end

  local function slice(t)
    return box_slice(corners, a, dx, dy, dz, t)
  end

  if body then
    draw_rails(slice, len3, col)
    -- a thrown shot still in his hand has no slice riding with it
    local t = ride_t(rec, spell, along, len3)
    if t >= 0 and t <= 1 then
      stroke(slice(t), col(230), 2)
    end
  end

  local e = slice(1)
  if cap then
    quad(e[1], e[2], e[3], e[4], col(60 + 40 * sin(S.rt * 6)))
    stroke(e, col(45), 7)
    if ui.sp_labels:Get() and e[1] then
      text(Vec2(e[1].x + 8, e[1].y - 8), spell.name .. " hit", col(255))
    end
  end

  stroke(e, col(240), 2)
end

-- A lane flat on the floor, `r` each side of o + (dx, dy) * d for d from d0 to d1 ((dx, dy) a unit
-- vector), its height going from z0 to z1: filled, its edges and both ends stroked.
local function floor_strip(o, dx, dy, d0, d1, r, z0, z1, color)
  local left, right = {}, {}
  for i = 0, DASH_STEPS do
    local f = i / DASH_STEPS
    local d, z = d0 + (d1 - d0) * f, z0 + (z1 - z0) * f
    local x, y = o.x + dx * d, o.y + dy * d
    left[i + 1] = project(Vector(x - dy * r, y + dx * r, z)) or false
    right[i + 1] = project(Vector(x + dy * r, y - dx * r, z)) or false
  end

  for i = 2, DASH_STEPS + 1 do
    quad(left[i - 1], left[i], right[i], right[i - 1], rgba(color, 22))
  end

  for _, edge in ipairs({ left, right }) do
    fan(nil, edge, color)
  end

  local n = DASH_STEPS + 1
  stroke({ left[1], right[1] }, rgba(color, 230), 2)
  stroke({ left[n], right[n] }, rgba(color, 230), 2)
end

-- Debug Mode: how far and how fast an aura dash really goes, against its vdata speed
local function log_dash(rec, o, from, spell, speed)
  rec.dash_log = S.now
  local moved = math.sqrt((o.x - from.x) ^ 2 + (o.y - from.y) ^ 2) / CFG.UNITS_PER_M
  U.log("%s dash: %.1f m from where first seen, %.2f s on%s", spell.name, moved,
    S.now - rec.dash_t0,
    speed and fmt(" (DashSpeed covers that in %.2f s)", moved * CFG.UNITS_PER_M / speed) or "")
end

-- An "aura" dash (`dash_range`): the rest of the dash on the floor, a lane as wide as the ring that
-- rides on him, from just behind him to a ring's radius past where it ends. The range counts from
-- where the dash began, so the far end stays put while he travels.
local function draw_dash_lane(rec, o, owner, spell, r, color)
  rec.dash_from = rec.dash_from or Vector(o.x, o.y, o.z)
  rec.dash_t0 = rec.dash_t0 or S.now
  local from = rec.dash_from

  -- once he has moved, the way he went; until then where he aims (a targeted dash goes at its
  -- target)
  local dx, dy = o.x - from.x, o.y - from.y
  if dx * dx + dy * dy < CFG.UNITS_PER_M ^ 2 then
    local f = U.aim_dir(rec.caster)
    if not f then
      return
    end

    dx, dy = f.x, f.y
  end

  local len = math.sqrt(dx * dx + dy * dy)
  if len < 0.01 then
    return
  end

  dx, dy = dx / len, dy / len
  local range = U.ability_value(owner, spell, spell.dash_range_prop, spell.dash_range)
  -- still to go, to where the slash is centred `land_offset` past the dash's end
  local togo = math.max(0, range - ((o.x - from.x) * dx + (o.y - from.y) * dy))
    + (spell.land_offset or 0) * CFG.UNITS_PER_M

  -- the slash rides along the rest of the dash: the lane reaches you at her dash speed after any
  -- wind-up left; without a speed there is no time to get out of its way
  local speed = spell.dash_speed
  zone({
    kind = "lane",
    x = o.x, y = o.y, z = o.z,
    bx = o.x + dx * togo, by = o.y + dy * togo, bz = o.z,
    r = r,
    px = o.x, py = o.y,
    speed = speed,
    at = not speed and S.now or nil,
    delay = rec.fires_at and math.max(0, rec.fires_at - S.now),
  })

  if ui.sp_debug:Get() and S.now - (rec.dash_log or -1) >= 0.1 then
    log_dash(rec, o, from, spell, speed)
  end

  if not paths() then
    return -- hidden, but Evade still dodges it
  end

  floor_strip(o, dx, dy, -r, togo + r, r, o.z + 4, o.z + 4, color)
end

-- How far along the lane (0-1) unit `u` stops the shot, or nil: past `t0`, within the lane's width
-- and the unit's body, and at his height, feet to head (a trooper under a bridge doesn't stop a
-- shot over it). Its caster's own heroes within `pass2` of him (`ally_pass`) it goes through.
local function blocker_t(u, a, ex, ey, ez, len2, t0, w, so, pass2)
  local q = try(u.e, "get_origin")
  local his = q and pass2 and u.kind == "hero" and not u.mine
  if his and (q.x - so.x) ^ 2 + (q.y - so.y) ^ 2 < pass2 then
    return nil
  end

  local t = q and ((q.x - a.x) * ex + (q.y - a.y) * ey) / len2
  if not (t and t > t0 and t < 1) then
    return nil
  end

  local px, py = a.x + ex * t - q.x, a.y + ey * t - q.y
  local dz = a.z + ez * t - q.z
  if px * px + py * py <= (w + UNIT_R) ^ 2 and dz >= -w and dz <= CFG.HEAD + w then
    return t
  end

  return nil
end

-- Unit Collision: a shot that stops on the first unit in its way (`blocked_by`: Grapple Arm on a
-- hero, your troopers or a neutral creep) ends at the first one ahead of it on its lane. Behind
-- that unit you are safe from it. Returns the lane up to there, a stand-in that reads the rest
-- from `rec`; nil when nothing is in the way.
local function blocked_lane(rec, owner, spell, w)
  local path = rec.path
  local a, b = path[1], path[#path]
  local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
  local len2 = ex * ex + ey * ey
  if len2 < 1 then
    return nil
  end

  -- from where the shot is now: a unit it has already passed didn't stop it
  local t0 = 0
  if rec.pos and not rec.shot then
    t0 = ((rec.pos.x - a.x) * ex + (rec.pos.y - a.y) * ey) / len2
  elseif rec.shot and rec.rt0 and spell.speed then
    t0 = (S.rt - rec.rt0) * spell.speed / math.sqrt(len2 + ez * ez)
  end

  -- a shot that got to the unit it was cut at stopped there for good, not flying on past it
  if rec.cut_t and t0 >= rec.cut_t then
    rec.stopped = rec.stopped or rec.cut_t
  end

  local so = spell.ally_pass and try(owner, "get_origin")
  local pass2 = so and (spell.ally_pass * CFG.UNITS_PER_M) ^ 2
  local best, by = rec.stopped, nil
  local units = rec.stopped and {} or U.blockers(owner, spell.blocked_by, ui.sp_debug:Get())
  for _, u in ipairs(units) do
    local t = blocker_t(u, a, ex, ey, ez, len2, t0, w, so, pass2)
    if t and (not best or t < best) then
      best, by = t, u
    end
  end

  rec.cut_t = best
  if not best then
    return nil
  end

  if by and ui.sp_debug:Get() and rec.blocked_by ~= by.e then
    rec.blocked_by = by.e
    U.log("%s stopped by a %s %.1f m along its lane", spell.name, by.kind,
      best * math.sqrt(len2) / CFG.UNITS_PER_M)
  end

  local cut = setmetatable({}, { __index = rec })
  cut.path = { a, Vector(a.x + ex * best, a.y + ey * best, a.z + ez * best) }
  return cut
end

-- Where a lane's area lands (`land`) and its centre (`at`): a lane can end in an area (a dash that
-- slashes where it lands), `land_offset` past its end. Not at the end of a wind-up's guess along
-- his aim, which put a burst round you that the shot never went near.
local function lane_end(rec, spell, cut)
  if not (rec.land and spell.radius_prop and not rec.charging) then
    return nil
  end

  if spell.around and rec.pos and not rec.path then
    return nil
  end

  -- a shot stopped by a hero in its way (Barrage's missile) bursts on him
  local land = cut and cut.path[2] or rec.land
  local at = U.ahead(land, rec.path, spell.land_offset)
  -- a hero's lane runs BODY_Z above his feet; the area is on the floor under it
  if rec.mod then
    at = Vector(at.x, at.y, at.z - CFG.BODY_Z)
  end

  return land, at
end

-- when the shot or hero reaches `land`, the end of the lane: its whole way, up and down too
local function lane_fires(rec, spell, land)
  local from = rec.pos or (rec.path and rec.path[1])
  local speed = spell.speed or rec.speed
  if not (from and speed) then
    return nil
  end

  local way = math.sqrt((land.x - from.x) ^ 2 + (land.y - from.y) ^ 2 + (land.z - from.z) ^ 2)
  local fires = S.now + way / speed
  -- a bullet's lane starts where it was fired, not where it is: less the time it has flown
  if rec.shot and rec.rt0 then
    fires = fires - (S.rt - rec.rt0)
  end

  if spell.hit_after then
    fires = math.max(fires, rec.first + spell.hit_after)
  end

  return fires
end

-- "line" spells: the lane as a box, cut short by a unit in its way, and the area it may end in.
local function draw_line(rec, owner, spell, color)
  -- `hit_after` (Threadsap): it comes back along its whole line, so its lane runs from its caster
  -- to where it ends, a thread already past you included, and on while it sits there stopped
  local o = spell.hit_after and rec.land and not rec.sim and valid(rec.owner)
    and try(rec.owner, "get_origin")
  local w = (spell.width or CFG.LANE_WIDTH) * CFG.UNITS_PER_M
  -- a wind-up for more than one shot (Rallying Charge's knights abreast): as wide as all of them
  if not o and spell.charge_width and rec.charge_until and S.now < rec.charge_until then
    w = spell.charge_width * CFG.UNITS_PER_M
  end

  local collide = spell.blocked_by and not state.sim and ui.sp_collide and ui.sp_collide:Get()
  local cut = not o and rec.path and collide and blocked_lane(rec, owner, spell, w)
  local land, at = lane_end(rec, spell, cut)
  -- one that hurts all round it (`around`): drawn flat on the floor from its ring to a ring's width
  -- past where it stops, with no ring there; its area (a capsule) still reaches as far
  local flat = spell.around and rec.pos and rec.path and not o and at

  if o then
    local from = Vector(o.x, o.y, o.z + CFG.BODY_Z)
    draw_box({ path = { from, rec.land }, first = rec.first }, w, color, paths(), areas(), spell)
  elseif rec.path then
    draw_box(cut or rec, w, color, paths() and not flat, areas() and not flat, spell)
    if flat and paths() then
      local dx, dy = at.x - rec.pos.x, at.y - rec.pos.y
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 1 then
        floor_strip(rec.pos, dx / len, dy / len, 0, len + w, w, rec.pos.z, at.z, color)
      end
    end
  end

  -- a shot that zaps all round it as it goes (`around`): its ring on it wherever it is, untimed, so
  -- Evade walks out of it rather than parrying a hit already on you; stuck, that is its area
  if spell.around and rec.pos then
    draw_marker(rec.pos, owner, spell, color)
  end

  if at and not flat then
    local fires = lane_fires(rec, spell, land)
    draw_marker(at, owner, spell, color, not spell.untimed and fires or nil, rec.first)
  end
end

return {
  draw_line = draw_line,
  draw_dash_lane = draw_dash_lane,
}
