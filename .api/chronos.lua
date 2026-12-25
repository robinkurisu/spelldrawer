---@meta
-- Generated file. Do not edit.

chronos = {}

---Returns the current value of a monotonic clock.
---The value is only meaningful relative to another call to nanotime; it does not correspond to wall-clock time and has no defined zero point. Use it to measure elapsed time between two points, not to get the current date/time.
---@return number # Clock reading, in seconds, at the highest resolution the platform provides.
---@nodiscard
function chronos.nanotime() end
