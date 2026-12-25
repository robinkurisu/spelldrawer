---@meta
-- Generated file. Do not edit.

---One player's accuracy and headshot statistics for the current match.
---@class player_stats_row
---@field steam_id string Steam ID as a string, empty when unknown.
---@field name string Player name.
---@field hero_name string Hero name.
---@field hero_id integer Hero ID, -1 when unknown.
---@field team integer Team the player is on.
---@field player_slot integer Zero-based player slot, -1 when unknown. Available even when entity is nil.
---@field is_local boolean True for the local player.
---@field beam_weapon boolean True when the player's current weapon fires a continuous beam rather than discrete shots. shots, hits, misses and accuracy stay at 0 for a beam weapon and should not be used.
---@field shots integer Shots that reached a verdict, hits plus misses.
---@field hits integer Shots that landed on a player.
---@field misses integer Shots that did not land.
---@field headshots integer Subset of hits whose hitgroup was the head.
---@field damage_total integer Total damage dealt to players, including damage with no matching shot.
---@field discarded integer Shots matched to damage on a non-player and removed from the accounting.
---@field orphans integer Damage events with no pending shot to match.
---@field pending integer Shots still waiting for a verdict.
---@field accuracy number Hits over shots, 0 to 100, 0 when shots is 0.
---@field headshot_percentage number Headshots over hits, 0 to 100, 0 when hits is 0.
---@field entity entity? The player's pawn, nil when it cannot be resolved.

player_stats = {}

---Returns accuracy and headshot statistics for players seen this match, including allies.
---Respawns and team changes preserve statistics. Changing heroes starts a new sample for that player; earlier heroes are not separate rows. Hero and team changes become visible as combat statistics update.
---@return player_stats_row[] # One row per shooter seen this match.
---@nodiscard
function player_stats.all() end

---Event-level counters behind player_stats.all, independent of any single player and reset with the match.
---@class player_stats_diagnostics
---@field fire_seen integer Fire events observed.
---@field fire_not_gun integer Fire events discarded because the weapon was not a gun.
---@field fire_no_shooter integer Fire events discarded because the shooter could not be resolved.
---@field flash_seen integer Damage events observed.
---@field flash_zero_value integer Damage events discarded because the damage value was zero.
---@field flash_wrong_type integer Damage events discarded because the damage type did not match.
---@field flash_no_attacker integer Damage events discarded because the attacker could not be resolved.
---@field flash_remote_pair integer Damage events where neither side is the local player.
---@field discarded integer Shots attributed to a non-player target and excluded from player accuracy.
---@field orphans integer Damage events with no corresponding fire event.

---Returns event-level counters behind player_stats.all.
---@return player_stats_diagnostics # Tally for the current match.
---@nodiscard
function player_stats.diagnostics() end

---Clears every recorded player and event counter.
function player_stats.reset() end
