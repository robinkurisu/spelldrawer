-- Shared helpers, palette, scaling, and image cache for the Incoming Threat & Status HUD.

local U = require("utils.all")
local ui = require("menu.controls").ui

local CFG = U.CFG
local max, min, floor = math.max, math.min, math.floor

local font, bold = U.load_font(400), U.load_font(700)
local images = {} -- panorama path or cache id -> Render image handle, or false when unavailable
local vdata_images = {} -- ability name -> resolved panorama image path, or false when none

-- fallback shield + parry deflect flash SVG used when melee parry has no vdata icon
local PARRY_SVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
  .. '<path fill="#FFFFFF" d="M12 2.4L4.4 5.5v5.6c0 5 3.2 9.5 7.6 10.9 4.4-1.4 7.6-5.9 7.6-10.9V5.5L12 2.4zm0 2.3l5.3 2.2v4.2c0 3.8-2.3 7.3-5.3 8.5-3-1.2-5.3-4.7-5.3-8.5V6.9L12 4.7z"/>'
  .. '<path fill="#FFFFFF" d="M12 6.5L8.3 8v3.1c0 2.5 1.4 4.8 3.7 5.9V6.5z" opacity="0.85"/>'
  .. '<path fill="#FFFFFF" d="M17.2 1.6l1.1 2.4 2.4 1.1-2.4 1.1-1.1 2.4-1.1-2.4-2.4-1.1 2.4-1.1z"/>'
  .. '</svg>'
local PARRY_SVG_ID = "evade_hud_parry_icon"

local BG = Color(16, 17, 22, 220)
local BG_CHIP = Color(28, 30, 38, 225)
local BORDER = Color(255, 255, 255, 32)
local TEXT = Color(236, 238, 244, 255)
local DIM = Color(152, 156, 168, 255)
local SHADOW = Color(0, 0, 0, 210)
local GOOD = Color(90, 230, 130, 255)
local INFO = Color(90, 190, 255, 255)
local PARRY = Color(190, 120, 255, 255)
local WARN = Color(255, 195, 75, 255)
local HIGH = Color(255, 125, 60, 255)
local BAD = Color(255, 85, 85, 255)

local KIND_COLOR = {
  parry = PARRY,
  counterspell = PARRY,
  spell = INFO,
  dash = INFO,
  walk = GOOD,
  dispel = GOOD,
  warn = BAD,
  none = BAD,
}

-- color `c` with alpha `a` (0..255)
local function rgba(c, a)
  return Color(c.r, c.g, c.b, floor(max(0, min(255, a))))
end

-- threat color by effective danger level (1..5)
local function danger_color(lv)
  if lv >= 5 then return BAD end
  if lv >= 4 then return HIGH end
  if lv >= 3 then return WARN end
  return INFO
end

-- accent color by action/feedback kind
local function kind_color(kind)
  return KIND_COLOR[kind] or TEXT
end

-- whether a HUD menu switch is enabled (falls back to its default when unread)
local function enabled(key)
  local v = U.try(ui[key], "Get")
  if type(v) == "boolean" then return v end
  return CFG.DEFAULTS[key] == true
end

-- numeric HUD menu control value with default fallback
local function setting(key)
  local v = tonumber(U.try(ui[key], "Get"))
  return v or CFG.DEFAULTS[key]
end

-- HUD scale from the game's UI scale (1.0 at 1080p)
local function scale()
  local ok, ui_s = pcall(function() return Render.UIScale and Render.UIScale() end)
  return ok and type(ui_s) == "number" and ui_s > 0.2 and ui_s or 1
end

-- whether the in-game HUD is active (hides overlays in dashboard / escape menu)
local function in_game_ui()
  if not (utils and utils.is_in_game_ui) then return true end
  local ok, active = pcall(utils.is_in_game_ui)
  return not ok or active ~= false
end

-- screen dimensions as (w, h), or nil when unavailable
local function screen_size()
  local ok, sz = pcall(Render.ScreenSize)
  if ok and sz and sz.x and sz.y and sz.x > 0 and sz.y > 0 then
    return sz.x, sz.y
  end
  return nil
end

-- cached image handle for a panorama asset path (texture or SVG), or nil when unavailable
local function load_image(path)
  if not path or path == "" then return nil end
  local h = images[path]
  if h ~= nil then return h or nil end

  local loaded
  if (path:find("%.vsvg") or path:find("%.svg")) and Render.LoadSvg then
    local ok, svg_h = pcall(Render.LoadSvg, path, Vec2(64, 64))
    if ok and svg_h and svg_h ~= 0 then loaded = svg_h end
  end
  if not loaded then
    local ok, img_h = pcall(Render.LoadImage, path)
    if ok and img_h and img_h ~= 0 then loaded = img_h end
  end

  images[path] = loaded or false
  return loaded
end

