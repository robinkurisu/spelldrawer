-- Safe reads of game objects: a method or field that errors or is missing gives nil instead of
-- stopping the frame. Also an entity's handle, whether it is valid, and the modifiers it wears.

local U = require("utils.base")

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

-- string names repeat every read: lower each spelling once
local low_cache = {}

function U.lower(s)
  if not s or s == "" then
    return nil
  end

  local low = low_cache[s]
  if not low then
    low = s:lower()
    low_cache[s] = low
  end

  return low
end

-- whether `e` wears a modifier whose name, lower-cased, contains `key`
function U.has_modifier(e, key)
  local mods = e and U.try(e, "get_modifiers")
  for _, m in ipairs(type(mods) == "table" and mods or {}) do
    local low = U.lower(U.try(m, "get_name"))
    if low and low:find(key, 1, true) then
      return true
    end
  end

  return false
end

-- the original (user) button mask held on `cmd`, as an integer
function U.orig_buttons(cmd)
  return math.tointeger(U.try(cmd, "get_orig_buttons_down_mask")) or 0
end

local CLICK_KEY = InputBitMask_t and InputBitMask_t.IN_ATTACK or 1

-- Confirms a targeted spell/item cast with alternating left clicks: presses on odd counts,
-- releases a held fire button on even counts so the next odd command is a fresh click.
function U.confirm_click(cmd, n)
  if n % 2 == 1 then
    cmd:press(CLICK_KEY)
  elseif U.orig_buttons(cmd) & CLICK_KEY ~= 0 then
    cmd:release(CLICK_KEY)
  end
end

-- Silent aim at `pos` for `ability` (optionally on `target`), running `on_aimed` once aimed.
function U.silent_aim(cmd, pos, target, ability, on_aimed)
  return cmd:aim({
    aim_pos = pos,
    target_ent = target,
    ability_ent = ability,
    aim_type = aim and aim.type.SILENT or 2,
    on_aimed_callback = on_aimed,
  })
end
