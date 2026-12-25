-- The tablet itself: spawning it in the off hand, holding it there, the finger grip pose,
-- the browser fit, the TV sound that follows it, and the rules that put it away. It is
-- used by touch only (walk + touch); Samurai's cursor control (the game's device zoom) was
-- removed on 2026-12-04. How it runs each frame: HOW THIS FILE RUNS, below.
--
-- It began as Samurai's code (Samurai VR Tablet 2.0.0-beta1, SamuraiTablet\legacy_init.lua),
-- now a module of the one SamuraiTablet CET mod (2026-12-03). The first changes from his:
--   * no compatibility layer: his migration_compat.lua / migration.json loaded the VR port's
--     functions for code that used to run in the port's own Lua host; they come from
--     vrport.lua, checked once at the start (a missing port leaves the tablet off);
--   * no alignment window: how it sits in the hand is one of the grips (grips.lua, Mod Settings);
--   * the weapon-wheel entry (choice) and the floating PC / Samurai menu hooks are gone: they
--     need his modified VR port DLL or mods that are not part of this one.
-- Since then it has grown SamuraiOS's rules (menus, weapons, driving, left-handed play, handing
-- it over), each dated where it is written.

-- One tablet: init.lua and SamuraiOS's modules all require this file; however CET loads it,
-- they get the same instance.
if SamuraiTabletInstance then return SamuraiTabletInstance end

local VRPort=require('modules/tablet/vrport')
local BrowserFit=require('modules/tablet/browser_fit')
local browserFitAt=0
local Session=require('modules/tablet/session')
local V=require('modules/tablet/space')
local H=require('modules/tablet/hand')
local glass=require('modules/tablet/glass').of
local carrier=require('modules/tablet/carrier').new()
local grip=require('modules/tablet/grip').new()
local grips=require('modules/tablet/grips')   -- the grips to pick from (2026-12-22)
local haptics=require('modules/haptics')
local Scripts=require('modules/scripts')
local audio=require('modules/tablet/audio_follow').new()
local options=require('modules/os/mod_settings')      -- how it is held and taken out (Mod Settings, 2026-12-23)
local letgo=require('modules/tablet/letgo').new()     -- holding it by the grip, and letting go (2026-12-23)
local pocket=require('modules/tablet/pocket')         -- its place at the shoulder (2026-12-23)
local pin=require('modules/tablet/pin')   -- pinning: in a vehicle, or set down on a surface (2026-12-17)
local cars=require('modules/tablet/cars') -- where it waits in each vehicle (2026-12-24)
local clock=0
-- A pin the tablet goes to once it is out: BACK WHERE IT WAS and THE CAR KEEPS IT, below. straight: it comes out at
-- the pin, never in a hand.
local restoreTo=nil
local function straight()return restoreTo~=nil and restoreTo.straight==true end
local inputEntity,lastError
local configured={}
local function log(s)print('[Samurai Tablet] '..s)end
local gripName=grips.name(options.get('grip'))   -- the grip in use (update)
local function entity(id)return id and Game.FindEntityByID(id)end
local backend={log=log}   -- log: session.lua reports late tablets it removes (2026-12-06)
function backend.spawn(transform)return exEntitySpawner.Spawn([[samurai\tablet\handheld_tablet.ent]],transform,'')end
function backend.exists(id)return entity(id)~=nil end
function backend.remove(id)
    local object=entity(id);if not object then return false end
    audio:close(object)
    pin.release(object,'put away')   -- off the vehicle first, if it was pinned
    if not carrier:release(object)then return false end
    exEntitySpawner.Despawn(object);configured[tostring(id.hash)]=nil;return true
end
-- It vanished from the world by itself: no pin is left behind for the next one.
function backend.gone()pin.forget()end
-- The tablet in hand (on) or gone (off). "Held" is what SamuraiOS reads (samuraiTabletHeld).
function backend.input(on)
    local held=on and inputEntity~=nil
    if not held then
        audio:close()
        grip:release()
        inputEntity=nil
    end
    local player=Game.GetPlayer()
    if player and player.SamuraiTabletInputState then player:SamuraiTabletInputState(held)end
end
function backend.prepare(id)
    local object=entity(id);if not object then return false,'Waiting for tablet'end
    if not object.SamuraiPCRefresh then return false,'Personal PC bridge unavailable; restart required'end
    if not object.SamuraiTVSetAudioProxy then return false,'Moving tablet audio requires a restart'end
    local ps=object:GetDevicePS();if not ps then return false,'Waiting for tablet controller'end
    local key=tostring(id.hash)
    if not configured[key]then
        ps:SamuraiPCConfigure()
        configured[key]={}
        log('browser ready')
    end
    if not configured[key].refreshed then
        if not object:SamuraiPCRefresh()then return false,'Waiting for tablet logic'end
        configured[key].refreshed=true
    end
    local display=object:FindComponentByName(CName.new('computer'))
    local screen=object:FindComponentByName(CName.new('terminalui'))
    if not display or not screen or not screen:GetWidget()then return false,'Waiting for native tablet screen'end
    if not straight()then
        local bound,reason=carrier:bind(object,Game.GetPlayer(),gripName)
        if not bound then return false,reason end
    end
    if not audio:ensure(object)then return false,'Waiting for moving audio source'end
    display:Toggle(true);screen:GetWidget():SetOpacity(1);inputEntity=object
    return true,'Tablet open - right hand touch'
end
local session=Session.new(backend)
-- The state table SamuraiOS's modules read several times a frame (M.state): built once per
-- frame, and again after anything that changes it (2026-12-04).
local stateCache

