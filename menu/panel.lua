-- The Changelog panel: drawn beside the menu while the General card's Changelog switch is on and
-- the menu is open (the menu itself only lays out widgets, too narrow for it). It lists
-- menu/changelog.lua, scrolled with the mouse wheel.

local CHANGELOG = require("menu.changelog")
local ui = require("menu.controls").ui

local log_font, log_bold
local log_scroll, log_rows, log_rows_w = 0, nil, nil -- log_rows: { rows, height } at width log_rows_w

do
  local flag = Enum and Enum.FontCreate and Enum.FontCreate.FONTFLAG_ANTIALIAS or 16
  local ok, h = pcall(Render.LoadFont, "Tahoma", flag, 400)
  if ok then log_font = h end

  ok, h = pcall(Render.LoadFont, "Tahoma", flag, 700)
  if ok then log_bold = h end
end

-- splits text into lines no wider than width, at spaces; a longer word gets a line of its own.
-- measure(str) gives a string's width; characters if left out
local function wrap(text, width, measure)
  measure = measure or function(str) return #str end
  local out, cur = {}, ""
  for word in text:gmatch("%S+") do
    if cur ~= "" and measure(cur .. " " .. word) > width then
      out[#out + 1], cur = cur, word
    else
      cur = cur == "" and word or cur .. " " .. word
    end
  end

  if cur ~= "" then out[#out + 1] = cur end
  return out
end

-- every row of the panel at text width w: { text, font, size, color, x offset, y }, and the total
-- height
local function layout(w, s, accent, text)
  local rows, y = {}, 0
  local function measure(str) return Render.TextSize(log_font, 13 * s, str).x end
  for i, entry in ipairs(CHANGELOG) do
    if i > 1 then y = y + 14 * s end -- room between versions
    rows[#rows + 1] = { "v" .. entry[1], log_bold, 15 * s, accent, 0, y }
    y = y + 15 * s * 1.5
    local size, indent = 13 * s, 14 * s -- indent: the bullet's column
    for _, line in ipairs(entry[2]) do
      for k, piece in ipairs(wrap(line, w - indent, measure)) do
        if k == 1 then rows[#rows + 1] = { "\u{2022}", log_font, size, accent, 2 * s, y } end
        rows[#rows + 1] = { piece, log_font, size, text, indent, y }
        y = y + size * 1.35
      end

      y = y + 3 * s -- a little room between changes
    end
  end

  return rows, y
end

-- the title and a close cross, at the panel's top left (x, y); true once the cross is clicked
local function draw_title(x, y, w, s, pad, accent, col)
  Render.Text(log_bold, 18 * s, "Evade Changelog", Vec2(x + pad, y + pad), col(255, 255, 255, 255))
  local cx, cy, cr = x + w - pad - 6 * s, y + pad + 9 * s, 6 * s
  local hit = cr + 4 * s
  local over = input.cursor_in_bounds(Vec2(cx - hit, cy - hit), Vec2(cx + hit, cy + hit))
  local xc = over and accent or col(160, 160, 170, 255)
  Render.Line(Vec2(cx - cr, cy - cr), Vec2(cx + cr, cy + cr), xc, 2 * s)
  Render.Line(Vec2(cx - cr, cy + cr), Vec2(cx + cr, cy - cr), xc, 2 * s)
  return over and input.is_pressed(Enum.ButtonCode.KEY_MOUSE1)
end

-- once a frame, from on_draw: the panel, while the switch is on and the menu open
local function draw_changelog()
  local sw = ui.sp_changelog
  if not sw or not sw:Get() then return end

  if not Menu.Opened() then -- closes with the menu, so it doesn't pop up next time
    sw:Set(false)
    return
  end

  if not log_font then return end

  local s = (Menu.Scale() or 100) / 100
  local a = Menu.Alpha() or 1
  if a > 1 then a = a / 255 end -- shortcut: Alpha's range isn't documented, 0-1 or 0-255 both work

  local function col(r, g, b, al) return Color(r, g, b, math.floor(al * a)) end
  local accent, text = col(255, 85, 85, 255), col(220, 220, 225, 255)

  -- beside the menu on the right, or on the left if the screen ends first; as tall as the menu
  local mp, ms = Menu.Pos(), Menu.Size()
  local w, pad, gap = 420 * s, 16 * s, 10 * s
  local x = mp.x + ms.x + gap
  if x + w > Render.ScreenSize().x then x = mp.x - gap - w end

  local y, h = mp.y, ms.y
  Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), col(18, 18, 22, 240), 8 * s)
  Render.Rect(Vec2(x, y), Vec2(x + w, y + h), col(255, 255, 255, 25), 8 * s)
  if draw_title(x, y, w, s, pad, accent, col) then
    sw:Set(false)
    return
  end

  local top = y + pad + 34 * s
  local rule = top - 10 * s -- the line under the title
  Render.Line(Vec2(x + pad, rule), Vec2(x + w - pad, rule), col(255, 255, 255, 25), 1)

  -- the rows, laid out again only when the width changes (menu scale), scrolled and clipped
  local tw = w - 2 * pad - 8 * s -- room for the scrollbar
  if log_rows_w ~= tw then log_rows, log_rows_w = { layout(tw, s, accent, text) }, tw end

  local rows, total = log_rows[1], log_rows[2]
  local view = y + h - pad - top
  local over = input.cursor_in_bounds(Vec2(x, y), Vec2(x + w, y + h))
  local keys = Enum.ButtonCode
  if over and input.is_pressed(keys.KEY_MWHEELUP) then log_scroll = log_scroll - 60 * s end
  if over and input.is_pressed(keys.KEY_MWHEELDOWN) then log_scroll = log_scroll + 60 * s end

  log_scroll = math.max(0, math.min(log_scroll, math.max(0, total - view)))
  Render.PushClip(Vec2(x, top), Vec2(x + w, top + view))
  for _, r in ipairs(rows) do
    local ry = top + r[6] - log_scroll
    if ry + r[3] * 2 > top and ry < top + view then
      -- colors were made at layout time: tint again so the menu's fade reaches them
      Render.Text(r[2], r[3], r[1], Vec2(x + pad + r[5], ry), col(r[4].r, r[4].g, r[4].b, 255))
    end
  end

  Render.PopClip()
  if total > view then -- the scrollbar
    local bx, bh = x + w - pad + 2 * s, view * view / total
    local by = top + (view - bh) * log_scroll / (total - view)
    Render.FilledRect(Vec2(bx, by), Vec2(bx + 3 * s, by + bh), col(255, 255, 255, 60), 2 * s)
  end
end

return {
  wrap = wrap,
  draw_changelog = draw_changelog,
}
