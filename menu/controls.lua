-- The menu. build() creates the controls, card by card in the order they show; ui holds them by id
-- (ui.sp_enable, ...) for every other module to read. Renaming a control loses its saved setting.

local U = require("utils.all")

local CFG = U.CFG
local ui = {}

-- a button that sets `keys` back to their defaults
local function reset_button(grp, label, keys, what, tip)
  local button = grp:Button(label, function()
    for _, k in ipairs(keys) do
      pcall(ui[k].Set, ui[k], CFG.DEFAULTS[k])
    end

    U.log("[RESET] %s back to the defaults", what)
  end)

  button:ToolTip(tip)
end

-- General, the Evade tab's first card: Enable and the Evade switch on top
local function general_card(grp)
  ui.sp_enable = grp:Switch("Enable", CFG.DEFAULTS.sp_enable, "\u{f011}")
  ui.sp_enable:ToolTip("Master switch for Evade. If off, no spell is dodged or drawn.")
  ui.sp_dodge = grp:Switch("Enable Dodging", CFG.DEFAULTS.sp_dodge, "\u{f554}")
  ui.sp_dodge:ToolTip("Turns dodging on or off. If off, spells can still be drawn.")

  -- a new name, not "Parry Heavy Melee": that one saved a switch's true or false (2026-11-15)
  ui.sp_melee = grp:MultiCombo("Auto Parry", { "Heroes", "Guardians" }, CFG.DEFAULTS.sp_melee)
  pcall(ui.sp_melee.Icon, ui.sp_melee, "\u{f255}") -- hand-rock (fist); f6de is Aggressive Dodge's
  ui.sp_melee:ToolTip("Parries an enemy's melee, for those ticked.\n"
    .. "Heroes: a heavy melee, timed from his wind-up and lunge.\n"
    .. "Guardians: its swing or slam, timed from its wind-up.\n"
    .. "Adjust Hit Buffer (Tuning) before the hit.")

  -- pictured items, clicked on and off as in the Spells lists. A new name, not "Dispel Magic": that
  -- one saved a switch's true or false (2026-11-15)
  local dispel_list, dispel_tips = {}, {}
  for i, it in ipairs(U.DISPEL_ITEMS) do
    dispel_list[i] = { it.name, it.image, true }
    -- short, one or two lines each: when they are used is the row's own tooltip
    local also = ": removes debuffs from you, or from an ally in your Dodge Arc.\n"
      .. "You come first. Warning: uses silent aim on allies."
    dispel_tips[it.name] = it.name .. (it.self and also or ": removes debuffs from you.")
  end

  ui.sp_dispel = grp:MultiSelect("Debuff Removal", dispel_list, true)
  pcall(ui.sp_dispel.Icon, ui.sp_dispel, "\u{f0c4}") -- scissors
  ui.sp_dispel:ToolTip("Items used by themselves to remove debuffs. "
    .. "Click one to turn it on or off.\n"
    .. "Used at once on a silence, root or disarm.\n"
    .. "Lesser debuffs: only when several are on you (fewer at low health).")
  pcall(ui.sp_dispel.UpdateToolTips, ui.sp_dispel, dispel_tips)

  ui.sp_aggro = grp:Bind("Aggressive Dodge", Enum.ButtonCode.KEY_NONE, "\u{f6de}") -- raised fist
  ui.sp_aggro:ToolTip("Hold to dodge toward the nearest enemy hero.\n"
    .. "Ignores turrets, the room kept from enemy heroes and the Evade Weights.\n"
    .. "Recommended to pair with your combo key.")
  ui.sp_danger_only = grp:Bind("Dodge Only Dangerous", Enum.ButtonCode.KEY_NONE, "\u{f54c}") -- skull
  ui.sp_danger_only:ToolTip("Hold to dodge only the most dangerous spells.\n"
    .. "Every other spell is left alone while the key is down.\n"
    .. "Use in late game when minor spells dont matter.\n"
    .. "Recommended to pair with your combo key.")

  -- the panel menu/panel.lua draws beside the menu
  ui.sp_changelog = grp:Switch("Changelog", false, "\u{f15c}") -- file lines
  ui.sp_changelog:ToolTip("Opens the changelog beside the menu. Scroll it with the mouse wheel.\n"
    .. "It closes with the menu.")

  local keys = { "sp_enable", "sp_dodge", "sp_melee", "sp_dispel" }
  reset_button(grp, "Reset General", keys, "general settings", "Reset all general settings.")
