-- The Spell Simulator (Debug tab): fake copies of real spells fired at you on a timer, for the
-- dodge to answer. A fake spell is only a danger area, handed to Evade as a drawn spell's is
-- (draw/common's zone), and a drawing. When it goes off it is judged a hit or a dodge by where you
-- stand, logged, and scored (simulator/score.lua). The log is the record, a line a spell and a
-- summary of the run when the switch goes off; on screen, the fake spells and a small scoreboard.

local U = require("utils.all")
local SPELLS = require("spells.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local abs = math.abs
local atan = math.atan
local cos = math.cos
local sin = math.sin
local sqrt = math.sqrt
local pi = math.pi

local state = require("draw.common").state
local zone = require("draw.common").zone
local project = require("draw.shapes").project
local rgba = require("draw.shapes").rgba
local quad = require("draw.shapes").quad
local arc_pts = require("draw.shapes").arc_pts
local stroke = require("draw.shapes").stroke
local world_ring = require("draw.shapes").world_ring
local ground_fan = require("draw.shapes").ground_fan
local tuned = require("evade.common").tuned
local ticked = require("evade.common").ticked
local tuning = require("evade.common").tuning
local CELL = require("evade.common").CELL
local WALK_SPEED = require("evade.common").WALK_SPEED
local level = require("evade.zones").level
local walk_speed = require("evade.hero").walk_speed
local spot_score = require("evade.hazards").spot_score
local score = require("simulator.score")

local M = CFG.UNITS_PER_M
local PAD = CFG.HERO_R -- units: an area's edge this close to your middle touches your body
-- units from you a lane starts, less for a spell of shorter range: the fastest shot (89 m/s) is
-- 0.2 s off, just over the default Reaction Time, the slowest (18 m/s) over a second
local DIST = 20 * M
-- units off you a spell is aimed at most: some dead on, some a near miss, as an enemy's aim. A
-- lane 0.75 m a side aimed that far off still clips you one time in two
local SCATTER = 1.5 * M
local PAST = 10 * M -- units a lane runs on past where it is aimed
local LANE_TOP = 40 -- units a lane's box reaches over its path at most (draw/line's BOX_HALF_HEIGHT)
local LANE_STEPS = 12 -- pieces a lane's edges are drawn in, so they still draw with one end off screen
local CONE_STAND = 0.6 -- a cone's caster stands this share of its reach from where it is aimed
-- A circle wider than BIG is centred off you, so you stand BIG_IN inside its edge. On you, no dash
-- or escape spell reaches its edge (Air Drop's and Rule, Ratannia!'s 20 m): every one hit, and the
-- dodge gave up the wave's other spells to it (2026-12-04, 13 of 13 in three runs)
local BIG = 12 * M
local BIG_IN = 6 * M
local COLOR = Color(255, 255, 255) -- every fake spell: white
local KIND = { line = "lane", aura = "circle", arc = "circle", cone = "cone" } -- a `motion` as an area's kind
local GUARD_ITEM = { lane = "Lines", circle = "Circles", cone = "Cones" } -- Block Entering's item per kind
local DANGEROUS = 4 -- the danger level Dodge Only Dangerous keeps (evade/zones' DANGEROUS)
local WEIGHTS = { "retreat", "team", "cover", "momentum" } -- the Evade Weights, as spot_score names them
local EVEN = 0.05 * M -- units the weights must favour a spot by to have picked it (hazards' "even")

-- The spells a fake copy can be made of: a line with a speed and a range, a ring or a cone. One
-- cast at a hero has no area to fire, and a wall none that goes off
local REAL = {}
for _, s in ipairs(SPELLS) do
  if KIND[s.motion] and (s.motion ~= "line" or s.speed and s.range) then
    REAL[#REAL + 1] = s
  end
end

local live = {} -- the fake spells up now
local fired_at = -math.huge -- the S.now the last wave was fired
-- whether the switch was on the last frame update ran. Dead or with the script off no frame runs
-- it, so dying mid-run doesn't end the run
local running = false
local planned_at = -math.huge -- the S.now the dodge last had a plan that sent something: Dodge Interval counts from it
local weighed = {} -- the last plan looked at by `weights_of`, and what it gave: { plan, other, apart, pull, late }

-- a slider's value in the Spell Simulator card, its default when it doesn't read
local function num(k)
  return tuned(k, CFG.DEFAULTS[k])
end

-- whether switch `k` of the menu is on; off when it doesn't read
local function switched(k)
  local ok, v = pcall(function() return ui[k]:Get() end)
  return ok and v == true
end

-- whether the simulator's switch is on
local function on()
  return switched("sp_sim")
end

-- drops the fake spells up now, unjudged: the switch off, the script off, or you dead
local function stop()
  if #live > 0 then
    live = {}
  end
end

-- the side world angle `a` from you is on, with you looking along `yaw`: 1 your front, then
-- clockwise (score's SECTORS). A yaw turns left as it grows
local function sector(a, yaw)
  return math.floor(((yaw - a + pi / 8) % (2 * pi)) / (pi / 4)) + 1
end

-- A new fake spell at you, standing at `o` and looking along `yaw`: a copy of a spell of REAL
-- picked at random, from a side picked at random.
--   kind, spell (its entry), born (S.now), sector, z, r; warn, the seconds it gives you from
--   showing to hitting; ox, oy, where you stood; stamina, yours then (nil when it doesn't read)
--   lane:   x, y to bx, by, `len` long; speed (units/s); rt0, the S.rt it showed, and `delay`,
--           the seconds its shot waits before it leaves
--   circle: x, y; at, the S.now it goes off
--   cone:   x, y its caster's spot, yaw its aim, half its half angle; at
-- Its sizes are its entry's, read as the drawers do without an ability to ask
local function spawn(o, yaw)
  local real = REAL[math.random(#REAL)]
  local kind = KIND[real.motion]
  -- where it is aimed: up to SCATTER off you (a big circle further), a circle toward the side it
  -- is said to come from
  local a = math.random() * 2 * pi
  local off = math.random() * SCATTER
  local radius = kind == "circle"
    and (real.radius or real.motion == "aura" and CFG.AURA_RADIUS or CFG.RADIUS) * M
  if radius and radius > BIG then
    off = radius - BIG_IN
  end

  local oa = kind == "circle" and a or math.random() * 2 * pi
  local ax, ay = o.x + cos(oa) * off, o.y + sin(oa) * off
  local warn = num("sp_sim_warn")
  local sp = {
    kind = kind,
    spell = real,
    born = S.now,
    z = o.z,
    sector = (kind ~= "circle" or off > M) and sector(a, yaw) or 0,
  }

  if kind == "lane" then
    local range = real.range * M
    local d = math.max(0, math.min(DIST, range - M)) -- so it reaches you
    sp.len = math.max(1, math.min(range, d + PAST))
    sp.x, sp.y = ax + cos(a) * d, ay + sin(a) * d
    sp.bx, sp.by = sp.x - cos(a) * sp.len, sp.y - sin(a) * sp.len
    sp.r = (real.width or CFG.LANE_WIDTH) * M
    sp.speed = real.speed
    sp.rt0, sp.delay = S.rt, real.release or 0
    sp.warn = sp.delay + math.max(0, d - sp.r) / sp.speed
  elseif kind == "circle" then
    sp.x, sp.y = ax, ay
    sp.r = radius
    sp.at = S.now + (real.release or warn)
  else
    sp.r = (real.range or CFG.CONE_RANGE) * M
    sp.half = math.rad((real.angle or CFG.CONE_ANGLE) / 2)
    sp.x, sp.y = ax + cos(a) * sp.r * CONE_STAND, ay + sin(a) * sp.r * CONE_STAND
    sp.yaw = a + pi -- back at where it is aimed
    sp.at = S.now + (real.cone_time or warn)
  end

  sp.warn = sp.warn or sp.at - S.now
  sp.ox, sp.oy = o.x, o.y
  local ok, stamina = pcall(HERO_LIB.get_stamina, S.me)
  sp.stamina = ok and tonumber(stamina) or nil

  live[#live + 1] = sp
end

-- units lane `sp`'s shot is along it now
local function travelled(sp)
  return math.min(sp.len, math.max(0, S.rt - sp.rt0 - sp.delay) * sp.speed)
end

-- units (x, y) is outside area `sp`: under 0 inside it. A lane: off its sides, wherever along it
local function gap(sp, x, y)
  local dx, dy = x - sp.x, y - sp.y
  if sp.kind == "lane" then
    return abs(dx * (sp.by - sp.y) - dy * (sp.bx - sp.x)) / sp.len - sp.r
  end

  local d = sqrt(dx * dx + dy * dy)
  if sp.kind == "cone" then
    local turn = abs((atan(dy, dx) - sp.yaw + pi) % (2 * pi) - pi) - sp.half
    if turn > 0 then -- beside the fan: off its nearer edge
      return math.max(d - sp.r, d * sin(math.min(turn, pi / 2)))
    end
  end

  return d - sp.r
end

-- Fake spell `sp` against you at `o`, exact (no Safety Margin): nil while it is still to go off;
-- "hit" with its edge inside your body, and the units it reaches into it; else "dodged" and the
-- units it missed your body by (nil for a lane that never got to you). A ring or cone is judged as it goes off. A lane's shot is judged
-- over what it flew this frame, so a fast one can't skip over you.
-- shortcut: judged flat, a jump over a lane is a hit, and a wall stops no fake spell; give `o` a
-- height check and the lane a trace if those are to be tested
local function judge(sp, o)
  local g = gap(sp, o.x, o.y)
  if sp.kind ~= "lane" then
    if S.now < sp.at then
      return nil
    end

    if g < PAD then
      return "hit", PAD - g
    end

    return "dodged", g - PAD
  end

  if S.rt - sp.rt0 < sp.delay then
    return nil
  end

  local s, was, reach = travelled(sp), sp.s or 0, sp.r + PAD
  sp.s = s
  local me = ((o.x - sp.x) * (sp.bx - sp.x) + (o.y - sp.y) * (sp.by - sp.y)) / sp.len -- you, along it
  if g < PAD and me >= was - reach and me <= s + reach then
    return "hit", PAD - g
  end

  if s - reach > me or s >= sp.len then
    -- stepped in behind its shot, or past either end: no near thing to measure
    return "dodged", g >= PAD and me > 0 and me < sp.len and g - PAD or nil
  end

  return nil
end

-- whether plan `p` gave fake spell `sp`'s area up: one of its `gave`, areas as drawn the frame it
-- was made, of `sp`'s shape and starting where it does
local function gave_up(p, sp)
  for _, g in ipairs(p.gave or {}) do
    if g.kind == sp.kind and abs(g.x - sp.x) < M and abs(g.y - sp.y) < M then
      return true
    end
  end

  return false
end

-- Where plan `p` went against the shortest way out, the spot it would take with every Evade Weight
-- at 0: a walk's nearest way out (`first`), the dash out soonest and an escape spell's plain spot
-- (each its `over`, kept by the dodge only when it took another). Returns nil for a plan with no
-- spot to choose (nothing sent, a parry, a block where you stand); false when it took the shortest,
-- or another the weights didn't favour (a tie taken as the one nearest the walk's way out, a dash
-- with too little to spare for them to pick); else true, the units between the two spots, the
-- weight that counted most for the one taken, and the seconds later it has you out than the
-- shortest would: a dash by the two dashes' times out, a walk by its longer path at your speed, an
-- escape spell none (the flight takes as long to either spot).
-- Looked at once a plan, as a wave's spells all note it and Cover traces to each enemy hero.
local function weights_of(p)
  if weighed.plan == p then
    return weighed.other, weighed.apart, weighed.pull, weighed.late
  end

  local took, other
  if p.mode == "walk" and p.goal then
    took, other = p.goal, p.goal.score and p.first -- no score: the least bad spot, not one the weights picked
  elseif p.mode == "dash" and p.dash then
    took, other = p.dash, p.dash.over
  elseif p.mode == "spell" and p.spell and not p.spell.block then
    took, other = p.spell, p.spell.over
  end

  weighed = { plan = p }
  if not took then
    return nil
  end

  if not other or other == took then
    weighed.other = false
    return false
  end

  -- what each weight put in for the spot taken over the shortest: the most is what pulled it there
  local a, b, most, sum, pull = {}, {}, 0, 0, nil
  if pcall(spot_score, other, nil, b) and pcall(spot_score, took, nil, a) then
    for _, k in ipairs(WEIGHTS) do
      local gain = (b[k] or 0) - (a[k] or 0)
      sum = sum + gain
      if gain > most then
        pull, most = k, gain
      end
    end
  end

  if sum <= EVEN then
    weighed.other = false
    return false
  end

  local late = 0
  if p.mode == "dash" then
    late = (took.time or 0) - (other.time or 0)
  elseif p.mode == "walk" then
    local ok, v = pcall(walk_speed)
    -- `g`: a cell's path length from you, in cells
    late = ((took.g or 0) - (other.g or 0)) * CELL / (ok and tonumber(v) or WALK_SPEED * M)
  end

  weighed.other, weighed.pull, weighed.late = true, pull, late
  weighed.apart = sqrt((took.x - other.x) ^ 2 + (took.y - other.y) ^ 2)
  return true, weighed.apart, pull, late
end

-- Notes the dodge's answer while `sp` is up, with you at `o`, a plan at a time as each is made
-- since it showed: `modes`, every plan's mode in turn; `mode`, the last that sent something, what
-- it is scored under ("none" when none did); that plan's walk in seconds with your reaction time,
-- how far off its safe spot was as it was made, the hit it counted on, and where the Evade Weights
-- took it against the shortest way out (`weighted`, `apart`, `pull`, `late`); `why`, the last reasons
-- no escape worked; `gave`, whether a plan gave its area up for the others; `react`, how long the
-- first plan took. And what tells why there was none: a plan from before it showed that was kept
-- (`older`), and a frame you stood in it with no plan inside Dodge Interval (`paused`).
-- shortcut: the plan answers the wave, not one spell: all of a wave's spells note the same plans
local function note_plan(sp, o, within)
  local p = S.dodge
  if p and p.at and p.at >= sp.born then
    if p.at == sp.plan_at then
      return
    end

    sp.plan_at = p.at
    sp.react = sp.react or p.at - sp.born
    sp.modes = sp.modes or {}
    if sp.modes[#sp.modes] ~= p.mode then
      sp.modes[#sp.modes + 1] = p.mode
    end

    if p.why and p.why ~= "" then
      sp.why = p.why
    end

    sp.gave = sp.gave or gave_up(p, sp)
    if p.mode ~= "none" or not sp.mode or sp.mode == "none" then
      sp.mode, sp.walk, sp.hit_in = p.mode, p.walk, p.t
      sp.goal_d = p.goal and sqrt((p.goal.x - o.x) ^ 2 + (p.goal.y - o.y) ^ 2) or nil
      sp.weighted, sp.apart, sp.pull, sp.late = weights_of(p)
    end
  elseif p then
    sp.older = p.mode
  elseif within and abs(S.now - planned_at) < tuning.dodge_gap then
    sp.paused = true
  end
end

-- Why the dodge made no plan against `sp`, read from outside it, so a likely reason, not its own:
-- a hit with no plan is one the dodge never counted you in, or one it had no frame to answer.
local function no_plan_why(sp)
  if sp.older then
    return "a plan from before it showed was kept (" .. sp.older .. ")"
  end

  local ok, only = pcall(function() return ui.sp_danger_only:IsDown() end)
  if ok and only == true and sp.zone and level(sp.zone) < DANGEROUS then
    return "Dodge Only Dangerous was held"
  end

  if sp.within == false and not ticked("sp_guard", GUARD_ITEM[sp.kind]) then
    return "you moved into it, and Block Entering doesn't guard " .. GUARD_ITEM[sp.kind]
  end

  if sp.paused then
    return "inside Dodge Interval after the last dodge"
  end

  if (sp.frames or 0) < 2 then
    return "it hit within a frame of showing"
  end

  return "unknown"
end

-- the dodge's answer to `sp` as text: its plans' modes in turn, what the one it is scored under
-- planned, and whether its area was given up; or why there was likely no plan
local function answer_text(sp)
  if not sp.mode then
    return "no plan (likely: " .. no_plan_why(sp) .. ")"
  end

  local parts = {}
  if sp.walk then
    parts[#parts + 1] = U.fmt("%.2f s walk", sp.walk)
  end

  if sp.goal_d then
    parts[#parts + 1] = U.fmt("safe spot %.2f m off", sp.goal_d / M)
  end

  if sp.hit_in then
    parts[#parts + 1] = U.fmt("hit due in %.2f s", sp.hit_in)
  end

  if sp.weighted then
    parts[#parts + 1] = U.fmt("weights took a spot %.2f m off the shortest way out%s, out %.2f s later",
      sp.apart / M, sp.pull and " for " .. sp.pull or "", sp.late)
  elseif sp.weighted == false then
    parts[#parts + 1] = "the shortest way out"
  end

  local out = sp.mode .. (#parts > 0 and " (" .. table.concat(parts, ", ") .. ")" or "")
  if #sp.modes > 1 then
    out = out .. ", plans: " .. table.concat(sp.modes, " > ")
  end

  return out .. (sp.gave and ", given up for the others" or "")
end

-- Whether what the dodge has up takes a hit now: a Counterspell parry, or an escape spell it
-- pressed that blocks where you stand (Shadow Transformation, Ethereal Shift, Riposte), from its
-- cast time to the end of its `dur`, as the dodge itself counts that window. Not one that only holds
-- crowd control off (`cc`, Unstoppable): its damage lands.
-- shortcut: only what the dodge pressed is seen; one you press yourself reads as a hit. Read its
-- modifier on you instead if that is to count
local function blocking()
  if S.parry and S.now >= S.parry.from and S.now < S.parry.to then
    return true
  end

  local p = S.dodge
  local esc = p and p.cast_at and p.spell
  if not (esc and esc.block and not esc.cc) then
    return false
  end

  local el = abs(S.now - p.cast_at) -- abs: curtime restarts on each map
  return el >= esc.cast and el < esc.cast + esc.dur
end

-- Scores judged spell `sp`, with you at `o` (`clear`: judge's units, into your body for a hit,
-- past it for a dodge) and logs it, hit or dodged: these lines are the data the dodge is tuned from.
local function finish(sp, result, clear, o)
  local dodged = result == "dodged"
  if result == "hit" and blocking() then
    result = "blocked"
  end

  local mode = sp.mode or "no plan"
  local why = not dodged and sp.why or nil
  score.record({ name = sp.spell.name, result = result, sector = sp.sector, mode = mode,
    warn = sp.warn, gave = sp.gave, weighted = sp.weighted, apart = sp.apart, pull = sp.pull,
    late = sp.late,
    gap = dodged and clear or nil,
    depth = not dodged and clear or nil, react = sp.react, why = why })

  local room = "never reached you"
  if clear then
    room = U.fmt(dodged and "missed by %.2f m" or "%.2f m into you", clear / M)
  end

  U.log("sim: %s %s; %s from %s, danger %d, %.2f s warning; in it as it showed: %s, moved %.2f m, "
    .. "stamina %s; answer %s, first plan %s; %s%s", sp.spell.name, result,
    sp.kind, score.side_name(sp.sector), sp.spell.danger or 1, sp.warn,
    sp.within and "yes" or "no", sqrt((o.x - sp.ox) ^ 2 + (o.y - sp.oy) ^ 2) / M,
    sp.stamina and U.fmt("%.1f", sp.stamina) or "?", answer_text(sp),
    sp.react and U.fmt("after %.2f s", sp.react) or "none", room,
    why and "; why: " .. why or "")
end

-- A run's first line: the simulator's sliders and the dodge's settings it ran with, so two runs can
-- be told apart.
local function log_run()
  local function on_off(k)
    local ok, v = pcall(function() return ui[k]:Get() end)
    return ok and v == true and "on" or "off"
  end

  local guarded = {}
  for _, item in ipairs({ "Lines", "Circles", "Cones", "Walls" }) do
    if ticked("sp_guard", item) then
      guarded[#guarded + 1] = item
    end
  end

  local ok, speed = pcall(walk_speed)
  U.log("sim run: Interval %.1f s, %d a wave, Warning Time %.1f s; Reaction Time %.2f s, "
    .. "Safety Margin %.2f m, Hit Buffer %.2f s, Dodge Interval %.2f s, Path Refresh %.2f s, "
    .. "Ping Compensation %s; Escape Mode %s, Activation Time %.2f s; Block Entering %s; weights: "
    .. "momentum %.2f, retreat %.2f, team %.2f, cover %.2f; your speed %s",
    num("sp_sim_rate"), num("sp_sim_burst"), num("sp_sim_warn"), num("sp_react"), num("sp_margin"),
    num("sp_parry_lead"), num("sp_dodge_gap"), num("sp_replan"), on_off("sp_react_auto"),
    num("sp_escape_mode") == 1 and "Activation Time" or "Undodgeable", num("sp_escape_time"),
    #guarded > 0 and table.concat(guarded, ", ") or "nothing", num("sp_momentum"),
    num("sp_retreat"), num("sp_team"), num("sp_cover"),
    ok and tonumber(speed) and U.fmt("%.1f m/s", speed / M) or "?")
end

-- Once a frame, before the dodge plans: a new run as the switch comes on, its settings logged, and
-- its summary logged as it goes off; between, judges the fake spells up, then fires the next wave
-- when Interval is up.
local function update()
  if not on() then
    if running then
      running = false
      score.summary()
    end

    return stop()
  end

  if not running then
    running = true
    score.reset()
    log_run()
  end

  local o = U.try(S.me, "get_origin")
  if not o then
    return
  end

  if S.dodge and S.dodge.mode ~= "none" then
    planned_at = S.now
  end

  -- `within`: whether you stood in it, as the dodge counts that (by the Safety Margin), the first
  -- frame it was up
  for _, sp in ipairs(live) do
    sp.frames = (sp.frames or 0) + 1
    if sp.within == nil then
      sp.within = gap(sp, o.x, o.y) < tuning.margin
    end
  end

  for i = #live, 1, -1 do
    local sp = live[i]
    note_plan(sp, o, gap(sp, o.x, o.y) < tuning.margin)
    local result, clear = judge(sp, o)
    if result then
      finish(sp, result, clear, o)
    end

    -- born after now: curtime restarted on a new map, dropped unjudged
    if result or S.now < sp.born then
      table.remove(live, i)
    end
  end

  -- abs: curtime restarts on each map
  if abs(S.now - fired_at) < num("sp_sim_rate") then
    return
  end

  fired_at = S.now
  local f = U.aim_dir(S.me)
  local yaw = f and atan(f.y, f.x) or 0
  for _ = 1, num("sp_sim_burst") do
    spawn(o, yaw)
  end
end

-- fake spell `sp` as the danger area Evade plans on, shaped as the drawers' own (draw/line,
-- draw/marker, draw/cone)
local function area(sp)
  local z = { kind = sp.kind, x = sp.x, y = sp.y, z = sp.z, r = sp.r }
  if sp.kind ~= "lane" then
    z.at, z.yaw, z.half = sp.at, sp.yaw, sp.half
    return z
  end

  local u = travelled(sp) / sp.len
  local wait = sp.delay - (S.rt - sp.rt0)
  z.bx, z.by, z.bz = sp.bx, sp.by, sp.z
  z.top = math.min(sp.r, LANE_TOP)
  z.px, z.py = sp.x + (sp.bx - sp.x) * u, sp.y + (sp.by - sp.y) * u
  z.speed = sp.speed
  z.delay = wait > 0 and wait or nil
  return z
end

-- a lane on the ground: its two edges, filled between, and a ring where its shot is (`z`'s px, py)
local function draw_lane(sp, z)
  local nx, ny = -(sp.by - sp.y) / sp.len * sp.r, (sp.bx - sp.x) / sp.len * sp.r
  local left, right = {}, {}
  for i = 0, LANE_STEPS do
    local x = sp.x + (sp.bx - sp.x) * i / LANE_STEPS
    local y = sp.y + (sp.by - sp.y) * i / LANE_STEPS
    left[i + 1] = project(Vector(x + nx, y + ny, sp.z + 4)) or false
    right[i + 1] = project(Vector(x - nx, y - ny, sp.z + 4)) or false
  end

  for i = 2, #left do
    quad(left[i - 1], left[i], right[i], right[i - 1], rgba(COLOR, 28))
  end

  stroke(left, rgba(COLOR, 230), 2)
  stroke(right, rgba(COLOR, 230), 2)
  world_ring(Vector(z.px, z.py, sp.z + 4), sp.r, rgba(COLOR, 255), 2, 16)
end

-- A fake spell, drawn whatever the Visuals switches say: you can't test against what you can't
-- see. A ring or cone fills from its middle as its time runs out.
local function draw_spell(sp, z)
  if sp.kind == "lane" then
    return draw_lane(sp, z)
  end

  local c = Vector(sp.x, sp.y, sp.z + 4) -- just above the floor, so it doesn't flicker into it
  local done = math.max(0, math.min(1, (S.now - sp.born) / math.max(0.01, sp.at - sp.born)))
  if sp.kind == "circle" then
    ground_fan(c, sp.r, 0, 2 * pi, 32, COLOR, 28)
    world_ring(c, sp.r * done, rgba(COLOR, 180), 1.5, 24)
    return
  end

  local a0, a1 = sp.yaw - sp.half, sp.yaw + sp.half
  ground_fan(c, sp.r, a0, a1, 16, COLOR, 28)
  stroke(arc_pts(c, sp.r * done, a0, a1, 12), rgba(COLOR, 180), 1.5)
end

-- Once a draw pass, after the real spells: each fake spell's area handed to Evade and drawn, then
-- the scoreboard. Off, no spell is up (update's stop), and the scoreboard still shows the last run.
local function draw()
  for _, sp in ipairs(live) do
    -- its danger and its ticks in the Spells tab: answered as the real spell is, by a walk, a
    -- dash, an item or an escape spell
    state.drawing = sp.spell
    local z = area(sp)
    zone(z)
    sp.zone = z -- its danger and ticks as Evade got them, for why no plan was made
    draw_spell(sp, z)
  end

  state.drawing = nil
  if switched("sp_sim_board") then
    score.draw(on())
  end
end

return {
  update = update,
  draw = draw,
  stop = stop,
  judge = judge,
}
