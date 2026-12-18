-- The dodge's plan, once a frame (update, into S.dodge): while you stand in a drawn danger area,
-- the nearest spot outside every area that you can walk to. If walking there leaves each area
-- before it hits, it walks you; if only a dash gets you clear in time, it dashes; failing that,
-- your hero's escape spell is cast at a clear spot; failing that, with Counterspell, it parries the
-- hit. If nothing works it sends nothing (mode "none"): an input that can't save you is wasted.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local tuned = require("evade.common").tuned
local forget_cache = require("evade.common").forget_cache
local secs = require("evade.common").secs
local move_floor = require("evade.common").move_floor
local level = require("evade.zones").level
local inside = require("evade.zones").inside
local danger = require("evade.zones").danger
local rank = require("evade.zones").rank
local less = require("evade.zones").less
local pick_zones = require("evade.zones").pick_zones
local time_left = require("evade.zones").time_left
local threat = require("evade.zones").threat
local pinned = require("evade.hero").pinned
local walk_speed = require("evade.hero").walk_speed
local airborne = require("evade.hero").airborne
local notify_stale = require("evade.hero").notify_stale
local wind_up = require("evade.casting").wind_up
local sync_react = require("evade.keys").sync_react
local pick_hazards = require("evade.hazards").pick_hazards
local pick_lean = require("evade.hazards").pick_lean
local path_to = require("evade.search").path_to
local search = require("evade.search").search
local reach_for = require("evade.search").reach_for
local log_counter = require("evade.parry").log_counter
local counterspell = require("evade.parry").counterspell
local path_length = require("evade.escape").path_length
local way_out = require("evade.escape").way_out
local straight = require("evade.escape").straight
local dash_out = require("evade.escape").dash_out
local blink_out = require("evade.escape").blink_out
local plan_log_due = require("evade.debuglog").plan_log_due
local mark_logged = require("evade.debuglog").mark_logged
local note_areas = require("evade.debuglog").note_areas
local log_health_loss = require("evade.debuglog").log_health_loss
local log_dash_check = require("evade.debuglog").log_dash_check
local log_stats = require("evade.debuglog").log_stats
local log_dodge_over = require("evade.debuglog").log_dodge_over
local log_block = require("evade.debuglog").log_block
local log_given_up = require("evade.debuglog").log_given_up
local log_spell_change = require("evade.debuglog").log_spell_change
local log_plan = require("evade.debuglog").log_plan

local MIN_REACT = 0.1 -- Reaction Time's floor (its slider's minimum): a setting saved at 0 broke the dodge
local WALK_SLACK = 0.12 -- seconds a walk must beat the hit by to be taken before a dash
local GIVE_TRIES = 6 -- searches at most, a plan, for a way out of some areas when none gets out of all
local DASH_CHECK = 0.15 -- seconds after a dash tap that it is checked
local DASH_RETRY = 0.04 -- the same while a parry roots you, to tap again close to when it lets go
-- conservative kept/standing-plan revalidation: zone positions and timings are quantized so small
-- drifts don't force a search every frame, and a new plan is held for a moment before a zone change
-- can invalidate it again (the timer and immediate danger checks still apply)
local SIG_POS = 10 -- units (~0.1 m) a zone must shift before its signature changes
local SIG_TIME = 0.05 -- seconds a zone's timing may drift inside its signature
local SIG_GRACE = 0.1 -- seconds after a plan is made before zone changes can invalidate it again
local HIT_EPS = 0.02 -- seconds an earlier hit time must beat the plan's by to invalidate it
local PATH_EPS = 0.02 -- seconds a standing path may still read late by (jitter) before replanning
local PATH_RECHECK = 0.1 -- seconds between re-traces of a standing/kept path
local TRACK_GAP = 0.5 -- seconds of game time between run samples that mean respawn/map change
local TRACK_MAX = 100 * CFG.UNITS_PER_M -- units/s: faster than a hero's run or a dash carries one
-- the parry against an area that outlasts it (`lingers`) goes this long before the hit: until then
-- you walk away from it, as a dash out of it after the parry has too little time left
local LINGER_LEAD = 0.1
-- the ways out once walking is too slow, tried in turn, cheapest first: each gets (o, t, goal) and
-- gives a plan or nil and why not. A shield last of all: the hit still lands
local ESCAPES = {
  { mode = "dash", try = dash_out },
  { mode = "spell", try = blink_out },
  { mode = "counterspell", try = function(o, t) return counterspell(o, t) end }, -- an area, not cast at you
  { mode = "spell", try = function(o, t, goal) return blink_out(o, t, goal, false, "late") end },
  { mode = "spell", try = function(o, t, goal) return blink_out(o, t, goal, false, "shield") end },
}

