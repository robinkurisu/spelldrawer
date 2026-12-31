-- The parry: Counterspell planned against a spell and its parry tapped to the hit, and a heavy
-- melee's or a guardian's swing parried by itself; with the cooldowns of both.
--
-- Counterspell (upgrade_counterspell) is passive: "your next parry protects you from the damage and
-- effects of enemy abilities and items" for SpellParryDuration. So a parry timed to the hit.
--
-- A heavy melee is parried with no Counterspell: by his clips (detect's S.melee), not by a plan.
-- The hit is timed from his lunge: it starts at `dash_at`, lasts MELEE_DASH, and lands when he has
-- closed to MELEE_REACH at MELEE_SPEED. The parry is tapped before that, while he aims at you (you
-- within MELEE_LANE of the line he aims along) and what is left of his lunge can still bring him to
-- you, no more than MELEE_LEAD before the hit, and tapped again as a Counterspell parry is.
-- shortcut: a turn after the tap is parried still, and MELEE_LANE and MELEE_LEAD are guesses, the
-- rest from one bot; Debug Mode logs each tap with how far off his aim you stood A guardian's
-- (`hit_at`, from its wind-up sound) lands at that time, on you within GUARD_REACH.
-- shortcut: its facing isn't read (no eye angles on an NPC), so a swing at a trooper beside you is
-- parried too

local U = require("utils.all")
local debugging = require("menu.controls").debugging

local CFG, S, sqrt = U.CFG, U.state, math.sqrt
local C = require("evade.common")
local K = require("evade.keys")

local tuning, frame, ticked, tuned, secs, own, use_floor, use_off =
  C.tuning, C.frame, C.ticked, C.tuned, C.secs, C.own, C.use_floor, C.use_off
local answers = require("evade.zones").answers
local PARRY_KEY, SPELL_KEYS, PARRY_CONFLICT, buttons =
  K.PARRY_KEY, K.SPELL_KEYS, K.PARRY_CONFLICT, K.buttons
local casting = require("evade.casting").casting

local COUNTER_WINDOW = 0.8 -- seconds a Counterspell parry blocks (vdata SpellParryDuration), if the item doesn't say
local COUNTER_COOLDOWN = 23 -- seconds Counterspell is down after a block (vdata AbilityCooldown), if the item doesn't say
local PARRY_AGAIN = 0.2 -- seconds between taps of a parry that didn't come up (its modifier shows 0.14-0.21 s after)
local PARRY_TAPS = 2 -- taps at most: a third would come as the hit lands, and a spare one whiffs a second parry
local MELEE_REACH = 3 * CFG.UNITS_PER_M -- he hits once this close
local MELEE_SPEED = 15 * CFG.UNITS_PER_M -- his lunge's speed
local MELEE_DASH = 0.4 -- seconds his lunge lasts
local MELEE_CATCH = 25 * CFG.UNITS_PER_M -- u/s of him over the rest of his lunge that still reaches you
local MELEE_FAR = 9 * CFG.UNITS_PER_M -- no parry against a lunge from further than this
local MELEE_LANE = 2 * CFG.UNITS_PER_M -- you within this of his aim is him aiming at you
local MELEE_LEAD = 0.25 -- seconds before the hit a melee's parry goes at most
local MELEE_CLOSE = 4 * CFG.UNITS_PER_M -- within this the tap goes MELEE_EARLY before his lunge
local MELEE_EARLY = 0.15 -- about a player's reaction to his wind-up
local GUARD_REACH = 6 * CFG.UNITS_PER_M -- a guardian's swing hits you within this

local counter_was -- Counterspell's last state as logged: "down", "ready" or "none"

-- Whether Counterspell (`item`) is on its cooldown, and what it says, for Debug Mode.
-- When none of the ability readings answer, it is down for its cooldown from its last block,
-- seen as its modifier_active coming on you (detect).
local function counter_down(item)
  local down, detail, okc, okr, state = U.ability_cd(item, true)
  -- abs: curtime restarts on each map
  if not okc and not okr and state == nil and S.counter_blocked
    and math.abs(S.now - S.counter_blocked) < COUNTER_COOLDOWN then
    down = true
  end

  return down, detail
end

-- Whether your parry (citadel_ability_melee_parry) is on its cooldown, and what it says, for Debug
-- Mode: a tap then brings nothing up. Only the two readings that name a cooldown count:
-- is_ability_ready may also say no while you attack or cast, which the tap lets go of.
local function parry_down()
  local ab = U.find_ability(S.me, "citadel_ability_melee_parry")
  if not ab then return false, "parry not found" end
  return U.ability_cd(ab, false)
end

-- Debug Mode: Counterspell's cooldown as it changes, with every reading, so one real block in a
-- real match shows which of them tracks it (a sandbox has no cooldowns)
local function log_counter()
  local item = debugging() and S.me and U.find_ability(S.me, U.COUNTERSPELL.key)
  local down, detail = false, nil
  if item then
    down, detail = counter_down(item)
  end

  local now = not item and "none" or down and "down" or "ready"
  if not debugging() or now == counter_was then
    return
  end

  counter_was = now
  if item then
    U.log("dodge: Counterspell %s (%s)", down and "on cooldown" or "ready", detail)
  end
end

-- A Counterspell plan from `o`, with the item off cooldown and a hit time `t` to aim at; else nil
-- and why not. `targeted`: against a spell cast at you, not an area you stand in. Tried until the
-- hit itself, not held to the parry's own lag: a parry that blocks nothing costs the parry's ~1 s
-- cooldown, not Counterspell's.
local function counterspell(o, t, targeted)
  local item = U.find_ability(S.me, U.COUNTERSPELL.key)
  if not item then
    return nil, "no Counterspell"
  end

  -- set to Off in the Items card
  if use_off(U.COUNTERSPELL) then
    return nil, "Counterspell off"
  end

  -- the Items list in the Spells tab, and its Use On dropdown
  local floor = use_floor(U.COUNTERSPELL)
  local window = tonumber(U.try(item, "get_scaled_property", "SpellParryDuration")) or COUNTER_WINDOW
  if not answers(o, targeted, "items", floor, nil, t, window) then
    return nil, floor and ("Counterspell kept for danger %d+ spells"):format(floor)
      or "Counterspell kept: unticked in the Items list"
  end

  if counter_down(item) then
    return nil, "Counterspell on cooldown"
  end

  if S.parry and S.now < S.parry.to then
    return nil, "its parry is already up"
  end

  if parry_down() then
    return nil, "parry on cooldown"
  end

  if not t then
    return nil, "no hit time to parry at"
  end

  if t < 0 then
    return nil, "too late to parry"
  end

  return {
    item = item,
    window = window,
  }
end

-- whether your parry is up (modifier_citadel_parry on you)
local function parry_up()
  return U.has_modifier(S.me, "modifier_citadel_parry")
end

-- a tapped parry (`t`, a plan or a melee) seen up: its first tap's delay is the lag the dash waits
-- out, never under 0.05 s nor over 0.35
local function parry_came_up(t)
  t.up = true
  if t.taps == 1 then
    tuning.parry_lag = math.max(0.05, math.min(0.35, S.now - t.tap_at))
  end
end

-- whether a parry that hasn't come up has waited long enough to be tapped again: not before the
-- first has had its lag, as one went out before the first tap's parry showed
local function retap_due(t)
  return S.now - t.tap_at >= math.max(PARRY_AGAIN, tuning.parry_lag + 0.05)
end

-- the parry tapped, with whatever would stop it let go first; your spell keys only if `free_spells`
local function tap_parry(cmd, free_spells)
  local conflict = buttons(cmd) & PARRY_CONFLICT & ~(free_spells and 0 or SPELL_KEYS)
  if conflict ~= 0 then
    cmd:release(conflict)
  end

  cmd:tap(PARRY_KEY)
  S.evade_cmd = cmd
end

-- for a parry already tapped (plan `p`): notes it came up, and whether to tap it again: not up,
-- fewer than PARRY_TAPS taps, its lag waited out, and the hit still to come
local function tap_again(p)
  local up = parry_up()
  if not p.up and up then
    parry_came_up(p)
    if debugging() then
      U.log("dodge: parry up %s after its tap (%d)", secs(S.now - p.tap_at), p.taps)
    end
  elseif p.up and not up then
    p.up = nil
  end

  return not (p.up or p.taps >= PARRY_TAPS or not retap_due(p) or S.now - p.at > p.t + 0.05)
end

-- Shared cooldown/casting gate and parry tap for Counterspell plans and melee parries.
-- Returns `detail, prev_tap_at` when tapped, or nil when blocked by cooldown or your own cast.
local function try_tap(cmd, t, dire, menu, what, cd_extra)
  local down, detail = parry_down()
  if down then
    if debugging() and not t.taps and not t.cd_told then
      U.log("dodge: %s, parry on cooldown (%s)%s", what, detail, cd_extra or "")
    end

    t.cd_told = true
    return nil
  end

  -- the first tap only: after it, the parry is itself a cast
  local busy = not t.taps and casting(cmd, dire, menu)
  if busy then
    if debugging() and not t.cast_told then
      U.log("dodge: %s, you are casting (%s)", what, busy)
    end

    t.cast_told = true
    return nil
  end

  tap_parry(cmd, own(menu or "sp_release", dire))
  local prev = t.tap_at
  t.taps, t.tap_at = (t.taps or 0) + 1, S.now
  return detail, prev
end

-- A Counterspell plan's parry: tapped `counter_lead` before the hit, retapped while not up.
local function parry(cmd, p)
  if p.t - (S.now - p.at) > (p.lead or tuning.counter_lead) then return end
  if p.parried and not tap_again(p) then return end

  local detail, prev = try_tap(cmd, p, p.dire, nil, "Counterspell parry not tapped")
  if not detail then return end

  if p.parried then
    if debugging() then
      U.log("dodge: parry not up %s after its tap, tapped again (%d)", secs(S.now - prev), p.taps)
    end

    return
  end

  p.parried, p.parry_until = true, S.now + p.counterspell.window
  S.parry = { from = S.now, to = p.parry_until }
  U.hud_note("counterspell", "Counterspell", nil, U.COUNTERSPELL.image)
  if debugging() then
    local _, item = counter_down(p.counterspell.item)
    U.log("dodge: Counterspell parry tapped, %s before the hit, blocks for %s (item: %s; parry: %s)",
      secs(p.t - (S.now - p.at)), secs(p.counterspell.window), item, detail)
  end
end

-- how far you (`me`) stand from him (`o`), how far off the line he aims along, and whether that is
-- at you: ahead of him within MELEE_LANE of his aim, or right on him, or his aim unread
local function melee_aim(me, o, m)
  local dx, dy, dz = me.x - o.x, me.y - o.y, me.z - o.z
  local d, flat, f = sqrt(dx * dx + dy * dy + dz * dz), sqrt(dx * dx + dy * dy), U.aim_dir(m.ent)
  local fl = f and sqrt(f.x * f.x + f.y * f.y) or 0
  local along = fl >= 0.01 and (f.x * dx + f.y * dy) / fl
  local off = along and sqrt(math.max(0, flat * flat - along * along)) or 0
  local at_me = not along or flat < 1 or along / flat > 0.5 and off <= MELEE_LANE
  return d, off, at_me
end

-- Seconds to the hit, whether his lunge can still reach you, and how early a tap may go. A
-- guardian's lands at `hit_at`. A hero's: what is left of his wind-up, then the gap that is left of
-- his lunge.
local function melee_timing(m, d)
  if m.hit_at then
    return math.max(0, m.hit_at - S.now), true, tuning.counter_lead
  end

  local gap = math.max(0, d - MELEE_REACH)
  local lunge = math.min(MELEE_DASH, m.dash_at + MELEE_DASH - S.now) -- seconds of his lunge still to come
  local left = math.max(0, m.dash_at - S.now) + math.min(math.max(0, lunge), gap / MELEE_SPEED)
  local near = S.now >= m.dash_at - (d <= MELEE_CLOSE and MELEE_EARLY or 0)
    and gap <= MELEE_CATCH * lunge
  return left, near, math.min(tuning.counter_lead, MELEE_LEAD)
end

-- Taps the parry against a due melee, unless your parry is on cooldown or you are casting.
local function tap_melee(cmd, m, d, off, left)
  local label = (m.what or "heavy melee") .. " not parried"
  local extra = (", %s before the hit, %.1f m off"):format(secs(left), d / CFG.UNITS_PER_M)
  local detail = try_tap(cmd, m, nil, "sp_melee_cast", label, extra)
  if not detail then return false end

  frame.melee_tap = S.now
  if m.taps == 1 then
    U.hud_note("parry", m.hit_at and "Parried Guardian" or "Parried Heavy Melee")
  end
  if debugging() then
    U.log("dodge: %s parry tapped (%d), %s before the hit, %.1f m off%s (parry: %s)",
      m.what or "heavy melee", m.taps, secs(left), d / CFG.UNITS_PER_M,
      m.hit_at and "" or (", %.1f m off his aim, %.2f s into his lunge"):format(
        off / CFG.UNITS_PER_M, S.now - m.dash_at), detail)
  end

  return true
end

-- One heavy melee or guardian swing (`m`, keyed `h` in S.melee): dropped once over, else parried
-- when due; true when tapped.
local function melee_step(cmd, h, m, me)
  local o = me and U.valid(m.ent) and U.try(m.ent, "get_origin")
  local start, span = m.hit_at or m.dash_at, m.hit_at and 0 or MELEE_DASH
  if not o or S.now - start > span + 0.1 or start - S.now > 1 then
    S.melee[h] = nil -- clearing a key during pairs is allowed
    return false
  end

  if not ticked("sp_melee", m.hit_at and "Guardians" or "Heroes") then return false end

  local d, off, at_me
  if m.hit_at then
    d, off, at_me = sqrt((me.x - o.x) ^ 2 + (me.y - o.y) ^ 2 + (me.z - o.z) ^ 2), 0, true
  else
    d, off, at_me = melee_aim(me, o, m)
  end

  local left, near, lead = melee_timing(m, d)

  -- `reach` holds every tap, the second too
  local reach = d <= (m.hit_at and GUARD_REACH or MELEE_FAR)
  -- Dodge Arc, as for a spell: not from behind or beside you; once in view it stays as you turn
  local fov = tuned("sp_fov", CFG.DEFAULTS.sp_fov)
  m.in_view = m.in_view or fov >= 360 or U.in_view(m.ent, fov)
  if not m.up and m.taps and parry_up() then
    parry_came_up(m)
  end

  local due = m.in_view and at_me and reach and (m.taps or near and left <= lead) and not m.up
    and not parry_up() and (m.taps or 0) < PARRY_TAPS and (not m.tap_at or retap_due(m))
  if not due then
    return false
  end

  return tap_melee(cmd, m, d, off, left)
end

-- The heavy melees and guardian swings coming at you, parried by themselves; one tap a command.
local function parry_melee(cmd)
  local me = S.me and U.try(S.me, "get_origin")
  for h, m in pairs(S.melee or {}) do
    if melee_step(cmd, h, m, me) then
      return
    end
  end
end

return {
  log_counter = log_counter,
  counterspell = counterspell,
  parry = parry,
  parry_melee = parry_melee,
}
