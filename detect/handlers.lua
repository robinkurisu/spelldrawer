-- Spell detection: finds enemy casts from particles, modifiers, animation clips, sounds and
-- bullets, groups them one per cast in S.list, and predicts where each one lands. Drawing and
-- Evade read S.list.
--
-- Per frame, spelldrawer.lua calls scan, then track_modifiers, then track_projectiles. The
-- game's callbacks call the others.
--
-- Names in backticks (`windup`, `echo`, ...) are fields of a spell entry in spells/ (spells/all.lua).
--
-- detect/
--   handlers.lua   this file: what spelldrawer.lua calls
--   scan.lua       the periodic scan that rebuilds the groups
--   modifiers.lua  the per-frame modifier poll and charges
--   track.lua      per-frame following of shots, dashes, arcs and dives
--   particles.lua  particle and modifier callbacks
--   clips.lua      animation clip and sound callbacks
--   bullets.lua    the bullet callback
--   casts.lua      starting a cast from a clip, sound or mark
--   groups.lua     one group per cast
--   caster.lua     which spell something is, and who cast it
--   predict.lua    landing geometry
--   debuglog.lua   what Debug Mode logs
--   common.lua     small shared helpers

local scan = require("detect.scan")
local modifiers = require("detect.modifiers")
local track = require("detect.track")
local particles = require("detect.particles")
local clips = require("detect.clips")
local bullets = require("detect.bullets")

return {
  scan = scan.scan,
  track_modifiers = modifiers.track_modifiers,
  track_projectiles = track.track_projectiles,
  track_particle = particles.track_particle,
  update_particle = particles.update_particle,
  destroy_particle = particles.destroy_particle,
  track_modifier_add = particles.track_modifier_add,
  track_bullet = bullets.track_bullet,
  track_animation = clips.track_animation,
  track_sound = clips.track_sound,
}