local dodge_ended = -math.huge -- S.now the last dodge ended
local walk_info = { slow = 0, crawl = nil, hold = nil } -- what slowed or held the last plan's walk, for its log line

-- the Tuning sliders read once a frame (Reaction Time after your wind-up is known)
local function read_tuning()
  local def = CFG.DEFAULTS
  tuning.counter_lead = tuned("sp_parry_lead", def.sp_parry_lead)
  tuning.replan = tuned("sp_replan", def.sp_replan)
  tuning.dodge_gap = tuned("sp_dodge_gap", def.sp_dodge_gap)
  tuning.margin = tuned("sp_margin", def.sp_margin) * CFG.UNITS_PER_M
end

-- curtime restarts on each map: a dodge's end or a parry timed on the last one would hold every
-- dodge, dash and Counterspell off until the new clock got past it
local function forget_last_map()
  if dodge_ended > S.now then
    dodge_ended = -math.huge
  end

  if S.parry and S.parry.from > S.now then
    S.parry = nil
  end
end

-- A Counterspell parry that is up: an area with no hit time of its own takes you as the parry ends,
-- so that is its hit time while it lasts. Its window counts from when it is up, `parry_lag` after
-- the tap. Returns that time, or nil.
local function parry_shield()
  local lag = tuning.parry_lag
  local shield = S.parry and S.now < S.parry.to + lag and S.parry.to + lag
  frame.shielded = shield
  if shield then
    for _, zn in ipairs(frame.zones) do
      if not zn.at and not zn.speed then
        zn.at = shield
      end
    end
  end

  return shield
end

-- your run, from where you were 0.1 s ago (none after a gap: a respawn or a reload)
local function sample_run(o)
  if not o then
    frame.track, frame.motion = nil, nil
    return
  end

  local track = frame.track
  if track and (track.now and (S.now < track.now or S.now - track.now > TRACK_GAP)
    or S.rt < track.rt or S.rt - track.rt > TRACK_GAP) then
    track = nil
    frame.motion = nil
  end

  if track and S.rt - track.rt < 0.1 then
    return
  end

  local dt = track and S.rt - track.rt
  local motion
  if dt and dt > 0 and dt < 0.5 then
    local vx, vy = (o.x - track.x) / dt, (o.y - track.y) / dt
    if sqrt(vx * vx + vy * vy) <= TRACK_MAX then
      motion = { x = vx, y = vy }
    end
  end

  frame.motion = motion
  frame.track = { x = o.x, y = o.y, rt = S.rt, now = S.now }
end

-- A dash checked after its tap (sooner while a parry roots you): one that didn't go is tapped
-- again, not waited out for its whole length.
local function check_dash(o)
  local d = frame.last_dash
  if not (d and o and S.rt - d.rt >= (frame.shielded and DASH_RETRY or DASH_CHECK)) then
    return
  end

  frame.last_dash = nil
  local okd, dashing = pcall(HERO_LIB.is_any_dashing, S.me)
  local p = S.dodge
  if okd and dashing == false and p and p.dashed then
    p.dashed, p.dash_until, p.at = nil, nil, -math.huge
  end

  if debugging() then
    log_dash_check(d, o, okd, dashing)
  end
