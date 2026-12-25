-- The vibrations of taking, placing and handing over the tablet, in one place (2026-12-24). They have a switch
-- on the Mod Settings page (buzz); the tablet's own VIBRATION switch is for calls and texts (the user,
-- 2026-12-24), whose longer buzz is modules\os\ring.lua's.
local options = require('modules/os/mod_settings')
local M = { TICK = 1, GRAB = 20 }   -- the VR port's light touch and its grab click (VRHapticEvent)

-- hand: vrport.lua's.
function M.play(kind, hand)
    if options.get('buzz') == false then return end
    if type(VRHapticEvent) == 'function' then pcall(VRHapticEvent, kind, hand.touch) end
end
-- The weak "no": nothing to set it down on. side: 0 left, 1 right.
function M.no(side)
    if options.get('buzz') == false then return end
    pcall(function() Game.SetVRHapticPulse(side, 0.18, 20) end)
end

return M
