---@meta
-- Generated file. Do not edit.

---Query settings for hitscan.evaluate.
---@class hitscan_options
---@field target entity Pawn to evaluate against.
---@field records? BacktrackRecord[] Backtrack records to consider in addition to the target's live position. Omitted or empty scans only the live position.
---@field mask? integer Bitmask of hitscan.HEAD, hitscan.CHEST, hitscan.STOMACH, hitscan.ARMS, hitscan.LEGS and hitscan.OTHER selecting which hitbox groups are tested. Defaults to head, chest, stomach, arms and legs combined. An explicit 0 tests nothing and evaluate reports the "no_candidate" reason.
---@field multipoint? integer One of hitscan.MULTIPOINT_DISABLED, hitscan.MULTIPOINT_MINIMUM, hitscan.MULTIPOINT_MEDIUM or hitscan.MULTIPOINT_HIGH, controlling how many extra points are sampled per tested hitbox. Defaults to hitscan.MULTIPOINT_DISABLED, one point per hitbox.
---@field point_scale? number Percentage of each hitbox's area the extra sample points are spread across. Ignored when multipoint is hitscan.MULTIPOINT_DISABLED. Default: 100.
---@field min_damage? number Minimum damage a candidate hit must deal to be considered. Default: 1.
---@field min_hitchance? number Minimum hitchance, 0 to 100, a candidate must meet to be considered. 0 disables the hitchance check and every candidate passes with a hitchance of 100. Default: 0.
---@field trace_count? integer Number of samples used to estimate hitchance. 0 skips the hitchance estimate entirely, equivalent to min_hitchance = 0. Larger values cost more per call. Default: 0.

---A hitscan candidate returned by hitscan.evaluate.
---@class hitscan_result
---@field record BacktrackRecord? Backtrack record the winning point was resolved against, nil when it came from the target's live position.
---@field tick integer Tick of record, 0 when record is nil.
---@field aim_point Vector World-space point to aim at.
---@field hitbox_index integer Index of the specific hitbox the winning point belongs to, on the target.
---@field hitgroup integer Bucket bit of the hitbox group that was hit. Compare directly against hitscan.HEAD, hitscan.CHEST, hitscan.STOMACH, hitscan.ARMS, hitscan.LEGS or hitscan.OTHER.
---@field fov number Angle, in degrees, between the current aim direction and aim_point.
---@field damage number Damage the shot would deal if fired now.
---@field hitchance number Estimated chance, 0 to 100, that a shot fired along the resolved path would land. 100 when the hitchance estimate was skipped, that is opts.trace_count is 0 or opts.min_hitchance is 0.

---@alias hitscan_reason "invalid_target" | "no_local_player" | "no_weapon" | "below_hitchance" | "below_damage" | "no_candidate"

hitscan = {}

---Returns an aim candidate for the current weapon, or a failure reason.
---Context: In-game callbacks with a local player and an active weapon.
---@param opts hitscan_options Query settings.
---@return hitscan_result? # Winning candidate, nil on failure.
---@return hitscan_reason? # Failure reason, nil on success.
function hitscan.evaluate(opts) end
