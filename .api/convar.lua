---@meta
-- Generated file. Do not edit.

---A console variable handle, returned by indexing the convar table with a name.
---@class convar

---Reads or writes the convar as a floating-point number.
---Called with no arguments, returns the current value. Called with one argument, sets the value and returns nothing; a non-number argument is ignored.
---@return number # Current value.
---@overload fun(value: number): nil
function convar:float() end

---Reads or writes the convar as an integer.
---Called with no arguments, returns the current value. Called with one argument, sets the value and returns nothing; a non-number argument is ignored.
---@return integer # Current value.
---@overload fun(value: integer): nil
function convar:int() end

---Reads or writes the convar as a boolean.
---Called with no arguments, returns the current value. Called with one argument, sets the value and returns nothing; a non-boolean argument is ignored.
---@return boolean # Current value.
---@overload fun(value: boolean): nil
function convar:bool() end

---Resolves console variables by name.
---Indexing with an unknown name, or a key that is not a string, returns nil instead of a handle.
---@class convar_table
---@type convar_table
convar = {}
