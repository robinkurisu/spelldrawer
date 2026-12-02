-- "cone" spells: a melee fan in front of the hero that turns with his aim while the swing is up.
-- Besides the fields in spells/all.lua, a "cone" entry has:
--
--   range_prop    ability property holding the cone's reach
--   range         reach in meters when range_prop is missing (default 5)
--   angle_prop    ability property holding the cone's full width in degrees
--   angle         full width in degrees when angle_prop is missing (default 60)
--   base          meters a side the cone is already wide at the hero (Sand Blast's wave): its sides,
--                 `angle` apart, then meet behind him, and it is drawn and dodged from him on
--   sweep_from    seconds into the cast the drawn sweep leaves the hero (default 0): it is at the
--                 cone's end as it hits
--   charge_width  "line": half-width in meters of the wind-up's lane (`charge_anim`), where one cast
--                 sends several shots abreast (Rallying Charge); each shot's own lane keeps `width`
--   flat          "line": true for a flyer that burns the ground under it (Bookwyrm): its lane runs
--                 level along the floor below it, whatever its own height and climb
--   warning_cp    control point number of the `warning` particle that marks the area (default: its first)
--   cone_particle particle substring the swing spawns on the hero; it starts the fan where the
--                 ability has neither a cast delay nor a wind-up modifier (an instant melee)
--   cone_time     seconds after the trigger when the fan ends (default: when the trigger is gone),
--                 for a particle that lingers past the moment the spell goes off

return {
  -- Bebop is hero_bebop internally (heroes.vdata, build 6860)
  {
    id = "bebop_exploding_uppercut",
    name = "Exploding Uppercut",
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Bebop",
    hero_image = "panorama/images/heroes/bebop_sm_psd.vtex_c",
    hero_id = 15,                                 -- hero_bebop.m_HeroID
    image = "panorama/images/hud/abilities/bebop/bebop_uppercut_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_uppercut",          -- hero_bebop ESlot_Signature_1 (heroes.vdata:27463)
    -- Instant cast (m_eAbilityActivation CITADEL_ABILITY_ACTIVATION_INSTANT_CAST, abilities.vdata:34453),
    -- AbilityCastDelay 0 (:34525), AbilityChannelTime 0 (:34532), and no modifier on Bebop: the
    -- ability's modifiers are m_UppercutModifier on the victim and m_BuffModifier/m_ClipModifier
    -- once it lands. So `aim` never arms and the swing particle is the only signal there is.
    particles = { "bebop_uppercut_activate.vpcf" }, -- m_UppercutAttackData.m_MeleeActivateParticle (:34991):
                                                    -- the .vpcf keeps it off the _light/_model/_smoke/
                                                    -- _streak children, the _impact and _perk effects
    cone_particle = "bebop_uppercut_activate.vpcf",
    -- The wind-up lives in that particle's children, not in a cast delay: bebop_uppercut_swing_arc.vpcf
    -- (the arc the fist draws) has m_flDelay 0.2 and the light 0.25 (bebop_uppercut_activate.vpcf:222,
    -- :202; model, ground and smoke 0.2). The attack data agrees: m_MovementSpeedCurve
    -- (abilities.vdata:34930) drops to 0 speed at 0.456761 of its 0.6 s domain (:34989), so the lunge
    -- stops and the punch lands around 0.27 s after the cast.
    -- Drawn from the particle on, not from the fist's 0.2 s: Evade only reacts to what is drawn,
    -- and that 0.1 s was too short even to parry
    cone_time = 0.3,                               -- the punch lands ~0.27 s in; the particle runs on
    motion = "cone",
    range_prop = "MeleeAttackLength",              -- 6 m (:34469), scales with melee range (EMeleeRange)
    range = 6,
    angle = 120,                                   -- MeleeHalfAngle 60 (:34465) is a HALF angle and
                                                   -- angle_prop is read as the full width: 2 * 60
  },
  {
    id = "celeste_light_eater",
    name = "Light Eater",
    hero = "Celeste",
    image = "panorama/images/hud/abilities/unicorn/unicorn_flare_psd.vtex_c",
    ability = "ability_unicorn_radiantblast",
    -- INSTANT_CAST, targeting shape CONE, AbilityCastDelay 0.3 s. An enemy's cast delay doesn't reach
    -- the client, so the fan starts from her cast clip. Its m_CastParticle (unicorn_radiant_blast)
    -- is no tell: on an enemy it came with the blast, 0.01-0.04 s before the damage, 10 casts of 10,
    -- and her clip 0.28 s before it, 0.31 s before the hit (Debug Mode log, 2026-11-13)
    charge_anim = { ability_unicorn_radiant_blast = 0.3 },
    charge_max = 0.4,
    cone_time = 0.3,                              -- AbilityCastDelay: the blast goes off and the fan goes
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 10 m in vdata, +3 m with the second upgrade
    range = 10,
    -- shortcut: TargetingConeAngle 70 read as the full width, as it shipped before; Rend's showed
    -- that property is the half angle, so a hit from beside the fan says to draw it 140 wide.
    -- m_flHitConeAngleExtra 30 deg widens hit detection only; ExtraSweepRadius 2 m reaches past the fan
    angle_prop = "TargetingConeAngle",
    angle = 70,
  },
  -- Drifter is hero_drifter internally (heroes.vdata, build 6860). His slots are drifter_blood_blast
  -- (Rend), drifter_shadow_mark (Stalker's Mark), ability_drifter_hunger and drifter_darkness
  {
    id = "drifter_rend",
    name = "Rend",
    -- it hit for 526-880 (7 hits, 2026-11-13), one of them 740 with Shadow Transformation kept back
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    low_danger = 5,                               -- its danger level at low health (evade.lua's LOW_HEALTH)
    hero = "Drifter",
    hero_image = "panorama/images/heroes/drifter_sm_psd.vtex_c",
    hero_id = 64,                                 -- hero_drifter.m_HeroID
    image = "panorama/images/hud/abilities/drifter/drifter_claw_psd.vtex_c",
    ability = "drifter_blood_blast",
    -- Instant cast (TARGETING_SHAPE_CONE) with AbilityCastDelay 0.4 s, then a sweep of claw bullets
    -- (m_flBulletSpeed 10000) through the cone. An enemy's cast delay doesn't reach the client, so
    -- the fan starts off m_ChargeParticle, the glowing claws on him through the wind-up (replay
    -- 2026-11-09 23-39). m_AreaParticle drifter_claw.vpcf only shows the slashes once they hit
    particles = { "drifter_claw_channel.vpcf" },
    cone_particle = "drifter_claw_channel.vpcf",
    cone_time = 0.45,                             -- cast delay 0.4 + 16 m at 10000 u/s
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 16 m in vdata, scales with spirit range
    range = 16,
    -- TargetingConeAngle 50 is the HALF angle: he hit from 39 and 56 deg off his aim (526 and 880,
    -- 2026-11-13) with the fan drawn 25 a side. No `angle_prop`: it is read as the full width.
    -- ExtraSweepConeAngle 60 over ExtraSweepRange 3 m at his feet is left out
    angle = 100,
  },
  -- Victor is hero_frank (heroes.vdata, build 6860). Pain Battery is ability_frank_shocktarget2, his
  -- ESlot_Signature_1; his clips live under models/heroes_wip/frank/clips
  {
    id = "frank_pain_battery",
    name = "Pain Battery",
    danger = 2, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Victor",
    hero_image = "panorama/images/heroes/frank_sm_psd.vtex_c",
    hero_id = 66,                                 -- hero_frank.m_HeroID
    image = "panorama/images/hud/abilities/frank/frank_pain_battery_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_frank_shocktarget2",
    -- INSTANT_CAST, TARGETING_SHAPE_CONE: after AbilityCastDelay 0.35 s, BoltCount 7 bolts (bullets,
    -- m_flBulletSpeed 10000) spread SpreadAngle 40 deg at the one enemy (AbilityUnitTargetLimit 1) he
    -- picks in m_flTargetingConeAngle 100 within AbilityCastRange 28 m; Damage 100. Too fast to walk or
    -- dash out of: as Napalm's, Counterspell (or an escape item) answers it from his clip.
    -- shortcut: the clip's lead is vdata's cast delay plus 28 m of flight, unmeasured on an enemy; Debug
    -- Mode's "anim" and "you lost health" lines time it. A target he picks off his aim isn't drawn
    charge_anim = { ability_pain_battery = 0.4 },  -- cast delay 0.35 + up to 0.07 s of flight
    -- m_strCastDelaySound, as the cast delay starts: a bot recasting every 1.5 s played no new clip
    -- for every other cast (replay 2026-11-28 15-09, 4 of 8 undrawn)
    -- shortcut: that the sound's source is his pawn is unmeasured; Debug Mode's cast probe shows it
    cast_sound = "Frank.Pain.Battery.Cast",
    charge_max = 0.5,
    cone_time = 0.45,
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 28 m in vdata, scales with spirit range
    range = 28,
    -- Not the 100 deg targeting cone: the 7 bolts land within ~1-2 m of their target from ~25 m (replay
    -- 2026-11-28 15-09, 8 casts). 1 m a side at him (bullet radius 0.5 m and your half-width), 10 deg
    -- wide: 3.2 m a side at 25 m
    base = 1,
    angle = 10,
  },
  {
    id = "infernus_napalm",
    name = "Napalm",
    danger = 2, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Infernus",
    image = "panorama/images/hud/abilities/inferno_molotov_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_incendiary_projectile",
    -- As Sand Blast's, a wave along his aim (m_mapProjectileInfos.primary, modifier_cone_wave_projectile;
    -- PBF_OnlyTouchWorld: through heroes, stopped by walls) at m_flSpeed 3500 u/s after AbilityCastDelay
    -- 0.1 s, for AbilityCastRange 20 m: InitialWidth 1 m at him, GrowthPerMeter 0.5 m, so 11 m wide at
    -- its end. Damage 40, then a burn, a 28% slow and 16% more damage from him for DebuffDuration 8 s.
    -- In game (2026-11-21) his incendiary_napalm_throw clip came 0.08 s after a cast copied from yours,
    -- and the burn was on you 0.16 s after the clip from 10.8 m; nothing of it was seen sooner.
    -- No walk or dash gets out of a wave that wide that soon: Counterspell blocks it, from the clip
    charge_anim = { incendiary_napalm_throw = 0.15 }, -- the wave 0.04 s after the clip, 10 m out 0.11 s later
    charge_max = 0.3,
    cone_time = 0.3,                              -- to its 20 m end: 0.04 + 0.23 s, and the simulator's
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 20 m in vdata
    range = 20,
    -- Its own shape: 0.5 m a side at him (`base`), 0.25 m wider a side each meter, so its sides are
    -- 2 * atan(0.25) apart and meet 2 m behind him
    base = 0.5,
    angle = 28,
    sweep_from = 0.04,                            -- the drawn sweep leaves him as the wave does
  },
  -- Lash is hero_lash (heroes.vdata, build 6860). Grapple (citadel_ability_lash) only moves him and
  -- Flog (ability_lash_flog) is left out. None of his particles reached the client in the replay
  -- (2026-11-10 23-24), only his clips and the mark his ultimate puts on you
  {
    id = "lash_ground_strike",
    name = "Ground Strike",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Lash",
    hero_image = "panorama/images/heroes/lash_sm_psd.vtex_c",
    hero_id = 31,                                 -- hero_lash.m_HeroID
    image = "panorama/images/hud/abilities/lash/lash_death_slam_psd.vtex_c", -- m_strAbilityImage, as vdata names it
    ability = "citadel_ability_lash_down_strike",
    -- He drives down from the air (StrikeVelocity 50 m/s), or smashes from where he stands, after
    -- AbilityCastDelay 0.15 s, and a wave runs out in front of him at m_flDamageWaveSpeed 4000 u/s.
    -- His clip starts the fan, where he will come down: from his feet along his aim, kept
    -- MinAimAngle 60 deg down at least, to the ground, facing his aim; aimed again each frame of the
    -- dive, as he steers it (left at the clip's aim he landed a median 4.0 m off, 2026-11-18). It hits
    -- the clip's time below plus that dive at StrikeVelocity. On the ground that dive is nothing: it
    -- hit you 0.20-0.24 s after his legsmash clip, 6 hits (2026-11-10). From the air: at 0.08 s
    -- (the cast delay left after his clip) he landed 0.11-0.14 s after the drawn hit, 8 dives of 8
    -- (replay 23-46), so 0.2.
    -- shortcut: the dive taken as straight along his clamped aim; he landed 2.4-3.3 m from the drawn
    -- spot. Debug Mode logs how far along and across his aim, and how long after its hit (his
    -- landing_impact clip)
    charge_anim = {
      ability_groundstrike_legsmash = 0.2,
      ability_groundstrike_airdrop_start = 0.2,
    },
    charge_max = 0.5,                             -- at least; a longer dive keeps it up to its hit
    dive_speed = 1968.5,                          -- StrikeVelocity 50 m/s, in u/s
    dive_pitch = 60,                              -- MinAimAngle
    aim_land = 40,                                -- meters his dive is traced for the ground
    cone_time = 0.2,                              -- the simulator's: the smash from the ground
    motion = "cone",
    range_prop = "Radius",                        -- 10 m in vdata
    range = 12,
    -- shortcut: m_flDamageFrustumAngle read as the full width; a hit from beside the fan says it is half
    angle = 120,
  },
  -- Mina is hero_vampirebat (heroes.vdata, build 6860). Her slots are ability_vampirebat_steallife
  -- (Rake), _batblink, _lovebites and _batswarm (left out)
  {
    id = "mina_rake",
    name = "Rake",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Mina",
    hero_image = "panorama/images/heroes/vampirebat_sm_psd.vtex_c",
    hero_id = 63,                                 -- hero_vampirebat.m_HeroID
    image = "panorama/images/hud/abilities/vampirebat/vampirebat_rake_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_vampirebat_steallife",     -- ESlot_Signature_1
    -- A slash at every enemy in a cone in front of her (TARGETING_SHAPE_CONE) after AbilityCastDelay
    -- 0.1 s. Drawn as a fan from her rake clip, the same standing or moving: in the replay
    -- (2026-11-12 16-35) the red slash showed 5-6 frames at 60 fps after she began to turn into it.
    -- shortcut: the clip's lead on the hit is vdata's cast delay, unmeasured on you; Debug Mode's
    -- "anim" and "you lost health" lines time it
    charge_anim = { vampirebat_ability_rake = 0.1 },
    charge_max = 0.2,
    cone_time = 0.1,                              -- the simulator's
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 10 m in vdata, scales with spirit range
    range = 10,
    -- shortcut: read as the full width, like Rend's; a hit from beside the fan says it is the half,
    -- or the preview's m_flTargetingConeAngle 140
    angle_prop = "TargetingConeAngle",
    angle = 60,
  },
  {
    id = "krill_sand_blast",
    name = "Sand Blast",
    cc = true, -- it disarms you: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Mo & Krill",
    image = "panorama/images/hud/abilities/grappler/grappler_throw_sand_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_throw_sand",
    -- A wave of sand thrown along his aim (m_mapProjectileInfos.primary, modifier_cone_wave_projectile)
    -- at m_flSpeed 3500 u/s after AbilityCastDelay 0.15 s: InitialWidth 5 m wide at him, GrowthPerMeter
    -- 0.5 m wider each meter, so 17.5 m wide at its 25 m. Drawn as a fan from his cast clip
    -- (m_strAG2CastingAction mo_krill_throw_sand; the clip file is ability_throw_sand), timed to the
    -- sand 15 m out: 0.15 + 0.17 s. In game (2026-11-11) the clip came with the cast and the hit
    -- 0.18 s after it from 7.6 m. His cast particle (digger_throw_sand_cast, 0.14 s after the clip)
    -- is left out: it stays on him ~0.8 s, and as a second trigger it drew the fan again 0.9 s after
    -- every cast, "hits in 0.14 s", for a Counterspell that was on cooldown from the real one
    charge_anim = { ability_throw_sand = 0.3 },
    charge_max = 0.3,
    cone_time = 0.3,                              -- the simulator's
    motion = "cone",
    -- 14 m by choice (2026-11-11), against AbilityCastRange 25 m in vdata: drawn at 25 it
    -- covered far more ground than the sand is seen to, and 11 of 25 casts from past 14 m missed.
    -- No `range_prop`: a caster's ability that did read would put the 25 m back
    range = 14,
    -- The wave's own shape: InitialWidth 5 m at him (`base`, a side), 0.25 m wider a side each meter,
    -- so its sides are 2 * atan(0.25) apart and meet 10 m behind him. As the 60 deg fan from his
    -- feet this was, it was 29 m wide at its end against the wave's 17.5 (replay 2026-11-11 12-07)
    base = 2.5,
    angle = 28,
    -- It does reach past that: of 47 casts with where you stood logged (2026-11-11) it hit 27 times, from
    -- 9.2 to 16.3 m and once from 24.2 m, with him aiming 9 to 20 deg down. Cut where his aim met
    -- the ground, as its PBF_OnlyTouchWorld projectile suggested, the wave ended 5-7 m out and
    -- every one of those hits came from past it: it runs along the ground whatever his pitch. The
    -- dust it shows is shorter than what it hits. Across his aim it hit from up to 4.3 m at 14 m
    -- and missed from 4.6 and 5.6 m, against the 6.0 m drawn there: a little wide, on one edge.
    -- The other 18 misses were from inside it, 5 in a row from one spot 12.1 m out: unexplained,
    -- perhaps something in its way (it stops on the world), and not its reach
    sweep_from = 0.1,                             -- the drawn sweep leaves him as the sand does: your
                                                  -- health went 0.21 s after the clip from 9 m,
                                                  -- 0.26 from 13, 0.28 from 16, 0.35 from 24
    -- shortcut: the simulator scores it as a plain 28 deg fan from his feet, narrower than this
    -- beside him; it only ever casts it straight at you
  },
  {
    id = "silver_go_for_the_throat",
    name = "Go For The Throat",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Silver",
    image = "panorama/images/hud/abilities/werewolf/werewolf_bite_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_werewolf_frenzy",
    -- Wolf form. A bite at every enemy in a cone in front of her (TARGETING_SHAPE_CONE) after
    -- AbilityCastDelay 0.2 s, more the lower their health. Drawn as a fan from her bite clip
    charge_anim = { ability_go_for_the_throat_idle = 0.2, ability_go_for_the_throat_haspath = 0.2 },
    charge_max = 0.3,
    cone_time = 0.2,                              -- the simulator's
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 7.5 m in vdata
    range = 7.5,
    -- shortcut: read as the full width, like Rend's; a bite from beside the fan says it is the half
    angle_prop = "TargetingConeAngle",
    angle = 40,
  },
  {
    id = "venator_gutshot",
    name = "Gutshot",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Venator",
    image = "panorama/images/hud/abilities/priest/priest_shotgun_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_priest_knockback",
    -- After AbilityCastDelay 0.25 s a 12-pellet blast (m_iBullets 12, 4300 u/s) knocks back every enemy in
    -- a cone in front of him (TARGETING_SHAPE_CONE), Damage 60, and stuns those it drives into a wall
    -- within WallStunDistance 7 m. Its bullets come too late to dodge ("bullet from
    -- ability_priest_knockback", 2026-11-11), so its wind-up clip starts the fan: standing, running,
    -- crouched, or with his crossbow out (models/heroes_wip/priest/clips). Timed to the cast delay and
    -- the pellets' 10 m at 4300 u/s.
    -- shortcut: the clips' lead on the blast is vdata's cast delay, unmeasured on an enemy Venator;
    -- Debug Mode's "anim" and "you lost health" lines time them
    charge_anim = {
      ability_knockback_start = 0.34,
      ability_knockback_run_start = 0.34,
      ability_knockback_crouch_start = 0.34,
      ability_knockback_crossbow_start = 0.34,
      ability_knockback_crossbow_crouch_start = 0.34,
    },
    charge_max = 0.4,
    cone_time = 0.34,                             -- the simulator's
    motion = "cone",
    range_prop = "AbilityCastRange",              -- 10 m in vdata, scales with spirit range
    range = 10,
    -- shortcut: read as the full width, like Go For The Throat's (his preview's m_flTargetingConeHalfWidth
    -- is 20); a blast from beside the fan says it is the half
    angle_prop = "TargetingConeAngle",
    angle = 60,
  },
  {
    id = "yamato_crimson_slash",
    name = "Crimson Slash",
    danger = 2, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Yamato",
    image = "panorama/images/hud/abilities/yamato/yamato_crimson_slash_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_healing_slash",
    -- A slash in front of her after AbilityCastDelay 0.3 s: Damage 55 within Radius 13 m and a
    -- FireRateSlow 30 for 4 s. Her clip is models/heroes_wip/yamato/clips/ability_healingslash_cast
    -- shortcut: the clip name is the file's, never logged in game; Debug Mode's anim log names it
    charge_anim = { ability_healingslash_cast = 0.3 }, -- AbilityCastDelay
    charge_max = 0.4,
    cone_time = 0.3,
    motion = "cone",
    range_prop = "Radius",                        -- 13 m in vdata, scales with spirit range
    range = 13,
    -- shortcut: m_flMaxAttackAngle 65 taken as a half angle (m_flTargetingConeAngle 25 is only its
    -- preview); if hits land from outside the fan, widen it
    angle = 130,
  },
}
