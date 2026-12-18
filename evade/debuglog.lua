-- Debug Mode's lines about the dodge's plans: each plan as it is made (what it does, why, and what
-- weighed in), each loss of health with what got through, how a dash or escape spell went, and how
-- a dodge went against its first plan.

local U = require("utils.all")
local debugging = require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs
local atan = math.atan
local sqrt = math.sqrt
local pi = math.pi

local CELL = require("evade.common").CELL
local REACH = require("evade.common").REACH
local WALK_SPEED = require("evade.common").WALK_SPEED
local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local secs = require("evade.common").secs
local inside = require("evade.zones").inside
local level = require("evade.zones").level
local stat = require("evade.hero").stat
local speed_stat = require("evade.hero").speed_stat
local around = require("evade.hazards").around
local seen = require("evade.hazards").seen
local WEIGHTS = require("evade.hazards").WEIGHTS
local EVEN = require("evade.hazards").EVEN
local weight_diff = require("evade.hazards").weight_diff
local path_length = require("evade.escape").path_length

local BIG_HIT = 30 -- health: a hit this big lists what enemies did before it (a burn ticks 10)

local logged_at = -math.huge -- when a plan was last logged...
local logged_mode = nil -- ...and what it did
local stats_logged = false -- whether your hero's stats were logged yet
local last_hp = nil -- your health last frame, for the "you lost" line
local last_area = nil -- the last cone or lane seen and where it first pointed, for a hit in it

-- whether a plan doing `mode` is due a line: twice a second, or when what it does changes
local function plan_log_due(mode)
  return abs(S.now - logged_at) > 0.5 or mode ~= logged_mode
end

-- notes that a plan doing `mode` was logged now
local function mark_logged(mode)
  logged_at, logged_mode = S.now, mode
end

-- Keeps the last cone or lane seen and where it first pointed, for a hit taken in it. Of several in
-- a frame the one you stand in is kept, and `inn` is when you last stood in it.
local function note_areas(o)
  for _, zn in ipairs(frame.zones) do
    if zn.kind == "cone" or zn.kind == "lane" then
      local yaw = zn.kind == "cone" and zn.yaw or atan(zn.by - zn.y, zn.bx - zn.x)
      local was = last_area and last_area.zn.kind == zn.kind and S.rt - last_area.rt <= 0.3
        and last_area
      local hit = o and inside(zn, o.x, o.y, o.z)
      if hit or not (was and was.rt == S.rt and was.hit) then
        last_area = { zn = zn, rt = S.rt, yaw = yaw, yaw0 = was and was.yaw0 or yaw, hit = hit,
                      inn = hit and S.rt or was and was.inn }
      end
    end
  end
end

-- what enemies did before a big hit, to find a tell for what isn't drawn
local function log_before_hit()
  local parts = {}
  for _, r in ipairs(S.recent or {}) do
    local age = S.now - r.t
    if age >= 0 then
      table.insert(parts, ("%s%s -%.2f s"):format(r.what, r.h and "" or " (no owner)", age))
    end
  end

  if #parts > 0 then
    U.log("  before it, from enemies: %s", table.concat(parts, ", "))
  end
end

-- the angle `a` as degrees from 0, 0 to 180
local function deg(a)
  return math.deg(abs((a + pi) % (2 * pi) - pi))
end

-- a hit taken in a cone or lane you stood in within the last 0.3 s: how deep in it you stood
-- (Safety Margin and all), and whether its caster turned it
local function log_hit_area(o)
  local c = o and last_area and last_area.inn and S.rt - last_area.inn < 0.3 and last_area
  if not c then
    return
  end

  local zn, m = c.zn, CFG.UNITS_PER_M
  local dx, dy = o.x - zn.x, o.y - zn.y
  if zn.kind == "cone" then
    U.log("  %s cone: you %.1f m from its caster (reach %.1f), %.0f deg off its aim (half " ..
      "%.0f); it turned %.0f deg since first seen",
      zn.name or "a", sqrt(dx * dx + dy * dy) / m, zn.r / m, deg(atan(dy, dx) - zn.yaw),
      math.deg(zn.half),
      deg(c.yaw - c.yaw0))
    return
  end

  local ex, ey = zn.bx - zn.x, zn.by - zn.y
  local len = math.max(1, sqrt(ex * ex + ey * ey))
  U.log("  %s lane: you %.1f m off its middle (half-width %.1f, dodged to %.1f), %.1f m along " ..
    "it of %.1f; it turned %.0f deg since first seen",
    zn.name or "a", abs(dx * ey - dy * ex) / len / m, zn.r / m, (zn.r + tuning.margin) / m,
    (dx * ex + dy * ey) / len / m, len / m, deg(c.yaw - c.yaw0))
