-- Your keys as the dodge reads and sends them: the input bits, the keys a command holds, and Debug
-- Mode's names for each key you press.

local U = require("utils.all")
local debugging = require("menu.controls").debugging

local IN = InputBitMask_t or { -- the input bits, when the game doesn't give them
  IN_FORWARD = 8,
  IN_BACK = 16,
  IN_MOVELEFT = 512,
  IN_MOVERIGHT = 1024,
  IN_JUMP = 2,
  IN_DUCK = 4,
  IN_INNATE_1 = 17592186044416,
  IN_ABILITY_HELD = 4398046511104,
  IN_ATTACK = 1,
  IN_ATTACK2 = 2048,
  IN_RELOAD = 8192,
  IN_ABILITY1 = 8589934592,
  IN_ABILITY2 = 17179869184,
  IN_ABILITY3 = 34359738368,
  IN_ABILITY4 = 68719476736,
  IN_ITEM1 = 137438953472,
  IN_ITEM2 = 274877906944,
  IN_ITEM3 = 549755813888,
  IN_ITEM4 = 1099511627776,
  IN_ITEM5 = 2199023255552,
}

local DASH_KEY = IN.IN_INNATE_1 -- Deadlock's dash: Shift sends IN_INNATE_1, not IN_SPEED
local PARRY_KEY = IN.IN_ABILITY_HELD -- the parry (F), the bit Better parry sends
local CLICK_KEY = IN.IN_ATTACK -- your left click, which confirms a spell whose key only brings up its marker
local MOVE_KEYS = IN.IN_FORWARD | IN.IN_BACK | IN.IN_MOVELEFT | IN.IN_MOVERIGHT
local SPELL_KEYS = IN.IN_ABILITY1 | IN.IN_ABILITY2 | IN.IN_ABILITY3 | IN.IN_ABILITY4
local ITEM_KEYS = (IN.IN_ITEM1 or 0) | (IN.IN_ITEM2 or 0) | (IN.IN_ITEM3 or 0)
  | (IN.IN_ITEM4 or 0) | (IN.IN_ITEM5 or 0)
local PARRY_CONFLICT = IN.IN_ATTACK | IN.IN_ATTACK2 | IN.IN_RELOAD | SPELL_KEYS
-- action keys that can cancel an invulnerable escape (Enchanter's Satchel, Ethereal Shift, Cube)
-- early before the dodged hit passes
local ESCAPE_LOCK_KEYS = PARRY_CONFLICT | (IN.IN_JUMP or 0) | (IN.IN_DUCK or 0)
  | DASH_KEY | PARRY_KEY | ITEM_KEYS

local seen_down = 0 -- the keys you held down last command, for Debug Mode's names

local function buttons(cmd)
  return math.tointeger(cmd:get_buttons_down_mask()) or 0
end

local function key_names(mask)
  return (mask & IN.IN_FORWARD ~= 0 and "W" or "") .. (mask & IN.IN_MOVELEFT ~= 0 and "A" or "")
    .. (mask & IN.IN_BACK ~= 0 and "S" or "") .. (mask & IN.IN_MOVERIGHT ~= 0 and "D" or "")
end

local function axes(keys)
  return (keys & IN.IN_FORWARD ~= 0 and 1 or 0) - (keys & IN.IN_BACK ~= 0 and 1 or 0),
    (keys & IN.IN_MOVELEFT ~= 0 and 1 or 0) - (keys & IN.IN_MOVERIGHT ~= 0 and 1 or 0)
end

-- Debug Mode: names each key you press yourself (other than moving)
local function log_presses(cmd)
  if not debugging() or not InputBitMask_t then return end

  local down = U.orig_buttons(cmd)
  local new = down & ~seen_down & ~MOVE_KEYS
  seen_down = down
  if new == 0 then return end

  local names = {}
  for name, bit in pairs(InputBitMask_t) do
    local b = math.tointeger(bit)
    if b and b > 0 and new & b == b then names[#names + 1] = name end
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
  SPELL_KEYS = SPELL_KEYS,
  ITEM_KEYS = ITEM_KEYS,
  PARRY_CONFLICT = PARRY_CONFLICT,
  ESCAPE_LOCK_KEYS = ESCAPE_LOCK_KEYS,
  buttons = buttons,
  key_names = key_names,
  axes = axes,
  log_presses = log_presses,
}