end

-- seconds until the soonest spell cast at you hits; one that has landed (still drawn a moment) is
-- no hit to time
local function soonest_target(o)
  local tt
  for _, zn in ipairs(o and frame.targets or {}) do
    local left = zn.at and zn.at - S.now
    if left and left >= 0 and (not tt or left < tt) then
      tt = left
    end
  end

  return tt
end

-- Counterspell, else your hero's escape spell, against a spell cast at you `t` from hitting
local function block_check(o, t)
  pick_hazards(o) -- the heroes and Aggressive Dodge's key as they are now
  local cs, why = counterspell(o, t, true)
  local sp
  if not cs then
    local why_sp
    sp, why_sp = blink_out(o, t, nil, true)
    why = why .. ", " .. (why_sp or "")
  end

  return cs, sp, why
end

-- A spell cast at you, `t` from hitting: no walk or dash gets out of it, so only what blocks it is
-- tried: Counterspell, else your hero's escape spell, pressed so the hit lands while its flight has
-- you untargetable; else nothing is sent. Planned again on the Path Refresh timer, and kept while
-- its parry is up.
local function plan_block(o, t, cs, sp, why)
  local p = S.dodge
  if p and p.targeted and (p.parried and S.now < p.parry_until or S.now - p.at < tuning.replan) then
    return
  end

  if not cs and not sp then
    cs, sp, why = block_check(o, t)
  end

  p = {
    targeted = true,
    t = t,
    at = S.now,
    from = o,
    cells = {},
    counterspell = cs,
    spell = sp,
    mode = cs and "counterspell" or sp and "spell" or "none",
    why = why and ("cast at you, " .. why),
  }
  -- for the drawing: nothing is walked
  if sp and not sp.block then
    p.goal, p.path, p.k = sp, { { x = o.x, y = o.y, z = o.z }, sp }, 2
  end

  S.dodge = p
  if debugging() and plan_log_due(p.mode) then
    mark_logged(p.mode)
    log_block(p, cs, sp, why, t)
  end
end

-- An escape spell that was cast runs its course, its cast time and its flight: nothing is planned
-- over it (one that only holds crowd control off, `cc`, or a shield, `shield`, its cast time alone,
-- as the damage still lands). True while it runs.
local function spell_running(p, o)
  local el = abs(S.now - p.cast_at) -- from the press, not until a time: curtime restarts on each map
  local moved = o and sqrt((o.x - p.from.x) ^ 2 + (o.y - p.from.y) ^ 2) / CFG.UNITS_PER_M
  if el < p.spell.cast + ((p.spell.cc or p.spell.shield) and 0 or p.spell.dur) then
    -- Debug Mode, once: when you left the spot you cast from, which is its real cast time
    if debugging() and not p.flew and moved and moved > 1 then
      p.flew = true
      U.log("dodge: %s left %.2f s after its press (planned on %.2f s)", p.spell.name, el,
        p.spell.cast)
    end

    return true
  end

  if debugging() and not p.landed and o and not p.spell.block then
    p.landed = true
    U.log("dodge: %s check after %.2f s: moved %.1f m, %.1f m from the spot aimed at",
      p.spell.name, el, moved,
      sqrt((o.x - p.spell.x) ^ 2 + (o.y - p.spell.y) ^ 2) / CFG.UNITS_PER_M)
  end

  return false
end

