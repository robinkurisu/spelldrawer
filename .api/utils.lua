---@meta
-- Generated file. Do not edit.

utils = {}

---Returns the current camera angles.
---@return Angle # Camera view angles, in degrees.
---@nodiscard
function utils.get_camera_angles() end

---Returns the camera position.
---@return Vector # Camera position, in world units.
---@nodiscard
function utils.get_camera_pos() end

---Returns the camera field of view.
---@return number # Field of view, in degrees.
---@nodiscard
function utils.get_camera_fov() end

---Returns whether the camera is currently snapping and its cooldown.
---@return boolean # True while the camera is snapping.
---@return integer # Remaining cooldown in ticks, 0 while not snapping.
---@nodiscard
function utils.is_camera_snapping() end

---Converts a field-of-view angle to a screen radius.
---@param fov_degree number Field-of-view angle, in degrees.
---@return number # Matching radius on screen, in pixels.
---@nodiscard
function utils.fov_to_pixel_radius(fov_degree) end

---Returns the visible enemy closest to the camera crosshair.
---Considers living, visible enemy players only.
---@return entity? # Closest visible enemy, nil when none is found.
---@nodiscard
function utils.find_nearest_visible_enemy() end

---Returns a target within a field-of-view cone around the camera.
---@param fov number Field-of-view angle around the camera direction, in degrees.
---@return entity? # A target inside the cone, nil when none is within it.
---@nodiscard
function utils.find_target_in_fov(fov) end

---Looks up an item or ability definition by its subclass token.
---@param subclass_id integer Subclass token, as returned by utils.subclass_id.
---@param subclass_type? integer Restricts the match to one registry group; omit or pass -1 to accept any group. Default: -1.
---@return raw_ptr? # Definition object, exposing the same fields as entity:get_vdata, nil when no definition matches.
---@return string? # Localized display name, nil when none is available.
---@nodiscard
function utils.get_vdata_by_subclass(subclass_id, subclass_type) end

---Returns an unscaled property from an ability or item definition.
---Pass a definition returned by utils.get_vdata_by_subclass or ability:get_vdata. Other handle types are not supported.
---@param vdata raw_ptr Ability or item definition.
---@param name string Property name to look up.
---@return raw_ptr? # Property data, nil when the name does not exist.
---@nodiscard
function utils.get_vdata_property(vdata, name) end

---Returns an ability property for a player, including learned upgrades and applicable item bonuses.
---@param pawn player_pawn Player whose ability is evaluated.
---@param ability_token integer Token returned by utils.subclass_id.
---@param property_name string Ability property to evaluate.
---@return number? # Value, nil when it cannot be evaluated for that player.
---@nodiscard
function utils.get_scaled_ability_property(pawn, ability_token, property_name) end

---Returns the enemy closest to the camera crosshair.
---Considers living enemy players only. Visibility is not required, so an enemy behind cover can still be returned.
---@return entity? # Closest living enemy, nil when none is found.
---@nodiscard
function utils.find_nearest_fov_enemy() end

---Returns the view angle that points from one position to another.
---@param src Vector Position the angle is measured from, in world units.
---@param dst Vector Position the angle points at, in world units.
---@return Angle? # View angle from src toward dst, or nil for invalid vectors.
---@nodiscard
function utils.calc_angle(src, dst) end

---Returns the angle between two view directions.
---@param src Angle First view angle.
---@param dst Angle Second view angle.
---@return number # Angle between the two directions, in degrees.
---@nodiscard
function utils.get_fov(src, dst) end

---Returns the shortest signed difference between two angles.
---@param dst number Target angle, in degrees.
---@param src number Source angle, in degrees.
---@return number # Normalized difference dst - src, in degrees within the range -180 to 180.
---@nodiscard
function utils.angle_diff(dst, src) end

