-- Your keys as the dodge reads and sends them: the input bits, the keys a command holds, the Input
-- Control menu, Debug Mode's names for each key you press, and your ping read from the game's ping
-- display (Auto Reaction Time).

local U = require("utils.all")
local ui, debugging = require("menu.controls").ui, require("menu.controls").debugging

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

-- per-frame cache of Input Control dropdown readings (each read crosses the UI under pcall)
local own_cache, own_at = {}, nil

-- Input Control (the menu): whether `menu` (sp_block, sp_release) is on for a dodge, `dire` if what
-- it is from is dangerous. Each is a dropdown: 0 None, 1 Dangerous, 2 Everything. A heavy
-- melee has its own switch, sp_melee_cast (Release Spells for Melee), on or off, read the same.
local function own(menu, dire)
  if own_at ~= S.now then
    own_at, own_cache = S.now, {}
  end

  local key = menu .. (dire and ":1" or ":0")
  local v = own_cache[key]
  if v == nil then
    local ctl = ui[menu]
    local ok, x = false, nil
    if ctl then
      ok, x = pcall(ctl.Get, ctl)
    end
    if not ok or x == nil then
      x = CFG.DEFAULTS[menu]
    end

    v = x == true or x == 2 or x == 1 and dire or false
    own_cache[key] = v
  end

  return v
end

-- Debug Mode: names each key you press yourself (other than moving), to tell which InputBitMask_t
-- bit a game action sends
local function log_presses(cmd)
  if not debugging() or not InputBitMask_t then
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

-- Your ping, from the game's own ping display: the HUD's performance stats (HudPerfStatsBasics, a
-- panel type with no id) show it in their net_basic_ping Label (" 19 ping"), about once a second,
-- only while cl_hud_telemetry_ping_show is on (0 off, 1 only on a poor connection, 2 always).
-- Auto Reaction Time turns it on (2) and leaves it on. It replaces 1.5.7's timing of your shots, whose
-- decode of the bullet net message crashed the game (2026-12-03).
-- seconds of Reaction Time that aren't ping: the next command, your hero speeding up. The default
-- 0.15 s worked at 52 ms ping (2026-12-02); 0.15 + 2 x ping by choice (2026-12-03); the default
-- raised to 0.25 s by choice (2026-12-08), and both back to 0.15 s by choice (2026-12-10),
-- climbing faster than your ping
local REACT_BASE, REACT_SLOPE = 0.15, 2
local REACT_MIN, REACT_MAX = 0.1, 0.5 -- the Reaction Time slider's range: Auto Reaction Time follows up to 175 ms
local READS_KEPT = 10 -- the ping is the median of the last this many readings, so a spike moves it little
local ping_label, reads, read_at = nil, {}, -math.huge
local was_auto = nil -- Auto Reaction Time as the sliders last saw it

-- turns the game's ping display on, so its number updates
local function show_ping()
  local cv = convar and convar.cl_hud_telemetry_ping_show
  if cv and cv:int() ~= 2 then
    cv:int(2)
    U.log("Auto Reaction Time: turned on the game's ping display, to read your ping")
  end
end

-- once a second: the ping display's number into S.ping, the median of the last readings
local function read_ping()
  if not panorama or not U.clock or U.clock() - read_at < 1 then return end
  read_at = U.clock()
  show_ping()
  if not (ping_label and ping_label:is_valid()) then -- a new map builds a new HUD
    local stats = panorama.get_panel_by_panel_type("HudPerfStatsBasics")
    ping_label = stats and stats:find_child_traverse("net_basic_ping")
  end

  -- hidden (the display off), it isn't updated: its number would be stale
  local ms = ping_label and ping_label:is_visible() and tonumber(ping_label:get_text():match("%d+"))
  if not ms then return end
  table.insert(reads, ms / 1000)
  if #reads > READS_KEPT then table.remove(reads, 1) end
  local sorted = { table.unpack(reads) }
  table.sort(sorted)
  S.ping = sorted[(#sorted + 1) // 2]
end

-- Reaction Time from your ping, in the slider's range; nil before a reading
local function measured_react()
  return S.ping and math.max(REACT_MIN, math.min(REACT_MAX, REACT_BASE + REACT_SLOPE * S.ping))
end

-- Hit Buffer from your ping: the 0.40 s default at ~50 ms (guess: 2026-11-13's parries didn't log
-- their ping), at most 0.55 s so a late hit still lands inside the parry's 0.8 s window; nil
-- before a reading
local LEAD_BASE, LEAD_MIN, LEAD_MAX = 0.35, 0.05, 0.55
local function measured_lead()
  return S.ping and math.max(LEAD_MIN, math.min(LEAD_MAX, S.ping + LEAD_BASE))
end

-- a slider moved to `v` (nil: left alone), unless it is already there
local function follow(name, v)
  local ctl = v and ui[name]
  if not ctl then return end
  local ok, now = pcall(ctl.Get, ctl)
  if ok and math.abs(v - (tonumber(now) or 0)) >= 0.005 then
    pcall(ctl.Set, ctl, v)
  end
end

-- once a frame, with Auto Reaction Time on: your ping read, and the Reaction Time and Hit Buffer
-- sliders moved to it
local function sync_react()
  local ctl = ui.sp_react_auto
  local ok, auto = false, nil
  if ctl then
    ok, auto = pcall(ctl.Get, ctl)
  end
  auto = ok and auto == true
  if auto ~= was_auto then
    was_auto = auto
    -- Auto Reaction Time sets them; a drag would be undone
    pcall(ui.sp_react.Disabled, ui.sp_react, auto)
    pcall(ui.sp_parry_lead.Disabled, ui.sp_parry_lead, auto)
  end

  if not auto then return end
  local read_ok, err = pcall(read_ping)
  if not read_ok and debugging() then U.log("Auto Reaction Time: couldn't read your ping: %s", err) end
  follow("sp_react", measured_react())
  follow("sp_parry_lead", measured_lead())
end

return {
  IN = IN,
  DASH_KEY = DASH_KEY,
  PARRY_KEY = PARRY_KEY,
  CLICK_KEY = CLICK_KEY,
  MOVE_KEYS = MOVE_KEYS,
  SPELL_KEYS = SPELL_KEYS,
  PARRY_CONFLICT = PARRY_CONFLICT,
  buttons = buttons,
  key_names = key_names,
  axes = axes,
  own = own,
  log_presses = log_presses,
  sync_react = sync_react,
}
