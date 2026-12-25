-- SamuraiOS ring: the controller vibrates like a phone while a call rings for you, and
-- buzzes twice when a text arrives (see A NEW TEXT below).
--
-- Two short buzzes, a pause, repeated, on the left hand, whether the tablet is out
-- or not. It stops the moment the call is answered, rejected or missed.
--
-- The pulses: the VR port's SetVRHapticPulse(hand, amplitude, milliseconds) (hand 0 left,
-- 1 right; one pulse lasts at most half a second; no frequency control). If this port
-- build does not have it, its preset click effect (VRHapticEvent kind 20) stands in.
-- "Ringing" comes from SamuraiOS's redscript (SamuraiOS.Call.SamuraiOSSubtitleBus:IsRinging:
-- the game phone's call state, an incoming call that is not one you are making).

local M = {}

M.HAND = 0             -- 0 left, 1 right
M.STRENGTH = 0.7       -- 0..1 (the port's own haptic scale applies on top)
M.BUZZ_MS = 180        -- each buzz
M.PATTERN = { 0.0, 0.35 }   -- buzz start times within one cycle (seconds)
M.CYCLE = 2.0          -- one ring cycle: the buzzes, then the pause

local Scripts = require('modules/scripts')
local BUS = 'SamuraiOS.Call.SamuraiOSSubtitleBus'
local s = { ringing = false, t = 0, next = 1, said = false }

local function log(text) print('[SamuraiOS] ring: ' .. text) end

-- M.EVENT_TOO: also play the port's preset effect that its own menus and hands use
-- (VRHapticEvent: kind 14, a 35 ms full and 55 ms half pulse), in case the raw pulse
-- is not felt (the first test: SetVRHapticPulse was called, nothing was felt).
M.EVENT_TOO = true
M.EVENT_KIND = 14

-- The Settings app's VIBRATION switch (modules\os\settings.lua keeps it): off = no buzz for calls and texts.
local settings = require('modules/os/settings')

local function buzz()
    if settings.get('noBuzz') == true then return end
    if type(SetVRHapticPulse) == 'function' then
        local ok, err = pcall(SetVRHapticPulse, M.HAND, M.STRENGTH, M.BUZZ_MS)
        if not s.said then
            s.said = true
            log(ok and 'vibrating with SetVRHapticPulse (no error)' or ('SetVRHapticPulse failed: ' .. tostring(err)))
        end
        if (M.EVENT_TOO or not ok) and type(VRHapticEvent) == 'function' then
            local okE, errE = pcall(VRHapticEvent, M.EVENT_KIND, M.HAND == 0 and 1 or 2)
            if not s.saidEvent then
                s.saidEvent = true
                log(okE and ('also the port\'s preset effect ' .. M.EVENT_KIND) or ('VRHapticEvent failed: ' .. tostring(errE)))
            end
        end
    elseif type(VRHapticEvent) == 'function' then
        if not s.said then s.said = true; log('SetVRHapticPulse not found: using the port\'s click effect') end
        pcall(VRHapticEvent, 20, M.HAND == 0 and 1 or 2)
    elseif not s.said then
        s.said = true
        log('no vibration function found in this port build')
    end
end

-- A NEW TEXT: one short double buzz on the same hand (asked for 2026-12-01). The redscript
-- half (r6\scripts\SamuraiTablet\SamuraiOS\Buzz.reds) counts the game's new-message pop-ups.
M.TEXT_PATTERN = { 0.0, 0.22 }   -- buzz start times (seconds), played once
local TEXTS = 'SamuraiOS.Buzz.SamuraiOSBuzz'
local text = { active = false, t = 0, next = 1 }

local function textTick(dt, ringing)
    local system = Scripts.get(TEXTS)
    local n = system and system:TakeTexts() or 0
    if n > 0 and not ringing then
        text.active, text.t, text.next = true, 0, 1
        log('new text: buzzing')
    end
    if not text.active then return end
    if text.next <= #M.TEXT_PATTERN and text.t >= M.TEXT_PATTERN[text.next] then
        buzz()
        text.next = text.next + 1
    end
    if text.next > #M.TEXT_PATTERN then text.active = false end
    text.t = text.t + (tonumber(dt) or 0)
end

function M.tick(dt)
    local system = Scripts.get(BUS)
    local ringing = system ~= nil and system:IsRinging() == true
    textTick(dt, ringing)
    if ringing ~= s.ringing then
        s.ringing, s.t, s.next, s.said, s.saidEvent = ringing, 0, 1, false, false
        log(ringing and 'call ringing' or 'stopped')
    end
    if not ringing then return end
    -- Each buzz once per cycle, when its start time is reached.
    if s.next <= #M.PATTERN and s.t >= M.PATTERN[s.next] then
        buzz()
        s.next = s.next + 1
    end
    s.t = s.t + (tonumber(dt) or 0)
    if s.t >= M.CYCLE then s.t, s.next = 0, 1 end
end

return M
