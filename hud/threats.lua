-- Off-screen directional threat indicators: shows incoming spells and heavy melees outside your
-- view on a clean ring around the screen center, with spell icon, radial countdown, and arrow.

local U = require("utils.all")
local C = require("hud.common")
local Z = require("evade.zones")
local H = require("evade.hero")

local CFG, S = U.CFG, U.state
local abs, atan, cos, sin, sqrt, max, min, pi =
  math.abs, math.atan, math.cos, math.sin, math.sqrt, math.max, math.min, math.pi

local MAX_ARROWS = 6
local MAX_DIST = 48 * CFG.UNITS_PER_M -- units: non-targeted threats beyond this aren't shown
local MELEE_MAX = 12 * CFG.UNITS_PER_M -- units: heavy melee indicator reach
local GUARD_MAX = 8 * CFG.UNITS_PER_M -- units: guardian swing indicator reach
local RING_FRAC = 0.28 -- distance from screen center as a fraction of screen height
local MIN_SEP = 0.30 -- radians: minimum angular separation between adjacent indicators
local SEEN_KEEP = 2.0 -- seconds before an unseen threat's initial countdown span is forgotten

local items = {} -- active threats built in on_frame, consumed in on_draw
local first_seen = {} -- key -> { total, at }: remembers initial time-left so the countdown drains

-- where an area's directional arrow should point from you: (x, y, z, no_src, z_is_elevated)
local function source_pos(zn, me_o)
  if zn.kind == "target" then
    if zn.sx and zn.sy then return zn.sx, zn.sy, zn.sz or me_o.z end
    return me_o.x, me_o.y, me_o.z, true
  end

  if zn.wall and zn.bx and zn.by then
    return (zn.x + zn.bx) * 0.5, (zn.y + zn.by) * 0.5, zn.z or me_o.z
  end

  if zn.kind == "lane" then
    -- cast origin (already at muzzle/chest height) so fast shots passing you don't flip behind
    return zn.x, zn.y, zn.z or me_o.z, false, true
  end

  return zn.x, zn.y, zn.z or me_o.z
end

-- dedup key so multi-segment walls or stacked parts of one spell produce one indicator
local function threat_key(zn, tx, ty)
  local base = zn.id or zn.name or zn.kind or "?"
  if zn.wall or zn.kind == "target" then return base end
  return base .. ":" .. math.floor(tx / 240) .. ":" .. math.floor(ty / 240)
end

-- remembers initial countdown span per key so radial progress drains smoothly from 1 to 0
local function countdown_total(key, left)
  if not (left and left > 0) then return nil end
  local rec = first_seen[key]
  if not rec or abs(S.rt - rec.at) > SEEN_KEEP then
    rec = { total = max(0.35, left), at = S.rt }
    first_seen[key] = rec
  else
    rec.at = S.rt
    if left > rec.total then rec.total = left end
  end
  return rec.total
end

local function prune_seen()
  for k, rec in pairs(first_seen) do
    if abs(S.rt - rec.at) > SEEN_KEEP then first_seen[k] = nil end
  end
end

-- whether a world point is visible inside the player's viewport
local function is_on_screen(wx, wy, wz, sw, sh)
  local ok, pos, vis = pcall(Render.WorldToScreen, Vector(wx, wy, wz))
  if not (ok and vis and pos) then return false end
  return pos.x >= 0 and pos.x <= sw and pos.y >= 0 and pos.y <= sh
end

-- relative angle in radians around camera yaw: 0 = ahead, +pi/2 = left, -pi/2 = right, +-pi = behind
local function relative_angle(tx, ty, me_x, me_y, cam_yaw_rad)
  local dx, dy = tx - me_x, ty - me_y
  if dx * dx + dy * dy < 1 then return 0 end
  local a = atan(dy, dx) - cam_yaw_rad
  return (a + pi) % (2 * pi) - pi
end

-- nudges angles that sit right on top of each other so overlapping indicators stay legible
local function spread_angles(list)
  if #list <= 1 then return end
  table.sort(list, function(a, b) return a.ang < b.ang end)
  for _ = 1, 2 do
    for i = 2, #list do
      local gap = list[i].ang - list[i - 1].ang
      if gap < MIN_SEP then
        local push = (MIN_SEP - gap) * 0.5
        list[i - 1].ang = list[i - 1].ang - push
        list[i].ang = list[i].ang + push
      end
    end
  end
end

