-- SamuraiOS's Lua companion: what SamuraiOS (redscript, r6\scripts\SamuraiTablet\SamuraiOS)
-- needs from CET. Was its own CET mod (mods\SamuraiOS) until 2026-12-03; now a module of the
-- one SamuraiTablet CET mod, run every frame by init.lua.
--
-- THE LOG BRIDGE. SamuraiOS's redscript keeps new log lines in
-- SamuraiOS.Log.SamuraiOSLogSystem (Log.reds); every frame this takes them and print()s them,
-- which lands them in CET's log: bin\x64\plugins\cyber_engine_tweaks\scripting.log
-- (Redscript's own log calls reach no readable file in the released game.)
--
-- AND, each in its own module:
--   panel.lua          the floating panel below the tablet, with the reply choices
--   ring.lua           the phone-like ring vibration while a call rings for you
--   touch.lua          finger touch on SamuraiOS's buttons (VR port 0.2.6 and later)
--   shoulder.lua       taking the tablet out at the shoulder (2026-12-23)
--   tablet_button.lua  the left grip chords: d-pad down shows / hides the tablet; up, left
--                      and right pin it, go HOME, open the MAP
--   settings.lua       the player's settings (the Settings app), kept in settings.json
--   mod_settings.lua   how the tablet is taken out and held (the game's Mod Settings page)
--   web.lua            NET's web pages, to and from SamuraiTabletWeb.dll (if it is there)
--   gps.lua            the GPS line to a crime, through SamuraiTabletGps.dll (if it is there)

local panel = require('modules/os/panel')
local ring = require('modules/os/ring')
local touch = require('modules/os/touch')
local tabletButton = require('modules/os/tablet_button')
local shoulder = require('modules/os/shoulder')
local settings = require('modules/os/settings')
local modSettings = require('modules/os/mod_settings')
local web = require('modules/os/web')
local gps = require('modules/os/gps')

local Scripts = require('modules/scripts')

local function take()
    local system = Scripts.get('SamuraiOS.Log.SamuraiOSLogSystem')
    if not system then return end
    local lines = system:Take()
    if not lines then return end
    for _, line in ipairs(lines) do
        print('[SamuraiOS] ' .. tostring(line))
    end
end

-- The open app's every-frame work (the MAP's heading): SamuraiOSShellRegistry.FrameTick.
local function frame()
    local registry = Scripts.get('SamuraiOS.Core.SamuraiOSShellRegistry')
    if registry then registry:FrameTick() end
end

-- Missed calls for the notification shade (2026-12-18): SamuraiOS.Call.SamuraiOSCallWatch:Tick
-- watches the call state, whether the tablet is out or not (a call leaves no record in the game).
local function callWatch()
    if not Game.GetPlayer() then return end
    local watch = Scripts.get('SamuraiOS.Call.SamuraiOSCallWatch')
    if watch then watch:Tick() end
end

-- Each part runs on its own: one failing does not stop the others, and only the first few times
-- of each failure are logged, so a persistent problem cannot flood the log. Every frame unless it
-- has an interval ("every", seconds; it then gets the time since its last run).
-- logs: the log bridge runs right after it (2026-12-05; it ran once a frame, first), so a line
-- SamuraiOS logged there reaches the crash-proof log (init.lua) before the next part runs, and a
-- crash later in the frame does not take it along.
local bridge = { name = 'log bridge', run = take }
local parts = {
    bridge,
    { name = 'frame', run = frame, logs = true },
    { name = 'panel', run = panel.tick },
    { name = 'ring', run = ring.tick },
    { name = 'touch', run = touch.tick, logs = true },
    { name = 'web', run = web.tick, logs = true },
    { name = 'tablet button', run = tabletButton.tick },
    { name = 'shoulder grab', run = shoulder.tick, logs = true },
    -- Twice a second (2026-12-04; was every frame): new settings reach a fresh game or load
    -- and the file is written within half a second.
    { name = 'settings', run = settings.tick, every = 0.5 },
    { name = 'mod settings', run = modSettings.tick, every = 0.5 },
    { name = 'call watch', run = callWatch, every = 0.25 },
    { name = 'gps', run = gps.tick, every = 0.25, logs = true },
}
local failures = {}   -- how often, by part and message

local function run(part, dt)
    local ok, err = pcall(part.run, dt)
    if ok then return end
    local what = part.name .. ' error: ' .. tostring(err)
    failures[what] = (failures[what] or 0) + 1
    failures[part] = (failures[part] or 0) + (failures[what] == 1 and 1 or 0)   -- how many different ones
    if failures[what] <= 3 and failures[part] <= 20 then print('[SamuraiOS] ' .. what) end
end

local M = {}

function M.init()
    print('[SamuraiOS] log bridge ready')
end

function M.update(delta)
    local dt = tonumber(delta) or 0
    for _, part in ipairs(parts) do
        local due = true
        local passed = dt
        if part.every then
            part.waited = (part.waited or 0) + dt
            due = part.waited >= part.every
            passed = part.waited
            if due then part.waited = 0 end
        end
        if due then
            run(part, passed)
            if part.logs then run(bridge) end
        end
    end
end


return M
