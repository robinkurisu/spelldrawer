---@meta
-- Generated file. Do not edit.

---Formats every argument and writes the joined result to the client log.
---Each argument is rendered the same way tostring() would render it, except a table, which is expanded as JSON instead of an address string, even when the table defines its own tostring metamethod. Multiple arguments are separated by ", ".
---@param ... any Values to write, in order.
function print(...) end

---Alias for print. Behaves identically in every respect.
---@see print
---@param ... any Values to write, in order.
function log(...) end
