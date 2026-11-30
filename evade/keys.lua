-- Your keys as the dodge reads and sends them: the input bits, the keys a command holds, the Input
-- Control menu, and Debug Mode's names for each key you press.

local U = require("spelldrawer_util")
local ui = require("spelldrawer_menu").ui

local CFG = U.CFG

local IN = InputBitMask_t or { -- the input bits, when the game doesn't give them
  IN_FORWARD = 8,
  IN_BACK = 16,
  IN_MOVELEFT = 512,
  IN_MOVERIGHT = 1024,
  IN_INNATE_1 = 17592186044416,
  IN_ABILITY_HELD = 4398046511104,
  IN_ATTACK = 1,
  IN_ATTACK2 = 2048,
  IN_RELOAD = 8192,
  IN_ABILITY1 = 8589934592,
  IN_ABILITY2 = 17179869184,
  IN_ABILITY3 = 34359738368,
  IN_ABILITY4 = 68719476736,
}

local DASH_KEY = IN.IN_INNATE_1 -- Deadlock's dash: Shift sends IN_INNATE_1, not IN_SPEED
local PARRY_KEY = IN.IN_ABILITY_HELD -- the parry (F), the bit Better parry sends
local CLICK_KEY = IN.IN_ATTACK -- your left click, which confirms a spell whose key only brings up its marker
local MOVE_KEYS = IN.IN_FORWARD | IN.IN_BACK | IN.IN_MOVELEFT | IN.IN_MOVERIGHT
local SLOT_KEYS = { IN.IN_ABILITY1, IN.IN_ABILITY2, IN.IN_ABILITY3, IN.IN_ABILITY4 }
local SPELL_KEYS = IN.IN_ABILITY1 | IN.IN_ABILITY2 | IN.IN_ABILITY3 | IN.IN_ABILITY4
-- a parry won't go while attacking, reloading or casting, so those are let go for it (your spell
-- keys only with Release Spells on)
local PARRY_CONFLICT = IN.IN_ATTACK | IN.IN_ATTACK2 | IN.IN_RELOAD | SPELL_KEYS

local seen_down = 0 -- the keys you held down last command, for Debug Mode's names

-- the keys the command holds down
local function buttons(cmd)
  return math.tointeger(cmd:get_buttons_down_mask()) or 0
end

-- movement keys as letters, for Debug Mode lines
local function key_names(mask)
  return (mask & IN.IN_FORWARD ~= 0 and "W" or "") .. (mask & IN.IN_MOVELEFT ~= 0 and "A" or "")
    .. (mask & IN.IN_BACK ~= 0 and "S" or "") .. (mask & IN.IN_MOVERIGHT ~= 0 and "D" or "")
end

-- forward/back and left/right of a set of movement keys, each -1, 0 or 1
local function axes(keys)
  return (keys & IN.IN_FORWARD ~= 0 and 1 or 0) - (keys & IN.IN_BACK ~= 0 and 1 or 0),
    (keys & IN.IN_MOVELEFT ~= 0 and 1 or 0) - (keys & IN.IN_MOVERIGHT ~= 0 and 1 or 0)
end

-- Input Control (the menu): whether `menu` (sp_block, sp_release) is on for a dodge, `dire` if what
-- it is from is dangerous. Each is a dropdown: 0 None, 1 Only Dangerous, 2 Everything. A heavy
-- melee has its own switch, sp_melee_cast (Release Spells for Melee), on or off, read the same.
local function own(menu, dire)
  local ok, v = pcall(function() return ui[menu]:Get() end)
  if not ok or v == nil then
    v = CFG.DEFAULTS[menu]
  end

  return v == true or v == 2 or v == 1 and dire or false
end

-- Debug Mode: names each key you press yourself (other than moving), to tell which InputBitMask_t
-- bit a game action sends
local function log_presses(cmd)
  if not ui.sp_debug:Get() or not InputBitMask_t then
    return
  end

  local down = math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0
  local new = down & ~seen_down & ~MOVE_KEYS
  seen_down = down
  if new == 0 then
    return
  end

  local names = {}
  for name, bit in pairs(InputBitMask_t) do
    bit = math.tointeger(bit)
    if bit and bit > 0 and new & bit == bit then
      table.insert(names, name)
    end
  end

  table.sort(names)
  U.log("you pressed %s (0x%x)", table.concat(names, " "), new)
end

return {
  IN = IN,
  DASH_KEY = DASH_KEY,
  PARRY_KEY = PARRY_KEY,
  CLICK_KEY = CLICK_KEY,
  MOVE_KEYS = MOVE_KEYS,
  SLOT_KEYS = SLOT_KEYS,
  SPELL_KEYS = SPELL_KEYS,
  PARRY_CONFLICT = PARRY_CONFLICT,
  buttons = buttons,
  key_names = key_names,
  axes = axes,
  own = own,
  log_presses = log_presses,
}
