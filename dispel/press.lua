-- The press, every command: once the debuffs on you (or an ally) have called for a dispel for a
-- reaction time, the item is pressed; at an ally it is aimed at him silently and the cast confirmed
-- with left clicks. Never through a stun or sleep, and never on a command Evade just used.

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local CFG = U.CFG
local S = U.state
local abs = math.abs

local decide = require("dispel.rules").decide
local SCAN_EVERY = require("dispel.scan").SCAN_EVERY
local PRESS_EVERY = require("dispel.scan").PRESS_EVERY
local ME = require("dispel.scan").ME
local ALLY = require("dispel.scan").ALLY
local told = require("dispel.scan").told
local read = require("dispel.scan").read
local pick = require("dispel.scan").pick
local scan = require("dispel.scan").scan

-- seconds the debuffs may stop calling for it without the wait starting over: an area's debuff is
-- put on you again and again, with gaps (Grasping Hands)
local GRACE = 0.5
-- seconds the debuffs have to call for it before it is pressed: picked anew between these for each
-- dispel, so it isn't instant or always the same
local REACT_MIN, REACT_MAX = 0.25, 0.8
local URGENT_MIN, URGENT_MAX = 0.1, 0.3 -- the same for a level 3 debuff: a quicker reaction
local CONFIRM = 0.4 -- seconds a cast at an ally is confirmed with clicks, at most
local CLICK_FOR = 0.15 -- seconds of clicks after the press: the cast is taken by then
local CLICK_KEY = InputBitMask_t and InputBitMask_t.IN_ATTACK or 1 -- your left click

local confirm = nil -- { ally, key, name, buff, at, n, had, taken }: the cast at an ally being confirmed
local scanned_at = -math.huge -- when the debuffs were last read

-- the silent aim at an ally's chest (the command looks there, your camera doesn't); `on_aimed` runs
-- when the aim is on him. Gives the aim's status, or nil with no ally to aim at
local function aim_at(cmd, ally, item, on_aimed)
  local o = U.try(ally, "get_origin")
  if not o then
    return nil
  end

  return cmd:aim({
    aim_pos = Vector(o.x, o.y, o.z + CFG.BODY_Z),
    target_ent = ally,
    ability_ent = item,
    aim_type = aim and aim.type.SILENT or 2,
    on_aimed_callback = on_aimed,
  })
end

-- Debug Mode: how a cast at an ally went
local function log_confirm(c, landed)
  U.log("dispel: %s %s, %d click(s) in %.2f s, cast delay seen %s", c.name,
    landed and "is on the ally" or "did not go on the ally", (c.n + 1) // 2, -- a click on every other aimed command
    abs(S.now - c.at), c.taken and ("%.2f s after the press"):format(c.taken) or "never")
end

