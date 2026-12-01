if callback then return end -- Umbrella runs every .lua in this folder: this one is run by hand
-- headless harness: loads every file, then drives the real detect and draw code with fake
-- heroes, projectiles and particles built from the game's own vdata numbers, so cones, auras,
-- dives, dashes, lobs, bullets and the Debug Mode measurements can be checked without launching
-- the game. Run it from the repo root: lua spelldrawer_harness.lua
package.path = "./?.lua;" .. package.path
local files = { "spelldrawer.lua",
                "menu/controls.lua", "menu/changelog.lua", "menu/panel.lua",
                "spelldrawer_spells.lua",
                "detect/handlers.lua", "detect/scan.lua", "detect/modifiers.lua", "detect/track.lua",
                "detect/particles.lua", "detect/clips.lua", "detect/bullets.lua", "detect/casts.lua",
                "detect/groups.lua", "detect/caster.lua", "detect/predict.lua", "detect/debuglog.lua",
                "detect/common.lua",
                "draw/common.lua", "draw/shapes.lua", "draw/marker.lua", "draw/line.lua", "draw/arc.lua", "draw/aura.lua",
                "draw/cone.lua", "draw/wall.lua", "draw/target.lua", "draw/dodge.lua", "draw/handlers.lua",
                "evade/common.lua", "evade/zones.lua", "evade/hero.lua", "evade/keys.lua", "evade/casting.lua", "evade/spellkeys.lua", "evade/hazards.lua", "evade/search.lua",
                "evade/parry.lua", "evade/escape.lua", "evade/guard.lua", "evade/debuglog.lua", "evade/plan.lua", "evade/steer.lua", "evade/handlers.lua",
                "dispel/debuffs.lua", "dispel/rules.lua", "dispel/scan.lua", "dispel/press.lua", "dispel/handlers.lua",
                "sim/common.lua", "sim/line.lua", "sim/arc.lua", "sim/hero.lua", "sim/target.lua", "sim/wall.lua", "sim/handlers.lua",
                "utils/base.lua", "utils/config.lua", "utils/items.lua", "utils/state.lua", "utils/access.lua", "utils/text.lua", "utils/world.lua", "utils/abilities.lua", "utils/units.lua", "utils/all.lua" }
local ok = true
for _, f in ipairs(files) do
  local fn, err = loadfile(f)
  print((fn and "OK   " or "FAIL ") .. f .. (err and ("\n      " .. err) or ""))
  ok = ok and fn ~= nil
end
assert(ok, "load failed")

local ui = {}
local nums, switch_off = { sp_size = 2, sp_dist = 0, sp_sim_gap = 1.5, sp_dodge_gap = 0, sp_fov = 360, sp_retreat = 0.3, sp_team = 0.3, sp_cover = 0.5, sp_momentum = 0.3 }, { sp_fog = true, sp_collide = true } -- switch_off[k]: that switch reads false
for _, k in ipairs({ "sp_debug", "sp_enable", "sp_land", "sp_arc", "sp_boxes", "sp_labels",
                     "sp_points", "sp_size", "sp_dist", "sp_dodge", "sp_dodge_debug", "sp_sim_gap",
                     "sp_react", "sp_margin", "sp_parry_lead", "sp_sim_cd", "sp_replan", "sp_dodge_gap", "sp_fog", "sp_fov", "sp_collide",
                     "sp_retreat", "sp_team", "sp_cover", "sp_momentum" }) do
  ui[k] = { Get = function()
    if nums[k] then return nums[k] end
    return not switch_off[k]
  end }
end
ui.sp_sim = { on = false, Get = function(self) return self.on end }
local turret_off = {} -- turret_off[name]: that Avoid Turrets item unticked
ui.sp_turrets = { Get = function(_, name) return not turret_off[name] end }
ui.sp_aggro = { down = false, IsDown = function(self) return self.down end }
ui.sp_danger_only = { down = false, IsDown = function(self) return self.down end }
local guard_off = {}
ui.sp_guard = { Get = function(_, name) return not guard_off[name] end }
-- off[name]: that Auto Parry item unticked (kept on it: the main chunk is at Lua's 200 locals)
ui.sp_melee = { off = {}, Get = function(self, name) return not self.off[name] end }
-- Input Control (0 None, 1 Only Dangerous, 2 Everything): Block Presses on Everything, Release Spells off
ui.sp_block = { v = 2, Get = function(self) return self.v end }
ui.sp_release = { v = 0, Get = ui.sp_block.Get }
ui.sp_melee_cast = { v = false, Get = ui.sp_block.Get } -- Release Spells for Melee, off for the tests
Enum = { FontCreate = { FONTFLAG_ANTIALIAS = 16 } }
package.loaded["menu.controls"] = { ui = ui }

local draws = 0
Vector = function(x, y, z) return { x = x, y = y, z = z } end
Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
Vec2 = function(x, y) return { x = x, y = y } end
Render = {
  LoadFont = function() return 1 end,
  WorldToScreen = function(v)
    -- 1 screen px per world unit, so the captured points carry exact world offsets
    local s = Vec2(100 + (v.x or 0), 100 - (v.y or 0))
    return s, true
  end,
  Line = function() end,
  Text = function() end,
  FilledCircle = function() end,
  FilledTriangle = function() draws = draws + 1 end,
}
convar = { sv_gravity = { float = function() return 800 end } }
trace = { line = function() return { fraction = 1 } end }
entity_list = { get_all = function() return {} end, by_handle = function() return nil end }
-- by exact class name, out of whatever get_all gives at the time
entity_list.by_class_name = function(cls)
  local out = {}
  for _, e in ipairs(entity_list.get_all()) do
    if e.get_class_name and e.get_class_name() == cls then out[#out + 1] = e end
  end
  return out
end
HERO_LIB = {
  is_ability_in_cast_delay = function() return false end,
  is_channeling_ability = function() return false end,
  is_same_team = function() return false end,
  get_hero_id = function(p) return p._hero_id end, -- a fixture hero carries its m_HeroID here
}

local U = require("utils.all")
U.CFG.HERO_KEEP = 0 -- no room kept from enemy heroes, but where a test sets it: the casters here stand where they like
local SPELLS = require("spelldrawer_spells")
local X = require("detect.handlers")
local D = require("draw.handlers")
local S = U.state

-- the changelog popup's line split: at spaces, never past the width unless one word is longer
do
  local wrap = dofile("menu/panel.lua").wrap
  local w = wrap("Lobs followed in flight are timed to their landing", 20)
  assert(#w == 3 and w[1] == "Lobs followed in" and w[3] == "their landing", "wrap: " .. table.concat(w, "|"))
  for _, l in ipairs(w) do assert(#l <= 20, "wrap: line past the width: " .. l) end
  assert(#wrap("a_very_long_single_word x", 5) == 2, "wrap: a long word not on its own line")
  assert(#wrap("", 10) == 0, "wrap: empty text gave a line")
end

-- the ability cache: one search per hero and key inside AB_KEEP, found or not, and again after it
do
  local searches, has = 0, false
  local ab = { get_name = function() return "citadel_ability_cached" end }
  local hero = { get_handle = function() return 4242 end,
                 get_ability_by_slot = function() searches = searches + 1 return has and ab or nil end }
  S.now = 10
  assert(U.find_ability(hero, "cached") == nil and U.find_ability(hero, "cached") == nil)
  assert(searches == #U.SLOTS, "ability cache: a miss searched for twice inside AB_KEEP")
  has, S.now = true, 10 + U.CFG.AB_KEEP
  assert(U.find_ability(hero, "cached") == ab, "ability cache: not searched for again after AB_KEEP")
  -- a hit is read again from its slot alone: the ability itself is never kept past the call
  assert(U.find_ability(hero, "cached") == ab and searches == #U.SLOTS + 2, "ability cache: a hit searched for twice")
  has = false
  assert(U.find_ability(hero, "cached") == nil, "ability cache: an ability gone from its slot still given")
  S.now = 0
  print("OK: ability cache")
end
-- the walk over every entity, spread over frames: a class-matched carrier at the end of the list is
-- not seen by the first scan, is found by a later frame's share, and is drawn by the scan after that
do
  local spell
  for _, s in ipairs(SPELLS) do if s.classes and not spell then spell = s end end
  for _, s in ipairs(SPELLS) do s.ui = { Get = function(_, n) return n == nil or n == spell.name end } end
  local function ent(h, cls, extra)
    local e = { valid = function() return true end, get_handle = function() return h end,
                get_class_name = function() return cls end, get_vdata_class_name = function() return cls end,
                get_origin = function() return Vector(0, 0, 0) end, get_particles = function() return {} end,
                get_modifiers = function() return {} end, get_ability_by_slot = function() return nil end }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
  end
  local hero = ent(501, "C_CitadelPlayerPawn", { _hero_id = spell.hero_id })
  local bomb = ent(502, "c_" .. spell.classes[1])
  S.me = ent(500, "C_CitadelPlayerPawn", { _hero_id = -1 })
  local list = { S.me, hero }
  for i = 1, 9 do list[#list + 1] = ent(510 + i, "prop") end
  list[#list + 1] = bomb
  entity_list.get_all = function() return list end
  local function has() for _, g in pairs(S.groups) do if g.spell == spell then return true end end return false end
  U.CFG.WALK_FRAMES = 4 -- 12 entities: 3 a frame
  S.now, S.next_scan = 100, 0
  X.scan()
  assert(not has(), "walk: the whole list read in the first scan")
  for i = 1, 3 do S.now = 100 + i * 0.01 X.scan() end -- not due: the walk alone, to the end of the list
  assert(S.next_scan == 0, "walk: a new carrier didn't ask for a scan")
  S.now = 100.05
  X.scan()
  assert(has(), "walk: the carrier it found not read by the next scan")
  list[#list] = nil -- gone: dropped by the scan, and no group once the kept one runs out
  bomb.get_class_name = function() return nil end
  S.now = 101
  X.scan()
  S.now = 102
  X.scan()
  assert(not has(), "walk: a carrier that is gone still read")
  -- a class with nothing on it WALK_QUIET looks in a row is passed over (no position read), and
  -- looked at again on a probe round
  local reads = 0
  for i = 3, 11 do list[i].get_origin = function() reads = reads + 1 return Vector(0, 0, 0) end end
  U.CFG.WALK_FRAMES, U.CFG.WALK_QUIET, U.CFG.WALK_PROBE = 1, 5, 4
  local none, all9 = false, false
  for i = 1, 9 do -- a round a call
    reads = 0
    S.now = 110 + i
    X.scan()
    if i > 2 then none, all9 = none or reads == 0, all9 or (none and reads == 9) end
  end
  assert(none, "walk: a quiet class still read every round")
  assert(all9, "walk: a quiet class never looked at again on a probe round")
  U.CFG.WALK_PROBE = 20
  S.now, S.next_scan, S.groups, S.list, S.me = 0, 0, {}, {}, nil
  entity_list.get_all = function() return {} end
  print("OK: the walk over every entity is spread over frames")
end
-- the fixtures below swap abilities and units between clock steps shorter than these, and expect
-- an entity seen by the scan it appears in: uncached, and the whole walk each frame, no class passed over
U.CFG.AB_KEEP, U.CFG.UNITS_KEEP, U.CFG.WALK_FRAMES, U.CFG.WALK_QUIET = 0, 0, 1, math.huge

for _, s in ipairs(SPELLS) do s.ui = { Get = function() return true end } end
local spell
for _, s in ipairs(SPELLS) do if s.id == "bebop_exploding_uppercut" then spell = s end end
assert(spell, "entry missing")

-- the values draw.lua reads, exactly as the dump has them: MeleeAttackLength 6 m, MeleeHalfAngle 60
local props = { MeleeAttackLength = "6", MeleeHalfAngle = "60" }
local ability = {
  get_name = function() return "citadel_ability_uppercut" end,
  get_scaled_property = function(_, p) return props[p] end,
  get_cooldown = function() return 0 end,
}
local bebop = {
  valid = function() return true end,
  get_handle = function() return 7 end,
  get_class_name = function() return "C_CitadelPlayerPawn" end,
  get_vdata_class_name = function() return "C_CitadelPlayerPawn" end,
  get_origin = function() return Vector(0, 0, 0) end,
  get_angles = function() return { GetForward = function() return Vector(1, 0, 0) end } end,
  get_ability_by_slot = function() return ability end,
  get_modifiers = function() return {} end,
  get_particles = function() return {} end,
}
S.me = bebop
-- the viewer every early fixture draws for: an enemy of the caster, as only enemy spells draw
local foe = { get_handle = function() return 99 end }
entity_list.get_all = function() return { bebop } end
entity_list.by_handle = function() return bebop end

-- the swing: m_MeleeActivateParticle is on him from t=0 until t=0.5
local SWING = 0.5
bebop.get_particles = function()
  if S.now <= SWING then
    return { { name = "particles/abilities/bebop/bebop_uppercut_activate.vpcf", control_points = {} } }
  end
  return {}
end

local function frame(t)
  S.now, S.rt = t, t
  draws = 0
  X.scan()
  local g
  for _, rec in pairs(S.groups) do if rec.spell == spell then g = rec end end
  if g then
    local ok, err = pcall(D.draw_entity, g, foe)
    assert(ok, "draw error: " .. tostring(err))
  end
  return g, draws
end

local g = frame(0)
assert(g, "no group from the trigger particle")
assert(g.caster == bebop, "group not pinned to the caster")
assert(g.cone_at == 0, "cone_at not stamped: " .. tostring(g.cone_at))
print("t=0.00 cast frame, fan drawn = " .. tostring(draws > 0))
assert(draws > 0, "fan not drawn on the cast frame: Evade loses the wind-up")
local _, d25 = frame(0.25)
print(("t=0.25 fan drawn = %s"):format(tostring(d25 > 0)))
assert(d25 > 0, "fan not drawn at the punch")
-- geometry at the swing: the fan must reach 6 m (MeleeAttackLength) and span 120 degrees
local pts = {}
local ccw = 0 -- triangles reaching the renderer counter-clockwise on screen: their joins show as lines
Render.FilledTriangle = function(tri)
  pts[#pts + 1] = tri[2]; pts[#pts + 1] = tri[3]
  local a, b, c = tri[1], tri[2], tri[3]
  if (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) < 0 then ccw = ccw + 1 end
end
local g2 = frame(0.27)
assert(g2, "group gone before the geometry check")
local maxx, miny, maxy = -math.huge, math.huge, -math.huge
for _, p in ipairs(pts) do
  maxx = math.max(maxx, p.x)
  miny, maxy = math.min(miny, p.y), math.max(maxy, p.y)
end
local reach_m = (maxx - 100) / U.CFG.UNITS_PER_M
-- screen y is the fan's lateral direction for this flat aim; half-width is 6 * tan(60 deg)
local lateral_m = math.max(math.abs(maxy - 100), math.abs(miny - 100)) / U.CFG.UNITS_PER_M
print(("reach = %.2f m, lateral extent = %.2f m, 6 * sin 60 = %.2f, triangles = %d")
  :format(reach_m, lateral_m, 6 * math.sin(math.rad(60)), #pts / 2))
assert(math.abs(reach_m - 6) < 0.01, "reach is not 6 m: " .. reach_m)
assert(math.abs(lateral_m - 6 * math.sin(math.rad(60))) < 0.01, "angle is not 120 degrees: " .. lateral_m)
assert(#pts == 2 * 48, "expected 48 fan triangles: the fan's 24 and its countdown fill's 24")
assert(ccw == 0, ccw .. " fan triangles drawn counter-clockwise")
-- the same swing seen as your own (Debug Mode is on here) and as an ally's: nothing drawn
pts = {}
pcall(D.draw_entity, g2, bebop)
local same_team = HERO_LIB.is_same_team
HERO_LIB.is_same_team = function() return true end
pcall(D.draw_entity, g2, foe)
HERO_LIB.is_same_team = same_team
assert(#pts == 0, "your own or an ally's spell was drawn")
print("OK: only enemy spells draw, Debug Mode or not")

Render.FilledTriangle = function() draws = draws + 1 end
-- the swing particle is still on him at 0.4 s, but the punch has landed: the fan is gone
local _, after = frame(0.4)
print("t=0.40 punch landed, particle still up, fan drawn = " .. tostring(after > 0))
assert(after == 0, "fan still drawn after the punch landed")
local _, late = frame(1.1)
print("t=1.10 past the swing, fan drawn = " .. tostring(late > 0))
assert(late == 0, "fan still drawn after the swing")
print("OK: trigger, 0.2 s delay, ends at the 0.3 s punch, 6 m reach, 120 degree angle")

-- ---- aura tail grace: Return to Shadows' ring must outlive the burst it marks (a 2.8 s channel here) ----
local chain
for _, s in ipairs(SPELLS) do if s.id == "calico_return_to_shadows" then chain = s end end
assert(chain, "Return to Shadows entry missing")
local cprops = { Radius = "7.5", AbilityChannelTime = "2.8" }
local cab = {
  get_name = function() return "ability_nano_shadow_pulse" end,
  get_scaled_property = function(_, p) return cprops[p] end,
  get_cooldown = function() return 0 end,
}
local billyMod = true
local billy = {
  valid = function() return true end,
  get_handle = function() return 8 end,
  get_class_name = function() return "C_CitadelPlayerPawn" end,
  get_vdata_class_name = function() return "C_CitadelPlayerPawn" end,
  get_origin = function() return Vector(0, 0, 0) end,
  get_angles = function() return { GetForward = function() return Vector(1, 0, 0) end } end,
  get_ability_by_slot = function() return cab end,
  get_modifiers = function()
    if billyMod then return { { get_name = function() return "channeling" end } } end
    return {}
  end,
  get_particles = function() return {} end,
}
entity_list.get_all = function() return { billy } end
entity_list.by_handle = function() return billy end
ui.sp_boxes.Get = function() return false end
ui.sp_points.Get = function() return false end
ui.sp_labels.Get = function() return false end
local lines = 0
Render.Line = function() lines = lines + 1 end
S.groups = {}
S.next_scan = 0

local function aura(t)
  S.now, S.rt = t, t
  lines = 0
  X.scan()
  local rec
  local keys = 0
  for k, r in pairs(S.groups) do
    keys = keys + 1
    if r.spell == chain then rec = r end
  end
  print(("  aura t=%.2f groups=%d rec=%s mod_at=%s caster=%s first=%s")
    :format(t, keys, tostring(rec ~= nil), tostring(rec and rec.mod_at), tostring(rec and rec.caster ~= nil), tostring(rec and rec.first)))
  if rec then
    local ok, err = pcall(D.draw_entity, rec, foe)
    assert(ok, "aura draw error: " .. tostring(err))
  end
  return rec, lines
end

-- modifier runs t=0 .. 2.8 (the burst as he returns); sample it like the 0.25 s scan does
for _, t in ipairs({ 0, 0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 2.75, 2.8 }) do
  aura(t)
end
local before = select(2, aura(1.75))
local shown = select(2, aura(1.85))
print(("t=1.75 (before the last second)    ring drawn = %s"):format(tostring(before > 0)))
print(("t=1.85 (in the last second)        ring drawn = %s"):format(tostring(shown > 0)))
assert(before == 0, "ring drawn before the last second")
assert(shown > 0, "ring not drawn in the tail")
billyMod = false
for _, t in ipairs({ 3.05, 3.1, 3.2 }) do aura(t) end
local at_pull = select(2, aura(2.9))
print(("t=2.90 (0.1 s past the burst)      ring drawn = %s"):format(tostring(at_pull > 0)))
assert(at_pull > 0, "ring vanished the moment the burst landed")
local gone = select(2, aura(3.4))
print(("t=3.40                             ring drawn = %s"):format(tostring(gone > 0)))
assert(gone == 0, "ring never cleared")
print("OK: tail holds 0.15 s past the marked moment and clears after")

-- your own hero aims with the camera, not his lagging eye angles or body; others fall back to the body
S.me = bebop
utils = { get_camera_angles = function() return { pitch = 0, yaw = 90 } end }
local f, src = U.aim_dir(bebop)
assert(src == "camera" and math.abs(f.y - 1) < 1e-6, "own aim not from the camera: " .. tostring(src))
S.me = { get_handle = function() return 99 end }
f, src = U.aim_dir(bebop)
assert(src ~= "camera" and math.abs(f.x - 1) < 1e-6, "another hero's aim read the camera")
utils = nil
print("OK: own aim from the camera, others from their own angles")

-- an enemy Celeste whose abilities read as missing casts Radiant Daggers: the tell comes with no
-- entity, only a position at its target, and must still go to her
local daggers
for _, s in ipairs(SPELLS) do if s.id == "celeste_radiant_daggers" then daggers = s end end
assert(daggers, "Radiant Daggers entry missing")
-- a fake hero. origin: function, so a test can move him; mods: function returning modifier names;
-- ability: what every slot reads (nil: his abilities read as missing, like an enemy's can)
local function pawn(h, origin, mods, ability)
  return {
    valid = function() return true end,
    get_handle = function() return h end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = origin,
    get_angles = function() return { GetForward = function() return Vector(0, 1, 0) end } end,
    get_ability_by_slot = function() return ability end,
    get_modifiers = function()
      local out = {}
      for i, n in ipairs(mods and mods() or {}) do out[i] = { get_name = function() return n end } end
      return out
    end,
    get_particles = function() return {} end,
  }
end
local celeste = pawn(9, function() return Vector(1000, 0, 0) end)
celeste._hero_id = 81 -- hero_unicorn.m_HeroID
local far = pawn(10, function() return Vector(0, 0, 0) end)
S.me = far
entity_list.get_all = function() return { far, celeste } end
entity_list.by_handle = function() return nil end
local TELL = "particles/abilities/unicorn/unicorn_daggers_target.vpcf"
local function daggers_group()
  for _, rec in pairs(S.groups) do if rec.spell == daggers then return rec end end
end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 50, 50
X.track_particle({ name = TELL, index = 77 })
X.update_particle({ index = 77, control_point = 0, position = Vector(1010, 20, 60) })
X.scan()
local eg = daggers_group()
assert(eg and eg.owner == celeste, "Radiant Daggers not handed to the enemy Celeste")
print("OK: an ownerless Radiant Daggers tell goes to the hero playing Celeste")

-- point-blank: you stand closer to the tell than she does, but you aren't Celeste, so it still
-- goes to her, not to you (yours would be hidden)
local your_ab = { get_name = function() return "citadel_ability_uppercut" end, get_cooldown = function() return 0 end }
local you = pawn(13, function() return Vector(1015, 25, 30) end, nil, your_ab)
S.me = you
entity_list.get_all = function() return { you, celeste } end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 60, 60
X.track_particle({ name = TELL, index = 78 })
X.update_particle({ index = 78, control_point = 0, position = Vector(1010, 20, 60) })
X.scan()
eg = daggers_group()
assert(eg and eg.owner == celeste, "a point-blank Radiant Daggers tell was handed to you")
S.me = far
print("OK: a point-blank Radiant Daggers tell stays with Celeste, not the closer hero who isn't her")

-- nobody plays Celeste: an ownerless tell has no caster and is dropped, not guessed
S.me = you
entity_list.get_all = function() return { you, far } end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 70, 70
X.track_particle({ name = TELL, index = 79 })
X.update_particle({ index = 79, control_point = 0, position = Vector(1010, 20, 60) })
X.scan()
assert(not daggers_group(), "a Radiant Daggers tell with no Celeste out was handed to someone")
S.me = far
for _, s in ipairs(SPELLS) do
  assert(s.hero_id or s.item, s.id .. ": no hero_id") -- an item is any hero's
  -- an enemy's ability often doesn't read; without a fallback the area shrinks to a default
  assert(not s.radius_prop or s.radius, s.id .. ": radius_prop with no radius fallback")
end
print("OK: no Celeste, no owner; every entry knows its hero's m_HeroID")

-- an enemy whose slots read empty but whose full ability list holds it: its radius is read,
-- upgrades included, not the 8 m fallback
local listed = pawn(15, function() return Vector(0, 0, 0) end)
listed.get_abilities = function()
  return { { get_name = function() return "ability_unicorn_luminousstrike" end,
             get_scaled_property = function(_, p) return p == "ExplosionRadius" and "10" or nil end } }
end
local blast_r = U.ability_value(listed, daggers, daggers.radius_prop, daggers.radius) / U.CFG.UNITS_PER_M
assert(math.abs(blast_r - 10) < 1e-6, "an enemy's listed Radiant Daggers radius not read: " .. blast_r)
print(("OK: an enemy's Radiant Daggers radius is read from his ability list: %.0f m"):format(blast_r))

-- An enemy's items aren't in his ability list, nor is his Radiant Daggers: the game's scaled read for
-- him (items and all) is taken as it is, and with none, Greater Expansion in his inventory widens
-- the 8 m default 30%, beating a Mystic Expansion he also holds
do
local was_utils = utils
local expander = pawn(16, function() return Vector(0, 0, 0) end)
expander.get_abilities = function() return {} end
local items, scaled = {}, nil
expander.has_item_by_id = function(_, t) return items[t] == true end
utils = { subclass_id = function(name) return #name * 1000 + name:byte(-1) end,
  get_scaled_ability_property = function(p, t, prop)
    return p == expander and t == utils.subclass_id(daggers.ability) and prop == "ExplosionRadius" and scaled or nil
  end }
local function blast() return U.ability_value(expander, daggers, daggers.radius_prop, daggers.radius) / U.CFG.UNITS_PER_M end
items[utils.subclass_id("upgrade_tech_range")], items[utils.subclass_id("upgrade_magic_reach")] = true, true
scaled = 10.4
assert(math.abs(blast() - 10.4) < 1e-6, "the game's scaled radius widened again: " .. blast())
scaled = nil
assert(math.abs(blast() - 8 * 1.3) < 1e-6, "Greater Expansion left out of an enemy's Radiant Daggers: " .. blast())
items[utils.subclass_id("upgrade_tech_range")] = nil
assert(math.abs(blast() - 8 * 1.2) < 1e-6, "Mystic Expansion left out of an enemy's Radiant Daggers: " .. blast())
items[utils.subclass_id("upgrade_magic_reach")] = nil
assert(math.abs(blast() - 8) < 1e-6, "an enemy with no Expansion widened: " .. blast())
assert(math.abs(U.ability_value(nil, daggers, daggers.radius_prop, daggers.radius) / U.CFG.UNITS_PER_M - 8) < 1e-6,
  "a spell with no caster was widened")
utils = was_utils
print("OK: an enemy Celeste's Radiant Daggers: the game's read as is, else 8 m +30% Greater / +20% Mystic Expansion")
end

-- the drawing tests below count filled triangles
local fans = 0
Render.FilledTriangle = function() fans = fans + 1 end

-- Seismic Impact: Abrams dives from the air and lands at t=1.0; the crash modifier stays on him
-- until 1.7. The landing marker must show during the dive and be gone once he touches down.
local slam
for _, s in ipairs(SPELLS) do if s.id == "abrams_seismic_impact" then slam = s end end
assert(slam, "Seismic Impact entry missing")
-- hangs at 800 units for 0.2 s, then dives at 1000 u/s and lands at t=1.0
local function abrams_z(t) return t < 0.2 and 800 or math.max(0, 800 - 1000 * (t - 0.2)) end
local abrams = pawn(11, function() return Vector(2000, 0, abrams_z(S.now - 100)) end,
  function() return S.now - 100 <= 1.7 and { slam.modifier } or {} end)
HERO_LIB.is_on_ground = function(e) return e.get_origin().z <= 0 end
trace.line = function(a, b)
  if b.z < 0 then return { fraction = a.z / (a.z - b.z) } end
  return { fraction = 1 }
end
entity_list.get_all = function() return { far, abrams } end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 100, 100
local function slam_at(t)
  local land
  while S.now < 100 + t - 1e-9 do
    S.now = S.now + 1 / 60
    X.scan()
    X.track_projectiles(1 / 60)
  end
  for _, rec in pairs(S.groups) do if rec.spell == slam then land = rec.land end end
  return land
end
local function slam_drawn()
  fans = 0
  for _, rec in pairs(S.groups) do
    if rec.spell == slam then pcall(D.draw_entity, rec, far) end
  end
  return fans > 0
end
assert(slam_at(0.1) == nil and not slam_drawn(), "a guess made while Abrams hangs before the dive")
local mid = slam_at(0.5)
assert(mid and math.abs(mid.x - 2000) < 1 and mid.z < 10, "no landing predicted under Abrams mid-dive")
assert(not slam_drawn(), "marker drawn 0.5 s before impact, outside the 0.3 s window")
assert(slam_at(0.85) and slam_drawn(), "marker not drawn 0.15 s before impact")
assert(slam_at(1.1) == nil, "landing marker still drawn after the slam landed")
assert(slam_at(1.6) == nil, "landing marker came back while the modifier lingers")
print("OK: Seismic Impact's marker shows during the dive and ends on touchdown, not with the modifier")

-- a modifier spell that starts just after a scan is picked up on the next frame, not a scan later
local charge
for _, s in ipairs(SPELLS) do if s.id == "abrams_shoulder_charge" then charge = s end end
assert(charge, "Shoulder Charge entry missing")
local charging = false
local bull = pawn(12, function() return Vector(-2000, 0, 0) end,
  function() return charging and { charge.modifier } or {} end)
entity_list.get_all = function() return { far, bull } end
S.groups, S.next_scan, S.now = {}, 0, 200
X.scan()                                 -- regular scan at 200.000; the next one is due at 200.25
charging, S.now = true, 200 + 3 / 60     -- the charge starts between scans
X.scan()
local key = "abrams_shoulder_charge:mod" .. tostring(bull.get_handle())
assert(S.groups[key], "Shoulder Charge not picked up until the next regular scan")
local due = S.next_scan
S.now = 200 + 4 / 60
X.scan()
assert(S.next_scan == due, "a modifier that stays on forced another early scan")
print("OK: a modifier spell is picked up the frame it starts, and only that frame scans early")

-- Blood Bomb: lobbed at t=0, lands and goes off at t=1.0, when its entity goes. Its group is
-- kept for CLEAR_DELAY after that, but nothing of it may be drawn past the blast.
local bomb_spell
for _, s in ipairs(SPELLS) do if s.id == "ghost_blood_bomb" then bomb_spell = s end end
assert(bomb_spell, "Blood Bomb entry missing")
local geist = pawn(14, function() return Vector(3000, 0, 0) end)
local function bomb_t() return S.now - 300 end
local bomb = {
  m_hOwnerEntity = 14,
  valid = function() return bomb_t() < 1.0 end,
  get_handle = function() return 15 end,
  get_class_name = function() return "C_Projectile_BloodBomb" end,
  get_origin = function()
    local t = bomb_t()
    return Vector(3000 + 600 * t, 0, 200 + 200 * t - 400 * t * t)
  end,
  get_particles = function()
    return { { name = "particles/abilities/ghost/ghost_blood_bomb_projectile.vpcf", control_points = {} } }
  end,
}
entity_list.get_all = function() return { far, geist, bomb } end
entity_list.by_handle = function(h) if h == 14 then return geist end end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 300, 300
local function bomb_at(t)
  while S.now < 300 + t - 1e-9 do
    S.now = S.now + 1 / 60
    X.scan()
    X.track_projectiles(1 / 60)
  end
  local rec
  for _, r in pairs(S.groups) do if r.spell == bomb_spell then rec = r end end
  fans = 0
  if rec then pcall(D.draw_entity, rec, far) end
  return rec, fans > 0
end
local rec_fly, drawn_fly = bomb_at(0.5)
assert(rec_fly and rec_fly.land and drawn_fly, "Blood Bomb landing not drawn mid-flight")
local rec_after, drawn_after = bomb_at(1.1)
assert(rec_after, "group already dropped, so this case doesn't test the kept group")
assert(not drawn_after, "Blood Bomb landing still drawn after the blast")
print("OK: Blood Bomb's landing is drawn in flight and gone the moment the bomb goes off")

-- the landing warning's first position scans at once, so the marker comes with the game's ring
X.track_particle({ name = "particles/abilities/ghost/ghost_blood_bomb_warning.vpcf", index = 301 })
S.next_scan = 999
X.update_particle({ index = 301, control_point = 0, position = Vector(3600, 0, 0) })
assert(S.next_scan == 0, "warning's first position didn't trigger a scan")
S.next_scan = 999
X.update_particle({ index = 301, control_point = 0, position = Vector(3600, 0, 0) })
assert(S.next_scan == 999, "every warning update triggers a scan")
print("OK: a landing warning is placed the frame it gets a position")

-- Abrams' Shoulder Charge also carries modifier_shoulder_charge_buff, which Rising Ram's modifier
-- matched while it was a bare "charge", and wiped Shoulder Charge's lane. As "goatflip/charge" it
-- matches neither your own Abrams nor an enemy whose abilities all read as missing.
local sc, ram
for _, s in ipairs(SPELLS) do
  if s.id == "abrams_shoulder_charge" then sc = s end
  if s.id == "billy_rising_ram" then ram = s end
end
local charge_ab = { get_name = function() return "citadel_ability_bull_charge" end,
  get_scaled_property = function() return nil end, get_cooldown = function() return 0 end }
local function charger(h, readable)
  return pawn(h, function() return Vector(-8000 + 700 * (S.now - 600), h * 1000, 0) end,
    function() return { "modifier_citadel_bull_charging", "modifier_shoulder_charge_buff" } end,
    readable and charge_ab or nil)
end
local own, enemy = charger(31, true), charger(32, false)
trace = { line = function() return { fraction = 1 } end }
entity_list.get_all = function() return { far, own, enemy } end
S.groups, S.events, S.next_scan, S.now, S.rt = {}, {}, 0, 600, 600
for i = 1, 30 do
  S.now = 600 + i / 60
  X.scan()
  X.track_projectiles(1 / 60)
end
local function rec_for(spell, pawn)
  return S.groups[spell.id .. ":mod" .. tostring(pawn.get_handle())]
end
assert(not rec_for(ram, own), "Rising Ram matched on your own Abrams")
assert(rec_for(sc, own) and rec_for(sc, own).path, "own Shoulder Charge has no lane")
assert(not rec_for(ram, enemy), "Rising Ram matched an enemy Abrams' modifier_shoulder_charge_buff")
assert(rec_for(sc, enemy) and rec_for(sc, enemy).path, "the enemy's Shoulder Charge has no lane")
print("OK: Shoulder Charge keeps its lane; Rising Ram's modifier doesn't match Abrams' charge buff")

-- Debug Mode measures a projectile particle's real flight when it is destroyed
local logged = {}
local real_print = print
print = function(s) logged[#logged + 1] = tostring(s) end
S.now = 700
X.track_particle({ name = "particles/abilities/unicorn/unicorn_ball_projectile.vpcf", index = 401 })
X.update_particle({ index = 401, control_point = 0, position = Vector(0, 0, 0) })
S.now = 701
X.update_particle({ index = 401, control_point = 0, position = Vector(2000, 0, 0) })
X.destroy_particle({ index = 401 })
print = real_print
local flight
for _, l in ipairs(logged) do if l:find("Shining Wonder flight", 1, true) then flight = l end end
assert(flight and flight:find("50.8 m in 1.00 s", 1, true), "flight not measured: " .. tostring(flight))
print("OK: " .. flight:gsub("^%[.-%] ", ""))

-- Debug Mode places a bullet spell's skipped effects (here the orb's hover) against the last shot
local orb_spell
for _, s in ipairs(SPELLS) do if s.id == "celeste_shining_wonder" then orb_spell = s end end
orb_spell.ui = { Get = function() return true end }
local cel = pawn(41, function() return Vector(0, 0, 0) end)
local hover_log
local real_print2 = print
print = function(s) if tostring(s):find("unicorn_ball_hover", 1, true) then hover_log = tostring(s) end end
S.now = 800
X.track_bullet({ weapon_name = "ability_unicorn_dazzlingorb", shooter = cel, start_pos = Vector(0, 0, 50),
  direction = Vector(1, 0, 0) })
S.now = 801.2
X.track_particle({ name = "particles/abilities/unicorn/unicorn_ball_hover.vpcf", index = 501 })
X.update_particle({ index = 501, control_point = 0, position = Vector(2362.2, 0, 50) })
print = real_print2
assert(hover_log and hover_log:find("60.0 m from the shot, 1.20 s after", 1, true), "hover not measured: " .. tostring(hover_log))
print("OK: " .. hover_log:gsub("^%[.-%] ", ""))

-- a Shining Wonder shot's lane runs as far as the orb flies, 2 s at 2000 u/s (in game it hit from
-- 66.7 m, past the 22.2 m lane this used to be), not the 15 m bounce radius
local orb_lane
for _, r in pairs(S.groups) do if r.shot and r.spell == orb_spell then orb_lane = r end end
assert(orb_lane and orb_lane.land, "no Shining Wonder lane from the bullet")
local reach = math.sqrt(orb_lane.land.x ^ 2 + orb_lane.land.y ^ 2) / U.CFG.UNITS_PER_M
assert(math.abs(reach - 101.6) < 0.05, ("Shining Wonder lane is %.2f m, not 101.6 m"):format(reach))
print(("OK: Shining Wonder's lane reaches %.1f m"):format(reach))
;(function() -- (its own function: the main chunk is at Lua's 200-locals limit)
  -- Max Distance counts a shot's lane by its nearest point, not its far end: this one starts beside
  -- you and ends 101.6 m off, in range at 50 m
  local me = S.me
  S.me, nums.sp_dist, S.zones = far, 50, {}
  D.draw_entity(orb_lane, far)
  assert(#S.zones > 0, "a Shining Wonder lane beside you dropped for ending past Max Distance")
  -- at 5 m, a lane from 60 m one side of you to 60 m the other, 2 m off, is in range; 20 m off it isn't
  local M = U.CFG.UNITS_PER_M
  local function past(y)
    S.zones = {}
    D.draw_entity(setmetatable({ path = { Vector(-60 * M, y * M, 0), Vector(60 * M, y * M, 0) },
      land = Vector(60 * M, y * M, 0) }, { __index = orb_lane }), far)
    return #S.zones
  end
  nums.sp_dist = 5
  assert(past(2) > 0, "a lane passing 2 m from you dropped at Max Distance 5 m: both its ends are 60 m off")
  assert(past(20) == 0, "a lane passing 20 m from you drawn at Max Distance 5 m")
  S.me, nums.sp_dist = me, 0
  -- wherever the shot starts from, well away from her included, its lane is the whole range: taken
  -- for a bounce and cut to 15 m, it left first shots from 24.8 m undrawn
  X.track_bullet({ weapon_name = "ability_unicorn_dazzlingorb", shooter = cel, start_pos = Vector(400, 0, 50),
    direction = Vector(0, 1, 0) })
  local off
  for _, r in pairs(S.groups) do if r.shot and r.spell == orb_spell and r ~= orb_lane then off = r end end
  assert(off and math.abs(off.land.y / U.CFG.UNITS_PER_M - 101.6) < 0.05, "a Shining Wonder shot starting off her cut short")
  S.zones = {}
end)()
-- ---- a dash shorter than a scan: Leaping Slash must be caught frame by frame ----
local dash
for _, s in ipairs(SPELLS) do if s.id == "calico_leaping_slash" then dash = s end end
assert(dash, "Leaping Slash entry missing")

-- the dump's own numbers: AbilityCastRange 9 m at DashSpeed 2400 u/s is 0.147 s of dash, and the
-- 4 m SlashRadius ring rides on her while it runs
local DASH_M, SLASH_M, SPEED = 9, 4, 2400
local props = { AbilityCastRange = "9", SlashRadius = "4" }
local START_X, START_T = 1000, 0.06
local DURATION = DASH_M * U.CFG.UNITS_PER_M / SPEED

local function hero(h, abil_name, pos)
  local abil = {
    get_name = function() return abil_name end,
    get_scaled_property = function(_, p) return props[p] end,
    get_cooldown = function() return 0 end,
  }
  return {
    valid = function() return true end,
    get_handle = function() return h end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_vdata_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = function() return Vector(pos(), 0, 0) end,
    get_angles = function() return { GetForward = function() return Vector(1, 0, 0) end } end,
    get_ability_by_slot = function(_, slot) return slot == 1 and abil or nil end,
    get_modifiers = function() return {} end,
    get_particles = function() return {} end,
  }
end

-- the dash runs +x from START_X at DashSpeed; the viewer is neither hero, so both are enemies
local x, run_n = START_X, 0
local calico = hero(60, "ability_nano_dash", function() return x end)
local shiv = hero(70, "citadel_ability_shiv_dash", function() return x end)
S.me = shiv
entity_list.get_all = function() return { calico, shiv } end
entity_list.by_handle = function(_, h) return h == 60 and calico or shiv end

-- the slash ring rides on her: count line ends SlashRadius from where she is this frame (the
-- stub puts world (x, 0) at screen (100 + x, 100))
local ring_n = 0
Render.Line = function(a, b)
  for _, p in ipairs({ a, b }) do
    local d = math.sqrt((p.x - 100 - x) ^ 2 + (p.y - 100) ^ 2) / U.CFG.UNITS_PER_M
    if math.abs(d - SLASH_M) < 0.02 then ring_n = ring_n + 1 end
  end
end

-- one 60 fps frame of the real loop: scan (self-gated to SCAN_EVERY), modifier poll, tracking, draw
local function dash_frame(t, hit, abil)
  S.now, S.rt = t, t
  ring_n = 0
  if hit then
    X.track_particle({ name = "particles/abilities/nano/nano_dash_instant.vpcf", entity = calico, index = 9 })
  else
    calico.get_modifiers = function()
      if t < START_T or t >= START_T + DURATION then return {} end
      return { { get_name = function() return abil or "modifier_citadel_shiv_dash" end } }
    end
  end
  X.scan()
  X.track_modifiers()
  X.track_projectiles(1 / 60)
  local rec
  for _, r in pairs(S.list) do if r.spell == dash then rec = r end end
  if rec then
    local ok, err = pcall(D.draw_entity, rec, shiv)
    assert(ok, "dash draw error: " .. tostring(err))
  end
  return rec, ring_n
end

local function dash_run(name, use_particle, abil)
  run_n = run_n + 1
  calico.get_modifiers = function() return {} end
  S.groups, S.list, S.next_scan, S.events = {}, {}, 0, {}
  local seen, drawn, printed, next_scan, held, cleared
  local end_t = START_T + DURATION
  for i = 0, math.floor((end_t + 0.6) * 60) do
    local t = i / 60
    x = START_X + math.max(0, math.min(t - START_T, DURATION)) * SPEED
    if t >= START_T and not printed then
      printed = true
      next_scan = S.next_scan -- what the last frame left: the next scan's time
      print(("  %s: next scan %.3f, dash ends %.3f, ends before it = %s")
        :format(name, next_scan, end_t, tostring(end_t < next_scan)))
    end
    local rec, d = dash_frame(t, use_particle and math.abs(t - START_T) < 0.5 / 60, abil)
    if rec then seen = seen or t end
    -- a full 4 m ring is two strokes of 48 segments; the head and pulse rings are other radii
    local ring = d >= 40 and 1 or 0
    if ring > 0 then drawn = drawn or t end
    if t >= end_t + 0.15 and t <= end_t + 0.2 then held = held or ring end
    if t >= end_t + 0.55 then cleared = cleared or ring end
  end
  return { seen = seen, drawn = drawn, held = held, cleared = cleared }
end

local only = dash_run("modifier only", false)
print(("  modifier only: group at %.3f, ring on her at %.3f"):format(only.seen or -1, only.drawn or -1))
assert(only.seen, "the modifier was never seen: the dash fell between two scans")
assert(only.drawn and only.drawn < START_T + DURATION, "no SlashRadius ring on her during the dash")
print(("  0.15 s after the dash: drawn = %s; 0.55 s after: drawn = %s")
  :format(tostring(only.held > 0), tostring(only.cleared > 0)))
assert(only.held > 0, "ring gone the moment the dash ended")
assert(only.cleared == 0, "ring never cleared")

local fired = dash_run("particle", true)
print(("  particle: group at %.3f (dash starts %.3f), drawn = %s")
  :format(fired.seen or -1, START_T, tostring(fired.drawn ~= nil)))
assert(fired.seen and fired.seen <= START_T + 1 / 60, "the dash particle did not start the track at once")
assert(fired.drawn, "particle track never drew")

-- Shiv's own dash carries the same modifier: the Calico entry must not fire for him
x = START_X
S.groups, S.list, S.next_scan = {}, {}, 0
calico.get_modifiers = function() return {} end
shiv.get_modifiers = function()
  if x > START_X + 9 * 39.37 then return {} end
  return { { get_name = function() return "modifier_citadel_shiv_dash" end } }
end
local shiv_groups = 0
for i = 0, 24 do
  local t = (i + 1) / 60
  S.now, S.rt = t, t
  if i > 0 and i < 9 then x = START_X + i * 40 end
  X.scan()
  X.track_modifiers()
  X.track_projectiles(1 / 60)
  for _, r in pairs(S.list) do if r.spell == dash then shiv_groups = shiv_groups + 1 break end end
end
print(("  Shiv's own dash (same modifier): Calico groups = %d"):format(shiv_groups))
assert(shiv_groups == 0, "the Calico entry fired on Shiv's dash")

-- m_DashModifier is m_bIsHidden: get_modifiers() and the particle both silent, the add-modifier
-- callback alone, tied to the entry by the ability that made it, must start the ring
local function added(abil)
  return { get_name = function() return "modifier_citadel_shiv_dash" end,
           get_ability = function() return { get_name = function() return abil end } end }
end
x = START_X + 100
S.groups, S.list, S.next_scan, S.events = {}, {}, 0, {}
calico.get_modifiers = function() return {} end
shiv.get_modifiers = function() return {} end
S.now, S.rt = 2, 2
X.track_modifier_add(added("citadel_ability_shiv_dash"), shiv)
local shiv_cb = 0
for _, r in pairs(S.groups) do if r.spell == dash then shiv_cb = shiv_cb + 1 end end
assert(shiv_cb == 0, "a modifier from Shiv's own dash started the Calico entry")
X.track_modifier_add(added("citadel_ability_nano_dash"), calico)
local cb_ring = 0
for i = 1, 12 do
  local t = 2 + i / 60
  S.now, S.rt, ring_n = t, t, 0
  X.scan()
  X.track_modifiers()
  X.track_projectiles(1 / 60)
  for _, r in pairs(S.list) do
    if r.spell == dash then assert(pcall(D.draw_entity, r, shiv), "callback dash draw error") end
  end
  if ring_n >= 40 then cb_ring = cb_ring + 1 end
end
print(("  hidden modifier, callback only: ring on her %d of 12 frames"):format(cb_ring))
assert(cb_ring == 12, "the add-modifier callback did not keep the ring on her")
print("OK: dash caught between scans, slash ring on her, clears after, Shiv excluded")

-- ============================================================================
-- full registry coverage. One fixture per entry that must detect and draw the right primitives for
-- its `motion`, and one that must not. Every number comes from the dump (build 6860,
-- %TEMP%\deadlock_dump\data\abilities.vdata, the block and line named beside each entry); world maps
-- to screen 1:1, so each geometry check is made in world units over UNITS_PER_M.
-- ============================================================================

local UPM = U.CFG.UNITS_PER_M
local SPB = 100 -- the screen offset the stub WorldToScreen adds

local REC = { lines = {}, tris = {} }
local function clear_rec() REC.lines, REC.tris = {}, {} end

local function wp(s) return { x = s.x - SPB, y = SPB - s.y, z = s.wz } end
Render.WorldToScreen = function(v)
  local s = Vec2(SPB + (v.x or 0), SPB - (v.y or 0))
  s.wz = v.z
  return s, true
end
Render.Line = function(a, b) REC.lines[#REC.lines + 1] = { wp(a), wp(b) } end
Render.FilledTriangle = function(t) REC.tris[#REC.tris + 1] = { wp(t[1]), wp(t[2]), wp(t[3]) } end
Render.FilledCircle = function() end
Render.Text = function() end

-- the world floor: a segment that crosses z = 0 stops on it, like terrain under a lob
trace = { line = function(a, b)
  if a.z == b.z then return { fraction = 1 } end
  local f = a.z / (a.z - b.z)
  if f < 0 or f > 1 then return { fraction = 1 } end
  return { fraction = f, normal = { x = 0, y = 0, z = 1 } }
end }

-- the player: a pawn with no abilities of its own, so every fixture caster reads as an enemy
local function mkpawn(h, pos, ab, state)
  return {
    valid = function() return true end,
    get_handle = function() return h end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_vdata_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = function() return Vector(pos[1], pos[2], pos[3]) end,
    get_angles = function() return { GetForward = function() return Vector(1, 0, 0) end } end,
    get_ability_by_slot = function(_, slot) return (ab and slot == 1) and ab or nil end,
    get_modifiers = function() return state.mods end,
    get_particles = function()
      local out = {}
      for i, v in ipairs(state.particles) do
        out[i] = type(v) == "table" and v or { name = v, control_points = {} }
      end
      return out
    end,
  }
end

-- a hero with one ability in slot 1 and the dump's properties; `props` are plain numbers the way
-- get_scaled_property returns them, and pos is mutable so a dash can move
local function actor(h, x, y, z, name, props)
  local state = { mods = {}, particles = {}, cast = false }
  local pos = { x, y, z }
  local ab = {
    _state = state,
    get_name = function() return name end,
    get_scaled_property = function(_, p) local v = props[p]; return v and tostring(v) or nil end,
    get_cooldown = function() return 0 end,
  }
  return mkpawn(h, pos, ab, state), state, pos
end

local function mkproj(h, x, y, z, particle, class)
  local state = { mods = {}, particles = {} }
  local pos = { x, y, z }
  local p = mkpawn(h, pos, nil, state)
  p.get_class_name = function() return class or "C_CitadelProjectile" end
  p.get_vdata_class_name = p.get_class_name
  if particle then state.particles[1] = particle end
  return p, state, pos
end

local function mod(name) return { get_name = function() return name end } end

local viewer = mkpawn(900, { 0, -600, 0 }, nil, { mods = {}, particles = {} })

HERO_LIB = {
  is_ability_in_cast_delay = function(ab) return ab ~= nil and ab._state ~= nil and ab._state.cast end,
  is_channeling_ability = function() return false end,
  is_same_team = function() return false end,
  get_hero_id = function(p) return p._hero_id end, -- a fixture hero carries its m_HeroID here
}

local function world(spell, caster, extras)
  local w = { spell = spell, caster = caster, all = { caster }, t = 0 }
  caster._hero_id = spell.hero_id -- the caster plays the spell's hero; extras and the viewer don't
  for _, e in ipairs(extras or {}) do w.all[#w.all + 1] = e end
  w.all[#w.all + 1] = viewer
  entity_list.get_all = function() return w.all end
  entity_list.by_handle = function(_, h)
    for _, e in ipairs(w.all) do if e.get_handle() == h then return e end end
  end
  S.me, S.now, S.rt = viewer, 0, 0
  S.groups, S.list, S.events, S.next_scan = {}, {}, {}, 0
  S.holders, S.near = {}, {}
  return w
end

local function count_groups(spell)
  local n = 0
  for _, r in pairs(S.list) do if r.spell == spell then n = n + 1 end end
  return n
end

local function step(w)
  w.t = w.t + 1 / 60
  S.now, S.rt = w.t, w.t
  clear_rec()
  X.scan()
  X.track_modifiers()
  X.track_projectiles(1 / 60)
  local g
  for _, r in pairs(S.list) do if r.spell == w.spell then g = r end end
  if g then
    local ok, err = pcall(D.draw_entity, g, viewer)
    assert(ok, w.spell.id .. " draw error: " .. tostring(err))
  end
  return g
end

local function run(w, seconds)
  local g
  for _ = 1, math.floor(seconds * 60 + 0.5) do g = step(w) or g end
  return g
end

-- geometry readers ---------------------------------------------------------------------------
-- every fixture runs its lane along +x at y = 0, so a lane point's distance across the lane is its
-- y and its progress along it is its x; a marker's apex sits on the lane, its rim at the radius

local function across(p) return math.abs(p.y) end
local function from(p, cx) return math.sqrt((p.x - cx) ^ 2 + p.y ^ 2) end

local function assert_marker(cx, ground, radius, label)
  local n, off, rim, keep = 0, false, false, {}
  for _, t in ipairs(REC.tris) do
    if from(t[1], cx) < 0.5 * UPM then
      n = n + 1
      -- the disc's rim is at the radius; its countdown disc is inside it, never past it
      for i = 2, 3 do
        local d = from(t[i], cx) / UPM - radius
        if d > 0.02 then off = true end
        if math.abs(d) <= 0.02 then rim = true end
      end
      keep[#keep + 1] = t[1]
    end
  end
  assert(n >= 16, label .. ": marker not drawn at the expected spot (" .. n .. " triangles)")
  assert(rim and not off, label .. ": marker ring radius is not " .. radius .. " m")
  for _, p in ipairs(keep) do
    assert(math.abs(p.z - ground) < 1, label .. ": marker is not on the floor (z " .. p.z .. ")")
  end
end

local function assert_lane(sx, ground, width, range, height, label, slack)
  local pmin, pmax, amax, n = math.huge, 0, 0, 0
  local minz, maxz = math.huge, -math.huge
  for _, t in ipairs(REC.tris) do
    local box = true
    for i = 1, 3 do if across(t[i]) < 1 then box = false end end
    if box then
      n = n + 1
      for i = 1, 3 do
        local p = across(t[i]) / UPM
        pmin, pmax = math.min(pmin, p), math.max(pmax, p)
        amax = math.max(amax, (t[i].x - sx) / UPM)
        minz, maxz = math.min(minz, t[i].z), math.max(maxz, t[i].z)
      end
    end
  end
  assert(n > 20, label .. ": lane box not drawn (" .. n .. " quads)")
  assert(math.abs(pmin - width) < 0.02 and math.abs(pmax - width) < 0.02,
    ("%s: lane half-width %s/%s m, want %s"):format(label, pmin, pmax, width))
  -- range counts from where the sample started, which on a dash is a sample interval in
  local sp = slack or 0.2
  assert(amax > range - 0.2 and amax < range + sp,
    ("%s: lane length %s m, want %s"):format(label, amax, range))
  if height then
    local top, bottom = (maxz - ground) / UPM, (ground - minz) / UPM
    assert(math.abs(top - height) < 0.02, ("%s: box top %s m above the feet, want %s"):format(label, top, height))
    assert(math.abs(bottom - 0.5) < 0.02, ("%s: box bottom %s m under the feet, want 0.5"):format(label, bottom))
  end
end

-- the aura's own ring: its endpoints all sit on the radius, where the head ring sits at 0.8 and the
-- pulse ring wanders out to 1.4, so counting hits at the radius identifies it exactly
local function aura_hits(cx, cy, radius)
  local n = 0
  for _, L in ipairs(REC.lines) do
    for _, p in ipairs(L) do
      if math.abs(math.sqrt((p.x - cx) ^ 2 + (p.y - cy) ^ 2) / UPM - radius) < 0.02 then
        n = n + 1
      end
    end
  end
  return n
end

local function assert_cone(sx, reach, half_deg, label)
  local maxx, lateral, n = -math.huge, 0, 0
  for _, t in ipairs(REC.tris) do
    n = n + 1
    for i = 1, 3 do
      maxx = math.max(maxx, (t[i].x - sx) / UPM)
      lateral = math.max(lateral, across(t[i]) / UPM)
    end
  end
  assert(n > 20, label .. ": fan not drawn")
  assert(math.abs(maxx - reach) < 0.02, ("%s: reach %s m, want %s"):format(label, maxx, reach))
  local want = reach * math.sin(math.rad(half_deg))
  assert(math.abs(lateral - want) < 0.02, ("%s: lateral %s m, want %s"):format(label, lateral, want))
end

-- fixtures ------------------------------------------------------------------------------------

local by_id = {}
for _, s in ipairs(SPELLS) do by_id[s.id] = s end

local FIX = {}

local function entry(id, positive, negative)
  assert(by_id[id], "entry missing: " .. id)
  FIX[#FIX + 1] = { id = id, positive = positive, negative = negative }
end

-- Blood Bomb: arc off the thrown bomb (m_mapProjectileInfos.primary: ability_blood_bomb:55851-55854:
-- m_flSpeed 2000, m_flUpSpeed 0, the projectile particle and its warning particle). Radius 7 m
-- (:55760). The warning's CP0 is the landing spot.
local function blood_bomb_positive(spell)
  local geist = actor(201, 1000, 0, 0, "ability_blood_bomb", { Radius = 7 })
  local bomb, _, pos = mkproj(202, 1400, 0, 400, "particles/abilities/ghost/ghost_blood_bomb_projectile.vpcf")
  local w = world(spell, geist, { bomb })
  -- the bomb names no owner and comes before every hero in the entity list: the scan must have
  -- listed the heroes first, or it asks who plays Geist with none seen yet and drops it
  table.remove(w.all, 2)
  table.insert(w.all, 1, bomb)
  local x, z, vz = 1400, 400, -400
  for _ = 1, 60 do
    x, z, vz = x + 400 / 60, z + vz / 60, vz - 800 / 60
    pos[1], pos[3] = x, z
    local g = step(w)
    if g and g.land and g.land.z < 20 then
      -- analytic landing for v = (400, -400) from 400 u under 800 u/s^2: 0.618 s in, 247 u on;
      -- the prediction steps 0.02 s at a time; measured error is under 0.1 m, so 0.25 m is the bar
      assert(math.abs((g.land.x - 1400 - 247.2) / UPM) < 0.25, "arc landing not where the throw lands")
      assert(math.abs(g.land.z - 4) < 1, "arc landing is not on the floor")
      assert_marker(g.land.x, 4, 7, "blood bomb")
      assert(#REC.lines > 40, "arc path not drawn")
      break
    end
    assert(_ < 60, "blood bomb: no landing predicted")
  end

  -- Its fuse starts when it lands (ArmingDuration 0.8 s, PBF_StartDetonateTimeOnHitWorld). In flight
  -- it blows 0.8 s after the landing, not as it lands: timed to the landing, Counterspell went at
  -- once on a blast a walk or dash got out of. Lying there its area is on it and the time holds;
  -- gone as it blows
  local bomb2, _, pos2 = mkproj(206, 1400, 0, 400, "particles/abilities/ghost/ghost_blood_bomb_projectile.vpcf")
  local w2 = world(spell, actor(205, 1000, 0, 0, "ability_blood_bomb", { Radius = 7 }), { bomb2 })
  local x2, z2, vz2, flew, landed, blast = 1400, 400, -400, false, nil, nil
  for i = 1, 90 do
    if z2 > 0 then
      x2, z2, vz2 = x2 + 400 / 60, math.max(0, z2 + vz2 / 60), vz2 - 800 / 60
      if z2 == 0 then landed = i / 60 end
    end
    pos2[1], pos2[3] = x2, z2
    S.zones = {}
    local g = step(w2)
    local zn = S.zones[1]
    if z2 > 0 and g and g.path then
      flew = true
      assert(zn and math.abs(zn.at - (g.lands_at + 0.8)) < 1e-6, "blood bomb: in flight, not timed 0.8 s past its landing")
      assert(math.abs(g.lands_at - 0.63) < 0.06, ("blood bomb: lands at %.2f s, wanted 0.63"):format(g.lands_at))
    elseif landed and i / 60 > landed + 0.15 then
      assert(zn and not g.path, "blood bomb: no area while it lies there armed")
      assert(math.abs(zn.x - x2) < 1 and math.abs(zn.y) < 1, "blood bomb: its area not on the bomb where it lies")
      blast = blast or zn.at
      assert(zn.at == blast, "blood bomb: its blast time moves while it lies there")
    end
  end
  assert(flew and blast and math.abs(blast - (landed + 0.8)) < 0.08,
    ("blood bomb: blast at %s, landed at %s"):format(tostring(blast), tostring(landed)))
  bomb2.valid = function() return false end
  S.zones = {}
  step(w2)
  assert(#S.zones == 0, "blood bomb: its area still up after it blew")
  -- the entry needs an area up at the end: one more bomb in flight
  local bomb3, _, pos3 = mkproj(207, 1400, 0, 400, "particles/abilities/ghost/ghost_blood_bomb_projectile.vpcf")
  local w3 = world(spell, actor(208, 1000, 0, 0, "ability_blood_bomb", { Radius = 7 }), { bomb3 })
  local g3
  for i = 1, 12 do pos3[1], pos3[3] = 1400 + 400 * i / 60, 400 - 400 * i / 60; g3 = step(w3) end
  -- you under its arc: it touches you and its fuse starts there (PBF_StartDetonateTimeOnHitTarget),
  -- so its area is on you, 0.8 s past reaching you, not where it would have landed
  local k = math.floor(#g3.path / 2)
  local p = g3.path[k]
  S.me = mkpawn(209, { p.x, p.y, p.z - 40 }, nil, { mods = {}, particles = {} })
  S.zones = {}
  g3 = step(w3)
  local zn = S.zones[1]
  -- reached where your body (1 m round) begins, up to 40 u, 0.1 s at its 400 u/s, short of the point over you
  assert(zn and math.abs(zn.x - p.x) < 60 and zn.at < g3.lands_at + 0.8 - 0.05
    and math.abs(zn.at - (S.now + (k - 1) * U.CFG.ARC_DT + 0.8)) < 0.15,
    ("blood bomb: not burst on you in its way, its fuse started there (%s)"):format(zn and
    ("%.0f u short, %.2f s off"):format(p.x - zn.x, zn.at - (S.now + (k - 1) * U.CFG.ARC_DT + 0.8)) or "none"))
  S.me = viewer
end

local function blood_bomb_negative(spell)
  local geist = actor(203, 1000, 0, 0, "ability_blood_bomb", { Radius = 7 })
  local preview = mkproj(204, 1400, 0, 400, "particles/abilities/ghost/ghost_blood_bomb_preview.vpcf")
  local w = world(spell, geist, { preview })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "blood bomb: the preview particle detected")

  -- the explode particle (m_ExplodeParticle, :55905) and the pool it leaves (:55910) keep the
  -- entry's bare particle stem: both must be skipped, not just draw nothing
  for i, name in ipairs({ "particles/abilities/ghost/ghost_blood_bomb_explode.vpcf",
                          "particles/abilities/ghost/ghost_blood_bomb_spilled_blood.vpcf" }) do
    local p = mkproj(210 + i, 9000, 0, 40, name)
    local w2 = world(spell, actor(220 + i, 9000, 0, 0, "ability_blood_bomb", {}), { p })
    X.track_particle({ name = name, entity = p, index = 90 + i })
    X.update_particle({ index = 90 + i, control_point = 0, position = Vector(9000, 0, 40) })
    local drew = 0
    for _ = 1, 20 do step(w2); drew = drew + #REC.tris + #REC.lines end
    assert(count_groups(spell) == 0, "blood bomb: " .. name:match("[^/]+$") .. " answered to the key")
    assert(drew == 0, "blood bomb: " .. name:match("[^/]+$") .. " drew " .. drew .. " primitives")
  end
end

entry("ghost_blood_bomb", blood_bomb_positive, blood_bomb_negative)

-- Malice: line off the knife (m_szBulletTravelTracerParticle, ability_blood_shards:56180), 3500 u/s
-- muzzle speed and 3 s lifetime (:56174-56176), m_flBulletRadius 30 u (:56178) as the half-width.
local function malice_positive(spell)
  local geist = actor(205, 1000, 0, 0, "ability_blood_shards", {})
  local knife, _, pos = mkproj(206, 1200, 0, 100, "particles/abilities/ghost/ghost_blood_shard_dagger.vpcf")
  local w = world(spell, geist, { knife })
  for _ = 1, 20 do step(w); pos[1] = pos[1] + 3500 / 60 end
  assert_lane(1200, 0, 30 / UPM, 266.7, nil, "malice")
end

local function malice_negative(spell)
  local geist = actor(207, 1000, 0, 0, "ability_blood_shards", {})
  local hit = mkproj(208, 1200, 0, 100, "particles/abilities/ghost/ghost_blood_shard_dagger_impact.vpcf")
  local w = world(spell, geist, { hit })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "malice: the impact particle detected")
end

entry("ghost_malice", malice_positive, malice_negative)

-- Shoulder Charge: line off modifier_citadel_bull_charging (m_ModifierBullCharging,
-- citadel_ability_bull_charge:31807), ChargeRadius 2.2 m (:31607) as the half-width.
local function charge_positive(spell)
  local abrams, st, pos = actor(209, 1200, 0, 0, "citadel_ability_bull_charge", {})
  local w = world(spell, abrams)
  st.mods = { mod("modifier_citadel_bull_charging") }
  -- timed at his 700 u/s from his first frames, not the crawl he sets off at
  for _ = 1, 3 do S.zones = {}; step(w) end
  local zn
  for _, z in ipairs(S.zones) do if z.kind == "lane" then zn = z end end
  assert(zn and zn.speed == 700, "shoulder charge: not timed at 700 u/s from the start")
  for _ = 1, 20 do pos[1] = pos[1] + 984 / 60; step(w) end -- 25 m/s
  assert_lane(1200, 0, 2.2, 34, 2.5, "shoulder charge", 1.4)
  -- his drag on you: he has you, the lane is still drawn but no danger (no Counterspell after it),
  -- and stays none once the drag is over and you are thrown, for the rest of this charge
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mod("citadel_ability_bull_charge/modifier_charge_drag_enemy") } end
  S.zones = {}
  step(w)
  viewer.get_modifiers = mods
  assert(#S.zones == 0 and #REC.tris > 0, "shoulder charge: still a danger once it has you")
  for _ = 1, 30 do -- past a scan or two, the drag gone
    pos[1] = pos[1] + 984 / 60
    S.zones = {}
    step(w)
    assert(#S.zones == 0, "shoulder charge: a danger again once the drag was over")
  end
  -- a new charge is a danger again
  local abrams2, st2, pos2 = actor(213, 1200, 0, 0, "citadel_ability_bull_charge", {})
  local w2 = world(spell, abrams2)
  st2.mods = { mod("modifier_citadel_bull_charging") }
  for _ = 1, 5 do pos2[1] = pos2[1] + 984 / 60; step(w2) end
  assert(#S.zones > 0, "shoulder charge: a new charge not a danger after the last one had you")
end

local function charge_negative(spell)
  local victim, vst = actor(210, 1200, 0, 0, nil, {})
  local abrams, st = actor(211, 1200, 200, 0, "citadel_ability_bull_charge", {})
  local w = world(spell, abrams, { victim })
  st.mods = { mod("modifier_citadel_bull_charging") }
  vst.mods = { mod("modifier_citadel_bull_charging") } -- the victim carries it but not the ability
  for _ = 1, 10 do step(w) end
  local n = 0
  for _, r in pairs(S.list) do if r.spell == spell then n = n + 1 end end
  assert(n == 1, "shoulder charge: the victim's copy made its own group (" .. n .. ")")
end

entry("abrams_shoulder_charge", charge_positive, charge_negative)

-- Dust Devil: line off modifier_mirage_tornado_aura on Mirage, Radius 4 m as the half-width,
-- AbilityCastRange 20 m at TornadoSpeed 945 u/s
entry("mirage_dust_devil", function(spell)
  local mirage, st, pos = actor(430, 1200, 0, 0, "mirage_tornado", { AbilityCastRange = 20 })
  local w = world(spell, mirage)
  st.mods = { mod("mirage_tornado/modifier_mirage_tornado_aura") } -- as it read in game
  for _ = 1, 20 do pos[1] = pos[1] + 945 / 60; step(w) end
  assert_lane(1200, 0, 4, 20, 2.5, "dust devil", 1.4)
end, function(spell)
  -- the lifted victim wears the aura's copy, and has no tornado of his own
  local victim, vst = actor(431, 1200, 0, 0, nil, {})
  local mirage = actor(432, 1200, 200, 0, "mirage_tornado", {})
  vst.mods = { mod("mirage_tornado/modifier_mirage_tornado_aura_apply") }
  run(world(spell, mirage, { victim }), 0.4)
  assert(count_groups(spell) == 0, "dust devil: a victim's lift taken for the tornado")
end)

-- Seismic Impact: arc off modifier_citadel_bull_leap_boosting_crash (m_CrashModifier,
-- citadel_ability_bull_leap:32581), gravity_scale 0 so the slam is straight down, ImpactRadius 9 m
-- (:32367). land_window 0.3: nothing is drawn until the slam is that close, so the dive runs on
-- until it is.
local function leap_positive(spell)
  local abrams, st, pos = actor(212, 1600, 0, 800, "citadel_ability_bull_leap", { ImpactRadius = 9 })
  local w = world(spell, abrams)
  st.mods = { mod("modifier_citadel_bull_leap_boosting_crash") }
  local i, vz, g = 0, 0, nil
  for _ = 1, 80 do
    i = i + 1
    if i > 6 then vz = -1000 end -- the hover before the slam
    pos[3] = pos[3] + vz / 60
    g = step(w) or g
    if g and g.land and g.land.z < 20 and pos[3] < 0.25 * 1000 then break end
  end
  assert(g and g.land, "seismic impact: no landing predicted")
  assert(math.abs(g.land.x - 1600) < 2 and math.abs(g.land.y) < 2, "the dive did not land straight below")
  assert_marker(1600, 4, 9, "seismic impact")
end

local function leap_negative(spell)
  local abrams = actor(213, 1600, 0, 800, "citadel_ability_bull_leap", { ImpactRadius = 9 })
  local victim, vst = actor(214, 1600, 200, 0, nil, {})
  local w = world(spell, abrams, { victim })
  vst.mods = { mod("modifier_citadel_bull_leap_boosting_crash") }
  run(w, 0.5)
  assert(count_groups(spell) == 0, "seismic impact: the victim's modifier detected")
end

entry("abrams_seismic_impact", leap_positive, leap_negative)

-- Flawless Advance: line off the recast modifier (m_UIRecastModifier, ability_fencer_lunge:272515)
-- with min_speed 20, lane half-width SlashRadius 1.6 m (:272170), lunge DashSpeed 1100 u/s (:272055).
-- Its reach: AttackDashRange 3 m (:272077), SlashLength 13 m (:272180) from there and the stab's
-- round tip, 1.6 m: 17.6 m. At 13 m it hit from past the lane's end, 10 casts of 19.
local function lunge_positive(spell)
  -- The charge: his dash trail comes as he starts to charge, up to 1.45 s before he lets go. The
  -- lane is drawn along his aim from then with no hit time, and from 0.6 s in, when he can let go
  -- any moment, it is urgent. His own dash on the press, at lunge speed, doesn't end it: taken for
  -- the lunge it took the lane away 0.3 s in. It is still up 1.45 s in: it ran out at 1.2, and the
  -- replay's hit landed in the gap. His attack clip ends it: then the lunge's own lane, timed now;
  -- and after the lunge nothing comes back
  local apollo2, _, pos2 = actor(219, 4000, 0, 0, "ability_fencer_lunge", { SlashLength = 13, SlashRadius = 1.6, AttackDashRange = 3 })
  local w2 = world(spell, apollo2)
  step(w2)
  -- a clip with no name is no tell: this entry has no `charge_anim`, and nil matched nil
  X.track_animation(apollo2, { duration = 1 })
  local nameless = S.groups[spell.id .. ":mod" .. tostring(apollo2:get_handle())]
  assert(not (nameless and nameless.charge_at), "flawless advance: a nameless clip started its charge")
  X.track_particle({ name = "particles/abilities/fencer/fencer_lunge_dash.vpcf", entity = apollo2, index = 9219 })
  local function lane()
    for _, z in ipairs(S.zones) do if z.kind == "lane" then return z end end
  end
  local charged = S.now
  for i = 1, 87 do -- 1.45 s of charging
    if i > 15 and i <= 21 then pos2[1] = pos2[1] + 1100 / 60 end -- his dash on the press
    S.zones = {}
    step(w2)
    local z = lane()
    assert(i < 3 or z, "flawless advance: no lane " .. i .. " frames into the charge")
    assert(not z or not (z.speed or z.delay or z.at), "flawless advance: the charge given a hit time")
    assert(not z or (z.urgent == true) == (S.now >= charged + 0.6),
      ("flawless advance: urgent %s, %.2f s into the charge"):format(tostring(z and z.urgent), S.now - charged))
  end
  assert_lane(pos2[1], 0, 1.6, 17.6, 2.5, "flawless advance charge", 1.6)
  -- He lets go: the stab lands 0.1 s after his attack clip, all along the lane, so the lane stays
  -- on his aim, timed to that and open to Counterspell. The in-air clip that follows as the lunge
  -- lifts him is the same release, and on its own ends the charge too. Once the stab has landed
  -- nothing is left, though he still moves at lunge speed: timed by his speed, that lane had Evade
  -- dash from a stab already over
  local let_go = S.now
  X.track_animation(apollo2, { name = "ability_lunge_attack_n", duration = 1 })
  for _ = 1, 3 do pos2[1] = pos2[1] + 2200 / 60; S.zones = {}; step(w2) end
  X.track_animation(apollo2, { name = "ability_lunge_in_air_attack_n_down", duration = 1 })
  S.zones = {}
  step(w2)
  local zn = lane()
  assert(zn and zn.at and math.abs(zn.at - let_go - 0.1) < 1e-6 and not zn.speed and not zn.urgent,
    "flawless advance: let go, the stab not timed 0.1 s from his clip")
  assert(("ability_lunge_in_air_attack_n_down"):find(spell.release_anim), "flawless advance: his in-air clip ends no charge")
  for _ = 1, 8 do pos2[1] = pos2[1] + 2200 / 60; S.zones = {}; step(w2) end
  assert(not lane(), "flawless advance: a lane left after the stab had landed")
  for _ = 1, 12 do S.zones = {}; step(w2) end
  assert(#REC.tris == 0 and not lane(), "flawless advance: the charge's lane came back after the lunge")

  local apollo, st, pos = actor(215, 2000, 0, 0, "ability_fencer_lunge", { SlashLength = 13, SlashRadius = 1.6, AttackDashRange = 3 })
  local w = world(spell, apollo)
  st.mods = { mod("modifier_base_uirecast") }
  for _ = 1, 20 do pos[1] = pos[1] + 1100 / 60; step(w) end
  assert_lane(2000, 0, 1.6, 17.6, 2.5, "flawless advance", 1.6)
  -- the lunge is over and he stands in the 5 s recast window (RecastTime :272190), modifier still
  -- on: the lane clears within a velocity sample or two, not with the window
  for _ = 1, 9 do step(w) end
  assert(#REC.tris == 0, "flawless advance: the lane stayed drawn after the lunge stopped")

end

local function lunge_negative(spell)
  -- uirecast is also the recast window of Disengaging Sigil, and it covers the walk before the
  -- lunge: at walking speed (8.8 m/s, under the 20 m/s floor) nothing is drawn
  local victim, vst = actor(216, 2000, 200, 0, nil, {})
  vst.mods = { mod("modifier_base_uirecast") }
  local w = world(spell, actor(217, 2000, 0, 0, "ability_fencer_lunge", {}), { victim })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "flawless advance: the victim's modifier detected")

  local apollo, st, pos = actor(218, 2000, 0, 0, "ability_fencer_lunge", { SlashLength = 13, SlashRadius = 1.6, AttackDashRange = 3 })
  local w2 = world(spell, apollo)
  st.mods = { mod("modifier_base_uirecast") }
  for _ = 1, 40 do pos[1] = pos[1] - 8.8 * UPM / 60; step(w2) end
  assert(#REC.tris == 0, "flawless advance: a lane drawn while he walks in the recast window")

  -- the recast window opens with him standing still, facing you 5 m off (he threw his Sigil):
  -- no lane in any frame, the ones before the first velocity sample included, where a timed lane
  -- had Evade spend Counterspell
  local still, sst = actor(321, -200, -600, 0, "ability_fencer_lunge", { SlashLength = 13, SlashRadius = 1.6, AttackDashRange = 3 })
  local w3 = world(spell, still)
  step(w3)
  sst.mods = { mod("modifier_base_uirecast") }
  for _ = 1, 12 do
    S.zones = {}
    step(w3)
    assert(#S.zones == 0, "flawless advance: a lane as he stands in a recast window")
  end
end

entry("apollo_sword_charge", lunge_positive, lunge_negative)

-- Itani Lo Sahn: line while the 1.5 s wind-up (AbilityCastDelay, ability_fencer_ultimate:272574,
-- with m_AutoCastDelayModifier :273066) is up, aimed where he looks; DashRange 27 m (:272670),
-- height 7.5 m.
local function fencer_ult_positive(spell)
  local apollo, st = actor(217, 2400, 0, 0, "ability_fencer_ultimate", { DashRange = 27 })
  local w = world(spell, apollo)
  st.mods = { mod("fencer_ult_cast_delay") }
  for _ = 1, 20 do step(w) end
  assert_lane(2400, 0, 7, 27, 7.5, "itani lo sahn")
end

local function fencer_ult_negative(spell)
  local victim, vst = actor(218, 2400, 200, 0, nil, {})
  local w = world(spell, actor(219, 2400, 0, 0, "ability_fencer_ultimate", {}), { victim })
  vst.mods = { mod("fencer_ult_cast_delay") }
  run(w, 0.4)
  assert(count_groups(spell) == 0, "itani lo sahn: the victim's modifier detected")
end

entry("apollo_ultimate", fencer_ult_positive, fencer_ult_negative)

-- Exploding Uppercut: cone off m_MeleeActivateParticle (citadel_ability_uppercut:34991).
-- MeleeAttackLength 6 m (:34469), MeleeHalfAngle 60 (:34465) is half of the 120 degree fan.
local function uppercut_positive(spell)
  local bebop, st = actor(220, 2800, 0, 0, "citadel_ability_uppercut",
    { MeleeAttackLength = 6, MeleeHalfAngle = 60 })
  local w = world(spell, bebop)
  st.particles = { "particles/abilities/bebop/bebop_uppercut_activate.vpcf" }
  for _ = 1, 15 do step(w) end -- inside the 0.3 s cone_time
  assert_cone(2800, 6, 60, "exploding uppercut")
  -- back-to-back swings: the first swing's particle is still alive (and its event kept) when the
  -- second one starts 1 s later. The second swing gets its own 0.2-0.3 s window
  local bebop2 = actor(223, 3200, 0, 0, "citadel_ability_uppercut", { MeleeAttackLength = 6, MeleeHalfAngle = 60 })
  local w2 = world(spell, bebop2)
  local swing = "particles/abilities/bebop/bebop_uppercut_activate.vpcf"
  local function frame(idx_list)
    for _, i in ipairs(idx_list) do X.update_particle({ index = i, control_point = 0, position = Vector(3200, 0, 0) }) end
    step(w2)
  end
  X.track_particle({ name = swing, entity = bebop2, index = 81 })
  for _ = 1, 60 do frame({ 81 }) end
  X.track_particle({ name = swing, entity = bebop2, index = 82 })
  for _ = 1, 15 do frame({ 81, 82 }) end -- 0.25 s into the second swing
  assert(#REC.tris > 0, "exploding uppercut: a second swing 1 s after the first drew no fan")
  assert_cone(3200, 6, 60, "exploding uppercut, second swing")
end

local function uppercut_negative(spell)
  local victim, vst = actor(221, 2800, 0, 0, nil, {})
  local w = world(spell, actor(222, 2800, 200, 0, "citadel_ability_uppercut", {}), { victim })
  vst.particles = { "particles/abilities/bebop/bebop_uppercut_activate.vpcf" } -- a pawn without it
  run(w, 0.5)
  assert(count_groups(spell) == 0, "exploding uppercut: a victim holding the swing particle detected")
end

entry("bebop_exploding_uppercut", uppercut_positive, uppercut_negative)

-- Grapple Arm: line off the bullet (m_szBulletTravelTracerParticle, citadel_ability_hook:36243),
-- m_flBulletRadius 33 u (:36241) half-width, AbilityCastRange 30 m (:36057).
local function hook_positive(spell)
  local bebop = actor(223, 3200, 0, 0, "citadel_ability_hook", { AbilityCastRange = 30 })
  local w = world(spell, bebop)
  X.track_bullet({ weapon_name = "citadel_ability_hook", shooter = bebop,
    start_pos = Vector(3200, 0, 100), direction = Vector(1, 0, 0) })
  clear_rec()
  local g
  for _, r in pairs(S.list) do if r.spell == spell then g = r end end
  assert(g, "grapple arm: the bullet made no shot group")
  D.draw_entity(g, viewer)
  assert_lane(3200, 0, 33 / UPM, 30, nil, "grapple arm")
end

local function hook_negative(spell)
  local bebop = actor(224, 3200, 0, 0, "citadel_ability_hook", {})
  local w = world(spell, bebop)
  bebop.get_particles = function()
    return { { name = "particles/abilities/bebop/bebop_hook_precast.vpcf", control_points = {} } }
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "grapple arm: the precast particle detected")
end

entry("bebop_hook", hook_positive, hook_negative)

-- Bashdown: arc off m_BatChargingEffect on Billy (ability_punkgoat_ult:173713, follow_caster),
-- gravity_scale 0 for the driven dive, AbilityCastRange 4 m (:173241).
local function bashdown_positive(spell)
  local billy, st, pos = actor(225, 3600, 0, 600, "ability_punkgoat_ult", { AbilityCastRange = 4 })
  local w = world(spell, billy)
  st.particles = { "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf" }
  local i, vz, g = 0, 0, nil
  for _ = 1, 80 do
    i = i + 1
    if i > 6 then vz = -1000 end
    pos[3] = pos[3] + vz / 60
    g = step(w) or g
    if g and g.land and g.land.z < 20 then break end
  end
  assert(g and g.land, "bashdown: no landing predicted")
  assert(math.abs(g.land.x - 3600) < 2, "the dive did not land straight below Billy")
  -- the slam sits PlaceDistanceInFrontOfCaster 6.2 m (:punkgoat_ult) in front of where he comes
  -- down, along his facing (+x here), not under him
  assert_marker(3600 + 6.2 * UPM, 4, 4, "bashdown")
  -- turned to face +y, the slam goes 6.2 m along +y instead
  local turned, tst, tpos = actor(224, 3600, 0, 600, "ability_punkgoat_ult", { AbilityCastRange = 4 })
  turned.get_angles = function() return { GetForward = function() return Vector(0, 1, 0) end } end
  local wt = world(spell, turned)
  tst.particles = { "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf" }
  for _ = 1, 30 do
    tpos[3] = math.max(0, tpos[3] - 1000 / 60)
    step(wt)
  end
  local apex
  for _, t in ipairs(REC.tris) do
    if math.abs(t[1].x - 3600) < 0.5 * UPM and math.abs(t[1].y - 6.2 * UPM) < 0.5 * UPM then apex = t[1] end
  end
  assert(apex, "bashdown: the slam did not follow Billy's facing to +y")
  -- the bat particle with no entity, and his hero id doesn't read: he still owns it, as the one
  -- hero holding ability_punkgoat_ult
  local billy2 = actor(229, 3800, 0, 600, "ability_punkgoat_ult", { AbilityCastRange = 4 })
  local w2 = world(spell, billy2)
  billy2._hero_id = 0
  step(w2) -- the first scan lists who holds what
  X.track_particle({ name = "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf", index = 61 })
  X.update_particle({ index = 61, control_point = 0, position = Vector(3800, 0, 600) })
  local g2
  for _ = 1, 3 do g2 = step(w2) or g2 end
  assert(g2 and g2.owner == billy2, "bashdown: an ownerless bat particle lost Billy when his hero id didn't read")
  -- an enemy Billy as the game shows him: every slot reads empty and his hero id doesn't read.
  -- The bat effect on him is his own cast, not an on-hit effect on a victim
  for _, id in ipairs({ 0, 72 }) do
    local est = { mods = {}, particles = { "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf" } }
    local epos = { 4000, 0, 600 }
    local enemy = mkpawn(230 + id, epos, nil, est)
    local w3 = world(spell, enemy)
    enemy._hero_id = id
    local g3
    for _ = 1, 30 do
      epos[3] = math.max(0, epos[3] - 1000 / 60)
      g3 = step(w3) or g3
    end
    assert(g3 and g3.owner == enemy, "bashdown: an enemy Billy's own bat effect was dropped (hero id " .. id .. ")")
    assert_marker(4000 + 6.2 * UPM, 4, 4, "bashdown on an enemy Billy (hero id " .. id .. ")")
  end
end

local function bashdown_negative(spell)
  local victim, vst = actor(226, 3600, 0, 600, nil, {})
  local w = world(spell, actor(227, 3600, 200, 0, "ability_punkgoat_ult", {}), { victim })
  vst.particles = { "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf" }
  run(w, 0.5)
  assert(count_groups(spell) == 0, "bashdown: the bat effect on a victim detected")
  -- a victim whose abilities read empty, like an enemy's, but whose hero id reads as Abrams (6)
  local est = { mods = {}, particles = { "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf" } }
  local abrams = mkpawn(228, { 3600, 0, 600 }, nil, est)
  abrams._hero_id = 6
  local w2 = world(spell, actor(229, 3600, 200, 0, "ability_punkgoat_ult", {}), { abrams })
  run(w2, 0.5)
  assert(count_groups(spell) == 0, "bashdown: the bat effect on an Abrams whose abilities don't read detected")
  -- Billy's own bat effect next to a Lady Geist on-hit effect listed first: the hit effect is
  -- skipped, Bashdown is still found, and Geist's point doesn't join Bashdown's group
  local billy, st = actor(231, 3600, 0, 600, "ability_punkgoat_ult", { AbilityCastRange = 4 })
  local w3 = world(spell, billy)
  st.particles = {
    { name = "particles/abilities/ghost/ghost_blood_bomb_hit.vpcf",
      control_points = { { cp = 0, origin = Vector(3600, 0, 650) } } },
    { name = "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf",
      control_points = { { cp = 0, origin = Vector(3600, 0, 600) } } },
  }
  local g3 = step(w3)
  assert(g3 and g3.owner == billy, "bashdown: lost when a Geist hit effect was listed first on Billy")
  for _, p in ipairs(g3.particles) do
    assert(not p.name:find("ghost", 1, true), "bashdown: a Geist hit effect joined Bashdown's group")
  end

  -- Timed by its fuse, 0.5 s from the bat effect, not by his fall (a 0.02 s guess while he stands,
  -- which had Evade give up at the cast). Its wave: an 8 m ring (WaveEndRadius) round the 4 m slam,
  -- at its edge wave_time 0.5 s after it. Then the slam: the bat effect, seen as a particle event
  -- on Billy, is destroyed. The slam's area goes within a scan, not for the 1 s its dead event is
  -- kept plus CLEAR_DELAY; the ring stays where it landed until the wave has passed
  local done, _, dpos = actor(325, 3600, 0, 600, "ability_punkgoat_ult", { AbilityCastRange = 4, WaveEndRadius = 8 })
  local w4 = world(spell, done)
  step(w4)
  X.track_particle({ name = "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf", entity = done, index = 70 })
  X.update_particle({ index = 70, control_point = 0, position = Vector(3600, 0, 600) })
  local g4, slam, wave
  for i = 1, 28 do
    dpos[3] = math.max(0, dpos[3] - 1000 / 60)
    S.zones = {}
    g4 = step(w4) or g4
    slam, wave = nil, nil
    for _, z in ipairs(S.zones) do if z.grow then wave = z else slam = z end end
    assert(i < 6 or slam and math.abs(slam.at - (g4.first + 0.5)) < 1e-6, -- its first velocity sample takes 0.05 s
      "bashdown: the slam not timed to its fuse (frame " .. i .. ")")
  end
  assert(slam and wave, "bashdown: no slam area and wave ring from the bat effect's particle event")
  assert(math.abs(slam.r - 4 * UPM) < 1 and math.abs(wave.r - 8 * UPM) < 1, "bashdown: slam 4 m, wave 8 m")
  assert(math.abs(wave.at - slam.at - 0.5) < 1e-6 and wave.x == slam.x and wave.y == slam.y,
    "bashdown: the wave not at its edge 0.5 s after the slam, round the slam")
  X.destroy_particle({ index = 70 })
  for i = 1, 60 do
    -- another spell, of danger 5, drawn before it each frame: the wave keeps Bashdown's own level
    pcall(D.draw_entity, { spell = by_id["lash_death_slam"], owner = done, caster = done, first = S.now }, viewer)
    S.zones = {}
    step(w4)
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    for _, z in ipairs(S.zones) do
      assert(z.danger == (spell.danger or 1) and spell.danger ~= 5, "bashdown: its area given the danger level of the spell drawn before it")
      assert(i <= 16 or z.grow, "bashdown: its slam area still up " .. i .. " frames after the bat effect ended")
      assert(not z.grow or z.x == wave.x and z.y == wave.y, "bashdown: the wave ring moved after the slam")
    end
    assert(S.now > wave.at or #S.zones > 0, "bashdown: the wave ring gone before the wave was at its edge")
    assert(S.now < wave.at + 0.2 or #S.zones == 0, "bashdown: the wave ring still up after the wave passed")
  end
  -- cast again 1.6 s after the last one began, while its group is still kept (its event 1 s past
  -- the slam, the group CLEAR_DELAY more): the new cast runs its own fuse. On the old start it was
  -- past its fuse from the first frame and never drawn: 3 of 13 casts in game (2026-11-09), the
  -- ones under 2 s after the cast before
  for _ = 1, 6 do step(w4) end
  dpos[3] = 600
  X.track_particle({ name = "particles/abilities/punkgoat/punkgoat_bashdown_bat.vpcf", entity = done, index = 71 })
  X.update_particle({ index = 71, control_point = 0, position = Vector(3600, 0, 600) })
  local recast = S.now
  for _ = 1, 8 do dpos[3] = math.max(0, dpos[3] - 1000 / 60); S.zones = {}; step(w4) end
  slam = nil
  for _, z in ipairs(S.zones) do if not z.grow then slam = z end end
  assert(slam and math.abs(slam.at - (recast + 0.5)) < 1e-6,
    "bashdown: cast again inside the 2 s its last group is kept, not timed from its own start")
end

entry("billy_bashdown", bashdown_positive, bashdown_negative)

-- Rising Ram: line off the "charge" modifier (m_Charging, ability_punkgoat_goatflip:173105) at
-- ChargeSpeed 1200 u/s, ChargeRadius 2.54 m (:172700) half-width, 0.3 s of charge = 9 m
-- (:172588 AbilityDuration).
local function ram_positive(spell)
  local billy, st, pos = actor(228, 4000, 0, 0, "ability_punkgoat_goatflip", { ChargeRadius = 2.54 })
  local w = world(spell, billy)
  st.mods = { mod("ability_punkgoat_goatflip/charge") } -- as it reads in game
  for _ = 1, 20 do pos[1] = pos[1] + 1200 / 60; step(w) end -- 30.5 m/s, over min_speed 25
  assert_lane(4000, 0, 2.54, 9, 2.5, "rising ram", 1.7)

  -- the wind-up: his ram clip starts 0.33 s before he moves (AbilityCastDelay 0.35 s, which an
  -- enemy's client never shows). The lane is drawn along his aim from the clip, timed to the ram
  -- leaving 0.35 s in at ChargeSpeed; another clip starts nothing; then the ram's own lane, timed now
  local billy3, st3, pos3 = actor(233, 4000, 0, 0, "ability_punkgoat_goatflip", { ChargeRadius = 2.54 })
  local w3 = world(spell, billy3)
  step(w3)
  local function lane()
    for _, z in ipairs(S.zones) do if z.kind == "lane" then return z end end
  end
  X.track_animation(billy3, { name = "ability_goat_ram_end", duration = 0.67 })
  S.zones = {}
  step(w3)
  assert(not lane(), "rising ram: a lane from a clip that isn't his wind-up")
  X.track_animation(billy3, { name = "ability_goat_ram_intro", duration = 0.5 })
  local wound = S.now
  for _ = 1, 18 do -- 0.3 s of winding up, standing
    S.zones = {}
    step(w3)
    local z = lane()
    assert(not z or z.delay and math.abs(z.delay - (wound + 0.35 - S.now)) < 1e-6 and z.speed == 1200,
      "rising ram: the wind-up not timed to the ram leaving")
  end
  assert(lane(), "rising ram: no lane while he winds up")
  assert_lane(4000, 0, 2.54, 9, 2.5, "rising ram wind-up", 1.7)
  st3.mods = { mod("ability_punkgoat_goatflip/charge") }
  for _ = 1, 8 do pos3[1] = pos3[1] + 1200 / 60; S.zones = {}; step(w3) end
  local zr = lane()
  assert(zr and zr.speed and (zr.delay or 0) == 0, "rising ram: the ram's own lane not timed now")

  -- mid-ram the lane starts on him every frame, also the two in three between velocity samples
  local billy2, st2, pos2 = actor(232, 4000, 0, 0, "ability_punkgoat_goatflip", { ChargeRadius = 2.54 })
  local w2 = world(spell, billy2)
  st2.mods = { mod("ability_punkgoat_goatflip/charge") }
  for i = 1, 12 do
    pos2[1] = pos2[1] + 1200 / 60
    step(w2)
    if i > 6 then
      local back = math.huge
      for _, t in ipairs(REC.tris) do for k = 1, 3 do back = math.min(back, t[k].x) end end
      assert(math.abs(back - pos2[1]) < 1,
        ("rising ram: lane starts at %.0f, he is at %.0f (frame %d)"):format(back, pos2[1], i))
    end
  end
end

local function ram_negative(spell)
  -- "charge" is a substring of about 20 other modifiers: a pawn without the ability carrying one
  -- is an on-hit victim and must not fill the entry
  local victim, vst = actor(229, 4000, 0, 0, nil, {})
  vst.mods = { mod("modifier_melee_charge") }
  local w = world(spell, actor(230, 4000, 0, 0, "ability_punkgoat_goatflip", {}), { victim })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "rising ram: a victim's melee charge detected")

  -- and under the 25 m/s floor a walk with his charge modifier on him draws nothing
  local billy, st, pos = actor(231, 4000, 0, 0, "ability_punkgoat_goatflip", { ChargeRadius = 2.54 })
  local w2 = world(spell, billy)
  st.mods = { mod("ability_punkgoat_goatflip/charge") }
  for _ = 1, 40 do pos[1] = pos[1] - 8.8 * UPM / 60; step(w2) end
  assert(#REC.tris == 0, "rising ram: a lane drawn while he walks")

  -- nor in the first frames a "charge" modifier is on him standing still (a heavy melee's
  -- modifier_melee_charge), before any speed is measured
  local still, sst = actor(322, -200, -600, 0, "ability_punkgoat_goatflip", { ChargeRadius = 2.54 })
  local w3 = world(spell, still)
  step(w3)
  sst.mods = { mod("modifier_melee_charge") }
  for _ = 1, 12 do
    S.zones = {}
    step(w3)
    assert(#S.zones == 0, "rising ram: a lane as he stands with a melee charge on him")
  end
end

entry("billy_rising_ram", ram_positive, ram_negative)

-- Chain Gang: cast at you while its chain is on you ("ability_punkgoat_tether/tether") and
-- waiting_for_pull on Billy (m_WaitingToPullModifier, ability_punkgoat_tether:172415), timed to the
-- pull AbilityDuration 2.8 s (:171907) after his modifier is first seen. No area: once chained no
-- spot is out of the pull, and Evade walked out of the ring this used to draw and was pulled anyway
local function chain_positive(spell)
  local billy, st = actor(230, 4400, 0, 0, "ability_punkgoat_tether", { AbilityCastRange = 12 })
  local w = world(spell, billy)
  st.mods = { mod("ability_punkgoat_tether/waiting_for_pull") }
  local g = run(w, 0.2) -- its chain is still on its way to you
  assert(g, "chain gang: no group")
  S.zones = {}
  step(w)
  assert(#S.zones == 0, "chain gang: drawn before you are chained")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mod("ability_punkgoat_tether/tether") } end
  S.zones = {}
  step(w)
  local z = S.zones[1]
  assert(#S.zones == 1 and z.kind == "target" and math.abs(z.at - (g.first + 2.8)) < 1e-6,
    "chain gang: not cast at you, timed to the pull, while you are chained")
  -- the chain breaks (no line of sight): no longer cast at you; chained again, it is
  viewer.get_modifiers = mods
  S.zones = {}
  step(w)
  assert(#S.zones == 0, "chain gang: still cast at you after the chain broke")
  viewer.get_modifiers = function() return { mod("ability_punkgoat_tether/tether") } end
  step(w)
  viewer.get_modifiers = mods
end

local function chain_negative(spell)
  local victim, vst = actor(232, 4400, 0, 0, nil, {})
  local w = world(spell, actor(233, 4400, 0, 0, "ability_punkgoat_tether", {}), { victim })
  vst.mods = { mod("waiting_for_pull") }
  run(w, 0.5)
  assert(count_groups(spell) == 0, "chain gang: the victim's modifier detected")
end

entry("billy_chain_gang", chain_positive, chain_negative)

-- Gloom Bombs: line off the thrown bomb entity (ability_nano_clustergrenade, m_particle :86270),
-- m_flSpeed 2500 and 0.75 s lifetime; 2.5 m wide for the blast, measured in game.
local function gloom_positive(spell)
  local calico = actor(234, 5200, 0, 0, "ability_nano_clustergrenade", {})
  local bomb, _, pos = mkproj(235, 5400, 0, 300,
    "particles/abilities/nano/nano_cluster_grenade.vpcf", "citadel_ability_nano_clustergrenade")
  local w = world(spell, calico, { bomb })
  for _ = 1, 20 do step(w); pos[1] = pos[1] + 2500 / 60 end
  assert_lane(5400, 0, 2.5, 47.6, nil, "gloom bombs")
  -- the lane's moving slice sits on the bomb itself, not on a timer from the lane's start
  for _ = 1, 3 do
    pos[1] = pos[1] + 2500 / 60
    step(w)
    local on = 0
    for _, L in ipairs(REC.lines) do
      if math.abs(L[1].x - pos[1]) < 1 and math.abs(L[2].x - pos[1]) < 1 then on = on + 1 end
    end
    assert(on >= 4, ("gloom bombs: no slice on the bomb at %.0f (%d edges)"):format(pos[1], on))
  end
  -- his cast clip draws the lane along his aim before the bomb is seen, timed to the blast
  clip_lane(spell, actor(395, 5200, 800, 0, "ability_nano_clustergrenade", {}), "ability_gloom_bombs", 0.8, 2500)
end

local function gloom_negative(spell)
  -- the explosion is a separate particle on the same bomb: it must not start a second group
  local calico = actor(236, 5200, 0, 0, "ability_nano_clustergrenade", {})
  local blast = mkproj(237, 5600, 0, 0, "particles/abilities/nano/nano_cluster_grenade_explosion.vpcf")
  local w = world(spell, calico, { blast })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "gloom bombs: the explosion particle detected")

  -- the bomb flies past you and is gone: its lane goes with it, not kept for CLEAR_DELAY as a
  -- new shot from the lane's start that Evade dodges again
  local thrower = actor(323, -1000, -600, 0, "ability_nano_clustergrenade", {})
  local bomb, _, pos = mkproj(324, -800, -600, 0,
    "particles/abilities/nano/nano_cluster_grenade.vpcf", "citadel_ability_nano_clustergrenade")
  local w2 = world(spell, thrower, { bomb })
  for _ = 1, 18 do S.zones = {}; step(w2); pos[1] = pos[1] + 2500 / 60 end
  assert(#S.zones > 0, "gloom bombs: no lane while the bomb flies")
  bomb.valid = function() return false end
  table.remove(w2.all, 2)
  for _ = 1, 40 do
    S.zones = {}
    step(w2)
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    assert(#S.zones == 0, "gloom bombs: a lane left after the bomb was gone")
  end
end

entry("calico_gloom_bombs", gloom_positive, gloom_negative)

do -- its own block: the main chunk is at Lua's 200-local limit
-- the zones of one kind this frame
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Call Bell: line off the thrown bell (ability_doorman_bomb, m_particle doorman_bell_projectile,
-- m_flSpeed 1500, m_flTriggerRadius 30 u), with its Radius 5.5 m blast at the lane's end. He sets it
-- off by shooting it, so the blast is untimed: drawn while the bell flies, sits and until it blows
local function bell_positive(spell)
  local doorman = actor(325, 5200, 0, 60, "ability_doorman_bomb", {})
  local bell, _, pos = mkproj(326, 5400, 0, 60, "particles/abilities/doorman/doorman_bell_projectile.vpcf")
  local w = world(spell, doorman, { bell })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 1500 / 60 end
  assert_lane(5400, 60, 30 / UPM, 47, nil, "call bell")
  assert_marker(5400 + 47 * UPM, 60, 5.5, "call bell")
  local blast = zones_of("circle")
  assert(#blast == 1 and blast[1].at == nil and math.abs(blast[1].r - 5.5 * UPM) < 1e-6,
    "call bell: blast area not drawn untimed at its 5.5 m")
  -- it stops (stuck, or out of drag): its area stays on, untimed, until it blows
  for _ = 1, 60 do S.zones = {}; step(w) end
  blast = zones_of("circle")
  assert(#blast == 1 and blast[1].at == nil, "call bell: area gone or timed while the bell sits")
  -- and it sits on the bell itself, with no lane left: kept at the lane's end, the ring was past
  -- the bell in game
  assert(math.abs(blast[1].x - pos[1]) < 1 and #zones_of("lane") == 0, "call bell: a stuck bell's area not on the bell")
  -- Thrown at the floor 20 deg down: its body (m_flPhysicsRadius 12 u) stops it with its centre
  -- 12 u up, 35 u short of where its line meets the floor. Its area is there from the throw, and
  -- doesn't jump as it sticks
  local thrower = actor(344, 5200, 0, 60, "ability_doorman_bomb", {})
  local bell2, _, pos2 = mkproj(345, 5400, 0, 60, "particles/abilities/doorman/doorman_bell_projectile.vpcf")
  w = world(spell, thrower, { bell2 })
  local dx, dz = 1500 / 60 * math.cos(math.rad(20)), 1500 / 60 * math.sin(math.rad(20))
  for _ = 1, 4 do S.zones = {}; step(w); pos2[1], pos2[3] = pos2[1] + dx, pos2[3] - dz end
  local stick = 5400 + (60 - 12) / math.tan(math.rad(20))
  blast = zones_of("circle")
  assert(#blast == 1 and math.abs(blast[1].x - stick) < 1 and math.abs(blast[1].z - 12) < 1,
    ("call bell: in flight, area at x %.1f z %.1f, sticks at x %.1f z 12"):format(blast[1] and blast[1].x or -1,
      blast[1] and blast[1].z or -1, stick))
  pos2[1], pos2[3] = stick, 12
  for _ = 1, 20 do S.zones = {}; step(w) end
  blast = zones_of("circle")
  assert(#blast == 1 and math.abs(blast[1].x - stick) < 1e-6, "call bell: its area not on it once stuck")
end

local function bell_negative(spell)
  -- the bell has blown: its lane and area go with it
  local thrower = actor(335, 5200, 0, 60, "ability_doorman_bomb", {})
  local bell, _, pos = mkproj(336, 5400, 0, 60, "particles/abilities/doorman/doorman_bell_projectile.vpcf")
  local w = world(spell, thrower, { bell })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 1500 / 60 end
  assert(#S.zones > 0, "call bell: nothing drawn while the bell flies")
  bell.valid = function() return false end
  table.remove(w.all, 2)
  for _ = 1, 40 do
    S.zones = {}
    step(w)
    assert(#S.zones == 0, "call bell: area left after the bell blew")
  end

  -- the blast and the debuff on its victims are their own particles: no bell to draw
  local doorman = actor(327, 5200, 0, 0, "ability_doorman_bomb", {})
  local blast = mkproj(328, 5600, 0, 0, "particles/abilities/doorman/doorman_bell_explode.vpcf")
  local mini = mkproj(329, 5600, 0, 0, "particles/abilities/doorman/doorman_bell_explode_mini.vpcf")
  run(world(spell, doorman, { blast, mini }), 0.4)
  assert(count_groups(spell) == 0, "call bell: its blast particle detected")
end

entry("doorman_call_bell", bell_positive, bell_negative)

-- a shot's cast clip (`charge_anim`) draws its lane along the caster's aim before the shot is seen,
-- timed to its leaving `release` after the clip
function clip_lane(spell, caster, clip, release, speed)
  local w = world(spell, caster)
  step(w)
  X.track_animation(caster, { name = clip, duration = 0.7 })
  local wound, lane = S.now, nil
  for _ = 1, 3 do S.zones = {}; step(w); lane = zones_of("lane")[1] end
  assert(lane and math.abs(lane.delay - (wound + release - S.now)) < 1e-6 and lane.speed == speed,
    spell.name .. ": its cast clip drew no lane timed to the throw")
end

-- Luggage Cart: line off the rolled cart (ability_doorman_luggage_cart, m_particle
-- doorman_cart_projectile, m_flSpeed 1000, m_flTriggerRadius 68.4 u), AbilityCastRange 20 m
local function cart_positive(spell)
  local doorman = actor(330, 5200, 0, 15, "ability_doorman_luggage_cart", { AbilityCastRange = 20 })
  local cart, _, pos = mkproj(331, 5400, 0, 15, "particles/abilities/doorman/doorman_cart_projectile.vpcf")
  local w = world(spell, doorman, { cart })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 1000 / 60 end
  assert_lane(5400, 15, 68.4 / UPM, 20, nil, "luggage cart")
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 1000, "luggage cart: lane not timed at its 1000 u/s")
  -- his cast clip draws the lane along his aim before the cart is found, timed to its leaving
  clip_lane(spell, actor(335, 5200, 800, 0, "ability_doorman_luggage_cart", {}), "ability_luggage_cart_run", 0.1, 1000)
end

local function cart_negative(spell)
  -- an ally's cart trail and the cast flash are not the cart
  local doorman = actor(332, 5200, 0, 0, "ability_doorman_luggage_cart", {})
  local ally = mkproj(333, 5400, 0, 0, "particles/abilities/doorman/doorman_cart_projectile_allied.vpcf")
  local cast = mkproj(334, 5400, 0, 0, "particles/abilities/doorman/doorman_cart_projectile_cast.vpcf")
  run(world(spell, doorman, { ally, cast }), 0.4)
  assert(count_groups(spell) == 0, "luggage cart: an ally's trail or the cast flash detected")
end

entry("doorman_luggage_cart", cart_positive, cart_negative)

-- Hotel Guest: cast at you from the moment the hotel's timer comes on you, timed 6.5 s on (its hit),
-- and off once the timer is gone (you got out)
entry("doorman_hotel_guest", function(spell)
  -- in the hotel he is far past Max Distance: its timer on you still counts
  local doorman = actor(69, 200 * UPM, 0, 0, "ability_doorman_hotel", {})
  local w = world(spell, doorman)
  nums.sp_dist = 60
  step(w)
  local mark = mod("ability_doorman_hotel/damage_timer") -- as it read on you in game
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mark } end
  X.track_modifier_add(mark, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  nums.sp_dist = 0
  assert(z and math.abs(z.at - (t0 + 6.5)) < 1e-6, "hotel guest: not cast at you, timed 6.5 s on, once its timer is on you")
  viewer.get_modifiers = mods
end, function(spell)
  -- his timer on another hero is not on you
  local victim = actor(70, 300, -100, 0, nil, {})
  local doorman = actor(71, 300, 0, 0, "ability_doorman_hotel", {})
  local w = world(spell, doorman, { victim })
  step(w)
  X.track_modifier_add(mod("ability_doorman_hotel/damage_timer"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "hotel guest: cast at you with his timer on someone else")
  -- on you, then gone (you got out): no longer cast at you
  local mark = mod("ability_doorman_hotel/damage_timer")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mark } end
  X.track_modifier_add(mark, viewer)
  step(w)
  assert(#zones_of("target") == 1, "hotel guest: not cast at you with its timer on you")
  viewer.get_modifiers = mods
  S.zones = {}
  step(w)
  assert(#zones_of("target") == 0, "hotel guest: still cast at you with its timer gone")
end)

-- Rend: cone off m_ChargeParticle (drifter_blood_blast), AbilityCastRange 16 m, TargetingConeAngle 50 a side
local function rend_positive(spell)
  local drifter, st = actor(360, 6000, 0, 0, "drifter_blood_blast", { AbilityCastRange = 16, TargetingConeAngle = 50 })
  local w = world(spell, drifter)
  st.particles = { "particles/abilities/drifter/drifter_claw_channel.vpcf" }
  for _ = 1, 15 do step(w) end -- inside the 0.45 s cone_time
  assert_cone(6000, 16, 50, "rend")
end

local function rend_negative(spell)
  -- a pawn without Rend holding the claws, and the slashes once they've hit, are not the wind-up
  local victim, vst = actor(361, 6000, 0, 0, nil, {})
  local drifter, dst = actor(362, 6000, 300, 0, "drifter_blood_blast", {})
  vst.particles = { "particles/abilities/drifter/drifter_claw_channel.vpcf" }
  dst.particles = { "particles/abilities/drifter/drifter_claw.vpcf" }
  run(world(spell, drifter, { victim }), 0.5)
  assert(count_groups(spell) == 0, "rend: a victim's claws or the landed slashes detected")
end

entry("drifter_rend", rend_positive, rend_negative)

-- Stalker's Mark: line off the bullet (drifter_shadow_mark m_mapWeaponInfos.primary: m_flBulletSpeed
-- 3900, m_flBulletRadius 27 u), no cast range: weapon_info_base's 7000 u
local function mark_positive(spell)
  local drifter = actor(363, 6400, 0, 0, "drifter_shadow_mark", {})
  world(spell, drifter)
  X.track_bullet({ weapon_name = "drifter_shadow_mark", shooter = drifter,
    start_pos = Vector(6400, 0, 100), direction = Vector(1, 0, 0) })
  clear_rec()
  local g
  for _, r in pairs(S.list) do if r.spell == spell then g = r end end
  assert(g, "stalker's mark: the bullet made no shot group")
  D.draw_entity(g, viewer)
  assert_lane(6400, 0, 27 / UPM, 177.8, nil, "stalker's mark")
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 3900, "stalker's mark: lane not timed at its 3900 u/s")

  -- Debug Mode lists what its shooter showed just before the shot: a tell to start the lane sooner
  local d2 = actor(367, 6400, 400, 0, "drifter_shadow_mark", {})
  world(spell, d2)
  X.track_modifier_add(mod("modifier_test_windup"), d2)
  X.track_particle({ name = "particles/abilities/drifter/drifter_test_windup.vpcf", entity = d2, index = 991 })
  local out, real_print = {}, print
  print = function(s) out[#out + 1] = tostring(s) end
  X.track_bullet({ weapon_name = "drifter_shadow_mark", shooter = d2,
    start_pos = Vector(6400, 400, 100), direction = Vector(1, 0, 0) })
  print = real_print
  local line = table.concat(out, "\n")
  assert(line:find("modifier modifier_test_windup -0.00 s", 1, true)
    and line:find("drifter_test_windup -0.00 s", 1, true),
    "stalker's mark: the probe missed what came before the shot:\n" .. line)
end

local function mark_negative(spell)
  -- the impact and the mark on its victim are not the bolt
  local drifter = actor(364, 6400, 0, 0, "drifter_shadow_mark", {})
  local hit = mkproj(365, 6600, 0, 0, "particles/abilities/drifter/drifter_stalkers_mark_impact.vpcf")
  local debuff = mkproj(366, 6600, 0, 0, "particles/abilities/drifter/drifter_stalkers_mark_debuff.vpcf")
  run(world(spell, drifter, { hit, debuff }), 0.4)
  assert(count_groups(spell) == 0, "stalker's mark: its impact or debuff detected")
end

entry("drifter_stalkers_mark", mark_positive, mark_negative)

-- Fire Scarabs: a line off the bullet (m_flBulletSpeed 3000, m_flBulletRadius 50 u), 2 s of flight
entry("mirage_fire_scarabs", function(spell)
  local mirage = actor(433, 6400, 0, 0, "mirage_fire_beetles", {})
  world(spell, mirage)
  X.track_bullet({ weapon_name = "mirage_fire_beetles", shooter = mirage,
    start_pos = Vector(6400, 0, 100), direction = Vector(1, 0, 0) })
  clear_rec()
  local g
  for _, r in pairs(S.list) do if r.spell == spell then g = r end end
  assert(g, "fire scarabs: the bullet made no shot group")
  D.draw_entity(g, viewer)
  assert_lane(6400, 0, 50 / UPM, 152.4, nil, "fire scarabs")
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 3000, "fire scarabs: lane not timed at its 3000 u/s")
end, function(spell)
  -- the burn on its victim is not the scarab
  local mirage = actor(434, 6400, 0, 0, "mirage_fire_beetles", {})
  local debuff = mkproj(435, 6600, 0, 0, "particles/abilities/mirage/mirage_fire_beetles_debuff.vpcf")
  run(world(spell, mirage, { debuff }), 0.4)
  assert(count_groups(spell) == 0, "fire scarabs: its debuff detected")
end)

-- Kinetic Pulse: the wind-up lane from his stomp clip, timed to the wave leaving 0.42 s in at 1600 u/s,
-- then a line off the wave (citadel_ability_stomp m_particle dynamo_gravity_wave), StompRange 16 m,
-- StompWidth 5.5 m each side
local function pulse_positive(spell)
  local dynamo = actor(370, 6800, 0, 0, "citadel_ability_stomp", { StompRange = 16 })
  local w = world(spell, dynamo)
  step(w)
  X.track_animation(dynamo, { name = "ability_stomp_alt", duration = 1.23 })
  local wound = S.now
  local lane
  for _ = 1, 12 do -- 0.2 s of winding up
    S.zones = {}
    step(w)
    lane = zones_of("lane")[1]
  end
  assert(lane and math.abs(lane.delay - (wound + 0.34 - S.now)) < 1e-6 and lane.speed == 1600,
    "kinetic pulse: the wind-up not timed to the wave leaving")
  assert_lane(6800, 0, 5.5, 16, nil, "kinetic pulse wind-up", 1.7)

  local dynamo2 = actor(371, 7400, 0, 0, "citadel_ability_stomp", { StompRange = 16 })
  -- first seen 8 m out, as the wave is in game: its 16 m still count from him, not from there
  local wave, _, pos = mkproj(372, 7400 + 8 * UPM, 0, 40, "particles/abilities/dynamo/dynamo_gravity_wave.vpcf")
  local w2 = world(spell, dynamo2, { wave })
  for _ = 1, 5 do S.zones = {}; step(w2); pos[1] = pos[1] + 1600 / 60 end
  assert_lane(7400, 40, 5.5, 16, nil, "kinetic pulse")
  local l = zones_of("lane")
  assert(#l == 1 and l[1].speed == 1600, "kinetic pulse: the wave's lane not timed at its 1600 u/s")
end

local function pulse_negative(spell)
  -- another clip of his starts nothing, and a toss's debuff on you is not the wave
  local dynamo = actor(373, 6800, 0, 0, "citadel_ability_stomp", {})
  local debuff = mkproj(374, 7000, 0, 0, "particles/modifiers/armor_suppressor.vpcf")
  local w = world(spell, dynamo, { debuff })
  X.track_animation(dynamo, { name = "ability_vacuum_alt_start", duration = 1 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "kinetic pulse: drawn without his stomp clip or wave")
end

entry("dynamo_kinetic_pulse", pulse_positive, pulse_negative)

-- Power Slash: from her charge clip, a lane along her aim, SlashLength 22 m, SlashRadius 1.04 m each side,
-- untimed, urgent from 0.3 s in; her cast clip times it to the slash 0.05 s on; then nothing
entry("yamato_power_slash", function(spell)
  local yamato = actor(470, 6000, 0, 0, "citadel_ability_power_slash", { SlashLength = 22 })
  local w = world(spell, yamato)
  step(w)
  X.track_animation(yamato, { name = "ability_powerslash_charge", duration = 1.2 })
  local charged = S.now
  for i = 1, 60 do -- 1 s of charging
    S.zones = {}
    step(w)
    local z = zones_of("lane")[1]
    assert(i < 3 or z, "power slash: no lane " .. i .. " frames into the charge")
    assert(not z or not (z.speed or z.delay or z.at), "power slash: the charge given a hit time")
    assert(not z or (z.urgent == true) == (S.now >= charged + 0.3),
      ("power slash: urgent %s, %.2f s into the charge"):format(tostring(z and z.urgent), S.now - charged))
  end
  assert_lane(6000, 0, 1.04, 22, nil, "power slash charge", 1.7)
  local let_go = S.now
  X.track_animation(yamato, { name = "ability_powerslash_cast", duration = 0.67 })
  S.zones = {}
  step(w)
  local z = zones_of("lane")[1]
  assert(z and z.at and math.abs(z.at - let_go - 0.05) < 1e-6 and not z.urgent, "power slash: let go, not timed to the slash")
  for _ = 1, 30 do S.zones = {}; step(w) end
  assert(#zones_of("lane") == 0, "power slash: a lane left after the slash")
  -- aimed up as she winds up, the lane climbs with the aim rather than lying on the ground
  local yup = actor(970, 6000, 3000, 0, "citadel_ability_power_slash", {})
  local yupw = world(spell, yup)
  step(yupw)
  yup.m_angEyeAngles = { pitch = -30, yaw = 0 }
  X.track_animation(yup, { name = "ability_powerslash_charge", duration = 1.2 })
  local yupt = S.now
  for _, at in ipairs({ 0.05, 0.5 }) do
    while S.now < yupt + at do step(yupw) end
    local up
    for _, g in pairs(S.list) do if g.landing_ent == yup then up = g end end
    local a, b = up and up.path and up.path[1], up and up.land
    assert(a and b and math.abs((b.z - a.z) / (b.x - a.x) - math.tan(math.rad(30))) < 0.01,
      ("power slash: aimed 30 deg up, the lane %.2f s into the wind-up not along it"):format(at))
  end
  -- the entry needs an area up at the end: another charge
  X.track_animation(yamato, { name = "ability_powerslash_charge", duration = 1.2 })
  for _ = 1, 5 do step(w) end
end, function(spell)
  -- her other clips start nothing
  local yamato = actor(471, 6000, 0, 0, "citadel_ability_power_slash", {})
  local w = world(spell, yamato)
  X.track_animation(yamato, { name = "ability_flying_strike", duration = 1 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "power slash: drawn without her charge clip")
end)

-- Crimson Slash: her clip starts a Radius 13 m, 130 deg fan, timed to the slash 0.3 s on
entry("yamato_crimson_slash", function(spell)
  local yamato = actor(474, 6000, 0, 0, "citadel_ability_healing_slash", { Radius = 13 })
  local w = world(spell, yamato)
  step(w)
  X.track_animation(yamato, { name = "ability_healingslash_cast", duration = 0.7 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  assert(z and math.abs(z.at - (t0 + 0.3)) < 1e-6 and math.abs(z.r - 13 * UPM) < 1
    and math.abs(z.half - math.rad(65)) < 1e-6, "crimson slash: no 13 m, 130 deg fan timed 0.3 s after her clip")
end, function(spell)
  local yamato = actor(475, 6000, 0, 0, "citadel_ability_healing_slash", {})
  local w = world(spell, yamato)
  step(w)
  X.track_animation(yamato, { name = "ability_powerslash_cast", duration = 0.7 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "crimson slash: drawn without its clip")
end)

-- Singularity: a 7 m ring (VacuumRadius) on him while m_VacuumAuraModifier is, untimed: it pulls in
-- whoever is inside for the whole channel
local function singularity_positive(spell)
  -- its cast clip starts the ring before the pull, timed to it 0.2 s in; past that it is untimed
  local dynamo2 = actor(378, 8400, 0, 0, "citadel_ability_self_vacuum", { VacuumRadius = 7 })
  local w2 = world(spell, dynamo2)
  step(w2)
  X.track_animation(dynamo2, { name = "ability_vacuum_alt_start", duration = 0.37 })
  local cast = S.now
  S.zones = {}
  step(w2)
  local ring = zones_of("circle")[1]
  assert(ring and ring.at and math.abs(ring.at - (cast + 0.2)) < 1e-6, "singularity: its cast clip drew no ring timed to the pull")
  for _ = 1, 20 do step(w2) end -- 0.35 s in: the clip's window is over
  S.zones = {}
  step(w2)
  assert(not zones_of("circle")[1] or not zones_of("circle")[1].at, "singularity: a hit time kept past the pull")

  -- then his modifier: the ring stays on him through the channel, untimed
  local dynamo, st = actor(375, 7800, 0, 0, "citadel_ability_self_vacuum", { VacuumRadius = 7 })
  local w = world(spell, dynamo)
  st.mods = { mod("citadel_ability_self_vacuum/modifier_vacuumaura") } -- as it reads in game
  for _ = 1, 60 do step(w) end -- 1 s into the channel: still drawn
  local r = aura_hits(7800, 0, 7)
  assert(r >= 40, "singularity: no 7 m ring on him (" .. r .. " points)")
  ring = zones_of("circle")[1]
  assert(ring and not ring.at, "singularity: the ring given a hit time, where it pulls all channel")

  -- lifted (modifier_vacuumaura_target on you): no area to dash out of, it already has you. You play
  -- another hero, as in game: the victim's name holds the caster's, and a hero that can't be told
  -- apart would be taken for a Dynamo casting it
  S.me._hero_id = 58
  local real = S.me.get_modifiers
  S.me.get_modifiers = function()
    return { mod("citadel_ability_self_vacuum/modifier_vacuumaura/modifier_vacuumaura_target") }
  end
  S.zones = {}
  step(w)
  S.me.get_modifiers, S.me._hero_id = real, nil
  assert(#zones_of("circle") == 0, "singularity: an area to dodge while it already holds you")
  S.zones = {}
  step(w) -- let go: the ring is a danger again
  assert(#zones_of("circle") == 1, "singularity: no area once it has let you go")
end

local function singularity_negative(spell)
  -- a victim wears modifier_vacuumaura_target: not a Dynamo casting it
  local victim, vst = actor(376, 7800, 0, 0, nil, {})
  local w = world(spell, actor(377, 7800, 300, 0, "citadel_ability_self_vacuum", {}), { victim })
  vst.mods = { mod("citadel_ability_self_vacuum/modifier_vacuumaura_target") }
  run(w, 0.4)
  assert(count_groups(spell) == 0, "singularity: a victim's pull detected as a cast")
end

entry("dynamo_singularity", singularity_positive, singularity_negative)

-- Burrow: nothing for his first 3 s under ground, then a Radius 5.5 m ring on Mo & Krill timed to
-- the end of his 5 s there, and on, untimed, while he spins
entry("krill_burrow", function(spell)
  local krill, st = actor(436, 7800, 0, 0, "ability_burrow", { Radius = 5.5 })
  local w = world(spell, krill)
  st.mods = { mod("ability_burrow/modifier_burrow") } -- as it read in game
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "burrow: a ring the frame he goes under (it read as hitting now, 5 s early)")
  local t0 = S.now
  while S.now < t0 + 2.9 do
    S.zones = {}
    step(w)
    assert(#zones_of("circle") == 0, ("burrow: a ring %.2f s into his 5 s under ground"):format(S.now - t0))
  end
  while S.now < t0 + 4 do S.zones = {}; step(w) end
  local ring = zones_of("circle")[1]
  assert(ring and ring.at and math.abs(ring.at - (t0 + 5)) < 0.03, "burrow: no ring timed to when he comes up")
  assert(aura_hits(7800, 0, 5.5) >= 40, "burrow: no 5.5 m ring on him before he comes up")
  while S.now < t0 + 5 do step(w) end
  st.mods = { mod("ability_burrow/modifier_spin") }
  while S.now < t0 + 6 do S.zones = {}; step(w) end
  ring = zones_of("circle")[1]
  assert(ring and not ring.at, "burrow: no untimed ring on him as he spins")
end, function(spell)
  -- the spin's slow on its victim is not a Mo & Krill burrowing
  local victim, vst = actor(437, 7800, 0, 0, nil, {})
  vst.mods = { mod("ability_burrow/modifier_spin/modifier_slow") }
  run(world(spell, actor(440, 7800, 300, 0, "ability_burrow", {}), { victim }), 0.4)
  assert(count_groups(spell) == 0, "burrow: a victim's slow detected as a cast")
end)

-- Leech Therapy: lobbed as a bullet (1315 u/s, gravity 1.6); its Radius 6.5 m area where it lands,
-- timed to the landing
entry("nurse_leech_therapy", function(spell)
  local nurse = actor(444, 9000, 0, 0, "ability_nurse_leech_therapy", { Radius = 6.5 })
  local w = world(spell, nurse)
  step(w)
  local n = math.sqrt(1 + 0.04)
  X.track_bullet({ weapon_name = "ability_nurse_leech_therapy", shooter = nurse,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  S.zones = {}
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20, "leech therapy: its bullet drew no lob to the ground")
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 6.5 * UPM) < 1 and zn.at and math.abs(zn.at - g.lands_at) < 0.05
    and math.abs(zn.x - g.land.x) < 1, "leech therapy: no 6.5 m area where it lands, timed to the landing")
end, function(spell)
  -- her gun's bullets aren't the jar
  local nurse = actor(445, 9000, 0, 0, "ability_nurse_leech_therapy", {})
  local w = world(spell, nurse)
  X.track_bullet({ weapon_name = "citadel_weapon_nurse_set", shooter = nurse, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "leech therapy: her gun's bullet taken for the jar")
end)

do -- Paige's, in a block of their own: the main chunk is at Lua's 200 locals

-- Bookwyrm: a line off the dragon (m_particle bookworm_dragonfire, m_flSpeed 500), Radius 4 m a side,
-- DragonTravelRange 20 m; the book she lobs first is a bullet and no lane
entry("paige_bookwyrm", function(spell)
  local paige = actor(446, 5200, 0, 15, "ability_bookworm_dragonfire", { DragonTravelRange = 20 })
  local dragon, _, pos = mkproj(447, 5400, 0, 15, "particles/abilities/bookworm/bookworm_dragonfire.vpcf")
  local w = world(spell, paige, { dragon })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 500 / 60 end
  assert_lane(5400, 15, 4, 20, nil, "bookwyrm")
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 500, "bookwyrm: lane not timed at its 500 u/s")
  -- a dragon that comes out 3 m up and climbs: its lane stays level, on the floor under it
  local up, _, upos = mkproj(456, 5400, 600, 120, "particles/abilities/bookworm/bookworm_dragonfire.vpcf")
  local w2 = world(spell, paige, { up })
  for _ = 1, 20 do S.zones = {}; step(w2); upos[1], upos[3] = upos[1] + 500 / 60, upos[3] + 400 / 60 end
  lane = zones_of("lane")
  assert(#lane == 1 and math.abs(lane[1].z) < 5 and math.abs(lane[1].bz) < 5,
    ("bookwyrm: the lane of a climbing dragon not on the floor (z %.0f to %.0f)"):format(lane[1] and lane[1].z or -1, lane[1] and lane[1].bz or -1))
end, function(spell)
  local paige = actor(448, 5200, 0, 0, "ability_bookworm_dragonfire", {})
  local fire = mkproj(449, 5400, 0, 0, "particles/abilities/bookworm/bookworm_dragonfire_aura.vpcf")
  local w = world(spell, paige, { fire })
  X.track_bullet({ weapon_name = "ability_bookworm_dragonfire", shooter = paige,
    start_pos = Vector(5200, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "bookwyrm: the book's bullet or the burning ground taken for the dragon")
end)

-- Captivating Read: its tell's control point 0 marks a Radius 7.5 m area, up until DetonationDelay 1.25 s
entry("paige_captivating_read", function(spell)
  local paige = actor(450, 7000, 0, 0, "ability_bookworm_aoemagic", { Radius = 7.5 })
  local w = world(spell, paige)
  -- as in game: CP0 on her, CP1 the area, CP2 a fixed point 44 m off (the furthest, not the area)
  X.track_particle({ name = "particles/abilities/bookworm/bookworm_aoe.vpcf", entity = paige, index = 60 })
  X.update_particle({ index = 60, control_point = 0, position = Vector(7000, 0, 0) })
  X.update_particle({ index = 60, control_point = 1, position = Vector(7600, 0, 0) })
  X.update_particle({ index = 60, control_point = 2, position = Vector(7000, 1730, 0) })
  local g
  for _ = 1, 10 do S.zones = {}; g = step(w) or g end
  assert(g and g.warning and math.abs(g.warning.x - 7600) < 1 and math.abs(g.warning.y) < 1,
    "captivating read: not on its tell's CP1")
  assert_marker(7600, 0, 7.5, "captivating read")
  local zn = zones_of("circle")[1]
  assert(zn and zn.at and math.abs(zn.at - (g.first + 1.25)) < 0.05, "captivating read: not timed 1.25 s from its tell")
end, function(spell)
  local paige = actor(451, 7000, 0, 0, "ability_bookworm_aoemagic", {})
  local w = world(spell, paige)
  X.track_particle({ name = "particles/abilities/bookworm/bookworm_aoe_explode.vpcf", entity = paige, index = 61 })
  X.update_particle({ index = 61, control_point = 0, position = Vector(7200, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "captivating read: its blast particle detected")
end)

-- Rallying Charge: a lane off each knight (m_particle bookworm_ultimate, m_flSpeed 2000), 0.85 m a side
entry("paige_rallying_charge", function(spell)
  local paige = actor(452, 5200, 0, 15, "ability_bookworm_knightcharge", {})
  local knight, _, pos = mkproj(453, 5400, 0, 15, "particles/abilities/bookworm/bookworm_ultimate.vpcf")
  local w = world(spell, paige, { knight })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 2000 / 60 end
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 2000 and math.abs(lane[1].r - 0.85 * UPM) < 1,
    "rallying charge: no 0.85 m lane off a knight timed at its 2000 u/s")
  -- her wind-up clip draws the whole charge along her aim before a knight is out: 4.5 m a side
  local paige2 = actor(457, 5200, 800, 0, "ability_bookworm_knightcharge", {})
  local w2 = world(spell, paige2)
  step(w2)
  X.track_animation(paige2, { name = "ability_knights_charge", duration = 0.8 })
  S.zones = {}
  for _ = 1, 3 do step(w2) end
  lane = zones_of("lane")
  assert(#lane >= 1 and math.abs(lane[#lane].r - 4.5 * UPM) < 1,
    ("rallying charge: her wind-up drew no 4.5 m lane (%d lanes, %.1f m)"):format(#lane, lane[#lane] and lane[#lane].r / UPM or -1))
  -- and it stays until the knights are found, up to 1.19 s after the clip: gone at 1.0, nothing was drawn between
  for _ = 1, 66 do S.zones = {}; step(w2) end
  lane = zones_of("lane")
  assert(#lane >= 1 and math.abs(lane[#lane].r - 4.5 * UPM) < 1, "rallying charge: her wind-up lane gone 1.15 s in, before a knight is out")
end, function(spell)
  local paige = actor(454, 5200, 0, 0, "ability_bookworm_knightcharge", {})
  local cast = mkproj(455, 5400, 0, 0, "particles/abilities/bookworm/bookworm_ultimate_cast.vpcf")
  run(world(spell, paige, { cast }), 0.4)
  assert(count_groups(spell) == 0, "rallying charge: her cast flash taken for a knight")
end)

end

do -- Paradox's, in a block of their own: the main chunk is at Lua's 200 locals

-- Pulse Grenade: lobbed as a bullet (1600 u/s, gravity 1.0); its Radius 5.5 m area where it lands,
-- timed to the landing
entry("paradox_pulse_grenade", function(spell)
  local paradox = actor(458, 9000, 0, 0, "citadel_ability_chrono_pulse_grenade", { Radius = 5.5 })
  local w = world(spell, paradox)
  step(w)
  local n = math.sqrt(1 + 0.04)
  X.track_bullet({ weapon_name = "citadel_ability_chrono_pulse_grenade", shooter = paradox,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  S.zones = {}
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20, "pulse grenade: its bullet drew no lob to the ground")
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 5.5 * UPM) < 1 and zn.at and math.abs(zn.at - g.lands_at) < 0.05
    and math.abs(zn.x - g.land.x) < 1, "pulse grenade: no 5.5 m area where it lands, timed to the landing")
end, function(spell)
  -- her gun's bullets aren't the grenade
  local paradox = actor(459, 9000, 0, 0, "citadel_ability_chrono_pulse_grenade", {})
  local w = world(spell, paradox)
  X.track_bullet({ weapon_name = "citadel_weapon_chrono_set", shooter = paradox, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "pulse grenade: her gun's bullet taken for the grenade")
end)

-- Paradoxical Swap: a line off the bullet (m_flBulletSpeed 3500, m_flBulletRadius 32.4 u), AbilityCastRange 25 m
entry("paradox_swap", function(spell)
  local paradox = actor(460, 6400, 0, 0, "citadel_ability_chrono_swap", { AbilityCastRange = 25 })
  world(spell, paradox)
  X.track_bullet({ weapon_name = "citadel_ability_chrono_swap", shooter = paradox,
    start_pos = Vector(6400, 0, 100), direction = Vector(1, 0, 0) })
  clear_rec()
  local g
  for _, r in pairs(S.list) do if r.spell == spell then g = r end end
  assert(g, "paradoxical swap: the bullet made no shot group")
  D.draw_entity(g, viewer)
  assert_lane(6400, 0, 0.82, 25, nil, "paradoxical swap")
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 3500, "paradoxical swap: lane not timed at its 3500 u/s")
end, function(spell)
  -- the grenade's bullet is not the swap
  local paradox = actor(461, 6400, 0, 0, "citadel_ability_chrono_swap", {})
  local w = world(spell, paradox)
  X.track_bullet({ weapon_name = "citadel_ability_chrono_pulse_grenade", shooter = paradox,
    start_pos = Vector(6400, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "paradoxical swap: the grenade's bullet taken for the swap")
end)

end

do -- Pocket's, in a block of their own: the main chunk is at Lua's 200 locals

-- Barrage: each missile a bullet (2300 u/s, gravity 0) straight at his crosshair; its Radius 4.5 m
-- burst where it hits, timed to the hit and counting down to it as it flies
entry("pocket_barrage", function(spell)
  local pocket = actor(462, 6400, 0, 0, "synth_barrage", { Radius = 4.5 })
  local w = world(spell, pocket)
  step(w)
  local n = math.sqrt(1 + 0.01)
  X.track_bullet({ weapon_name = "synth_barrage", shooter = pocket,
    start_pos = Vector(6400, 0, 100), direction = Vector(1 / n, 0, -0.1 / n) })
  local fired = S.now
  S.zones = {}
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20 and math.abs(g.land.x - 7400) < 20,
    "barrage: its missile's lane doesn't end on the ground 1000 u on")
  local zn = zones_of("circle")[1]
  local hit = fired - 0.04 + 1000 / 2300 -- BULLET_LAG: it was fired that long before it was seen
  assert(zn and math.abs(zn.r - 4.5 * UPM) < 1 and math.abs(zn.x - g.land.x) < 1 and zn.at
    and math.abs(zn.at - hit) < 0.02, "barrage: no 4.5 m burst where it hits, timed to the hit")
  run(w, 0.2)
  S.zones = {}
  step(w)
  zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.at - hit) < 0.02, "barrage: the burst's time moved off the hit as it flew")
  -- fired 45 deg down from the air: timed over its whole way, not its way on the flat (29% early).
  -- It is also the area the entry needs up at the end
  local high = actor(469, 6400, 0, 0, "synth_barrage", { Radius = 4.5 })
  local w2 = world(spell, high)
  step(w2)
  local d = math.sqrt(2)
  X.track_bullet({ weapon_name = "synth_barrage", shooter = high,
    start_pos = Vector(6400, 0, 400), direction = Vector(1 / d, 0, -1 / d) })
  fired = S.now
  S.zones = {}
  step(w2)
  zn = zones_of("circle")[1]
  assert(zn and zn.at and math.abs(zn.at - (fired - 0.04 + 400 * d / 2300)) < 0.02,
    "barrage: a missile fired 45 deg down not timed over its whole way")
end, function(spell)
  -- his gun's bullets aren't missiles
  local pocket = actor(463, 6400, 0, 0, "synth_barrage", {})
  local w = world(spell, pocket)
  X.track_bullet({ weapon_name = "citadel_weapon_synth_set", shooter = pocket,
    start_pos = Vector(6400, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "barrage: his gun's bullet taken for a missile")
end)

-- Affliction: his cast particle starts a 9 m ring on him, timed to the end of his 0.6 s cast delay,
-- a ring to walk or dash out of (not a big area), gone once it has hit
entry("pocket_affliction", function(spell)
  local pocket = actor(464, 9600, 0, 0, "synth_affliction", { Radius = 9 })
  local w = world(spell, pocket)
  step(w)
  X.track_particle({ name = "particles/abilities/pocket/pocket_affliction_cast.vpcf", entity = pocket, index = 1420 })
  local cast = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 9 * UPM) < 1 and math.abs(ring.x - 9600) < 1, "affliction: no 9 m ring on him")
  assert(ring.at and math.abs(ring.at - (cast + 0.6)) < 1e-6 and not ring.lingers and not ring.big,
    "affliction: the ring not timed to the end of the cast delay as a ring to dodge")
  run(w, 1)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "affliction: the ring still up after it hit")
  -- the entry needs an area up at the end: a second cast
  X.track_particle({ name = "particles/abilities/pocket/pocket_affliction_cast.vpcf", entity = pocket, index = 1421 })
  step(w)
end, function(spell)
  -- the area it leaves on its victims is not the cast
  local pocket = actor(465, 9600, 0, 0, "synth_affliction", {})
  local w = world(spell, pocket)
  X.track_particle({ name = "particles/abilities/pocket/pocket_affliction_aoe.vpcf", entity = pocket, index = 1422 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "affliction: its area taken for the cast")
end)

-- Enchanter's Satchel: his satchel_start clip starts a 12 m ring on him, timed to his burst 1.67 s later,
-- as far out again as he creeps it (ChannelMoveSpeed 1.3 m/s); his exit clip or the burst ends it
entry("pocket_enchanters_satchel", function(spell)
  local pocket = actor(466, 9600, 0, 0, "synth_pulse", { Radius = 12 })
  local w = world(spell, pocket)
  step(w)
  X.track_animation(pocket, { name = "ability_enchant_satchel_start", duration = 2.33 })
  local cast = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  -- 12 m, plus the 1.3 m/s he can creep it over the time left
  assert(ring and math.abs(ring.r - (12 + 1.3 * (cast + 1.67 - S.now)) * UPM) < 0.05 * UPM and math.abs(ring.x - 9600) < 1,
    "satchel: no 12 m ring on him, reaching as far as he can creep it")
  assert(ring.at and math.abs(ring.at - (cast + 1.67)) < 1e-6 and not ring.lingers,
    "satchel: the ring not timed to his burst 1.67 s after his clip")
  run(w, 1)
  X.track_animation(pocket, { name = "ability_enchant_satchel_exit", duration = 0.4 })
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "satchel: the ring still up once he climbed out")
  -- cut short he jumps out, no exit clip: the burst's own ownerless particle ends it
  X.track_animation(pocket, { name = "ability_enchant_satchel_start", duration = 2.33 })
  run(w, 0.3)
  X.track_particle({ name = "particles/abilities/pocket/pocket_satchel_detonation.vpcf", index = 1426 })
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "satchel: the ring still up after an early burst")
  run(w, 2)
  X.track_animation(pocket, { name = "ability_enchant_satchel_start", duration = 2.33 })
  step(w)
end, function(spell)
  -- his telegraph particle, his burst and his exit clip alone are not a cast
  local pocket = actor(467, 9600, 0, 0, "synth_pulse", {})
  local w = world(spell, pocket)
  X.track_particle({ name = "particles/abilities/pocket/pocket_satchel_detonation.vpcf", entity = pocket, index = 1425 })
  X.track_animation(pocket, { name = "ability_enchant_satchel_exit", duration = 0.4 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "satchel: its burst or exit taken for the cast")
end)

end

do -- Seven's, in a block of their own: the main chunk is at Lua's 200 locals

-- Lightning Ball: a line off the ball (m_particle gigawatt_lightning_ball, m_flSpeed 1700), ShockRadius
-- 4.25 m each side, 216 m (MaxLifetime 5 s); stuck on a wall, its 4.25 m area on the ball
entry("seven_lightning_ball", function(spell)
  local seven = actor(490, 6400, 0, 0, "citadel_ability_lightning_ball", { ShockRadius = 4.25 })
  local ball, _, pos = mkproj(491, 6600, 0, 60, "particles/abilities/gigawatt/gigawatt_lightning_ball.vpcf")
  local w = world(spell, seven, { ball })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 1700 / 60 end
  assert_lane(6600, 60, 4.25, 216 + 4.25, nil, "lightning ball") -- drawn a ring's width past its end
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 1700 and lane[1].around, "lightning ball: lane not timed at its 1700 u/s")
  -- it zaps all around it as it goes: an untimed 4.25 m ring on the ball, besides the lane's timed end
  local ring
  for _, c in ipairs(zones_of("circle")) do if not c.at then ring = c end end
  assert(ring and math.abs(ring.r - 4.25 * UPM) < 1 and math.abs(ring.x - (pos[1] - 1700 / 60)) < 1,
    "lightning ball: no untimed ring on the flying ball")
  -- it sticks: that ring is its area, the only one, untimed (no parry timed to a hit that is on you)
  for _ = 1, 60 do S.zones = {}; step(w) end
  local area = zones_of("circle")
  assert(#area == 1 and not area[1].at and math.abs(area[1].r - 4.25 * UPM) < 1 and math.abs(area[1].x - pos[1]) < 1,
    "lightning ball: a stuck ball's 4.25 m area not on it, alone and untimed")

  -- his throw clip: the lane along his aim at once, its front 0.14 s * 1700 u/s behind him, so it is
  -- timed with the wait. It follows his aim until it leaves (a bot still turns to you as the clip starts),
  -- then stays put; the ball, once seen, takes over
  local seven2 = actor(499, 8000, 0, 0, "citadel_ability_lightning_ball", {})
  local w2 = world(spell, seven2)
  step(w2)
  seven2.m_angEyeAngles = { pitch = 30, yaw = 90 } -- looking down and away as the clip starts
  X.track_animation(seven2, { name = "ability_lightning_ball", duration = 0.73 })
  step(w2)
  seven2.m_angEyeAngles = { pitch = 20, yaw = 0 } -- turned to you before it leaves; level all the same
  for _ = 1, 9 do step(w2) end
  seven2.m_angEyeAngles = { pitch = 30, yaw = 90 } -- and away again once it has left: its lane stays
  S.zones = {}
  clear_rec()
  step(w2)
  lane = zones_of("lane")
  local behind = lane[1] and (lane[1].x - lane[1].px) / 1700
  assert(#lane == 1 and lane[1].speed == 1700 and behind and math.abs(behind - (0.14 - 11 / 60)) < 0.02,
    ("lightning ball: the throw not timed 0.14 s out (front %s s behind him)"):format(tostring(behind)))
  assert_lane(8000, 0, 4.25, 216, nil, "lightning ball thrown along his aim as it left")
  local ball2, _, pos2 = mkproj(500, 8300, 0, 36, "particles/abilities/gigawatt/gigawatt_lightning_ball.vpcf")
  table.insert(w2.all, ball2)
  for _ = 1, 30 do step(w2); pos2[1] = pos2[1] + 1700 / 60 end
  S.zones = {} -- both groups drawn, as the game does: step() draws only one
  for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  lane = zones_of("lane")
  assert(#lane == 1 and math.abs(lane[1].px - pos2[1]) < 60, "lightning ball: the thrown lane kept once the ball was seen")

  -- aimed up, the thrown lane climbs with his aim rather than lying level
  local seven3 = actor(501, 9000, 0, 0, "citadel_ability_lightning_ball", {})
  local w3 = world(spell, seven3)
  step(w3)
  seven3.m_angEyeAngles = { pitch = -30, yaw = 0 }
  X.track_animation(seven3, { name = "ability_lightning_ball", duration = 0.73 })
  step(w3)
  local up
  for _, r in pairs(S.list) do if r.thrower == seven3 then up = r end end
  local a, b = up and up.path[1], up and up.land
  assert(a and math.abs((b.z - a.z) / (b.x - a.x) - math.tan(math.rad(30))) < 0.01,
    "lightning ball: thrown up, its lane not along his 30 deg aim")
end, function(spell)
  -- its zap on a victim, the victim's screen and its blast are not the ball
  local seven = actor(492, 6400, 0, 0, "citadel_ability_lightning_ball", {})
  local zap = mkproj(493, 6600, 0, 0, "particles/abilities/gigawatt/gigawatt_lightning_ball_zap.vpcf")
  local screen = mkproj(494, 6600, 0, 0, "particles/abilities/gigawatt/gigawatt_lightning_ball_tgt_screen.vpcf")
  local blast = mkproj(495, 6600, 0, 0, "particles/abilities/gigawatt/gigawatt_lightning_ball_explode_upgraded.vpcf")
  local w = world(spell, seven, { zap, screen, blast })
  X.track_animation(seven, { name = "ability_lightning_ball_end", duration = 0.5 }) -- not his throw clip
  run(w, 0.4)
  assert(count_groups(spell) == 0, "lightning ball: its zap, screen, blast or another clip taken for the ball")
end)

-- Static Charge: cast at you from the moment the charge comes on you, timed ShockDelay 3.5 s on;
-- cleansed (Dispel Magic), no longer cast at you
entry("seven_static_charge", function(spell)
  local seven = actor(496, 3000, 0, 0, "citadel_ability_static_charge", { AbilityCastRange = 15 })
  local w = world(spell, seven)
  step(w)
  local charge = mod("citadel_ability_static_charge/modifier_citadel_staticcharge")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { charge } end
  X.track_modifier_add(charge, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  viewer.get_modifiers = mods
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 3.5)) < 1e-6, "static charge: not cast at you, timed 3.5 s on, once charged")
end, function(spell)
  -- cleansed before the stun: no longer cast at you
  local w0 = world(spell, actor(495, 3000, 0, 0, "citadel_ability_static_charge", { AbilityCastRange = 15 }))
  step(w0)
  X.track_modifier_add(mod("citadel_ability_static_charge/modifier_citadel_staticcharge"), viewer)
  S.zones = {}
  run(w0, 0.5)
  assert(#zones_of("target") == 0, "static charge: still cast at you after it was cleansed")
  -- his charge on another hero is not on you
  local victim = actor(497, 300, -100, 0, nil, {})
  local seven = actor(498, 300, 0, 0, "citadel_ability_static_charge", {})
  local w = world(spell, seven, { victim })
  step(w)
  X.track_modifier_add(mod("citadel_ability_static_charge/modifier_citadel_staticcharge"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "static charge: cast at you with his charge on someone else")
end)

-- Sticky Bomb on you: cast at you from its mark, its blast 3.5 s on; cleansed, or on another hero, nothing
entry("bebop_sticky_bomb", function(spell)
  local w = world(spell, actor(507, 300, 0, 0, "citadel_ability_sticky_bomb", {}))
  step(w)
  local bomb = mod("citadel_ability_sticky_bomb/modifier_citadel_sticky_bomb_attached") -- as it read in game
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { bomb } end
  X.track_modifier_add(bomb, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  viewer.get_modifiers = mods
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 3.5)) < 1e-6, "sticky bomb: not cast at you, timed 3.5 s on, once stuck")
end, function(spell)
  local w0 = world(spell, actor(508, 300, 0, 0, "citadel_ability_sticky_bomb", {}))
  step(w0)
  X.track_modifier_add(mod("citadel_ability_sticky_bomb/modifier_citadel_sticky_bomb_attached"), viewer)
  S.zones = {}
  run(w0, 0.4) -- not worn any more: cleansed
  assert(#zones_of("target") == 0, "sticky bomb: still cast at you with it cleansed")
  local victim = actor(509, 300, -100, 0, nil, {})
  local w = world(spell, actor(510, 300, 0, 0, "citadel_ability_sticky_bomb", {}), { victim })
  step(w)
  X.track_modifier_add(mod("citadel_ability_sticky_bomb/modifier_citadel_sticky_bomb_attached"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "sticky bomb: cast at you with it on someone else")
end)

-- Sticky Bomb on anyone else: an 8 m ring on whoever carries it, following him, timed 3.5 s from its particle
local STICKY = "particles/abilities/bebop/bebop_sticky_bomb_debuff.vpcf"
entry("bebop_sticky_bomb_carried", function(spell)
  -- on a trooper, which names no owner: Bebop's
  local trooper, _, pos = mkproj(512, 200, -600, 0, nil, "C_NPC_Trooper")
  local w = world(spell, actor(511, 1500, 0, 0, "citadel_ability_sticky_bomb", {}), { trooper })
  X.track_particle({ name = STICKY, index = 512, entity = trooper })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("circle")[1]
  assert(z and math.abs(z.r - 8 * UPM) < 1 and z.x == 200 and math.abs(z.at - (t0 + 3.5)) < 1e-6,
    "sticky bomb carried: no 8 m ring on the trooper, timed 3.5 s from its particle")
  assert(aura_hits(200, -600, 8) > 0, "sticky bomb carried: its ring not drawn on the trooper")
  pos[1] = 400 -- he walks: it goes with him
  run(w, 1)
  S.zones = {}
  step(w)
  z = zones_of("circle")[1]
  assert(z and z.x == 400 and math.abs(z.at - (t0 + 3.5)) < 1e-6, "sticky bomb carried: the ring doesn't follow him")
  -- on a hero, one of yours or his: the same ring on him, not dropped as an on-hit effect
  local ally = actor(514, -200, -600, 0, nil, {})
  local w2 = world(spell, actor(513, 1500, 0, 0, "citadel_ability_sticky_bomb", {}), { ally })
  X.track_particle({ name = STICKY, index = 514, entity = ally })
  S.zones = {}
  step(w2)
  z = zones_of("circle")[1]
  assert(z and z.x == -200, "sticky bomb carried: no ring on the hero carrying it")
  -- his cast just before it names him, whoever else plays Bebop
  local mimic = actor(519, 300, -600, 0, nil, {})
  mimic._hero_id = spell.hero_id
  local trooper3 = mkproj(520, 200, -900, 0, nil, "C_NPC_Trooper")
  local w3 = world(spell, actor(518, 1500, 0, 0, "citadel_ability_sticky_bomb", {}), { mimic, trooper3 })
  run(w3, 1)
  X.track_particle({ name = "particles/abilities/bebop/bebop_sticky_bomb_cast.vpcf", index = 521, entity = mimic })
  X.track_particle({ name = STICKY, index = 522, entity = trooper3 })
  S.zones = {}
  local g = step(w3)
  z = zones_of("circle")[1]
  assert(z and z.y == -900 and g and g.owner == mimic, "sticky bomb carried: not his, by his cast just before it")
end, function(spell)
  -- yours, a sandbox bot of Bebop copying your cast as you cast it (2026-11-21): his on you, yours on him.
  -- Taken as whoever plays Bebop, yours was his and drawn on him. At 2 s on, clear of the other cases' casts
  local bot = actor(523, 300, -600, 0, nil, {})
  bot._hero_id = spell.hero_id
  local w0 = world(spell, actor(524, 3000, 0, 0, nil, {}), { bot })
  run(w0, 2)
  X.track_particle({ name = STICKY, index = 525, entity = bot })   -- yours on him, before your cast's own particle
  X.track_particle({ name = "particles/abilities/bebop/bebop_sticky_bomb_cast.vpcf", index = 526, entity = viewer })
  X.track_particle({ name = "particles/abilities/bebop/bebop_sticky_bomb_cast.vpcf", index = 527, entity = bot })
  X.track_particle({ name = STICKY, index = 528, entity = viewer }) -- his on you
  S.zones = {}
  run(w0, 0.5)
  assert(#zones_of("circle") == 0, "sticky bomb carried: your own bomb drawn on the bot that copied your cast")
  -- on you: its mark is cast at you, no ring to walk out of
  local w = world(spell, actor(515, 1500, 0, 0, "citadel_ability_sticky_bomb", {}))
  X.track_particle({ name = STICKY, index = 515, entity = viewer })
  S.zones = {}
  run(w, 0.5)
  assert(#zones_of("circle") == 0, "sticky bomb carried: a ring on you")
  -- blown: nothing left, its particle a moment late to go
  local trooper = mkproj(517, 200, -600, 0, nil, "C_NPC_Trooper")
  local w2 = world(spell, actor(516, 1500, 0, 0, "citadel_ability_sticky_bomb", {}), { trooper })
  X.track_particle({ name = STICKY, index = 517, entity = trooper })
  run(w2, 3.8)
  S.zones = {}
  step(w2)
  assert(#zones_of("circle") == 0, "sticky bomb carried: still a ring once it has blown")
end)

-- Gravestone: a 6.5 m ring on the skeleton from its warning, following it, timed 0.26 s on. Graves far
-- off and behind you, the skeleton in front: Dodge Arc goes by the skeleton (no new local: the chunk is full)
entry("graves_gravestone", function(spell)
  local skele, _, pos = mkproj(531, 200, -300, 0, nil, "CNPC_NecroSkele")
  local w = world(spell, actor(530, -3000, -600, 0, "ability_necro_gravestone", {}), { skele })
  local saved = utils
  utils, nums.sp_fov = { get_camera_angles = function() return { pitch = 0, yaw = 0 } end }, 180 -- facing +x
  X.track_particle({ name = "particles/abilities/necro/necro_ghoul_warning.vpcf", index = 531, entity = skele })
  local t0 = S.now
  S.zones = {}
  step(w)
  utils, nums.sp_fov = saved, 360
  local z = zones_of("circle")[1]
  assert(z and math.abs(z.r - 6.5 * UPM) < 1 and z.x == 200 and math.abs(z.at - (t0 + 0.26)) < 1e-6,
    "gravestone: no 6.5 m ring on the skeleton timed 0.26 s from its warning, Graves out of the Dodge Arc")
  pos[1] = 260 -- it keeps coming: the ring goes with it
  S.zones = {}
  step(w)
  z = zones_of("circle")[1]
  assert(z and z.x == 260 and math.abs(z.at - (t0 + 0.26)) < 1e-6, "gravestone: the ring doesn't follow the skeleton")
end, function(spell)
  -- blown: nothing left once its fuse is out
  local skele = mkproj(533, 200, -300, 0, nil, "CNPC_NecroSkele")
  local w = world(spell, actor(532, -3000, -600, 0, "ability_necro_gravestone", {}), { skele })
  X.track_particle({ name = "particles/abilities/necro/necro_ghoul_warning.vpcf", index = 533, entity = skele })
  run(w, 0.6)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "gravestone: still a ring once the skeleton has blown")
  -- an ally's Graves: her skeletons are never drawn
  local mate = actor(534, -3000, -600, 0, "ability_necro_gravestone", {})
  local skele2 = mkproj(535, 200, -300, 0, nil, "CNPC_NecroSkele")
  local w2 = world(spell, mate, { skele2 })
  local same = HERO_LIB.is_same_team
  HERO_LIB.is_same_team = function(_, p) return p == mate end
  X.track_particle({ name = "particles/abilities/necro/necro_ghoul_warning.vpcf", index = 535, entity = skele2 })
  S.zones = {}
  step(w2)
  HERO_LIB.is_same_team = same
  assert(#zones_of("circle") == 0, "gravestone: an ally's skeleton drawn")
end)

-- Itani Lo Sahn's mark: cast at you from the moment "cursed" comes on you, its blast timed 1.5 s on
entry("apollo_ultimate_mark", function(spell)
  local apollo = actor(220, 2400, 0, 0, "ability_fencer_ultimate", {})
  local w = world(spell, apollo)
  step(w)
  X.track_modifier_add(mod("ability_fencer_ultimate/cursed"), viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 1.5)) < 1e-6, "itani lo sahn mark: not cast at you, timed 1.5 s on, once marked")
  assert(z.danger == 4 and z.low_danger == 5, "itani lo sahn mark: not danger 4, 5 at low health")
end, function(spell)
  -- his mark on another hero is not on you
  local victim = actor(221, 300, -100, 0, nil, {})
  local w = world(spell, actor(222, 300, 0, 0, "ability_fencer_ultimate", {}), { victim })
  step(w)
  X.track_modifier_add(mod("ability_fencer_ultimate/cursed"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "itani lo sahn mark: cast at you with his mark on someone else")
end)

end

do -- Holliday's Powder Keg, in a block of its own: the main chunk is at Lua's 200 locals

local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Powder Keg: a line off the rolling keg (m_particle astro_barrel_rope_burn), Radius 6 m each side and
-- untimed at its end, as she can shoot it anywhere on its way; its ring on the keg as it rolls; stopped,
-- that ring alone; meleed on, a lane from where it lay, not from where it was thrown
local KEG = "particles/abilities/astro/astro_barrel_rope_burn.vpcf"
entry("holliday_powder_keg", function(spell)
  local holliday = actor(740, 6400, 0, 0, "ability_explosive_barrel", { Radius = 6 })
  local keg, _, pos = mkproj(741, 6600, 0, 22, KEG)
  local w = world(spell, holliday, { keg })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 800 / 60 end
  assert_lane(6600, 22, 6, 160 + 6, nil, "powder keg") -- drawn a ring's width past where it stops
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].around and math.abs(lane[1].speed - 800) < 1 and math.abs(lane[1].r - 6 * UPM) < 1,
    "powder keg: lane not 6 m wide, timed by its 800 u/s roll")
  -- one ring, on the keg, untimed: none at the lane's end, which the lane's own round end covers
  local rings = zones_of("circle")
  assert(#rings == 1 and not rings[1].at and math.abs(rings[1].r - 6 * UPM) < 1
    and math.abs(rings[1].x - (pos[1] - 800 / 60)) < 1, "powder keg: not one untimed 6 m ring, on the keg")
  -- it stops: its 6 m ring on it, alone, untimed, for as long as it lies there
  for _ = 1, 60 do S.zones = {}; step(w) end
  rings = zones_of("circle")
  assert(#rings == 1 and not rings[1].at and math.abs(rings[1].x - pos[1]) < 1 and #zones_of("lane") == 0,
    "powder keg: a keg lying still is not its 6 m ring alone")
  -- meleed on at 1800 u/s, across: its lane runs from where it lay, along +y
  local lay = pos[1]
  for _ = 1, 20 do S.zones = {}; step(w); pos[2] = pos[2] + 1800 / 60 end
  lane = zones_of("lane")
  assert(#lane == 1 and math.abs(lane[1].x - lay) < 1 and math.abs(lane[1].y) < 1
    and math.abs(lane[1].bx - lay) < 1 and lane[1].by > 100 * UPM and math.abs(lane[1].speed - 1800) < 1,
    "powder keg: a keg meleed on not laned from where it lay, at its new speed")
end, function(spell)
  -- the blast and the burn on its victims are their own particles: no keg to draw
  local holliday = actor(742, 6400, 0, 0, "ability_explosive_barrel", {})
  local blast = mkproj(743, 6600, 0, 0, "particles/abilities/astro/astro_barrel_explode.vpcf")
  local ready = mkproj(744, 6600, 0, 0, "particles/abilities/astro/astro_barrel_readytoexplode_mesh.vpcf")
  run(world(spell, holliday, { blast, ready }), 0.4)
  assert(count_groups(spell) == 0, "powder keg: its blast taken for a keg")
  -- shot: the keg is gone, and its lane and ring with it, its fuse particle kept or not: followed
  -- where the keg had been, its ring stayed there for seconds (replay 2026-11-20 16-46)
  local h2 = actor(745, 6400, 0, 0, "ability_explosive_barrel", {})
  local keg, _, pos = mkproj(746, 6600, 0, 22, KEG)
  local w = world(spell, h2, { keg })
  X.track_particle({ name = KEG, entity = keg, index = 1501 })
  for _ = 1, 20 do
    S.zones = {}
    X.update_particle({ index = 1501, control_point = 0, position = Vector(pos[1], pos[2], pos[3]) })
    step(w)
    pos[1] = pos[1] + 800 / 60
  end
  assert(#S.zones > 0, "powder keg: nothing drawn while it rolls")
  keg.valid = function() return false end
  table.remove(w.all, 2)
  for _ = 1, 40 do
    S.zones = {}
    step(w)
    assert(#S.zones == 0, "powder keg: area left after it blew")
  end
  -- her fuse particle made on her, the keg still in her hand: no ring on her
  local h3 = actor(747, 6400, 0, 0, "ability_explosive_barrel", {})
  local w3 = world(spell, h3)
  X.track_particle({ name = KEG, entity = h3, index = 1502 })
  for _ = 1, 30 do
    S.zones = {}
    X.update_particle({ index = 1502, control_point = 0, position = Vector(6400, 0, 40) })
    step(w3)
    assert(#S.zones == 0, "powder keg: a ring on Holliday, from the fuse on the keg in her hand")
  end
end)

end

do -- Rem's, in a block of their own: the main chunk is at Lua's 200 locals

-- Pillow Toss: a lob (1300 u/s along his aim, 120 up, gravity 0.5), its 5 m burst where it comes down,
-- timed. His toss clip lobs it at once from his chest; the pillow, once followed, takes over
entry("rem_pillow_toss", function(spell)
  local G = 800 * 0.5
  local c, s = math.cos(math.rad(5)), math.sin(math.rad(5))
  local vx, vz = 1300 * c, 1300 * s + 120
  -- aimed 5 deg up from 36 u, far off your way: it comes down here, then
  local touch = (vz + math.sqrt(vz * vz + 2 * G * 36)) / G
  local wx = 3000 + vx * touch
  local rem = actor(480, 3000, 3000, 0, "ability_familiar_ability02", { Radius = 5 })
  local pillow, pst, pos = mkproj(481, 3000, 3000, 36, nil)
  local w = world(spell, rem, { pillow })
  step(w)
  rem.m_angEyeAngles = { pitch = -5, yaw = 0 }
  X.track_animation(rem, { name = "ability_hit_the_sack_toss", duration = 0.77 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.x - wx) < 1 * UPM and math.abs(zn.y - 3000) < 1 and math.abs(zn.r - 5 * UPM) < 1
    and math.abs(zn.at - (t0 + touch)) < 0.05,
    ("pillow toss: his toss clip's lob not drawn where and when it comes down (%.1f m off)")
      :format(zn and math.abs(zn.x - wx) / UPM or -1))
  -- the pillow itself, followed: drawn where it comes down, the lob off his clip given way to it
  pst.particles[1] = "particles/abilities/familiar/familiar_pillow_projectile.vpcf"
  for i = 1, 12 do
    local t = i / 60
    pos[1], pos[3] = 3000 + vx * t, 36 + vz * t - 0.5 * G * t * t
    S.zones = {}
    step(w)
  end
  S.zones = {} -- every group drawn, as the game does (step draws only one of them)
  for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  local zs = zones_of("circle")
  assert(#zs == 1 and math.abs(zs[1].x - wx) < 1 * UPM and math.abs(zs[1].at - (t0 + touch)) < 0.05,
    ("pillow toss: followed, %d areas, not one where it comes down"):format(#zs))

  -- tossed at you (you stand at 0, -600): it bursts on you as it gets there, its whole 5 m round,
  -- not a 0.9 m lane a step clears (the 2026-11-20 replays' hits were all 2-6.5 m off it)
  local rem2 = actor(487, -1300, -600, 0, "ability_familiar_ability02", { Radius = 5 })
  local w2 = world(spell, rem2)
  step(w2)
  rem2.m_angEyeAngles = { pitch = -5, yaw = 0 }
  X.track_animation(rem2, { name = "ability_hit_the_sack_toss", duration = 0.77 })
  local t2 = S.now
  S.zones = {}
  step(w2)
  zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.x) <= 1.5 * UPM and math.abs(zn.y + 600) < 1 and math.abs(zn.r - 5 * UPM) < 1
    and math.abs(zn.at - (t2 + 1300 / vx)) < 0.05,
    "pillow toss: tossed at you, its burst not drawn on you as it gets there")
end, function(spell)
  -- his cast effect is not the pillow
  local rem = actor(482, 9600, 0, 0, "ability_familiar_ability02", {})
  local cast = mkproj(483, 9800, 0, 0, "particles/abilities/familiar/familiar_pillow_cast.vpcf")
  run(world(spell, rem, { cast }), 0.4)
  assert(count_groups(spell) == 0, "pillow toss: his cast effect taken for the pillow")
end)

-- Nap Time: cast at you from the moment his stare comes on you, timed 1.9 s on (his channel), and still
-- once the stare is off, up to the hit
entry("rem_nap_time", function(spell)
  local rem = actor(484, 3000, 0, 0, "ability_familiar_ability01", { Radius = 19 })
  local w = world(spell, rem)
  step(w)
  local stare = mod("ability_familiar_ability01/staring")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { stare } end
  X.track_modifier_add(stare, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 1.9)) < 1e-6, "nap time: not cast at you, timed 1.9 s on, once stared at")
  viewer.get_modifiers = mods
  while S.now < t0 + 1.7 do step(w) end
  S.zones = {}
  step(w)
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 1.9)) < 1e-6, "nap time: dropped before its hit")
end, function(spell)
  -- his stare on another hero, or Pillow Toss's channel on you: nothing
  local victim = actor(485, 300, -600, 0, nil, {})
  local rem = actor(486, 300, 0, 0, "ability_familiar_ability01", {})
  local w = world(spell, rem, { victim })
  step(w)
  X.track_modifier_add(mod("ability_familiar_ability01/staring"), victim)
  X.track_modifier_add(mod("ability_familiar_ability02/channeling"), viewer)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "nap time: cast at you with no stare on you")
end)

end

do -- Violet's, in a block of their own: the main chunk is at Lua's 200 locals

-- where a lane drawn from (x, y) to (bx, by) is across at `at_x`
local function lane_y_at(z, at_x) return z.y + (z.by - z.y) * (at_x - z.x) / (z.bx - z.x) end

-- Living Ink: a 0.76 m lane off the stroke at its 1380 u/s, on from where it is toward where she aims,
-- not along the way it has come; turned, the lane turns with her
entry("violet_living_ink", function(spell)
  local violet = actor(510, -2000, 0, 0, "ability_artist_homingbrush", { Radius = 2.5 })
  violet.m_angEyeAngles = { pitch = 0, yaw = 0 } -- along +x: her aim meets no wall 105 m out
  local ink, _, pos = mkproj(511, -1900, 300, 60, "particles/abilities/artist/artist_homingbrush_projectile.vpcf")
  local w = world(spell, violet, { ink })
  for _ = 1, 12 do S.zones = {}; step(w); pos[1] = pos[1] + 1380 / 60 end -- flying parallel to her aim
  local lane = zones_of("lane")
  assert(#lane == 1 and lane[1].speed == 1380 and math.abs(lane[1].r - 0.76 * UPM) < 1,
    "living ink: no 0.76 m lane off the stroke timed at its 1380 u/s")
  local z = lane[1]
  assert(math.abs(z.x - (pos[1] - 1380 / 60)) < 1 and math.abs(z.y - 300) < 1, "living ink: lane not from the stroke")
  local aim_end = -2000 + 105 * UPM
  assert(math.abs(lane_y_at(z, aim_end)) < 20,
    ("living ink: lane not toward her aim (%.0f u off it at its end)"):format(lane_y_at(z, aim_end)))
  -- she turns to +y: the lane swings round with her
  violet.m_angEyeAngles = { pitch = 0, yaw = 90 }
  S.zones = {}; step(w)
  z = zones_of("lane")[1]
  assert(z and z.by - z.y > math.abs(z.bx - z.x), "living ink: the lane did not turn with her aim")
end, function(spell)
  -- the stroke's head, trail and burst are not the stroke
  local violet = actor(512, -2000, 0, 0, "ability_artist_homingbrush", {})
  local head = mkproj(513, -1800, 0, 60, "particles/abilities/artist/artist_homingbrush_projectile_head.vpcf")
  local trail = mkproj(514, -1800, 0, 60, "particles/abilities/artist/artist_homingbrush_projectile_trail.vpcf")
  local burst = mkproj(515, -1800, 0, 60, "particles/abilities/artist/artist_homing_projectile_explode.vpcf")
  run(world(spell, violet, { head, trail, burst }), 0.4)
  assert(count_groups(spell) == 0, "living ink: its head, trail or burst taken for the stroke")
end)

-- Flow State: a 2 m lane along the floor off the rolling brush at 975 u/s, turned by her yaw alone: aimed
-- down at the floor in front of her, it still runs on ahead, level
entry("violet_flow_state", function(spell)
  local violet = actor(516, -2000, 0, 0, "ability_artist_rollingprojectile", {})
  violet.m_angEyeAngles = { pitch = 20, yaw = 0 } -- her aim meets the floor ~5 m out, behind the brush
  local brush, _, pos = mkproj(517, -1600, 200, 8, "particles/abilities/artist/artist_slide_brush.vpcf")
  local w = world(spell, violet, { brush })
  for _ = 1, 12 do S.zones = {}; step(w); pos[1] = pos[1] + 975 / 60 end
  local z = zones_of("lane")[1]
  assert(z and z.speed == 975 and math.abs(z.r - 2 * UPM) < 1, "flow state: no 2 m lane off the brush at 975 u/s")
  assert(z.bx > z.x + 1000 and z.by < z.y and math.abs(z.bz - z.z) < 1,
    ("flow state: lane not on ahead, level, toward her yaw (%.0f, %.0f, %.0f -> %.0f, %.0f, %.0f)")
      :format(z.x, z.y, z.z, z.bx, z.by, z.bz))

  -- her cast clip throws the lane before the brush is seen: level along her yaw, aimed up or not
  local violet2 = actor(521, 4000, 0, 0, "ability_artist_rollingprojectile", {})
  local w2 = world(spell, violet2)
  step(w2)
  violet2.m_angEyeAngles = { pitch = -30, yaw = 0 }
  X.track_animation(violet2, { name = "ability_inkwash", duration = 1 })
  step(w2)
  local th
  for _, r in pairs(S.list) do if r.thrower == violet2 then th = r end end
  local a, b = th and th.path[1], th and th.land
  assert(a and b.x - a.x > 1000 and math.abs(b.z - a.z) < 1 and math.abs(b.y - a.y) < 1,
    "flow state: no level lane thrown along her yaw from her clip")
end, function(spell)
  -- the fan and helper particles are not the brush
  local violet = actor(518, -2000, 0, 0, "ability_artist_rollingprojectile", {})
  local fan = mkproj(519, -1800, 0, 8, "particles/abilities/artist/artist_slide_brush_fan.vpcf")
  local helper = mkproj(520, -1800, 0, 8, "particles/abilities/artist/artist_slide_brush_helper.vpcf")
  run(world(spell, violet, { fan, helper }), 0.4)
  assert(count_groups(spell) == 0, "flow state: its fan or helper taken for the brush")
end)

-- Still Life: from her channel, cast at you while her buildup is on you, timed 2.6 s on (the channel;
-- the stun landed 2.60 s after the buildup in game, its flight not added). Cancelled (her channel gone
-- early), it is off
entry("violet_still_life", function(spell)
  -- she cancels 1 s in (or you walk out of range and it breaks), your buildup still fading: off once her
  -- channel has gone unseen for 1.5 scans
  local violet2, st2 = actor(524, 3000, 0, 0, "ability_artist_tether", {})
  local w2 = world(spell, violet2)
  st2.mods = { mod("ability_artist_tether/self") }
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mod("ability_artist_tether/buildup") } end
  run(w2, 1)
  S.zones = {}
  step(w2)
  assert(#zones_of("target") == 1, "still life: not cast at you while she channels")
  st2.mods = {}
  run(w2, 0.4)
  for _ = 1, 60 do
    S.zones = {}
    step(w2)
    assert(#zones_of("target") == 0, "still life: still cast at you after she cancelled")
  end
  viewer.get_modifiers = mods

  local violet, st = actor(521, 3000, 0, 0, "ability_artist_tether", { AbilityCastRange = 25 })
  local w = world(spell, violet)
  st.mods = { mod("ability_artist_tether/self") }
  local g = run(w, 0.2)
  assert(g, "still life: no group from her channel")
  S.zones = {}
  step(w)
  assert(#zones_of("target") == 0, "still life: cast at you with no buildup on you")
  viewer.get_modifiers = function() return { mod("ability_artist_tether/buildup") } end
  local at = g.first + 2.6
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - at) < 1e-6, "still life: not cast at you, timed 2.6 s on")
  viewer.get_modifiers = mods
end, function(spell)
  -- her buildup on another hero, her channel without it on you, or the buildup with no channel: nothing
  local victim = actor(522, 300, -600, 0, nil, {})
  local violet, st = actor(523, 300, 0, 0, "ability_artist_tether", {})
  local w = world(spell, violet, { victim })
  st.mods = { mod("ability_artist_tether/self") }
  step(w)
  X.track_modifier_add(mod("ability_artist_tether/buildup"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "still life: cast at you with no buildup on you")
  local violet2 = actor(525, 300, 0, 0, "ability_artist_tether", {})
  local w2 = world(spell, violet2)
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mod("ability_artist_tether/buildup") } end
  X.track_modifier_add(mod("ability_artist_tether/buildup"), viewer)
  S.zones = {}
  run(w2, 0.4)
  viewer.get_modifiers = mods
  assert(#zones_of("target") == 0, "still life: cast at you with no channel of hers")
end)

end

-- Sand Blast: a 14 m wave along his aim from his cast clip, timed 0.3 s on
entry("krill_sand_blast", function(spell)
  local krill = actor(438, 7800, 0, 0, "ability_throw_sand", { AbilityCastRange = 25 }) -- not read: 14 m by choice
  local w = world(spell, krill)
  step(w)
  X.track_animation(krill, { name = "ability_throw_sand", duration = 0.8 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  -- the wave's shape: 2.5 m a side at him, its sides 28 deg apart, so they meet 10 m behind him
  local back = 2.5 * UPM / math.tan(math.rad(14))
  assert(z and math.abs(z.at - (t0 + 0.3)) < 1e-6 and math.abs(z.r - (14 * UPM + back)) < 1
    and math.abs(z.half - math.rad(14)) < 1e-6 and math.abs(z.near - back) < 1
    and math.abs(math.sqrt((z.x - 7800) ^ 2 + z.y ^ 2) - back) < 1,
    "sand blast: no 14 m wave, 5 m wide at him and 28 deg, timed 0.3 s after his clip")
end, function(spell)
  local krill = actor(439, 7800, 0, 0, "ability_throw_sand", {})
  local w = world(spell, krill)
  step(w)
  X.track_animation(krill, { name = "ability_burrow_start", duration = 1 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "sand blast: drawn without its clip")
end)

-- Napalm: a 20 m wave along his aim from his throw clip, 1 m wide at him and 28 deg, timed 0.15 s on
entry("infernus_napalm", function(spell)
  local inf = actor(542, 2000, 0, 0, "ability_incendiary_projectile", { AbilityCastRange = 20 })
  local w = world(spell, inf)
  step(w)
  X.track_animation(inf, { name = "incendiary_napalm_throw", duration = 1.0 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  local back = 0.5 * UPM / math.tan(math.rad(14)) -- its sides meet 2 m behind him
  assert(z and math.abs(z.at - (t0 + 0.15)) < 1e-6 and math.abs(z.r - (20 * UPM + back)) < 1
    and math.abs(z.half - math.rad(14)) < 1e-6 and math.abs(z.near - back) < 1,
    "napalm: no 20 m wave, 1 m wide at him and 28 deg, timed 0.15 s after his clip")
end, function(spell)
  local inf = actor(543, 2000, 0, 0, "ability_incendiary_projectile", {})
  local w = world(spell, inf)
  step(w)
  X.track_animation(inf, { name = "ability_flame_dash", duration = 1 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "napalm: drawn without its clip")
end)

-- Pain Battery: a 28 m wedge, 1 m a side at him and 10 deg, from his cast clip or his cast sound, timed 0.4 s on
entry("frank_pain_battery", function(spell)
  local frank = actor(546, 2000, 0, 0, "ability_frank_shocktarget2", { AbilityCastRange = 28 })
  local w = world(spell, frank)
  step(w)
  X.track_animation(frank, { name = "ability_pain_battery", duration = 1.0 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  local back = 1 * UPM / math.tan(math.rad(5))
  assert(z and math.abs(z.at - (t0 + 0.4)) < 1e-6 and math.abs(z.r - (28 * UPM + back)) < 1
    and math.abs(z.half - math.rad(5)) < 1e-6 and math.abs(z.near - back) < 1,
    "pain battery: no 28 m wedge, 1 m a side at him and 10 deg, timed 0.4 s after his clip")
  -- a recast while the clip still plays brings no clip: its cast sound starts it, once with a clip
  run(w, 1.5)
  local real_sound = sound
  sound = { name = function(h) return h end } -- the hash is the name here
  X.track_sound({ source = frank, soundevent_hash = "Frank.Pain.Battery.Cast" })
  local t1 = S.now
  X.track_sound({ source = frank, soundevent_hash = "Frank.Pain.Battery.Cast" })
  sound = real_sound
  S.zones = {}
  step(w)
  z = zones_of("cone")[1]
  assert(z and math.abs(z.at - (t1 + 0.4)) < 1e-6, "pain battery: no fan timed 0.4 s after his cast sound")
end, function(spell)
  local frank = actor(547, 2000, 0, 0, "ability_frank_shocktarget2", {})
  local w = world(spell, frank)
  step(w)
  X.track_animation(frank, { name = "dash_ground", duration = 1 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "pain battery: drawn without its clip")
end)

-- Shocking Reanimation: the particle he dies with starts an 18 m ring on him, timed to the blast 3 s on,
-- as a big area, and gone once he has blown
entry("frank_shocking_reanimation", function(spell)
  local frank = actor(548, 9600, 0, 0, "ability_frank_revive", { Radius = 18 })
  local w = world(spell, frank)
  step(w)
  X.track_particle({ name = "particles/abilities/frank/frank_revive_death.vpcf", entity = frank, index = 1590 })
  local died = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 18 * UPM) < 1 and math.abs(ring.x - 9600) < 1,
    "shocking reanimation: no 18 m ring on him")
  assert(ring.at and math.abs(ring.at - (died + 3)) < 1e-6 and not ring.lingers and ring.big,
    "shocking reanimation: the ring not timed to the blast 3 s on as a big area")
  run(w, 3.3)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "shocking reanimation: the ring still up after the blast")
  -- the entry needs an area up at the end: a second death
  X.track_particle({ name = "particles/abilities/frank/frank_revive_death.vpcf", entity = frank, index = 1591 })
  step(w)
end, function(spell)
  -- its ground area and the blast itself are not the tell
  local frank = actor(549, 9600, 0, 0, "ability_frank_revive", {})
  local w = world(spell, frank)
  X.track_particle({ name = "particles/abilities/frank/frank_revive_death_ground_proj.vpcf", entity = frank, index = 1592 })
  X.track_particle({ name = "particles/abilities/frank/frank_revive_explode.vpcf", entity = frank, index = 1593 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "shocking reanimation: its ground area or blast taken for the tell")
end)

-- Jar of the Dead: an arc off the lobbed jar's tracer (ability_necro_hauntingskull
-- m_szBulletTravelTracerParticle), its skulls going for you inside TargetSearchRadius 7 m, 0.15 s
-- after it lands
local function jar_positive(spell)
  local graves = actor(380, 9000, 0, 0, "ability_necro_hauntingskull", { TargetSearchRadius = 7 })
  local jar, _, pos = mkproj(381, 9400, 0, 400, "particles/abilities/necro/necro_haunting_skull_container_projectile.vpcf")
  local w = world(spell, graves, { jar })
  local x, z, vz = 9400, 400, -400
  for i = 1, 60 do
    x, z, vz = x + 400 / 60, z + vz / 60, vz - 800 / 60
    pos[1], pos[3] = x, z
    S.zones = {}
    local g = step(w)
    if g and g.land and g.land.z < 20 then
      assert_marker(g.land.x, 4, 7, "jar of the dead")
      local zn = zones_of("circle")[1]
      assert(zn and math.abs(zn.at - (g.lands_at + 0.15)) < 1e-6, "jar of the dead: not timed to its skulls, 0.15 s past landing")
      return
    end
    assert(i < 60, "jar of the dead: no landing predicted")
  end
end

local function jar_negative(spell)
  -- the skulls it lets out are not the jar
  local graves = actor(382, 9000, 0, 0, "ability_necro_hauntingskull", {})
  local skull = mkproj(383, 9400, 0, 100, "particles/abilities/necro/necro_haunting_skull_projectile.vpcf")
  run(world(spell, graves, { skull }), 0.4)
  assert(count_groups(spell) == 0, "jar of the dead: a skull taken for the jar")
end

-- and as the game reports it, fired as a bullet: its tracer never reached the client, so its arc is
-- drawn from where it left at 1200 u/s under gravity. From 100 u up, 27 deg up: lands 1.51 s on, 41.1 m out
local function jar_bullet(spell)
  local graves = actor(386, 9000, 0, 0, "ability_necro_hauntingskull", { TargetSearchRadius = 7 })
  local w = world(spell, graves)
  step(w)
  local n = math.sqrt(1 + 0.25)
  X.track_bullet({ weapon_name = "ability_necro_hauntingskull", shooter = graves,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.5 / n) })
  S.zones = {}
  local g = step(w)
  assert(g and g.shot and g.land, "jar of the dead: its bullet drew no lob")
  assert(math.abs(g.land.x - (9000 + 1073.3 * 1.508)) < 20 and g.land.z < 20, "jar of the dead: not landing where the throw does")
  assert(math.abs(g.lands_at - (S.now - 1 / 60 + 1.508)) < 0.05, "jar of the dead: its landing not timed by the throw")
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 7 * UPM) < 1 and math.abs(zn.at - (g.lands_at + 0.15)) < 1e-6,
    "jar of the dead: no 7 m area timed to its skulls")
end

local function jar_positive_all(spell)
  jar_bullet(spell)
  jar_positive(spell)
end

entry("graves_jar_of_the_dead", jar_positive_all, jar_negative)

-- Grasping Hands: drawn where its hands are, control point 0 of each ground particle (the others are
-- no place: one at the map's origin here, as the game's 58 points ran 54.6 m), neighbour to neighbour,
-- AuraRadius 0.75 m each side, untimed. Too few, or longer than a wall can be, and nothing is drawn
local WALL = "particles/abilities/necro/necro_wall.vpcf"
local function hand(i, x, y)
  X.track_particle({ name = WALL, index = 1000 + i })
  X.update_particle({ index = 1000 + i, control_point = 0, position = Vector(x, y, 10) })
  X.update_particle({ index = 1000 + i, control_point = 1, position = Vector(0, 0, 0) })
end
local function hands_world(h)
  local graves = actor(h, 9000, 0, 0, "ability_necro_zombiewall", {})
  local w = world(by_id["graves_grasping_hands"], graves)
  graves._hero_id = 76 -- she plays Graves (the id is on her first entry)
  step(w)
  return w
end
local function hands_positive(spell)
  local w = hands_world(384)
  hand(0, 9000 + 10 * UPM, 0)
  hand(1, 9000 + 11 * UPM, 0)
  for _ = 1, 20 do S.zones = {}; step(w) end
  assert(#zones_of("lane") == 0, "grasping hands: drawn from two spots, a guess")
  -- 16 hands 1 m apart from 10 m out, wavering up to 0.3 m off straight: one lane a pair, on them
  for i = 2, 15 do hand(i, 9000 + (10 + i) * UPM, 0.3 * UPM * math.sin(i)) end
  for _ = 1, 20 do S.zones = {}; step(w) end
  local lanes = zones_of("lane")
  assert(#lanes == 15, "grasping hands: " .. #lanes .. " pieces for 16 hands, want 15")
  for _, l in ipairs(lanes) do
    assert(math.abs(l.r - 0.75 * UPM) < 1e-6 and not l.at and not l.speed, "grasping hands: a piece not 0.75 m each side, untimed")
    for _, x in ipairs({ l.x, l.bx }) do
      assert(x >= 9000 + 10 * UPM - 1 and x <= 9000 + 25 * UPM + 1, "grasping hands: a piece off its hands (the junk point taken)")
    end
  end
  -- 2 m off its middle is clear of every piece
  local function on(x, y)
    for _, l in ipairs(lanes) do
      local ex, ey = l.bx - l.x, l.by - l.y
      local t = math.max(0, math.min(1, ((x - l.x) * ex + (y - l.y) * ey) / (ex * ex + ey * ey)))
      if (x - l.x - ex * t) ^ 2 + (y - l.y - ey * t) ^ 2 <= l.r ^ 2 then return true end
    end
    return false
  end
  assert(on(9000 + 17.5 * UPM, 0) and not on(9000 + 17.5 * UPM, 2 * UPM), "grasping hands: not drawn on its hands alone")
  -- its hands are up AbilityDuration 5 s from the first: their particles play on, the wall doesn't
  local w2 = hands_world(388)
  local t0 = S.now
  local function frame()
    for i = 0, 15 do X.update_particle({ index = 1200 + i, control_point = 0, position = Vector(9000 + (10 + i) * UPM, 0, 10) }) end
    S.zones = {}
    step(w2)
  end
  for i = 0, 15 do X.track_particle({ name = WALL, index = 1200 + i }) end
  while S.now - t0 < 4.9 do frame() end
  assert(#zones_of("lane") == 15, "grasping hands: gone before its 5 s were up")
  while S.now - t0 < 5.1 do frame() end
  assert(#zones_of("lane") == 0, "grasping hands: still drawn past its 5 s, its particles still playing")
  -- the entry needs an area up at the end: a fresh wall
  local w3 = hands_world(389)
  for i = 0, 15 do hand(40 + i, 9000 + (10 + i) * UPM, 0) end
  for _ = 1, 20 do S.zones = {}; step(w3) end
end

local function hands_negative(spell)
  -- her aim preview, the cast beam and the projectiles that lay it are not the wall
  local graves = actor(385, 9000, 0, 0, "ability_necro_zombiewall", {})
  local w = world(spell, graves)
  graves._hero_id = 76
  for i, name in ipairs({ "necro_wall_deploy", "necro_wall_beam", "necro_wall_projectile" }) do
    X.track_particle({ name = "particles/abilities/necro/" .. name .. ".vpcf", index = 1100 + i })
    X.update_particle({ index = 1100 + i, control_point = 0, position = Vector(9400, 0, 10) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "grasping hands: its preview, beam or projectiles taken for the wall")
  -- spots longer than a wall can be (26 m): not one wall, not drawn
  local w2 = hands_world(387)
  for i = 0, 3 do hand(20 + i, 9000 + (10 + i * 10) * UPM, 0) end
  for _ = 1, 20 do S.zones = {}; step(w2) end
  assert(#zones_of("lane") == 0, "grasping hands: spots 30 m end to end drawn as one wall")
end

entry("graves_grasping_hands", hands_positive, hands_negative)

do -- Grasping Hands from her cast clip: across her aim, 10 m out where it meets the floor, until its hands
  local graves = actor(390, 9000, 0, 0, "ability_necro_zombiewall", {})
  graves._hero_id = 76
  graves.m_angEyeAngles = { pitch = math.deg(math.atan(70, 10 * UPM)), yaw = 0 } -- eye 70 u up, floor 10 m out
  local w = world(by_id["graves_grasping_hands"], graves)
  graves._hero_id = 76
  step(w)
  X.track_animation(graves, { name = "ability_grasping_hands_start", duration = 0.53 })
  S.zones = {}; step(w)
  assert(#zones_of("lane") == 0, "grasping hands: her aim clip alone drew a wall")
  X.track_animation(graves, { name = "ability_grasping_hands", duration = 0.83 })
  S.zones = {}; step(w)
  local lanes = zones_of("lane")
  assert(#lanes >= 10, "grasping hands: not laid from her cast clip, " .. #lanes .. " pieces")
  local lo, hi = math.huge, -math.huge
  for _, l in ipairs(lanes) do
    assert(math.abs(l.x - (9000 + 10 * UPM)) < 2 and math.abs(l.bx - l.x) < 1, "grasping hands: clip wall not across her aim 10 m out")
    lo, hi = math.min(lo, l.y, l.by), math.max(hi, l.y, l.by)
  end
  assert(math.abs(lo + 7 * UPM) < 2 and math.abs(hi - 7 * UPM) < 2, "grasping hands: clip wall not 14 m centred on her aim")
  -- its hands, 3 m further out than she aimed, take over: one wall, theirs
  for i = 0, 14 do hand(60 + i, 9000 + 13 * UPM, (i - 7) * UPM) end
  for _ = 1, 20 do S.zones = {}; step(w) end
  for _, l in ipairs(zones_of("lane")) do
    assert(math.abs(l.x - (9000 + 13 * UPM)) < 2, "grasping hands: the clip's wall kept once its hands were seen")
  end
  -- a cast whose hands never come: gone wall_delay and CLEAR_DELAY after the clip
  local w2 = world(by_id["graves_grasping_hands"], graves)
  graves._hero_id = 76
  step(w2)
  X.track_animation(graves, { name = "ability_grasping_hands", duration = 0.83 })
  run(w2, 1.0)
  S.zones = {}; step(w2)
  assert(#zones_of("lane") > 0, "grasping hands: clip wall gone before its hands were due")
  run(w2, 1.0) -- pruned on the next scan, up to ~0.25 s on
  S.zones = {}; step(w2)
  assert(#zones_of("lane") == 0, "grasping hands: clip wall kept with no hands after it")
  print("OK: Grasping Hands laid from her cast clip across her aim, until its hands are seen")
end
;(function() -- its own function: the chunk is at Lua's 200-local limit
  -- her wall grown past wall_max (26 m) by her items, 36.3 m read in a match: still laid from her clip
  local graves = actor(396, 9000, 0, 0, "ability_necro_zombiewall", { ZombieWallLength = 36 })
  graves.m_angEyeAngles = { pitch = math.deg(math.atan(70, 10 * UPM)), yaw = 0 }
  local w = world(by_id["graves_grasping_hands"], graves)
  graves._hero_id = 76
  step(w)
  X.track_animation(graves, { name = "ability_grasping_hands", duration = 0.83 })
  S.zones = {}; step(w)
  assert(#zones_of("lane") >= 30, "grasping hands: her 36 m wall not laid from her clip, " .. #zones_of("lane") .. " pieces")
  print("OK: Grasping Hands as long as her wall reads, past wall_max")
end)()
;(function() -- its own function: the chunk is at Lua's 200-local limit
  -- cast again 2 s on, while the first is up: two walls, not one bent across both, the second timed
  -- from its own hands; her clip's wall drawn while the first's hands are still up
  local graves = actor(391, 9000, 0, 0, "ability_necro_zombiewall", {})
  local w3 = world(by_id["graves_grasping_hands"], graves)
  graves._hero_id = 76
  graves.m_angEyeAngles = { pitch = math.deg(math.atan(70, 10 * UPM)), yaw = 0 }
  step(w3)
  local function frame(n)
    for i = 0, 14 do X.update_particle({ index = 1300 + i, control_point = 0, position = Vector(9000 + 20 * UPM, (i - 7) * UPM, 10) }) end
    for i = 0, n - 1 do X.update_particle({ index = 1400 + i, control_point = 0, position = Vector(9000 + 13 * UPM, (i - 7) * UPM, 10) }) end
    S.zones = {}
    step(w3)
  end
  local t0 = S.now
  for i = 0, 14 do X.track_particle({ name = WALL, index = 1300 + i }) end
  while S.now - t0 < 1 do frame(0) end
  X.track_animation(graves, { name = "ability_grasping_hands", duration = 0.83 })
  frame(0)
  local near = 0
  for _, l in ipairs(zones_of("lane")) do if math.abs(l.x - (9000 + 10 * UPM)) < 2 then near = near + 1 end end
  assert(near >= 10, "grasping hands: her clip's wall not drawn while her last wall was up")
  while S.now - t0 < 2 do frame(0) end
  for i = 0, 14 do X.track_particle({ name = WALL, index = 1400 + i }) end
  while S.now - t0 < 3 do frame(15) end
  local a, b = 0, 0
  for _, l in ipairs(zones_of("lane")) do
    if math.abs(l.x - (9000 + 20 * UPM)) < 2 and math.abs(l.bx - l.x) < 1 then a = a + 1
    elseif math.abs(l.x - (9000 + 13 * UPM)) < 2 and math.abs(l.bx - l.x) < 1 then b = b + 1 end
  end
  assert(a == 14 and b == 14 and #zones_of("lane") == 28, "grasping hands: two walls drawn as " .. a .. "+" .. b .. " of " .. #zones_of("lane"))
  while S.now - t0 < 5.5 do frame(15) end
  for _, l in ipairs(zones_of("lane")) do
    assert(math.abs(l.x - (9000 + 13 * UPM)) < 2, "grasping hands: the first wall drawn past its 5 s")
  end
  assert(#zones_of("lane") == 14, "grasping hands: the second wall gone with the first's 5 s")
  print("OK: Grasping Hands cast again while up: two walls, each timed from its own hands")
end)()

-- Charged Shot: a lane off its bullet (8000 u/s, m_flBulletRadius 24 u), nothing while he charges
local function charged_positive(spell)
  local talon = actor(390, 9600, 0, 0, "ability_charged_shot", {})
  local w = world(spell, talon)
  X.track_bullet({ weapon_name = "ability_charged_shot", shooter = talon, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, "charged shot: the shot made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 24 / UPM, 254, nil, "charged shot")
  local l = zones_of("lane")
  assert(#l >= 1 and l[#l].speed == 8000, "charged shot: its lane not timed at 8000 u/s")
end

local function charged_negative(spell)
  -- his charge draws nothing: only the shot does
  local talon = actor(391, 9600, 0, 0, "ability_charged_shot", {})
  local w = world(spell, talon)
  X.track_particle({ name = "particles/abilities/archer/archer_charged_shot_channel.vpcf", entity = talon, index = 1301 })
  run(w, 0.6)
  assert(count_groups(spell) == 0, "charged shot: drawn while he charges")
end

entry("talon_charged_shot", charged_positive, charged_negative)

-- Sleep Dagger: a lane off its bullet (3500 u/s, m_flBulletRadius 24.5 u), the same way
local function dagger_positive(spell)
  local haze = actor(392, 9600, 0, 0, "ability_sleep_dagger", {})
  local w = world(spell, haze)
  X.track_bullet({ weapon_name = "ability_sleep_dagger", shooter = haze, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, "sleep dagger: the throw made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 24.5 / UPM, 266.7, nil, "sleep dagger")
  local l = zones_of("lane")
  assert(#l >= 1 and l[#l].speed == 3500, "sleep dagger: its lane not timed at 3500 u/s")
  clip_lane(spell, actor(394, 9600, 800, 0, "ability_sleep_dagger", {}), "ability_sleep_dagger", 0.2, 3500)
end

local function dagger_negative(spell)
  -- her gun's bullets aren't the dagger
  local haze = actor(393, 9600, 0, 0, "ability_sleep_dagger", {})
  local w = world(spell, haze)
  X.track_bullet({ weapon_name = "citadel_weapon_haze_set", shooter = haze, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "sleep dagger: her gun's bullet taken for the dagger")
end

entry("haze_sleep_dagger", dagger_positive, dagger_negative)

-- Spirit Lasso: a lane off its bullet (3500 u/s, m_flBulletRadius 32 u), 20 m long
local function lasso_positive(spell)
  local holliday = actor(398, 9600, 0, 0, "ability_gravity_lasso", { AbilityCastRange = 20 })
  local w = world(spell, holliday)
  X.track_bullet({ weapon_name = "ability_gravity_lasso", shooter = holliday, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, "spirit lasso: the throw made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 32 / UPM, 20, nil, "spirit lasso")
  local l = zones_of("lane")
  assert(#l >= 1 and l[#l].speed == 3500, "spirit lasso: its lane not timed at 3500 u/s")
end

local function lasso_negative(spell)
  -- her gun's bullets aren't the lasso
  local holliday = actor(399, 9600, 0, 0, "ability_gravity_lasso", {})
  local w = world(spell, holliday)
  X.track_bullet({ weapon_name = "citadel_weapon_astro_set", shooter = holliday, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "spirit lasso: her gun's bullet taken for the lasso")
end

entry("holliday_spirit_lasso", lasso_positive, lasso_negative)

-- Concussive Combustion: his charge particle starts a 12 m ring on him, timed to the blast 3.25 s on,
-- that follows him as he walks and is gone once he has blown
local function combustion_positive(spell)
  local inf, _, pos = actor(404, 9600, 0, 0, "ability_fire_bomb", { Radius = 12 })
  local w = world(spell, inf)
  step(w)
  X.track_particle({ name = "particles/abilities/inferno/inferno_fire_bomb_charge.vpcf", entity = inf, index = 1410 })
  local cast = S.now
  for _ = 1, 60 do pos[1] = pos[1] + 300 / 60; step(w) end -- he walks 1 s
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 12 * UPM) < 1, "concussive combustion: no 12 m ring on him")
  assert(math.abs(ring.x - pos[1]) < 1, "concussive combustion: the ring didn't follow him")
  assert(ring.at and math.abs(ring.at - (cast + 3.25)) < 1e-6 and not ring.lingers and ring.big,
    "concussive combustion: the ring not timed to the blast as a big area")
  for _ = 1, 150 do step(w) end -- 3.5 s on: blown
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "concussive combustion: the ring still up after the blast")
  -- the entry needs an area up at the end: a second cast
  X.track_particle({ name = "particles/abilities/inferno/inferno_fire_bomb_charge.vpcf", entity = inf, index = 1411 })
  step(w)
end

local function combustion_negative(spell)
  -- the blast itself is not a charge
  local inf = actor(405, 9600, 0, 0, "ability_fire_bomb", {})
  local w = world(spell, inf)
  X.track_particle({ name = "particles/abilities/inferno/inferno_fire_bomb_explode.vpcf", entity = inf, index = 1412 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "concussive combustion: its blast taken for a charge")
end

entry("infernus_concussive_combustion", combustion_positive, combustion_negative)

do -- Ivy's, in a block of their own: the main chunk is at Lua's 200 locals

-- Entangling Thorns: lobbed as a bullet (1800 u/s, gravity 1.5); the 6 m field it leaves is up,
-- untimed, for 4 s past the landing, then gone
local function thorns_positive(spell)
  local ivy = actor(406, 9000, 0, 0, "citadel_ability_tengu_urn", { Radius = 6 })
  local w = world(spell, ivy)
  step(w)
  local n = math.sqrt(1 + 0.04)
  X.track_bullet({ weapon_name = "citadel_ability_tengu_urn", shooter = ivy,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20, "entangling thorns: its bullet drew no lob to the ground")
  local landed = g.lands_at
  while S.now < landed + 3.5 do step(w) end -- lying there 3.5 s on
  S.zones = {}
  step(w)
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 6 * UPM) < 1 and not zn.at, "entangling thorns: no untimed 6 m field 3.5 s after it landed")
  assert(math.abs(zn.x - g.land.x) < 1, "entangling thorns: the field not where it landed")
  while S.now < landed + 4 + U.CFG.CLEAR_DELAY + U.CFG.SCAN_EVERY + 0.05 do step(w) end -- dropped on the next scan
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "entangling thorns: the field still up past its 4 s")
  -- the entry needs an area up at the end: a second throw
  X.track_bullet({ weapon_name = "citadel_ability_tengu_urn", shooter = ivy,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  step(w)
end

local function thorns_negative(spell)
  -- her gun's bullets aren't the urn
  local ivy = actor(407, 9000, 0, 0, "citadel_ability_tengu_urn", {})
  local w = world(spell, ivy)
  X.track_bullet({ weapon_name = "citadel_weapon_tengu_set", shooter = ivy, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "entangling thorns: her gun's bullet taken for the urn")
  -- but Debug Mode keeps it, by name, for what a big hit lists before it
  local kept = false
  for _, r in ipairs(S.recent or {}) do kept = kept or r.what == "bullet citadel_weapon_tengu_set" end
  assert(kept, "an enemy's unmatched bullet not kept for a big hit's log")
end

entry("ivy_entangling_thorns", thorns_positive, thorns_negative)

-- Frost Grenade: lobbed as a bullet (1600 u/s, gravity 1.0); a 6.5 m burst where it lands, timed to
-- it, or on the first hero its arc meets: you always, another hero with Unit Collision on
local function frost_positive(spell)
  local n = math.sqrt(1 + 0.04)
  local function throw(kelvin)
    X.track_bullet({ weapon_name = "ability_ice_grenade", shooter = kelvin,
      start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  end
  local function burst(w)
    S.zones = {}
    step(w)
    return zones_of("circle")[1]
  end
  local you_pos = { 0, -600, 0 }
  local you = mkpawn(417, you_pos, nil, { mods = {}, particles = {} })
  local other_pos = { 0, 3000, 0 }
  local other = mkpawn(418, other_pos, nil, { mods = {}, particles = {} })
  local kelvin = actor(414, 9000, 0, 0, "ability_ice_grenade", { Radius = 6.5 })
  local w = world(spell, kelvin, { other })
  S.me = you
  step(w)
  throw(kelvin)
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20, "frost grenade: its bullet drew no lob to the ground")
  local zn = burst(w)
  assert(zn and math.abs(zn.r - 6.5 * UPM) < 1 and zn.at and math.abs(zn.at - g.lands_at) < 0.05
    and math.abs(zn.x - g.land.x) < 1, "frost grenade: no 6.5 m burst where it lands, timed to it")
  -- the hit time holds as it flies, not its whole flight again from each frame
  for _ = 1, 10 do step(w) end
  zn = burst(w)
  assert(zn and math.abs(zn.at - g.lands_at) < 1e-6, "frost grenade: its hit time moved as it flew")
  -- you stand under its arc, still to come: it bursts on you, as it reaches you
  local i = math.floor(#g.path * 0.7)
  local p = g.path[i]
  you_pos[1], you_pos[2], you_pos[3] = p.x, p.y, p.z - 40
  zn = burst(w)
  assert(zn and math.abs(zn.x - p.x) < 40 and zn.at < g.lands_at - 0.1
    and math.abs(zn.at - (g.first + (i - 1) * U.CFG.ARC_DT)) < 0.05, "frost grenade: no burst on you in its way")
  -- Debug Mode, as it blows: how far its drawn arc passed you, to size a hero's body round it (ARC_BODY)
  local blast_log
  local real_print = print
  print = function(s) if tostring(s):find("kelvin_ice_grenade_explode", 1, true) then blast_log = tostring(s) end end
  X.track_particle({ name = "particles/abilities/kelvin/kelvin_ice_grenade_explode.vpcf", index = 503 })
  X.update_particle({ index = 503, control_point = 0, position = Vector(p.x, p.y, p.z) })
  print = real_print
  assert(blast_log and blast_log:find("went off 0.0 m from you, its drawn arc passed 0.00 m from you, 1.0 m over your feet", 1, true),
    "frost grenade: its pass by you not measured: " .. tostring(blast_log))
  -- as measured in game (2026-11-11): its arc 0.67 m off your middle at 2.3 m up hits your shoulder;
  -- 0.63 m off at 2.45 m up it flies past your head
  you_pos[2], you_pos[3] = p.y + 0.67 * UPM, p.z - 2.3 * UPM
  zn = burst(w)
  assert(zn and math.abs(zn.x - p.x) < 60, "frost grenade: its arc past your shoulder not burst on you")
  you_pos[2], you_pos[3] = p.y + 0.63 * UPM, p.z - 2.45 * UPM
  zn = burst(w)
  assert(zn and math.abs(zn.x - g.land.x) < 1, "frost grenade: its arc past your head burst on you")
  -- a step off its arc: it flies on to the ground
  you_pos[2] = p.y + 3 * UPM
  zn = burst(w)
  assert(zn and math.abs(zn.x - g.land.x) < 1, "frost grenade: still bursting on you once off its arc")
  -- another hero in its way: only with Unit Collision on
  you_pos[1], you_pos[2], you_pos[3] = 0, -600, 0
  other_pos[1], other_pos[2], other_pos[3] = p.x, p.y, p.z - 40
  zn = burst(w)
  assert(zn and math.abs(zn.x - g.land.x) < 1, "frost grenade: Unit Collision off, cut on another hero")
  switch_off.sp_collide = nil
  zn = burst(w)
  switch_off.sp_collide = true
  assert(zn and math.abs(zn.x - p.x) < 40, "frost grenade: Unit Collision on, not cut on a hero in its way")
  other_pos[2] = 3000
  -- once it has burst it is no area: a parry that blocked it, ending, read it as still to come
  while S.now < g.lands_at + U.CFG.TAIL_GRACE + 0.05 do step(w) end
  assert(not burst(w), "frost grenade: its burst still an area after it went off")
  -- the entry needs an area up at the end: a second throw, once the first's group is dropped
  while S.now < g.lands_at + U.CFG.CLEAR_DELAY + U.CFG.SCAN_EVERY + 0.05 do step(w) end
  throw(kelvin)
  step(w)
end

local function frost_negative(spell)
  -- his gun's bullets aren't the grenade
  local kelvin = actor(415, 9000, 0, 0, "ability_ice_grenade", {})
  local w = world(spell, kelvin)
  X.track_bullet({ weapon_name = "citadel_weapon_kelvin_set", shooter = kelvin, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "frost grenade: his gun's bullet taken for the grenade")
end

entry("kelvin_frost_grenade", frost_positive, frost_negative)

-- Baba's Brew: the throw's bullet (ability_baba_hexing_brew_throw, 1300 u/s, gravity 1.85) lobs to the
-- ground with a 6 m burst there; her gun's bullets don't
entry("baba_brew", function(spell)
  local baba = actor(520, 9000, 0, 0, "ability_baba_hexing_brew", { Radius = 6 })
  local w = world(spell, baba)
  step(w)
  local n = math.sqrt(1 + 0.04)
  X.track_bullet({ weapon_name = "ability_baba_hexing_brew_throw", shooter = baba,
    start_pos = Vector(9000, 0, 100), direction = Vector(-1 / n, 0, 0.2 / n) })
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20 and g.land.x < 9000, "baba's brew: its bullet drew no lob to the ground")
  S.zones = {}
  step(w)
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 6 * UPM) < 1 and math.abs(zn.x - g.land.x) < 1, "baba's brew: no 6 m burst where it lands")
end, function(spell)
  local baba = actor(521, 9000, 0, 0, "ability_baba_hexing_brew", {})
  local w = world(spell, baba)
  X.track_bullet({ weapon_name = "citadel_weapon_baba_set", shooter = baba, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "baba's brew: her gun's bullet taken for the brew")
end)

-- Threadsap: a 3.5 m lane from Baba to where the thread ends (it comes back along it), and its area where it
-- stops, both timed no sooner than 0.5 s after the thread was seen, counting down from then. A thread already
-- past you still has you in its lane, and so does one stopped behind you
entry("baba_threadsap", function(spell)
  local baba = actor(522, -2000, 0, 0, "ability_baba_bubbling_brew", { ExplodeRadius = 3.5 })
  baba.m_angEyeAngles = { pitch = 0, yaw = 0 }
  local thread, _, pos = mkproj(523, -1900, 0, 60, "particles/abilities/baba/baba_bubbling_brew_projectile.vpcf")
  local w = world(spell, baba, { thread })
  local g
  for _ = 1, 6 do S.zones = {}; g = step(w) or g; pos[1] = pos[1] + 2600 / 60 end
  local z = zones_of("lane")[1]
  assert(z and g and z.speed == 2600 and math.abs(z.r - 3.5 * UPM) < 1 and math.abs(z.x + 2000) < 1
    and math.abs(z.px + 2000) < 1 and z.bx > pos[1] and math.abs(z.delay - (g.first + 0.5 - S.now)) < 1e-6,
    "threadsap: no 3.5 m lane from her toward her aim, held 0.5 s from the thread's sighting")
  -- stopped: its lane from her to it stays, and its area on it, timed 0.5 s from the sighting
  for _ = 1, 6 do S.zones = {}; step(w) end
  z = zones_of("lane")[1]
  local area = zones_of("circle")[1]
  assert(z and math.abs(z.x + 2000) < 1 and math.abs(z.bx - pos[1]) < 1,
    "threadsap: the stopped thread's lane not from her to it")
  assert(area and math.abs(area.r - 3.5 * UPM) < 1 and math.abs(area.x - pos[1]) < 1
    and math.abs(area.at - (g.first + 0.5)) < 1e-6, "threadsap: the stopped thread's area not timed 0.5 s from its sighting")
end, function(spell)
  local baba = actor(524, -2000, 0, 0, "ability_baba_bubbling_brew", {})
  local burst = mkproj(525, -1800, 0, 60, "particles/abilities/baba/baba_bubbling_brew_explode.vpcf")
  run(world(spell, baba, { burst }), 0.4)
  assert(count_groups(spell) == 0, "threadsap: its burst taken for the thread")
end)

-- Granny Long Legs' ground pound: her slam clip starts an 8 m ring on her, timed 0.65 s on, up to 1.0 s
-- after it at most, and gone as her stamp clip plays
entry("baba_ground_pound", function(spell)
  local baba, _, pos = actor(526, 9600, 0, 0, "ability_baba_bench_run", { Radius = 8 })
  local w = world(spell, baba)
  step(w)
  X.track_animation(baba, { name = "ability_bench_slam_start", duration = 0.7 })
  local cast = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 8 * UPM) < 1 and math.abs(ring.x - 9600) < 1, "ground pound: no 8 m ring on her")
  assert(ring.at and math.abs(ring.at - (cast + 0.65)) < 1e-6 and not ring.lingers,
    "ground pound: the ring not timed to the slam")
  -- she rises 2 m on her legs before the stamp: the ring stays on the floor, still on her
  pos[1], pos[3] = 9650, 2 * UPM
  S.zones = {}
  step(w)
  ring = zones_of("circle")[1]
  assert(ring and ring.z == 0 and math.abs(ring.x - 9650) < 1, "ground pound: the ring rose with her")
  pos[1], pos[3] = 9600, 0
  X.track_animation(baba, { name = "ability_bench_slam_hit", duration = 0.5 })
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "ground pound: the ring still up after her stamp clip")
  -- with no stamp clip seen, it is gone past 1.0 s
  X.track_animation(baba, { name = "ability_bench_slam_start", duration = 0.7 })
  run(w, 1.1)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "ground pound: the ring still up 1.1 s after the slam clip")
  -- the entry needs an area up at the end: a second slam
  X.track_animation(baba, { name = "ability_bench_slam_start", duration = 0.7 })
  step(w)
end, function(spell)
  -- her light kick under the buff is no slam
  local baba = actor(527, 9600, 0, 0, "ability_baba_bench_run", {})
  local w = world(spell, baba)
  step(w)
  X.track_animation(baba, { name = "ability_bench_quick_melee_lfoot", duration = 0.5 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "ground pound: drawn off her light kick")
end)

-- Stone Form: her stone particle starts a 5.75 m ring on her, timed 1.28 s on, on the floor as she rises
-- and with her as she steers, gone past 1.6 s
;(function() -- a function of its own: the main chunk is at Lua's 200 locals
entry("ivy_stone_form", function(spell)
  local ivy, _, pos = actor(528, 9600, 0, 0, "citadel_ability_tengu_stone_form", { Radius = 5.75 })
  ivy._hero_id = 20
  local w = world(spell, ivy)
  step(w)
  X.track_particle({ name = "particles/abilities/tengu/tengu_stone_form_model.vpcf", index = 9528, entity = ivy })
  local cast = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  -- as far as she can steer it by the slam: 8 m/s for what is left of its 1.28 s
  local function reach() return (5.75 + 8 * math.max(0, cast + 1.28 - S.now)) * UPM end
  assert(ring and math.abs(ring.r - reach()) < 1 and math.abs(ring.x - 9600) < 1, "stone form: no 5.75 m ring on her, out as far as she can steer it")
  assert(ring.at and math.abs(ring.at - (cast + 1.28)) < 1e-6 and not ring.lingers, "stone form: the ring not timed to the slam")
  pos[1], pos[3] = 9700, 180
  run(w, 1.0)
  S.zones = {}
  step(w)
  ring = zones_of("circle")[1]
  assert(ring and ring.z == 0 and math.abs(ring.x - 9700) < 1, "stone form: the ring rose with her, or stayed as she steered")
  assert(math.abs(ring.r - reach()) < 1 and ring.r < 8.5 * UPM, "stone form: its reach not shrinking as the slam comes")
  run(w, 0.3)
  S.zones = {}
  step(w)
  ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 5.75 * UPM) < 1, "stone form: past its slam, still wider than 5.75 m")
  pos[1], pos[3] = 9600, 0
  run(w, 1.7)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "stone form: the ring still up 1.7 s after she turned to stone")
  X.track_particle({ name = "particles/abilities/tengu/tengu_stone_form_model.vpcf", index = 9529, entity = ivy })
  step(w) -- the entry needs an area up at the end
end, function(spell)
  -- her slam's own burst, and another hero's stone particle, are no Stone Form
  local ivy = actor(529, 9600, 0, 0, "citadel_ability_tengu_stone_form", {})
  ivy._hero_id = 20
  local other = actor(530, 9000, 0, 0, "ability_baba_bench_run", {})
  other._hero_id = 88
  local w = world(spell, ivy, { other })
  step(w)
  X.track_particle({ name = "particles/abilities/tengu/tengu_stone_form_stomp.vpcf", index = 9530, entity = ivy })
  X.track_particle({ name = "particles/abilities/tengu/tengu_stone_form_model.vpcf", index = 9531, entity = other })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "stone form: drawn off her stomp, or off another hero")
end)

-- Air Drop: the hero she dropped wears m_ExplodingAllyModifier and falls: a 20 m area where his fall
-- ends, timed to it, Ivy's though it sits on him
entry("ivy_air_drop", function(spell)
  local ivy = actor(532, 9600, 0, 800, "citadel_ability_tengu_airlift", { OnLandDamageRadius = 20 })
  local ally, st, pos = actor(533, 9600, 0, 600, nil, {})
  ally._hero_id = 72
  local w = world(spell, ivy, { ally })
  step(w)
  st.mods = { mod("citadel_ability_tengu_airlift/modifier_airlift_exploding_ally") }
  -- dropped at 300 u/s along +x from 600 u up: under 800 u/s^2 he lands 1.22 s on, 367 u along
  local t0, vz, g, ring = S.now, 0, nil, nil
  for _ = 1, 12 do
    pos[1], pos[3], vz = pos[1] + 300 / 60, pos[3] + vz / 60, vz - 800 / 60
    S.zones = {}
    g = step(w) or g
    ring = zones_of("circle")[1] or ring
  end
  assert(g and g.owner == ivy, "air drop: not hers, the modifier on the hero she dropped")
  assert(ring and math.abs(ring.r - 20 * UPM) < 1, "air drop: no 20 m area under the hero she dropped")
  assert(math.abs(ring.x - 9967) < 0.5 * UPM and ring.z < 20, "air drop: its area not where his fall ends")
  assert(ring.at and math.abs(ring.at - (t0 + 1.22)) < 0.1, ("air drop: not timed to his landing (%.2f s)"):format((ring.at or 0) - t0))
end, function(spell)
  -- her own flight and buff, and the hero she still carries: no drop
  local ivy, st = actor(534, 9600, 0, 800, "citadel_ability_tengu_airlift", {})
  local ally, ast = actor(535, 9600, 0, 700, nil, {})
  ally._hero_id = 72
  local w = world(spell, ivy, { ally })
  st.mods = { mod("citadel_ability_tengu_airlift/modifier_base"), mod("citadel_ability_tengu_airlift/barrier_modifier") }
  ast.mods = { mod("citadel_ability_tengu_airlift/modifier_airlift_grab") }
  run(w, 0.4)
  assert(count_groups(spell) == 0, "air drop: drawn off her flight or buff, or the hero she carries")
end)
end)()

-- (inline, no locals: the main chunk is at Lua's 200-local limit)
-- Ground Strike: a 10 m, 120 deg fan from his clip, where he comes down along his aim kept 60 deg down,
-- facing it, and going with him as he steers the dive: from the ground 0.2 s after his legsmash clip; from 10 m up,
-- 0.2 s after the drop plus the 11.7 m dive at 50 m/s. Gone once it has hit, and not back as the
-- charge ends (it was drawn again 0.69 s after his clip)
entry("lash_ground_strike", function(spell)
  local lash, _, pos = actor(419, 9000, 0, 0, "citadel_ability_lash_down_strike", { Radius = 10 })
  local w = world(spell, lash)
  step(w)
  local up = 10 * UPM
  local dive = (up + 4) / math.sin(math.rad(60)) -- from just over his feet to the floor
  for _, c in ipairs({ { "ability_groundstrike_airdrop_start", up, 0.2 + dive / 1968.5, 9300 + dive / 2 },
                       { "ability_groundstrike_legsmash", 0, 0.2 + 4 / math.sin(math.rad(60)) / 1968.5, 9302.3 } }) do
    pos[1], pos[3] = 9000, c[2]
    X.track_animation(lash, { name = c[1], duration = 1 })
    local t0 = S.now
    pos[1] = 9300 -- he steers on: the fan goes with where he lands now, its hit time kept
    S.zones = {}
    step(w)
    local z = zones_of("cone")[1]
    assert(z and math.abs(z.at - (t0 + c[3])) < 1e-6 and math.abs(z.r - 10 * UPM) < 1
      and math.abs(z.half - math.rad(60)) < 1e-6 and math.abs(z.yaw) < 1e-6 and math.abs(z.x - c[4]) < 1,
      "ground strike: no 10 m, 120 deg fan where he lands, timed " .. c[3] .. " s after " .. c[1])
    X.track_animation(lash, { name = "landing_impact", duration = 0.8 }) -- Debug Mode measures it
    while S.now < t0 + c[3] + 0.02 do step(w) end
    -- the last strike's fan is up at the end, for the entry runner
    while c[2] > 0 and S.now < t0 + 1 do
      S.zones = {}
      step(w)
      assert(#zones_of("cone") == 0, ("ground strike: a fan up %.2f s after his clip, past its hit"):format(S.now - t0))
    end
  end
end, function(spell)
  -- his other clips start nothing
  local lash = actor(420, 9000, 0, 0, "citadel_ability_lash_down_strike", {})
  local w = world(spell, lash)
  step(w)
  X.track_animation(lash, { name = "jump_ground", duration = 0.83 })
  X.track_animation(lash, { name = "ability_deathslam_lift", duration = 1.67 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "ground strike: drawn without its clip")
end)

-- Death Slam: cast at you from the moment his lock-on mark comes on you, timed 0.7 s on (a player's grab
-- came 0.70-0.79 s on), and still once the mark is off, up to the hit: nothing refreshes its group meanwhile
entry("lash_death_slam", function(spell)
  local lash = actor(421, 3000, 0, 0, "citadel_ability_lash_ultimate", { AbilityCastRange = 20 })
  local w = world(spell, lash)
  step(w)
  local lockon = mod("citadel_ability_lash_ultimate/lockon") -- as it read on you in game
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { lockon } end
  X.track_modifier_add(lockon, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 0.7)) < 1e-6, "death slam: not cast at you, timed 0.7 s on, once locked on")
  assert(z.cc, "death slam: not crowd control, so Unstoppable is kept from it")
  viewer.get_modifiers = mods
  -- 0.5 s on, the mark off: still cast at you, timed as it was
  while S.now < t0 + 0.5 do step(w) end
  S.zones = {}
  step(w)
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 0.7)) < 1e-6, "death slam: dropped before its hit")
end, function(spell)
  -- in his range and in front of him, but not locked on: nothing (his aim isn't the tell), nor his
  -- mark on another hero
  local victim = actor(422, 300, -600, 0, nil, {})
  local lash = actor(423, 300, 0, 0, "citadel_ability_lash_ultimate", {})
  local w = world(spell, lash, { victim })
  step(w)
  X.track_modifier_add(mod("citadel_ability_lash_ultimate/lockon"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "death slam: cast at you with no lock on you")
end)

-- Knockdown (an item): cast at you from the moment its mark comes on you, timed 2.0 s on, by the
-- nearest enemy, whether his items read or not
entry("item_knockdown", function(spell)
  local foe = actor(424, 3000, 0, 0, nil, {}) -- he shows no Knockdown
  local w = world(spell, foe)
  step(w)
  local mark = mod("upgrade_target_stun/modifier_citadel_delayed_stun") -- as it read in game
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mark } end -- worn until the stun (`mark_only`)
  X.track_modifier_add(mark, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 2.0)) < 1e-6, "knockdown: not cast at you, timed 2.0 s on, once marked")
  -- a second one after the first was cleansed (while its old group is still kept): timed from its own mark
  viewer.get_modifiers = mods
  run(w, 0.8) -- cleansed: g.at_me becomes false, g still kept until t0 + 2.5
  viewer.get_modifiers = function() return { mark } end
  X.track_modifier_add(mark, viewer)
  local t_re = S.now
  S.zones = {}
  step(w)
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t_re + 2.0)) < 1e-6,
    "knockdown: a second one after a dispel reused the dispelled mark's timer")
  -- a second one once the first has hit, its group still kept (another enemy's shares it): timed from
  -- its own mark. On the first one's clock it was past due as it came, and never parried
  run(w, 2.2)
  X.track_modifier_add(mark, viewer)
  local t1 = S.now
  S.zones = {}
  step(w)
  z = zones_of("target")[1]
  viewer.get_modifiers = mods
  assert(z and math.abs(z.at - (t1 + 2.0)) < 1e-6, "knockdown: a second one after the first hit not timed from its own mark")
end, function(spell)
  -- its mark cleansed off you (Dispel Magic) before the stun: no longer cast at you. Kept to the hit, it
  -- spent Counterspell on nothing 0.4 s before it (2026-11-20)
  local foe0 = actor(439, 3000, 0, 0, nil, {})
  local w0 = world(spell, foe0)
  step(w0)
  local mark = mod("upgrade_target_stun/modifier_citadel_delayed_stun")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mark } end
  X.track_modifier_add(mark, viewer)
  S.zones = {}
  step(w0)
  local worn = #zones_of("target") == 1
  viewer.get_modifiers = mods
  S.zones = {}
  run(w0, 0.7)
  assert(worn, "knockdown: not cast at you with its mark on you")
  assert(#zones_of("target") == 0, "knockdown: still cast at you with its mark cleansed")
  -- its mark on another hero: nothing
  local victim = actor(425, 300, -600, 0, nil, {})
  local foe = actor(426, 300, 0, 0, "upgrade_target_stun", {})
  local w = world(spell, foe, { victim })
  step(w)
  X.track_modifier_add(mod("upgrade_target_stun/modifier_citadel_delayed_stun"), victim)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "knockdown: cast at you with its mark on another hero")
end)

-- Silence Wave (an item): a 4 m lane off its projectile at 2200 u/s, cast by the nearest enemy
entry("item_silence_wave", function(spell)
  local foe = actor(427, -2000, 0, 0, nil, {}) -- he shows no Silence Wave
  local wave, _, pos = mkproj(428, -1600, 0, 40, "particles/upgrades/silence_wave_projectile.vpcf")
  local w = world(spell, foe, { wave })
  for _ = 1, 12 do S.zones = {}; step(w); pos[1] = pos[1] + 2200 / 60 end
  local z = zones_of("lane")[1]
  assert(z and z.speed == 2200 and math.abs(z.r - 4 * UPM) < 1, "silence wave: no 4 m lane off the wave at 2200 u/s")
  -- from close by the scan finds it too late: its lane comes with its caster's two item clips, in the
  -- same frame and the cast first, along his aim, whatever his abilities show
  local near = actor(436, -2000, 0, 0, "citadel_ability_other", {})
  near.m_angEyeAngles = { pitch = 0, yaw = 0 }
  local w2 = world(spell, near)
  step(w2)
  X.track_animation(near, { name = "cast_start", duration = 0.67 })
  X.track_animation(near, { name = "aim_item", duration = 1.67 })
  S.zones = {}
  step(w2)
  z = zones_of("lane")[1]
  assert(z and z.speed == 2200, "silence wave: no lane from its caster's item clips")
  -- its cast sound throws it too (a player's wave plays no aim_item), once with the clips' lane
  local real_sound = sound
  sound = { name = function(h) return h end } -- the hash is the name here
  X.track_sound({ source = near, soundevent_hash = "Mods.Tech.Silence.Wave.Cast" })
  assert(count_groups(spell) == 1, "silence wave: thrown twice, by its clips and its sound")
  spell.cast_at = nil -- a rerun's clock and handles repeat: its last cast would read as this one's
  local snd = actor(438, -2000, 0, 0, nil, {})
  snd.m_angEyeAngles = { pitch = 0, yaw = 0 }
  local w3 = world(spell, snd)
  step(w3)
  X.track_sound({ source = snd, soundevent_hash = "Infernus.Footstep" })
  assert(count_groups(spell) == 0, "silence wave: thrown by a footstep")
  X.track_sound({ source = snd, soundevent_hash = "Mods.Tech.Silence.Wave.Cast" })
  S.zones = {}
  step(w3)
  z = zones_of("lane")[1]
  sound = real_sound
  assert(z and z.speed == 2200, "silence wave: no lane from its cast sound")
end, function(spell)
  -- an aim held, its click 0.4 s on (another item's): no wave
  local other = actor(437, -2000, 0, 0, nil, {})
  local w0 = world(spell, other)
  step(w0)
  X.track_animation(other, { name = "aim_item", duration = 1.67 })
  run(w0, 0.4)
  X.track_animation(other, { name = "cast_start", duration = 0.67 })
  run(w0, 0.2)
  assert(count_groups(spell) == 0, "silence wave: thrown by a held aim's click")
  -- a bot's Decay: both clips at once, as a wave's, but its preview just before them: no wave
  X.track_particle({ name = "particles/upgrades/rupture_projectile_preview.vpcf", index = 9001, entity = other })
  X.track_animation(other, { name = "cast_start", duration = 0.67 })
  X.track_animation(other, { name = "aim_item", duration = 1.67 })
  run(w0, 0.2)
  assert(count_groups(spell) == 0, "silence wave: thrown by clips that came with another item's preview")
  -- its rings and the wave's cone effect are not the projectile
  local rings = mkproj(430, -1800, 0, 40, "particles/upgrades/silence_wave_projectile_rings.vpcf")
  local cone = mkproj(431, -1800, 0, 40, "particles/upgrades/silence_wave.vpcf")
  run(world(spell, other, { rings, cone }), 0.4)
  assert(count_groups(spell) == 0, "silence wave: its rings or cone effect taken for the projectile")
end)

-- Slowing Hex and Spirit Sap (items): cast at you from their caster's clips when his aim began with their
-- preview, timed 0.05 s and the shot's flight; not from another item's preview
;(function() -- a function of its own: the main chunk is at Lua's 200 locals
-- A targeted item's cast sound (`cast_sound`: Slowing Hex, Spirit Sap, Decay) casts it at you alone, with no
-- clips (a sandbox bot plays no aim_item), timed by the flight as from the clips; his footstep casts nothing
function cast_sound_check(spell, hnd)
  spell.cast_at = nil -- a rerun's clock and handles repeat: its last cast would read as this one's
  local foe = actor(hnd, 400, -600, 0, nil, {})
  foe.m_angEyeAngles = { pitch = 0, yaw = 180 }
  local w = world(spell, foe)
  step(w)
  local real_sound = sound
  sound = { name = function(h) return h end } -- the hash is the name here
  X.track_sound({ source = foe, soundevent_hash = "Infernus.Footstep" })
  S.zones = {}
  step(w)
  local none = #zones_of("target") == 0
  X.track_sound({ source = foe, soundevent_hash = spell.cast_sound })
  sound = real_sound
  assert(none, spell.id .. ": cast at you by a footstep")
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + (spell.hit_delay or 0) + 400 / spell.speed)) < 0.01,
    spell.id .. ": not cast at you from its cast sound, timed by its flight")
end
local SOUND_HND = { item_slowing_hex = 461, item_spirit_sap = 462, item_disarming_hex = 466 }
for id, pv in pairs({ item_slowing_hex = "upgrade_containment_projectile_preview", item_spirit_sap = "spirit_sap_preview",
  item_disarming_hex = "disarming_hex_preview" }) do
  entry(id, function(spell)
    local foe = actor(450, 400, -600, 0, nil, {})
    foe.m_angEyeAngles = { pitch = 0, yaw = 180 }
    local w = world(spell, foe)
    step(w)
    X.track_particle({ name = "particles/upgrades/" .. pv .. ".vpcf", index = 9010, entity = foe })
    X.track_animation(foe, { name = "aim_item", duration = 1.67 })
    step(w); step(w)
    X.track_animation(foe, { name = "cast_start", duration = 0.67 })
    local t0 = S.now
    S.zones = {}
    step(w)
    local z = zones_of("target")[1]
    assert(z and math.abs(z.at - (t0 + 0.05 + 400 / spell.speed)) < 0.01, id .. ": not cast at you from its clips, timed by its flight")
    cast_sound_check(spell, SOUND_HND[id])
  end, function(spell)
    local foe = actor(451, 400, -600, 0, nil, {})
    foe.m_angEyeAngles = { pitch = 0, yaw = 180 }
    local w = world(spell, foe)
    step(w)
    X.track_particle({ name = "particles/upgrades/knock_down_preview.vpcf", index = 9011, entity = foe })
    X.track_animation(foe, { name = "aim_item", duration = 1.67 })
    step(w); step(w)
    X.track_animation(foe, { name = "cast_start", duration = 0.67 })
    S.zones = {}
    run(w, 0.3)
    assert(#zones_of("target") == 0, id .. ": cast at you by another item's aim and click")
  end)
end
end)()

-- Decay (an item): its tracked shot is the tell, cast at you once it closes on you at 800 u/s, timed by
-- its own distance to you, whichever way its caster aims
entry("item_decay", function(spell)
  cast_sound_check(spell, 463)
  local foe = actor(432, 3000, -600, 0, nil, {})
  foe.m_angEyeAngles = { pitch = 0, yaw = 90 } -- aiming away from you
  local shot, _, pos = mkproj(433, 800, -600, 60, "particles/upgrades/rupture_projectile.vpcf")
  local w = world(spell, foe, { shot })
  for _ = 1, 12 do S.zones = {}; step(w); pos[1] = pos[1] - 800 / 60 end
  local z = zones_of("target")[1]
  local left = (pos[1] + 800 / 60) / 800 -- its distance as that step saw it
  assert(z and math.abs(z.at - (S.now + left)) < 0.01, "decay: not cast at you off its shot, timed by its distance")
  -- you run from it: it closes at 500 u/s, not its 800, and is still cast at you, timed by its 800 (early
  -- is safe)
  local shot2, _, pos2 = mkproj(438, 800, -600, 60, "particles/upgrades/rupture_projectile.vpcf")
  local w2 = world(spell, foe, { shot2 })
  for _ = 1, 40 do S.zones = {}; step(w2); pos2[1] = pos2[1] - 500 / 60 end -- past a scan or two
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (S.now + (pos2[1] + 500 / 60) / 800)) < 0.01, "decay: not cast at you, or mistimed, as you run from it")
  -- before the scan finds the shot: from its caster's item clip, 400 u off and aiming at you, timed by
  -- the flight from where he stood, whatever he holds
  local near = actor(439, 400, -600, 0, "citadel_ability_other", {})
  near.m_angEyeAngles = { pitch = 0, yaw = 180 }
  local w3 = world(spell, near)
  step(w3)
  -- he aims it (its preview on him, then his aim clip), and holds his aim: nothing yet
  X.track_particle({ name = "particles/upgrades/rupture_projectile_preview.vpcf", index = 9001, entity = near })
  X.track_animation(near, { name = "aim_item", duration = 1.67 })
  S.zones = {}
  run(w3, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you while he only aims it")
  assert(count_groups(by_id["item_silence_wave"]) == 0, "decay: its aim threw a Silence Wave")
  -- his click
  X.track_animation(near, { name = "cast_start", duration = 0.67 })
  local t0 = S.now
  S.zones = {}
  step(w3)
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 400 / 800)) < 0.01, "decay: not cast at you from its caster's clip, timed by its flight")
  -- Knockdown's mark comes on you right after those clips: that cast was a Knockdown, and no Decay
  X.track_modifier_add(mod("upgrade_target_stun/modifier_citadel_delayed_stun"), viewer)
  S.zones = {}
  step(w3)
  assert(count_groups(spell) == 0, "decay: kept for a cast that put Knockdown's mark on you")
  X.track_particle({ name = "particles/upgrades/rupture_projectile_preview.vpcf", index = 9001, entity = near })
  X.track_animation(near, { name = "aim_item", duration = 1.67 }) -- and a Decay again, for the checks below
  step(w3); step(w3); step(w3)
  X.track_animation(near, { name = "cast_start", duration = 0.67 })
  S.zones = {}
  step(w3)
end, function(spell)
  -- his clips while he aims away from you: nothing
  local away = actor(440, 400, -600, 0, nil, {})
  away.m_angEyeAngles = { pitch = 0, yaw = 0 }
  local w0 = world(spell, away)
  step(w0)
  X.track_particle({ name = "particles/upgrades/rupture_projectile_preview.vpcf", index = 9001, entity = away })
  X.track_animation(away, { name = "aim_item", duration = 1.67 })
  X.track_animation(away, { name = "cast_start", duration = 0.67 })
  S.zones = {}
  run(w0, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you by a clip aimed away from you")
  -- an item cast with no aim before it (not an aimed item), by one aiming at you: nothing
  local self = actor(441, 400, -600, 0, nil, {})
  self.m_angEyeAngles = { pitch = 0, yaw = 180 }
  local w1 = world(spell, self)
  step(w1)
  X.track_animation(self, { name = "cast_start", duration = 0.67 })
  S.zones = {}
  run(w1, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you by a cast clip with no aim before it")
  -- both clips in the same frame, the cast first: an instant cast (Silence Wave), no Decay
  X.track_animation(self, { name = "cast_start", duration = 0.67 })
  X.track_animation(self, { name = "aim_item", duration = 1.67 })
  S.zones = {}
  run(w1, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you by an instant cast's clips")
  -- another item's aim (Knockdown's preview) and its click, by one aiming at you: no Decay
  X.track_particle({ name = "particles/upgrades/knock_down_preview.vpcf", index = 9002, entity = self })
  X.track_animation(self, { name = "aim_item", duration = 1.67 })
  step(w1); step(w1); step(w1)
  X.track_animation(self, { name = "cast_start", duration = 0.67 })
  S.zones = {}
  run(w1, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you by a Knockdown's aim and click")
  -- a Decay's preview from a cast 3 s ago, then an instant cast's clips (a Silence Wave): no Decay
  local late = actor(442, 400, -600, 0, nil, {})
  late.m_angEyeAngles = { pitch = 0, yaw = 180 }
  local w4 = world(spell, late)
  step(w4)
  X.track_particle({ name = "particles/upgrades/rupture_projectile_preview.vpcf", index = 9003, entity = late })
  run(w4, 3)
  X.track_animation(late, { name = "cast_start", duration = 0.67 })
  X.track_animation(late, { name = "aim_item", duration = 1.67 })
  S.zones = {}
  run(w4, 0.4)
  assert(#zones_of("target") == 0, "decay: cast at you by clips long after its preview")
  -- a shot flying past you, at someone else: nothing
  local foe = actor(434, 3000, -600, 0, nil, {})
  local shot, _, pos = mkproj(435, 800, -600, 60, "particles/upgrades/rupture_projectile.vpcf")
  local w = world(spell, foe, { shot })
  for _ = 1, 24 do S.zones = {}; step(w); pos[2] = pos[2] + 800 / 60 end
  assert(#zones_of("target") == 0, "decay: cast at you by a shot flying across you")
end)

end

-- Spirit Snare: an arc off the thrown trap, its Radius 6.5 m area left on it where it lies, untimed
local function snare_positive(spell)
  local talon = actor(392, 9600, 0, 0, "ability_immobilize_trap", { Radius = 6.5 })
  local trap, _, pos = mkproj(393, 9800, 0, 200, "particles/abilities/archer/archer_immobilize_trap_projectile.vpcf")
  local w = world(spell, talon, { trap })
  local x, z, vz = 9800, 200, 100
  for _ = 1, 150 do -- 2.5 s: it flies, lands and lies there
    if z > 0 then x, z, vz = x + 1600 / 60, math.max(0, z + vz / 60), vz - 800 / 60 end
    pos[1], pos[3] = x, z
    S.zones = {}
    step(w)
  end
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 6.5 * UPM) < 1 and not zn.at, "spirit snare: no untimed 6.5 m area where it lies")
  assert(math.abs(zn.x - x) < 2 and math.abs(zn.y) < 2, "spirit snare: its area not on the trap")
end

local function snare_negative(spell)
  -- his aim preview is not the trap
  local talon = actor(394, 9600, 0, 0, "ability_immobilize_trap", {})
  local preview = mkproj(395, 9800, 0, 0, "particles/abilities/archer/archer_immobilize_trap_ground_preview.vpcf")
  run(world(spell, talon, { preview }), 0.4)
  assert(count_groups(spell) == 0, "spirit snare: his aim preview taken for the trap")
end

entry("talon_spirit_snare", snare_positive, snare_negative)

end

-- Leaping Slash: aura off modifier_citadel_shiv_dash (m_DashModifier, ability_nano_dash:87111),
-- SlashRadius 4 m (:86958) ringed around her while the dash runs.
local function slash_positive(spell)
  local calico, st, pos = actor(238, 5800, 0, 0, "ability_nano_dash", { AbilityCastRange = 9, SlashRadius = 4 })
  local w = world(spell, calico)
  st.mods = { mod("modifier_citadel_shiv_dash") }
  local g
  -- mid-dash at 2400 u/s: the ring follows her, not where she started
  for _ = 1, 5 do
    pos[1] = pos[1] + 2400 / 60
    g = step(w) or g
  end
  assert(g, "leaping slash: no group")
  local r = aura_hits(pos[1], 0, 4)
  assert(r >= 40, "leaping slash: no 4 m ring on her (" .. r .. " points)")
  -- the lane reaches you at DashSpeed from where she is now, with no wind-up left: the dash was
  -- first seen under way (by its modifier). It used to say "now", so the dodge never tried
  S.zones = {}
  step(w)
  local lane
  for _, z in ipairs(S.zones) do if z.kind == "lane" then lane = z end end
  assert(lane and lane.speed == 2400 and not lane.at and (lane.delay or 0) == 0 and math.abs(lane.px - pos[1]) < 1,
    "leaping slash: dash lane not timed by her speed")
  -- the rest of the dash as a lane riding on her: edges 4 m either side, from 4 m behind where she
  -- is now to 9 m of dash + the slash 1.5 m on + its 4 m past where she started (the first frame
  -- drawn, 40 u into the dash)
  clear_rec()
  step(w)
  local lo, hi = math.huge, -math.huge
  for _, L in ipairs(REC.lines) do
    for _, p in ipairs(L) do
      if math.abs(math.abs(p.y) / UPM - 4) < 0.02 then lo, hi = math.min(lo, p.x), math.max(hi, p.x) end
    end
  end
  assert(math.abs(lo - (pos[1] - 4 * UPM)) < 1 and math.abs(hi - (5840 + 14.5 * UPM)) < 1,
    ("leaping slash: lane %.0f..%.0f, want %.0f..%.0f"):format(lo, hi, pos[1] - 4 * UPM, 5840 + 14.5 * UPM))
  -- the dash over, its modifier gone: nothing left on her 0.35 s on. Kept the 0.5 s a scan's sighting
  -- is, its lane read "hits now" there and nothing else was dodged near her
  st.mods = {}
  run(w, 0.35)
  S.zones = {}
  step(w)
  assert(#S.zones == 0, "leaping slash: still a danger area on her 0.35 s after the dash ended")
  -- the entry needs an area up at the end: she dashes again
  st.mods = { mod("modifier_citadel_shiv_dash") }
  step(w)
end

local function slash_negative(spell)
  local calico = actor(239, 5800, 0, 0, "ability_nano_dash", {})
  local victim, vst = actor(240, 5800, 300, 0, nil, {})
  local w = world(spell, calico, { victim })
  calico.get_modifiers = function() return {} end
  vst.mods = { mod("modifier_citadel_shiv_dash") }
  run(w, 0.4)
  assert(count_groups(spell) == 0, "leaping slash: Shiv's modifier on a pawn without the ability detected")
end

entry("calico_leaping_slash", slash_positive, slash_negative)

-- a scan rebuilds a modifier's group: a wind-up's `fires_at` set outside group_for (start_charge) stays.
-- Dropped, the next scan reset it to "now", the shot taken as out
do
  local spell = by_id["calico_leaping_slash"]
  local calico, st = actor(241, 5800, 0, 0, "ability_nano_dash", {})
  local w = world(spell, calico)
  st.mods = { mod("modifier_citadel_shiv_dash") }
  step(w)
  local key = spell.id .. ":mod" .. tostring(calico:get_handle())
  assert(S.groups[key], "fires_at kept: no group")
  local want = S.now + 1
  S.groups[key].fires_at = want
  S.next_scan = 0
  step(w)
  assert(S.groups[key] and S.groups[key].fires_at == want,
    "a scan dropped a group's fires_at: " .. tostring(S.groups[key] and S.groups[key].fires_at))
  print("OK: a scan keeps a modifier group's wind-up time")
end

-- Return to Shadows: aura while the "channeling" modifier is on him (m_AutoChannelModifier,
-- ability_nano_shadow_pulse:86760), Radius 7.5 m (:86533), only the burst on return
-- (AbilityChannelTime 3 s, :86456): the burst on cast lands before anything can answer it.
local function shadows_positive(spell)
  local calico, st = actor(241, 6200, 0, 0, "ability_nano_shadow_pulse", { Radius = 7.5, AbilityChannelTime = 3 })
  local w = world(spell, calico)
  st.mods = { mod("base_channeling") }
  local g
  for _ = 1, 12 do g = step(w) or g end -- 0.2 s in: the burst on cast is not drawn
  assert(g, "return to shadows: no group")
  local r = aura_hits(6200, 0, 7.5)
  assert(r == 0, "return to shadows: the burst on cast is drawn (" .. r .. " points)")
  for _ = 1, 78 do step(w) end -- 1.5 s in: the middle of the channel stays clean
  local mid = aura_hits(6200, 0, 7.5)
  assert(mid == 0, "return to shadows: the ring is drawn mid-channel too (" .. mid .. " points)")
  for _ = 1, 60 do step(w) end -- 2.7 s in: the burst on return
  local back = aura_hits(6200, 0, 7.5)
  assert(back >= 40, "return to shadows: no ring for the return burst (" .. back .. " points)")
  -- an enemy Calico whose abilities don't read: still the 7.5 m burst, not the 1.5 m default
  local est = { mods = {}, particles = {} }
  local enemy = mkpawn(244, { 6600, 0, 0 }, nil, est) -- every slot reads empty
  local w2 = world(spell, enemy)
  est.mods = { mod("base_channeling") }
  for _ = 1, 162 do step(w2) end -- 2.7 s in: the burst on return
  local unread = aura_hits(6600, 0, 7.5)
  assert(unread >= 40, "return to shadows: no 7.5 m ring when her ability doesn't read (" .. unread .. " points)")
end

local function shadows_negative(spell)
  local victim, vst = actor(242, 6200, 0, 0, nil, {})
  local w = world(spell, actor(243, 6200, 0, 0, "ability_nano_shadow_pulse", {}), { victim })
  vst.mods = { mod("base_channeling") }
  run(w, 0.4)
  assert(count_groups(spell) == 0, "return to shadows: the victim's modifier detected")
end

entry("calico_return_to_shadows", shadows_positive, shadows_negative)

-- Radiant Daggers: arc off m_TellParticle (ability_unicorn_luminousstrike:289569) landing on the
-- targeted ground; ExplosionRadius 8 m (:289310).
local function daggers_positive(spell)
  local celeste = actor(246, 7000, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w = world(spell, celeste)
  local at = Vector(7200, 0, 0)
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target.vpcf", entity = celeste, index = 40 })
  X.update_particle({ index = 40, control_point = 0, position = at })
  local g
  for _ = 1, 10 do g = step(w) or g end
  assert(g, "radiant daggers: no group")
  assert(math.abs(g.warning.x - 7200) < 1 and math.abs(g.warning.y) < 1, "warning not where it fell")
  assert_marker(7200, 0, 8, "radiant daggers")
  -- PreExplosionDuration 1.4 s: gone just past the blast, though the tell lives on
  -- PostExplosionDuration 0.8 s more (:289569)
  for _ = 1, 76 do step(w) end -- 86 frames, 1.43 s in: still inside the grace
  assert(#REC.tris > 0, "radiant daggers: cut before the blast")
  for _ = 1, 12 do step(w) end -- 1.63 s in, the tell still alive
  assert(#REC.tris == 0 and #REC.lines == 0, "radiant daggers: still drawn after the blast")
  -- any ground tell: a CP0 floating above the floor draws on the floor under it, and the area
  -- goes with its particle, not 1.5 s later when its kept event and group expire
  local celeste2 = actor(248, 7600, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w2 = world(spell, celeste2)
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target.vpcf", entity = celeste2, index = 42 })
  X.update_particle({ index = 42, control_point = 0, position = Vector(7800, 0, 102) })
  for _ = 1, 10 do step(w2) end
  assert_marker(7800, 0, 8, "radiant daggers off a floating tell")
  X.destroy_particle({ index = 42 })
  for _ = 1, 2 do step(w2) end
  assert(#REC.tris == 0 and #REC.lines == 0, "radiant daggers: still drawn after its tell was destroyed")
  -- a sandbox bot of your own hero: the tell names no owner, you are listed first, and the cast
  -- still goes to the other Celeste, not to you (whose spells are never drawn)
  local bot = actor(249, 8400, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w3 = world(spell, bot)
  table.remove(w3.all)
  table.insert(w3.all, 1, viewer)
  viewer._hero_id = spell.hero_id
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target.vpcf", index = 43 })
  X.update_particle({ index = 43, control_point = 0, position = Vector(8600, 0, 0) })
  local g3
  for _ = 1, 10 do g3 = step(w3) or g3 end
  viewer._hero_id = nil
  assert(g3 and g3.owner == bot, "radiant daggers: an unowned tell went to you, not the other Celeste")
  assert_marker(8600, 0, 8, "radiant daggers with you on Celeste too")

  -- a bot casting again as soon as it can: each tell is on her, so both casts share her group,
  -- and the second must still draw, where it fell, while the first's dead tell is still kept
  local spam = actor(250, 9000, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w4 = world(spell, spam)
  local tell = "particles/abilities/unicorn/unicorn_daggers_target.vpcf"
  X.track_particle({ name = tell, entity = spam, index = 44 })
  X.update_particle({ index = 44, control_point = 0, position = Vector(9200, 0, 0) })
  for _ = 1, 132 do step(w4) end                     -- 2.2 s: the blast and its 0.8 s linger
  X.destroy_particle({ index = 44 })
  for _ = 1, 12 do step(w4) end                      -- 0.2 s later she casts again
  X.track_particle({ name = tell, entity = spam, index = 45 })
  X.update_particle({ index = 45, control_point = 0, position = Vector(9900, 0, 0) })
  for frame = 1, 30 do                               -- the next 0.5 s, all inside its 1.4 s fuse
    step(w4)
    -- step() draws one group per spell; the game draws them all, the first cast's spent one too
    clear_rec()
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    if frame > 15 then assert_marker(9900, 0, 8, "radiant daggers, second cast (frame " .. frame .. ")") end
  end

  -- and a second tell that gets the first one's particle index, as the game reuses them: its group
  -- starts anew, not on the first cast's clock with its 1.4 s fuse long over
  local again = actor(326, 11000, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w6 = world(spell, again)
  X.track_particle({ name = tell, entity = again, index = 47 })
  X.update_particle({ index = 47, control_point = 0, position = Vector(11200, 0, 0) })
  for _ = 1, 132 do step(w6) end
  X.destroy_particle({ index = 47 })
  for _ = 1, 12 do step(w6) end
  X.track_particle({ name = tell, entity = again, index = 47 })
  X.update_particle({ index = 47, control_point = 0, position = Vector(11900, 0, 0) })
  for frame = 1, 30 do
    step(w6)
    S.zones = {}
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    local hit = false
    for _, z in ipairs(S.zones) do hit = hit or z.kind == "circle" and math.abs(z.x - 11900) < 1 end
    assert(hit, "radiant daggers: a tell on a reused particle index gave no area (frame " .. frame .. ")")
  end

  -- As in game: the server lets go of the tell's particle index the moment it is made (released, not
  -- destroyed) and the effect plays on; and every cast's tell also shows on one entity that isn't
  -- her (the world), the older ones first. She throws again 2 s on (her charges), the last tell
  -- still up, then once more on the very same spot. Each cast draws alone, at its own spot, on its
  -- own 1.4 s fuse from its own particle. Taken for dead, the tell's own event never drew and the
  -- world's one group did: the first cast 0.26 s late, later ones on the first's start, past their
  -- fuse, so never (4 casts of 5 in game, 2026-11-09)
  local rapid = actor(253, 12400, 0, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local ground, gst = mkproj(254, 0, 0, 0, nil, "C_World")
  local w7 = world(spell, rapid, { ground })
  table.remove(w7.all, 2)
  table.insert(w7.all, 1, ground) -- the world comes before every hero in the entity list
  step(w7)
  local function cast(index, x)
    X.track_particle({ name = tell, index = index })
    X.update_particle({ index = index, control_point = 0, position = Vector(x, 0, 0), has_position = true })
    X.destroy_particle({ index = index, released = true })
    local made = S.now
    gst.particles[#gst.particles + 1] = { name = tell, control_points = { { cp = 0, origin = Vector(x, 0, 0) } } }
    local zones
    for _ = 1, 20 do -- past the 0.25 s scan that reads the world's own list
      step(w7)
      S.zones = {}
      for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
      zones = S.zones
    end
    assert(#zones == 1, ("radiant daggers: %d areas for the cast at x %d, wanted its own alone"):format(#zones, x))
    assert(math.abs(zones[1].x - x) < 1, ("radiant daggers: the cast at x %d drawn at x %.0f"):format(x, zones[1].x))
    assert(math.abs(zones[1].at - (made + 1.4)) < 0.03,
      ("radiant daggers: the cast at x %d blows %.2f s after its particle, wanted 1.4"):format(x, zones[1].at - made))
  end
  cast(48, 12600)
  for _ = 1, 100 do step(w7) end
  cast(49, 13300)
  for _ = 1, 100 do step(w7) end
  cast(50, 13300)

  -- a stranger's particle that gets a live tell's released index neither moves nor ends the tell
  for _ = 1, 100 do step(w7) end
  X.track_particle({ name = tell, index = 51 })
  X.update_particle({ index = 51, control_point = 0, position = Vector(14000, 0, 0), has_position = true })
  X.destroy_particle({ index = 51, released = true })
  X.track_particle({ name = "particles/generic/stranger.vpcf", index = 51 })
  X.update_particle({ index = 51, control_point = 0, position = Vector(500, 0, 0), has_position = true })
  X.destroy_particle({ index = 51 })
  for _ = 1, 20 do
    step(w7)
    S.zones = {}
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  end
  assert(#S.zones == 1 and math.abs(S.zones[1].x - 14000) < 1,
    "radiant daggers: a stranger on the tell's reused particle index moved or ended it")

  -- nor does another tell that gets it, 0.5 s on: both draw, the first still on its own fuse
  for _ = 1, 100 do step(w7) end
  X.track_particle({ name = tell, index = 52 })
  X.update_particle({ index = 52, control_point = 0, position = Vector(15000, 0, 0), has_position = true })
  X.destroy_particle({ index = 52, released = true })
  local made = S.now
  for _ = 1, 30 do step(w7) end
  X.track_particle({ name = tell, index = 52 })
  X.update_particle({ index = 52, control_point = 0, position = Vector(16000, 0, 0), has_position = true })
  X.destroy_particle({ index = 52, released = true })
  for _ = 1, 40 do -- past the 0.5 s a dropped group is kept
    step(w7)
    S.zones = {}
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  end
  local first, second
  for _, z in ipairs(S.zones) do
    if math.abs(z.x - 15000) < 1 then first = z elseif math.abs(z.x - 16000) < 1 then second = z end
  end
  assert(first and second and #S.zones == 2, ("radiant daggers: a tell whose index another tell got: %d areas, wanted both"):format(#S.zones))
  assert(math.abs(first.at - (made + 1.4)) < 0.03, ("radiant daggers: that tell blows %.2f s after its particle, wanted 1.4"):format(first.at - made))
end

local function daggers_negative(spell)
  local celeste = actor(247, 7000, 0, 0, "ability_unicorn_luminousstrike", {})
  local w = world(spell, celeste)
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target_dagger.vpcf", entity = celeste, index = 41 })
  X.update_particle({ index = 41, control_point = 0, position = Vector(7200, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "radiant daggers: the falling dagger particle detected")
end

entry("celeste_radiant_daggers", daggers_positive, daggers_negative)

-- Shining Wonder: line off the orb (m_szBulletTravelTracerParticle :288785, m_particle :288924),
-- m_flBulletRadius 65 u (:288792) half-width; m_flBulletSpeed 2000 and weapon_info_base's 2 s
-- lifetime make its range 101.6 m (BounceRadius 15 m is the seek radius).
local function orb_positive(spell)
  local celeste = actor(248, 7400, 0, 0, "ability_unicorn_dazzlingorb", {})
  local orb, _, pos = mkproj(249, 7500, 0, 100, "particles/abilities/unicorn/unicorn_ball_projectile.vpcf")
  local w = world(spell, celeste, { orb })
  for _ = 1, 20 do step(w); pos[1] = pos[1] + 2000 / 60 end
  assert_lane(7500, 0, 65 / UPM, 101.6, nil, "shining wonder")
end

local function orb_negative(spell)
  local celeste = actor(250, 7400, 0, 0, "ability_unicorn_dazzlingorb", {})
  local charge = mkproj(251, 7400, 0, 40, "particles/abilities/unicorn/unicorn_ball_charge.vpcf")
  local w = world(spell, celeste, { charge })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "shining wonder: the charge particle detected")
end

entry("celeste_shining_wonder", orb_positive, orb_negative)

-- Chimera Mk1: arc off Danny himself while a jetpacking modifier is on (m_JetpackingModifier /
-- m_JetpackingVTOLModifier, ability_deadpack_rocketeer), gravity_scale 0, Radius 8 m. The dive is
-- angled along his aim, so the landing is ahead of him, not below.
local function chimera_positive(spell)
  local danny, st, pos = actor(270, 16000, 0, 800, "ability_deadpack_rocketeer", { Radius = 8 })
  local w = world(spell, danny)
  st.mods = { mod("jetpackingvtol") }
  -- the hover: steering forward at 480 u/s and down at 700 u/s, his fastest descent: nothing drawn
  for _ = 1, 20 do
    pos[1], pos[3] = pos[1] + 480 / 60, pos[3] - 700 / 60
    step(w)
    assert(#REC.tris == 0 and #S.zones == 0, "chimera mk1: drawn while he hovers")
  end
  -- then a 45 degree dive at 1500 u/s each way (2121 u/s), from 567 u up
  local x0, z0, g = pos[1], pos[3], nil
  for _ = 1, 80 do
    pos[1], pos[3] = pos[1] + 1500 / 60, pos[3] - 1500 / 60
    g = step(w) or g
    if g and g.land and #REC.tris > 0 then break end
  end
  assert(g and g.land, "chimera mk1: no landing predicted")
  -- 45 degrees down: he is followed BODY_Z 36 u above his feet, so it lands that much further on
  local lx = x0 + z0 + 36
  assert(math.abs(g.land.x - lx) < 30 and math.abs(g.land.y) < 2, "chimera mk1: dive not landing along his flight")
  assert(pos[3] > 1500 * 0.2, "chimera mk1: drawn only near impact, not as he dives")
  assert_marker(g.land.x, 4, 8, "chimera mk1")

  -- he steers the dive a quarter turn, to +y: the landing goes with him, within 0.15 s
  for _ = 1, 9 do
    pos[2], pos[3] = pos[2] + 1500 / 60, pos[3] - 1500 / 60
    g = step(w) or g
  end
  assert(math.abs(g.land.y - (pos[2] + pos[3] + 36)) < 60 and math.abs(g.land.x - pos[1]) < 60,
    "chimera mk1: landing not following a steered dive")

  -- he sets down on a roof mid-flight, climbs and then dives: the dive is still a danger. The
  -- touchdown that ends Seismic Impact's marker doesn't end a flight whose dive is told by speed
  local d2, st2, pos2 = actor(273, 17000, 0, 0, "ability_deadpack_rocketeer", { Radius = 8 })
  local w2 = world(spell, d2)
  HERO_LIB.is_on_ground = function(e) return e.get_origin().z <= 0 end
  st2.mods = { mod("jetpackingvtol") }
  for _ = 1, 30 do pos2[3] = pos2[3] + 20; step(w2) end               -- up to 600 u
  for _ = 1, 63 do pos2[3] = math.max(0, pos2[3] - 10); step(w2) end  -- down at 600 u/s, 3 frames on the roof
  for _ = 1, 30 do pos2[3] = pos2[3] + 20; step(w2) end               -- up again
  local dived = 0
  for _ = 1, 20 do
    pos2[1], pos2[3] = pos2[1] + 1500 / 60, pos2[3] - 1500 / 60
    S.zones = {}
    step(w2)
    if #S.zones > 0 then dived = dived + 1 end
  end
  HERO_LIB.is_on_ground = nil
  assert(dived > 10 and #S.zones > 0,
    "chimera mk1: no area for a dive after he had touched down mid-flight (" .. dived .. " of 20 frames)")
end

local function chimera_negative(spell)
  local danny, st = actor(271, 18000, 0, 800, "ability_deadpack_rocketeer", { Radius = 8 })
  local victim, vst = actor(272, 18000, 300, 800, nil, {})
  local w = world(spell, danny, { victim })
  st.mods = { mod("citadel_modifier_deadpack_jetpacklockout") } -- the overheat lockout, after the flight
  vst.mods = { mod("jetpacking") }                              -- someone without the ability
  run(w, 0.5)
  assert(count_groups(spell) == 0, "chimera mk1: the lockout or a non-Danny's modifier detected")
end

entry("danny_chimera_mk1", chimera_positive, chimera_negative)

do -- (a block of its own: the main chunk is at Lua's 200-locals limit)
-- targeted spells: the target zone on you, only when it is aimed at you
local function target_zone()
  local zn
  for _, z in ipairs(S.zones) do if z.kind == "target" then zn = z end end
  return zn
end

-- Soul Exchange: her caster tell, you 200 u (5.1 m) in front of her, inside AbilityCastRange 5.5 m
-- and her 90 deg cone: it hits after the 0.1 s cast delay
local CASTER_TELL = "particles/abilities/ghost/ghost_blood_exchange_caster.vpcf"
local function soul_exchange_positive(spell)
  local geist, st = actor(281, -200, -600, 0, "ability_health_swap", { AbilityCastRange = 5.5 })
  local w = world(spell, geist)
  st.particles = { CASTER_TELL }
  step(w)
  local zn = target_zone()
  assert(zn, "soul exchange: no target zone on you")
  assert(math.abs(zn.at - (1 / 60 + 0.1)) < 0.02, "soul exchange: hit time " .. zn.at)
  -- as in game: no caster tell at all, she is behind you, only her screen tell on your client. It
  -- starts the spell by itself, on the hero playing her, 0.1 s from the tell
  geist = actor(282, 200, -600, 0, "ability_health_swap", { AbilityCastRange = 5.5 })
  w = world(spell, geist)
  step(w) -- a scan, so the heroes are listed
  X.track_particle({ name = "particles/abilities/ghost/ghost_blood_exchange_tgt_screen.vpcf", index = 9281 })
  local told = S.now
  S.zones = {}
  step(w)
  zn = target_zone()
  assert(zn and math.abs(zn.at - (told + 0.1)) < 1e-6, "soul exchange: her screen tell alone drew nothing")
  S.targeted = {}
end

-- behind her (she faces +x, you are at -x) or out of her range: it is someone else's
local function soul_exchange_negative(spell)
  local geist, st = actor(283, 200, -600, 0, "ability_health_swap", { AbilityCastRange = 5.5 })
  local w = world(spell, geist)
  st.particles = { CASTER_TELL }
  S.zones = {}
  run(w, 0.3)
  assert(not target_zone(), "soul exchange: aimed at you from behind her")
  geist, st = actor(284, -400, -600, 0, "ability_health_swap", { AbilityCastRange = 5.5 })
  w = world(spell, geist)
  st.particles = { CASTER_TELL }
  run(w, 0.3)
  assert(not target_zone(), "soul exchange: aimed at you from 10 m, out of her 5.5 m")
end

entry("ghost_soul_exchange", soul_exchange_positive, soul_exchange_negative)

-- Close the Deal: his telegraph, you 300 u (7.6 m) in front, inside GrabRange 10 m: timed 0.45 s
-- out, as the grab landed 0.47-0.54 s after the telegraph in game
local function close_deal_positive(spell)
  local danny, st = actor(285, -300, -600, 0, "ability_deadpack_ultimate", { AbilityCastRange = 10 })
  local w = world(spell, danny)
  st.particles = { "particles/abilities/airheart/airheart_ult_telegraph.vpcf" }
  step(w)
  local zn = target_zone()
  assert(zn and math.abs(zn.at - (1 / 60 + 0.45)) < 0.02, "close the deal: no target zone timed to the grab")
  run(w, 0.6) -- still on you after the scans: a target once picked stays picked
  assert(target_zone().at == zn.at, "close the deal: lost you between scans")
end

local function close_deal_negative(spell)
  local danny, st = actor(286, -600, -600, 0, "ability_deadpack_ultimate", { AbilityCastRange = 10 })
  local w = world(spell, danny)
  st.particles = { "particles/abilities/airheart/airheart_ult_telegraph.vpcf" }
  S.zones = {}
  run(w, 0.3)
  assert(not target_zone(), "close the deal: aimed at you from 15 m, out of his 10 m")
end

entry("danny_close_the_deal", close_deal_positive, close_deal_negative)
end

do -- Rat King's, in a block of their own: the main chunk is at Lua's 200 locals
local function circle()
  for _, z in ipairs(S.zones) do if z.kind == "circle" then return z end end
end

-- Scrap Grenade: thrown (gravity 1.85), it lands with a rebound and lies there; each landing's blast
-- comes its own fuse after the first touch (0.8, 0.7, 1.5 s), and after the first two it hops straight
-- up at 1000 u/s and comes down again. Its 8 m area is drawn where it lies, timed to that landing's
-- fuse; the rebound neither restarts the fuse nor counts as a hop. Gone after the third
entry("ratking_scrap_grenade", function(spell)
  local rat = actor(470, 3000, 0, 0, "ability_ratking_scrap_grenade", { ShrapnelSphereRadius = 8 })
  local nade, _, pos = mkproj(471, 3200, 0, 100, "particles/abilities/ratking/ratking_scrap_grenade_projectile.vpcf")
  local w = world(spell, rat, { nade })
  local G, FUSE = 800 * 1.85, { 0.8, 0.7, 1.5 }
  local x, z, vx, vz = 3200, 100, 600, 300
  local n, touched, checked = 1, nil, {}
  for i = 1, 6 * 60 do
    local t = i / 60
    if z > 0 or vz > 0 then
      x, z, vz = x + vx / 60, z + vz / 60 - 0.5 * G / 3600, vz - G / 60
      if z <= 0 then
        touched = touched or t
        -- a rebound off the floor at 0.3 of its fall (m_flBounceVerticalDampening), then it lies
        z, vx, vz = 0, 0, vz < -400 and -vz * 0.3 or 0
        assert(vz < 500, "scrap grenade fixture: its rebound is as fast as a hop")
      end
    elseif touched and t >= touched + FUSE[n] then
      if n == 3 then break end
      n, touched, vz = n + 1, nil, 1000 -- it blows and hops on, straight up: no hero near
    end
    pos[1], pos[3] = x, z
    S.zones = {}
    local g = step(w)
    local zn = circle()
    if touched and z == 0 and vz == 0 and t > touched + 0.3 then
      assert(g and zn and math.abs(zn.x - x) < 1 and math.abs(zn.r - 8 * UPM) < 1,
        "scrap grenade: no 8 m area where it lies, landing " .. n)
      assert(math.abs(zn.at - (touched + FUSE[n])) < 0.08, ("scrap grenade: landing %d timed %.2f s, wanted %.2f")
        :format(n, zn.at, touched + FUSE[n]))
      checked[n] = true
    end
  end
  assert(checked[1] and checked[2] and checked[3], "scrap grenade: not every landing was timed")
  nade.valid = function() return false end
  S.zones = {}
  step(w)
  assert(#S.zones == 0, "scrap grenade: its area still up after its last blast")
  -- the entry needs an area up at the end: one more in flight
  local nade2, _, pos2 = mkproj(473, 3200, 0, 100, "particles/abilities/ratking/ratking_scrap_grenade_projectile.vpcf")
  local w2 = world(spell, actor(474, 3000, 0, 0, "ability_ratking_scrap_grenade", {}), { nade2 })
  for i = 1, 6 do pos2[1], pos2[3] = 3200 + 600 * i / 60, 100 + 100 * i / 60; step(w2) end
end, function(spell)
  -- his own aim preview isn't the grenade
  local rat = actor(475, 3000, 0, 0, "ability_ratking_scrap_grenade", {})
  local preview = mkproj(476, 3200, 0, 100, "particles/abilities/ratking/ratking_scrap_grenade_projectile_preview.vpcf")
  local w = world(spell, rat, { preview })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "scrap grenade: the preview particle detected")
end)

-- Rule, Ratannia!: the slam's anticipation decal (its CP0) marks a Radius 20 m area, timed
-- m_flExplodeTimer 0.25 s from it
entry("ratking_rule_ratannia", function(spell)
  local rat = actor(477, 7000, 0, 0, "ability_ratking_standard_bearer", { Radius = 20 })
  local w = world(spell, rat)
  X.track_particle({ name = "particles/abilities/ratking/ratking_standard_bearer_anticipation.vpcf", index = 63 })
  X.update_particle({ index = 63, control_point = 0, position = Vector(7300, 0, 0) })
  local g
  for _ = 1, 6 do S.zones = {}; g = step(w) or g end
  assert(g and g.warning and math.abs(g.warning.x - 7300) < 1, "rule ratannia: not on its tell's CP0")
  assert_marker(7300, 0, 20, "rule ratannia")
  local zn = circle()
  assert(zn and zn.at and math.abs(zn.at - (g.first + 0.25)) < 0.05, "rule ratannia: not timed 0.25 s from its tell")
end, function(spell)
  -- the blast itself and the charge's cast effect aren't the tell
  local rat = actor(478, 7000, 0, 0, "ability_ratking_standard_bearer", {})
  local w = world(spell, rat)
  for i, name in ipairs({ "particles/abilities/ratking/ratking_standard_bearer_explode.vpcf",
                          "particles/abilities/ratking/ratking_standard_bearer_cast.vpcf" }) do
    X.track_particle({ name = name, entity = rat, index = 63 + i })
    X.update_particle({ index = 63 + i, control_point = 0, position = Vector(7300, 0, 0) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "rule ratannia: its blast or cast effect taken for the tell")
end)
end

do -- Sinclair's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Vexing Bolt: a 0.64 m lane off the bolt at 800 u/s; its explosion and beam are not the bolt
entry("sinclair_vexing_bolt", function(spell)
  local bolt, _, pos = mkproj(531, -1600, 0, 40, "particles/abilities/magician/magician_bolt.vpcf")
  local w = world(spell, actor(530, -2000, 0, 0, "ability_magician_magicbolt", { Radius = 3.25 }), { bolt })
  for _ = 1, 12 do S.zones = {}; step(w); pos[1] = pos[1] + 800 / 60 end
  local z = zones_of("lane")[1]
  assert(z and math.abs(z.speed - 800) < 20 and math.abs(z.r - 0.64 * UPM) < 1, "vexing bolt: no 0.64 m lane off the bolt at 800 u/s")
  -- redirected: it turns toward you (-y) at 1500 u/s, and its lane is laid again from where it turned
  local tx = pos[1]
  for _ = 1, 12 do S.zones = {}; step(w); pos[2] = pos[2] - 1500 / 60 end
  z = zones_of("lane")[1]
  assert(z and math.abs(z.speed - 1500) < 40, "vexing bolt: not timed at its new 1500 u/s once turned")
  assert(math.abs(z.x - tx) < 40 and math.abs(z.bx - tx) < 40 and z.by < z.y - 1000,
    "vexing bolt: its lane not laid again from where it turned, along its new way")
end, function(spell)
  for i, name in ipairs({ "particles/abilities/magician/magician_bolt_explosion.vpcf",
                          "particles/abilities/magician/magician_bolt_beam_magical.vpcf" }) do
    local p = mkproj(531 + i, -1600, 0, 40, name)
    local w = world(spell, actor(534, -2000, 0, 0, "ability_magician_magicbolt", {}), { p })
    run(w, 0.4)
    assert(count_groups(spell) == 0, "vexing bolt: " .. name .. " taken for the bolt")
  end
end)

-- Rabbit Hex: a 6 m area on its ring's CP0, timed 0.9 s from the ring; its burst and curse are not the ring
entry("sinclair_rabbit_hex", function(spell)
  local w = world(spell, actor(535, 3000, 0, 0, "ability_magician_animalhexarea", { Radius = 6 }))
  -- CP0 on Sinclair, the ring on CP1 (replay 2026-11-21 01-10-53: on CP0 it was drawn on him)
  X.track_particle({ name = "particles/abilities/magician/magician_hex_area_warning.vpcf", index = 536 })
  X.update_particle({ index = 536, control_point = 0, position = Vector(3000, 0, 0) })
  X.update_particle({ index = 536, control_point = 1, position = Vector(300, -600, 0) })
  X.update_particle({ index = 536, control_point = 2, position = Vector(300, 1, 300) })
  local g
  for _ = 1, 6 do S.zones = {}; g = step(w) or g end
  assert(g and g.warning and math.abs(g.warning.x - 300) < 1, "rabbit hex: not on its ring's CP1")
  local z = zones_of("circle")[1]
  assert(z and math.abs(z.r - 6 * UPM) < 1, "rabbit hex: no 6 m area")
  assert(z.at and math.abs(z.at - (g.first + 0.9)) < 0.05, "rabbit hex: not timed 0.9 s from its ring")
end, function(spell)
  local w = world(spell, actor(537, 3000, 0, 0, "ability_magician_animalhexarea", {}))
  for i, name in ipairs({ "particles/abilities/magician/magician_hex_aoe.vpcf",
                          "particles/abilities/magician/magician_hex_curse.vpcf",
                          "particles/abilities/magician/magician_hex_preview.vpcf" }) do
    X.track_particle({ name = name, index = 537 + i })
    X.update_particle({ index = 537 + i, control_point = 0, position = Vector(300, -600, 0) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "rabbit hex: its burst, curse or preview taken for its ring")
  -- his aim's preview: the ring's own particle, on Sinclair as he aims
  local sinclair, st = actor(541, 3000, 0, 0, "ability_magician_animalhexarea", {})
  st.particles = { { name = "particles/abilities/magician/magician_hex_area_warning.vpcf",
                     control_points = { { cp = 0, origin = Vector(3000, 0, 0) }, { cp = 1, origin = Vector(300, -600, 0) } } } }
  local w2 = world(spell, sinclair)
  S.zones = {}
  run(w2, 0.4)
  assert(count_groups(spell) == 0 and #zones_of("circle") == 0, "rabbit hex: his aim's preview on him drawn as the hex")
end)
end

do -- Solomon's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Rook Battery: thrown from his ability_rook clip along his aim, level on the floor however he aims, its
-- front leaving 0.15 s after the clip at 850 u/s; 1.8 m each side, 35 m long. Not by another clip, nor
-- by a hero who doesn't hold it
entry("solomon_rook_battery", function(spell)
  local sol = actor(850, 3000, 0, 0, "ability_chessmaster_forkpiece", {})
  local w = world(spell, sol)
  step(w)
  sol.m_angEyeAngles = { pitch = 25, yaw = 0 } -- aimed at the floor: the rook runs on level all the same
  X.track_animation(sol, { name = "ability_rook", duration = 1.07 })
  S.zones = {}
  clear_rec()
  step(w)
  local lane = zones_of("lane")
  local behind = lane[1] and (lane[1].x - lane[1].px) / 850
  assert(#lane == 1 and lane[1].speed == 850 and behind and math.abs(behind - (0.15 - 1 / 60)) < 0.02,
    ("rook battery: the clip's lane not timed 0.15 s out (front %s s behind him)"):format(tostring(behind)))
  assert_lane(3000, 0, 1.8, 35, nil, "rook battery thrown level along his aim")

  -- followed: the rook itself (its own class) is what its lane runs off, and once it bounces off a
  -- wall its lane is laid again from there, back the way it came
  local sol2 = actor(868, 3000, 0, 0, "ability_chessmaster_forkpiece", {})
  local rook, _, pos = mkproj(869, 3000, 0, 15, nil, "C_Projectile_ChessMaster_Fork_Projectile")
  local w2 = world(spell, sol2, { rook })
  for _ = 1, 30 do step(w2); pos[1] = pos[1] + 850 / 60 end -- out, away from you
  for _ = 1, 30 do step(w2); pos[1] = pos[1] - 850 / 60 end -- off the wall and back
  S.zones = {}
  step(w2)
  lane = zones_of("lane")
  assert(#lane == 1 and lane[1].bx < lane[1].x - 1000, "rook battery: no lane back the way it came once it bounced")
end, function(spell)
  local sol = actor(851, 3000, 0, 0, "ability_chessmaster_forkpiece", {})
  local w = world(spell, sol)
  step(w)
  sol.m_angEyeAngles = { pitch = 0, yaw = 0 }
  X.track_animation(sol, { name = "ability_queen_end", duration = 1.77 })
  X.track_animation(sol, { name = "ability_bishop_end", duration = 1.0 })
  run(w, 0.3)
  assert(count_groups(spell) == 0, "rook battery: thrown by his queen's or bishop's clip")
  local other = actor(852, 3000, 0, 0, "citadel_ability_lightning_ball", {})
  local w2 = world(spell, other)
  other._hero_id = 2 -- Seven, not Solomon
  step(w2)
  other.m_angEyeAngles = { pitch = 0, yaw = 0 }
  X.track_animation(other, { name = "ability_rook", duration = 1.07 })
  run(w2, 0.3)
  assert(count_groups(spell) == 0, "rook battery: thrown by a hero without it")
end)

-- Develop Queen: her landing's warning (CP0) is an area 7 m round until its CP2.x sizes it, timed 0.75 s
-- from it
entry("solomon_develop_queen", function(spell)
  local w = world(spell, actor(857, 3000, 0, 0, "ability_chessmaster_queen", {}))
  X.track_particle({ name = "particles/abilities/chessmaster/chessmaster_queen_warning_cast.vpcf", index = 858 })
  X.update_particle({ index = 858, control_point = 0, position = Vector(300, -600, 0) })
  local g
  for _ = 1, 6 do S.zones = {}; g = step(w) or g end
  assert(g and g.warning and math.abs(g.warning.x - 300) < 1, "develop queen: not on its warning's CP0")
  local z = zones_of("circle")[1]
  assert(z and math.abs(z.r - 7 * UPM) < 1, "develop queen: no 7 m area before its CP2 reads")
  assert(z.at and math.abs(z.at - (g.first + 0.75)) < 0.05, "develop queen: not timed 0.75 s from its warning")
  X.update_particle({ index = 858, control_point = 2, position = Vector(330, 0.75, 0) })
  for _ = 1, 30 do S.zones = {}; step(w) end -- past the next scan
  z = zones_of("circle")[1]
  assert(z and math.abs(z.r - 330) < 1, "develop queen: not sized by its warning's CP2.x")
end, function(spell)
  -- her lob shares the rook's particle, and her aim's preview is her range finder: neither is her landing
  local w = world(spell, actor(859, 3000, 0, 0, "ability_chessmaster_queen", {}))
  for i, name in ipairs({ "particles/abilities/chessmaster/chessmaster_knight_projectile.vpcf",
                          "particles/abilities/chessmaster/chessmaster_queen_range_finder_preview.vpcf" }) do
    X.track_particle({ name = name, index = 859 + i })
    X.update_particle({ index = 859 + i, control_point = 0, position = Vector(300, -600, 0) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "develop queen: her lob or range finder taken for her landing")
end)

-- Bishop Dash: his bishop's move particle lays a 2.5 m lane from its CP10 to its CP11 as soon as both are
-- known, timed at 1500 u/s from then; not with one end alone, nor for a bishop of yours
entry("solomon_bishop_dash", function(spell)
  local w = world(spell, actor(870, 3000, 3000, 0, "ability_chessmaster_throwbishop", {}))
  step(w)
  local piece = mkproj(871, 1200, -600, 0, nil, "CNPC_ChessPiece")
  X.track_particle({ name = "particles/abilities/chessmaster/chessmaster_move_bishop.vpcf", index = 872, entity = piece })
  X.update_particle({ index = 872, control_point = 10, position = Vector(1200, -600, 0) })
  S.zones = {}
  step(w)
  assert(#zones_of("lane") == 0, "bishop dash: a lane with one end alone")
  X.update_particle({ index = 872, control_point = 11, position = Vector(-300, -600, 0) })
  S.zones = {} -- every group drawn, as the game does (step draws only one of them)
  for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  local z = zones_of("lane")[1]
  assert(z and math.abs(z.x - 1200) < 1 and math.abs(z.bx + 300) < 1 and math.abs(z.r - 2.5 * UPM) < 1,
    "bishop dash: no 2.5 m lane from its CP10 to its CP11")
  -- timed from its front, which leaves CP10 as the lane is laid
  assert(z.speed == 1500 and z.px and math.abs(z.px - 1200) < 30,
    "bishop dash: lane not timed at 1500 u/s from where it leaves")
end, function(spell)
  -- yours: its particle is on your bishop, owned by you
  local w = world(spell, actor(873, 3000, 3000, 0, "ability_chessmaster_throwbishop", {}))
  step(w)
  X.track_particle({ name = "particles/abilities/chessmaster/chessmaster_move_bishop.vpcf", index = 874, entity = viewer })
  X.update_particle({ index = 874, control_point = 10, position = Vector(1200, -600, 0) })
  X.update_particle({ index = 874, control_point = 11, position = Vector(-300, -600, 0) })
  S.zones = {}
  run(w, 0.3)
  assert(#zones_of("lane") == 0, "bishop dash: your own bishop's dash drawn")
end)

-- Develop Queen Slam: each of her lit squares is its own area on its CP0, sized by its CP1.x, timed 1.2 s
-- from it
entry("solomon_develop_queen_slam", function(spell)
  local w = world(spell, actor(862, 3000, 0, 0, "ability_chessmaster_queen", {}))
  for i, x in ipairs({ 300, 500, 700 }) do
    X.track_particle({ name = "particles/abilities/chessmaster/chessmaster_queen_stomp_post_warning.vpcf", index = 862 + i })
    X.update_particle({ index = 862 + i, control_point = 0, position = Vector(x, -600, 0) })
    X.update_particle({ index = 862 + i, control_point = 1, position = Vector(100, 0, 0) })
  end
  local t0 = S.now
  for _ = 1, 6 do step(w) end
  S.zones = {} -- every group drawn, as the game does (step draws only one of them)
  for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  local zs = zones_of("circle")
  assert(#zs == 3, ("develop queen slam: %d areas for 3 squares"):format(#zs))
  for _, z in ipairs(zs) do
    assert(math.abs(z.r - 100) < 1, "develop queen slam: a square not sized by its CP1.x")
    assert(z.at and math.abs(z.at - (t0 + 1.2)) < 0.05, "develop queen slam: a square not timed 1.2 s on")
  end
end, function(spell)
  -- her landing's warning is not a square
  local w = world(spell, actor(866, 3000, 0, 0, "ability_chessmaster_queen", {}))
  X.track_particle({ name = "particles/abilities/chessmaster/chessmaster_queen_warning_cast.vpcf", index = 867 })
  X.update_particle({ index = 867, control_point = 0, position = Vector(300, -600, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "develop queen slam: her landing's warning taken for a square")
end)
end

do -- Silver's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- a leap off her clip, then off her "leaping" modifier: the wind-up lane timed `release` after the clip
-- at the leap's speed, another clip starting nothing, then the leap's own lane from where it began
local function leap_positive(spell, h, clip, modname, speed, release, range, width)
  local wolf = actor(h, 4000, 0, 0, spell.ability, {})
  local w = world(spell, wolf)
  step(w)
  X.track_animation(wolf, { name = "ability_tail_whack", duration = 0.7 })
  S.zones = {}
  step(w)
  assert(#zones_of("lane") == 0, spell.name .. ": a lane from a clip that isn't its wind-up")
  X.track_animation(wolf, { name = clip, duration = 0.6 })
  local wound = S.now
  local lane
  for _ = 1, 12 do
    S.zones = {}
    step(w)
    lane = zones_of("lane")[1]
    assert(not lane or math.abs(lane.delay - (wound + release - S.now)) < 1e-6 and lane.speed == speed,
      spell.name .. ": the wind-up not timed to the leap")
  end
  assert(lane, spell.name .. ": no lane while she winds up")
  assert_lane(4000, 0, width, range, 2.5, spell.name .. " wind-up", 1.7)

  local wolf2, st2, pos2 = actor(h + 1, 4000, 0, 0, spell.ability, {})
  local w2 = world(spell, wolf2)
  st2.mods = { mod(modname) } -- as it read in game
  for _ = 1, 20 do pos2[1] = pos2[1] + speed / 60; S.zones = {}; step(w2) end
  assert_lane(4000, 0, width, range, 2.5, spell.name, 1.7)
  local z = zones_of("lane")[1]
  assert(z and z.speed and (z.delay or 0) == 0, spell.name .. ": the leap's own lane not timed now")
end

-- and neither her other leap's modifier nor a walk with this one on her draws it
local function leap_negative(spell, h, other, modname)
  local wolf, st, pos = actor(h, 4000, 0, 0, spell.ability, {})
  local w = world(spell, wolf)
  st.mods = { mod(other) }
  for _ = 1, 20 do pos[1] = pos[1] + 1300 / 60; step(w) end
  assert(count_groups(spell) == 0, spell.name .. ": her other leap taken for it")
  local wolf2, st2, pos2 = actor(h + 1, 4000, 0, 0, spell.ability, {})
  local w2 = world(spell, wolf2)
  st2.mods = { mod(modname) }
  for _ = 1, 40 do pos2[1] = pos2[1] - 8 * UPM / 60; S.zones = {}; step(w2) end
  assert(#zones_of("lane") == 0, spell.name .. ": a lane while she walks")
end

-- Boot Kick: AbilityCastRange 10.6 m and LeapForwardOffset 2.5 m, LeapRadius 1.7 m, at 1270 u/s
entry("silver_boot_kick", function(spell)
  leap_positive(spell, 480, "ability_boot_kick_start", "ability_werewolf_kickflip/leaping", 1270, 0.25, 13.1, 1.7)
end, function(spell)
  leap_negative(spell, 482, "ability_werewolf_maulingleap/leaping", "ability_werewolf_kickflip/leaping")
end)

-- Mauling Leap: AbilityCastRange 18.1 m and LeapForwardOffset 0.3 m, LeapRadius 2.8 m, at 1300 u/s
entry("silver_mauling_leap", function(spell)
  leap_positive(spell, 484, "ability_mauling_leap_stand_start", "ability_werewolf_maulingleap/leaping", 1300, 0.35, 18.4, 2.8)
end, function(spell)
  leap_negative(spell, 486, "ability_werewolf_kickflip/leaping", "ability_werewolf_maulingleap/leaping")
end)

-- Entangling Bola: a lane off its bullet (3000 u/s, m_flBulletRadius 38 u), and before it, from her
-- throw clip, along her aim timed to the throw 0.24 s on
entry("silver_entangling_bola", function(spell)
  local silver = actor(488, 9600, 0, 0, "ability_werewolf_netshot", {})
  local w = world(spell, silver)
  step(w)
  X.track_animation(silver, { name = "ability_entangling_bola_haspath", duration = 0.5 })
  local wound = S.now
  S.zones = {}
  step(w)
  local lane = zones_of("lane")[1]
  for _ = 1, 6 do S.zones = {}; step(w); lane = zones_of("lane")[1] end
  assert(lane and math.abs(lane.delay - (wound + 0.24 - S.now)) < 1e-6 and lane.speed == 3000,
    "entangling bola: the wind-up not timed to the throw")
  -- aimed up as she winds up, the lane climbs with the aim rather than lying on the ground
  local sup = actor(971, 9600, 3000, 0, "ability_werewolf_netshot", {})
  local supw = world(spell, sup)
  step(supw)
  sup.m_angEyeAngles = { pitch = -30, yaw = 0 }
  X.track_animation(sup, { name = "ability_entangling_bola_haspath", duration = 0.5 })
  local supt = S.now
  for _, at in ipairs({ 0.05, 0.2 }) do
    while S.now < supt + at do step(supw) end
    local up
    for _, g in pairs(S.list) do if g.landing_ent == sup then up = g end end
    local a, b = up and up.path and up.path[1], up and up.land
    assert(a and b and math.abs((b.z - a.z) / (b.x - a.x) - math.tan(math.rad(30))) < 0.01,
      ("entangling bola: aimed 30 deg up, the lane %.2f s into the wind-up not along it"):format(at))
  end

  local silver2 = actor(489, 9600, 0, 0, "ability_werewolf_netshot", {})
  local w2 = world(spell, silver2)
  X.track_bullet({ weapon_name = "ability_werewolf_netshot", shooter = silver2, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w2)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, "entangling bola: the throw made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 38 / UPM, 152.4, nil, "entangling bola")
  local l = zones_of("lane")
  assert(#l >= 1 and l[#l].speed == 3000, "entangling bola: its lane not timed at 3000 u/s")
end, function(spell)
  -- her rifle's bullets aren't the bola, and her kick's clip starts nothing
  local silver = actor(490, 9600, 0, 0, "ability_werewolf_netshot", {})
  local w = world(spell, silver)
  X.track_bullet({ weapon_name = "citadel_weapon_werewolf_rifle", shooter = silver, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  X.track_animation(silver, { name = "ability_boot_kick_start", duration = 0.6 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "entangling bola: her rifle or kick taken for the bola")
end)

-- Rake: a 10 m, 60 deg fan from Mina's rake clip, timed 0.1 s on
entry("mina_rake", function(spell)
  local mina = actor(487, 7800, 0, 0, "ability_vampirebat_steallife", { AbilityCastRange = 10 })
  local w = world(spell, mina)
  step(w)
  X.track_animation(mina, { name = "vampirebat_ability_rake", duration = 0.93 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  assert(z and math.abs(z.at - (t0 + 0.1)) < 1e-6 and math.abs(z.r - 10 * UPM) < 1
    and math.abs(z.half - math.rad(30)) < 1e-6, "rake: no 10 m, 60 deg fan timed 0.1 s after her clip")
end, function(spell)
  local mina = actor(488, 7800, 0, 0, "ability_vampirebat_steallife", {})
  local w = world(spell, mina)
  step(w)
  X.track_animation(mina, { name = "vampirebat_weapon_run_nw", duration = 0.53 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "rake: drawn without its clip")
end)

-- Light Eater: a 10 m, 70 deg fan from her cast clip, timed AbilityCastDelay 0.3 s on
-- (ability_unicorn_radiantblast:287769, AbilityCastRange :287751, TargetingConeAngle :287878)
entry("celeste_light_eater", function(spell)
  local celeste = actor(244, 6600, 0, 0, "ability_unicorn_radiantblast", { AbilityCastRange = 10, TargetingConeAngle = 70 })
  local w = world(spell, celeste)
  step(w)
  X.track_animation(celeste, { name = "ability_unicorn_radiant_blast", duration = 1.5 })
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("cone")[1]
  assert(z and math.abs(z.at - (t0 + 0.3)) < 1e-6 and math.abs(z.r - 10 * UPM) < 1
    and math.abs(z.half - math.rad(35)) < 1e-6, "light eater: no 10 m, 70 deg fan timed 0.3 s after her clip")
end, function(spell)
  -- her blast particle comes with the hit, too late to start anything; nor does her dash clip
  local celeste, st = actor(245, 6600, 0, 0, "ability_unicorn_radiantblast", {})
  local w = world(spell, celeste)
  step(w)
  st.particles = { "particles/abilities/unicorn/unicorn_radiant_blast.vpcf" }
  X.track_animation(celeste, { name = "dash_ground", duration = 1.4 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "light eater: drawn without its cast clip")
end)

-- Go For The Throat: a 7.5 m, 40 deg fan from her bite clip, standing or moving, timed 0.2 s on
entry("silver_go_for_the_throat", function(spell)
  for i, clip in ipairs({ "ability_go_for_the_throat_idle", "ability_go_for_the_throat_haspath" }) do
    local wolf = actor(490 + i, 7800, 0, 0, "ability_werewolf_frenzy", { AbilityCastRange = 7.5 })
    local w = world(spell, wolf)
    step(w)
    X.track_animation(wolf, { name = clip, duration = 0.7 })
    local t0 = S.now
    S.zones = {}
    step(w)
    local z = zones_of("cone")[1]
    assert(z and math.abs(z.at - (t0 + 0.2)) < 1e-6 and math.abs(z.r - 7.5 * UPM) < 1
      and math.abs(z.half - math.rad(20)) < 1e-6, "go for the throat: no 7.5 m, 40 deg fan timed 0.2 s after " .. clip)
  end
end, function(spell)
  local wolf = actor(493, 7800, 0, 0, "ability_werewolf_frenzy", {})
  local w = world(spell, wolf)
  step(w)
  X.track_animation(wolf, { name = "ability_tail_whack", duration = 0.7 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "go for the throat: drawn without its clip")
end)

-- Tail Whack: her clip starts a SlashRadius 10 m ring on her, timed to the smash 0.15 s on, gone after it
entry("silver_tail_whack", function(spell)
  local wolf = actor(494, 9600, 0, 0, "ability_werewolf_cripplingslash", { SlashRadius = 10 })
  local w = world(spell, wolf)
  step(w)
  X.track_animation(wolf, { name = "ability_tail_whack", duration = 0.7 })
  local cast = S.now
  S.zones = {}
  step(w)
  local ring = zones_of("circle")[1]
  assert(ring and math.abs(ring.r - 10 * UPM) < 1 and math.abs(ring.x - 9600) < 1, "tail whack: no 10 m ring on her")
  assert(ring.at and math.abs(ring.at - (cast + 0.15)) < 1e-6 and not ring.lingers,
    "tail whack: the ring not timed to the smash")
  run(w, 1)
  S.zones = {}
  step(w)
  assert(#zones_of("circle") == 0, "tail whack: the ring still up after the smash")
  -- the entry needs an area up at the end: a second whack
  X.track_animation(wolf, { name = "ability_tail_whack", duration = 0.7 })
  step(w)
end, function(spell)
  local wolf = actor(495, 9600, 0, 0, "ability_werewolf_cripplingslash", {})
  local w = world(spell, wolf)
  step(w)
  X.track_animation(wolf, { name = "ability_go_for_the_throat_idle", duration = 0.7 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "tail whack: drawn without its clip")
end)
end

do -- Shiv's, in a block of their own: the main chunk is at Lua's 200 locals
-- Serrated Knives: a lane off each knife's bullet (4500 u/s, m_flBulletRadius 23 u)
entry("shiv_serrated_knives", function(spell)
  local shiv = actor(700, 9600, 0, 0, "citadel_ability_shiv_dagger", {})
  local w = world(spell, shiv)
  X.track_bullet({ weapon_name = "citadel_ability_shiv_dagger", shooter = shiv, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, "serrated knives: the throw made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 23 / UPM, 254, nil, "serrated knives")
  local lane
  for _, z in ipairs(S.zones) do if z.kind == "lane" then lane = z end end
  assert(lane and lane.speed == 4500, "serrated knives: its lane not timed at 4500 u/s")
end, function(spell)
  -- his gun's bullets aren't the knives
  local shiv = actor(701, 9600, 0, 0, "citadel_ability_shiv_dagger", {})
  local w = world(spell, shiv)
  X.track_bullet({ weapon_name = "citadel_weapon_shiv_set", shooter = shiv, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "serrated knives: his gun's bullet taken for a knife")
end)

-- Slice and Dice: a lane off his dash modifier, DashRadius 2.5 m each side, DashRange 12 m at 2400 u/s
entry("shiv_slice_and_dice", function(spell)
  local function lanes() -- every group of it drawn: step() draws one, and the dash's hides its echo
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    local out = {}
    for _, z in ipairs(S.zones) do if z.kind == "lane" then out[#out + 1] = z end end
    return out
  end
  -- the wind-up: his ability_dash_start clip, 0.24 s before he moves. Along his aim, timed to the dash
  local shiv2, st2, pos2 = actor(708, 1200, 0, 0, "citadel_ability_shiv_dash", { DashRange = 12 })
  local w2 = world(spell, shiv2)
  step(w2)
  X.track_animation(shiv2, { name = "ability_dash_start", duration = 0.33 })
  local wound = S.now
  for _ = 1, 12 do step(w2) end
  S.zones = {}
  step(w2)
  local z = lanes()[1]
  assert(z and z.delay and math.abs(z.delay - (wound + 0.24 - S.now)) < 1e-6 and z.speed == 2400,
    "slice and dice: the wind-up not timed to the dash leaving")

  -- the echo: 0.75 s after the dash its particle plays again and it strikes along the dash's path.
  -- Laid from the dash once it is over, timed to leave then; the echo particle starts no dash of its own
  local DASH = "particles/abilities/shiv/shiv_dash_instant.vpcf"
  X.track_particle({ name = DASH, entity = shiv2, index = 7081 })
  local dashed = S.now
  st2.mods = { mod("citadel_ability_shiv_dash/modifier_citadel_shiv_dash") }
  for _ = 1, 12 do pos2[1] = pos2[1] + 2400 / 60; step(w2) end
  st2.mods = {}
  local echo
  for _ = 1, 20 do
    pos2[1] = pos2[1] - 300 / 60 -- he walks back the way he came
    S.zones = {}
    step(w2)
    for _, l in ipairs(lanes()) do if l.delay and l.delay > 0.2 then echo = l end end
  end
  -- to where he was as it was laid, 0.3 s in: the dash's 480 u, less 0.1 s of walking back
  assert(echo and math.abs(echo.x - 1200) < 1 and math.abs(echo.bx - 1650) < 1 and echo.speed == 2400
    and math.abs(echo.px - 1200) < 1, "slice and dice: no echo along the dash's path")
  while S.now < dashed + 0.75 do step(w2) end
  X.track_particle({ name = DASH, entity = shiv2, index = 7082 })
  local moved_echo = false
  for _ = 1, 30 do -- past when an echo of it would be laid, from his walk
    pos2[1] = pos2[1] - 300 / 60
    S.zones = {}
    step(w2)
    for _, l in ipairs(lanes()) do
      assert(l.bx > l.x, "slice and dice: the echo particle drawn as a dash the way he walks")
      if l.px and l.px > 1350 then moved_echo = true end
    end
  end
  assert(moved_echo, "slice and dice: echo front never moved along its lane once it left")

  -- a new map: the clock starts over, and his dash late in the last one holds off no echo on this one
  local function dash_echo(w, index) -- a dash from 1200; the echo laid from it, or nil
    pos2[1] = 1200
    step(w)
    X.track_particle({ name = DASH, entity = shiv2, index = index })
    st2.mods = { mod("citadel_ability_shiv_dash/modifier_citadel_shiv_dash") }
    for _ = 1, 12 do pos2[1] = pos2[1] + 2400 / 60; step(w) end
    st2.mods = {}
    local found
    for _ = 1, 20 do
      S.zones = {}
      step(w)
      for _, l in ipairs(lanes()) do if l.delay and l.delay > 0.2 then found = l end end
    end
    return found
  end
  local late = world(spell, shiv2)
  late.t = 1800
  assert(dash_echo(late, 7083), "slice and dice: no echo late in a match")
  assert(dash_echo(world(spell, shiv2), 7084), "map restart: the last map's dash held his echo off")

  -- the dash itself, last: its lane is what the run checks Evade gets
  local shiv, st, pos = actor(702, 1200, 0, 0, "citadel_ability_shiv_dash", { DashRange = 12 })
  local w = world(spell, shiv)
  st.mods = { mod("citadel_ability_shiv_dash/modifier_citadel_shiv_dash") } -- as it read in game
  for _ = 1, 8 do pos[1] = pos[1] + 2400 / 60; step(w) end
  assert_lane(1200, 0, 2.5, 12, 2.5, "slice and dice", 1.8)
end, function(spell)
  -- Calico's Leaping Slash wears the same modifier, under her own ability
  local calico, cst = actor(703, 1200, 0, 0, "ability_nano_dash", {})
  local shiv = actor(704, 1200, 300, 0, "citadel_ability_shiv_dash", {})
  cst.mods = { mod("ability_nano_dash/modifier_citadel_shiv_dash") }
  run(world(spell, shiv, { calico }), 0.4)
  assert(count_groups(spell) == 0, "slice and dice: Calico's leap taken for his dash")
end)

-- Killing Blow: his cast particle, you 300 u (7.6 m) in front, inside AbilityCastRange 12 m: timed
-- 0.15 s out, under Hit Buffer: the execute landed 0.07-0.41 s after it
local KB_TELL = "particles/abilities/shiv/shiv_killing_blow_cast.vpcf"
local function kb_zone()
  for _, z in ipairs(S.zones) do if z.kind == "target" then return z end end
end
entry("shiv_killing_blow", function(spell)
  local shiv, st = actor(705, -300, -600, 0, "citadel_ability_shiv_killing_blow", { AbilityCastRange = 12 })
  local w = world(spell, shiv)
  st.particles = { KB_TELL }
  S.zones = {}
  step(w)
  local zn = kb_zone()
  assert(zn and math.abs(zn.at - (1 / 60 + 0.15)) < 0.02, "killing blow: no target zone timed 0.15 s out")
end, function(spell)
  -- from 15 m, out of his 12 m; and the icon only he sees over you is not his cast
  local shiv, st = actor(706, -600, -600, 0, "citadel_ability_shiv_killing_blow", { AbilityCastRange = 12 })
  local w = world(spell, shiv)
  st.particles = { KB_TELL }
  S.zones = {}
  run(w, 0.3)
  assert(not kb_zone(), "killing blow: aimed at you from 15 m, out of his 12 m")
  local near, nst = actor(707, -300, -600, 0, "citadel_ability_shiv_killing_blow", { AbilityCastRange = 12 })
  nst.particles = { "particles/abilities/shiv/shiv_killing_blow_cast_tgt_icon.vpcf" }
  S.zones = {}
  run(world(spell, near), 0.3)
  assert(not kb_zone(), "killing blow: his target icon taken for the cast")
end)
end

do -- Vindicta's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Stake: lobbed as a bullet (1600 u/s, gravity 0.8); its CaptureRadius 9 m area where it lands, timed
entry("vindicta_stake", function(spell)
  local vindicta = actor(720, 9000, 0, 0, "citadel_ability_hornet_chain", { CaptureRadius = 9 })
  local w = world(spell, vindicta)
  step(w)
  local n = math.sqrt(1 + 0.04)
  X.track_bullet({ weapon_name = "citadel_ability_hornet_chain", shooter = vindicta,
    start_pos = Vector(9000, 0, 100), direction = Vector(1 / n, 0, 0.2 / n) })
  S.zones = {}
  local g = step(w)
  assert(g and g.shot and g.land and g.land.z < 20, "stake: its bullet drew no lob to the ground")
  local zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.r - 9 * UPM) < 1 and zn.at and math.abs(zn.at - g.lands_at) < 0.05
    and math.abs(zn.x - g.land.x) < 1, "stake: no 9 m area where it lands, timed to the landing")
end, function(spell)
  -- her rifle's bullets and her crow aren't the stake
  local vindicta = actor(721, 9000, 0, 0, "citadel_ability_hornet_chain", {})
  local w = world(spell, vindicta)
  for _, wn in ipairs({ "citadel_weapon_hornet_set", "citadel_ability_hornet_sting" }) do
    X.track_bullet({ weapon_name = wn, shooter = vindicta, start_pos = Vector(9000, 0, 100), direction = Vector(1, 0, 0) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "stake: her rifle or crow taken for the stake")
end)

-- Crow Familiar: a lane off each of its bullets (4250 u/s, m_flBulletRadius 26 u)
entry("vindicta_crow_familiar", function(spell)
  local vindicta = actor(722, 9600, 0, 0, "citadel_ability_hornet_sting", {})
  local w = world(spell, vindicta)
  X.track_bullet({ weapon_name = "citadel_ability_hornet_sting", shooter = vindicta, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot and math.abs(r.land.y) < 1 then g = r end end
  assert(g, "crow familiar: the crow made no lane along her aim")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, 26 / UPM, 215.9, nil, "crow familiar")
  local lane = zones_of("lane")[1]
  assert(lane and lane.speed == 4250, "crow familiar: its lane not timed at 4250 u/s")

  -- the volley's 13 bullets all come with her aim: the first lays a lane per offset, fanned out to
  -- 6.5 deg each side, and the other 12 add none
  local crow = actor(724, 9600, 0, 0, "citadel_ability_hornet_sting", {})
  local w2 = world(spell, crow)
  for _ = 1, 13 do
    X.track_bullet({ weapon_name = "citadel_ability_hornet_sting", shooter = crow, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  end
  step(w2)
  local ends = {}
  for _, r in pairs(S.list) do
    if r.spell == spell and r.shot and r.owner == crow then ends[#ends + 1] = math.deg(math.atan(r.land.y, r.land.x - 9600)) end
  end
  table.sort(ends)
  assert(#ends == #spell.scatter, ("crow familiar: %d lanes for a volley, not %d"):format(#ends, #spell.scatter))
  assert(math.abs(ends[1] + 6.5) < 0.01 and math.abs(ends[#ends] - 6.5) < 0.01, "crow familiar: the fan not 6.5 deg each side")
end, function(spell)
  -- her rifle's bullets and the stake aren't the crow
  local vindicta = actor(723, 9600, 0, 0, "citadel_ability_hornet_sting", {})
  local w = world(spell, vindicta)
  for _, wn in ipairs({ "citadel_weapon_hornet_set", "citadel_ability_hornet_chain" }) do
    X.track_bullet({ weapon_name = wn, shooter = vindicta, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  end
  run(w, 0.4)
  assert(count_groups(spell) == 0, "crow familiar: her rifle or stake taken for the crow")
end)
end

do -- Warden's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Alchemical Flask: thrown (m_flSpeed 980, m_flUpSpeed 385, gravity 1.96) from 100 u up, it lands
-- 0.68 s on, 665 u ahead; its Radius 5.5 m burst is drawn there, timed to the landing
entry("warden_alchemical_flask", function(spell)
  local warden = actor(610, 3000, 0, 0, "ability_warden_crowd_control", { Radius = 5.5 })
  local flask, _, pos = mkproj(611, 3200, 0, 100, "particles/abilities/warden/warden_flask_grenade_projectile.vpcf")
  local w = world(spell, warden, { flask })
  local G = 800 * 1.96
  local T = (385 + math.sqrt(385 ^ 2 + 2 * G * 100)) / G
  local x, z, vz = 3200, 100, 385
  for i = 1, 12 do
    x, z, vz = x + 980 / 60, z + vz / 60 - 0.5 * G / 3600, vz - G / 60
    pos[1], pos[3] = x, z
    S.zones = {}
    step(w)
    if i == 12 then
      local c = zones_of("circle")[1]
      assert(c and math.abs(c.r - 5.5 * UPM) < 1 and math.abs(c.x - (3200 + 980 * T)) < 0.5 * UPM,
        "alchemical flask: no 5.5 m burst where it lands")
      assert(c.at and math.abs(c.at - T) < 0.08, ("alchemical flask: burst timed %s s, wanted %.2f")
        :format(tostring(c.at), T))
    end
  end
end, function(spell)
  -- his cast effect and the burst's own effects are not the flask
  local warden = actor(612, 3000, 0, 0, "ability_warden_crowd_control", {})
  local cast = mkproj(613, 3200, 0, 100, "particles/abilities/warden/warden_flask_grenade.vpcf")
  local aoe = mkproj(614, 3600, 0, 0, "particles/abilities/warden/warden_flask_grenade_aoe.vpcf")
  run(world(spell, warden, { cast, aoe }), 0.4)
  assert(count_groups(spell) == 0, "alchemical flask: his cast or burst effect taken for the flask")
end)

-- Binding Word: cast at you from the moment its debuff comes on you, timed EscapeTime 2.8 s on;
-- cleansed (Dispel Magic) or escaped past 20 m, no longer cast at you
entry("warden_binding_word", function(spell)
  local warden = actor(615, 3000, 0, 0, "ability_warden_lock_down", { AbilityCastRange = 15 })
  local w = world(spell, warden)
  step(w)
  local mark = mod("ability_warden_lock_down/modifier_warden_lockdown_debuff")
  local mods = viewer.get_modifiers
  viewer.get_modifiers = function() return { mark } end
  X.track_modifier_add(mark, viewer)
  local t0 = S.now
  S.zones = {}
  step(w)
  local z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 2.8)) < 1e-6, "binding word: not cast at you, timed 2.8 s on, once marked")
  while S.now < t0 + 1.0 do step(w) end
  S.zones = {}
  step(w)
  viewer.get_modifiers = mods
  z = zones_of("target")[1]
  assert(z and math.abs(z.at - (t0 + 2.8)) < 1e-6, "binding word: dropped while its mark is still on you")
end, function(spell)
  -- mark gone (dispelled or escaped past 20 m): no longer cast at you
  local w0 = world(spell, actor(614, 3000, 0, 0, "ability_warden_lock_down", { AbilityCastRange = 15 }))
  step(w0)
  X.track_modifier_add(mod("ability_warden_lock_down/modifier_warden_lockdown_debuff"), viewer)
  S.zones = {}
  run(w0, 0.5)
  assert(#zones_of("target") == 0, "binding word: still cast at you after its mark was cleansed or escaped")
  -- his mark on another hero, or the root itself on you: nothing
  local victim = actor(616, 300, -600, 0, nil, {})
  local warden = actor(617, 300, 0, 0, "ability_warden_lock_down", {})
  local w = world(spell, warden, { victim })
  step(w)
  X.track_modifier_add(mod("ability_warden_lock_down/modifier_warden_lockdown_debuff"), victim)
  X.track_modifier_add(mod("ability_warden_lock_down/modifier_citadel_root"), viewer)
  S.zones = {}
  run(w, 0.4)
  assert(#zones_of("target") == 0, "binding word: cast at you with no mark on you")
end)
end

do -- Viscous's, in a block of their own: the main chunk is at Lua's 200 locals
local function zone_of(kind)
  for _, z in ipairs(S.zones) do if z.kind == kind then return z end end
end

-- Splatter: thrown at 600 u/s, 300 up under sv_gravity, it bounces off the floor at 0.6 of its fall
-- twice and lies there. Its 5 m area is where each fall comes down, timed to it
entry("viscous_splatter", function(spell)
  local vis = actor(800, 3000, 0, 0, "viscous_goo_grenade", { Radius = 5 })
  local ball, _, pos = mkproj(801, 3200, 0, 100, "particles/abilities/viscous/viscous_sticky_grenade_projectile.vpcf")
  local w = world(spell, vis, { ball })
  local x, z, vx, vz, n, bounced, guess, checked = 3200, 100, 600, 300, 1, 0, nil, {}
  for i = 1, 4 * 60 do
    local t = i / 60
    if n > 3 then break end
    x, z, vz = x + vx / 60, z + vz / 60 - 0.5 * 800 / 3600, vz - 800 / 60
    if z <= 0 then
      -- the guess from 0.15 s or more after the last bounce, a sample in, is this landing
      assert(guess and math.abs(guess.x - x) < 0.5 * UPM and math.abs(guess.at - t) < 0.08,
        ("splatter: landing %d at %.0f, %.2f s; drawn at %s, %s"):format(n, x, t,
          guess and ("%.0f"):format(guess.x) or "-", guess and ("%.2f s"):format(guess.at) or "-"))
      checked[n], n, bounced, guess, z, vz = true, n + 1, t, nil, 0, -vz * 0.6
    end
    pos[1], pos[3] = x, z
    S.zones = {}
    step(w)
    local zn = zone_of("circle")
    if zn and t > bounced + 0.15 then
      assert(math.abs(zn.r - 5 * UPM) < 1, "splatter: its area isn't 5 m")
      guess = guess or { x = zn.x, at = zn.at } -- the earliest guess this fall
    end
  end
  assert(checked[1] and checked[2] and checked[3], "splatter: not every landing was drawn and timed")
  -- the entry needs an area up at the end: one more in flight
  local ball2, _, pos2 = mkproj(802, 3200, 0, 100, "particles/abilities/viscous/viscous_sticky_grenade_projectile.vpcf")
  local w2 = world(spell, actor(803, 3000, 0, 0, "viscous_goo_grenade", {}), { ball2 })
  for i = 1, 6 do pos2[1], pos2[3] = 3200 + 600 * i / 60, 100 + 250 * i / 60; step(w2) end
end, function(spell)
  -- the slow on a hero it hit isn't the ball
  local vis = actor(804, 3000, 0, 0, "viscous_goo_grenade", {})
  local goo = mkproj(805, 3200, 0, 100, "particles/abilities/viscous/viscous_sticky_grenade_debuff.vpcf")
  run(world(spell, vis, { goo }), 0.4)
  assert(count_groups(spell) == 0, "splatter: its debuff particle detected")
end)

end

do -- Vyper's: each a lane off its bullet, and her gun's bullets are neither
local function bullet_positive(spell, h, radius, range, speed)
  local vyper = actor(h, 9600, 0, 0, spell.ability, {})
  local w = world(spell, vyper)
  X.track_bullet({ weapon_name = spell.ability, shooter = vyper, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  S.zones = {}
  step(w)
  local g
  for _, r in pairs(S.list) do if r.spell == spell and r.shot then g = r end end
  assert(g, spell.name .. ": the throw made no lane")
  clear_rec()
  D.draw_entity(g, viewer)
  assert_lane(9600, 0, radius / UPM, range, nil, spell.name)
  local lane
  for _, z in ipairs(S.zones) do if z.kind == "lane" then lane = z end end
  assert(lane and lane.speed == speed, spell.name .. ": its lane not timed at " .. speed .. " u/s")
end
local function bullet_negative(spell, h)
  local vyper = actor(h, 9600, 0, 0, spell.ability, {})
  local w = world(spell, vyper)
  X.track_bullet({ weapon_name = "citadel_weapon_viper_set", shooter = vyper, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
  run(w, 0.4)
  assert(count_groups(spell) == 0, spell.name .. ": her gun's bullet taken for it")
end

-- Screwjab Dagger: 4200 u/s, m_flBulletRadius 23 u, its 2 s lifetime 213.4 m
entry("vyper_screwjab_dagger", function(spell) bullet_positive(spell, 810, 23, 213.4, 4200) end,
  function(spell) bullet_negative(spell, 811) end)
-- Petrifying Bola: 2000 u/s, m_flBulletRadius 45 u, its 2 s lifetime 101.6 m
entry("vyper_petrifying_bola", function(spell) bullet_positive(spell, 812, 45, 101.6, 2000) end,
  function(spell) bullet_negative(spell, 813) end)
end

do -- Wraith's, in a block of their own: the main chunk is at Lua's 200 locals
-- Card Trick: a line off each card (its suit's trail), m_flTriggerRadius 15 u, at m_flSpeed 1080 u/s
entry("wraith_card_trick", function(spell)
  local wraith = actor(710, 7400, 0, 0, "citadel_ability_card_toss", {})
  local card, _, pos = mkproj(711, 7500, 0, 40, "particles/abilities/wraith/wraith_card_trick_spade.vpcf")
  local w = world(spell, wraith, { card })
  for _ = 1, 20 do S.zones = {}; step(w); pos[1] = pos[1] + 1080 / 60 end
  assert_lane(7500, 40, 15 / UPM, 100, nil, "card trick")
  local l = {}
  for _, z in ipairs(S.zones) do if z.kind == "lane" then l[#l + 1] = z end end
  assert(#l == 1 and l[1].speed == 1080, "card trick: the card's lane not timed at its 1080 u/s")

  local function lanes()
    S.zones = {}
    for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
    local out = {}
    for _, z in ipairs(S.zones) do
      assert(z.kind == "lane", "card trick: drawn as a sure hit (" .. z.kind .. "), but a card can miss")
      out[#out + 1] = z
    end
    return out
  end
  -- her throw clip, 800 u off: a lane along her aim at once, from her, the card leaving with the clip
  local wraith2 = actor(717, -800, -600, 0, "citadel_ability_card_toss", {})
  local w2 = world(spell, wraith2)
  step(w2)
  X.track_animation(wraith2, { name = "ability_card_trick", duration = 0.67 })
  step(w2)
  local thrown
  for _, z in ipairs(lanes()) do if math.abs(z.x - (-800)) < 1 then thrown = z end end
  assert(thrown and thrown.speed == 1080 and (thrown.delay or 0) == 0, "card trick: her throw clip drew no lane from her")
  -- a card that curves (it homes): its lane along where it heads now, not the average since first seen
  local wraith3 = actor(718, -900, 0, 0, "citadel_ability_card_toss", {})
  local card3, _, pos3 = mkproj(719, -600, 0, 50, "particles/abilities/wraith/wraith_card_trick_heart.vpcf")
  local w3 = world(spell, wraith3, { card3 })
  for _ = 1, 10 do step(w3); pos3[1] = pos3[1] + 1080 / 60 end -- along +x
  for _ = 1, 6 do step(w3); pos3[2] = pos3[2] - 1080 / 60 end  -- turned toward you, along -y
  step(w3)
  local l3 = lanes()[1]
  local ex, ey = l3.bx - l3.x, l3.by - l3.y
  assert(math.abs(ex) < 0.05 * math.abs(ey) and ey < 0, "card trick: a turning card's lane not along where it heads now")
end, function(spell)
  -- the card summoned over her head is not one thrown
  local wraith = actor(712, 7400, 0, 0, "citadel_ability_card_toss", {})
  local summoned = mkproj(713, 7400, 0, 120, "particles/abilities/wraith/wraith_psychic_card_spawn.vpcf")
  run(world(spell, wraith, { summoned }), 0.4)
  assert(count_groups(spell) == 0, "card trick: the summoned card taken for a thrown one")
end)

-- Telekinesis: m_TargetParticle on you starts it, on the hero playing Wraith, timed AbilityCastDelay
-- 0.45 s out
local TK_TELL = "particles/abilities/wraith/wraith_psychic_lift_cast.vpcf"
local function tk_zone()
  for _, z in ipairs(S.zones) do if z.kind == "target" then return z end end
end
entry("wraith_telekinesis", function(spell)
  local wraith = actor(714, 200, -600, 0, "citadel_ability_psychic_lift", { AbilityCastRange = 10 })
  local w = world(spell, wraith)
  step(w) -- a scan, so the heroes are listed
  X.track_particle({ name = TK_TELL, entity = viewer, index = 7141 })
  local told = S.now
  S.zones = {}
  step(w)
  local zn = tk_zone()
  assert(zn and math.abs(zn.at - (told + 0.45)) < 1e-6, "telekinesis: its tell on you drew nothing")
  S.targeted = {}
end, function(spell)
  -- the same tell on another hero: he is lifted, not you
  local wraith = actor(715, -300, -600, 0, "citadel_ability_psychic_lift", { AbilityCastRange = 10 })
  local ally = actor(716, 0, -400, 0, "citadel_ability_card_toss", {})
  local w = world(spell, wraith, { ally })
  step(w)
  X.track_particle({ name = TK_TELL, entity = ally, index = 7161 })
  S.zones = {}
  run(w, 0.3)
  assert(not tk_zone(), "telekinesis: its tell on another hero taken as aimed at you")
  S.targeted = {}
end)
end

do -- Venator's, in a block of their own: the main chunk is at Lua's 200 locals
local function zones_of(kind)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
  return out
end

-- Consecrating Grenade: thrown low (2100 u/s, 100 up, gravity 0.7), it comes down, bounces on at half its
-- fall with its speed along the ground kept, and blows BounceLifetime 0.5 s after the first touch, in the
-- air, well past it. Its 4.5 m area is drawn where it blows, timed to it, both before the touch and after
entry("venator_consecrating_grenade", function(spell)
  local priest = actor(720, 3000, 0, 0, "ability_priest_flashbang", { Radius = 4.5 })
  local nade, _, pos = mkproj(721, 3000, 0, 150, "particles/abilities/priest/priest_flashbang_proj.vpcf")
  local w = world(spell, priest, { nade })
  local G = 800 * 0.7
  local x, z, vx, vz, touched = 3000, 150, 2100, 100, nil
  local seen = {}
  -- where it really blows: flown on ahead of the frames
  local bx, bt
  do
    local fx, fz, fvz, ft, ftouch = x, z, vz, 0, nil
    while not (ftouch and ft >= ftouch + 0.5) do
      ft = ft + 1 / 60
      fx, fz, fvz = fx + vx / 60, fz + fvz / 60 - 0.5 * G / 3600, fvz - G / 60
      if fz <= 0 then ftouch, fz, fvz = ftouch or ft, 0, -fvz * 0.5 end
    end
    bx, bt = fx, ftouch + 0.5
    assert(bx - (3000 + vx * ftouch) > 15 * UPM, "consecrating grenade fixture: it blows near its first touch")
  end
  for i = 1, 120 do
    local t = i / 60
    if t >= bt - 1e-9 then break end
    x, z, vz = x + vx / 60, z + vz / 60 - 0.5 * G / 3600, vz - G / 60
    if z <= 0 then touched, z, vz = touched or t, 0, -vz * 0.5 end
    pos[1], pos[3] = x, z
    S.zones = {}
    step(w)
    local zn = zones_of("circle")[1]
    if t > 0.15 and zn then
      local phase = touched and (t > touched + 0.1 and "after" or nil) or "before"
      if phase then
        -- 1.5 m: this fixture counts each touch on the frame after it, so its blast is ~1 m long
        assert(math.abs(zn.x - bx) < 1.5 * UPM and math.abs(zn.r - 4.5 * UPM) < 1, ("consecrating grenade: "
          .. "%s the bounce its area is %.1f m from where it blows"):format(phase, math.abs(zn.x - bx) / UPM))
        assert(math.abs(zn.at - bt) < 0.05, ("consecrating grenade: %s the bounce timed %.2f s, wanted %.2f")
          :format(phase, zn.at, bt))
        seen[phase] = true
      end
    end
  end
  assert(seen.before and seen.after, "consecrating grenade: not drawn both before and after its bounce")

  -- his throw clip lobs it at once, from his chest along his aim: its area where it blows, timed,
  -- before any grenade is seen; the grenade, once followed, takes over from it
  local priest2 = actor(731, 3000, 0, 0, "ability_priest_flashbang", { Radius = 4.5 })
  local nade2, nst2, pos2 = mkproj(732, 3000, 0, 36, nil)
  local w2 = world(spell, priest2, { nade2 })
  step(w2)
  X.track_animation(priest2, { name = "ability_flashbang_run", duration = 0.5 })
  local t0 = S.now
  S.zones = {}
  step(w2)
  local zn = zones_of("circle")[1]
  -- from 36 u up the same lob comes down 0.58 s on and blows 0.5 s later, 2100 u/s along the ground
  local touch = (100 + math.sqrt(100 * 100 + 2 * G * 36)) / G
  local wx = 3000 + 2100 * (touch + 0.5)
  assert(zn and math.abs(zn.x - wx) < 1 * UPM and math.abs(zn.at - (t0 + touch + 0.5)) < 0.05,
    ("consecrating grenade: his clip's lob not drawn where and when it blows (%.1f m off)")
    :format(zn and math.abs(zn.x - wx) / UPM or -1))
  nst2.particles[1] = "particles/abilities/priest/priest_flashbang_proj.vpcf"
  for i = 1, 12 do pos2[1] = 3000 + 2100 * i / 60; pos2[3] = 36 + 100 * i / 60 - 0.5 * G * (i / 60) ^ 2; S.zones = {}; step(w2) end
  -- every group of it drawn, as the game does: step draws only one
  S.zones = {}
  for _, r in pairs(S.list) do if r.spell == spell then D.draw_entity(r, viewer) end end
  assert(#zones_of("circle") == 1, "consecrating grenade: the lob still drawn beside the grenade it gave way to")

  -- thrown into you: it blows on you as it gets there, no fuse, and its area is where it would touch you,
  -- `contact` 1.5 m round, to step off its way: not its 4.5 m blast, too wide to walk out of in time
  local priest3 = actor(733, -1000, -600, 0, "ability_priest_flashbang", { Radius = 4.5 })
  local w3 = world(spell, priest3)
  step(w3)
  -- a clip whose name doesn't read is no throw: nil, it was the `throw_anim` of this entry, which has none
  X.track_animation(priest3, {})
  for _, r in pairs(S.groups) do assert(not (r.spell == spell and r.shot), "consecrating grenade: thrown by a nameless clip") end
  X.track_animation(priest3, { name = "ability_flashbang", duration = 0.4 })
  local t3 = S.now
  -- one throw plays its clips again within 0.3 s: still one grenade, one arc
  step(w3)
  X.track_animation(priest3, { name = "ability_flashbang_run", duration = 0.5 })
  local lobs = 0
  for _, r in pairs(S.groups) do if r.spell == spell and r.shot then lobs = lobs + 1 end end
  assert(lobs == 1, "consecrating grenade: one throw's clips lobbed " .. lobs .. " grenades")
  S.zones = {}
  step(w3)
  zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.x) <= 1.5 * UPM and math.abs(zn.y + 600) < 1 and math.abs(zn.r - 1.5 * UPM) < 1
    and math.abs(zn.at - (t3 + 1000 / 2100)) < 0.03,
    "consecrating grenade: thrown into you, not drawn blowing on you as it gets there")
  -- and the grenade itself, followed with no clip seen
  local priest4 = actor(734, -1000, -600, 0, "ability_priest_flashbang", { Radius = 4.5 })
  local nade4, _, pos4 = mkproj(735, -1000, -600, 36, "particles/abilities/priest/priest_flashbang_proj.vpcf")
  local w4 = world(spell, priest4, { nade4 })
  for i = 1, 9 do
    local t = i / 60
    pos4[1], pos4[3] = -1000 + 2100 * t, 36 + 100 * t - 0.5 * G * t * t
    S.zones = {}
    step(w4)
  end
  zn = zones_of("circle")[1]
  assert(zn and math.abs(zn.x) <= 1.5 * UPM and math.abs(zn.r - 1.5 * UPM) < 1 and math.abs(zn.at - 1000 / 2100) < 0.03,
    "consecrating grenade: followed into you, not drawn blowing on you as it gets there")
end, function(spell)
  -- the grenade's model and its blast aren't the grenade
  local priest = actor(722, 3000, 0, 0, "ability_priest_flashbang", {})
  local model = mkproj(723, 3200, 0, 100, "particles/abilities/priest/priest_flashbang_proj_model.vpcf")
  local blast = mkproj(724, 3200, 0, 100, "particles/abilities/priest/priest_flashbang_explosion.vpcf")
  run(world(spell, priest, { model, blast }), 0.4)
  assert(count_groups(spell) == 0, "consecrating grenade: its model or blast taken for it")
end)

-- Gutshot: a 10 m, 60 deg fan from each of his wind-up clips, timed 0.34 s on
entry("venator_gutshot", function(spell)
  for i, clip in ipairs({ "ability_knockback_start", "ability_knockback_run_start", "ability_knockback_crouch_start",
                          "ability_knockback_crossbow_start", "ability_knockback_crossbow_crouch_start" }) do
    local priest = actor(724 + i, 7800, 0, 0, "ability_priest_knockback", { AbilityCastRange = 10, TargetingConeAngle = 60 })
    local w = world(spell, priest)
    step(w)
    X.track_animation(priest, { name = clip, duration = 0.5 })
    local t0 = S.now
    S.zones = {}
    step(w)
    local z = zones_of("cone")[1]
    assert(z and math.abs(z.at - (t0 + 0.34)) < 1e-6 and math.abs(z.r - 10 * UPM) < 1
      and math.abs(z.half - math.rad(30)) < 1e-6, "gutshot: no 10 m, 60 deg fan timed 0.34 s after " .. clip)
  end
end, function(spell)
  -- the blast's own clip and his grenade throw start nothing
  local priest = actor(730, 7800, 0, 0, "ability_priest_knockback", {})
  local w = world(spell, priest)
  step(w)
  X.track_animation(priest, { name = "ability_knockback", duration = 0.5 })
  X.track_animation(priest, { name = "ability_flashbang", duration = 0.5 })
  run(w, 0.4)
  assert(count_groups(spell) == 0, "gutshot: drawn without its wind-up clip")
end)
end

-- run them ------------------------------------------------------------------------------------

local covered = 0
for _, f in ipairs(FIX) do
  local spell = by_id[f.id]
  S.zones = {}
  local okp, errp = pcall(f.positive, spell)
  assert(okp, f.id .. " positive: " .. tostring(errp))
  assert(#S.zones > 0, f.id .. ": drawn, but no danger area for the dodge") -- what draws is what it dodges
  local okn, errn = pcall(f.negative, spell)
  assert(okn, f.id .. " negative: " .. tostring(errn))
  covered = covered + 1
end
assert(covered == #SPELLS, ("covered %d of %d entries"):format(covered, #SPELLS))
print(("OK: %d entries detect and draw through their motion, and reject their own negative case"):format(covered))

-- a lob followed in flight lands when detect says (`lands_at`), each frame between two of its
-- velocity samples: counted from now along the kept path, it read up to 0.05 s late
do
  local foe = actor(470, 2000, 0, 0, nil, {})
  local path = {}
  for i = 0, 25 do path[#path + 1] = Vector(1000 - i * 40, 0, 0) end
  local rec = { spell = { id = "lob", name = "lob", motion = "arc", radius = 5 }, owner = foe, first = 10,
                path = path, land = path[#path], lands_at = 10.5 }
  for _, now in ipairs({ 10, 10.016, 10.031, 10.047 }) do
    S.now, S.zones = now, {}
    D.draw_entity(rec, viewer)
    assert(S.zones[1] and math.abs(S.zones[1].at - 10.5) < 1e-6, "lob: its landing time drifts between velocity samples")
  end
  print("OK: a followed lob lands when detect says, between its velocity samples")
end

-- Landing Marker and Trajectory only hide the drawing: Evade still gets every area, and with them and
-- the debug visuals off nothing at all is drawn. The positive cases' own asserts expect the drawing,
-- so they may fail here; only the areas and the drawing are checked
local real_line, real_tri, drew = Render.Line, Render.FilledTriangle, false
Render.Line = function(...) drew = true; return real_line(...) end
Render.FilledTriangle = function(...) drew = true; return real_tri(...) end
local quiet = { "sp_land", "sp_arc", "sp_boxes", "sp_points", "sp_labels" }
for _, k in ipairs(quiet) do switch_off[k] = true end
for _, f in ipairs(FIX) do
  S.zones, drew = {}, false
  pcall(f.positive, by_id[f.id])
  assert(#S.zones > 0, f.id .. ": Landing Marker and Trajectory off, and Evade gets no danger area")
  assert(not drew, f.id .. ": drawn with Landing Marker, Trajectory and the debug visuals off")
end
for _, k in ipairs(quiet) do switch_off[k] = nil end
Render.Line, Render.FilledTriangle = real_line, real_tri
print("OK: with the drawing switches off, nothing is drawn and every entry still gives Evade its danger area")

-- Visible Only: no spell from a caster you can't see, the game hiding him (dormant) or a wall between
-- your eyes and him. Once he has been in sight during it, it stays; off, everything is drawn
do
  local cs = by_id["talon_charged_shot"]
  local real_line = trace.line
  local function wall(on)
    trace.line = on and function() return { fraction = 0.5, hit_entity = function() return nil end } end or real_line
  end
  local n = 0
  local function shot()
    n = n + 1
    local talon = actor(500 + n, 9600, 0, 0, "ability_charged_shot", {})
    local w = world(cs, talon)
    w.t = n -- a new moment, so no earlier look at him is reused
    S.now = n
    X.track_bullet({ weapon_name = "ability_charged_shot", shooter = talon, start_pos = Vector(9600, 0, 100), direction = Vector(1, 0, 0) })
    for _, r in pairs(S.list) do if r.spell == cs and r.shot then return r, talon end end
  end
  local function zones(g)
    S.zones = {}
    D.draw_entity(g, viewer)
    return #S.zones
  end
  switch_off.sp_fog = nil
  local g = shot()
  assert(zones(g) > 0, "visible only: a caster in plain sight not drawn")
  local talon
  g, talon = shot()
  talon.is_dormant = function() return true end
  assert(zones(g) == 0, "visible only: drawn from a caster the game hides (dormant)")
  g = shot()
  wall(true)
  assert(zones(g) == 0, "visible only: drawn from a caster behind a wall")
  wall(false)
  g = shot()
  assert(zones(g) > 0, "visible only: the shot under test not drawn")
  wall(true)
  S.now = S.now + 0.5
  assert(zones(g) > 0, "visible only: a shot dropped once its caster stepped out of sight")
  -- the game's own answer (is_visible) when it gives one, over the stand-ins
  g, talon = shot()
  talon.is_visible = function() return false end
  wall(false)
  assert(zones(g) == 0, "visible only: drawn from a caster the game says isn't visible, wall or not")
  g, talon = shot()
  talon.is_visible = function() return true end
  wall(true)
  assert(zones(g) == 0, "visible only: drawn from a caster the game calls visible with a wall between you")
  g, talon = shot()
  talon.is_visible = function() return true end
  wall(false)
  assert(zones(g) > 0, "visible only: a caster visible and in line of sight not drawn")
  switch_off.sp_fog = true
  g = shot()
  assert(zones(g) > 0, "visible only: off, a caster behind a wall not drawn")
  wall(false)
end
print("OK: Visible Only: no spell from a caster you can't see; once seen it stays; off, all are drawn")

-- Dodge Arc: no spell from a caster past this angle of where your camera faces; once cast in view
-- it stays as you turn; 360 answers all around
do
  local cs = by_id["talon_charged_shot"]
  local real_utils = utils
  local function look(yaw) utils = { get_camera_angles = function() return { pitch = 0, yaw = yaw } end } end
  local n = 0
  local function shot(x)
    n = n + 1
    local talon = actor(600 + n, x, -600, 0, "ability_charged_shot", {})
    local w = world(cs, talon)
    w.t, S.now = n, n
    X.track_bullet({ weapon_name = "ability_charged_shot", shooter = talon, start_pos = Vector(x, -600, 100), direction = Vector(-1, 0, 0) })
    for _, r in pairs(S.list) do if r.spell == cs and r.shot then return r end end
  end
  local function zones(g)
    S.zones = {}
    D.draw_entity(g, viewer)
    return #S.zones
  end
  nums.sp_fov = 180
  look(0) -- facing +x; you stand at (0, -600)
  assert(zones(shot(2000)) > 0, "dodge arc: a caster in front not answered at 180")
  assert(zones(shot(-2000)) == 0, "dodge arc: a caster behind answered at 180")
  local g = shot(2000)
  assert(zones(g) > 0, "dodge arc: the shot under test not answered")
  look(180) -- turned round: he is behind you now, his shot cast in view
  assert(zones(g) > 0, "dodge arc: a shot cast in view dropped as you turned")
  -- and so does a spell the scan keeps finding: its group is built anew each scan, a bullet's is not
  local celeste = actor(650, 2000, -600, 0, "ability_unicorn_luminousstrike", { ExplosionRadius = 8 })
  local w = world(by_id["celeste_radiant_daggers"], celeste)
  look(0)
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target.vpcf", entity = celeste, index = 61 })
  X.update_particle({ index = 61, control_point = 0, position = Vector(300, -600, 0) })
  S.zones = {}
  step(w)
  assert(#S.zones > 0, "dodge arc: the scanned spell under test not answered")
  look(180)
  for _ = 1, 30 do S.zones = {}; step(w) end -- two scans on
  assert(#S.zones > 0, "dodge arc: a scanned spell cast in view dropped as you turned")
  nums.sp_fov = 360
  assert(zones(shot(2000)) > 0, "dodge arc: at 360, a caster behind not answered")
  utils = real_utils
end
print("OK: Dodge Arc: casters past its angle are ignored; a spell cast in view stays; 360 is all around")

-- Unit Collision: Grapple Arm stops on the first hero of either team, your trooper or a neutral creep
-- in its way; its lane ends there. One beside its lane, one it has passed, or one of Bebop's own
-- troopers doesn't stop it; off, it runs all the way
do
  local hook = by_id["bebop_hook"]
  local function zones_of(kind)
    local out = {}
    for _, z in ipairs(S.zones) do if z.kind == kind then out[#out + 1] = z end end
    return out
  end
  local real_same = HERO_LIB.is_same_team
  local yours = {}
  HERO_LIB.is_same_team = function(_, e) return yours[e.get_handle()] == true end
  local n = 0
  local function unit(x, y, class, mine)
    n = n + 1
    local u = mkpawn(700 + n, { x, y, 0 }, nil, { mods = {}, particles = {} })
    u.get_class_name = function() return class end
    yours[700 + n] = mine
    return u
  end
  local function lane_end(units, fired_ago, later)
    local bebop = actor(690, 0, 0, 0, "citadel_ability_hook", { AbilityCastRange = 30 })
    local w = world(hook, bebop, units)
    w.t, S.now, S.rt = 10 + n, 10 + n, 10 + n
    X.track_bullet({ weapon_name = "citadel_ability_hook", shooter = bebop, start_pos = Vector(0, 0, 40), direction = Vector(1, 0, 0) })
    local g
    for _, r in pairs(S.list) do if r.spell == hook and r.shot then g = r end end
    S.rt = S.rt + (fired_ago or 0)
    S.zones = {}
    D.draw_entity(g, viewer)
    if later then -- a frame after its flight time has carried it this much further
      S.rt, S.zones = S.rt + later, {}
      D.draw_entity(g, viewer)
    end
    local l = zones_of("lane")[1]
    return l and l.bx / UPM
  end
  switch_off.sp_collide = nil
  assert(math.abs(lane_end({}) - 30) < 0.5, "unit collision: the hook's lane not 30 m with nothing in its way")
  assert(math.abs(lane_end({ unit(10 * UPM, 0, "C_NPC_Trooper", true) }) - 10) < 0.5,
    "unit collision: the hook not stopped by your trooper 10 m along")
  assert(math.abs(lane_end({ unit(10 * UPM, 3 * UPM, "C_NPC_Trooper", true) }) - 30) < 0.5,
    "unit collision: stopped by a trooper 3 m beside its lane")
  assert(math.abs(lane_end({ unit(10 * UPM, 0, "C_NPC_Trooper", false) }) - 30) < 0.5,
    "unit collision: stopped by one of Bebop's own troopers")
  assert(math.abs(lane_end({ unit(12 * UPM, 0, "C_CitadelPlayerPawn", false) }) - 12) < 0.5,
    "unit collision: the hook not stopped by a hero of Bebop's in its way")
  assert(math.abs(lane_end({ unit(3 * UPM, 0, "C_NPC_Trooper", true) }, 0.1) - 30) < 0.5,
    "unit collision: stopped by a trooper the hook has already passed")
  -- 0.2 s on it would be 14 m along: it got to the trooper at 10 m and stopped there, the lane stays cut
  assert(math.abs(lane_end({ unit(10 * UPM, 0, "C_NPC_Trooper", true) }, 0, 0.2) - 10) < 0.5,
    "unit collision: the lane came back once the hook's flight time took it past the unit it hit")
  -- it goes through Bebop's own heroes within 7 m of him, and stops on one past that; yours it stops on
  assert(math.abs(lane_end({ unit(6 * UPM, 0, "C_CitadelPlayerPawn", false) }) - 30) < 0.5,
    "unit collision: stopped by one of Bebop's heroes 6 m in front of him")
  assert(math.abs(lane_end({ unit(8 * UPM, 0, "C_CitadelPlayerPawn", false) }) - 8) < 0.5,
    "unit collision: not stopped by one of Bebop's heroes 8 m in front of him")
  assert(math.abs(lane_end({ unit(6 * UPM, 0, "C_CitadelPlayerPawn", true) }) - 6) < 0.5,
    "unit collision: not stopped by your hero 6 m in front of him")
  -- at its height only: a trooper far under or over its lane doesn't stop it
  for _, dz in ipairs({ -400, 400 }) do
    local u = unit(10 * UPM, 0, "C_NPC_Trooper", true)
    u.get_origin = function() return Vector(10 * UPM, 0, dz) end
    assert(math.abs(lane_end({ u }) - 30) < 0.5, "unit collision: stopped by a trooper 10 m under or over its lane")
  end
  -- "ally": a shot that only hits its caster's enemies flies through his own heroes and stops on yours
  local stops = hook.blocked_by
  hook.blocked_by = { "ally" }
  assert(math.abs(lane_end({ unit(12 * UPM, 0, "C_CitadelPlayerPawn", false) }) - 30) < 0.5,
    "unit collision: an enemy-only shot stopped by one of its caster's own heroes")
  assert(math.abs(lane_end({ unit(12 * UPM, 0, "C_CitadelPlayerPawn", true) }) - 12) < 0.5,
    "unit collision: an enemy-only shot not stopped by your hero")
  hook.blocked_by = stops
  -- the lane's wall trace sees walls only: a hero it meets 3 m out (the game's trace would stop
  -- on him) is Unit Collision's to judge, and off, the lane runs on past him
  local real_line = trace.line
  trace.line = function(a, b, w, x, as, os, g, keep)
    if keep and keep(unit(3 * UPM, 0, "C_CitadelPlayerPawn", true)) then return { fraction = 0.1 } end
    return { fraction = 1 }
  end
  switch_off.sp_collide = true
  assert(math.abs(lane_end({}) - 30) < 0.5, "unit collision: the lane's wall trace stopped on a hero")
  switch_off.sp_collide = nil
  trace.line = real_line
  switch_off.sp_collide = true
  assert(math.abs(lane_end({ unit(10 * UPM, 0, "C_NPC_Trooper", true) }) - 30) < 0.5,
    "unit collision: off, the hook's lane cut short")
  HERO_LIB.is_same_team = real_same
end
print("OK: Unit Collision: a hook's lane ends at the first unit it stops on; not beside, passed or Bebop's own")


-- ---- dodge: the nearest walkable spot outside the drawn areas, and move input that heads there ----
local E = require("evade.handlers")
local MARGIN, CELL = 40, 40

-- a flat floor at z = 0, solid at x >= 120 (a wall far taller than a step): a down trace that starts
-- in the wall is stuck at once, a flat one that reaches it stops at its face
local WALL = 120
trace = { line = function(a, b)
  if a.z ~= b.z then
    if a.x >= WALL then return { fraction = 0 } end
    return { fraction = math.max(0, math.min(1, a.z / (a.z - b.z))) }
  end
  if b.x < WALL then return { fraction = 1 } end
  return { fraction = a.x >= WALL and 0 or (WALL - a.x) / (b.x - a.x) }
end }

local hero_pos = { 0, 0, 0 }
S.me = mkpawn(950, hero_pos, nil, { mods = {}, particles = {} })

local function dodge(zones)
  S.zones, S.dodge, S.now = zones, nil, 1000
  E.update()
  local p = S.dodge
  assert(p and p.goal, "dodge: no safe spot found")
  for i = 2, #p.path do
    local a, b = p.path[i - 1], p.path[i]
    assert(math.abs(a.i - b.i) <= 1 and math.abs(a.j - b.j) <= 1, "dodge: path skips a cell")
    assert(b.x < WALL, "dodge: path goes through the wall")
  end
  assert(p.path[1].x == hero_pos[1] and p.path[1].y == hero_pos[2], "dodge: path doesn't start on the hero")
  return p.goal, p
end

-- in a 5 m landing marker centred 2.5 m to your -x: the nearest way out is +x, but the wall is there
local traces, line = 0, trace.line
trace.line = function(...) traces = traces + 1 return line(...) end
local g, p = dodge({ { kind = "circle", x = -100, y = 0, z = 0, r = 200 } })
trace.line = line
assert(math.sqrt((g.x + 100) ^ 2 + g.y ^ 2) >= 200 + MARGIN, "dodge: safe spot inside the marker")
-- without the wall it is (160, 0); with it, the nearest spot this side of it, slid along the face
assert(g.x < WALL and math.abs(g.y) >= 150, "dodge: safe spot not beside the wall")
print(("dodge circle: safe spot (%.0f, %.0f) around the wall, %d steps, %d cells, %d traces"):format(
  g.x, g.y, #p.path - 1, #p.cells, traces))

-- no way out within reach: the search runs on the REPLAN timer, not every frame
S.zones, S.dodge, S.now = { { kind = "circle", x = 0, y = 0, z = 0, r = 2000 } }, nil, 2000 -- also runs its debug log
E.update()
local first = S.dodge
assert(first and not first.goal, "dodge: a safe spot inside a 50 m area")
S.now = 2000.05
E.update()
assert(S.dodge == first, "dodge: searched again before REPLAN with no safe spot")

-- in a lane along +x: sideways out of it, not along it
g = dodge({ { kind = "lane", x = -600, y = 0, z = 40, bx = 600, by = 0, bz = 40, r = 30 } })
assert(math.abs(g.y) >= 30 + MARGIN and math.abs(g.y) <= 30 + MARGIN + CELL and math.abs(g.x) <= CELL,
  "dodge lane: not straight out the side")

-- in a 60 degree fan aimed +x from 2.5 m behind: sideways out of the fan, not back to its apex
hero_pos[1] = 0
g = dodge({ { kind = "cone", x = -100, y = 0, z = 0, r = 400, yaw = 0, half = math.rad(30) } })
local off = math.abs(math.atan(g.y, g.x + 100))
assert(off > math.rad(30) and g.x > -100, "dodge cone: safe spot inside the fan or behind its apex")

-- a floor more than HEIGHT above isn't yours: no dodge at all
S.zones, S.dodge = { { kind = "circle", x = 0, y = 0, z = 400, r = 200 } }, nil
E.update()
assert(S.dodge == nil, "dodge: an area on another floor counted")

-- move input: looking +y (yaw 90), a path point at -x is straight to your left
dodge({ { kind = "circle", x = 0, y = 0, z = 0, r = 200 } })
S.dodge.path[2] = { x = -40, y = 0, z = 0 }
S.dodge.k = 2
-- your own hero only moves while a movement key is down (the analog values alone moved only a
-- mimicking bot): the cmd presses the keys every tick and releases the rest. You hold W
local function mkcmd(down)
  local cmd = { viewangles = { yaw = 90 }, forwardmove = 1, leftmove = 0, down = down, calls = {} }
  function cmd:get_buttons_down_mask() return self.down end
  function cmd:press(m) self.down = self.down | m; self.calls[#self.calls + 1] = "press" .. m end
  function cmd:release(m) self.down = self.down & ~m; self.calls[#self.calls + 1] = "release" .. m end
  function cmd:tap(m) self.taps = (self.taps or 0) + 1; self.tapped = m end
  return cmd
end
local function names(mask)
  local out = ""
  for _, k in ipairs({ { 8, "W" }, { 512, "A" }, { 16, "S" }, { 1024, "D" } }) do
    if mask & k[1] ~= 0 then out = out .. k[2] end
  end
  return out
end
local function steer(x, y)
  S.dodge.path[2], S.dodge.k = { x = x, y = y, z = 0 }, 2
  local cmd = mkcmd(8)
  E.steer(cmd)
  return names(cmd.down), cmd.forwardmove, cmd.leftmove, cmd
end
local keys, fm, lm, c = steer(-40, 0)
assert(keys == "A" and fm == 0 and lm == 1, ("dodge steer: %s %s/%s, wanted A 0/1"):format(keys, fm, lm))
assert(c.calls[1] == "release8" and c.calls[2] == "press512" and #c.calls == 2, "dodge steer: not release W, press A")
keys, fm, lm, c = steer(-40, 40) -- 45 degrees: forward and left together, your W kept
assert(keys == "WA" and fm == 1 and lm == 1, ("dodge steer: %s %s/%s, wanted WA 1/1"):format(keys, fm, lm))
assert(c.calls[1] == "press520" and #c.calls == 1, "dodge steer: " .. table.concat(c.calls, " ") .. ", wanted press WA")
keys = steer(-14, 40)          -- 19 degrees off forward: snaps to straight on
assert(keys == "W", "dodge steer: " .. keys .. ", wanted W")
keys = steer(0, -40)           -- behind you: your W is let go
assert(keys == "S", "dodge steer: " .. keys .. ", wanted S")

-- and the debug drawing runs over a real search
hero_pos[1], hero_pos[2] = 0, 0
dodge({ { kind = "circle", x = 0, y = 0, z = 0, r = 200 } })
clear_rec()
D.draw_dodge(S.dodge)
assert(#REC.lines > 0, "dodge visuals: nothing drawn")
print("OK: dodge finds the nearest walkable safe spot for circles, lanes and fans, and steers to it")

-- ---- Spell Simulator: registry spells cast at you, drawn like real ones, dodged by the dodge ----
-- (its own function: the main chunk is at Lua's 200-locals limit)
;(function()
local SIM = require("sim.handlers")
math.randomseed(7)
ui.sp_sim.on = true
hero_pos[1], hero_pos[2] = -3000, 0 -- well clear of the wall at x >= 120
local MOVE = 300 / 60               -- units a frame: a hero's run speed at 60 fps
local DASH, DASH_FRAMES = 5 * UPM / 0.25 / 60, 15 -- units a frame, and the frames, of a 5 m, 0.25 s dash
local dash_frames = 0

-- one 60 fps frame in the game's order: the sim and the dodge plan, the drawing refills the zones,
-- the dodge steers, and with `run` the hero walks where the keys and analog values send him
local function sim_frame(run)
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  S.zones = {}
  clear_rec()
  for _, r in ipairs(S.sims) do D.draw_sim(r) end
  if not run then return end
  local cmd = mkcmd(0)
  E.steer(cmd)
  if cmd.tapped == 17592186044416 then dash_frames = DASH_FRAMES end -- a dash, at dash speed
  if cmd.down == 0 then return end
  -- looking +y (yaw 90): forward is +y, left is -x
  local mx, my = -cmd.leftmove, cmd.forwardmove
  local len, step = math.sqrt(mx * mx + my * my), dash_frames > 0 and DASH or MOVE
  dash_frames = dash_frames - 1
  hero_pos[1], hero_pos[2] = hero_pos[1] + mx / len * step, hero_pos[2] + my / len * step
end

-- runs `spell` cast at you to the end; whether it ever showed as a danger zone, and the verdict
local function sim_run(spell, run, after)
  local o = S.me:get_origin()
  S.sims, S.dodge = { SIM.cast(o, spell) }, nil
  local before, hits, zoned = SIM.score.dodged + SIM.score.hit, SIM.score.hit, false
  for i = 1, 900 do -- 15 s: a missed Rallying Charge runs its 600 m at 2000 u/s, 12.5 s with the charge
    sim_frame(run)
    zoned = zoned or #S.zones > 0
    if after then after(i) end
    if #S.sims == 0 then break end
  end
  assert(#S.sims == 0, "sim: " .. spell.id .. " never went off")
  assert(SIM.score.dodged + SIM.score.hit == before + 1, "sim: " .. spell.id .. " not scored once")
  return zoned, SIM.score.hit > hits
end

-- every registry spell, standing still: cast, drawn as a danger zone by the real drawing code,
-- gone off and scored
S.now, S.rt = 0, 0
for _, spell in ipairs(SPELLS) do
  local zoned = sim_run(spell)
  assert(zoned, "sim: " .. spell.id .. " cast but never drawn as a danger zone")
end
print(("OK: sim cast all %d spells, each drawn as a danger zone and scored (%d hit standing still)"):format(
  #SPELLS, SIM.score.hit))

-- simulated spells draw even with Landing Marker and Trajectory off: more than the caster pin's
-- 21 lines (its stalk and 20-segment ring)
switch_off.sp_land, switch_off.sp_arc = true, true
for _, spell in ipairs(SPELLS) do
  local drawn = false
  sim_run(spell, false, function() drawn = drawn or #REC.tris > 0 or #REC.lines > 21 end)
  assert(drawn, "sim: " .. spell.id .. " not drawn with Landing Marker and Trajectory off")
end
switch_off.sp_land, switch_off.sp_arc = nil, nil
print("OK: sim spells draw with Landing Marker and Trajectory off")

-- Blood Bomb (7 m) on you standing still is a hit; stepped 20 m away mid-flight it is dodged
local bomb = by_id["ghost_blood_bomb"]
local _, hit = sim_run(bomb)
assert(hit, "sim: a 7 m Blood Bomb on you standing still missed")
_, hit = sim_run(bomb, false, function(i) if i == 20 then hero_pos[2] = hero_pos[2] + 20 * UPM end end)
assert(not hit, "sim: Blood Bomb hit you 20 m away")

-- and the dodge takes over: Bashdown's 4 m slam 0.5 s out and its 8 m wave, at its edge 0.5 s after,
-- escaped on the dodge's own keys. Each by its own time: held to the slam's, no dash is out of the
-- wave's 8 m, and the fixture's 5 m dash ends inside it, so a hero's real one (10 m in 0.68 s)
EStatsType = { EGroundDashDistanceInMeters = 91, EGroundDashDuration = 92 }
S.me.get_scaling_stat = function(_, id) return id == 91 and 10 or id == 92 and 0.68 or nil end
DASH, DASH_FRAMES = 10 * UPM / 0.68 / 60, 41
local start = { hero_pos[1], hero_pos[2] }
-- its own seed: where the slam is aimed is random, and every spell added to the registry moved
-- the sequence on. One landing dead on you has no dash out of the wave (Fire Scarabs' turn found it)
math.randomseed(7)
_, hit = sim_run(by_id["billy_bashdown"], true)
EStatsType, S.me.get_scaling_stat = nil, nil
DASH, DASH_FRAMES = 5 * UPM / 0.25 / 60, 15
local moved = math.sqrt((hero_pos[1] - start[1]) ^ 2 + (hero_pos[2] - start[2]) ^ 2)
assert(not hit and moved > 8 * UPM - 1.5 * UPM, ("sim: the dodge didn't escape Bashdown (moved %.1f m)"):format(moved / UPM))
print(("OK: sim scores hits and dodges; the dodge dashed %.1f m out of Bashdown's slam and wave on its own"):format(moved / UPM))

-- a 3 m blast on a 0.5 s fuse: walking out takes ~0.7 s, so the dodge dashes, once, and makes it
local fuse = { id = "test_fuse", name = "Test Fuse", motion = "arc", radius = 3, duration = 0.5, gravity_scale = 0 }
start = { hero_pos[1], hero_pos[2] }
_, hit = sim_run(fuse, true)
moved = math.sqrt((hero_pos[1] - start[1]) ^ 2 + (hero_pos[2] - start[2]) ^ 2)
assert(not hit and moved > 3 * UPM - 1.5 * UPM, ("sim: the dodge didn't dash out of a 0.5 s fuse (moved %.1f m)"):format(moved / UPM))
print(("OK: sim: a 0.5 s fuse is dashed out of, %.1f m"):format(moved / UPM))

-- a cast comes out already in its first frame: Malice's wind-up delay is there to draw at once
local r = SIM.cast(S.me:get_origin(), by_id["ghost_malice"])
assert(r.mod and r.pos and r.fires_at and math.abs(r.fires_at - S.now - 0.12) < 1e-6, "sim: a cast's first frame drawn without its wind-up")
-- the Interval setting: one spell cast and scored, the next only Interval after it is over
nums.sp_sim_gap = 2
S.sims = {}
S.rt = S.rt + 100 -- past any wait left from before
local scored = SIM.score.dodged + SIM.score.hit + SIM.score.countered
SIM.update()
assert(#S.sims == 1, "sim: cast " .. #S.sims .. " spells, wanted one")
local over
for i = 1, 600 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  if #S.sims == 0 then over = S.rt break end
end
assert(over and SIM.score.dodged + SIM.score.hit + SIM.score.countered == scored + 1, "sim: the spell not scored")
while S.rt < over + 1.9 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  assert(#S.sims == 0, "sim: next spell cast before its 2 s interval")
end
local cast -- seen in any of these frames: a quick one (Soul Exchange, 0.1 s) is over again by the last
for _ = 1, 12 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  cast = cast or #S.sims == 1
end
assert(cast, "sim: next spell not cast after its interval")
S.sims, nums.sp_sim_gap = {}, 1.5
print("OK: sim: the next spell is cast an Interval after the last is over")

-- Shining Wonder winds up 0.75 s before the orb flies: in that time the dodge walks out of its lane
for _ = 1, 3 do
  _, hit = sim_run(by_id["celeste_shining_wonder"], true)
  assert(not hit, "sim: Shining Wonder hit through its 0.75 s wind-up")
end
print("OK: sim: Shining Wonder's wind-up is walked out of before the orb flies")

-- Grasping Hands laid across you: walked off before its hands pop, 1.1 s on
for _ = 1, 3 do
  _, hit = sim_run(by_id["graves_grasping_hands"], true)
  assert(not hit, "sim: Grasping Hands not walked off before its hands popped")
end
print("OK: sim: a wall of Grasping Hands laid on you is walked off before its hands pop")

-- an Uppercut cast from between you and the camera, its caster off screen: the fan is still filled,
-- in rings out from him, not only its rim (fan() fills from the centre, which didn't project)
local cut = SIM.cast(S.me:get_origin(), by_id["bebop_exploding_uppercut"])
local w2s = Render.WorldToScreen
-- off screen behind the camera, as the game gives it: nowhere near the screen (probed 2026-11-11)
local function behind() return Vec2(-3e7, -3e7), false end
Render.WorldToScreen = function(v)
  if (v.x - cut.from.x) ^ 2 + (v.y - cut.from.y) ^ 2 <= 60 ^ 2 then return behind() end
  return w2s(v)
end
S.zones = {}
clear_rec()
D.draw_sim(cut)
Render.WorldToScreen = w2s
assert(#REC.tris > 100, "sim: a cone with its caster off screen not filled (" .. #REC.tris .. " triangles)")
print(("OK: a cone whose caster is off screen is still filled (%d triangles)"):format(#REC.tris))
-- and the other way round: a Sand Blast whose caster is on screen and whose far edge, out past
-- you, is not. It was only outlined: fan() fills between edge points, and it had none
local sand = SIM.cast(S.me:get_origin(), by_id["krill_sand_blast"])
local function far(v) return (v.x - sand.from.x) ^ 2 + (v.y - sand.from.y) ^ 2 >= (10 * UPM) ^ 2 end
Render.WorldToScreen = function(v)
  if far(v) then return behind() end
  return w2s(v)
end
S.zones = {}
clear_rec()
D.draw_sim(sand)
assert(#REC.tris > 100, "sim: a cone with its far edge off screen not filled (" .. #REC.tris .. " triangles)")
print(("OK: a cone whose far edge is off screen is still filled (%d triangles)"):format(#REC.tris))
-- off screen but in front of the camera, a point has a place just past the screen's edge: the pieces
-- that reach it are drawn, for the renderer to clip, where they were dropped and the fan cut short
local cut_short = #REC.tris
Render.WorldToScreen = function(v)
  local s = w2s(v)
  if far(v) then return Vec2(s.x % 4000, s.y % 4000), false end -- within OFF_SCREEN of the screen
  return s, true
end
S.zones = {}
clear_rec()
D.draw_sim(sand)
Render.WorldToScreen = w2s
assert(#REC.tris > cut_short, ("a fan running past the screen's edge still cut short there (%d triangles, %d cut)"):format(#REC.tris, cut_short))
print(("OK: a fan running past the screen's edge is drawn up to it (%d triangles, %d when cut short)"):format(#REC.tris, cut_short))
ui.sp_sim.on = false
end)()

-- ---- walk, dash or nothing, by when the area hits you (walking 7 m/s, a 5 m dash in 0.25 s) ----
;(function()
hero_pos[1], hero_pos[2] = -3000, 0
local stamina = 2
HERO_LIB.get_stamina = function() return stamina end
HERO_LIB.is_on_ground = function() return true end
local function plan(zones)
  S.zones, S.dodge, S.now, S.parry = zones, nil, 5000, nil -- a fresh decision: no parry left up from the last
  E.update()
  return S.dodge
end
local function blast(r, t) return { { kind = "circle", x = -3000, y = 0, z = 0, r = r, at = 5000 + t } } end
local function off(p) return math.sqrt((p.x + 3000) ^ 2 + p.y ^ 2) end

local p = plan(blast(200, 2)) -- 5 m, 2 s out: ~0.9 s of walking does it
assert(p.mode == "walk", "decide: walk, got " .. tostring(p.mode))
-- a walk that only just beats the hit (under 0.12 s to spare) gives way to a dash; with room, walked
local tight = plan(blast(40, 2))
assert(tight.mode == "walk", "walk slack: a short walk with 2 s to spare not walked, got " .. tostring(tight.mode))
p = plan(blast(40, tight.walk + 0.05))
assert(p.mode == "dash", "walk slack: a walk 0.05 s ahead of the hit not dashed, got " .. tostring(p.mode))
p = plan(blast(40, tight.walk + 0.3))
assert(p.mode == "walk", "walk slack: a walk 0.3 s ahead of the hit not walked, got " .. tostring(p.mode))
-- a walk already under way that still makes it is walked on, not dashed, as its slack shrinks
S.zones, S.now = blast(40, 1 + tight.walk + 0.05), 5001 -- 1 s on, the hit tight.walk + 0.05 away
S.dodge.at = S.now - 10                                              -- past Path Refresh: searched again
E.update()
assert(S.dodge.mode == "walk", "walk slack: a walk under way dashed as its slack shrank, got " .. tostring(S.dodge.mode))
-- held where you stand: rooted, nothing is walked or dashed; slowed, the walk takes longer (2026-11-18)
local mods_was, sum_was, mv_was = S.me.get_modifiers, S.me.get_sum_modifier_value, EModifierValue
local walk_full = plan(blast(200, 2)).walk
S.me.get_modifiers = function() return { { get_name = function() return "ability_bookworm_aoemagic/areamodifier/root" end } } end
p = plan(blast(200, 2))
assert(p.mode ~= "walk" and p.mode ~= "dash", "rooted: walked or dashed, got " .. tostring(p.mode))
S.me.get_modifiers = mods_was
EModifierValue = { MODIFIER_VALUE_MOVEMENT_SPEED_SLOW_PERCENT = 74 }
S.me.get_sum_modifier_value = function() return 50 end
p = plan(blast(200, 2))
assert(p.walk and p.walk > walk_full + 0.3, ("slowed 50%%: walk %s s, unslowed %s s"):format(tostring(p.walk), tostring(walk_full)))
S.me.get_sum_modifier_value, EModifierValue = sum_was, mv_was
print("OK: rooted, nothing walked or dashed; slowed, walks counted at the slowed speed")
-- Dodge Only Dangerous held: that blast, with no danger level, is left alone; one of level 4 is dodged
ui.sp_danger_only.down = true
assert(plan(blast(200, 2)) == nil, "Dodge Only Dangerous: dodged a spell with no danger level")
local dire = blast(200, 2)
dire[1].danger = 4
assert(plan(dire).mode == "walk", "Dodge Only Dangerous: a danger 4 spell not dodged")
-- a danger 3 spell counts as dangerous at 35% health or less
dire[1].danger = 3
HERO_LIB.get_health_percent = function() return 0.5 end
assert(plan(dire) == nil, "low health: a danger 3 spell counted as dangerous at half health")
HERO_LIB.get_health_percent = function() return 0.35 end
assert(plan(dire).mode == "walk", "low health: a danger 3 spell not counted as dangerous at 35% health")
dire[1].danger = 2
assert(plan(dire) == nil, "low health: a danger 2 spell counted as dangerous")
-- a spell's own level for low health (`low_danger`: Itani Lo Sahn's mark) counts then, and only then
dire[1].low_danger = 5
assert(plan(dire).mode == "walk", "low health: a spell's low_danger not counted at 35% health")
HERO_LIB.get_health_percent = function() return 0.5 end
assert(plan(dire) == nil, "low health: a spell's low_danger counted at half health")
HERO_LIB.get_health_percent = nil
ui.sp_danger_only.down = false
-- a Lightning Ball sitting on you (`around`): its lane's hit is not due now, its untimed ring is the
-- danger, so out of it rather than a parry that only holds its zap off 0.8 s
local r = 4.25 * UPM
local ball = { { kind = "lane", x = -3400, y = 0, z = 36, bx = 3000, by = 0, bz = 36, r = r, px = -3000, py = 0,
  speed = 1700, around = true }, { kind = "circle", x = -3000, y = 0, z = 36, r = r } }
p = plan(ball)
assert(p.mode == "walk" or p.mode == "dash", "a ball on you: not walked or dashed out of, got " .. tostring(p.mode))
ball[1].around = nil
p = plan(ball)
-- its hit can't be left, so it is given up (below) and the ring alone walked out of
assert(p.mode == "none" or p.gave and p.gave[1] == ball[1], "a ball on you: the plain lane's hit due now read as left in time")
p = plan(blast(118, 0.45))    -- 3 m, 0.45 s out: walking takes ~0.7 s, a dash 0.35 s
assert(p.mode == "dash" and off(p.dash) >= 118 + 40, "decide: dash clear of a 3 m blast, got " .. tostring(p.mode))
stamina = 0
p = plan(blast(118, 0.45))
assert(p.mode == "none" and p.why:find("no stamina", 1, true), "decide: dashed with no stamina")
stamina = 2
-- no way out of both: a wide danger 1 blast too big to leave in time is given up, and the danger 4
-- ring inside it walked out of
local trap = { { kind = "circle", x = -3000, y = 0, z = 0, r = 2000, at = 5000.3, danger = 1 },
  { kind = "circle", x = -3000, y = 0, z = 0, r = 200, at = 5002, danger = 4 } }
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[1],
  "give up: the danger 4 ring not walked out of, got " .. tostring(p.mode))
-- both drawn anew, the ring now over the spot walked to: searched again at once, not on the timer
S.zones, S.now = { { kind = "circle", x = -3000, y = 0, z = 0, r = 2000, at = 5000.3, danger = 1 },
  { kind = "circle", x = p.goal.x, y = p.goal.y, z = 0, r = 400, at = 5002, danger = 4 } }, 5000.05
E.update()
assert(S.dodge ~= p and S.dodge.gave, "give up: its spot turned unsafe and it wasn't planned again")
-- drawn anew and nothing moved: the plan stands until the timer
p = plan(trap)
S.zones, S.now = { { kind = "circle", x = -3000, y = 0, z = 0, r = 2000, at = 5000.3, danger = 1 },
  { kind = "circle", x = -3000, y = 0, z = 0, r = 200, at = 5002, danger = 4 } }, 5000.05
E.update()
assert(S.dodge == p, "give up: planned again a frame on with nothing moved")
-- that walk under way, read as too late by the next search (no dash to give), goes on
stamina, trap[2].at = 0, 5000 + p.walk + 0.05
p = plan(trap)
S.now = 5000.2
E.update()
assert(S.dodge == p and p.mode == "walk", "give up: a walk under way dropped for no escape")
stamina, trap[2].at = 2, 5002
-- the other way round: the wide one is the danger 4, the ring a danger 1. Nothing gets out of the
-- worst, so it is given up and the lesser ring walked out of
trap[1].danger, trap[2].danger = 4, 1
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[1],
  "give up: the lesser ring not left when nothing gets out of the worst, got " .. tostring(p.mode))
-- both at one level: the one you can leave is left, whichever hits first
trap[2].danger = 4
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[1], "give up: of two at one level, the ring not left")
trap[1].at = 5003
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[1],
  "give up: of two at one level, the ring not left when it hits first")
-- two rings at one level side by side, you where they overlap: out of both takes too long, out of
-- either ends in the other. The one that stuns is left
stamina = 0
trap = { { kind = "circle", x = -3150, y = 0, z = 0, r = 200, at = 5000.7, danger = 4, cc = true },
  { kind = "circle", x = -2850, y = 0, z = 0, r = 200, at = 5000.7, danger = 4 } }
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[2] and p.goal.x > -3000,
  "give up: of two at one level, the one that stuns not left, got " .. tostring(p.mode))
trap[1].cc, trap[2].cc = nil, true
p = plan(trap)
assert(p.mode == "walk" and #p.gave == 1 and p.gave[1] == trap[1] and p.goal.x < -3000,
  "give up: of two at one level, the one that stuns not left (the other side), got " .. tostring(p.mode))
stamina = 2
print("OK: no way out of every area: the worst you can leave is left, the rest given up")
-- Tuning: a 0.3 s Reaction Time makes the same dash too late; a 2 m Safety Margin walks further out
nums.sp_react = 0.3
p = plan(blast(118, 0.45))
assert(p.mode == "none" and p.why:find("gets out in", 1, true), "tuning: Reaction Time not added to the dash")
-- and no lower than 0.1 s, the slider's floor: a setting saved at 0 broke the dodge, and plans as 0.1
nums.sp_react = 0.1
local floor = plan(blast(118, 0.45)).dash.time
nums.sp_react = 0
assert(plan(blast(118, 0.45)).dash.time == floor, "tuning: a Reaction Time of 0 not held to its 0.1 s floor")
nums.sp_react, nums.sp_margin = nil, 2
p = plan(blast(118, 2))
assert(p.mode == "walk" and off(p.goal) >= 118 + 2 * UPM - 20, "tuning: Safety Margin not kept, got " .. off(p.goal))
nums.sp_margin = nil
-- Path Refresh: the walk is searched again after it (0.15 s by default), not before. At 0.5 s, the
-- plan made 0.2 s ago still stands
p = plan(blast(200, 2))
S.now = S.now + 0.2
E.update()
assert(S.dodge ~= p, "path refresh: the walk not searched again 0.2 s on at the default 0.15 s")
nums.sp_replan = 0.5
p = plan(blast(200, 2))
S.now = S.now + 0.2
E.update()
assert(S.dodge == p, "path refresh: the walk searched again 0.2 s on at 0.5 s")
nums.sp_replan = nil
-- Dodge Interval: once a dodge ends, a new one waits it out (0.1 s here); after it, one starts
nums.sp_dodge_gap = 0.1
p = plan(blast(200, 2))
assert(p and p.mode == "walk", "dodge interval: the first dodge not made")
S.zones = {}
E.update() -- clear of it: the dodge ends
assert(S.dodge == nil, "dodge interval: the dodge not ended once clear")
S.zones, S.now = blast(200, 2), S.now + 0.05
E.update()
assert(S.dodge == nil, "dodge interval: a new dodge 0.05 s after the last ended")
S.now = S.now + 0.06
E.update()
assert(S.dodge and S.dodge.mode == "walk", "dodge interval: no new dodge 0.11 s after the last ended")
-- the clock restarts on a new map: a dodge's end and a parry kept from the last one hold nothing off
S.zones = {}
E.update()
local last_map = S.now
S.parry = { from = last_map - 1, to = last_map + 0.6 }
S.zones, S.now = blast(200, 2), 10
E.update()
assert(S.dodge and S.dodge.mode == "walk" and S.parry == nil, "clock restart: the last map's times held the dodge off")
S.now, S.dodge = last_map + 1, nil
nums.sp_dodge_gap = 0
-- 1.4.8: a hit that has landed is no hit to answer, a plan that sent nothing starts no interval, the
-- guard only while you stand clear, a late dash never over a walk, a wall's pieces each their own
do
  local hx, hy = hero_pos[1], hero_pos[2]
  hero_pos[1], hero_pos[2] = -3000, 0
  local function circ(r, at) return { kind = "circle", x = -3000, y = 0, z = 0, r = r, at = at } end
  local function frame(zones) S.zones = zones E.update() return S.dodge end
  local function mode(q) return q and q.mode or "no plan" end
  nums.sp_dodge_gap = 0.25
  S.now, S.dodge, S.parry = 6000, nil, nil
  assert(mode(frame({ circ(118, 6000.2) })) == "none", "1.4.8: a 0.2 s blast got a plan")
  S.now = 6000.25
  frame({})
  S.now = 6000.30
  assert(mode(frame({ circ(200, 6002.3) })) == "walk", "dodge interval: started by a plan that sent nothing")
  S.now = 6000.4
  frame({}) -- the walk ends: the interval runs
  S.now = 6000.45
  assert(frame({ circ(200, 6002.3) }) == nil, "dodge interval: a new dodge 0.05 s after a walk ended")
  local c = mkcmd(8)
  E.steer(c)
  assert(c.down == 8, "guard: let go of W while you stand in an area already")
  nums.sp_dodge_gap = 0
  S.now = 6001
  frame({})
  -- a parry up, a walk that makes it and every dash late or ending in another area: the walk
  S.now, S.dodge = 6600, nil
  S.parry = { from = 6599.5, to = 6600.25 }
  assert(mode(frame({ { kind = "circle", x = -3400, y = 0, z = 0, r = 380 }, { kind = "circle", x = -2703, y = 0, z = 0, r = 200 } })) == "walk",
    "a late dash taken over a walk that makes it")
  S.parry, S.dodge = nil, nil
  -- Walls unticked: a wall of pieces 39 units apart, walked into yourself, is left be
  guard_off.Walls = true
  local function wall()
    local zs = {}
    for i = 0, 7 do
      zs[#zs + 1] = { kind = "lane", x = -3156 + i * 39, y = 200, z = 0, bx = -3117 + i * 39, by = 200, bz = 0, r = 30, wall = true }
    end
    return zs
  end
  S.now = 6700
  frame(wall())
  hero_pos[2] = 190
  for _ = 1, 4 do
    S.dodge = nil
    assert(frame(wall()) == nil, "a wall you walked into yourself was dodged: its pieces shared one memory")
  end
  hero_pos[2], guard_off.Walls = 0, nil
  frame({})
  -- escape spells and Counterspell against hits that have landed, still drawn
  local function ab(name) return { get_name = function() return name end,
    get_scaled_property = function(_, prop) return prop == "SpellParryDuration" and "0.8" or nil end } end
  local was_abs, was_ready, was_cast, casts = S.me.get_abilities, HERO_LIB.is_ability_ready, HERO_LIB.cast_ability, 0
  HERO_LIB.is_ability_ready = function() return true end
  HERO_LIB.cast_ability = function() casts = casts + 1 end
  switch_off.sp_debug = true
  local now = 6800
  local function plan_at(zones, abilities)
    now = now + 10
    S.me.get_abilities = function() return abilities end
    S.now, S.dodge, S.parry = now, nil, nil
    for _, z in ipairs(zones) do z.at = now + z.at end
    return frame(zones)
  end
  local function target(dt) return { kind = "target", x = -3000, y = 0, z = 0, r = 40, at = dt } end
  assert(mode(plan_at({ circ(276, -0.1) }, { ab("upgrade_warp_stone") })) ~= "spell", "Warp Stone planned for a blast that had landed")
  assert(mode(plan_at({ target(-0.05) }, { ab("ability_vampirebat_batblink") })) ~= "spell",
    "Sanguine Retreat planned for a spell cast at you that had landed")
  assert(mode(plan_at({ target(-0.05), target(0.5) }, { ab("upgrade_counterspell") })) == "counterspell",
    "a spell that had landed made the next one read as too late to parry")
  -- Riposte against a ring 1 s off: your spell keys are held back SPELL_HOLD (0.15 s) before its press, no earlier
  stamina = 0
  assert(mode(plan_at({ circ(276, 1) }, { ab("ability_fencer_riposte") })) == "spell", "1.4.8: no Riposte plan")
  local A1, t0, blocked_at, pressed_at = 8589934592, S.now, nil, nil
  casts = 0
  for i = 0, 100 do
    S.now = t0 + i * 0.01
    local cmd = mkcmd(i % 2 == 0 and A1 or 0) -- a fresh press of ability 1 every other command
    function cmd:aim(opt) opt.on_aimed_callback() return 3 end
    function cmd:clear_button_all_states(m) self.down = self.down & ~m end
    E.steer(cmd)
    if i % 2 == 0 and cmd.down & A1 == 0 then blocked_at = blocked_at or S.now end
    if casts > 0 then pressed_at = pressed_at or S.now end
  end
  assert(blocked_at and pressed_at and pressed_at - blocked_at < 0.2,
    ("your spell key held back %.2f s before Riposte's press"):format((pressed_at or 0) - (blocked_at or 0)))
  stamina, switch_off.sp_debug = 2, nil
  S.me.get_abilities, HERO_LIB.is_ability_ready, HERO_LIB.cast_ability = was_abs, was_ready, was_cast
  hero_pos[1], hero_pos[2] = hx, hy
  S.now, S.dodge, S.parry, S.zones = last_map + 1, nil, nil, {}
  E.update()
  E.steer(mkcmd(0))
  print("OK: 1.4.8: landed hits, the interval after a plan that sent nothing, the guard inside an area, late dashes, wall pieces")
end
p = plan(blast(118, 0.2))     -- 0.2 s out: even a dash is too slow
assert(p.mode == "none", "decide: tried to beat a 0.2 s blast")
p = plan(blast(276, 0.45))    -- 7 m, 0.45 s: a 5 m dash still ends inside it
assert(p.mode == "none" and p.why:find("ends clear", 1, true), "decide: dashed into the same blast")
-- in the air: the air dash (8 m in 0.47 s), level at your height with no floor under its end, and
-- before a walk, whose speed doesn't hold there; with no stamina the walk is still taken
HERO_LIB.is_on_ground = function() return false end
p = plan(blast(118, 0.45))
assert(p.mode == "dash" and p.dash.air and math.abs(p.dash.dur - 0.47) < 1e-6 and math.abs(off(p.dash) - 8 * UPM) < 1
  and p.dash.z == S.me:get_origin().z, "air: not air-dashed 8 m out of a 3 m blast, got " .. tostring(p.mode))
p = plan(blast(236, 0.6)) -- 6 m: the 8 m air dash ends clear of it and its margin, the fixture's 5 m ground one wouldn't
assert(p.mode == "dash" and p.dash.air, "air: no 8 m air dash out of a 6 m blast, got " .. tostring(p.mode))
HERO_LIB.is_on_ground = function() return true end
assert(plan(blast(236, 0.6)).mode ~= "dash", "air: the 5 m ground dash cleared a 6 m blast, so the case above shows nothing")
HERO_LIB.is_on_ground = function() return false end
p = plan(blast(200, 2))
assert(p.mode == "dash" and p.dash.air, "air: walked in the air where an air dash makes it, got " .. tostring(p.mode))
stamina = 0
p = plan(blast(200, 2))
assert(p.mode == "walk", "air: with no stamina, no walk taken, got " .. tostring(p.mode))
stamina = 2
HERO_LIB.is_on_ground = function() return true end
-- a parry up against an area with no hit time (Singularity's pull, all channel): it takes you as
-- the parry ends, so the way out is planned to beat that, a dash where walking is too slow, and
-- no second parry. Standing still through the parry, 5 of 5 were pulled as it ran out
EStatsType = { EGroundDashDistanceInMeters = 91, EGroundDashDuration = 92 }
S.me.get_scaling_stat = function(_, id) return id == 91 and 10 or id == 92 and 0.68 or nil end
local pull = { kind = "circle", x = -3000, y = 0, z = 0, r = 197 } -- 5 m round you, untimed
S.parry = { from = 5000, to = 5000.6 }
S.zones, S.now = { pull }, 5000
S.dodge = { parried = true, parry_until = 5000.6, at = 4999.7, t = 0.2, mode = "counterspell", targeted = false } -- tapped before the pull
E.update()
p = S.dodge
assert(p.mode == "dash" and p.dash.time <= 0.6, "parry: not dashed out of an area that outlasts it, got " .. tostring(p.mode))
assert(not p.dash.late, "parry: a dash out in time marked late")
-- with too little of it left for any dash to be out in time, the soonest still goes: staying is sure
-- to be caught. 3 of 8 Singularity casts took you after one was called 0.01-0.07 s late, none tried
S.parry = { from = 5000, to = 5000.2 }
S.zones = { { kind = "circle", x = -3000, y = 0, z = 0, r = 197 } }
S.dodge = { parried = true, parry_until = 5000.2, at = 4999.7, t = 0.2, mode = "counterspell" }
E.update()
p = S.dodge
assert(p.mode == "dash" and p.dash.late, "parry: no late dash where staying is sure to be caught, got " .. tostring(p.mode))
-- but what hits while the parry holds is blocked by it, whatever plan stands: the frame between Kinetic
-- Pulse's wind-up and its wave dropped the parry's plan, and each parried wave was then dashed from
S.parry = { from = 5000, to = 5000.6 }
S.zones, S.dodge = blast(118, 0.05), nil
E.update()
assert(S.dodge == nil, "parry: planned against a hit the parry holding blocks, got " .. tostring(S.dodge and S.dodge.mode))
S.parry = nil
p = plan({ { kind = "circle", x = -3000, y = 0, z = 0, r = 197 } }) -- areas are drawn anew each frame
assert(p.mode == "walk", "parry: without one, an untimed area not walked out of, got " .. tostring(p.mode))
-- Block Entering with Circles unticked: a lingering trap (Spirit Snare) that lands on you is still
-- walked out of; one you stood clear of and then walked into yourself is let be
guard_off.Circles = true
local function snare() return { { kind = "circle", x = -3000, y = 600, z = 0, r = 255 } } end
p = plan(snare()) -- a fresh one 15 m off: clear of it
assert(p == nil, "movement guard: a snare 15 m off planned against")
hero_pos[2] = 500 -- walked in, 2.5 m from its middle
p = plan(snare())
assert(p == nil, "movement guard: walked into a snare yourself, still dodged, got " .. tostring(p and p.mode))
-- nor with a second, small ring on the same spot that you stand clear of: known by shape and start
-- alone the two shared one memory, and the small one took the snare's "walked into" away a frame on
local function rings() return { { kind = "circle", x = -3000, y = 600, z = 0, r = 30 }, snare()[1] } end
hero_pos[2] = 0
plan(rings())
hero_pos[2] = 500
plan(rings())
p = plan(rings())
assert(p == nil, "movement guard: walked into a snare with a small ring on its spot, dodged a frame on, got " .. tostring(p and p.mode))
hero_pos[2] = 0
p = plan({ { kind = "circle", x = -3000, y = 0, z = 0, r = 255 } }) -- a second one, on you
assert(p and p.mode == "walk", "movement guard: a snare landing on you not walked out of, got " .. tostring(p and p.mode))
p = plan({ { kind = "circle", x = -3000, y = 0, z = 0, r = 255, at = 5002 } })
assert(p and p.mode == "walk", "movement guard: a timed blast with Circles unticked not walked out of")
-- a ring shown well ahead (Burrow's `prepare` 0.75 s): let be until then, dodged from then on
local function burrow(dt) return { { kind = "circle", x = -3000, y = 0, z = 0, r = 216, at = S.now + dt, prep = 0.75 } } end
p = plan(burrow(1.9))
assert(p == nil, "movement guard: Burrow's ring dodged 1.9 s early with Circles unticked, got " .. tostring(p and p.mode))
p = plan(burrow(0.7))
assert(p and p.mode ~= "none", "movement guard: Burrow's ring not dodged 0.7 s before he is up, got " .. tostring(p and p.mode))
guard_off.Circles = nil
p = plan(burrow(1.9))
assert(p and p.mode == "walk", "movement guard: Burrow's ring not walked out of early with Circles ticked")
guard_off.Circles = true
-- a ring too big to walk out of (Concussive Combustion's `big`) with Circles unticked: only parried
-- while you stand in it, never walked from; outside it, nothing
local function combustion(x) return { { kind = "circle", x = x, y = 0, z = 0, r = 12 * UPM, at = 5003.25, big = true } } end
p = plan(combustion(-3000))
assert(p and p.targeted and not p.path, "big area: walked from with Circles unticked, got " .. tostring(p and p.mode))
assert(plan(combustion(-3000 + 30 * UPM)) == nil, "big area: planned against from outside it")
guard_off.Circles = nil
-- with Circles ticked it is an area like any other: walked out of
p = plan(combustion(-3000))
assert(p and p.mode == "walk" and not p.targeted, "big area: not walked out of with Circles ticked, got " .. tostring(p and p.mode))
EStatsType, S.me.get_scaling_stat = nil, nil
-- a shot already past you is no danger; one 20 m off at 1000 u/s (0.8 s) is walked out of sideways
assert(plan({ { kind = "lane", x = -3600, y = 0, z = 40, bx = -2400, by = 0, bz = 40, r = 30,
                px = -2600, py = 0, speed = 3000 } }) == nil, "decide: dodged a shot that went past")
p = plan({ { kind = "lane", x = -3800, y = 0, z = 40, bx = -2200, by = 0, bz = 40, r = 30,
             px = -3787, py = 0, speed = 1000 } })
assert(p.mode == "walk" and math.abs(p.goal.y) >= 70 and math.abs(p.goal.x + 3000) <= 40, "decide: not sideways out of the shot")
-- a shot still winding up: 0.6 s before Shining Wonder leaves, 10 m off at 1820 u/s, is walked out
-- of sideways; the same shot already flying (0.22 s) is beyond walking and dashing both
local orb = { kind = "lane", x = -3394, y = 0, z = 40, bx = -2200, by = 0, bz = 40, r = 65, px = -3394, py = 0, speed = 1820 }
orb.delay = 0.6
p = plan({ orb })
assert(p.mode == "walk", "decide: a winding-up shot not walked out of, got " .. tostring(p.mode))
orb.delay = nil
p = plan({ orb })
assert(p.mode == "none", "decide: a flying shot 0.22 s off taken for escapable, got " .. tostring(p.mode))
-- the guard: standing clear, 2 m from a lane whose shot is still coming (looking +y, yaw 90, so W
-- walks +y into it, W+A half as fast). W is let go; of W+A, A (along the edge) is kept; S, away
-- from it, is left be; a lane whose shot is already past you doesn't stop you
local lane = { kind = "lane", x = -3600, y = 80, z = 40, bx = -2400, by = 80, bz = 40, r = 30, px = -3600, py = 80, speed = 1820 }
assert(plan({ lane }) == nil, "guard: standing clear counted as in danger")
local function guarded(down)
  local c = mkcmd(down)
  c.forwardmove, c.leftmove = 0, 0
  E.steer(c)
  return c
end
local g1 = guarded(8)
assert(g1.down == 0 and g1.forwardmove == 0 and g1.calls[1] == "release8", "guard: W walked you into the lane")
local g2 = guarded(8 | 512)
assert(g2.down == 512 and g2.forwardmove == 0 and g2.leftmove == 1, "guard: W+A not cut to A along the edge")
-- running at it, 316 u/s: A alone still slides you in on your run, so W+A is let go whole (Grasping
-- Hands, 2026-11-13: W kept, in 0.1 s on)
local function run_at(vy)
  S.zones, S.dodge, S.rt = { lane }, nil, S.rt + 5
  hero_pos[2] = -vy * 0.12
  E.update()
  S.rt, hero_pos[2] = S.rt + 0.12, 0
  E.update()
end
run_at(316)
assert(S.dodge == nil and guarded(8 | 512).down == 0, "guard: your run toward the lane not counted, A kept")
run_at(0)
assert(guarded(8 | 512).down == 512, "guard: standing again, W+A not cut to A")
local g3 = guarded(16)
assert(g3.down == 16 and #g3.calls == 0, "guard: held back S, which walks away from the lane")
guard_off.Lines = true
assert(guarded(8).down == 8, "guard: Lines unticked, a lane still blocked W")
lane.wall = true -- a wall (Grasping Hands) has its own item, Walls
assert(guarded(8).down == 0, "guard: Lines unticked, a wall no longer blocked W")
guard_off.Walls = true
assert(guarded(8).down == 8, "guard: Walls unticked, a wall still blocked W")
lane.wall, guard_off.Walls = nil, nil
-- and the dodge leaves a lane or cone you walked into yourself be; one turned onto you is still left
assert(plan({ lane }) == nil, "movement guard: standing clear of the lane counted as in danger")
hero_pos[2] = 60
assert(plan({ lane }) == nil, "movement guard: Lines unticked, walked into a lane yourself, still dodged")
hero_pos[2] = 0
plan({ lane })
lane.y, lane.by, lane.py = 0, 0, 0 -- its caster turned it onto you
p = plan({ lane })
assert(p and p.mode ~= nil, "movement guard: Lines unticked, a lane turned onto you not planned against")
lane.y, lane.by, lane.py = 80, 80, 80
guard_off.Lines, guard_off.Cones = nil, true
local function fan() return { { kind = "cone", x = -3400, y = 0, z = 0, r = 300, yaw = 0, half = 0.5, at = 5002 } } end
assert(plan(fan()) == nil, "movement guard: standing clear of a cone counted as in danger")
hero_pos[1] = -3200
assert(plan(fan()) == nil, "movement guard: Cones unticked, walked into a cone yourself, still dodged")
guard_off.Cones = nil
p = plan(fan())
assert(p and p.mode ~= nil, "movement guard: Cones ticked, standing in a cone not planned against")
hero_pos[1] = -3000
plan({}) -- a frame standing clear: where you stood last frame is here again
lane.px = -2500 -- the shot is 5 m past you
assert(guarded(8).down == 8, "guard: a shot already past you still blocked W")
-- no input when there's no escape, one dash tap when there is
p = plan(blast(118, 0.2))
local cmd = mkcmd(0)
E.steer(cmd)
assert(#cmd.calls == 0 and not cmd.taps, "decide: sent input with no escape")
p = plan(blast(118, 0.45))
cmd = mkcmd(0)
E.steer(cmd) -- the direction keys first, so the dash goes their way
assert(not cmd.taps and cmd.down ~= 0, "decide: dash tapped before its direction keys were down")
local aim = cmd.down
cmd = mkcmd(aim)
E.steer(cmd)
assert(cmd.taps == 1 and cmd.tapped == 17592186044416 and cmd.down == aim, "decide: dash not tapped with its direction")
E.update()
assert(S.dodge == p, "decide: replanned mid-dash")
cmd = mkcmd(0)
E.steer(cmd)
assert(not cmd.taps and cmd.down ~= 0, "decide: dash tapped twice")
-- nor is the dash's plan dropped when its area leaves you for a frame (a lane turning with its
-- caster): the plan that came after tapped the dash again
S.zones = {}
E.update()
assert(S.dodge == p, "decide: a dash's plan dropped when its area left you")
-- a lane that turns with its caster replans every frame: the dash still goes on the second command,
-- its direction keys down since the first, though a new plan stands in for the one that aimed it
p = plan(blast(118, 0.45))
cmd = mkcmd(0)
E.steer(cmd)
aim = cmd.down
p = plan(blast(118, 0.45))
cmd = mkcmd(aim)
E.steer(cmd)
assert(cmd.taps == 1 and cmd.down == aim, "decide: a replanned dash never tapped")
-- a dash that didn't go (a parry roots you: 0.0 m, twice) is tapped again once its check finds you
-- not dashing, not waited out for its whole length; one that went is left to run
local real_dashing = HERO_LIB.is_any_dashing
local dashing = true
HERO_LIB.is_any_dashing = function() return dashing end
S.rt = S.rt + 0.16
E.update()
assert(S.dodge == p and p.dashed, "decide: a dash that went was planned again")
p = plan(blast(118, 0.45))
local c1 = mkcmd(0)
E.steer(c1)
cmd = mkcmd(c1.down)
E.steer(cmd)
assert((c1.taps or 0) + (cmd.taps or 0) == 1, "decide: the dash under test not tapped")
dashing = false
S.zones, S.rt = blast(118, 0.45), S.rt + 0.16
E.update()
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(cmd.taps == 1 and S.dodge.dashed, "decide: a dash that didn't go not tapped again")
HERO_LIB.is_any_dashing = real_dashing
do -- Input Control: your spell keys during a dodge (ability 1 is 8589934592, ability 2 is 17179869184)
  local A1, A2 = 8589934592, 17179869184
  local function go(down)
    local c = mkcmd(down)
    function c:clear_button_all_states(m) self.down = self.down & ~m end
    E.steer(c)
    return c.down
  end
  S.dodge = nil
  assert(go(A2) & A2 ~= 0, "own spells: a spell held with no dodge was let go")
  plan(blast(200, 2)) -- a walk
  assert(go(A2) & A2 ~= 0, "own spells: a spell held from before the dodge let go with Release Spells off")
  assert(go(A1 | A2) & (A1 | A2) == A2, "own spells: a spell pressed during a dodge not held back")
  S.dodge = nil
  assert(go(A1 | A2) & A1 == 0, "own spells: a held-back key fired as the dodge ended")
  go(A2)
  assert(go(A1 | A2) & A1 ~= 0, "own spells: a key let go and pressed again after the dodge still held back")
  go(0)
  ui.sp_block.v = 0
  plan(blast(200, 2))
  assert(go(A1) & A1 ~= 0, "own spells: a press held back with Block Presses unticked")
  go(0)
  -- Only Dangerous: a press is held back in a dodge from a spell of danger 4 or over alone
  ui.sp_block.v = 1
  plan(blast(200, 2))
  assert(go(A1) & A1 ~= 0, "own spells: Block Presses on Only Dangerous held a press back in a minor spell's dodge")
  go(0)
  local bad = blast(200, 2)
  bad[1].danger = 5
  plan(bad)
  assert(go(A1) & A1 == 0, "own spells: Block Presses on Only Dangerous let a press through in a dangerous spell's dodge")
  go(0)
  ui.sp_block.v, ui.sp_release.v = 2, 2
  S.dodge = nil
  go(A2)
  plan(blast(200, 2))
  assert(go(A2) & A2 == 0, "own spells: Release Spells on, a held spell not let go")
  ui.sp_release.v = 0
  S.dodge = nil
  go(0)
  -- a dash isn't tapped into your cast with Release Spells off: its keys still walk you
  local chan, abs_w = HERO_LIB.is_ability_in_cast_delay, S.me.get_abilities
  HERO_LIB.is_ability_in_cast_delay, S.me.get_abilities = function() return true end, function() return { {} } end
  local function dash_taps()
    plan(blast(118, 0.45))
    local c1 = mkcmd(0)
    E.steer(c1)
    local c2 = mkcmd(c1.down)
    E.steer(c2)
    return (c1.taps or 0) + (c2.taps or 0), c2.down -- on the first if the keys were down from the plan before
  end
  local taps, walked = dash_taps()
  assert(taps == 0 and walked ~= 0, "own spells: a dash tapped into your cast with Release Spells off, or its keys let go")
  ui.sp_release.v = 2
  -- your spell in its wind-up (the second of your four): its key pressed again, a fresh press every
  -- other command, and the dash kept until the wind-up is over
  local slot_w, slash, winding = S.me.get_ability_by_slot, {}, true
  S.me.get_ability_by_slot = function(_, slot) return slot == U.SLOTS[2] and slash or nil end
  HERO_LIB.is_ability_in_cast_delay = function(ab) return ab == slash and winding end
  local function own(c) -- the game's next command: your keys alone, nothing a script pressed
    function c:clear_button_all_states(m) self.down = self.down & ~m end
    E.steer(c)
    return c
  end
  plan(blast(118, 0.6))
  local l1 = own(mkcmd(A2)) -- held by you: let go, then pressed anew
  local l2 = own(mkcmd(l1.down & ~A2))
  local l3 = own(mkcmd(l2.down))
  assert(table.concat(l1.calls, " "):find("release" .. A2 .. " press" .. A2, 1, true)
    and l1.down & A2 ~= 0 and l2.down & A2 == 0 and l3.down & (A1 | A2) == A2,
    "own spells: your wind-up's key not pressed again every other command")
  assert(not (l1.taps or l2.taps or l3.taps), "own spells: a dash tapped into your wind-up with Release Spells on")
  winding = false -- let go: the spell is out
  -- a reading that drops out for a command isn't the wind-up's end: no dash yet
  assert(not own(mkcmd(l3.down & ~A2)).taps, "own spells: a dash tapped the command your wind-up's reading dropped out")
  S.now = S.now + 0.1
  local l4 = own(mkcmd(l3.down & ~A2))
  assert(l4.taps == 1 and l4.down & A2 == 0, "own spells: the dash not tapped once your wind-up was let go, or its key pressed on")
  -- hit before it could be let go and dashed from: nothing planned, the wind-up kept
  winding, S.dodge, S.now = true, nil, 5000 -- the time `plan` plans at
  E.steer(mkcmd(0)) -- a command reads the wind-up before the plan
  local kept = plan(blast(118, 0.45))
  local k1 = own(mkcmd(0))
  assert(kept.mode == "none" and k1.down & A2 == 0 and not k1.taps,
    "own spells: a wind-up let go with no time left to dash after, got " .. tostring(kept.mode))
  winding, S.dodge = false, nil
  S.now, S.zones = S.now + 0.1, blast(118, 0.55) -- past the reading's grace; the blast 0.45 s off again
  E.update()
  assert(S.dodge.mode == "dash", "own spells: the same blast not dashed from with no wind-up")
  winding, ui.sp_release.v = true, 0
  plan(blast(118, 0.45))
  assert(own(mkcmd(0)).down & A2 == 0, "own spells: your wind-up's key pressed with Release Spells off")
  S.me.get_ability_by_slot, ui.sp_release.v = slot_w, 2
  HERO_LIB.is_ability_in_cast_delay = function() return true end
  -- a channel is never broken, Release Spells on Everything or not
  HERO_LIB.is_ability_in_cast_delay, S.me.get_abilities = chan, abs_w
  local chan_w = HERO_LIB.is_channeling_any_ability
  HERO_LIB.is_channeling_any_ability = function() return true end
  taps, walked = dash_taps()
  assert(taps == 0 and walked ~= 0, "own spells: a dash tapped into your channel")
  S.dodge = nil
  go(A2)
  plan(blast(200, 2))
  assert(go(A2) & A2 ~= 0, "own spells: a channel's held key let go")
  go(0)
  ui.sp_release.v, HERO_LIB.is_channeling_any_ability, S.dodge = 0, chan_w, nil
  print("OK: own spells: presses held back during a dodge, held keys let go only with Release Spells")
end
-- an area he can let go on any moment (`urgent`, Apollo's charge once he can release): out the
-- fastest way, a dash, where the same untimed lane is only walked out of; with no stamina, walked
local hold = { kind = "lane", x = -3600, y = 0, z = 40, bx = -2400, by = 0, bz = 40, r = 63 }
p = plan({ hold })
assert(p.mode == "walk", "urgent: an untimed lane not walked out of, got " .. tostring(p.mode))
hold.urgent = true
p = plan({ hold })
assert(p.mode == "dash", "urgent: not dashed out of, got " .. tostring(p.mode))
stamina = 0
p = plan({ hold })
assert(p.mode == "walk", "urgent: not walked out of with no stamina, got " .. tostring(p.mode))
stamina = 2
-- stats as the game reads them: move speed in units/s (~275, not m/s), a 0.72 s dash. A 3 m blast
-- 0.5 s out: walking takes ~0.68 s. A dash at 20 m/s is out in ~0.3 s; with no dash speed read, the
-- dash only averages 5 m / 0.72 s, as slow as walking, and nothing is sent
local stats = { [7] = 275, [91] = 5, [92] = 0.72, [95] = 20 }
EStatsType = { EMaxMoveSpeed = 7, EGroundDashDistanceInMeters = 91, EGroundDashDuration = 92, EDashSpeedInMeters = 95 }
S.me.get_scaling_stat = function(_, id) return stats[id] end
p = plan(blast(118, 0.5))
assert(p.mode == "dash" and p.walk > 0.6 and p.dash.time < 0.4,
  ("decide: in-game stats, got %s (walk %.2f s)"):format(tostring(p.mode), p.walk or -1))
stats[95] = nil
p = plan(blast(118, 0.5))
assert(p.mode == "none" and p.why:find("gets out in", 1, true), "decide: a 0.72 s average dash taken for a fast one")
EStatsType, S.me.get_scaling_stat = nil, nil

-- An evade spell (Mina's Sanguine Retreat, 0.06 s to fly): with no walk or dash out and the hit after
-- its flight starts, it is cast at a clear spot, aimed silently, pressed once and left to run
do
  local retreat = { get_name = function() return "ability_vampirebat_batblink" end }
  local was_ready, was_cast, casts, aimed = HERO_LIB.is_ability_ready, HERO_LIB.cast_ability, 0, nil
  S.me.get_abilities = function() return { retreat } end
  HERO_LIB.is_ability_ready = function() return true end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == retreat and 1 or 0) end
  local function later(t) -- a 7 m blast `t` off, at a time no ability lookup is kept from
    S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 5010 + t } }, nil, 5010, nil
    E.update()
    return S.dodge
  end
  stamina = 0
  p = later(0.03)
  assert(p.mode ~= "spell" and p.why:find("flies in", 1, true), "evade spell: cast at a hit due before it flies: " .. tostring(p.why))
  local card = require("utils.all").EVADE_SPELLS[1]
  card.ui = { Get = function(_, name) return name ~= "Sanguine Retreat" end }
  assert(later(1.0).mode ~= "spell", "evade spell: cast with it unticked in the Escape Spells card")
  card.ui = nil
  card.danger = 4 -- kept for spells of danger 4 or more: this blast has no level
  p = later(1.0)
  assert(p.mode ~= "spell" and p.why:find("kept for danger 4+", 1, true), "evade spell: cast under its danger floor: " .. tostring(p.why))
  S.zones[1].danger = 4
  S.dodge = nil
  E.update()
  assert(S.dodge.mode == "spell", "evade spell: not cast at its danger floor")
  card.danger = nil
  -- Tuning, Escape Spells: a hit 2 s off is walked out of; under Activation Time, the spell once the hit is inside it
  assert(later(2.0).mode == "walk", "activation time: Undodgeable cast it where a walk gets out")
  ui.sp_escape_mode, ui.sp_escape_time = { Get = function() return 1 end }, { Get = function() return 0.5 end }
  assert(later(2.0).mode == "walk", "activation time: cast with the hit further off than it")
  ui.sp_escape_time = { Get = function() return 2.5 end }
  assert(later(2.0).mode == "spell", "activation time: not cast with the hit inside it")
  ui.sp_escape_mode, ui.sp_escape_time = nil, nil
  p = later(1.0) -- walking 7 m takes ~1.25 s
  assert(p.mode == "spell" and off(p.spell) > 276 + 40 and off(p.spell) <= 9 * UPM,
    "evade spell: not cast at a clear spot in range, got " .. tostring(p.mode))
  local c = mkcmd(8) -- you hold W
  function c:aim(opt) aimed = opt; opt.on_aimed_callback() return 3 end
  E.steer(c)
  E.steer(c)
  assert(casts == 1 and aimed.ability_ent == retreat and aimed.aim_type == 2 and aimed.aim_pos.x == p.spell.x
    and c.down == 8 and #c.calls == 0, "evade spell: not pressed once, aimed silently at its spot, your keys left alone")
  S.now = S.now + 0.5
  E.update()
  assert(S.dodge == p, "evade spell: replanned during its cast and flight")
  S.now = S.now + 0.5
  E.update()
  assert(S.dodge ~= p, "evade spell: its plan kept after the flight")
  -- a spell cast at you, 2 s off: not pressed until the hit is Hit Buffer into its flight (half of it at most)
  S.zones, S.dodge, S.now = { { kind = "target", x = -3000, y = 0, z = 0, r = 40, at = 5022 } }, nil, 5020
  E.update()
  p = S.dodge
  assert(p.targeted and p.mode == "spell" and off(p.spell) > 0, "evade spell: not planned against a spell cast at you, got " .. tostring(p.mode))
  casts = 0
  E.steer(c)
  assert(casts == 0, "evade spell: pressed 2 s before a spell cast at you hits")
  S.now = 5021.6
  E.steer(c)
  assert(casts == 0, "evade spell: pressed 0.4 s before the hit, sooner than Hit Buffer into its flight")
  S.now = 5021.75
  E.steer(c)
  E.steer(c)
  assert(casts == 1, "evade spell: not pressed once 0.25 s before a spell cast at you hits")
  -- one that blocks (Apollo's Riposte, a 0.3 s window): stood in, pressed 0.19 s before the hit, not aimed
  local riposte = { get_name = function() return "ability_fencer_riposte" end }
  S.me.get_abilities = function() return { riposte } end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == riposte and 1 or 0) end
  S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 5031 } }, nil, 5030, nil
  E.update()
  p = S.dodge
  assert(p.mode == "spell" and p.spell.block and not p.goal, "blocking spell: not planned with no walk or dash out, got " .. tostring(p.mode))
  casts, aimed = 0, nil
  E.steer(c)
  assert(casts == 0, "blocking spell: pressed 1 s before the hit, outside its window")
  S.now = 5030.85
  E.steer(c)
  E.steer(c)
  assert(casts == 1 and not aimed, "blocking spell: not pressed once, unaimed, 0.15 s before the hit")
  -- Dynamo's Quantum Entanglement: a blink whose key is followed by left clicks (IN_ATTACK, 1),
  -- which take only you
  local quantum = { get_name = function() return "citadel_ability_void_sphere" end }
  S.me.get_abilities = function() return { quantum } end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == quantum and 1 or 0) end
  casts = 0
  S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 5041 } }, nil, 5040, nil
  E.update()
  E.steer(c)
  assert(S.dodge.mode == "spell" and aimed and aimed.ability_ent == quantum and casts == 1 and #c.calls == 0,
    "evade spell: Quantum Entanglement's key not pressed alone first, got " .. tostring(S.dodge.mode))
  E.steer(c)
  E.steer(c)
  E.steer(c)
  assert(casts == 1 and #c.calls == 2 and c.calls[2] == "press1",
    "evade spell: Quantum Entanglement not confirmed with a left click on every other command")
  -- Yamato's Shadow Transformation: kept for danger 5, and timed to a spell cast at you too
  local shadow = { get_name = function() return "citadel_ability_infinity_slash" end }
  S.me.get_abilities = function() return { shadow } end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == shadow and 1 or 0) end
  local function at_you(danger, now) -- a spell cast at you, 1 s off
    S.zones, S.dodge, S.now, S.parry = { { kind = "target", x = -3000, y = 0, z = 0, r = 40, at = now + 1,
      danger = danger } }, nil, now, nil
    E.update()
    return S.dodge
  end
  assert(at_you(4, 5050).mode ~= "spell", "Shadow Transformation: planned against a danger 4 spell cast at you")
  p = at_you(5, 5060)
  assert(p.mode == "spell" and p.spell.block, "Shadow Transformation: not planned against a danger 5 spell cast at you, got " .. tostring(p.mode))
  casts = 0
  E.steer(c)
  assert(casts == 0, "Shadow Transformation: pressed 1 s before the hit")
  S.now = 5060.7
  E.steer(c)
  E.steer(c)
  assert(casts == 1, "Shadow Transformation: not pressed once 0.3 s before the hit")
  -- Vindicta's Flight: against an area of danger 4 or more whose hit leaves it time to climb
  -- (0.37 s), pressed at once, unaimed; never while it is up or against a spell cast at you
  local flight = { get_name = function() return "citadel_ability_hornet_leap" end }
  S.me.get_abilities = function() return { flight } end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == flight and 1 or 0) end
  local function area(danger, now, t) -- a 7 m blast `t` off
    S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = now + t,
      danger = danger } }, nil, now, nil
    E.update()
    return S.dodge
  end
  assert(area(3, 5065, 1).mode ~= "spell", "Flight: planned against a danger 3 spell")
  p = area(4, 5070, 0.3)
  assert(p.mode ~= "spell" and p.why:find("too late for Flight", 1, true), "Flight: planned with too little time to climb: " .. tostring(p.why))
  p = area(4, 5075, 0.5)
  assert(p.mode == "spell" and p.spell.up and not p.goal, "Flight: not planned against a danger 4 area 0.5 s off, got " .. tostring(p.mode))
  casts, aimed = 0, nil
  function c:aim(opt) aimed = opt end
  E.steer(c)
  E.steer(c)
  assert(casts == 1 and not aimed, "Flight: not pressed once at once, unaimed")
  S.me.get_modifiers = function() return { { get_name = function() return "citadel_ability_hornet_leap/modifier_hornet_leap" end } } end
  assert(area(5, 5080, 0.5).mode ~= "spell", "Flight: pressed again while it is up, which would end it")
  S.me.get_modifiers = nil
  assert(at_you(5, 5085).mode ~= "spell", "Flight: planned against a spell cast at you")
  -- Warp Stone, an item: tried after your hero's own escape, aimed silently, never against a
  -- spell cast at you
  local stone = { get_name = function() return "upgrade_warp_stone" end }
  S.me.get_abilities = function() return { shadow, stone } end
  HERO_LIB.cast_ability = function(_, _, ab) casts = casts + (ab == stone and 1 or 0) end
  S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 5091 } }, nil, 5090, nil
  E.update()
  p = S.dodge
  assert(p.mode == "spell" and p.spell.name == "Warp Stone" and off(p.spell) > 13 * UPM and off(p.spell) <= 13.7 * UPM + 1,
    "Warp Stone: not cast at a clear spot once the hero's escape (kept for danger 5) is ruled out, got " .. tostring(p.mode))
  casts, aimed = 0, nil
  function c:aim(opt) aimed = opt; opt.on_aimed_callback() return 3 end
  E.steer(c)
  assert(casts == 1 and aimed.ability_ent == stone and aimed.aim_type == 2, "Warp Stone: not pressed aimed silently")
  assert(at_you(1, 5100).mode ~= "spell", "Warp Stone: planned against a spell cast at you")
  -- a stone that answers its name only: a notification asks you to reload, again every 20 s
  -- while it stays broken; one that reads (ready or not) asks nothing, and the scripts are never reloaded
  local was_notify, was_utils, told, reloads = Notification, utils, 0, 0
  local note
  Notification = function(opt) told, note = told + 1, opt end
  utils = { reload_scripts = function() reloads = reloads + 1 end }
  S.zones, S.now = {}, 5200
  E.update()
  assert(told == 0, "a Warp Stone that reads asked for a reload")
  HERO_LIB.is_ability_ready = function() error("attempt to call a nil value (method 'get_scaled_property')") end
  for now = 5202, 5206, 2 do S.now = now E.update() end
  assert(told == 1, "a Warp Stone that no longer answers: told " .. told .. " times in 4 s, not once")
  -- the first broken one in your list is named, with its own icon and a warning badge: here
  -- Shadow Transformation, as every slot fails
  assert(note.primary_text:find("Shadow Transformation", 1, true) and note.secondary_text,
    "notification: doesn't name the broken ability: " .. tostring(note.primary_text))
  assert(note.primary_image:find("yamato", 1, true) and note.secondary_image:find("icon_warning", 1, true),
    "notification: not its own icon with a warning badge")
  S.now = 5223
  E.update()
  assert(told == 2 and reloads == 0, "a Warp Stone that no longer answers: not told again 20 s on, or reloaded")
  Notification, utils = was_notify, was_utils
  stamina, HERO_LIB.is_ability_ready, HERO_LIB.cast_ability = 2, was_ready, was_cast
  print("OK: an evade spell is cast silently at a clear spot when no walk or dash gets out")
end

-- Counterspell: when no walk or dash gets you out, an owned, ready Counterspell parries the hit:
-- tapped Hit Buffer (0.4 s) before it, once, with a held attack let go so it goes
local cs_ready = true
local counterspell = { get_name = function() return "upgrade_counterspell" end,
                       get_scaled_property = function(_, prop) return prop == "SpellParryDuration" and "0.8" or nil end }
S.me.get_abilities = function() return { counterspell } end
local real_ready = HERO_LIB.is_ability_ready
HERO_LIB.is_ability_ready = function(ab) return ab ~= counterspell or cs_ready end
p = plan(blast(276, 0.9)) -- 7 m, 0.9 s: walking ~1.25 s, a 5 m dash ends inside it
assert(p.mode == "counterspell" and p.goal == nil and p.counterspell.window == 0.8,
  "counterspell: not chosen with no walk or dash out, got " .. tostring(p.mode))
U.COUNTERSPELL.ui = { Get = function() return false end } -- unticked in the Escape Spells card's Items row
assert(plan(blast(276, 0.9)).mode ~= "counterspell", "counterspell: parried with it unticked")
U.COUNTERSPELL.ui = nil
-- Ethereal Shift is kept for after Counterspell: with both, the parry; with the parry down, the shift
local shift = { get_name = function() return "upgrade_self_bubble" end }
S.me.get_abilities = function() return { counterspell, shift } end
S.now = S.now + 2 -- past the time ability lookups are kept
assert(plan(blast(276, 0.9)).mode == "counterspell", "Ethereal Shift: used before Counterspell against an area")
U.COUNTERSPELL.ui = { Get = function() return false end }
assert(plan(blast(276, 0.9)).mode ~= "spell", "Ethereal Shift: used on a spell under danger level 4")
local worst = blast(276, 0.9)
worst[1].danger = 4
p = plan(worst)
assert(p.mode == "spell" and p.spell.name == "Ethereal Shift", "Ethereal Shift: not used on a danger 4 spell with Counterspell out, got " .. tostring(p.mode))
-- once pressed it runs its course: unhurt for its 4 s, a blast 2 s on gets no new plan
local function later() return { { kind = "circle", x = -3000, y = 0, z = 0, r = 200, at = S.now + 2 } } end
p.cast_at, S.now = S.now, S.now + 2 -- as its press sets it
S.zones = later()
E.update()
assert(S.dodge == p, "Ethereal Shift: planned over 2 s into its 4 s, got " .. tostring(S.dodge and S.dodge.mode))
-- Unstoppable: kept for crowd control, with Counterspell out
local unstop = { get_name = function() return "upgrade_unstoppable" end }
S.me.get_abilities = function() return { counterspell, unstop } end
S.now = S.now + 2
p = plan(blast(276, 0.9))
assert(p.mode ~= "spell" and p.why:find("kept for danger 4+ crowd control", 1, true), "Unstoppable: used on a spell with no crowd control: " .. tostring(p.why))
local stun = blast(276, 0.9)
stun[1].cc, stun[1].danger = true, 4
p = plan(stun)
assert(p.mode == "spell" and p.spell.name == "Unstoppable", "Unstoppable: not used on a danger 4 stun with Counterspell out, got " .. tostring(p.mode))
-- once pressed it holds nothing off past its cast time: its damage still lands, so a blast 2 s on is
-- walked out of, not waited out for its 5.5 s
p.cast_at, S.now = S.now, S.now + 2
S.zones = later()
E.update()
assert(S.dodge ~= p and S.dodge.mode == "walk", "Unstoppable: a blast 2 s after its press not walked out of, got " .. tostring(S.dodge and S.dodge.mode))
stun[1].cc = nil
assert(plan(stun).mode ~= "spell", "Unstoppable: used on a danger 4 spell with no crowd control")
-- a danger 3 stun: only at low health
stun[1].cc, stun[1].danger = true, 3
HERO_LIB.get_health_percent = function() return 0.5 end
assert(plan(stun).mode ~= "spell", "Unstoppable: used on a danger 3 stun at half health")
HERO_LIB.get_health_percent = function() return 0.35 end
p = plan(stun)
assert(p.mode == "spell" and p.spell.name == "Unstoppable", "Unstoppable: not used on a danger 3 stun at 35% health, got " .. tostring(p.mode))
HERO_LIB.get_health_percent = nil
-- The Spells tab's lists, as draw/common puts them on each area (counter, escape, marked), and the
-- Use On dropdowns under the escapes (2026-11-30). A do block: the main chunk is at 200 locals
do
  U.COUNTERSPELL.ui = nil
  S.me.get_abilities = function() return { counterspell } end
  S.now = S.now + 2
  local z = blast(276, 0.9)
  z[1].items = false
  local q = plan(z)
  assert(q.mode ~= "counterspell" and q.why:find("unticked in the Items list", 1, true),
    "lists: Counterspell used on a spell unticked in its list: " .. tostring(q.why))
  z[1].items = true
  assert(plan(z).mode == "counterspell", "lists: Counterspell not used on a spell ticked in its list")
  -- Use On, Dangerous: danger 4 and up only, the Dangerous list deciding what that is
  U.COUNTERSPELL.use_ui = { Get = function() return 1 end }
  q = plan(z)
  assert(q.mode ~= "counterspell" and q.why:find("kept for danger 4+", 1, true),
    "Use On: Counterspell on Dangerous used on a danger 1 spell: " .. tostring(q.why))
  z[1].marked = true
  assert(plan(z).mode == "counterspell", "Use On: Counterspell on Dangerous not used on a spell ticked Dangerous")
  z[1].marked, z[1].danger = false, 5
  assert(plan(z).mode ~= "counterspell", "lists: a danger 5 spell unticked in the Dangerous list still counted as dangerous")
  -- Use On, Deadliest: only spells ticked in the Deadliest list, whatever their own level
  U.COUNTERSPELL.use_ui = { Get = function() return 2 end }
  z[1].marked, z[1].deadly = nil, false
  assert(plan(z).mode ~= "counterspell", "Use On: Counterspell on Deadliest used on a danger 5 spell unticked Deadliest")
  z[1].danger, z[1].deadly = 1, true
  assert(plan(z).mode == "counterspell", "Use On: Counterspell on Deadliest not used on a spell ticked Deadliest")
  z[1].danger, z[1].deadly = 4, nil
  assert(plan(z).mode ~= "counterspell", "Use On: Counterspell on Deadliest used on a danger 4 spell")
  z[1].danger = 1
  U.COUNTERSPELL.use_ui = nil
  -- Ethereal Shift, kept for danger 4 out of the box, on Any Spell; and the Items list, not the
  -- Escapes list (your hero's own escapes)
  local es
  for _, s in ipairs(U.EVADE_SPELLS) do if s.name == "Ethereal Shift" then es = s end end
  es.use_ui = { Get = function() return 0 end }
  U.COUNTERSPELL.ui = { Get = function() return false end }
  S.me.get_abilities = function() return { shift } end
  S.now = S.now + 2
  z = blast(276, 0.9)
  q = plan(z)
  assert(q.mode == "spell" and q.spell.name == "Ethereal Shift",
    "Use On: Ethereal Shift on Any Spell not used on a danger 1 spell: " .. tostring(q.mode) .. ", " .. tostring(q.why))
  z[1].escape = false
  q = plan(z)
  assert(q.mode == "spell", "lists: Ethereal Shift, an item, held back by the Escapes list: " .. tostring(q.why))
  z[1].items = false
  q = plan(z)
  assert(q.mode ~= "spell" and q.why:find("unticked in the Items list", 1, true),
    "lists: Ethereal Shift used on a spell unticked in the Items list: " .. tostring(q.why))
  es.use_ui = nil
  print("OK: Counterspell and escapes go only on spells ticked in their lists, as Use On sets")
end
-- The menu, built on a stand-in Menu: in a match the Spells tab lists only the enemy heroes in it in
-- every list, and the Escape Spells card only the escapes you own; outside one, everything
do
  local keys = { "ui", "ui_items", "ui_escape", "ui_danger", "ui_deadly", "use_ui" }
  local saved, all = {}, { U.COUNTERSPELL }
  for _, s in ipairs(SPELLS) do all[#all + 1] = s end
  for _, s in ipairs(U.EVADE_SPELLS) do all[#all + 1] = s end
  for i, s in ipairs(all) do
    saved[i] = {}
    for _, k in ipairs(keys) do saved[i][k] = s[k] end
  end

  local picked, on_pick = 0, nil -- the Editing dropdown's pick, and what runs when it changes
  local function widget(name)
    return setmetatable({ name = name, visible = true }, { __index = function(_, k)
      if k == "Visible" then return function(self, v) self.visible = v end end
      if k == "SetCallback" then return function(self, fn, now)
        if self.name == "Editing" then on_pick = fn end
        if now then fn(self) end
      end end
      if k == "Get" then return function() return picked end end
      return function(_, n) return widget(n) end -- Create, MultiSelect, ToolTip, Parent...
    end })
  end
  local real_enum, real_menu = Enum, Menu
  Enum = setmetatable({ GroupSide = {}, ButtonCode = {} }, { __index = real_enum })
  Menu = { Create = function(...) return widget(select(5, ...)) end }
  local menu = dofile("menu/controls.lua")
  menu.build(SPELLS)
  Enum, Menu = real_enum, real_menu

  local abrams, bebop, warp
  for _, s in ipairs(SPELLS) do
    if s.hero == "Abrams" and s.ui_danger then abrams = s end
    if s.hero == "Bebop" and s.ui_danger then bebop = s end
  end
  for _, s in ipairs(U.EVADE_SPELLS) do if s.name == "Warp Stone" then warp = s end end
  menu.filter(nil) -- outside a match: every hero, in the list Editing picks (Dodge) only
  assert(abrams.ui.visible and bebop.ui.visible and warp.use_ui.visible, "menu filter: a row hidden outside a match")
  assert(not bebop.ui_items.visible and not bebop.ui_danger.visible, "Editing: another list's rows shown under Dodge")
  -- picking another list and back: each time only its rows show (cards hidden late stayed in game)
  for _, pick in ipairs({ 4, 3, 1, 0 }) do
    picked = pick
    on_pick()
    for i, k in ipairs({ "ui", "ui_items", "ui_escape", "ui_danger", "ui_deadly" }) do
      assert(bebop[k].visible == (i - 1 == pick), ("Editing: on list %d, %s rows %s"):format(pick, k,
        bebop[k].visible and "shown" or "hidden"))
    end
  end
  assert(bebop.ui_items.name == "Bebop (Items)", "Editing: the Items row not named apart from Dodge's: " .. tostring(bebop.ui_items.name))
  -- in the sandbox (no match id): every hero, and the Escape Spells card down to what you own
  local real_id, real_same, real_pawns, real_rules = HERO_LIB.get_hero_id, HERO_LIB.is_same_team, S.pawns, game_rules
  local foe = { valid = function() return true end, get_handle = function() return 7001 end, _hero_id = abrams.hero_id }
  local match_id = 0
  game_rules = { match_id = function() return match_id end }
  HERO_LIB.get_hero_id = function(e) return e._hero_id end
  HERO_LIB.is_same_team = function(_, e) return e ~= foe end
  S.pawns = { S.me, foe }
  S.me.get_abilities = function() return { counterspell } end
  S.now = S.now + 2
  for _ = 1, 63 do menu.filter(S.me) end
  assert(warp.use_ui.visible, "menu filter: looked again sooner than a second")
  menu.filter(S.me) -- the 64th frame: looked at
  assert(abrams.ui.visible and bebop.ui.visible, "menu filter: a hero hidden with no match id (sandbox)")
  assert(U.COUNTERSPELL.use_ui.visible and not warp.use_ui.visible, "menu filter: Use On not down to the escapes you own")
  -- a real match: only its enemy heroes, in whichever list Editing picks
  match_id = 123456
  for _ = 1, 64 do menu.filter(S.me) end
  assert(abrams.ui.visible and not bebop.ui.visible, "menu filter: a real match not down to its enemy heroes")
  picked = 2
  on_pick()
  assert(abrams.ui_escape.visible and not bebop.ui_escape.visible and not abrams.ui.visible,
    "menu filter: another list not down to the enemy heroes in the match")
  picked = 0
  on_pick()
  S.pawns = { S.me } -- no enemy read yet: every hero
  for _ = 1, 64 do menu.filter(S.me) end
  assert(bebop.ui.visible, "menu filter: heroes hidden with no enemy read")
  HERO_LIB.get_hero_id, HERO_LIB.is_same_team, S.pawns, game_rules = real_id, real_same, real_pawns, real_rules
  for i, s in ipairs(all) do
    for _, k in ipairs(keys) do s[k] = saved[i][k] end
  end
  print("OK: the menu lists one list at a time, a real match's enemy heroes only, and the escapes you own")
end
U.COUNTERSPELL.ui = nil
S.me.get_abilities = function() return { counterspell } end
S.now = S.now + 2
p = plan(blast(276, 0.9))
cmd = mkcmd(1) -- you hold attack
E.steer(cmd)
assert(not cmd.taps, "counterspell: parried 0.9 s early, outside its 0.8 s window")
S.now = S.now + 0.4
cmd = mkcmd(1)
E.steer(cmd)
assert(not cmd.taps, "counterspell: parried 0.5 s early with the default 0.4 s Hit Buffer")
S.now = S.now + 0.2
cmd = mkcmd(1)
E.steer(cmd)
assert(cmd.taps == 1 and cmd.tapped == 4398046511104 and cmd.calls[1] == "release1",
  "counterspell: parry not tapped 0.3 s before the hit with the attack let go")
E.update()
assert(S.dodge == p, "counterspell: replanned while the parry is up")
-- the parry didn't come up (your own cast held it back): tapped again 0.2 s on, not sooner. In a match
-- its modifier showed 0.14-0.21 s after the tap, and a spare tap fired a second parry (2026-11-18)
cmd = mkcmd(0)
E.steer(cmd)
assert(not cmd.taps, "counterspell: tapped again in the same instant")
S.now = S.now + 0.05
cmd = mkcmd(0)
E.steer(cmd)
assert(not cmd.taps, "counterspell: tapped again 0.05 s on, before its modifier could show")
S.now = S.now + 0.16 -- 0.21 s on: 0.05 + 0.15 falls a hair under 0.2
cmd = mkcmd(0)
E.steer(cmd)
assert(cmd.taps == 1, "counterspell: a parry that didn't come up not tapped again")
-- up now: no more taps
local no_mods = S.me.get_modifiers
S.me.get_modifiers = function() return { { get_name = function() return "citadel_ability_melee_parry/modifier_citadel_parry" end } } end
S.now = S.now + 0.05
cmd = mkcmd(0)
E.steer(cmd)
assert(not cmd.taps, "counterspell: parried twice")
S.me.get_modifiers = no_mods
cs_ready = false
p = plan(blast(276, 0.9))
assert(p.mode == "none" and p.why:find("Counterspell on cooldown", 1, true), "counterspell: used on cooldown")
cs_ready = true
-- Tuning: a 0.1 s Hit Buffer waits for it, and a 0.3 s Reaction Time doesn't call 0.12 s too late
nums.sp_react, nums.sp_parry_lead = 0.3, 0.1
p = plan(blast(276, 0.4))
cmd = mkcmd(0)
E.steer(cmd)
assert(p.mode == "counterspell" and not cmd.taps, "tuning: parried 0.4 s early with a 0.1 s Hit Buffer")
p = plan(blast(276, 0.12))
assert(p.mode == "counterspell", "tuning: 0.12 s called too late to parry under a 0.3 s Reaction Time, got " .. p.mode)
-- a shot seen 0.03 s off (Charged Shot): still parried, as the parry can be up that fast and a miss
-- costs Counterspell nothing
assert(plan(blast(276, 0.03)).mode == "counterspell", "counterspell: not tried 0.03 s before the hit")
-- an area that has gone off already (a landed missile's ring, kept a moment) is no hit to time: the
-- blast still to come is parried. Its past time taken as the soonest, that one read "too late to parry"
do
  local two = blast(276, 0.9)
  two[2] = { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 5000 - 0.2 }
  assert(plan(two).mode == "counterspell", "counterspell: a blast 0.9 s off not parried with a spent area on you too")
end
-- with Counterspell ready, a dash that gets out at all goes first, however little it has to spare:
-- at Charged Shot's max range 6 of 6 such dashes got out (0.00-0.07 s to spare), and a parry rule for
-- them only stopped dashes that would have worked
local out = plan(blast(118, 0.8)).dash.time
p = plan(blast(118, out + 0.01))
assert(p.mode == "dash", "dash first: parried where a dash gets out with 0.01 s to spare, got " .. tostring(p.mode))
-- and the dash, once tapped, is not called failing as it begins: its reaction time is spent.
-- 0.06 s to spare and checked 0.08 s in, it read as failing with that time counted again, and was parried
p = plan(blast(118, out + 0.06))
assert(p.mode == "dash", "slack: the dash under test not chosen, got " .. tostring(p.mode))
local c1 = mkcmd(0)
E.steer(c1)
E.steer(mkcmd(c1.down))
assert(p.dashed, "slack: the dash under test not tapped")
S.now = S.now + 0.08
E.update()
assert(S.dodge == p and p.mode == "dash", "slack: a dash on its way called failing 0.08 s in and parried")
nums.sp_react, nums.sp_parry_lead = nil, nil
-- in a real game the item's own cooldown says it: HERO_LIB.is_ability_in_cd, or its execute state
local real_in_cd = HERO_LIB.is_ability_in_cd
HERO_LIB.is_ability_in_cd = function(ab) return ab == counterspell end
assert(plan(blast(276, 0.9)).mode == "none", "counterspell: used while is_ability_in_cd says it is down")
HERO_LIB.is_ability_in_cd = real_in_cd
Enum.AbilityExecuteState = { READY = 0, COOLDOWN = 2, PASSIVE = 3 }
counterspell.can_be_executed = function() return 2 end
assert(plan(blast(276, 0.9)).mode == "none", "counterspell: used while its execute state says COOLDOWN")
counterspell.can_be_executed = function() return 3 end -- passive, off cooldown
assert(plan(blast(276, 0.9)).mode == "counterspell", "counterspell: a ready passive item taken for down")
-- an item that answers nothing (a sandbox session, 2026-11-12): down for 23 s from its last block
do
  local in_cd, ready = HERO_LIB.is_ability_in_cd, HERO_LIB.is_ability_ready
  HERO_LIB.is_ability_in_cd, HERO_LIB.is_ability_ready = function() error("no") end, function() error("no") end
  counterspell.can_be_executed = nil
  S.counter_blocked = S.now - 5
  assert(plan(blast(276, 0.9)).mode == "none", "counterspell: used 5 s after its block, the item answering nothing")
  S.counter_blocked = S.now - 30
  assert(plan(blast(276, 0.9)).mode == "counterspell", "counterspell: held down 30 s after its block")
  HERO_LIB.is_ability_in_cd, HERO_LIB.is_ability_ready, S.counter_blocked = in_cd, ready, nil
  counterspell.can_be_executed = function() return 3 end
end
counterspell.can_be_executed, Enum.AbilityExecuteState = nil, nil
-- an area that stays after it hits (`lingers`, Singularity): its parry goes 0.1 s before the hit,
-- not Hit Buffer's 0.4, and until then you walk away from it, as the parry roots you after
local ring = blast(276, 0.19)[1]
ring.lingers = true
p = plan({ ring })
assert(p.mode == "counterspell" and p.lead == 0.1 and p.path, "lingers: no walk before a later parry, got " .. tostring(p.mode))
cmd = mkcmd(0)
E.steer(cmd)
assert(not cmd.taps and cmd.down ~= 0, "lingers: parried at once, or not walked away first")
S.now = S.now + 0.1
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(cmd.taps == 1 and cmd.tapped == 4398046511104, "lingers: parry not tapped 0.1 s before the hit")
-- and no dash is tapped while the parry roots you (0.42 s from its tap); from then it goes
p = plan(blast(118, 0.45))
S.parry = { from = S.now - 0.2, to = S.now + 0.6 }
local taps = 0
for _ = 1, 3 do
  cmd = mkcmd(cmd.down)
  E.steer(cmd)
  taps = taps + (cmd.taps or 0)
end
assert(taps == 0, "rooted: dash tapped 0.2 s into a parry, where none ever went")
S.now = S.now + 0.25
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(cmd.taps == 1, "rooted: dash not tapped 0.45 s into the parry")
S.parry = nil
-- a root lands on a dash already planned: not tapped until it lets go
S.dodge, S.now = nil, S.now + 5
p = plan(blast(118, 0.45))
assert(p.mode == "dash", "root on a planned dash: no dash to test with, got " .. tostring(p.mode))
local unrooted = S.me.get_modifiers
S.me.get_modifiers = function() return { { get_name = function() return "ability_bookworm_aoemagic/areamodifier/root" end } } end
taps = 0
for _ = 1, 3 do
  cmd = mkcmd(cmd.down)
  E.steer(cmd)
  taps = taps + (cmd.taps or 0)
end
assert(taps == 0, "root on a planned dash: dash tapped while rooted")
S.me.get_modifiers = unrooted
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(cmd.taps == 1, "root on a planned dash: not tapped once the root let go")
S.dodge, S.now = nil, S.now + 5
-- Apollo lets go of a charge whose lane you stand in: its stab now lands in 0.08 s. The plan made
-- with no hit time doesn't wait out its timer, and with nothing else that fast it is parried at once
local stab = { kind = "lane", x = -3600, y = 0, z = 40, bx = -2400, by = 0, bz = 40, r = 63 }
p = plan({ stab })
assert(p.mode == "walk", "release: the charge's lane not walked out of, got " .. tostring(p.mode))
stab.at = S.now + 0.08
E.update()
p = S.dodge
assert(p.mode == "counterspell", "release: a plan with no hit time waited out its timer, got " .. tostring(p.mode))
cmd = mkcmd(0)
E.steer(cmd)
assert(cmd.taps == 1 and cmd.tapped == 4398046511104, "release: the stab not parried at once")
-- he lets go on you mid-dash: a dash that is out in time runs its course, one that isn't gives way
-- to the parry (it ran on, 0.5 m off his aim, and the stab took 65)
stab.at, stab.urgent = nil, true
p = plan({ stab })
cmd = mkcmd(0)
E.steer(cmd)
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(p.mode == "dash" and cmd.taps == 1, "release: no dash out of the urgent lane to test with")
stab.at, stab.urgent = S.now + 2, nil
E.update()
assert(S.dodge == p and p.mode == "dash", "release: a dash that is out in time given up")
stab.at = S.now + 0.08
E.update()
cmd = mkcmd(0)
E.steer(cmd)
assert(S.dodge == p and cmd.taps == 1 and cmd.tapped == 4398046511104, "release: not parried mid-dash")
-- mid-dash Counterspell when the danger clears before the parry fires: plan clears, no phantom parry
S.dodge, S.parry, S.now = nil, nil, S.now + 5
stab.at, stab.urgent = nil, true
p = plan({ stab })
cmd = mkcmd(0)
E.steer(cmd)
cmd = mkcmd(cmd.down)
E.steer(cmd)
assert(p.mode == "dash" and cmd.taps == 1, "release: no dash for phantom parry test")
stab.at, stab.urgent = S.now + 0.08, nil
E.update()
assert(S.dodge == p and p.mode == "counterspell", "release: mid-dash did not switch to counterspell")
S.zones = {}
E.update()
cmd = mkcmd(0)
E.steer(cmd)
assert(S.dodge == nil and not cmd.taps, "release: mid-dash counterspell parried after the danger cleared")

-- and in the simulator: a 6 m blast on a 0.9 s fuse, out of reach of walking and dashing, parried
local SIM = require("sim.handlers")
local blast6 = { id = "test_blast6", name = "Test Blast", motion = "arc", radius = 6.5, duration = 0.9, gravity_scale = 0 }
ui.sp_sim.on = true
local countered = SIM.score.countered
S.sims, S.dodge, S.parry = { SIM.cast(S.me:get_origin(), blast6) }, nil, nil
for _ = 1, 120 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  S.zones = {}
  for _, r in ipairs(S.sims) do D.draw_sim(r) end
  E.steer(mkcmd(0))
  if #S.sims == 0 then break end
end
ui.sp_sim.on = false
assert(SIM.score.countered == countered + 1, "sim: the parried blast not scored countered")
-- the simulated block holds Counterspell down for the item's 23 s, as a real block would
assert(S.counter_until and math.abs(S.counter_until - S.now - 23) < 0.1, "sim: the block didn't put Counterspell on cooldown")
p = plan(blast(276, 0.9))
assert(p.mode == "none" and p.why:find("on cooldown (simulated)", 1, true), "sim: Counterspell used again inside its cooldown")
S.counter_until = nil
-- Exploding Uppercut 0.3 s out: no walk or dash makes it, so it is parried, planned with the whole
-- wind-up to spare (drawn only from the fist's 0.2 s it left 0.07 s)
local cut = by_id["bebop_exploding_uppercut"]
countered = SIM.score.countered
ui.sp_sim.on = true
S.sims, S.dodge, S.parry = { SIM.cast(S.me:get_origin(), cut) }, nil, nil
local warned
for _ = 1, 60 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  warned = warned or S.dodge and S.dodge.t
  S.zones = {}
  for _, r in ipairs(S.sims) do D.draw_sim(r) end
  E.steer(mkcmd(0))
  if #S.sims == 0 then break end
end
ui.sp_sim.on = false
assert(warned and warned > 0.2, "sim: Exploding Uppercut seen " .. tostring(warned) .. " s before the hit, wanted its 0.3 s")
assert(SIM.score.countered == countered + 1, "sim: Exploding Uppercut not parried")
S.counter_until = nil
-- Counterspell is the last resort: a lunge lane 0.6 s out with 1 m to walk out of is walked, ready or not
p = plan({ { kind = "lane", x = -3600, y = 0, z = 40, bx = -2400, by = 0, bz = 40, r = 30, px = -3600, py = 0,
             speed = 2200, delay = 0.33 } })
assert(p.mode == "walk", "last resort: Counterspell before walking, got " .. p.mode)
-- a spell cast at you: never walked or dashed from, parried with Counterspell; with it down, nothing
-- is sent and your own keys stay yours
local cast = { { kind = "target", x = -3000, y = 0, z = 0, r = 20, at = 5000 + 0.6 } }
p = plan(cast)
assert(p.mode == "counterspell" and p.targeted and not p.goal, "target: not parried, got " .. tostring(p.mode))
cs_ready = false
p = plan(cast)
assert(p.mode == "none" and p.why:find("cast at you", 1, true), "target: walked or dashed, got " .. p.mode)
cmd = mkcmd(8)
E.steer(cmd)
assert(cmd.down == 8 and #cmd.calls == 0, "target: your W let go with nothing to escape to")
cs_ready = true
-- an area you stand in that hits before the cast does is escaped first: chained by Chain Gang, 2.8 s
-- from its pull, a 3 m blast is 2 s off. And two areas each by its own time: out of that blast and
-- of an 8 m wave round it that is at its edge 1 s later, where both held to the blast's 0.45 s fail
p = plan({ { kind = "target", x = -3000, y = 0, z = 0, r = 20, at = 5000 + 2.8 }, blast(118, 2)[1] })
assert(p.mode == "walk" and not p.targeted, "target: an area that hits first not escaped, got " .. tostring(p.mode))
-- with nothing to block the cast (Counterspell down), an area you stand in is still left, whether it
-- hits after the cast or has no hit time (a trap): held to the block, Evade stood in it. Ready, the
-- block still comes first
local slam = { kind = "target", x = -3000, y = 0, z = 0, r = 20, at = 5000 + 2.1 }
local trap = { kind = "circle", x = -3000, y = 0, z = 0, r = 118 }
p = plan({ slam, trap })
assert(p.mode == "counterspell" and p.targeted, "target: a block that is ready not kept first, got " .. tostring(p.mode))
cs_ready = false
p = plan({ slam, trap })
assert(p.mode == "walk" and not p.targeted, "target: a trap under an unblockable cast not left, got " .. tostring(p.mode))
p = plan({ slam, blast(118, 2.5)[1] })
assert(p.mode == "walk" and not p.targeted, "target: a later blast under an unblockable cast not left, got " .. tostring(p.mode))
cs_ready = true
local ring ={ kind = "circle", x = -3000, y = 0, z = 0, r = 315, at = 5000 + 1.45, grow = 315 / 1 }
EStatsType = { EGroundDashDistanceInMeters = 91, EGroundDashDuration = 92 }
S.me.get_scaling_stat = function(_, id) return id == 91 and 10 or id == 92 and 0.68 or nil end
p = plan({ blast(118, 0.45)[1], ring })
assert(p.mode == "dash" and off(p.dash) >= 315 + 39, "wave: not dashed out of the blast and its wave, got " .. tostring(p.mode))
ring.grow, ring.at = nil, 5000 + 0.45
p = plan({ blast(118, 0.45)[1], ring })
assert(p.mode ~= "dash" and p.mode ~= "walk", "wave: out of 8 m in 0.45 s, got " .. tostring(p.mode))
EStatsType, S.me.get_scaling_stat = nil, nil
-- and in the simulator: Close the Deal, 0.45 s from his telegraph, parried
countered = SIM.score.countered
ui.sp_sim.on = true
S.sims, S.dodge, S.parry = { SIM.cast(S.me:get_origin(), by_id["danny_close_the_deal"]) }, nil, nil
local told = S.now
for _ = 1, 90 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  S.zones = {}
  for _, r in ipairs(S.sims) do D.draw_sim(r) end
  E.steer(mkcmd(0))
  if #S.sims == 0 then break end
end
ui.sp_sim.on = false
assert(SIM.score.countered == countered + 1, "sim: Close the Deal not parried")
-- up before 0.47 s, the soonest a real grab landed after his telegraph (the parry takes ~0.04 s)
assert(S.parry.from - told < 0.47 - 0.05, ("sim: Close the Deal parried %.2f s after the telegraph"):format(S.parry.from - told))
S.counter_until = nil
-- with Item Cooldowns off, the simulator's block leaves Counterspell ready for the next test spell
switch_off.sp_sim_cd = true
S.sims, S.dodge, S.parry = { SIM.cast(S.me:get_origin(), by_id["ghost_soul_exchange"]) }, nil, nil
ui.sp_sim.on = true
for _ = 1, 30 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  S.zones = {}
  for _, r in ipairs(S.sims) do D.draw_sim(r) end
  E.steer(mkcmd(0))
  if #S.sims == 0 then break end
end
ui.sp_sim.on, switch_off.sp_sim_cd = false, nil
assert(SIM.score.countered == countered + 2 and not S.counter_until,
  "sim: Soul Exchange not parried, or Counterspell held down with Item Cooldowns off")
HERO_LIB.is_ability_ready, S.me.get_abilities = real_ready, nil

-- Evade Weights: an enemy guardian by the nearest way out sends you the other way; unticked, it doesn't.
-- Ringed by turret range, you are still walked out of the spell. A dash and a walk keep CFG.HERO_KEEP
-- from an enemy hero
hero_pos[1], hero_pos[2] = -3000, 0
local real_all, nt = entity_list.get_all, 0
local function hplan(r, t, units)
  entity_list.get_all = function() return units or {} end
  nt = nt + 1
  S.dodge, S.now, S.parry = nil, 6000 + nt, nil
  S.zones = { { kind = "circle", x = -3000, y = 0, z = 0, r = r, at = S.now + t } }
  E.update()
  return S.dodge
end
local function unit(x, y, class)
  local u = mkpawn(800 + nt, { x, y, 0 }, nil, { mods = {}, particles = {} })
  u.get_class_name = function() return class end
  return u
end
local function from(p, x, y) return math.sqrt((p.x - x) ^ 2 + (p.y - y) ^ 2) / UPM end
local base = hplan(200, 2).goal
local ux, uy = (base.x + 3000) / off(base), base.y / off(base) -- the way it goes with nothing about
local gx, gy = -3000 + ux * 15 * UPM, uy * 15 * UPM          -- a guardian 15 m out that way
-- 25.5 m of its 34 m range are kept out of: you are walked to its far side
p = hplan(200, 2, { unit(gx, gy, "C_NPC_TrooperBoss") })
assert(p.mode == "walk" and from(p.goal, gx, gy) >= 20, ("evade weights: walked to %.1f m from a guardian"):format(from(p.goal, gx, gy)))
turret_off.Guardians = true
p = hplan(200, 2, { unit(gx, gy, "C_NPC_TrooperBoss") })
assert(p.mode == "walk" and from(p.goal, gx, gy) < 15, "evade weights: an unticked guardian still avoided")
turret_off.Guardians = nil
-- an enemy guardian that is_same_team calls yours (it read an enemy guardian as an ally, 2026-11-15):
-- U.units places the turrets by m_iTeamNum, so it is still a hazard and not the way back
do
  local real_same = HERO_LIB.is_same_team
  HERO_LIB.is_same_team = function() return true end
  local bad = unit(gx, gy, "C_NPC_TrooperBoss")
  bad.m_iTeamNum, S.me.m_iTeamNum = 3, 2
  p = hplan(200, 2, { bad })
  assert(p.mode == "walk" and from(p.goal, gx, gy) >= 20,
    ("evade weights: a guardian is_same_team calls yours was treated as an ally, walked to %.1f m from it")
      :format(from(p.goal, gx, gy)))
  HERO_LIB.is_same_team, S.me.m_iTeamNum = real_same, nil
end
-- a walker right on you, the 18 m kept from it past where the search gets to: still out of the spell
p = hplan(200, 2, { unit(-3000, 0, "C_NPC_Boss_Tier2") })
assert(p.mode == "walk" and off(p.goal) >= 200, "evade weights: not walked out of the spell inside a walker's range")
-- 4 m kept from enemy heroes (CFG.HERO_KEEP): an enemy hero 8 m out the usual way; the walk ends 4 m or more from him
U.CFG.HERO_KEEP = 4
local hx, hy = -3000 + ux * 8 * UPM, uy * 8 * UPM
p = hplan(200, 2, { unit(hx, hy, "C_CitadelPlayerPawn") })
assert(p.mode == "walk" and from(p.goal, hx, hy) >= 4, ("evade weights: walked to %.1f m from an enemy hero"):format(from(p.goal, hx, hy)))
-- and the dash: one that would end by him goes another way
local d0 = hplan(118, 0.45).dash
p = hplan(118, 0.45, { unit(d0.x, d0.y, "C_CitadelPlayerPawn") })
assert(p.mode == "dash" and from(p.dash, d0.x, d0.y) >= 4, "evade weights: dashed to an enemy hero")
-- Aggressive Dodge: an enemy hero 10 m behind the usual way out, a guardian behind him. Not held, the
-- dodge keeps away from both; held, it ends nearer him than it would, turret or not
local ex, ey = -3000 - ux * 10 * UPM, -uy * 10 * UPM
local foes = function() return { unit(ex, ey, "C_CitadelPlayerPawn"), unit(-3000 - ux * 15 * UPM, -uy * 15 * UPM, "C_NPC_TrooperBoss") } end
p = hplan(200, 2, foes())
local calm = from(p.goal, ex, ey)
ui.sp_aggro.down = true
p = hplan(200, 2, foes())
assert(p.mode == "walk" and from(p.goal, ex, ey) < calm - 5,
  ("aggressive dodge: ends %.1f m from the enemy hero, %.1f m not held"):format(from(p.goal, ex, ey), calm))
assert(from(p.goal, ex, ey) >= 2.5, ("aggressive dodge: ends %.1f m from the enemy hero, on top of him"):format(from(p.goal, ex, ey)))
-- and a dash out goes his way too
local dd = hplan(118, 0.5, foes()).dash
ui.sp_aggro.down = false
local dc = hplan(118, 0.5, foes()).dash
assert(dd and dc and from(dd, ex, ey) < from(dc, ex, ey) - 3,
  ("aggressive dodge: the dash ends %.1f m from the enemy hero, %.1f m not held"):format(from(dd, ex, ey), from(dc, ex, ey)))
-- Out of sight: an enemy hero 20 m out the usual way sees every spot but those 2 m or more the other
-- side of you (behind a wall, say): the walk ends there, though further; Aggressive Dodge held, it doesn't
do
  local real_line = trace.line
  local function behind(v) return (v.x + 3000) * ux + v.y * uy < -2 * UPM end
  trace.line = function(a, b, w, x, as, os, g, keep)
    if keep and keep() == false and behind(b) then return { fraction = 0.5 } end -- the sight trace: walls only
    return real_line(a, b)
  end
  local spy = function() return { unit(-3000 + ux * 20 * UPM, uy * 20 * UPM, "C_CitadelPlayerPawn") } end
  p = hplan(120, 2, spy())
  assert(p.mode == "walk" and behind(p.goal), "out of sight: the walk ended in an enemy hero's sight")
  p = hplan(118, 0.5, spy()) -- and the dash: of its 8 ways, one ending out of his sight
  assert(p.mode == "dash" and behind(p.dash), "out of sight: the dash ended in an enemy hero's sight")
  -- Cover against Team: an ally hero 12 m out the usual way too, in his sight. The walk ends 6 m
  -- nearer the ally in the open, for 6 m of cover and some 6 m of Retreat: cover. With Cover and
  -- Retreat at 0 it ends by the ally, no nearer than 5 m; with all three at 0, the nearest way out
  local real_same, mate = HERO_LIB.is_same_team, unit(-3000 + ux * 12 * UPM, uy * 12 * UPM, "C_CitadelPlayerPawn")
  HERO_LIB.is_same_team = function(_, e) return e == mate end
  local both = { spy()[1], mate }
  p = hplan(120, 2, both)
  assert(behind(p.goal), "spot score: Team alone beat Cover and Retreat together")
  nums.sp_cover, nums.sp_retreat = 0, 0
  p = hplan(120, 2, both)
  local d = from(p.goal, mate:get_origin().x, mate:get_origin().y)
  assert(not behind(p.goal) and d >= 4.5 and d < 8, ("spot score: Team alone ended %.1f m from the ally hero"):format(d))
  nums.sp_team = 0
  local plain = hplan(120, 2).goal
  p = hplan(120, 2, both)
  assert(p.goal.x == plain.x and p.goal.y == plain.y, "spot score: with every weight at 0 the walk still turned")
  nums.sp_cover, nums.sp_retreat, nums.sp_team, HERO_LIB.is_same_team = 0.5, 0.3, 0.3, real_same
  ui.sp_aggro.down = true
  p = hplan(120, 2, spy())
  assert(p.goal and not behind(p.goal), "out of sight: Aggressive Dodge held, the walk still went for cover")
  ui.sp_aggro.down = false
  trace.line = real_line
  print("OK: Out of sight: a way out hidden from enemy heroes comes first; not while Aggressive Dodge is held")
end
-- No dash into a wall: a wall across the usual dash's way, 30% or 80% along it: the dash goes another
-- way, its full length
do
  local real_line = trace.line
  local d0 = hplan(118, 0.5).dash
  local len0 = from(d0, -3000, 0)
  local vx, vy = (d0.x + 3000) / (len0 * UPM), d0.y / (len0 * UPM)
  for _, cut in ipairs({ 0.3, 0.8 }) do
    trace.line = function(a, b)
      local dx, dy = b.x - a.x, b.y - a.y
      local l = math.sqrt(dx * dx + dy * dy)
      if l > 100 and (dx * vx + dy * vy) / l > 0.9 then return { fraction = cut } end -- a dash's trace that way
      return real_line(a, b)
    end
    p = hplan(118, 0.5)
    assert(p.mode == "dash" and from(p.dash, d0.x, d0.y) > 1 and math.abs(from(p.dash, -3000, 0) - len0) < 0.01,
      ("dash: a wall %d%% along it, dashed %.1f m at it"):format(cut * 100, p.dash and from(p.dash, -3000, 0) or -1))
  end
  trace.line = real_line
  print("OK: No dash into a wall: one a wall cuts short gives way to one that runs its length")
end
-- Toward your walker: one 10 m behind the usual way out turns the walk and the dash its way, and so
-- do an ally hero (Team) and your Patron or guardian (Retreat: the way back)
do
  local yours, real_same = {}, HERO_LIB.is_same_team
  HERO_LIB.is_same_team = function(_, e) return yours[e] == true end
  local ax, ay = -3000 - ux * 10 * UPM, -uy * 10 * UPM
  local function friend(class)
    local u = unit(ax, ay, class)
    yours[u] = true
    return u
  end
  local alone = from(hplan(200, 2).goal, ax, ay)
  for _, class in ipairs({ "C_NPC_Boss_Tier2", "C_CitadelPlayerPawn", "C_NPC_Boss_Tier3" }) do
    p = hplan(200, 2, { friend(class) })
    assert(p.mode == "walk" and from(p.goal, ax, ay) < alone - 5,
      ("toward your walker: the walk ends %.1f m from your %s, %.1f m without it"):format(from(p.goal, ax, ay), class, alone))
  end
  local da = hplan(118, 0.5, { friend("C_NPC_Boss_Tier2") }).dash
  -- a 5 m dash at it 10 m off ends 5 m from it; any of the other 7 ends 7.4 m or more
  assert(da and from(da, ax, ay) < 5.5, ("toward your walker: the dash ends %.1f m from it"):format(da and from(da, ax, ay) or -1))
  -- A dash out with under 0.12 s to spare isn't the weights' to pick. A blast centred 30 units toward
  -- the walker: the dash at it is out in 0.39 s, the ones across in 0.35 s, those away sooner. Hit in
  -- 0.55 s, the weights take the one at the walker; in 0.48 s (0.09 s to spare), one with time to spare
  local function shifted(t)
    entity_list.get_all = function() return { friend("C_NPC_Boss_Tier2") } end
    nt = nt + 1
    S.dodge, S.now, S.parry = nil, 6000 + nt, nil
    S.zones = { { kind = "circle", x = -3000 - ux * 30, y = -uy * 30, z = 0, r = 118, at = S.now + t } }
    E.update()
    return S.dodge
  end
  p = shifted(0.55)
  assert(p.mode == "dash" and from(p.dash, ax, ay) < 5.5, "dash slack: with time to spare, the dash didn't go toward your walker")
  p = shifted(0.48)
  assert(p.mode == "dash" and from(p.dash, ax, ay) > 6 and p.dash.time <= 0.48 - 0.12,
    ("dash slack: took a dash out in %.2f s for a hit in 0.48 s, for its place"):format(p.dash and p.dash.time or -1))
  -- your guardian there too, as the way back (Retreat). Not one 5 m off (you are at it), nor one
  -- ahead of you, further from your Patron than you are: then the Patron, 100 m behind, is the way back
  p = hplan(200, 2, { friend("C_NPC_TrooperBoss") })
  assert(from(p.goal, ax, ay) < alone - 5, "way back: your guardian 10 m behind didn't turn the dodge")
  local function post(m, class)
    local u = unit(-3000 + ux * m * UPM, uy * m * UPM, class or "C_NPC_TrooperBoss")
    yours[u] = true
    return u
  end
  p = hplan(200, 2, { post(5) })
  assert(math.abs(from(p.goal, ax, ay) - alone) < 0.01, "way back: your guardian 5 m off turned the dodge")
  p = hplan(200, 2, { post(20), post(-100, "C_NPC_Boss_Tier3") })
  assert(from(p.goal, ax, ay) < alone - 5, "way back: your guardian ahead of you taken for the way back, not your Patron")
  -- an enemy hero between you and your guardian, 5 m off: the way back is still your guardian, past
  -- him, not away from him (a dash went at his guardian for it, 2026-11-17)
  p = hplan(200, 2, { friend("C_NPC_TrooperBoss"), unit(-3000 - ux * 5 * UPM, -uy * 5 * UPM, "C_CitadelPlayerPawn") })
  assert(from(p.goal, ax, ay) < alone - 5, "way back: an enemy hero between you and your guardian turned the dodge from it")
  HERO_LIB.is_same_team = real_same
  print("OK: Toward your walker, an ally hero or the way back: your nearest guardian or walker behind you, else your Patron")
end
-- the minimap's marker of a trooper is no unit: only the trooper itself is listed
entity_list.get_all = function() return { unit(0, 0, "CCitadelTrooperMinimap"), unit(0, 0, "C_NPC_Trooper") } end
S.now = S.now + 1
local us = U.units()
assert(#us == 1 and us[1].kind == "trooper", "units: a minimap marker taken for a unit")
print("OK: units are asked for by exact class: a minimap marker is no trooper")
U.CFG.HERO_KEEP, entity_list.get_all = 0, real_all
print("OK: Evade Weights: round an enemy turret or hero when there's a way; with none, out of the spell anyway")
print("OK: Aggressive Dodge: held, the walk and dash out end toward the nearest enemy hero, turrets or not")

-- Ties go your way: you run 1 m south in 0.12 s, then a blast 1 m south of you: the shortest way out
-- is north, and you still turn back to it. A blast right on you, equal all round: you go the way you
-- run (west), not the first way the search tries (east)
local function running(dx, dy, cy)
  S.zones, S.dodge, S.rt = {}, nil, S.rt + 5
  hero_pos[1], hero_pos[2] = -3000 - dx * UPM, -dy * UPM
  E.update()
  S.rt, hero_pos[1], hero_pos[2] = S.rt + 0.12, -3000, 0
  nt = nt + 1
  S.dodge, S.now, S.parry = nil, 7000 + nt, nil
  S.zones = { { kind = "circle", x = -3000, y = cy * UPM, z = 0, r = 200, at = S.now + 3 } }
  E.update()
  return S.dodge
end
p = running(0, -1, -1)
assert(p.mode == "walk" and p.goal.y > 0, "ties: your run took you the long way out, not the shortest, north")
p = running(-1, 0, 0)
assert(p.mode == "walk" and p.goal.x < -3000 - 100, "ties: an equal tie broken against your run")
print("OK: the shortest way out, an equal tie broken the way you run")
-- Momentum: you run west at an enemy hero 20 m west: Retreat turns you back east; with Momentum
-- over Retreat, the dodge goes on west
entity_list.get_all = function() return { unit(-3000 - 20 * UPM, 0, "C_CitadelPlayerPawn") } end
nums.sp_momentum = 0
p = running(-1, 0, 0)
assert(p.goal.x > -3000, "momentum: at 0, Retreat didn't turn you back from the enemy hero")
nums.sp_momentum = 1
p = running(-1, 0, 0)
assert(p.goal.x < -3000, "momentum: at 1, Retreat at 0.3 still turned you back")
nums.sp_momentum, entity_list.get_all = 0.3, real_all
S.zones, S.dodge, S.rt = {}, nil, S.rt + 5 -- standing still from here: no run to go on
E.update()
print("OK: Evade Weights: Momentum keeps a dodge going the way you run")

-- Retreat when outnumbered: an ally hero 12 m out the usual way, enemy heroes 20 m out the same
-- way, Team at 0.5. Against one, Team wins (toward the ally); against four to your two, Retreat
-- counts double and wins (away from them)
do
  local function plan(units)
    entity_list.get_all = function() return units end
    nt = nt + 1
    S.dodge, S.now, S.parry = nil, 7000 + nt, nil
    S.zones = { { kind = "circle", x = -3000, y = 0, z = 0, r = 120, at = S.now + 2 } }
    E.update()
    return ((S.dodge.goal.x + 3000) * ux + S.dodge.goal.y * uy) / UPM -- m out the usual way
  end
  local real_same, mate = HERO_LIB.is_same_team, unit(-3000 + ux * 12 * UPM, uy * 12 * UPM, "C_CitadelPlayerPawn")
  HERO_LIB.is_same_team = function(_, e) return e == mate end
  local function fight(n)
    local us = { mate }
    for _ = 1, n do us[#us + 1] = unit(-3000 + ux * 20 * UPM, uy * 20 * UPM, "C_CitadelPlayerPawn") end
    return us
  end
  nums.sp_cover, nums.sp_team = 0, 0.5
  assert(plan(fight(1)) > 0, "outnumbered: one enemy hero, and Team at 0.5 lost to Retreat at 0.3")
  assert(plan(fight(4)) < 0, "outnumbered: four enemy heroes to your two, and Retreat didn't win")
  nums.sp_cover, nums.sp_team, HERO_LIB.is_same_team, entity_list.get_all = 0.5, 0.3, real_same, real_all
  print("OK: Evade Weights: Retreat counts more when enemy heroes outnumber your side")
end

-- a walk under way isn't stopped when the next search reads it as too late (it counts your reaction
-- time again): with no dash to give, the walk goes on rather than "no escape"
stamina = 0
S.zones, S.dodge, S.now, S.parry = { { kind = "circle", x = -3000, y = 0, z = 0, r = 200, at = 7001.1 } }, nil, 7000, nil
E.update()
local walk = S.dodge
assert(walk and walk.mode == "walk", "walk kept on: the first plan isn't a walk, got " .. tostring(walk and walk.mode))
S.now = 7000.2
E.update()
assert(S.dodge == walk and walk.mode == "walk", "walk kept on: a walk under way dropped for no escape")
stamina = 2
print("OK: a walk under way goes on when the next search reads it as too late")

-- A new map: the clock starts over. A parry and a dodge timed on the old clock don't hold the next
-- ones off, and the next scan is due at once
S.me.get_abilities = function() return { counterspell } end
HERO_LIB.is_ability_ready = function() return true end
p = plan(blast(276, 0.9)) -- at 5000
S.now = S.now + 0.8
cmd = mkcmd(0)
E.steer(cmd)
assert(cmd.taps == 1 and S.parry, "map restart: no parry on the old clock to start from")
U.tick(S.now)
S.next_scan, S.targeted = S.now + 1, { old = S.now }
U.tick(1)
assert(S.now == 1 and S.next_scan == 0 and next(S.targeted) == nil, "map restart: the old clock's scan time or marks kept")
S.zones, S.dodge = { { kind = "circle", x = -3000, y = 0, z = 0, r = 200, at = 3 } }, nil
E.update()
assert(S.dodge and S.dodge.mode == "walk" and not S.parry,
  "map restart: no walk on the new clock, got " .. tostring(S.dodge and S.dodge.mode))
S.zones, S.dodge = { { kind = "circle", x = -3000, y = 0, z = 0, r = 276, at = 1.9 } }, nil
E.update()
assert(S.dodge.mode == "counterspell", "map restart: no parry planned on the new clock, got " .. tostring(S.dodge.mode))
S.now = 1.8
cmd = mkcmd(0)
E.steer(cmd)
assert(cmd.taps == 1, "map restart: the parry held off by the old clock")
HERO_LIB.is_ability_ready, S.me.get_abilities, S.parry, S.dodge = real_ready, nil, nil, nil
print("OK: a map restart: scan, walk and parry go on with the clock started over")
print("OK: walk when walking makes it, dash when only a dash does, no input when neither does")
print("OK: Counterspell parries what no walk or dash escapes, Hit Buffer before the hit, once, not on cooldown")
print("OK: the guard lets go of your keys that walk you into an area, keeps the half along its edge")
end)()

-- ---- a shot's wind-up: Celeste charging Shining Wonder (AbilityCastDelay 0.75 s) ----
;(function()
local spell = by_id["celeste_shining_wonder"]
-- west of the wall the dodge tests put at x >= 120: a shot's wind-up lane stops at walls
local celeste, st = actor(300, -20000, 0, 0, "ability_unicorn_dazzlingorb", {})
local w = world(spell, celeste)
local function lanes()
  S.zones = {}
  step(w)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == "lane" then out[#out + 1] = z end end
  return out
end
-- the cast delay runs 0.75 s; her aim is +x. Half a second in, the lane runs +x from her, stops at
-- the 101.6 m range and says the orb leaves in a quarter second
st.cast = true
local l
for _ = 1, 30 do l = lanes()[1] or l end
assert(l, "wind-up: no lane while Shining Wonder charges")
assert(l.bx > l.x and math.abs(l.by - l.y) < 1 and math.abs((l.bx - l.x) / UPM - 101.6) < 0.1,
  ("wind-up: lane not 101.6 m along her aim (%.1f m)"):format((l.bx - l.x) / UPM))
assert(l.speed == 2000 and l.delay and math.abs(l.delay - 0.25) < 0.05,
  ("wind-up: orb leaves in %s s, wanted 0.25"):format(tostring(l.delay)))
-- once bullets from her have been seen, only those shots draw, but a wind-up has no shot yet
spell.bullet_owners = { [300] = true }
assert(#lanes() == 1, "wind-up: hidden behind her earlier bullets")
spell.bullet_owners = nil
-- the cast delay ends as the orb leaves: the wind-up lane goes with it
for _ = 1, 15 do lanes() end
st.cast = false
local left = lanes()
assert(#left == 0, "wind-up: lane still up after the orb left")
-- aimed at a wall 5 m off, the lane ends at the wall, not 22 m on through it
local near, nst = actor(301, 120 - 5 * UPM, 0, 0, "ability_unicorn_dazzlingorb", {})
w = world(spell, near)
nst.cast = true
l = nil
for _ = 1, 10 do l = lanes()[1] or l end
assert(l and math.abs(l.bx - 120) < 2, ("wind-up: lane ran past the wall to x %.0f"):format(l and l.bx or 0 / 0))
print("OK: a shot's wind-up draws its lane along the aim, timed to when it leaves, ends as it does, stops at walls")
end)()

-- ---- an enemy's wind-up told by a particle: Holliday's Spirit Lasso aim preview (0.5 s) ----
;(function()
local function lanes(w)
  S.zones = {}
  step(w)
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == "lane" then out[#out + 1] = z end end
  return out
end
-- her cast delay never reads: her aim preview starts the lane along her aim, timed to the throw
local spell = by_id["holliday_spirit_lasso"]
local holliday = actor(302, -20000, 0, 0, "ability_gravity_lasso", { AbilityCastRange = 20 })
local w = world(spell, holliday)
assert(#lanes(w) == 0, "spirit lasso: a lane before her wind-up")
X.track_particle({ name = "particles/abilities/astro/astro_lasso_preview.vpcf", entity = holliday, index = 1400 })
local l
for _ = 1, 6 do l = lanes(w)[1] or l end
assert(l, "spirit lasso: no lane from her aim preview")
assert(l.bx > l.x and math.abs((l.bx - l.x) / UPM - 20) < 0.1, "spirit lasso: wind-up lane not 20 m along her aim")
assert(l.delay and math.abs(l.delay - (0.5 - 6 / 60)) < 0.05, ("spirit lasso: throw in %s s, wanted ~0.4"):format(tostring(l.delay)))
-- past the wind-up it is thrown: its own bullet's lane takes over
for _ = 1, 30 do lanes(w) end
assert(#lanes(w) == 0, "spirit lasso: wind-up lane still up after the throw")
print("OK: an enemy's Spirit Lasso wind-up, told by her aim preview, draws its lane timed to the throw")
end)()

-- ---- Leaping Slash: a wind-up seen (your own Calico's) adds what's left of its 0.1 s; the simulator
-- casts it as the move it is; the animation logger names an enemy's clip once ----
;(function()
local spell = by_id["calico_leaping_slash"]
local calico, st = actor(310, -15000, 0, 0, "ability_nano_dash", { AbilityCastRange = 9, SlashRadius = 4 })
local w = world(spell, calico)
st.cast = true
S.zones = {}
step(w)
S.zones = {}
step(w)
local lane
for _, z in ipairs(S.zones) do if z.kind == "lane" then lane = z end end
assert(lane and lane.delay and math.abs(lane.delay - (0.1 - 1 / 60)) < 0.01,
  ("leaping slash: wind-up left %s s, wanted ~0.083"):format(tostring(lane and lane.delay)))

local SIM = require("sim.handlers")
hero_pos[1], hero_pos[2] = -3000, 0
S.me = mkpawn(950, hero_pos, nil, { mods = {}, particles = {} })
local o = S.me:get_origin()
for _ = 1, 20 do
  local r = SIM.cast(o, spell)
  local go = math.sqrt((r.dash_to.x - r.from.x) ^ 2 + (r.dash_to.y - r.from.y) ^ 2)
  local past = math.sqrt((r.slash.x - r.dash_to.x) ^ 2 + (r.slash.y - r.dash_to.y) ^ 2)
  assert(go <= 9 * UPM + 1 and math.abs(past - 1.5 * UPM) < 1 and math.abs(r.T - (0.1 + go / 2400)) < 1e-6,
    "sim: Leaping Slash not a 0.1 s wind-up, a dash of at most 9 m and a slash 1.5 m past it")
end

local logged, real_print = {}, print
print = function(line) logged[#logged + 1] = tostring(line) end
local enemy = mkpawn(311, { -2800, 0, 0 }, nil, { mods = {}, particles = {} })
X.track_animation(enemy, { name = "nano_dash_windup", duration = 0.3 })
X.track_animation(enemy, { name = "nano_dash_windup", duration = 0.3 })
print = real_print
assert(#logged == 1 and logged[1]:find("started nano_dash_windup, 0.30 s", 1, true),
  "animation log: not one line naming the clip (" .. #logged .. ")")
print("OK: Leaping Slash: timed by her dash, a seen wind-up adds its 0.1 s, simulated as the move; animations logged once")
end)()

-- ---- aimed landings: Seismic Impact comes down where Abrams aims; the spot is marked while the
-- flight is still held back ----
;(function()
HERO_LIB.is_on_ground = function(e) return e:get_origin().z < 1 end
local function circles()
  local out = {}
  for _, z in ipairs(S.zones) do if z.kind == "circle" then out[#out + 1] = z end end
  return out
end
-- Abrams up 600 u aiming 45 deg down along +x. On the leap and hover (his boosting modifier) nothing
-- is drawn; as he crashes (boosting_crash) the spot is where that aim meets the floor, 670 u on
-- from under his eyes: 9 m, reached at his 6000 u/s from where he is
local seismic = by_id["abrams_seismic_impact"]
local abrams, st, pos = actor(320, -20000, 0, 600, "citadel_ability_bull_leap", { ImpactRadius = 9 })
abrams.m_angEyeAngles = { pitch = 45, yaw = 0 }
st.mods = { mod("modifier_citadel_bull_leap_boosting") }
local w = world(seismic, abrams)
S.zones = {}
step(w)
assert(#circles() == 0, "aimed landing: drawn on Abrams' leap, before the crash")
st.mods = { mod("modifier_citadel_bull_leap_boosting_crash") }
w = world(seismic, abrams)
S.zones = {}
step(w)
local c = circles()
-- from 52 u above his feet, not his eyes: 652 u on. Timed by `dive_delay` from the modifier, not his distance
assert(#c == 1 and math.abs(c[1].x - (-20000 + 652)) < 3 and math.abs(c[1].y) < 1
  and math.abs(c[1].r - (9 + seismic.aim_pad) * UPM) < 1e-6 -- the dodge's ring: `aim_pad` past the 9 m drawn
  and c[1].at and math.abs(c[1].at - S.now - seismic.dive_delay) < 0.01,
  "aimed landing: Abrams' crash not marked where he aims from his feet, timed by its delay")
-- the spot is where he aimed as the crash began: his aim after that doesn't move it
abrams.m_angEyeAngles.pitch = 60
S.zones = {}
step(w)
c = circles()
assert(#c == 1 and math.abs(c[1].x - (-20000 + 652)) < 3, "aimed landing: the spot followed his aim after the crash began")
-- aiming flatter than 30 deg down he still crashes, 30 down: marked there, 652 / tan 30 on, not
-- left unmarked until he is on you (log 2026-11-23)
abrams.m_angEyeAngles.pitch = 10
st.mods = {}
w = world(seismic, abrams)
step(w)
st.mods = { mod("modifier_citadel_bull_leap_boosting_crash") }
w = world(seismic, abrams)
S.zones = {}
step(w)
c = circles()
assert(#c == 1 and math.abs(c[1].x - (-20000 + 652 / math.tan(math.rad(30)))) < 3 and math.abs(c[1].y) < 1,
  "aimed landing: a crash aimed flat not marked 30 deg down")
abrams.m_angEyeAngles.pitch, pos[3] = 45, 0 -- landed
S.zones = {}
step(w)
assert(#circles() == 0, "aimed landing: marked with him on the ground")

print("OK: aimed landings: Abrams' crash marked where he aims and timed, not his leap")

-- the simulator: nothing is drawn or dodged while Danny hovers, only his dive, timed. Abrams isn't
-- marked while he hovers either, only as he crashes, timed
local SIM = require("sim.handlers")
ui.sp_sim.on = true
hero_pos[1], hero_pos[2] = -3000, 0
S.me = mkpawn(950, hero_pos, nil, { mods = {}, particles = {} })
local r = SIM.cast(S.me:get_origin(), seismic)
assert(not r.aim_spot, "sim: Abrams marked while he rises")
S.sims, S.rt = { r }, S.rt + r.up + 0.01 -- just into his crash
SIM.update()
assert(r.aim_spot and r.aim_at and math.abs(r.aim_at - r.first - r.T) < 1e-6, "sim: Abrams' crash not marked and timed")
S.sims, S.rt = {}, S.rt - r.up - 0.01
r = SIM.cast(S.me:get_origin(), by_id["danny_chimera_mk1"])
r.up, r.T = 2.5, r.T - r.up + 2.5 -- a 2.5 s hover
S.sims, S.dodge, S.parry, S.counter_until = { r }, nil, nil, nil
local hovered, timed
for _ = 1, 300 do
  S.now, S.rt = S.now + 1 / 60, S.rt + 1 / 60
  SIM.update()
  E.update()
  S.zones = {}
  for _, z in ipairs(S.sims) do D.draw_sim(z) end
  for _, z in ipairs(S.zones) do
    if S.rt - r.t0 < r.up then hovered = true elseif z.at then timed = true end
  end
  if #S.sims == 0 then break end
end
assert(not hovered and timed, "sim: Danny's Chimera drawn while he hovered, or his dive not timed")
ui.sp_sim.on = false
print("OK: sim: Danny's Chimera drawn only as he dives, timed; Abrams marked only as he crashes")
end)()


-- Still Life from an enemy whose slots don't read (only the scan sees her channel), with the default
-- Dodge Interval: its ring stays up between scans, so the parry goes Hit Buffer before the stun. Held off
-- by a 0.1 s modifier check, the ring was off between scans and the parry went as the stun landed (2026-11-11)
;(function()
local spell = by_id["violet_still_life"]
local violet, st = actor(600, -200, -600, 0, nil, {}) -- an enemy's slot: unreadable
local w = world(spell, violet)
local item = { get_name = function() return "upgrade_counterspell" end,
               get_scaled_property = function(_, prop) return prop == "SpellParryDuration" and "0.8" or nil end }
local abilities, ready, mods = viewer.get_abilities, HERO_LIB.is_ability_ready, viewer.get_modifiers
viewer.get_abilities = function() return { item } end
HERO_LIB.is_ability_ready = function() return true end
nums.sp_dodge_gap = 0.25
S.dodge, S.parry, S.counter_until = nil, nil, nil
w.t = 5000
local t0, tapped, at = 5000.5, nil, nil
while w.t < t0 + 3 and not tapped do
  local now = w.t + 1 / 60
  local on = now >= t0 and now < t0 + 2.6
  st.mods = on and { mod("ability_artist_tether/self") } or {}
  viewer.get_modifiers = function() return on and { mod("ability_artist_tether/buildup") } or {} end
  step(w) -- the frame: scan, modifiers, projectiles
  E.update()
  S.zones = {} -- the drawing refills the zones, then the command is steered
  for _, r in pairs(S.list) do D.draw_entity(r, viewer) end
  for _, z in ipairs(S.zones) do if z.kind == "target" then at = z.at end end
  local cmd = mkcmd(0)
  E.steer(cmd)
  if cmd.taps then tapped = S.now end
end
viewer.get_abilities, HERO_LIB.is_ability_ready, viewer.get_modifiers = abilities, ready, mods
nums.sp_dodge_gap = 0
S.dodge, S.parry = nil, nil
local lead = U.CFG.DEFAULTS.sp_parry_lead
assert(tapped and at and at - tapped > lead - 0.05 and at - tapped <= lead + 1e-6,
  ("still life: parried %s s before the stun, want Hit Buffer (%s s)"):format(tapped and at and at - tapped, lead))
print("OK: Still Life from an enemy whose slots don't read: parried Hit Buffer before the stun")
end)()


-- A heavy melee is parried by its clips, with no Counterspell: 4 m off and aiming at you, he lunges
-- 0.45 s after his wind-up clip and lands 0.1 s into it (1 m to close at 10 m/s), so the parry goes
-- Hit Buffer before that. Aiming away, or too far to reach you, none
;(function()
-- `turn`: the frame he turns on, to `turn_yaw` (to you, if not given); `speed`: m/s he moves along +y
-- (away from you) through his lunge. Returns when the first tap went, and how many did
local function run(dist, yaw, clips, turn, turn_yaw, speed)
  local foe, _, pos = actor(700, 0, -600 + dist * 39.37, 0, nil, {})
  foe.m_angEyeAngles = { pitch = 0, yaw = yaw }
  S.me, S.dodge, S.parry, S.melee, S.now = viewer, nil, nil, nil, 6000
  local tapped, taps = nil, 0
  for i = 0, 60 do
    S.now = 6000 + i / 60
    if i == turn then foe.m_angEyeAngles = { pitch = 0, yaw = turn_yaw or -90 } end
    if clips[i] then X.track_animation(foe, { name = clips[i], duration = 0.5 }) end
    if speed and i > 27 then pos[2] = pos[2] + speed * 39.37 / 60 end
    local cmd = mkcmd(1) -- you hold attack: let go for the parry
    E.steer(cmd)
    if cmd.taps then
      tapped, taps = tapped or S.now - 6000, taps + 1
      assert(cmd.down & 1 == 0, "heavy melee: attack still held with the parry")
    end
  end
  S.melee = nil
  return tapped, taps
end
local t, n = run(5, -90, { [0] = "melee_start" })
-- 2 m to close: inside the 0.25 s lead already, so the parry goes as his lunge starts, 0.45 s after the clip
assert(t and math.abs(t - 0.45) < 0.02, ("heavy melee: parried %s s after the wind-up clip, want 0.45"):format(tostring(t)))
assert(n == 2, ("heavy melee: %d taps at a parry that never came up, want 2"):format(n))
-- within 4 m, 0.15 s before his lunge: a player's reaction to the wind-up, and in time for a swing that lands 0.1 s into it
t = run(2, -90, { [0] = "melee_start" })
assert(t and math.abs(t - 0.30) < 0.02, ("heavy melee 2 m off: parried %s s after the wind-up clip, want 0.30"):format(tostring(t)))
-- he turns off you: in his wind-up no parry goes, in his lunge the second tap doesn't
assert(not run(5, -90, { [0] = "melee_start" }, 20, 90), "a heavy melee turned away in its wind-up was parried")
assert(not run(2, -90, { [0] = "melee_start" }, 15, 90), "a heavy melee 2 m off turned away 0.25 s into its wind-up was parried")
t, n = run(2, -90, { [0] = "melee_start" }, 26, 90)
assert(t and n == 1, ("a heavy melee 2 m off turned away after the tap: %d taps, want the first alone"):format(n))
t, n = run(5, -90, { [0] = "melee_start" }, 30, 90)
assert(t and n == 1, ("a heavy melee turned away mid-lunge: %d taps, want the first alone"):format(n))
-- a swing at someone beside you: 35 deg off you at 6 m passes 3.4 m by
assert(not run(6, -55, { [0] = "melee_start" }), "a heavy melee aimed 3.4 m past you was parried")
assert(run(6, -75, { [0] = "melee_start" }), "a heavy melee aimed 1.6 m off you was not parried")
-- 8 m off he must close first: lunging at you he is parried, drawing off he is out of reach by then, and not
t = run(8, -90, { [0] = "melee_start" }, nil, nil, -15)
assert(t and t > 0.5, ("a lunge from 8 m: parried at %s, want once he has closed"):format(tostring(t)))
assert(not run(8, -90, { [0] = "melee_start" }, nil, nil, 15), "a heavy melee drawing off from you was parried")
-- 7.3 m off, on you only 0.33 s into his lunge: 0.07 s of it left, 4.3 m to close (4 of 4 never landed)
assert(not run(7.3, 90, { [0] = "melee_dash" }, 20), "a lunge with 0.07 s left and 4.3 m to close was parried")
t = run(7.8, 90, { [0] = "melee_dash" }, 10) -- on you 0.17 s in, 4.8 m to close: that one landed
assert(t and math.abs(t - 10 / 60) < 0.02, ("a lunge 7.8 m off with 0.23 s left: parried at %s, want 0.17"):format(tostring(t)))
t = run(4, -90, { [0] = "melee_dash" }) -- the wind-up never seen: timed from the lunge, already inside Hit Buffer
assert(t == 0, ("heavy melee from its lunge clip: parried %s s after it, want at once"):format(tostring(t)))
assert(not run(4, 90, { [0] = "melee_start" }), "heavy melee aimed away from you was parried")
assert(not run(15, -90, { [0] = "melee_start" }), "heavy melee 15 m off was parried")
assert(not run(4, -90, { [0] = "melee_quick_1" }), "a light melee was parried")
-- as the game plays one: its wind-up clip, then the quick clip 0.05 s on (2026-11-24)
assert(not run(4, -90, { [0] = "melee_start", [3] = "melee_quick_1" }), "a light melee after its melee_start was parried")
assert(not run(2, -90, { [0] = "melee_start", [3] = "melee_quick_1" }), "a light melee 2 m off was parried")
-- knocked down, nothing is tapped: a parry tapped then never comes up (2026-11-18)
local mods_was = viewer.get_modifiers
viewer.get_modifiers = function() return { { get_name = function() return "modifier_citadel_knockdown" end } } end
local stunned_tap = run(4, -90, { [0] = "melee_start" })
viewer.get_modifiers = mods_was
assert(not stunned_tap, "heavy melee: parry tapped while knocked down")
-- your parry on its cooldown: a tap brings nothing up, so none goes (4 melees landed after one, 2026-11-18)
local abs_was, in_cd_was = viewer.get_abilities, HERO_LIB.is_ability_in_cd
local parry_ab = { get_name = function() return "citadel_ability_melee_parry" end }
viewer.get_abilities = function() return { parry_ab } end
HERO_LIB.is_ability_in_cd = function(ab) return ab == parry_ab end
S.now = 5990 -- past the second an ability's place is kept
local cd_tap = run(4, -90, { [0] = "melee_start" })
HERO_LIB.is_ability_in_cd = function() return false end
local ready_tap, ready_n = run(4, -90, { [0] = "melee_start" })
viewer.get_abilities, HERO_LIB.is_ability_in_cd = abs_was, in_cd_was
assert(not cd_tap, "heavy melee: parry tapped on its cooldown")
assert(ready_tap and ready_n == 2, "heavy melee: not parried with the parry found and off its cooldown")
assert(not run(4, -90, { [0] = "melee_start", [3] = "melee_hit" }), "a heavy melee that already landed was parried")
ui.sp_melee.off.Heroes = true
assert(not run(4, -90, { [0] = "melee_start" }), "heavy melee parried with Heroes unticked in Auto Parry")
ui.sp_melee.off.Heroes = nil
ui.sp_melee.off.Guardians = true
assert(run(4, -90, { [0] = "melee_start" }), "heavy melee not parried with only Guardians unticked")
ui.sp_melee.off.Guardians = nil
-- Input Control: a parry ends your cast, so with Release Spells for Melee off none is tapped into one
local chan_was, delay_was, abs_cast = HERO_LIB.is_channeling_any_ability, HERO_LIB.is_ability_in_cast_delay, viewer.get_abilities
HERO_LIB.is_ability_in_cast_delay, viewer.get_abilities = function() return true end, function() return { {} } end
assert(not run(4, -90, { [0] = "melee_start" }), "heavy melee parried into your cast with Release Spells for Melee off")
ui.sp_release.v = 2 -- Release Spells is for spells: a melee has its own switch
assert(not run(4, -90, { [0] = "melee_start" }), "heavy melee parried into your cast on Release Spells' say")
ui.sp_release.v, ui.sp_melee_cast.v = 0, true
assert(run(4, -90, { [0] = "melee_start" }), "heavy melee not parried into your cast with Release Spells for Melee on")
HERO_LIB.is_ability_in_cast_delay, viewer.get_abilities = delay_was, abs_cast
HERO_LIB.is_channeling_any_ability = function() return true end -- a channel is never broken, the switch on or not
assert(not run(4, -90, { [0] = "melee_start" }), "heavy melee parried into your channel")
-- a channel the game's check misses is known by its modifier on you (Mo & Krill's Combo)
HERO_LIB.is_channeling_any_ability = function() return false end
local combo_mods = viewer.get_modifiers
viewer.get_modifiers = function() return { { get_name = function() return "ability_ult_combo/modifier_ult_combo_self" end } } end
local combo_tap = run(4, -90, { [0] = "melee_start" })
viewer.get_modifiers = combo_mods
assert(not combo_tap, "heavy melee parried into Combo, its modifier on you")
-- one with no modifier is asked of its ability (Bebop's Hyper Beam)
local beam, find_was, chan_ab = {}, U.find_ability, HERO_LIB.is_channeling_ability
U.find_ability = function(e, key) return key == "citadel_ability_bebop_laser_beam" and beam or find_was(e, key) end
HERO_LIB.is_channeling_ability = function(ab) return ab == beam end
local beam_tap = run(4, -90, { [0] = "melee_start" })
U.find_ability, HERO_LIB.is_channeling_ability = find_was, chan_ab
assert(not beam_tap, "heavy melee parried into Hyper Beam, its ability channeling")
assert(run(4, -90, { [0] = "melee_start" }), "heavy melee not parried with no channel on you")
ui.sp_melee_cast.v, HERO_LIB.is_channeling_any_ability = false, chan_was
-- Dodge Arc: he stands at +y of you
local real_utils = utils
local function look(yaw) utils = { get_camera_angles = function() return { pitch = 0, yaw = yaw } end } end
nums.sp_fov = 180
look(-90)
assert(not run(4, -90, { [0] = "melee_start" }), "heavy melee from behind parried with Dodge Arc 180")
look(90)
assert(run(4, -90, { [0] = "melee_start" }), "heavy melee in front not parried with Dodge Arc 180")
nums.sp_fov = 360
look(-90)
assert(run(4, -90, { [0] = "melee_start" }), "heavy melee from behind not parried with Dodge Arc 360")
utils = real_utils
print("OK: heavy melee: parried in its lunge, only when he can reach you, you stand in the lane he aims along and he is in the Dodge Arc")
end)()

-- A guardian's melee is parried by its wind-up sound: Swing lands 0.43 s after it, Slam 0.52 s, so
-- the parry goes Hit Buffer before. Not from too far, nor an allied guardian's, nor its other sounds
;(function()
local real_sound = sound
sound = { name = function(h) return h end } -- the hash is the name here
local function run(dist, snd, team)
  local g = mkproj(701, 0, -600 + dist * 39.37, 0, nil, "C_NPC_TrooperBoss")
  g.m_iTeamNum, viewer.m_iTeamNum = team or 3, 2
  S.me, S.dodge, S.parry, S.melee = viewer, nil, nil, nil
  local tapped
  for i = 0, 60 do
    S.now = 6000 + i / 60
    if i == 0 then X.track_sound({ source = g, soundevent_hash = snd }) end
    local cmd = mkcmd(1)
    E.steer(cmd)
    if cmd.taps and not tapped then
      tapped = S.now - 6000
      assert(cmd.down & 1 == 0, "guardian melee: attack still held with the parry")
    end
  end
  S.melee, viewer.m_iTeamNum = nil, nil
  return tapped
end
local lead = U.CFG.DEFAULTS.sp_parry_lead
for snd, hit in pairs({ ["Guardian.Tier1.Melee.Swing"] = 0.43, ["Guardian.Tier1.Melee.Slam"] = 0.52 }) do
  local t = run(4, snd)
  assert(t and math.abs(t - (hit - lead)) < 0.02, ("%s: parried %s s after it, want %s"):format(snd, tostring(t), hit - lead))
end
assert(not run(10, "Guardian.Tier1.Melee.Swing"), "a guardian's swing 10 m off was parried")
assert(not run(4, "Guardian.Tier1.Melee.Swing", 2), "an allied guardian's swing was parried")
assert(not run(4, "Guardian.Tier1.Activate"), "a guardian's other sound was parried")
ui.sp_melee.off.Guardians = true
assert(not run(4, "Guardian.Tier1.Melee.Swing"), "a guardian's swing parried with Guardians unticked in Auto Parry")
ui.sp_melee.off.Guardians = nil
ui.sp_melee.off.Heroes = true
assert(run(4, "Guardian.Tier1.Melee.Swing"), "a guardian's swing not parried with only Heroes unticked")
ui.sp_melee.off.Heroes = nil
sound = real_sound
print("OK: guardian melee: parried Hit Buffer before its hit, timed from its Swing or Slam sound")
end)()

-- Dispel Magic: which modifiers are debuffs, the stack rule, and when it is pressed
;(function() -- the semicolon: else it reads as a call of the block above
  local DP = require("dispel.handlers")
  local function lvl(name) local r = DP.find(name) return r and r[2] end
  assert(lvl("upgrade_target_stun/modifier_citadel_delayed_stun") == 3, "dispel: Knockdown's mark isn't level 3")
  assert(lvl("ability_werewolf_netshot/bonusdebuff") == 1 and lvl("ability_werewolf_netshot/debuff") == 3, "dispel: a modifier took another's row")
  assert(lvl("Ability_Necro_ZombieWall/zombiewall/debuff") == 3, "dispel: a nested modifier isn't found by the end of its path")
  assert(lvl("upgrade_containment/modifier_slow_base") == 3, "dispel: Slowing Hex (seen in a match, 2026-11-15) isn't dispelled at once")
  assert(lvl("ability_doorman_luggage_cart/drag") == 3 and not lvl("ability_doorman_luggage_cart/drag/luggage_drag_stomp_ignore_linger"), "dispel: Luggage Cart's drag isn't level 3, or its linger counts")
  assert(lvl("modifier_escalating_exposure_tech_armor_debuff") == 1, "dispel: a modifier with no ability in front isn't found")
  assert(not lvl("upgrade_toxic_bullets/modifier_item_bleeding_bullets_active/modifier_citadel_base_buildup"), "dispel: a buildup counts as its debuff")
  assert(not lvl("upgrade_target_stun/modifier_intrinsic_base") and not lvl("modifier_citadel_knockdown"), "dispel: a stun or your own item counts as a debuff")
  assert(DP.maxed(5, 5, 5) and not DP.maxed(4, 5, 5) and DP.maxed(4, nil, 4), "dispel: max stacks misread")
  assert(DP.maxed(6, 6, 5) and not DP.maxed(5, 6, 5), "dispel: the modifier's own max doesn't come before the table's")
  assert(not DP.maxed(nil, nil, 5) and not DP.maxed(3, nil, true), "dispel: unreadable stacks count as max")
  assert(DP.decide({ 3 }), "dispel: a level 3 isn't dispelled at once")
  assert(not DP.decide({ 2 }) and not DP.decide({ 2, 1 }) and not DP.decide({ 1, 1, 1 }), "dispel: wasted on a few low debuffs")
  assert(DP.decide({ 2, 2 }) and DP.decide({ 2, 1, 1 }) and DP.decide({ 1, 1, 1, 1 }), "dispel: not used on enough low debuffs")
  assert(DP.decide({ 2 }, true) and DP.decide({ 1, 1 }, true) and not DP.decide({ 1 }, true), "dispel: low health doesn't lower the bar to 2 points")
  assert(DP.score({ 3 }) > DP.score({ 2, 2, 2, 1 }) and DP.score({ 3, 1 }) > DP.score({ 3 }) and DP.score({ 2, 2 }) > DP.score({ 2, 1 }),
    "dispel: the hero with the most dangerous debuffs doesn't come first")
  -- Divine Barrier at a debuffed ally who already wears a barrier: pressed and still confirmed with clicks
  local function mod(name) return { get_name = function() return name end, get_remaining_duration = function() return 0 end } end
  local function pawn(h, x, mods, items)
    local p = { m_angEyeAngles = { pitch = 0, yaw = 0 } }
    for k, v in pairs({ valid = true, is_alive = true, is_dormant = false, has_any_modifier_state = false }) do p[k] = function() return v end end
    p.get_handle, p.get_origin, p.get_modifiers = function() return h end, function() return Vector(x, 0, 0) end, function() return mods end
    p.get_ability_by_slot = function() return nil end
    p.get_abilities = function() return items end
    return p
  end
  local barrier = { get_name = function() return "upgrade_divine_barrier" end }
  local me = pawn(9901, 0, {}, { barrier })
  local ally = pawn(9902, 500, { mod("upgrade_target_stun/modifier_citadel_delayed_stun"), mod("upgrade_divine_barrier/modifier_divine_barrier") }, {})
  local was_me, was_lib, was_by_class = S.me, HERO_LIB, entity_list.by_class_name
  local presses, clicks = 0, 0
  HERO_LIB = { is_same_team = function() return true end, get_health_percent = function() return 1 end, get_hero_id = function() return 1 end,
    is_ability_ready = function() return true end, is_ability_in_cast_delay = function() return false end,
    cast_ability = function() presses = presses + 1 end }
  entity_list.by_class_name = function(cls) return cls == "C_CitadelPlayerPawn" and { me, ally } or {} end
  EModifierState = EModifierState or { MODIFIER_STATE_STUNNED = 20, MODIFIER_STATE_IS_ASLEEP = 80 }
  ui.sp_dispel = { Get = function() return true end }
  S.me = me
  for i = 0, 96 do -- 1.5 s of commands: the press comes 0.25-0.8 s after the debuff is seen
    S.now = 9000 + i / 64
    local cmd = { press = function() clicks = clicks + 1 end }
    function cmd:aim(o) o.on_aimed_callback() return 3 end
    DP.steer(cmd)
  end
  assert(presses > 0 and clicks > 0, ("dispel: Divine Barrier at an ally who wears one already: %d press(es), %d click(s)"):format(presses, clicks))
  S.me, HERO_LIB, entity_list.by_class_name, ui.sp_dispel = was_me, was_lib, was_by_class, nil
  print("OK: Dispel Magic: debuff rows, max stacks, and the points it waits for")
end)()

-- auto update: only a newer version.txt is downloaded
assert(U.newer("1.3.10", "1.3.9") and U.newer("1.4", "1.3.9") and U.newer("1.3.8.1", "1.3.8"), "update: a newer version isn't seen as newer")
assert(not U.newer("1.3.8", "1.3.8") and not U.newer("1.3.7", "1.3.8") and not U.newer("1.3", "1.3.0"), "update: the same or an older version is seen as newer")
print("OK: auto update compares versions number by number")

-- regression tests for audit fixes 1, 2, 3 and 5
;(function()
  local E = require("evade.handlers")
  local DP = require("dispel.handlers")
  local was_me, was_lib, was_trace, was_all, was_by_class = S.me, HERO_LIB, trace.line, entity_list.get_all, entity_list.by_class_name
  local was_rel, was_fog, was_dispel = ui.sp_release.v, switch_off.sp_fog, ui.sp_dispel

  -- 1. Release Spells = Only Dangerous (default 1): wind-up time is counted on the first frame a dangerous spell lands
  local slash = {}
  local me = {
    valid = function() return true end, get_handle = function() return 9801 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = function() return Vector(0, 0, 0) end,
    get_ability_by_slot = function(_, slot) return slot == U.SLOTS[2] and slash or nil end,
    get_abilities = function() return { slash } end, get_modifiers = function() return {} end,
    get_scaling_stat = function() return nil end, get_starting_stat = function() return nil end,
    m_angEyeAngles = { pitch = 0, yaw = 0 },
  }
  HERO_LIB = setmetatable({
    is_ability_in_cast_delay = function(ab) return ab == slash end,
    is_channeling_ability = function() return false end,
    is_channeling_any_ability = function() return false end,
    is_on_ground = function() return true end,
    get_stamina = function() return 3 end,
    get_health_percent = function() return 1 end,
    is_same_team = function() return false end,
  }, { __index = was_lib })
  trace.line = function(a, b) return { fraction = b.z < 0 and a.z / (a.z - b.z) or 1 } end
  entity_list.get_all = function() return { me } end
  S.me, S.dodge, S.parry, S.zones, S.now, S.rt = me, nil, nil, {}, 9500, 9500
  ui.sp_release.v = 1
  E.update() -- clears internal zones from any earlier test
  E.steer({ get_buttons_down_mask = function() return 0 end, get_orig_buttons_down_mask = function() return 0 end,
    press = function() end, release = function() end, tap = function() end, viewangles = { yaw = 0 } })
  S.now, S.rt = 9500.02, 9500.02
  S.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 118, at = S.now + 0.45, danger = 4 } }
  E.update()
  assert(S.dodge and S.dodge.mode == "none",
    "wind-up (Only Dangerous): first frame missed 0.13 s release delay, got " .. tostring(S.dodge and S.dodge.mode))

  -- 2. Visible Only: Sticky Bomb stuck on an ally whose is_visible reads false still draws in plain sight, not behind a wall
  local carried
  for _, s in ipairs(SPELLS) do if s.id == "bebop_sticky_bomb_carried" then carried = s end end
  local bebop = { valid = function() return true end, get_handle = function() return 9802 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end, get_origin = function() return Vector(2000, 0, 0) end }
  local ally = { valid = function() return true end, get_handle = function() return 9803 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end, get_origin = function() return Vector(200, 0, 0) end,
    is_visible = function() return false end, is_dormant = function() return false end }
  HERO_LIB.is_same_team = function(_, e) return e == ally end
  switch_off.sp_fog = nil
  local blocked = false
  trace.line = function() return { fraction = blocked and 0.5 or 1 } end
  S.now, S.rt = 9600, 9600
  local rec = { spell = carried, owner = bebop, caster = ally, first = S.now, mod_at = S.now, particles = {}, seen = {} }
  S.zones = {}
  D.draw_entity(rec, me)
  assert(#S.zones > 0, "visible only: Sticky Bomb on a visible ally was hidden by is_visible == false")
  blocked, S.now, S.zones = true, 9601, {}
  rec.in_sight = nil
  D.draw_entity(rec, me)
  assert(#S.zones == 0, "visible only: Sticky Bomb on an ally behind a wall was drawn")
  switch_off.sp_fog = true

  -- 3. Reused particle slot: a live plays_on ground warning keeps drawing before the next scan
  local daggers, bomb
  for _, s in ipairs(SPELLS) do
    if s.id == "celeste_radiant_daggers" then daggers = s end
    if s.id == "ghost_blood_bomb" then bomb = s end
  end
  local celeste = { valid = function() return true end, get_handle = function() return 9804 end, _hero_id = daggers.hero_id,
    get_class_name = function() return "C_CitadelPlayerPawn" end, get_origin = function() return Vector(400, 0, 0) end,
    get_ability_by_slot = function() return nil end, get_modifiers = function() return {} end, get_particles = function() return {} end }
  HERO_LIB.is_same_team = function() return false end
  trace.line = function() return { fraction = 1 } end
  entity_list.get_all = function() return { me, celeste } end
  S.groups, S.list, S.events, S.next_scan, S.now, S.rt = {}, {}, {}, 0, 9700, 9700
  X.track_particle({ name = "particles/abilities/unicorn/unicorn_daggers_target.vpcf", index = 900 })
  X.update_particle({ index = 900, control_point = 0, position = Vector(50, 0, 0) })
  X.scan()
  X.destroy_particle({ index = 900, released = true })
  -- another spell reuses index 900 while Radiant Daggers' fuse is still running; no scan yet
  X.track_particle({ name = "particles/abilities/ghost/ghost_blood_bomb_warning.vpcf", index = 900 })
  S.zones = {}
  for _, g in pairs(S.list) do if g.spell == daggers then D.draw_entity(g, me) end end
  assert(#S.zones > 0, "plays_on reuse: Radiant Daggers vanished when another spell reused its particle index")

  -- 5. Dispel yields on a command where Evade taps a parry
  local barrier = { get_name = function() return "upgrade_divine_barrier" end }
  local cs_item = { get_name = function() return "upgrade_counterspell" end, can_be_executed = function() return 0 end }
  local debuffed = { valid = function() return true end, is_alive = function() return true end, is_dormant = false,
    get_handle = function() return 9805 end, get_origin = function() return Vector(400, 0, 0) end,
    get_ability_by_slot = function() return nil end, get_abilities = function() return {} end,
    get_modifiers = function() return { { get_name = function() return "upgrade_target_stun/modifier_citadel_delayed_stun" end,
      get_remaining_duration = function() return 0 end } } end }
  debuffed.is_dormant = function() return false end
  me.get_abilities = function() return { barrier, cs_item } end
  HERO_LIB.is_same_team = function(_, e) return e == debuffed end
  HERO_LIB.is_ability_ready = function() return true end
  HERO_LIB.is_ability_in_cd = function() return false end
  HERO_LIB.is_ability_in_cast_delay = function() return false end
  local cast_n = 0
  HERO_LIB.cast_ability = function() cast_n = cast_n + 1 end
  entity_list.by_class_name = function(cls) return cls == "C_CitadelPlayerPawn" and { me, debuffed } or {} end
  ui.sp_dispel = { Get = function() return true end }
  S.dodge, S.parry, S.melee, S.zones = nil, nil, nil, {}
  -- prime ally dispel so its random react wait (0.25-0.8 s) is elapsed
  S.now, S.rt = 9800, 9800
  DP.steer({ press = function() end, aim = function(_, o) o.on_aimed_callback() return 3 end })
  S.now, S.rt = 9801, 9801
  S.dodge = { mode = "counterspell", targeted = true, t = 0.2, at = S.now, from = Vector(0, 0, 0), cells = {},
    counterspell = { item = cs_item, window = 0.8, cooldown = 23 } }
  local aimed, pressed_atk, tapped_parry = false, false, false
  local cmd = {
    get_buttons_down_mask = function() return 0 end, get_orig_buttons_down_mask = function() return 0 end,
    press = function(_, k) if k == 1 then pressed_atk = true end end,
    release = function() end,
    tap = function() tapped_parry = true end,
    aim = function(_, o) aimed = true o.on_aimed_callback() return 3 end,
    viewangles = { yaw = 0 },
  }
  E.steer(cmd)
  DP.steer(cmd)
  assert(tapped_parry and not aimed and not pressed_atk and cast_n == 0,
    "dispel vs evade: ally Divine Barrier aimed/clicked on the same command Evade tapped a parry")
  -- on the next command (parry already up), Dispel runs normally
  S.now, S.rt = 9801.02, 9801.02
  local cmd2 = {
    get_buttons_down_mask = function() return 0 end, get_orig_buttons_down_mask = function() return 0 end,
    press = function() end, release = function() end, tap = function() end,
    aim = function(_, o) aimed = true o.on_aimed_callback() return 3 end,
    viewangles = { yaw = 0 },
  }
  E.steer(cmd2)
  DP.steer(cmd2)
  assert(aimed and cast_n == 1, "dispel vs evade: ally Divine Barrier did not resume on the next command")

  S.me, HERO_LIB, trace.line, entity_list.get_all, entity_list.by_class_name = was_me, was_lib, was_trace, was_all, was_by_class
  ui.sp_release.v, switch_off.sp_fog, ui.sp_dispel, S.dodge, S.parry, S.evade_cmd = was_rel, was_fog, was_dispel, nil, nil, nil
  print("OK: audit fixes 1, 2, 3 and 5 verified")
end)()

-- regression tests for the match audit of 2026-11-28: no dash tapped while busy after a spell key, and
-- a lane that strikes `ahead` of its caster timed that much sooner
;(function()
  local E = require("evade.handlers")
  local was_me, was_lib, was_trace, was_all, was_st = S.me, HERO_LIB, trace.line, entity_list.get_all, EModifierState
  local busy, pos = false, 0
  local me = {
    valid = function() return true end, get_handle = function() return 9901 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = function() return Vector(pos, 0, 0) end,
    get_abilities = function() return {} end, get_modifiers = function() return {} end,
    get_scaling_stat = function() return nil end, get_starting_stat = function() return nil end,
    has_modifier_state = function(_, s) return busy and s == 99 end,
    m_angEyeAngles = { pitch = 0, yaw = 0 },
  }
  HERO_LIB = setmetatable({
    is_ability_in_cast_delay = function() return false end,
    is_channeling_ability = function() return false end,
    is_channeling_any_ability = function() return false end,
    is_on_ground = function() return true end, is_any_dashing = function() return false end,
    get_stamina = function() return 3 end, get_health_percent = function() return 1 end,
    is_same_team = function() return false end,
  }, { __index = was_lib })
  EModifierState = setmetatable({ MODIFIER_STATE_BUSY_WITH_ACTION = 99 }, { __index = was_st })
  trace.line = function(a, b) return { fraction = b.z < 0 and a.z / (a.z - b.z) or 1 } end
  entity_list.get_all = function() return { me } end
  local mask, dashes = 0, 0
  local cmd = { get_buttons_down_mask = function() return mask end, get_orig_buttons_down_mask = function() return 0 end,
    press = function() end, release = function() end, viewangles = { yaw = 0 },
    tap = function(_, key) if key == 17592186044416 then dashes = dashes + 1 end end } -- IN_INNATE_1, the dash
  local function at(t) S.now, S.rt = t, t end

  -- the lane first: Boot Kick's ball is 2.5 m ahead of her
  local function lane(ahead)
    at(S.now + 5)
    S.me, S.dodge, S.parry = me, nil, nil
    S.zones = { { kind = "lane", x = -600, y = 0, z = 0, bx = 600, by = 0, bz = 0, r = 67, px = -400, py = 0,
                  speed = 1270, ahead = ahead, danger = 3 } }
    E.update()
    return S.dodge and S.dodge.t
  end
  at(9900)
  local t0, t1 = lane(nil), lane(2.5 * UPM)
  assert(t0 and t1 and math.abs(t0 - t1 - 2.5 * UPM / 1270) < 0.005,
    ("ahead: a lane striking 2.5 m in front not timed 0.08 s sooner, got %s and %s"):format(tostring(t0), tostring(t1)))

  -- a spell key of yours, then a blast only a dash gets out of
  at(9950)
  S.zones, S.dodge = {}, nil
  E.update()
  mask = 8589934592 -- IN_ABILITY1
  E.steer(cmd)
  assert(S.spell_key_at == 9950, "busy: your spell key's time not kept")
  mask = 0
  at(9950.3)
  S.zones = { { kind = "circle", x = 0, y = 0, z = 0, r = 120, at = S.now + 0.6, danger = 3 } }
  E.update()
  assert(S.dodge and S.dodge.mode == "dash", "busy: test setup planned no dash, got " .. tostring(S.dodge and S.dodge.mode))
  busy = true
  for i = 1, 4 do at(9950.3 + i * 0.016) E.steer(cmd) end
  assert(dashes == 0, "busy: a dash tapped while busy after your spell key, " .. dashes .. " time(s)")
  busy = false
  for i = 5, 7 do at(9950.3 + i * 0.016) E.steer(cmd) end
  assert(dashes == 1, "busy: the dash not tapped once the busy state let go, " .. dashes .. " tap(s)")

  -- your own cast holds you to a crawl: 51 u/s with W down, busy after a spell key
  at(9960)
  S.zones, S.dodge, busy = {}, nil, true
  E.update()
  mask = 8589934592 | 8 -- IN_ABILITY1 and IN_FORWARD
  E.steer(cmd)
  mask = 8
  for i = 1, 40 do
    at(9960 + i * 0.016)
    pos = pos + 51 * 0.016
    E.update()
    E.steer(cmd)
  end
  assert(S.crawl and S.crawl.v and math.abs(S.crawl.v - 51) < 5,
    "crawl: your speed in a cast not measured, got " .. tostring(S.crawl and S.crawl.v))
  -- a 1 m blast 1 s off: 2 m of walking, 0.4 s at full speed, 1.7 s at the crawl
  local function blast()
    S.dodge, S.zones = nil, { { kind = "circle", x = pos, y = 0, z = 0, r = 40, at = S.now + 1, danger = 3 } }
    E.update()
    return S.dodge and S.dodge.mode
  end
  local crawling = blast()
  assert(crawling ~= "walk", "crawl: a walk planned at full speed in your cast, got " .. tostring(crawling))
  -- the cast over: walked, and the dodge's end told
  busy = false
  at(S.now + 0.5)
  E.steer(cmd)
  local walked = blast()
  assert(walked == "walk", "crawl: not walked once the cast is over, got " .. tostring(walked))
  local out, real_print = {}, print
  print = function(s) out[#out + 1] = tostring(s) end
  at(S.now + 0.3)
  S.zones = {}
  E.update()
  print = real_print
  assert(table.concat(out, " | "):find("dodge over after 0.30 s, its areas gone", 1, true) and not S.dodge,
    "dodge over: the end of a dodge not told: " .. table.concat(out, " | "))

  S.me, HERO_LIB, trace.line, entity_list.get_all, EModifierState = was_me, was_lib, was_trace, was_all, was_st
  S.dodge, S.parry, S.evade_cmd, S.zones, S.spell_key_at, S.crawl = nil, nil, nil, {}, nil, nil
  print("OK: match audit 2026-11-28 fixes verified")
end)()

-- regression test: any mark_modifier worn on you bypasses Visible Only, Dodge Arc and Max Distance
;(function()
  local was_me, was_lib, was_trace, was_fog, was_fov, was_dist, was_utils =
    S.me, HERO_LIB, trace.line, switch_off.sp_fog, nums.sp_fov, nums.sp_dist, utils
  local by_id = {}
  for _, s in ipairs(SPELLS) do by_id[s.id] = s end
  local worn_mods = {}
  local me = {
    valid = function() return true end, get_handle = function() return 9951 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end,
    get_origin = function() return Vector(0, 0, 0) end,
    get_modifiers = function() return worn_mods end,
  }
  local function foe(h)
    return {
      valid = function() return true end, get_handle = function() return h end,
      get_class_name = function() return "C_CitadelPlayerPawn" end,
      get_origin = function() return Vector(-5000, 0, 0) end, -- behind you, past Max Distance
      is_visible = function() return false end, is_dormant = function() return false end,
    }
  end
  HERO_LIB = setmetatable({ is_same_team = function() return false end }, { __index = was_lib })
  trace.line = function() return { fraction = 0.5 } end -- wall between you and caster
  utils = { get_camera_angles = function() return { pitch = 0, yaw = 0 } end } -- facing +x
  switch_off.sp_fog, nums.sp_fov, nums.sp_dist = nil, 180, 60
  S.me, S.now, S.rt = me, 10000, 10000
  local function mkmod(n) return { get_name = function() return n end } end
  -- Static Charge (mark_only), Death Slam (ultimate mark_modifier) and Chain Gang (modifier + mark_modifier)
  for i, case in ipairs({
    { id = "seven_static_charge", mod = "citadel_ability_static_charge/modifier_citadel_staticcharge", at_me = true },
    { id = "lash_death_slam", mod = "citadel_ability_lash_ultimate/lockon", at_me = true },
    { id = "billy_chain_gang", mod = "ability_punkgoat_tether/tether", at_me = nil },
  }) do
    local caster = foe(9960 + i)
    worn_mods = { mkmod(case.mod) }
    S.zones = {}
    D.draw_entity({ spell = by_id[case.id], owner = caster, caster = caster, first = S.now, mod_at = S.now,
      at_me = case.at_me, particles = {}, seen = {} }, me)
    assert(#S.zones == 1 and S.zones[1].kind == "target",
      case.id .. ": mark worn on you was hidden by Visible Only / Dodge Arc / Max Distance")
  end
  -- Chain Gang on someone else (not worn by you): still filtered out behind a wall
  worn_mods = {}
  local billy = foe(9970)
  S.zones = {}
  D.draw_entity({ spell = by_id["billy_chain_gang"], owner = billy, caster = billy, first = S.now, mod_at = S.now,
    particles = {}, seen = {} }, me)
  assert(#S.zones == 0, "billy_chain_gang: cast on someone else bypassed Visible Only")
  S.me, HERO_LIB, trace.line, switch_off.sp_fog, nums.sp_fov, nums.sp_dist, utils =
    was_me, was_lib, was_trace, was_fog, was_fov, was_dist, was_utils
  S.zones = {}
  print("OK: worn mark_modifier spells bypass caster filters, and dispelled marks reset on recast")
end)()

-- a weapon's entries are kept per weapon name, each spell's switch still read per bullet; and with
-- no dodge planned a command reads your modifiers once (`channeling` and `pinned` each read them)
;(function()
  local E = require("evade.handlers")
  local was_me, was_dodge, was_melee = S.me, S.dodge, S.melee
  local spell
  for _, s in ipairs(SPELLS) do if s.id == "vyper_screwjab_dagger" then spell = s end end
  local was_ui, on = spell.ui, true
  spell.ui = { Get = function() return on end }
  local vyper = { valid = function() return true end, get_handle = function() return 9981 end,
    get_class_name = function() return "C_CitadelPlayerPawn" end, get_origin = function() return Vector(0, 0, 0) end }
  local function fired()
    local n = 0
    for _, g in pairs(S.groups) do if g.shot and g.spell == spell and g.owner == vyper then n = n + 1 end end
    X.track_bullet({ weapon_name = spell.ability, shooter = vyper, start_pos = Vector(0, 0, 100), direction = Vector(1, 0, 0) })
    for _, g in pairs(S.groups) do if g.shot and g.spell == spell and g.owner == vyper then n = n - 1 end end
    return -n
  end
  assert(fired() == 1, "bullet cache: a matching bullet made no lane")
  on = false
  assert(fired() == 0, "bullet cache: a spell switched off still took its weapon's bullets")
  on = true
  assert(fired() == 1, "bullet cache: a spell switched back on no longer took them")
  spell.ui, spell.bullet_owners[9981] = was_ui, nil

  local reads = 0
  S.me = { valid = function() return true end, get_handle = function() return 9982 end,
    get_modifiers = function() reads = reads + 1 return {} end }
  S.dodge, S.melee = nil, nil
  E.steer({ get_buttons_down_mask = function() return 0 end })
  assert(reads == 1, "steer: your modifiers read " .. reads .. " times in a command with no dodge planned")
  S.me, S.dodge, S.melee = was_me, was_dodge, was_melee
  print("OK: a weapon's entries kept per weapon name; your modifiers read once a command")
end)()
