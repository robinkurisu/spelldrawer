-- Your own casts, as they hold the dodge back: a channel is never broken; a wind-up or held charge
-- holds back a parry, dash or escape spell unless Release Spells is on for the dodge, which clicks
-- Fire to let it go early.
--
-- A parry tapped into a cast ends it, key let go or not, so with Release Spells off for the dodge
-- no parry is tapped while you cast, nor a dash or escape spell: each goes once the cast is over,
-- if still in time, and you are only walked meanwhile. A dash doesn't end a cast as the parry does.
-- shortcut: which of the three cast readings reads true for a given spell isn't measured; Debug
-- Mode logs the one that held a parry

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local S = U.state
local abs = math.abs

local tuning = require("evade.common").tuning
local frame = require("evade.common").frame
local spell_lead = require("evade.common").spell_lead
local dire_now = require("evade.zones").dire_now
local CLICK_KEY = require("evade.keys").CLICK_KEY
local SPELL_KEYS = require("evade.keys").SPELL_KEYS
local buttons = require("evade.keys").buttons
local own = require("evade.keys").own

-- Channels, known hero by hero by the modifier a channel puts on you: the game's own check
-- (HERO_LIB.is_channeling_any_ability) read false through Mo & Krill's Combo. To add one: Debug
-- Mode logs each "modifier on you" as you cast.
-- shortcut: each is taken to last as long as its channel does, unmeasured
local CHANNEL_MODS = {
  "ability_ult_combo/modifier_ult_combo_self", -- Mo & Krill, Combo
  "citadel_ability_infinity_slash/channel", -- Yamato, Shadow Transformation's 1.5 s
  "ability_bullet_flurry/modifier_citadel_bullet_flurry", -- Haze, Bullet Dance
  "ability_icebeam/icebeaming", -- Kelvin, Arctic Beam
  "citadel_ability_rocket_barrage/modifier_citadel_rocket_barrage_volley", -- McGinnis, Heavy Barrage
  "citadel_ability_storm_cloud/modifier_citadel_stormcloud", -- Seven, Storm Cloud
  -- a channel that puts no modifier on you is asked of its ability (HERO_LIB.is_channeling_ability)
  -- shortcut: that this check knows Hyper Beam isn't measured; cast_state_log's line tells
  abilities = { "citadel_ability_bebop_laser_beam" }, -- Bebop, Hyper Beam
}

local CHANNEL_SET = {} -- name -> true: one hash look-up per modifier, not a pass over the list
for _, c in ipairs(CHANNEL_MODS) do
  CHANNEL_SET[c] = true
end
-- seconds from the first press of a wind-up's key to its let go
-- shortcut: 0.13 s is Power Slash let go with a Fire click, taken for every spell and for its key
local RELEASE = 0.13
-- seconds a wind-up is taken as still on after it last read so: the reading drops out for a command
-- shortcut: three commands, one seen dropped; raise it if a dash still reads "dashing false" after
-- a let go
local WIND_GRACE = 0.05

local SPELL_HOLD = 0.15 -- past the ~0.1 s after your own click in which a parry tap brought none up

local wind_slot = nil -- your wind-up as steer read it, every command: which of your four...
local wind_name = nil -- ...its name...
local wind_at = -math.huge -- ...and when it last read so
local let_go_n = 0 -- commands this wind-up has been pressed at, to let it go
local let_go_at = 0 -- when the first of them was
local spell_seen = 0 -- your spell keys down last command
local spell_blocked = 0 -- your spell keys being held back
local probe_at = nil -- Debug Mode: when cast_state_log is due
local key_told = -math.huge -- Debug Mode: when a spell key was last told of

-- whether one of your channels is on by its ability (CHANNEL_MODS.abilities), and which
local function ability_channel()
  for _, key in ipairs(CHANNEL_MODS.abilities) do
    local ab = U.find_ability(S.me, key)
    local ok, on = pcall(HERO_LIB.is_channeling_ability, ab)
    if ab and ok and on == true then
      return key
    end
  end

  return nil
end