end

-- Input Control, beside General: what Evade does with your own keys. Block Entering, your walking
-- keys; the rest, your spells during a dodge (evade's own_spells). Dropdowns, not lists: Everything
-- takes in Only Dangerous. Not named "Cast Control": under that name these two saved a list's ticks
-- (2026-11-21)
local function input_card(tab)
  local grp = tab:Create("Input Control", Enum.GroupSide.Right)
  local shapes = { "Lines", "Circles", "Cones", "Walls" }
  ui.sp_guard = grp:MultiCombo("Block Entering", shapes, CFG.DEFAULTS.sp_guard)
  pcall(ui.sp_guard.Icon, ui.sp_guard, "\u{f3ed}") -- shield
  ui.sp_guard:ToolTip("Too boxed in by a big trap? Untick its shape.\n"
    .. "Ticked shapes: your keys stop at their edge.\n"
    .. "Unticked: you walk in freely, but anything that lands on you is still dodged.")

  local cast_items = { "None", "Only Dangerous", "Everything" }
  ui.sp_block = grp:Combo("Block Presses", cast_items, CFG.DEFAULTS.sp_block)
  pcall(ui.sp_block.Icon, ui.sp_block, "\u{f05e}") -- ban
  ui.sp_block:ToolTip("Ignores spell keys you press while Evade is dodging, "
    .. "and holds back a script's casts until it is done.\n"
    .. "Only Dangerous: only while dodging a dangerous spell.")
  ui.sp_release = grp:Combo("Release Spells", cast_items, CFG.DEFAULTS.sp_release)
  pcall(ui.sp_release.Icon, ui.sp_release, "\u{f256}") -- open hand
  ui.sp_release:ToolTip("Lets Evade release the spell you are casting or holding, to dodge. "
    .. "The cast ends.\n"
    .. "A channel is never broken.\n"
    .. "None: your cast finishes. Evade only walks during it: no parry, dash or escape spell.\n"
    .. "Only Dangerous: releases only for a dangerous spell.")

  local melee_cast = CFG.DEFAULTS.sp_melee_cast
  ui.sp_melee_cast = grp:Switch("Release Spells for Melee", melee_cast, "\u{f255}") -- fist
  ui.sp_melee_cast:ToolTip("Lets Auto Parry release the spell you are casting, to parry a melee. "
    .. "The cast ends.\n"
    .. "A channel is never broken.\n"
    .. "Off: your cast finishes and the melee lands.")

  local keys = { "sp_guard", "sp_block", "sp_release", "sp_melee_cast" }
  reset_button(grp, "Reset Input Control", keys, "input control",
    "Reset the input control settings.")
end

-- Filters, under General: which spells count at all, for drawing and dodging alike
local function filters_card(tab)
  local grp = tab:Create("Filters")
  ui.sp_fog = grp:Switch("Visible Only", CFG.DEFAULTS.sp_fog, "\u{f070}") -- eye slash
  ui.sp_fog:ToolTip("Ignore spells from enemies you can't see: behind a wall, or hidden in fog.\n"
    .. "On: a spell is drawn and dodged only once its caster has been in sight.\n"
    .. "Off: every spell is drawn and dodged, seen or not.")

  ui.sp_fov = grp:Slider("Dodge Arc", 90, 360, CFG.DEFAULTS.sp_fov, "%d deg")
  pcall(ui.sp_fov.Icon, ui.sp_fov, "\u{f14e}") -- compass
  ui.sp_fov:ToolTip("Only spells cast from within this angle of where your camera faces are\n"
    .. "drawn and dodged, and heavy melees parried.\n"
    .. "Lower: ignores casters to your sides too.\n"
    .. "Higher: also answers casters behind you.\n"
    .. "A spell cast in view stays answered if you turn away.")

  ui.sp_dist = grp:Slider("Max Distance", 0, 200, CFG.DEFAULTS.sp_dist, "%d m")
  pcall(ui.sp_dist.Icon, ui.sp_dist, "\u{f547}") -- ruler
  ui.sp_dist:ToolTip("Spells further from you than this are not drawn or dodged. 0 = no limit.")

  ui.sp_collide = grp:Switch("Unit Collision (Beta)", CFG.DEFAULTS.sp_collide, "\u{f0c0}") -- users
  ui.sp_collide:ToolTip("Shots that stop on the first unit they touch "
    .. "(Bebop's hook, Doorman's cart)\n"
    .. "end at a hero, trooper or creep standing between you and the caster.\n"
    .. "On: no dodge when someone else will take the hit. Units move, so it can be wrong.\n"
    .. "Off: every shot is drawn and dodged all the way to you.")

  local keys = { "sp_fog", "sp_fov", "sp_dist", "sp_collide" }
  reset_button(grp, "Reset Filters", keys, "filters", "Reset all filter settings.")
end

-- The rows the Editing dropdown and the match decide on (refresh, filter): each row of the Spells
-- card's lists, with its list and hero id, and each escape's row and Use On dropdown, by the ability
-- that is it
local list_rows = {} -- { w = widget, list = index in LISTS, hero = hero id (nil: the Items row) }
local escape_rows = {} -- { key = ability name, rows = { widgets } }
local enemies = nil -- hero id -> true for the enemy heroes in a real match; nil: list every hero
local shown = {} -- widget -> what it was last set to show

local function show(w, on)
  if shown[w] ~= on then
    shown[w] = on
    pcall(w.Visible, w, on)
  end
end

-- the Spells card's rows: those of the list Editing picks, and of those, in a real match, only the
-- enemy heroes in it (filter). Rows, not cards: a card hidden once the menu was up stayed in view
-- in game (2026-11-30)
local function refresh()
  local ok, at = pcall(function() return ui.sp_list:Get() end)
  at = ok and tonumber(at) or 0
  for _, r in ipairs(list_rows) do
    show(r.w, r.list == at + 1 and (not r.hero or not enemies or enemies[r.hero] == true))
  end
end

-- one pictured list of `spells` (each with a name and image): click an icon to toggle it; each
-- icon names its spell unless `tips` says more, and starts ticked unless `on(s)` says no. `how`
-- ("Icon" or "Image") sets its `picture`. Sets each spell's s[key] (s.ui with no key)
local function spell_row(grp, name, spells, tips, how, picture, key, on)
  local icons = {}
  tips = tips or {}
  for i, s in ipairs(spells) do
    icons[i] = { s.name, s.image, not on or on(s) }
    tips[s.name] = tips[s.name] or s.name
  end

  local select = grp:MultiSelect(name, icons, true)
  if how then pcall(select[how], select, picture) end
  pcall(select.UpdateToolTips, select, tips)
  for _, s in ipairs(spells) do s[key or "ui"] = select end
  return select
end

-- The Spells card's lists of enemy spells, shown one at a time by the Editing dropdown. `key`:
-- where each spell keeps its row (the dodge reads s.ui, draw/common the others into each area);
-- `on`, its tick before you change it; `tip`, its icon's tooltip. One card holds them all, so the
-- rows of all but Dodge's carry the list in their names (shown without it): two rows of one name
-- in a card would share a saved setting. Dodge's keep theirs, as their ticks are saved under them
local LISTS = {
  { label = "Dodge", key = "ui", suffix = "" },
  { label = "Items", key = "ui_items", suffix = " (Items)" },
  { label = "Escapes", key = "ui_escape", suffix = " (Escapes)" },
  { label = "Dangerous", key = "ui_danger", suffix = " (Dangerous)",
    on = function(s) return (s.danger or 1) >= 4 end, -- evade/zones' DANGEROUS
    tip = function(s) return ("%s: danger %d of 5 unless you change it"):format(s.name, s.danger or 1) end },
  { label = "Deadliest", key = "ui_deadly", suffix = " (Deadliest)",
    on = function(s) return (s.danger or 1) >= 5 end, -- evade/zones' DEADLY
    tip = function(s) return ("%s: danger %d of 5 unless you change it"):format(s.name, s.danger or 1) end },
}

-- One list (LISTS[i]): one open row per hero, named and pictured, its ability icons in view. On
-- top, the enemy items Evade answers (`item` entries), whoever bought them
local function spells_card(grp, spells, i)
  local list = LISTS[i]
  local heroes, order, items = {}, {}, {}
  for _, s in ipairs(spells) do
    local h = heroes[s.hero]
    if not h and not s.item then
      h = { image = s.hero_image or "", id = s.hero_id, spells = {} }
      heroes[s.hero], order[#order + 1] = h, s.hero
    end

    local row = s.item and items or h.spells -- an item goes in the Items list, not under a hero
    row[#row + 1] = s
  end

  local function add(name, row, how, picture, hero)
    local tips = {}
    for _, s in ipairs(list.tip and row or {}) do tips[s.name] = list.tip(s) end
    local w = spell_row(grp, name .. list.suffix, row, tips, how, picture, list.key, list.on)
    if list.suffix ~= "" then pcall(w.ForceLocalization, w, name) end
    table.insert(list_rows, { w = w, list = i, hero = hero })
  end

  table.sort(order)
  add("Items", items, "Icon", "\u{f290}") -- shopping bag
  for _, name in ipairs(order) do
    local h = heroes[name]
    add(name, h.spells, h.image ~= "" and "Image", h.image, h.id or -1) -- no id: never an enemy's
  end
end

-- the Editing dropdown, on top of the Spells card: which list its hero icons are
local function editing(grp)
  local labels = {}
  for i, list in ipairs(LISTS) do labels[i] = list.label end
  ui.sp_list = grp:Combo("Editing", labels, CFG.DEFAULTS.sp_list)
  pcall(ui.sp_list.Icon, ui.sp_list, "\u{f0ca}") -- list
  ui.sp_list:ToolTip("Which list the hero icons below are. Click an icon to tick or untick it.\n"
    .. "Dodge: spells walked or dashed out of. Unticked, they are not drawn either.\n"
    .. "Items: spells Counterspell and your escape items may be used on.\n"
    .. "Escapes: spells your hero's own escape spells may be used on.\n"
    .. "Dangerous: spells that count as dangerous, for Dodge Only Dangerous, Only Dangerous\n"
    .. "and Use On. Hover an icon for its danger out of the box.\n"
    .. "Deadliest: the worst spells, for Use On's Deadliest. They count as dangerous too.")
end

-- an escape spell's tooltip: when it is cast, and a warning on those aimed silently (all but the
-- ones that block where you stand)
local function escape_tip(e)
  return e.name .. ": cast when no walk or dash gets out in time"
    .. (e.block and "" or "\nWarning: uses silent aim.")
end

-- Use On, under each escape: the danger it is kept for (evade/common's use_floor), by default the
-- `danger` it comes with. `list`: the Spells tab's list that picks its spells
local USE_ON = { "Any Spell", "Dangerous", "Deadliest" }
local function use_on(grp, s, list)
  local combo = grp:Combo(s.name, USE_ON, s.danger == 5 and 2 or s.danger and 1 or 0)
  pcall(combo.Image, combo, s.image)
  combo:ToolTip(("What %s is kept for.\n"
    .. "Any Spell: every spell ticked in the %s list.\n"
    .. "Dangerous: only those also ticked in the Dangerous list.\n"
    .. "Deadliest: only those also ticked in the Deadliest list.%s"):format(s.name, list,
    s.cc and "\nOnly ever on spells that stun, root, silence or disarm." or ""))
  s.use_ui = combo
  return combo
end

-- Escape Spells, beside the hero lists: your own hero's escape spells (U.EVADE_SPELLS), one list
-- per hero as on the left, under one Items list of the items you escape with and Counterspell.
-- Unticked, Evade never casts it. Each has its Use On dropdown under it
local function escape_card(tab)
  local grp = tab:Create("Escape Spells", Enum.GroupSide.Right)
  local own = { U.COUNTERSPELL }
  local tips = { [U.COUNTERSPELL.name] = "Counterspell: parried just before a spell hits" }
  for _, s in ipairs(U.EVADE_SPELLS) do
    if s.item then
      table.insert(own, #own, s) -- before Counterspell
      tips[s.name] = escape_tip(s)
    end
  end

  spell_row(grp, "Items", own, tips, "Icon", "\u{f290}") -- shopping bag
  for _, s in ipairs(own) do
    local combo = use_on(grp, s, "Items")
    table.insert(escape_rows, { key = s.key or "upgrade_counterspell", rows = { combo } })
  end

  -- then the heroes by name, as on the left (a copy is sorted: the table's order is the order
  -- tried)
  local by_hero = {}
  for _, s in ipairs(U.EVADE_SPELLS) do
    if not s.item then by_hero[#by_hero + 1] = s end
  end

  table.sort(by_hero, function(x, y) return x.hero < y.hero end)
  for _, s in ipairs(by_hero) do
    local select = grp:MultiSelect(s.hero, { { s.name, s.image, true } }, true)
    pcall(select.Image, select, s.hero_image)
    pcall(select.UpdateToolTips, select, { [s.name] = escape_tip(s) })
    s.ui = select
    table.insert(escape_rows, { key = s.key, rows = { select, use_on(grp, s, "Escapes") } })
  end
end

local FILTER_FRAMES = 64 -- frames between looks at the match and what you own: about a second
local match_was -- the match id last looked at, for its log line
local filter_frames = 0

-- The enemy heroes in a real match (one with a match id: the sandbox, a lobby and the menus have
-- none, game_rules.match_id 0), by the last scan's heroes; nil outside one, or with none read yet
local function match_enemies(S)
  local okm, id = pcall(function() return game_rules.match_id() end)
  id = okm and tonumber(id) or 0
  if id ~= match_was then
    match_was = id
    U.log("menu: match id %s, %s", tostring(id), id ~= 0 and "only its enemy heroes listed" or "every hero listed")
  end

  if id == 0 or not S.me then
    return nil
  end

  local found, any = {}, false
  for _, p in ipairs(S.pawns or {}) do
    local okt, same = pcall(HERO_LIB.is_same_team, S.me, p)
    local oki, hid = pcall(HERO_LIB.get_hero_id, p)
    hid = oki and tonumber(hid)
    if okt and same == false and hid and hid > 0 then
      found[hid], any = true, true
    end
  end

  return any and found or nil
end

-- Once a frame, from the entry file, with your pawn `lp` (dead or alive). In a real match the
-- Spells card lists only the enemy heroes in it; elsewhere every hero. In a match the Escape Spells
-- card lists only the escapes you own; outside one, all of them. While you are dead both are left
-- as they were. No reload: a hero who joins or swaps, or an item you buy, shows within a second
local function filter(lp)
  filter_frames = filter_frames + 1
  if filter_frames % FILTER_FRAMES ~= 1 then
    return
  end

  local S = U.state
  local in_match = U.valid(lp)
  if in_match and not S.me then
    return
  end

  enemies = match_enemies(S)
  refresh()

  for _, e in ipairs(escape_rows) do
    local owned = not in_match or U.find_ability(S.me, e.key) ~= nil
    for _, w in ipairs(e.rows) do show(w, owned) end
  end
end

-- Evade Weights, under Input Control: what a dodge weighs when several ways out of a spell are
-- about as short (evade's spot_score)
local function weights_card(tab)
  local grp = tab:Create("Evade Weights", Enum.GroupSide.Right)
  local turrets = { "Guardians", "Walkers", "Patron" }
  ui.sp_turrets = grp:MultiCombo("Avoid Turrets", turrets, CFG.DEFAULTS.sp_turrets)
  pcall(ui.sp_turrets.Icon, ui.sp_turrets, "\u{f447}") -- chess rook
  ui.sp_turrets:ToolTip("Enemy turrets a dodge keeps away from.\n"
    .. "Evade goes round them when there is a way; if every way out of a spell\n"
    .. "ends near one, it goes to the least bad spot.")

  ui.sp_momentum = grp:Slider("Momentum", 0.0, 1.0, CFG.DEFAULTS.sp_momentum, "%.2f")
  pcall(ui.sp_momentum.Icon, ui.sp_momentum, "\u{f70c}") -- running person
  ui.sp_momentum:ToolTip("How much a dodge favours ending the way you were already running.\n"
    .. "Higher: beats the other weights more often. 0 = off.")

  ui.sp_retreat = grp:Slider("Retreat", 0.0, 1.0, CFG.DEFAULTS.sp_retreat, "%.2f")
  pcall(ui.sp_retreat.Icon, ui.sp_retreat, "\u{f3e5}") -- reply arrow
  ui.sp_retreat:ToolTip("How much a dodge favours ending back toward your base: your nearest\n"
    .. "guardian or walker behind you, else your Patron.\n"
    .. "Counts more at low health and when enemy heroes outnumber your side nearby.\n"
    .. "Higher: beats the other weights more often. 0 = off.")

  ui.sp_team = grp:Slider("Team", 0.0, 1.0, CFG.DEFAULTS.sp_team, "%.2f")
  pcall(ui.sp_team.Icon, ui.sp_team, "\u{f0c0}") -- users
  ui.sp_team:ToolTip("How much a dodge favours ending near an ally hero or your walker.\n"
    .. "Never closer than 5 m to an ally hero, so one spell doesn't hit you both.\n"
    .. "Higher: beats the other weights more often. 0 = off.")

  ui.sp_cover = grp:Slider("Cover", 0.0, 1.0, CFG.DEFAULTS.sp_cover, "%.2f")
  pcall(ui.sp_cover.Icon, ui.sp_cover, "\u{f070}") -- eye slash
  ui.sp_cover:ToolTip("How much a dodge favours ending where enemy heroes can't see you.\n"
    .. "Each enemy without sight of the spot counts.\n"
    .. "Higher: goes for cover more often. 0 = off.")

  local keys = { "sp_turrets", "sp_momentum", "sp_retreat", "sp_team", "sp_cover" }
  reset_button(grp, "Reset Evade Weights", keys, "evade weights",
    "Reset all evade weights settings.")
end

-- Tuning, under Filters: the timings and room Evade plans with, to tinker with
local function tuning_card(tab)
  local grp = tab:Create("Tuning")
  ui.sp_react = grp:Slider("Reaction Time", 0.1, 0.3, CFG.DEFAULTS.sp_react, "%.2f s")
  pcall(ui.sp_react.Icon, ui.sp_react, "\u{f0e7}") -- bolt
  ui.sp_react:ToolTip("Time Evade allows for your hero to start moving once it decides.\n"
    .. "Higher: leaves more room, so it gives up on close calls and parries instead.\n"
    .. "Lower: takes closer calls, but a walk or dash may start too late.")

  ui.sp_dodge_gap = grp:Slider("Dodge Interval", 0.0, 1.0, CFG.DEFAULTS.sp_dodge_gap, "%.2f s")
  pcall(ui.sp_dodge_gap.Icon, ui.sp_dodge_gap, "\u{f2f2}") -- stopwatch
  ui.sp_dodge_gap:ToolTip("Pause after a dodge (walk, dash or parry) ends before Evade starts "
    .. "another.\n"
    .. "Higher: fewer back-to-back dodges and less stamina spent on areas that\n"
    .. "only flicker over you, but a second spell right after waits this long.\n"
    .. "Lower: reacts to the next spell at once. 0 = no pause.")

  ui.sp_margin = grp:Slider("Safety Margin", 0.25, 3.0, CFG.DEFAULTS.sp_margin, "%.2f m")
  pcall(ui.sp_margin.Icon, ui.sp_margin, "\u{f3ed}") -- shield
  ui.sp_margin:ToolTip("Extra room Evade keeps past a spell's edge.\n"
    .. "Higher: steps further clear, safer if a spell is a bit wider than drawn,\n"
    .. "but moves take longer, so fewer spells are escaped in time.\n"
    .. "Lower: shorter moves escape more spells, but the edge may clip you.")

  ui.sp_parry_lead = grp:Slider("Hit Buffer", 0.05, 0.75, CFG.DEFAULTS.sp_parry_lead, "%.2f s")
  pcall(ui.sp_parry_lead.Icon, ui.sp_parry_lead, "\u{f252}") -- hourglass
  ui.sp_parry_lead:ToolTip("Seconds before a hit that Evade parries or escapes.\n"
    .. "Higher: if you're hit before it reacts.\n"
    .. "Lower: if it reacts, then you're hit anyway.")

  ui.sp_replan = grp:Slider("Path Refresh", 0.05, 0.5, CFG.DEFAULTS.sp_replan, "%.2f s")
  pcall(ui.sp_replan.Icon, ui.sp_replan, "\u{f021}") -- arrows rotate
  ui.sp_replan:ToolTip("How often Evade looks again for the way out while you dodge.\n"
    .. "Lower: follows spells that turn or move more closely.\nHigher: walks a steadier line.")

  -- last, above the reset: when the Escape Spells card's spells and items are cast
  local modes = { "Undodgeable", "Activation Time" }
  ui.sp_escape_mode = grp:Combo("Escape Spells", modes, CFG.DEFAULTS.sp_escape_mode)
  pcall(ui.sp_escape_mode.Icon, ui.sp_escape_mode, "\u{f6e2}") -- ghost
  ui.sp_escape_mode:ToolTip("When Evade picks an escape spell or item instead of a walk or dash.\n"
    .. "Undodgeable: only when no walk or dash gets out in time.\n"
    .. "Activation Time: also once a hit is close, even if a walk or dash would make it.\n"
    .. "Not the same as Hit Buffer: this decides if an escape is used,\n"
    .. "Hit Buffer decides how early it is pressed.")

  local escape_time = CFG.DEFAULTS.sp_escape_time
  ui.sp_escape_time = grp:Slider("Activation Time", 0.1, 3.0, escape_time, "%.2f s")
  pcall(ui.sp_escape_time.Icon, ui.sp_escape_time, "\u{f2f2}") -- stopwatch
  ui.sp_escape_time:ToolTip("A spell that hits you within this time gets an escape spell first,\n"
    .. "even if a walk or dash would make it.\n"
    .. "Higher: escapes used more often. Lower: kept for the closest calls.\n"
    .. "Escapes that block where you stand are still pressed at Hit Buffer.")

  -- the slider shows only under Activation Time
  pcall(ui.sp_escape_mode.SetCallback, ui.sp_escape_mode, function()
    pcall(ui.sp_escape_time.Visible, ui.sp_escape_time, ui.sp_escape_mode:Get() == 1)
  end, true)

  local keys = {
    "sp_react", "sp_dodge_gap", "sp_margin", "sp_parry_lead", "sp_escape_mode", "sp_escape_time",
    "sp_replan",
  }
  reset_button(grp, "Reset Tuning", keys, "tuning", "Reset all tuning settings.")
end

-- the Debug tab: the simulator, the logging beside it, the debug drawings below
local function debug_cards()
  local grp_sim = Menu.Create(U.SCRIPT, "", "Evade", "Debug", "Simulator")
  ui.sp_sim = grp_sim:Switch("Spell Simulator", CFG.DEFAULTS.sp_sim, "\u{f05b}")
  ui.sp_sim:ToolTip("Cast test spells at you.")
  ui.sp_sim_gap = grp_sim:Slider("Interval", 0.5, 5.0, CFG.DEFAULTS.sp_sim_gap, "%.1f s")
  pcall(ui.sp_sim_gap.Icon, ui.sp_sim_gap, "\u{f2f2}") -- stopwatch
  ui.sp_sim_gap:ToolTip("Seconds between test spells.")
  ui.sp_sim_cd = grp_sim:Switch("Item Cooldowns", CFG.DEFAULTS.sp_sim_cd, "\u{f253}") -- hourglass end
  ui.sp_sim_cd:ToolTip("Counterspell goes on its 23 s cooldown after a test block,\n"
    .. "as in a real match.")

  local grp_log = grp_sim:Parent():Create("Logging", Enum.GroupSide.Right)
  ui.sp_debug = grp_log:Switch("Debug Mode", CFG.DEFAULTS.sp_debug, "\u{f188}")
  ui.sp_debug:ToolTip("Log detections to the console.")
  ui.sp_profile = grp_log:Switch("Profile", false, "\u{f2f2}") -- stopwatch
  ui.sp_profile:ToolTip("Log the time each part of the script takes, every 5 s.")

  -- what detection saw and what Evade decided, drawn; none of it changes what Evade dodges
  local grp = grp_sim:Parent():Create("Visuals")
  -- these two only hide the drawing: Evade dodges the areas either way
  ui.sp_land = grp:Switch("Landing Marker", CFG.DEFAULTS.sp_land, "\u{f3c5}") -- map marker
  ui.sp_land:ToolTip("Draw spell areas: landings, rings, cones.")
  ui.sp_arc = grp:Switch("Trajectory", CFG.DEFAULTS.sp_arc, "\u{f4d7}") -- route
  ui.sp_arc:ToolTip("Draw shot and dash paths.")
  -- off by default: with Evade off it still runs Evade's search, just to draw it
  ui.sp_dodge_debug = grp:Switch("Evade Path", CFG.DEFAULTS.sp_dodge_debug, "\u{f06e}") -- eye
  ui.sp_dodge_debug:ToolTip("Show Evade's grid, path and safe spot.")
  ui.sp_boxes = grp:Switch("World Pins", CFG.DEFAULTS.sp_boxes, "\u{f08d}") -- thumbtack
  ui.sp_boxes:ToolTip("Pin and ring on each spell.")
  ui.sp_points = grp:Switch("Particle Points", CFG.DEFAULTS.sp_points, "\u{f192}") -- dot in a circle
  ui.sp_points:ToolTip("Cross on each particle point.")
  ui.sp_size = grp:Slider("Marker Size", 1, 12, CFG.DEFAULTS.sp_size, "%d u")
  pcall(ui.sp_size.Icon, ui.sp_size, "\u{f31e}") -- expand arrows
  ui.sp_size:ToolTip("Size of the particle crosses.")
  ui.sp_labels = grp:Switch("Labels", CFG.DEFAULTS.sp_labels, "\u{f02b}") -- tag
  ui.sp_labels:ToolTip("Text labels on spells.")

  local keys = {
    "sp_land", "sp_arc", "sp_dodge_debug", "sp_boxes", "sp_points", "sp_size", "sp_labels",
  }
  reset_button(grp, "Reset Visuals", keys, "visuals", "Reset all visual settings.")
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
  for i in ipairs(LISTS) do spells_card(grp_spells, spells, i) end
  pcall(ui.sp_list.SetCallback, ui.sp_list, refresh, true)
  escape_card(grp_spells:Parent())
  weights_card(tab_main)
  tuning_card(tab_main)
  debug_cards()
end

return {
  ui = ui,
  build = build,
  filter = filter,
}
