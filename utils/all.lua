-- Shared config, runtime state and safe-access helpers, as one table: what every module requires
-- (`local U = require("utils.all")`). Each file below adds its part to the table utils/base.lua
-- makes.
--
-- utils/
--   all.lua        this file: loads the parts and returns the table
--   base.lua       the table itself; SCRIPT, fmt, log, report, the Profile clock
--   config.lua     U.CFG: units, timings, sizes, menu defaults
--   items.lua      the escape spells, Counterspell, the debuff removal items
--   state.lua      U.state, the runtime state every module shares, and tick
--   access.lua     safe reads of game objects: try, field, valid, handle, has_modifier
--   text.lua       short_name, newer
--   world.lua      traces and positions: trace_line, in_sight, in_view, dist_to_me, aim_dir, ahead
--   abilities.lua  find_ability, ability_number, expansion, ability_value, line_range
--   units.lua      the units on the map and their sides: units, blockers

local U = require("utils.base")
require("utils.config")
require("utils.items")
require("utils.state")
require("utils.access")
require("utils.text")
require("utils.world")
require("utils.abilities")
require("utils.units")

return U