-- An item pressed at an ally only brings up its targeting cone, so the cast is confirmed with left
-- clicks: aimed at him on through CONFIRM, until its buff (`buff`, in its modifier's name) is on
-- him, a click on every other command until the cast is taken (its cast delay starts), CLICK_FOR at
-- most: a click after the cast fires your gun at him. Whether the cast is still being confirmed.
local function confirming(cmd)
  local c = confirm
  if not c then
    return false
  end

  local alive = U.valid(c.ally) and U.try(c.ally, "is_alive") == true
  local item = alive and U.find_ability(S.me, c.key)
  local ok, delay = pcall(HERO_LIB.is_ability_in_cast_delay, item)
  delay = item and ok and delay == true
  if delay and not c.taken then
    c.taken = abs(S.now - c.at)
  end

  -- a buff he wore before the press (`had`: another's item, or his own) tells nothing; then the
  -- cast delay ending or CONFIRM ends it. abs: curtime restarts on each map
  local landed = item and (not c.had and U.has_modifier(c.ally, c.buff)
    or c.had and c.taken and not delay) or false
  if not item or landed or abs(S.now - c.at) > CONFIRM then
    confirm = nil
    if debugging() then
      log_confirm(c, landed)
    end

    return false
  end

  local clicking = not c.taken and abs(S.now - c.at) <= CLICK_FOR
  aim_at(cmd, c.ally, item, function()
    if not clicking then
      return
    end

    c.n = c.n + 1
    if c.n % 2 == 1 then
      cmd:press(CLICK_KEY)
    elseif (math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0) & CLICK_KEY ~= 0 then
      cmd:release(CLICK_KEY) -- held fire button: let go so the next odd command is a fresh click
    end
  end)
  return true
end

-- Whether track `t`'s wait is up: how long it waited and a note for the log, or nil. Its wait is a
-- reaction time picked anew for each dispel, quicker for a level 3 debuff, and cut short when a
-- level 3 debuff is about to run out.
local function due(t)
  -- abs: curtime restarts on each map
  if not t.go then
    if t.last and abs(S.now - t.last) > GRACE then
      t.since, t.last = nil, nil
    end

    return nil
  end

  if not t.since then
    t.since, t.react = S.now, REACT_MIN + math.random() * (REACT_MAX - REACT_MIN)
  end

  -- also when a level 3 lands mid-wait: the slower pick gives way to a quicker one
  if t.urgent and t.react > URGENT_MAX then
    t.react = URGENT_MIN + math.random() * (URGENT_MAX - URGENT_MIN)
  end

  t.last = S.now
  local waited = abs(S.now - t.since)
  local last_call = t.by ~= nil and S.now >= t.by and waited >= REACT_MIN
  if waited < t.react and not last_call or abs(S.now - t.pressed_at) < PRESS_EVERY then
    return nil
  end

  return waited, waited < t.react and " (a level 3 was running out)" or ""
end

-- "Cannot be used while Stunned or Slept": whether you are, and the press would be lost (`waited`:
-- whether yours is the dispel due, for the log)
local function held_by_stun(waited)
  local st = EModifierState
  local held = st and U.try(S.me, "has_any_modifier_state", st.MODIFIER_STATE_STUNNED,
    st.MODIFIER_STATE_IS_ASLEEP) == true
  if not held then
    return false
  end

  local since = ME.since or ALLY.since
  if debugging() and told.what ~= since then
    U.log("dispel: wanted, but you are stunned or asleep, %s", waited and ME.why or ALLY.why)
  end

  told.what = since
  return true
end

-- your own dispel, pressed once its wait is up; the debuffs read again first, as the last read is
-- up to SCAN_EVERY old (a drag that had just ended was pressed on for nothing)
local function press_mine(cmd, waited, early)
  local item, it = pick()
  if not item then
    return
  end

  if not decide(read(S.me), ME.low) then
    ME.go = false
    return
  end

  ME.pressed_at, ME.go, ME.since, ME.last = S.now, false, nil, nil
  HERO_LIB.cast_ability(cmd, S.me, item, it.self) -- `self`: the alternate cast, on yourself
  if debugging() then
    U.log("dispel: %s pressed after %.2f s%s, %s", it.name, waited, early, ME.why)
  end
end

-- An ally's dispel: aimed at him every command until the aim is on him, then pressed plainly and
-- confirmed with clicks (`confirming`): it goes to whom you aim at.
-- shortcut: with another ally near that line the game may pick him; not seen in a match
local function press_ally(cmd, waited, early)
  local item, it = pick(true)
  if not item then
    return
  end

  local ally, why = ALLY.ent, ALLY.why
  if not U.valid(ally) or U.try(ally, "is_alive") ~= true or not decide(read(ally), ALLY.low) then
    ALLY.go = false
    return
  end

  local status = aim_at(cmd, ally, item, function()
    if abs(S.now - ALLY.pressed_at) < PRESS_EVERY then
      return
    end

    ALLY.pressed_at, ALLY.go, ALLY.since, ALLY.last = S.now, false, nil, nil
    HERO_LIB.cast_ability(cmd, S.me, item)
    confirm = { ally = ally, key = it.key, name = it.name, buff = it.buff, at = S.now, n = 0,
      had = U.has_modifier(ally, it.buff) }
    if debugging() then
      U.log("dispel: %s pressed at an ally after %.2f s%s, %s", it.name, waited, early, why)
    end
  end)
  if not status then
    ALLY.go = false
    return
  end

  if debugging() and told.what ~= "aim" .. tostring(status) .. tostring(ALLY.since) then
    told.what = "aim" .. tostring(status) .. tostring(ALLY.since)
    U.log("dispel: aiming %s at an ally, aim status %s", it.name, tostring(status))
  end
end

-- On each command: presses a debuff removal item when the debuffs on you, or on an ally, call for
-- it.
local function steer(cmd)
  -- Evade just tapped a parry or aimed or cast an escape spell on this command: held off a tick, so
  -- an aim at an ally or a left click doesn't overwrite its silent aim or block the parry
  if not S.me or S.evade_cmd == cmd then
    return
  end

  if confirming(cmd) then
    return
  end

  -- abs: curtime restarts on each map
  if abs(S.now - scanned_at) >= SCAN_EVERY then
    scanned_at = S.now
    scan()
  end

  local waited, early = due(ME)
  local a_waited, a_early = due(ALLY)
  if not (waited or a_waited) or held_by_stun(waited) then
    return
  end

  -- one press a command: an ally's is next
  if waited then
    return press_mine(cmd, waited, early)
  end

  -- an ally's never before yours: while yours is still waiting, his waits too
  if ME.go then
    return
  end

  press_ally(cmd, a_waited, a_early)
end

return {
  steer = steer,
}
