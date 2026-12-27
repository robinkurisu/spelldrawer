-- Compact Status Pill & Action Feedback: displays active mode holds (Aggressive Dodge, Danger
-- Only), live readiness/cooldowns for Counterspell, Auto Parry, owned escape spells and debuff
-- removal, the active dodge action, and brief fading toasts when Evade acts or cannot dodge.

local U = require("utils.all")
local ui = require("menu.controls").ui
local C = require("hud.common")
local EC = require("evade.common")

local CFG, S = U.CFG, U.state
local abs, max, min, ceil = math.abs, math.max, math.min, math.ceil

local TOAST_LIFE = 2.0 -- seconds a feedback toast stays visible
local TOAST_FADE = 0.45 -- seconds at the end over which it fades out
local MAX_TOASTS = 2
local WARN_GAP = 1.6 -- seconds between "No Escape" feedback notices
local COUNTER_CD = 23

-- fallback shield + parry deflect flash SVG used when melee parry has no vdata icon
local PARRY_SVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
  .. '<path fill="#FFFFFF" d="M12 2.4L4.4 5.5v5.6c0 5 3.2 9.5 7.6 10.9 4.4-1.4 7.6-5.9 7.6-10.9V5.5L12 2.4zm0 2.3l5.3 2.2v4.2c0 3.8-2.3 7.3-5.3 8.5-3-1.2-5.3-4.7-5.3-8.5V6.9L12 4.7z"/>'
  .. '<path fill="#FFFFFF" d="M12 6.5L8.3 8v3.1c0 2.5 1.4 4.8 3.7 5.9V6.5z" opacity="0.85"/>'
  .. '<path fill="#FFFFFF" d="M17.2 1.6l1.1 2.4 2.4 1.1-2.4 1.1-1.1 2.4-1.1-2.4-2.4-1.1 2.4-1.1z"/>'
  .. '</svg>'
local PARRY_SVG_ID = "evade_hud_parry_icon"

local state = nil -- frame snapshot prepared in on_frame, drawn in on_draw
local last_warn_rt = -math.huge

-- cooldown seconds + down flag for an ability/item; falls back cleanly if get_cooldown is nil
local function read_cd(ab, check_ready, fallback_since, fallback_dur)
  local down = U.ability_cd(ab, check_ready)
  local cd = tonumber(U.try(ab, "get_cooldown")) or 0
  if cd <= 0 and down and fallback_since and fallback_dur then
    cd = max(0, fallback_dur - abs(S.now - fallback_since))
  end
  return down or cd > 0.05, cd > 0.05 and cd or 0
end

-- builds the list of compact readiness chips for tools you own & have enabled
local function build_chips()
  local chips = {}

  -- 1. Counterspell (if owned and not set to Off)
  local cs = U.find_ability(S.me, U.COUNTERSPELL.key)
  if cs and not EC.use_off(U.COUNTERSPELL) then
    local active = S.parry ~= nil and S.now < S.parry.to
    local down, cd = read_cd(cs, true, S.counter_blocked, COUNTER_CD)
    chips[#chips + 1] = {
      tag = "CS",
      image = U.COUNTERSPELL.image,
      ready = not down and not active,
      active = active,
      cd = cd,
      accent = C.PARRY,
    }
  end

  -- 2. Auto Parry (if Heroes or Guardians is ticked)
  if EC.ticked("sp_melee", "Heroes") or EC.ticked("sp_melee", "Guardians") then
    local parry = U.find_ability(S.me, "citadel_ability_melee_parry")
    if parry then
      local active = U.has_modifier(S.me, "modifier_citadel_parry")
      local down, cd = read_cd(parry, false)
      chips[#chips + 1] = {
        tag = "PR",
        image = C.ability_image(parry),
        svg = PARRY_SVG,
        svg_id = PARRY_SVG_ID,
        ready = not down and not active,
        active = active,
        cd = cd,
        accent = C.PARRY,
      }
    end
  end

  -- 3. All owned & enabled escape spells and items
  for _, sp in ipairs(U.EVADE_SPELLS) do
    if not EC.use_off(sp) then
      local ab = U.find_ability(S.me, sp.key)
      if ab then
        local down, cd = read_cd(ab, true)
        chips[#chips + 1] = {
          tag = C.monogram(sp.name),
          image = sp.image,
          ready = not down,
          cd = cd,
          accent = C.INFO,
        }
      end
    end
  end

  -- 4. All owned & enabled Debuff Removal items
  for _, it in ipairs(U.DISPEL_ITEMS) do
    if U.try(ui.sp_dispel, "Get", it.name) ~= false then
      local ab = U.find_ability(S.me, it.key)
      if ab then
        local down, cd = read_cd(ab, true)
        chips[#chips + 1] = {
          tag = C.monogram(it.name),
          image = it.image,
          ready = not down,
          cd = cd,
          accent = C.GOOD,
        }
      end
    end
  end

  return chips