-- inserts or upgrades a deduplicated threat entry in `by_key`
local function add_entry(by_key, key, entry)
  local cur = by_key[key]
  if not cur
    or (entry.standing and not cur.standing)
    or (entry.standing == cur.standing and entry.lv > cur.lv)
    or (entry.standing == cur.standing and entry.lv == cur.lv
      and (entry.left or 99) < (cur.left or 99))
    or (entry.standing == cur.standing and entry.lv == cur.lv
      and entry.left == cur.left and entry.dist < cur.dist) then
    by_key[key] = entry
  end
end

-- collects active melee & guardian threats from S.melee
local function collect_melee(by_key, me_o)
  local parry = U.find_ability(S.me, "citadel_ability_melee_parry")
  local parry_img = parry and C.ability_image(parry) or nil
  for h, m in pairs(S.melee or {}) do
    local o = U.valid(m.ent) and U.try(m.ent, "get_origin")
    if o then
      local dx, dy, dz = o.x - me_o.x, o.y - me_o.y, o.z - me_o.z
      local d = sqrt(dx * dx + dy * dy + dz * dz)
      local cap = m.hit_at and GUARD_MAX or MELEE_MAX
      local left = m.hit_at and (m.hit_at - S.now) or (m.dash_at and (m.dash_at + 0.35 - S.now))
      if d <= cap and left and left >= -0.05 and left <= 1.2 then
        local key = "melee:" .. tostring(h)
        local left_c = max(0, left)
        add_entry(by_key, key, {
          key = key,
          name = m.hit_at and "Guardian" or "Heavy Melee",
          badge = m.hit_at and "G" or "M",
          image = parry_img,
          svg = not parry_img and C.PARRY_SVG or nil,
          svg_id = C.PARRY_SVG_ID,
          lv = 4,
          left = left_c,
          total = countdown_total(key, left_c) or 0.65,
          dist = d,
          tx = o.x, ty = o.y, tz = o.z + CFG.BODY_Z,
          standing = d <= cap * 0.75,
          melee = true,
        })
      end
    end
  end
end

