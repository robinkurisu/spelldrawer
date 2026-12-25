---@meta
-- Generated file. Do not edit.

---Bit mask of interaction layers a query can hit, ignore, or count as.
---@alias interaction_mask integer

---Collision group a query runs as.
---@alias collision_group integer

---What a world query hands back.
---Positions are world units. When the path crossed a portal, the fields describe the segment the query ended on, so a script never has to rebuild a position from start, direction and fraction.
---@class trace_t
---@field fraction number Progress along the traced path, 1 when nothing was hit. Across a portal this measures the bent path, so read end_pos or hit_pos instead of reconstructing a point from it. Writable, so a script can carry a shortened result forward.
---@field start_pos Vector Start of the segment the hit belongs to, which is the portal exit when the path crossed one.
---@field end_pos Vector Position where the query stopped.
---@field hit_pos Vector Exact impact point, equal to end_pos when the query reported none.
---@field normal Vector Surface normal at the impact.
---@field portalled boolean True when the path crossed a portal.
---@field portal_fraction number Where along the original segment the portal plane was crossed, 1 when no portal was crossed.
---@field portal_entry Vector Crossing point on the near portal.
---@field portal_exit Vector Matching point on the linked portal.
trace_t = {}

---Returns the entity the query stopped on.
---@return entity? # Nil when the query hit world geometry or nothing.
---@nodiscard
function trace_t:hit_entity() end

---Returns the name of the hitbox the query stopped on.
---@return string # Hitbox name, empty when no hitbox was hit.
---@nodiscard
function trace_t:hitbox_name() end

---Reports whether this result leaves the entity reachable.
---@param target entity Entity to test against this result.
---@param full_distance number Length of the query that produced this result, in world units.
---@return boolean # True when the result reaches the entity.
---@nodiscard
function trace_t:is_visible_entity(target, full_distance) end

---Reports whether the impact normal points up or down rather than sideways.
---@return boolean # True for floor or ceiling, false for a wall.
---@nodiscard
function trace_t:is_vertical_normal() end

trace = {}

---Traces a line through the world and reports what it stopped on.
---@see trace_t
---@param start_pos Vector Where the line begins.
---@param end_pos Vector Where the line would end if nothing blocked it.
---@param with interaction_mask Layers the line can hit.
---@param exclude interaction_mask Layers the line ignores, 0 for none.
---@param as interaction_mask Layers the line itself counts as.
---@param object_set_mask integer Ignored, kept so existing scripts keep loading.
---@param group collision_group Collision group the line runs as.
---@param filter fun(hit: entity):boolean Called for each entity the line reaches. Return true to stop on that entity, false to carry on through it to whatever is behind, which is how a script traces past one blocker.
---@param portal_aware? boolean Follows portals the way the game's own shots do. Pass false to stop at the portal surface instead. Default: true.
---@return trace_t # Result of the query.
---@nodiscard
function trace.line(start_pos, end_pos, with, exclude, as, object_set_mask, group, filter, portal_aware) end

---Sweeps a box through the world and reports what it stopped on.
---Note: Across a portal only the swept segment is carried to the far side, never the box itself, so a rotated portal pair sweeps an unrotated box.
---@see trace.line
---@param start_pos Vector Where the sweep begins.
---@param end_pos Vector Where the sweep would end if nothing blocked it.
---@param mins Vector Box minimum, relative to the swept point.
---@param maxs Vector Box maximum, relative to the swept point.
---@param with interaction_mask Layers the sweep can hit.
---@param exclude interaction_mask Layers the sweep ignores, 0 for none.
---@param as interaction_mask Layers the sweep itself counts as.
---@param object_set_mask integer Ignored, kept so existing scripts keep loading.
---@param group collision_group Collision group the sweep runs as.
---@param filter fun(hit: entity):boolean Called for each entity the sweep reaches, same meaning as in trace.line.
---@param ignore_local? boolean Skips the local player. Default: false.
---@param portal_aware? boolean Follows portals, as in trace.line. Default: true.
---@return trace_t # Result of the query.
---@nodiscard
function trace.hull(start_pos, end_pos, mins, maxs, with, exclude, as, object_set_mask, group, filter, ignore_local, portal_aware) end

---Reports whether a shot of the given width reaches the target.
---Note: The target is required. Passing nil raises an error rather than tracing without one.
---@see trace.bullet_hitbox
---@param start_pos Vector Where the shot begins, normally the muzzle.
---@param end_pos Vector Point the shot is aimed at.
---@param radius number Shot width in world units, 0 for a thin ray.
---@param target entity Entity the shot must reach.
---@return boolean # True when the shot reaches the target.
---@nodiscard
function trace.bullet(start_pos, end_pos, radius, target) end

---Reports whether a shot reaches a named hitbox of the target.
---@see trace.bullet_hitbox_name
---@param start_pos Vector Where the shot begins, normally the muzzle.
---@param end_pos Vector Point the shot is aimed at.
---@param radius number Shot width in world units, 0 for a thin ray.
---@param target entity Entity the shot must reach.
---@param hitbox_name string Hitbox to match. A name that is contained in the hit hitbox counts, so "head" matches a head hitbox whatever its full name.
---@return boolean # True when the shot reaches a matching hitbox.
---@nodiscard
function trace.bullet_hitbox(start_pos, end_pos, radius, target, hitbox_name) end

---Returns which hitbox of the target a shot reaches.
---@param start_pos Vector Where the shot begins, normally the muzzle.
---@param end_pos Vector Point the shot is aimed at.
---@param radius number Shot width in world units, 0 for a thin ray.
---@param target entity Entity the shot must reach.
---@return string # Hitbox name, empty when the shot does not reach the target.
---@nodiscard
function trace.bullet_hitbox_name(start_pos, end_pos, radius, target) end
