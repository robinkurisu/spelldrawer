---@meta
-- Generated file. Do not edit.

input = {}

---Returns the current mouse cursor position.
---@return Vec2 # Cursor position in screen coordinates.
function input.cursor_pos() end

---Checks whether the cursor lies within a rectangle.
---@param start Vector|Vec2 One corner of the rectangle, in screen coordinates.
---@param end_ Vector|Vec2 The opposite corner of the rectangle, in screen coordinates.
---@return boolean # True when the current cursor position lies within the rectangle formed by start and end_, inclusive of its edges.
function input.cursor_in_bounds(start, end_) end

---Checks whether mouse input is available to a cursor.
---@return boolean # True while the game cursor or Umbrella menu can receive mouse input.
---@nodiscard
function input.has_free_cursor() end

---Checks whether a key is currently held down.
---Returns false while a text input field has focus, regardless of the actual key state.
---@param key Enum.ButtonCode Key to check.
---@return boolean # True while key is held down.
function input.is_down(key) end

---Checks whether a key was just pressed.
---True only for the update on which key transitions from up to down; false while it continues to be held and while it is up. Returns false while a text input field has focus, regardless of the actual key state.
---@param key Enum.ButtonCode Key to check.
---@return boolean # True on the update key was pressed.
function input.is_pressed(key) end
