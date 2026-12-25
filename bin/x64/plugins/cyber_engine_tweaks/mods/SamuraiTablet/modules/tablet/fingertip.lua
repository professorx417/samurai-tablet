-- THE FINGERTIPS ON THE GLASS, IN A VEHICLE (2026-12-24).
--
-- WHY. Touch asks the port where each fingertip is on the screen (VRWorldTouchPointer). The port puts
-- the finger in the world with V's place from a frame earlier than the screen's, so in a moving vehicle
-- the finger is a frame of driving behind: from about 13 km/h at 50 fps it was too far from the glass
-- for the port to see it at all (space.lua modelToWorld; measured on a drive).
--
-- SO in a vehicle this works it out: the finger's bone from the port, placed by where V is now, against
-- the tablet's own flat glass. The same answer in the same form: per hand ink X, Y, metres in front of
-- the glass, 1 when it is over the screen; 0 when it isn't.
local V = require('modules/tablet/space')
local glass = require('modules/tablet/glass')
local F = {}

-- The end of the index finger, by the port's hand numbers (0 left, 1 right): its last bone, and the tip
-- along it in metres (the port's vr_menu.rs INDEX3 and TIP).
local BONE = { [0] = 65, 69 }
local TIP = { [0] = .024, -.024 }
-- How far in front of the glass it is seen, as the port has it. Behind it there is no limit here:
-- touch.lua's THROUGH decides (the port stops at 3.5 cm, and a tap on the drive went 4.8 cm in; a
-- finger that vanishes there counts as a tap, and as another when it comes back out).
local FRONT = .075

-- A fingertip in V's own space, or nil while that hand isn't tracked.
local function tip(hand)
    local tracked
    if hand == 0 then tracked = Game.GetLeftVRHandValid() else tracked = Game.GetRightVRHandValid() end
    if tracked ~= true then return nil end
    local bone = V.point(Game.VRBoneModelPos(BONE[hand]))
    return bone and V.add(bone, V.rotate(Game.VRBoneModelRot(BONE[hand]), { TIP[hand], 0, 0 }))
end

-- ink: the screen's width in ink units. Four entries as the port's: [1] the left hand, [3] the right.
-- nil when the glass or V's place isn't known.
function F.onGlass(player, object, ink)
    local mid, x, y, z = glass.of(object)
    local toWorld = V.modelToWorld(player)
    if not mid or not toWorld then return nil end
    local out = {}
    for hand = 0, 1 do
        local sample = Vector4.new(-1, -1, 0, 0)
        local at = tip(hand)
        if at then
            local off = V.sub(toWorld(at), mid)
            -- x runs to the reader's left, y down the picture, z out of the screen (glass.lua).
            local across, down, front = glass.W / 2 - V.dot(off, x), glass.H / 2 + V.dot(off, y), V.dot(off, z)
            if across >= 0 and across <= glass.W and down >= 0 and down <= glass.H and front <= FRONT then
                local unit = ink / glass.W
                sample = Vector4.new(across * unit, down * unit, front, 1)
            end
        end
        out[#out + 1] = sample
        out[#out + 1] = Vector4.new(0, 0, 0, 0)   -- the port's second value (where it met the screen): not used
    end
    return out
end

return F