-- builds the active threat list once a frame in on_frame
local function update(me_o)
  items = {}
  prune_seen()
  if not (me_o and C.enabled("sp_hud_threats")) then return end

  local by_key = {}

  for _, zn in ipairs(S.zones) do
    local expired = zn.at and zn.at < S.now and zn.lingers == false
    local lv = Z.level(zn)
    if not expired then
      local left = zn.kind == "target" and (zn.at and zn.at - S.now or nil) or Z.time_left(zn, me_o)
      if left ~= false and (not left or left >= -0.1) then
        local standing = zn.kind == "target" or Z.inside(zn, me_o.x, me_o.y, me_o.z)
        local tx, ty, tz, no_src, elevated = source_pos(zn, me_o)
        local dx, dy = tx - me_o.x, ty - me_o.y
        local dist = sqrt(dx * dx + dy * dy)
        if standing or (dist <= MAX_DIST and lv >= 3) then
          local key = threat_key(zn, tx, ty)
          local left_c = left and max(0, left) or nil
          add_entry(by_key, key, {
            key = key,
            name = zn.name or "Spell",
            image = zn.image,
            lv = lv,
            cc = zn.cc == true,
            left = left_c,
            total = countdown_total(key, left_c),
            dist = dist,
            tx = tx, ty = ty, tz = elevated and tz or (tz + CFG.BODY_Z),
            px = zn.kind == "lane" and not zn.wall and zn.px or nil,
            py = zn.kind == "lane" and not zn.wall and zn.py or nil,
            standing = standing,
            target = zn.kind == "target",
            no_src = no_src,
          })
        end
      end
    end
  end

  collect_melee(by_key, me_o)

  for _, e in pairs(by_key) do
    items[#items + 1] = e
  end

  table.sort(items, function(a, b)
    if a.standing ~= b.standing then return a.standing end
    if a.lv ~= b.lv then return a.lv > b.lv end
    local ta, tb = a.left or 99, b.left or 99
    if ta ~= tb then return ta < tb end
    return a.dist < b.dist
  end)

  for i = #items, MAX_ARROWS + 1, -1 do
    items[i] = nil
  end
end

local function clear()
  items = {}
end

-- draws one directional threat medallion at `(px, py)` pointing along unit `(nx, ny)`
local function draw_indicator(it, px, py, nx, ny, s)
  local r = 17 * s
  local col = it.melee and C.PARRY or C.danger_color(it.lv)
  local urgent = it.left and it.left <= 0.55
  local pulse = urgent and (0.65 + 0.35 * sin(S.rt * 18)) or 1

  -- subtle outer danger halo for extreme or imminent threats
  if it.lv >= 5 or urgent then
    Render.Circle(Vec2(px, py), r + 3.5 * s, C.rgba(col, 130 * pulse), 2 * s, 0, 1, false, 28)
  end

  -- directional chevron pointing outward toward the threat
  local tip_d = r + 11 * s
  local base_d = r + 3 * s
  local half_w = 5.5 * s
  local tip = Vec2(px + nx * tip_d, py + ny * tip_d)
  local b1 = Vec2(px + nx * base_d - ny * half_w, py + ny * base_d + nx * half_w)
  local b2 = Vec2(px + nx * base_d + ny * half_w, py + ny * base_d - nx * half_w)
  C.filled_tri(tip, b1, b2, C.rgba(col, 240 * pulse))

  -- dark circular backing + spell icon or monogram fallback
  Render.FilledCircle(Vec2(px, py), r, C.rgba(C.BG, 232), 0, 1, 28)
  local img = it.image and C.load_image(it.image)
  if not img and it.svg then
    img = C.load_svg_string(it.svg, it.svg_id)
  end
  if img then
    local isz = r * 1.45
    Render.ImageCentered(img, Vec2(px, py), Vec2(isz, isz), Color(255, 255, 255, 245), isz * 0.5)
  elseif C.bold then
    local tag = it.badge or C.monogram(it.name)
    local fsz = 12 * s
    local tw = Render.TextSize(C.bold, fsz, tag)
    C.draw_text(C.bold, fsz, tag, px - tw.x * 0.5, py - tw.y * 0.5, col)
  end

  -- radial countdown ring (drains as impact approaches) or full danger ring when untimed
  Render.Circle(Vec2(px, py), r, C.rgba(C.BORDER, 90), 2 * s, 0, 1, false, 28)
  local frac = (it.left and it.total and it.total > 0) and max(0.04, min(1, it.left / it.total)) or 1
  Render.Circle(Vec2(px, py), r, C.rgba(col, 245), 2.5 * s, 270, frac, true, 32)

  -- compact countdown or distance tag below the medallion
  if C.bold then
    local sub = it.left and U.fmt("%.1fs", it.left)
      or (it.dist > 1 and U.fmt("%dm", math.floor(it.dist / CFG.UNITS_PER_M + 0.5)) or nil)
    if sub then
      local fsz = 11 * s
      local ts = Render.TextSize(C.bold, fsz, sub)
      C.draw_text(C.bold, fsz, sub, px - ts.x * 0.5, py + r + 3 * s, urgent and col or C.TEXT)
    end
  end
end

-- renders off-screen indicators once per draw pass
local function draw()
  if #items == 0 or not C.in_game_ui() or not C.enabled("sp_hud_threats") then return end
  local sw, sh = C.screen_size()
  local me_o = S.me and U.try(S.me, "get_origin")
  local yaw = H.camera_yaw()
  if not (sw and me_o and yaw) then return end

  local yaw_rad = math.rad(yaw)
  local visible_list = {}
  for _, it in ipairs(items) do
    local on_screen = not it.no_src and (
      is_on_screen(it.tx, it.ty, it.tz, sw, sh)
      or (it.px and it.py and is_on_screen(it.px, it.py, it.tz, sw, sh))
    )
    if not on_screen then
      visible_list[#visible_list + 1] = {
        it = it,
        ang = it.no_src and 0 or relative_angle(it.tx, it.ty, me_o.x, me_o.y, yaw_rad),
      }
    end
  end

  if #visible_list == 0 then return end
  spread_angles(visible_list)

  local s = C.scale()
  local cx, cy = sw * 0.5, sh * 0.5
  local ry = sh * RING_FRAC
  local rx = min(sw * 0.42, ry * 1.25)

  for _, entry in ipairs(visible_list) do
    -- Source 2 yaw: +rel is left of camera -> screen -x; rel=0 is ahead -> screen -y
    local nx, ny = -sin(entry.ang), -cos(entry.ang)
    draw_indicator(entry.it, cx + nx * rx, cy + ny * ry, nx, ny, s)
  end
end

return {
  update = update,
  draw = draw,
  clear = clear,
  _relative_angle = relative_angle,
  _spread_angles = spread_angles,
}
