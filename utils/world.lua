-- Traces, positions, sight, aim, and the units on the map (heroes, turrets and troopers, each with
-- its side; and of them, those that would stop a shot).

local U = require("utils.base")

local sqrt = math.sqrt

local sight = {} -- hero handle -> { t, seen }: in_sight's answer this frame
local sight_logged = {} -- hero handle -> what Debug Mode last said of his sight
local fonts = {} -- weight -> loaded font handle, or false when unavailable

-- The unit classes and what each is taken for. Asked by exact name: picking any class with
-- "Trooper" in it took the minimap's marker for a trooper.
-- shortcut: which turret class is which tier is a guess from their names; the class log confirms it
-- shortcut: only the unit classes the log has shown; add one here when a unit is ignored
local UNIT_KINDS = {
  { "C_CitadelPlayerPawn", "hero" },
  { "C_NPC_Trooper", "trooper" },
  { "C_NPC_TrooperNeutral", "neutral" },
  { "C_NPC_TrooperBoss", "guardian" },
  { "C_NPC_Boss_Tier2", "walker" },
  { "C_NPC_Boss_Tier3", "patron" },
}

local unit_list = {} -- the units as last listed
local unit_t = nil -- when they were listed
local kinds_logged = {} -- class -> its kind was logged (Debug Mode)

local function hit_none() return false end
local function hit_all() return true end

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

-- fraction of `a`->`b` cleared by a trace (and the trace itself), or nil when the trace fails
function U.trace_fraction(a, b, ignore, world)
  local ok, tr = pcall(U.trace_line, a, b, ignore, world)
  local f = ok and tr and U.field(tr, "fraction")
  if type(f) == "number" then
    return f, tr
  end

  return nil
end

-- `ent`'s health as a 0..1 share, or nil when unreadable (values > 1 are taken as 0..100)
function U.health_share(ent)
  local ok, hp = pcall(HERO_LIB.get_health_percent, ent)
  hp = ok and tonumber(hp) or nil
  return hp and (hp > 1 and hp / 100 or hp) or nil
end

-- cached Tahoma UI font by weight (400 regular, 700 bold); nil when unavailable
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

-- Whether `e` is on your side (`hero`: it is a player pawn); nil with no hero of yours to ask.
-- is_same_team is for pawns: it read an enemy guardian as an ally, so the troopers and turrets are
-- placed by m_iTeamNum; heroes keep is_same_team. When either field doesn't read, is_same_team
-- decides.
function U.same_team(e, hero)
  local me = U.state.me
  if not me then
    return nil
  end

  if not hero then
    local mt, ot = tonumber(U.field(me, "m_iTeamNum")), tonumber(U.field(e, "m_iTeamNum"))
    if mt and ot then
      return mt == ot
    end
  end

  return HERO_LIB ~= nil and HERO_LIB.is_same_team(me, e) == true
end

-- the wall trace alone: true when your eyes reach his (`hero`, handle `h`) chest or head past the
-- world, with of everything else him alone in the way (a trooper in between doesn't hide him)
local SIGHT_ZS = { U.CFG.BODY_Z, U.CFG.HEAD }
local function clear_line(me, hero, h)
  local a, b = me and U.try(me, "get_origin"), U.try(hero, "get_origin")
  if not (a and b) then
    return nil
  end

  local eye, T = Vector(a.x, a.y, a.z + U.CFG.HEAD), U.CFG.TRACE
  local function only_hero(ent) return U.handle(ent) == h end
  for _, z in ipairs(SIGHT_ZS) do
    local tr = trace.line(eye, Vector(b.x, b.y, b.z + z), T.with, T.exclude, T.as, T.object_set,
      T.group, only_hero)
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
  local line
  if not dormant then line = clear_line(me, hero, h) end
  local seen = vis ~= false and not dormant and line ~= false
  if h then
    if c then c.t, c.seen = now, seen else sight[h] = { t = now, seen = seen } end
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
  local len = f and sqrt(f.x * f.x + f.y * f.y)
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

-- the live units of class `cls`, taken for `kind`, into the list (Debug Mode logs each class once)
local function add_units(cls, kind, debug)
  local ok, l = pcall(entity_list.by_class_name, cls)
  if not (ok and type(l) == "table") then return end
  for _, e in ipairs(l) do
    if U.valid(e) and U.try(e, "is_alive") ~= false and U.try(e, "is_dormant") ~= true then
      unit_list[#unit_list + 1] = {
        e = e, kind = kind, h = U.handle(e), mine = U.same_team(e, kind == "hero"),
      }
      if debug and not kinds_logged[cls] then
        kinds_logged[cls] = true
        U.log("units: class %s taken for a %s", cls, kind)
      end
    end
  end
end

-- The units on the map: { e, kind, h, mine }, kind "hero", "trooper", "neutral", "guardian",
-- "walker" or "patron", `mine` on your team. Listed again after UNITS_KEEP, as Unit Collision asks
-- each frame.
function U.units(debug)
  local now = U.state.now
  if unit_t ~= now and (not unit_t or math.abs(now - unit_t) >= U.CFG.UNITS_KEEP) then
    unit_t, unit_list = now, {}
    local prof, t0 = U.state.prof_add, U.clock and U.clock()
    for _, ck in ipairs(UNIT_KINDS) do
      add_units(ck[1], ck[2], debug)
    end

    if prof and t0 then
      prof("units", U.clock() - t0)
    end
  end

  return unit_list
end

-- Unit Collision: the units that would stop a shot of `caster`'s with `blocked_by` (its entry's
-- list), as seen from you: "hero" any but him and you, "ally" your team's heroes alone (a shot that
-- only hits his enemies flies through his own), "trooper" yours, "neutral" the neutral creeps
function U.blockers(caster, blocked_by, debug)
  local want, out = {}, {}
  for _, k in ipairs(blocked_by or {}) do
    want[k] = true
  end

  local me_h, caster_h = U.handle(U.state.me), U.handle(caster)
  for _, u in ipairs(U.units(debug)) do
    local stops = want[u.kind] and (u.kind ~= "trooper" or u.mine)
      or want.ally and u.kind == "hero" and u.mine
    if u.h ~= me_h and u.h ~= caster_h and stops then
      out[#out + 1] = u
    end
  end

  return out
end
