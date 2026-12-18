-- The escape spells and items the dodge casts (U.EVADE_SPELLS), Counterspell, and the items that
-- remove debuffs (U.DISPEL_ITEMS): data the menu pictures and evade/ and dispel/ press.

local U = require("utils.base")

-- A hero's own spell that flies you to a spot you aim at, untargetable on the way. `key` is in the
-- ability's name; `range` m, `cast` s from the plan to the flight, `dur` s of flight. One with
-- `block` moves you nowhere: it blocks what hits in the `dur` s after `cast`, as a Counterspell
-- parry does, so it is timed to the hit and needs a hit time. The menu's Items and Escapes cards
-- list them, each with its dropdown kept in `use_ui` (Off: never cast); evade.lua casts them.
-- Counterspell, the item whose parry blocks a spell: last in the Items card, the same way
U.COUNTERSPELL = { key = "upgrade_counterspell", name = "Counterspell", image = "panorama/images/items/vitality/counterspell_psd.vtex_c" }

-- The items that remove debuffs, in the order tried: pictured in the menu's Debuff Removal row,
-- pressed by dispel.lua. Dispel Magic first, its cooldown the shorter (45 s to 55 s). Divine
-- Barrier (upgrade_divine_barrier): "Remove all non-stun debuffs from the target and provide them
-- with a Barrier and Move Speed. Can be self-cast." Cast on yourself (`self`: the alternate cast,
-- which worked in a match, 2026-11-15) or on an ally, which halves its cooldown; `buff`: in the
-- name of the modifier it leaves on its target (upgrade_divine_barrier/modifier_divine_barrier came
-- on you with each self-cast)
U.DISPEL_ITEMS = {
  { key = "upgrade_reduce_debuff_duration", name = "Dispel Magic",
    image = "panorama/images/items/vitality/debuff_remover_psd.vtex_c" },
  { key = "upgrade_divine_barrier", name = "Divine Barrier", self = true, buff = "modifier_divine_barrier",
    image = "panorama/images/items/vitality/divine_barrier_psd.vtex_c" },
}