end

-- describes the currently executing dodge plan, if any
local function active_plan()
  local p = S.dodge
  if not p then return nil end

  if p.mode == "none" then
    if p.why and abs(S.rt - last_warn_rt) >= WARN_GAP then
      local reason = C.shorten_why(p.why)
      if reason then
        last_warn_rt = S.rt
        U.hud_note("warn", "No Escape", reason)
      end
    end
    return nil
  end

  local left = p.t and max(0, p.t - (S.now - p.at))
  if p.mode == "counterspell" then
    return {
      mode = "counterspell",
      text = p.parried and "Counterspell Active" or (left and U.fmt("Counterspell %.1fs", left) or "Counterspell"),
      col = C.PARRY,
      image = U.COUNTERSPELL.image,
    }
  elseif p.mode == "spell" and p.spell then
    return {
      mode = "spell",
      text = p.spell.name,
      col = C.INFO,
      image = p.spell.image,
    }
  elseif p.mode == "dash" then
    return { mode = "dash", text = p.dash and p.dash.air and "Air Dashing" or "Dashing", col = C.INFO }
  elseif p.mode == "walk" then
    return { mode = "walk", text = "Dodging", col = C.GOOD }
  end

  return nil
end

-- prunes expired notices and returns up to MAX_TOASTS recent entries newest-first
local function live_toasts()
  local feed = S.hud_feed
  for i = #feed, 1, -1 do
    local age = abs(S.rt - feed[i].rt)
    if age > TOAST_LIFE then table.remove(feed, i) end
  end

  local out = {}
  for i = #feed, max(1, #feed - MAX_TOASTS + 1), -1 do
    local n = feed[i]
    local age = abs(S.rt - n.rt)
    local left = max(0, TOAST_LIFE - age)
    local alpha = left < TOAST_FADE and (left / TOAST_FADE) or 1
    out[#out + 1] = {
      kind = n.kind,
      label = n.label,
      detail = n.detail,
      col = C.kind_color(n.kind),
      image = n.image,
      alpha = alpha,
    }
  end
  return out
end

-- builds the HUD status snapshot once a frame in on_frame
local function update()
  if not (S.me and C.enabled("sp_hud_status")) then
    state = nil
    return
  end

  local active = active_plan()
  local toasts = live_toasts()
  state = {
    aggro = U.try(ui.sp_aggro, "IsDown") == true,
    danger_only = U.try(ui.sp_danger_only, "IsDown") == true,
    parry_up = S.parry ~= nil and S.now < S.parry.to,
    chips = build_chips(),
    active = active,
    toasts = toasts,
  }
end

local function clear()
  state = nil
end

