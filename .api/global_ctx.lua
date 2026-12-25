---@meta
-- Generated file. Do not edit.

---A named key-value store for state shared outside of script-local variables.
---Reading a name returns the value last written to it: a string, number, or boolean. Reading a name that was never set, or indexing with a non-string key, returns nil.
---Note: Accessible through the global `global_ctx` table.
---@class global_ctx_t
global_ctx_t = {}
