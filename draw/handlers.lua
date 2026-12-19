-- World-space drawing and danger-area building for detected spells: update() runs in on_frame,
-- filters S.groups, emits S.zones for Evade immediately, and queues draw work that render()
-- flushes in on_draw, so a drawing hidden by the Draw switches is still dodged on the same frame.
--
-- draw/
--   handlers.lua  this file: what spelldrawer.lua calls
--   line.lua      "line": a shot's or dash's lane as a box, and an aura dash's lane on the floor
--   arc.lua       "arc": a lob's or leap's path, landing, and shockwave
--   aura.lua      "aura": the ring on a hero
--   cone.lua      "cone": the fan in front of a hero
--   wall.lua      "wall": Grasping Hands' walls
--   target.lua    "target": the line from the caster to you and the ring on you
--   dodge.lua     Evade Path: the dodge's plan, drawn
--   shapes.lua    drawing tools: points on screen, lines, rings, fans, text
--   common.lua    draw queue, Draw switches, landing marker, and danger areas for Evade

local U = require("utils.all")
local menu = require("menu.controls")
local C = require("draw.common")
local D = require("draw.shapes")
local arc = require("draw.arc")

local CFG, S, try, valid, handle, fmt = U.CFG, U.state, U.try, U.valid, U.handle, U.fmt
local ui, debugging = menu.ui, menu.debugging
local WHITE = D.WHITE

local draw_arc, draw_wave = arc.draw_arc, arc.draw_wave
local draw_dodge = require("draw.dodge").draw_dodge
local DRAWERS = { -- each `motion` and its drawer; any other is drawn as an "arc"
  line = require("draw.line").draw_line,
  aura = require("draw.aura").draw_aura,
  cone = require("draw.cone").draw_cone,
  wall = require("draw.wall").draw_wall,
  target = require("draw.target").draw_target,
}

-- A thrown projectile (not a hero) that has gone: it has landed and gone off.
local function projectile_gone(rec)
  if rec.mod then return false end
  if rec.landing_ent then return not valid(rec.landing_ent) end
  local idx = rec.landing_ev or rec.warning_ev
  if not idx then return false end
  local ev = S.events[idx]
  return not ev or ev.dead ~= nil or ev.spell ~= rec.spell
end

-- Whether Visible Only or Dodge Arc hides the cast. Once in sight/view, it stays shown.
local function filtered(rec, owner, spell, worn, fog, fov)
  if worn then return false end

  local v = C.view(rec)
  local seen_by = spell.carried and valid(rec.caster) and rec.caster or owner
  if fog then
    v.in_sight = v.in_sight or U.in_sight(seen_by, debugging())
    if not v.in_sight then return true end
  elseif debugging() then
    U.in_sight(owner, true) -- off, the three are still logged, to see what they say
  end

  if fov and fov < 360 then
    v.in_view = v.in_view or U.in_view(seen_by, fov)
    if not v.in_view then return true end
  end

  return false
end

-- where a group is: its entity, its warning, its first control point, or its landing
local function group_origin(rec)
  local e = rec.ent or rec.caster
  local o = valid(e) and try(e, "get_origin") or rec.warning
  if not o then
    local first = rec.particles and rec.particles[1]
    local cp = first and first.control_points and first.control_points[1]
    o = cp and cp.origin
  end

  return o or rec.land
end

-- squared distance from `me` to segment a-b
local function seg_dist2(me, a, b)
  local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
  local dx, dy, dz = me.x - a.x, me.y - a.y, me.z - a.z
  local t = math.max(0, math.min(1, (dx * ex + dy * ey + dz * ez) / math.max(1, ex * ex + ey * ey + ez * ez)))
  local rx, ry, rz = dx - ex * t, dy - ey * t, dz - ez * t
  return rx * rx + ry * ry + rz * rz
end

local function pt_dist2(me, p)
  local dx, dy, dz = me.x - p.x, me.y - p.y, me.z - p.z
  return dx * dx + dy * dy + dz * dz
end