-- draws one readiness icon chip at (x, y) of size `sz`
local function draw_chip(chip, x, y, sz, s)
  local bg = chip.active and C.rgba(chip.accent, 65) or C.BG_CHIP
  local border = chip.active and C.rgba(chip.accent, 235)
    or chip.ready and C.rgba(chip.accent, 110) or C.BORDER
  Render.FilledRect(Vec2(x, y), Vec2(x + sz, y + sz), bg, 5 * s)
  Render.Rect(Vec2(x, y), Vec2(x + sz, y + sz), border, 5 * s, nil, chip.active and 1.5 * s or 1)

  local img = chip.image and C.load_image(chip.image)
  local is_svg = false
  if not img and chip.svg then
    img = C.load_svg_string(chip.svg, chip.svg_id)
    is_svg = img ~= nil
  end
  local inset = (is_svg and 3 or 2) * s
  if img then
    local lit = chip.ready or chip.active
    local tint
    if is_svg then
      tint = chip.active and C.rgba(chip.accent, 255)
        or chip.ready and Color(235, 220, 255, 245)
        or Color(150, 150, 160, 155)
    else
      tint = lit and Color(255, 255, 255, 245) or Color(150, 150, 160, 165)
    end
    Render.Image(img, Vec2(x + inset, y + inset), Vec2(sz - inset * 2, sz - inset * 2),
      tint, 3 * s, nil, nil, nil, lit and 0 or 0.85)
  elseif C.bold then
    local fsz = 10 * s
    local ts = Render.TextSize(C.bold, fsz, chip.tag)
    local col = (chip.ready or chip.active) and chip.accent or C.DIM
    C.draw_text(C.bold, fsz, chip.tag, x + (sz - ts.x) * 0.5, y + (sz - ts.y) * 0.5, col)
  end

  if not chip.ready and not chip.active and chip.cd > 0 and C.bold then
    local txt = chip.cd >= 10 and tostring(ceil(chip.cd)) or U.fmt("%.0f", ceil(chip.cd))
    local fsz = 11 * s
    local ts = Render.TextSize(C.bold, fsz, txt)
    Render.FilledRect(Vec2(x, y), Vec2(x + sz, y + sz), Color(10, 10, 14, 150), 5 * s)
    C.draw_text(C.bold, fsz, txt, x + (sz - ts.x) * 0.5, y + (sz - ts.y) * 0.5, C.TEXT)
  elseif chip.ready then
    -- crisp ready indicator bar along the bottom edge
    Render.FilledRect(Vec2(x + 4 * s, y + sz - 2.5 * s), Vec2(x + sz - 4 * s, y + sz - 0.5 * s),
      C.rgba(chip.accent, 220), 1 * s)
  end
end

-- draws a compact horizontal pill for either the active dodge plan or a fading feedback toast
local function draw_banner(text, detail, col, image, alpha, cx_anchor, bottom_y, s)
  local fsz = 12 * s
  local pad_x, pad_y, gap = 10 * s, 5 * s, 6 * s
  local icon_sz = image and C.load_image(image) and (15 * s) or 0
  local full = detail and (text .. "  ·  " .. detail) or text
  local ts = Render.TextSize(C.bold, fsz, full)
  local h = max(22 * s, ts.y + pad_y * 2)
  local w = pad_x * 2 + (icon_sz > 0 and (icon_sz + gap) or 0) + ts.x + 6 * s
  local x = cx_anchor - w * 0.5
  local y = bottom_y - h
  local a = 255 * alpha

  Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), C.rgba(C.BG, 225 * alpha), 6 * s)
  Render.Rect(Vec2(x, y), Vec2(x + w, y + h), C.rgba(col, 130 * alpha), 6 * s)
  Render.FilledRect(Vec2(x + 2 * s, y + 4 * s), Vec2(x + 5 * s, y + h - 4 * s), C.rgba(col, a), 1.5 * s)

  local cx = x + pad_x + 4 * s
  if icon_sz > 0 then
    local img = C.load_image(image)
    Render.Image(img, Vec2(cx, y + (h - icon_sz) * 0.5), Vec2(icon_sz, icon_sz),
      Color(255, 255, 255, math.floor(a)), 3 * s)
    cx = cx + icon_sz + gap
  end

  C.draw_text(C.bold, fsz, full, cx, y + (h - ts.y) * 0.5, detail and C.TEXT or col, a)
  return y - 4 * s
end