end

-- Debug Mode: each loss of health, so the log alone says what got through; returns your health
-- (nil with Debug Mode off)
local function log_health_loss(o)
  local hp = debugging() and S.me and tonumber((select(2, pcall(HERO_LIB.get_health, S.me))))
  if hp and last_hp and hp < last_hp - 0.5 then
    U.log("you lost %.0f health, %.0f left", last_hp - hp, hp)
    if last_hp - hp >= BIG_HIT then
      log_before_hit()
    end

    log_hit_area(o)
  end

  last_hp = hp
  return hp
end

-- a dash checked after its tap: whether it went, how fast and which way (from origins, as
-- get_velocity reads in local space), and how far into a parry it was tapped
local function log_dash_check(d, o, okd, dashing)
  local dx, dy = o.x - d.x, o.y - d.y
  local moved, el = sqrt(dx * dx + dy * dy), S.rt - d.rt
  local way = atan(d.to.y - d.y, d.to.x - d.x)
  local off = moved > 1 and deg(atan(dy, dx) - way)
  local m = CFG.UNITS_PER_M
  local walking = speed_stat("EMaxMoveSpeed", WALK_SPEED) / m
  local parry = S.parry and d.t - S.parry.from < S.parry.to - S.parry.from + 0.5
    and (", tapped %.2f s into a parry"):format(d.t - S.parry.from) or ""
  U.log("dodge: dash check after %.2f s: moved %.1f m (%.1f m/s, walking is %.1f), %s off its " ..
    "way, dashing %s%s",
    el, moved / m, moved / el / m, walking, off and ("%.0f deg"):format(off) or "?",
    okd and tostring(dashing) or "?", parry)
end

-- once: your hero's stats as read, raw, for the walk and dash times
local function log_stats()
  if stats_logged then
    return
  end

  stats_logged = true
  local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
  U.log("dodge stats (raw): EMaxMoveSpeed %s, EGroundDashDistanceInMeters %s, " ..
    "EGroundDashDuration %s, "
    .. "EAirDashDistanceInMeters %s, EAirDashDuration %s, EDashSpeedInMeters %s, stamina %s",
    tostring(stat("EMaxMoveSpeed")), tostring(stat("EGroundDashDistanceInMeters")),
    tostring(stat("EGroundDashDuration")), tostring(stat("EAirDashDistanceInMeters")),
    tostring(stat("EAirDashDuration")),
    tostring(stat("EDashSpeedInMeters")), ok and tostring(stamina) or "?")
end

-- how the dodge went against its first plan (`r`): the plan lines alone don't say whether a walk
-- made it. The health is all you lost meanwhile, bullets too
local function log_dodge_over(r, o, hp)
  local n = #frame.zones
  U.log("dodge over after %.2f s, %s, %.1f m from where it began; first plan %s%s, hit due in " ..
    "%s; %d plan(s), the last %s%s",
    S.now - r.at, n > 0 and ("%d area(s) still up, none on you"):format(n) or "its areas gone",
    sqrt((o.x - r.x) ^ 2 + (o.y - r.y) ^ 2) / CFG.UNITS_PER_M, r.mode,
    r.plan and " out in " .. secs(r.plan) or "", secs(r.t), r.n, S.dodge.mode,
    hp and r.hp and (", %.0f health lost"):format(math.max(0, r.hp - hp)) or "")
end

-- Debug Mode: the weights at work, written only when they took a dodge somewhere other than `other`
-- (a walk's nearest way out, the dash out soonest, an escape spell's spot with every weight at 0):
-- what each weight put in for the spot taken over that one, and the sliders as set
local function log_weights(took, other, what)
  local m, says, sliders = CFG.UNITS_PER_M, {}, {}
  local sum, a, b = weight_diff(took, other)
  for _, k in ipairs(WEIGHTS) do
    table.insert(says, ("%s %+.1f"):format(k, ((b[k] or 0) - (a[k] or 0)) / m))
    table.insert(sliders, ("%s %.2f"):format(k,
      around.weight[k] / 2 / (k == "retreat" and around.home_scale or 1)))
  end

  -- a dash the weights score even with the soonest is the one ending nearest the walk's way out
  U.log("dodge weights: took %s, the two %.1f m apart. In its favour, m: %s%s. Sliders: %s; " ..
    "retreat counted x%.1f",
    what, sqrt((took.x - other.x) ^ 2 + (took.y - other.y) ^ 2) / m, table.concat(says, ", "),
    abs(sum) < EVEN and " (even: taken as the one nearest the walk's way out)" or "",
    table.concat(sliders, ", "), around.home_scale)
end

