-- TAKING THE TABLET OUT AT THE SHOULDER (2026-12-23), the off hand's way without the d-pad. Mod Settings,
-- "Take the tablet from your shoulder". (Quest players reported the grip + d-pad shortcuts hard to press.)
--
-- THE GESTURE. Reach across the chest to the shoulder on the weapon side, like the strap of a backpack
-- (tablet\pocket.lua: where that is), squeeze the grip there and pull away: the tablet comes out in that
-- hand. Letting go of it there puts it back (tablet.lua letGoStep). A light touch says the hand is there.
--
-- WHY THERE. The off hand's own shoulder is the VR port's heal, the chest is Immersive VR Healing's, and the hips
-- hold guns. Only the off hand does it: the weapon hand's own shoulder is a holster.
--
-- PINNED, the same gesture fetches it from wherever it is (2026-12-23): one set down where a hand can't get
-- at it, or pinned out of reach in a car, had only the d-pad to bring it back.
--
-- NOT when the hand has something else to do: it holds an object, the gun's foregrip, a weapon or the wheel, the port
-- has claimed it (a reload, a heal, a door), or a holstered weapon is in its reach. Only a fresh squeeze counts.
-- Every squeeze within LOG_NEAR of the neck is logged with its place.

local M = {}
local Tablet = require('modules/tablet/tablet')
local VRPort = require('modules/tablet/vrport')
local V = require('modules/tablet/space')
local Pocket = require('modules/tablet/pocket')
local haptics = require('modules/haptics')
local options = require('modules/os/mod_settings')

local REACH = 0.15
local REACH_OUT = 0.18               -- once in, a little further before it counts as out
local PULL = 0.08                    -- this far from where it was squeezed, still squeezed: out it comes
local PULL_TIME = 2.0                -- seconds; a longer hold is something else
local COOLDOWN = 0.8                 -- after it came out
local POLL = 0.05                    -- the hand's place, twenty times a second (and at every squeeze)
local LOG_NEAR = 0.50

local SLOT_IN_VEHICLE = 31
local SLOT_OWNED_HAND = 162          -- the hand a reload, a door panel or a heal has claimed (-1 none)

local clock, pollAt, readyAt = 0, 0, 0
local gripWas = true                 -- only a fresh squeeze counts
local handWas = nil
local inside = false
local pull = nil                     -- { from, at }: squeezed at the shoulder, waiting for the pull
local frameWas = nil

local function log(text) print('[SamuraiOS] shoulder: ' .. text) end

-- What else has this hand, nil = nothing. Only while no hand holds the tablet: with it in the hand, the port
-- counts the tablet itself as held (tablet.lua handBusy).
local function handTaken(hand, palm)
    local ok, holds = pcall(function() return Game.VRHandHolds(hand.index) end)
    if ok and holds == true then return 'it holds something' end
    if VRPort.onWheel(hand.index) then return 'it is on the wheel or the bars' end
    -- Read without VRPort.slot: that answers 0 when it can't read, which here is the left hand.
    local read, owned = pcall(VRPort.GetVRSharedSlot, SLOT_OWNED_HAND)
    if read and type(owned) == 'number' and math.abs(owned - hand.index) < 0.25 then return 'the port is using it (a reload, a heal, a door)' end
    local near, d = pcall(function() return Game.VRHolsterNear(palm[1], palm[2], palm[3], hand.index) end)
    if near and type(d) == 'number' and d >= 0 then return string.format('a holstered weapon is in its reach (%.0f cm)', d * 100) end
    local weapon = Tablet.weaponInHand(hand)
    if weapon then return 'it holds ' .. weapon end
    return nil
end

local function forget()
    gripWas, inside, pull = true, false, nil
end

function M.tick(dt)
    clock = clock + dt
    if options.get('shoulder') ~= true then forget(); return end
    local player = Game.GetPlayer()
    if not player or not player:IsAttached() or Game.GetSystemRequestsHandler():IsGamePaused() then forget(); return end

    local hand = VRPort.takingHand()
    if hand.index ~= handWas then handWas = hand.index; forget() end
    local grip = VRPort.slot(hand.grip) > 0.5
    local fresh = grip and not gripWas
    gripWas = grip
    if pull and not grip then
        log('let go before the pull: nothing')
        pull = nil
    end
    local state = Tablet.state()
    if state.heldLeft and not state.pinned then   -- in a hand (or on its way): nothing to take out
        inside, pull = false, nil
        return
    end
    if not (fresh or pull) and clock < pollAt then return end
    pollAt = clock + POLL

    local place, palm, pitch = Pocket.place(hand)
    local has = place ~= nil
    if has ~= frameWas then
        frameWas = has
        log(string.format('the hand\'s place is %s (%s)', has and 'known' or 'NOT known: no grab',
            VRPort.slot(SLOT_IN_VEHICLE) > 0.5 and 'in a vehicle' or 'on foot'))
    end
    if not has then inside, pull = false, nil; return end

    -- Squeezed there: the tablet comes out once the hand has pulled away with it, if the hand is then
    -- still free (a hand going on to the gun, a magazine or an object isn't ours).
    if pull then
        local gone = V.length(V.sub(palm, pull.from))
        if clock - pull.at > PULL_TIME then
            log(string.format('no pull (%.0f cm in %.1f s): nothing', gone * 100, clock - pull.at))
            pull = nil
        elseif gone >= PULL then
            pull = nil
            local why = handTaken(hand, palm)
            if why then log('pulled, but not taken out: ' .. why); return end
            local came = Tablet.takeOut()
            log(string.format('pulled %.0f cm: %s', gone * 100, came and 'the tablet comes out' or 'the tablet can\'t come out now'))
            if came then haptics.play(haptics.GRAB, hand) end
            readyAt = clock + COOLDOWN
        end
        return
    end

    local now = Pocket.near(place, inside and REACH_OUT or REACH)
    if now ~= inside then
        inside = now
        -- The light touch only where a squeeze would do something.
        if now and clock >= readyAt and not handTaken(hand, palm) then haptics.play(haptics.TICK, hand) end
    end
    if not fresh then return end
    if now or V.length(place) <= LOG_NEAR then
        log(string.format('%s grip squeezed%s, tablet %s, %s: %s', hand.side, now and ' AT THE SHOULDER' or '',
            state.pinned and 'pinned' or state.phase, VRPort.slot(SLOT_IN_VEHICLE) > 0.5 and 'in a vehicle' or 'on foot',
            Pocket.describe(place, pitch)))
    end
    if not now or clock < readyAt then return end
    local why = handTaken(hand, palm)
    if why then log('nothing: ' .. why); return end
    pull = { from = palm, at = clock }
end

return M
