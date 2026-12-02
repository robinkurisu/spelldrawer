-- Small helpers every detect module uses: menu switches, Debug Mode, who a hero is to you.

local U = require("utils.all")
local ui = require("menu.controls").ui

local S = U.state
local try = U.try
local field = U.field
local handle = U.handle
local log = U.log

local PAWN = "C_CitadelPlayerPawn"

-- whether the spell is detected: always, unless it has a `ui` that says no (the harness's, to
-- test one spell alone; the menu's Dodge list only decides walking and dashing, 2026-11-30)
local function enabled(s)
  return not s.ui or s.ui:Get(s.name)
end

-- whether Debug Mode is on
local function debugging()
  return ui.sp_debug:Get()
end

-- at most one line every 0.5 s
local function log_throttled(msg, ...)
  if not debugging() or S.now - S.last_log < 0.5 then
    return
  end

  S.last_log = S.now
  log(msg, ...)
end

-- whether `e` is a hero (a player pawn)
local function is_hero(e)
  return try(e, "get_class_name") == PAWN
end

-- whether hero `p` is on the other team: not you, not an ally
local function is_enemy(p)
  return handle(p) ~= handle(S.me) and HERO_LIB.is_same_team(S.me, p) ~= true
end

-- `p` as the log names him: "you", "an ally" or "an enemy"
local function who(p)
  if handle(p) == handle(S.me) then
    return "you"
  end

  if HERO_LIB and HERO_LIB.is_same_team(S.me, p) == true then
    return "an ally"
  end

  return "an enemy"
end

-- the key of a spell's group on a hero (see modifier_group)
local function mod_key(s, pawn)
  return s.id .. ":mod" .. tostring(handle(pawn))
end

-- a sound event's name, nil when it doesn't read
local function sound_name(ev)
  local ok, name = pcall(sound.name, field(ev, "soundevent_hash"))
  if ok and type(name) == "string" then
    return name
  end

  return nil
end

return {
  enabled = enabled,
  debugging = debugging,
  log_throttled = log_throttled,
  is_hero = is_hero,
  is_enemy = is_enemy,
  who = who,
  mod_key = mod_key,
  sound_name = sound_name,
}