-- a plan against a spell cast at you
local function log_block(mode, cs, sp, why, t)
  if not plan_log_due(mode) then
    return
  end

  mark_logged(mode)
  local what = cs and "counterspell" or sp and (sp.name .. ", timed to the hit")
    or ("no escape (" .. why .. ")")
  local wind = frame.wind > 0 and (", %.2f s counted to let go of your wind-up"):format(frame.wind)
    or ""
  U.log("dodge: %s, cast at you, hits in %s", what, secs(t) .. wind)
end

-- a plan found once some areas were given up, with their danger levels
local function log_given_up(gave, tries, on, mode)
  if not (on or plan_log_due(mode)) then
    return
  end

  local lv = {}
  for i, zn in ipairs(gave) do
    lv[i] = level(zn) .. (zn.cc and " (stuns)" or "")
  end

  U.log("dodge: no way out of every area, %d given up (danger %s), try %d: %s", #gave,
    table.concat(lv, ", "), tries, on and "walk kept on, a new one reads as too late" or mode)
end

-- An escape spell planned and not yet pressed whose plan changes under it, as its aim starts again
-- each time (a press comes 0.00-0.04 s after the plan).
local function log_spell_change(prev, p)
  if not (prev and prev.mode == "spell" and not prev.cast_at and not prev.spell.block) then
    return
  end

  local sp = p.mode == "spell" and not p.spell.block and p.spell
  local moved = sp and sqrt((sp.x - prev.spell.x) ^ 2 + (sp.y - prev.spell.y) ^ 2) / CFG.UNITS_PER_M
  p.since, p.changes = prev.since or prev.at, (prev.changes or 0) + 1
  U.log("dodge: %s planned %.2f s ago and not pressed yet: %s (change %d)", prev.spell.name,
    S.now - p.since,
    sp and ("its spot moved %.1f m"):format(moved)
    or ("now " .. p.mode), p.changes)
end

-- the walk's part of a plan line: how long walking takes, and what slows or holds you (`w`)
local function walk_part(p, w)
  local walk = p.walk and ("walking takes " .. secs(p.walk)) or ("no walkable safe spot within "
    .. REACH .. " cells")
  if frame.wind > 0 then
    walk = walk .. (", each way out counting %.2f s to let go of your wind-up"):format(frame.wind)
  end

  local st = EModifierState
  if w.slow > 0 then
    walk = walk .. (" (slowed %.0f%%)"):format(w.slow * 100)
  elseif st and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_SLOWED) == true then
    walk = walk .. " (slowed, amount unread)"
  end

  if w.crawl then
    walk = walk .. (" (your cast holds you to %.1f m/s)"):format(w.crawl / CFG.UNITS_PER_M)
  end

  if w.hold then
    walk = walk .. ", you are " .. w.hold
  end

  return walk
end

-- the turrets and enemy heroes near enough to weigh in, and whether the move ends clear of them; or
-- for Aggressive Dodge how near the hero aimed at it ends
local function hazards_part(p, o)
  local near = {}
  for _, hz in ipairs(around.hazards) do
    local d = sqrt((hz.x - o.x) ^ 2 + (hz.y - o.y) ^ 2)
    if d < hz.r + REACH * CELL then
      table.insert(near, ("%s %.1f m off (range %.0f)"):format(hz.kind, d / CFG.UNITS_PER_M,
        hz.r / CFG.UNITS_PER_M))
    end
  end

  local part = #near == 0 and "" or ("; %s, ends %s"):format(table.concat(near, ", "),
    p.goal and (p.goal.haz or 0) > 0 and "in one (nowhere clear of them)" or "clear of them")
  local toward = around.toward
  -- where you land: the dash's or escape spell's spot, else the walk's
  local at = p.mode == "dash" and p.dash or p.mode == "spell" and p.spell.x and p.spell or p.goal
  if toward and at then
    part = ("; aggressive: ends %.1f m from the hero aimed at, %.1f m now"):format(
      sqrt((at.x - toward.x) ^ 2 + (at.y - toward.y) ^ 2) / CFG.UNITS_PER_M,
      sqrt((o.x - toward.x) ^ 2 + (o.y - toward.y) ^ 2) / CFG.UNITS_PER_M)
  end

  return part
end

-- the distance from `c` to the nearest friend, m
local function nearest_friend(c)
  local d = math.huge
  for _, f in ipairs(around.friends) do
    d = math.min(d, sqrt((c.x - f.x) ^ 2 + (c.y - f.y) ^ 2))
  end

  return d / CFG.UNITS_PER_M
end

