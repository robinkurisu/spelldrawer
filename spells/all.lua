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

local SPELLS = {}

-- one list, in this order: where two entries match the same particle, the first one wins.
-- Each file owns one `motion`, stamped onto its entries here instead of repeated per spell.
for _, group in ipairs({
  { "line", require("spells.line") },
  { "arc", require("spells.arc") },
  { "target", require("spells.target") },
  { "aura", require("spells.aura") },
  { "cone", require("spells.cone") },
  { "wall", require("spells.wall") },
}) do
  local motion = group[1]
  for _, s in ipairs(group[2]) do
    s.motion = motion
    local p = s.projectile or s.warning or s.cone_particle
    if not s.particles and p then s.particles = { p } end
    SPELLS[#SPELLS + 1] = s
  end
end

return SPELLS
