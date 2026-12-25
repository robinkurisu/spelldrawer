---@meta
-- Generated file. Do not edit.

map_info = {}

---Kinds of neutral camp.
---@enum map_info.CampKind
map_info.CampKind = {
    SMALL = 34,
    MEDIUM = 35,
    LARGE = 36,
    SINNER = 37,
}

---Neutral camp lifecycle state.
---@enum map_info.CampState
map_info.CampState = {
    UNKNOWN = 0,
    WAITING_INITIAL = 1,
    ALIVE = 2,
    DEAD = 3,
}

---Powerup spawner state.
---@enum map_info.PowerupState
map_info.PowerupState = {
    UNKNOWN = 0,
    DISABLED = 1,
    WAITING = 2,
    ACTIVE = 3,
}

---Active powerup kind.
---@enum map_info.PowerupKind
map_info.PowerupKind = {
    UNKNOWN = 0,
    GUN = 1,
    MOVEMENT = 2,
    SURVIVAL = 3,
    CASTING = 4,
}

---Baked purpose of a powerup-spawner entity.
---@enum map_info.PowerupSpawnerKind
map_info.PowerupSpawnerKind = {
    STANDARD = 0,
    REFRESH = 1,
    CHANGE_TEAM = 2,
}

---Midboss lifecycle state.
---@enum map_info.MidbossState
map_info.MidbossState = {
    UNKNOWN = 0,
    WAITING = 1,
    ALIVE = 2,
    DEAD = 3,
}

---Rift cycle phase.
---@enum map_info.RiftPhase
map_info.RiftPhase = {
    UNKNOWN = 0,
    WAITING = 1,
    EARLY_WARNING = 2,
    WARNING = 3,
    SPAWN_WINDOW = 4,
    ACTIVE = 5,
    SCORING = 6,
    COOLDOWN = 7,
}

---Rift lane colors.
---@enum map_info.RiftLane
map_info.RiftLane = {
    UNKNOWN = 0,
    YELLOW = 1,
    GREEN = 2,
}

---Urn lifecycle state.
---@enum map_info.UrnState
map_info.UrnState = {
    UNKNOWN = 0,
    UNAVAILABLE = 1,
    ON_GROUND = 2,
    CARRIED = 3,
    DROPPED = 4,
    RETURNING = 5,
}

---Initial breakable-prop spawn state.
---@enum map_info.BreakableSpawnState
map_info.BreakableSpawnState = {
    UNKNOWN = 0,
    WAITING_INITIAL = 1,
    SPAWNED = 2,
}

---A known event time or bounded event window.
---@class map_event_window
---@field earliest_at number Earliest match time at which the event can occur.
---@field latest_at number Latest match time at which the event can occur.
---@field earliest_in number Seconds remaining until earliest_at, clamped to zero.
---@field latest_in number Seconds remaining until latest_at, clamped to zero.
---@field exact boolean True when earliest_at and latest_at are equal.

---Current map metadata.
---@class map_metadata
---@field name string Supported map name, empty when unavailable or unsupported.
---@field supported boolean Whether map-specific data is available for the map.
---@field objectives_enabled boolean Whether standard objective snapshots are available.
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when any objective family changes.
---@field sampled_at number Match time represented by the snapshot.

---One location description.
---@class map_district
---@field id integer One-based location ID returned by player_pawn:get_map_district_id.
---@field district string District localization token.
---@field building string Building localization token, empty when there is no building.

---Ordered location descriptions for the selected map.
---@class map_district_collection
---@field generation integer Changes when the map-dependent state is invalidated.
---@field items map_district[] Descriptions indexed by their one-based location ID.

---One configured neutral unit in a camp.
---@class map_neutral_unit
---@field kind string Unit kind: "weak", "normal", "strong", or "sinner".
---@field max_health integer Maximum health.
---@field base_soul_value number Soul value at match start.
---@field soul_value_per_minute number Soul value gained per match minute.