---Returns the aim position that leads a moving target for a given ability.
---Aim at the returned point so the ability's shot hits the moving target.
---@param src Vector Firing position, in world units.
---@param dst Vector Current target position, in world units.
---@param target_velocity Vector Target velocity, in world units per second.
---@param ability entity Ability the shot is fired with.
---@param shooter? entity Entity taking the shot; defaults to the local player.
---@return Vector? # Predicted aim position in world units, nil when the ability cannot fire or no shooter is available.
---@nodiscard
function utils.predict_bullet(src, dst, target_velocity, ability, shooter) end

---Returns the local player's slide ability level.
---@return integer # Slide level, -1 when the local player has no slide ability.
---@nodiscard
function utils.get_slide_level() end

---Returns the local player's current slide angle.
---@return number # Slide angle in degrees, 0 when the local player has no slide ability.
---@nodiscard
function utils.get_slide_angle() end

---Returns whether a line segment crosses an entity.
---@param start Vector Segment start, in world units.
---@param end_pos Vector Segment end, in world units.
---@param ent entity Entity to test against.
---@return boolean # True when the segment intersects the entity, false when it does not or the entity is gone.
---@nodiscard
function utils.is_line_intersect_entity(start, end_pos, ent) end

---Returns where a line segment first enters an entity.
---@param start Vector Segment start, in world units.
---@param end_pos Vector Segment end, in world units.
---@param ent entity Entity to test against.
---@return Vector? # Intersection point in world units, nil when the segment misses the entity or the entity is gone.
---@nodiscard
function utils.get_line_intersection_entity(start, end_pos, ent) end

---Returns whether a swept sphere between two points hits an entity.
---@param start Vector Segment start, in world units.
---@param end_pos Vector Segment end, in world units.
---@param hull_radius number Sphere radius, in world units.
---@param ent entity Entity to test against.
---@param ent_origin_offset Vector Offset added to the entity origin before the test, in world units.
---@return boolean # True when the swept sphere intersects the entity, false when it does not or the entity is gone.
---@nodiscard
function utils.is_hull_intersect_entity(start, end_pos, hull_radius, ent, ent_origin_offset) end

---Converts a world position to a minimap coordinate.
---@param vec Vector World position, in world units.
---@return Vec2 # Minimap coordinate for the position.
---@nodiscard
function utils.world_to_map(vec) end

---Converts a minimap coordinate to a world position.
---@param vec Vector|Vec2 Minimap coordinate, each axis 0 to 255 with (0,0) at the bottom-left and (255,255) at the top-right.
---@return Vector # World position, a zero vector when the map bounds are unavailable.
---@nodiscard
function utils.minimap_to_world(vec) end

---Converts a minimap coordinate to its minimap screen position.
---@param vec Vector|Vec2 Minimap coordinate, each axis 0 to 255.
---@return Vec2 # Screen position of that point on the minimap, in pixels.
---@nodiscard
function utils.minimap_percent_to_minimap(vec) end

---Returns whether the minimap is currently drawn.
---An overlay that leaves the HUD painted still counts as visible; pair this with utils.is_in_game_ui when that distinction matters.
---@return boolean # True while the minimap is drawn.
function utils.is_minimap_visible() end

---Returns whether the in-game UI state is active.
---@return boolean # False in the escape menu and the dashboard.
function utils.is_in_game_ui() end

---Runs a console command.
---@param cmd string Console command line to run.
function utils.execute_command(cmd) end

---Reloads all Lua scripts.
function utils.reload_scripts() end

---Serializes a Lua table to a JSON string.
---@param tbl table Table to serialize.
---@return string # JSON text.
---@nodiscard
function utils.json_encode(tbl) end

---Parses a JSON string into a Lua table.
---@param str string JSON text to parse.
---@return table? # Decoded table, nil when the text is not valid JSON.
---@nodiscard
function utils.json_decode(str) end

---Returns a stable numeric token for a name.
---The token is the value the subclass_id argument of utils.get_vdata_by_subclass expects, and it stays the same across sessions for a given name, so compute it once at script load rather than every frame.
---@param name string Name to tokenize.
---@return integer? # Token for the name, nil when name is empty.
---@nodiscard
function utils.subclass_id(name) end
