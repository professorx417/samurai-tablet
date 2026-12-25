-- SamuraiOS panel: a small floating hologram panel that hangs just below the tablet's
-- screen and moves with it, showing the dialogue reply choices while you talk on the tablet.
--
-- The panel is SamuraiOS's own entity, samuraios\panel\panel.ent (SamuraiTablet.archive): the
-- game's transparent hologram plane, as on its holo signs, with a world UI on it.
--
-- PLACEMENT, measured, not guessed. The tablet's screen is its world UI component
-- "terminalui" (handheld_tablet.ent): its centre is the screen's centre, its local X runs
-- across the screen, Y up it, and Z out of it (the component's face vector is 0,0,1).
-- Every frame this reads where that component is in the world, puts the panel's centre
-- OFFSET from it in the screen's own directions, and lines the panel up with the screen:
-- the hologram plane's width (its X) along the screen's X, its height (its Z) along the
-- screen's Y, its face (its Y) along the screen's Z. TURN is an extra turn on top.
-- The panel rides on whatever carries the tablet (WHAT CARRIES IT, in M.tick): the hand, or
-- a pinned tablet's vehicle slot; the per-frame update only keeps it lined up with the screen.
--
-- Spawned when the tablet is out (its state().phase == 'open'), despawned when it goes
-- away. Redscript draws on it (SamuraiOS.Panel.SamuraiOSPanelSystem:Draw, Panel.reds).

local M = {}
local Tablet = require('modules/tablet/tablet')   -- the tablet's state (phase, id)
local Glass = require('modules/tablet/glass')
local VRPort = require('modules/tablet/vrport')   -- the port's attach / detach
local Pin = require('modules/tablet/pin')         -- what a pinned tablet hangs on (WHAT CARRIES IT)
local V = require('modules/tablet/space')
local Scripts = require('modules/scripts')

local PANEL = [[samuraios\panel\panel.ent]]
local DRAW_SYSTEM = 'SamuraiOS.Panel.SamuraiOSPanelSystem'
-- panel.ent's visualScale on the hologram mesh: width and depth 0.06 (kept equal: the
-- mesh's built-in slant is between those two), height 0.12 -> a 30 x 18 cm panel.
local SCALE_X, SCALE_Z = 0.06, 0.12

-- Metres from the screen's centre, in the screen's directions: x right, y up, z out of it.
-- The tablet's bottom edge is 13.7 cm below the glass's middle (tablet_large.mesh's box), and the
-- replies start 1.1 cm below the panel's top (Panel.reds, Fit's padding), the panel being 18 cm tall.
-- y -0.2211 starts them 14.2 cm down, 0.5 cm under the tablet. (2026-12-24: they started 2.7 cm
-- under it, hard to see on a tablet pinned in a car, the user.)
M.OFFSET = { x = -0.0019, y = -0.2211, z = -0.0031 }
-- Corrections, 0 or 1: spin = turn 180 degrees in its own plane, flip = face the other way.
M.TURN = { spin = 0, flip = 1 }   -- flip 1: confirmed in game (2026-11-24)

local function log(text) print('[SamuraiOS] panel: ' .. text) end
-- CNames made once each (several are needed every frame while the panel is placed).
local names = {}
local function name(text)
    local n = names[text]
    if not n then n = CName.new(text); names[text] = n end
    return n
end

-- LIVE TUNING (debug only, settings.json "debug"): if panel_tune.txt exists in this folder,
-- its values replace OFFSET / TURN, re-read twice a second. One value per line: x, y, z
-- (metres), spin, flip (0 or 1), as above.
local tune = { text = nil, t = 0 }
local function readTune(dt)
    if not SamuraiTabletDebug then return end
    tune.t = tune.t + (tonumber(dt) or 0)
    if tune.t < 0.5 then return end
    tune.t = 0
    local f = io.open('panel_tune.txt', 'r')
    if not f then return end
    local text = f:read('*a') or ''
    f:close()
    if text == tune.text then return end
    tune.text = text
    for key, value in text:gmatch('(%a+)%s*=%s*(-?[%d%.]+)') do
        value = tonumber(value)
        if value then
            if M.OFFSET[key] ~= nil then M.OFFSET[key] = value end
            if M.TURN[key] ~= nil then M.TURN[key] = value end
        end
    end
    log(string.format('tuning: offset (%.3f, %.3f, %.3f), spin %d flip %d',
        M.OFFSET.x, M.OFFSET.y, M.OFFSET.z, M.TURN.spin, M.TURN.flip))
end

-- ---- the panel

local p = { id = nil, entity = nil, attached = false, shown = false, waited = 0 }

-- Shows or hides the panel (its plane and its UI).
local function setShown(entity, shown)
    for _, part in ipairs({ 'screen', 'ui' }) do
        local c = entity:FindComponentByName(name(part))
        if c then c:Toggle(shown) end
    end
end

-- The game's choice list may be on the panel (Panel.reds moves it there): it must go back
-- to the HUD before the panel's UI is switched off or removed, or it would go with it.
local function giveBack(reason)
    local system = Scripts.get(DRAW_SYSTEM)
    if system then pcall(function() system:GiveBack(reason) end) end
end

-- Given up before they arrived in the world (the tablet went away again at once): removed when they do.
local late = {}
local function removeLate()
    for i = #late, 1, -1 do
        local entity = Game.FindEntityByID(late[i])
        if entity then
            exEntitySpawner.Despawn(entity)
            table.remove(late, i)
            log('a late one removed')
        end
    end
end

local function despawn(reason)
    giveBack('panel removed: ' .. reason)
    if p.id then
        local entity = Game.FindEntityByID(p.id)
        if entity then
            pcall(VRPort.VRDetachFromSlot, entity)
            exEntitySpawner.Despawn(entity)
        elseif not p.entity then
            late[#late + 1] = p.id
        end
        log('removed (' .. reason .. ')')
    end
    p = { id = nil, entity = nil, attached = false, shown = false, waited = 0 }
end

local function place(tablet)
    -- The screen, from the tablet's rendered mesh ("computer"): its glass (glass.lua), facing +z,
    -- picture up along -y.
    -- (The screen UI component "terminalui" claims the same frame, but the panel looked
    -- tilted while lined up with it exactly; the mesh is the reference.)
    local mid, sx, sy, sz = Glass.of(tablet)
    if not mid then return false end

    -- Where the panel goes, in the world: OFFSET in the screen's directions.
    -- (OFFSET y is up the screen, which is the component's -y.)
    local centre = V.add(mid, V.add(V.mul(sx, M.OFFSET.x), V.add(V.mul(sy, -M.OFFSET.y), V.mul(sz, M.OFFSET.z))))
    -- How it is turned, as three explicit axes (no angles: combined angle turns were what
    -- made the tuning unpredictable). Found in game: the screen component's y runs DOWN
    -- the screen, and the hologram shows on the side its -y faces. So the plane's height
    -- (its z) goes along -screen y, its face (y) along -screen z, its width (x) along
    -- -screen x (which keeps the three a proper rotation). SPIN turns it 180 degrees in its
    -- own plane, FLIP turns it round to face the other way; both only for corrections.
    local ax, ay, az = V.mul(sx, -1), V.mul(sz, -1), V.mul(sy, -1)
    if M.TURN.spin ~= 0 then ax, az = V.mul(ax, -1), V.mul(az, -1) end
    if M.TURN.flip ~= 0 then ax, ay = V.mul(ax, -1), V.mul(ay, -1) end
    local worldRot = V.quat(ax, ay, az)
    -- The hologram quad is not quite flat in its own frame: across its 5 m width it slants
    -- 0.0641 m along its y (mesh geometry), 0.73 degrees about its z. Turn it back by that.
    local slant = -math.atan(0.0641 / 5) / 2
    worldRot = V.qmul(worldRot, Quaternion.new(0, 0, math.sin(slant), math.cos(slant)))
    -- The hologram mesh's pivot is its bottom-right corner, not its centre (its bounding
    -- box runs x -5..0, z 0..1.5 m; the entity scales it by 0.06): the visible centre is
    -- at (-0.15, 0, 0.045) from the pivot in the plane's own axes. Place the pivot so the
    -- centre lands where it should.
    centre = V.sub(centre, V.rotate(worldRot, { -2.5 * SCALE_X, 0, 0.75 * SCALE_Z }))

    -- Into the plane's local transform, measured: the plane's parent frame is worked out
    -- from where the plane actually is in the world now (its local-to-world matrix) and
    -- the local transform it has now. (The entity's own reported pose cannot be used:
    -- attached, it is not kept up to date, which left the panel off by however far the
    -- hand had turned since it spawned.)
    local mesh = p.entity:FindComponentByName(name('screen'))
    if not mesh then return false end
    local at, turn = V.matrixPose(mesh:GetLocalToWorld())
    if not at then return false end
    local lp, lq = mesh:GetLocalPosition(), mesh:GetLocalOrientation()
    local parentQ = V.qmul(turn, V.conj(lq))
    local parentP = V.sub(at, V.rotate(parentQ, V.vec(lp)))
    local invParent = V.conj(parentQ)
    local localPos = V.rotate(invParent, V.sub(centre, parentP))
    local localRot = V.qmul(invParent, worldRot)
    for _, part in ipairs({ 'screen', 'ui' }) do
        local c = p.entity:FindComponentByName(name(part))
        if c then c:SetLocalTransform(Vector4.new(localPos[1], localPos[2], localPos[3], 1), localRot) end
    end
    return true
end

function M.tick(dt)
    p.dt = tonumber(dt) or 0
    readTune(dt)
    if #late > 0 then
        if Game.GetPlayer() then removeLate() else late = {} end   -- (a load takes them along)
    end
    local state = Tablet.state()
    local open = state and state.phase == 'open' and state.id ~= nil
    if not open then
        if p.id then despawn('tablet away') end
        return
    end
    local tabletEntity = Game.FindEntityByID(state.id)
    if not tabletEntity then return end

    if not p.id then
        p.id = exEntitySpawner.Spawn(PANEL, tabletEntity:GetWorldTransform(), '')
        log('spawning')
        return
    end
    if not p.entity then
        p.entity = Game.FindEntityByID(p.id)
        if not p.entity then
            p.waited = p.waited + 1
            if p.waited == 300 then log('still not spawned after 300 frames (is SamuraiTablet.archive installed?)') end
            return
        end
        setShown(p.entity, false)   -- hidden until there is something to show
        p.shown = false
        local drawer = Scripts.get(DRAW_SYSTEM)
        if drawer then drawer:Forget() end
        log('spawned')
    end
    -- WHAT CARRIES IT: what carries the tablet. The hand holding it (the right one in the VR
    -- port's left-handed mode, 2026-12-14, or the one it was handed to, 2026-12-15); pinned in a
    -- vehicle, the vehicle slot the tablet hangs on (2026-12-17: it stayed on the last hand, so a
    -- turn of that wrist swung it off the pinned tablet before place put it back); set down on a
    -- surface, nothing (it stays put beside the tablet). Where it sits is set from the tablet's
    -- screen every frame (place), whatever carries it.
    local anchor = state.pinned and Pin.anchor() or nil
    local want
    if anchor then want = 'vehicle ' .. anchor.key
    elseif state.pinned then want = 'nothing'
    else want = VRPort.offHand().side .. ' hand' end
    if p.attached and p.carrier ~= want then
        pcall(VRPort.VRDetachFromSlot, p.entity)
        p.attached = false
    end
    if not p.attached then
        if anchor then
            if not VRPort.VRAttachToSlot(p.entity, anchor.comp, anchor.slot) then return end
        elseif not state.pinned then
            local player = Game.GetPlayer()
            local slots = player and player:FindComponentByName(name('ItemAttachmentSlots'))
            if not slots then return end
            if not VRPort.VRAttachToSlot(p.entity, slots, name(VRPort.offHand().side .. 'Hand')) then return end
        end
        p.attached = true
        p.carrier = want
        log('carried by ' .. (want == 'nothing' and 'nothing (the tablet is set down)' or ('the ' .. string.lower(want))))
    end
    -- The reply choices: shown while talking on the tablet (Panel.reds decides), redrawn
    -- there only when the choices or the selection change.
    local system = Scripts.get(DRAW_SYSTEM)
    if not system then return end
    local show = system:ShouldShow() == true
    -- Placed only while shown, including the frame it is switched on (before it appears):
    -- hidden, it need not follow the screen (2026-12-04; it was placed every frame).
    if show and not place(tabletEntity) and not p.warned then
        p.warned = true
        log("the tablet has no 'computer' mesh component: cannot place the panel")
    end
    if show ~= p.shown then
        p.shown = show
        if not show then giveBack('replies hidden') end
        setShown(p.entity, show)
        -- Switched back on, the game sets the UI up again a moment later, so a drawing made
        -- at once is lost (it stayed blank until the selection moved). Draw afresh now and
        -- again over the first half second.
        if show then
            system:Forget()
            p.redraws = { 0.1, 0.25, 0.5 }
            p.shownFor = 0
        end
        log(show and 'replies shown' or 'replies hidden')
    end
    if show then
        p.shownFor = (p.shownFor or 0) + (p.dt or 0)
        if p.redraws and p.redraws[1] and p.shownFor >= p.redraws[1] then
            table.remove(p.redraws, 1)
            system:Forget()
        end
        local ui = p.entity:FindComponentByName(name('ui'))
        -- Settled: past the game's set-up of the switched-on UI (the redraws above end at
        -- 0.5 s); only then does Panel.reds move the game's list in.
        if ui then system:Update(ui, p.shownFor >= 0.6) end
    end
end

return M
