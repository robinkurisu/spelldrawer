-- Shared state of the dodge: the Tuning sliders as read this frame, what this frame found (the
-- areas, your run, your modifiers), the grid's size, and small helpers both sides use.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG, S = U.CFG, U.state

local CELL = 40 -- grid step, units (about a metre)
local REACH = 14 -- cells searched each way, so a safe spot at most ~14 m off
local KNEE = 40 -- wall traces run this far above the floor, over steps and curbs
local HULL = CFG.HERO_R -- about half a hero's width
local WALK_SPEED = 7 -- m/s, when your hero's EMaxMoveSpeed doesn't read

local tuning = { -- the Tuning card's sliders (Evade tab), read once a frame by plan.update:
  margin = CFG.DEFAULTS.sp_margin * CFG.UNITS_PER_M, -- units kept from an area's edge
  react = CFG.DEFAULTS.sp_react, -- seconds from deciding to the move taking hold, plus `frame.wind`
  replan = CFG.DEFAULTS.sp_replan, -- seconds between searches while dodging (Path Refresh)
  dodge_gap = CFG.DEFAULTS.sp_dodge_gap, -- seconds after a dodge ends before another starts
  counter_lead = CFG.DEFAULTS.sp_parry_lead, -- seconds before the hit the parry is tapped
  parry_lag = 0.05, -- seconds from a parry tap to its modifier on you (0.05-0.35)
  ping = 0, -- ping as displayed by the game, seconds, recent high reading (plan.lua); 0 in the sandbox
}

local frame = { -- what this frame found:
  zones = {}, -- the drawn areas to leave (S.zones less the spells cast at you)
  targets = {}, -- the spells cast at you ("target"): no spot is out of those, only a block helps
  aside = {}, -- areas left be, Circles unguarded (big ring outside of, Burrow's before `prep`)
  low_health = false, -- whether your health is low enough for levels 3 and 4 to count one higher
  wind = 0, -- seconds a wind-up of yours still takes to let go (Release Spells), counted into `react`
  shielded = nil, -- while a parry holds: when it lets an area with no hit time of its own take you
  motion = nil, -- your run, from where you were ~0.1 s ago (get_velocity reads in local space)
  track = nil, -- where you were then
  last_dash = nil, -- where the last dash was tapped from and to, until it is checked
  mods = nil, -- your modifiers, as steer read them for the command it is on
  melee_tap = -math.huge, -- when a heavy melee's parry was last tapped
  crawl = nil, -- measured crawl speed while your own cast slows you (steer -> hero.walk_speed)
  spell_key_at = -math.huge, -- when you last pressed a spell key of yours (casting -> steer.try_dash)
}

-- Per-frame cache of menu readings: the same tick can ask dozens of times, and each read crosses
-- the UI boundary under pcall. A new game-time tick reads them again.
local NIL = {}
local cache_at, val_cache, ticked_cache = nil, {}, {}
local function fresh_cache()
  if cache_at ~= S.now then
    cache_at, val_cache, ticked_cache = S.now, {}, {}
  end
end

local function read_ctl(ctl)
  if not ctl then return nil end
  fresh_cache()
  local v = val_cache[ctl]
  if v == nil then
    local ok, x = pcall(ctl.Get, ctl)
    if ok and x ~= nil then v = x else v = NIL end
    val_cache[ctl] = v
  end

  if v == NIL then return nil end
  return v
end

-- whether `item` is ticked in the multi-select `menu` (its ui key); unreadable counts as on
local function ticked(menu, item)
  fresh_cache()
  local per = ticked_cache[menu]
  if not per then
    per = {}
    ticked_cache[menu] = per
  end

  -- `item or false`, not `item == nil and false or item`: that folds back to a nil item
  -- (`false or nil` is nil) and dies on `per[nil] = v` — table index is nil, which killed
  -- every dodge plan (no Counterspell) while a target zone was drawn (Lash's lock-on)
  local key = item or false
  local v = per[key]
  if v == nil then
    local ctl = ui[menu]
    if not ctl then
      v = true
    else
      local ok, on = pcall(ctl.Get, ctl, item)
      v = not ok or on ~= false
    end

    per[key] = v
  end

  return v
end

-- a Tuning slider's value, or `default` when it doesn't read
local function tuned(k, default)
  return tonumber(read_ctl(ui[k])) or default
end

-- Input Control (the menu): whether `menu` (sp_block, sp_release, sp_melee_cast) is on for a dodge,
-- `dire` if what it is from is dangerous. Dropdown: 0 None, 1 Dangerous, 2 Everything.
local function own(menu, dire)
  local x = read_ctl(ui[menu])
  if x == nil then x = CFG.DEFAULTS[menu] end
  return x == true or x == 2 or x == 1 and dire or false
end

-- the danger floor of each "Use On" choice: 0 Off, 1 Everything (nil), 2 Dangerous, 3 Extreme
local USE_ON = { [2] = 4, [3] = 5 }

local function read_use(sp)
  return tonumber(read_ctl(sp.use_ui)) or false
end

local function use_off(sp)
  return read_use(sp) == 0
end

local function use_floor(sp)
  local i = read_use(sp)
  if i == false then return sp.danger end
  return USE_ON[i]
end

local function move_floor(k)
  local i = tuned(k, CFG.DEFAULTS[k])
  return i ~= 0 and (USE_ON[i] or 1)
end

local function secs(t)
  return t and ("%.2f s"):format(t) or "no hit time"
end

-- how much of the way from `a` to `b` a trace clears; a failed trace counts as blocked (0)
local function fraction(a, b, world)
  return U.trace_fraction(a, b, nil, world) or 0
end

-- Whether an escape spell plan `p` waits for the hit before pressing, and the lead time it presses at
local function spell_lead(p)
  local sp = p.spell
  if not (sp.lead or (p.targeted or sp.block or sp.timed) and not sp.up) then
    return nil
  end

  return sp.cast + (sp.lead or math.min(tuning.counter_lead, sp.dur / 2))
end

return {
  CELL = CELL,
  REACH = REACH,
  KNEE = KNEE,
  HULL = HULL,
  WALK_SPEED = WALK_SPEED,
  tuning = tuning,
  frame = frame,
  ticked = ticked,
  tuned = tuned,
  own = own,
  use_floor = use_floor,
  use_off = use_off,
  move_floor = move_floor,
  secs = secs,
  fraction = fraction,
  spell_lead = spell_lead,
}