-- the channel you are in (its modifier's name, or "channeling"), or nil. `fresh`: asked outside a
-- command (wind_up, on a frame), where the modifiers kept are the last command's
local function channeling(fresh)
  local mods = not fresh and frame.mods or S.me and U.try(S.me, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local n = U.try(m, "get_name") or ""
    if CHANNEL_SET[n] then
      return n -- the whole name: one under it (a slow on those it hits) isn't yours
    end
  end

  local key = ability_channel()
  if key then
    return key
  end

  local ok, ch = pcall(HERO_LIB.is_channeling_any_ability, S.me)
  return ok and ch == true and "channeling" or nil
end

-- Debug Mode, 0.3 s after a spell key of yours (spellkeys): what each way of reading a cast says
-- then, to find one that knows a channel CHANNEL_MODS doesn't. Of your abilities, those that say
-- anything.
local function cast_state_log()
  local function q(f, ...)
    local ok, v = pcall(f, ...)
    return ok and tostring(v) or "error"
  end

  local parts = {}
  for _, ab in ipairs(U.try(S.me, "get_abilities") or {}) do
    local ch = q(HERO_LIB.is_channeling_ability, ab)
    local delay = q(HERO_LIB.is_ability_in_cast_delay, ab)
    local exec = tostring(U.try(ab, "can_be_executed"))
    if ch == "true" or delay == "true" or (exec ~= "0" and exec ~= "nil") then
      table.insert(parts, ("%s: channel %s, cast delay %s, can_be_executed %s"):format(
        tostring(U.try(ab, "get_name")), ch, delay, exec))
    end
  end

  local st = EModifierState
  U.log("cast state 0.3 s after your spell key: any-channel %s, busy %s, channel known %s; %s",
    q(HERO_LIB.is_channeling_any_ability, S.me),
    tostring(st and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_BUSY_WITH_ACTION)),
    tostring(channeling()), #parts > 0 and table.concat(parts, "; ") or "no ability says anything")
end

-- What you are casting that holds a parry, dash or escape spell back (a reason, for Debug Mode), or
-- nil. `menu`: the switch that lets spells go for it, sp_release by default.
local function casting(cmd, dire, menu)
  local ch = channeling()
  if ch then
    return ch .. ", a channel: never broken"
  end

  if own(menu or "sp_release", dire) then
    return nil
  end

  local off = menu and ", Release Spells for Melee is off" or ", Release Spells is off for it"
  if buttons(cmd) & SPELL_KEYS ~= 0 then
    return "a spell key held" .. off
  end

  for _, ab in ipairs(U.try(S.me, "get_abilities") or {}) do
    local ok, d = pcall(HERO_LIB.is_ability_in_cast_delay, ab)
    if ok and d then
      return (U.try(ab, "get_name") or "a spell") .. " in its cast delay" .. off
    end
  end

  return nil
end

-- reads which of your four spells is winding up (in its cast delay), every command
local function read_wind()
  for i, slot in ipairs(U.SLOTS) do
    local ab = U.try(S.me, "get_ability_by_slot", slot)
    local ok, on = pcall(HERO_LIB.is_ability_in_cast_delay, ab)
    if ab and ok and on then
      wind_slot, wind_name, wind_at = i, U.try(ab, "get_name") or "a spell", S.now
      return
    end
  end

  if abs(S.now - wind_at) >= WIND_GRACE then
    let_go_n = 0
  end
end

-- the spell of yours still winding up: which of your four it is, and its name; or nil
local function winding()
  if abs(S.now - wind_at) < WIND_GRACE then
    return wind_slot, wind_name
  end

  return nil
end

-- Release Spells, for a wind-up whose key is long up: a Fire click lets a charge go early (Power
-- Slash: over 0.13 s on, 9 of 12, 2026-11-24). Its key pressed again never did: still winding up
-- 0.3 s on, 10 of 10 (2026-12-03). A fresh click every other command, yours let go between.
-- Returns the name of the spell being let go, or nil.
-- shortcut: any of your four spells, charge or not; one a click doesn't let go isn't known of.
-- Debug Mode logs each
local function let_go(cmd)
  local i, name = winding()
  if not i then
    return nil
  end

  let_go_n = let_go_n + 1
  if let_go_n == 1 then
    let_go_at = S.now
    if debugging() then
      U.log("dodge: %s winding up, Fire clicked to let it go", name)
    end
  end

  if let_go_n % 2 == 1 then
    cmd:press(CLICK_KEY)
  else
    cmd:release(CLICK_KEY)
  end

  return name
end

-- whether Release Spells may end your cast for this dodge: on for it, and no channel
local function may_release()
  local p = S.dodge
  return not channeling(true) and own("sp_release", p and p.dire or dire_now())
end

-- Seconds the plan waits for your wind-up to be let go (a dash then waits on the wind-up itself).
-- Only with Release Spells on for this dodge, and never for a channel.
local function wind_up()
  if not winding() or not may_release() then
    return 0
  end

  return let_go_n > 0 and math.max(0, RELEASE - abs(S.now - let_go_at)) or RELEASE
end

-- Whether plan `p` is live for Input Control right now: a walk or dash for as long as it steers; a
-- parry or a timed evade spell from SPELL_HOLD before its press.
local function plan_live(p)
  local live = p and p.mode ~= "none"
  if not live then
    return live
  end

  if p.mode ~= "counterspell" and p.mode ~= "spell" then
    return p.path
  end

  local left = p.t and p.t - (S.now - p.at)
  if p.mode == "counterspell" then
    return not p.up and left and left <= (p.lead or tuning.counter_lead) + SPELL_HOLD
      and left > -0.1
  end

  -- a wind-up of yours is let go at once, not at the press: its slash after holds the spell a while.
  -- Not once pressed: the wind-up is then the escape spell's own
  if winding() and not p.cast_at then
    return true
  end

  -- pressed at once, or (as in escape.cast) timed to the hit
  local wait_lead = spell_lead(p)
  return not p.cast_at and (not wait_lead or not left or left <= wait_lead + SPELL_HOLD)
end

-- Debug Mode: a spell key pressed with a dodge planned, held back or not, and why; twice a second
-- at most, as a script held back presses again every command
local function log_spell_key(p, new, raw, cur, live)
  key_told = S.now
  local ctl = ui.sp_block
  local ok, v = false, nil
  if ctl then
    ok, v = pcall(ctl.Get, ctl)
  end

  U.log("dodge: spell key 0x%x pressed in a %s plan: %s (raw keys 0x%x, command 0x%x; plan live " ..
    "%s, dangerous %s, Block Presses reads %s)",
    new, tostring(p.mode), spell_blocked & new ~= 0 and "held back" or "let through", raw, cur,
    tostring(live and true or false), tostring(p.dire), ok and tostring(v) or "error")
end

-- Holds your spell keys back as the menu says, during plan `p`. Returns the name of a wind-up of
-- yours being let go for the dodge, or nil.
local function own_spells(cmd, p)
  -- your keys as you pressed them (`raw`) and as the command has them now (`cur`), either one: a
  -- press can show in the raw keys before the command's
  local cur = buttons(cmd) & SPELL_KEYS
  local raw = U.orig_buttons(cmd) & SPELL_KEYS
  local down = cur | raw
  local new = down & ~spell_seen
  spell_seen = down
  if new ~= 0 then
    frame.spell_key_at = S.now -- for steer's dash: busy after it
  end

  if debugging() then
    if probe_at and S.now >= probe_at then
      probe_at = nil
      cast_state_log()
    elseif new ~= 0 then
      probe_at = S.now + 0.3
    end
  end

  local live = plan_live(p)
  if p then
    p.dire = p.dire or dire_now()
  end

  if live and own("sp_block", p.dire) then
    spell_blocked = spell_blocked | new
  end

  -- nor is a channel's held key let go
  local freeing = live and own("sp_release", p.dire) and not channeling()
  if freeing then
    spell_blocked = spell_blocked | down
  end

  spell_blocked = spell_blocked & down

  if debugging() and p and new ~= 0 and abs(S.now - key_told) > 0.5 then
    log_spell_key(p, new, raw, cur, live)
  end

  -- Released, then taken off the command: the release is for a press another script made with the
  -- button helpers, which a command alone doesn't stop. A script presses again every command, so
  -- its spell goes out once the dodge is over; yours is lost.
  if spell_blocked & cur ~= 0 then
    cmd:release(spell_blocked & cur)
  end

  if spell_blocked ~= 0 then
    U.try(cmd, "clear_button_all_states", spell_blocked)
  end

  -- after the keys are taken off, so its own press stays on. Not for a parry: its tap ends the cast
  return freeing and p.mode ~= "counterspell" and let_go(cmd) or nil
end

return {
  channeling = channeling,
  casting = casting,
  read_wind = read_wind,
  winding = winding,
  may_release = may_release,
  wind_up = wind_up,
  own_spells = own_spells,
}
