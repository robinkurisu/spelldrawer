-- "line" spells: shots and dashes that fly straight, drawn as a lane up to their range or the
-- first wall. Besides the fields in spells/all.lua, a "line" entry has the ones below; some serve
-- other motions too, as each says.
--
--   range_prop    ability property holding the max travel distance
--   range         max travel distance in meters when range_prop is missing
--   width         lane half-width in meters, drawn around the flight path
--   ahead         for a dash that strikes in front of its caster (Boot Kick): meters ahead of him its
--                 hit is centred, so it is timed that much sooner than his reaching you
--   lunge_prop    for a stab he dashes into (Flawless Advance): ability property holding that dash's
--                 length, or `lunge` in meters when it is missing. The stab's `range` counts from
--                 where the dash ends and its round tip is a `width` past that: the lane is his
--                 dash, the range and the tip
--   charge_particle  particle substring that appears as the hero starts charging a held dash
--                 (Apollo's Flawless Advance): from it the lane is drawn along his aim, untimed (no
--                 telling when he lets go), for up to `charge_max` seconds or until he dashes, so
--                 Evade walks out of it through the charge
--   charge_anim   the same, started by an animation clip of his (its exact name): a fixed wind-up
--                 with no particle of its own (Rising Ram's cast delay). On a "cone" it may be a table
--                 of clip names to the seconds from each to the hit (Ground Strike's two clips): the
--                 fan is up from the clip until then. With `dive_speed` (units/s), `dive_pitch` (deg)
--                 and `aim_land` (m) it is a dive: the fan stays where he lands, along his aim at the
--                 clip kept `dive_pitch` down, and the dive's time is added to the clip's
--   charge_max    seconds a charge can last, from its particle or clip to the dash
--   release       seconds into a charge (`charge_max`) it is timed to let go: the lane, untimed
--                 without it, is then timed to that (never sooner than now) plus the dash to you
--   release_from  for a charge held as long as he likes (Flawless Advance): seconds into it from
--                 which he can let go any moment. Until then its untimed lane is only walked out
--                 of; from then on Evade leaves it the fastest way, a dash first
--   release_anim  Lua pattern for the animation clip he lets go with: it ends the charge, and his
--                 speed then does not (a dash of his own as he starts to charge)
--   release_particle  particle substring of the burst a charge ends in (Enchanter's Satchel's detonation): it
--                 ends the charge as `release_anim` does, for a cast cut short that never plays that clip
--   strike        seconds from that clip to the hit, all along the lane at once: the lane stays on
--                 his aim until then, timed to it (so Counterspell can answer it), and is gone after
--   hit_modifier  modifier substring the spell puts on you once it has hit (a charge's drag): while
--                 you wear it, its lane is no danger, so no Counterspell is spent on it
--   dash_particle particle substring the dash spawns on the hero; it starts the track on him the
--                 instant he moves, which a scan can miss entirely on a short dash (any `modifier`
--                 spell, "aura" included)
--   radius_prop   ability property holding the radius of the area the move ends in (a slash where
--                 it lands); drawn centred on the end of the lane, or on a projectile that has
--                 stopped (Call Bell, stuck where it hit)
--   body          units a projectile's own body keeps its centre off what it hits
--                 (m_flPhysicsRadius): its lane ends that far off the surface, not where its line
--                 meets it
--   land_offset   meters past that end the area sits, for a radius vdata measures from the move's
--                 own reach rather than from a projectile (SlashForwardOffset)
--   untimed       true when that area has no hit time: it sits there until its caster sets it off
--                 (Call Bell, blown when he shoots it), so it is a danger for as long as it is drawn.
--                 On an "arc" too: a trap that lies where it lands (Spirit Snare)
--   stays         an "arc" lobbed as a bullet (`speed`): seconds the field it leaves lies where it
--                 landed (Entangling Thorns), drawn until then; else its area goes as it lands
--   throw_anim    the exact name of the caster's clip that throws it, for a projectile the client sees
--                 too late (Lightning Ball's): from the clip its lane runs along his aim from his chest,
--                 its front leaving `throw_delay` seconds later at `speed`, timed like a bullet's. The
--                 projectile itself, once seen, takes over
--   cast_sound    the exact name of the sound its caster plays as he casts it, when no clip of his tells it
--                 apart (Silence Wave's cast_start is every instant item's), or when they don't come
--                 (Slowing Hex's aim_item): it is cast from that sound as from its clips, a `throw_anim`'s
--                 lane thrown, a "target" started on him
--   hit_after    seconds after its first sighting that it hurts at the soonest, for a shot that hurts only
--                 on its way back (Threadsap): its lane and end area are timed no sooner than that, and its
--                 lane runs from its caster to where it ends, so one already past you still counts
--   turns         true for a shot that curves as it flies (Card Trick's homing card): its lane runs
--                 along its last 20 u of flight, where it heads now, not the average since first seen
--   around        true for a shot that hurts everything within `radius` of it as it goes (Lightning Ball's
--                 zap): an untimed ring on it wherever it is, which Evade walks out of; its lane stops
--                 counting as a hit once it is on you, and stuck, the ring is its area
--   scatter       a volley's horizontal offsets in degrees off its aim (m_vecScatterOffsets), for a
--                 shot whose bullets all arrive with the aim itself (Crow Familiar): the first bullet
--                 lays a lane along each, and the rest of that volley add none
--   redirect      true for a shot its caster can turn in flight (Vexing Bolt's recast): once it heads 20 deg
--                 off its way, its lane starts again from where it turned, timed by its speed since. Set no
--                 `speed`, so its lane is timed by the speed it is seen to fly, which the turn changes
--   steer         true for a shot its caster steers with her aim as it flies (Living Ink): its lane
--                 runs on from the shot toward the spot her aim meets a wall, re-read every frame,
--                 rather than along the way it has come
--   bullet        weapon name substring if the game fires it as a bullet (defaults to `ability`);
--                 Debug Mode logs your own bullets that match no spell, to find it
--   range_from_caster  true for a shot first seen far along its way (Kinetic Pulse's wave): its range
--                 counts from its caster where he stood then, not from where the shot was first seen
--   speed         projectile speed in units/s; a bullet's lane stays drawn for its flight time
--   path_cps      { from, to }: control points of its particle that name where the move starts and ends
--                 (Bishop Dash's CP10 and CP11): its lane is laid between them, timed at `speed`, as
--                 soon as both are known; an enemy's only
--   blocked_by    with Unit Collision on, the units that stop it before you (its vdata target types,
--                 as seen from you): "hero" any but its caster and you, "ally" your team's heroes
--                 alone (ALL_ENEMY, HERO_ENEMY: it flies through its caster's own), "trooper" yours,
--                 "neutral" the neutral creeps. Its lane ends at the
--                 first in its way. None for a shot that pierces (m_flPenetrationPercent 100).
--                 On an "arc" lobbed as a bullet (Frost Grenade) or followed in flight (Consecrating
--                 Grenade): it bursts on the first hero its arc
--                 meets, you always (it goes off on you, fuse or not), the others with Unit Collision on
--   ally_pass     meters: with `blocked_by`, its caster's own heroes nearer him than this don't stop it
--   min_speed     a hero's dash lane (`modifier`): only drawn while he moves faster than this, in m/s;
--                 for a modifier that lasts longer than the dash itself
--   height        a hero's dash lane (`modifier` or `aim`): box height above his feet in meters
--                 (default 2.5); the box also reaches 0.5 m under his feet
--   aim           true for a wind-up: drawn while the ability is in its cast delay or channel
--                 (or while `modifier` is on), pointing where the hero aims (up and down too)
--   windup        a shot's or dash's cast delay in seconds (vdata AbilityCastDelay): while the caster
--                 winds it up, before the shot exists, its lane is drawn along his aim and stops at
--                 walls, and the dodge counts the wind-up left plus the flight to you. The channel
--                 after it isn't a wind-up (a shot's channel is its flight). Caveat: an enemy's cast
--                 delay may not reach the client (it didn't for Leaping Slash, commit 149cf6a)
--                 With `charge_particle` or `charge_anim`, that tell starts the wind-up instead, and
--                 the shot leaves `windup` after it (Spirit Lasso's aim preview)

return {
  {
    id = "abrams_shoulder_charge",
    name = "Shoulder Charge",
    cc = true, -- it grabs and drags you (a stun if he hits a wall): Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Abrams",
    hero_image = "panorama/images/heroes/bull_sm_psd.vtex_c",
    hero_id = 6,                                  -- hero_atlas.m_HeroID
    image = "panorama/images/hud/abilities/bull_charge_psd.vtex_c",
    ability = "citadel_ability_bull_charge",
    modifier = "modifier_citadel_bull_charging", -- on Abrams while he charges
    motion = "line",
    -- no distance property: 1.4 s duration at the ramp's average speed
    -- (18.75 -> 30 m/s) is about 34 m
    range = 34,
    width = 2.2, -- ChargeRadius
    -- In game (2026-11-09) he ran 690-700 u/s once up to speed, from 100-300 u/s as he set off:
    -- timed by that measured start, the lane said the hit was seconds off or had no time, Evade
    -- walked, he steered back onto you, and the next look had 0.01-0.03 s left
    speed = 700,
    -- on you once he has you: Evade parried 0.2 s after it, "in the air", four times
    hit_modifier = "modifier_charge_drag_enemy",
  },
  -- Apollo is hero_fencer internally (heroes.vdata, build 6860). His first ability, Disengaging
  -- Sigil (ability_fencer_throwblade), is left out on purpose: in game m_MarkParticle's CP0 sat on
  -- Apollo in one cast and on his target in another, and vdata gives the blast no fuse, so no
  -- spot or timing drawn from it was reliable (replays 2026-11-07 21-00 and 21-05).
  {
    id = "apollo_sword_charge",
    name = "Flawless Advance",
    dodge_off = true, -- starts unticked in the Dodge list
    -- 4: at 3, Release Spells (Only Dangerous) kept a held spell key, and Counterspell untapped, 3 of 4
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Apollo",
    hero_image = "panorama/images/heroes/fencer_sm_psd.vtex_c",
    hero_id = 77,                                 -- hero_fencer.m_HeroID
    image = "panorama/images/hud/abilities/fencer/fencer_lungingstab_psd.vtex_c",
    ability = "ability_fencer_lunge",
    -- Apollo himself is tracked, like Abrams' charge. No modifier covers just the lunge
    -- (m_DashBuffModifier needs an upgrade), so the recast-window modifier is used, and
    -- `min_speed` keeps the lane to the moments he actually moves at dash speed.
    modifier = "uirecast",                        -- m_UIRecastModifier._my_subclass_name (_class modifier_base),
                                                  -- on Apollo during the recast window. Same name as
                                                  -- ability_fencer_throwblade's m_UIRecastModifier, so it
                                                  -- also shows for Disengaging Sigil's recast window
    min_speed = 20,                               -- m/s, between his movement and the lunge (hero_fencer):
                                                  --   run EMaxMoveSpeed 7.2 + ESprintSpeed 1.6 = 8.8 m/s
                                                  --   stamina dash 10 m / 0.68 s = 14.7 (air 8 / 0.47 = 17.0)
                                                  --   lunge DashSpeed 1100 u/s / 39.37 = 27.9 m/s
                                                  --   (AttackingDashSpeed 2200 / 39.37 = 55.9)
    -- A held charge, then the lunge. On the press he may dash where he is moving ("lunges in any
    -- direction": DashSpeed 1100 u/s, DashRange 5 m); when he lets go he stabs: AttackDashRange 3 m
    -- at AttackingDashSpeed, piercing SlashLength ahead, so it lands all along the lane within
    -- ~0.05 s. m_DashTrailEffect appears as he starts to charge: the lane is drawn from it.
    charge_particle = "fencer_lunge_dash.vpcf",
    -- In game (2026-11-09, 20 casts) he let go 0.9-1.45 s after it, 0.66-1.39 s in an earlier test:
    -- AbilityCastDelay 0.1 + HoldDurationMin 0.25 + up to HoldDurationMax 1.1. At the 1.2 this had,
    -- the lane ran out before 6 of the 20, and the replay's hit (16-09-47) landed 0.3 s after it
    charge_max = 1.6,
    -- His attack clips (ability_lunge_attack_*, ability_lunge_in_air_attack_*) start as he lets go
    -- and end the charge. His speed does not: the dash on the press was taken for the lunge
    release_anim = "lunge.*attack",
    -- The stab lands 0.09-0.11 s after that clip (11 hits, 2026-11-09). He can turn the lane with
    -- his aim all through the charge, so a dodge only gets you out of where he aimed then: he
    -- followed a dash and hit from 0.5 m off. From his clip on it is timed, and parried
    strike = 0.1,
    -- The lunge itself is seen 0.00-0.04 s before it hits, too late for anything, so Evade works on
    -- the charge. Until he can let go it only walks out of the lane, which turns with his aim; from
    -- then on it leaves it the fastest way, a dash first. Timed to one likely release (0.65 s), it
    -- dashed before he could let go, then gave up once the guess had passed
    release_from = 0.6,                           -- just under the soonest he has let go, 0.66 s
    motion = "line",
    -- Counterspell blocks it when the parry is up in time: off his clip (`strike`) it goes
    -- 0.07-0.09 s before the stab, and none of 6 got through, 4 of them aimed within 1 m of you.
    -- Off the lunge's own lane, 0.00-0.04 s before it, 13 parries were up as it hit and none
    -- blocked (replay 2026-11-09 11-46: its sphere up, 286 to 243). A lock-on half-circle and his
    -- whole reach were tried instead of the lane, and did no better (2026-11-09 11-55)
    -- The stab starts where his dash ends and pierces SlashLength from there, round-tipped: the
    -- lane is all three, 17.6 m. Drawn at SlashLength alone, 10 of 19 casts hit from past its end
    -- (2026-11-09), one from 18.9 m, most after Evade had walked you out of it the short way,
    -- backwards over its end
    range_prop = "SlashLength",                   -- strike range, 13 m in vdata
    range = 13,
    lunge_prop = "AttackDashRange",               -- 3 m in vdata; he closed 3.6 m in game
    lunge = 3,
    width = 1.6,                                  -- SlashRadius
    speed = 2200,                                 -- AttackingDashSpeed u/s, his lunge at a target (logged
                                                  -- 1500-2200 u/s in game): when it reaches you. DashSpeed
                                                  -- 1100 is the untargeted lunge; timed at that, Evade
                                                  -- saw the hit twice as far off and parried late
  },
  {
    id = "apollo_ultimate",
    name = "Itani Lo Sahn",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Apollo",
    image = "panorama/images/hud/abilities/fencer/fencer_ult_psd.vtex_c",
    ability = "ability_fencer_ultimate",
    modifier = "fencer_ult_cast_delay",           -- m_AutoCastDelayModifier: on Apollo for the 1.5 s
                                                  -- wind-up (AbilityCastDelay)
    aim = true,                                   -- also covers the hold-to-delay channel after it
    motion = "line",
    range_prop = "DashRange",                     -- 27 m in vdata, +8 m with the first upgrade
    range = 27,
    width = 7, -- dash radius
    height = 7.5,
  },
  -- Baba is hero_baba (heroes.vdata, build 6861, the same vdata as 6860). Threadsap is
  -- ability_baba_bubbling_brew (ESlot_Signature_1) and Baba's Brew ability_baba_hexing_brew
  -- (ESlot_Signature_3), named so in citadel_gc_english. Granny Long Legs (ability_baba_bench_run,
  -- ESlot_Signature_2) is drawn for its heavy melee's ground pound alone. Feed The Birds is left out
  {
    id = "baba_threadsap",
    name = "Threadsap",
    danger = 2, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Baba",
    hero_image = "panorama/images/heroes/baba_sm_psd.vtex_c",
    hero_id = 88,                                 -- hero_baba.m_HeroID
    image = "panorama/images/hud/abilities/baba/threadsap_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_baba_bubbling_brew",
    -- Instant cast at the spot in her circle preview, up to AbilityCastRange 35 m: a thread
    -- (baba_bubblingbrew_projectile, ProjectileSpeed 2600, ProjectileTurnRate 220) curls there through
    -- heroes (PBF_OnlyTouchWorld), waits, and flies back to her; the way back hurts: Damage 50 and a
    -- spirit steal within ExplodeRadius 3.5 m. Its way out is dodged, the hit timed late for the wait.
    -- shortcut: steered to where her aim meets the world, its lane as wide as the burst, since it can
    -- end anywhere along her aim
    particles = { "baba_bubbling_brew_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _explode
    projectile = "baba_bubbling_brew_projectile.vpcf",
    classes = { "bubblingbrew_projectile" },      -- CCitadel_Projectile_BubblingBrew, found by it (2026-11-13)
    -- Timed by its flight alone it read "hits in 0.00 s" as it was found, and no dash was tried. In game
    -- (2026-11-13 22-30, 27 casts) the hit came 0.56-1.06 s after the thread was found, 0.45-0.7 s after
    -- it stopped; at 0.3 s a Counterspell ran out before it. All 8 hits were threads found already past
    -- you (aimed at you, it stops behind you and comes back through you): so its lane runs from her
    hit_after = 0.5,
    steer = true,
    motion = "line",
    range = 35,                                   -- AbilityCastRange
    width = 3.5,                                  -- ExplodeRadius
    speed = 2600,                                 -- ProjectileSpeed
    radius_prop = "ExplodeRadius",                -- 3.5 m in vdata, scales with spirit range
    radius = 3.5,
  },
  {
    id = "bebop_hook",
    name = "Grapple Arm",
    cc = true, -- it grabs and pulls you: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Bebop",
    image = "panorama/images/hud/abilities/bebop/bebop_hook_psd.vtex_c",
    ability = "citadel_ability_hook",
    -- The hook flies as a bullet (m_mapWeaponInfos.primary), not an entity, so there are no `classes`:
    -- on_bullet_create matches it by `ability`, and its tracer particle is followed like Malice's.
    particles = { "bebop_hook_bullet.vpcf" },     -- m_szBulletTravelTracerParticle
    projectile = "bebop_hook_bullet.vpcf",        -- the .vpcf keeps it off bebop_hook_bullet_chain.vpcf
    skip = {
      "bebop_hook_bullet_chain",                -- m_szBulletLinkParticle: the chain rope
      "bebop_hook.vpcf",                        -- m_HookOutParticle: hook model and chain children
      "bebop_hook_precast",                     -- m_PrecastHookParticle: during the 0.1 s cast delay
      "bebop_hook_retrieve",                    -- m_HookRetrieveParticle and m_LinkEffect (_chain): the pull
    },
    motion = "line",
    range_prop = "AbilityCastRange",              -- 30 m in vdata, +30 m with the second upgrade
    range = 30,
    width = 0.84,                                 -- m_flBulletRadius 33 u / 39.37 = 0.84 m
    speed = 2850,                                 -- m_flBulletSpeed u/s; 2850 * 3 s lifetime / 39.37 = 217 m,
                                                  -- so AbilityCastRange is what stops it
    -- m_nTargetTypes HERO | TROOPER_ENEMY | NEUTRAL: it grabs the first hero of either team, your
    -- trooper or a neutral creep in its way
    blocked_by = { "hero", "trooper", "neutral" },
    -- but it goes through his own teammates near him: through one 2.2-6.0 m in front, caught at
    -- 8.0-10.1 m (8 throws, 2026-11-10)
    ally_pass = 7,
    windup = 0.1,                                 -- AbilityCastDelay (citadel_ability_hook)
    -- An enemy's cast delay didn't read: the lane came with the shot, 0.27-0.33 s out. His cast
    -- clip came 0.10-0.11 s before each shot (2026-11-12): it starts the lane along his aim,
    -- timed to the shot, as Entangling Bola's does. That tenth is what Flight needs to clear it
    charge_anim = { ability_hook_cast = 0.1 },
    charge_max = 0.2,
    release = 0.1,
    min_speed = 20,                               -- he doesn't dash: the lane on him is the wind-up's alone
  },
  {
    id = "billy_rising_ram",
    name = "Rising Ram",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Billy",
    image = "panorama/images/hud/abilities/punkgoat/goat_risingram_psd.vtex_c",
    ability = "ability_punkgoat_goatflip",
    modifier = "goatflip/charge",                 -- m_Charging._my_subclass_name (_class modifier_citadel_goat_charging),
                                                  -- on Billy while he rams: it reads
                                                  -- "ability_punkgoat_goatflip/charge" in game. Bare "charge"
                                                  -- is in about 20 other modifiers (modifier_melee_charge, ...)
    min_speed = 25,                               -- m/s, under the ram's ChargeSpeed 1200 u/s / 39.37 = 30.5 m/s:
                                                  -- the wind-up's lane holds until he moves at ram speed
    -- AbilityCastDelay 0.35 s winds it up first, and an enemy's cast delay doesn't reach the client.
    -- In game (2026-11-09) the lane, drawn off the modifier, came 0.08-0.16 s before the ram hit;
    -- his wind-up clip started 0.33 s before he moved. So the lane is drawn along his aim from the
    -- clip, timed to the ram leaving
    charge_anim = "ability_goat_ram_intro",
    charge_max = 0.5,                             -- the clip's length
    release = 0.35,                               -- AbilityCastDelay
    speed = 1200,                                 -- ChargeSpeed u/s (ran 1094-1113 over its first sample)
    motion = "line",
    -- no distance property: AbilityDuration 0.3 s * ChargeSpeed 1200 u/s / 39.37 = 9.1 m; the
    -- speed curve reaches full speed by 3% of the charge, so about 9 m (+0.4 s with the second
    -- upgrade: 0.7 * 1200 / 39.37 = 21 m)
    range = 9,
    width = 2.54,                                 -- ChargeRadius (ChargeMultiHitRadius 1.5 m is the hit range)
  },
  -- Calico is hero_nano internally (citadel_gc_hero_names_english.txt: "hero_nano:n" "Calico";
  -- heroes.vdata hero_nano.m_mapBoundAbilities). His slots are ability_nano_clustergrenade,
  -- _nano_dash, _nano_catform and _nano_shadow_pulse (build 6860).
  {
    id = "calico_gloom_bombs",
    name = "Gloom Bombs",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Calico",
    hero_image = "panorama/images/heroes/nano_sm_psd.vtex_c",
    hero_id = 16,                                 -- hero_nano.m_HeroID
    image = "panorama/images/hud/abilities/nano/nano_clustergrenade_psd.vtex_c",
    ability = "ability_nano_clustergrenade",
    -- A thrown grenade entity (m_mapProjectileInfos.primary). Its vdata class is the shared
    -- citadel_projectile, so the particle is what identifies it and `classes` names the
    -- ability class instead (server.dll registers citadel_ability_nano_clustergrenade).
    classes = { "citadel_ability_nano_clustergrenade" },
    particles = { "nano_cluster_grenade.vpcf" },   -- m_mapProjectileInfos.primary.m_particle
    projectile = "nano_cluster_grenade.vpcf",      -- the .vpcf suffix keeps it off its variants
    motion = "line",
    skip = {
      "nano_cluster_grenade_explosion",          -- m_ExplodeParticle and its child parts
      "nano_cluster_grenade_model",
      "nano_cluster_grenade_arming",             -- arming pulse and rays on a stuck bomb
      "nano_cluster_grenade_backdrop",
      "nano_cluster_grenade_trail",              -- trail and _erode, spawned by the bomb itself
      "nano_cat_bomb",                           -- m_ExplodeEnemyParticle / _FriendlyParticle
      "nano_cat_detonation",                     -- m_ExplodeBaseParticle
      "armor_suppressor",                        -- m_DebuffModifier.m_strParticleEffect, on victims
    },
    -- 2500 u/s m_flSpeed * 0.75 s Lifetime / 39.37 u per meter. Kept as a straight lane like
    -- Malice's, though vdata gives it m_flGravityScale 1.0 and m_flUpSpeed 200 and lets it
    -- bounce and stick (m_flFriction 3.0, PBF_StickToTarget | PBF_StickToWorld); the TossSpeed
    -- 400 property is the toss and is not what the projectile flies at
    range = 47.6,
    speed = 2500,
    -- The blast, not the bomb's 2 u body (m_flPhysicsRadius), is what hurts: hit 0.7-2.4 m off the
    -- bomb's lane, 5 hits (2026-11-17), so the 0.05 m lane never had you and close casts went undodged.
    -- shortcut: 2.5 m is measured, not the vdata blast radius; read that property once found
    width = 2.5,
    -- The bomb is seen 0.35-0.76 s after his ability_gloom_bombs clip (14 casts) and blows up 0.92 s
    -- after it at any range (3 hits, 2026-11-17): the 0.15 s cast delay plus its 0.75 s Lifetime, a
    -- fuse. Up close that left nothing once it was seen, so the clip starts the lane along his aim
    charge_anim = "ability_gloom_bombs",
    charge_max = 0.9,                             -- until the bomb is found, at the latest seen
    release = 0.8,                                -- plus its flight to you: the blast at ~0.92 s
    min_speed = 20,                               -- he doesn't dash: the lane on him is the wind-up's alone
  },
  {
    id = "celeste_shining_wonder",
    name = "Shining Wonder",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Celeste",
    image = "panorama/images/hud/abilities/unicorn/unicorn_orb_psd.vtex_c",
    ability = "ability_unicorn_dazzlingorb",
    -- The orb flies as a bullet (m_mapWeaponInfos.primary, m_flBulletSpeed 2000) and homes, so there
    -- are no `classes`: on_bullet_create matches it by `ability` and its tracer is followed like
    -- Malice's knife or the hook.
    particles = { "unicorn_ball_projectile.vpcf" }, -- m_szBulletTravelTracerParticle
    projectile = "unicorn_ball_projectile.vpcf",    -- the .vpcf keeps it off the _core and _trail children
    skip = {
      "unicorn_ball_charge",                      -- m_ChargeParticle: on Celeste while charging
      "unicorn_ball_impact",                      -- m_OrbWatcherModifier.m_ExplodeParticle
      "unicorn_ball_hover",                       -- m_GraceParticle: the linger when nothing is in range
      "unicorn_ball_bounce",                      -- m_BounceParticle
      "unicorn_ball_next_target_debuff",          -- m_NextTargetModifier.m_NextTargetParticle: on the target
    },
    motion = "line",
    -- The orb flies until it hits something. In game (Debug Mode, 16 shots that missed, 2026-11-09)
    -- it went 13.5 to 66.7 m at a steady 2000 u/s, each ending on a wall. Its weapon info sets no
    -- range or lifetime of its own, so it has weapon_info_base's: m_flBulletLifetime 2 s, 101.6 m
    -- at its speed (m_flRange 7000 u is further still). The 22.2 m this had was one of those
    -- walls, and the orb hit from past the end of its lane. The lane still stops at the first wall.
    -- BounceRadius 15 m is how far the orb looks for its next target, not how far it flies. Each
    -- bounce is said to be a new bullet from the hit; it then draws this whole range too. Telling
    -- one by where it starts was tried and went: the first shot itself starts 3.2-3.7 m from her,
    -- was taken for a bounce, and two from 24.8 m went undrawn
    range = 101.6,
    width = 1.65,                                   -- m_flBulletRadius 65 u / 39.37 u per meter
    speed = 2000,                                   -- m_flBulletSpeed, and what those shots flew at.
                                                    -- At the 1820 this had, hits came ~0.05 s
                                                    -- before Evade's time
    windup = 0.75,                                  -- AbilityCastDelay (the charge); the orb homes,
                                                    -- so her aim is a guess until it is out
    -- An enemy's cast delay never reaches the client, so on an enemy the lane comes with the
    -- bullet, 0.12-0.25 s before it hits. Her charge particle (m_ChargeParticle, 0.78-0.86 s before
    -- the bullet) could start it sooner, and did for a test; it is left out on purpose: nothing is
    -- drawn while she charges, only once the orb is out
  },
  -- Doorman is hero_doorman internally (heroes.vdata, build 6860). His slots are ability_doorman_bomb
  -- (Call Bell), _doorway, _luggage_cart and _hotel (Hotel Guest, below the cart)
  {
    id = "doorman_call_bell",
    name = "Call Bell",
    hero = "Doorman",
    hero_image = "panorama/images/heroes/doorman_sm_psd.vtex_c",
    hero_id = 69,                                 -- hero_doorman.m_HeroID
    image = "panorama/images/hud/abilities/doorman/doorman_bell_psd.vtex_c",
    ability = "ability_doorman_bomb",
    -- A thrown bell entity (m_mapProjectileInfos.primary, _class doorman_bomb_projectile): straight
    -- along his aim at m_flSpeed 1500 u/s, m_flGravityScale 0, slowed by m_ProjectileDragCurve, and
    -- stuck where it hits (PBF_StickToWorld). It blows ProjectileFuse 3 s after the throw
    -- (PBF_DetonateOnLifetimeExpire), or as soon as he shoots it: in the replay (2026-11-09 18-08,
    -- a sandbox Doorman bot) every bell blew 0.58-0.68 s after the cast, for 55 (ExplosionDamage)
    particles = { "doorman_bell_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off its children
    projectile = "doorman_bell_projectile.vpcf",
    motion = "line",
    -- shortcut: the drag curve read as a per-tick speed factor stops it ~47 m out, in the air if it
    -- hits nothing first; unmeasured, Debug Mode logs how far it flew when it blows
    range = 47,
    width = 0.76,                                 -- m_flTriggerRadius 30 u / 39.37: the impact hit
    -- It sticks with its centre this far off the ground, short of where its line meets it: 0.7 m
    -- short thrown from 4 m, more the flatter the throw. The ring sat that far past the bell
    body = 12,                                    -- m_flPhysicsRadius, units
    -- no `speed`: it slows down, so its lane is timed by its measured speed
    radius_prop = "Radius",                       -- 5.5 m blast (and slow aura), +4.5 m with the third upgrade
    radius = 5.5,
    -- the blast comes when he shoots it, any moment once it sits there: no hit time to parry to
    untimed = true,
  },
  {
    id = "doorman_luggage_cart",
    name = "Luggage Cart",
    cc = true, -- it scoops you up and carries you: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Doorman",
    image = "panorama/images/hud/abilities/doorman/doorman_luggagetrolley_psd.vtex_c",
    ability = "ability_doorman_luggage_cart",
    -- A cart entity (m_mapProjectileInfos.primary, _class projectile_doorman_cart_projectile) rolled
    -- along the ground (m_flDistanceAboveGround 15 u, pitch held to 25 deg) at m_flSpeed 1000 u/s;
    -- it scoops up the first enemy hero it touches and carries him on
    particles = { "doorman_cart_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _allied and _cast
    projectile = "doorman_cart_projectile.vpcf",
    motion = "line",
    range_prop = "AbilityCastRange",              -- 20 m in vdata, +25 m with the second upgrade
    range = 20,
    width = 1.74,                                 -- m_flTriggerRadius 68.4 u / 39.37
    speed = 1000,
    blocked_by = { "hero" },                      -- m_nTargetTypes HERO: the first hero of either team
    -- AbilityCastDelay 0.25 s never read on an enemy: the cart was found 0.35-0.78 s after his
    -- ability_luggage_cart_run clip, and its drag was on you 0.28 s after the clip from 5.3 m, 0.39 from
    -- 7.5, 0.49 from 9.0, 0.72 from 14.6 (7 casts, 2026-11-16): after it or as it hit, never dodged up
    -- close. The clip comes 0.06-0.08 s after his key, so it starts the lane along his aim, as Pillow
    -- Toss's did while it was a lane; the cart's own lane takes over once it is found.
    -- shortcut: only the _run clip was ever logged; the standing clip's name is a guess, log him casting it standing still
    charge_anim = { ability_luggage_cart_run = 0.1, ability_luggage_cart = 0.1 },
    release = 0.1,                                -- what those four hits fit, each within 0.05 s, at 1000 u/s
    charge_max = 0.8,                             -- until the cart is found, at the latest seen
    min_speed = 20,                               -- he doesn't dash: the lane on him is the wind-up's alone
  },
  {
    id = "drifter_stalkers_mark",
    name = "Stalker's Mark",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Drifter",
    image = "panorama/images/hud/abilities/drifter/drifter_stalkersmark_psd.vtex_c",
    ability = "drifter_shadow_mark",
    -- Flies as a bullet (m_mapWeaponInfos.primary, m_flBulletGravityScale 0), so there are no
    -- `classes`: on_bullet_create matches it by `ability` and its tracer is followed like Malice's
    particles = { "drifter_stalkers_mark_projectile.vpcf" }, -- m_szBulletTravelTracerParticle
    projectile = "drifter_stalkers_mark_projectile.vpcf",    -- the .vpcf keeps it off _impact/_debuff/_teleport
    motion = "line",
    -- No cast range (AbilityCastRange 0) or lifetime of its own: weapon_info_base's m_flRange 7000 u
    -- (2 s m_flBulletLifetime at its speed is further). The lane stops at the first wall anyway
    range = 177.8,
    width = 0.69,                                 -- m_flBulletRadius 27 u / 39.37
    speed = 3900,                                 -- m_flBulletSpeed
    windup = 0.15,                                -- AbilityCastDelay
  },
  -- Dynamo is hero_dynamo internally (heroes.vdata, build 6860), "sumo" in his art paths. His slots
  -- are citadel_ability_stomp (Kinetic Pulse), _void_sphere, _nikuman and _self_vacuum (Singularity)
  {
    id = "dynamo_kinetic_pulse",
    name = "Kinetic Pulse",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Dynamo",
    hero_image = "panorama/images/heroes/sumo_sm_psd.vtex_c",
    hero_id = 11,                                 -- hero_dynamo.m_HeroID
    image = "panorama/images/hud/abilities/sumo/sumo_stomp_psd.vtex_c",
    ability = "citadel_ability_stomp",
    -- A wave rolled along the ground (TARGETING_SHAPE_LINE; m_mapProjectileInfos.primary, _class
    -- projectile_stomp_projectile, DistanceAboveGround 1 m) at m_flSpeed 1600 u/s, after
    -- AbilityCastDelay 0.42 s; it tosses up every enemy it passes (modifier_citadel_tossup)
    particles = { "dynamo_gravity_wave.vpcf" },   -- m_particle
    projectile = "dynamo_gravity_wave.vpcf",
    motion = "line",
    -- An enemy's cast delay doesn't reach the client, but his stomp clip does: in game (2026-11-10)
    -- it started 0.06 s after the cast, and the toss landed 0.66 s after it from 13.9 m. The lane
    -- is drawn along his aim from it, timed to the wave leaving at the cast delay.
    -- shortcut: one clip name seen; if a cast draws nothing until the wave, Debug Mode's anim log
    -- names the other
    charge_anim = "ability_stomp_alt",
    charge_max = 0.45,                            -- the cast delay, then the wave's own lane
    -- AbilityCastDelay is 0.42 s from the cast, and the clip is seen ~0.06 s into it: all 6 tosses in
    -- game (2026-11-10) landed 0.02-0.12 s before a lane timed at 0.42 from the clip said
    release = 0.34,
    -- he doesn't dash: over his run (EMaxMoveSpeed ~7 m/s), so the lane on him is the wind-up's
    -- alone and is never taken for a dash of his
    min_speed = 20,
    speed = 1600,                                 -- m_flSpeed
    range_prop = "StompRange",                    -- 16 m in vdata, scales with spirit range
    range = 16,
    range_from_caster = true,                     -- the wave is seen ~15 m out: its 16 m count from him
    -- StompWidth is each side of its middle: 11 tosses in game (2026-11-10) found you 1.0-7.0 m off
    -- it, 7 of them past the 2.75 m this had (the full width halved), his aim turning 0-11 deg
    width = 5.5,
  },
  -- Grey Talon is hero_orion internally (heroes.vdata, build 6860), "archer" in his art paths. His
  -- slots are ability_charged_shot, _power_jump (Rain of Arrows), _immobilize_trap (Spirit Snare)
  -- and _guided_arrow (Guided Owl). Guided Owl is left out: he steers it, so where it goes can't be told
  {
    id = "talon_charged_shot",
    name = "Charged Shot",
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Grey Talon",
    hero_image = "panorama/images/heroes/archer_sm_psd.vtex_c",
    hero_id = 17,                                 -- hero_orion.m_HeroID
    image = "panorama/images/hud/abilities/archer/archer_charged_shot_psd.vtex_c",
    ability = "ability_charged_shot",
    -- Held (AbilityCastDelay 0.5 s, then he lets go when he likes), then an arrow flies as a bullet:
    -- on_bullet_create matches it by `ability`. Only the shot is drawn, not his charge: from range a
    -- dash gets out of it, and Counterspell blocks it
    motion = "line",
    range = 254,                                  -- m_flRange 10000 u; the lane stops at the first wall
    width = 0.61,                                 -- m_flBulletRadius 24 u
    speed = 8000,                                 -- m_flBulletSpeed
  },
  {
    id = "ghost_malice",
    name = "Malice",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Lady Geist",
    image = "panorama/images/hud/abilities/spectre/geist_dagger_psd.vtex_c",
    ability = "ability_blood_shards",
    classes = { "blood_shard_dagger" },
    particles = { "ghost_blood_shard_dagger.vpcf" },
    projectile = "ghost_blood_shard_dagger.vpcf",
    motion = "line",
    skip = {
      "ghost_blood_shard_dagger_impact",
      "ghost_blood_shard_dagger_debuff",
      "ghost_blood_shard_dagger_self_dmg",
    },
    -- 3500 u/s muzzle speed * 3 s bullet lifetime / 39.37 u per meter
    range = 266.7,
    speed = 3500,
    width = 0.75,
    windup = 0.12,                                -- AbilityCastDelay (ability_blood_shards)
  },
  -- Haze is hero_haze (heroes.vdata, build 6860); ability_sleep_dagger is her ESlot_Signature_1
  {
    id = "haze_sleep_dagger",
    name = "Sleep Dagger",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: a 2.75 s sleep; escape spells with a `danger` floor (Ethereal Shift, Unstoppable, 4) answer it
    hero = "Haze",
    hero_image = "panorama/images/heroes/haze_sm_psd.vtex_c",
    hero_id = 13,                                 -- hero_haze.m_HeroID
    image = "panorama/images/hud/abilities/haze/haze_sleep_dagger_psd.vtex_c",
    ability = "ability_sleep_dagger",
    -- A dagger thrown as a bullet (m_mapWeaponInfos.primary): on_bullet_create matches it by `ability`
    -- (the weapon reads "ability_sleep_dagger", 2026-11-10). It puts you to sleep for 2.75 s
    motion = "line",
    -- shortcut: m_flBulletGravityScale 0.2 drops it ~0.2 m over 50 m, drawn straight; Malice's 3 s
    -- bullet lifetime taken for its range, as vdata gives none
    range = 266.7,
    width = 0.62,                                 -- m_flBulletRadius 24.5 u
    speed = 3500,                                 -- m_flBulletSpeed
    -- AbilityCastDelay 0.2 s never read on an enemy: the lane came with the bullet, 0.02-0.2 s before
    -- the sleep. Her ability_sleep_dagger clip came 0.18-0.20 s before the bullet, 42 throws of 42
    -- (2026-11-16): it starts the lane along her aim, timed to the throw, as Entangling Bola's does
    charge_anim = { ability_sleep_dagger = 0.2 },
    pitch = true,                                 -- thrown: aimed up, the wind-up's lane climbs with it
    charge_max = 0.25,
    release = 0.2,                                -- AbilityCastDelay
    min_speed = 20,                               -- she doesn't dash: the lane on her is the wind-up's alone
  },
  -- Holliday is hero_astro (heroes.vdata, build 6860), "astro" in her art paths. Spirit Lasso is
  -- ability_gravity_lasso (ESlot_Signature_4)
  {
    id = "holliday_spirit_lasso",
    name = "Spirit Lasso",
    cc = true, -- it lifts and drags you: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Holliday",
    hero_image = "panorama/images/heroes/astro_sm_psd.vtex_c",
    hero_id = 14,                                 -- hero_astro.m_HeroID
    image = "panorama/images/hud/abilities/astro/holliday_spirit_lasso_psd.vtex_c",
    ability = "ability_gravity_lasso",
    -- A lasso thrown as a bullet (m_mapWeaponInfos.primary): on_bullet_create matches it by `ability`
    -- (the weapon reads "ability_gravity_lasso", 2026-11-10). It lifts the first enemy hero it
    -- catches and drags him after her
    motion = "line",
    -- shortcut: the bullet's own m_flRange is 10000 u; the 20 m cast range taken as how far it
    -- reaches, unmeasured. Debug Mode's "passes" line shows a lasso that catches from further
    range_prop = "AbilityCastRange",              -- 20 m in vdata
    range = 20,
    width = 0.81,                                 -- m_flBulletRadius 32 u
    speed = 3500,                                 -- m_flBulletSpeed
    windup = 0.5,                                 -- AbilityCastDelay
    -- An enemy's cast delay never read, nor did her ability as channeling: the lane came with the
    -- throw, 0.03-0.14 s out, too late to walk or dash (10 throws, 2026-11-10). Her aim preview
    -- (m_previewParticle) came 0.53-0.56 s before each throw, the lasso_idle clip 0.51-0.52 s: the
    -- preview starts the lane along her aim, timed to the throw `windup` after it
    charge_particle = "astro_lasso_preview",
    charge_max = 0.6,                             -- the wind-up and a little past the throw
  },
  {
    id = "holliday_powder_keg",
    name = "Powder Keg",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Holliday",
    image = "panorama/images/hud/abilities/astro/holliday_powder_keg_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_explosive_barrel",
    -- A keg entity (m_mapProjectileInfos.primary, _class item_explosive_barrel: m_flSpeed 600,
    -- m_flUpSpeed 40) that rolls along the floor for BarrelLifetime 8 s; a melee sends it on at
    -- 1400-1800 u/s. It blows the moment anyone shoots it: ImpactDamage 40, a toss, and a burn,
    -- in Radius 6 m. In the replay (2026-11-20 16-29) a keg rolled ~20 m at her target in ~1 s and she
    -- shot it as it went by 6 m off him. So it has no hit time: anywhere within 6 m of the keg, or
    -- of the way it rolls, can blow any moment. Its lane is that 6 m each side, timed by the keg's
    -- own speed, its ring is on it wherever it is (`around`), and once it stops that ring is its area
    particles = { "astro_barrel_rope_burn.vpcf" }, -- m_particle (the burning fuse); the .vpcf keeps it off _explode
    projectile = "astro_barrel_rope_burn.vpcf",
    motion = "line",
    around = true,
    untimed = true,                               -- the ring at the lane's end too: shot, not timed
    -- shortcut: BarrelLifetime 8 s at its ~20 m/s roll (BarrelRollSpeedMoveMin), unmeasured; the
    -- first wall ends it sooner. A keg that bounces off a wall keeps its old lane until it stops
    range = 160,
    width = 6,                                    -- Radius: shot anywhere on its way, it reaches that far
    radius_prop = "Radius",                       -- 6 m in vdata, scales with spirit range
    radius = 6,
  },
  -- Mirage is hero_mirage (heroes.vdata, build 6860); mirage_tornado is his ESlot_Signature_2
  {
    id = "mirage_dust_devil",
    name = "Dust Devil",
    cc = true, -- it lifts you: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Mirage",
    hero_image = "panorama/images/heroes/mirage_sm_psd.vtex_c",
    hero_id = 52,                                 -- hero_mirage.m_HeroID
    image = "panorama/images/hud/abilities/mirage/mirage_tornado_psd.vtex_c", -- m_strAbilityImage
    ability = "mirage_tornado",
    -- He turns into the tornado and rides it himself, like Abrams' charge: AbilityCastDelay 0.1 s,
    -- then AbilityCastRange 20 m at TornadoSpeed, lifting every enemy within Radius. The aura sits
    -- on him for the ride: 0.85-0.86 s in game (2026-11-11), which is 20 m at 24 m/s. The copy it
    -- gives its victims is "..._aura_apply", on pawns without the ability
    modifier = "modifier_mirage_tornado_aura",
    motion = "line",
    range_prop = "AbilityCastRange",              -- 20 m in vdata, scales with spirit range
    range = 20,
    width = 4,                                    -- Radius
    speed = 945,                                  -- TornadoSpeed 24 m/s, in u/s
  },
  {
    id = "mirage_fire_scarabs",
    name = "Fire Scarabs",
    hero = "Mirage",
    image = "panorama/images/hud/abilities/mirage/mirage_fire_beetles_psd.vtex_c", -- m_strAbilityImage
    ability = "mirage_fire_beetles",              -- his ESlot_Signature_1
    -- Flies as a bullet (m_mapWeaponInfos.primary; "bullet from mirage_fire_beetles" in game,
    -- 2026-11-11), so there are no `classes`: on_bullet_create matches it by `ability` and its
    -- tracer is followed like Stalker's Mark's. AbilityCharges 2, 1 s apart: each is its own bullet
    particles = { "mirage_flying_beetle_projectile.vpcf" }, -- m_szBulletTravelTracerParticle
    projectile = "mirage_flying_beetle_projectile.vpcf",
    motion = "line",
    -- No cast range (AbilityCastRange 0) or lifetime of its own: weapon_info_base's 2 s
    -- m_flBulletLifetime at its speed, 6000 u. The lane stops at the first wall anyway.
    -- shortcut: m_flBulletGravityScale 0.4 left out, the lane is straight; over 30 m (0.39 s) it
    -- drops ~0.6 m, inside its radius. An arc if a long shot ever hits from under its lane
    range = 152.4,
    width = 1.27,                                 -- m_flBulletRadius 50 u / 39.37
    speed = 3000,                                 -- m_flBulletSpeed
    windup = 0.05,                                -- AbilityCastDelay
  },
  -- Paige is hero_bookworm (heroes.vdata, build 6860). Her slots are ability_bookworm_dragonfire,
  -- _knightbarrier (a shield on an ally, left out), _aoemagic and _knightcharge
  {
    id = "paige_bookwyrm",
    name = "Bookwyrm",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Paige",
    hero_image = "panorama/images/heroes/bookworm_sm_psd.vtex_c",
    hero_id = 67,                                 -- hero_bookworm.m_HeroID
    image = "panorama/images/hud/abilities/bookworm/bookworm_dragon_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_bookworm_dragonfire",
    -- She lobs a book (a bullet: m_flBulletSpeed 1000, gravity 1.0); where it lands a dragon comes
    -- out after StartupDelay 0.3 s (m_mapProjectileInfos.primary, _class bookwormdragon_projectile)
    -- and flies on along the ground for DragonTravelRange at m_flSpeed 500 u/s, breathing fire:
    -- DPS 30 within Radius of its path, the ground left burning GroundFlameDuration 3 s. The dragon
    -- is what is drawn, a lane from it to the end of its flight.
    -- shortcut: the book's lob and landing are not drawn.
    -- In game (2026-11-11) the dragon is CProjectile_BookwormDragon_Projectile, seen ~0.8 s after
    -- her throw clip, and its Damage 60 landed 0.1-1.1 s after that. It climbs as it comes out
    -- (DragonUpwardSpeed 400) and its lane, along its own flight, went up into the air: you stood
    -- under it 2.5 m off its middle and burned, 8 casts of 8. The fire is on the ground: `flat`
    flat = true,
    particles = { "bookworm_dragonfire.vpcf" },   -- m_particle; the .vpcf keeps it off _projectile (the
                                                  -- book), _cast, _spawn, _aura, _debuff and _impact
    projectile = "bookworm_dragonfire.vpcf",
    bullet = "!",                                 -- no weapon reads this: the book is a bullet named for
                                                  -- the ability, and would be drawn as the dragon's lane
    motion = "line",
    range_prop = "DragonTravelRange",             -- 20 m in vdata, scales with spirit range
    range = 20,
    width = 4,                                    -- Radius
    speed = 500,                                  -- m_flSpeed, DragonRangePerSecond
  },
  {
    id = "paige_rallying_charge",
    name = "Rallying Charge",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Paige",
    image = "panorama/images/hud/abilities/bookworm/bookworm_charge_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_bookworm_knightcharge",
    -- After AbilityChannelTime 0.7 s, KnightCount 5 knights abreast (KnightPositionSpread 1.8 m
    -- apart), in WaveCount 2 waves, charge across the map along the ground at m_flSpeed 2000 u/s
    -- (m_mapProjectileInfos: knightcharge_projectile and knightchargeleading_projectile, one
    -- particle): Damage 125 and StunDuration 1 s to each enemy they run down. Each knight is its
    -- own lane, KnightChargeWidth across.
    -- shortcut: a straight lane to the first wall; the knights follow the ground and go round or
    -- over what is in their way (KnightNavSearchDistance, KnightMaxJumpHeight).
    -- In game (2026-11-11) the knights (C_Projectile_KnightCharge_Projectile, four, and one
    -- CProjectile_KnightChargeLeading_Projectile) were first seen 0.17-0.34 s before they hit, once
    -- after: 6 hits of 125+ in 10 casts, none dodged. But her ability_knights_charge clip starts
    -- with the cast, 0.7 s before ability_knights_charge_cast sends them, and the hit came
    -- 1.1-1.5 s after the key. So the lane is drawn along her aim from that clip, as wide as the
    -- five of them, timed to their leaving.
    -- In game (2026-11-28, 12 casts) the knights were first seen 0.95-1.19 s after that clip, median
    -- 1.02: 0.3 s into ability_knights_charge_cast, not with it. At 1.0 the lane was gone before 9 of
    -- the 12 were found, and timed at 0.7 Counterspell went 0.3 s early
    charge_anim = "ability_knights_charge",
    charge_max = 1.5,                             -- until the knights are found, past the latest seen
    release = 1.0,                                -- AbilityChannelTime 0.7 + 0.3 s to the knights
    charge_width = 4.5,                           -- five abreast: 4 * KnightPositionSpread 1.8 m, and half
                                                  -- a knight each end
    min_speed = 20,                               -- she doesn't dash: the lane on her is the wind-up's alone
    particles = { "bookworm_ultimate.vpcf" },     -- m_particle; the .vpcf keeps it off _cast and
                                                  -- _channel_cast
    projectile = "bookworm_ultimate.vpcf",
    motion = "line",
    range_prop = "AbilityCastRange",              -- 600 m in vdata: the whole map
    range = 600,
    width = 0.85,                                 -- KnightChargeWidth 1.7 m, halved
    speed = 2000,
  },
  {
    id = "paradox_swap",
    name = "Paradoxical Swap",
    danger = 4, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Paradox",
    image = "panorama/images/hud/abilities/chrono/chrono_swap_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_chrono_swap",
    -- A bolt fired as a bullet (m_flBulletSpeed 3500, gravity 0, m_flBulletRadius 32.4 u) after
    -- AbilityCastDelay 0.15 s: the weapon reads "citadel_ability_chrono_swap" (2026-11-11). The
    -- first enemy hero it hits trades places with her and takes SwapDamage 150.
    -- shortcut: the lane runs AbilityCastRange 25 m; the bullet's own m_flRange is 254 m. Not
    -- measured in game: a swap from past 25 m means the range is the bullet's
    skip = { "chrono_swap" },                     -- the tracer and the swap's effects: the bullet draws it
    motion = "line",
    range_prop = "AbilityCastRange",              -- 25 m in vdata, scales with spirit range
    range = 25,
    width = 0.82,                                 -- m_flBulletRadius 32.4 u / 39.37 u per meter
    speed = 3500,                                 -- m_flBulletSpeed
  },
  -- Pocket is hero_synth (heroes.vdata, build 6860). His slots are synth_barrage, _plasma_flux (Flying
  -- Cloak), _pulse (Enchanter's Satchel) and _affliction; the cloak is left out
  {
    id = "pocket_barrage",
    name = "Barrage",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Pocket",
    hero_image = "panorama/images/heroes/synth_sm_psd.vtex_c",
    hero_id = 50,                                 -- hero_synth.m_HeroID
    image = "panorama/images/hud/abilities/synth/synth_barrage_psd.vtex_c", -- m_strAbilityImage
    ability = "synth_barrage",
    -- After AbilityCastDelay 0.3 s he channels AbilityChannelTime 2 s, firing ProjectileAmount 4
    -- missiles m_flAttackInterval 0.5 s apart, each a bullet (m_flBulletSpeed 2300, gravity 0,
    -- m_flBulletRadius 10 u) straight at his crosshair: the weapon reads "synth_barrage"
    -- (2026-11-11). Each bursts where it hits for DamagePerProjectile 32 and a 24% slow within
    -- Radius 4.5 m. Drawn per missile: its lane and the burst at its end, timed to the hit
    motion = "line",
    range = 254,                                  -- m_flRange 10000 u; AbilityCastRange is 0
    width = 0.25,                                 -- m_flBulletRadius 10 u
    speed = 2300,                                 -- m_flBulletSpeed
    radius_prop = "Radius",                       -- 4.5 m in vdata, +3 m with the third upgrade
    radius = 4.5,
    blocked_by = { "ally" },                      -- m_nAbilityTargetTypes ALL_ENEMY, no penetration
  },
  -- Seven is hero_gigawatt (heroes.vdata, build 6860). His slots are citadel_ability_lightning_ball,
  -- _static_charge, ability_power_surge and citadel_ability_storm_cloud
  {
    id = "seven_lightning_ball",
    name = "Lightning Ball",
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Seven",
    hero_image = "panorama/images/heroes/gigawatt_sm_psd.vtex_c",
    hero_id = 2,                                  -- hero_gigawatt.m_HeroID
    image = "panorama/images/hud/abilities/giga_ball_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_lightning_ball",
    -- A ball thrown straight (m_mapProjectileInfos.primary: m_flSpeed 1700, gravity 0) after
    -- AbilityCastDelay 0.2 s that zaps every enemy within ShockRadius 4.25 m as it goes, for
    -- MaxLifetime 5 s. It sticks to the first wall (PBF_StickToWorld) and keeps zapping there, and it
    -- slows to m_flHitSpeed 2 m/s while on a hero (m_flNonHeroHitSpeed 3.5 m/s on a trooper).
    -- shortcut: the lane runs on at full speed past a hero it slows on, so a hit behind him is timed
    -- early; time it to the slowdown if Evade dodges a ball that never reached you
    particles = { "gigawatt_lightning_ball.vpcf" }, -- m_particle; the .vpcf keeps it off _zap/_explode
    projectile = "gigawatt_lightning_ball.vpcf",
    -- The ball reaches the client late: in game (2026-11-11, every cast of a replay from ~15-20 m) it was
    -- first seen within 0.26 s of its zap coming on you, before or after, too late for anything but
    -- Counterspell. His clip
    -- comes first: from 15.3 m, "ability_lightning_ball" was seen 0.06 s after the cast, and the zap
    -- came on you 0.46 s after the clip. That is the ball leaving 0.14 s after the clip (the 0.2 s cast
    -- delay, less the clip's 0.06) and its 4.25 m edge covering the other 11 m at 1700 u/s in 0.26 s.
    -- shortcut: one clip timed; if a thrown lane is late or early, Debug Mode's "thrown by" and
    -- "modifier on you: ...lightningball" lines time it
    throw_anim = "ability_lightning_ball",
    throw_delay = 0.14,
    -- Once on you it zaps every TickRate 0.1 s for as long as you stay in it, and Counterspell only
    -- holds it off 0.8 s (2026-11-11): walk out of it instead
    around = true,
    motion = "line",
    range = 216,                                  -- MaxLifetime 5 s at 1700 u/s; the first wall ends it sooner
    width = 4.25,                                 -- ShockRadius: the zap reaches that far off the ball
    speed = 1700,                                 -- m_flSpeed
    -- stuck on a wall, it zaps all around it until it runs out: the lane's end, or the ball once stopped
    radius_prop = "ShockRadius",                  -- 4.25 m in vdata, scales with spirit range
    radius = 4.25,
  },
  -- Silver is hero_werewolf (heroes.vdata, build 6860). Her slots are ability_werewolf_unloadgun (Slam
  -- Fire, a buff on her gun, left out), _kickflip (Boot Kick), _netshot (Entangling Bola) and
  -- _transformation (Lycan Curse), which swaps in her wolf form's _frenzy (Go For The Throat),
  -- _maulingleap (Mauling Leap) and _cripplingslash (Tail Whack). Both forms are the one hero 80.
  -- Each wind-up is told by her own clip (models/heroes_wip/werewolf/clips and transform/clips), as an
  -- enemy's cast delay never reaches the client.
  -- shortcut: every clip's lead on the hit is vdata's cast delay, unmeasured on an enemy Silver; Debug
  -- Mode's "anim" and "you lost health" lines time them
  {
    id = "silver_boot_kick",
    name = "Boot Kick",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Silver",
    hero_image = "panorama/images/heroes/werewolf_sm_psd.vtex_c",
    hero_id = 80,                                 -- hero_werewolf.m_HeroID
    image = "panorama/images/hud/abilities/werewolf/werewolf_jumpback_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_werewolf_kickflip",
    -- After AbilityCastDelay 0.25 s she dashes forward through AbilityChannelTime 0.35 s and kicks the
    -- first enemy hero she meets, then flips back off him. m_LeapingModifier sits on her for the dash:
    -- it read "ability_werewolf_kickflip/leaping" on you 0.31 s after the key (2026-11-11). Mauling
    -- Leap's is the same class, "ability_werewolf_maulingleap/leaping"
    modifier = "kickflip/leaping",
    min_speed = 20,                               -- m/s, under the dash's ~30: her run is ~8
    charge_anim = "ability_boot_kick_start",
    charge_max = 0.35,                            -- the cast delay, then the dash's own lane
    release = 0.25,                               -- AbilityCastDelay
    motion = "line",
    -- AbilityCastRange 10.6 m in the 0.35 s channel: 1190 u/s on average, ~1270 at the top of
    -- m_LeapingSpeedCurve, which is flat from 5% to 88% of it
    speed = 1270,
    -- the kick is LeapRadius 1.7 m around LeapForwardOffset 2.5 m ahead of her: 10.6 + 2.5 m. No
    -- `range_prop`, as AbilityCastRange alone would cut the reach short
    range = 13.1,
    width = 1.7,                                  -- LeapRadius
    -- timed to the kick's ball, not to her: it landed 0.04-0.12 s before a hit timed to her did,
    -- 7 of 9, which is 2.5 m at her speed (2026-11-28)
    ahead = 2.5,                                  -- LeapForwardOffset
  },
  {
    id = "silver_entangling_bola",
    name = "Entangling Bola",
    cc = true, -- it locks out your movement abilities: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Silver",
    image = "panorama/images/hud/abilities/werewolf/werewolf_bola_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_werewolf_netshot",
    -- Thrown as a bullet (m_mapWeaponInfos.primary): "bullet from ability_werewolf_netshot" in game
    -- (2026-11-11), so on_bullet_create matches it by `ability`. It slows and locks out movement
    -- abilities and stamina for DebuffDuration 1.5 s.
    -- shortcut: m_flBulletGravityScale 0.2 drops it ~0.3 m over 30 m, drawn straight, as Sleep Dagger
    motion = "line",
    -- no cast range (AbilityCastRange 0) or lifetime of its own: weapon_info_base's 2 s at its speed
    range = 152.4,
    width = 0.97,                                 -- m_flBulletRadius 38 u / 39.37
    speed = 3000,                                 -- m_flBulletSpeed
    -- no `blocked_by`: it hits only her enemies (HERO_ENEMY), and "hero" would also end it on her allies
    -- Her throw clip (standing or moving) starts the lane along her aim, timed to the throw
    charge_anim = { ability_entangling_bola_idle = 0.24, ability_entangling_bola_haspath = 0.24 },
    pitch = true,                                 -- thrown: aimed up, the wind-up's lane climbs with it
    charge_max = 0.3,
    release = 0.24,                               -- AbilityCastDelay
    min_speed = 20,                               -- she doesn't dash: the lane on her is the wind-up's alone
  },
  {
    id = "silver_mauling_leap",
    name = "Mauling Leap",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Silver",
    image = "panorama/images/hud/abilities/werewolf/werewolf_wolfforward_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_werewolf_maulingleap",
    -- Wolf form. After AbilityCastDelay 0.35 s she leaps forward through AbilityChannelTime 0.55 s and
    -- mauls the first enemy she meets: "ability_werewolf_maulingleap/leaping" read on you 0.39-0.41 s
    -- after the key (2026-11-11). As Boot Kick: her clip, then her dash
    modifier = "maulingleap/leaping",
    min_speed = 20,
    charge_anim = "ability_mauling_leap_stand_start",
    charge_max = 0.45,
    release = 0.35,                               -- AbilityCastDelay
    motion = "line",
    speed = 1300,                                 -- AbilityCastRange 18.1 m over the 0.55 s channel
    range = 18.4,                                 -- 18.1 m and LeapForwardOffset 0.3 m
    width = 2.8,                                  -- LeapRadius
  },
  -- Shiv is hero_shiv (heroes.vdata, build 6860). His slots are citadel_ability_shiv_dagger
  -- (Serrated Knives), _dash (Slice and Dice), _defer_damage (Bloodletting, a buff on him, left out)
  -- and _killing_blow, the ultimate
  {
    id = "shiv_serrated_knives",
    name = "Serrated Knives",
    hero = "Shiv",
    hero_image = "panorama/images/heroes/shiv_sm_psd.vtex_c",
    hero_id = 19,                                 -- hero_shiv.m_HeroID
    image = "panorama/images/hud/abilities/shiv/shiv_toss_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_shiv_dagger",
    -- Knives thrown as bullets (m_mapWeaponInfos.primary, m_vecScatterOffsets: three, 2 deg apart):
    -- on_bullet_create matches each by `ability` ("bullet from citadel_ability_shiv_dagger" in
    -- game, 2026-11-11). AbilityCharges 2. A hit bleeds you (BleedDPSPerStack 10 for 5 s) and slows
    motion = "line",
    -- shortcut: m_flBulletGravityScale 0.2 drawn straight, as Sleep Dagger's
    range = 254,                                  -- m_flRange 10000 u (3 s lifetime is further)
    width = 0.58,                                 -- m_flBulletRadius 23 u
    speed = 4500,                                 -- m_flBulletSpeed
  },
  {
    id = "shiv_slice_and_dice",
    name = "Slice and Dice",
    hero = "Shiv",
    image = "panorama/images/hud/abilities/shiv/shiv_flash_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_shiv_dash",
    -- A dash along his aim (TARGETING_SHAPE_LINE) after AbilityCastDelay 0.25 s: DashRange 12 m at
    -- DashSpeed 2400 u/s (0.2 s), ImpactDamage 75 to every enemy within DashRadius of his path.
    -- m_DashModifier is the one Leaping Slash reuses, m_bIsHidden: its m_DashLineEffect starts the
    -- track the moment he moves, as hers does. It read "citadel_ability_shiv_dash/
    -- modifier_citadel_shiv_dash" on you 0.30 s after your key (2026-11-11); hers names her ability
    dash_particle = "shiv_dash_instant.vpcf",     -- m_DashLineEffect
    modifier = "shiv_dash/modifier_citadel_shiv_dash",
    -- The dash is seen 0.12-0.19 s before it hits: "no escape" for 14 dashes of 14 (replay 2026-11-11
    -- 16-14-55). His ability_dash_start clip came 0.24 s before it, so the lane is drawn along his aim
    -- from the clip, timed to the dash leaving, as Rising Ram's is.
    -- shortcut: one clip seen (the anim log names each clip once); his dash taken as along his aim
    charge_anim = "ability_dash_start",
    charge_max = 0.45,                            -- the wind-up and the dash itself
    release = 0.24,                               -- clip to dash; AbilityCastDelay 0.25 from the key
    min_speed = 25,                               -- m/s: DashSpeed is 61, his run under 10
    -- m_flEchoDelay: 0.73-0.77 s after the dash its particle plays again and it hits along the same
    -- path, 0.16-0.24 s after that (5 echoes). Taken for a new dash, its lane ran the way he walked
    -- and you were hit from behind it ("turned 173 deg")
    -- shortcut: the echo taken to run his dash's path at DashSpeed; if one hits from off that lane,
    -- Debug Mode's "lane:" line under the hit says where
    echo = 0.75,
    motion = "line",
    range_prop = "DashRange",                     -- 12 m in vdata, +2 m with the second upgrade
    range = 12,
    width = 2.5,                                  -- DashRadius
    speed = 2400,                                 -- DashSpeed
    -- no `windup` (AbilityCastDelay 0.25): with a `modifier` it reads the modifier as the wind-up,
    -- and this one is the dash itself
  },
  -- Sinclair is hero_magician (heroes.vdata, m_HeroID 60). His slots are ability_magician_magicbolt
  -- (Vexing Bolt), _cloneturret (Spectral Assistant, left out), _animalhexarea (Rabbit Hex) and _copyult
  {
    id = "sinclair_vexing_bolt",
    name = "Vexing Bolt",
    danger = 2, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Sinclair",
    hero_image = "panorama/images/heroes/magician_sm_psd.vtex_c",
    hero_id = 60,                                 -- hero_magician.m_HeroID
    image = "panorama/images/hud/abilities/magician/magician_magicbolt_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_magician_magicbolt",
    -- A bolt (m_mapProjectileInfos.primary, magician_magicbolt_projectile: gravity 0) after AbilityCastDelay
    -- 0.1 s, at InitialProjectileVelocity 800 u/s for ProjectileLifetime 4 s. It blows on the first enemy
    -- hero or wall it touches (PBF_DetonateOnHitTarget | OnHitWorld), 60-120 damage within Radius 3.25 m.
    -- He can turn it once (ProjectileRedirectCount 1) at RedirectVelocity 1500 u/s toward his aim, by
    -- casting again ~1-1.4 s in (2026-11-21). Its bolt (CCitadel_Projectile_MagicBolt) raises no particle
    -- event: the walk finds it 0.4-0.6 s after his cast, ~10 m out
    -- shortcut: no lane before the walk finds it; the bolt shows on Sinclair 0.03-0.12 s after his key,
    -- which could start one along his aim, as Lightning Ball's clip does
    particles = { "magician_bolt.vpcf" },         -- m_particle; the .vpcf keeps it off _beam/_core/_explosion
    projectile = "magician_bolt.vpcf",
    motion = "line",
    redirect = true,
    range = 81,                                   -- 4 s at InitialProjectileVelocity 800 u/s; no `speed`: 1500 once turned
    width = 0.64,                                 -- m_flTriggerRadius 25 u
    blocked_by = { "ally" },                      -- m_nTargetTypes HERO_ENEMY: the first of yours it touches
    radius_prop = "Radius",                       -- its blast where it stops: 3.25 m in vdata
    radius = 3.25,
  },
  -- Solomon is hero_chessmaster (heroes.vdata, m_HeroID 85). His slots are ability_chessmaster_throwbishop
  -- (Setup Bishop), _knightbuff (an ally's buff, left out), _forkpiece (Rook Battery) and _queen (Develop
  -- Queen). Rook Battery's shot and the queen's lob share one particle (chessmaster_knight_projectile), so
  -- neither follows it: the rook is thrown from his clip, the queen told by her landing's warning.
  -- Setup Bishop's throw is left out: it hurt no one as it landed, and its lob (chessmaster_bishop_cast_
  -- projectile) never came as a particle event (2026-11-23). Its dashes he commands are Bishop Dash.
  -- shortcut: the squares the bishop stands on (Damage 25 a tick within Radius 3.5 m) are not drawn
  {
    id = "solomon_bishop_dash",
    name = "Bishop Dash",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 2, -- 1 (the default) to 5: 70 damage and a slow
    hero = "Solomon",
    hero_image = "panorama/images/heroes/chessmaster_sm_psd.vtex_c",
    hero_id = 85,                                 -- hero_chessmaster.m_HeroID
    image = "panorama/images/hud/abilities/chess/chessmaster_movepiece_psd.vtex_c", -- his move's icon
    ability = "ability_chessmaster_throwbishop",
    -- He sends his bishop dashing (ability_chessmaster_movechesspiece: BishopMoveSpeed 1500 u/s, at least
    -- MinBishopMoveDuration 0.15 s), ImpactDamage 70 and a fading slow within ImpactRadius 2.5 m of it. As
    -- he does, chessmaster_move_bishop starts on the bishop (CNPC_ChessPiece), with no clip of his, and
    -- its ground path (_ground_path_bishop) runs CP10 to CP11, its .vpcf says. In game (2026-11-23, 3
    -- dashes) "ability_chessmaster_throwbishop/slow" and the impact came 0.03-0.27 s after it: walking or
    -- dashing out can't make it, and Counterspell only when the bishop starts far off.
    -- shortcut: CP10 and CP11 taken as where it leaves and stops, from the .vpcf alone; Debug Mode's
    -- "Bishop Dash by ... lane" line against where it hit checks them
    particles = { "chessmaster_move_bishop.vpcf" },
    path_cps = { 10, 11 },
    motion = "line",
    range = 17,                                   -- MoveDistance 12 m, +5 m with the first upgrade
    width = 2.5,                                  -- ImpactRadius
    speed = 1500,                                 -- BishopMoveSpeed
  },
  {
    id = "solomon_rook_battery",
    name = "Rook Battery",
    cc = true, -- it roots you: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Solomon",
    image = "panorama/images/hud/abilities/chess/chessmaster_rook_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_chessmaster_forkpiece",
    -- After AbilityCastDelay 0.25 s a rook runs along the floor (m_flDistanceAboveGround 15 u) at
    -- m_flSpeed 850 through every enemy (m_flCapsuleTriggerRadius 70 u) until a wall
    -- (PBF_DetonateOnHitWorld): Damage 50 and a root ("ability_chessmaster_forkpiece/hex") for
    -- ImmobilizeDuration 1 s. In game (2026-11-23) the root came on you 0.88 s after his ability_rook
    -- clip from 17.0 m: the rook leaving ~0.18 s after the clip, its 1.8 m edge covering the other
    -- 15.2 m in 0.70 s. Its particle is the queen's too, so the lane is thrown from the clip alone.
    -- shortcut: one cast timed, and the root is read on the 0.25 s scan, so 0.15 leans early
    throw_anim = "ability_rook",
    throw_delay = 0.15,
    flat = true,                                  -- it runs on the floor, however he aims
    -- It bounces off the first wall (MaxReflectCount 1) and runs back, which its thrown lane didn't
    -- show (2026-11-23). The rooks themselves are followed by their own class, which the queen's lob
    -- doesn't share, each lane laid again from where it turned. In game (2026-11-23, 3 casts) each
    -- cast made two, C_Projectile_ChessMaster_Fork_Projectile (vdata CCitadelProjectileVData, not
    -- the vdata's _class, which never matched), raising no particle event: the walk found them
    -- 0.6-0.7 s after his clip, 6-9.7 m out
    classes = { "chessmaster_fork_projectile" },
    redirect = true,
    motion = "line",
    -- shortcut: no lifetime in vdata; the recast's AbilityCastRange 35 m, as it rooted you from 17-19 m
    range = 35,
    width = 1.8,                                  -- m_flCapsuleTriggerRadius 70 u
    speed = 850,                                  -- m_flSpeed
  },
  {
    id = "vindicta_crow_familiar",
    name = "Crow Familiar",
    dodge_off = true, -- starts unticked in the Dodge list
    hero = "Vindicta",
    image = "panorama/images/hud/abilities/hornet/hornet_crow_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_hornet_sting",
    -- A crow sent as bullets (m_mapWeaponInfos.primary, m_iBullets 13, m_bHitOnceAcrossAllBullets) on
    -- the key, no cast delay: "bullet from citadel_ability_hornet_sting" in game (2026-11-11). A hit
    -- does ImpactDamage 40 and a 5 s bleed and resist cut. All 13 came with her aim, one lane, while
    -- the crows fanned out round you (replay 2026-11-11 18-17-48): `scatter` lays the fan
    motion = "line",
    -- m_vecScatterOffsets' horizontal offsets, taken as degrees as Shiv's knives' 2 are.
    -- shortcut: their vertical ones (up to 6.5 deg) are left out, drawn level with her aim
    scatter = { 0, -3, 3, -3.5, 3.5, -6, 6, -6.5, 6.5 },
    -- shortcut: m_flBulletGravityScale 0.2 drawn straight, as Sleep Dagger's
    -- no range or lifetime of its own: weapon_info_base's 2 s at its speed
    range = 215.9,
    width = 0.66,                                 -- m_flBulletRadius 26 u
    speed = 4250,                                 -- m_flBulletSpeed
    -- no `blocked_by`: m_flPenetrationPercent 1.0, it flies through
  },
  -- Vyper is hero_viper (heroes.vdata, build 6860). Her slots are ability_viper_debuffdagger (Screwjab
  -- Dagger), _venom (a buff on her gun, left out), _snakedash (her slide, left out) and _petrifybola
  -- (Petrifying Bola). Both are thrown as bullets (m_mapWeaponInfos.primary), matched by `ability`
  -- ("bullet from ability_viper_..." in game, 0.16 and 0.10 s after the key, 2026-11-11).
  -- shortcut: no wind-up lane, as her throw clips are unlogged (only an enemy's clips are); her cast
  -- delays are 0.2 and 0.1 s. Debug Mode on an enemy Vyper names them
  {
    id = "vyper_screwjab_dagger",
    name = "Screwjab Dagger",
    hero = "Vyper",
    hero_image = "panorama/images/heroes/kali_sm_psd.vtex_c", -- m_strIconImageSmall
    hero_id = 58,                                 -- hero_viper.m_HeroID
    image = "panorama/images/hud/abilities/viper/viper_debuffdagger_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_viper_debuffdagger",
    -- AbilityCharges 2. A hit slows (SlowPercent 28 for 2 s) and stacks damage and slow
    motion = "line",
    -- shortcut: m_flBulletGravityScale 0.2 drawn straight, as Sleep Dagger's
    range = 213.4,                                -- m_flBulletLifetime 2 s at its speed (m_flRange is further)
    width = 0.58,                                 -- m_flBulletRadius 23 u
    speed = 4200,                                 -- m_flBulletSpeed
  },
  {
    id = "vyper_petrifying_bola",
    name = "Petrifying Bola",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: Extreme (5) by default; Shadow Transformation's floor (5) answers it
    hero = "Vyper",
    image = "panorama/images/hud/abilities/viper/viper_petrifybola_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_viper_petrifybola",
    -- Her ultimate: the first enemy hit is petrified for PetrifyDuration 2.2 s
    -- shortcut: the Radius 12 m ring the hit opens on its target (replay 2026-11-11 18-13-09) is not
    -- drawn; only the bola's own lane is dodged
    motion = "line",
    range = 101.6,                                -- m_flBulletLifetime 2 s at its speed (m_flRange is further)
    width = 1.14,                                 -- m_flBulletRadius 45 u
    speed = 2000,                                 -- m_flBulletSpeed, no gravity
  },
  -- Wraith is hero_wraith (heroes.vdata, build 6860). Card Trick is citadel_ability_card_toss (her
  -- ESlot_Signature_1) and Telekinesis citadel_ability_psychic_lift (ESlot_Signature_4)
  {
    id = "wraith_card_trick",
    name = "Card Trick",
    hero = "Wraith",
    hero_image = "panorama/images/heroes/wraith_sm_psd.vtex_c",
    hero_id = 7,                                  -- hero_wraith.m_HeroID
    image = "panorama/images/hud/abilities/wraith_card_trick_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_card_toss",
    -- Instant cast: each card a citadel_tracked_projectile (m_mapProjectileInfos.primary, m_flSpeed 1080,
    -- m_flTriggerRadius 15 u) that homes on the enemy picked in m_flTargetingConeAngle 4 in front of
    -- her, PBF_DetonateOnHitTarget | PBF_DetonateOnHitWorld. Each suit flies with a trail of its own
    -- (m_ClubCardTrail ... m_JokerCardTrail); the card summoned over her head first
    -- (wraith_psychic_card_spawn) is not it
    particles = {
      "wraith_card_trick_club.vpcf", "wraith_card_trick_diamond.vpcf", "wraith_card_trick_heart.vpcf",
      "wraith_card_trick_spade.vpcf", "wraith_card_trick_joker.vpcf",
    },
    projectile = "wraith_card_trick_",
    -- The card reaches the client late: in game (2026-11-11, 14 throws from 18-22 m) it was first seen
    -- 9-13 m into its flight, 0.04-0.47 s before it hit. Her throw clip comes first: from 19.1 m,
    -- "ability_card_trick" was seen 0.21 s before the card, which by its time left had left ~0.03 s
    -- before the clip. So the lane is thrown from the clip, the card leaving with it.
    -- shortcut: one clip timed; Debug Mode's "thrown by" lines time the rest
    throw_anim = "ability_card_trick",
    throw_delay = 0,
    -- It homes (m_flTrackingDampingCoefficient 0.7, no m_flTrackingEndTime) but can still miss: its lane
    -- runs where it heads now and turns with it, so it is walked or dashed out of like any other.
    -- In game walked 1-2 m off its lane it turned and hit, 5 of 5 (2026-11-11, replay 2026-11-17
    -- 16-50-55); dashed 10 m, it missed 2 of 2
    turns = true,
    motion = "line",
    -- No lifetime in vdata (AbilityCastRange 500 m, hidden): flies until it hits; the first wall ends
    -- the lane sooner
    range = 100,
    width = 0.38,                                 -- m_flTriggerRadius 15 u
    speed = 1080,                                 -- m_flSpeed
    -- shortcut: its burst where it hits (m_ExplodeParticle, Radius 4 m in vdata) isn't drawn: 3.1 m off
    -- your feet it still took 85 and slowed you (replay 2026-11-17 16-50-55). A `radius` here draws
    -- the whole card as a sure hit; drawing the burst needs detect to end the lane on you first
  },
  -- Violet is hero_artist (heroes.vdata, build 6860; m_bInDevelopment). Her slots are
  -- ability_artist_homingbrush (Living Ink), _rollingprojectile (Flow State), _tether (Still Life) and
  -- _bamboogrove (left out)
  {
    id = "violet_living_ink",
    name = "Living Ink",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Violet",
    hero_image = "panorama/images/heroes/artist_sm_psd.vtex_c",
    hero_id = 86,                                 -- hero_artist.m_HeroID
    image = "panorama/images/hud/abilities/artist/artist_livingink_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_artist_homingbrush",
    -- Cast (AbilityCastDelay 0.1 s) for up to MaxShots 3 strokes: each a projectile (m_flSpeed 1380,
    -- gravity 0, m_flTriggerRadius 30 u) she guides with her aim (m_flTrackingStartTime 0.1 s to
    -- m_flTrackingEndTime 3 s, "guiding_bullet"), bursting for Damage 35 within Radius 2.5 m on the
    -- first enemy or wall (PBF_DetonateOnHitTarget | PBF_DetonateOnHitWorld). In the replay (2026-11-11
    -- 18-07-04, played as her) the strokes curved onto the target from 1-2 m off her aim.
    -- shortcut: steered toward where her aim meets a wall, so a lane bends with her as she turns; the
    -- spring that swings it there (m_flSpringStrength 120) is not modelled, so a hard turn draws the
    -- new lane before the stroke really comes round
    particles = { "artist_homingbrush_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _head/_trail
    projectile = "artist_homingbrush_projectile.vpcf",
    steer = true,
    motion = "line",
    range = 105,                                  -- 3 s guided at 1380 u/s; the first wall ends it sooner
    width = 0.76,                                 -- m_flTriggerRadius 30 u
    speed = 1380,                                 -- m_flSpeed
    radius_prop = "Radius",                       -- 2.5 m in vdata, scales with spirit range
    radius = 2.5,
    blocked_by = { "ally" },                      -- m_nAbilityTargetTypes ALL_ENEMY, PBF_DetonateOnHitTarget
  },
  {
    id = "violet_flow_state",
    name = "Flow State",
    hero = "Violet",
    image = "panorama/images/hud/abilities/artist/artist_brushflick_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_artist_rollingprojectile",
    -- After AbilityCastDelay 0.2 s a brush rolls along the ground ahead of her (m_flSpeed 975,
    -- m_flTriggerRadius 65 u, m_flDistanceAboveGround 8 u), steered by her camera
    -- (m_bAllowCameraSteering, m_flTurnRate 180 deg/s), hurting what it passes (m_bShouldDamageOnPassthrough)
    -- and leaving a GroundAuraRadius 2 m trail that slows for GroundAuraDuration 6 s.
    -- shortcut: the rolling brush only. Its burst when she sets it off (ExplosionRadius 15 m,
    -- ExplosionCone 90 deg along her camera) and the trail it leaves are not drawn; its lifetime isn't
    -- in vdata, so `range` is MaxDamageTime 2 s of rolling. Unseen from an enemy's side: Debug Mode's
    -- "recent" lines name its particles if no lane shows
    particles = { "artist_slide_brush.vpcf" },    -- m_particle; the .vpcf keeps it off _fan/_helper
    projectile = "artist_slide_brush.vpcf",
    -- The brush reaches the client late: in the replay (2026-11-21 11-28-58, ~16-30 m off) it was found
    -- 0.52-0.77 s after the cast and 0.12 s before it hit, the brush on screen 0.25 s before its lane.
    -- Her clip comes first: "ability_inkwash" was seen 0.07 s after the cast and 0.56 s before the
    -- brush was found, so the brush leaves 0.13 s after it (the 0.2 s cast delay, less the 0.07).
    -- shortcut: the standing clip only. "ability_inkwash_run" showed once, 0.1 s after the brush, as she
    -- dashed mid-cast; if a cast on the run draws late, Debug Mode's "anim" lines say which clip it opened with
    throw_anim = "ability_inkwash",
    throw_delay = 0.13,
    steer = true,
    flat = true,                                  -- it rolls on the floor, whatever her aim's pitch
    motion = "line",
    range = 50,                                   -- MaxDamageTime 2 s at 975 u/s
    width = 2,                                    -- GroundAuraRadius: the trail it paints
    speed = 975,                                  -- m_flSpeed
  },
  -- Yamato is hero_yamato (heroes.vdata, build 6860). Power Slash is citadel_ability_power_slash (her
  -- ESlot_Signature_1), Crimson Slash citadel_ability_healing_slash
  {
    id = "yamato_power_slash",
    name = "Power Slash",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Yamato",
    hero_image = "panorama/images/heroes/yamato_sm_psd.vtex_c",
    hero_id = 27,                                 -- hero_yamato.m_HeroID
    image = "panorama/images/hud/abilities/yamato/yamato_power_slash_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_power_slash",
    -- She charges in place (ChannelMoveSpeed 1.3 m/s, unstoppable) through PowerUpStages 3, up to
    -- AbilityCastDelay 1.4 s, and slashes SlashLength 22 m along her aim (+8 m with the third upgrade):
    -- FullChargeDamage 145, or ShortChargeDamagePct 30 / MediumChargeDamagePct 50 of it let go early.
    -- In game (2026-11-11, a bot 15.3 m off) her ability_powerslash_charge clip came, then her
    -- ability_powerslash_cast clip 1.41 s on and the 145 hit you 0.01 s after it; it also hit for
    -- 43-44, let go early. The slash is on you as she lets go, so the charge is the tell: her lane
    -- along her aim from the clip until she lets go, timed to the full charge.
    -- In game (2026-12-02, 4 casts 15-24 m off) she let go 1.40-1.41 s into each; untimed, Counterspell
    -- waited for her let-go and was tapped 0.04 s before the hit, too late each time
    charge_anim = "ability_powerslash_charge",
    pitch = true,                                 -- slashed along her aim: aimed up, the charge's lane climbs with it
    charge_max = 1.6,                             -- the full charge's 1.41 s, with some to spare
    -- shortcut: let go early, she hits before this; the let-go retimes it (`strike`), too late to parry
    release = 1.41,                               -- the full charge: no flight (no `speed`), the hit is the let-go
    release_anim = "powerslash_cast",
    strike = 0.05,                                -- the hit came 0.01 s after her cast clip
    -- shortcut: how soon she can let go is unmeasured (Debug Mode's anim log names each clip once).
    -- Until then her lane is walked out of; from then on left the fastest way, a dash first
    release_from = 0.3,
    min_speed = 20,                               -- she doesn't dash: the lane is the charge's alone
    motion = "line",
    range_prop = "SlashLength",
    range = 22,
    -- shortcut: SlashRadius 41 u (1.04 m) taken as each side of its middle, though her slash looks
    -- wider; Debug Mode's "let go ... m off it" line at each slash says where you stood
    width = 1.04,
  },
  {
    id = "item_silence_wave",
    name = "Silence Wave",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/silence_glyph_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_targeted_silence",
    -- As Sand Blast's, a wave along the caster's aim (m_mapProjectileInfos.primary,
    -- modifier_cone_wave_projectile; PBF_OnlyTouchWorld: it passes through heroes) after
    -- AbilityCastDelay 0.1 s, at m_flSpeed 2200 for AbilityCastRange 40 m: InitialWidth 5 m, GrowthPerMeter
    -- 0.15 m, so 11 m wide at its end. Silences for AbilityDuration 3 s, Damage 75.
    -- In game (2026-11-11, replay 21-06-58) the scan found its C_CitadelProjectile 0.47-0.66 s after
    -- the cast: in time from 35 m (parried, 3 of 3), after the hit from 14 m (10 of 10 hit you)
    particles = { "silence_wave_projectile.vpcf" }, -- m_particle; the .vpcf keeps it off _rings/_swirl/_tube
    projectile = "silence_wave_projectile.vpcf",
    -- So it is thrown from its caster's clips, as Decay is cast from them: cast_start and aim_item came
    -- in the same frame (CITADEL_ABILITY_ACTIVATION_INSTANT_CAST: no aim is held), 0.26 s before it
    -- silenced you from 14.2 m, the wave's flight at 2200 u/s. The two together are its mark: an
    -- aimed item's click comes after its aim (a bot's Decay 0.05-0.07 s on, 3 of 3; a player's 0.43 s)
    -- and throws none.
    -- shortcut: 0.03 s between "together" and "after" rests on 2 waves and 3 Decays, a bot's; whether
    -- a player's Silence Wave plays them together, as its instant cast says, is unseen. Debug Mode's
    -- "Silence Wave thrown by" against "modifier on you: ...silenced" says so, and times it
    aim_anim = "aim_item",
    throw_anim = "cast_start",
    aim_gap = { -0.15, 0.03 },
    -- and it shows no aim preview, where Decay's and Knockdown's each show their own just before
    -- their clips (2026-11-11, replay 21-38: 3 Decays, 4 Knockdowns, 7 waves)
    no_preview = true,
    -- The clips above never came in a sandbox (2026-11-19: cast_start then cast_end, no aim_item, 6 of 6),
    -- and the wave was found 0.25-0.6 s after the cast, after it silenced you inside ~30 m. Its own
    -- sound comes from him 0.09-0.10 s after cast_start and 0.19-0.32 s before the hit (6 of 6)
    -- shortcut: the wave is ~0.08 s out at the sound and its lane starts at him, so its drawn hit is that
    -- late; Counterspell's 0.8 s block covers it; a negative `throw_delay` if a dodge cuts it fine
    cast_sound = "Mods.Tech.Silence.Wave.Cast",
    throw_delay = 0,
    motion = "line",
    range_prop = "AbilityCastRange",              -- 40 m in vdata, +20 m with the last upgrade
    range = 40,
    -- shortcut: one width for a wave that widens, 2.5 m a side at him to 5.5 m at 40 m: its 20 m out.
    -- Nearer it is drawn too wide, further too narrow; a `base`/`angle` lane as Sand Blast's fan is
    -- the fix if its edges catch you
    width = 4,
    speed = 2200,                                 -- m_flSpeed
  },
}
