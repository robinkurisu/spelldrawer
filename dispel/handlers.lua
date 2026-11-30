-- Dispel Magic (upgrade_reduce_debuff_duration): "Purge all non-ultimate negative effects currently
-- applied to you. Cannot be used while Stunned or Slept." And Divine Barrier, cast on yourself when
-- Dispel Magic isn't there or ready, or on an ally (U.DISPEL_ITEMS). Pressed by itself, by what the
-- debuffs on you, or on him, add up to.
--
-- dispel/
--   handlers.lua  this file: what spelldrawer.lua calls (steer), and what the harness tests
--   debuffs.lua   the debuffs it removes and their levels: the file to edit when a hero changes
--   rules.lua     when the debuffs on a hero call for a dispel
--   scan.lua      reads the debuffs on you and your allies, and who needs a dispel
--   press.lua     presses the item, aimed at an ally when it is his

local rules = require("dispel.rules")
local press = require("dispel.press")

return {
  steer = press.steer,
  find = rules.find,
  maxed = rules.maxed,
  decide = rules.decide,
  score = rules.score,
}
