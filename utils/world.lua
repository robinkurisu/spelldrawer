-- Traces and positions in the world: a wall trace, whether a hero can be seen, how far something is
-- from you, where a hero aims, whether a caster is in front of you, and a spot further along a
-- path.

local U = require("utils.base")

local sqrt = math.sqrt

local sight = {} -- hero handle -> { t, seen }: in_sight's answer this frame
local sight_logged = {} -- hero handle -> what Debug Mode last said of his sight

-- the trace filter that leaves out no unit (a world trace: units don't stop it)
local function hit_none()
  return false
end

-- the trace filter that lets every unit stop it
local function hit_all()
  return true
end

-- A world trace from `a` to `b` with the shared mask; `ignore` (an entity) is left out of it, every
-- unit too with `world`. The handle to leave out is read once, and with none to leave out no handle
-- is read at all: the filter runs for each unit a trace meets.
function U.trace_line(a, b, ignore, world)
  local T = U.CFG.TRACE
  local filter = world and hit_none or hit_all
  if ignore and not world then
    local skip = U.handle(ignore)
    filter = function(ent) return U.handle(ent) ~= skip end
  end

  return trace.line(a, b, T.with, T.exclude, T.as, T.object_set, T.group, filter)
end

-- fraction of `a`->`b` cleared by a trace, or nil when the trace fails
function U.trace_fraction(a, b, ignore, world)
  local tr = U.trace_line(a, b, ignore, world)
  local f = tr and U.field(tr, "fraction")
  return type(f) == "number" and f or nil
end

-- `ent`'s health as a 0..1 share, or nil when unreadable (values > 1 are taken as 0..100)
function U.health_share(ent)
  local ok, hp = pcall(HERO_LIB.get_health_percent, ent)
  hp = ok and tonumber(hp) or nil
  if hp and hp > 1 then
    hp = hp / 100
  end

  return hp
end

-- cached Tahoma UI font by weight (400 regular, 700 bold); nil when unavailable
local fonts = {}
function U.load_font(weight)
  local h = fonts[weight]
  if h ~= nil then
    return h or nil
  end

  local flags = Enum and Enum.FontCreate and Enum.FontCreate.FONTFLAG_ANTIALIAS or 16
  local ok, loaded = pcall(Render.LoadFont, "Tahoma", flags, weight)
  fonts[weight] = ok and loaded or false
  return ok and loaded or nil
end

-- the wall trace alone: true when your eyes reach his (`hero`, handle `h`) chest or head past the
-- world, with of everything else him alone in the way (a trooper in between doesn't hide him)
local function clear_line(me, hero, h)
  local a, b = me and U.try(me, "get_origin"), U.try(hero, "get_origin")
  if not (a and b) then
    return nil
  end

  local eye = Vector(a.x, a.y, a.z + U.CFG.HEAD)
  local T = U.CFG.TRACE
  for _, z in ipairs({ U.CFG.BODY_Z, U.CFG.HEAD }) do
    local to = Vector(b.x, b.y, b.z + z)
    local tr = trace.line(eye, to, T.with, T.exclude, T.as, T.object_set, T.group,
      function(ent) return U.handle(ent) == h end)
    local f = tr and U.field(tr, "fraction")
    local hit = tr and U.try(tr, "hit_entity")
    if type(f) ~= "number" or f >= 1 or hit and U.handle(hit) == h then
      return true
    end
  end

  return false
end

-- Debug Mode: the three sight readings side by side, each time they change, to learn which matches
-- what you see
local function log_sight(hero, h, seen, vis, dormant, line)
  local key = ("%s/%s/%s"):format(tostring(vis), tostring(dormant), tostring(line))
  if sight_logged[h] == key then
    return
  end

  sight_logged[h] = key
  local okid, id = pcall(HERO_LIB.get_hero_id, hero)
  U.log("visible only: hero %s %s (is_visible %s, dormant %s, wall trace %s)",
    okid and tostring(id) or "?", seen and "seen" or "hidden", tostring(vis), tostring(dormant),
    line == nil and "n/a" or line and "clear" or "blocked")
end

-- Whether `hero` can be seen, all three agreeing: the game calls him visible (is_visible, when it
-- answers), he is still sent (not dormant: out of your team's sight it stops), and no wall stands
-- between your eyes and his chest or head (the game's flag can say visible with a wall between
-- you). Asked once a frame per hero; with `debug`, each change of the three is logged.
-- shortcut: a mirror of fog hides him from your eyes alone; spells cast from behind one are drawn
function U.in_sight(hero, debug)
  local me, now = U.state.me, U.state.now
  local h = U.handle(hero)
  local c = h and sight[h]
  if c and c.t == now then
    return c.seen
  end

  -- is_visible is for enemies (allies in plain view read false), so an ally isn't asked it
  local vis
  if not U.same_team(hero, U.try(hero, "get_class_name") == "C_CitadelPlayerPawn") then
    vis = U.try(hero, "is_visible")
  end

  local dormant = U.try(hero, "is_dormant") == true
  local line -- nil: not traced (dormant: he isn't where he reads)
  if not dormant then
    line = clear_line(me, hero, h)
  end

  local seen = vis ~= false and not dormant and line ~= false
  if h then
    sight[h] = { t = now, seen = seen }
  end

  if debug and h then
    log_sight(hero, h, seen, vis, dormant, line)
  end

  return seen
end

-- how far `o` is from you, in units; nil when either doesn't read
function U.dist_to_me(o)
  local me = U.state.me
  local m = me and U.try(me, "get_origin")
  if not m or not o then
    return nil
  end

  local dx, dy, dz = o.x - m.x, o.y - m.y, o.z - m.z
  return sqrt(dx * dx + dy * dy + dz * dz)
end

-- Unit vector where a hero aims, and what it was read from. Your own hero aims with the camera: his
-- eye angles on the client lag it. Others use their eye angles, which carry up and down too;
-- get_angles is the body, which only turns left and right and trails the aim, so it is the
-- flattened last resort.
function U.aim_dir(e)
  local me = U.state.me
  local a, src
  if me and utils and U.handle(e) == U.handle(me) then
    local ok, cam = pcall(utils.get_camera_angles)
    if ok and cam then
      a, src = cam, "camera"
    end
  end

  if not a then
    a, src = U.field(e, "m_angEyeAngles"), "eye angles"
  end

  local pitch = a and tonumber(U.field(a, "pitch") or U.field(a, "x"))
  local yaw = a and tonumber(U.field(a, "yaw") or U.field(a, "y"))
  if pitch and yaw then
    local pr, yr = math.rad(pitch), math.rad(yaw)
    -- Source angles: positive pitch looks down
    return Vector(math.cos(pr) * math.cos(yr), math.cos(pr) * math.sin(yr), -math.sin(pr)), src
  end

  local ang = U.try(e, "get_angles")
  local f = ang and U.try(ang, "GetForward")
  local len = f and math.sqrt(f.x * f.x + f.y * f.y)
  if not len or len < 0.01 then
    return nil
  end

  return Vector(f.x / len, f.y / len, 0), "body facing (no up/down)"
end

-- whether `e` stands within `fov` degrees (all of it, centred) of where your camera faces, on the
-- flat: true when that can't be told
function U.in_view(e, fov)
  local me = U.state.me
  local a, b = me and U.try(me, "get_origin"), U.try(e, "get_origin")
  local f = me and U.aim_dir(me)
  if not (a and b and f) then
    return true
  end

  local dx, dy = b.x - a.x, b.y - a.y
  if dx * dx + dy * dy < 1 or f.x * f.x + f.y * f.y < 1e-4 then
    return true
  end

  local turn = math.atan(dy, dx) - math.atan(f.y, f.x)
  local off = math.abs((turn + math.pi) % (2 * math.pi) - math.pi)
  return math.deg(off) <= fov / 2
end
