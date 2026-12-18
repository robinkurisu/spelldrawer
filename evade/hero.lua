-- Your hero as the dodge reads it: the camera's yaw, your stats and walking speed, what holds you
-- (stunned or rooted), whether you are in the air; and a notice when an escape item goes bad.

local U = require("utils.all")

local CFG = U.CFG
local S = U.state
local abs = math.abs

local WALK_SPEED = require("evade.common").WALK_SPEED

local NOTIFY_GAP = 20 -- seconds between notices while an item stays broken
local WARN_IMAGE = "panorama/images/hud/icon_warning_png.vtex_c" -- a game image file (pak01_dir.vpk)
-- What holds you that has no state that reads: knockdown and the charge drags
local HOLD_NAMES = { "modifier_citadel_knockdown", "modifier_charge_drag_enemy" }

local stale_checked = 0 -- when the items were last looked at
local stale_told = -math.huge -- when you were last told of a broken one

-- the camera's yaw in degrees (the command's view angles when the camera doesn't read), and which
local function camera_yaw(cmd)
  local ok, cam = false, nil
  if utils then
    ok, cam = pcall(utils.get_camera_angles)
  end

  local a = ok and cam or (cmd and U.field(cmd, "viewangles"))
  local yaw = a and tonumber(U.field(a, "yaw"))
  return yaw, ok and cam and "camera" or "viewangles"
end

-- one of your hero's stats (an EStatsType name), or `default` when it doesn't read
local function stat(name, default)
  local id = EStatsType and EStatsType[name]
  local v = id and tonumber(U.try(S.me, "get_scaling_stat", id))
  if not v or v <= 0 then
    v = id and tonumber(U.try(S.me, "get_starting_stat", id))
  end

  return v and v > 0 and v or default
end

-- a speed stat in units/s, or `default_mps` m/s when it doesn't read. Hero speeds read in units/s
-- (EMaxMoveSpeed ~275); one under 50 is taken as m/s
local function speed_stat(name, default_mps)
  local v = stat(name, nil)
  if not v then
    return default_mps * CFG.UNITS_PER_M
  end

  return v < 50 and v * CFG.UNITS_PER_M or v
end

-- whether a modifier name holds you like a stun (HOLD_NAMES)
local function holds_you(name)
  for _, h in ipairs(HOLD_NAMES) do
    if name:find(h, 1, true) then
      return true
    end
  end

  return false
end

-- What holds you where you stand: "stunned" (stunned, asleep, knocked down or dragged: nothing you
-- press goes out), "rooted" (no walk, dash or flight, but a parry or a spell that blocks still
-- goes), or nil. `mods`: your modifiers, when the caller has just read them.
local function pinned(mods)
  local st = EModifierState
  if st and U.try(S.me, "has_any_modifier_state", st.MODIFIER_STATE_STUNNED,
    st.MODIFIER_STATE_IS_ASLEEP) == true then
    return "stunned"
  end

  local rooted = st and U.try(S.me, "has_modifier_state", st.MODIFIER_STATE_IMMOBILIZED) == true
  mods = mods or S.me and U.try(S.me, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local n = U.try(m, "get_name") or ""
    if holds_you(n) then
      return "stunned"
    end

    -- Captivating Read's root (ability_bookworm_aoemagic/areamodifier/root), its state unread
    rooted = rooted or n:sub(-5) == "/root"
  end

  return rooted and "rooted" or nil
end

-- Your walking speed in units/s with the slows on you now, the slow taken off (0 to 0.9), and true
-- when it is the crawl your own cast holds you to: no slow reads for that, so it is the speed steer
-- measured (S.crawl).
-- shortcut: whether the slow reads as a percent (30) or a share (0.3) is unmeasured; over 1 is
-- taken as a percent. Debug Mode's walk line shows it: "slowed, amount unread" means it read 0
-- while slowed
-- shortcut: the crawl is known only once you have moved 0.25 s in that cast, so a plan made sooner
-- is at full speed
local function walk_speed()
  local mv = EModifierValue
  local slow = mv and tonumber(U.try(S.me, "get_sum_modifier_value",
    mv.MODIFIER_VALUE_MOVEMENT_SPEED_SLOW_PERCENT, 0)) or 0
  if slow > 1 then
    slow = slow / 100
  end

  slow = math.min(math.max(slow, 0), 0.9)
  local v = speed_stat("EMaxMoveSpeed", WALK_SPEED) * (1 - slow)
  local c = S.crawl
  if c and c.v and abs(S.now - c.at) < 0.1 and c.v < v then
    return c.v, slow, true
  end

  return v, slow
end

-- whether you are in the air
local function airborne()
  local ok, ground = pcall(HERO_LIB.is_on_ground, S.me)
  return ok and ground == false
end

-- the escape items and spells that can go bad: Counterspell, the evade spells, the debuff removal
-- items (built once at load time)
local WATCHED_ITEMS = {
  { key = "upgrade_counterspell", name = U.COUNTERSPELL.name, image = U.COUNTERSPELL.image },
}
for _, sp in ipairs(U.EVADE_SPELLS) do
  WATCHED_ITEMS[#WATCHED_ITEMS + 1] = sp
end
for _, it in ipairs(U.DISPEL_ITEMS) do
  WATCHED_ITEMS[#WATCHED_ITEMS + 1] = it
end

-- tells you an item has gone bad: a notification with its own icon and a warning badge, and a log
-- line
local function tell_stale(it)
  if Notification then
    pcall(Notification, { primary_text = "Evade: reload scripts to fix " .. it.name .. ".",
      secondary_text = "There was a problem reading your item or spell.",
      primary_image = it.image or WARN_IMAGE, secondary_image = it.image and WARN_IMAGE or nil,
      duration = 8 })
  end

  U.log("dodge: %s no longer answers as an ability; asked you to reload the scripts", it.key)
end

-- An escape spell or item you own that answers its name but nothing an ability does: Umbrella's
-- object for it has gone bad (after hero swaps in a sandbox), and it reads "not ready" for good. A
-- notification asks you to reload the scripts, again every NOTIFY_GAP while it stays broken.
-- Looked for once a second.
local function notify_stale()
  if abs(S.now - stale_checked) < 1 or not S.me then
    return
  end

  stale_checked = S.now
  for _, it in ipairs(WATCHED_ITEMS) do
    local ab = U.find_ability(S.me, it.key)
    if ab and not pcall(HERO_LIB.is_ability_ready, ab) and U.try(ab, "can_be_executed") == nil then
      if abs(S.now - stale_told) < NOTIFY_GAP then
        return
      end

      stale_told = S.now
      tell_stale(it)
      return
    end
  end
end

return {
  camera_yaw = camera_yaw,
  stat = stat,
  speed_stat = speed_stat,
  pinned = pinned,
  walk_speed = walk_speed,
  airborne = airborne,
  notify_stale = notify_stale,
}
