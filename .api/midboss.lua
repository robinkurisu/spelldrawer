---@meta
-- Generated file. Do not edit.

midboss = {}

---Values accepted by midboss.set_panel_mode.
---@enum midboss.panel_mode
midboss.panel_mode = {
    game_default = 0,
    show = 1,
    hide = 2,
}

---Overrides the visibility of the mid boss entry in the game's own objective health panel.
---Note: game_default leaves the panel's own visibility logic alone. show and hide are re-evaluated every frame the panel is drawn, so the mode has to be set again each frame to stay in effect.
---@param mode midboss.panel_mode Mode to apply. Any other value is ignored and the current mode is left unchanged.
function midboss.set_panel_mode(mode) end
