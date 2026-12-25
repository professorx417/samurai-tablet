local V=require('modules/tablet/space')
local H={}
-- Where the tablet spawns: about where the hand holds it, for the moment until it is attached there
-- (carrier.lua). Centimetres and degrees on the controller's axes; the place the tablet had in the hand
-- until the grips came (2026-12-22, grips.lua).
local SPAWN={x=10.65,y=-2.95,z=-21.03,rx=-90.8,ry=94.2,rz=-12.9}
function H.pose(p,q,toWorld)
    if not V.valid(p) or not q or not toWorld then return nil end
    local n=(q.i or 0)^2+(q.j or 0)^2+(q.k or 0)^2+(q.r or 0)^2
    if n~=n or math.abs(n-1)>.05 then return nil end
    -- The controller rotation is model-space. Convert direction endpoints, never
    -- combine a model-space quaternion directly with a world-space palm position.
    local center=toWorld(p)
    local function axis(a)return V.norm(V.sub(toWorld(V.add(p,V.rotate(q,a))),center))end
    local cfg=SPAWN
    local rx,ry,rz=math.rad(cfg.rx),math.rad(cfg.ry),math.rad(cfg.rz)
    local function rotate(v)
        local x,y,z=v[1],v[2],v[3]
        y,z=y*math.cos(rx)-z*math.sin(rx),y*math.sin(rx)+z*math.cos(rx)
        x,z=x*math.cos(ry)+z*math.sin(ry),-x*math.sin(ry)+z*math.cos(ry)
        x,y=x*math.cos(rz)-y*math.sin(rz),x*math.sin(rz)+y*math.cos(rz)
        return{x,y,z}
    end
    local right=axis(rotate({1,0,0}))
    local up=axis(rotate({0,1,0}))
    if not right or not up then return nil end
    local normal=V.norm(V.cross(right,up))
    center=toWorld(V.add(p,V.rotate(q,{cfg.x*.01,cfg.y*.01,cfg.z*.01})))
    local t=WorldTransform.new()
    t:SetPosition(Vector4.new(center[1],center[2],center[3],1))
    -- The normalized native tablet widget uses X/Z with its front along -Y.
    t:SetOrientation(V.quat(right,V.mul(normal,-1),up))
    return t
end
return H