---One neutral or Sinner camp.
---@class map_camp_snapshot
---@field id string Stable map-local camp identifier.
---@field position Vector Camp position in world units.
---@field kind map_info.CampKind Camp kind.
---@field state map_info.CampState Current lifecycle state.
---@field minimap_x integer Minimap X coordinate from 0 to 255.
---@field minimap_y integer Minimap Y coordinate from 0 to 255.
---@field visible boolean Whether the camp is currently visible on the map.
---@field initialized boolean Whether live camp information has been observed.
---@field next_spawn map_event_window? Next known spawn time.
---@field initial_spawn_delay number Effective initial spawn delay in seconds.
---@field default_initial_spawn_delay number VData initial spawn delay in seconds.
---@field respawn_interval integer Respawn interval in seconds.
---@field live_state_only boolean Whether live Sinner entities own this camp state.
---@field max_health integer Sum of the configured units' maximum health.
---@field current_max_health integer Summed maximum health of observed units.
---@field units map_neutral_unit[] Configured camp composition.
---@field current_health integer Summed health of currently observed living units.
---@field live_units_observed boolean Whether current unit state is available.
---@field has_missing_health boolean Whether observed camp health is below its estimated maximum.
---@field last_damage_at number? Match time of the latest visible nonlethal health loss.
---@field damage_wave_started_at number? Match time of the latest idle-to-damage transition.
---@field soul_value integer Sum of whole-unit rewards, including eligible jackpot payouts, at sampled_at.

---Neutral camp collection.
---@class map_camp_collection
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when camp state changes.
---@field sampled_at number Match time represented by the snapshot.
---@field items map_camp_snapshot[] Camps in stable map order.

---One currently replicated Sinner NPC.
---@class map_sinner_snapshot
---@field handle integer Entity handle.
---@field camp_id string? Associated camp identifier when known.
---@field position Vector Current position in world units.
---@field health integer Current health.
---@field max_health integer Maximum health.
---@field alive boolean Whether the Sinner is alive.
---@field visible boolean Whether the Sinner is currently network-visible.
---@field jackpot_valid boolean Whether timing is available for this Sinner.
---@field jackpot_active boolean Whether timing is available and this Sinner is in its critical jackpot stage.
---@field jackpot_fast boolean Whether an available jackpot cycle is accelerated for this Sinner.
---@field jackpot_in_window boolean Whether this Sinner's active jackpot window is open.
---@field jackpot_phase number Current per-Sinner phase, or zero when timing is unavailable.
---@field jackpot_loop number Per-Sinner cycle duration in seconds, or zero when unavailable.
---@field jackpot_window number Per-Sinner hit-window duration in seconds, or zero when unavailable.

---Sinner collection.
---@class map_sinner_collection
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when a Sinner snapshot changes.
---@field sampled_at number Match time represented by the snapshot.
---@field items map_sinner_snapshot[] Currently replicated Sinners.

---One powerup spawner.
---@class map_powerup_snapshot
---@field id integer Stable map-local spawner identifier.
---@field position Vector Spawner position in world units.
---@field state map_info.PowerupState Current spawner state.
---@field enabled boolean? Whether powerup spawning is enabled.
---@field kind map_info.PowerupKind Active powerup kind.
---@field spawner_kind map_info.PowerupSpawnerKind Baked purpose of this spawner.
---@field active_handle integer? Active pickup entity handle.
---@field active_position Vector? Active pickup position in world units.
---@field next_spawn map_event_window? Next known spawn time.
---@field initial_spawn_delay number Effective initial spawn delay in seconds.
---@field default_initial_spawn_delay number VData initial spawn delay in seconds.
---@field respawn_interval number Effective respawn interval in seconds.
---@field default_respawn_interval number VData respawn interval in seconds.

---Powerup spawner collection.
---@class map_powerup_collection
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when a powerup snapshot changes.
---@field sampled_at number Match time represented by the snapshot.
---@field items map_powerup_snapshot[] Powerup spawners in stable map order.

---Current midboss state.
---@class map_midboss_snapshot
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when the midboss snapshot changes.
---@field sampled_at number Match time represented by the snapshot.
---@field position Vector Midboss position in world units.
---@field state map_info.MidbossState Current lifecycle state.
---@field health integer? Current health when available.
---@field max_health integer? Maximum health when available.
---@field health_fraction number? Health from 0 to 1 when available.
---@field next_spawn map_event_window? Next known spawn time.

---One possible Rift location.
---@class map_rift_location
---@field id integer Stable map-local location identifier.
---@field position Vector Location in world units.
---@field lane map_info.RiftLane Lane color associated with this location.