-- cached image handle rendered from an inline SVG string, or nil when unavailable
local function load_svg_string(svg, cache_id)
  if not (svg and cache_id and Render.LoadSvgString) then return nil end
  local h = images[cache_id]
  if h ~= nil then return h or nil end

  local ok, loaded = pcall(Render.LoadSvgString, svg, Vec2(64, 64), cache_id)
  images[cache_id] = ok and loaded and loaded ~= 0 and loaded or false
  return images[cache_id] or nil
end

-- reads an ability's panorama icon path from its vdata (`m_strAbilityImage`), cached by name
local function ability_image(ab)
  local name = ab and U.try(ab, "get_name")
  if not name or name == "" then return nil end
  local cached = vdata_images[name]
  if cached ~= nil then return cached or nil end

  local vd = U.try(ab, "get_vdata")
  local img = vd and U.field(vd, "m_strAbilityImage")
  local path
  if img and U.try(img, "is_empty") ~= true then
    path = U.try(img, "get_file_path")
    if not path or path == "" then path = U.try(img, "get_name") end
  end

  vdata_images[name] = (type(path) == "string" and path ~= "") and path or false
  return vdata_images[name] or nil
end

-- drop-shadow text at (x, y)
local function draw_text(f, size, str, x, y, col, alpha)
  if not (f and str and str ~= "") then return end
  local a = alpha or col.a or 255
  Render.Text(f, size, str, Vec2(x + 1, y + 1), rgba(SHADOW, a * 0.85))
  Render.Text(f, size, str, Vec2(x, y), rgba(col, a))
end

-- clockwise-wound filled triangle (avoids soft inner seams in the renderer)
local function filled_tri(a, b, c, col)
  if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) < 0 then
    b, c = c, b
  end
  Render.FilledTriangle({ a, b, c }, col)
end

-- condenses evade's verbose `why` chain into a short, readable status reason
local WHY_PATTERNS = {
  { "no stamina", "No stamina" },
  { "stunned", "Stunned" },
  { "rooted", "Rooted" },
  { "parry on cooldown", "Parry CD" },
  { "Counterspell on cooldown", "Counterspell CD" },
  { "too late", "Too late" },
  { "ends clear", "Boxed in" },
  { "clear of it", "Boxed in" },
}

local function filter_reason(why)
  local lists = {}
  if why:find("unticked in the Dodge list", 1, true) then lists[#lists + 1] = "Dodge / Dashing" end
  if why:find("unticked in the Escapes list", 1, true) then lists[#lists + 1] = "Escapes" end
  if why:find("unticked in the Items list", 1, true) then lists[#lists + 1] = "Items" end
  if #lists > 0 then
    return "Unticked in " .. table.concat(lists, ", ")
  end

  local floor = why:match("kept for danger (%d+)%+")
  if floor then
    local cc = why:find("crowd control spells", 1, true) ~= nil
    return "Kept for Danger " .. floor .. "+" .. (cc and " CC" or "")
  end
  if why:find("kept for crowd control spells", 1, true) then
    return "Kept for CC only"
  end

  return nil
end

local function shorten_why(why)
  if type(why) ~= "string" or why == "" then return nil end
  for _, p in ipairs(WHY_PATTERNS) do
    if why:find(p[1], 1, true) then return p[2] end
  end

  local filtered = filter_reason(why)
  if filtered then return filtered end
  if why:find("not ready", 1, true) then return "Escapes CD" end

  local first = (why:match("^([^,]+)") or why):gsub("^%s+", ""):gsub("%s+$", "")
  return first:sub(1, 1):upper() .. first:sub(2)
end

-- 1-2 letter fallback monogram for a spell/item name when its icon isn't loaded
local function monogram(name)
  if type(name) ~= "string" or name == "" then return "!" end
  local a, b = name:match("^(%a)%S*%s+(%a)")
  if a and b then return (a .. b):upper() end
  return name:sub(1, 2):upper()
end

return {
  font = font,
  bold = bold,
  BG = BG,
  BG_CHIP = BG_CHIP,
  BORDER = BORDER,
  TEXT = TEXT,
  DIM = DIM,
  SHADOW = SHADOW,
  GOOD = GOOD,
  INFO = INFO,
  PARRY = PARRY,
  PARRY_SVG = PARRY_SVG,
  PARRY_SVG_ID = PARRY_SVG_ID,
  WARN = WARN,
  HIGH = HIGH,
  BAD = BAD,
  rgba = rgba,
  danger_color = danger_color,
  kind_color = kind_color,
  enabled = enabled,
  setting = setting,
  scale = scale,
  in_game_ui = in_game_ui,
  screen_size = screen_size,
  load_image = load_image,
  load_svg_string = load_svg_string,
  ability_image = ability_image,
  draw_text = draw_text,
  filled_tri = filled_tri,
  shorten_why = shorten_why,
  monogram = monogram,
}
