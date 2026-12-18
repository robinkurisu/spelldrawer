-- The spell registry: every spell Evade draws and dodges, one entry each, kept in a file per
-- `motion` (spells/line.lua, arc, target, aura, cone, wall). Add a spell to its motion's file;
-- that file's top lists the fields only its motion has. Only particles and entities matched by an
-- enabled entry are drawn.
--
-- Each entry owns:
--   id            unique id
--   name          ability display name, also its id in the hero's menu
--   hero          hero name; spells with the same hero share one menu row
--   hero_image    image on the hero's menu row (only the first entry per hero is used)
--   item          true for an item any hero can buy: listed in the Items card, not under a hero, and
--                 its caster is the nearest enemy who holds it (`ability`), else the nearest enemy
--   hero_id       the hero's m_HeroID in heroes.vdata, on his first entry like hero_image; a
--                 particle or entity that names no owner belongs to the one hero with this id
--   image         ability icon, clicked in the hero's menu to toggle the spell
--   ability       runtime ability name substring, for cast detection and ability properties
--   classes       class / vdata class substrings for the spell entity
--   particles     particle name substrings spawned by the spell
--   skip          particle name substrings to ignore (previews etc.)
--   projectile    particle substring on the flying projectile; it is tracked to predict the path
--   modifier      for dashes, leaps and buffs with no projectile: modifier name substring on the
--                 hero while the move is active; the hero himself is tracked instead of a projectile.
--                 It is read every frame on the heroes that own the ability, not only on the scan,
--                 because a dash can be shorter than one (0.15 s against 0.25 s); a pawn without
--                 the ability in that slot is an on-hit victim and does not match, and so is a
--                 hero whose own spell reuses the same modifier name
--   motion        how the projectile (or hero) moves, which sets how it is predicted and drawn:
--                   "arc"  lobbed under gravity; draws the arc and the area where it lands. Needs
--                          something to follow: `projectile`, `warning`, or `modifier`/a
--                          `follow_caster` projectile that makes the hero himself the projectile
--                   "line" flies straight; draws its lane up to max range or the first wall it hits;
--                          a `modifier` dash follows the hero's current direction, so it can steer
--                   "aura" a buff on the hero (needs `modifier`); draws a ring around him while on
--                   "cone" a melee cone in front of the hero (needs `aim`, `modifier` or
--                          `cone_particle`); draws a fan on the ground that turns with his aim,
--                          while the swing is up
--                   "target" cast at one hero, not at a spot: draws a line from the caster to you
--                          and a ring on you while it is aimed at you, timed to the hit. No spot
--                          is out of it, so Evade only parries it (Counterspell)
--                   "wall" a line laid on the ground (Grasping Hands): drawn where its ground
--                          particles are (control point 0), neighbour to neighbour, `width` each side.
--                          Not drawn with fewer than 3 or longer than `wall_max` m. No hit time: a
--                          danger while it is up, never walked across. `wall_anim`: the caster's cast
--                          clip lays it first, `wall_length` m across her aim where it meets the floor
--                          within `range`, for `wall_delay` s, until its own spots are seen
--   dodge_off     true for a spell that starts unticked in the Spells card's Dodge list (Reset
--                 Spells sets it back to that): not walked or dashed out of unless ticked
--   items_off     the same for the Items list: no Counterspell or item spent on it unless ticked
--   cc            true for a hit that stuns, sleeps, roots, silences or disarms, or grabs, lifts, pulls or
--                 tethers you (Death Slam's grab): Unstoppable answers these,
--                 within its `danger` floor (4)

-- "wall" spells: a line laid on the ground (Grasping Hands), drawn neighbour to neighbour
-- between its ground particles.
local WALL = {
  {
    id = "graves_grasping_hands",
    name = "Grasping Hands",
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    hero = "Graves",
    image = "panorama/images/hud/abilities/necro/necro_hands_psd.vtex_c",
    ability = "ability_necro_zombiewall",
    -- A wall of hands placed on the ground (TARGETING_LOCATION_DEPLOYED_OBJECT, up to AbilityCastRange
    -- 24 m), across her aim in the replay (2026-11-10 14-29): ground auras of AuraRadius 0.75 m every
    -- GroundAuraSpacing 1 m along ZombieWallLength 14 m, for AbilityDuration 5 s. Crossing it roots
    -- you for ImmobilizeDuration 1 s and hurts. Drawn where its hands are, so you don't walk over it.
    -- In game (2026-11-10) its ~16 ground particles (one a hand) gave ~58 points, 54.6 m end to end:
    -- only control point 0 is a hand's spot. Its cast beam and the two projectiles that lay it turned
    -- the line the wrong way before the hands were down, and are left out
    particles = { "necro_wall.vpcf" },            -- m_GroundParticle; the .vpcf keeps it off _beam,
                                                  -- _projectile and _deploy (her aim preview)
    -- its hands are up this long, from the first seen: 5.1 s in the replay, and its particles
    -- linger ~1.25 s after them
    duration_prop = "AbilityDuration",            -- 5 s in vdata, +2 s with the first upgrade
    duration = 5,
    wall_max = 26,                                -- ZombieWallLength 14 m, +10 m with the second upgrade
    width = 0.75,                                 -- AuraRadius, each side of its middle
    -- its hands root you 0-0.35 s after the first is seen: too late to walk off one laid on you
    -- (2026-11-13, 3 of 7 hits). Her cast clip came 1.05 and 1.07 s before them (2026-11-13): from
    -- it, the wall is drawn across her aim where it meets the floor, until its hands take over
    wall_anim = "ability_grasping_hands",         -- after ability_grasping_hands_start, her aim
    wall_delay = 1.05,                            -- s from the clip to the hands
    wall_length_prop = "ZombieWallLength",
    wall_length = 14,
    range_prop = "AbilityCastRange",
    range = 24,
  },
}

local SPELLS = {}

-- one list, in this order: where two entries match the same particle, the first one wins.
-- Each file owns one `motion`, stamped onto its entries here instead of repeated per spell.
for _, group in ipairs({
  { "line", require("spells.line") },
  { "arc", require("spells.arc") },
  { "target", require("spells.target") },
  { "aura", require("spells.aura") },
  { "cone", require("spells.cone") },
  { "wall", WALL },
}) do
  local motion = group[1]
  for _, s in ipairs(group[2]) do
    s.motion = s.motion or motion
    SPELLS[#SPELLS + 1] = s
  end
end

return SPELLS
