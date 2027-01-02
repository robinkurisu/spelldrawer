-- The release notes, newest first, shown in the Changelog panel (General card's Changelog switch).
-- Add a version's lines on top when you bump VERSION in spelldrawer.lua. The release workflow
-- (.github/workflows/release.yml) copies a version's lines into its GitHub release by this layout:
-- keep each version as { "x.y.z", { "line", ... } }, one line per change.

local CHANGELOG = {
  { "1.7.3", {
    "Fixed a stale ping staying planned on after the ping display stopped updating: reads now expire after 5 s.",
  } },
  { "1.7.2", {
    "New Item Mode in the Spells tab's Items card: Undodgeable or Activation Time, with its own Activation Time slider, separate from Escape Mode.",
    "Items and Counterspell now follow Item Mode; escape, item and Counterspell tooltips show when they are used.",
    "Fixed mid-dash Counterspell cancelling a marginal dash that was still on time: its recheck no longer restarts Reaction Time at the dash tap.",
    "Activation Time is the default for Escape Mode and Item Mode: Undodgeable waits until no walk or dash gets out in time, which leaves no room when the walk or dash is late, while Activation Time spends the escape first once a hit is close, even when a walk or dash would make it.",
    "Baba's Brew and Paradox's Pulse Grenade now start enabled in the Dodge list. This applies to new users, or whom resets the dodge list. Your saved setting is kept.",
    "Auto Reaction Time is gone: your measured ping is now always added to Reaction Time and Hit Buffer, so walks, dashes, parries, escape spells and items all plan on it in every match.",
    "Ping is planned on at a recent high reading (the 90th percentile of the last ~5s from the game's ping display), so spike frames are covered instead of averaged away.",
  } },
  { "1.7.1", {
    "Fixed Vindicta's Flight being used while rooted: roots stop flight, so it was spent for nothing and the hit still landed.",
    "Fixed Auto Parry and Counterspell treating an earlier parry as still covering a later melee or spell after it expired.",
  } },
  { "1.7.0", {
    "Fixed a crash that aborted every dodge plan while a targeted spell was cast at you.",
  } },
  { "1.6.9", {
    "Invulnerable escapes (Enchanter's Satchel, Ethereal Shift, The Cube, Return to Shadows, Riposte and Shadow Transformation) now hold back fire and cancel inputs until the dodged hit passes, so holding fire doesn't pop you out early into the spell.",
    "Escape spells, Warp Stone and Divine Barrier ally dispels now use live scaled ranges from upgrades, spirit scaling and Expansion items instead of fixed base numbers.",
  } },
  { "1.6.8", {
    "New Hud card in the Evade tab (above Tuning) with Threat Arrows, Threat Filter and Status Pill.",
    "Threat Arrows: directional arrows around screen center point toward incoming spells and heavy melees outside your view, with the spell icon, countdown ring and distance. Threat Filter sets the minimum danger level (Everything, Moderate, Dangerous or Extreme).",
    "Status Pill: a compact bottom-center pill shows active holds (Aggressive Dodge, Danger Only), live readiness and cooldowns for Counterspell, Auto Parry and your enabled escape and dispel tools, plus brief feedback when Evade acts or why it could not dodge.",
    "Internal cleanup and module decoupling to reduce per-frame work and guard nil reads.",
  } },
  { "1.6.7", {
    "Efficiency updates and cleanup: less work per frame, and the auto-update is back to its simpler in-place write.",
  } },
  { "1.6.6", {
    "More frame time saved, all over: the per-frame modifier check on enemy heroes no longer re-reads and re-matches every modifier name each frame, and dodging, drawing and your own casts do less work per frame.",
    "The dodge's searches build no garbage per cell, and menu settings are read without a fresh closure each time.",
    "Escape spells are no longer wasted on hits that would land before the cast finishes.",
    "Areas that move or turn onto you are dodged again when Block Entering is off for their shape.",
    "New escape: Calico's Return to Shadows makes you untargetable for 3 s against extreme spells.",
    "Low-health dodging now kicks in at 50% health or less, up from 40%, matching Dispel Magic.",
    "Lingering areas already past their hit no longer drop the walk, dash or escape plan while you are still inside them.",
    "Escape landings are sampled across several distances and tighter angles, and wide areas search farther for a way out.",
    "Kept walks are rechecked when areas shift or a hit moves earlier; cover traces and repeated menu reads cost less.",
    "Spell Simulator runs log a seed and every setting that can change a run, and write a machine-readable record line for each spell.",
    "The simulator's fake spells are sized through ability values and can include growing shockwaves and lingering areas.",
    "Auto-update now verifies the download, writes it to a temp file, keeps a backup of the old build and rolls back if the swap fails.",
  } },
  { "1.6.5", {
    "Dodging costs less frame time.",
    "Aggressive Dodge now dodges toward the enemy hero at your crosshair, as close as it can get.",
    "Aggressive Dodge's dashes and escape spells head for that hero too, including against spells cast at you.",
    "Ping Compensation is renamed Auto Reaction Time.",
    "New Dodge card in the Spells tab: Walking and Dashing pick which spells you walk or dash out of, or turn either off.",
    "Block Presses and Release Spells: Only Dangerous is renamed Dangerous.",
    "Binding Word now counts as dangerous (not applied unless your Dangerous spells are reset).",
  } },
  { "1.6.4", {
    "Counterspell and escapes kept for dangerous spells are no longer spent on a weaker spell that hits first.",
    "Evade no longer clicks Fire while its own escape spell winds up.",
    "New escapes: Leaping Slash, Dust Devil, Slice and Dice, Boot Kick, Mauling Leap and Rising Ram dash you out of dangerous spells.",
    "New escape: Rem's Tag Along jumps onto a nearby ally out of dangerous spells.",
    "New escape: Viscous's The Cube shields you from extreme spells.",
    "New shields: Dazzling Trick, Willpower and Plot Armor go up against dangerous spells when nothing else gets you out.",
    "Sticky Bomb, Static Charge, Still Life, Entangling Bola, Mauling Leap, Stone Form and Dust Devil now count as dangerous (not applied unless your Dangerous spells are reset).",
  } },
  { "1.6.3", {
    "With Circles off in Block Entering, dodges no longer end inside a big blast ring or Burrow's ring.",
    "Fixed the auto-update saying it installed a new version when the file couldn't be written.",
    "Your own and your allies' casts no longer cost frame time.",
  } },
  { "1.6.2", {
    "New Ping Compensation switch in Tuning (off by default): turn it on and Reaction Time and Hit Buffer adjust to your ping automatically, so dodges stay on time on laggy servers.",
    "Counterspell is now only used on dangerous spells by default, instead of on everything. Your saved setting is kept.",
    "Sanguine Retreat and Quantum Entanglement work again against Concussive Combustion and Shocking Reanimation when you can't get out of the ring: they're cast just before the blast so it goes off while you're mid-flight and can't be hit.",
    "Hook, Silence Wave and other spells with a range upgrade now use their longer range once upgraded, for both drawing and dodging.",
    "Fixed spells cast at you, shots and lobbed throws sometimes disappearing before they land.",
    "Dispelling an ally skips dead allies and stops clicking once the cast goes through.",
    "Dispelling an ally and escapes confirmed with a click now work while firing.",
    "Dispel reacts faster to dangerous debuffs like silences, roots and disarms.",
    "Escape spells are no longer held back while you charge a spell: Release Spells lets the charge go and casts the escape the moment it's free.",
  } },
  { "1.6.1", {
    "Vindicta's Flight traces for a ceiling and checks it can climb high enough before the spell hits, or it isn't used.",
  } },
  { "1.6.0", {
    "Vindicta's Flight answers Infernus' Concussive Combustion with Circles unticked in Block Entering too. Before, it was never used on it.",
    "Flight is no longer used on Victor's Shocking Reanimation: it doesn't climb high enough in time, so it was spent for nothing.",
    "Warp Stone answers Concussive Combustion and Shocking Reanimation with Circles unticked in Block Entering too.",
    "Inside those two rings, Warp Stone now waits and goes just before the blast (timed by Hit Buffer). Before, it went right away, and Infernus could walk after you and catch you in the ring again. If it's too late to get clear, Warp Stone isn't used, so it isn't wasted.",
    "Warp Stone, Sanguine Retreat and Quantum Entanglement no longer land you inside Concussive Combustion or Shocking Reanimation.",
  } },
  { "1.5.9", {
    "The Enable Dodging switch is gone: dodging is on whenever Enable is. Turn spells on or off one by one in the Spells tab, and Auto Parry with its own Heroes and Guardians ticks.",
    "The Latency card (Auto Reaction Time and Set from Latency) is gone: measuring your latency could crash the game when you fired. Set Reaction Time by hand.",
    "Reaction Time goes up to 0.50 s.",
    "Dispel Magic waits for 3 stacks of Shiv's Serrated Knives before counting them, instead of counting the first knife.",
  } },
  { "1.5.8", {
    "New Latency card under Tuning: Auto Reaction Time (off by default) keeps Reaction Time at 0.10 s plus your latency as it changes, and Set from Latency sets it once.",
    "Your latency is measured from your own shots, each timed to the server's reply, the middle of your last 10. The Set from Latency button shows the reading; fire a few shots to get one.",
  } },
  { "1.5.6", {
    "Spells tab: an Editing dropdown switches between the Dodge, Items, Escapes, Dangerous and Extreme lists.",
    "Dodge: ticked spells are walked or dashed out of.",
    "Items and Escapes lists: Counterspell, items and your hero's escape spell are used only on spells ticked there.",
    "Dangerous and Extreme: choose which spells count as each.",
    "Items and Escapes cards: each item, Counterspell and escape spell has one dropdown: Off turns it off, or keep it for Everything, Dangerous or Extreme spells.",
    "Tuning's Escape Spells (Undodgeable or Activation Time) is now Escape Mode, at the top of the Escapes card.",
    "Each Spells list has its own reset button at the bottom (Reset Dodge Spells, Reset Extreme Spells and so on), and the Items and Escapes cards have Reset Items and Reset Escapes: each sets its settings back to the defaults.",
    "Yamato's Power Slash is timed to her full charge (1.41 s), so Counterspell is up as she lets go. Before, it was tapped as she let go, too late to block.",
  } },
  { "1.5.5", {
    "A cleansed Static Charge or Binding Word no longer spends Counterspell, a recast mark after a dispel keeps its own timer, and any mark on you is parried even if its caster hides.",
    "Shiv's Slice and Dice echo moves along its lane as it flies, instead of staying timed from its start.",
    "A mid-dash Counterspell no longer parries if the danger clears before the dash ends.",
    "Dying or turning Enable off clears old spell groups and melee wind-ups.",
  } },
  { "1.5.4", {
    "Yamato's Crimson Slash is drawn and dodged: a 13 m fan in front of her as she swings, timed to the slash 0.3 s later.",
    "Lady Geist's Blood Bomb goes off 0.8 s after it lands, not 0.65 s, after the patch that made it arm slower.",
  } },
  { "1.5.3", {
    "Pocket's Enchanter's Satchel is drawn and dodged: a 12 m ring on him as he hides, timed to his burst as he climbs out 1.67 s later.",
    "A dash is no longer tapped while your hero is still busy with a spell you just cast: it waits until the dash can go, not 0.15 s more for each tap that didn't.",
    "Silver's Boot Kick is timed to the kick, 2.5 m in front of her, not to her reaching you: its hit reads about 0.08 s sooner.",
    "The parry's delay is measured from your own parries, not taken as 0.05 s: a second tap waits for it, so it no longer goes out just before the first one comes up.",
    "While you cast or channel, a walk is planned at the speed the cast holds you to, not your full speed: one that can't make it gives way to a dash or parry sooner.",
  } },
  { "1.5.2", {
    "Victor's Pain Battery is drawn and parried: a narrow cone along his aim from his cast, timed to the bolts 0.4 s later.",
    "Victor's Shocking Reanimation is drawn and dodged: an 18 m ring on him as he dies, timed to its stun 3 s later.",
    "Ivy's Air Drop is drawn and dodged: a 20 m area where the ally she drops will land, timed to the landing.",
    "Paige's Rallying Charge: its wind-up lane is drawn until the knights appear, and timed to them leaving 1 s after her cast, not 0.7 s.",
    "A very long lane no longer goes undrawn up close.",
    "Dodge Arc now defaults to 360 deg: spells from behind you are dodged too.",
  } },
  { "1.5.1", {
    "A spell still winding up is dodged when it fires, not early.",
    "Release Spells (Only Dangerous): your wind-up time is counted from a dangerous spell's first frame.",
    "Visible Only: a Sticky Bomb on a teammate in view is drawn.",
    "A ground warning no longer vanishes when another spell reuses its slot.",
    "Dispel Magic waits while Evade parries or aims an escape spell.",
  } },
  { "1.5.0", {
    "The skeletons from Graves' Gravestone are drawn and dodged: a 6.5 m ring on each skeleton from the moment it starts to blow up, following it, timed to its blast 0.26 s later.",
    "Visible Only and Dodge Arc judge a spell that rides on a unit, a Gravestone skeleton or a Sticky Bomb on someone else, by where that unit is, not by where its caster stands.",
  } },
  { "1.4.8", {
    "Escape spells are no longer pressed for a hit that has already landed. A spell that just hit you no longer makes the next one read as too late to parry.",
    "A spell Evade had no answer to no longer starts the Dodge Interval: the next one is dodged at once.",
    "Unit Collision: a unit far above or below a shot no longer stops it, and a shot that only hits its caster's enemies flies through his own heroes.",
    "Block Entering no longer lets go of your movement keys while you already stand in an area. With Walls unticked, a wall you walk into yourself is left alone.",
    "Your spell keys are held back 0.15 s before a timed escape spell like Riposte, not 0.4 s.",
    "With a parry up, a dash that comes too late no longer replaces a walk that makes it.",
    "A spell that is gone no longer follows another spell's effect for a moment.",
    "Divine Barrier is cast on an ally who already wears a barrier.",
    "Auto Parry no longer parries a light melee. It tapped parry about 0.6 s after one, long after the swing was over.",
  } },
  { "1.4.7", {
    "When you stand in several spells and can't get out of them all in time, Evade now gets you out of what it can and takes the hit from the rest. Before, it did nothing. It leaves the most dangerous first, and a lesser one when the worst can't be left. Of two at the same danger level it leaves the one that stuns, or whichever it can.",
    "Release Spells now lets go of a spell that is still winding up: Evade presses its key again, then dashes once the wind-up is over. Before, the dash was pressed into the wind-up and never went.",
    "Release Spells only lets go of a spell when there is still time to get out after. If you would be hit anyway, the spell is left to finish. A Counterspell parry is still used: it ends the spell the moment it is pressed.",
  } },
  { "1.4.6", {
    "Disarming Hex is seen as it is cast and blocked with Counterspell, like Slowing Hex and Spirit Sap.",
    "Solomon's Rook Battery, Bishop Dash and Develop Queen are drawn and dodged. Rook Battery is a lane along the floor, laid again when it bounces off a wall. Bishop Dash is a lane along each dash of his bishop. It hits within 0.3 s, so Counterspell blocks it when there is time. Develop Queen is the area her landing hits, then each square that knocks you up 1.2 s later.",
    "Abrams' Seismic Impact is marked the moment he starts to crash, 0.8 s before it hits, instead of as he lands. Evade keeps an extra 2m clear of the ring.",
  } },
  { "1.4.5", {
    "New Input Control card (Evade tab), with Block Movement moved into it as Block Entering. Block Presses ignores spell keys you press during a dodge. Release Spells lets Evade end your cast to dodge. Both can be set to None, Only Dangerous or Everything. With Release Spells on None, Evade never ends your cast: it can still walk you out, but won't parry, dash or use an escape spell until the cast is done.",
    "Block Presses also holds back spells another Umbrella script casts for you. Those go out once the dodge is over.",
    "Release Spells for Melee: whether Auto Parry may end your cast to parry a melee. On by default.",
    "Channels are never broken for a dodge: Combo, Shadow Transformation, Bullet Dance, Arctic Beam, Heavy Barrage, Storm Cloud and Hyper Beam.",
  } },
  { "1.4.4", {
    "Unstoppable no longer stops Evade for its 5.5 s. It only holds stuns and the like off, and the damage still lands, so once it is pressed Evade goes on walking, dashing and parrying as ever.",
    "With a shape unticked in Block Movement, an area you walked into yourself is left alone even when a second area of that shape starts on the same spot. Evade walked you out of it a moment later.",
  } },
  { "1.4.3", {
    "Infernus' Napalm is drawn: its wave along his aim, narrow at him and 11 m wide at its 20 m end, from the moment he throws it. It hits within ~0.3 s, too soon to get out of, so Counterspell blocks it.",
    "Sinclair's Vexing Bolt and Rabbit Hex are drawn and dodged. Vexing Bolt is a lane off the bolt that turns with it when he redirects it, with its 3.25 m blast where it ends. Rabbit Hex is its 6 m ring where it lands, timed to the hex 0.9 s later.",
    "Bebop's Sticky Bomb is drawn and dodged. Stuck on you, Counterspell blocks its blast 3.5 s later, unless it was cleansed first. Stuck on anyone else, an ally, a trooper or one of his own, its 8 m ring follows them, timed to the blast, and Evade keeps you out of it.",
  } },
  { "1.4.2", {
    "Rem's Pillow Toss is drawn as the lob it is, from the moment he throws it, with its 5 m burst where it comes down. Evade gets clear of the whole burst rather than stepping out of a thin lane, which the burst still caught.",
    "Holliday's Powder Keg is drawn and dodged: a 6 m ring on the keg, and its lane flat on the floor ahead of it, as wide as its blast, to just past where it stops. Seven's Lightning Ball, which also hurts all round it, is drawn the same way. She can shoot it any moment, so Evade keeps you out of that ring rather than waiting for a hit time.",
  } },
  { "1.4.1", {
    "Silence Wave, Slowing Hex, Spirit Sap and Decay are seen from their cast sound, the moment they are cast, so Counterspell blocks them up close. Silence Wave was seen only after it hit you within ~30 m, and Slowing Hex and Spirit Sap were not seen at all.",
    "A Knockdown mark cleansed off you (Dispel Magic) no longer spends Counterspell on a stun that won't come.",
    "Ivy's Stone Form is drawn and dodged: a 5.75 m ring on her from the moment she turns to stone, timed to her slam 1.28 s later. Evade gets clear of as far as she can still steer it, so a slam close by is dashed out of, or Counterspelled.",
  } },
  { "1.4.0", {
    "Stunned, knocked down or dragged, Evade presses nothing until it ends. Rooted, it uses Counterspell or a spell that blocks where you stand instead of walking or dashing.",
    "Walks out of a spell count the slows on you, so a slow area like Captivating Read is dashed out of sooner.",
    "Violet's Still Life is parried in time: its stun lands 2.6 s after the buildup on you, with no flight time added.",
    "Graves' Grasping Hands is drawn and dodged at any length: a wall her items grew past 26 m was not.",
    "Lash's Ground Strike follows his aim through the dive, not where he aimed as it began.",
    "Auto Parry taps once, and once more after 0.2 s if it didn't come up: spare taps fired a second, wasted parry. No dash is tapped while a parry holds you.",
    "Auto Parry follows a heavy melee like a charge: no parry early in his wind-up, only once he lunges (just before it when he is within 4 m), within 2 m of the line he aims along. A melee turned away, or swung at someone beside you, is left.",
    "No parry is tapped while your parry is on cooldown: Evade dashes or walks out instead of counting on a Counterspell parry it can't make.",
  } },
  { "1.3.9", {
    "Dodges pick a safer place to end. Of the ways out of a spell that are about as short, Evade weighs four things: Retreat (back toward your base), Team (near an ally hero or your walker), Cover (out of enemy heroes' sight) and Momentum (the way you were already running).",
    "Retreat counts more at low health and when enemy heroes outnumber your side nearby.",
    "Evade Weights: a slider for each (0 to 1) sets how much it counts. 0 turns one off.",
    "Dodges keep 75% of a turret's range from it, down from 100%, and always 6 m from enemy heroes.",
  } },
  { "1.3.8", {
    "The script updates itself: a new version is downloaded as it loads, and a notification asks you to reload the scripts.",
    "Auto Parry is timed by the slider again, not a fixed 0.25 s. Hit Lead is renamed Hit Buffer: it times Counterspell, Auto Parry and escape spells.",
  } },
  { "1.3.7", {
    "Doorman's Hotel Guest: if you are still in the hotel as its 6.5 s run out, an escape item or spell is used just before the hit. Not used if you get out. The initial cast is too fast to answer.",
    "Mo & Krill's Combo is removed: it holds you the moment he clicks, and an escape item or spell can't be used once held.",
    "Dispel Magic: lesser debuffs are cleansed sooner (fewer needed) at 50% health or less, up from 35%.",
  } },
  { "1.3.6", {
    "Calico's Return to Shadows: only the burst when she comes back is drawn and dodged. The burst on cast hits before anything can react, and dodging it spent Warp Stone too late.",
    "Calico's Gloom Bombs is seen from her throw, before the bomb shows, and its lane is as wide as the blast, so close throws are dodged.",
    "A walk already getting you out is no longer swapped for a dash partway through, so stamina isn't spent on it.",
    "Dynamo's Kinetic Pulse wave reaches its real 16 m from him, not 16 m past where it was first seen, so Counterspell isn't spent on waves that stop short of you.",
  } },
  { "1.3.5", {
    "'Use On' moved to Tuning as Escape Spells, with its Activation Time slider, below Path Refresh. Reset Tuning resets both; your saved choice starts again at Undodgeable.",
    "Escape Spells decides if an escape is used; Hit Lead decides how early it is pressed.",
  } },
  { "1.3.4", {
    "Auto Parry always parries 0.25 s before the hit; Parry Lead is renamed Hit Lead and times only Counterspell and escape spells.",
    "Hit Lead defaults to 0.4 s (was 0.25 s), so Counterspell is up in time.",
  } },
  { "1.3.3", {
    "Escape Spells: Use On, at the bottom of the card. Undodgeable casts them only when no walk or dash gets out; Activation Time casts them first once a hit is within the time you set.",
  } },
  { "1.3.2", {
    "Doorman's Luggage Cart and Haze's Sleep Dagger are seen earlier, from the cast animation.",
  } },
  { "1.3.1", {
    "Block Movement: Walls (Grasping Hands) is its own item, off by default.",
    "Dodges prefer a spot out of enemy heroes' sight, unless Aggressive Dodge is held.",
    "Fixed dashing or walking into walls.",
  } },
  { "1.3.0", {
    "Dispel Magic and Divine Barrier: used by themselves against the debuffs on you; click a picture in Debuff Removal, below Auto Parry, to turn it off.",
    "Used at once against a silence, root, disarm or a mark about to stun you; lesser debuffs only when several are on you (fewer at low health).",
    "A debuff that stacks counts only at max stacks.",
    "Divine Barrier is also cast on allies within 40 m, in sight and inside your Dodge Arc: you come first, then the ally with the most dangerous debuffs.",
  } },
  { "1.2.9", {
    "Auto Parry: an enemy guardian's melee swing and slam are parried, timed from its wind-up.",
    "Parry Heavy Melee is now Auto Parry, below Block Movement: tick Heroes, Guardians or both (both by default).",
  } },
  { "1.2.8", {
    "Unstoppable: used against crowd control (stuns, sleeps, roots, silences, disarms, grabs, lifts, pulls and tethers) of danger 4 and up (3 at low health).",
    "Crowd control tags updated across the spell list.",
    "Haze's Sleep Dagger is danger 4 (was 3).",
    "13 spells with no danger level are now danger 3, among them Bookwyrm, Lightning Ball and Go For The Throat.",
  } },
  { "1.2.7", {
    "A spell that has already hit no longer stops the parry against the next one.",
    "Calico's Leaping Slash ends with her dash, so dodging near her is no longer held off after it.",
    "Mo & Krill's Burrow is no longer parried the moment he goes under.",
    "Billy's Bashdown wave keeps its own danger level.",
    "A second Knockdown right after the first is parried too.",
    "Shots fired down from the air (Pocket's Barrage) are timed over their whole flight.",
    "Lobs followed in flight are timed to their landing, not up to 0.05 s late.",
    "Baba: Granny Long Legs' ground pound is drawn and dodged.",
    "Changelog: the Changelog switch (General) opens it in a panel beside the menu; the Changelog tab is gone.",
  } },
  { "1.2.6", {
    "Parry Heavy Melee keeps to the Dodge Arc: no parry against a melee from behind you.",
    "Max Distance defaults to 60 m (was 120 m); a saved setting keeps its value.",
    "Block Movement counts how fast you run, so you no longer slide into an area.",
    "Baba: Threadsap and Baba's Brew are drawn and dodged.",
    "Parry Lead defaults to 0.25 s (was 0.45 s).",
  } },
  { "1.2.5", {
    "Enemy spells drawn as big as Greater or Mystic Expansion makes them.",
    "Celeste's Light Eater is back: its cone is drawn through the 0.3 s cast.",
  } },
  { "1.2.4", {
    "Parry Heavy Melee: an enemy's heavy melee is parried Parry Lead before his lunge lands.",
    "Changelog tab; the Version label leaves General.",
  } },
  { "1.2.3", {
    "Debug Mode logs about a third fewer lines.",
    "The bundler and harness no longer error when Umbrella loads them.",
  } },
  { "1.2.2", {
    "Parry Lead defaults to 0.45 s, so the parry is up in time.",
    "Drifter's Rend drawn 100 deg wide, and has a danger level.",
  } },
  { "1.2.1", {
    "Max Distance measures a spell where it passes nearest you, not from its caster.",
    "An escape item that stops responding asks you to reload scripts, instead of reloading mid-match.",
  } },
  { "1.2.0", {
    "Counterspell counts as on cooldown for 23 s after a block when its cooldown can't be read.",
    "Lash's Death Slam parried 0.7 s after its lock-on.",
    "An escape item that stops responding reloads the scripts, once a minute at most.",
  } },
  { "1.1.1", {
    "Equal ways out of a spell lean toward your own walker.",
    "Block Movement off for a shape: walking into it yourself no longer triggers a dodge.",
    "Seven's Lightning Ball follows his aim when thrown upward.",
  } },
  { "1.1.0", {
    "Danger levels 1-5 on spells; level 3 counts as dangerous at 35% health or less.",
    "Dodge Only Dangerous keybind.",
    "Escape Spells: Yamato's Shadow Transformation, Vindicta's Flight.",
    "Escape items: Warp Stone, Ethereal Shift, and a Counterspell switch.",
    "Itani Lo Sahn's mark: danger 4, and 5 at 35% health or less.",
  } },
  { "1.0.3", {
    "Escape Spells: Apollo's Riposte, Pocket's Enchanter's Satchel, Dynamo's Quantum Entanglement.",
  } },
  { "1.0.2", {
    "Mina's Rake.",
    "Escape Spells card: Mina's Sanguine Retreat; items moved into Spells.",
  } },
  { "1.0.1", {
    "Block Movement defaults to Lines only.",
  } },
  { "1.0.0", {
    "First versioned release.",
  } },
}

return CHANGELOG