-- HOW THIS FILE RUNS (tidied 2026-12-16, nothing changed in what it does). update(), at the end,
-- runs these steps in order every frame; a step that puts the tablet away returns true and the
-- frame ends there:
--   returningStep   tells the call's HUD the tablet is on its way back after a menu
--   menuStep        a game menu puts the tablet away (before the pause check: menus pause)
--   menuReturnStep  ... and the tablet comes back when the menu closes
--   guardStep       scenes, photo mode and braindances put it away
--   carStep         V sits down at the wheel: it comes out where that vehicle keeps it
--   takeOutStep     taking it out, once a weapon in its hand is away
--   handsStep       a weapon in its hand puts it away
--   holdStep        the port's left-handed switch or lost tracking puts it away; keeps it on the
--                   hand, or (pinned) keeps it pinned
--   letGoStep       the hand lets go of it: pinned, set down, or back to the shoulder (letgo.lua)
--   handOverStep    a squeeze of the free hand at its rim moves it into that hand; pinned, a
--                   squeeze of either hand at its rim takes it back (unpinStep)
--   openStep        the finger pose, the input flag, the browser fit, the screen's own close
-- Which hand holds the tablet is one value, VRPort.offHand() (vrport.lua): every part reads it.
-- While it is pinned (in a vehicle, or set down on a surface: pin.lua), no hand holds it: pin.active().
-- Driving no longer puts it away or keeps it in (2026-12-17, with pinning): you may
-- drive one-handed with the tablet in the other hand.