-- A dash under way runs its course, in an area or not, unless an area hits before the dash is out
-- of it: then Counterspell, if it can. Its reaction time is spent once it is tapped, so it isn't
-- counted again.
local function dash_running(p, o, hot, t)
  local react = tuning.react
  tuning.react = math.max(0, react - (S.now - (p.dashed_at or S.now)))
  local made = select(2, way_out(o, straight(o, p.dash.x, p.dash.y), p.dash.v))
  tuning.react = react
  local cs = hot and t and not p.parried and not made and counterspell(o, t)
  if not cs then
    return
  end

  p.mode, p.counterspell, p.t, p.at = "counterspell", cs, t, S.now
  p.dashed, p.dash_until, p.goal, p.path = nil, nil, nil, nil
  if debugging() then
    U.log("dodge: counterspell mid-dash, hits in %s", secs(t))
  end
end

-- You stand in no area: the dodge is over. A plan that sent nothing ("none") was no dodge: no
-- Dodge Interval after it.
local function dodge_over(o, hp)
  local r = S.dodge and S.dodge.run
  if r and o and debugging() then
    log_dodge_over(r, o, hp)
  end

  if S.dodge and S.dodge.mode ~= "none" then
    dodge_ended = S.now
  end

  S.dodge = nil
end

-- A coarse numeric signature of this frame's areas: a new, moved, retimed or ended area changes it
local KIND_CODE = { circle = 1, cone = 2, lane = 3, target = 4 }
local function zone_sig(zones, aside)
  local h = 17
  local function add(v)
    h = (h * 131 + v) % 2147483647
  end

  for _, list in ipairs({ zones or frame.zones, aside or frame.aside or {} }) do
    add(#list)
    for _, zn in ipairs(list) do
      add(KIND_CODE[zn.kind or ""] or 0)
      add(math.floor((zn.x or 0) / SIG_POS))
      add(math.floor((zn.y or 0) / SIG_POS))
      add(math.floor((zn.z or 0) / SIG_POS))
      add(math.floor((zn.r or 0) / SIG_POS))
      add(zn.at and math.floor(zn.at / SIG_TIME) or -999)
      add(math.floor((zn.yaw or 0) / 0.05))
      add(math.floor((zn.half or 0) / 0.05))
      add(math.floor((zn.bx or 0) / SIG_POS))
      add(math.floor((zn.by or 0) / SIG_POS))
      add(zn.grow and zn.grow > 0 and 1 or 0)
      add(zn.lingers == true and 1 or zn.lingers == false and -1 or 0)
      add(zn.big and 1 or 0)
      add(zn.prep and 1 or 0)
    end
  end

  return h
end

-- The part of `path` from where you stand onward: start at `o` and follow the path from the
-- nearest leg onward (so a walk that has moved past a cell doesn't measure the leg behind it again)
local function remaining_path(o, path)
  if not path or #path == 0 then
    return nil
  end

  if #path == 1 then
    return { { x = o.x, y = o.y, z = o.z } }
  end

  local after, best = 2, math.huge
  for i = 2, #path do
    local a, b = path[i - 1], path[i]
    local dx, dy = b.x - a.x, b.y - a.y
    local len2 = dx * dx + dy * dy
    local f = len2 > 0 and ((o.x - a.x) * dx + (o.y - a.y) * dy) / len2 or 0
    f = math.max(0, math.min(1, f))
    local d = (o.x - (a.x + dx * f)) ^ 2 + (o.y - (a.y + dy * f)) ^ 2
    if d < best then
      best, after = d, i
    end
  end

  local pts = { { x = o.x, y = o.y, z = o.z } }
  for i = after, #path do
    local p = path[i]
    local last = pts[#pts]
    if p.x ~= last.x or p.y ~= last.y then
      pts[#pts + 1] = p
    end
  end

  return pts
end

local function path_gets_out(o, path, speed, tolerance)
  if not path then
    return false
  end

  if #frame.zones == 0 then
    return true
  end

  if #path <= 1 then
    for _, zn in ipairs(frame.zones) do
      if inside(zn, o.x, o.y, o.z) then
        return false
      end
    end

    return true
  end

  local _, ok, slack = way_out(o, path, speed)
  return ok == true or tolerance ~= nil and type(slack) == "number" and slack >= -tolerance
end

-- Whether plan `p` stands for now: searched again on the Path Refresh timer, on a meaningful area
-- change (after SIG_GRACE, so a fresh plan isn't churned), when its path stops getting out in
-- time, when a hit is now earlier than it was planned against, or at once if the spot it heads for
-- turned unsafe (checked against the areas it didn't give up), or if a plan made with no hit time
-- now has one. A plan against a spell cast at you isn't one for an area.
local function plan_stands(p, t, o)
  if p.targeted or S.now - p.at >= tuning.replan or not (p.t or p.gave or not t) then
    return false
  end

  if p.goal and danger(p.goal.x, p.goal.y, p.goal.z, p.gave and less(frame.zones, p.gave)) then
    return false
  end

  if p.hit_at and t and S.now + t < p.hit_at - HIT_EPS then
    return false
  end

  if p.sig and p.sig ~= zone_sig() and S.now - p.at >= SIG_GRACE then
    return false
  end

  if p.goal and p.mode == "walk" and o
    and (not p.path_at or S.now - p.path_at >= PATH_RECHECK) then
    local speed = walk_speed()
    if speed then
      p.path_at = S.now
      local all = frame.zones
      if p.gave then
        frame.zones = less(all, p.gave)
      end

      local path = remaining_path(o, p.path or path_to(p.goal))
      local ok = path_gets_out(o, path, speed, PATH_EPS)
      frame.zones = all
      if not ok then
        return false
      end
    end
  end

  return true
end

-- Remember what a plan was made against: coarse areas, the absolute hit time, and when it was made
local function stamp_plan(p, zones, t)
  p.sig, p.hit_at, p.at = zone_sig(zones), t and S.now + t or nil, S.now
end

-- a walk under way to a spot still safe, and with `o` its remaining path still getting out in
-- time: kept on when a new search calls it too late, as the search counts your reaction time again
-- on a walk already moving
local function walk_on(prev, o)
  local goal = frame.walk and prev and prev.mode == "walk" and prev.goal
  if not (goal and not danger(goal.x, goal.y, goal.z)) then
    return false
  end

  if o then
    local speed = walk_speed()
    local path = prev.path and remaining_path(o, prev.path)
    if speed and not path_gets_out(o, path, speed, PATH_EPS) then
      return false
    end
  end

  return true
end

-- The Dodge list and the Dodge card: whether this dodge may walk, and dash. Only when an area you
-- stand in is ticked in the list and at Walking's (Dashing's) danger or over: the rest are left to
-- Counterspell and the escapes
local function moves(o)
  local walk_at, dash_at = move_floor("sp_walk"), move_floor("sp_dash")
  local walk, dash = false, false
  for _, zn in ipairs(frame.zones) do
    if zn.dodge ~= false and inside(zn, o.x, o.y, o.z) and time_left(zn, o) ~= false then
      local lv = level(zn)
      walk = walk or (walk_at and lv >= walk_at) or false
      dash = dash or (dash_at and lv >= dash_at) or false
    end
  end

  frame.walk, frame.dash = walk, dash
end

-- the walk to cell `c` instead of the plan's goal, if walking it gets out in time; true when it
-- does
local function walk_to(o, p, c, speed)
  if not c or c == p.goal then
    return false
  end

  local path = path_to(c)
  local _, ok, slack = way_out(o, path, speed)
  if not ok then
    return false
  end

  p.goal, p.path = c, path
  return true, slack
end

-- Escapes card, Escape Mode: Activation Time. A hit that close gets an escape spell before any walk or
-- dash, its switch and danger floor as ever. Not a shield: it is kept for when nothing else gets out
local function activation_spell(o, p, t)
  local def = CFG.DEFAULTS
  return t and tuned("sp_escape_mode", def.sp_escape_mode) == 1
    and t <= tuned("sp_escape_time", def.sp_escape_time)
    and (blink_out(o, t, p.goal) or blink_out(o, t, p.goal, false, "late"))
end

-- No walk gets out: the ESCAPES in turn, and where each leaves the path. A Counterspell parry
-- against an area that outlasts it walks away until LINGER_LEAD before the hit; else it is blocked
-- where you stand. With none, an urgent area is still walked out of if a walk gets out.
local function pick_escape(o, p, t, tz, walk_ok)
  local whys = {}
  for _, e in ipairs(ESCAPES) do
    local d, why
    if e.mode == "dash" and not frame.dash then
      why = "no dash: unticked in the Dodge list, or under Dashing"
    else
      d, why = e.try(o, t, p.goal)
    end

    if d then
      p.mode, p[e.mode] = e.mode, d
      break
    end

    whys[#whys + 1] = why
  end

  p.why = table.concat(whys, ", ")
  if p.mode == "spell" and p.spell.block then
    p.goal, p.path = nil, nil -- it is blocked where you stand: no walking
  elseif p.mode == "dash" or p.mode == "spell" then
    p.goal, p.path = p[p.mode], { { x = o.x, y = o.y, z = o.z }, p[p.mode] }
  elseif p.mode == "counterspell" then
    if tz and tz.lingers and frame.walk then
      p.lead = math.min(tuning.counter_lead, LINGER_LEAD) -- walked out along the path until the parry
    else
      p.goal, p.path = nil, nil -- it is blocked where you stand: no walking
    end
  else
    p.mode = walk_ok and "walk" or "none"
  end
end

-- One plan: the walk, dash or escape out of this frame's areas (frame.zones), the soonest of them
-- hitting in `t` (area `tz`). The way the weights like best, else the nearest clear of hazards,
-- else the nearest at all, is walked if that gets out in time. An `urgent` area (a charge let go
-- any moment, with no hit time) or one you are in the air over is left by a dash before a walk; so
-- is a walk that beats the hit by under WALK_SLACK, if a dash gets out (not one already walking to
-- a spot still safe).
-- shortcut: air strafing is never planned for itself, only walked when no dash or parry answers
local function plan_once(o, prev, t, tz, urgent)
  local speed, slow, crawl = walk_speed()
  local p = search(o, reach_for(o))
  local hold = pinned()
  walk_info.slow, walk_info.crawl, walk_info.hold = slow, crawl and speed, hold
  local walk = frame.walk and not hold
  local walk_ok, walk_slack = false, nil
  if walk and p.goal then
    walk_ok, walk_slack = select(2, way_out(o, p.path, speed))
  end

  p.t = t
  if walk and not walk_ok then
    walk_ok, walk_slack = walk_to(o, p, p.first, speed)
  end

  if walk and not walk_ok then
    walk_ok, walk_slack = walk_to(o, p, p.near, speed)
  end

  p.walk = p.goal and path_length(p.path) / speed + tuning.react

  local act = activation_spell(o, p, t)
  -- quick dash: the walk gets out too late (or with under WALK_SLACK to spare), so a dash out is
  -- faster than a walk when the walk's slack says so; no walk in the air
  local quick = not act and walk_ok and not walk_on(prev) and not urgent and not airborne() and t
    and (walk_slack or (t - (p.walk - tuning.react))) < WALK_SLACK
    and frame.dash and dash_out(o, t, p.goal)
  if act then
    p.mode, p.spell = "spell", act
    if act.block then
      p.goal, p.path = nil, nil
    else
      p.goal, p.path = act, { { x = o.x, y = o.y, z = o.z }, act }
    end
  elseif quick and not quick.late then
    -- a late dash (a parry up) never over a walk that makes it
    p.mode, p.dash, p.goal, p.path = "dash", quick, quick, { { x = o.x, y = o.y, z = o.z }, quick }
  elseif walk_ok and not urgent and not airborne() then
    p.mode = "walk"
  else
    pick_escape(o, p, t, tz, walk_ok)
  end

  return p
end

-- The ranks the areas come in, lowest first, and the areas you stand in, worst first (of one rank,
-- the sooner hit first: the harder to leave).
local function give_up_order(o)
  local ranks, seen, mine = {}, {}, {}
  for _, zn in ipairs(frame.zones) do
    local r = rank(zn)
    if not seen[r] then
      seen[r] = true
      table.insert(ranks, r)
    end

    if inside(zn, o.x, o.y, o.z) and time_left(zn, o) ~= false then
      table.insert(mine, zn)
    end
  end

  table.sort(ranks)
  table.sort(mine, function(a, b)
    if rank(a) ~= rank(b) then
      return rank(a) > rank(b)
    end

    return (time_left(a, o) or math.huge) < (time_left(b, o) or math.huge)
  end)
  return ranks, mine
end

-- a plan for the areas left once `gave` is given up; true when one gets out of them (or a walk
-- under way out of them is kept on, as in update)
local function plan_without(g, gave, t, tz, urgent)
  local q = plan_once(g.o, g.prev, t, tz, urgent)
  g.on = q.mode == "none" and not walk_info.hold and walk_on(g.prev, g.o)
  if g.on then
    q = g.prev
  end

  if q.mode == "none" then
    return false
  end

  if debugging() and (g.on or plan_log_due(q.mode)) then
    log_given_up(gave, g.tries, g.on, q.mode)
  end

  q.gave, q.t = gave, t
  stamp_plan(q, g.all, t)
  g.p, g.t = q, t
  return true
end

-- Plans for the areas of each rank and over in turn, up to rank `cap`, less those in `g.out`. True
-- once the search is over: a plan found (`g.p`), a walk kept on (`g.on`) or no tries left.
local function try_floors(g, cap)
  for _, floor in ipairs(g.ranks) do
    if floor > cap then
      break
    end

    local gave = {}
    frame.zones = {}
    for _, zn in ipairs(g.all) do
      local list = (rank(zn) < floor or g.out[zn]) and gave or frame.zones
      table.insert(list, zn)
    end

    local hot, t, tz, urgent = threat(g.o)
    if not hot then
      break -- you stand in none of the rest: nothing to leave
    end

    if #gave > 0 then
      if g.tries == GIVE_TRIES then
        return true
      end

      g.tries = g.tries + 1
      if plan_without(g, gave, t, tz, urgent) then
        return true
      end
    end
  end

  return false
end

-- No way out of every area: some are given up and the rest planned for, until something gets out of
-- them (after ezEvade, which ranks spots by the worst level they leave you in). In turn: the least
-- dangerous, a `rank` at a time, everywhere (the way out may run through one); then, the worst you
-- stand in being one nothing gets out of, each of that rank alone, then all of them, and so on
-- down, each time with the least dangerous given up as above. A way out never ends in a worse area
-- than the one it leaves.
-- shortcut: GIVE_TRIES searches at most, each as dear as the first; three or more areas you stand
-- in may run out of tries before the one way out is tried. Raise it if Debug Mode shows it
local function give_up(o, prev)
  local ranks, mine = give_up_order(o)
  local g = { -- the give-up state, for try_floors:
    o = o,
    prev = prev,
    all = frame.zones, -- every area, as frame.zones is narrowed for each try
    ranks = ranks,
    out = {}, -- the areas you stand in given up, from the worst down
    tries = 0,
    on = false, -- whether a walk under way was kept on
  }
  local over, i = try_floors(g, math.huge), 1
  while not over and i <= #mine do
    local r, j = rank(mine[i]), i
    while mine[j + 1] and rank(mine[j + 1]) == r do
      j = j + 1 -- mine[i..j]: one rank
    end

    -- each alone, then all of them
    for k = i, j do
      g.out[mine[k]] = true
      over = over or try_floors(g, r)
      g.out[mine[k]] = nil
    end

    for k = i, j do
      g.out[mine[k]] = true
    end

    if j > i then
      over = over or try_floors(g, r)
    end

    i = j + 1
  end

  frame.zones = g.all
  return g
end

-- A new plan, from `o`, against the areas you stand in (the soonest hitting in `t`, area `tz`);
-- `prev` is the plan it replaces, `hp` your health for the dodge's log.
local function plan_new(o, prev, t, tz, urgent, hp)
  moves(o)
  pick_hazards(o)
  pick_lean(o, prev)
  local p = plan_once(o, prev, t, tz, urgent)
  if p.mode == "none" and not walk_info.hold and walk_on(prev, o) then
    prev.t = t
    stamp_plan(prev, nil, t)
    if debugging() then
      U.log("dodge: walk kept on, a new one reads as too late (%s)", p.why or "")
    end

    return
  end

  if p.mode == "none" then
    local g = give_up(o, prev)
    if g.on then
      return
    end

    if g.p then
      p, t = g.p, g.t
    end
  end

  if debugging() then
    log_spell_change(prev, p)
  end

  -- the dodge from its first plan on, for the "dodge over" line: carried from plan to plan
  p.run = prev and prev.run or { at = S.now, x = o.x, y = o.y, mode = p.mode, t = t, hp = hp, n = 0,
    plan = p.mode == "walk" and p.walk or p.mode == "dash" and p.dash.time or nil }
  stamp_plan(p, nil, t)
  p.run.n = p.run.n + 1
  S.dodge = p
  if debugging() and plan_log_due(p.mode) then
    mark_logged(p.mode)
    log_plan(p, o, t, walk_info)
  end
end

-- Once a frame: the plan while you stand in danger, using the areas drawn last frame.
local function update()
  read_tuning()
  forget_last_map()
  pick_zones()
  -- after pick_zones: wind_up asks dire_now, which reads this frame's areas and your health
  frame.wind = wind_up()
  sync_react() -- Auto Reaction Time moves the sliders before they are read
  forget_cache()
  tuning.react = math.max(MIN_REACT, tuned("sp_react", CFG.DEFAULTS.sp_react)) + frame.wind
  log_counter()
  notify_stale()
  local shield = parry_shield()
  local o = S.me and U.try(S.me, "get_origin")
  if debugging() then
    note_areas(o)
  end
  sample_run(o)
  check_dash(o)
  local tt = soonest_target(o)
  local hp = log_health_loss(o)
  local hot, t, tz, urgent = false, nil, nil, false
  if o then
    hot, t, tz, urgent = threat(o)
  end

  -- Dodge Interval: once a dodge has ended, a new one waits this long
  if not S.dodge and S.now - dodge_ended < tuning.dodge_gap then
    return
  end

  local p = S.dodge
  if p and p.cast_at and spell_running(p, o) then
    return
  end

  -- a spell cast at you comes first, unless an area you stand in hits sooner. With nothing to block
  -- it, an area you stand in is still left
  if tt and not (hot and t and t < tt) then
    local parrying = p and p.targeted and p.parried and S.now < p.parry_until
    if not hot or parrying then
      return plan_block(o, tt)
    end

    local cs, sp, why = block_check(o, tt)
    if cs or sp then
      return plan_block(o, tt, cs, sp, why)
    end
  end

  if p and p.dashed and S.now < p.dash_until then
    return dash_running(p, o, hot, t)
  end

  if not hot then
    return dodge_over(o, hp)
  end

  if debugging() then
    log_stats()
  end

  -- So does a Counterspell parry, whatever plan stands: what hits while it holds is blocked. Only
  -- an area that outlasts it is left the way out of while it holds
  if shield and not (hot and t and t >= shield - S.now - 1e-6) then
    return
  end

  if p and plan_stands(p, t, o) then
    return
  end

  plan_new(o, p, t, tz, urgent, hp)
end

return {
  update = update,
}
