---@meta
-- Generated file. Do not edit.

file_spoofer = {}

---Registers a virtual resource. Once registered, anything in the game that reads the given path receives the given content instead of any file that exists on disk at that path.
---The path is used exactly as given, aside from normalizing to forward slashes, with no extension rewriting. For a resource type the game expects in a compiled form (see file_spoofer.add_folder), pass a path that already ends in the compiled extension.
---@param path string Resource path to register. Both slash directions are accepted.
---@param content string Content to serve for that path.
---@return boolean # True once the resource is registered. Registering a path that is already registered replaces its content.
function file_spoofer.add_resource(path, content) end

---Registers every file under a folder as a virtual resource, recursively.
---Each file is registered at the path it has relative to the given folder. Known Panorama UI source files (.js, .css, .xml, .svg) are registered under their compiled extension instead (.vjs_c, .vcss_c, .vxml_c, .vsvg_c); every other file keeps its original extension. Registering a path that is already registered replaces its content.
---@param path string Folder to scan. Both slash directions are accepted.
---@return boolean # True once every file under the folder has been registered. False when the folder does not exist or is empty, or a file inside it could not be registered.
function file_spoofer.add_folder(path) end

---Reloads a registered resource in any Panorama UI panel that already has it loaded, so open panels can pick up content just registered with file_spoofer.add_resource or file_spoofer.add_folder without being recreated.
---Note: The reload happens on a later frame, once a Panorama UI is next available. If no Panorama UI is currently active, the call has no effect.
---@param file_name string Path of the resource to reload. Both slash directions are accepted.
function file_spoofer.reload_resource(file_name) end
