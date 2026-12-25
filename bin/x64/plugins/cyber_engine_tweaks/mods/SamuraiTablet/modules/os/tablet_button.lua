-- SamuraiOS tablet button, the CET half (the redscript half: SamuraiOS\TabletButton.reds).
--
-- THE CHORDS (2026-12-03/04): left grip + d-pad down shows / hides the tablet; left grip +
-- up pins it or sets it down; left / right go to HOME / the MAP, taking the tablet out if it is
-- away. Mod Settings can switch them off ("D-pad shortcuts (legacy)", 2026-12-23: the shoulder and letting
-- go do the same without them). Every frame this:
--   1. hands the left grip to the redscript half (SetGrip): redscript cannot read the VR
--      controllers. The VR port publishes the left grip as shared slot 155 (1 = held; 0 on a
--      ladder or while its zipline owns the grip);
--   2. takes the chords the redscript half counted and runs them on the tablet
--      (modules\tablet\tablet.lua: toggle);
--   3. logs the tablet's state when it changes (phase and status), so the log shows why an
--      opening waits or stops.

local Tablet = require('modules/tablet/tablet')

local M = {}

local Scripts = require('modules/scripts')
local SYSTEM = 'SamuraiOS.TabletButton.SamuraiOSTabletButton'
local VRPort = require('modules/tablet/vrport')
local options = require('modules/os/mod_settings')
local lastState = nil

function M.tick()
    local system = Scripts.get(SYSTEM)
    if system then
        -- 1. the grip
        --    The grip of the hand that holds the tablet: the right one in the VR port's
        --    left-handed mode (shared slot 49; 2026-12-14).
        --    Not while that hand holds something else (2026-12-16: tablet.lua offHandBusy): grip +
        --    d-pad down then goes to the game, and doesn't take the tablet out.
        --    PINNED (2026-12-17, the user's rule): nobody holds the tablet, so either hand's grip
        --    counts, unless that hand is on the wheel or the bars (VRPort.onWheel); and only
        --    grip + d-pad down works then, to put it away (SamuraiOSTabletButton.SetPinned).
        --    HELD BY THE GRIP (2026-12-23, letgo.lua): the squeeze that keeps the tablet in the hand is no
        --    shortcut's, or d-pad up would pin it instead of healing for as long as it is out.
        local state = Tablet.state()
        local pinned = state.pinned == true
        local grip
        if state.byGrip or options.get('dpad') ~= true then
            grip = false
        elseif pinned then
            grip = (VRPort.slot(VRPort.SLOT_LEFT_GRIP) > 0.5 and not VRPort.onWheel(0))
                or (VRPort.slot(VRPort.SLOT_RIGHT_GRIP) > 0.5 and not VRPort.onWheel(1))
        else
            grip = VRPort.slot(VRPort.offHand().grip) > 0.5 and not Tablet.offHandBusy()
        end
        system:SetGrip(grip)
        pcall(function() system:SetPinned(pinned) end)   -- guarded: older scripts (a CET-only reload) lack it
        -- 2. the chords
        local taps = system:Take() or 0
        if taps % 2 == 1 then Tablet.toggle() end
        -- HOME / MAP (the redscript half already set where the screen goes): out first if away
        local shows = system:TakeShow() or 0
        if shows > 0 and not Tablet.state().heldLeft then Tablet.toggle() end
        -- grip + up: pin it, or set it down (2026-12-17, tablet\pin.lua; it was the newest
        -- notification, now a tap on the status strip)
        local pins = system:TakePin() or 0
        if pins > 0 then Tablet.pin() end
        if taps + shows + pins > 0 then Tablet.gripUsed() end
    end

    -- 3. the state
    local state = Tablet.state()
    local now = tostring(state.phase) .. ' | ' .. tostring(state.status)
    if now ~= lastState then
        lastState = now
        print('[SamuraiOS] tablet state: ' .. now)
    end
end

return M