-- what spot_score weighed, each as the move ends against where you stand
local function weights_part(p, o)
  if not p.goal then
    return ""
  end

  local part, home, lean, eyes = "", around.home, around.lean, around.eyes
  if home then
    part = part .. ("; retreat: ends %.1f m back toward your base, counted x%.1f"):format(
      ((p.goal.x - o.x) * home.x + (p.goal.y - o.y) * home.y) / CFG.UNITS_PER_M, around.home_scale)
  end

  if #around.friends > 0 then
    part = part .. ("; team: ends %.1f m from the nearest ally hero or walker, %.1f m now"):format(
      nearest_friend(p.goal), nearest_friend(o))
  end

  if #eyes > 0 then
    part = part
      .. ("; cover: of %d enemy hero%s looking, %d see where it ends, %d see you now"):format(
      #eyes, #eyes > 1 and "es" or "", seen(p.goal), seen(o))
  end

  if lean then
    part = part .. ("; momentum: ends %.1f m on the way you were going"):format(
      ((p.goal.x - o.x) * lean.x + (p.goal.y - o.y) * lean.y) / CFG.UNITS_PER_M)
  end

  return part
end

-- what the plan answers: the spells cast at you and those whose areas you stand in
local function against_part(o)
  local vs, had = {}, {}
  for _, list in ipairs({ frame.targets, frame.zones }) do
    for _, zn in ipairs(list) do
      if zn.name and not had[zn.name] and (list == frame.targets or inside(zn, o.x, o.y, o.z)) then
        had[zn.name] = true
        table.insert(vs, zn.name)
      end
    end
  end

  return #vs > 0 and "; against " .. table.concat(vs, ", ") or ""
end

-- A plan as it is made: what it does and when the hit is due, the walk's part (`w`: what slows or
-- holds you), what weighed in, and what it answers.
local function log_plan(p, o, t, w)
  if not plan_log_due(p.mode) then
    return
  end

  mark_logged(p.mode)
  local walk = walk_part(p, w)
  local vs = against_part(o)
  local round = hazards_part(p, o) .. weights_part(p, o)
  -- a walk's length against the straight line to its end: how far round walls and areas it goes
  if p.mode == "walk" and p.goal then
    local line = sqrt((p.goal.x - o.x) ^ 2 + (p.goal.y - o.y) ^ 2) / CFG.UNITS_PER_M
    round = round .. ("; %.1f m straight"):format(line)
  end

  round = round .. vs

  if p.mode == "walk" then
    U.log("dodge: walk %.1f m, %s, hits in %s%s", path_length(p.path) / CFG.UNITS_PER_M, walk,
      secs(t), round)
    if p.first and p.goal ~= p.first and p.goal.score then
      log_weights(p.goal, p.first, ("a way out costing %.1f m more than the nearest one"):format(
        (p.goal.g - p.first.g) * CELL / CFG.UNITS_PER_M))
    end
  elseif p.mode == "dash" then
    U.log("dodge: %s %.1f m, out in %s, hits in %s (%s)%s%s", p.dash.air and "air dash" or "dash",
      sqrt((p.dash.x - o.x) ^ 2 + (p.dash.y - o.y) ^ 2)
      / CFG.UNITS_PER_M, secs(p.dash.time), secs(t), walk,
      p.dash.late and ", late, but staying is sure to be caught as the parry ends" or "", round)
    if p.dash.over then
      log_weights(p.dash, p.dash.over, ("a dash out in %s over the soonest one out, in %s"):format(
        secs(p.dash.time), secs(p.dash.over.time)))
    end
  elseif p.mode == "spell" and p.spell.block then
    U.log("dodge: %s, timed to the hit, hits in %s (%s, %s)%s", p.spell.name, secs(t), walk, p.why,
      vs)
  elseif p.mode == "spell" then
    U.log("dodge: %s to a spot %.1f m off, flies in %s, hits in %s (%s, %s)%s", p.spell.name,
      sqrt((p.spell.x - o.x) ^ 2 + (p.spell.y - o.y) ^ 2) / CFG.UNITS_PER_M, secs(p.spell.cast),
      secs(t), walk, p.why, round)
    if p.spell.over then
      log_weights(p.spell, p.spell.over,
        p.spell.name .. " to a spot other than the one it takes with every weight at 0")
    end
  elseif p.mode == "counterspell" then
    U.log("dodge: counterspell, parry %s before the hit%s, hits in %s (%s, %s)%s",
      secs(p.lead or tuning.counter_lead),
      p.path and ", walking away until then" or "", secs(t), walk, p.why, vs)
  else
    U.log("dodge: no escape, hits in %s: %s, %s%s", secs(t), walk, p.why, vs)
  end
end

return {
  note_areas = note_areas,
  log_health_loss = log_health_loss,
  log_dash_check = log_dash_check,
  log_stats = log_stats,
  log_dodge_over = log_dodge_over,
  log_block = log_block,
  log_given_up = log_given_up,
  log_spell_change = log_spell_change,
  log_plan = log_plan,
}
