-- WEB (2026-12-22): carries NET's web page between SamuraiOS (Web.reds, SamuraiOS.Net.SamuraiOSWeb) and
-- SamuraiTabletWeb.dll (source\web-plugin), which the scripts can't call themselves: it is optional.
-- Without the DLL this does nothing, and NET shows no WEB tab.

-- Where the browser is, for now: on this PC only, not in a release (source\web-plugin\README.md).
local BROWSER = [[%USERPROFILE%\Documents\cyberpunk-modding-tools\cef\run\SamuraiBrowser.exe]]

local Scripts = require('modules/scripts')
local SYSTEM = 'SamuraiOS.Net.SamuraiOSWeb'
local there = nil          -- the DLL is loaded (asked once)
local session = 0          -- the browser start running, as Poll numbers them; 0 = none
local waited = 0
local last = nil           -- the news last passed on

local function close()
    if session ~= 0 then
        session = 0
        Game.SamuraiWebClose()
    end
end

local function report(system)
    local info = tostring(Game.SamuraiWebInfo() or '')
    if info == last then return end
    last = info
    local shown, running, back, loading, typing, address = info:match('^(%d+) (%d) (%d) (%d) (%d+) (.*)$')
    if not shown then return end
    system:Report(tonumber(shown), running == '1', back == '1', loading == '1', tonumber(typing), address)
end

local M = {}

function M.tick(dt)
    if there == false then return end
    if not Game.GetPlayer() then close(); return end   -- the main menu, a load
    if there == nil then
        -- CET throws for a function the game doesn't have, so ask inside a pcall.
        there = pcall(function() return assert(Game['SamuraiWebOpen']) end)
        print('[SamuraiOS] web: ' .. (there and 'SamuraiTabletWeb.dll is here' or 'no SamuraiTabletWeb.dll, no WEB tab'))
        if not there then return end
    end
    waited = waited + dt
    local due = waited >= 0.1
    if not due and session == 0 then return end
    local system = Scripts.get(SYSTEM)
    if not system then close(); return end

    if due then
        waited = 0
        local wanted = system:Poll() or 0
        if wanted ~= session then
            close()
            last = nil
            if wanted ~= 0 then
                session = wanted
                local why = tostring(Game.SamuraiWebOpen(BROWSER, system:StartAddress(), system:Height()))
                if why ~= '' then system:Failed(why) end
            end
        end
    end
    if session == 0 then return end
    -- The finger's taps and drags, every frame.
    for _ = 1, 8 do
        local line = tostring(system:Take() or '')
        if line == '' then break end
        Game.SamuraiWebSend(line)
    end
    if due then report(system) end
end

return M
