-- Spell Drawer | the dodge's input side: carries out what evade.lua plans (S.dodge). E.steer walks the
-- path with your movement keys, taps the dash, the parry (a Counterspell plan's, and a heavy melee's
-- or a guardian's by itself) and the escape spells, holds your own spell keys back during a dodge and
-- keeps your keys from walking you into an area. evade.lua loads it: it adds E.steer and E.wind_up to
-- that module's table E, and reads the plan side's helpers and tuning from it
--
-- Sections, in the order E.steer leans on them:
--   keys and helpers        input bits, your buttons, the Input Control menu
--   debug: your presses     Debug Mode names each key you press
--   guard                   your own keys kept out of an area while you stand clear
--   casting                 channels and wind-ups that hold a parry, dash or escape spell back
--   wind-up let go          Release Spells: a charge's key pressed again to end it
--   parry                   shared tap logic, the Counterspell plan's parry, a heavy melee's parry
--   escape spell            an evade spell plan, aimed silently and pressed
--   your spell keys         Block Presses / Release Spells during a dodge
--   walk and dash           the path walked with your keys, the dash tapped along it
--   E.steer                 the command callback that runs all of the above

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui
local E = require("spelldrawer_evade")

local CFG, S = U.CFG, U.state
local abs, sqrt = math.abs, math.sqrt
-- the plan side's (evade.lua)
local threatened, dire_now, pinned, camera_yaw = E.threatened, E.dire_now, E.pinned, E.camera_yaw
local parry_down, counter_down, ticked, secs = E.parry_down, E.counter_down, E.ticked, E.secs


---------------------------------------------------------------------------------------------------
-- keys and helpers
---------------------------------------------------------------------------------------------------

local IN = InputBitMask_t or { IN_FORWARD = 8, IN_BACK = 16, IN_MOVELEFT = 512, IN_MOVERIGHT = 1024,
                               IN_INNATE_1 = 17592186044416, IN_ABILITY_HELD = 4398046511104, IN_ATTACK = 1,
                               IN_ATTACK2 = 2048, IN_RELOAD = 8192, IN_ABILITY1 = 8589934592,
                               IN_ABILITY2 = 17179869184, IN_ABILITY3 = 34359738368, IN_ABILITY4 = 68719476736 }

-- Deadlock's dash: Shift sends IN_INNATE_1 (seen in game with Debug Mode, which names every key you
-- press yourself), not IN_SPEED
local DASH_KEY = IN.IN_INNATE_1
-- the parry (F), the bit Better parry sends; Debug Mode names your own press of it to check
local PARRY_KEY = IN.IN_ABILITY_HELD
-- your left click, which confirms a spell whose key only brings up its marker
local CLICK_KEY = IN.IN_ATTACK

local MOVE_KEYS = IN.IN_FORWARD | IN.IN_BACK | IN.IN_MOVELEFT | IN.IN_MOVERIGHT
local SLOT_KEYS = { IN.IN_ABILITY1, IN.IN_ABILITY2, IN.IN_ABILITY3, IN.IN_ABILITY4 }
local SPELL_KEYS = IN.IN_ABILITY1 | IN.IN_ABILITY2 | IN.IN_ABILITY3 | IN.IN_ABILITY4
-- A parry won't go while attacking, reloading or casting, so those are let go for it. Your spell keys
-- among them only with Release Spells on (Input Control)
local PARRY_CONFLICT = IN.IN_ATTACK | IN.IN_ATTACK2 | IN.IN_RELOAD | SPELL_KEYS

-- the keys the command holds down
local function buttons(cmd)
  return math.tointeger(cmd:get_buttons_down_mask()) or 0
end

-- movement keys as letters, for Debug Mode lines
local function key_names(mask)
  return (mask & IN.IN_FORWARD ~= 0 and "W" or "") .. (mask & IN.IN_MOVELEFT ~= 0 and "A" or "")
    .. (mask & IN.IN_BACK ~= 0 and "S" or "") .. (mask & IN.IN_MOVERIGHT ~= 0 and "D" or "")
end

-- Input Control (the menu): whether `menu` (sp_block, sp_release) is on for a dodge, `dire` if what
-- it is from is dangerous. Each is a dropdown: 0 None, 1 Only Dangerous, 2 Everything. A heavy
-- melee has its own switch, sp_melee_cast (Release Spells for Melee): on or off, read here the same
local function own(menu, dire)
  local ok, v = pcall(function() return ui[menu]:Get() end)
  if not ok or v == nil then v = CFG.DEFAULTS[menu] end
  return v == true or v == 2 or v == 1 and dire or false
end


---------------------------------------------------------------------------------------------------
-- debug: your presses
---------------------------------------------------------------------------------------------------

local seen_down = 0

