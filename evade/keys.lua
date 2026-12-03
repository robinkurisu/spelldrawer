-- Your keys as the dodge reads and sends them: the input bits, the keys a command holds, the Input
-- Control menu, Debug Mode's names for each key you press, and your delay measured from your
-- commands (Auto Reaction Time and Set from Latency).

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local S = U.state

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

-- Your delay, measured as ezEvade's PingTester did but from your own shots, with no test move: the
-- server's message for a bullet you fired carries the random_seed of the command that fired it, so
-- the time from building that command to the message is your latency. In matches (2026-12-02)
-- every shot matched: 51-55 ms at a 52 ms scoreboard ping, and 112-128 ms with spikes to 195 in another.
local BULLET_MSG = 450 -- the server's net message for a bullet fired: shooter_entity, seed
local SEEDS_KEPT = 256 -- commands remembered, about 8 s of them
local SHOTS_KEPT = 10 -- the delay is the median of the last this many shots, so a spike moves it little
-- seconds of Reaction Time that aren't ping: the next command, your hero speeding up. The default
-- 0.15 s worked at 52 ms ping (2026-12-02), so 0.10 + ping gives it back there
local REACT_BASE = 0.10
local REACT_MIN, REACT_MAX = 0.1, 0.5 -- the Reaction Time slider's range: Auto follows up to 400 ms
local sent, seeds, shots = {}, {}, {} -- seed -> when its command was built; seeds, oldest first; delays
local shot_at = -math.huge -- S.now at the last shot: curtime restarts on each map
local shown, was_auto = nil, nil -- what the button and slider last showed

-- every command: when it was built, by its seed
local function note_command(cmd)
  local seed = U.clock and cmd.random_seed
  if not seed then return end
  if not sent[seed] then seeds[#seeds + 1] = seed end
  sent[seed] = U.clock()
  if #seeds > SEEDS_KEPT then sent[table.remove(seeds, 1)] = nil end
end

local function field(json, key)
  return tonumber(json:match('"' .. key .. '"%s*:%s*"?(%-?%d+)'))
end

-- a net message from the server: a bullet of yours times the command that fired it into S.delay
local function note_net_message(id, msg)
  if id ~= BULLET_MSG or not U.clock or not protobuf then return end
  local json = protobuf.decodeToJSONfromObject(msg)
  if field(json, "shooter_entity") ~= U.try(S.me, "get_index") then return end
  local t = sent[field(json, "seed")]
  if not t then return end
  if S.now < shot_at then shots = {} end -- a new map: the last one's server may have been another
  shot_at = S.now
  table.insert(shots, U.clock() - t)
  if #shots > SHOTS_KEPT then table.remove(shots, 1) end
  local sorted = { table.unpack(shots) }
  table.sort(sorted)
  S.delay = sorted[(#sorted + 1) // 2]
end

-- Reaction Time from the measured delay, in the slider's range; nil before your first shot
local function measured_react()
  return S.delay and math.max(REACT_MIN, math.min(REACT_MAX, S.delay + REACT_BASE))
end

-- once a frame: the delay on the Set from Latency button, and Auto Reaction Time moving the slider
local function sync_react()
  local ms = S.delay and math.floor(S.delay * 1000 + 0.5)
  if ms ~= shown then
    shown = ms
    pcall(ui.sp_react_ping.ForceLocalization, ui.sp_react_ping,
      ms and ("Set from Latency (%d ms)"):format(ms) or "Set from Latency (shoot to measure)")
  end

  local ok, auto = pcall(function() return ui.sp_react_auto:Get() end)
  auto = ok and auto == true
  if auto ~= was_auto then
    was_auto = auto
    pcall(ui.sp_react.Disabled, ui.sp_react, auto) -- Auto sets it; a drag would be undone
  end

  local react = auto and measured_react()
  local ok2, now = pcall(function() return ui.sp_react:Get() end)
  if react and ok2 and math.abs(react - (tonumber(now) or 0)) >= 0.005 then
    pcall(ui.sp_react.Set, ui.sp_react, react)
  end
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
  note_command = note_command,
  note_net_message = note_net_message,
  measured_react = measured_react,
  sync_react = sync_react,
}
