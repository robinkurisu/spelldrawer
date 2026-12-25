---@meta
-- Generated file. Do not edit.

---A handle to a panel in the Panorama UI tree (buttons, labels, containers, images, and similar layout elements).
---A handle can outlive the panel it points to. Every method other than is_valid raises a Lua error when the handle no longer resolves to a live panel.
---@class uipanel
uipanel = {}

---Returns whether this handle still resolves to a live panel.
---Unlike every other method on this type, is_valid never raises an error; it is the one safe way to test a handle before using it.
---@return boolean
---@nodiscard
function uipanel:is_valid() end

---Returns the panel's id.
---@return string # Empty string when the panel has no id set.
---@nodiscard
function uipanel:get_id() end

---Sets the panel's id.
---@param id string New id for the panel.
function uipanel:set_id(id) end

---Returns whether the panel has an id set.
---@return boolean
---@nodiscard
function uipanel:has_id() end

---Returns the panel's type name (its layout element tag, such as "Panel", "Label" or "Button").
---@return string # Empty string when the type is unknown.
---@nodiscard
function uipanel:get_panel_type() end

---Returns this panel's parent.
---@return uipanel? # Nil for a panel with no parent (a root panel).
---@nodiscard
function uipanel:get_parent() end

---Finds a direct child by id.
---@param id string Id to match.
---@return uipanel? # Nil when no direct child has that id.
---@nodiscard
function uipanel:find_child(id) end

---Finds a descendant by id, searching this panel's full subtree.
---@param id string Id to match.
---@return uipanel? # Nil when no descendant has that id.
---@nodiscard
function uipanel:find_child_traverse(id) end

---Finds an ancestor by id, walking up the parent chain.
---@param id string Id to match.
---@return uipanel? # Nil when no ancestor has that id.
---@nodiscard
function uipanel:find_ancestor(id) end

---Finds a descendant by id, limited to panels defined in the same layout file as this panel.
---@param id string Id to match.
---@return uipanel? # Nil when no matching panel is found.
---@nodiscard
function uipanel:find_child_in_layout_file(id) end

---Finds every descendant that has a given class, searching this panel's full subtree.
---@param class_name string Class to match.
---@return uipanel[] # Matching descendants, empty when none are found.
---@nodiscard
function uipanel:find_children_with_class_traverse(class_name) end

---Finds a descendant by walking a path of ids, each step matching a direct child of the previous result.
---@param path string[] Ids to match in order, starting from a direct child of this panel.
---@param with_logs? boolean Logs a message when the path cannot be resolved. Default: false.
---@return uipanel? # Nil when the path is empty or any step fails to match.
---@nodiscard
function uipanel:find_child_by_path(path, with_logs) end

---Finds the first direct child that has a given class.
---@param class_name string Class to match.
---@return uipanel? # Nil when no direct child has that class.
---@nodiscard
function uipanel:find_child_with_class(class_name) end

---Finds every descendant that has a given id, searching this panel's full subtree.
---@param id_name string Id to match.
---@return uipanel[] # Matching descendants, empty when none are found.
---@nodiscard
function uipanel:find_children_with_id_traverse(id_name) end

---Returns this panel's direct children, in order.
---@return uipanel[] # Empty when the panel has no children.
---@nodiscard
function uipanel:children() end

---Returns the number of direct children.
---@return integer
---@nodiscard
function uipanel:get_child_count() end

---Returns the direct child at a given index.
---@param index integer Zero-based child index.
---@return uipanel? # Nil when the index is out of range.
---@nodiscard
function uipanel:get_child(index) end

---Returns this panel's first direct child.
---@return uipanel? # Nil when the panel has no children.
---@nodiscard
function uipanel:get_first_child() end

---Returns this panel's last direct child.
---@return uipanel? # Nil when the panel has no children.
---@nodiscard
function uipanel:get_last_child() end

---Returns the index of a direct child.
---@param child uipanel Direct child to look up.
---@return integer # Zero-based index of child among this panel's direct children.
---@nodiscard
function uipanel:get_child_index(child) end

---Returns the panel's current layout width in pixels.
---@return number
---@nodiscard
function uipanel:get_actual_layout_width() end

---Returns the panel's current layout height in pixels.
---@return number
---@nodiscard
function uipanel:get_actual_layout_height() end

---Shows or hides the panel.
---@param visible boolean
function uipanel:set_visible(visible) end

---Returns whether the panel is currently visible.
---@return boolean
---@nodiscard
function uipanel:is_visible() end

---Returns every class currently set on the panel.
---@return string[] # Empty when the panel has no classes.
---@nodiscard
function uipanel:get_class_list() end

---Adds a single class to the panel.
---@param class_name string Class to add. Has no effect if already present.
function uipanel:add_class(class_name) end

---Removes a single class from the panel.
---@param class_name string Class to remove. Has no effect if not present.
function uipanel:remove_class(class_name) end

---Adds one or more classes to the panel.
---@param class_name string One or more class names, separated by spaces.
function uipanel:add_classes(class_name) end

---Removes one or more classes from the panel.
---@param class_name string One or more class names, separated by spaces.
function uipanel:remove_classes(class_name) end

---Returns whether the panel has a given class.
---@param class_name string Class to check.
---@return boolean
---@nodiscard
function uipanel:has_class(class_name) end

---Returns whether any ancestor of this panel has a given class.
---@param class_name string Class to check.
---@return boolean
---@nodiscard
function uipanel:ascendant_has_class(class_name) end