U.EVADE_SPELLS = {
  -- Mina's Sanguine Retreat: "briefly disperse, becoming untargetable and flying to a target
  -- location", Cast Range 9 m, Duration 0.65 s (deadlock.wiki). Its selfbuff came 0.71 s after each
  -- press, 3 of 3 (2026-11-12). That buff is the flight's end: pressed 0.01-0.02 s after the plan,
  -- you left 0.02-0.03 s after the press, and 6 hooks of 6 seen 0.21-0.24 s off missed
  -- (2026-11-12). Your Reaction Time is not added: with it, 4 hooks seen 0.18-0.20 s off were
  -- called too late and took you. `range` is the base 9 m: get_cast_range read ~14 m, and spots
  -- aimed 11.3 and 13.5 m off were flown 9.8 and 9.9 m toward, ending 1.5 and 3.6 m short.
  -- shortcut: the range its spirit scaling and upgrade add (+4 m) isn't used; flights end short of
  -- it
  { key = "ability_vampirebat_batblink", name = "Sanguine Retreat", range = 9, cast = 0.06, dur = 0.65,
    hero = "Mina", hero_image = "panorama/images/heroes/vampirebat_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/vampirebat/vampirebat_sanguine_retreat_psd.vtex_c" },
  -- Apollo's Riposte (hero_fencer): a parry stance. Its riposte_cast_modifier was on you 0.03-0.04
  -- s after each press, 4 of 4 (2026-11-12).
  -- shortcut: `dur` is the 0.3 s Parry Window steamdb lists, not measured; if it blocks for its
  -- whole 0.8 s channel, raise it
  { key = "ability_fencer_riposte", name = "Riposte", block = true, cast = 0.04, dur = 0.3,
    hero = "Apollo", hero_image = "panorama/images/heroes/fencer_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/fencer/fencer_riposte_psd.vtex_c" },
  -- Pocket's Enchanter's Satchel (synth_pulse): "Escape into your suitcase", Escape Duration 1.5 s
  -- (deadlock.wiki). modifier_synth_pulse_escape was on you 0.19-0.21 s after each press, 6 of 6
  -- (2026-11-12).
  -- shortcut: "any action" ends it early and your own keys are left alone, so firing through it
  -- can drop you out before the hit; hold them off here if that shows up in game
  { key = "synth_pulse", name = "Enchanter's Satchel", block = true, cast = 0.2, dur = 1.5,
    hero = "Pocket", hero_image = "panorama/images/heroes/synth_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/synth/synth_pulse_psd.vtex_c" },
  -- Dynamo's Quantum Entanglement (citadel_ability_void_sphere): "Briefly become untargetable while
  -- teleporting to the target location", Cast Range 10 m, Duration 1.4 s (deadlock.wiki).
  -- modifier_void_sphere was on you 0.03-0.06 s after each confirming click, 12 of 12 (2026-11-12).
  -- Its key only brings up its marker: `click` confirms it with left clicks, which take only you;
  -- `cast` leaves room for those clicks.
  -- shortcut: the alternate cast (middle click, IN_ALT_CAST), which brings allies within 13 m
  -- along, isn't used; add it once allies near you are checked for danger too
  -- shortcut: the +6 m Cast Range upgrade isn't used; spots are picked within the base 10 m
  { key = "ability_void_sphere", name = "Quantum Entanglement", range = 10, cast = 0.15, dur = 1.4, click = true,
    hero = "Dynamo", hero_image = "panorama/images/heroes/sumo_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/sumo/sumo_quantum_psd.vtex_c" },
  -- Yamato's Shadow Transformation (citadel_ability_infinity_slash): its `channel` modifier was on
  -- you 0.03-0.09 s after each press, 7 of 7, and its `buff` 1.5 s after that (2026-11-12). Stood
  -- in and timed to the hit, like Riposte. `danger`: an ultimate, kept for spells of danger level
  -- 5 (spells.lua), in an area or cast at you.
  -- shortcut: that the 1.5 s channel is what shrugs a spell off is taken from you, not measured;
  -- if hits land during it, the window is elsewhere
  { key = "infinity_slash", name = "Shadow Transformation", block = true, danger = 5, cast = 0.1, dur = 1.5,
    hero = "Yamato", hero_image = "panorama/images/heroes/yamato_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/yamato/yamato_blinding_steel_psd.vtex_c" },
  -- Vindicta's Flight (citadel_ability_hornet_leap): she rises where she stands, hittable all the
  -- way, so nothing is aimed (`up`), it is pressed at once and never against a spell cast at you.
  -- modifier_hornet_leap was on you 0.21-0.26 s after each press, 27 of 27. `cast` is that 0.25 s
  -- and 0.12 s of climb: against Grapple Arm, 0.10-0.17 s in the air before the hit cleared it
  -- 5 times of 6, and 0-0.10 s was grabbed 8 times of 8 (2026-11-12). A hit sooner than `cast`
  -- isn't answered with it. `danger`: an ultimate, kept for spells of danger level 5 (Extreme).
  -- It has to climb over the areas you stand in by the hit: up `climb` m/s from `takeoff` s after
  -- the press, to `peak` m. It had you 10.5 m up 1.09 s after its press and 13.7 m after 3.24 s,
  -- the most seen (2026-12-03). A big ring's blast (Concussive Combustion) is a dome as tall as the
  -- ring is wide, and its hero can walk under you: Shocking Reanimation's 18 m is over its peak
  -- shortcut: `climb` is read off one press (10.5 m in the 0.84 s after takeoff), taken as steady;
  -- `peak` is the most seen, not known as its top
  { key = "hornet_leap", name = "Flight", block = true, up = true, danger = 5, cast = 0.37, dur = 1,
    peak = 13.7, takeoff = 0.25, climb = 12.5,
    hero = "Vindicta", hero_image = "panorama/images/heroes/hornet_sm_png.vtex_c",
    image = "panorama/images/hud/abilities/hornet/vindicta_flight_psd.vtex_c" },
  -- Ability dashes (`dash`): your hero's own dash or leap the way it is aimed, hittable all the way,
  -- so it is weighed as your dash is: out of each area before it hits, `cast` s (AbilityCastDelay)
  -- after the press and then `range` m in `dur` s. Aimed silently at a spot its whole range off.
  -- Numbers from vdata, as in spells/ for the same ability cast by an enemy. `danger` 4: kept for
  -- Dangerous spells.
  -- shortcut: none timed on you in game, and upgrades that lengthen them aren't used; Debug Mode's
  -- "left ... after its press" and "check after" lines time them. Boot Kick and Mauling Leap stop on
  -- the first enemy in the way, and Boot Kick flips back off him
  { key = "ability_nano_dash", name = "Leaping Slash", dash = true, danger = 4, range = 9, cast = 0.1, dur = 0.15,
    hero = "Calico", hero_image = "panorama/images/heroes/nano_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/nano/nano_dash_psd.vtex_c" },
  -- Calico's Return to Shadows (ability_nano_shadow_pulse): an instant cast (AbilityCastDelay 0)
  -- that turns her to shadows for AbilityChannelTime 3 s, invulnerable and untargetable where she
  -- stands (abilities.vdata's channel state mask), then bursts. Blocks there, timed to the hit.
  -- `danger` 5: kept for Extreme spells.
  -- shortcut: `cast` 0.05 s is a command or so, not measured; a stun ends the channel early and
  -- items that scale its duration lengthen it, neither tracked
  { key = "ability_nano_shadow_pulse", name = "Return to Shadows", block = true, danger = 5, cast = 0.05, dur = 3,
    hero = "Calico", hero_image = "panorama/images/heroes/nano_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/nano/nano_shadow_pulse_psd.vtex_c" },
  { key = "mirage_tornado", name = "Dust Devil", dash = true, danger = 4, range = 20, cast = 0.1, dur = 0.85,
    hero = "Mirage", hero_image = "panorama/images/heroes/mirage_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/mirage/mirage_tornado_psd.vtex_c" },
  { key = "citadel_ability_shiv_dash", name = "Slice and Dice", dash = true, danger = 4, range = 12, cast = 0.25, dur = 0.2,
    hero = "Shiv", hero_image = "panorama/images/heroes/shiv_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/shiv/shiv_flash_psd.vtex_c" },
  { key = "ability_werewolf_kickflip", name = "Boot Kick", dash = true, danger = 4, range = 10.6, cast = 0.25, dur = 0.35,
    hero = "Silver", hero_image = "panorama/images/heroes/werewolf_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/werewolf/werewolf_jumpback_psd.vtex_c" },
  { key = "ability_werewolf_maulingleap", name = "Mauling Leap", dash = true, danger = 4, range = 18.1, cast = 0.35, dur = 0.55,
    hero = "Silver", hero_image = "panorama/images/heroes/werewolf_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/werewolf/werewolf_wolfforward_psd.vtex_c" },
  { key = "ability_punkgoat_goatflip", name = "Rising Ram", dash = true, danger = 4, range = 9, cast = 0.35, dur = 0.3,
    hero = "Billy", hero_image = "panorama/images/heroes/punkgoat_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/punkgoat/goat_risingram_psd.vtex_c" },
  -- Viscous's The Cube (viscous_restorative_goo): you held in a cube unhurt for AbilityDuration 3 s
  -- after AbilityCastDelay 0.1 s (abilities.vdata, build 6860). Blocks where you stand, timed to the
  -- hit like Ethereal Shift, pressed with the alternate cast (`self`: key, then middle click).
  -- `danger`: kept for Extreme spells.
  -- shortcut: `cast` is the cast delay, not measured, and the cube is taken as blocking from its end;
  -- it can also go on an ally, which isn't used
  { key = "viscous_restorative_goo", name = "The Cube", block = true, self = true, danger = 5, cast = 0.1, dur = 3,
    hero = "Viscous", hero_image = "panorama/images/heroes/viscous_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/viscous/viscous_restorative_goo_psd.vtex_c" },
  -- Rem's Tag Along (ability_familiar_attach): he flies onto a friendly unit and rides it,
  -- untargetable, for AbilityDuration 5.5 s; AbilityCastRange 23 m, AbilityCastDelay 0.5 s
  -- (abilities.vdata, build 6860). `ally`: cast as a blink, at a friendly hero or trooper, not a
  -- spot. Its targeting flags are Divine Barrier's, whose key only brought up its targeting: `click`
  -- confirms it.
  -- shortcut: untargetable from the end of its cast delay is taken from its card, not measured, and
  -- the plan holds the whole 5.5 s even if you hop off sooner
  { key = "ability_familiar_attach", name = "Tag Along", ally = true, click = true, range = 23, cast = 0.5, dur = 5.5,
    hero = "Rem", hero_image = "panorama/images/heroes/familiar_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/familiar/familiar_tag_along_psd.vtex_c" },
  -- Warp Stone (upgrade_warp_stone), any hero's: "Teleport straight ahead", 11 m (deadlock.wiki).
  -- modifier_warp_stone_caster was on you 0.03 and 0.07 s after its key, 2 of 2 (2026-11-12).
  -- Last, so your hero's own escape is tried before it. `solid`: you stay targetable, so it is
  -- never cast against a spell cast at you; `dur` 0: it is over as it starts.
  -- `range` is what it carried you, not its card's "11 m Teleport Range": aimed at spots 10.5 m
  -- off, the base stone took you 13.7 m, 5 of 5, each ending 3.2 m past its spot (2026-11-12).
  -- It goes that far whatever spot is aimed at, so its spots are looked for at the full `range`.
  -- shortcut: the Enhanced and Corrupted stones (20 and 13 m on their cards) are aimed as the
  -- base one; one aimed 6.7 m off, at a wall Evade saw and the stone didn't, went 14.7 m
  { key = "upgrade_warp_stone", name = "Warp Stone", item = true, solid = true, range = 13.7, cast = 0.08, dur = 0,
    hero = "Items", image = "panorama/images/items/vitality/warp_stone_psd.vtex_c" },
  -- Ethereal Shift (upgrade_self_bubble), any hero's: untargetable and unhurt where you stand.
  -- modifier_citadel_bubble was on you 0.03-0.05 s after its key, 9 of 9, and ran 4.0 s when left
  -- alone, 2 of 2 (2026-11-12). Timed to the hit, like Riposte. `late`: against an area it is
  -- tried last of all, after Counterspell, as its cooldown is the longer. `danger`: kept for
  -- spells of danger level 4 and 5 (spells.lua).
  -- shortcut: its key again ends it early; Evade presses once and leaves the rest of the 4 s to you
  { key = "upgrade_self_bubble", name = "Ethereal Shift", item = true, block = true, late = true, danger = 4, cast = 0.06, dur = 4,
    hero = "Items", image = "panorama/images/items/spirit/ethereal_shift_psd.vtex_c" },
  -- Unstoppable, any hero's: "immune to Stun, Silence, Sleep, Root, and Disarm" for Duration 5.5 s,
  -- where you stand; the damage still lands. `cc`: kept for spells that do one of those, or grab,
  -- lift, pull or tether you as Death Slam does (spells.lua) and, for its 60 s cooldown, `danger` 4
  -- and up (3 at low health, as evade.lua's level counts them); timed to the hit like Ethereal
  -- Shift and, as `late`, tried after Counterspell against an area.
  -- shortcut: key and `cast` are unmeasured guesses (no cast delay on its card); check that Debug
  -- Mode finds it and time its modifier on you in a sandbox
  { key = "upgrade_unstoppable", name = "Unstoppable", item = true, block = true, late = true, cc = true, danger = 4, cast = 0.05, dur = 5.5,
    hero = "Items", image = "panorama/images/items/vitality/unstoppable_psd.vtex_c" },
  -- Shields (`shield`): a barrier on you where you stand, so the hit still lands, soaked up. Timed to
  -- the hit as one that blocks is, but last of all: against an area after every other escape,
  -- Counterspell and the `late` items (plan.lua's ESCAPES), and last here, so last against a spell
  -- cast at you too. No plan is held over one once pressed. `danger` 4: kept for Dangerous spells.
  -- Numbers from abilities.vdata (build 6860).
  -- shortcut: `cast` is the cast delay and a command or so, not measured
  -- Celeste's Dazzling Trick: no target, on you as pressed; BuffDuration 4 s, CombatBarrier 100
  { key = "ability_unicorn_prismaticguard", name = "Dazzling Trick", block = true, shield = true, danger = 4, cast = 0.05, dur = 4,
    hero = "Celeste", hero_image = "panorama/images/heroes/unicorn_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/unicorn/unicorn_shield_psd.vtex_c" },
  -- Warden's Willpower: on you as pressed; AbilityDuration 5 s, CombatBarrier 125
  { key = "ability_warden_high_alert", name = "Willpower", block = true, shield = true, danger = 4, cast = 0.05, dur = 5,
    hero = "Warden", hero_image = "panorama/images/heroes/warden_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/warden/warden_high_alert_psd.vtex_c" },
  -- Paige's Plot Armor: cast at an ally, on you with the alternate cast (`self`: key, then middle
  -- click); AbilityCastDelay 0.1 s, AbilityDuration 5 s, CombatBarrier 125
  { key = "ability_bookworm_knightbarrier", name = "Plot Armor", block = true, shield = true, self = true, danger = 4, cast = 0.1, dur = 5,
    hero = "Paige", hero_image = "panorama/images/heroes/bookworm_sm_psd.vtex_c",
    image = "panorama/images/hud/abilities/bookworm/bookworm_defendandfight_psd.vtex_c" },
}
