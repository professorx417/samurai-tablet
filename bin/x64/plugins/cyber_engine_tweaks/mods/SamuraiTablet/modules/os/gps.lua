-- THE GPS LINE TO A CRIME (2026-12-24): hands a followed crime's map pin to SamuraiTabletGps.dll
-- (source\gps-plugin), which the scripts can't call themselves: it is optional. What for is in
-- SamuraiOS\Crimes.reds (THE LINE). Without the DLL this does nothing, and there is no line.

local Scripts = require('modules/scripts')
local SYSTEM = 'SamuraiOS.Crimes.SamuraiOSCrimeWatch'
local there = nil          -- the DLL is loaded (asked once)

local M = {}

-- Four times a second (companion.lua).
function M.tick()
    if there == false then return end
    local player = Game.GetPlayer()
    if not player or not player:IsAttached() then return end
    if there == nil then
        -- CET throws for a function the game doesn't have, so ask inside a pcall.
        there = pcall(function() return assert(Game['SamuraiTrackPin']) end)
        print('[SamuraiOS] gps: ' .. (there and 'SamuraiTabletGps.dll is here' or 'no SamuraiTabletGps.dll, no line to a crime'))
        if not there then return end
    end
    local watch = Scripts.get(SYSTEM)
    if not watch then return end
    local pin = tostring(watch:Gps() or '')
    if pin ~= '' then watch:GpsDone(tostring(Game.SamuraiTrackPin(pin))) end
end

return M
