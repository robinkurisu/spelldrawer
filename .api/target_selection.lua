---@meta
-- Generated file. Do not edit.

---A configurable target selector. Add one or more scoring criteria and an optional filter, update it with a set of candidate entities, then read back the ranked result.
---A candidate is scored by summing every criterion's callback result times its weight. Candidates below the score threshold, or whose combined score is not a finite number, are discarded before ranking. The remaining candidates are ordered from highest score to lowest; get_best_target always returns the highest-scored candidate regardless of any other setting.
---@class TargetSelection
---@overload fun(): TargetSelection
TargetSelection = {}

---@alias target_score {entity: entity, score: number}

---Adds a scoring criterion. On update, every candidate that passes the filter is scored by calling func with the candidate and adding result * weight to its running total. A candidate's final score is the sum over all added criteria. A higher score ranks a candidate higher.
---@param func fun(target: entity): number Scoring callback, called once per candidate per update.
---@param weight number Multiplier applied to func's result before it is added to the candidate's score. Negative weights penalize a high callback result instead of rewarding it.
function TargetSelection:add_criterion(func, weight) end

---Sets the filter used during update to reject candidates outright. A candidate for which func returns false never receives a score and is never selected. Replaces any filter set previously.
---@param func fun(target: entity): boolean Called once per candidate per update. Return false to exclude the candidate.
function TargetSelection:set_filter(func) end

---Sets the minimum score a candidate must reach to be kept after scoring. Candidates scoring below this value are discarded before ranking, as if the filter had rejected them.
---@param v number Minimum score, inclusive. Default 0.
function TargetSelection:set_score_threshold(v) end

---Sets how many candidates get_targets fills beyond the ones already guaranteed a slot (the best target when always_include_best applies, and the last shootable target when it is still a valid candidate). Repeated updates rotate which qualifying candidates fill these slots rather than always returning the same ones.
---@param v integer Number of additional slots. Default 0.
function TargetSelection:set_max_targets(v) end

---Sets whether the highest-scored candidate is always kept in get_targets without counting against the max_targets slot budget. With set_best_target_score_gap left at its default, enabling this always includes the best candidate; a nonzero gap makes it apply only when the best candidate's score leads the second-best by at least that gap.
---@param v boolean Default false.
function TargetSelection:set_always_include_best(v) end

---Sets the score lead the best candidate needs over the second-best one for set_always_include_best to guarantee it a slot. A value of 0 or less means any lead qualifies.
---@param v number Score gap. Default 0.
function TargetSelection:set_best_target_score_gap(v) end

---Scores and ranks a Lua table of candidate entities, replacing the previous result. Non-entity values in the table are ignored.
---Note: Prefer update_by_class over building this table by hand when the candidates are all of one class.
---@param entities entity[] Candidates for this update.
function TargetSelection:update(entities) end

---Scores and ranks every live entity of the given class, replacing the previous result. Equivalent to update() with that class's entities, without building a Lua table of them first.
---@param class_name string Entity class to match, compared exactly.
function TargetSelection:update_by_class(class_name) end

---Returns the current result of the last update, one entry per selected candidate. A candidate's score reflects the criteria and weights configured at the time of that update; a higher score means the candidate ranked better. Entries are not sorted by score.
---@return target_score[] # Selected candidates, empty when none qualified.
function TargetSelection:get_targets() end

---Returns the highest-scored candidate from the last update.
---@return entity? # Best candidate, nil when the last update selected nothing.
function TargetSelection:get_best_target() end

---Marks an entity as the last shootable target so a future update keeps it selected ahead of other candidates, as long as it is still a valid candidate for that update. Pass nil to clear it.
---@param target entity?
function TargetSelection:set_last_shootable_target(target) end

---Clears all configured criteria and filters along with the current result, returning the selector to its freshly constructed state.
function TargetSelection:reset() end
