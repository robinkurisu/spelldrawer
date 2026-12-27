-- The shared table every utils file adds to (U, returned by utils/all.lua): logging, profiling
-- clock, short particle names, and the runtime state every module shares (U.state, tick).
-- The util files call each other through U, so one replaced on it (as a test does) is the one
-- they all use.

local fmt = string.format

local U = {}

U.SCRIPT = "Evade" -- the script's name, in front of every log line
U.fmt = fmt
U.clock = chronos and chronos.nanotime or os and os.clock -- Profile's clock, in seconds

U.state = { -- mutable runtime state shared across subsystems:
  now = 0, -- this frame's game time
  prev_now = 0, -- the last frame's
  me = nil, -- your hero
  debug = false, -- Debug Mode switch, refreshed once a frame in on_frame
  pawns = {}, -- every hero on the map, refreshed every scan
  events = {}, -- particles seen through the particle callbacks, by index
  groups = {}, -- detected spell casts (last scan's groups + instant shots, kept for CLEAR_DELAY)
  holders = {}, -- pawns that have each spell, refreshed every scan
  pawn_ids = {}, -- pawn handle -> its hero id, once read; dropped every scan
  next_scan = 0, -- when the next scan is due
  rt = 0, -- seconds of frame time; curtime only advances per tick, too coarse to time samples
  zones = {}, -- danger areas built this frame, for the dodge (draw/ and simulator/ fill it in on_frame)
  ---@type table?
  dodge = nil, -- the dodge's current plan: cells looked at, safe spot and path
  ---@type { from: number, to: number }?
  parry = nil, -- the dodge's last Counterspell parry, { from, to } in S.now
  counter_blocked = nil, -- S.now Counterspell last blocked a spell (its modifier_active came on you)
  recent = {}, -- Debug Mode: what enemy heroes did lately (detect's note_recent), listed before a big hit
  targeted = {}, -- spell id -> S.now its `target_particles` tell was last seen: it is aimed at you
  melee = nil, -- enemy handle -> pending heavy melee / guardian hit, for Auto Parry
  evade_cmd = nil, -- the command evade just cast an escape/parry on (so dispel yields that tick)
  prof_add = nil, -- profiler sink while Profile is on, nil otherwise
  hud_feed = {}, -- recent Evade/Dispel action notices for the HUD status pill
}

-- The frame's game time. curtime restarts on each map: timers and state keyed to the old clock are
-- dropped (a mark kept from the last match had every spell in the next count as aimed at you).
function U.tick(now)
  local S = U.state
  S.now = now
  if now < S.prev_now then
    S.next_scan = 0
    S.groups, S.targeted, S.events, S.zones, S.hud_feed = {}, {}, {}, {}, {}
    S.melee = nil
  end

  S.prev_now = now
end

-- pushes a short-lived status notice for hud/status.lua (`kind`: "parry", "counterspell", "spell",
-- "dash", "dispel", "warn"); deduplicated while the same notice was just posted
function U.hud_note(kind, label, detail, image)
  local feed, rt = U.state.hud_feed, U.state.rt
  local top = feed[#feed]
  if top and top.kind == kind and top.label == label and top.detail == detail
    and math.abs(rt - top.rt) < 0.6 then
    top.rt = rt
    return
  end

  feed[#feed + 1] = { kind = kind, label = label, detail = detail, image = image, rt = rt }
  if #feed > 6 then table.remove(feed, 1) end
end

-- a line in the log: the script's name and the game time, then `f` formatted with the rest
function U.log(f, ...)
  print(fmt("[%s %.2f] ", U.SCRIPT, U.state.now) .. fmt(f, ...))
end

local failed_at = {} -- step -> the game time its failure was last logged

-- A step's pcall result (`ok`, `err`): a failure is logged as "<what> error: ...", at most once a
-- second for each `what`, as the steps run every frame or command and logging costs frames. Debug
-- Mode or not: the dodge plans on what they find, so a failure is a spell not dodged.
function U.report(what, ok, err)
  local now = U.state.now
  -- abs: curtime restarts on each map
  if ok or failed_at[what] and math.abs(now - failed_at[what]) < 1 then
    return
  end

  failed_at[what] = now
  U.log("%s error: %s", what, err)
end

-- a particle's name without its folder and extension, its last 34 characters at most
function U.short_name(s)
  s = tostring(s or "?"):gsub("^particles/", ""):gsub("%.vpcf$", "")
  return #s > 34 and s:sub(#s - 33) or s
end

return U
