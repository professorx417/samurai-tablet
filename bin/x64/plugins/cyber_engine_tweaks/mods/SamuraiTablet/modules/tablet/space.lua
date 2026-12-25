local VRPort=require('modules/tablet/vrport')
local V={}
local function finite(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
function V.valid(a) return a and finite(a[1]) and finite(a[2]) and finite(a[3]) end
function V.add(a,b) return {a[1]+b[1],a[2]+b[2],a[3]+b[3]} end
function V.sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
function V.mul(a,s) return {a[1]*s,a[2]*s,a[3]*s} end
function V.dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
function V.cross(a,b) return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]} end
function V.length(a) return math.sqrt(V.dot(a,a)) end
function V.norm(a)
    if not V.valid(a) then return nil end
    local n=V.length(a)
    if n<.00001 then return nil end
    return V.mul(a,1/n)
end
function V.point(p)
    if not p or not p.w or p.w<.5 then return nil end
    if not finite(p.x) or not finite(p.y) or not finite(p.z) then return nil end
    return {p.x,p.y,p.z}
end
function V.rotate(q,v)
    local u={q.i,q.j,q.k}
    return V.add(v,V.mul(V.add(V.mul(V.cross(u,v),q.r),V.cross(u,V.cross(u,v))),2))
end
function V.quat(x,y,z)
    local m00,m01,m02=x[1],y[1],z[1]
    local m10,m11,m12=x[2],y[2],z[2]
    local m20,m21,m22=x[3],y[3],z[3]
    local trace=m00+m11+m22
    local i,j,k,r
    if trace>0 then
        local s=math.sqrt(trace+1)*2
        r=.25*s;i=(m21-m12)/s;j=(m02-m20)/s;k=(m10-m01)/s
    elseif m00>m11 and m00>m22 then
        local s=math.sqrt(1+m00-m11-m22)*2
        i=.25*s;j=(m01+m10)/s;k=(m02+m20)/s;r=(m21-m12)/s
    elseif m11>m22 then
        local s=math.sqrt(1+m11-m00-m22)*2
        i=(m01+m10)/s;j=.25*s;k=(m12+m21)/s;r=(m02-m20)/s
    else
        local s=math.sqrt(1+m22-m00-m11)*2
        i=(m02+m20)/s;j=(m12+m21)/s;k=.25*s;r=(m10-m01)/s
    end
    return Quaternion.new(i,j,k,r)
end
function V.vec(p)return {p.x,p.y,p.z}end
-- Turned back, and one turn after another (b, then a).
function V.conj(q)return {i=-q.i,j=-q.j,k=-q.k,r=q.r}end
function V.qmul(a,b)
    return Quaternion.new(
        a.r*b.i+a.i*b.r+a.j*b.k-a.k*b.j,
        a.r*b.j-a.i*b.k+a.j*b.r+a.k*b.i,
        a.r*b.k+a.i*b.j-a.j*b.i+a.k*b.r,
        a.r*b.r-a.i*b.i-a.j*b.j-a.k*b.k)
end
-- A component's place and axes in the world, from its matrix (GetLocalToWorld): position, x, y, z.
function V.axes(m)
    local x,y,z=V.norm(V.vec(m.X)),V.norm(V.vec(m.Y)),V.norm(V.vec(m.Z))
    if not x or not y or not z then return nil end
    return V.vec(m.W),x,y,z
end
-- The same as position and rotation.
function V.matrixPose(m)
    local at,x,y,z=V.axes(m)
    if not at then return nil end
    return at,V.quat(x,y,z)
end
-- V'S OWN SPACE INTO THE WORLD: a function that takes a point where the port has the hands and bones.
--
-- IN A VEHICLE (2026-12-24) it goes by where V is now. The port's own transform is from a frame
-- earlier, while the tablet's place is from now: at speed a hand came out a whole frame of driving
-- behind (measured: 8 cm at 14 km/h, 20 at 33), so taps and grabs missed. V, the hands and the
-- tablet all ride along, so with V's place from now the speed cancels out. On foot as before.
function V.modelToWorld(player)
    if not player:GetMountedVehicle()then return V.portToWorld(player)end
    local p,q=player:GetWorldPosition(),player:GetWorldOrientation()
    local base={p.x,p.y,p.z}
    -- Nothing while the port isn't placing the hands (W 0), as portToWorld.
    if not V.valid(base) or not q or not V.point(VRPort.VRWorldToModel(Vector4.new(p.x,p.y,p.z,1)))then return nil end
    return function(model)return V.add(base,V.rotate(q,model))end
end
-- Invert the VR port's actual world->model transform, including its scale.
-- The basis is measured near V so large Night City coordinates stay precise.
function V.portToWorld(player)
    local p=player:GetWorldPosition()
    local base={p.x,p.y,p.z}
    if not V.valid(base) then return nil end
    local function sample(x,y,z)
        local r=VRPort.VRWorldToModel(Vector4.new(x,y,z,1))
        if not r then return nil end
        local v={r.x,r.y,r.z}
        return V.valid(v) and v or nil
    end
    local origin=sample(base[1],base[2],base[3])
    local ax=sample(base[1]+1,base[2],base[3])
    local by=sample(base[1],base[2]+1,base[3])
    local cz=sample(base[1],base[2],base[3]+1)
    if not origin or not ax or not by or not cz then return nil end
    local a=V.sub(ax,origin)
    local b=V.sub(by,origin)
    local c=V.sub(cz,origin)
    local bc,ca,ab=V.cross(b,c),V.cross(c,a),V.cross(a,b)
    local det=V.dot(a,bc)
    if not finite(det) or math.abs(det)<.00001 then return nil end
    return function(model)
        local d=V.sub(model,origin)
        return V.add(base,{V.dot(d,bc)/det,V.dot(d,ca)/det,V.dot(d,ab)/det})
    end
end
return V
