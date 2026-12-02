-- "wall" spells: a line laid on the ground (Grasping Hands), drawn neighbour to neighbour
-- between its ground particles. Its fields (`width`, `wall_max`, `wall_anim`, `wall_length`,
-- `range`, `wall_delay`) are described under `motion` in spells/all.lua.

return {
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
    motion = "wall",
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
