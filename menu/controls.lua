-- The menu. build() creates the controls, card by card in the order they show; ui holds them by id
-- (ui.sp_enable, ...) for every other module to read. Renaming a control loses its saved setting.

local U = require("utils.all")

local CFG = U.CFG
local ui = {}
local on_reset -- set below: refreshes mode controls and tooltips after a reset

-- registers control `w` under `ui[k]`, sets its optional icon/image and tooltip, and returns it
local function add(k, w, tip, icon, how)
  ui[k] = w
  if icon then pcall(w[how or "Icon"], w, icon) end
  if tip then w:ToolTip(tip) end
  return w
end

-- a button that sets `keys` back to their defaults, and each of `uses` ({ combo, default }) back
-- to its own
local function reset_button(grp, label, keys, what, tip, uses)
  local button = grp:Button(label, function()
    for _, k in ipairs(keys) do
      pcall(ui[k].Set, ui[k], CFG.DEFAULTS[k])
    end

    for _, u in ipairs(uses or {}) do
      pcall(u.combo.Set, u.combo, u.default)
    end

    if on_reset then on_reset() end
    U.log("[RESET] %s back to the defaults", what)
  end)

  button:ToolTip(tip)
end

-- one pictured list of `spells` (each with a name and image): click an icon to toggle it; each
-- icon names its spell unless `tips` says more, and starts ticked unless `on(s)` says no. `how`
-- ("Icon" or "Image") sets its `picture`. When `key` is set, stores the row in each spell's s[key].
-- Returns the row and the names it starts ticked.
local function spell_row(grp, name, spells, tips, how, picture, key, on)
  local icons, ticked = {}, {}
  tips = tips or {}
  for i, s in ipairs(spells) do
    icons[i] = { s.name, s.image, not on or on(s) }
    tips[s.name] = tips[s.name] or s.name
    if icons[i][3] then ticked[#ticked + 1] = s.name end
  end

  local select = grp:MultiSelect(name, icons, true)
  if how then pcall(select[how], select, picture) end
  pcall(select.UpdateToolTips, select, tips)
  if key then
    for _, s in ipairs(spells) do s[key] = select end
  end

  return select, ticked
end

-- General, the Evade tab's first card: Enable and the Evade switch on top
local function general_card(grp)
  add("sp_enable", grp:Switch("Enable", CFG.DEFAULTS.sp_enable, "\u{f011}"),
    "Master switch for Evade. If off, no spell is dodged or drawn.")

  -- a new name, not "Parry Heavy Melee": that one saved a switch's true or false (2026-11-15)
  add("sp_melee", grp:MultiCombo("Auto Parry", CFG.DEFAULTS.sp_melee, CFG.DEFAULTS.sp_melee),
    "Parries an enemy's melee, for those ticked.\n"
    .. "Heroes: a heavy melee, timed from his wind-up and lunge.\n"
    .. "Guardians: its swing or slam, timed from its wind-up.\n"
    .. "Adjust Hit Buffer (Tuning) before the hit.", "\u{f255}") -- hand-rock (fist)

  -- pictured items, clicked on and off as in the Spells lists. A new name, not "Dispel Magic": that
  -- one saved a switch's true or false (2026-11-15)
  local dispel_tips = {}
  local also = ": removes debuffs from you, or from an ally in your Dodge Arc.\n"
    .. "You come first. Warning: uses silent aim on allies."
  for _, it in ipairs(U.DISPEL_ITEMS) do
    dispel_tips[it.name] = it.name .. (it.self and also or ": removes debuffs from you.")
  end

  local dispel_w, dispel_defaults = spell_row(grp, "Debuff Removal", U.DISPEL_ITEMS, dispel_tips,
    "Icon", "\u{f0c4}") -- scissors
  add("sp_dispel", dispel_w, "Items used by themselves to remove debuffs. "
    .. "Click one to turn it on or off.\n"
    .. "Used at once on a silence, root or disarm.\n"
    .. "Lesser debuffs: only when several are on you (fewer at low health).")

  add("sp_aggro", grp:Bind("Aggressive Dodge", Enum.ButtonCode.KEY_NONE, "\u{f6de}"), -- raised fist
    "Hold to dodge toward the nearest enemy hero.\n"
    .. "Ignores turrets, the room kept from enemy heroes and the Evade Weights.\n"
    .. "Recommended to pair with your combo key.")
  add("sp_danger_only", grp:Bind("Dodge Only Dangerous", Enum.ButtonCode.KEY_NONE, "\u{f54c}"), -- skull
    "Hold to dodge only the most dangerous spells.\n"
    .. "Every other spell is left alone while the key is down.\n"
    .. "Use in late game when minor spells dont matter.\n"
    .. "Recommended to pair with your combo key.")

  -- the panel menu/panel.lua draws beside the menu
  add("sp_changelog", grp:Switch("Changelog", false, "\u{f15c}"), -- file lines
    "Opens the changelog beside the menu. Scroll it with the mouse wheel.\n"
    .. "It closes with the menu.")

  reset_button(grp, "Reset General", { "sp_enable", "sp_melee" }, "general settings",
    "Reset all general settings.", { { combo = dispel_w, default = dispel_defaults } })
end

-- Input Control, beside General: what Evade does with your own keys. Block Entering, your walking
-- keys; the rest, your spells during a dodge (evade's own_spells). Dropdowns, not lists: Everything
-- takes in Dangerous. Not named "Cast Control": under that name these two saved a list's ticks
-- (2026-11-21)
local function input_card(tab)
  local grp = tab:Create("Input Control", Enum.GroupSide.Right)
  add("sp_guard", grp:MultiCombo("Block Entering", CFG.GUARD_SHAPES, CFG.DEFAULTS.sp_guard),
    "Too boxed in by a big trap? Untick its shape.\n"
    .. "Ticked shapes: your keys stop at their edge.\n"
    .. "Unticked: you walk in freely, but anything that lands on you is still dodged.", "\u{f3ed}")

  local cast_items = { "None", "Dangerous", "Everything" }
  add("sp_block", grp:Combo("Block Presses", cast_items, CFG.DEFAULTS.sp_block),
    "Ignores spell keys you press while Evade is dodging, "
    .. "and holds back a script's casts until it is done.\n"
    .. "Dangerous: only while dodging a dangerous spell.", "\u{f05e}") -- ban
  add("sp_release", grp:Combo("Release Spells", cast_items, CFG.DEFAULTS.sp_release),
    "Lets Evade release the spell you are casting or holding, to dodge. The cast ends.\n"
    .. "A channel is never broken.\n"
    .. "None: your cast finishes. Evade only walks during it: no parry, dash or escape spell.\n"
    .. "Dangerous: releases only for a dangerous spell.", "\u{f256}") -- open hand

  add("sp_melee_cast", grp:Switch("Release Spells for Melee", CFG.DEFAULTS.sp_melee_cast, "\u{f255}"),
    "Lets Auto Parry release the spell you are casting, to parry a melee. The cast ends.\n"
    .. "A channel is never broken.\n"
    .. "Off: your cast finishes and the melee lands.")

  reset_button(grp, "Reset Input Control", { "sp_guard", "sp_block", "sp_release", "sp_melee_cast" },
    "input control", "Reset the input control settings.")
end

-- Filters, under General: which spells count at all, for drawing and dodging alike
local function filters_card(tab)
  local grp = tab:Create("Filters")
  add("sp_fog", grp:Switch("Visible Only", CFG.DEFAULTS.sp_fog, "\u{f070}"), -- eye slash
    "Ignore spells from enemies you can't see: behind a wall, or hidden in fog.\n"
    .. "On: a spell is drawn and dodged only once its caster has been in sight.\n"
    .. "Off: every spell is drawn and dodged, seen or not.")

  add("sp_fov", grp:Slider("Dodge Arc", 90, 360, CFG.DEFAULTS.sp_fov, "%d deg"),
    "Only spells cast from within this angle of where your camera faces are\n"
    .. "drawn and dodged, and heavy melees parried.\n"
    .. "Lower: ignores casters to your sides too.\n"
    .. "Higher: also answers casters behind you.\n"
    .. "A spell cast in view stays answered if you turn away.", "\u{f14e}") -- compass

  add("sp_dist", grp:Slider("Max Distance", 0, 200, CFG.DEFAULTS.sp_dist, "%d m"),
    "Spells further from you than this are not drawn or dodged. 0 = no limit.", "\u{f547}") -- ruler

  add("sp_collide", grp:Switch("Unit Collision (Beta)", CFG.DEFAULTS.sp_collide, "\u{f0c0}"), -- users
    "Shots that stop on the first unit they touch (Bebop's hook, Doorman's cart)\n"
    .. "end at a hero, trooper or creep standing between you and the caster.\n"
    .. "On: no dodge when someone else will take the hit. Units move, so it can be wrong.\n"
    .. "Off: every shot is drawn and dodged all the way to you.")

  reset_button(grp, "Reset Filters", { "sp_fog", "sp_fov", "sp_dist", "sp_collide" }, "filters",
    "Reset all filter settings.")
end

-- The rows the Editing dropdown shows: each row of the Spells card's lists, with its list
local list_rows = {} -- { w = widget, list = index in LISTS, defaults = a row's ticked names }

-- the Spells card's rows: those of the list Editing picks. Rows, not cards: a card hidden once the
-- menu was up stayed in view in game (2026-11-30)
local function refresh()
  local at = tonumber(U.try(ui.sp_list, "Get")) or 0
  for _, r in ipairs(list_rows) do pcall(r.w.Visible, r.w, r.list == at + 1) end
end

-- The Spells card's lists of enemy spells, shown one at a time by the Editing dropdown. `key`:
-- where each spell keeps its row (draw/common reads all five into each area);
-- `on`, its tick before you change it. One card holds them all, so the
-- rows of all but Dodge's carry the list in their names (shown without it): two rows of one name
-- in a card would share a saved setting. Dodge's keep theirs, as their ticks are saved under them
local LISTS = {
  -- a spell cast at you (`target`) is never walked or dashed out of: unticked, not to mislead;
  -- nor are those with `dodge_off`; Items' starts unticked for those with `items_off`
  { label = "Dodge", key = "ui_dodge", suffix = "",
    on = function(s) return s.motion ~= "target" and not s.dodge_off end },
  { label = "Items", key = "ui_items", suffix = " (Items)",
    on = function(s) return not s.items_off end },
  { label = "Escapes", key = "ui_escape", suffix = " (Escapes)" },
  { label = "Dangerous", key = "ui_danger", suffix = " (Dangerous)",
    on = function(s) return (s.danger or 1) >= 4 end }, -- evade/zones' DANGEROUS
  { label = "Extreme", key = "ui_deadly", suffix = " (Extreme)",
    on = function(s) return (s.danger or 1) >= 5 end }, -- evade/zones' DEADLY
}

-- A reset button under list LISTS[i]'s rows, shown with them: it sets each row of that list back to
-- the ticks it starts with. Named for its list ("Reset Extreme Spells"), so the five buttons don't
-- share a name
local function reset_spells(grp, i)
  local list = LISTS[i]
  local button = grp:Button("Reset " .. list.label .. " Spells", function()
    for _, r in ipairs(list_rows) do
      if r.list == i and r.defaults then pcall(r.w.Set, r.w, r.defaults) end
    end

    U.log("[RESET] the %s list back to the defaults", list.label)
  end)

  button:ToolTip("Set every spell in the " .. list.label .. " list back to its default.")
  list_rows[#list_rows + 1] = { w = button, list = i }
end

-- All five Spells lists: one open row per hero, named and pictured, its ability icons in view. On
-- top, the enemy items Evade answers (`item` entries), whoever bought them.
local function spells_cards(grp, spells)
  local heroes, order, items = {}, {}, {}
  for _, s in ipairs(spells) do
    local h = heroes[s.hero]
    if not h and not s.item then
      h = { image = "", spells = {} }
      heroes[s.hero], order[#order + 1] = h, s.hero
    end

    if h and h.image == "" and s.hero_image then -- on one of his entries, whichever
      h.image = s.hero_image
    end

    local row = s.item and items or h.spells -- an item goes in the Items list, not under a hero
    row[#row + 1] = s
  end

  table.sort(order)
  for i, list in ipairs(LISTS) do
    local function add_row(name, row, how, picture)
      local w, ticked = spell_row(grp, name .. list.suffix, row, nil, how, picture, list.key, list.on)
      if list.suffix ~= "" then pcall(w.ForceLocalization, w, name) end
      list_rows[#list_rows + 1] = { w = w, list = i, defaults = ticked }
    end

    add_row("Items", items, "Icon", "\u{f290}") -- shopping bag
    for _, name in ipairs(order) do
      local h = heroes[name]
      add_row(name, h.spells, h.image ~= "" and "Image", h.image)
    end

    reset_spells(grp, i)
  end
end

-- the Editing dropdown, on top of the Spells card: which list its hero icons are
local function editing(grp)
  local labels = {}
  for i, list in ipairs(LISTS) do labels[i] = list.label end
  add("sp_list", grp:Combo("Editing", labels, CFG.DEFAULTS.sp_list),
    "The list the icons below tick: click one to tick or untick it.\n"
    .. "Dodge: walked out of. Items, Escapes: used on. Dangerous, Extreme: how bad it counts.",
    "\u{f0ca}") -- list
end

-- a control's numeric reading, or its default when it doesn't read
local function ctl_num(key)
  return tonumber(U.try(ui[key], "Get")) or CFG.DEFAULTS[key]
end

-- an escape spell or item's tooltip: when it is cast, and a warning on those aimed silently (all
-- but the ones that block where you stand)
local function escape_tip(e)
  local mode_key = e.item and "sp_item_mode" or "sp_escape_mode"
  local when = ctl_num(mode_key) == 1
    and "cast once a hit is within Activation Time, even if a walk or dash would make it"
    or "cast when no walk or dash gets out in time"
  return e.name .. ": " .. when
    .. (e.cc and "\nOnly used on crowd control: stuns, sleeps, roots, silences, disarms, grabs and pulls." or "")
    .. (e.block and "" or "\nWarning: uses silent aim.")
end

-- tooltips and mode sliders that depend on the mode settings, refreshed when they change
local tip_rows, mode_rows = {}, {}
local function refresh_tips()
  for _, r in ipairs(tip_rows) do pcall(r.w.ToolTip, r.w, r.tip()) end
end

local function refresh_modes()
  for _, r in ipairs(mode_rows) do
    pcall(ui[r.time].Visible, ui[r.time], ctl_num(r.mode) == 1)
  end
  refresh_tips()
end
on_reset = refresh_modes

local function escape_tip_for(s)
  return function() return escape_tip(s) end
end

-- Counterspell's tooltip: Item Mode picks when it is chosen, Hit Buffer times the parry
local function counterspell_tip()
  return "Counterspell: parried just before a spell hits.\n"
    .. (ctl_num("sp_item_mode") == 1
      and "Used once a hit is within Activation Time, even if a walk or dash would make it.\n"
      or "Used when no walk or dash gets out in time.\n")
    .. "Timed to the hit by Hit Buffer."
end

-- Use On, one per escape and Counterspell: off (Off, evade/common's use_off) or the danger it is
-- kept for (use_floor). Dangerous by default, Extreme for one kept for danger 5 (Shadow
-- Transformation), Everything for those in EVERYTHING.
local USE_ON = { "Off", "Everything", "Dangerous", "Extreme" }
local EVERYTHING = { -- on Everything by default (Unstoppable still only answers crowd control)
  ["Warp Stone"] = true,
  ["Unstoppable"] = true,
}

-- the dropdown is added to `uses`, for its card's reset button
local function use_on(grp, s, tip, uses)
  local default = EVERYTHING[s.name] and 1 or s.danger == 5 and 3 or 2
  local combo = grp:Combo(s.name, USE_ON, default)
  pcall(combo.Image, combo, s.image)
  if type(tip) == "function" then
    tip_rows[#tip_rows + 1] = { w = combo, tip = tip }
    tip = tip()
  end
  combo:ToolTip(tip)
  s.use_ui = combo
  uses[#uses + 1] = { combo = combo, default = default }
end

-- a card's mode dropdown and its Activation Time slider (shown only under Activation Time)
local function mode_controls(grp, mode_key, time_key, label, tip, time_tip)
  add(mode_key, grp:Combo(label, { "Undodgeable", "Activation Time" }, CFG.DEFAULTS[mode_key]),
    tip, "\u{f1de}") -- sliders
  add(time_key, grp:Slider("Activation Time", 0.1, 1.0, CFG.DEFAULTS[time_key], "%.2f s"),
    time_tip, "\u{f2f2}") -- stopwatch

  mode_rows[#mode_rows + 1] = { mode = mode_key, time = time_key }
  pcall(ui[mode_key].SetCallback, ui[mode_key], refresh_modes, true)
end

-- the Dodge card, over Items: the spells walked and dashed out of, as a Use On dropdown (evade/plan's
-- moves). Game art, not Font Awesome: the game's own movement glyphs (SVG)
local function dodge_card(tab)
  local grp = tab:Create("Dodge", Enum.GroupSide.Right)
  add("sp_walk", grp:Combo("Walking", USE_ON, CFG.DEFAULTS.sp_walk),
    "The spells Evade walks you out of.\n"
    .. "Off: never walks. Dangerous, Extreme: only those spells.",
    "panorama/images/hud/icons/icon_speed.vsvg_c", "Image")
  add("sp_dash", grp:Combo("Dashing", USE_ON, CFG.DEFAULTS.sp_dash),
    "The spells Evade dashes you out of.\n"
    .. "Off: never dashes. Dangerous, Extreme: only those spells.",
    "panorama/images/icons/properties/move_stamina.vsvg_c", "Image")

  reset_button(grp, "Reset Dodge", { "sp_walk", "sp_dash" }, "dodge",
    "Set Walking and Dashing back to Everything.")
end

-- the Items card, then the Escapes card, beside the hero lists (U.EVADE_SPELLS): one Use On
-- dropdown each, Off to turn it off. Items: the items you escape with, then Counterspell. Escapes:
-- each hero's escape spell, by hero. Named after the Editing lists (2026-12-01)
local function escape_card(tab)
  dodge_card(tab) -- made first: cards stack in the order they are made
  local grp_items = tab:Create("Items", Enum.GroupSide.Right)
  local grp = tab:Create("Escapes", Enum.GroupSide.Right)
  mode_controls(grp_items, "sp_item_mode", "sp_item_time", "Item Mode",
    "When Evade uses an escape item instead of a walk or dash.\n"
    .. "Undodgeable: only when no walk or dash gets out in time.\n"
    .. "Activation Time: also once a hit is close, even if a walk or dash would make it.\n"
    .. "Not the same as Hit Buffer: this decides if an item is used,\n"
    .. "Hit Buffer decides how early it is pressed.",
    "A spell that hits you within this time gets an escape item first,\n"
    .. "even if a walk or dash would make it.\n"
    .. "Higher: items used more often. Lower: kept for the closest calls.\n"
    .. "Items that block where you stand are still pressed at Hit Buffer.")

  -- at the top of the Escapes card: when the escape spells are cast. Not "Escape Spells", its
  -- name in Tuning until 2026-12-01
  mode_controls(grp, "sp_escape_mode", "sp_escape_time", "Escape Mode",
    "When Evade picks an escape spell instead of a walk or dash.\n"
    .. "Undodgeable: only when no walk or dash gets out in time.\n"
    .. "Activation Time: also once a hit is close, even if a walk or dash would make it.\n"
    .. "Not the same as Hit Buffer: this decides if an escape is used,\n"
    .. "Hit Buffer decides how early it is pressed.",
    "A spell that hits you within this time gets an escape spell first,\n"
    .. "even if a walk or dash would make it.\n"
    .. "Higher: escapes used more often. Lower: kept for the closest calls.\n"
    .. "Escapes that block where you stand are still pressed at Hit Buffer.")

  local item_uses, escape_uses, by_hero = {}, {}, {}
  local last -- Ethereal Shift, shown under Counterspell (only the card's order: not the order tried)
  for _, s in ipairs(U.EVADE_SPELLS) do
    if s.name == "Ethereal Shift" then
      last = s
    elseif s.item then
      use_on(grp_items, s, escape_tip_for(s), item_uses)
    else
      by_hero[#by_hero + 1] = s
    end
  end

  use_on(grp_items, U.COUNTERSPELL, counterspell_tip, item_uses)
  if last then use_on(grp_items, last, escape_tip_for(last), item_uses) end

  reset_button(grp_items, "Reset Items", { "sp_item_mode", "sp_item_time" }, "items",
    "Set Item Mode, Activation Time and every item back to their defaults.", item_uses)

  -- heroes by name, as on the left; those on Extreme by default (danger 5) at the bottom
  table.sort(by_hero, function(x, y)
    if (x.danger == 5) ~= (y.danger == 5) then return y.danger == 5 end
    return x.hero < y.hero
  end)
  for _, s in ipairs(by_hero) do use_on(grp, s, escape_tip_for(s), escape_uses) end
  refresh_tips()

  reset_button(grp, "Reset Escapes", { "sp_escape_mode", "sp_escape_time" }, "escapes",
    "Set Escape Mode, Activation Time and every escape spell back to their defaults.", escape_uses)
end

-- Evade Weights, under Input Control: what a dodge weighs when several ways out of a spell are
-- about as short (evade's spot_score)
local function weights_card(tab)
  local grp = tab:Create("Evade Weights", Enum.GroupSide.Right)
  add("sp_turrets", grp:MultiCombo("Avoid Turrets", CFG.DEFAULTS.sp_turrets, CFG.DEFAULTS.sp_turrets),
    "Enemy turrets a dodge keeps away from.\n"
    .. "Evade goes round them when there is a way; if every way out of a spell\n"
    .. "ends near one, it goes to the least bad spot.", "\u{f447}") -- chess rook

  add("sp_momentum", grp:Slider("Momentum", 0.0, 1.0, CFG.DEFAULTS.sp_momentum, "%.2f"),
    "How much a dodge favours ending the way you were already running.\n"
    .. "Higher: beats the other weights more often. 0 = off.", "\u{f70c}") -- running person

  add("sp_retreat", grp:Slider("Retreat", 0.0, 1.0, CFG.DEFAULTS.sp_retreat, "%.2f"),
    "How much a dodge favours ending back toward your base: your nearest\n"
    .. "guardian or walker behind you, else your Patron.\n"
    .. "Counts more at low health and when enemy heroes outnumber your side nearby.\n"
    .. "Higher: beats the other weights more often. 0 = off.", "\u{f3e5}") -- reply arrow

  add("sp_team", grp:Slider("Team", 0.0, 1.0, CFG.DEFAULTS.sp_team, "%.2f"),
    "How much a dodge favours ending near an ally hero or your walker.\n"
    .. "Never closer than 5 m to an ally hero, so one spell doesn't hit you both.\n"
    .. "Higher: beats the other weights more often. 0 = off.", "\u{f0c0}") -- users

  add("sp_cover", grp:Slider("Cover", 0.0, 1.0, CFG.DEFAULTS.sp_cover, "%.2f"),
    "How much a dodge favours ending where enemy heroes can't see you.\n"
    .. "Each enemy without sight of the spot counts.\n"
    .. "Higher: goes for cover more often. 0 = off.", "\u{f070}") -- eye slash

  reset_button(grp, "Reset Evade Weights",
    { "sp_turrets", "sp_momentum", "sp_retreat", "sp_team", "sp_cover" },
    "evade weights", "Reset all evade weights settings.")
end

-- Hud, under Filters: off-screen threat arrows and compact status pill with action feedback
-- (hud/handlers.lua)
local function hud_card(tab)
  local grp = tab:Create("Hud", Enum.GroupSide.Left)
  add("sp_hud_status", grp:Switch("Status Pill", CFG.DEFAULTS.sp_hud_status, "\u{f05a}"),
    "Compact bottom-center pill showing active holds (Aggressive Dodge, Danger Only),\n"
    .. "readiness for Counterspell, Auto Parry, escapes and dispel, and action feedback.")

  add("sp_hud_threats", grp:Switch("Threat Arrows", CFG.DEFAULTS.sp_hud_threats, "\u{f14e}"),
    "Directional arrows around screen center for incoming spells and heavy melees\n"
    .. "outside your view, with the spell icon and a countdown ring.")

  reset_button(grp, "Reset Hud",
    { "sp_hud_threats", "sp_hud_status" },
    "Hud", "Reset all Hud settings.")
end

-- Tuning, under Filters: the timings and room Evade plans with, to tinker with
local function tuning_card(tab)
  local grp = tab:Create("Tuning")
  add("sp_react", grp:Slider("Reaction Time", 0.1, 0.5, CFG.DEFAULTS.sp_react, "%.2f s"),
    "Time Evade allows for your hero to start moving once it decides.\n"
    .. "Higher: leaves more room, so it gives up on close calls and parries instead.\n"
    .. "Lower: takes closer calls, but a walk or dash may start too late.", "\u{f0e7}") -- bolt

  add("sp_dodge_gap", grp:Slider("Dodge Interval", 0.0, 1.0, CFG.DEFAULTS.sp_dodge_gap, "%.2f s"),
    "Pause after a dodge (walk, dash or parry) ends before Evade starts another.\n"
    .. "Higher: fewer back-to-back dodges and less stamina spent on areas that\n"
    .. "only flicker over you, but a second spell right after waits this long.\n"
    .. "Lower: reacts to the next spell at once. 0 = no pause.", "\u{f2f2}") -- stopwatch

  add("sp_margin", grp:Slider("Safety Margin", 0.25, 3.0, CFG.DEFAULTS.sp_margin, "%.2f m"),
    "Extra room Evade keeps past a spell's edge.\n"
    .. "Higher: steps further clear, safer if a spell is a bit wider than drawn,\n"
    .. "but moves take longer, so fewer spells are escaped in time.\n"
    .. "Lower: shorter moves escape more spells, but the edge may clip you.", "\u{f3ed}") -- shield

  add("sp_parry_lead", grp:Slider("Hit Buffer", 0.05, 0.75, CFG.DEFAULTS.sp_parry_lead, "%.2f s"),
    "Seconds before a hit that Evade parries or escapes.\n"
    .. "Higher: if you're hit before it reacts.\n"
    .. "Lower: if it reacts, then you're hit anyway.", "\u{f252}") -- hourglass

  add("sp_replan", grp:Slider("Path Refresh", 0.05, 0.5, CFG.DEFAULTS.sp_replan, "%.2f s"),
    "How often Evade looks again for the way out while you dodge.\n"
    .. "Lower: follows spells that turn or move more closely.\nHigher: walks a steadier line.",
    "\u{f021}") -- arrows rotate

  -- Reaction Time and Hit Buffer from your ping (evade/plan.lua reads it)
  add("sp_react_auto", grp:Switch("Auto Reaction Time", CFG.DEFAULTS.sp_react_auto, "\u{f1eb}"),
    "Keep Reaction Time at 0.15 s plus 2x your ping, as it changes.\n"
    .. "And Hit Buffer at 0.35 s plus your ping, up to 0.55 s.\n"
    .. "Your ping is read from the game's ping display.")

  -- Auto Reaction Time off first: on, it would move the sliders off their defaults again
  reset_button(grp, "Reset Tuning",
    { "sp_react_auto", "sp_react", "sp_dodge_gap", "sp_margin", "sp_parry_lead", "sp_replan" },
    "tuning", "Reset all tuning settings.")
end

-- the Spell Simulator card, under Logging: fake copies of real spells fired at you for Evade to
-- dodge, each one logged and the run summed up in the log, and a small scoreboard
-- (simulator/handlers.lua)
local function sim_card(tab)
  -- Left by name: with no side given the menu picks one itself, and it sat in Visuals' column
  local grp = tab:Create("Test Spells", Enum.GroupSide.Left)
  add("sp_sim", grp:Switch("Spell Simulator", false, "\u{f140}"), -- bullseye target
    "Fire fake copies of real spells at you, a random spell from a random side.\n"
    .. "Each is logged to the console as hit or dodged, with a summary of the run\n"
    .. "when this is turned off.\n"
    .. "Evade answers them as real ones, items and escape spells too: keep it off in a match.\n"
    .. "Off again each time the script loads.")
  pcall(ui.sp_sim.Set, ui.sp_sim, false) -- a saved "on" must never fire fake spells in a match

  add("sp_sim_rate", grp:Slider("Interval", 0.2, 5.0, CFG.DEFAULTS.sp_sim_rate, "%.1f s"),
    "Seconds between waves of spells.", "\u{f2f2}") -- stopwatch
  add("sp_sim_burst", grp:Slider("Spells per Wave", 1, 5, CFG.DEFAULTS.sp_sim_burst, "%d"),
    "Spells fired at once.\nHigher: tests ways out of several areas together.", "\u{f5fd}") -- layer group
  add("sp_sim_warn", grp:Slider("Warning Time", 0.2, 3.0, CFG.DEFAULTS.sp_sim_warn, "%.1f s"),
    "Seconds a circle or cone shows before it goes off.\n"
    .. "A spell with a time of its own keeps that.", "\u{f252}") -- hourglass
  add("sp_sim_board", grp:Switch("Scoreboard", CFG.DEFAULTS.sp_sim_board, "\u{f091}"), -- trophy
    "Show the scores: hits and dodges, the spells that hit most, and the\n"
    .. "dodge rate by Evade's answer, by warning time, and by whether the\n"
    .. "Evade Weights moved the dodge off the shortest way out.\n"
    .. "Starts from zero each time Enable is turned on,\n"
    .. "and stays up to be read after it is turned off.\n"
    .. "Each spell's own line is in the console log.")

  reset_button(grp, "Reset Simulator",
    { "sp_sim_rate", "sp_sim_burst", "sp_sim_warn", "sp_sim_board" },
    "simulator", "Reset all simulator settings.")
end

-- the Debug tab: the logging, the Spell Simulator under it, the debug drawings beside them
local function debug_cards()
  local grp_log = Menu.Create(U.SCRIPT, "", "Evade", "Debug", "Logging")
  add("sp_debug", grp_log:Switch("Debug Mode", CFG.DEFAULTS.sp_debug, "\u{f188}"),
    "Log detections to the console.")
  add("sp_profile", grp_log:Switch("Profile", false, "\u{f2f2}"), -- stopwatch
    "Log the time each part of the script takes, every 5 s.")

  sim_card(grp_log:Parent()) -- made second: cards stack in the order they are made

  -- what detection saw and what Evade decided, drawn; none of it changes what Evade dodges. On the
  -- right, beside the other two
  local grp = grp_log:Parent():Create("Visuals", Enum.GroupSide.Right)
  -- these two only hide the drawing: Evade dodges the areas either way
  add("sp_land", grp:Switch("Landing Marker", CFG.DEFAULTS.sp_land, "\u{f3c5}"),
    "Draw spell areas: landings, rings, cones.")
  add("sp_arc", grp:Switch("Trajectory", CFG.DEFAULTS.sp_arc, "\u{f4d7}"),
    "Draw shot and dash paths.")
  -- off by default: with Evade off it still runs Evade's search, just to draw it
  add("sp_dodge_debug", grp:Switch("Evade Path", CFG.DEFAULTS.sp_dodge_debug, "\u{f06e}"),
    "Show Evade's grid, path and safe spot.")
  add("sp_boxes", grp:Switch("World Pins", CFG.DEFAULTS.sp_boxes, "\u{f08d}"),
    "Pin and ring on each spell.")
  add("sp_points", grp:Switch("Particle Points", CFG.DEFAULTS.sp_points, "\u{f192}"),
    "Cross on each particle point.")
  add("sp_size", grp:Slider("Marker Size", 1, 12, CFG.DEFAULTS.sp_size, "%d u"),
    "Size of the particle crosses.", "\u{f31e}") -- expand arrows
  add("sp_labels", grp:Switch("Labels", CFG.DEFAULTS.sp_labels, "\u{f02b}"),
    "Text labels on spells.")

  reset_button(grp, "Reset Visuals",
    { "sp_land", "sp_arc", "sp_dodge_debug", "sp_boxes", "sp_points", "sp_size", "sp_labels" },
    "visuals", "Reset all visual settings.")
end

-- Runs from the entry file so the menu is created at a known point, not on require. Tabs line up,
-- and cards stack, in the order they are made: the Evade tab first (General on top), the hero lists
-- in their own Spells tab second, as they grow, then Debug last
local function build(spells)
  local grp_gen = Menu.Create(U.SCRIPT, "", "Evade", "Evade", "General")
  local tab_main = grp_gen:Parent()
  local tab_root = tab_main:Parent()
  pcall(function() tab_root:Parent():Parent():Icon("\u{f70c}") end) -- running person
  local grp_spells = Menu.Create(U.SCRIPT, "", "Evade", "Spells", "Spells")

  general_card(grp_gen)
  input_card(tab_main)
  filters_card(tab_main)
  editing(grp_spells)
  spells_cards(grp_spells, spells)
  pcall(ui.sp_list.SetCallback, ui.sp_list, refresh, true)
  escape_card(grp_spells:Parent())
  weights_card(tab_main)
  hud_card(tab_main)
  tuning_card(tab_main)
  debug_cards()
  U.state.debug = U.try(ui.sp_debug, "Get") == true
end

-- whether Debug Mode is on: every module reads the cached switch through this helper
local function debugging()
  return U.state.debug
end

return {
  ui = ui,
  build = build,
  debugging = debugging,
}
