-- Your spell keys during a dodge (Input Control): a spell with a cast time roots you in the area,
-- and a parry, dash or evade spell pressed into one never goes. Block Presses: a spell key you
-- press then is swallowed, and stays so until you let it go. Release Spells: one you held from
-- before is let go and swallowed the same. Each for every dodge, or only one from a dangerous
-- spell.
-- shortcut: all four spell keys, whether or not the spell roots you; a per-spell list once it
-- annoys. A wind-up already under way isn't ended by either, and a heavy melee's parry isn't
-- covered

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

local S = U.state
local abs = math.abs

local tuning = require("evade.common").tuning
local dire_now = require("evade.zones").dire_now
local SPELL_KEYS = require("evade.keys").SPELL_KEYS
local buttons = require("evade.keys").buttons
local own = require("evade.keys").own
local channeling = require("evade.casting").channeling
local cast_state_log = require("evade.casting").cast_state_log
local let_go = require("evade.casting").let_go
local winding = require("evade.casting").winding

local SPELL_HOLD = 0.15 -- past the ~0.1 s after your own click in which a parry tap brought none up

local spell_seen = 0 -- your spell keys down last command
local spell_blocked = 0 -- your spell keys being held back
local probe_at = nil -- Debug Mode: when cast_state_log is due
local key_told = -math.huge -- Debug Mode: when a spell key was last told of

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
  local sp = p.spell
  local waits = sp.lead or (p.targeted or sp.block or sp.timed) and not sp.up
  return not p.cast_at and (not waits or not left
    or left <= sp.cast + (sp.lead or math.min(tuning.counter_lead, sp.dur / 2)) + SPELL_HOLD)
end

-- Debug Mode: a spell key pressed with a dodge planned, held back or not, and why; twice a second
-- at most, as a script held back presses again every command
local function log_spell_key(p, new, raw, cur, live)
  key_told = S.now
  local ok, v = pcall(function() return ui.sp_block:Get() end)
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
  local raw = (math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0) & SPELL_KEYS
  local down = cur | raw
  local new = down & ~spell_seen
  spell_seen = down
  if new ~= 0 then
    S.spell_key_at = S.now -- for steer's dash: busy after it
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
  own_spells = own_spells,
}