-- Debug Mode: names each key you press yourself (other than moving), to tell which InputBitMask_t
-- bit a game action sends; the dash is DASH_KEY
local function log_presses(cmd)
  if not ui.sp_debug:Get() or not InputBitMask_t then return end
  local down = math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0
  local new = down & ~seen_down & ~MOVE_KEYS
  seen_down = down
  if new == 0 then return end
  local names = {}
  for name, bit in pairs(InputBitMask_t) do
    bit = math.tointeger(bit)
    if bit and bit > 0 and new & bit == bit then names[#names + 1] = name end
  end
  table.sort(names)
  U.log("you pressed %s (0x%x)", table.concat(names, " "), new)
end


---------------------------------------------------------------------------------------------------
-- guard
---------------------------------------------------------------------------------------------------

local GUARD_LOOK = 0.15 -- seconds of walking ahead the guard checks: about how far you take to stop
local guard_logged_at = -math.huge

-- forward/back and left/right of a set of movement keys, each -1, 0 or 1
local function axes(keys)
  return (keys & IN.IN_FORWARD ~= 0 and 1 or 0) - (keys & IN.IN_BACK ~= 0 and 1 or 0),
    (keys & IN.IN_MOVELEFT ~= 0 and 1 or 0) - (keys & IN.IN_MOVERIGHT ~= 0 and 1 or 0)
end

-- Evade (the menu switch), while you stand clear: your own movement keys may not walk you into an
-- area that is still to hit, or the dodge walks you out and your keys walk you straight back in (a
-- Shining Wonder hit). Keys that lead in within GUARD_LOOK of walking are let go; of a diagonal, the
-- half that stays out is kept, so you slide along the edge; any other way is yours
local function guard(cmd)
  local down = buttons(cmd) & MOVE_KEYS
  local o = down ~= 0 and U.try(S.me, "get_origin")
  local yaw = o and camera_yaw(cmd)
  -- only while you stand clear: inside one already, your keys are your way out
  if not yaw or threatened(o.x, o.y, o.z) then return end
  yaw = math.rad(yaw)
  -- your run carries you on GUARD_LOOK whatever keys you let go, and runs past EMaxMoveSpeed: at
  -- 290-316 u/s, W kept from W+A slid you into Grasping Hands 0.1 s later, 4 times (2026-11-13)
  local run = E.motion or { x = 0, y = 0 }
  local ahead = math.max(E.speed_stat("EMaxMoveSpeed", E.WALK_SPEED), sqrt(run.x * run.x + run.y * run.y)) * GUARD_LOOK

  -- whether walking on `keys` (relative to the camera, +y left of +x) leads into an area
  local function into(keys)
    local f, l = axes(keys)
    if f == 0 and l == 0 then return false end
    local n = ahead / sqrt(f * f + l * l)
    local dx = (f * math.cos(yaw) - l * math.sin(yaw)) * n + run.x * GUARD_LOOK
    local dy = (f * math.sin(yaw) + l * math.cos(yaw)) * n + run.y * GUARD_LOOK
    return threatened(o.x + dx, o.y + dy, o.z)
  end

  if not into(down) then return end
  local fb, lr = down & (IN.IN_FORWARD | IN.IN_BACK), down & (IN.IN_MOVELEFT | IN.IN_MOVERIGHT)
  local keep = 0
  if fb ~= 0 and lr ~= 0 then keep = not into(fb) and fb or not into(lr) and lr or 0 end
  cmd:release(down & ~keep)
  cmd.forwardmove, cmd.leftmove = axes(keep)

  if ui.sp_debug:Get() and abs(S.now - guard_logged_at) > 0.5 then
    guard_logged_at = S.now
    U.log("dodge guard: let go of %s (it walks you into an area)%s", key_names(down & ~keep),
      keep ~= 0 and (", kept " .. key_names(keep)) or "")
  end
end


---------------------------------------------------------------------------------------------------
-- casting
--
-- A parry tapped into a cast ends it, key let go or not: Power Slash 0.37 s into its wind-up, its
-- key long up, the parry on you 0.03 s after the tap (2026-11-21). So with Release Spells not on for
-- this dodge (`dire`, as in `own`) no parry is tapped while you cast, nor a dash or an escape spell
-- (E.steer): each goes once the cast is over, if still in time, and you are only walked meanwhile. A
-- dash doesn't end a cast as the parry does (see let_go).
-- A channel is never broken, whatever the menu says (the user's call, 2026-11-21): only a wind-up or
-- a held charge is given up for a dodge
-- shortcut: which of the three reads true for a given spell isn't measured; Debug Mode logs the one that held a parry
---------------------------------------------------------------------------------------------------

-- Channels, known hero by hero by the modifier a channel puts on you (the user's call): the game's
-- own check (HERO_LIB.is_channeling_any_ability) read false through Mo & Krill's Combo, 5 parries
-- tapped 0.8 s into it (2026-11-21). To add one: Debug Mode logs each "modifier on you" as you cast
-- shortcut: each is taken to last as long as its channel does, unmeasured
local CHANNEL_MODS = {
  "ability_ult_combo/modifier_ult_combo_self", -- Mo & Krill, Combo
  "citadel_ability_infinity_slash/channel",    -- Yamato, Shadow Transformation's 1.5 s
  -- each on you 0.04-0.08 s after its key (2026-11-21), but for Bullet Dance, after its 0.4 s
  -- `cast` wind-up, and Heavy Barrage, 0.25 s after the click that confirms it
  "ability_bullet_flurry/modifier_citadel_bullet_flurry",                  -- Haze, Bullet Dance
  "ability_icebeam/icebeaming",                                            -- Kelvin, Arctic Beam
  "citadel_ability_rocket_barrage/modifier_citadel_rocket_barrage_volley", -- McGinnis, Heavy Barrage
  "citadel_ability_storm_cloud/modifier_citadel_stormcloud",               -- Seven, Storm Cloud
  -- A channel that puts no modifier on you is asked of its ability (HERO_LIB.is_channeling_ability):
  -- Bebop's Hyper Beam, 10 fired with none on you, only bebop_laser_slow on those it hits (2026-11-21)
  -- shortcut: that this check knows Hyper Beam isn't measured (the any-ability one missed Combo);
  -- cast_state_log's line tells, 0.3 s after its key
  abilities = { "citadel_ability_bebop_laser_beam" },
}

-- Your modifiers as E.steer read them for the command it is on: `channeling` and `pinned` each read
-- the list anew, every command, with no dodge planned too
local mods_now

-- the channel you are in (its modifier's name, or "channeling"), or nil. `fresh`: asked outside a
-- command (E.wind_up, on a frame), where the list kept is the last command's
local function channeling(fresh)
  local mods = not fresh and mods_now or S.me and U.try(S.me, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local n = U.try(m, "get_name") or ""
    for _, c in ipairs(CHANNEL_MODS) do
      if n == c then return c end -- the whole name: one under it (a slow on those it hits) isn't yours
    end
  end
  for _, key in ipairs(CHANNEL_MODS.abilities) do
    local ab = U.find_ability(S.me, key)
    local okc, on = pcall(HERO_LIB.is_channeling_ability, ab)
    if ab and okc and on == true then return key end
  end
  local ok, ch = pcall(HERO_LIB.is_channeling_any_ability, S.me)
  return ok and ch == true and "channeling" or nil
end

-- Debug Mode, 0.3 s after a spell key of yours (own_spells): what each way of reading a cast says
-- then, to find one that knows a channel CHANNEL_MODS doesn't. Of your abilities, those that say anything
local function cast_state_log()
  local function q(f, ...)
    local ok, v = pcall(f, ...)
    return ok and tostring(v) or "error"
  end
  local parts = {}
  for _, ab in ipairs(U.try(S.me, "get_abilities") or {}) do
    local ch, delay = q(HERO_LIB.is_channeling_ability, ab), q(HERO_LIB.is_ability_in_cast_delay, ab)
    local exec = tostring(U.try(ab, "can_be_executed"))
    if ch == "true" or delay == "true" or (exec ~= "0" and exec ~= "nil") then
      parts[#parts + 1] = ("%s: channel %s, cast delay %s, can_be_executed %s"):format(
        tostring(U.try(ab, "get_name")), ch, delay, exec)
    end
  end
  local st = EModifierState
  U.log("cast state 0.3 s after your spell key: any-channel %s, busy %s, channel known %s; %s",
    q(HERO_LIB.is_channeling_any_ability, S.me),
    tostring(st and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_BUSY_WITH_ACTION)),
    tostring(channeling()), #parts > 0 and table.concat(parts, "; ") or "no ability says anything")
end

-- What you are casting that holds a parry, dash or escape spell back (a reason, for Debug Mode), or
-- nil. `menu`: the switch that lets spells go for it, sp_release by default
local function casting(cmd, dire, menu)
  local ch = channeling()
  if ch then return ch .. ", a channel: never broken" end
  if own(menu or "sp_release", dire) then return nil end
  local off = menu and ", Release Spells for Melee is off" or ", Release Spells is off for it"
  if buttons(cmd) & SPELL_KEYS ~= 0 then return "a spell key held" .. off end
  for _, ab in ipairs(U.try(S.me, "get_abilities") or {}) do
    local okd, d = pcall(HERO_LIB.is_ability_in_cast_delay, ab)
    if okd and d then return (U.try(ab, "get_name") or "a spell") .. " in its cast delay" .. off end
  end
end


---------------------------------------------------------------------------------------------------
-- wind-up let go
--
-- Release Spells, for a wind-up whose key is long up: its key pressed again, which lets a charge go
-- early (Power Slash, the game's tooltip). A dash doesn't end it: tapped into Power Slash's wind-up
-- it never went, 0 of 25, and you walk at 1.3 m/s meanwhile; let go with a Fire click the charge was
-- over 0.13 s on and the dash went, 9 of 12 (2026-11-24)
-- shortcut: any of your four spells, charge or not; one whose second press does something else
-- mid-wind-up isn't known of. Debug Mode logs each
---------------------------------------------------------------------------------------------------

-- `wind` (E.wind_up): RELEASE from the first press of its key, 0 once that long has gone by
-- shortcut: 0.13 s is Power Slash let go with a Fire click (above), taken for every spell and for its key
local RELEASE = 0.13
-- Your wind-up is taken as still on for WIND_GRACE after it last read so: the reading dropped out
-- for a command mid-wind-up, and the dash tapped then never went, 4 of 5, the retry 0.15 s on
-- (2026-11-24). Read in a command alone: whether a frame reads it the same isn't known
-- shortcut: 0.05 s is three commands, one seen dropped; raise it if a dash still reads "dashing false" after a let go
local WIND_GRACE = 0.05

-- your wind-up as E.steer read it, every command: which of your four, its name, and when it last read so
local wind_slot, wind_name, wind_at = nil, nil, -math.huge
local let_go_n, let_go_at = 0, 0 -- commands this wind-up has been pressed at, and when the first was

local function read_wind()
  for i, slot in ipairs(U.SLOTS) do
    local ab = U.try(S.me, "get_ability_by_slot", slot)
    local ok, on = pcall(HERO_LIB.is_ability_in_cast_delay, ab)
    if ab and ok and on then
      wind_slot, wind_name, wind_at = i, U.try(ab, "get_name") or "a spell", S.now
      return
    end
  end
  if abs(S.now - wind_at) >= WIND_GRACE then let_go_n = 0 end
end

-- the spell of yours still winding up: which of your four it is, and its name; or nil
local function winding()
  if abs(S.now - wind_at) < WIND_GRACE then return wind_slot, wind_name end
end

-- the spell of yours still winding up (its name), its key pressed to let it go, or nil
local function let_go(cmd)
  local i, name = winding()
  if not i then return end
  let_go_n = let_go_n + 1
  if let_go_n == 1 then let_go_at = S.now end
  if ui.sp_debug:Get() and let_go_n == 1 then U.log("dodge: %s winding up, its key pressed again to let it go", name) end
  -- a fresh press every other command, yours let go between: one before it can be let go is lost
  if let_go_n % 2 == 1 then cmd:press(SLOT_KEYS[i]) else cmd:release(SLOT_KEYS[i]) end
  return name
end

-- seconds the plan side waits for your wind-up to be let go (a dash then waits on the wind-up
-- itself, E.steer). Only with Release Spells on for this dodge, and never a channel
function E.wind_up()
  local p = S.dodge
  if not winding() or channeling(true) or not own("sp_release", p and p.dire or dire_now()) then return 0 end
  return let_go_n > 0 and math.max(0, RELEASE - abs(S.now - let_go_at)) or RELEASE
end


---------------------------------------------------------------------------------------------------
-- parry: shared
---------------------------------------------------------------------------------------------------

-- seconds between taps of a parry that didn't come up, and how many. 0.2: in a match its modifier
-- showed 0.14-0.21 s after the first tap (17 of 20), so at 0.05 every parry got 3-4 taps, and 4 times
-- a spare one fired a second parry 0.32-0.40 s after a first that landed: one whiffed, and the next
-- heavy melee found it on cooldown (2026-11-18). 2 taps: 0.2 s apart, a third would come as the hit lands
local PARRY_AGAIN, PARRY_TAPS = 0.2, 2

-- whether your parry is up (modifier_citadel_parry on you)
local function parry_up() return U.has_modifier(S.me, "modifier_citadel_parry") end

-- a tapped parry (`t`, a plan or a melee) seen up: its first tap's delay is the lag the dash waits out
local function parry_came_up(t)
  t.up = true
  if t.taps == 1 then E.PARRY_LAG = math.max(0.05, math.min(0.35, S.now - t.tap_at)) end
end

-- whether a parry that hasn't come up has waited long enough to be tapped again: not before the
-- first has had its lag, as one went out 0.03 s before the first tap's parry showed
local function retap_due(t)
  return S.now - t.tap_at >= math.max(PARRY_AGAIN, E.PARRY_LAG + 0.05)
end

-- the parry tapped, with whatever would stop it let go first; your spell keys only if `free_spells`
local function tap_parry(cmd, free_spells)
  local conflict = buttons(cmd) & PARRY_CONFLICT & ~(free_spells and 0 or SPELL_KEYS)
  if conflict ~= 0 then cmd:release(conflict) end
  cmd:tap(PARRY_KEY)
  S.evade_cmd = cmd
end


---------------------------------------------------------------------------------------------------
-- parry: a Counterspell plan
---------------------------------------------------------------------------------------------------

-- a Counterspell plan: the parry is tapped once, E.COUNTER_LEAD before the hit, with whatever would
-- stop it let go; the plan is then kept for the window, and the simulator told when it ran
local function parry(cmd, p)
  if p.t - (S.now - p.at) > (p.lead or E.COUNTER_LEAD) then return end
  -- Tapped again while it isn't up and the hit is still to come: a tap within ~0.1 s of your own item's
  -- click (its AbilityCastDelay) gave no parry, 16 of 41 (2026-11-11, replay 21-55), each of them
  -- 0.07-0.10 s after the click; from 0.12 s on it came up, 25 of 25
  if p.parried then
    if not p.up and parry_up() then
      parry_came_up(p)
      if ui.sp_debug:Get() then U.log("dodge: parry up %s after its tap (%d)", secs(S.now - p.tap_at), p.taps) end
    end
    if p.up or p.taps >= PARRY_TAPS or not retap_due(p) or S.now - p.at > p.t + 0.05 then return end
  end

  -- gone on cooldown since it was planned (a heavy melee's parry): told. After a tap, that tap took
  local down, detail = parry_down()
  if down then
    if ui.sp_debug:Get() and not p.parried and not p.cd_told then
      U.log("dodge: Counterspell parry not tapped, parry on cooldown (%s)", detail)
    end
    p.cd_told = true
    return
  end

  local busy = not p.parried and casting(cmd, p.dire) -- the first tap only: after it, the parry is itself a cast
  if busy then
    if ui.sp_debug:Get() and not p.cast_told then
      U.log("dodge: Counterspell parry not tapped, you are casting (%s)", busy)
    end
    p.cast_told = true
    return
  end

  tap_parry(cmd, own("sp_release", p.dire))
  local waited = p.tap_at and S.now - p.tap_at
  p.taps, p.tap_at = (p.taps or 0) + 1, S.now
  if p.parried then
    if ui.sp_debug:Get() then U.log("dodge: parry not up %s after its tap, tapped again (%d)", secs(waited), p.taps) end
    return
  end

  p.parried, p.parry_until = true, S.now + p.counterspell.window
  S.parry = { from = S.now, to = p.parry_until, cooldown = p.counterspell.cooldown }
  if ui.sp_debug:Get() then
    -- what the item says of its own cooldown, to learn whether a real block puts it down
    local _, item = counter_down(p.counterspell.item)
    U.log("dodge: Counterspell parry tapped, %s before the hit, blocks for %s (item: %s; parry: %s)",
      secs(p.t - (S.now - p.at)), secs(p.counterspell.window), item, detail)
  end
end


---------------------------------------------------------------------------------------------------
-- parry: a heavy melee or a guardian
--
-- A heavy melee is parried with no Counterspell: by his clips (detect's S.melee), not by a plan. The
-- hit is timed from his lunge: it starts at `dash_at`, lasts MELEE_DASH, and lands when he has closed
-- to MELEE_REACH at MELEE_SPEED; the parry is tapped before that, while he aims at you and what is
-- left of his lunge can still bring him to you, and tapped again as a Counterspell parry is. Of 8
-- parries against a bot (2026-11-13), the 4 that met his swing needed 9-20 m/s of him over the rest
-- of his lunge; the 4 he never reached you after needed 31-61 m/s (he came within 8 m only
-- 0.26-0.33 s into it, and one lunge ended 7.0 m off): MELEE_CATCH lies between, and none is tried
-- past MELEE_FAR (the farthest lunge that landed began 8.0 m off).
--
-- Followed like Shoulder Charge, as a lane along his aim: a wind-up turned off you, or a swing at
-- someone beside you, wasted the parry while it was 60 deg of his aim alone, tapped up to 0.4 s into
-- his wind-up. So none goes before his lunge starts (but see MELEE_EARLY), nor more than MELEE_LEAD
-- before the hit; you must stand within MELEE_LANE of the line he aims along, and the second tap is
-- held to the same.
-- shortcut: a turn after the tap is parried still, and MELEE_LANE and MELEE_LEAD are
-- guesses, the rest from one bot; Debug Mode logs each tap with how far off his aim you stood
--
-- A guardian's (`hit_at`, from its wind-up sound) lands at that time, on you within GUARD_REACH: its
-- hits took you 2.1-4.0 m off, its wind-ups came 1.9-5.6 m off (2026-11-15)
-- shortcut: its facing isn't read (no eye angles on an NPC), so a swing at a trooper beside you is parried too
---------------------------------------------------------------------------------------------------

local MELEE_REACH, MELEE_SPEED, MELEE_DASH = 3 * CFG.UNITS_PER_M, 15 * CFG.UNITS_PER_M, 0.4
local MELEE_CATCH, MELEE_FAR = 25 * CFG.UNITS_PER_M, 9 * CFG.UNITS_PER_M
local MELEE_LANE, MELEE_LEAD = 2 * CFG.UNITS_PER_M, 0.25
local GUARD_REACH = 6 * CFG.UNITS_PER_M
-- Within MELEE_CLOSE the tap goes MELEE_EARLY before his lunge: 0.30 s into his wind-up, about a
-- player's reaction to it (the user's call, 2026-11-19; never before the lunge was the rule the day
-- before). Tapped as the lunge began from 3.7 m or less it went 0.02-0.03 s in, the swing landed
-- 0.10-0.18 s into the lunge and the parry came up 0.12-0.25 s after its tap: 9 of 12 hit over two matches
local MELEE_CLOSE, MELEE_EARLY = 4 * CFG.UNITS_PER_M, 0.15

local melee_tap = -math.huge -- when a melee's parry was last tapped: it roots you as a Counterspell parry does

local function parry_melee(cmd)
  local me = S.me and U.try(S.me, "get_origin")
  for h, m in pairs(S.melee or {}) do
    local o = me and U.valid(m.ent) and U.try(m.ent, "get_origin")
    -- over once the lunge is; the far side also drops one from before a map change (curtime restarts)
    local start, span = m.hit_at or m.dash_at, m.hit_at and 0 or MELEE_DASH
    if not o or S.now - start > span + 0.1 or start - S.now > 1 then
      S.melee[h] = nil -- clearing a key during pairs is allowed
    elseif ticked("sp_melee", m.hit_at and "Guardians" or "Heroes") then -- Auto Parry
      -- where you stand from him, and off the line he aims along
      local dx, dy, dz = me.x - o.x, me.y - o.y, me.z - o.z
      local d, flat, f = sqrt(dx * dx + dy * dy + dz * dz), sqrt(dx * dx + dy * dy), U.aim_dir(m.ent)
      local fl = f and sqrt(f.x * f.x + f.y * f.y) or 0
      local along = fl >= 0.01 and (f.x * dx + f.y * dy) / fl
      local off = along and sqrt(math.max(0, flat * flat - along * along)) or 0
      local at_me = not along or flat < 1 or along / flat > 0.5 and off <= MELEE_LANE
      -- `reach` holds every tap, the second too: one went out 14.4 m from a guardian you had left (2026-11-18)
      local reach = d <= (m.hit_at and GUARD_REACH or MELEE_FAR)

      -- `left`: seconds to the hit; `near`: his lunge can still reach you; `lead`: how early a tap may go
      local left, near, lead
      if m.hit_at then
        left, near, at_me, lead = math.max(0, m.hit_at - S.now), true, true, E.COUNTER_LEAD
      else
        local gap = math.max(0, d - MELEE_REACH)
        local lunge = math.min(MELEE_DASH, m.dash_at + MELEE_DASH - S.now) -- seconds of his lunge still to come
        -- from now: what is left of his wind-up, then the gap that is left of his lunge
        left = math.max(0, m.dash_at - S.now) + math.min(math.max(0, lunge), gap / MELEE_SPEED)
        near = S.now >= m.dash_at - (d <= MELEE_CLOSE and MELEE_EARLY or 0) and gap <= MELEE_CATCH * lunge
        lead = math.min(E.COUNTER_LEAD, MELEE_LEAD)
      end

      -- Dodge Arc, as for a spell: not from behind or beside you; once in view it stays as you turn
      local fov = ui.sp_fov and ui.sp_fov:Get()
      m.in_view = m.in_view or not fov or fov >= 360 or U.in_view(m.ent, fov)
      if not m.up and (m.taps or near and at_me) and parry_up() then parry_came_up(m) end

      local due = m.in_view and at_me and reach and (m.taps or near and left <= lead) and not m.up
        and (m.taps or 0) < PARRY_TAPS and (not m.tap_at or retap_due(m))
      if due then
        local down, detail = parry_down()
        if down then -- a tap would bring nothing up; told once a melee, and not when it is your own tap that took
          if ui.sp_debug:Get() and not m.taps and not m.cd_told then
            U.log("dodge: %s not parried, parry on cooldown (%s), %s before the hit, %.1f m off",
              m.what or "heavy melee", detail, secs(left), d / CFG.UNITS_PER_M)
          end
          m.cd_told = true
        elseif not m.taps and casting(cmd, nil, "sp_melee_cast") then
          if ui.sp_debug:Get() and not m.cast_told then
            U.log("dodge: %s not parried, you are casting (%s)",
              m.what or "heavy melee", casting(cmd, nil, "sp_melee_cast"))
          end
          m.cast_told = true
        else
          tap_parry(cmd, own("sp_melee_cast"))
          m.taps, m.tap_at, melee_tap = (m.taps or 0) + 1, S.now, S.now
          if ui.sp_debug:Get() then
            U.log("dodge: %s parry tapped (%d), %s before the hit, %.1f m off%s (parry: %s)", m.what or "heavy melee",
              m.taps, secs(left), d / CFG.UNITS_PER_M,
              m.hit_at and "" or (", %.1f m off his aim, %.2f s into his lunge"):format(
                off / CFG.UNITS_PER_M, S.now - m.dash_at), detail)
          end
          return -- one tap a command
        end
      end
    end
  end
end


---------------------------------------------------------------------------------------------------
-- escape spell
---------------------------------------------------------------------------------------------------

-- An evade spell plan: the spell is aimed at its spot silently (the command looks there, your camera
-- doesn't) and pressed once, when the aim is on it. Aimed on through the cast time: whether the
-- spot is read at the press or as the flight starts isn't known
local function cast(cmd, p)
  local sp = p.spell
  local ab = U.find_ability(S.me, sp.key)
  if not ab then return end
  if p.cast_at and abs(S.now - p.cast_at) > sp.cast then return end
  -- Against a spell cast at you it waits for the hit: pressed so the hit lands Hit Buffer into the
  -- flight (no later than halfway through it), as a parry is timed into its window.
  -- One that blocks waits so against an area too, and is pressed where you look: nothing to aim.
  -- One that takes you up (Flight) is pressed at once: the sooner, the higher by the hit
  if (p.targeted or sp.block) and not sp.up and not p.cast_at
    and p.t - (S.now - p.at) > sp.cast + math.min(E.COUNTER_LEAD, sp.dur / 2) then return end
  if sp.block then
    if p.cast_at then return end
    p.cast_at, S.evade_cmd = S.now, cmd
    HERO_LIB.cast_ability(cmd, S.me, ab)
    if ui.sp_debug:Get() then U.log("dodge: %s pressed, %s before the hit", sp.name, secs(p.t - (S.now - p.at))) end
    return
  end
  -- One whose key only brings up its marker (`click`) is confirmed with a left click after its
  -- key, as you click it. Clicked on every other command until `cast` is up: one tap right after
  -- the key left the marker up 5 times of 11, each time it started with no marker (2026-11-12,
  -- with the alternate-cast click), so that click comes before the game takes one
  if sp.click and p.cast_at then
    p.clicks = (p.clicks or 0) + 1
    if p.clicks % 2 == 1 then cmd:press(CLICK_KEY) end -- held this command only: a fresh click each time
  end
  -- Debug Mode, once a plan: a press the aim has held up (with no plan change logged, it is the aim)
  if ui.sp_debug:Get() and not p.cast_at and not p.slow and S.now - p.at > 0.05 then
    p.slow = true
    U.log("dodge: %s not pressed %.2f s after its plan: its aim isn't on the spot yet", sp.name, S.now - p.at)
  end
  S.evade_cmd = cmd
  cmd:aim({ aim_pos = Vector(sp.x, sp.y, sp.z), ability_ent = ab, aim_type = aim and aim.type.SILENT or 2,
    on_aimed_callback = function()
      if p.cast_at then return end
      p.cast_at = S.now -- before the press: one that fails isn't pressed again every command
      HERO_LIB.cast_ability(cmd, S.me, ab)
      if ui.sp_debug:Get() then U.log("dodge: %s pressed, aimed silently", sp.name) end
    end })
end


---------------------------------------------------------------------------------------------------
-- your spell keys during a dodge
--
-- Input Control (the menu), while a dodge is carried out: a spell with a cast time roots you in the
-- area, and a parry, dash or evade spell pressed into one never goes. Block Presses: a spell key you
-- press then is swallowed, and stays so until you let it go (it doesn't fire as the dodge ends).
-- Release Spells: one you held from before is let go and swallowed the same. Each for every dodge,
-- or only one from a dangerous spell (`own`). A walk or dash is live for as long as it steers; a
-- parry or a timed evade spell from SPELL_HOLD before its press
-- shortcut: all four spell keys, whether or not the spell roots you; a per-spell list once it annoys.
-- A wind-up already under way isn't ended by either, and a heavy melee's parry isn't covered
---------------------------------------------------------------------------------------------------

local SPELL_HOLD = 0.15 -- past the ~0.1 s after your own click in which a parry tap brought none up
local spell_seen, spell_blocked = 0, 0
local probe_at, key_told = nil, -math.huge -- Debug Mode: when cast_state_log is due, and when a spell key was last told of

-- whether the plan `p` is live for Input Control right now (see above)
local function plan_live(p)
  local live = p and p.mode ~= "none" and ui.sp_dodge:Get()
  if not live then return live end
  if p.mode == "counterspell" or p.mode == "spell" then
    local left = p.t and p.t - (S.now - p.at)
    if p.mode == "counterspell" then
      return not p.up and left and left <= (p.lead or E.COUNTER_LEAD) + SPELL_HOLD and left > -0.1
    end
    -- pressed at once, or (as in `cast`) timed to the hit
    local waits = (p.targeted or p.spell.block) and not p.spell.up
    return not p.cast_at and (not waits or not left
      or left <= p.spell.cast + math.min(E.COUNTER_LEAD, p.spell.dur / 2) + SPELL_HOLD)
  end
  return p.path
end

-- Holds your spell keys back as the menu says; returns the name of a wind-up of yours being let go
-- for the dodge, or nil
local function own_spells(cmd, p)
  -- Your keys as you pressed them (`raw`) and as the command has them now (`cur`), either one: a
  -- press showed in the raw keys 0.08 s before the command's, with a walk on and Block Presses on
  -- Everything, and its cast was on its way by then (Shining Wonder, 2026-11-21)
  local cur = buttons(cmd) & SPELL_KEYS
  local raw = (math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0) & SPELL_KEYS
  local down = cur | raw
  local new = down & ~spell_seen
  spell_seen = down
  if new ~= 0 then S.spell_key_at = S.now end -- for E.steer's dash: busy after it

  if ui.sp_debug:Get() then
    if probe_at and S.now >= probe_at then
      probe_at = nil
      cast_state_log()
    elseif new ~= 0 then
      probe_at = S.now + 0.3
    end
  end

  local live = plan_live(p)
  if p then p.dire = p.dire or dire_now() end
  if live and own("sp_block", p.dire) then spell_blocked = spell_blocked | new end
  -- nor is a channel's held key let go
  local freeing = live and own("sp_release", p.dire) and not channeling()
  if freeing then spell_blocked = spell_blocked | down end
  spell_blocked = spell_blocked & down

  -- Debug Mode: a spell key pressed with a dodge planned, held back or not, and why. Twice a second
  -- at most: a script held back presses again every command (23 lines in one 0.7 s dodge)
  if ui.sp_debug:Get() and p and new ~= 0 and abs(S.now - key_told) > 0.5 then
    key_told = S.now
    local okv, v = pcall(function() return ui.sp_block:Get() end)
    U.log("dodge: spell key 0x%x pressed in a %s plan: %s (raw keys 0x%x, command 0x%x; plan live %s, dangerous %s, Block Presses reads %s)",
      new, tostring(p.mode), spell_blocked & new ~= 0 and "held back" or "let through", raw, cur,
      tostring(live and true or false), tostring(p.dire), okv and tostring(v) or "error")
  end

  -- Released, then taken off the command. The release is for a press another script made with the
  -- button helpers (tap holds for two commands by itself): taken off the command alone, a script's
  -- Shining Wonder was held back 25 times and cast every time; released too, 44 held back over 10
  -- dodges and none cast until 0.55 s after its dodge. Your own key's stopped 13 of 13 (2026-11-21).
  -- A script presses again every command, so its spell goes out once the dodge is over; yours is lost
  if spell_blocked & cur ~= 0 then cmd:release(spell_blocked & cur) end
  if spell_blocked ~= 0 then U.try(cmd, "clear_button_all_states", spell_blocked) end
  -- After the keys are taken off, so its own press stays on. Not for a parry: its tap ends the
  -- cast by itself (`casting`)
  return freeing and p.mode ~= "counterspell" and let_go(cmd) or nil
end


---------------------------------------------------------------------------------------------------
-- walk and dash
---------------------------------------------------------------------------------------------------

local ARRIVE = 20 -- units from a path point that count as having reached it
-- no dash goes before this far into a parry (from its tap): 0.42 s in failed, 0.45 s in went, so
-- it is tapped from here, not wasted earlier (7 Singularity casts, 2026-11-10)
local PARRY_ROOT = 0.42

local held -- the direction keys the last command held for the dodge
local steer_logged_at = -math.huge

-- The speed your own cast holds you to, for walk_speed: your run as E.update samples it, 0.1 s
-- apart, once a movement key (yours or the dodge's) has been down 0.25 s of it, so no sample has
-- your standing start in it. The faster of the last two, as a turn in the walk dips one
-- shortcut: a wall you are held against reads as a crawl too
local function sample_crawl(cmd)
  local c = S.crawl
  if not c or abs(S.now - c.at) > 0.1 then c = {} S.crawl = c end -- a new cast
  c.at = S.now
  local moving = held or buttons(cmd) & MOVE_KEYS ~= 0
  c.since = moving and (c.since or S.now) or nil
  local motion, track = E.motion, E.track
  if c.since and S.now - c.since >= 0.25 and motion and track and c.rt ~= track.rt then
    local v = sqrt(motion.x ^ 2 + motion.y ^ 2)
    c.rt, c.v, c.last = track.rt, math.max(20, v, c.last or 0), v -- 20: never 0, walks are timed by it
  end
end

-- The keys that walk you to the plan's next path point, whatever way you are looking: forward
-- along the camera, left across it (+y is left of +x), snapped to the 8 key directions (a key is
-- held when its axis is within 22.5 deg of the way to go). Returns the keys, the analog values as
-- a keyboard sends them, and the camera yaw (degrees) with its source; nil when there or with no camera
local function path_keys(cmd, p, o)
  local path = p.path
  while p.k < #path and (path[p.k].x - o.x) ^ 2 + (path[p.k].y - o.y) ^ 2 < ARRIVE * ARRIVE do p.k = p.k + 1 end
  local n = path[p.k]
  local dx, dy = n.x - o.x, n.y - o.y
  local yaw, yaw_src = camera_yaw(cmd)
  if dx * dx + dy * dy < 1 or not yaw then return end
  local r = math.rad(yaw)
  local f = dx * math.cos(r) + dy * math.sin(r)
  local l = dy * math.cos(r) - dx * math.sin(r)
  local m = math.max(abs(f), abs(l))
  local function key(v) return v > 0.414 * m and 1 or v < -0.414 * m and -1 or 0 end
  f, l = key(f), key(l)
  local keys = (f > 0 and IN.IN_FORWARD or f < 0 and IN.IN_BACK or 0)
    | (l > 0 and IN.IN_MOVELEFT or l < 0 and IN.IN_MOVERIGHT or 0)
  return keys, f, l, yaw, yaw_src
end

-- A dash plan's dash, tapped once along with the direction keys. They go down a command before the
-- dash, so it goes the way they point; tap then holds the dash for two commands and lets go by
-- itself; the plan is kept until it is done. Down the command before, whichever plan held them: a
-- lane that turns with its caster replans every frame, and a dash each new plan had to aim again
-- never went (3 of 24)
local function try_dash(cmd, p, o, keys, was_held, charging, acting)
  if was_held ~= keys then return end
  -- not while a parry roots you. A heavy melee's parry (parry_melee) sets no S.parry: timed from its
  -- tap the same. A dash tapped 0.06 s after one came up moved you 0.2 m (2026-11-18). abs: curtime
  -- restarts on each map
  local rooted = S.parry and S.now - S.parry.from < PARRY_ROOT and S.now < S.parry.to + E.PARRY_LAG
  if rooted or abs(S.now - melee_tap) < PARRY_ROOT then return end
  -- nor into your cast (`casting`): the direction keys are still held, so you walk.
  -- Nor while the game still reads you busy after a spell key of yours, whatever the menu says: a
  -- dash tapped then never goes. No ability said "cast delay" in 75 of 241 reads 0.3 s after a
  -- key while this state held, and 10 dashes tapped up to 0.6 s after `casting` let go moved you
  -- under 1.7 m, each retried 0.16 s on (2026-11-28). Not for a parry: its tap ends a cast (`casting`)
  -- shortcut: only within 2 s of your own spell key, as what else sets the state (a melee, a
  -- reload) is unmeasured; drop the window once Debug Mode's "cast state" line has shown it
  local busy = charging or casting(cmd, p.dire) or acting
  if busy then
    if ui.sp_debug:Get() and not p.cast_told then U.log("dodge: dash not tapped, you are casting (%s)", busy) end
    p.cast_told = true
    return
  end
  -- nor while a root holds you: a dash planned just before it landed was still tapped
  if pinned(mods_now) then return end
  cmd:tap(DASH_KEY)
  p.dashed, p.dashed_at, p.dash_until = true, S.now, S.now + p.dash.dur + E.REACT
  E.last_dash = { x = o.x, y = o.y, to = p.dash, rt = S.rt, t = S.now }
  if ui.sp_debug:Get() then U.log("dodge: dash tapped, holding %s", key_names(keys)) end
end


---------------------------------------------------------------------------------------------------
-- E.steer
--
-- on_createmove, the button methods' context. Your hero only moves while a movement key is down (the
-- analog values alone only steer), so the keys are held for it: press holds for this tick, so it is
-- called every tick, and every other movement key is let go, yours included. A dash plan taps the
-- dash key once along with them; a Counterspell plan only parries; a plan that can't escape sends
-- nothing. With no plan (you stand clear), the guard keeps your own keys from walking you in
---------------------------------------------------------------------------------------------------

local stun_told = false

function E.steer(cmd)
  S.evade_cmd = nil
  mods_now = S.me and U.try(S.me, "get_modifiers")
  log_presses(cmd)
  read_wind()

  -- a charge being let go for this dodge: the dash or escape spell waits until it is over
  local charging = own_spells(cmd, S.dodge)
  charging = charging and charging .. ", being let go"
  -- busy after a spell key of yours (the dash waits on it)
  local st = EModifierState
  local acting = abs(S.now - (S.spell_key_at or -math.huge)) < 2 and st
    and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_BUSY_WITH_ACTION) == true
    and "busy after your spell key"
  if acting or winding() or channeling() then sample_crawl(cmd) end

  -- Stunned, nothing you press goes out: no parry, dash or spell is spent on it, and each is tried
  -- once it lets go if still in time. Parry was tapped 4 times into a stun, none came up (2026-11-18)
  if pinned(mods_now) == "stunned" then
    held = nil
    if ui.sp_debug:Get() and not stun_told and (S.dodge or next(S.melee or {})) then
      U.log("dodge: you are stunned, knocked down or dragged: nothing pressed until it lets go")
    end
    stun_told = true
    return
  end
  stun_told = false

  local dodging = ui.sp_dodge:Get()
  if dodging then parry_melee(cmd) end
  local was_held = held
  held = nil -- the direction keys this command holds for the dodge, if it gets to hold any
  local p = S.dodge
  -- also while a spell cast at you waits for its parry: Chain Gang's is 2.8 s of walking about
  if (not p or p.targeted) and dodging then guard(cmd) end
  if not p then return end

  if p.mode == "counterspell" and dodging then
    parry(cmd, p)
    if p.parried or not p.path then return end -- else walk away until it is tapped (`lingers`)
  end

  if p.mode == "spell" then -- nothing is walked: your keys stay yours
    -- nor is an escape spell pressed into your cast, as a parry isn't (`casting`); once pressed it is its own
    local busy = dodging and not p.cast_at and (charging or casting(cmd, p.dire))
    if busy and ui.sp_debug:Get() and not p.cast_told then
      U.log("dodge: %s not pressed, you are casting (%s)", p.spell.name, busy)
    end
    p.cast_told = p.cast_told or busy
    if dodging and not busy then cast(cmd, p) end
    return
  end

  -- walk the path, one cell centre after another
  local o = p.path and p.mode ~= "none" and dodging and U.try(S.me, "get_origin")
  if not o then return end
  local keys, f, l, yaw, yaw_src = path_keys(cmd, p, o)
  if not keys then return end
  local yours = buttons(cmd) & MOVE_KEYS & ~keys
  if yours ~= 0 then cmd:release(yours) end
  cmd:press(keys)
  cmd.forwardmove, cmd.leftmove = f, l
  if p.mode == "dash" and not p.dashed then try_dash(cmd, p, o, keys, was_held, charging, acting) end
  held = keys

  -- Debug Mode, twice a second: what went out, and whether you are actually moving
  if ui.sp_debug:Get() and abs(S.now - steer_logged_at) > 0.5 then
    steer_logged_at = S.now
    local v = U.try(S.me, "get_velocity")
    U.log("dodge move: hold %s%s, fwd %d left %d, yaw %.0f from %s, speed %.0f u/s", key_names(keys),
      yours ~= 0 and (", let go of " .. key_names(yours)) or "", f, l, yaw, yaw_src,
      v and sqrt(v.x * v.x + v.y * v.y) or -1)
  end
end

return E
