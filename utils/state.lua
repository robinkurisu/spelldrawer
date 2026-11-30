-- U.state: the runtime state every module shares, and tick, which keeps its clock.

local U = require("utils.base")

U.state = { -- mutable runtime state shared by every module:
  now = 0, -- this frame's game time
  prev_now = 0, -- the last frame's
  me = nil, -- your hero
  list = {}, -- groups to draw this frame
  events = {}, -- particles seen through the particle callbacks, by index
  groups = {}, -- last scan's groups, kept for CLEAR_DELAY
  holders = {}, -- pawns that have each spell, refreshed every scan
  near = {}, -- pawn handle -> whether the last scan had it in range
  pawn_ids = {}, -- pawn handle -> its hero id, once read; dropped every scan
  next_scan = 0, -- when the next scan is due
  shot_n = 0, -- counter for bullet-fired shot group keys
  rt = 0, -- seconds of frame time; curtime only advances per tick, too coarse to time samples
  last_log = 0, -- when a throttled log line was last written
  zones = {}, -- danger areas drawn this frame, for the dodge (draw/ fills it)
  dodge = nil, -- the dodge's current plan: cells looked at, safe spot and path
  sims = {}, -- the Spell Simulator's spells in the air
  parry = nil, -- the dodge's last Counterspell parry, { from, to, cooldown } in S.now, for the simulator
  counter_until = nil, -- Counterspell held down by the simulator after a simulated block, until this S.now
  counter_blocked = nil, -- S.now Counterspell last blocked a spell (its modifier_active came on you)
  recent = {}, -- Debug Mode: what enemy heroes did lately (detect's note_recent), listed before a big hit
  targeted = {}, -- spell id -> S.now its `target_particles` tell was last seen: it is aimed at you
}

-- The frame's game time. curtime restarts on each map: timers and state keyed to the old clock are
-- dropped (a mark kept from the last match had every spell in the next count as aimed at you).
function U.tick(now)
  local S = U.state
  S.now = now
  if now < S.prev_now then
    S.next_scan, S.last_log = 0, 0
    S.groups, S.targeted, S.events = {}, {}, {}
  end

  S.prev_now = now
end
