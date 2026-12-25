---@meta
-- Generated file. Do not edit.

Localizer = {}

---Returns the localized string for a token in the current language.
---When the token has no registered translation, returns the token unchanged.
---@param str string Token to localize.
---@return string # Localized string, or str unchanged when no translation is registered.
function Localizer.Get(str) end

---Registers a token with the localizer, using the token itself as its value.
---Has no effect on a token that already has a value, whether set by this function or by SetToken.
---@param str string Token to register.
---@return nil
function Localizer.RegToken(str) end

---Sets or overrides the localized value for a token.
---@param key string Token to set.
---@param value string Value Localizer.Get returns for this token.
---@return nil
function Localizer.SetToken(key, value) end
