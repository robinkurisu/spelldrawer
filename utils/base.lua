-- The shared table every utils file adds to (U, returned by utils/all.lua), and what everything logs
-- and times with. The util files call each other through U, so one replaced on it (as a test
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

local failed_at = {} -- step -> the game time its failure was last logged

-- A step's pcall result (`ok`, `err`): a failure is logged as "<what> error: ...", at most once a
-- second for each `what`, as the steps run every frame or command and logging costs frames. Debug
-- Mode or not: the dodge plans on what they find, so a failure is a spell not dodged.
function U.report(what, ok, err)
  local now = U.state.now
  -- abs: curtime restarts on each map
  if ok or failed_at[what] and math.abs(now - failed_at[what]) < 1 then
    return
  end

  failed_at[what] = now
  U.log("%s error: %s", what, err)
end

return U
