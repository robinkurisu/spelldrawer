-- Shared config, runtime state and safe-access helpers, as one table: what every module requires
-- (`local U = require("utils.all")`). Each file below adds its part to the table utils/base.lua
-- makes.
--
-- utils/
--   all.lua        this file: loads the parts and returns the table
--   base.lua       the table itself; SCRIPT, fmt, log, report, short_name, U.state, tick, clock
--   config.lua     U.CFG: units, timings, sizes, menu defaults
--   items.lua      the escape spells, Counterspell, the debuff removal items
--   access.lua     safe reads of game objects: try, field, valid, handle, has_modifier
--   world.lua      traces, sight, positions, aim, and map units: trace_line, in_sight, units, blockers
--   abilities.lua  find_ability, ability_number, ability_value, line_range, ability_cd

local U = require("utils.base")
require("utils.config")
require("utils.items")
require("utils.access")
require("utils.world")
require("utils.abilities")

return U
