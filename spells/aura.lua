-- "aura" spells: a buff on the hero (`modifier`), drawn as a ring around him while it is on.
-- Besides the fields in spells/all.lua, an "aura" entry has:
--
--   radius_prop   ability property holding the ring radius
--   radius        ring radius in meters when radius_prop is missing (default 1.5)
--   show_last     for a delayed effect: draw only the last this many seconds of the modifier's
--                 duration, read from duration_prop (seconds) or `duration` when that is missing.
--                 The drawn tail runs CFG.TAIL_GRACE (0.15 s) past that, so it still shows when
--                 the effect fires: detection only sees a modifier every 0.25 s, and a tail cut
--                 at the effect itself can end that long early
--   show_first    for an effect that lands on cast and again later: draw its first this many
--                 seconds too, so both ends show and the middle of the wait stays clean
--   dash_range_prop  for a dash drawn as an aura: ability property holding how far it goes; also
--                 draws the whole dash as a lane as wide as the ring, from where it began
--   dash_range    that distance in meters when dash_range_prop is missing
--   dash_speed    the dash's speed in units/s (vdata DashSpeed): when its lane reaches you
--   land_offset   meters past the dash's end that the slash ring is centred (SlashForwardOffset)
--   prepare       for a ring shown well before it goes off (`show_last`): with Circles unticked in
--                 Block Entering, Evade leaves it be until this many seconds before it does
--   lingers       false when a ring timed by `release` is over once it goes off (a blast), not still
--                 there after it as Singularity's pull is: the parry then goes at Hit Buffer
--   flat          true for a ring that stays on the floor its wind-up (`charge_anim`) began on, as the
--                 hero rises before the hit (Granny Long Legs' stamp)
--   drift         meters per second the hero can steer the ring while it winds up (Stone Form): until
--                 it goes off it reaches that much further for every second left, so the dodge gets
--                 clear of where she can still bring it, not only of where it is now
--   carried       true for a ring on whoever carries the spell's `particles` (Sticky Bomb), any hero or
--                 trooper but you, not on its caster: it follows him, timed `duration` from the particle.
--                 With `modifier` (Air Drop): any hero of its caster's team may wear the modifier
--   cast_particle with `carried`: particle substring on the caster as he casts it, just before the ring's;
--                 it names whose ring it is, and yours or an ally's is not followed
--   big_area      true for a ring too big to walk out of while its hero follows you (Concussive
--                 Combustion): with its shape unticked in Block Entering, Evade never walks or dashes
--                 you out of it, while you stand in it: a parry or an escape spell answers its hit.
--                 Warp Stone waits for it, pressed Hit Buffer before the blast either way
--   tall          true for a blast that reaches higher than Flight climbs (Shocking Reanimation): Flight
--                 is kept, never spent on it

return {
  {
    id = "baba_ground_pound",
    name = "Granny Long Legs",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Baba",
    image = "panorama/images/hud/abilities/baba/strafing_run_psd.vtex_c", -- m_strAbilityImage strafing_run.psd
    ability = "ability_baba_bench_run",
    -- For AbilityDuration 10 s her heavy melee (ability_baba_bench_melee) is a ground pound: every
    -- enemy within Radius 8 m is knocked up, slowed 50% and hit for HeavyMeleeSpiritDamage 75. Its
    -- wind-up clip ability_bench_slam_start (its charge particle, the glow on her legs, at its frame 0)
    -- starts the ring on her, then _slam_dash and _slam_hit as she stamps (vnmclip, build 6860). In the
    -- replay (2026-11-14 13-13, cast as Baba) the slam came 0.65 and 0.90 s after the glow: she lifts her
    -- legs for longer some casts. Timed to the soonest, kept up to the slowest
    -- shortcut: clip names from the files, never logged off an enemy Baba; if a slam draws nothing,
    -- Debug Mode's anim log names the clip that did play
    charge_anim = "ability_bench_slam_start",
    charge_max = 1.0,
    release = 0.65,
    release_anim = "^ability_bench_slam_hit", -- ends the ring as she stamps, if she was quick
    lingers = false,                              -- over once it hits
    flat = true,                                  -- she lifts on her long legs before the stamp (replay 13-28)
    motion = "aura",
    radius_prop = "Radius",                       -- 8 m in vdata, scales with spirit range
    radius = 8,
  },
  {
    id = "bebop_sticky_bomb_carried",
    name = "Sticky Bomb Carried",
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Bebop",
    image = "panorama/images/hud/abilities/bebop/bebop_sticky_bomb_psd.vtex_c",
    ability = "citadel_ability_sticky_bomb",
    -- The same bomb on anyone else, an ally of yours, a trooper, or one of Bebop's own he runs at you:
    -- its 8 m ring follows him for its 3.5 s fuse. m_BombAttachedParticle sits on the unit carrying it;
    -- its blast hit you 5 times in a match while it was on someone else (2026-11-21)
    -- Yours stuck on an enemy bot read as on him (2026-11-21), and on troopers as on no hero: the
    -- particle sits on its carrier. shortcut: never logged on an ally of yours
    particles = { "bebop_sticky_bomb_debuff.vpcf" }, -- the .vpcf keeps it off _victimteam_debuff
    carried = true,
    -- m_CastBombParticle on Bebop, 0.00-0.06 s before the bomb's particle, every cast in a match
    -- (2026-11-21): the bomb's own names no caster, and taken as whoever plays Bebop your own was drawn
    cast_particle = "bebop_sticky_bomb_cast.vpcf",
    motion = "aura",
    radius_prop = "Radius",                       -- 8 m in vdata, scales with spirit range
    radius = 8,
    duration = 3.5,                               -- FuseTime, from the particle
    show_last = 3.5,                              -- the whole fuse, timed to its blast
    lingers = false,                              -- nothing left once it has blown
  },
  {
    id = "calico_leaping_slash",
    name = "Leaping Slash",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Calico",
    image = "panorama/images/hud/abilities/nano/nano_dash_psd.vtex_c",
    ability = "ability_nano_dash",
    -- A targeted dash: AbilityCastRange 9 m at DashSpeed 2400 u/s is 0.147 s of flight, and
    -- AbilityCastDelay 0.1 s is under a scan on its own, so the 0.25 s scan steps over it.
    -- m_DashLineEffect starts the track the moment he moves and the modifier poll carries it
    -- while he does. m_DashModifier is modifier_citadel_shiv_dash, Shiv's dash class reused
    -- whole (same _my_subclass_name) and hidden: he has to own ability_nano_dash for it, so a
    -- Shiv dash doesn't fill this entry. In game it is a wind-up and a leap, not the flat
    -- 0.147 s dash a lane predicts: the lane and landing never resolved and only the pin drew
    -- (replay 2026-11-07). So the slash circle rides on him, like Chain Gang's ring on Billy.
    dash_particle = "nano_dash_instant.vpcf",     -- m_DashLineEffect, on him for the dash
    modifier = "modifier_citadel_shiv_dash",
    motion = "aura",
    radius_prop = "SlashRadius",                  -- 4 m slash circle
    radius = 4,
    dash_range_prop = "AbilityCastRange",         -- 9 m: the whole dash drawn as a lane from where it began
    dash_range = 9,
    -- The slash is one hit of SlashRadius 4 m centred SlashForwardOffset 1.5 m past where the dash
    -- stops, after the 0.1 s cast delay and up to 9 m at DashSpeed 2400 u/s: at most ~0.25 s by
    -- vdata. The replay's wind-up and leap may be slower; Debug Mode logs her real dash
    dash_speed = 2400,
    land_offset = 1.5,
    windup = 0.1,                                 -- AbilityCastDelay; only your own reaches the client
  },
  {
    id = "calico_return_to_shadows",
    name = "Return to Shadows",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    hero = "Calico",
    image = "panorama/images/hud/abilities/nano/nano_shadow_pulse_psd.vtex_c",
    ability = "ability_nano_shadow_pulse",
    classes = { "shadow_pulse" },                 -- the ability's own class (server.dll)
    -- Channeled ultimate: he turns to shadows for AbilityChannelTime 3 s, burning every enemy
    -- in Radius on the way in and again on the way out. m_AutoChannelModifier._my_subclass_name
    -- (_class modifier_base) sits on him for the channel. That name is shared with Familiar's
    -- two channels and Werewolf's unload, so `aim`, which checks Calico's own channel, matches too.
    modifier = "channeling",
    aim = true,
    motion = "aura",
    radius_prop = "Radius",                       -- 7.5 m burst around him, same on both hits
    radius = 7.5,                                 -- when an enemy's ability doesn't read
    duration_prop = "AbilityChannelTime",         -- 3 s until he returns
    duration = 3,
    -- Only the burst when he comes back. The burst on cast (show_first) is left out: its modifier
    -- and particles arrive the same tick and the damage 0.02-0.03 s later (replay 2026-11-17, four
    -- casts), so Warp Stone left after the hit and was gone for the return burst, which is dodgeable
    show_last = 1,
  },
  {
    id = "dynamo_singularity",
    name = "Singularity",
    dodge_off = true, -- starts unticked in the Dodge list
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Dynamo",
    image = "panorama/images/hud/abilities/sumo/sumo_vacuum_psd.vtex_c",
    ability = "citadel_ability_self_vacuum",
    -- Channelled ultimate: after AbilityCastDelay 0.2 s m_VacuumAuraModifier sits on him for
    -- AbilityChannelTime 2.75 s, lifting and pulling in every enemy inside VacuumRadius. It read
    -- "citadel_ability_self_vacuum/modifier_vacuumaura" on you as you cast it (2026-11-10).
    -- shortcut: it is m_bIsHidden; if an enemy's never shows to the poll, `aim` (his channel) still
    -- draws the ring. Untested on an enemy Dynamo
    modifier = "modifier_vacuumaura",             -- its victims' modifier_vacuumaura_target too: a pawn
                                                  -- without the ability is a victim and doesn't match
    aim = true,
    motion = "aura",
    radius_prop = "VacuumRadius",                 -- 7 m in vdata, +2 m with the first upgrade
    radius = 7,
    -- In game (2026-11-10) the ring came only from his channel (`aim`), as the pull had you: 0.30 s
    -- after the cast. His m_strCastAnimSequenceName clip reached the client 0.07 s after it, so
    -- the ring starts there, timed to the pull, for a dash out of its edge or a parry
    charge_anim = "ability_vacuum_alt_start",
    charge_max = 0.25,                            -- then untimed: anyone inside is pulled all channel
    release = 0.2,                                -- AbilityCastDelay; the pull came 0.23 s after the clip
    -- the lift on you (a stun): no dash goes, so none is spent on it. 13 were, all "dashing false"
    hit_modifier = "modifier_vacuumaura_target",
  },
  {
    id = "frank_shocking_reanimation",
    name = "Shocking Reanimation",
    dodge_off = true, -- starts unticked in the Dodge list
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Victor",
    image = "panorama/images/hud/abilities/frank/frank_shocking_reanimation_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_frank_revive",
    -- Passive, cast as he dies (CAN_CAST_WHILE_DEAD): he lies there for AbilityChannelTime 3 s
    -- (modifier_frank_reviving, hidden), then blows for Damage 200 and a StunDuration 1.5 s stun to all
    -- in Radius 18 m and gets up. As Concussive Combustion's, its particle (m_PreExplodeParticle) starts
    -- the ring on him, timed to the blast. In the replay (2026-11-28 15-17) the blast came 3.0 s after he
    -- fell, its ground area spreading out at once
    -- shortcut: the ring sits where his dead pawn's origin reads; if it is drawn off his body, Debug
    -- Mode's "charging on" line says where he was taken from
    motion = "aura",
    charge_particle = "frank_revive_death.vpcf",  -- the .vpcf keeps it off _debuff, _ground_proj and the rest
    charge_max = 3.05,                            -- the channel, to just past the blast
    release = 3.0,                                -- AbilityChannelTime, and the replay's
    lingers = false,                              -- over once it blows
    radius_prop = "Radius",                       -- 18 m in vdata, scales with spirit range
    radius = 18,
    big_area = true,
    tall = true,                                  -- Flight pressed at once still got hit (2026-12-03)
  },
  {
    id = "graves_gravestone",
    name = "Gravestone Skeleton", -- the stone itself does nothing to you: its skeletons blow up
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    cc = true, -- its blast tosses you up: Unstoppable answers it
    hero = "Graves",
    hero_id = 76,                                 -- hero_necro.m_HeroID: names her, the particle sits on the skeleton
    image = "panorama/images/hud/abilities/necro/necro_gravestone_psd.vtex_c",
    ability = "ability_necro_gravestone",
    -- Her ultimate's skeletons (CNPC_NecroSkele) run at you and blow up ExplodeDelay 0.23 s after
    -- their warning (necro_ghoul_warning.vpcf, on the skeleton), for Damage 115 and a toss up within
    -- ExplosionRadius 6.5 m. In a match (2026-11-25) they hit you 11 times for 2,842, never dodged:
    -- the blast came 0.26-0.30 s after the warning, 4 of 4. Drawn as Sticky Bomb Carried is, a ring
    -- on the skeleton from its warning to its blast
    particles = { "necro_ghoul_warning.vpcf" },
    carried = true,
    motion = "aura",
    radius_prop = "ExplosionRadius",              -- 6.5 m in vdata, scales with spirit range
    radius = 6.5,
    duration = 0.26,                              -- the earliest blast seen, ExplodeDelay 0.23 s in vdata
    show_last = 0.26,                             -- the whole fuse, timed to its blast
    lingers = false,                              -- nothing left once it has blown
  },
  -- Infernus is hero_inferno (heroes.vdata, build 6860); ability_fire_bomb is his ESlot_Signature_4
  {
    id = "infernus_concussive_combustion",
    name = "Concussive Combustion",
    dodge_off = true, -- starts unticked in the Dodge list
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Infernus",
    hero_image = "panorama/images/heroes/inferno_sm_psd.vtex_c",
    hero_id = 1,                                  -- hero_inferno.m_HeroID
    image = "panorama/images/hud/abilities/inferno_bomb_psd.vtex_c",
    ability = "ability_fire_bomb",
    -- Cast on himself (instant): m_FireBombModifier (modifier_firebomb) charges on him for
    -- ExplodeDelay 3.25 s, then he blows for 125 and a 1.25 s stun to all in Radius. The modifier is
    -- m_bIsHidden, as Singularity's was, which never showed on an enemy; its m_ChargeParticle starts
    -- the ring on him, timed to the blast. In the replay (2026-11-10 22-20) the stun came 3.3 s after
    -- the cast, the ring followed him as he walked
    motion = "aura",
    charge_particle = "inferno_fire_bomb_charge.vpcf",
    charge_max = 3.3,                             -- the charge, to just past the blast
    release = 3.25,                               -- ExplodeDelay
    lingers = false,                              -- over once it blows
    radius_prop = "Radius",                       -- 12 m in vdata, +10 m with the third upgrade
    radius = 12,
    big_area = true,
  },
  {
    id = "ivy_stone_form",
    name = "Stone Form",
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor answer it at low health
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    hero = "Ivy",
    image = "panorama/images/hud/abilities/tengu/tengu_stone_form_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_tengu_stone_form",
    -- An instant cast (AbilityCastDelay 0.25 s): she turns to stone (m_StoneFormParticle), rises
    -- (LiftHeight 180, LiftTime 1.0 s), steering at up to MoveSpeedMax 8 m/s, and slams down: every
    -- enemy within Radius 5.75 m takes Damage 75 and a StunDuration 0.75 s stun
    -- (m_ImpactParticle tengu_stone_form_stomp). In the replay (2026-11-20 00-30-15, cast as Ivy) the
    -- stomp came 1.2-1.4 s after she showed as stone, 3 of 3, all from the ground; against a bot Ivy
    -- (2026-11-20) it hit you 1.28-1.29 s after her stone particle, 4 of 4. As Granny Long Legs':
    -- timed to that, kept up to past the slowest
    -- shortcut: cast in the air she falls further, and a stomp later than charge_max goes undrawn at
    -- its end; its clips were never logged off an enemy Ivy, so no landing clip ends the ring early
    charge_particle = "tengu_stone_form_model.vpcf", -- m_StoneFormParticle
    charge_max = 1.6,
    release = 1.28,
    lingers = false,                              -- over once it hits
    flat = true,                                  -- she rises before the slam
    -- she steers it after you: MoveSpeedMax 8 m/s, about 10 m over its 1.28 s, so at the cast it
    -- reaches ~16 m, a dash away; a walk only clears it late in the wind-up
    -- shortcut: the vdata top speed, not one measured; lower it if dashes are spent on Stone Forms
    -- that came down nowhere near you
    drift = 8,                                    -- MoveSpeedMax
    motion = "aura",
    radius_prop = "Radius",                       -- 5.75 m in vdata, scales with spirit range
    radius = 5.75,
  },
  -- Mo & Krill is hero_krill (heroes.vdata, build 6860), "digger" in his particles and clips and
  -- "grappler" in his ability icons. ability_burrow is his ESlot_Signature_2 and ability_throw_sand
  -- (Sand Blast) his ESlot_Signature_3
  {
    id = "krill_burrow",
    name = "Burrow",
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Mo & Krill",
    hero_image = "panorama/images/heroes/digger_sm_psd.vtex_c",
    hero_id = 18,                                 -- hero_krill.m_HeroID
    image = "panorama/images/hud/abilities/grappler/grappler_spin_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_burrow",
    -- He goes under (m_BurrowModifier, AbilityChannelTime 5 s), then shoots up, tossing everyone in
    -- Radius, and spins (m_SpinModifier: DPS in Radius for SpinDuration 1.5 s). The toss lands as
    -- he breaks the ground: modifier_citadel_tossup came on you 0.01 s before his spin was seen,
    -- and its slow 0.10 s after, so a ring drawn from the spin dodged nothing (2026-11-11). But he
    -- is under for the whole channel, every time: the spin read 5.02 s after the burrow, 5 burrows
    -- of 5, pressed again or not. So the ring rides on him through the last of his time under,
    -- timed to its end, and stays on, untimed, while he spins.
    -- shortcut: AbilityChannelTime as vdata has it (scale_duration); one with duration items is up
    -- later than drawn. Read it off his modifier if a toss ever lands after the ring's time
    modifier = "ability_burrow/modifier_",        -- "..._burrow", then "..._spin": one ring through both.
                                                  -- Its victims' "modifier_spin/modifier_slow" too: a
                                                  -- pawn without the ability doesn't match
    motion = "aura",
    radius_prop = "Radius",                       -- 5.5 m in vdata, scales with spirit range
    radius = 5.5,
    duration_prop = "AbilityChannelTime",         -- 5 s under ground
    duration = 5,
    show_last = 2,                                -- he moves under ground (BonusMoveSpeed): where he
                                                  -- comes up is only known near the end
    -- With Circles ticked in Block Entering the ring is walked out of as it appears and kept out
    -- of. Unticked, your keys are yours until this long before he is up: then a walk or a dash
    -- (in game the dashes were out in 0.16-0.24 s, the walks in 0.31-0.48 s)
    prepare = 0.75,
  },
  {
    id = "pocket_affliction",
    name = "Affliction",
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Pocket",
    image = "panorama/images/hud/abilities/synth/synth_affliction_psd.vtex_c", -- m_strAbilityImage
    ability = "synth_affliction",
    -- Cast on himself (no target): AbilityCastDelay 0.6 s, then every enemy within Radius 9 m takes
    -- the debuff (DPS 32 for DebuffDuration 10 s). Its m_CastParticle starts the ring on him, timed
    -- to the cast delay's end, so a dash out of its edge or a parry beats it.
    -- shortcut: the cast particle reaching an enemy's client is unseen (you only played him
    -- yourself, 2026-11-11); if no ring shows on an enemy Pocket, Debug Mode's "anim" lines name his
    -- cast clip for `charge_anim`
    motion = "aura",
    charge_particle = "pocket_affliction_cast",
    charge_max = 0.65,                            -- the cast delay, to just past the hit
    release = 0.6,                                -- AbilityCastDelay
    lingers = false,                              -- over once it hits
    radius_prop = "Radius",                       -- 9 m in vdata, scales with spirit range
    radius = 9,
  },
  {
    id = "pocket_enchanters_satchel",
    name = "Enchanter's Satchel",
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor answer it at low health
    hero = "Pocket",
    image = "panorama/images/hud/abilities/synth/synth_pulse_psd.vtex_c", -- m_strAbilityImage
    ability = "synth_pulse",
    -- Cast on himself (AbilityCastDelay 0.15 s): he hides in his satchel for AbilityChannelTime 1.5 s,
    -- creeping at ChannelMoveSpeed 1.3 m/s, then bursts out for Damage 65 to every enemy within Radius
    -- 12 m. His clip ability_enchant_satchel_start starts the ring on him, timed to the burst as he
    -- climbs out (ability_enchant_satchel_exit): against a bot Pocket (2026-11-28) the exit came
    -- 1.67-1.69 s after the start, 3 of 3. Its m_RadiusParticle (pocket_satchel_ring_telegraph) is
    -- only made on his own client: never seen off an enemy
    -- shortcut: the channel scales with spirit duration items, the burst then later than drawn; its
    -- end still ends the ring, so raise charge_max if the burst comes once it is gone
    motion = "aura",
    charge_anim = "ability_enchant_satchel_start",
    charge_max = 1.8,                             -- to past the slowest exit
    release = 1.67,                               -- cast delay 0.15 + AbilityChannelTime 1.5, and the bot's
    release_anim = "^ability_enchant_satchel_exit", -- he climbs out: the burst
    -- m_AoEParticle, no owner, 0.03 s before the damage (2026-11-28 22-21): cut short, he jumps out
    -- (jump_ground) with no exit clip, and the ring stayed up past the burst
    release_particle = "pocket_satchel_detonation",
    lingers = false,                              -- over once it bursts
    drift = 1.3,                                  -- ChannelMoveSpeed: he creeps it after you
    radius_prop = "Radius",                       -- 12 m in vdata, scales with spirit range
    radius = 12,
  },
  {
    id = "silver_tail_whack",
    name = "Tail Whack",
    dodge_off = true, -- starts unticked in the Dodge list
    danger = 3, -- 1 (the default) to 5: dangerous at low health; escape spells with a `danger` floor answer it then
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    hero = "Silver",
    image = "panorama/images/hud/abilities/werewolf/werewolf_tailwhack_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_werewolf_cripplingslash",
    -- Wolf form. Cast on herself: after AbilityCastDelay 0.15 s she smashes every enemy within SlashRadius
    -- 10 m (SlashHeight 3 m) for Damage 45, a 2 s disarm and a slow. Her clip starts the ring on her,
    -- timed to the smash: too soon to walk out of, so mostly a parry
    charge_anim = "ability_tail_whack",
    charge_max = 0.25,
    release = 0.15,                               -- AbilityCastDelay
    lingers = false,                              -- over once it hits
    motion = "aura",
    radius_prop = "SlashRadius",                  -- 10 m in vdata
    radius = 10,
  },
}
