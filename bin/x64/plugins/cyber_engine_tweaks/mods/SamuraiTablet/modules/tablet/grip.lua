local VRPort=require('modules/tablet/vrport')
local M={}
-- The finger pose goes on the hand holding the tablet (2026-12-14, left-handed play). For the
-- right hand: the same quaternions under the right hand's bone names. The two skeletons' finger
-- bones "differ only in the prefix" (port 0.3.0 CyberpunkVRPort_Reload reload.lua forHand; the
-- same in Immersive Healing poses.lua boneFor, tested 2026-12-14).
local function bone(off,name)
    if off.side=='Right' and string.sub(name,1,4)=='Left' then return 'Right'..string.sub(name,5) end
    return name
end
function M.new()
    local g={active=false}
    -- pose: the finger pose of the grip in use (grips.lua); set every frame, so a change shows at once.
    function g:tick(pose)
        local off=VRPort.offHand()
        -- The hand changed while posed (left-handed mode switched): free the old one first.
        if self.active and self.hand~=off.index then self:release() end
        local hand=off.index
        if not self.active then VRPort.VRReloadFingerClear(hand)end
        local matched=0
        for _,p in ipairs(pose)do
            local slot=VRPort.VRReloadFingerSet(hand,bone(off,p[1]),p[2],p[3],p[4],p[5])
            if type(slot)=='number' and slot>=0 then matched=matched+1 end
        end
        if matched==0 then return false end
        VRPort.VRReloadFingerBlend(hand,1)
        self.active=true;self.hand=hand
        VRPort.VRReloadFingerApply(hand,1)
        return true
    end
    function g:release()
        if not self.active then return end
        local hand=self.hand or 0
        VRPort.VRReloadFingerApply(hand,0);VRPort.VRReloadFingerClear(hand);self.active=false
    end
    return g
end
return M
