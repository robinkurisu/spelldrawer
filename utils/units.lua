-- The units on the map, asked for by class once in a while: heroes, turrets and troopers, each with
-- its side; and of them, those that would stop a shot (Unit Collision).

local U = require("utils.base")

-- The unit classes and what each is taken for. Asked by exact name: picking any class with
-- "Trooper" in it took the minimap's marker for a trooper.
-- shortcut: which turret class is which tier is a guess from their names; the class log confirms it
-- shortcut: only the unit classes the log has shown; add one here when a unit is ignored
local UNIT_KINDS = {
  { "C_CitadelPlayerPawn", "hero" },
  { "C_NPC_Trooper", "trooper" },
  { "C_NPC_TrooperNeutral", "neutral" },
  { "C_NPC_TrooperBoss", "guardian" },
  { "C_NPC_Boss_Tier2", "walker" },
  { "C_NPC_Boss_Tier3", "patron" },
}

local unit_list = {} -- the units as last listed
local unit_t = nil -- when they were listed
local kinds_logged = {} -- class -> its kind was logged (Debug Mode)

-- Whether `e` is on your side (`hero`: it is a player pawn); nil with no hero of yours to ask.
-- is_same_team is for pawns: it read an enemy guardian as an ally, so the troopers and turrets are
-- placed by m_iTeamNum; heroes keep is_same_team. When either field doesn't read, is_same_team
-- decides.
function U.same_team(e, hero)
  local me = U.state.me
  if not me then
    return nil
  end

  if not hero then
    local mt, ot = tonumber(U.field(me, "m_iTeamNum")), tonumber(U.field(e, "m_iTeamNum"))
    if mt and ot then
      return mt == ot
    end
  end

  return HERO_LIB ~= nil and HERO_LIB.is_same_team(me, e) == true
end

-- the live units of class `cls`, taken for `kind`, into the list (Debug Mode logs each class once)
local function add_units(cls, kind, debug)
  local ok, l = pcall(entity_list.by_class_name, cls)
  for _, e in ipairs(ok and type(l) == "table" and l or {}) do
    if U.valid(e) and U.try(e, "is_alive") ~= false and U.try(e, "is_dormant") ~= true then
      -- the handle read once, not per asker
      local mine = U.same_team(e, kind == "hero")
      table.insert(unit_list, { e = e, kind = kind, h = U.handle(e), mine = mine })
      if debug and not kinds_logged[cls] then
        kinds_logged[cls] = true
        U.log("units: class %s taken for a %s", cls, kind)
      end
    end
  end
end

-- The units on the map: { e, kind, h, mine }, kind "hero", "trooper", "neutral", "guardian",
-- "walker" or "patron", `mine` on your team. Listed again after UNITS_KEEP, as Unit Collision asks
-- each frame.
function U.units(debug)
  local now = U.state.now
  if unit_t ~= now and (not unit_t or math.abs(now - unit_t) >= U.CFG.UNITS_KEEP) then
    unit_t, unit_list = now, {}
    local prof, t0 = U.state.prof_add, U.clock and U.clock()
    for _, ck in ipairs(UNIT_KINDS) do
      add_units(ck[1], ck[2], debug)
    end

    if prof and t0 then
      prof("units", U.clock() - t0)
    end
  end

  return unit_list
end

-- Unit Collision: the units that would stop a shot of `caster`'s with `blocked_by` (its entry's
-- list), as seen from you: "hero" any but him and you, "ally" your team's heroes alone (a shot that
-- only hits his enemies flies through his own), "trooper" yours, "neutral" the neutral creeps
function U.blockers(caster, blocked_by, debug)
  local me = U.state.me
  local want, out = {}, {}
  for _, k in ipairs(blocked_by or {}) do
    want[k] = true
  end

  local me_h, caster_h = U.handle(me), U.handle(caster)
  for _, u in ipairs(U.units(debug)) do
    local stops = want[u.kind] and (u.kind ~= "trooper" or u.mine)
      or want.ally and u.kind == "hero" and u.mine
    if u.h ~= me_h and u.h ~= caster_h and stops then
      table.insert(out, u)
    end
  end

  return out
end
