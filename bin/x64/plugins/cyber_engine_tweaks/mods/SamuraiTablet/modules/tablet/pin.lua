-- PINNING THE TABLET (2026-12-17): letting go of it (2026-12-23: tablet.lua letGoStep), or grip + d-pad up
-- with the tablet in hand, leaves it where it is.
--
--   In a vehicle  it is attached to the vehicle (PINNED IN A VEHICLE below) and rides with it.
--                 Getting out puts it away and takes it out again in the hand (tablet.lua holdStep).
--   On foot       it is set down flat on a surface just behind or under it: a desk, a counter, a wall
--                 (SET DOWN ON A SURFACE below). With nothing close, a "no" buzz. Walking more than
--                 WALK_AWAY from it puts it away.
--
-- Either way: a squeeze of a hand's grip at its rim takes it back (tablet.lua unpinStep), grip +
-- d-pad down puts it away, and the other chords are the game's while it is pinned
-- (TabletButton.reds SetPinned). No hand holds it, so both hands may tap it (touch.lua).
--
-- It began as an experiment the same day (two drives, a bike ride, a desk), which settled:
--   * a vehicle carries the tablet when it is attached to a SLOT of the vehicle's slot component
--     (vehicle_slots: Base); attached to its root component it stayed behind (ANCHORS below);
--   * inside a vehicle a ray finds nothing to set it on: from the cabin every ray hits the vehicle's
--     own hull at 0 cm (measured 2026-12-17), so in a vehicle it is pinned where it is;
--   * on foot a ray finds a desk or a wall: its distance, the way it faces, its material.
local VRPort=require('modules/tablet/vrport')
local V=require('modules/tablet/space')
local haptics=require('modules/haptics')
local glass=require('modules/tablet/glass').of   -- its middle and axes: the picture's up is -y, it faces +z
local rootOf=require('modules/tablet/carrier').root
local P={}
local function log(s)print('[Samurai Tablet] pin: '..s)end

