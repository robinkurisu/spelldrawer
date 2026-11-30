-- The shared table every utils file adds to (U, returned by utils/all.lua), and what everything logs
-- and times with. The util files call each other through U, so one replaced on it (as the harness
-- does) is the one they all use.

local fmt = string.format

local U = {}

U.SCRIPT = "Evade" -- the script's name, in front of every log line
U.fmt = fmt
U.clock = chronos and chronos.nanotime or os and os.clock -- Profile's clock, in seconds

-- a line in the log: the script's name and the game time, then `f` formatted with the rest
function U.log(f, ...)
  print(fmt("[%s %.2f] ", U.SCRIPT, U.state.now) .. fmt(f, ...))
end

return U
