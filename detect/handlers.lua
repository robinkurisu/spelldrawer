-- Spell detection: finds enemy casts from particles, modifiers, animation clips, sounds and
-- bullets, groups them one per cast in S.groups, and predicts where each one lands. Drawing and
-- Evade read S.groups.
--
-- Per frame, spelldrawer.lua calls scan, then track_modifiers, then track_projectiles. The
-- game's callbacks call the others.
--
-- Names in backticks (`windup`, `echo`, ...) are fields of a spell entry in spells/ (spells/all.lua).
--
-- detect/
--   handlers.lua   this file: what spelldrawer.lua calls
--   scan.lua       the periodic scan and per-frame modifier poll
--   track.lua      per-frame following of shots, dashes, arcs and dives
--   particles.lua  particle and modifier callbacks
--   events.lua     bullet, clip, sound and cast-starter callbacks
--   groups.lua     one group per cast
--   caster.lua     which spell something is, and who cast it
--   predict.lua    landing geometry
--   debuglog.lua   what Debug Mode logs

local scan = require("detect.scan")
local track = require("detect.track")
local particles = require("detect.particles")
local events = require("detect.events")

return {
  scan = scan.scan,
  track_modifiers = scan.track_modifiers,
  track_projectiles = track.track_projectiles,
  track_particle = particles.track_particle,
  update_particle = particles.update_particle,
  destroy_particle = particles.destroy_particle,
  track_modifier_add = particles.track_modifier_add,
  track_bullet = events.track_bullet,
  track_animation = events.track_animation,
  track_sound = events.track_sound,
}
