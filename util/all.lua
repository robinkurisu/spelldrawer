-- Shared config, runtime state and safe-access helpers, as one table: what every module requires
-- (`local U = require("util.all")`). Each file below adds its part to the table util/base.lua
-- makes.
--
-- util/
--   all.lua        this file: loads the parts and returns the table
--   base.lua       the table itself; SCRIPT, fmt, log, the Profile clock
--   config.lua     U.CFG: units, timings, sizes, menu defaults
--   items.lua      the escape spells, Counterspell, the debuff removal items
--   state.lua      U.state, the runtime state every module shares, and tick
--   access.lua     safe reads of game objects: try, field, valid, handle, has_modifier
--   text.lua       short_name, newer
--   world.lua      traces and positions: trace_line, in_sight, in_view, dist_to_me, aim_dir, ahead
--   abilities.lua  find_ability, ability_number, expansion, ability_value, line_range
--   units.lua      the units on the map and their sides: units, blockers

local U = require("util.base")
require("util.config")
require("util.items")
require("util.state")
require("util.access")
require("util.text")
require("util.world")
require("util.abilities")
require("util.units")

return U
