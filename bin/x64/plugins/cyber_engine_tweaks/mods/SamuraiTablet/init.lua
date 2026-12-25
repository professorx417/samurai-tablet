-- Samurai Tablet: the CET side of the mod. One CET mod since 2026-12-03 (was six:
-- SamuraiTablet, SamuraiOS, SamuraiBrowserTV, SamuraiShows, SamuraiTabletHotkeys,
-- SamuraiTabletPositioner).
--
--   modules\tablet\   the tablet itself (Samurai's): spawning it in the left hand, holding it,
--                     the finger grip pose, the browser fit, the TV sound that follows
--                     it                                               (tablet.lua runs it)
--   modules\os\       SamuraiOS's companion: log bridge, reply panel, ring vibration, finger
--                     touch, the shoulder and d-pad, settings         (companion.lua runs it)
--
-- Nothing for the player in CET itself (2026-12-23, the user): how the tablet is taken out and held is set in
-- the game's Mod Settings, the rest on the tablet. The Tablet Positioner window and the
-- hotkeys went then.
--
-- Files this mod writes beside itself while the game runs (not shipped): settings.json (the
-- player's SamuraiOS settings), car_spots.json (where the tablet waits in each vehicle), panel_tune.txt
-- (testing only; read, not written), tablet-live.log and tablet-live.prev.log (below), CET's db.sqlite3 and log.

-- The version, in the log's first line, so a tester's log says which build it came from.
-- tools\release.ps1 refuses a zip whose -Version differs from it (2026-12-14).
local VERSION = '1.2.0'

-- THE CRASH-PROOF LOG (2026-12-05). Everything this mod prints (its own lines and SamuraiOS's,
-- through the log bridge) also goes to tablet-live.log beside this file, flushed to disk line by
-- line. CET's scripting.log is written out only now and then, so a game crash lost its last
-- 9-15 seconds (twice, the ON DEMAND crashes); this file keeps them. The previous game's file is
-- kept as tablet-live.prev.log. Set first, so every module's print() goes through it.
do
    local old = io.open('tablet-live.log', 'r')
    if old then
        local text = old:read('*a') or ''
        old:close()
        local prev = io.open('tablet-live.prev.log', 'w')
        if prev then prev:write(text); prev:close() end
    end
    local live = io.open('tablet-live.log', 'w')
    local rawPrint = print
    print = function(...)
        rawPrint(...)
        if not live then return end
        local parts = {}
        for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        live:write(os.date('%H:%M:%S'), ' ', table.concat(parts, ' '), '\n')
        live:flush()
    end
    print('[Samurai Tablet] ' .. VERSION .. ' - live log started')
end

local Tablet = require('modules/tablet/tablet')
local OS = require('modules/os/companion')

registerForEvent('onInit', function()
    Tablet.init()
    OS.init()
end)

-- FRAME COST (debug only, settings.json "debug"): the Lua time of both halves, averaged and
-- logged every 10 s, to measure performance work before and after.
local cost = { tablet = 0, os = 0, frames = 0, t = 0 }

registerForEvent('onUpdate', function(delta)
    if not SamuraiTabletDebug then
        Tablet.update(delta)
        OS.update(delta)
        return
    end
    local t0 = os.clock()
    Tablet.update(delta)
    local t1 = os.clock()
    OS.update(delta)
    local t2 = os.clock()
    cost.tablet = cost.tablet + (t1 - t0)
    cost.os = cost.os + (t2 - t1)
    cost.frames = cost.frames + 1
    cost.t = cost.t + (tonumber(delta) or 0)
    if cost.t >= 10 then
        print(string.format('[Samurai Tablet] frame cost: tablet %.3f ms, os %.3f ms (avg of %d frames)',
            cost.tablet * 1000 / cost.frames, cost.os * 1000 / cost.frames, cost.frames))
        cost.tablet, cost.os, cost.frames, cost.t = 0, 0, 0, 0
    end
end)

-- (No onShutdown: CET is unloading the mod then, because the game quits or for "reload all mods", and
-- advises against game calls there: a native crash cannot be caught. The Lua state goes with the mod.
-- Reloading the mods with the tablet out leaves that tablet in the world until the next load.)
