---@meta
-- Generated file. Do not edit.

---A reference to an image asset.
---@class CPanoramaImageName
CPanoramaImageName = {}

---Returns the name of the referenced image asset.
---@return string # Empty when no image is set.
function CPanoramaImageName:get_name() end

---Returns the image asset path for rendering.
---@return string # Empty when no image is set.
function CPanoramaImageName:get_file_path() end

---Returns whether no image is set.
---@return boolean # True when no image is set.
function CPanoramaImageName:is_empty() end
