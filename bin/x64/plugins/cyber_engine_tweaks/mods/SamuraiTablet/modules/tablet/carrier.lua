local VRPort=require('modules/tablet/vrport')
local G=require('modules/tablet/grips')
local M={}
local native={}
function native.key(e)return tostring(e:GetEntityID().hash)end
-- A grip's own place on the LeftHand bone (grips.lua).
function native.placement(grip)return G.grips[grip].place end
-- The component VRAttachToSlot moves (pin.lua too).
function M.root(e)
    local found=e:FindComponentByName(CName.new('entPlaceholderComponent'))
    if found then return found end
    for _,c in ipairs(Game.VREntityComponents(e)or{})do
        if c:IsA(CName.new('entIPlacedComponent'))and c.parentTransform==nil then
            if found then return nil end
            found=c
        end
    end
    return found
end
function native.attach(object,player,t)
    local slots=player:FindComponentByName(CName.new('ItemAttachmentSlots'))
    local r=M.root(object)
    if not slots or not r then return false end
    -- WeaponLeft has independent equipment animation; LeftHand follows the VR wrist.
    local localPos,iq=t.pos,Quaternion.new(t.rot.i,t.rot.j,t.rot.k,t.rot.r)
    -- LEFT-HANDED (2026-12-14): the tablet goes on RightHand, at the mirror image of where it
    -- sits on LeftHand. The place above is always the left hand's, mirrored by the VR port's own rule
    -- between the two hands' bones: "Behaviour-mirrored wrists have opposite local translations. The item also needs a half-turn about its own X
    -- to retain its visible orientation" (port 0.3.0 CyberpunkVRPort_TacticalBelt grenade.lua
    -- 1139-1145; Immersive Healing poses.lua placeFor, tested 2026-12-14): x,y,z -> -x,-y,-z;
    -- i,j,k,r -> r,k,-j,-i. The tablet's own X is its width, so the half-turn keeps the screen
    -- facing the eyes and the picture the right way round.
    local slot='LeftHand'
    if VRPort.offHand().lefty then
        slot='RightHand'
        localPos={-localPos[1],-localPos[2],-localPos[3]}
        iq=Quaternion.new(iq.r,iq.k,-iq.j,-iq.i)
    end
    if not VRPort.VRAttachToSlot(object,slots,CName.new(slot))then return false end
    r:SetLocalTransform(Vector4.new(localPos[1],localPos[2],localPos[3],1),iq)
    return true
end
function native.detach(object)return VRPort.VRDetachFromSlot(object)end
-- Is the entity still in the world? (After a load the old tablet is gone, and detaching it fails.)
function native.alive(id)return id~=nil and Game.FindEntityByID(id)~=nil end
function M.new()
    local c={attached=false}
    -- Drops the attachment without any game call (2026-12-04: the stuck-after-load fix).
    function c:forget()
        self.attached=false;self.object=nil;self.objectId=nil;self.objectKey=nil;self.playerKey=nil;self.grip=nil
    end
    function c:release(object)
        if not self.object or(object and native.key(object)~=self.objectKey)then return true end
        local ok,result=pcall(native.detach,self.object)
        if not ok or result==false then
            -- A tablet that no longer exists cannot be detached: forget it rather than refuse forever
            -- (that refusal was "Could not release tablet attachment" after loading a save).
            if not native.alive(self.objectId)then self:forget();return true end
            return false
        end
        self:forget()
        return true
    end
    -- grip: the grip's name (grips.lua).
    function c:bind(object,player,grip)
        local key,playerKey=native.key(object),native.key(player)
        local same=self.attached and self.objectKey==key and self.playerKey==playerKey and self.grip==grip
        -- Handed to the other hand (2026-12-15): attached again, on that hand's slot.
        local side=VRPort.offHand().side
        if same and self.side~=side then same=false end
        if same then return true end
        if not self:release()then return false,'Could not release tablet attachment' end
        local t=native.placement(grip)
        self.object=object;self.objectId=object:GetEntityID();self.objectKey=key;self.playerKey=playerKey
        local ok,result=pcall(native.attach,object,player,t)
        if not ok or not result then self:release();return false,'Waiting for native hand attachment' end
        self.grip=grip
        self.side=side
        self.attached=true
        return true
    end
    return c
end
return M
