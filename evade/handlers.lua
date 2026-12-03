-- The dodge: while you stand in a drawn danger area (S.zones, which the drawing fills each frame),
-- it plans a way out (update, once a frame, into S.dodge) and carries it out with your keys (steer,
-- every command): a walk, a dash, your hero's escape spell, or a Counterspell parry.
--
-- Names in backticks (`lingers`, `block`, ...) are fields of a danger area (draw/common.lua's zone)
-- or of an escape spell (U.EVADE_SPELLS).
--
-- evade/
--   handlers.lua   this file: what spelldrawer.lua calls
--   plan.lua       update: the plan, step by step, and the give-up loop
--   steer.lua      steer: the plan's keys, every command
--   zones.lua      which areas count, their danger, and when they hit you
--   search.lua     the grid search for a safe spot
--   hazards.lua    turrets and enemy heroes to keep away from, and the Evade Weights
--   escape.lua     walk and dash timing, and escape spells planned and pressed
--   parry.lua      Counterspell and the melee parry, planned and tapped
--   hero.lua       your hero: speed, stats, stunned or rooted, in the air
--   keys.lua       input bits, your buttons, Input Control, your delay measured from your shots
--   casting.lua    your own channels and wind-ups, and letting a charge go
--   spellkeys.lua  your spell keys held back during a dodge
--   guard.lua      your keys kept out of an area while you stand clear
--   debuglog.lua   what Debug Mode logs about each plan
--   common.lua     shared tuning, what this frame found, small helpers

local plan = require("evade.plan")
local steer = require("evade.steer")

return {
  update = plan.update,
  steer = steer.steer,
  note_net_message = require("evade.keys").note_net_message,
}
