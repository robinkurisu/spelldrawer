-- Safe reads of game objects: a method or field that errors or is missing gives nil instead of
-- stopping the frame. Also an entity's handle, whether it is valid, and the modifiers it wears.

local U = require("utils.base")

U.OWNER_FIELDS = { "m_hOwnerEntity", "m_hOwner", "m_hCaster", "m_hAbilityOwner", "m_hOwnerPawn", "m_nOwner" } -- where an entity names its owner
U.SLOTS = { -- a hero's four ability slots
  EAbilitySlots_t and EAbilitySlots_t.ESlot_Signature_1 or 0,
  EAbilitySlots_t and EAbilitySlots_t.ESlot_Signature_2 or 1,
  EAbilitySlots_t and EAbilitySlots_t.ESlot_Signature_3 or 2,
  EAbilitySlots_t and EAbilitySlots_t.ESlot_Signature_4 or 3,
}

-- `obj`'s method `method` called with the rest (unprotected: U.try is the safe one)
local function call(obj, method, ...)
  return obj[method](obj, ...)
end

-- `obj`'s field `name` (unprotected: U.field is the safe one)
local function index(obj, name)
  return obj[name]
end

U.call = call

-- `obj`'s method `method` called with the rest, or nil when `obj` is nil or the call errors
function U.try(obj, method, ...)
  if obj == nil then
    return nil
  end

  local ok, v = pcall(call, obj, method, ...)
  if ok then
    return v
  end

  return nil
end

-- `obj`'s field `name`, or nil when `obj` is nil or reading it errors
function U.field(obj, name)
  if obj == nil then
    return nil
  end

  local ok, v = pcall(index, obj, name)
  if ok then
    return v
  end

  return nil
end

-- whether `e` is an entity that is still there
function U.valid(e)
  return e ~= nil and U.try(e, "valid") == true
end

-- `e`'s handle, or nil
function U.handle(e)
  return e and U.try(e, "get_handle")
end

-- modifier names repeat: lower each spelling once, not once per ask
local low_cache = {}

-- whether `e` wears a modifier whose name, lower-cased, contains `key`
function U.has_modifier(e, key)
  local mods = e and U.try(e, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local n = U.try(m, "get_name")
    if n then
      local low = low_cache[n]
      if not low then
        low = n:lower()
        low_cache[n] = low
      end

      if low:find(key, 1, true) then
        return true
      end
    end
  end

  return false
end
