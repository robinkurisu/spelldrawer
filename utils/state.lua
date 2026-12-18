-- U.state: the runtime state every module shares, and tick, which keeps its clock.

local U = require("utils.base")

U.state = { -- mutable runtime state shared across subsystems:
  now = 0, -- this frame's game time
  prev_now = 0, -- the last frame's
  me = nil, -- your hero
  pawns = {}, -- every hero on the map, refreshed every scan
  events = {}, -- particles seen through the particle callbacks, by index
  groups = {}, -- detected spell casts (last scan's groups + instant shots, kept for CLEAR_DELAY)
  holders = {}, -- pawns that have each spell, refreshed every scan
  pawn_ids = {}, -- pawn handle -> its hero id, once read; dropped every scan
  next_scan = 0, -- when the next scan is due
  rt = 0, -- seconds of frame time; curtime only advances per tick, too coarse to time samples
  zones = {}, -- danger areas built this frame, for the dodge (draw/ and simulator/ fill it in on_frame)
  dodge = nil, -- the dodge's current plan: cells looked at, safe spot and path
  parry = nil, -- the dodge's last Counterspell parry, { from, to } in S.now
  counter_blocked = nil, -- S.now Counterspell last blocked a spell (its modifier_active came on you)
  recent = {}, -- Debug Mode: what enemy heroes did lately (detect's note_recent), listed before a big hit
  targeted = {}, -- spell id -> S.now its `target_particles` tell was last seen: it is aimed at you
  melee = nil, -- enemy handle -> pending heavy melee / guardian hit, for Auto Parry
  evade_cmd = nil, -- the command evade just cast an escape/parry on (so dispel yields that tick)
  prof_add = nil, -- profiler sink while Profile is on, nil otherwise
}

-- The frame's game time. curtime restarts on each map: timers and state keyed to the old clock are
-- dropped (a mark kept from the last match had every spell in the next count as aimed at you).
function U.tick(now)
  local S = U.state
  S.now = now
  if now < S.prev_now then
    S.next_scan = 0
    S.groups, S.targeted, S.events, S.zones = {}, {}, {}, {}
    S.melee = nil
  end

  S.prev_now = now
end
