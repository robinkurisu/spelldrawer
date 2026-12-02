-- "target" spells: cast at one hero, not at a spot, drawn as a line from the caster to you and a
-- ring on you. No spot is out of it, so Evade only parries it. Besides the fields in
-- spells/all.lua, a "target" entry has:
--
--   particles     the caster's own tell through the cast (what starts it, as for any spell)
--   target_particles  particle substrings only the target's client makes (a screen effect): seen,
--                 it is aimed at you whatever the caster's aim reads as, and it starts the spell
--                 itself, timed from it, on the hero playing the spell's hero
--   range_prop    ability property holding the cast range; `range` in meters when it is missing
--   angle         full width in degrees of the cone in front of the caster that the target is
--                 picked in (default 90): you are the target if you stand in range and in it
--                 through the cast delay
--   hit_delay     seconds from the tell to the hit (the cast delay, plus a charge's time)
--   speed         units/s of the projectile that then flies to you, if any: its flight is added
--   tracked       true for a shot that follows its target (Decay), its `particles` on the projectile:
--                 once the scan finds it the shot is the tell. It is aimed at you when it heads your
--                 way, and timed by its own distance to you, wherever its caster stands or aims
--   cast_anim     the exact name of the caster's clip that casts it (Decay's cast_start), for a shot the
--                 scan finds too late: from the clip it is cast at you if you stand in its range and
--                 cone, timed `hit_delay` and its flight from where he stood. Any enemy's clip counts
--   aim_particle  substring of the preview particle its aim shows on the caster (Decay's
--                 rupture_projectile_preview): with it, his clips only count while it is the last
--                 preview he showed, so another aimed item's clips don't
--   no_preview    true for an instant cast, which shows no preview: a preview just before his clips
--                 makes them another item's
--   aim_anim      the clip he aims it with (aim_item): `cast_anim` (or, for a shot's lane, `throw_anim`)
--                 only counts `aim_gap` { from, to } seconds after it (default 0.03 to 2: aimed, then
--                 clicked; an instant cast's two clips come together, the cast first: { -0.15, 0.03 })
--   mark_modifier modifier substring (lower case) the spell puts on you while you are its target
--                 (Chain Gang's chain): you are the target while you wear it, whatever the caster's
--                 aim and range say, and no longer once it is gone. The tell is then the caster's
--                 `modifier`, or, with none, the mark itself as it comes on you (Death Slam's lock-on);
--                 that one holds you as its target until the hit, mark or not
--   mark_only     true where the mark gone means the hit is off (Hotel Guest's timer, gone once you
--                 are out of the hotel): you are the target only while you wear it

return {
  {
    id = "apollo_ultimate_mark",
    name = "Itani Lo Sahn Mark",
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Apollo",
    image = "panorama/images/hud/abilities/fencer/fencer_ult_psd.vtex_c",
    ability = "ability_fencer_ultimate",
    -- Everyone the dash passes wears m_TargetModifier ("cursed", _class modifier_fencer_ultimate_target),
    -- which blows for DelayedDamage 200 when it runs out. As Death Slam's lock-on, the mark is the
    -- tell: no spot is out of it once you wear it, so only a parry or a phase answers it.
    -- shortcut: the mark's name is vdata's, never seen on you in game (the replay was cast as Apollo):
    -- Debug Mode's "modifier on you" lines give the real one if it never shows
    mark_modifier = "fencer_ultimate/cursed",
    motion = "target",
    -- A bot flinched as the dash hit and again 1.48 s later, the blast (replay 2026-11-12 20-46);
    -- vdata's DebuffDuration is 1.8 s. Timed to the sooner: Counterspell's 0.8 s covers both
    hit_delay = 1.5,
  },
  {
    id = "bebop_sticky_bomb",
    name = "Sticky Bomb",
    danger = 3, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Bebop",
    image = "panorama/images/hud/abilities/bebop/bebop_sticky_bomb_psd.vtex_c",
    ability = "citadel_ability_sticky_bomb",
    -- Instant cast on one unit within AbilityCastRange 6 m, an enemy or one of his own: m_BombAttachedModifier
    -- (modifier_citadel_sticky_bomb_attached) sits on it for FuseTime 3.5 s, then it blows for Damage 85
    -- to everyone of the other team within Radius 8 m. On you it goes where you go, so no spot is out of
    -- it: only Counterspell answers it. In a match (2026-11-21) the blast hit you 3.51-3.54 s after the
    -- mark, 5 of 5. Cleansed (Dispel Magic) it doesn't blow: the target only while you wear it
    mark_modifier = "sticky_bomb_attached",
    mark_only = true,
    motion = "target",
    range_prop = "AbilityCastRange",
    range = 6,                                    -- unread: the mark decides the target, not this
    hit_delay = 3.5,                              -- FuseTime
  },
  {
    id = "billy_chain_gang",
    name = "Chain Gang",
    cc = true, -- its chain pulls you: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: escape spells with a `danger` floor (Shadow Transformation, 5) answer it
    hero = "Billy",
    image = "panorama/images/hud/abilities/punkgoat/goat_chaingang_psd.vtex_c",
    ability = "ability_punkgoat_tether",
    -- Instant cast that chains every enemy hero in range to Billy (punkgoat_tether_projectile),
    -- then yanks them in after AbilityDuration 2.8 s. Once you are chained no spot is out of the
    -- pull: in game (2026-11-09) Evade walked 4.3 m out of the 12 m ring this used to draw around
    -- him and was pulled all the same. So it is cast at you for as long as you wear the chain,
    -- and only parried. Counterspell blocks the pull: parried 0.24 s before it, its
    -- modifier_active came on as the pull was due and no pull modifier followed (2026-11-09)
    modifier = "waiting_for_pull",                -- m_WaitingToPullModifier._my_subclass_name (_class
                                                  -- modifier_punkgoat_tether_waiting): on Billy until the pull
    mark_modifier = "punkgoat_tether/tether",     -- "Chained to Billy" (_class modifier_punkgoat_tether): on
                                                  -- you while chained, gone when the chain breaks (no line
                                                  -- of sight for RopeSnapNoLOSDuration 0.5 s)
    motion = "target",
    range_prop = "AbilityCastRange",              -- 12 m grab radius in vdata, +5 m with the third upgrade
    range = 12,
    -- shortcut: AbilityDuration as vdata has it; a Billy with duration items pulls later, still inside
    -- Counterspell's 0.8 s block up to +0.55 s. Read it off his ability if one ever pulls past that
    hit_delay = 2.8,                              -- the pull landed 2.81 s after his modifier was seen
  },
  -- Deadman Danny is hero_deadpack internally (heroes.vdata, build 6860). His slots are
  -- ability_deadpack_chargeblast, _rocketeer, _flamethrower and _ultimate; his particles live
  -- under particles/abilities/airheart/, which no other ability uses.
  {
    id = "danny_close_the_deal",
    name = "Close the Deal",
    cc = true, -- it grabs you and slams you down: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Deadman Danny",
    hero_image = "panorama/images/heroes/deadpack_sm_psd.vtex_c",
    hero_id = 78,                                 -- hero_deadpack.m_HeroID
    image = "panorama/images/hud/abilities/deadpack/deadpack_flight_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_deadpack_ultimate",
    -- Unit-targeted (an enemy hero within GrabRange 10 m, picked in a cone in front of him):
    -- AbilityCastDelay 0.5 s, then he charges for m_flChargeTime 0.25 s, grabs the target and flies
    -- up with him to slam down. Through the cast delay his m_AutoCastDelayModifier ("castdelay")
    -- wears airheart_ult_telegraph. vdata gives no cone width for him: 90 deg, as Soul Exchange's
    particles = { "airheart_ult_telegraph.vpcf" },
    motion = "target",
    range_prop = "AbilityCastRange",              -- 10 m in vdata (GrabRange)
    range = 10,
    angle = 90,
    -- not the cast delay plus the charge (0.75 s): in game (2026-11-09, four ults from 3-6 m) the
    -- grab landed 0.47-0.54 s after the telegraph was seen, and a parry timed to 0.75 s was tapped
    -- as he grabbed. Early, the 0.8 s parry still covers a longer charge
    hit_delay = 0.45,
  },
  {
    id = "doorman_hotel_guest",
    name = "Hotel Guest",
    cc = true, -- it freezes you and takes you away: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: Extreme (5) by default, so escapes kept for Extreme answer it
    hero = "Doorman",
    -- shortcut: the icon's file is a guess from the pak's names (doorman_elevator_psd), a blank
    -- menu icon if wrong
    image = "panorama/images/hud/abilities/doorman/doorman_elevator_psd.vtex_c",
    ability = "ability_doorman_hotel",
    -- Cast at one enemy hero, and on you the tick it is cast: of two casts (2026-11-17, a sandbox
    -- Doorman 4.9 m off) his ability_doorway_precast clip came 0.06 s before one and not at all
    -- before the other, so nothing answers the cast. /freeze, /pre_teleport and
    -- /teleport_fx come on you together; 1.0 s later you are in the hotel (/hotel, /damage_timer),
    -- and 6.5 s after that, not out of it, you lose 200 health and are frozen 0.5 s more.
    -- Nothing can be done while /freeze holds you, and nothing known comes before it, so the cast
    -- itself is not answered: the hit is the hotel's, 6.5 s after /damage_timer comes on you, and
    -- Counterspell goes Hit Buffer before that, only while you still wear the timer (`mark_only`).
    -- Counterspell tapped 0.40 and 0.75 s before it blocked the hit, 2 of 2, and none was spent
    -- after going out the door (2026-11-17). Unstoppable, pressed 0.80 s before, kept the last
    -- freeze off but not the 200 damage
    mark_modifier = "doorman_hotel/damage_timer",
    mark_only = true,
    motion = "target",
    range_prop = "AbilityCastRange",
    range = 10,                                   -- unread: the mark decides the target, not this
    hit_delay = 6.5,
  },
  {
    id = "ghost_soul_exchange",
    name = "Soul Exchange",
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Lady Geist",
    image = "panorama/images/hud/abilities/spectre/blood_exchange_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_health_swap",              -- hero_ghost ESlot_Signature_4 (heroes.vdata)
    -- Unit-targeted (TARGETING_LOCATION_UNIT, an enemy hero, picked in the 90 deg cone in front of
    -- her, m_flTargetingConeAngle): AbilityCastDelay 0.1 s, then a tracked projectile at 1200 u/s
    -- (m_mapProjectileInfos.primary, no warning particle) swaps the health. Through the cast delay
    -- m_PreCastModifier puts ghost_blood_exchange_caster on her, and on the target's screen alone
    -- ghost_blood_exchange_tgt_screen (abilities.vdata ability_health_swap, build 6860)
    particles = { "ghost_blood_exchange_caster.vpcf" },
    target_particles = { "ghost_blood_exchange_tgt_screen" },
    motion = "target",
    range_prop = "AbilityCastRange",              -- 5.5 m in vdata
    range = 5.5,
    angle = 90,
    -- In game (2026-11-09, three casts at 5 m) her caster tell never reached the client; the screen
    -- tell did, and the swap's modifier_health_swap_debuff landed on you 0.10-0.11 s after it: the
    -- cast delay, with no flight after it to add
    hit_delay = 0.1,                              -- AbilityCastDelay
  },
  {
    id = "lash_death_slam",
    name = "Death Slam",
    cc = true, -- it grabs and lifts you: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Lash",
    image = "panorama/images/hud/abilities/lash/lash_counter_lash_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_lash_ultimate",
    -- Instant cast: after AbilityCastDelay 0.3 s every enemy hero in his LockonConeAngle 40 deg within
    -- AbilityCastRange 20 m is locked on (m_TargetModifier "lockon"), then he grabs them, lifts and
    -- slams them (ImpactDamage 105, a 40% slow). As Chain Gang's chain, the mark is the tell: no spot
    -- is out of it once you wear it, so only Counterspell answers it. In the replay (2026-11-10 23-24)
    -- "citadel_ability_lash_ultimate/lockon" came on you 0.29 s after his ability_deathslam_lift
    -- clip, from 16.5 m; a cast from 24 m put none on you
    mark_modifier = "lash_ultimate/lockon",
    motion = "target",
    range_prop = "AbilityCastRange",              -- 20 m
    range = 20,
    angle = 40,                                   -- LockonConeAngle
    -- The grab (modifier_lash_grapple_enemy_debuff on you) came 2.32-2.33 s after the mark, 3 slams of
    -- 3 (2026-11-10): his 2.3 s AbilityChannelTime run out. The slam itself, 110 damage, came 1.32 s
    -- after that, too late to block. Counterspell blocks the grab: tapped by hand 1.47-1.86 s after the
    -- mark, 3 of 3 blocked it (2026-11-10, replay 23-36). Timed 0.2 s before the grab, the parry
    -- (Hit Buffer before it) comes in that window
    -- A player lets go as soon as he can: in a match the grab came 0.70-0.79 s after the mark, 4 of 4
    -- (2026-11-12, another player's log), and a parry timed to 2.1 s was tapped a second into the grab.
    -- He can't throw at once: as Lash, attack pressed 0.09-0.50 s after the lock-on did nothing, and the
    -- grab came 0.70-0.72 s after it, 3 of 3 (2026-11-13), as those four did. Timed to that: the parry
    -- (Hit Buffer 0.45 s before it) is up from ~0.45 s to ~1.05 s after the mark. His aim tells nothing:
    -- it didn't turn before any of the three throws
    -- shortcut: a sandbox bot, or a Lash who holds the whole channel (the grab 2.31-2.33 s on, 9 of 9),
    -- grabs after the parry ends; parry again as the first ends if that is seen in a match
    hit_delay = 0.7,
  },
  {
    id = "seven_static_charge",
    name = "Static Charge",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Seven",
    image = "panorama/images/hud/abilities/giga_static_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_static_charge",
    -- Cast at one enemy hero within AbilityCastRange 15 m, in m_flTargetingConeAngle 20 deg in front of
    -- him, after AbilityCastDelay 0.2 s: m_StaticChargeModifier (modifier_citadel_staticcharge) sits
    -- on the target for ShockDelay 3.5 s (m_bDurationReducible false), then stuns him and every
    -- enemy within ShockRadius 5 m for StunDuration 0.9 s. As Death Slam's lock-on, the charge is the
    -- tell: no spot is out of it once you wear it, so only Counterspell answers it.
    -- shortcut: hit_delay is ShockDelay as vdata has it, not timed in game, and a charge on an ally
    -- near you (its 5 m stun reaches you too) is not drawn. Debug Mode's "modifier on you" lines
    -- give the real name and time if it parries early or late
    mark_modifier = "staticcharge",
    -- cleansed (Dispel Magic) the stun never comes: the target only while you wear it
    mark_only = true,
    motion = "target",
    range_prop = "AbilityCastRange",              -- 15 m in vdata, +5 m with the second upgrade
    range = 15,
    angle = 20,                                   -- m_flTargetingConeAngle
    hit_delay = 3.5,                              -- ShockDelay
  },
  {
    id = "rem_nap_time",
    name = "Nap Time",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Rem",
    image = "panorama/images/hud/abilities/familiar/familiar_sleep_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_familiar_ability01",
    -- Instant cast: after AbilityCastDelay 0.18 s he floats up and channels for AbilityChannelTime
    -- 1.9 s (m_flStatScale 0: duration items don't stretch it; CANNOT_CANCEL_DURING_CHANNEL), staring
    -- at every enemy hero in his view within Radius 19 m (m_StaringModifier "staring", a 20% slow);
    -- as it ends they fall asleep for SleepDuration 4 s. As Death Slam's lock-on, the stare on you is
    -- the tell: no spot is out of it once you wear it, so only Counterspell answers it.
    -- shortcut: unseen from an enemy's side. Taken from vdata: the stare as a hidden modifier on you
    -- from the channel's start, the sleep 1.9 s on. A stare that comes on late (you walked into his
    -- view mid-channel) is timed late. Debug Mode's "modifier on you" lines time the sleep
    -- ("..._ability01/effect") against the stare
    mark_modifier = "familiar_ability01/staring",
    motion = "target",
    range_prop = "Radius",                        -- 19 m in vdata, +3 m with the second upgrade
    range = 19,
    angle = 35,                                   -- m_flTargetingConeAngle, his preview's cone (the sim's)
    hit_delay = 1.9,                              -- AbilityChannelTime
  },
  {
    id = "shiv_killing_blow",
    name = "Killing Blow",
    danger = 5, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Shiv",
    image = "panorama/images/hud/abilities/shiv/shiv_killing_blow_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_shiv_killing_blow",
    -- Cast at one enemy within AbilityCastRange 12 m, in m_flTargetingConeAngle 20 in front of him, at
    -- low health (EnemyHealthPercent 18%): AbilityCastDelay 0.05 s, then he leaps onto you at
    -- MoveSpeedToTarget 30 m/s, MinTimeToTarget 0.5 s at least, and executes. Only a parry answers it.
    -- m_KillingBlowCastParticle starts it, timed to the leap's end.
    -- shortcut: the cast particle reaching an enemy's client is unseen (you only played him yourself,
    -- 2026-11-11). If no line and ring show on you, Debug Mode's "recent" lines name his tell
    particles = { "shiv_killing_blow_cast.vpcf" }, -- the .vpcf keeps it off _cast_tgt_icon
    motion = "target",
    range_prop = "AbilityCastRange",              -- 12 m in vdata, +6 m with the first upgrade
    range = 12,
    -- shortcut: read as the half angle (Drifter's Rend warns it may be), so 40 wide; a narrower fan
    -- that missed you would cost the parry
    angle = 40,
    -- Not MinTimeToTarget's 0.5 s: in game (replay 2026-11-11 16-14-55) the execute landed 0.07-0.41 s
    -- after the cast particle, 8 casts (his leap clip 0.04 s after it, the slash as it hit). Timed at
    -- 0.55, the parry went 0.29 s in, after 5 hits of 6. Timed under Hit Buffer it goes at once, and
    -- its 0.8 s block covers them all
    hit_delay = 0.15,
  },
  {
    id = "warden_binding_word",
    name = "Binding Word",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Warden",
    image = "panorama/images/hud/abilities/warden/warden_lock_down_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_warden_lock_down",
    -- Cast at one enemy hero within AbilityCastRange 15 m, in m_flTargetingConeAngle 70 in front of
    -- him, after AbilityCastDelay 0.15 s: m_DebuffModifier (modifier_warden_lockdown_debuff, hidden)
    -- sits on the target for EscapeTime 2.8 s, then immobilizes him for ImmobilizeDuration 1.75 s and
    -- deals Damage 110, unless he gets EscapeRange 20 m from Warden first. As Static Charge's charge,
    -- the mark is the tell, cast at you and timed EscapeTime on, so only Counterspell answers it.
    -- shortcut: running 20 m off is not planned (no dodge reads a range from the caster). hit_delay
    -- is EscapeTime as vdata has it, not timed in game: Debug Mode's "modifier on you" lines give
    -- the real name and the root's time
    mark_modifier = "lockdown_debuff",
    -- cleansed (Dispel Magic) or escaped past 20 m, the root never comes: the target only while worn
    mark_only = true,
    motion = "target",
    range_prop = "AbilityCastRange",              -- 15 m in vdata
    range = 15,
    angle = 70,                                   -- m_flTargetingConeAngle
    hit_delay = 2.8,                              -- EscapeTime
  },
  {
    id = "wraith_telekinesis",
    name = "Telekinesis",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Wraith",
    image = "panorama/images/hud/abilities/wraith_lift_psd.vtex_c", -- m_strAbilityImage
    ability = "citadel_ability_psychic_lift",
    -- Cast at one enemy hero within AbilityCastRange 10 m, in m_flTargetingConeAngle 60 in front of
    -- her: AbilityCastDelay 0.45 s, then she lifts you (modifier_citadel_psychiclift, stunned) for
    -- AbilityChannelTime 1.25 s and slams you down. Only Counterspell answers it.
    -- m_TargetParticle plays on her target as the cast starts (with m_TargetCastSound
    -- "Wraith.Telekinesis.Victim.Alert"): on you, it is aimed at you, and it starts the spell
    -- shortcut: unseen from an enemy's side (you only played her yourself, 2026-11-11: your key to the
    -- bot's knockdown_large_start clip was 0.55 s, from 10.1 m). If no line and ring show on you, Debug
    -- Mode's "recent" lines name her tell
    target_particles = { "wraith_psychic_lift_cast.vpcf" },
    motion = "target",
    range_prop = "AbilityCastRange",              -- 10 m in vdata, +6 m with the third upgrade
    range = 10,
    angle = 60,                                   -- m_flTargetingConeAngle
    hit_delay = 0.45,                             -- AbilityCastDelay
  },
  {
    id = "violet_still_life",
    name = "Still Life",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Violet",
    image = "panorama/images/hud/abilities/artist/artist_portrait_psd.vtex_c", -- m_strAbilityImage
    ability = "ability_artist_tether",
    -- Cast at one enemy hero within AbilityCastRange 25 m, in m_flTargetingConeAngle 20 deg in front of
    -- her, with no cast delay: she paints him for AbilityChannelTime 2.6 s (m_BuildupModifier "buildup"
    -- on him, BuildUpPerSecond 33 while she sees him), then throws a tracked stun (m_flSpeed 3500) for
    -- StunDuration 0.9 s. As Chain Gang's chain, the buildup on you makes you its target: no spot is out
    -- of it, so only Counterspell answers it. In the replay (2026-11-11 18-07-04, played as her, ~5 m
    -- off) the canvas came up at 10.2 s and the stun landed at 13.0 s: the channel, then the throw.
    -- She can cancel it, and it breaks past TetherBreakRange 35 m: her channel modifier gone before
    -- the 2.6 s are up, it is off, and no Counterspell is spent on it; once they are up the stun is on
    -- its way, held to the hit. Her modifier is only seen on the scan (her slots don't read), so a
    -- cancel is known up to 0.4 s late: one in the channel's last ~0.5 s still costs the parry.
    -- shortcut: both modifiers are from vdata, not seen from an enemy's side (the hidden "self" read
    -- as Billy's hidden waiting_for_pull is). If no ring shows on you, Debug Mode's "modifier on you"
    -- lines give the buildup's name and time against "..._tether/stunned"
    modifier = "artist_tether/self",              -- m_SelfModifier: on her while she channels
                                                  -- (AG2 state "still_life_channeling")
    mark_modifier = "artist_tether/buildup",
    motion = "target",
    range_prop = "AbilityCastRange",              -- 25 m in vdata
    range = 25,
    angle = 20,                                   -- m_flTargetingConeAngle
    -- In game (2026-11-18, 3 of 3) the stun landed 2.60 s after the buildup came on you, wherever she
    -- stood: its flight isn't added (m_flSpeed 3500). Added, the hit read 0.11-0.29 s late and the
    -- parry, tapped that much late, didn't come up before the stun, 3 times of 3
    hit_delay = 2.6,                              -- AbilityChannelTime
  },
  {
    id = "item_knockdown",
    name = "Knockdown",
    cc = true, -- it stuns, sleeps, roots, silences or disarms: Unstoppable answers it
    danger = 4, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/knockdown_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_target_stun",
    -- Cast at one enemy hero within AbilityCastRange 45 m: m_StunDelayModifier
    -- ("upgrade_target_stun/modifier_citadel_delayed_stun") sits on him for StunDelay 2 s, then the
    -- anvil stuns him (modifier_citadel_knockdown). As Death Slam's lock-on, the mark is the tell:
    -- no spot is out of it, so only Counterspell answers it. In game (2026-11-11, 7 hits on you) the
    -- stun came 1.97-2.02 s after the mark; 4 more marks had no stun after them.
    -- shortcut: what stopped those 4 isn't in the log; Debug Mode's "modifier on you" lines show a
    -- blocked one as the mark with no modifier_citadel_knockdown 2 s on
    mark_modifier = "target_stun/modifier_citadel_delayed_stun",
    -- the mark gone before its 2 s is the stun off: Dispel Magic took it off you, and kept as the
    -- target to the hit, Counterspell was spent on nothing 0.4 s before it, 2 of 2 (2026-11-20).
    -- Its cast sound (Mods.Tech.Knockdown.Cast) comes with the mark, so the mark stays the tell
    mark_only = true,
    motion = "target",
    range = 45,                                   -- AbilityCastRange (the simulator's)
    hit_delay = 2.0,                              -- StunDelay
  },
  {
    id = "item_decay",
    name = "Decay",
    items_off = true, -- starts unticked in the Items list
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/decay_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_rupture",
    -- Cast at one enemy hero within AbilityCastRange 20 m, in m_flTargetingConeAngle 60 in front of the
    -- caster (upgrade_tracking_projectile_apply_modifier): after AbilityCastDelay 0.1 s a
    -- citadel_tracked_projectile follows him at m_flSpeed 800 and puts m_TargetModifier
    -- ("upgrade_rupture/modifier_rupture") on him for AbilityDuration 12 s. No spot is out of it, so
    -- only Counterspell answers it. In game (2026-11-11, replay 21-02-27) the modifier came on you
    -- 0.90 and 1.29 s after the cast; parried by hand 0.6-0.7 s after it, 6 casts put none on you.
    -- The modifier is the hit itself, too late for a tell. The scan finds its
    -- C_CitadelTrackedProjectile 0.6-0.8 s after the cast (2026-11-11, replay 21-16, 12 casts): from
    -- 13 m that left 0.14 s, or nothing (4 more casts were never found), so the shot only corrects
    -- the timing once seen
    particles = { "rupture_projectile.vpcf" },    -- m_particle; the .vpcf keeps it off _preview, _trail_rope
    tracked = true,
    -- The tell is the caster's clips. He aims first (CITADEL_ABILITY_ACTIVATION_PRESS): aim_item, again
    -- every 1.67 s for as long as he holds it, and nothing is cast yet. His click is cast_start: it
    -- came 0.48 s before the modifier from 10.6 m, the shot's flight at 800 u/s, so it leaves with it
    -- (a bot's cast_start follows its aim_item by 0.05-0.07 s; a player's came 0.43 s on). The two in
    -- the same frame are an instant cast's, Silence Wave's, and no Decay: it drew this ring with
    -- every wave, and parried them (2026-11-11).
    -- shortcut: both are every aimed item's clips, and whose items an enemy holds doesn't read: any
    -- enemy casting any aimed item at you from inside 20 m draws it, a parry wasted (one that blocks
    -- nothing leaves Counterspell ready). One cast timed: Debug Mode's "Decay cast by" against
    -- "detected Decay" and the parry's "before the hit" times the rest
    aim_anim = "aim_item",
    cast_anim = "cast_start",
    -- Which item those clips cast is told by the preview his aim shows 0.03-0.07 s before them
    -- (m_previewParticle, seen on the target's client too: 3 Decays of 3, and knock_down_preview
    -- before 4 Knockdowns of 4, 2026-11-11 replay 21-38). Without it a bot's Knockdown drew this ring
    -- until its own mark came, and Silence Wave's did with every wave
    aim_particle = "rupture_projectile_preview",
    aim_gap = { -0.15, 2 },                       -- the preview names it: the clips may come together
    -- In a sandbox (2026-11-19) the bot played no aim_item and Decay was cast off its shot alone, seen
    -- 0.3-0.5 s after the cast. Its sound came from him 0.08 s after cast_start (8 of 8): cast from it,
    -- the clips and the shot kept as they were
    cast_sound = "Mods.Tech.Decay.Cast",
    motion = "target",
    -- 20 m in vdata, scaled by spirit range (ETechRange), and an enemy's doesn't read: in game
    -- (2026-11-11, replay 21-25) casts that took 0.97-1.4 s to land, 19-28 m, were not taken from the
    -- clip at 20
    range_prop = "AbilityCastRange",
    range = 30,
    angle = 60,                                   -- m_flTargetingConeAngle
    speed = 800,                                  -- m_flSpeed
  },
  {
    id = "item_slowing_hex",
    name = "Slowing Hex",
    items_off = true, -- starts unticked in the Items list
    cc = true, -- it silences your movement abilities: Unstoppable answers it
    danger = 3, -- 1 (the default) to 5: dodged while Dodge Only Dangerous is held (4 and up)
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/slowing_hex_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_containment",
    -- Cast at one enemy hero within AbilityCastRange 25 m, in m_flTargetingConeAngle 45 in front of the
    -- caster: a citadel_tracked_projectile at m_flSpeed 3149.61 that slows (SlowPercent 16) and
    -- silences movement abilities for AbilityDuration 3.5 s. Only Counterspell answers it. As Decay,
    -- cast from its caster's clips, named by its preview. In game (2026-11-11, replay 21-48, a bot
    -- 12.1 m off) "upgrade_containment/modifier_slow_base" came on you 0.20-0.21 s after his
    -- cast_start, 3 of 3: the shot's 0.15 s flight and 0.05 s before it leaves.
    -- shortcut: too fast for the scan to find its shot (0.6 s), so it is timed from the clip alone;
    -- nearer than ~8 m it lands inside the parry's own 0.1 s
    aim_anim = "aim_item",
    cast_anim = "cast_start",
    aim_particle = "upgrade_containment_projectile_preview", -- m_previewParticle
    aim_gap = { -0.15, 2 },
    -- In a sandbox (2026-11-19) the bot played no aim_item, only cast_start, so the clips never cast it.
    -- Its sound came from him 0.08 s after cast_start and 0.16-0.26 s before the slow (5 of 5)
    -- shortcut: timed from the sound as from the clip, so its drawn hit is ~0.08 s late; Counterspell's
    -- 0.8 s block covers it
    cast_sound = "Mods.Tech.Slowing.Hex.Cast",
    motion = "target",
    -- vdata's range scales with spirit range and its cone is a bot's aim still turning: both with slack
    range = 35,
    angle = 60,
    hit_delay = 0.05,
    speed = 3149.61,                              -- m_flSpeed
  },
  {
    id = "item_spirit_sap",
    name = "Spirit Sap",
    items_off = true, -- starts unticked in the Items list
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/spirit_sap_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_spirit_sap",
    -- Cast at one enemy hero within AbilityCastRange 35 m, in m_flTargetingConeAngle 45: a
    -- citadel_tracked_projectile at m_flSpeed 2500 that puts "upgrade_spirit_sap/modifier_spirit_sap_debuff"
    -- on him for AbilityDuration 12 s. Only Counterspell answers it. As Slowing Hex. In game (2026-11-11,
    -- replay 21-48, 12.1 m off) it landed 0.23-0.26 s after his cast_start, 3 of 3: 0.19 s of flight
    -- and 0.05 s before it leaves
    aim_anim = "aim_item",
    cast_anim = "cast_start",
    aim_particle = "spirit_sap_preview",          -- m_previewParticle
    aim_gap = { -0.15, 2 },
    -- As Slowing Hex's: no aim_item in a sandbox (2026-11-20); its sound came from him 0.08 s after
    -- cast_start and 0.19-0.22 s before the debuff (2 of 2)
    cast_sound = "Mods.Tech.Spirit.Sap.Cast",
    motion = "target",
    range = 45,                                   -- with slack, as Slowing Hex's
    angle = 60,
    hit_delay = 0.05,
    speed = 2500,                                 -- m_flSpeed
  },
  {
    id = "item_disarming_hex",
    name = "Disarming Hex",
    items_off = true, -- starts unticked in the Items list
    cc = true, -- it disarms: Unstoppable answers it
    danger = 3, -- as Slowing Hex
    hero = "Items",
    item = true,
    image = "panorama/images/items/spirit/disarming_hex_psd.vtex_c", -- m_strShopIconLarge
    ability = "upgrade_greater_withering_whip",
    -- Cast at one enemy hero within AbilityCastRange 32 m, in m_flTargetingConeAngle 45: a
    -- citadel_tracked_projectile at m_flSpeed 1560 that puts "upgrade_greater_withering_whip_debuff"
    -- (a disarm) on him for AbilityDuration 4.25 s. Only Counterspell answers it. As Spirit Sap.
    -- shortcut: hit_delay and the clips are Spirit Sap's, not yet timed in game; if Debug Mode shows its
    -- hit off, time it as Spirit Sap's was
    aim_anim = "aim_item",
    cast_anim = "cast_start",
    aim_particle = "disarming_hex_preview",       -- m_previewParticle
    aim_gap = { -0.15, 2 },
    cast_sound = "Mods.Tech.Disarming.Hex.Cast",
    motion = "target",
    range = 42,                                   -- with slack, as Slowing Hex's
    angle = 60,
    hit_delay = 0.05,
    speed = 1560,                                 -- m_flSpeed
  },
}
