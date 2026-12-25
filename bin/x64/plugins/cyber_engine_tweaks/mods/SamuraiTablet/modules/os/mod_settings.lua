-- The Mod Settings page, the CET half (2026-12-23): how the tablet is taken out and held. The page is
-- r6\scripts\SamuraiTablet\ModSettings.reds, a ScriptableService whose fields Mod Settings fills in; read twice
-- a second through the service container (the way Immersive VR Healing does it). Without Mod Settings the
-- class keeps its own defaults; until it is found, those below, the same.
-- (What the player sets on the tablet itself, its text size and so on, is settings.lua's.)
local M = {}
local SERVICE = 'SamuraiTablet.SamuraiTabletSettings'

-- grip: 0 loose, 1 flat, 2 curled (tablet\grips.lua). toggle: a short squeeze lets go, not the open hand.
-- answer: taking it out answers a ringing call (tablet.lua takeOutByHand). car: it waits in V's vehicles
-- (tablet.lua THE CAR KEEPS IT). buzz: the vibrations of taking and placing it (modules\haptics.lua).
local values = { grip = 0, toggle = false, shoulder = true, dpad = true, answer = true, car = true, buzz = true }
local GETTERS = { grip = 'Grip', toggle = 'IsToggle', shoulder = 'IsShoulder', dpad = 'IsDpad', answer = 'IsAnswer', car = 'IsCar', buzz = 'IsBuzz' }
local found, said = nil, nil

local function log(text) print('[SamuraiOS] mod settings: ' .. text) end

function M.get(key) return values[key] end

function M.tick()
    local ok, service = pcall(function()
        return Game.GetScriptableServiceContainer():GetService(CName.new(SERVICE))
    end)
    if not ok then service = nil end
    if (service ~= nil) ~= found then
        found = service ~= nil
        if not found then log('the settings class was not found: using the defaults') end
    end
    if not service then return end
    local bad = {}
    for key, getter in pairs(GETTERS) do
        local read, value = pcall(function() return service[getter](service) end)
        if read and type(value) == type(values[key]) then values[key] = value else bad[#bad + 1] = key end
    end
    local now = string.format('grip %s, %s, shoulder %s, d-pad %s, answers calls %s, waits in vehicles %s, vibration %s%s', tostring(values.grip),
        values.toggle and 'squeeze to let go' or 'hold to keep it', values.shoulder and 'on' or 'off',
        values.dpad and 'on' or 'off', values.answer and 'on' or 'off', values.car and 'on' or 'off',
        values.buzz and 'on' or 'off', #bad > 0 and ' (COULD NOT READ: ' .. table.concat(bad, ', ') .. ')' or '')
    if now ~= said then said = now; log(now) end
end

return M
