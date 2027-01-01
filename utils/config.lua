-- U.CFG: units and sizes, timings, the trace mask, and every menu setting's default (DEFAULTS).

local U = require("utils.base")

U.CFG = {
  UNITS_PER_M = 39.37,
  HEAD = 70,
  HERO_R = 20, -- units: a hero's half-width, and any unit's
  LOW_HEALTH = 0.5, -- health share at or below which danger/dispel thresholds tighten
  BOX_HALF_HEIGHT = 40, -- units: a projectile lane's box reaches at most this far above/below its path
  GUARD_SHAPES = { "Lines", "Circles", "Cones", "Walls" },
  -- the size of a spell whose entry names none, m: one number for the drawing and the dodge
  RADIUS = 7,        -- the ring a spell lands in
  AURA_RADIUS = 1.5, -- the ring on a hero
  CONE_RANGE = 5,    -- a cone's reach
  CONE_ANGLE = 60,   -- a cone's whole angle, degrees
  LANE_WIDTH = 0.75, -- a lane's half-width
  BODY_Z = 36, -- a hero tracked as a projectile is followed this far above his feet
  HERO_KEEP = 6, -- m from enemy heroes a dodge prefers to end, out of melee range (0: off). Hero Distance's slider until 2026-11-17
  SCAN_EVERY = 0.25,
  CLEAR_DELAY = 0.5,
  TAIL_GRACE = 0.15, -- seconds a delayed effect's drawn tail keeps going past the moment it fires:
                     -- the scan only sees a modifier every 0.25 s, so a tail cut exactly at the
                     -- effect's duration can end up to that long early
  MERGE_DIST = 250, -- units; a warning this close to a projectile's predicted landing is that projectile's
  MAX_CP = 24,
  VEL_SAMPLE = 0.05, -- seconds between projectile position samples used to measure its velocity
  ARC_DT = 0.02, -- seconds between points of a predicted arc, so a path's length is its flight time
  GRAVITY_FALLBACK = 800,
  WALK_FRAMES = 24, -- frames the walk over every entity on the map is spread over (1: all at once)
  WALK_QUIET = 50,  -- looks in a row with nothing on it before a class is passed over by the walk
  WALK_PROBE = 20,  -- every this many rounds the walk looks at the passed-over classes too
  UNITS_KEEP = 0.25, --seconds the list of units on the map is kept; one that spawns is seen that late
  AB_KEEP = 1, --seconds a hero's ability, once looked up, is kept before it is searched for again
  TRACE = { with = 0x1C1003, exclude = 0, as = 0, object_set = 7, group = 4 },
  DEFAULTS = {
    sp_enable = true,
    sp_boxes = false,
    sp_points = false,
    sp_labels = false,
    sp_land = false,
    sp_arc = false,
    sp_debug = false,
    sp_size = 4,
    sp_dist = 60,        -- a 20 m area still fits; the scan's +20 m sees a 89 m/s projectile ~0.7 s out
    sp_list = 0,         -- Spells card, Editing: the list its hero icons are (0 Dodge, 1 Items, 2 Escapes, 3 Dangerous, 4 Extreme)
    sp_melee = { "Heroes", "Guardians" }, -- Auto Parry: whose melee is parried (a hero's heavy melee by his clips, a guardian's by its sound)
    -- Input Control: what a dodge does with your own spells (evade.lua's own_spells), each
    -- 0 None, 1 Dangerous (spells of danger 4 and over), 2 Everything
    sp_block = 1,   -- Block Presses: a spell key pressed during a dodge is swallowed
    sp_melee_cast = true, -- Release Spells for Melee: a heavy melee's parry goes through your cast
    sp_release = 1, -- Release Spells: a held spell key is let go, and a parry, dash or escape spell goes through your cast
    sp_guard = { "Lines", "Cones" }, -- Block Entering: area shapes your keys may not walk you into
    sp_fog = false,      -- Visible Only: no spell from a caster never in sight during it
    sp_fov = 360,       -- Dodge Arc: degrees around where you look a caster must be in (360: all)
    sp_collide = false,  -- Unit Collision: a shot's lane ends at the first unit it would stop on
    sp_turrets = { "Guardians", "Walkers", "Patron" }, -- Avoid Turrets: enemy turrets dodges keep out of
    -- Evade Weights, 0 to 1: how much each counts when a dodge picks between ways out (evade.lua's
    -- spot_score; 0: off). Retreat and Cover as the user set them (2026-11-17, after test runs);
    -- tune them from Debug Mode's "retreat / team / cover" figures on each dodge
    sp_retreat = 0.3,    -- Retreat: ending back toward your base. Counts more at low health and outnumbered
    sp_team = 0.3,       -- Team: ending near an ally hero or your walker. Kept low: an ally may be as badly placed as you
    sp_cover = 0.5,      -- Cover: ending out of enemy heroes' sight
    sp_momentum = 0.3,   -- Momentum: ending the way you were running
    sp_walk = 1,         -- Dodge card, Walking: 0 Off, 1 Everything, 2 Dangerous, 3 Extreme (the spells walked out of)
    sp_dash = 1,         -- Dodge card, Dashing: the same, for the spells dashed out of
    sp_escape_mode = 1,  -- Escapes card, Escape Mode: 0 Undodgeable (no walk or dash out), 1 Activation Time
    sp_escape_time = 0.5, -- Activation Time: a hit this many seconds off or sooner gets the escape spell first (0.1-1; a dash takes 0.2-0.3 s)
    sp_item_mode = 1,    -- Items card, Item Mode: 0 Undodgeable (no walk or dash out), 1 Activation Time
    sp_item_time = 0.5,  -- Item Activation Time: a hit this many seconds off or sooner gets the escape item first (0.1-1; a dash takes 0.2-0.3 s)
    sp_dodge_debug = false,
    sp_react = 0.15,     -- Tuning: seconds from deciding to the move taking hold
    sp_react_auto = false, -- Latency: Reaction Time and Hit Buffer follow your ping (Auto Reaction Time)
    sp_margin = 1.0,     -- Tuning: meters kept from an area's edge
    -- In a match the parry was up 0.14-0.24 s after its tap (18 parries, 2026-11-13): at 0.25 s 4
    -- of 9 blocked and 4 lost by 0.02-0.06 s. Its 0.8 s window leaves 0.35 s for a hit that comes
    -- late
    sp_parry_lead = 0.4,  -- Tuning: seconds before the hit the parry (Counterspell or Auto Parry) is tapped
    sp_dodge_gap = 0.25, -- Tuning: seconds after a dodge ends before Evade starts another
    sp_replan = 0.15,    -- Tuning: seconds between Evade's searches for the way out while you dodge
    -- Spell Simulator (Debug tab, simulator/handlers.lua): the fake spells fired at you. Its switch has no
    -- default: off each time the script loads
    sp_sim_rate = 1.5,   -- Interval: seconds between waves
    sp_sim_burst = 3,    -- Spells per Wave
    sp_sim_warn = 0.8,   -- Warning Time: seconds a circle or cone with no time of its own shows before it goes off
    sp_sim_board = true, -- Scoreboard: the run's totals and breakdowns, on screen
    -- Incoming Threat & Status HUD (Evade tab, HUD card; hud/handlers.lua)
    sp_hud_threats = true,   -- Threat Arrows: off-screen directional threat indicators
    sp_hud_status = true,    -- Status Pill: compact status bar with holds, readiness and action feedback
  },
}
