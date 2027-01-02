-- Spell Drawer | draws known spell particles and spell entities in the world
--
-- Entry point: loads the modules and wires the game callbacks.
--   spells/                 spell registry, a file per motion (add new spells here; spells/all.lua)
--   utils/                  config, shared state, safe-access helpers (utils/all.lua)
--   menu/                   menu controls and the Changelog panel (menu/controls.lua)
--   detect/                 detection, particle tracking, landing prediction (detect/handlers.lua)
--   draw/                   world-space drawing (draw/handlers.lua)
--   evade/                  the dodge: its plan and its keys (evade/handlers.lua)
--   dispel/                 Dispel Magic: the debuffs it removes, and when it is pressed (dispel/handlers.lua)
--   hud/                    Incoming Threat & Status HUD: off-screen arrows and status pill (hud/handlers.lua)
--   simulator/              the Spell Simulator: fake spells for the dodge, scored in the log (simulator/handlers.lua)

-- bump for each release; build_source.py names the build after it, and auto update compares it
local VERSION = "1.7.3"
local MODULES = {
  "spells.line", "spells.arc", "spells.target", "spells.aura", "spells.cone", "spells.wall", "spells.all",
  "utils.base", "utils.config", "utils.items", "utils.access", "utils.world", "utils.abilities", "utils.all",
  "menu.controls", "menu.changelog", "menu.panel",
  "detect.predict", "detect.caster", "detect.groups", "detect.debuglog",
  "detect.track", "detect.scan", "detect.events", "detect.particles", "detect.handlers",
  "draw.shapes", "draw.common", "draw.line", "draw.arc", "draw.aura", "draw.cone",
  "draw.wall", "draw.target", "draw.dodge", "draw.handlers",
  "evade.common", "evade.zones", "evade.hero", "evade.keys", "evade.casting",
  "evade.hazards", "evade.search", "evade.parry", "evade.escape", "evade.debuglog",
  "evade.plan", "evade.steer", "evade.handlers",
  "dispel.debuffs", "dispel.handlers",
  "hud.common", "hud.threats", "hud.status", "hud.handlers",
  "simulator.score", "simulator.record", "simulator.spells",
  "simulator.answer", "simulator.handlers",
}

-- require caches modules; without this a script reload would keep the old code and menu handles
for _, name in ipairs(MODULES) do package.loaded[name] = nil end

local U = require("utils.all")
local SPELLS = require("spells.all")
local menu = require("menu.controls")
local panel = require("menu.panel")
local detect = require("detect.handlers")
local draw = require("draw.handlers")
local evade = require("evade.handlers")
local dispel = require("dispel.handlers")
local hud = require("hud.handlers")
local sim = require("simulator.handlers")

menu.build(SPELLS)

local S, ui = U.state, menu.ui
local valid, try, log, report = U.valid, U.try, U.log, U.report

-- Profile (menu): the time each part takes, summed and logged every PROFILE_EVERY of real time.
-- Works with Debug Mode off, whose own logging costs frames
local clock = U.clock
local PROFILE_EVERY = 5
local profiling, prof, prof_t0, prof_frames = false, {}, nil, 0

local function prof_add(name, dt)
  local p = prof[name]
  if not p then p = { name = name, n = 0, sum = 0, max = 0 } prof[name] = p end
  p.n, p.sum, p.max = p.n + 1, p.sum + dt, math.max(p.max, dt)
end

-- a step run under pcall: timed under `name` while Profile is on, its failure logged under it
local function step(name, fn, ...)
  if not profiling then return report(name, pcall(fn, ...)) end
  local t0 = clock()
  local ok, err = pcall(fn, ...)
  prof_add(name, clock() - t0)
  report(name, ok, err)
end

