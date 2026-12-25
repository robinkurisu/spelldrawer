---@meta
-- Generated file. Do not edit.

meta = {}

---Looks up the current game meta data for a time period and rank.
---Both arguments are matched case-insensitively against the currently loaded meta dataset. Call meta.ready to check whether the dataset has finished loading before calling this.
---Note: Raises a Lua error when the dataset is not currently loaded, or when the given period or rank has no matching entry.
---@param period string Time period to query, as published by the current meta dataset.
---@param rank string Rank tier to query, as published by the current meta dataset.
---@return table # Meta data for that period and rank, shaped as published by the dataset.
function meta.get(period, rank) end

---Whether the meta dataset has finished loading.
---@return boolean # True once meta.get can be called successfully.
function meta.ready() end

---Whether the last attempt to load the meta dataset failed.
---@return boolean # True when the dataset could not be loaded and meta.get would currently raise an error.
function meta.failed() end
