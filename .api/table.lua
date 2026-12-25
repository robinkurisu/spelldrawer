---@meta
-- Generated file. Do not edit.

table = {}

---Reports whether a table has no entries.
---@param t table Table to check.
---@return boolean # True when t has no entries, in either the array or hash part.
---@nodiscard
function table.IsEmpty(t) end

---Removes every entry from a table in place.
---The table itself is not replaced, so any other reference to it observes it as empty afterwards.
---@param t table Table to empty.
function table.Clear(t) end

---Counts every entry in a table.
---Unlike the # operator, this counts both the array and hash parts, so it reports the true entry count even for tables with holes or non-integer keys.
---@param t table Table to count.
---@return integer # Total number of entries.
---@nodiscard
function table.Length(t) end

---Returns every key in a table.
---@param t table Table to read.
---@return any[] # Keys in iteration order, empty when t has no entries.
---@nodiscard
function table.Keys(t) end

---Returns every value in a table.
---@param t table Table to read.
---@return any[] # Values in iteration order, empty when t has no entries.
---@nodiscard
function table.Values(t) end

---Adds up every numeric value in a table.
---Values that cannot be interpreted as a number are ignored.
---@param t table Table to sum.
---@return number # Sum of all numeric values, 0 when none are found.
---@nodiscard
function table.Sum(t) end

---Returns a copy of a table's sequence with the order reversed.
---Only the array part (indices 1 to #t) is considered; hash entries are not included in the result.
---@param t table Table whose sequence is reversed.
---@return table # New array with elements in reverse order.
---@nodiscard
function table.Reverse(t) end

---Returns a shallow copy of a table.
---Every key and value is copied by reference, so nested tables are shared with the original rather than duplicated.
---@param orig table Table to copy.
---@param ignore_mt? boolean When true, the copy does not receive orig's metatable even if orig has one. Default: false.
---@return table # New table with the same entries as orig.
---@nodiscard
function table.CopyShallow(orig, ignore_mt) end

---Returns a deep copy of a table.
---Nested tables used as keys or values are copied recursively rather than shared with the original, and cyclic references are resolved so a table that directly or indirectly contains itself is still copied correctly. The copy receives orig's metatable when orig has one.
---@param orig table Table to copy.
---@param copies_table? table Tracks originals already copied. Pass the same table across multiple table.Copy calls so tables shared between them keep a single identity in the copies instead of being duplicated.
---@return table # Deep copy of orig.
---@nodiscard
function table.Copy(orig, copies_table) end

---Returns a table with keys and values swapped.
---When the original table has duplicate values, the entry produced later in iteration order wins.
---@param t table Table to swap.
---@param v_to_true? boolean When true, every value in the result is true instead of the original key, producing a set-like lookup table. Default: false.
---@return table # New table where each original value is now a key.
---@nodiscard
function table.KvSwap(t, v_to_true) end

---Concatenates the array parts of one or more tables.
---Only the sequence part (indices 1 to #t) of each argument is used; hash entries are not included.
---@param ... table Tables to concatenate, in order.
---@return table # New array holding every argument's sequence, in argument order.
---@nodiscard
function table.Merge(...) end

---Merges the key-value pairs of one or more tables.
---When the same key appears in more than one argument, the value from the later argument wins.
---@param ... table Tables to merge, in order.
---@return table # New table containing every argument's entries.
---@nodiscard
function table.MergeHm(...) end

---Returns the entries of new_t that differ from old_t.
---An entry is included when its key is missing from old_t or its value is not raw-equal to old_t's value for that key. Keys that exist only in old_t are not included.
---@param new_t table Table to compare from.
---@param old_t table Table to compare against.
---@return table # Entries of new_t whose value changed relative to old_t.
---@nodiscard
function table.Diff(new_t, old_t) end

---Reports whether two tables are deeply equal.
---Keys and values are compared recursively for nested tables and by raw equality otherwise; metamethods are not invoked. Both tables must have the same number of entries and the same value for every key.
---@param t1 table First table.
---@param t2 table Second table.
---@param ignore_mt? boolean When false, t1 and t2 (and any nested tables compared along the way) must also share the same metatable. Default: false.
---@return boolean # True when the tables are deeply equal.
---@nodiscard
function table.Equals(t1, t2, ignore_mt) end

---Sorts a table's sequence in place and returns it.
---Behaves like the standard table.sort, but returns t so the call can be chained.
---@param t table Table to sort.
---@param compare? fun(a: any, b: any): boolean Comparison function; when omitted, elements are compared with the default less-than order.
---@return table # t, sorted.
function table.Sorted(t, compare) end

---Returns a new array built by calling a function on each entry.
---The result is a dense array in iteration order; the entries' original keys are not preserved in the result.
---@param t table Table to transform.
---@param func fun(value: any, key: any): any Called once per entry with its value and key. Its return value becomes the corresponding entry of the result.
---@return table # New array of transformed values.
---@nodiscard
function table.Map(t, func) end

---Returns a new array of entries that pass a predicate.
---The result is a dense array in iteration order; the entries' original keys are not preserved in the result.
---@param t table Table to filter.
---@param func fun(value: any, key: any): boolean Called once per entry with its value and key. The entry is kept when this returns a truthy value.
---@return table # New array of the values that passed.
---@nodiscard
function table.Filter(t, func) end

---Reports whether any entry satisfies a predicate.
---Stops at the first entry for which func returns a truthy value.
---@param t table Table to search.
---@param func fun(value: any, key: any): boolean Called once per entry with its value and key, until it returns a truthy value.
---@return boolean # True when at least one entry satisfies func.
---@nodiscard
function table.Any(t, func) end

---Reports whether every entry satisfies a predicate.
---Stops at the first entry for which func returns a falsy value. Returns true for a table with no entries.
---@param t table Table to search.
---@param func fun(value: any, key: any): boolean Called once per entry with its value and key, until it returns a falsy value.
---@return boolean # True when every entry satisfies func, or t has no entries.
---@nodiscard
function table.All(t, func) end

---Returns the first entry whose value raw-equals element.
---@param t table Table to search.
---@param element any Value compared against each entry's value with raw equality.
---@return any # value Matching value.
---@return any # key Key of the matching entry.
---@overload fun(t: table, element: any): nil
---@nodiscard
function table.Find(t, element) end

---Removes the first matching element from a table's sequence.
---Only the array part (indices 1 to #t) is searched. When a match is removed, later elements shift down by one index to close the gap, the same way the standard table.remove does.
---@param t table Table to remove from.
---@param element any Value compared against each element with raw equality.
---@return boolean # True when a matching element was found and removed.
---@overload fun(t: table, predicate: fun(value: any, index: integer): boolean): boolean
function table.RemoveElement(t, element) end
