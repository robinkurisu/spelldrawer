-- Every frame, after the modifier poll: follows each group's projectile (or dashing hero)
-- and updates its predicted landing, lane and timing from its measured motion.

local U = require("utils.all")
local P = require("detect.predict")
local debug_log = require("detect.debuglog")

local CFG = U.CFG
local S = U.state
local try = U.try
local valid = U.valid
local handle = U.handle
local log = U.log
local sqrt = math.sqrt
local M = CFG.UNITS_PER_M
local len = P.len
local dist = P.dist
local dist2 = P.dist2
local raise = P.raise
local trace_frac = P.trace_frac

local debugging = require("detect.common").debugging
local add_shot = require("detect.groups").add_shot
local proj_key = require("detect.groups").proj_key

local BODY_Z = CFG.BODY_Z
local REDIRECT_COS = math.cos(math.rad(20)) -- a `redirect` shot has turned past this angle
local HOP_UP = 500 -- u/s up: a grenade's next hop (a rebound is 300 max)
local ECHO_LAY = 0.3 -- s into an `echo` dash when it is surely over

local samples = {} -- proj_key -> motion samples of a tracked projectile or hero
local echoes = {} -- "spell id:hero" -> an `echo` dash waiting to be laid again

-- the projectile entity's origin (a hero's at mid-body), or an entity-less particle's moving CP0
local function projectile_pos(g)
  if valid(g.landing_ent) then
    local o = try(g.landing_ent, "get_origin")
    if o and g.mod then
      o = raise(o, BODY_Z)
    end

    return o
  end

  local ev = g.landing_ev and S.events[g.landing_ev]
  -- indexes are reused: another spell's particle at this one's index is not its projectile
  local cp = ev and ev.spell == g.spell and not ev.dead and ev.cps[0]
  return cp and cp.origin
end

-- `throw_anim`: a shot thrown from its clip, along its thrower's aim, level, from his chest;
-- false if there is none. Re-aimed every frame until it leaves, as a bot still turns as the clip
-- starts. Level because his pitch sent it into the ground too soon, but `flat` aside it follows
-- an upward aim.
-- shortcut: a ball thrown at the floor near him is drawn running on past it until it is seen
local function aim_throw(g)
  local ent = g.thrower
  local s = g.spell
  local o = valid(ent) and try(ent, "get_origin")
  local v = o and P.flat_aim(ent, not s.flat)
  if not v then
    return false
  end

  local from = raise(o, BODY_Z)
  local ok, land, path = pcall(P.predict_line, from, v, ent, from, U.line_range(ent, s))
  if not (ok and land) then
    return false
  end

  local flight = dist(land, from) / s.speed
  g.land, g.path = land, path
  g.last = S.now + math.max(0, g.rt0 - S.rt) + flight
  return true
end

-- the cosine of the turn at `b` from the way `a`->`b` to the way `b`->`c`; nil when `a`->`b` is
-- under 20 u
local function turn_cos(a, b, c)
  local ax, ay, az = b.x - a.x, b.y - a.y, b.z - a.z
  local na = sqrt(ax * ax + ay * ay + az * az)
  if na < 20 then
    return nil
  end

  local dx, dy, dz = c.x - b.x, c.y - b.y, c.z - b.z
  return (ax * dx + ay * dy + az * dz) / (na * sqrt(dx * dx + dy * dy + dz * dz))
end

-- `redirect` (Vexing Bolt): once its last 20 u head 20 deg or more off its way, its lane
-- restarts from where it turned, at the speed it has from there
local function check_redirect(spell, s, p)
  local h = s.turn_at
  if h and dist2(p, h) <= 400 then
    return
  end

  local turned_rt = s.turn_rt
  s.turn_at = p
  s.turn_rt = S.rt
  if not h then
    return
  end

  local cos = turn_cos(s.start, h, p)
  if cos and cos < REDIRECT_COS then
    s.start = h
    s.t0 = turned_rt
    if debugging() then
      log("%s turned %.0f deg, its lane laid again from there", spell.name,
        math.deg(math.acos(math.max(-1, cos))))
    end
  end
end