---Current Rift cycle.
---@class map_rift_snapshot
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when the Rift cycle changes.
---@field sampled_at number Match time represented by the snapshot.
---@field phase map_info.RiftPhase Current Rift phase.
---@field enabled boolean? Whether Rift scheduling is enabled.
---@field active_location_id integer? Active location identifier.
---@field warning_location_id integer? Telegraph location identifier.
---@field last_spawn_at number? Latest observed Rift spawn time.
---@field next_early_warning map_event_window? Next possible telegraph window.
---@field next_warning map_event_window? Next possible warning-object window.
---@field next_open map_event_window? Next possible capture-open window.
---@field initial_delay number? Configured first warning-event center.
---@field respawn_interval number? Seconds between warning-event centers.
---@field spawn_variance number? Random variance around each center.
---@field early_warning_time number? Telegraph lead before the warning event.
---@field warning_time number? Delay from the warning event until capture opens.
---@field next_cycle integer? Zero-based scheduled cycle.
---@field scoring_team integer? Team currently scoring the Rift.
---@field capture_timeout_started_at number? Start of the current capture timeout, nil before an attempt begins.
---@field expires_at number? Match time when an attempted, unfinished Rift expires, nil while untouched.
---@field expire_warning_at number? Match time when the expiration warning starts.
---@field capture_timeout_duration number? Full capture timeout duration.
---@field expire_warning_duration number? Length of the expiration warning.
---@field capture_duration number? Neutral-team capture duration.
---@field favored_capture_duration number? Favored-team capture duration.
---@field unfavored_capture_duration number? Unfavored-team capture duration.
---@field capture_progress number? Current capture progress value.
---@field capture_progress_owner integer? Team owning the current progress.
---@field actively_capturing_team integer? Team currently inside and progressing.
---@field active_capturers integer? Number of current capturers.
---@field locations map_rift_location[] Possible Rift locations.

---Current Urn state.
---@class map_urn_snapshot
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when the Urn snapshot changes.
---@field sampled_at number Match time represented by the snapshot.
---@field state map_info.UrnState Current lifecycle state.
---@field position Vector? Current entity position, read when `map_info.urn()` is called.
---@field handle integer? Ground entity handle when available.
---@field carrier_handle integer? Carrier entity handle when available.
---@field carrier_team integer? Carrier team when available.
---@field last_transition_at number? Match time of the latest observed state transition.
---@field next_spawn map_event_window? Next verified spawn window.
---@field respawn_interval number? Respawn interval in seconds when available.
---@field next_spawn_cycle integer? Zero-based alternating spawn cycle.
---@field spawn_location_id integer? Scheduled spawn location identifier.
---@field dropoff_location_id integer? Opposite drop-off location identifier.
---@field auto_walk_wait_duration number? Seconds an untouched Urn waits before walking.
---@field auto_walk_starts_at number? Match time when the untouched Urn starts walking.
---@field auto_walk_duration number? Scheduled walking duration before relocation.
---@field scheduled_relocation_at number? Match time when the untouched Urn relocates to the opposite side.
---@field auto_walking boolean? Whether the untouched Urn is currently walking.
---@field auto_walk_speed number? Walking speed in meters per second.
---@field ground_lifetime_duration number? Full lifetime after a carried Urn is dropped.
---@field ground_decay_delay number? Delay before a dropped Urn starts decaying.
---@field ground_decay_duration number? Duration of the dropped-Urn decay phase.
---@field ground_started_at number? Start of the current dropped cycle, nil for the initial untouched Urn.
---@field ground_decay_starts_at number? Match time when the dropped Urn starts decaying.
---@field ground_expires_at number? Match time when the dropped Urn disappears, preempted by the next scheduled spawn when earlier.
---@field held_lifetime_duration number? Full lifetime reported by the latest observed held cycle.
---@field held_started_at number? Start of the current held cycle, nil while on the ground or unavailable.
---@field held_expires_at number? Match time when the current held cycle expires.
---@field held_time number? Elapsed time in the current held cycle.
---@field reveal_after number? Held seconds before the carrier is revealed.
---@field damage_after number? Held seconds before overheld damage starts.
---@field instant_return_after number? Held seconds before a drop returns instantly.
---@field damage_tick_interval number? Seconds between overheld damage ticks.
---@field damage_max_health_fraction number? Max-health fraction dealt per tick.
---@field juggle_time_add number? Held-time penalty added by juggling.
---@field held_time_radius number? Held-time proximity radius in world units.

