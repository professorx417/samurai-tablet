-- THE POCKET (2026-12-23): the tablet's place at the shoulder on the weapon side, like the strap of a
-- backpack. The off hand takes it out there (os\shoulder.lua); either hand puts it back (tablet.lua).
--
-- WHERE. Measured from the neck, the way the VR port's own shoulder heal does it (port 0.3.0
-- vr_healing.rs HeadFrame): the eyes turn about a point PIVOT_UP below and PIVOT_FWD behind them;
-- from there, metres forward, to the right and up, along the way the head faces. The hand's
-- point is the port's "palm", which really sits at the WRIST (knowledge vr-port.md). So the numbers of
-- SPOT are not where the shoulder is but where the wrist is when the hand lies on it.
--
-- THE FIRST TEST (2026-12-23): a guess of 8 cm forward, 13 across, 7 below the neck caught 16 of 34 tries; the wrist
-- really came in BEHIND the neck: forward -14 to 1 cm, across 14 to 19, up -1 to 9. SPOT is their middle: the
-- farthest try is 8.3 cm from it, every other squeeze of that hand 48 cm or more, the healing mod's chest point 31.
-- THE SECOND (the same day, 16:36-17:21, the same player): all 19 reaches there took it out, one of them in a car, 1 to
-- 15 cm from SPOT. Put back four times with the off hand, 5 to 6 cm from it, and once with the weapon hand at its own
-- shoulder, 11 cm. Every put-back and every squeeze near the neck is logged with its place.
local VRPort=require('modules/tablet/vrport')
local V=require('modules/tablet/space')
local K={}
local PIVOT_FWD,PIVOT_UP=.024,.166
-- Right-handed: the right shoulder. In the port's left-handed mode the left one, its mirror image (across < 0).
K.SPOT={-.07,.16,.05}   -- forward, across (towards the weapon side), up
K.MIN_ACROSS=.06        -- never the middle of the body, nor the other shoulder
K.PUT_BACK=.22          -- letting go this near puts it back, with either hand

-- The head in the body's own space: the neck point, forward (level) and the pitch in degrees; nil
-- while the port isn't placing the head and hands (W 0: scenes, getting in and out of vehicles).
local function headFrame()
    local ok,eye,turn=pcall(function()return Game.VRViewWorldPos(),Game.VRViewWorldRot()end)
    if not ok or not turn then return nil end
    local at=V.point(eye)
    if not at then return nil end
    local ahead=V.add(at,V.rotate(turn,{0,1,0}))
    local eyeM=V.point(VRPort.VRWorldToModel(Vector4.new(at[1],at[2],at[3],1)))
    local aheadM=V.point(VRPort.VRWorldToModel(Vector4.new(ahead[1],ahead[2],ahead[3],1)))
    if not eyeM or not aheadM then return nil end
    local look=V.sub(aheadM,eyeM)
    local f=V.norm({look[1],look[2],0})
    if not f then return nil end
    local sin=math.max(-1,math.min(1,look[3]))
    local cos=math.sqrt(1-sin*sin)
    local neck=V.sub(eyeM,V.mul(f,PIVOT_FWD*cos-PIVOT_UP*sin))
    neck[3]=neck[3]-(PIVOT_FWD*sin+PIVOT_UP*cos)
    return neck,f,math.deg(math.asin(sin))
end
-- A hand from the neck: {forward, across (towards the weapon side), up}, its place in body space, and
-- the head's pitch; nil when it isn't known.
function K.place(hand)
    local neck,f,pitch=headFrame()
    if not neck then return nil end
    local palm=V.point(VRPort.VRPalmModelPos(hand.index))
    if not palm then return nil end
    local d=V.sub(palm,neck)
    local side=VRPort.leftHanded() and -1 or 1
    return {V.dot(d,f),(d[1]*f[2]-d[2]*f[1])*side,d[3]},palm,pitch
end
-- Within reach of the pocket? And how far from its spot.
function K.near(place,reach)
    local off=V.length(V.sub(place,K.SPOT))
    return place[2]>=K.MIN_ACROSS and off<=reach,off
end
-- IN A VEHICLE (2026-12-24): a put-back that missed would leave it pinned behind the seat, and that would then be
-- where the car keeps it. So behind the head, or a little further from the spot than PUT_BACK, counts as put back.
-- (To pin it behind the seat on purpose you look there, and then it is in front of the head.)
K.MISSED=.30
function K.missed(place)return place[1]<0 or (K.near(place,K.MISSED))end
function K.describe(place,pitch)
    local _,off=K.near(place,0)
    return string.format('forward %.0f, across %.0f, up %.0f cm from the neck, head pitch %.0f; %.0f cm from the spot',
        place[1]*100,place[2]*100,place[3]*100,pitch,off*100)
end
return K
