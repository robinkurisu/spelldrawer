---@meta
-- Generated file. Do not edit.

sound = {}

---Returns the hash token for a sound event name.
---The hash is an opaque, stable numeric token for the event: the same name always produces the same token, but the token carries no meaning on its own. Use sound.name to recover the name from a token and sound.is_valid_hash to check whether a token corresponds to a registered event.
---@param name string Sound event name.
---@return integer? # Hash token for name, nil when the sound system is not available.
function sound.hash(name) end

---Returns the sound event name for a hash token.
---Inverse of sound.hash. Returns nil when the hash does not correspond to a known sound event.
---@param hash integer Hash token, as returned by sound.hash.
---@return string? # Event name, nil when hash is not a known sound event.
function sound.name(hash) end

---Checks whether a hash token corresponds to a registered sound event.
---@param hash integer Hash token to check.
---@return boolean # True when hash corresponds to a known sound event.
function sound.is_valid_hash(hash) end