-- `turns` (Card Trick's homing card): the way its last 20 u head, at its speed; the average
-- since first seen lags a curving card
local function turn_velocity(spell, s, p, v)
  local h = s.turn_at
  if not h or dist2(p, h) > 400 then
    if h then
      s.turn_dir = Vector(p.x - h.x, p.y - h.y, p.z - h.z)
    end

    s.turn_at = p
  end

  local d = s.turn_dir
  local n = d and len(d)
  if not (n and n > 0) then
    return v
  end

  return Vector(d.x / n * spell.speed, d.y / n * spell.speed, d.z / n * spell.speed)
end

-- an area shot that stopped is stuck, its area on it with no lane left
local function mark_stuck(spell, s, p)
  if not s.stuck and s.land and debugging() then
    log("%s stuck %.2f m from its lane's end", spell.name, dist(p, s.land) / M)
  end

  s.stuck = true
  s.land, s.path = p, nil
  -- set going again (a Powder Keg meleed on), its lane starts here
  s.start = p
  s.t0 = S.rt
end

-- the ball itself is seen: its clip-thrown lane (`throw_anim`) gives way, unless that is a newer
-- throw
local function end_thrown_lane(g, spell, s)
  local th = spell.throws and spell.throws[handle(g.owner)]
  if not th then
    return
  end

  local live = th.last > S.now - CFG.CLEAR_DELAY
  if live and s.t0 >= th.rt0 - spell.throw_delay then
    th.last = S.now - CFG.CLEAR_DELAY
  end
end

-- A shot in flight ("line", no modifier): its lane at its average velocity since first seen,
-- which is exact for straight flight and ready from its second frame.
local function line_shot(g, spell, s, p)
  -- its origin only changes on a tick: when it last moved a unit
  if not s.spot or dist2(p, s.spot) > 1 then
    s.spot = p
    s.spot_t = S.rt
  end

  if spell.radius_prop and S.rt - s.spot_t >= CFG.VEL_SAMPLE then
    mark_stuck(spell, s, p)
    return
  end

  if S.rt - s.t0 <= 0 then
    return
  end

  end_thrown_lane(g, spell, s)
  if spell.redirect then
    check_redirect(spell, s, p)
  end

  local el = S.rt - s.t0
  local v = Vector((p.x - s.start.x) / el, (p.y - s.start.y) / el, (p.z - s.start.z) / el)
  if spell.turns then
    v = turn_velocity(spell, s, p, v)
  end

  local range = U.line_range(g.owner, spell)
  local from = p
  local start = s.start

  -- `range_from_caster` (first seen far out, as Kinetic Pulse's wave): range counts from its
  -- caster
  if spell.range_from_caster then
    s.caster_at = s.caster_at or valid(g.owner) and try(g.owner, "get_origin") or s.start
    start = s.caster_at
  end

  -- `steer`: on from here the way its caster turns it, with what its chord so far leaves of its
  -- range
  local sv = spell.steer and P.steer_vel(g.owner, p, spell.speed, range, spell.flat)
  if sv then
    range = range - dist(p, start)
    v = sv
    start = p
  end

  -- `flat` (Bookwyrm's dragon): a flyer whose danger is on the floor below it, so its lane runs
  -- there
  if spell.flat then
    local frac = trace_frac(raise(p, 10), raise(p, -1000), g.landing_ent, true)
    local z = frac and frac < 1 and p.z + 10 - 1010 * frac or p.z
    from = Vector(p.x, p.y, z)
    start = Vector(start.x, start.y, z)
    v = Vector(v.x, v.y, 0)
  end

  local ok, land, path = pcall(P.predict_line, from, v, g.landing_ent, start, range, nil, nil,
    spell.body)
  -- kept once it stops (a hit)
  if ok and land then
    s.land, s.path = land, path
    s.speed = len(v)
  end
end

-- A dash just begun, with no movement to measure yet: its lane along his aim from where it
-- started, until a measured velocity takes over. Not for a `min_speed` spell unless he charges:
-- its modifier alone is no proof of a dash.
local function dash_start(g, spell, s)
  -- a thrown shot's (`pitch`) follows an upward aim
  local v = P.flat_aim(g.landing_ent, spell.pitch)
  if v then
    local range = U.line_range(g.owner, spell)
    local ok, land, path = pcall(P.predict_line, s.start, v, g.landing_ent, s.start, range, s.start)
    if ok and land then
      s.land, s.path = land, path
    end
  end

  -- a charge just begun (`charge_max`) has no hit time yet: untimed, or Evade parries the wind-up
  s.charging = g.charge_until ~= nil and S.now < g.charge_until or nil
end

-- a `min_speed` dash while he stands or only charges: no lane, or (still charging, `charge_max`)
-- an untimed one along his flat aim; a thrown shot's (`pitch`) climbs and stops at walls
local function dash_stalled(g, spell, s, p)
  -- the modifier outlasts the dash: draw only while he moves at dash speed
  s.dash_from = nil
  s.land, s.path = nil, nil
  s.charging = nil

  local charging = g.charge_until and S.now < g.charge_until
  local aim = charging and P.flat_aim(g.landing_ent, spell.pitch)
  if not aim then
    return false
  end

  local range = U.line_range(g.owner, spell)
  local ok, land, path = pcall(P.predict_line, p, aim, g.landing_ent, p, range, p, not spell.pitch)
  s.charging = ok and land ~= nil
  return ok, land, path
end

-- a dash under way: the measured lane, timed. It can steer, so it runs on from where he is now,
-- its range counted from where it began.
local function dash_moving(g, spell, s, p, v, prev, speed)
  g.charge_until = nil
  s.charging = nil
  s.dash_from = s.dash_from or prev
  s.speed = speed

  local range = U.line_range(g.owner, spell)
  local ok, land, path = pcall(P.predict_line, p, v, g.landing_ent, s.dash_from, range, p)

  if g.mod and debugging() and S.rt - (s.dash_log or -1) > 0.5 then
    s.dash_log = S.rt
    local moved = dist(p, s.dash_from)
    local lane = ok and land and dist(land, p, true) or 0
    log("%s dash: %.0f u/s, %.1f of %.1f m used, lane %.1f m ahead%s", spell.name, speed,
      moved / M, range / M, lane / M, ok and "" or (" (error: " .. tostring(land) .. ")"))
  end

  return ok, land, path
end

-- A dash under way: its lane at the velocity `v` he moved at since `prev`.
local function dash_lane(g, spell, s, p, v, prev)
  local speed = len(v)
  -- a charge ended by its own clip (`release_anim`) isn't ended by his speed: Apollo lunges as
  -- he starts
  local held = spell.release_anim and g.charge_until and S.now < g.charge_until
  -- nor is a stab timed by his clip (`strike`) drawn again by the lunge carrying it
  local struck = g.strike_at and S.now < g.strike_at + 0.5
  local slow = speed < (spell.min_speed or 0) * M

  local ok, land, path
  if spell.min_speed and (held or struck or slow) then
    ok, land, path = dash_stalled(g, spell, s, p)
  else
    ok, land, path = dash_moving(g, spell, s, p, v, prev, speed)
  end

  -- a dash out of range has arrived: keep the landing instead of blanking it
  if ok and land then
    s.land, s.path = land, path
  end
end

-- an arc that will land: its landing, path and hit time
local function arc_landing(g, spell, s, v, land, path)
  s.land, s.path = land, path

  -- a fuse (`arm`) runs from the first touch: a rebound mustn't restart it
  if not (spell.arm and s.lands_at and S.now > s.lands_at) then
    s.lands_at = S.now + (#path - 1) * CFG.ARC_DT
  end

  if spell.bounce then
    local left = s.lands_at + spell.arm - S.now
    s.land, s.path = P.bounce_on(path, v, left, spell, g.landing_ent)
  end

  -- followed now, it replaces the arc lobbed from his clip (`lob_anim`)
  local th = spell.lob_anim and spell.throws and spell.throws[handle(g.owner)]
  if th and th.land then
    th.land, th.path = nil, nil
    th.last = S.now - CFG.CLEAR_DELAY
  end
end

-- A lob or leap: where its arc at velocity `v` comes down, with fuses, hops and bounces.
local function arc_flight(g, spell, s, p, v)
  -- `arm` a list (a grenade that hops on after each blast): climbing fast off where it lay, it
  -- is on its next hop and takes the next fuse
  if type(spell.arm) == "table" and s.rested and v.z > HOP_UP then
    s.rested = nil
    s.hops = (s.hops or 1) + 1
    s.lands_at = nil
  end

  -- the sample's two path buffers take turns: the one being rewritten is never the one being
  -- drawn, so a prediction that finds no landing leaves the last path up
  s.arc_a, s.arc_b = s.arc_a or {}, s.arc_b or {}
  local buf = s.path == s.arc_a and s.arc_b or s.arc_a
  local ok, land, path = pcall(P.predict_arc, p, v, spell, g.landing_ent, buf)
  if spell.dive_min_speed and debugging() then
    debug_log.flight(spell, s, v)
  end

  local still = v.x * v.x + v.y * v.y + v.z * v.z < 100 * 100
  if ok and land then
    arc_landing(g, spell, s, v, land, path)
  elseif (spell.arm or spell.untimed) and not g.mod and still then
    -- a bomb (`arm`) or trap (`untimed`, Spirit Snare) has stopped where it landed: its area is
    -- on it, its fuse running from when it got there
    s.rested = true
    s.land, s.path = p, nil
    s.lands_at = s.lands_at or S.now
  elseif not g.mod or spell.dive_min_speed then
    -- a dive pulled out of is no longer coming down
    s.land, s.path = nil, nil
  end
end

-- A leap (an arc on a hero) is over once he was airborne and touches down, though its modifier
-- can linger (Seismic Impact's, ~0.7 s past the slam).
local function check_touchdown(spell, s, p, hero)
  local ok, ground = pcall(HERO_LIB.is_on_ground, hero)
  if ok and ground == false then
    s.airborne = true
  end

  if not (ok and ground == true and s.airborne and not s.landed) then
    return
  end

  s.landed = true
  if s.aim and debugging() then
    debug_log.touchdown(spell, s, p)
  end
end

-- A wind-up (`aim` dash or `windup` shot) while he stands: the lane points where he aims, pitch
-- included. A dash's ignores walls (props don't stop it), a shot's stops at the first. Range
-- counts from where the wind-up began, so the lane's end stays put once he moves.
local function windup_lane(g, spell, s, p)
  local f, src = U.aim_dir(g.landing_ent)
  if not f then
    return
  end

  local range = U.line_range(g.owner, spell)
  local v = Vector(f.x * 1000, f.y * 1000, f.z * 1000)
  local ok, land, path = pcall(P.predict_line, p, v, g.landing_ent, s.start, range, p,
    not spell.windup)
  if ok then
    s.land, s.path = land, path
  end

  if not s.logged and debugging() then
    s.logged = true
    log("%s lane: %.1f m, aimed by %s", spell.name, range / M, src)
  end
end

-- velocity since the last sample, which feeds the dash lane or the arc
local function sample_motion(g, spell, s, p)
  local dt = S.rt - s.t
  local line = spell.motion == "line"
  local gz = line and 0 or P.gravity_of(spell)
  -- the position change gives the velocity half a sample ago: add that half sample of gravity
  local v = Vector(
    (p.x - s.pos.x) / dt,
    (p.y - s.pos.y) / dt,
    (p.z - s.pos.z) / dt + gz * dt / 2)

  local prev = s.pos
  s.pos = p
  s.t = S.rt

  if line then
    dash_lane(g, spell, s, p, v, prev)
  else
    arc_flight(g, spell, s, p, v)
  end
end

-- `aim_land`: where a dive comes down before its own flight shows it, from his aim while
-- airborne. A `dive_speed` dive keeps the spot aimed at as it began: his later aim isn't where
-- he goes.
-- shortcut: that is inferred, not seen; the landing log reports both, switch to `live` if nearer
local function dive_target(g, spell, s, p)
  local ok, ground = pcall(HERO_LIB.is_on_ground, g.landing_ent)
  if ok and ground == false then
    local wanted = not (spell.dive_speed and s.aim) or debugging()
    local now_at = wanted and P.aim_spot(g.landing_ent, spell, spell.dive_speed and "clamp" or true)
    g.aim_spot = spell.dive_speed and s.aim or now_at
    if not s.aim then
      s.aim_from = p
    end

    -- while he hangs
    if now_at and S.now < g.first + (spell.dive_delay or 0) - 0.1 then
      s.live = now_at
    end
  end

  local a = g.aim_spot
  if not (a and spell.dive_speed) then
    return
  end

  -- it hits `dive_delay` after the modifier came on; past that, when he gets there at
  -- `dive_speed`
  local grab = spell.dive_delay and g.first + spell.dive_delay
  if grab and S.now < grab then
    g.aim_at = grab
  else
    g.aim_at = S.now + dist(a, p) / spell.dive_speed
  end

  if not s.aim and debugging() then
    debug_log.dive_mark(g, spell, a)
  end

  s.aim = a
  s.aim_at = g.aim_at
end

-- lays an `echo` dash's path again, as a shot leaving `echo` s after the dash began
local function lay_echo(e)
  local s = e.spell
  local a = e.from
  local b = valid(e.pawn) and try(e.pawn, "get_origin")
  local length = a and b and dist(b, a, true) or 0
  if length <= M then
    return
  end

  local path = P.line_path(raise(a, BODY_Z), raise(b, BODY_Z))
  local leaves = e.t + s.echo
  local g = add_shot(s, e.pawn, path[#path], path, leaves + length / s.speed, nil,
    S.rt + (leaves - S.now))
  g.fires_at = leaves

  if debugging() then
    log("%s: its echo laid, %.1f m, leaves in %.2f s", s.name, length / M, leaves - S.now)
  end
end

-- `echo` (Slice and Dice): the dash strikes again `echo` s after it began, along its own path.
-- Once the dash is over its path is laid again as a shot leaving then at dash speed.
local function lay_echoes()
  for k, e in pairs(echoes) do
    -- abs: curtime restarts on each map
    if math.abs(S.now - e.t) > e.spell.echo + 1 then
      echoes[k] = nil
    elseif not e.laid and S.now - e.t >= ECHO_LAY then
      e.laid = true
      lay_echo(e)
    end
  end
end

-- creates or advances `g`'s motion sample; returns it
local function advance_sample(g, spell, s, key, p)
  if not s then
    s = { pos = p, t = S.rt, start = p, t0 = S.rt }
    samples[key] = s
    return s
  end

  local line = spell.motion == "line"
  local charging = g.charge_until and S.now < g.charge_until
  local dash_begun = g.mod and line and S.rt - s.t0 < CFG.VEL_SAMPLE
    and (not spell.min_speed or charging)

  if g.mod and (spell.aim or spell.windup) then
    windup_lane(g, spell, s, p)
  elseif line and not g.mod then
    line_shot(g, spell, s, p)
  elseif dash_begun then
    dash_start(g, spell, s)
  elseif S.rt - s.t >= CFG.VEL_SAMPLE then
    sample_motion(g, spell, s, p)
  end

  return s
end

-- one group's frame: where its projectile is, and its landing from the motion samples
local function track_group(g, seen)
  local spell = g.spell
  if g.thrower and S.rt < g.rt0 then
    aim_throw(g)
  end

  local moving = spell.motion == "arc" or spell.motion == "line"
  local key = moving and proj_key(g)
  local p = key and projectile_pos(g)
  -- this frame's position for drawing; the path only moves on a velocity sample
  g.pos = p
  g.aim_spot = nil
  g.aim_at = nil

  -- a line shot that is gone takes its lane with it, or it is drawn again as a new shot
  if key and not p and spell.motion == "line" then
    g.land, g.path = nil, nil
  end

  if not p then
    return
  end

  local s = samples[key]
  local leap = s and g.mod and spell.motion == "arc" and not spell.dive_min_speed
  if leap then
    check_touchdown(spell, s, p, g.landing_ent)
  end

  if leap and s.landed then
    -- the sample stays, so the leap stays over for the rest of the modifier
    seen[key] = true
    s.land, s.path = nil, nil
    g.land, g.path = nil, nil
    return
  end

  -- the modifier is gone (the dash or slam is over), or the wound-up shot is out
  if g.mod then
    local mod_gone = S.now - g.mod_at > CFG.SCAN_EVERY * 1.5
    local fired = spell.windup and S.now > g.fires_at
    if mod_gone or fired then
      g.land, g.path = nil, nil
      return
    end
  end

  seen[key] = true
  s = advance_sample(g, spell, s, key, p)

  g.land, g.path = s.land, s.path
  g.speed = s.speed
  g.charging = s.charging
  g.lands_at = s.lands_at
  g.hops = s.hops

  if spell.aim_land and g.mod then
    dive_target(g, spell, s, p)
  end
end

-- Every frame, after X.track_modifiers: follows each group's projectile (or dashing hero) and
-- updates its predicted landing, lane and timing from its measured motion.
local function track_projectiles(frame_time)
  S.rt = S.rt + (frame_time or 0)
  lay_echoes()

  local seen = {}
  for _, g in pairs(S.list) do
    track_group(g, seen)
  end

  for key in pairs(samples) do
    if not seen[key] then
      samples[key] = nil
    end
  end
end

-- `echo`: its particle plays again for the echo, which is not a new dash; false then
local function note_echo(s, pawn)
  local k = s.id .. ":" .. tostring(handle(pawn))
  local e = echoes[k]
  if e and math.abs(S.now - e.t) < s.echo + 0.2 then
    return false
  end

  echoes[k] = { t = S.now, from = try(pawn, "get_origin"), spell = s, pawn = pawn }
  return true
end

return {
  track_projectiles = track_projectiles,
  samples = samples,
  aim_throw = aim_throw,
  note_echo = note_echo,
}