-- WHAT IT REMEMBERS between frames, besides the session (session.lua):
-- queued: taking it out, {at, expires}, while a weapon goes away (toggle, takeOutStep).
-- trackingLost: when the holding hand's tracking went (holdStep), or nil.
-- heldLefty: the port's left-handed mode when it came out; a switch puts it away (2026-12-14).
local queued,trackingLost
local heldLefty=false
-- A game menu put the tablet away, and it comes back when the menu closes (update, 2026-12-14).
-- comingBackUntil: it has been asked to come back and is not open yet (at most 3 s). Both make
-- it count as out for the call's HUD (SamuraiTabletReturning), so the call doesn't flash on
-- the HUD between the menu and the hand. menuWas: the menu flag last read (nil = unreadable).
local menuReturn,comingBackUntil,returningWas=false,nil,false
-- BACK WHERE IT WAS (2026-12-17). It used to come back in the port's off hand, whichever hand had
-- it and pinned or not (the user). comeBack: how it was when the menu put it away - right (the hand
-- it was in: true right, false left) and pinned (pin.remember: its spot in the vehicle, or its place
-- on a surface). restoreTo: that pin, put back once the tablet is out again (restoreStep).
local comeBack=nil
-- THE CAR KEEPS IT (2026-12-24, the user's rules; Mod Settings, "The tablet waits in your vehicles"; cars.lua has the spots):
--   * only at the wheel: a passenger's pins work, but nothing is kept or brought out;
--   * letting go of it (or grip + d-pad up) keeps that spot for that kind of vehicle, over the one before;
--   * sitting down at the wheel, or a load that ends there, brings it out at the spot: from the hand, from where it
--     was set down, or from the shoulder. It needs no hand, so a gun or a fight doesn't matter. Not in a scene;
--   * putting it away there yourself forgets the spot: "don't come out here". A scene, a weapon or getting out don't;
--   * getting out sends it home.
-- carId: the vehicle V is in; carDone: V has sat at its wheel already; carWant: the pin to bring it out at, until
-- carUntil. kept: the pin it is at is one the vehicle keeps.
local carAt,carId,carDone,carWant,carUntil=0,nil,false,nil,0
local kept=false
local carError
local menuAt,menuWas=0,nil
-- The guard and the hands rules run a few times a second, not every frame.
local guardAt,handsAt=0,0
-- Handing it over: when the next handover may happen, and whether the free hand's grip was
-- already squeezed last frame (only a fresh squeeze counts).
local handOverAt,freeGripWas=0,true
-- Taking a pinned tablet back: whether each hand's grip (0 left, 1 right) was squeezed last frame.
local pinGripWas={[0]=true,[1]=true}
-- RE-SEATING after taking a pinned tablet back (2026-12-17): when (clock) to attach it to the hand
-- again, soonest first. Its place on the hand is worked out once, as it is attached, from the hand
-- bone it hangs on against the controller; taken back from a desk or a wall the hand is still
-- pressed against something, the port's hand collision holds the bone off the controller, and the
-- tablet sat shifted in the hand (the user; handing it to the other hand and back, mid-air, set it
-- right). Attached again once the hand is clear, it sits where it should.
local resettle={}
-- Let go (letGoStep): where it was at that moment, put down there a moment later; or nil.
local letGoAt=nil

-- SamuraiOS's shell registry (Core.reds): which app the screen shows, and where it goes next.
local function shellRegistry()return Scripts.get('SamuraiOS.Core.SamuraiOSShellRegistry')end

-- THE LAST SCREEN (2026-12-23, the user: "you can leave it on the map page"). It comes out on the app it
-- was put away on (asked for four times a second while it is out: Core.reds BACK ON THE SAME SCREEN).
-- After a load or a new game start it comes out on HOME (the user, the same day): resetSession forgets it.
local screenAt,lastScreen=0,''
local function noteScreen()
    if clock<screenAt then return end
    screenAt=clock+.25
    local ok,id=pcall(function()local r=shellRegistry();return r and r:ScreenNow() or '-'end)
    if ok and type(id)=='string'and id~='-'then lastScreen=id end
end

-- What a closed tablet must not keep: a pending opening, lost tracking, the hand it was handed to.
local function forgetHold()
    queued=nil;trackingLost=nil;resettle={};restoreTo=nil;letGoAt=nil;kept=false
    letgo:bind(nil)
    VRPort.hold(nil);freeGripWas=true
end
local function close(reason)
    stateCache=nil
    forgetHold()
    session:close()
    if reason then session.status=reason;log(reason)end
end
-- THE STUCK-AFTER-LOAD FIX (2026-12-04). When the player unloads (a load, a death, quitting to
-- the menu) the tablet in the world is gone with it. Closing it the normal way then touched the
-- dead tablet, threw, and left the carrier, the sound and the input holding on to it, so every
-- later opening stopped at "Could not release tablet attachment". This forgets all of it,
-- each step guarded, without needing the old tablet.
local unloaded=false
local function resetSession(reason)
    forgetHold();menuReturn=false;comingBackUntil=nil;returningWas=false;comeBack=nil
    lastScreen=''
    carId=nil;carDone=false;carWant=nil   -- a load that ends at the wheel counts as getting in
    pcall(session.close,session)
    session:reset()
    pin.forget()
    carrier:forget()
    audio:reset()
    pcall(grip.release,grip)
    grip.active=false
    inputEntity=nil;configured={};lastError=nil
    pcall(function()local player=Game.GetPlayer();if player then player:SamuraiTabletInputState(false)end end)
    stateCache=nil
    log('session reset ('..reason..')')
end

-- ---- the rules: when the tablet may come out, and when it must go away

-- The hand that will hold the tablet (the right one in the port's left-handed mode): where it spawns.
-- The exact place on the hand comes later from the grip (carrier.lua attach).
local function pose(player)
    local hand=VRPort.offHand().index
    return H.pose(V.point(VRPort.VRPalmModelPos(hand)),VRPort.VRHandRawRot(hand),V.modelToWorld(player))
end
-- The weapon in one hand's slot (side 'Left' / 'Right': WeaponLeft / WeaponRight), named for the
-- log, or nil. Fists never count: the game keeps them in WeaponRight even in left-handed mode.
-- Used for the tablet's hand (inTheWay) and the hand it would be handed to (handOverStep).
local function weaponIn(player,side)
    local item=Game.GetTransactionSystem():GetItemInSlot(player,TweakDBID.new('AttachmentSlots.Weapon'..side))
    if not item then return nil end
    local id=item:GetItemID()
    if WeaponObject.IsOfType(id,gamedataItemType.Wea_Fists)then return nil end
    local ok,name=pcall(function()return TDBID.ToStringDEBUG(id.id)end)
    return (ok and name and name~='')and name or 'a weapon'
end
-- A WEAPON IN THE OTHER HAND (2026-12-16): any weapon may be out in the hand that doesn't hold
-- the tablet, so you can shoot with the map in your other hand. No weapon needs both hands in VR
-- (the user's rule): only the tablet's own hand matters.
-- inTheWay: a weapon in the tablet's own hand (its slot: WeaponLeft, or WeaponRight when the
-- tablet is in the right hand - the port puts a left-handed player's gun in WeaponLeft), named
-- for the log, or false. Taking the tablet out puts weapons away only then.
local function inTheWay(player)
    local weapon=weaponIn(player,VRPort.offHand().side)
    return weapon and weapon..', in the tablet hand' or false
end

-- handBusy: the tablet's hand is holding something else, by the VR port's own answers:
-- VRHandHolds(hand), the foregrip of the gun in the other hand (the port's two-hand grip) or an
-- object it picked up (port 0.3.0 reach.rs hand_holds); and the steering wheel or a bike's bars,
-- VRPort.onWheel (2026-12-17: VRHandHolds turned out not to cover the wheel, and on the bars the
-- tablet grip took d-pad presses as chords while the tablet was pinned). The tablet doesn't
-- come out then. False when the port can't say. Only while the tablet is away: once it is out,
-- the port counts the tablet itself as held, so VRHandHolds is true for its hand (first test,
-- 2026-12-16: the tablet put itself away the moment it came out).
-- The tablet hand can't take a gun's foregrip while it holds the tablet, so nothing is checked
-- then: the port's two-hand grip skips a hand whose fingers are posed with VRReloadFinger*, as
-- the tablet's grip is (port 0.3.0 two_hand.rs 891-899, and 839-841: the squeeze is spent). A rule
-- that put the tablet away on GetVRTwoHandActive (2026-12-16, removed the same day) never fired.
local function handBusy()
    local hand=VRPort.offHand().index
    local ok,holds=pcall(function()return Game.VRHandHolds(hand)end)
    return (ok and holds==true) or VRPort.onWheel(hand)
end
-- THE GUARD (2026-12-04): why the tablet may not come out now, "" = it may. Scenes of tier 3
-- or more, photo mode, braindance (SamuraiOS\TabletButton.reds SamuraiOSTabletButton.Blocked).
local function tabletButton()return Scripts.get('SamuraiOS.TabletButton.SamuraiOSTabletButton')end
local function blocked()
    local button=tabletButton()
    if not button then return '' end
    return button:Blocked() or ''
end
-- The kind of vehicle V is at the wheel of, seated (cars.lua), or nil.
local function atWheelOf()
    local ok,record=pcall(function()local b=tabletButton();return b and b:Driving() or ''end)
    return ok and cars.key(record) or nil
end

-- The VR port, checked once on the first frame with a player (vrport.lua): without it the
-- tablet stays off.
local portChecked,portMissing=false,false
local function checkPort()
    if portChecked then return not portMissing end
    portChecked=true
    local missing=VRPort.missing()
    if #missing>0 then
        portMissing=true
        log('VR port functions missing: '..table.concat(missing,', ')..' - tablet disabled')
    end
    return not portMissing
end
-- The game's own "a menu is up" flag, UI_System.IsInMenu (2026-12-14): the pause menu, the
-- inventory, the map, the journal. The VR port reads the same flag for its world map. It
-- replaces the port's shared slot 31, which Samurai's tablet read as "VR menu open" but which
-- is the port's in-vehicle flag (SharedSlots.hpp, every version since 0.1.2), so menus never
-- put the tablet away. Read ten times a second, and every change is logged: whether the
-- tablet's own screens count as a menu was not known when this was written.
local function inMenu()
    local ok,on=pcall(function()
        local defs=GetAllBlackboardDefs().UI_System
        return Game.GetBlackboardSystem():Get(defs):GetBool(defs.IsInMenu)
    end)
    if not ok then return nil end
    return on==true
end

-- ---- out and away (the tablet button, a menu closing)

-- right: the hand to take it out in (true right, false left), back where it was after a game menu
-- (menuReturnStep); nil: the port's off hand, whichever hand had it last time.
-- how: what keeps it in the hand (letgo.lua): 'grip', 'stay' or 'button' (the d-pad; also when nil).
local function toggle(right,how)
    if queued or session.phase~='closed'then close('Tablet put away');return true end
    lastError=nil   -- each time out, an error is logged again (M.update logs one only once in a row)
    local player=Game.GetPlayer();if not player or not player:IsAttached()then return false end
    if not checkPort()then return false end
    local why=blocked()
    if why~='' then log('Tablet not opened - '..why);return false end
    restoreTo=nil
    VRPort.hold(right)
    if handBusy()then
        log('Tablet not opened - the '..string.lower(VRPort.offHand().side)..' hand holds something')
        VRPort.hold(nil)
        return false
    end
    local off=VRPort.offHand()
    if not pose(player)then log(off.side..' hand tracking unavailable');return false end
    heldLefty=VRPort.leftHanded()
    letgo:bind(how or 'button')
    pcall(function()local r=shellRegistry();if r then r:StartOn(lastScreen)end end)
    log('Tablet taken out in the '..string.lower(off.side)..' hand'..(off.lefty and " (the VR port's left-handed mode)" or ''))
    -- A normal equipment request also puts away the cigarette. Never run the
    -- original Computer Anywhere workspot: VR keeps control of both hands.
    -- Only a weapon in the tablet's own hand (2026-12-16): the other hand keeps its weapon.
    local way=inTheWay(player)
    if way then
        local r=NewObject('EquipmentSystemWeaponManipulationRequest');r.owner=player
        r.requestType=EquipmentManipulationAction.UnequipAll;r.equipAnimType=gameEquipAnimationType.Default
        Scripts.get('EquipmentSystem'):QueueRequest(r)
        log('Putting weapons away for the tablet ('..way..')')
    end
    queued={at=clock+.35,expires=clock+3};session.status=way and 'Putting weapons away' or 'Taking it out';return true
end
-- Takes it out right at a pin in the vehicle V is in, without a hand: nothing is put away for it, and the hands may
-- hold the wheel or a gun. False when it can't.
local function openAtPin(player,was)
    if queued or session.phase~='closed'or not checkPort()then return false end
    local why=blocked()
    if why~='' then log('Tablet not opened - '..why);return false end
    local at=pin.transform(player,was)
    if not at then return false end
    forgetHold()
    heldLefty=VRPort.leftHanded()
    pcall(function()local r=shellRegistry();if r then r:StartOn(lastScreen)end end)
    was.straight=true;restoreTo=was
    if not session:toggle(at)then restoreTo=nil;log('Tablet not opened - '..tostring(session.status));return false end
    return true
end

-- ---- THE CAR KEEPS IT (above)

-- It has just been pinned: at the wheel, the vehicle keeps that spot.
local function carKeeps(object)
    if options.get('car')~=true then return end
    local key=atWheelOf()
    local was=key and pin.remember(object)
    if was and was.pin=='vehicle'then kept=cars.save(key,was.spotPos,was.spotRot)end
end
-- V put it away: at the wheel, the vehicle's spot is forgotten.
local function carForgets()
    if options.get('car')~=true then return end
    local key=atWheelOf()
    if key then cars.forget(key)end
end
-- Ten times a second, whether it is out or not.
local function carStep(player)
    if clock<carAt then return end
    carAt=clock+.1
    local vehicle=player:GetMountedVehicle()
    local id=vehicle and tostring(vehicle:GetEntityID().hash) or nil
    if id~=carId then carId=id;carDone=false;carWant=nil end
    if id and not carDone then
        local key=atWheelOf()
        if not key then return end   -- still getting in, or a passenger
        carDone=true
        local pos,rot
        if options.get('car')==true then pos,rot=cars.get(key)end
        log('at the wheel of '..key..(pos and ': it comes out where it was' or ': no spot for the tablet'))
        if pos then carWant={pin='vehicle',vehicle=id,spotPos=pos,spotRot=rot,kept=true};carUntil=clock+10 end
    end
    if not carWant then return end
    if clock>carUntil then carWant=nil;log('it stays away: '..blocked());return end
    if blocked()~=''then return end
    local was=carWant
    carWant=nil
    if session.phase=='closed'then
        queued=nil
        openAtPin(player,was)
        return
    end
    -- Out already: in a hand, on its way there, or set down somewhere. It goes there from where it is.
    local object=session.phase=='open' and entity(session.id) or nil
    if pin.active()then
        local now=object and pin.remember(object)
        if now and now.vehicle==id then return end   -- pinned in here already (V was a passenger)
        pin.release(object,'V is driving')
    end
    letGoAt=nil;resettle={};letgo:bind(nil)
    was.straight=true;restoreTo=was
end

-- ---- handing it over

-- HANDING IT OVER (2026-12-15, a prototype): squeezing the free hand's grip with that hand at the
-- tablet's edge moves the tablet into it (handOverStep). A fresh squeeze only: a grip already held
-- when the hand gets there doesn't count. After a handover the next one waits HANDOVER_COOLDOWN.
-- Where the palm must be, measured from the middle of the screen's glass (32.5 x 18.3 cm, 38 x 27
-- with the frame: glass.lua) along its width, its height and out from it:
--   * level with the screen: no more than GRAB_OUT in front of or behind the glass. A hand on
--     its way to tap is further out (second test: making a fist before reaching out to tap
--     took the tablet, with a 30 cm reach from the tablet's centre, the first rule);
--   * at the rim: past GRAB_INNER_X along the width or GRAB_INNER_Y along the height (the glass
--     reaches 16.3 and 9.1 cm, the frame 19 and 13.6), but within GRAB_OUTER_X and GRAB_OUTER_Y.
--     (2026-12-22: the middle was taken 3.8 cm too low, so a hand at the TOP edge was out of reach at
--     .18; .22 up and down from the true middle reaches as far below as before, and as far above.)
-- Every squeeze within 40 cm of the glass is logged with the three numbers, for tuning.
local HANDOVER_COOLDOWN=1
local GRAB_OUT,GRAB_INNER_X,GRAB_INNER_Y,GRAB_OUTER_X,GRAB_OUTER_Y=.06,.09,.05,.28,.22
-- A PINNED tablet's rim is wider (2026-12-17): on a desk or a wall the hand meets the surface before
-- it is level with the glass, and in a vehicle the cabin is in the way: the user's squeezes at a
-- pinned tablet were mostly refused as "not level with the screen", the palm 9-22 cm out. So the
-- palm may be up to 15 cm out, a little further in from the edges, and a little further beyond
-- them. A hand reaching to tap doesn't squeeze its grip, so this doesn't take it from a tap.
local PIN_OUT,PIN_INNER_X,PIN_INNER_Y,PIN_OUTER_X,PIN_OUTER_Y=.15,.07,.04,.33,.27
-- The palm (world) relative to the middle of the tablet's glass: across, up, out (metres), or nil.
local function fromGlass(object,palm)
    local mid,x,y,z=glass(object)
    if not mid then return nil end
    local d=V.sub(palm,mid)
    -- The picture's up is the mesh's -y; the glass faces +z.
    return V.dot(d,x),-V.dot(d,y),V.dot(d,z)
end

-- ---- the steps of update(), in the order it runs them (see HOW THIS FILE RUNS above)

local function returningStep(player)
    if comingBackUntil and (session.phase=='open' or clock>comingBackUntil)then comingBackUntil=nil end
    local returning=menuReturn or comingBackUntil~=nil
    if returning~=returningWas and player.SamuraiTabletReturning then
        player:SamuraiTabletReturning(returning);returningWas=returning
    end
end

-- Put away while the menu is up, so it is not in front of it, and brought back after
-- (first test: the pause menu ended a call's tablet, and the reply choices then on the
-- HUD took the d-pad, so the tablet button could not bring it back).
local function menuStep()
    if clock<menuAt then return false end
    menuAt=clock+.1
    local on=inMenu()
    if on~=menuWas then
        log(string.format('game menu flag: %s (tablet %s)',on==nil and 'unreadable' or (on and 'on' or 'off'),queued and 'coming out' or session.phase))
        menuWas=on
    end
    if on and (queued or session.phase~='closed')then
        menuReturn=true
        local object=session.phase=='open' and entity(session.id) or nil
        local was={right=VRPort.offHand().lefty,pinned=object and pin.remember(object) or straight() and restoreTo or nil,how=letgo.how}
        if was.pinned and kept then was.pinned.kept=true end
        close('Tablet put away - game menu opened (it comes back when the menu closes)')
        comeBack=was
        return true
    end
    return false
end

-- The menu is closed and the game runs again: the tablet comes back, on the screen it had
-- (SamuraiOS keeps it, a call included). toggle logs why if it cannot.
local function menuReturnStep()
    if not (menuReturn and menuWas==false)then return end
    menuReturn=false
    local back=comeBack
    comeBack=nil
    if not queued and session.phase=='closed'then
        log('Tablet coming back - game menu closed')
        -- Pinned in a vehicle, it comes back right there: the hands may be on the wheel by now.
        if back and back.pinned and openAtPin(Game.GetPlayer(),back.pinned)then
            letgo:bind(back.how=='button' and 'button' or 'stay')
            comingBackUntil=clock+3
            return
        end
        -- In the hand it was in; a pinned one comes out in the off hand and is pinned again.
        local hand=nil
        if back and not back.pinned then hand=back.right end
        -- Held by the grip before: the hand may have opened meanwhile, so it stays until it squeezes again.
        if toggle(hand,back and back.how~='button' and 'stay' or 'button')then
            comingBackUntil=clock+3
            restoreTo=back and back.pinned or nil
        end
    end
end

-- The guard, twice a second while the tablet is out or coming out: a scene, photo mode or a
-- braindance puts it away.
local function guardStep()
    if not (queued or session.phase~='closed') or clock<guardAt then return false end
    guardAt=clock+.5
    local why=blocked()
    if why~='' then close('Tablet put away - '..why);return true end
    return false
end

-- Taking it out: it spawns once a weapon in its hand is away, or gives up after 3 s.
local function takeOutStep(player)
    if not queued then return false end
    if clock>queued.expires then close('Could not free hands or track tablet');return true end
    if clock>=queued.at and not inTheWay(player)then
        local t=pose(player)
        if t then queued=nil;session:toggle(t)end
    end
    return false
end

-- Hands needed (a weapon in its hand): ten times a second is enough (2026-12-04; it was every
-- frame, five game calls). The reason is logged (2026-12-05: three put-aways in a playtest
-- could not be told apart). Driving was a reason too, until pinning came (2026-12-17).
local function handsStep(player)
    if clock<handsAt then return false end
    handsAt=clock+.1
    -- Pinned, no hand holds it: a weapon in either hand is fine (2026-12-17: drawing a gun in the
    -- right hand put away a tablet the right hand had pinned in the car - it still counted as
    -- "the tablet hand"). Taking it back into a hand with a weapon is refused (unpinStep).
    if pin.active()or straight()then return false end
    local weapon=inTheWay(player)
    if weapon then close('Tablet put away - hands needed (weapon: '..weapon..')');return true end
    return false
end

-- Once it is out, it goes to the pin it was asked to go to. True when it had to be put away instead.
local function restoreStep(player)
    local object=restoreTo and session.phase=='open' and entity(session.id) or nil
    if not object then return false end
    local was=restoreTo
    restoreTo=nil
    local ok,done=pcall(pin.restore,object,player,carrier,clock,was)
    if ok and done then
        kept=was.kept==true
        pinGripWas={[0]=true,[1]=true}   -- a grip squeezed already doesn't take it back
        return false
    end
    if not ok then log('pin: '..tostring(done))end
    -- It never was in a hand (openAtPin): there is none for it to stay in.
    if was.straight and letgo.how==nil then close('Tablet put away - it could not go to its place in the vehicle');return true end
    return false
end

-- Keeping it on the hand: the port's left-handed mode switched while it is out (it is on the
-- wrong hand), or the hand's tracking has been gone for half a second, puts it away.
local function holdStep(player)
    if VRPort.leftHanded()~=heldLefty then close("Tablet put away - the VR port's left-handed mode changed");return true end
    -- Pinned (pin.lua): no hand holds it, so its tracking doesn't matter. Leaving the
    -- vehicle puts it away and takes it out again, fresh, in the port's off hand. (2026-12-17,
    -- second drive: moving the pinned tablet back onto the hand it was last in left it sitting in
    -- the car, though the port took the attach; that hand stayed in the tablet's finger pose, and
    -- the tablet button was that hand's grip, so the usual one did nothing. A fresh take-out lands
    -- in the hand every time, lets go of the finger pose and gives the button back.)
    -- Walking away from a set-down tablet (pin.lua WALK_AWAY) just puts it away.
    -- Back from a game menu: pinned again where it was, once it is out (BACK WHERE IT WAS).
    if restoreStep(player)then return true end
    if straight()then return false end   -- on its way to a pin: no hand to follow
    if pin.active()then
        local object=entity(session.id)
        if not object then return false end
        local why,back=pin.step(object,player,clock)
        if why then
            -- Held by the grip (Mod Settings): no hand is squeezing it now, so it just goes home.
            local how=letgo.how
            -- One the vehicle keeps goes home too (THE CAR KEEPS IT).
            back=back and not kept and (how=='button' or options.get('toggle')==true)
            pin.release(object,why)
            close('Tablet put away - '..why..(back and ' (it comes out again in the hand)' or ''))
            if back then toggle(nil,how)end
            return true
        end
        return false
    end
    local tracked=V.point(VRPort.VRPalmModelPos(VRPort.offHand().index))
    if not tracked then
        trackingLost=trackingLost or clock
        if clock-trackingLost>.5 then close('Tablet closed - tracking lost');return true end
        return false
    end
    trackingLost=nil
    local object=entity(session.id)
    if object and session.phase=='open' then
        if resettle[1] and clock>=resettle[1] then
            table.remove(resettle,1)
            carrier:release(object)   -- attached again just below, from the hand as it is now
            if #resettle==0 then log('Tablet re-seated in the hand after taking it back')end
        end
        local bound,reason=carrier:bind(object,player,gripName)
        if not bound then error(reason)end
    end
    return false
end

-- LETTING GO (2026-12-23, the user's plan; letgo.lua says when). Where the hand lets go decides:
--   at the shoulder      it goes back in its pocket, with either hand (pocket.lua)
--   in a vehicle         it stays right there, pinned to the vehicle
--   at a desk or a wall  it is set down on it (pin.lua, as grip + d-pad up does)
--   anywhere else        it goes home after a second, unless the hand squeezes again
-- Where it is, is read the moment the hand opens; the hand is on its way elsewhere a moment later.
local function letGoStep()
    if pin.active()then return false end
    local hand=VRPort.offHand()
    local event=letgo:step(clock,VRPort.slot(hand.grip)>.5,options.get('toggle')==true)
    if not event then return false end
    local object=session.phase=='open' and entity(session.id) or nil
    local player=Game.GetPlayer()
    if event=='open' or event=='tap'then
        letGoAt=nil
        local ok,place,_,pitch=pcall(pocket.place,hand)
        if not ok then log('the shoulder: '..tostring(place));place=nil end
        local where=place and pocket.describe(place,pitch) or 'the hand\'s place is not known'
        local back=place and pocket.near(place,pocket.PUT_BACK)
        local missed=not back and event=='open' and place and player:GetMountedVehicle() and pocket.missed(place)
        if back or missed then
            carForgets()
            close(string.format('Tablet put away - the %s hand let go %s (%s)',string.lower(hand.side),
                back and 'at the shoulder' or 'near the shoulder or behind the head, in a vehicle',where))
            haptics.play(haptics.GRAB,hand)
            return true
        end
        if event=='tap'then return false end
        if object then
            local why
            letGoAt,why=pin.plan(object,player)
            log(string.format('%s hand let go: %s (%s)',hand.side,letGoAt and 'it stays here' or 'it goes home soon, '..tostring(why),where))
        end
    elseif event=='kept'then
        letGoAt=nil
        log(hand.side..' hand squeezed again: still held')
    elseif event=='settled'then
        local plan=letGoAt
        letGoAt=nil
        if inMenu()then return false end   -- it wasn't the hand: menuStep puts the tablet away next
        if plan and object and pin.apply(object,player,carrier,clock,plan)then haptics.play(haptics.TICK,hand);carKeeps(object)end
    elseif event=='late'then
        close('Tablet put away - let go')
        haptics.play(haptics.TICK,hand)
        return true
    end
    return false
end
-- A hand has taken it (from the other hand, or from where it was pinned) with a squeeze that is still going on.
local function takenByGrip()
    letGoAt=nil;kept=false
    letgo:bind(letgo.how=='button' and 'button' or 'grip')
end

-- Where a palm is against the glass, if it is at the rim, level with the screen: true, and the
-- log's description of where; else false (and why, when the palm was within 40 cm).
-- wide: the pinned tablet's wider rim (PIN_*).
local function atRim(object,player,hand,wide)
    local toWorld=V.modelToWorld(player)
    local palm=V.point(VRPort.VRPalmModelPos(hand.index))
    local w=toWorld and palm and toWorld(palm)
    local across,up,out
    if object and w then across,up,out=fromGlass(object,w)end
    if not across then return false end
    local maxOut,inX,inY,outX,outY=GRAB_OUT,GRAB_INNER_X,GRAB_INNER_Y,GRAB_OUTER_X,GRAB_OUTER_Y
    if wide then maxOut,inX,inY,outX,outY=PIN_OUT,PIN_INNER_X,PIN_INNER_Y,PIN_OUTER_X,PIN_OUTER_Y end
    local ax,ay,ao=math.abs(across),math.abs(up),math.abs(out)
    local where=string.format('across %.0f, up %.0f, out %.0f cm from the glass\'s middle',across*100,up*100,out*100)
    local rim=(ax>=inX or ay>=inY) and ax<=outX and ay<=outY
    if rim and ao<=maxOut then return true,where end
    if V.length({across,up,out})<.40 then
        return false,where..': '..(ao>maxOut and 'not level with the screen' or 'not at its rim')
    end
    return false
end

-- Taking a pinned tablet back (pin.lua): a fresh squeeze of either hand's grip at its
-- rim puts it in that hand. Any edge for now; the log says which side ("across" below 0 is the
-- picture's RIGHT: the right hand's hand-overs log about -20, the left hand's about +20).
-- Not a squeeze that grabs the wheel or a bike's bars (2026-12-17: on the bike, pinned by the
-- bars, the right hand closing on its grip took the tablet back a second after the pin): a
-- squeeze at the rim waits TAKE_WAIT, and is dropped if the port says that hand took the wheel
-- (VRPort.onWheel) or the grip let go meanwhile.
local TAKE_WAIT=.15
local taking=nil   -- {hand, at, where}: a squeeze at the rim waiting to count
local function unpinStep(player)
    local object=entity(session.id)
    if taking then
        local hand=taking.hand
        if VRPort.onWheel(hand.index)then
            log(string.format('%s grip at the pinned tablet, not taken: it took the wheel or the bars',hand.side))
            taking=nil
        elseif VRPort.slot(hand.grip)<=.5 then
            taking=nil
        elseif clock-taking.at>=TAKE_WAIT and object then
            pin.release(object,string.format('taken back by the %s hand (its palm %s)',string.lower(hand.side),taking.where))
            VRPort.hold(hand.lefty)
            takenByGrip()
            freeGripWas=true;handOverAt=clock+HANDOVER_COOLDOWN
            haptics.play(haptics.GRAB,hand)
            taking=nil
            resettle={clock+.5,clock+1.2}   -- once the hand is clear of the surface (RE-SEATING)
            return
        end
    end
    for _,hand in ipairs({VRPort.offHand(),VRPort.freeHand()})do
        local squeezed=VRPort.slot(hand.grip)>.5
        local was=pinGripWas[hand.index]
        pinGripWas[hand.index]=squeezed
        if squeezed and not was and object and not taking then
            local rim,where=atRim(object,player,hand,true)   -- pinned: the wider rim
            if rim and weaponIn(player,hand.side)then
                log(string.format('%s grip at the pinned tablet, not taken: that hand holds a weapon',hand.side))
            elseif rim then
                taking={hand=hand,at=clock,where=where}
            elseif where then
                log(string.format('%s grip squeezed near the pinned tablet, not taken (%s)',hand.side,where))
            end
        end
    end
end

-- Handing it over: a fresh squeeze of the free hand's grip with that hand at the tablet.
local function handOverStep(player)
    if pin.active()then unpinStep(player);return end
    local free=VRPort.freeHand()
    local squeezed=VRPort.slot(free.grip)>.5
    if squeezed and not freeGripWas and clock>=handOverAt then
        local rim,where=atRim(entity(session.id),player,free)
        -- Not into a hand holding a weapon (2026-12-16).
        if rim and weaponIn(player,free.side)then
            log(string.format('%s grip at the tablet, not taken: that hand holds a weapon',free.side))
        elseif rim then
            VRPort.hold(free.lefty)
            takenByGrip()
            handOverAt=clock+HANDOVER_COOLDOWN
            squeezed=true   -- the hand that let go must squeeze afresh to take it back
            log(string.format('Tablet handed to the %s hand (its palm %s)',string.lower(free.side),where))
            haptics.play(haptics.GRAB,free)
        elseif where then
            log(string.format('%s grip squeezed, not taken (%s)',free.side,where))
        end
    end
    freeGripWas=squeezed
end

-- While it is open: the finger pose, the input flag SamuraiOS reads, the browser fit, and the
-- screen's own request to close (the PC's power button).
local function openStep(player)
    -- Pinned, no hand holds it: the hand that did is let go of (the port won't let a posed hand
    -- take the wheel).
    if pin.active()then grip:release()else grip:tick(grips.grips[gripName].fingers)end
    if player.SamuraiTabletInputState then player:SamuraiTabletInputState(inputEntity~=nil)end
    noteScreen()
    local object=entity(session.id)
    if object and object.SamuraiBrowserMeasure and clock>=browserFitAt then
        browserFitAt=clock+.25
        local measured=object:SamuraiBrowserMeasure()
        local fit=BrowserFit.compute(measured)
        if fit then object:SamuraiBrowserApplyFit(fit.scale,fit.inset)end
    end
    if object and object:SamuraiPCShouldClose()then carForgets();close('Tablet closed')end
end

local function update(dt)
    dt=math.max(0,math.min(dt or .016,.1));clock=clock+dt
    audio:update(dt)
    local player=Game.GetPlayer()
    if not player or not player:IsAttached()then
        -- Once per unload (the OnDetach observer usually got there first).
        if not unloaded then unloaded=true;resetSession('player unloaded')end
        return
    end
    unloaded=false
    if not checkPort()then return end
    -- The grip style picked in Mod Settings: in the hand, holdStep attaches the tablet again at its
    -- place, and openStep's fingers follow, the same frame.
    local picked=grips.name(options.get('grip'))
    if picked~=gripName then gripName=picked;log('grip: '..gripName)end
    returningStep(player)
    if menuStep()then return end
    if Game.GetSystemRequestsHandler():IsGamePaused()then return end
    menuReturnStep()
    if guardStep()then return end
    -- Guarded: trouble here must not keep the tablet from working.
    local okCar,errCar=pcall(carStep,player)
    if not okCar and carError~=tostring(errCar)then carError=tostring(errCar);log('the car: '..carError)end
    if takeOutStep(player)then return end
    if session.phase~='closed'then
        if handsStep(player)then return end
        if holdStep(player)then return end
    end
    if (queued or session.phase~='closed') and letGoStep()then return end
    session:update(dt)
    if straight() and restoreStep(player)then return end   -- the frame it is out, before a hand is posed for it
    if session.phase=='open'then
        handOverStep(player)
        openStep(player)
    end
end

local M={}
function M.init()
    Observe('PlayerPuppet','OnDetach',function()
        if not unloaded then unloaded=true;pcall(resetSession,'player detached')end
    end)
end
-- Every frame.
function M.update(dt)
    stateCache=nil
    local ok,err=pcall(update,dt)
    stateCache=nil
    if not ok then
        pcall(close);if lastError~=tostring(err)then lastError=tostring(err);log(lastError)end
    end
end
-- The player takes it out (not: it comes back after a menu or a ride): a call ringing for V is
-- answered with it, unless Mod Settings says not to (2026-12-23). Now, not once the screen is up:
-- a quest may let a call ring for only 6 s.
local function takeOutByHand(how)
    local r=toggle(nil,how)
    if r and options.get('answer')==true then
        local ok,err=pcall(function()
            local watch=Scripts.get('SamuraiOS.Call.SamuraiOSCallWatch')
            if watch then watch:AnswerRinging()end
        end)
        if not ok then log('answering the call: '..tostring(err))end
    end
    return r
end
function M.toggle()
    stateCache=nil
    local r
    if queued or session.phase~='closed'then carForgets();r=toggle()else r=takeOutByHand()end
    stateCache=nil
    return r
end
-- Taken out at the shoulder with the grip (os\shoulder.lua). Pinned somewhere, it is fetched from there.
function M.takeOut()
    stateCache=nil
    if pin.active()then close('Tablet fetched from where it was pinned')end
    local r=not queued and session.phase=='closed' and takeOutByHand('grip')
    stateCache=nil
    return r==true
end
-- A d-pad shortcut used the grip squeezed now: that squeeze doesn't let go of the tablet as well.
function M.gripUsed()letgo:used()end
-- Grip + d-pad up (os\tablet_button.lua): pinning (pin.lua). A tablet still coming
-- out counts as away.
function M.pin()
    stateCache=nil
    local player=Game.GetPlayer()
    if not player or not player:IsAttached()then return end
    local object=session.phase=='open' and entity(session.id) or nil
    local before=pin.active()
    local ok,err=pcall(pin.press,object,player,carrier,clock)
    if not ok then log('pin: '..tostring(err))end
    if object and not before and pin.active()then carKeeps(object)end
    pinGripWas={[0]=true,[1]=true}   -- the grip of grip + up is held now: only a fresh squeeze takes it back
    taking=nil
    stateCache=nil
end
-- A weapon in this hand (VRPort.offHand() or freeHand()), named for the log, or nil: os\shoulder.lua.
function M.weaponInHand(hand)
    local player=Game.GetPlayer()
    return player and weaponIn(player,hand.side) or nil
end
-- THE OFF HAND IS BUSY (2026-12-16): with the tablet away, when the off hand holds something -
-- the weapon's foregrip in the port's two-hand grip, or an object it picked up - its grip + d-pad
-- must not take the tablet out (os\tablet_button.lua then reports the grip as not held, so the
-- press goes to the game as usual). The VR port's own answer, VRHandHolds(hand): true while that
-- hand is the two-hand grip's support hand, holds a physics object or a grabbed body, or is on
-- the steering wheel (port 0.3.0 reach.rs hand_holds; its Reload mod reads GetVRTwoHandActive
-- the same way). With the tablet out the off hand is holding it, so this doesn't apply. Read at
-- most ten times a second; every change is logged. (The first version measured the two palms'
-- distance instead, before VRHandHolds was found.)
local busyAt,busyWas=0,false
function M.offHandBusy()
    if clock<busyAt then return busyWas end
    busyAt=clock+.1
    local on=false
    -- (Pinned, the tablet button reads both grips and the wheel itself: os\tablet_button.lua.)
    if not queued and session.phase=='closed' then on=handBusy()end
    if on~=busyWas then
        busyWas=on
        log(on and 'Tablet button off: the off hand holds something (the gun\'s foregrip, an object, the wheel or the bars)'
            or 'Tablet button on again: the off hand is free')
    end
    return on
end
-- The tablet's state, for SamuraiOS (os\tablet_button.lua, panel.lua, touch.lua). Read it,
-- do not change it: it is shared until the next change.
function M.state()
    if not stateCache then
        local out=queued~=nil or session.phase~='closed'
        -- byGrip: the holding hand's grip is what keeps it there, so it can't be a shortcut's as well.
        stateCache={phase=session.phase,status=session.status,id=session.id,heldLeft=out,pinned=pin.active(),
            byGrip=out and not pin.active() and letgo.how~='button' and options.get('toggle')~=true}
    end
    return stateCache
end
SamuraiTabletInstance=M
return M
