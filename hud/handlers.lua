-- Incoming Threat & Status HUD: off-screen directional threat indicators and a compact status pill
-- with readiness and action feedback.
--
-- hud/
--   handlers.lua  this file: what spelldrawer.lua calls
--   common.lua    shared palette, fonts, scaling, image cache, and reason formatting
--   threats.lua   off-screen directional threat indicators (spells and melees)
--   status.lua    compact status pill (holds, readiness chips) and fading action feedback

local U = require("utils.all")
local threats = require("hud.threats")
local status = require("hud.status")

local S = U.state

-- Once a frame (on_frame, after evade.update): snapshots threats and status overlays.
local function update()
  local me_o = S.me and U.try(S.me, "get_origin")
  threats.update(me_o)
  status.update()
end

-- Once a draw pass (on_draw): draws the HUD overlays.
local function draw()
  threats.draw()
  status.draw()
end

local function clear()
  threats.clear()
  status.clear()
end

return {
  update = update,
  draw = draw,
  clear = clear,
}