-- Whether all of a group is beyond Max Distance (`md2`, squared units) of you at `me`.
local function too_far(rec, o, me, md2)
  if pt_dist2(me, o) <= md2 then return false end
  if rec.land and pt_dist2(me, rec.land) <= md2 then return false end
  if rec.warning and pt_dist2(me, rec.warning) <= md2 then return false end
  if rec.aim_spot and pt_dist2(me, rec.aim_spot) <= md2 then return false end
  if rec.path then
    for i = 2, #rec.path do
      if seg_dist2(me, rec.path[i - 1], rec.path[i]) <= md2 then return false end
    end
  end

  return true
end

-- Draw Points: a cross at each particle control point, the first three particles named when Labels is on
local function draw_points(rec, show_label)
  local size = (ui.sp_size:Get() or CFG.DEFAULTS.sp_size) + 2
  local col = D.rgba(WHITE, 210)
  local count, labels = 0, 0
  for _, p in ipairs(rec.particles or {}) do
    local named = false
    for _, cp in ipairs(p.control_points or {}) do
      if count >= CFG.MAX_CP then return end
      count = count + 1
      D.world_cross(cp.origin, size, col, 1)
      if show_label and labels < 3 and not named then
        named = true
        labels = labels + 1
        D.world_label(cp.origin, U.short_name(p.name), WHITE, 6, -6, true)
      end
    end
  end
end

-- Processes one group in on_frame: emits danger areas into S.zones and queues drawing for on_draw.
local function update_entity(rec, lp, lp_h, me_o, md2, fog, fov, show_pin, show_label, show_pts, wall_seen)
  local owner, spell = rec.owner, rec.spell
  if not valid(owner) or not spell then return end

  if spell.motion == "arc" and projectile_gone(rec) then
    if rec.view and rec.view.wave then draw_wave(rec, owner, spell) end
    return
  end

  -- enemy spells only, Debug Mode too: allies are detected so they aren't pinned on enemies, never drawn
  local oh = handle(owner)
  if oh == lp_h or HERO_LIB.is_same_team(lp, owner) == true then return end

  local worn = spell.mark_modifier and (rec.at_me or C.on_me(spell.mark_modifier))
  if filtered(rec, owner, spell, worn, fog, fov) then return end

  local bullets = spell.bullet_owners
    and (spell.bullet_owners[oh] or next(spell.bullet_owners) and rec.caster)
  if bullets and not rec.shot and not rec.mod then return end

  local o = group_origin(rec)
  if not o then return end
  if me_o and not worn and too_far(rec, o, me_o, md2) then return end

  U.report("zones", pcall(DRAWERS[spell.motion] or draw_arc, rec, owner, spell, wall_seen))

  if show_pin or show_label or show_pts then
    local label = show_label and fmt("%s %.1fs", spell.name, S.now - rec.first) or nil
    C.queue(spell, function()
      if show_pin then D.world_pin(o, WHITE) end
      if label then D.world_label(o, label, WHITE, 8, -10) end
      if show_pts then draw_points(rec, show_label) end
    end)
  end
end

local function clear()
  S.zones = {}
  C.clear_queue()
end

-- Once a frame (on_frame, before evade.update): rebuilds S.zones and queues drawing for on_draw.
local function update(lp)
  clear()
  if not valid(lp) then return end

  local lp_h = handle(lp)
  local md = ui.sp_dist:Get() or 0
  local md2 = (md * CFG.UNITS_PER_M) ^ 2
  local me_o = md > 0 and try(lp, "get_origin") or nil
  local fog = ui.sp_fog and ui.sp_fog:Get() == true
  local fov = ui.sp_fov and ui.sp_fov:Get()
  local show_pin, show_label, show_pts = ui.sp_boxes:Get(), ui.sp_labels:Get(), ui.sp_points:Get()
  local wall_seen = {}
  for _, rec in pairs(S.groups) do
    U.report("zones", pcall(update_entity, rec, lp, lp_h, me_o, md2, fog, fov, show_pin, show_label,
      show_pts, wall_seen))
  end
end

-- Once a draw pass (on_draw): flushes queued spell drawings and the optional Evade Path overlay.
local function render()
  C.render_queue()
  if S.dodge and ui.sp_dodge_debug:Get() then
    U.report("draw", pcall(draw_dodge, S.dodge))
  end
end

return {
  update = update,
  clear = clear,
  render = render,
}
