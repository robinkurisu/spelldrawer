-- The debuffs Dispel Magic and Divine Barrier remove, and how much each calls for a dispel:
--   level 3  dispelled at once: silences (movement silences too: Slowing Hex), roots, disarms,
--            tethers, and marks that end in a stun or burst
--   level 2  2 points: burns, bleeds, heal cuts, resist shreds, the heavy slows
--   level 1  1 point: plain slows and small shreds
-- Below level 3 a dispel waits for enough points (rules.lua). A debuff that stacks (`stacks`)
-- counts only at its max stacks.
--
-- The debuffs are deadlock.wiki/Dispel_Magic's list (2026-11-15), named as the game names them on
-- you: "<ability>/<modifier path>", from abilities.vdata (GameTracking-Deadlock, 2026-11-11). Stuns,
-- sleeps, lifts and drags are left out: a dispel can't be pressed through them. So are Chimera Mk1
-- and Stone Form, whose only effect on you is one of those.
-- shortcut: no name here was seen in a match; Debug Mode logs each "modifier on you", so a debuff
-- that is never dispelled can be checked against its row
--
-- To add one: a row under its hero, `ability = { { "modifier", level }, ... }`, with the spell's
-- name in a comment when the ability's name doesn't say it.

-- ability -> { modifier, level, stacks }: the modifier is the end of its path under that ability;
-- `stacks`: counts only at max stacks, the modifier's own max if it reads, else this number
-- (true: no number known)
local DEBUFFS = {
  -- Abrams
  -- Shoulder Charge: its drag at level 3 on trial (you, 2026-11-15), as Luggage Cart's can be dispelled
  citadel_ability_bull_charge = { { "wall_slam_slow", 1 }, { "modifier_charge_drag_enemy", 3 } },
  -- Apollo
  ability_fencer_throwblade = { { "fencer_sigil_slow", 1 }, { "upgrade_greater_withering_whip_debuff", 3 } }, -- Disengaging Sigil
  ability_fencer_riposte = { { "modifier_fencer_riposte_attack_debuff", 2 }, { "modifier_fencer_riposte_immobilize", 3 } },
  -- Baba
  ability_baba_bubbling_brew = { { "modifier_baba_bubbling_brew_debuff", 1 }, { "modifier_baba_thread_pull", 2 } }, -- Threadsap
  ability_baba_hexing_brew = { { "modifier_baba_brew_fire", 2 }, { "modifier_baba_brew_silence", 3 } },             -- Baba's Brew
  -- Bebop
  citadel_ability_uppercut = { { "uppercut_debuff", 1 } },                          -- Exploding Uppercut
  citadel_ability_sticky_bomb = { { "modifier_citadel_sticky_bomb_attached", 3 } },
  ability_bebop_stickybomb2 = { { "slow", 1 } },
  citadel_ability_hook = { { "modifier_slow_bases", 3 }, { "modifier_bebop_hook_bullet_amp", 2 } }, -- Grapple Arm
  -- Billy
  ability_punkgoat_ult = { { "slow", 1 }, { "slam_firerate_slow", 1 } },            -- Bashdown
  ability_punkgoat_blasted = { { "blastedshred", 1 } },
  -- Calico
  ability_nano_clustergrenade = { { "modifier_nano_cluster_grenade_debuff", 1 } },  -- Gloom Bombs
  -- Celeste
  ability_unicorn_radiantblast = { { "unicorn_radiantblast_debuff", 2 } },          -- Light Eater
  ability_unicorn_prismaticguard = { { "modifier_unicorn_prismatic_guard_debuff", 3 } }, -- Dazzling Trick
  -- Deadman Danny
  ability_deadpack_flamethrower = { { "debuff", 1 }, { "resist_reduction", 2 } },   -- Jettison Fuel
  -- Drifter
  drifter_blood_blast = { { "debuff", 3 } },                                        -- Rend's silence
  drifter_shadow_mark = { { "modifier_drifter_shadow_mark_target", 2 } },           -- Stalker's Mark
  -- Dynamo
  citadel_ability_stomp = { { "debuff_modifier", 1 }, { "modifier_stomp_debuff", 2 } }, -- Kinetic Pulse
  -- Graves
  ability_necro_hauntingskull = { { "debuff", 2, true }, { "slow", 1 } },           -- Jar of Dead
  -- Grasping Hands: in a match (2026-11-15) its debuff and tether came on you with each grab, ~2 s apart,
  -- the tether read for ~0.1 s of each, and no "immobilize" was seen
  ability_necro_zombiewall = { { "debuff", 3 }, { "immobilize", 3 }, { "tether", 3 } },
  ability_necro_fear = { { "debuff", 2 } },                                         -- Essence Theft
  -- Grey Talon
  ability_power_jump = { { "modifier_slow_base", 1 } },                             -- Rain of Arrows
  ability_immobilize_trap = { { "modifier_glitch_debuff", 3 }, { "modifier_immobilize_trap_debuff", 3 } }, -- Spirit Snare
  -- Haze
  ability_sleep_dagger = { { "modifier_postsleep", 1 }, { "modifier_no_stam_recovery", 1 }, { "modifier_bullet_shred_postsleep", 2 } },
  ability_stacking_damage = { { "modifier_passive_haze_stacking_damage", 2, 40 }, { "slow", 1 } }, -- Fixation
  -- Holliday
  ability_explosive_barrel = { { "barrel_burn", 2 } },                              -- Powder Keg
  ability_crackshot = { { "slow", 1 }, { "bullet_resist_reduction", 2 } },
  -- Infernus
  ability_incendiary_projectile = { { "modifier_incendiary_debuff", 2 }, { "slow", 1 } }, -- Napalm
  ability_flame_dash = { { "modifier_flamedash_burn", 2 }, { "modifier_flamedash_debuff", 1 } },
  ability_afterburn = { { "modifier_afterburn_dot", 2 } },                          -- the burn, not its buildup
  -- Ivy
  citadel_ability_tengu_urn = { { "immobilize", 3 }, { "modifier_urn_debuff", 1 } }, -- Entangling Thorns
  -- Kelvin
  ability_ice_grenade = { { "kelvin_ice_grenade_slow", 1 }, { "chill", 1 } },       -- Frost Grenade
  ability_icebeam = { { "modifier_icebeam_stacking_slow", 2 } },                    -- Arctic Beam
  -- Lady Geist
  ability_life_drain = { { "modifier_life_drain", 2 }, { "modifier_life_drain_silence", 3 } },
  ability_blood_shards = { { "modifier_blood_shard_debuff", 2, 5 } },               -- Malice
  -- Lash
  citadel_ability_lash_down_strike = { { "modifier_slow_base", 1 } },               -- Ground Strike
  ability_lash_flog = { { "modifier_lash_flog_debuff", 1 } },
  -- McGinnis
  citadel_ability_fissure_wall = { { "slow", 1 }, { "modifier_bonus_damage_percent", 2 } }, -- Spectral Wall
  -- Mina
  ability_vampirebat_lovebites = { { "lovebites_proc", 2 }, { "slowsf", 1 } },      -- the proc, not its buildup
  -- Mirage
  mirage_fire_beetles = { { "modifier_mirage_fire_scarabs_health_loss", 2 } },      -- Fire Scarabs
  mirage_tornado = { { "slow", 1 } },                                               -- Dust Devil, once it drops you
  mirage_sand_phantom = { { "modifier_mirage_sand_phantom_passive_victim", 2, 4 }, { "mirage_djinns_mark_slow", 1 } }, -- Djinn's Mark
  -- Mo & Krill
  ability_intimidate = { { "modifier_intimidate_debuff", 2 } },                     -- Scorn
  ability_burrow = { { "modifier_slow", 1 } },
  ability_throw_sand = { { "modifier_citadel_throw_sand_debuff", 3 } },             -- Sand Blast's disarm
  -- Paige
  ability_bookworm_dragonfire = { { "groundaura_burn", 2 } },                       -- Bookwyrm
  ability_bookworm_aoemagic = { { "root", 3 }, { "slowmodifier", 1 }, { "debuff", 2 } }, -- Captivating Read
  -- Paradox
  citadel_ability_chrono_pulse_grenade = { { "modifier_chrono_pulse_grenade_debuff", 2 }, { "slow", 1 } },
  citadel_ability_chrono_time_wall = { { "modifier_citadel_silenced", 3 } },        -- the silence, not the time stop
  citadel_ability_chrono_kinetic_carbine = { { "modifier_chrono_kinetic_carbine_slow", 2 } },
  -- Pocket
  synth_barrage = { { "modifier_synth_barrage_debuff", 1 } },
  synth_pulse = { { "debuff", 1 } },                                                -- Enchanter's Satchel
  -- Rat King
  ability_ratking_scrap_grenade = { { "ratking_scrap_grenade_slow", 1 }, { "ratking_scrap_grenade_big_slow", 2 } },
  ability_ratking_ratnibble = { { "ratking_nibble_enemy", 2 }, { "ratking_nibble_enemy_linger", 1 } }, -- Rat Swarm
  -- Rem
  ability_familiar_ability02 = { { "slow", 1 } },                                   -- Pillow Toss
  -- Seven
  citadel_ability_lightning_ball = { { "gigagwatt_lightningball_slow", 1 } },
  citadel_ability_static_charge = { { "modifier_citadel_staticcharge", 3 } },       -- before its stun
  citadel_ability_static_charge_v2 = { { "modifier_citadel_staticcharge", 3 } },
  ability_power_surge = { { "modifier_power_surge_debuff", 1 } },
  -- Shiv
  citadel_ability_shiv_dagger = { { "modifier_shiv_thrown_shiv_damage_debuff", 2, 3 }, { "modifier_shiv_thrown_shiv_slow_debuff", 1 } }, -- Serrated Knives
  citadel_ability_shiv_dash = { { "modifier_shiv_dash_debuff", 1 } },               -- Slice and Dice
  -- Silver
  ability_werewolf_kickflip = { { "disarm", 3 }, { "enemysuccess", 3 }, { "debuff", 1 } }, -- Boot Kick
  ability_werewolf_netshot = { { "debuff", 3 }, { "root", 3 }, { "bonusdebuff", 1 } },     -- Entangling Bola
  ability_werewolf_maulingleap = { { "shred", 2 } },
  ability_werewolf_cripplingslash = { { "debuff", 1 }, { "disarm", 3 }, { "slow", 1 } },   -- Tail Whack
  -- Sinclair
  ability_magician_magicbolt = { { "magician_magicbolt_debuff", 2 } },              -- Vexing Bolt
  -- Solomon
  ability_chessmaster_throwbishop = { { "stack", 2, true }, { "slow", 1 }, { "dimslow", 1 } }, -- Setup Bishop
  ability_chessmaster_forkpiece = { { "debuff", 1 }, { "slow", 1 }, { "hex", 3 } }, -- Rook Battery
  -- The Doorman
  ability_doorman_bomb = { { "slow_aura_modifier", 1 }, { "debuff", 2 } },          -- Call Bell
  -- Luggage Cart: its drag can be dispelled (you, 2026-11-15). It was on you 0.78 s: of 9, the 3 whose
  -- wait was drawn under 0.5 s were dispelled and the rest ran out first, so the wait ends early for
  -- a level 3 about to run out (`go_by`)
  ability_doorman_luggage_cart = { { "drag", 3 } },
  -- Venator
  ability_priest_flashbang = { { "burn", 2 } },                                     -- Consecrating Grenade
  ability_priest_beartrap = { { "debuff", 2 }, { "immobilize", 3 }, { "tether", 2 } }, -- Hex-Lined Snap Trap
  -- Victor
  ability_frank_shocktarget2 = { { "zap_slow", 1 }, { "shock", 2 } },               -- Pain Battery
  ability_frank_painaura = { { "painauradebuff", 2 } },                             -- Aura of Suffering
  -- Vindicta
  citadel_ability_hornet_chain = { { "modifier_citadel_disarmed", 3 }, { "modifier_citadel_hornet_chain_connection", 3 } }, -- Stake
  citadel_ability_hornet_sting = { { "modifier_citadel_hornet_sting_debuff", 2 } }, -- Crow Familiar
  -- Violet
  ability_artist_rollingprojectile = { { "slow", 1 }, { "debuff", 2 } },            -- Flow State
  ability_artist_tether = { { "buildup", 3 }, { "slow", 1 } },                      -- Still Life, before its stun
  -- Viscous
  viscous_goo_grenade = { { "modifier_viscous_goo_grenade_debuff", 1 }, { "puddle_slow", 1 } }, -- Splatter
  viscous_telepunch = { { "viscous_telepunch_movement_slow", 1 }, { "viscous_punch_roll_slow", 1 } },
  -- Vyper
  ability_viper_debuffdagger = { { "debuff", 2, 3 }, { "debuffdagger_debuff", 1 } }, -- Screwjab Dagger
  ability_viper_venom = { { "viper_venom_modifier_subclass", 3 } },                 -- Lethal Venom, before its burst
  -- Warden
  ability_warden_crowd_control = { { "slow", 1 }, { "modifier_warden_crowd_control_debuff", 2 } }, -- Alchemical Flask
  ability_warden_lock_down = { { "modifier_warden_lockdown_debuff", 3 }, { "modifier_citadel_root", 3 }, -- Binding Word
    { "modifier_citadel_silenced", 3 }, { "modifier_lockdown_bullet_resist", 2 } },
  -- Wraith
  citadel_ability_card_toss = { { "diamond_card_debuff", 2 }, { "club_debuff", 1 } }, -- Card Trick
  -- Yamato
  citadel_ability_power_slash = { { "slow", 1 } },
  citadel_ability_flying_strike = { { "slow", 1 } },
  citadel_ability_healing_slash = { { "debuff", 1 } },                              -- Crimson Slash

  -- weapon items
  upgrade_weapon_backstabber = { { "modifier_backstabber_debuff", 2 } },            -- Stalker
  upgrade_slowing_bullets = { { "slowing_bullets_debuff", 1 } },
  upgrade_tech_defense_shredders = { { "modifier_tech_defense_shredders_debuff", 1 } }, -- Spirit Shredder Bullets
  upgrade_headshot_booster2 = { { "modifier_headshot_damage_debuff", 1 } },         -- Weakening Headshot
  upgrade_hollow_point_rounds = { { "modifier_bullet_armor_shredder", 1 } },
  upgrade_close_quarter_combat = { { "modifier_slow_base", 1 } },                   -- Point Blank
  upgrade_spellslinger_headshots = { { "modifier_spellslinger_headshots_debuff", 2, 4 }, { "modifier_tech_defense_shredders_debuff", 1 } }, -- Spirit Rend
  upgrade_toxic_bullets = { { "modifier_item_bleeding_bullets_damageovertime", 2 } }, -- the bleed, not its buildup
  upgrade_capacitor = { { "modifier_weapon_capacitor_slow", 3 } },                 -- silences movement
  upgrade_banshee_slugs = { { "modifier_headshot_damage_debuff", 2 } },             -- Crippling Headshot
  upgrade_crushing_fists = { { "modifier_crushing_fists_debuff", 2, 6 } },
  upgrade_proc_silence = { { "modifier_citadel_silence_proc_debuff", 3 }, { "modifier_citadel_silenced", 3 }, -- Silencer
    { "modifier_citadel_silence_proc_tech_damage_reduction", 1 } },
  upgrade_silencer = { { "modifier_citadel_active_silenced", 3 } },
  -- vitality items
  upgrade_healbane = { { "modifier_healbane_debuff", 2 } },
  upgrade_boxing_glove = { { "modifier_slow_base", 1 } },                           -- Lifestrike
  upgrade_inhibitor = { { "debuff", 2 } },
  upgrade_siphon_bullets = { { "modifier_siphon_bullets_health_loss", 2 } },
  upgrade_phantom_strike = { { "modifier_slow_base", 3 }, { "modifier_citadel_pulldown_to_ground", 1 } }, -- its slow disarms
  -- spirit items
  upgrade_withering_whip = { { "modifier_withering_whip_debuff", 2 } },             -- Rusted Barrel
  upgrade_acolytes_glove = { { "modifier_acolytes_glove_debuff", 1 } },             -- Spirit Strike
  upgrade_bullet_resist_shredder = { { "modifier_bullet_armor_shredder", 1 } },
  upgrade_cold_front = { { "modifier_slow_base", 1 } },
  upgrade_magic_slow = { { "mystic_slow_debuff", 1 } },                             -- Mystic Slow
  upgrade_containment = { { "modifier_slow_base", 3 } },                            -- Slowing Hex: silences movement
  upgrade_spirit_sap = { { "modifier_spirit_sap_debuff", 2 } },
  upgrade_suppressor = { { "debuff_modifier", 1 } },
  upgrade_rupture = { { "modifier_rupture", 3 } },                                  -- Decay
  upgrade_greater_withering_whip = { { "upgrade_greater_withering_whip_debuff", 3 } }, -- Disarming Hex
  upgrade_target_stun = { { "modifier_citadel_delayed_stun", 3 } },                 -- Knockdown, before its stun
  upgrade_targeted_silence = { { "modifier_citadel_silenced", 3 } },                -- Silence Wave
  upgrade_spirit_snatch = { { "modifier_upgrade_spirit_snatch_debuff", 2 } },
  upgrade_arctic_blast = { { "modifier_slow_base", 2 } },                           -- the slow, not the freeze
  upgrade_escalating_exposure = { { "modifier_debuff", 2, 12 } },
  upgrade_focus_lens = { { "modifier_citadel_silenced", 3 }, { "modifier_focus_lens_damage", 2 }, { "modifier_spirit_sap_debuff", 2 } },
  upgrade_ultimate_burst = { { "modifier_ultimate_burst_delayed_effect", 3 }, { "slow_sf", 1 }, { "mystic_slow_debuff", 1 } }, -- Lightning Scroll
  upgrade_mystic_reverb = { { "modifier_mystic_reverb_explosion", 2 }, { "mystic_reverb_slow", 1 } },
  upgrade_spirit_burn = { { "modifier_spirit_burn_dot", 2 } },
  upgrade_aoe_root = { { "modifier_citadel_containment_victim", 3 }, { "modifier_slow_base", 3 } }, -- Vortex Web
}

-- debuffs the game names with no ability in front (modifiers.vdata)
local GLOBAL = {
  modifier_escalating_exposure_tech_armor_debuff = { "modifier_escalating_exposure_tech_armor_debuff", 1 }, -- Mystic Vulnerability
}

return {
  DEBUFFS = DEBUFFS,
  GLOBAL = GLOBAL,
}