local WALK_AWAY=5        -- metres from a set-down tablet that put it away (the user, 2026-12-17)
local BEHIND_RANGE=.15   -- a surface behind the screen counts this far from the glass (metres; .10 until the
                         -- user's first set-downs, 2026-12-17: "perhaps 15 cm")
local UNDER_RANGE=.15    -- ... a surface under the tablet (facing up, a desk) this far
local CLEARANCE=.019     -- the glass's middle above the surface once set down: the tablet's own depth behind
                         -- its glass (.012 until 2026-12-22, the small tablet's: ours sank in by 4 mm)

-- The pin: nil, or a table. Its kind is 'vehicle' or 'surface'; tablet: the id of the one pinned.
--   vehicle: mode ('attached' | 'follow'), vehicle (its id), how (the anchor holding it), spotPos and
--            spotRot (its spot in the vehicle entity's own frame), tries and next (the anchors),
--            root (the tablet's root component), attachedAt, at, maxDrift, logAt.
--   surface: pos (where the tablet entity was set), at, checked.
local pinned=nil   ---@type table|nil
function P.active()return pinned~=nil end
-- What the pinned tablet hangs on in a vehicle, for the reply panel to ride on too
-- (os\panel.lua): {comp, slot, key}, or nil (set down on a surface, placed every frame, or not
-- pinned: nothing carries it).
function P.anchor()
    if not pinned or pinned.kind~='vehicle' or pinned.mode~='attached' or not pinned.anchor then return nil end
    return {comp=pinned.anchor.comp,slot=pinned.anchor.slot,key=pinned.vehicle..' '..pinned.how}
end

-- ---- maths (quaternions as the game's: i, j, k, r)
local conj,qmul,vec=V.conj,V.qmul,V.vec
-- An entity's id as text: the 64-bit hash doesn't compare reliably as a number (carrier.lua does the same).
local function idOf(e)return e and tostring(e:GetEntityID().hash)end

local function name(n)
    local ok,s=pcall(function()return Game.NameToString(n)end)
    return ok and s or tostring(n)
end
local function className(e)
    if not e then return 'nothing' end
    local ok,c=pcall(function()return e:GetClassName()end)
    return ok and name(c) or '?'
end


-- ---- a ray from the glass
-- The first thing a ray from `from` along `dir` (len metres) hits that isn't the tablet or the
-- player: {point, normal, entity, dist (from `from`), material}, or nil. The rays start inside the
-- tablet, by the hands: a hit on the tablet itself or the player (the port's hand colliders) is
-- passed, and the ray goes on from 2 cm further, up to 12 times (the first drive: stepping 1 cm,
-- three times, every ray still hit "the tablet itself" at 0-3 cm). Against the game's collision,
-- QueryFilter.ALL, as the port's own vehicle_hands.lua casts.
local function firstHit(object,player,from,dir,len)
    local spatial=Game.GetSpatialQueriesSystem()
    local filter=QueryFilter.ALL()
    local start=from
    local tip=V.add(from,V.mul(dir,len))
    for _=1,12 do
        local a,b=Vector4.new(start[1],start[2],start[3],1),Vector4.new(tip[1],tip[2],tip[3],1)
        local ok,found,trace=pcall(function()return spatial:SyncRaycastByQueryFilter(a,b,filter,false,false)end)
        if not ok or not found or not trace then return nil end
        local hit=vec(trace.position)
        local okE,e=pcall(function()return TraceResult.GetHitEntity(trace)end)
        if not okE then e=nil end
        local own=e and (idOf(e)==idOf(object) or idOf(e)==idOf(player))
        if not own then
            local n=V.norm(vec(trace.normal))
            if not n then return nil end
            return {point=hit,normal=n,entity=e,dist=V.length(V.sub(hit,from)),material=name(trace.material)}
        end
        -- On from 2 cm past the hit; a hit where the ray started (inside a collider) steps on from there.
        local base=V.dot(V.sub(hit,start),dir)>.001 and hit or start
        start=V.add(base,V.mul(dir,.02))
        if V.dot(V.sub(tip,start),dir)<=0 then return nil end
    end
    return nil
end

-- ---- SET DOWN ON A SURFACE (on foot)
-- A surface behind the screen (within BEHIND_RANGE of the glass) first, else one under the tablet
-- (within UNDER_RANGE, facing up: a desk or a counter). The tablet then lies flat on it, the glass
-- facing out from it (screen up on a desk, screen out on a wall), turned about the surface as it
-- was held: its top edge goes where the picture's up and the back of the glass pointed, along
-- the surface (so a tablet held upright over a desk falls back, top edge away). Not onto a person
-- or a vehicle: those move. The tablet is let go of the hand and moved there (Teleport), and
-- stays: nothing carries it.
local function surfaceFor(object,player,mid,z)
    local back=firstHit(object,player,mid,V.mul(z,-1),BEHIND_RANGE+.05)
    if back and back.dist<=BEHIND_RANGE then return back,'behind the screen' end
    local under=firstHit(object,player,mid,{0,0,-1},UNDER_RANGE+.05)
    if under and under.dist<=UNDER_RANGE and under.normal[3]>=.7 then return under,'under it' end
    return nil,(back and string.format('the nearest surface behind it is %.0f cm away',back.dist*100))
        or (under and string.format('the nearest surface under it is %.0f cm away',under.dist*100))
        or 'nothing within reach behind or under it'
end

-- Lets go of the hand and puts the tablet entity at pos with rotation rot (Teleport), set down:
-- the pin becomes a surface pin there. False (logged) when it can't.
local function placeAt(object,carrier,pos,rot,clock)
    local okE,euler=pcall(function()return Quaternion.ToEulerAngles(rot)end)
    if not okE or not euler then okE,euler=pcall(function()return rot:ToEulerAngles()end)end
    if not okE or not euler then log('set down: no way to turn the rotation into angles');return false end
    if not carrier:release(object)then log('set down: could not let go of the hand');return false end
    Game.GetTeleportationFacility():Teleport(object,Vector4.new(pos[1],pos[2],pos[3],1),euler)
    pinned={kind='surface',tablet=idOf(object),pos=pos,at=clock,checked=false}
    return true
end

-- v without its part along the unit normal n (flat on the surface), normalised, or nil.
local function along(v,n)return V.norm(V.sub(v,V.mul(n,V.dot(v,n))))end

-- Where it would be set down, from where it is now: a plan for P.apply, or nil and why not.
local function planDown(object,player)
    local mid,x,y,z=glass(object)
    if not mid then return nil,'no glass'end
    local s,where=surfaceFor(object,player,mid,z)
    if not s then return nil,'no surface ('..where..')'end
    local what=className(s.entity)
    if s.entity and (string.find(what,'[Vv]ehicle')or string.find(what,'Puppet'))then
        return nil,'not onto '..what..' (it moves)'
    end
    -- The new axes: z (the glass's facing) the surface's, the picture's up along the surface.
    local n=s.normal
    local up=along(V.add(V.mul(y,-1),V.mul(z,-1)),n) or along(V.mul(y,-1),n) or along(x,n)
    if not up then return nil,'cannot lie flat (no direction along the surface)'end
    local ny=V.mul(up,-1)
    -- The turn from the glass as held to the glass as set down, applied to the whole tablet: the
    -- one that takes the glass's facing z to n and its y to ny. Built from two right-handed frames
    -- made of those pairs, so it is a true rotation whichever way the mesh's own axes are handed.
    local turn=qmul(V.quat(n,ny,V.cross(n,ny)),conj(V.quat(z,y,V.cross(z,y))))
    local newMid=V.add(s.point,V.mul(n,CLEARANCE))
    local ep,eq=vec(object:GetWorldPosition()),object:GetWorldOrientation()
    local pos=V.add(newMid,V.rotate(turn,V.sub(ep,mid)))
    local rot=qmul(turn,eq)
    return {kind='surface',pos=pos,rot=rot,said=string.format('SET DOWN on %s (%s, %s, %.0f cm %s; facing %.2f %.2f %.2f)',
        s.entity and what or 'the world',s.material,where,s.dist*100,'from the glass',n[1],n[2],n[3])}
end

-- ---- PINNED IN A VEHICLE

-- The entity's placed components without a parent (the first is its root), and its slot components.
local function components(e)
    local tops,slots={},{}
    for _,c in ipairs(Game.VREntityComponents(e)or{})do
        if c:IsA(CName.new('entSlotComponent'))then slots[#slots+1]=c end
        if c:IsA(CName.new('entIPlacedComponent'))and c.parentTransform==nil then tops[#tops+1]=c end
    end
    return tops[1],slots
end
local function slotNames(c,most)
    local out={}
    pcall(function()
        for _,s in ipairs(c.slots or{})do
            out[#out+1]=name(s.slotName)
            if #out>=most then break end
        end
    end)
    return out
end

local function speedKmh(vehicle)
    local ok,v=pcall(function()return vehicle:GetCurrentSpeed()end)
    return ok and type(v)=='number' and math.abs(v)*3.6 or -1
end

-- Where the tablet is now, in a frame (position, rotation).
local function toLocal(object,ppos,prot)
    local tp=object:GetWorldPosition()
    local tq=object:GetWorldOrientation()
    local inv=conj(prot)
    return V.rotate(inv,V.sub(vec(tp),ppos)),qmul(inv,tq)
end
local function toWorld(pp,pq,lp)return V.add(pp,V.rotate(pq,lp))end
-- The vehicle entity's own position and rotation: the tablet's spot is kept in it, whatever part
-- it is attached to, and its drift measured against it.
local function vehicleFrame(vehicle)return vec(vehicle:GetWorldPosition()),vehicle:GetWorldOrientation()end

-- THE ANCHORS, in the order tried. The first drive (2026-12-17) attached the tablet to the vehicle's
-- root component (vehicle_rig, an entAnimatedComponent at the vehicle's own position): it took the
-- attach but did not carry the tablet, which stayed where it was in the world as the car drove off,
-- up to 300 m behind, until the game built the tablet's screen again (the same second) and from
-- then on it held to 0.0 cm at 105 km/h. The hand, which carries it perfectly, is a slot
-- component's slot (ItemAttachmentSlots); with the vehicle's slot component's Base slot the second
-- drive and the bike held to 0.0 cm from the start. So: vehicle_slots' Base, then the seats
-- (OccupantSlots), the root last. Slots that move on their own (doors, wheels) are not tried.
local function anchors(root,slots)
    local tries={}
    local function slotTry(s,sn)
        tries[#tries+1]={how='slot '..sn..' of '..name(s:GetName()),comp=s,slot=CName.new(sn),
            parent=function()
                local done,wt=s:GetSlotTransform(CName.new(sn))
                if not done or not wt then return nil end
                return vec(WorldPosition.ToVector4(wt.Position)),wt.Orientation
            end}
    end
    for _,s in ipairs(slots)do
        for _,sn in ipairs(slotNames(s,40))do if sn=='Base' then slotTry(s,sn)end end
    end
    for _,s in ipairs(slots)do
        for _,sn in ipairs(slotNames(s,40))do if string.find(sn,'^seat_')then slotTry(s,sn)end end
    end
    if root then
        tries[#tries+1]={how='the vehicle root ('..className(root)..')',comp=root,slot=CName.new('None'),
            parent=function()return V.matrixPose(root:GetLocalToWorld())end}
    end
    return tries
end

-- Attaches the tablet to the next anchor not yet tried, at its spot in the vehicle; with none
-- left, it is placed every frame instead (follow, P.step: may lag behind the vehicle).
local function attachNext(object,vehicle,clock)
    local p=pinned   -- set by pinInVehicle before this is called
    if not p then return end
    local vp,vq=vehicleFrame(vehicle)
    local wantPos=toWorld(vp,vq,p.spotPos)
    local wantRot=qmul(vq,p.spotRot)
    while p.next<=#p.tries do
        local t=p.tries[p.next]
        p.next=p.next+1
        local pp,pq=t.parent()
        if pp then
            local inv=conj(pq)
            local lp,lq=V.rotate(inv,V.sub(wantPos,pp)),qmul(inv,wantRot)
            local ok,attached=pcall(VRPort.VRAttachToSlot,object,t.comp,t.slot)
            if ok and attached then
                p.root:SetLocalTransform(Vector4.new(lp[1],lp[2],lp[3],1),lq)
                p.mode='attached';p.how=t.how;p.attachedAt=clock;p.anchor=t
                log(string.format('PINNED in %s: attached to %s',className(vehicle),t.how))
                return
            end
            log(string.format('attach to %s: refused (%s)',t.how,ok and 'the port said no' or tostring(attached)))
        end
    end
    p.mode='follow';p.how='placed every frame (no anchor held it)'
    log('PINNED in '..className(vehicle)..': no anchor held it, so it is placed every frame instead (may lag)')
end

-- Pins the tablet in the vehicle. carrier: carrier.lua's (to let go of the hand first).
-- spotPos / spotRot: its spot in the vehicle's frame (P.plan, P.restore).
local function pinInVehicle(object,vehicle,carrier,clock,spotPos,spotRot)
    local troot=rootOf(object)
    if not troot then log('the tablet has no root component: not pinned');return false end
    local root,slots=components(vehicle)
    if not carrier:release(object)then log('could not let go of the hand: not pinned');return false end
    pinned={kind='vehicle',tablet=idOf(object),vehicle=idOf(vehicle),tries=anchors(root,slots),next=1,spotPos=spotPos,spotRot=spotRot,
        at=clock,maxDrift=0,logAt=clock+1,root=troot}
    attachNext(object,vehicle,clock)
    return true
end

-- ---- BACK WHERE IT WAS (2026-12-17). A game menu puts the tablet away and brings it back when it
-- closes (tablet.lua menuStep); a pinned tablet came back in the hand (the user). The pin, as it is
-- when the menu opens: its spot in the vehicle's own frame, or the set-down tablet's place in the
-- world. nil when it isn't pinned.
function P.remember(object)
    if not pinned or not object then return nil end
    if pinned.kind=='vehicle'then
        return {pin='vehicle',vehicle=pinned.vehicle,spotPos=pinned.spotPos,spotRot=pinned.spotRot}
    end
    local q=object:GetWorldOrientation()
    return {pin='surface',pos=vec(object:GetWorldPosition()),rot=Quaternion.new(q.i,q.j,q.k,q.r)}
end
-- Pins the tablet (back in the hand now) again as remembered: at the same spot in the same vehicle,
-- or set down at the same place while V is within WALK_AWAY of it. False (logged) when it can't
-- (another vehicle, on foot now, walked off): then it stays in the hand.
function P.restore(object,player,carrier,clock,was)
    if pinned or not object or not was then return false end
    if was.pin=='vehicle'then
        local vehicle=player:GetMountedVehicle()
        if not vehicle or idOf(vehicle)~=was.vehicle then log('not pinned again: not in that vehicle now');return false end
        log('pinned again where it was')
        return pinInVehicle(object,vehicle,carrier,clock,was.spotPos,was.spotRot)
    end
    local d=V.length(V.sub(was.pos,vec(player:GetWorldPosition())))
    if d>WALK_AWAY then log(string.format('not set down again: %.0f m from where it was',d));return false end
    if not placeAt(object,carrier,was.pos,was.rot,clock)then return false end
    log('set down again where it was')
    return true
end

-- Where a remembered pin is in the world now, for spawning the tablet right there (tablet.lua openAtPin); nil
-- when V isn't in that vehicle.
function P.transform(player,was)
    local vehicle=player:GetMountedVehicle()
    if was.pin~='vehicle'or not vehicle or idOf(vehicle)~=was.vehicle then return nil end
    local vp,vq=vehicleFrame(vehicle)
    local at,turn=toWorld(vp,vq,was.spotPos),qmul(vq,was.spotRot)
    local t=WorldTransform.new()
    t:SetPosition(Vector4.new(at[1],at[2],at[3],1))
    t:SetOrientation(turn)
    return t
end

-- ---- the press, the frame, letting go

-- Where it would stay if it were let go of now: pinned in the vehicle, or set down on a surface. A plan
-- for P.apply, or nil and why not. Made the moment the hand opens and carried out a little later
-- (letgo.lua SETTLE), so it goes where it was, not where the hand went on to.
function P.plan(object,player)
    local vehicle=player:GetMountedVehicle()
    if not vehicle then return planDown(object,player)end
    local vp,vq=vehicleFrame(vehicle)
    local spotPos,spotRot=toLocal(object,vp,vq)
    return {kind='vehicle',vehicle=idOf(vehicle),spotPos=spotPos,spotRot=spotRot}
end
function P.apply(object,player,carrier,clock,plan)
    if pinned then return false end
    if plan.kind=='surface'then
        if not placeAt(object,carrier,plan.pos,plan.rot,clock)then return false end
        log(plan.said)
        return true
    end
    local vehicle=player:GetMountedVehicle()
    if not vehicle or idOf(vehicle)~=plan.vehicle then log('not pinned: not in that vehicle now');return false end
    return pinInVehicle(object,vehicle,carrier,clock,plan.spotPos,plan.spotRot)
end

-- Grip + d-pad up with the tablet in hand: pinned in a vehicle, else set down on a surface; a
-- "no" buzz when it can't be. (While pinned the chord doesn't reach here: TabletButton.reds.)
function P.press(object,player,carrier,clock)
    local side=VRPort.offHand().index
    if not object or pinned then return end
    local ok,done=pcall(function()
        local plan,why=P.plan(object,player)
        if not plan then log('set down: '..why);return false end
        return P.apply(object,player,carrier,clock,plan)
    end)
    if not ok then log('failed: '..tostring(done));done=false end
    if not done then haptics.no(side)end
end

-- Every frame while pinned. Returns a reason to end the pin, or nil, and whether the tablet then
-- comes back to the hand (leaving the vehicle) or just goes away (walking away from it).
function P.step(object,player,clock)
    if not pinned then return nil end
    if pinned.kind=='surface'then
        local d=V.length(V.sub(vec(object:GetWorldPosition()),vec(player:GetWorldPosition())))
        if d>WALK_AWAY then return string.format('walked away (%.0f m)',d),false end
        -- Once, half a second after it was set down: did it land where it was sent?
        if not pinned.checked and clock-pinned.at>.5 then
            pinned.checked=true
            local off=V.length(V.sub(vec(object:GetWorldPosition()),pinned.pos))
            if off>.02 then log(string.format('set down %.0f cm away from where it was sent',off*100))end
        end
        return nil
    end
    local vehicle=player:GetMountedVehicle()
    if not vehicle or idOf(vehicle)~=pinned.vehicle then return 'left the vehicle',true end
    local vp,vq=vehicleFrame(vehicle)
    local want=toWorld(vp,vq,pinned.spotPos)
    if pinned.mode=='follow'and pinned.root then
        pinned.root:SetLocalTransform(Vector4.new(want[1],want[2],want[3],1),qmul(vq,pinned.spotRot))
    end
    -- Drift from its spot. Attached, it stays at 0 (both drives, the bike); left behind by its
    -- anchor, the next anchor takes it at its spot.
    local drift=V.length(V.sub(vec(object:GetWorldPosition()),want))
    if drift>pinned.maxDrift then pinned.maxDrift=drift end
    if pinned.mode=='attached'and drift>.25 and clock-(pinned.attachedAt or clock)>.2 then
        log(string.format('LEFT BEHIND by %s: %.0f cm off its spot at %.0f km/h; trying the next anchor',
            pinned.how,drift*100,speedKmh(vehicle)))
        pcall(VRPort.VRDetachFromSlot,object)
        attachNext(object,vehicle,clock)
    end
    -- Once a second, only when it isn't on its spot (more than 2 cm off).
    if clock>=pinned.logAt then
        if pinned.maxDrift>.02 then
            log(string.format('%s: off its spot by up to %.1f cm in the last second, at %.0f km/h',
                pinned.mode,pinned.maxDrift*100,speedKmh(vehicle)))
        end
        pinned.maxDrift=0;pinned.logAt=clock+1
    end
    return nil
end

-- Lets go of the vehicle (a set-down tablet holds on to nothing): the tablet is then free for the
-- carrier to put back on a hand, or to be put away.
-- Another tablet (one that arrived late and is removed) leaves this one's pin alone.
function P.release(object,why)
    if not pinned or (object and idOf(object)~=pinned.tablet) then return end
    local was=pinned
    pinned=nil
    if was.kind=='vehicle'and was.mode=='attached'and object then pcall(VRPort.VRDetachFromSlot,object)end
    log('unpinned ('..(why or 'taken back')..')')
end
-- The player unloaded: forget it, no game calls.
function P.forget()pinned=nil end
return P