---Adds or removes a class based on a flag.
---@param class_name string Class to add or remove.
---@param add boolean True adds the class, false removes it.
function uipanel:set_has_class(class_name, add) end

---Momentarily toggles a class on the panel so that any CSS transition or animation bound to it replays, even when the class was already present.
---@param class_name string Class to trigger.
function uipanel:trigger_class(class_name) end

---Sets the panel's class within a named category, replacing any class the panel previously had in that category.
---@param category_name string Category the class belongs to.
---@param class_name string Class to switch to.
function uipanel:switch_class(category_name, class_name) end

---Sets whether the panel can be dragged by the user.
---@param draggable boolean
function uipanel:set_draggable(draggable) end

---Returns whether the panel can currently be dragged by the user.
---@return boolean
---@nodiscard
function uipanel:is_draggable() end

---Reads a named attribute from the panel's layout node.
---@param name string Attribute name.
---@return string # Attribute value, empty when none is set.
---@nodiscard
function uipanel:get_attribute_string(name) end

---Sets a named attribute on the panel's layout node.
---@param name string Attribute name.
---@param value string Attribute value.
function uipanel:set_attribute_string(name, value) end

---Loads a Panorama layout file into this panel.
---@param file_name string Path to the layout file to load.
---@param overload? boolean Forces the file to (re)load even when this panel already has content loaded from a layout file. Default: false.
---@return boolean # True when the file loaded successfully.
---@nodiscard
function uipanel:load_layout_file(file_name, overload) end

---Sets the panel's inline style declaration.
---@param str string Style declaration to apply.
---@return boolean # True when the style was accepted.
---@nodiscard
function uipanel:set_style(str) end

---Applies any pending style changes to the panel.
---@param force_reflow? boolean Recomputes layout even when the panel is not otherwise marked dirty. Default: false.
function uipanel:apply_styles(force_reflow) end

---Removes and destroys every direct child of this panel.
function uipanel:remove_and_delete_children() end

---Schedules this panel for deletion.
---This handle stops resolving as soon as this call returns; any further call on it raises an error, even though the panel itself is only removed after the delay.
---@param delay number Delay in seconds before the panel is actually removed.
function uipanel:delete_async(delay) end

---Returns a Label panel's text.
---Only valid on Label panels; called on any other panel type, it returns an empty string.
---@return string
---@nodiscard
function uipanel:get_text() end

---Sets a Label panel's text.
---Only valid on Label panels; called on any other panel type, it has no effect.
---@param text string
function uipanel:set_text(text) end

---Returns an image panel's image source path.
---Only valid on image-type panels; called on any other panel type, it returns an empty string.
---@return string
---@nodiscard
function uipanel:get_image_src() end

---Returns the panel's on-screen position.
---@return Vec2 # Position in pixels within the game window.
---@nodiscard
function uipanel:get_screen_position() end

---Returns the panel's on-screen position and size.
---@return Vec2 # Position in pixels within the game window.
---@return Vec2 # Size in pixels, x is width and y is height.
---@nodiscard
function uipanel:get_bounds() end

---Executes code in the panel's own script environment (not Lua), in the context of this panel.
---@param script_code string Source to execute.
function uipanel:run_script(script_code) end

panorama = {}

---Searches every panel currently loaded in the UI system for one with a given id, and returns the first match.
---@param id string Id to match.
---@return uipanel? # Nil when no loaded panel has that id.
---@nodiscard
function panorama.get_panel_by_id(id) end

---Searches every panel currently loaded in the UI system for one with a given type name, and returns the first match.
---@param type string Panel type name to match, such as "Panel" or "Label".
---@return uipanel? # Nil when no loaded panel has that type.
---@nodiscard
function panorama.get_panel_by_panel_type(type) end

---Finds a panel by id, then walks a path of further ids, each step matching a direct child of the previous result.
---@param path string[] First entry is looked up among every loaded panel; each further entry must be a direct child of the previous match.
---@param log_error? boolean Logs a message when the path cannot be resolved. Default: false.
---@return uipanel? # Nil when the path is empty or any step fails to match.
---@nodiscard
function panorama.get_panel_by_path(path, log_error) end

---Creates a new panel as a child of an existing panel.
---@param type string Panel type to create, such as "Panel" or "Label".
---@param id string Id assigned to the new panel.
---@param parent uipanel Panel the new panel becomes a child of. Must be a valid panel.
---@param classes? string One or more class names, separated by spaces, applied immediately after creation.
---@param styles? string Inline style declaration applied immediately after creation.
---@return uipanel? # Nil when the panel could not be created, for example when type is not a known panel type.
---@nodiscard
function panorama.create_panel(type, id, parent, classes, styles) end

---Converts a numeric string-table id into the string it represents.
---@param sym integer Numeric id, as returned elsewhere in the panorama API.
---@return string
---@nodiscard
function panorama.sym2string(sym) end

---Shows a centered game announcement.
---Text beginning with "#" is resolved as a localization token. Other text is displayed directly when no matching localization entry exists.
---Context: callback.on_frame.
---@param title string Title text or localization token.
---@param description? string Description text or localization token. Default: "".
---@param class_name? string CSS class applied to the announcement panel. An empty string leaves the default styling unchanged. Default: "".
---@return boolean # True when the announcement was queued, false when the game HUD is unavailable.
function panorama.show_game_announcement(title, description, class_name) end
