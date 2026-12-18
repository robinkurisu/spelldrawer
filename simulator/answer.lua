-- The Spell Simulator's reading of the dodge: what it planned against each fake spell while it was
-- up (`note`), where the Evade Weights took that plan against the shortest way out, whether what it
-- has up takes a hit (`blocking`), and all of it as text for the log (`text`), with a likely reason
-- when it made no plan. Read from outside the dodge, off S.dodge, a frame at a time.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state
local abs = math.abs
local sqrt = math.sqrt

local ticked = require("evade.common").ticked
local tuning = require("evade.common").tuning
local CELL = require("evade.common").CELL
local WALK_SPEED = require("evade.common").WALK_SPEED
local level = require("evade.zones").level
local walk_speed = require("evade.hero").walk_speed
local spot_score = require("evade.hazards").spot_score

local M = CFG.UNITS_PER_M
local GUARD_ITEM = { lane = "Lines", circle = "Circles", cone = "Cones" } -- Block Entering's item per kind
local DANGEROUS = 4 -- the danger level Dodge Only Dangerous keeps (evade/zones' DANGEROUS)
local WEIGHTS = { "retreat", "team", "cover", "momentum" } -- the Evade Weights, as spot_score names them
local EVEN = 0.05 * M -- units the weights must favour a spot by to have picked it (hazards' "even")

local planned_at = -math.huge -- the S.now the dodge last had a plan that sent something: Dodge Interval counts from it
local weighed = {} -- the last plan looked at by `weights_of`, and what it gave: { plan, other, apart, pull, late }

-- once a frame, before the fake spells note the plan: when the dodge last sent something
local function mark()
  if S.dodge and S.dodge.mode ~= "none" then
    planned_at = S.now
  end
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
local function note(sp, o, within)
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
      sp.whys = p.whys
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
local function text(sp)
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
-- pressed that blocks where you stand (Shadow Transformation, Ethereal Shift, Riposte) or flies you
-- untargetable (Sanguine Retreat, Quantum Entanglement, Tag Along), from its cast time to the end of
-- its `dur`, as the dodge itself counts that window. Not one that only holds crowd control off
-- (`cc`, Unstoppable), a shield (`shield`), an ability dash (`dash`) or Warp Stone (`solid`): you
-- are still hit.
-- shortcut: only what the dodge pressed is seen; one you press yourself reads as a hit. Read its
-- modifier on you instead if that is to count
local function blocking()
  if S.parry and S.now >= S.parry.from and S.now < S.parry.to then
    return true
  end

  local p = S.dodge
  local esc = p and p.cast_at and p.spell
  if not (esc and not esc.cc and not esc.shield and not esc.dash and not esc.solid) then
    return false
  end

  local el = abs(S.now - p.cast_at) -- abs: curtime restarts on each map
  return el >= esc.cast and el < esc.cast + esc.dur
end

return {
  mark = mark,
  note = note,
  text = text,
  blocking = blocking,
}