-- draws the main status pill centered at (cx_anchor, y)
local function draw_pill(st, cx_anchor, y, s)
  local pad_x, pad_y, gap = 10 * s, 6 * s, 6 * s
  local chip_sz = 22 * s
  local fsz = 12 * s

  local dot_col = st.parry_up and C.PARRY
    or st.active and st.active.col
    or st.aggro and C.HIGH
    or st.danger_only and C.WARN
    or C.GOOD

  local title = "EVADE"
  local title_sz = Render.TextSize(C.bold, fsz, title)

  local badges = {}
  if st.aggro then badges[#badges + 1] = { "AGGRO", C.HIGH } end
  if st.danger_only then badges[#badges + 1] = { "DANGER", C.WARN } end

  local w = pad_x * 2 + 8 * s + gap + title_sz.x
  for _, b in ipairs(badges) do
    local bs = Render.TextSize(C.bold, 10 * s, b[1])
    b[3] = bs.x + 10 * s
    w = w + gap + b[3]
  end

  if #st.chips > 0 then
    w = w + gap + 1 + gap + #st.chips * chip_sz + (#st.chips - 1) * (4 * s)
  end

  local h = max(chip_sz + pad_y * 2, title_sz.y + pad_y * 2)
  local x = cx_anchor - w * 0.5

  Render.FilledRect(Vec2(x, y), Vec2(x + w, y + h), C.BG, 8 * s)
  Render.Rect(Vec2(x, y), Vec2(x + w, y + h), C.BORDER, 8 * s)

  local cx = x + pad_x
  Render.FilledCircle(Vec2(cx + 4 * s, y + h * 0.5), 4 * s, dot_col, 0, 1, 16)
  cx = cx + 8 * s + gap
  C.draw_text(C.bold, fsz, title, cx, y + (h - title_sz.y) * 0.5, C.TEXT)
  cx = cx + title_sz.x

  for _, b in ipairs(badges) do
    cx = cx + gap
    local bh = 16 * s
    local by = y + (h - bh) * 0.5
    Render.FilledRect(Vec2(cx, by), Vec2(cx + b[3], by + bh), C.rgba(b[2], 45), 4 * s)
    Render.Rect(Vec2(cx, by), Vec2(cx + b[3], by + bh), C.rgba(b[2], 180), 4 * s)
    local bs = Render.TextSize(C.bold, 10 * s, b[1])
    C.draw_text(C.bold, 10 * s, b[1], cx + (b[3] - bs.x) * 0.5, by + (bh - bs.y) * 0.5, b[2])
    cx = cx + b[3]
  end

  if #st.chips > 0 then
    cx = cx + gap
    Render.Line(Vec2(cx, y + 7 * s), Vec2(cx, y + h - 7 * s), C.BORDER, 1)
    cx = cx + 1 + gap
    local cy = y + (h - chip_sz) * 0.5
    for i, chip in ipairs(st.chips) do
      draw_chip(chip, cx, cy, chip_sz, s)
      cx = cx + chip_sz + (i < #st.chips and 4 * s or 0)
    end
  end
end

-- renders the bottom-center status pill and live feedback banners once per draw pass
local function draw()
  if not (state and C.bold and C.in_game_ui()) then return end
  local sw, sh = C.screen_size()
  if not sw then return end

  local s = C.scale()
  local cx_anchor, ay = sw * 0.5, sh * 0.80 - 45 * s
  draw_pill(state, cx_anchor, ay, s)

  local banners = {}
  local act = state.active
  if act then
    banners[#banners + 1] = {
      label = act.text,
      col = act.col,
      image = act.image,
      alpha = 1,
    }
  end
  for _, t in ipairs(state.toasts) do
    local same = act and (t.label == act.text
      or (act.mode == "dash" and t.kind == "dash")
      or (act.mode == "counterspell" and t.kind == "counterspell"))
    if not same then
      banners[#banners + 1] = t
    end
  end

  local stack_y = ay - 6 * s
  for _, b in ipairs(banners) do
    stack_y = draw_banner(b.label, b.detail, b.col, b.image, b.alpha, cx_anchor, stack_y, s)
  end
end

return {
  update = update,
  draw = draw,
  clear = clear,
}
