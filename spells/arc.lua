-- "arc" spells: lobs under gravity and dives, drawn as their arc and the area they land in.
-- Besides the fields in spells/all.lua, an "arc" entry has the ones below (and some of
-- spells/line.lua's, as those say).
--
--   warning       particle substring whose CP0 marks the landing spot
--   radius_prop   ability property holding the landing area radius
--   radius        landing area radius in meters when radius_prop is missing (default 7). An
--                 enemy's ability often doesn't read, so every radius_prop wants its vdata value here
--   outline       true to draw the area as a ring alone, no filled disc or countdown: for many at once
--                 (Develop Queen Slam's 24 squares), each a frame's worth of triangles filled
--   radius_cp     control point number of the `warning` particle whose x is the area's radius in units
--                 (Develop Queen's CP2, as its .vpcf reads it); `radius` stands until it reads
--   gravity_scale multiplier on sv_gravity for the arc prediction; 0 for a straight dive, which
--                 marks the ground straight below until the projectile heads down
--   follow_caster true when the `projectile` particle sits on the casting hero: the hero is tracked
--   duration_prop for a delayed blast whose particle outlives it: ability property holding the
--                 seconds from first sighting to the blast, or `duration` when that is missing; the
--                 area is drawn only until then, plus CFG.TAIL_GRACE. It is also when it hits, ahead
--                 of the flight's own guess (Bashdown's slam, a fixed time after its tell)
--   ahead_prop    ability property holding how far in front of the caster the ability places its
--                 area, or `ahead` in meters when that is missing; the marker moves that far along
--                 his flattened aim from where he comes down
--   land_window   draw the path and marker only when the predicted impact is this many seconds away
--                 or less, for a move whose early predictions miss; a straight dive (gravity_scale 0)
--                 then gets no guess at all until it is heading down
--   aim_land      meters: it comes down where its caster aims at the ground, up to this far. While the
--                 flight is held back by land_window, that spot is marked instead: for a dive (the
--                 hero tracked by `modifier`) while he is in the air aiming at least 30 deg down
--                 (vdata m_flMinAimAngle), timed by `dive_speed` or else with no hit time (he can
--                 come down any moment)
--   dive_speed    a dive's speed in units/s (Seismic Impact's m_flCrashSpeed). With it, `modifier` is
--                 the dive itself, so its aimed spot is timed by his distance at this speed, and an
--                 aim flatter than 30 deg down is marked as 30 down
--   aim_pad       meters the dodge keeps clear of the aimed spot's ring past its edge: how far off
--                 the spot can be. The ring is drawn at its own size
--   dive_delay    seconds from `modifier` coming on to its hit, whatever his distance: the spot is
--                 timed by this, not `dive_speed`
--   dive_min_speed  for a flight whose `modifier` is on through the whole of it, the dive told apart
--                 from the hover by his own movement: drawn only while he heads down at least this
--                 fast (units/s) and 20 deg below level, along that straight line to the ground,
--                 timed by his speed. Needs gravity_scale 0
--   arm_prop      for a bomb whose fuse starts when it lands (Blood Bomb): ability property holding
--                 the seconds from the landing to the blast, or `arm` when that is missing. It hits
--                 that long after it lands, and its area stays on it, timed, while it lies there.
--                 A rebound off the floor doesn't restart the fuse: it runs from the first touch
--   arm           as a list, for a grenade that blows and hops on (Scrap Grenade): the fuse of each
--                 landing in turn, the last one for every landing past the list. A hop is it climbing
--                 off at 500 u/s or faster from where it lay; its next landing takes the next fuse
--   bounce        for a grenade that bounces on through its fuse (`arm`, from the first touch) and blows
--                 wherever it is then (Consecrating Grenade): the share of its fall each touch turns back
--                 up (m_flBounceVerticalReductionRatio), its speed along the ground kept. Its area is
--                 drawn where it will be as the fuse runs out, its path through the bounces up to there
--   hit_arm       with `blocked_by` and `arm` on an "arc": a hero it touches starts its fuse rather than
--                 setting it off (PBF_StartDetonateTimeOnHitTarget): it blows `arm` after it reaches him
--   contact       with `blocked_by` on an "arc", meters from a hero's middle its arc must pass to touch him
--                 (its trigger radius, his half-width, aim slack). Coming at you, its area is drawn that
--                 round where it would touch you, for a grenade that blows only on contact: step off its
--                 way and it flies on
--   lob_anim      for a lob that flies too fast for a scan to find in time (Consecrating Grenade): the
--                 caster's clips that throw it (name = true). From one, its arc is drawn at once from his
--                 chest along his aim at `lob_speed` u/s, `lob_up` u/s more up, as a bullet's arc is;
--                 the projectile itself, once followed, takes over
--   wave_radius_prop  for a landing that sends a shockwave rolling out (Bashdown): ability property
--                 holding how far it reaches, or `wave_radius` in meters when that is missing. Drawn
--                 as an outer ring, and a danger until the wave is at its edge, past the landing's own
--                 tell. Needs the landing's time (`duration`)
--   wave_time     seconds the wave takes from the landing to that edge

return {
  {
    id = "abrams_seismic_impact",
    name = "Seismic Impact",
    -- it stuns: modifier_citadel_knockdown came on you with each crash, 6 of 6 (2026-11-15)
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Abrams",
    image = "panorama/images/hud/abilities/bull_jump_psd.vtex_c",
    ability = "citadel_ability_bull_leap",
    -- the crash only (m_CrashModifier): drawn as he dives, not on the leap or the hover (up to
    -- m_flHoverTime 3 s) before it. He crashes at m_flCrashSpeed 6000 u/s along his aim, at least
    -- m_flMinAimAngle 30 down, so the spot he aims at marks it before the flight's own guess can
    modifier = "modifier_citadel_bull_leap_boosting_crash",
    motion = "arc",
    radius_prop = "ImpactRadius", -- impact radius, 9 m in vdata
    radius = 9,                   -- when an enemy's ability doesn't read
    gravity_scale = 0,            -- the slam is a straight dive, not a lob
    land_window = 0.3,            -- drawn only in the last 0.3 s of the dive: earlier guesses miss
    aim_land = 40,                -- meters he can aim the crash
    dive_speed = 6000,            -- m_flCrashSpeed
    aim_pad = 2,                  -- he lands 1.7-2.6 m from the spot, 15 of 17: a walk just out of the ring was caught (log 2026-11-23)
    dive_delay = 0.8,           -- his drag was on you 0.80-0.87 s in, from 24 m as from 35 m, 10 of 10 (log 2026-11-23)
  },
  {
    id = "baba_brew",
    name = "Baba's Brew",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Baba",
    image = "panorama/images/hud/abilities/baba/teapot_brew_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_baba_hexing_brew",
    -- She brews it (AbilityChannelTime 1 s, cycling Scalding, Silencing and Soothing every 1.6 s) and
    -- throws it with ability_baba_hexing_brew_throw, a bullet (m_mapWeaponInfos.primary: m_flBulletSpeed
    -- 1300, m_flBulletGravityScale 1.85): the weapon reads "ability_baba_hexing_brew_throw" (2026-11-13).
    -- It bursts within Radius 6 m: a burn (DamagePerSecond 12, -15% spirit resist, 8 s) or a 2.75 s
    -- silence; Soothing is a barrier for her allies.
    -- shortcut: all three brews are dodged, the bullet doesn't say which it is; taken to break on the
    -- first hero in its way, as Frost Grenade does (m_nAbilityTargetTypes ALL_ENEMY)
    bullet = "ability_baba_hexing_brew_throw",
    motion = "arc",
    speed = 1300,                                 -- m_flBulletSpeed
    gravity_scale = 1.85,                         -- m_flBulletGravityScale
    radius_prop = "Radius",                       -- 6 m in vdata, +3 m with the first upgrade
    radius = 6,
    blocked_by = { "hero" },
    -- m_DetonateFireParticle and the rest: the bullet alone draws it; Debug Mode logs how far off it went
    skip = { "baba_hexing_brew_explode" },
  },
  -- Billy is hero_punkgoat internally (heroes.vdata, build 6860)
  {
    id = "billy_bashdown",
    name = "Bashdown",
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Billy",
    hero_image = "panorama/images/heroes/punkgoat_sm_psd.vtex_c",
    hero_id = 72,                                 -- hero_punkgoat.m_HeroID
    image = "panorama/images/hud/abilities/punkgoat/goat_sigilslam_psd.vtex_c",
    ability = "ability_punkgoat_ult",
    -- No modifier sits on Billy during the hop and slam (the block's modifiers all go on enemies
    -- or the ground sigil, and server.dll has only modifier_punkgoat_sigil_aura for it), so the
    -- bat effect on him is followed instead, like Flawless Advance's dash trail.
    -- punkgoat_sigil_ground.vpcf (m_GroundParticle) is left out: it only spawns once the slam has
    -- landed, so it would draw a second marker after the fact
    particles = { "punkgoat_bashdown_bat.vpcf" },
    projectile = "punkgoat_bashdown_bat.vpcf",    -- m_BatChargingEffect: CP1 follows bat_fx_attach on Billy;
                                                  -- the .vpcf keeps it off _illum and _spikes
    follow_caster = true,                         -- the bat effect sits on Billy, so Billy himself is tracked
    motion = "arc",
    -- the slam isn't where Billy comes down: the ability places it this far in front of him
    ahead_prop = "PlaceDistanceInFrontOfCaster",  -- 6.2 m in vdata
    ahead = 6.2,
    radius_prop = "AbilityCastRange",             -- 4 m slam radius in vdata, +2 m with the second upgrade
    radius = 4,                                   -- when an enemy's ability doesn't read
    gravity_scale = 0,                            -- a driven dive, not a fall: m_TimeToReachGroundByHeight lands
                                                  -- 448 u in 0.22 s and 1000 u in 0.2 s
    -- The slam lands a fixed time after the bat effect appears, hop and all: 0.51-0.58 s over 40
    -- casts in game (2026-11-09). Timed by his fall, which is a guess straight down from his
    -- waist until he hops, Evade read "hits in 0.01 s" at the cast and never moved
    duration = 0.5,
    -- "The slam creates a shockwave that deals Spirit Damage and applies Knock Up" (the tooltip,
    -- whose header is this Wave Radius): it tossed you up to 0.50 s after the slam, from well
    -- outside the 4 m that was all this drew
    wave_radius_prop = "WaveEndRadius",           -- 8 m in vdata, scales with spirit range
    wave_radius = 8,
    wave_time = 0.5,                              -- ExplodeDelay
  },
  -- Celeste is hero_unicorn internally (citadel_gc_hero_names_english.txt "hero_unicorn:n" "Celeste";
  -- heroes.vdata hero_unicorn.m_mapBoundAbilities), build 6860
  {
    id = "celeste_radiant_daggers",
    name = "Radiant Daggers",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Celeste",
    hero_image = "panorama/images/heroes/unicorn_sm_psd.vtex_c",
    hero_id = 81,                                 -- hero_unicorn.m_HeroID
    image = "panorama/images/hud/abilities/unicorn/unicorn_luminousflux_psd.vtex_c",
    ability = "ability_unicorn_luminousstrike",
    -- Ground-targeted circle (LOCATION_GROUND, SHAPE_CIRCLE): a beam falls from ClimbHeight 50 m and
    -- explodes after PreExplosionDuration 1.4 s. The beam is a world-origin particle at the target,
    -- so nothing flies to follow; the game's own tell (m_TellParticle) marks the blast area instead.
    -- Up to 3 charges (AbilityCharges 1, +2 with the first upgrade) 2 s apart
    -- (AbilityCooldownBetweenCharge), so one cast's tell is still up when the next comes.
    particles = { "unicorn_daggers_target.vpcf" },
    warning = "unicorn_daggers_target.vpcf",      -- its CP0 is the impact point
    motion = "arc",
    radius_prop = "ExplosionRadius",              -- 8 m blast radius in vdata
    radius = 8,                                   -- when an enemy's ability doesn't read
    gravity_scale = 0,                            -- the beam drives straight down, no lob
    -- the tell lives on PostExplosionDuration 0.8 s past the blast, so it can't end the drawing
    duration_prop = "PreExplosionDuration",       -- 1.4 s from the tell to the blast
    duration = 1.4,
    skip = {
      "unicorn_daggers_target_dagger",          -- the daggers falling in the beam
      "unicorn_daggers_target_enemy_aoe_model", -- the ring model on the ground
    },
  },
  {
    id = "danny_chimera_mk1",
    name = "Chimera Mk1",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Deadman Danny",
    image = "panorama/images/hud/abilities/deadpack/deadpack_chimera_psd.vtex_c",
    ability = "ability_deadpack_rocketeer",
    -- A jetpack: AbilityCastDelay 0.7 s, then up to AbilityChannelTime 5 s of flight that builds
    -- heat, ending in a dive into the ground that explodes (m_VTOLImpactOnGroundFX
    -- airheart_chimera_mark_impact.vpcf, which only spawns after the hit). Danny himself is
    -- tracked, like Abrams' slam (replay 2026-11-08 13-59: a fast angled dive, cracks and a ring).
    modifier = "jetpacking",                      -- m_JetpackingModifier._my_subclass_name; also matches
                                                  -- m_JetpackingVTOLModifier "jetpackingvtol", not
                                                  -- "jetpacklockout". On through the hover too: in game
                                                  -- (2026-11-09) it came and went with his every thrust
    motion = "arc",
    radius_prop = "Radius",                       -- 8 m explosion radius in vdata
    radius = 8,
    gravity_scale = 0,                            -- a thrust dive along his aim, not a fall: a straight line
    -- the dive alone, told by his speed: the hover's own steering (m_IntentSpace*Velocity) tops out
    -- near 1000 u/s even down. Unmeasured: Debug Mode logs his speed while he flies
    dive_min_speed = 1200,
  },
  -- Graves is hero_necro internally (heroes.vdata, build 6860). Her slots are
  -- ability_necro_hauntingskull (Jar of the Dead), _zombiewall (Grasping Hands), _fear, _gravestone
  {
    id = "graves_jar_of_the_dead",
    name = "Jar of the Dead",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Graves",
    hero_image = "panorama/images/heroes/necro_sm_psd.vtex_c",
    hero_id = 76,                                 -- hero_necro.m_HeroID
    image = "panorama/images/hud/abilities/necro/necro_skull_psd.vtex_c",
    ability = "ability_necro_hauntingskull",
    -- A jar lobbed as a bullet (PROJECTILE_FIRED_AS_BULLET; m_mapWeaponInfos.primary: m_flBulletSpeed
    -- 1200, m_flBulletGravityScale 1.0) after AbilityCastDelay 0.15 s. Where it lands it lets out
    -- SkullCount 4 skulls (within SpawnRadius 2 m) that go for enemies inside TargetSearchRadius 7 m,
    -- TargetSearchInitialDelayMin 0.15 s after. Its tracer never reached the client (2026-11-10: only
    -- "detected on C_CitadelPlayerPawn", nothing drawn), so the arc comes from its bullet as fired.
    -- shortcut: bullet gravity taken as sv_gravity x the scale; Debug Mode logs how far from the
    -- drawn landing its first skull comes out
    particles = { "necro_haunting_skull_container_projectile.vpcf" }, -- m_szBulletTravelTracerParticle
    projectile = "necro_haunting_skull_container_projectile.vpcf",
    skip = { "necro_haunting_skull_projectile" }, -- m_particle of the skulls: where it really landed
    motion = "arc",
    speed = 1200,                                 -- m_flBulletSpeed
    gravity_scale = 1.0,                          -- m_flBulletGravityScale
    radius_prop = "TargetSearchRadius",           -- 7 m in vdata, scales with spirit range
    radius = 7,
    arm = 0.15,                                   -- TargetSearchInitialDelayMin: the skulls go for you then
    blocked_by = { "hero" },                      -- a bullet (m_flBulletRadius 8 u): it stops on the first hero
    hit_arm = true,                               -- and lets its skulls out there
  },
  {
    id = "talon_spirit_snare",
    name = "Spirit Snare",
    dodge_off = true, -- starts unticked in the Dodge list
    cc = true, -- it tethers you in place: Unstoppable answers it
    hero = "Grey Talon",
    image = "panorama/images/hud/abilities/archer/imobolize_trap_psd.vtex_c",
    ability = "ability_immobilize_trap",
    -- A trap thrown (m_mapProjectileInfos.primary, _class immobilize_trap_projectile: m_flSpeed 1600,
    -- m_flUpSpeed 100) that lies where it lands for Lifetime 22 s, armed after ArmTime 2 s, and
    -- tethers whoever comes inside Radius 6.5 m. No hit time: ground not to walk onto
    particles = { "archer_immobilize_trap_projectile.vpcf" }, -- m_particle
    projectile = "archer_immobilize_trap_projectile.vpcf",
    skip = { "archer_immobilize_trap_preview", "archer_immobilize_trap_ground_preview" }, -- his own aim
    motion = "arc",
    gravity_scale = 1.0,                          -- shortcut: unset in vdata, the base's taken as 1
    radius_prop = "Radius",                       -- 6.5 m
    radius = 6.5,
    untimed = true,
  },
  {
    id = "ghost_blood_bomb",
    name = "Blood Bomb",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Lady Geist",
    hero_image = "panorama/images/heroes/spectre_sm_psd.vtex_c",
    hero_id = 4,                                  -- hero_ghost.m_HeroID (heroes.vdata)
    image = "panorama/images/hud/abilities/spectre/blood_bomb_psd.vtex_c",
    ability = "ability_blood_bomb",
    classes = { "blood_bomb" },
    particles = { "ghost_blood_bomb" },
    projectile = "ghost_blood_bomb_projectile",
    motion = "arc",
    warning = "ghost_blood_bomb_warning",
    -- the particle key is the bare stem, so every child of the bomb still answers to it: all
    -- three fire after the throw and each would leave its own group behind if let through
    skip = {
      "ghost_blood_bomb_preview",        -- m_previewParticle (:55864): the throw preview
      "ghost_blood_bomb_explode",        -- m_ExplodeParticle (:55905)
      "ghost_blood_bomb_spilled_blood",  -- m_SpilledBloodParticle (:55910): the pool it leaves
    },
    radius_prop = "Radius",
    radius = 7,                                   -- Radius 7 m in vdata, when an enemy's ability doesn't read
    gravity_scale = 1.0,
    -- "deals damage after a brief arm time": its timer starts when it hits something
    -- (PBF_StartDetonateTimeOnHitWorld | OnHitTarget), so it blows ArmingDuration after it lands.
    -- Timed to the landing itself, Evade read "hits in 0.05-0.15 s" and spent Counterspell at
    -- once on 6 bombs of 13 (2026-11-09); the one it then blocked blew 0.65 s after it landed (a patch since raised ArmingDuration to 0.8 s)
    arm_prop = "ArmingDuration",
    arm = 0.8,
    blocked_by = { "ally" },                      -- m_nAbilityTargetTypes ALL_ENEMY
    hit_arm = true,                               -- PBF_StartDetonateTimeOnHitTarget: a hero starts its fuse too
  },
  -- Ivy is hero_tengu (heroes.vdata, build 6860), "tengu" in her art paths. Entangling Thorns is
  -- citadel_ability_tengu_urn (ESlot_Signature_1), Stone Form citadel_ability_tengu_stone_form (_3).
  -- Air Drop is _4, citadel_ability_tengu_airlift
  {
    id = "ivy_entangling_thorns",
    name = "Entangling Thorns",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    hero = "Ivy",
    hero_image = "panorama/images/heroes/tengu_sm_psd.vtex_c",
    hero_id = 20,                                 -- hero_tengu.m_HeroID
    image = "panorama/images/hud/abilities/tengu/tengu_storm_flask_psd.vtex_c",
    ability = "citadel_ability_tengu_urn",
    -- An urn lobbed as a bullet (m_mapWeaponInfos.primary: m_flBulletSpeed 1800, m_flBulletGravityScale
    -- 1.5) after AbilityCastDelay 0.2 s: the weapon reads "citadel_ability_tengu_urn" (2026-11-10).
    -- Where it lands thorns lie for AbilityDuration 4 s, Radius 6 m: DPS 40, a 28% slow, and a root
    -- for whoever stays in them. No hit time: ground not to walk onto, as Spirit Snare's
    motion = "arc",
    speed = 1800,                                 -- m_flBulletSpeed
    gravity_scale = 1.5,                          -- m_flBulletGravityScale
    radius_prop = "Radius",                       -- 6 m
    radius = 6,
    untimed = true,
    stays = 4,                                    -- AbilityDuration
    blocked_by = { "ally" },                      -- a bullet (ALL_ENEMY): it stops on the first hero, thorns there
  },
  {
    id = "ivy_air_drop",
    name = "Air Drop",
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Ivy",
    image = "panorama/images/hud/abilities/tengu/tengu_lightning_crash_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_tengu_airlift",
    -- She lifts one of her own (m_GrabModifier) and flies; let go, he falls as a bomb
    -- (m_ExplodingAllyModifier, modifier_airlift_exploding_ally, on him) and where he lands every
    -- enemy within OnLandDamageRadius takes ExplodeDamage 115. The modifier sits on the hero she
    -- dropped, not on her (`carried`): he is followed down as a leap is, the area where his fall
    -- ends, timed to it, sized by her ability.
    -- In game (2026-11-28 17-14, a bot Ivy) it hit you for 115 three times, 1.3-1.5 s after the
    -- carried hero's flying_attached_loop clip. The modifier's particle (tengu_airlift_ally.vpcf),
    -- this entry's first tell, never reached your client: nothing was drawn
    -- shortcut: the modifier is m_bIsHidden and unseen on an enemy yet; that it reads off him, and
    -- that he falls at the game's gravity, are unmeasured. If a drop draws nothing, Debug Mode's
    -- "modifier on an enemy" lines name what her ability did put on him
    -- shortcut: the bomb she drops flying alone (a bullet, tengu_airlift_bomb_projectile) is not drawn
    modifier = "airlift_exploding_ally",          -- m_ExplodingAllyModifier
    carried = true,                               -- on the hero she dropped
    motion = "arc",
    radius_prop = "OnLandDamageRadius",           -- 20 m in vdata, scales with spirit range
    radius = 20,
  },
  -- Kelvin is hero_kelvin (heroes.vdata, build 6860); ability_ice_grenade is his ESlot_Signature_1
  {
    id = "kelvin_frost_grenade",
    name = "Frost Grenade",
    hero = "Kelvin",
    hero_image = "panorama/images/heroes/kelvin_sm_psd.vtex_c",
    hero_id = 12,                                 -- hero_kelvin.m_HeroID
    image = "panorama/images/hud/abilities/kelvin/freezing_grenade_psd.vtex_c",
    ability = "ability_ice_grenade",
    -- A grenade lobbed as a bullet (m_mapWeaponInfos.primary: m_flBulletSpeed 1600,
    -- m_flBulletGravityScale 1.0) after AbilityCastDelay 0.1 s: the weapon reads "ability_ice_grenade"
    -- (2026-11-10). It bursts where it lands, or on the first hero it meets on the way (in the replay
    -- of 2026-11-10 23-10 it burst on you in the air), for Damage 60 and a 32% slow within Radius 6.5 m.
    -- His aim preview isn't where it lands: it sat 26-31 m from it, on him
    motion = "arc",
    speed = 1600,                                 -- m_flBulletSpeed
    gravity_scale = 1.0,                          -- m_flBulletGravityScale
    radius_prop = "Radius",                       -- 6.5 m, +2 m with the third upgrade
    radius = 6.5,
    blocked_by = { "hero" },                      -- m_nAbilityTargetTypes ALL: any hero bursts it
    -- m_ExplodeParticle: Debug Mode logs how far from the drawn burst it really went off
    skip = { "kelvin_ice_grenade_explode" },
  },
  -- Nurse Hallow is hero_nurse (heroes.vdata, build 6860); ability_nurse_leech_therapy is her
  -- ESlot_Signature_1
  {
    id = "nurse_leech_therapy",
    name = "Leech Therapy",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Nurse Hallow",
    hero_image = "panorama/images/heroes/nurse_sm_psd.vtex_c",
    hero_id = 87,                                 -- hero_nurse.m_HeroID
    image = "panorama/images/hud/abilities/nurse/leech_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_nurse_leech_therapy",
    -- A jar of leeches lobbed as a bullet (m_mapWeaponInfos.primary: m_flBulletSpeed 1315,
    -- m_flBulletGravityScale 1.6) after AbilityCastDelay 0.1 s: the weapon reads
    -- "ability_nurse_leech_therapy" (2026-11-11). Where it breaks, enemies within Radius 6.5 m get
    -- its leeches (DPS 23 for AbilityDuration 5 s). Drawn as Frost Grenade is: the lob and the area
    -- it lands in, timed to the landing, gone as it lands.
    -- shortcut: the LeechCount 4 leeches it leaves crawl and lunge at enemies near them for
    -- LeechHuntLifetime 9 s (LeechCrawlRadius 8 m); nothing is drawn for those
    motion = "arc",
    speed = 1315,                                 -- m_flBulletSpeed
    gravity_scale = 1.6,                          -- m_flBulletGravityScale
    radius_prop = "Radius",                       -- 6.5 m in vdata
    radius = 6.5,
    -- shortcut: taken to break on the first hero in its way, as Frost Grenade does
    -- (m_nAbilityTargetTypes ALL_ENEMY); unseen
    blocked_by = { "hero" },
    skip = { "nurse_jar_explosion" },             -- m_ExplodeParticle and m_MissedJarImpactParticle
  },
  {
    id = "paige_captivating_read",
    name = "Captivating Read",
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    hero = "Paige",
    image = "panorama/images/hud/abilities/bookworm/bookworm_blindinglight_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_bookworm_aoemagic",
    -- Ground-targeted circle (LOCATION_GROUND, SHAPE_CIRCLE) within AbilityCastRange 30 m, after
    -- AbilityCastDelay 0.15 s: it goes off DetonationDelay 1.25 s on for Damage 90 and a root
    -- (ImmobilizeDuration 1 s) within Radius. Nothing flies: the area's own tell
    -- (m_AreaModifier.m_AreaWarningEffect) marks it, as Radiant Daggers' does.
    -- In game (2026-11-11) the tell reaches an enemy's client 0.13 s after her
    -- ability_excalibur_cast clip, but its first control point is on Paige: every area was drawn
    -- on her (replay 12-56-39), not where it fell. Logged in game (2026-11-11): CP0 0 m from her
    -- at the cast, CP1 5-6 m and nearing as she walked to it, CP2 a fixed point 40-47 m off
    -- (beyond her 30 m range; the furthest point drew there). The area is CP1.
    warning_cp = 1,
    particles = { "bookworm_aoe.vpcf" },          -- the .vpcf keeps it off _explode, _cast and _slow
    warning = "bookworm_aoe.vpcf",
    motion = "arc",
    radius_prop = "Radius",                       -- 7.5 m in vdata, scales with spirit range
    radius = 7.5,
    gravity_scale = 0,
    duration_prop = "DetonationDelay",            -- 1.25 s from the tell to the blast
    duration = 1.25,
  },
  -- Paradox is hero_chrono (heroes.vdata, build 6860). Her slots are citadel_ability_chrono_pulse_grenade,
  -- _time_wall, _kinetic_carbine (a buff on her own gun, left out) and _swap
  {
    id = "paradox_pulse_grenade",
    name = "Pulse Grenade",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Paradox",
    hero_image = "panorama/images/heroes/chrono_sm_psd.vtex_c",
    hero_id = 10,                                 -- hero_chrono.m_HeroID
    image = "panorama/images/hud/abilities/chrono/chrono_time_bomb_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_chrono_pulse_grenade",
    -- A grenade lobbed as a bullet (m_mapWeaponInfos.primary: m_flBulletSpeed 1600,
    -- m_flBulletGravityScale 1.0) after AbilityCastDelay 0.2 s: the weapon reads
    -- "citadel_ability_chrono_pulse_grenade" (2026-11-11). Where it lands it pulses every
    -- PulseInterval 0.8 s for AbilityDuration 3.2 s, PulseDamage 35 within Radius 5.5 m, and
    -- RadiusIncreasePerPulse 1 m wider each time. Drawn as Leech Therapy is: the lob and its first
    -- pulse's area, timed to the landing.
    -- shortcut: the pulses after the first, each 1 m wider, are not drawn; draw the field while it
    -- is up if standing next to it gets you hit
    motion = "arc",
    speed = 1600,                                 -- m_flBulletSpeed
    gravity_scale = 1.0,                          -- m_flBulletGravityScale
    radius_prop = "Radius",                       -- 5.5 m in vdata, scales with spirit range
    radius = 5.5,
    -- shortcut: taken to break on the first hero in its way, as Frost Grenade does
    -- (m_nAbilityTargetTypes ALL_ENEMY); unseen
    blocked_by = { "hero" },
    skip = { "chrono_time_bomb" },                -- m_AreaEffect, _preview and the tracer: the bullet
                                                  -- alone draws it
  },
  -- Rat King is hero_ratking (heroes.vdata, build 6860). His slots are ability_ratking_scrap_grenade,
  -- _ratnibble, _ratarmor (a buff on him, left out) and _standard_bearer, the ultimate
  {
    id = "ratking_scrap_grenade",
    name = "Scrap Grenade",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Rat King",
    hero_image = "panorama/images/heroes/ratking_sm_psd.vtex_c",
    hero_id = 84,                                 -- hero_ratking.m_HeroID
    image = "panorama/images/hud/abilities/ratking/ratking_grenade_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_ratking_scrap_grenade",
    -- A grenade thrown as a projectile entity (m_mapProjectileInfos.primary: m_flSpeed 1300,
    -- m_flUpSpeed 300, m_flGravityScale 1.85); none of his casts logged a bullet (2026-11-11). It
    -- lands, blows Detonations 3 times, shrapnel at all within ShrapnelSphereRadius 8 m, and after
    -- each blast but the last hops on (BounceGrenadeSpeed 1200) towards a hero within 30 m
    -- (m_flBounceTargetDistanceCheck 1200 u), straight up with none. Followed hop to hop, its area
    -- drawn where each hop comes down. In the replay (2026-11-11 15-14-26) it blew 0.7-0.75 s after
    -- it landed, then rose out of sight
    particles = { "ratking_scrap_grenade_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off
    projectile = "ratking_scrap_grenade_projectile.vpcf",    -- _preview, _trail, _model and _halo
    motion = "arc",
    gravity_scale = 1.85,                         -- m_flGravityScale
    radius_prop = "ShrapnelSphereRadius",         -- 8 m in vdata, scales with spirit range
    radius = 8,
    -- FirstBounceDetonateTimer 0.8, AdditionalBounceDetonateTimer 0.7, FinalBounceDetonateTimer 1.5
    -- shortcut: the third upgrade's 4th detonation (0.8, 0.7, 0.7, 1.5) is timed 1.5 on its third
    -- landing; read Detonations if that one hits early
    arm = { 0.8, 0.7, 1.5 },
    blocked_by = { "ally" },                      -- m_nAbilityTargetTypes ALL_ENEMY
    hit_arm = true,                               -- PBF_StartDetonateTimeOnHitTarget: a hero starts its fuse too
  },
  {
    id = "ratking_rule_ratannia",
    name = "Rule, Ratannia!",
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Rat King",
    image = "panorama/images/hud/abilities/ratking/ratking_flag_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_ratking_standard_bearer",
    -- The slam only: he charges with his flag (not drawn), leaps (m_flPlantLeapRiseDuration 0.6 s,
    -- m_flPlantLeapHoverDuration 0.1 s) and slams it down at m_flPlantLeapSlamSpeed 1500 u/s; it blows
    -- m_flExplodeTimer 0.25 s later for Damage 200 within Radius 20 m. Its m_AnticipationParticle is a
    -- ground decal (C_OP_RenderProjected) at its CP0, whose rays emit for 0.25 s: in the replay
    -- (2026-11-11 15-14-26) they shot out 0.25 s before the blast, as he came down
    -- shortcut: timed 0.25 s from that tell; if it reaches the client earlier (at the leap, ~1 s
    -- before), Debug Mode's "particle ...anticipation" against the hit says so: set `duration` to it
    particles = { "ratking_standard_bearer_anticipation.vpcf" }, -- the .vpcf keeps it off its children
    warning = "ratking_standard_bearer_anticipation.vpcf",
    motion = "arc",
    radius_prop = "Radius",                       -- 20 m in vdata, +8 m with the second upgrade
    radius = 20,
    gravity_scale = 0,
    duration = 0.25,                              -- m_flExplodeTimer
  },
  -- Rem is hero_familiar (heroes.vdata, build 6860). Pillow Toss is ability_familiar_ability02 (his
  -- ESlot_Signature_1) and Nap Time ability_familiar_ability01 (ESlot_Signature_4)
  {
    id = "rem_pillow_toss",
    name = "Pillow Toss",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Rem",
    hero_image = "panorama/images/heroes/familiar_sm_psd.vtex_c",
    hero_id = 79,                                 -- hero_familiar.m_HeroID
    image = "panorama/images/hud/abilities/familiar/familiar_pillow_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_familiar_ability02",
    -- A pillow thrown (m_mapProjectileInfos.primary, citadel_projectile: m_flSpeed 1300, m_flUpSpeed
    -- 120, m_flGravityScale 0.5) after AbilityCastDelay 0.3 s. It bursts on the first enemy or wall
    -- it hits (PBF_DetonateOnHitTarget | OnHitWorld): Damage 75, a toss and a fading slow within
    -- Radius 5 m. In game (2026-11-11) the pillow raised no particle event: the entity walk found it
    -- 0.26 s after his ability_hit_the_sack_toss clip, which plays as it leaves.
    -- Drawn as a lane, it was lobbed over it (replays 2026-11-20 15-49, 15-50): aimed up, it climbed
    -- and came down on you, and every hit then was its 5 m burst, 2-6.5 m off a 0.9 m lane Evade had
    -- stepped out of. So it is an arc, lobbed from his toss clip as Consecrating Grenade's is, the
    -- pillow taking over once found, its 5 m burst where it meets you or the floor.
    -- shortcut: no `contact`, so a flat throw is dodged by its whole 5 m round, not a step off its
    -- way; a lob lands near enough that a step off is still in its burst
    particles = { "familiar_pillow_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _cast and _explode
    projectile = "familiar_pillow_projectile.vpcf",
    motion = "arc",
    gravity_scale = 0.5,                          -- m_flGravityScale
    lob_anim = { ability_hit_the_sack_toss = true },
    lob_speed = 1300,                             -- m_flSpeed
    lob_up = 120,                                 -- m_flUpSpeed
    radius_prop = "Radius",                       -- 5 m, +2 m with the second upgrade
    radius = 5,
    -- you alone: it hits only his enemies (ALL_ENEMY), and "hero" would also end it on his allies
    blocked_by = {},
  },
  {
    id = "sinclair_rabbit_hex",
    name = "Rabbit Hex",
    cc = true, -- it hexes you, no weapon or ability: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Sinclair",
    image = "panorama/images/hud/abilities/magician/magician_animalcurse_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_magician_animalhexarea",
    -- Lobbed at a spot within AbilityCastRange 24 m after AbilityCastDelay 0.15 s (m_flSpeed 3500, too fast
    -- to follow). Where it lands m_AreaWarningEffect marks the area and, DetonationDelay 0.9 s on, every
    -- enemy hero within Radius 6 m is a rabbit for HexDuration 2 s. In a match (2026-11-21) its ring came
    -- 0.14 s after his cast clip and the hex 0.92 s after the ring, its burst (_hex_aoe) at 0.90
    -- The ring's CP0 is on Sinclair: a beam (_hex_curse_beam) runs from it to CP1, where the ring
    -- (_edge, C_INIT_RingWave) and its floor disc (_proj) sit, CP2.x its radius (the .vpcf, 2026-11-21).
    -- On CP0 it was drawn on him (replay 01-10-53), as Captivating Read's once was
    warning_cp = 1,
    particles = { "magician_hex_area_warning.vpcf" },
    warning = "magician_hex_area_warning.vpcf",
    motion = "arc",
    radius_prop = "Radius",                       -- 6 m in vdata, scales with spirit range
    radius = 6,
    gravity_scale = 0,                            -- nothing to follow: the ring is the area
    duration_prop = "DetonationDelay",            -- 0.9 s from the ring to the hex
    duration = 0.9,
  },
  {
    id = "solomon_develop_queen",
    name = "Develop Queen",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Solomon",
    image = "panorama/images/hud/abilities/chess/chessmaster_queen_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_chessmaster_queen",
    -- Cast at a spot within AbilityCastRange 30 m: m_AreaWarningEffect marks it through AbilityCastDelay
    -- 0.75 s, then the queen is lobbed there (m_flSpeed 1900) and lands for Damage 120 and a slow
    -- ("ability_chessmaster_queen/slow", SlowPercent 15). In game (2026-11-23) the slow came on you 0.74 s
    -- and the damage 0.78 s after his ability_queen_end clip, 19.4 m off; her stomp_impact came 0.73-0.76 s
    -- after her warning, 5 casts of 5. Her squares then knock up: "Develop Queen Slam".
    -- Drawn 3.5 m round, it was too small: hit from outside it (replay 2026-11-23 15-52). Its .vpcf
    -- sizes it by CP2.x (C_INIT_InitFloat to the radius), its life CP2.y
    -- In game CP2.x read 8.9 m (2026-11-23); 7 m stands until it reads
    particles = { "chessmaster_queen_warning_cast.vpcf" },
    warning = "chessmaster_queen_warning_cast.vpcf",
    motion = "arc",
    radius_cp = 2,
    radius = 7,
    gravity_scale = 0,                            -- nothing to follow: the warning is the area
    duration = 0.75,                              -- AbilityCastDelay
  },
  {
    id = "solomon_develop_queen_slam",
    name = "Develop Queen Slam",
    cc = true, -- it knocks you up and stuns you: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Solomon",
    image = "panorama/images/hud/abilities/chess/chessmaster_undoqueen_psd.vtex_c", -- her recall's icon
    ability = "ability_chessmaster_queen",
    -- As she lands, her squares light up the way a queen moves: TileSteps 3 out along each of 8 lines,
    -- 24 stomp_post_warning particles in the same frame (2026-11-23). m_flInitialTileDelay 1.2 s on, the
    -- first of them blows (aura_explosion), and each step out m_flTimeBetweenTiles 0.15 s after the last:
    -- Damage 120, a toss up (modifier_citadel_tossup) and a knockdown, StunDuration 1.25 s. In game it came
    -- on you 1.35 s after she landed: a second step's square. Each square is its own area, on its CP0,
    -- sized by CP1.x (its .vpcf's radius, 300 u when unset).
    -- shortcut: every square timed 1.2 s, so the outer steps' hits are drawn 0.15-0.3 s early; the
    -- squares are drawn round. CP1.x read 2.5 m in game (2026-11-23), which stands until it reads
    particles = { "chessmaster_queen_stomp_post_warning.vpcf" },
    warning = "chessmaster_queen_stomp_post_warning.vpcf",
    outline = true,                               -- 24 at once: rings alone, the game lights the squares
    motion = "arc",
    radius_cp = 1,
    radius = 2.5,
    gravity_scale = 0,                            -- nothing to follow: each square is its area
    duration = 1.2,                               -- m_flInitialTileDelay
  },
  -- Vindicta is hero_hornet (heroes.vdata, build 6860). Her slots are citadel_ability_hornet_chain
  -- (Stake), _leap (Flight, moves her only, left out), _sting (Crow Familiar) and _snipe (Assassinate)
  {
    id = "vindicta_stake",
    name = "Stake",
    cc = true, -- it tethers you in place: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Vindicta",
    hero_image = "panorama/images/heroes/hornet_sm_png.vtex_c", -- a .png source, unlike the other heroes' _psd
    hero_id = 3,                                  -- hero_hornet.m_HeroID
    image = "panorama/images/hud/abilities/hornet/vindicta_stake_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_hornet_chain",
    -- A stake lobbed as a bullet (PROJECTILE_FIRED_AS_BULLET; m_mapWeaponInfos.primary: m_flBulletSpeed
    -- 1600) after AbilityCastDelay 0.2 s: "bullet from citadel_ability_hornet_chain" in game, 0.21 s
    -- after the click (2026-11-11). Where it lands it tethers every enemy within CaptureRadius 9 m for
    -- ChainDuration 1.75 s, held within ChainLength 9 m of it. In the replay (2026-11-11 18-05-06) it
    -- dropped to the ground ~12 m ahead, under her aim preview's ring.
    -- shortcut: its weapon info sets no gravity, so weapon_info_base's m_flBulletGravityScale 0.8 is
    -- taken; Debug Mode logs how far from the drawn landing its burst really went off
    motion = "arc",
    speed = 1600,                                 -- m_flBulletSpeed
    gravity_scale = 0.8,
    radius_prop = "CaptureRadius",                -- 9 m in vdata, +2 m with the third upgrade
    radius = 9,
    -- shortcut: taken to stop on the first hero in its way, as Frost Grenade does
    -- (m_nAbilityTargetTypes ALL_ENEMY); unseen
    blocked_by = { "hero" },
    skip = { "hornet_grenade_explode" },          -- m_ExplodeParticle: where it really landed
  },
  -- Warden is hero_warden (heroes.vdata, build 6860). His slots are ability_warden_crowd_control
  -- (Alchemical Flask), _high_alert (Willpower, a buff on him, left out), _lock_down (Binding Word)
  -- and _riot_protocol (Last Stand, left out)
  {
    id = "warden_alchemical_flask",
    name = "Alchemical Flask",
    hero = "Warden",
    hero_image = "panorama/images/heroes/warden_sm_psd.vtex_c",
    hero_id = 25,                                 -- hero_warden.m_HeroID
    image = "panorama/images/hud/abilities/warden/warden_crowd_control_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_warden_crowd_control",
    -- A flask thrown as a projectile entity (m_mapProjectileInfos.primary: m_flSpeed 980, m_flUpSpeed
    -- 385, m_flGravityScale 1.96) after AbilityCastDelay 0.1 s. It bursts where it lands: Damage 60, a
    -- 16% slow and -30% weapon damage within Radius 5.5 m. Drawn as Frost Grenade is, timed to the landing.
    -- shortcut: taken to break on the first hero in its way, as Frost Grenade does (m_nAbilityTargetTypes
    -- ALL_ENEMY); unseen from an enemy's side. Debug Mode's "recent" lines time it if it bursts early
    particles = { "warden_flask_grenade_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off the
    projectile = "warden_flask_grenade_projectile.vpcf",    -- cast's warden_flask_grenade and its children
    motion = "arc",
    gravity_scale = 1.96,                         -- m_flGravityScale
    radius_prop = "Radius",                       -- 5.5 m in vdata, +2 m with the third upgrade
    radius = 5.5,
    blocked_by = { "hero" },
  },
  -- Viscous is hero_viscous (heroes.vdata, build 6860). His slots are viscous_goo_grenade (Splatter),
  -- _restorative_goo (The Cube, on an ally, left out), _telepunch (Puddle Punch, left out for now: its
  -- portal goes on any surface, floor, wall or ceiling, and punches out along its normal) and
  -- _goo_bowling_ball (Goo Ball, the ultimate, left out for now)
  {
    id = "viscous_splatter",
    name = "Splatter",
    hero = "Viscous",
    hero_image = "panorama/images/heroes/viscous_sm_psd.vtex_c",
    hero_id = 35,                                 -- hero_viscous.m_HeroID
    image = "panorama/images/hud/abilities/viscous/viscous_goo_ball_psd.vtex_c", -- m_strAbilityImage
    ability = "viscous_goo_grenade",
    -- A goo ball thrown as a projectile entity (m_mapProjectileInfos.primary: m_flSpeed 1600,
    -- m_flUpSpeed 200) that bursts for Damage 55 within Radius 5 m each time it hits the ground and
    -- bounces on, MaxBounces 2 (+1 with the third upgrade), leaving a slowing puddle (not drawn).
    -- Followed bounce to bounce like Scrap Grenade, with no fuse: each landing is its own hit.
    -- shortcut: its projectile gives no m_flGravityScale, taken as 1; if its areas land short or long,
    -- Debug Mode's "flight" line under it says by how much
    particles = { "viscous_sticky_grenade_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _debuff
    projectile = "viscous_sticky_grenade_projectile.vpcf",
    motion = "arc",
    radius_prop = "Radius",                       -- 5 m in vdata, +1.5 m with the first upgrade
    radius = 5,
    -- shortcut: its own projectile class (m_nBehaviors "") hides whether a hero bursts it; taken from
    -- m_flTriggerRadius 12 u and ALL_ENEMY that he does. Drop this if it flies through you in game
    blocked_by = { "hero" },
  },
  -- Venator is hero_priest (heroes.vdata, build 6860). His slots are ability_priest_flashbang
  -- (Consecrating Grenade), _knockback (Gutshot), _beartrap and _weaponswap (his crossbow, a buff on
  -- him, left out)
  {
    id = "venator_consecrating_grenade",
    name = "Consecrating Grenade",
    hero = "Venator",
    hero_image = "panorama/images/heroes/priest_sm_psd.vtex_c",
    hero_id = 65,                                 -- hero_priest.m_HeroID
    image = "panorama/images/hud/abilities/priest/priest_grenade_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_priest_flashbang",
    -- A grenade thrown as a projectile entity (m_mapProjectileInfos.primary: m_flSpeed 2100, m_flUpSpeed
    -- 100, m_flGravityScale 0.7); none of his casts logged a bullet (2026-11-11). Its first touch of the
    -- world starts BounceLifetime 0.5 s (PBF_StartDetonateTimeOnHitWorld) while it bounces on, its speed
    -- along the ground kept (m_flFriction 0); it blows then wherever it is, Damage 35 within Radius 4.5 m,
    -- or at once on an enemy it hits. In the replay (2026-11-11 18-03-20) it blew ~0.75 s after the throw,
    -- well past where it first came down
    particles = { "priest_flashbang_proj.vpcf" }, -- m_particle; the .vpcf keeps it off _model and _trail
    projectile = "priest_flashbang_proj.vpcf",
    motion = "arc",
    gravity_scale = 0.7,                          -- m_flGravityScale
    radius_prop = "Radius",                       -- 4.5 m in vdata, +1.5 m with the second upgrade
    radius = 4.5,
    arm = 0.5,                                    -- BounceLifetime
    -- shortcut: the fall turned back up at m_flBounceVerticalReductionRatio 0.5; m_flElasticity 500 and
    -- BounceGrenadeSpeed 1100 are unread. Debug Mode's arc against where it blew times them
    bounce = 0.5,
    -- In the replay (2026-11-11 18-26-32) it was thrown straight at you and blew on you 0.34 s after his
    -- throw clip, 18 m off, before a scan had found it: its arc starts from the clip, and ends on you
    -- when it runs into you (PBF_DetonateOnHitTarget, no fuse)
    lob_anim = { ability_flashbang = true, ability_flashbang_run = true },
    lob_speed = 2100,                             -- m_flSpeed
    lob_up = 100,                                 -- m_flUpSpeed
    -- you alone: it hits only his enemies (ALL_ENEMY), and "hero" would also end it on his allies
    blocked_by = {},
    -- It blows on you only if it touches you: m_flTriggerRadius 25 u and your half-width, and slack for
    -- the aim read off his clip, whose arc passed 1-2 m beside you as it hit (replay 2026-11-11
    -- 18-35-56). Coming at you, the area is that round on its way, to step off, not its 4.5 m blast.
    -- shortcut: 1.5 m is a guess; Debug Mode's "m across its aim" line on each grenade measures it
    contact = 1.5,
  },
}