-- once a frame: reads the switch (the callbacks don't, each call) and logs when the time is up
local function prof_frame()
  local on = clock ~= nil and ui.sp_profile ~= nil and ui.sp_profile:Get() == true
  if on ~= profiling then profiling, prof, prof_t0, prof_frames = on, {}, on and clock() or nil, 0 end
  S.prof_add = on and prof_add or nil -- for the steps a module times itself (the scan's)
  if not on then return end
  prof_frames = prof_frames + 1
  local el = clock() - prof_t0
  if el < PROFILE_EVERY then return end
  local rows, out = {}, {}
  for _, p in pairs(prof) do rows[#rows + 1] = p end
  table.sort(rows, function(a, b) return a.sum > b.sum end)
  for i, p in ipairs(rows) do
    out[i] = ("%s %.2f ms/frame (max %.2f ms, %d calls)"):format(p.name, p.sum * 1000 / prof_frames, p.max * 1000, p.n)
  end
  log("profile, %d frames in %.1f s (%.0f fps): %s", prof_frames, el, prof_frames / el, table.concat(out, "; "))
  prof, prof_t0, prof_frames = {}, clock(), 0
end

local update_tick -- auto update's check every UPDATE_EVERY, set at the end of this file (shipped build only)

callback.on_frame:set(function()
  prof_frame()
  if update_tick then update_tick() end
  U.tick(global_vars.curtime())
  S.debug = ui.sp_debug:Get() == true
  local lp = entity_list.local_pawn()
  S.me = (valid(lp) and try(lp, "is_alive") == true) and lp or nil
  if ui.sp_enable:Get() and S.me and HERO_LIB then
    step("scan", detect.scan)
    step("modifiers", detect.track_modifiers)
    step("projectiles", detect.track_projectiles, global_vars.absoluteframetime())
    step("zones", draw.update, S.me) -- builds S.zones and queues drawing for on_draw
    step("sim", sim.update) -- after projectiles (which moves S.rt on) and zones, before dodge
    step("dodge", evade.update)
    step("hud", hud.update)
  else
    S.groups, S.events = {}, {}
    S.dodge, S.melee = nil, nil
    draw.clear()
    hud.clear()
    sim.stop()
  end
end)

callback.on_draw:set(function()
  report("draw", pcall(panel.draw_changelog)) -- before the returns: the menu is open outside a match too
  if not ui.sp_enable:Get() or not HERO_LIB or not valid(S.me) then return end
  local t0 = profiling and clock()
  draw.render()
  report("sim", pcall(sim.draw))
  report("hud", pcall(hud.draw))
  if t0 then prof_add("draw", clock() - t0) end
end)

callback.on_createmove:set(function(cmd)
  if not ui.sp_enable:Get() or not S.me or not HERO_LIB then return end
  step("steer", evade.steer, cmd)
  step("dispel", dispel.steer, cmd)
end)

-- same guard for every callback: the detect code calls HERO_LIB with S.me, and off or dead means off
local function guarded(name, fn)
  return function(...)
    if not ui.sp_enable:Get() or not S.me or not HERO_LIB then return end
    step(name, fn, ...)
  end
end

callback.on_particle_create:set(guarded("particle create", detect.track_particle))
callback.on_particle_update:set(guarded("particle update", detect.update_particle))
callback.on_particle_update_transform:set(guarded("particle update", detect.update_particle))
callback.on_particle_destroy:set(guarded("particle destroy", detect.destroy_particle))
callback.on_add_modifier:set(guarded("modifier add", detect.track_modifier_add))
callback.on_bullet_create:set(guarded("bullet", detect.track_bullet))

if callback.on_start_sound then -- a guardian's melee wind-up, for Auto Parry; Debug Mode logs its sounds
  callback.on_start_sound:set(guarded("sound", detect.track_sound))
end

if callback.on_animation_start then -- a wind-up's clip (`charge_anim`); Debug Mode logs enemy heroes' clips
  callback.on_animation_start:set(guarded("animation", detect.track_animation))
end

log("v%s loaded with %d registered spell(s)", VERSION, #SPELLS)

-- Auto update, the shipped release only (build_source.py flips SHIPPED; the sources never
-- overwrite themselves). version.txt is "<version> <bytes of evade.lua>", both written to release/
-- by build_source.py and read from this repo's main branch: pushing them ships them. A newer
-- evade.lua replaces this file and a notification asks for a reload: reloading by itself stalls
-- the game (see notify_stale in the evade module).
-- Checked as the script loads, then every UPDATE_EVERY of real time while frames run
local SHIPPED = false
local UPDATE_URL = "https://raw.githubusercontent.com/robinkurisu/spelldrawer/main/release/"
local UPDATE_EVERY = 15 * 60
if SHIPPED and http and io then
  local dir = package.path:match("([^;]*deadlock_scripts[/\\])%?%.lua")
  if not dir then
    log("update: no deadlock_scripts in package.path, not checked: %s", package.path)
  else
    local function newer(a, b)
      local x, y = a:gmatch("%d+"), b:gmatch("%d+")
      while true do
        local p, q = x(), y()
        if not p and not q then return false end
        p, q = tonumber(p or 0), tonumber(q or 0)
        if p ~= q then return p > q end
      end
    end

    local have = VERSION -- the version in the file on disk: a later check doesn't download it again
    local function check() http.request(UPDATE_URL .. "version.txt"):send(function(_, body, ok)
      local ver, size = (body or ""):match("^([%d.]+) (%d+)")
      if not ok or not ver or not newer(ver, have) then return end
      http.request(UPDATE_URL .. "evade.lua"):timeout(60):send(function(_, code, got)
        -- the release is a source bundle now (Umbrella's loader runs Lua 5.5 and no longer takes bytecode):
        -- "--" filters error pages and wrong files; the size check does the rest
        if not got or #code ~= tonumber(size) or code:sub(1, 2) ~= "--" then
          return log("update: v%s downloaded wrong (%d bytes, %s expected); kept v%s", ver, #(code or ""), size, VERSION)
        end
        local f, err = io.open(dir .. "evade.lua", "wb")
        if not f then return log("update: can't write %sevade.lua: %s", dir, tostring(err)) end
        local wrote, werr = f:write(code)
        local closed, cerr = f:close()
        if not (wrote and closed) then
          return log("update: v%s not written to %sevade.lua: %s", ver, dir, tostring(werr or cerr))
        end
        have = ver
        log("update: v%s written over v%s; reload the scripts", ver, VERSION)
        if Notification then
          pcall(Notification, { primary_text = "Evade updated to v" .. ver .. ".",
            secondary_text = "Reload scripts to use it.", duration = 10,
            primary_image = "panorama/images/hud/icon_warning_png.vtex_c" })
        end
      end)
    end) end

    check()
    local checked = clock and clock()
    update_tick = checked and function()
      if clock() - checked < UPDATE_EVERY then return end
      checked = clock()
      check()
    end or nil
  end
end
