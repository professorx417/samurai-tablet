-- The Cyberpunk VR Port's functions the tablet uses, in one place (2026-12-04; before, the
-- tablet set them as globals that other modules relied on).
--
-- Each is read from Game on first use: the port registers its functions after CET has
-- loaded the mods. check() is run once on the first frame with a player: if any function is
-- missing (no VR port, or a version without it), the tablet stays off and the log says which,
-- once, instead of failing on every use.
--
-- Shared slots are the port's own numbers (its bundled mods use them the same way):
--   155, 49  the left / right grip is held (1/0)
-- (31 was read here as "the VR menu is open"; it is the port's in-vehicle flag: shoulder.lua. Menus
-- come from the game's own flag: tablet.lua inMenu, 2026-12-14.)

local P = {}

P.SLOT_LEFT_GRIP = 155
P.SLOT_RIGHT_GRIP = 49

local NAMES = {
    'GetVRSharedSlot',
    'VRAttachToSlot', 'VRDetachFromSlot',
    'VRHandRawRot', 'VRPalmModelPos',
    'VRReloadFingerApply', 'VRReloadFingerBlend', 'VRReloadFingerClear', 'VRReloadFingerSet',
    'VRWorldToModel',
}

for _, name in ipairs(NAMES) do
    local resolved
    P[name] = function(...)
        resolved = resolved or Game[name]
        if not resolved then error('VR port function unavailable: ' .. name) end
        return resolved(...)
    end
end

-- The names of the functions this port does not have ({} = all there).
function P.missing()
    local out = {}
    for _, name in ipairs(NAMES) do
        local ok, found = pcall(function() return Game[name] end)
        if not ok or found == nil then out[#out + 1] = name end
    end
    return out
end

-- A shared slot's value, 0 when the port has none (or no port at all: never an error).
function P.slot(index)
    local ok, value = pcall(P.GetVRSharedSlot, index)
    return ok and tonumber(value) or 0
end

-- LEFT-HANDED PLAY (2026-12-14). With the port's left-handed mode (xr_left_handed) the weapon
-- is in the left hand, so the tablet goes in the right. The port's own answer, VRLeftHanded();
-- false when it can't be read (a port without it: right-handed as before). Not in NAMES on
-- purpose, so a port without it doesn't switch the tablet off. Done the way Immersive Healing
-- 0.2.0 does it (its modules\vrport.lua and poses.lua, tested in the headset 2026-12-14).
function P.leftHanded()
    local ok, v = pcall(function() return Game.VRLeftHanded() end)
    return ok and v == true
end

-- ON THE WHEEL (2026-12-17). Whether a hand (0 left, 1 right: the port's hand numbers) holds a
-- car's steering wheel or a bike's bars, by the port's own answer, GetVRWheelControlState()
-- (port 0.3.0 rust\crates\cvr-rig\src\vrik\wheel_grab.rs cvr_anim_wheel_control_state; its Driving
-- mod reads it the same way, mods\cet\CyberpunkVRPort_Driving\init.lua:84): bit 4 the wheel is
-- there (the driver's seat), bit 1 the RIGHT hand holds it, bit 2 the LEFT. VRHandHolds does not
-- cover this: its vehicle part is only the lease the Driving mod takes while a hand works a door
-- or the hood (vehicle_hands::busy). False when the port can't say. Not in NAMES on purpose.
function P.onWheel(hand)
    local ok, state = pcall(function() return Game.GetVRWheelControlState() end)
    if not ok or type(state) ~= 'number' then return false end
    local bit = hand == 1 and 1 or 2
    return math.floor(state / bit) % 2 == 1
end

-- The hand that holds the tablet:
--   index  the port's hand number (VRPalmModelPos, VRHandRawRot, VRReloadFinger*): 0 left, 1 right
--   side   'Left' / 'Right': the attachment slot (LeftHand / RightHand) and the finger bones' prefix
--   grip   the shared slot of that hand's grip (1/0)
--   touch  the touch module's hand number (1 left, 2 right): that hand takes no part in touch
local OFF = {
    [false] = { index = 0, side = 'Left', grip = P.SLOT_LEFT_GRIP, touch = 1, lefty = false },
    [true] = { index = 1, side = 'Right', grip = P.SLOT_RIGHT_GRIP, touch = 2, lefty = true },
}
-- HANDING IT OVER (2026-12-15): the tablet starts in the port's off hand, and grabbing it with
-- the other hand's grip moves it there (tablet.lua handOver). `holding` is the hand it was
-- handed to (true = right), nil = the port's off hand. offHand() is the hand holding the
-- tablet now, which every part that depends on it reads: the place (carrier.lua), the finger
-- pose (grip.lua), touch, the reply panel and the tablet button's grip.
local holding = nil
function P.offHand()
    local right = holding
    if right == nil then right = P.leftHanded() end
    return OFF[right]
end
-- The other hand (the one not holding the tablet).
function P.freeHand()
    return OFF[not P.offHand().lefty]
end
-- The hand that takes it out at the shoulder: the port's off hand, whichever hand had the tablet last.
function P.takingHand()
    return OFF[P.leftHanded()]
end
-- right: true = the right hand, false = the left, nil = back to the port's off hand.
function P.hold(right)
    holding = right
end

return P