---One Urn delivery location.
---@class map_urn_delivery_snapshot
---@field id integer Stable map-local delivery identifier.
---@field position Vector Delivery position in world units.
---@field team integer Owning team, or zero when the map does not specify one.
---@field active boolean Whether this delivery location is currently active.

---Urn delivery collection.
---@class map_urn_delivery_collection
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when delivery data changes.
---@field sampled_at number Match time represented by the snapshot.
---@field items map_urn_delivery_snapshot[] Delivery locations in stable map order.

---One successful hotel transition.
---@class map_hotel_transition
---@field start_position Vector Start position in world units.
---@field exit_position Vector Successful exit position in world units.

---Initial spawn state shared by breakable boxes.
---@class map_breakable_spawn_snapshot
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when breakable spawn timing changes.
---@field sampled_at number Match time represented by the snapshot.
---@field state map_info.BreakableSpawnState Current initial-spawn state.
---@field initial_spawn map_event_window? Initial spawn window.
---@field initial_override number? Nonnegative global override when active.
---@field spawn_spread number? Configured per-entity spread in seconds.

---Observed Chinatown bell cooldown.
---The bell can ring again after ready_at, but another connected event must occur before it actually rings. Times are elapsed match seconds and are approximate when the observation arrives late.
---@class map_bell_snapshot
---@field generation integer Changes when map-dependent state is invalidated.
---@field revision integer Changes when a bell ring is observed.
---@field sampled_at number Match time represented by the snapshot.
---@field position Vector Bell position in world units.
---@field last_ring_at number? Last observed ring, nil before the first observation.
---@field ready_at number? Earliest next eligible ring, nil before the first observation.
---@field ready_in number? Seconds until eligible, zero once ready, nil before observation.

---Returns the Chinatown bell state when the current map has that bell.
---@return map_bell_snapshot? # Bell state, or nil on maps without the bell.
---@nodiscard
function map_info.bell() end

---Returns metadata for the currently selected map snapshot.
---@return map_metadata # Current map metadata.
---@nodiscard
function map_info.map() end

---Returns the descriptions of all map locations in ID order.
---@return map_district_collection # Empty items when the map is unavailable.
---@nodiscard
function map_info.districts() end

---Returns one location description by its one-based ID.
---@param id integer Location ID returned by player_pawn:get_map_district_id.
---@return map_district? # Nil when the ID or map is unavailable.
---@nodiscard
function map_info.district(id) end

---Returns neutral camp and Sinner camp snapshots.
---@return map_camp_collection # Current camp collection.
---@nodiscard
function map_info.camps() end

---Returns currently replicated Sinner NPC snapshots.
---@return map_sinner_collection # Currently replicated Sinners.
---@nodiscard
function map_info.sinners() end

---Returns powerup spawner snapshots.
---@return map_powerup_collection # Current powerup spawners.
---@nodiscard
function map_info.powerups() end

---Returns the current midboss snapshot.
---@return map_midboss_snapshot? # Midboss snapshot, or nil on a map without a midboss.
---@nodiscard
function map_info.midboss() end

---Returns the Rift cycle and its possible locations.
---@return map_rift_snapshot # Current Rift cycle.
---@nodiscard
function map_info.rifts() end

---Returns the current Urn snapshot.
---@return map_urn_snapshot? # Urn snapshot, or nil on a map without the Urn objective.
---@nodiscard
function map_info.urn() end

---Returns Urn delivery locations for the current map.
---@return map_urn_delivery_collection # Current Urn delivery locations.
---@nodiscard
function map_info.urn_deliveries() end

---Returns the successful hotel transition for the current map.
---@return map_hotel_transition? # Transition pair, or nil when the current map has none.
---@nodiscard
function map_info.hotel() end

---Returns the initial breakable-box spawn snapshot.
---@return map_breakable_spawn_snapshot # Initial breakable spawn state.
---@nodiscard
function map_info.breakables() end
