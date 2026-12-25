-- SamuraiOS finger touch on the Samurai VR Tablet (VR port 0.2.6 and later).
--
-- WHY. Until 0.2.6 the port's Lua touch code (computer_touch.lua, patched by us) handed a
-- finger press on any "samuraios/..." widget to SamuraiOS. In 0.2.6 that code is Rust
-- (world_touch.rs) and only knows the game's own computer buttons, so SamuraiOS does its own.
--
-- HOW. Every frame while the tablet is open, the port's VRWorldTouchPointer(screen, centre,
-- normal) reports each hand's fingertip on the tablet screen: ink X, Y and the distance in
-- metres in front of the glass (it never clicks anything itself). A touch is the finger
-- reaching the glass after being at least RELEASE away (the same press/release rule as the
-- port's touch); the press goes when it lifts again (EVERY TAP ON THE LIFT, below, since
-- 2026-12-17; until then at the touch). SamuraiOS's redscript says which button is under the point
-- (SamuraiOSShellRegistry.TouchButtonAt, Core.reds) and runs it through the same router as a
-- native click. A finger within HOVER of the glass lights the button under it.
--
-- Every press is logged with its point and the button hit, so the aim can be checked in
-- CET's scripting.log.

local M = {}
local Tablet = require('modules/tablet/tablet')   -- the tablet's state (phase, id)

local PRESS   = 0.0     -- metres in front of the glass: a press when the fingertip reaches it
                        -- (the old tablet touch profile; the port's default is 0.004)
local RELEASE = 0.025   -- armed again once the finger is 2.5 cm away
-- More than 8 cm behind the glass: a hand through the tablet, no touch. (It was 2.5 cm until
-- 2026-12-17: with no glass to stop it, a finger tapping firmly went further, and the tap was
-- lost - the user. A finger that crosses the glass and is already past this by the next frame
-- still taps: M.tick, "straight through".)
local THROUGH = -0.08
local SPENT   = 0.5     -- seconds: ONE TAP, ONE PRESS, below
local MAX_GAP = 0.10    -- a longer frame than this starts the contact over
local HOVER   = 0.05    -- light the button under a finger within 5 cm
-- (No buzz on a press: the shell's click sound is enough, a buzz on every touch was annoying. The
-- user, 2026-12-01.)
-- The hand holding the tablet (1 = left, 2 = right) takes no part in touch: its fingers rest
-- on the screen's edge, at the glass, and would win every hover and could set off presses.
-- The tablet is on the left hand, or the right in the VR port's left-handed mode
-- (VRPort.offHand().touch, read every frame; 2026-12-14).
local VRPort = require('modules/tablet/vrport')
local Fingertip = require('modules/tablet/fingertip')
local Scripts = require('modules/scripts')

-- TOUCH SCROLLING (2026-12-16; the redscript half is SamuraiOS\Scroll.reds). A finger that
-- touches the glass over a scroller (TouchScrollAt) doesn't press at once: the same touch may
-- become a drag. The port's rules for the game's own screens (world_touch.rs):
--   * moving DRAG_SLOP along the glass makes it a drag: the list follows the finger 1:1, and
--     nothing is pressed (a little wobble while tapping is not a drag);
--   * a touch that never dragged is a tap, pressed when the finger LIFTS (back past LIFT, the
--     midpoint of PRESS and RELEASE), on the button it first touched;
--   * after a drag the list GLIDES on at the finger's last speed, slowing by GLIDE_DECAY a
--     second, until it is slower than GLIDE_STOP, reaches an end, or a finger touches again.
-- Distances are on the glass, in metres; touch reports ink units, so they are converted with
-- the screen's width (TouchScreenWidth) over the glass's (glass.lua).
-- (2026-12-22: the glass was taken as 23.4 cm wide, it is 32.5. The distances below are the ones that
-- were really in use until then, 1.39 times those written, so scrolling feels as it did.)
local DRAG_SLOP   = 0.0083
-- A WOBBLY TAP (2026-12-22): a touch over a list that is short, small and slow at the lift is a tap on
-- what it first touched, though it moved past DRAG_SLOP (four quick tries at a vehicle did nothing on
-- 2026-12-17, two of them "drags" that went nowhere). A flick is faster at the lift; a scroll longer.
local TAP_TIME    = 0.35     -- seconds
local TAP_DRIFT   = 0.015    -- metres on the glass, at its furthest
local TAP_SPEED   = 0.06     -- metres a second
local SLIDE_OFF   = 0.021    -- off a scroller, a touch that ends this far (metres on the glass) from
                             -- where it began, on another button or none, is cancelled (endTouch)
local LIFT        = (PRESS + RELEASE) / 2
local GLIDE_DECAY = 5.0
local GLIDE_STOP  = 0.028    -- metres a second on the glass
local GLASS_W     = require('modules/tablet/glass').W
local glide = nil            -- { zone, v (ink units a second, down) } while a list glides

-- THE NOTIFICATION SHADE BY SWIPE (2026-12-23; the redscript half: Core.reds ShadeGrab and after it). A
-- touch that begins on the top bar and goes DRAG_SLOP down pulls the shade down; one that begins at the
-- open shade's bottom edge and goes up pushes it up. It follows the finger. Let go:
--   * begun on a button and still within SLIDE_OFF of there: a tap on it, with the shade back as it was (the
--     bar's HOME and clock are small, and taps on them drift: nothing they took before is lost). On the
--     shade's list only a slow one, as TAP_SPEED has it for lists: a short flick there is a swipe;
--   * else, moving faster than FLICK: on in that direction;
--   * else it stays down when SHADE_KEEP of the way from where it was, or goes back.
local FLICK       = 0.12     -- metres a second on the glass
local SHADE_KEEP  = 0.35
local SHADE_SPEED = 4        -- the least it moves on after the finger, in whole ways a second
local shade = nil            -- { hand, way (1 down, -1 up), span, part, v, target } while it moves

local SCREEN = 'terminalui'                           -- the tablet's screen component
local REGISTRY = 'SamuraiOS.Core.SamuraiOSShellRegistry'

local screenName = nil                                -- the CName, made on first use

local function log(text) print('[SamuraiOS] touch: ' .. text) end
-- A key of the on-screen keyboard (Keyboard.reds): nothing about it is logged, not even where the
-- finger was. Testers send us these logs, and they would hold what was typed.
local function isKey(button) return button ~= nil and button:find('/key/', 1, true) ~= nil end

-- Per hand (1 = first sample, the left hand; 2 = right), as the port's contact_step.
local hands = { {}, {} }
local hovered = ''
local seen = false
local warned = false

local function registry() return Scripts.get(REGISTRY) end

local function reset(h)
    h.armed = false
    h.down = false
    h.previous = nil
    h.zone = nil       -- a touch going on: cancelled, no tap (the finger left or went through)
    h.pulling = false
    h.touching = false
end

local function setHover(button, d)
    if button == hovered then return end
    hovered = button
    if button ~= '' and SamuraiTabletDebug and not isKey(button) then log(string.format('hover %s (%.1f cm)', button, (d or 0) * 100)) end
    local r = registry()
    if r then r:TouchHover(button) end
end

-- THE HOVER TEST is a walk of SamuraiOS's buttons (TouchButtonAt). It is repeated only when
-- the fingertip moved 2 ink units or more, or a quarter of a second has passed (2026-12-04;
-- it ran every frame a finger was near). Presses are tested at once, as before.
local lastHit = { x = nil, y = nil, age = 0, button = '' }

local function resetAll()
    reset(hands[1])
    reset(hands[2])
    glide = nil
    if shade then
        local down = shade.part >= 0.5
        shade = nil
        pcall(function() registry():ShadeDone(down) end)
    end
    lastHit.x = nil
    setHover('')
end

-- Ink units per metre on the glass (0 when the screen's width isn't known yet).
local inkPerMetre = 0
local widthWarned = false
local function units(r)
    if inkPerMetre <= 0 and r then
        local ok, w = pcall(function() return r:TouchScreenWidth() end)
        -- Only a plausible width is taken (2026-12-16): touch points on the tablet run to a few
        -- hundred ink units (taps logged at x 84-436), and the 2000-a-metre guess (about 470
        -- wide) dragged well in the first test. Anything far off keeps the guess, once logged.
        if ok and (w or 0) >= 200 and w <= 1500 then
            inkPerMetre = w / GLASS_W
            log(string.format('scrolling: the screen is %.0f ink units wide, %.0f per metre on the glass (drag after %.0f)',
                w, inkPerMetre, DRAG_SLOP * inkPerMetre))
        elseif ok and (w or 0) > 0 and not widthWarned then
            widthWarned = true
            log(string.format('scrolling: the screen width read %.0f, not plausible: keeping the guess of 2000 a metre', w))
        end
    end
    return inkPerMetre
end
local function perMetre(r)
    local u = units(r)
    return u > 0 and u or 2000   -- a guess until the screen's width is known
end

-- The redscript half's calls, guarded: after a CET "Reload All Mods" the Lua can be newer than
-- the scripts the game compiled at start, which then lack them.
local function scrollAt(r, s)
    local ok, zone = pcall(function() return r:TouchScrollAt(s.x, s.y) end)
    return ok and zone or ''
end
local function scrollBy(r, zone, dy)
    local ok, moved = pcall(function() return r:TouchScroll(zone, dy) end)
    return ok and moved == true
end
local function shadeGrab(r, s, zone)
    if shade then return 0 end
    local ok, way = pcall(function() return r:ShadeGrab(s.y, zone ~= '') end)
    return ok and tonumber(way) or 0
end
-- The touch became a pull: from here the shade has it, not the list or the button.
local function startPull(h, hand, r)
    local ok, span = pcall(function() return r:ShadeStart() and r:ShadeSpan() or 0 end)
    if not ok or (span or 0) <= 0 then h.way = 0; return false end
    shade = { hand = hand, way = h.way, span = span, part = h.way > 0 and 0 or 1, v = 0 }
    h.pulling, h.overList, h.zone, h.moved = true, h.zone ~= '', '', false
    h.lastY = h.ly
    return true
end
local function placeShade(r, part)
    shade.part = math.max(0, math.min(1, part))
    local ok, on = pcall(function() return r:ShadeMove(shade.part) end)
    if not (ok and on) then shade = nil end   -- something else closed it (a call, an app)
end
-- The finger let go of it: where it goes now. True when the touch was a tap after all.
local function endPull(h, hand, r, how)
    h.pulling = false
    if not shade then return false end
    local dx, dy = h.lx - h.sx, h.ly - h.sy
    local u = perMetre(r)
    local fast = math.abs(shade.v) > FLICK * u
    local tap = not (fast and h.overList) and (how == 'lift' or how == 'lost') and h.pending ~= '' and dx * dx + dy * dy <= (SLIDE_OFF * u) ^ 2
    local was = shade.way > 0 and 0 or 1
    if tap then
        pcall(function() r:ShadeDone(was == 1) end)
        shade = nil
        return true
    end
    if fast then shade.target = shade.v > 0 and 1 or 0
    elseif math.abs(shade.part - was) >= SHADE_KEEP then shade.target = 1 - was
    else shade.target = was end
    log(string.format('hand %d swipe (%s) %.0f mm, %.0f mm/s: the shade goes %s', hand, how, dy / u * 1000, shade.v / u * 1000,
        shade.target == 1 and 'down' or 'up'))
    return false
end
local function stepShade(dt, r)
    if not shade then return end
    -- Its touch ended some other way (the tablet handed over): it goes where it is nearer to.
    if not shade.target and not hands[shade.hand].pulling then shade.target = shade.part >= 0.5 and 1 or 0 end
    if not shade.target or dt <= 0 then return end
    local step = math.max(SHADE_SPEED, math.abs(shade.v) / shade.span) * dt
    local left = shade.target - shade.part
    if math.abs(left) <= step then
        local down = shade.target == 1
        shade = nil
        pcall(function() r:ShadeDone(down) end)
    else
        placeShade(r, shade.part + (left > 0 and step or -step))
    end
end

-- EVERY TAP ON THE LIFT (2026-12-17, the user: "phone-style"). Until then a touch pressed its
-- button the moment the fingertip reached the glass, except over a scroller, where the tap waited
-- for the lift (it may become a drag): two rules side by side, felt as some buttons "instant" and
-- others not. Now every touch waits for the lift: the button under the finger lights as it comes
-- near (the hover), the touch starts when it reaches the glass, and the press goes when the finger
-- lifts - over a scroller unless it became a drag; anywhere else unless it slid off the button it
-- touched, or off the screen. h.touching: a touch is on; h.zone: the scroller it began over, ''
-- for none. (A jab straight through the glass in one frame still presses at once: M.tick.)

-- A touch begins: the tap waits for the lift.
local function startTouch(h, hand, s, zone, r)
    if zone ~= '' then glide = nil end
    h.touching = true
    h.zone = zone
    h.sx, h.sy, h.lastY = s.x, s.y, s.y
    h.lx, h.ly = s.x, s.y
    h.moved = false
    h.v = 0
    h.age, h.far, h.tap = 0, 0, ''   -- how long, how far at most (squared), and what a wobbly tap presses
    h.way, h.pulling = shadeGrab(r, s, zone), false
    h.pending = r:TouchButtonAt(s.x, s.y)
    -- A touch on no button, logged with where it was (2026-12-19: misses on the bar's clock left
    -- no trace), in screen ink units from the top left.
    if h.pending == '' and zone == '' and not SamuraiTabletDebug then
        log(string.format('hand %d touch on no button at %.0f, %.0f', hand, s.x, s.y))
    end
    if SamuraiTabletDebug and not isKey(h.pending) then
        log(string.format('hand %d touches %s at %.0f, %.0f', hand, zone ~= '' and ('scroller ' .. zone) or (h.pending ~= '' and h.pending or 'no button'), s.x, s.y))
    end
end

-- Each frame of a touch: where the finger is (for the slide-off test at the lift); over a scroller,
-- a drag once it has moved DRAG_SLOP, and the list follows.
local function stepTouch(h, hand, s, dt, r)
    h.lx, h.ly = s.x, s.y
    local dx, dy = s.x - h.sx, s.y - h.sy
    -- The same distance as a list's drag, so at the shade's bottom edge a swipe up is never the list's.
    if h.way ~= 0 and not h.pulling and not h.moved and dy * h.way > math.abs(dx) and dx * dx + dy * dy > (DRAG_SLOP * perMetre(r)) ^ 2 then
        startPull(h, hand, r)
    end
    if h.pulling then
        if shade then
            shade.v = shade.v * 0.6 + ((s.y - h.lastY) / math.max(dt, 0.001)) * 0.4
            h.lastY = s.y
            placeShade(r, (h.way > 0 and 0 or 1) + dy / shade.span)
        end
        return
    end
    if h.zone == '' then return end
    h.age = h.age + dt
    h.far = math.max(h.far, dx * dx + dy * dy)
    if not h.moved then
        local slop = DRAG_SLOP * perMetre(r)
        if dx * dx + dy * dy > slop * slop then
            h.moved = true
            h.tap = h.pending
            h.pending = ''
            h.lastY = s.y
            log(string.format('hand %d drags %s from %.0f, %.0f', hand, h.zone, h.sx, h.sy))
        end
    end
    if h.moved then
        local dy = s.y - h.lastY
        if dy ~= 0 then scrollBy(r, h.zone, dy) end
        h.v = h.v * 0.6 + (dy / math.max(dt, 0.001)) * 0.4
        h.lastY = s.y
    end
end

-- The touch ended: a tap if it never dragged (and, off a scroller, didn't slide off its button),
-- else the list glides on. True when it pressed something. `how`: 'lift' (back past LIFT), 'lost'
-- (the fingertip vanished: a lift over a scroller, as the port has it, so a flick off its edge still glides; anywhere else a tap
-- only if the finger was still on the button it touched when it left the screen: the bar's buttons
-- sit at the screen's edge, and taps on the clock were lost as the finger drew back past the edge,
-- 2026-12-19), or 'through' / 'gap' (pushed more than 8 cm through the glass, or a long
-- frame: no tap, but a drag still glides).
local function endTouch(h, hand, r, how)
    if h.pulling then
        local tap = endPull(h, hand, r, how)
        if tap then
            if not isKey(h.pending) then log(string.format('hand %d tap (drifted) at %.0f, %.0f -> %s', hand, h.sx, h.sy, h.pending)) end
            r:TouchPress(h.pending)
        end
        h.zone = nil
        h.touching = false
        return tap
    end
    local pressed = false
    if h.moved and how == 'lift' and h.tap ~= '' and h.age <= TAP_TIME
        and h.far <= (TAP_DRIFT * perMetre(r)) ^ 2 and math.abs(h.v) <= TAP_SPEED * perMetre(r) then
        log(string.format('hand %d wobbly tap: %.0f mm in %.2f s', hand, math.sqrt(h.far) / perMetre(r) * 1000, h.age))
        h.moved = false
        h.pending = h.tap
    end
    local where = h.zone ~= '' and h.zone or (h.pending ~= '' and h.pending or 'no button')
    if h.moved then
        local stop = GLIDE_STOP * perMetre(r)
        local glides = math.abs(h.v) > stop
        if glides then glide = { zone = h.zone, v = h.v } end
        log(string.format('hand %d drag ends (%s) at %.0f ink/s: %s', hand, how, h.v, glides and 'glides' or 'stops'))
    elseif how ~= 'lift' and not (how == 'lost' and (h.zone ~= '' or (h.pending ~= '' and r:TouchButtonAt(h.lx, h.ly) == h.pending))) then
        if h.pending ~= '' and not isKey(h.pending) then log(string.format('hand %d touch on %s cancelled (%s): no tap', hand, where, how)) end
    elseif h.pending and h.pending ~= '' then
        -- Off a scroller: slid off the button it touched? Only past SLIDE_OFF along the glass, and
        -- then onto something else: an angled tap drifts a little as the finger draws back, and
        -- that cancelled taps on small buttons, HOME most (the user, 2026-12-17).
        local dx, dy = h.lx - h.sx, h.ly - h.sy
        local far = SLIDE_OFF * perMetre(r)
        local slid = h.zone == '' and dx * dx + dy * dy > far * far and r:TouchButtonAt(h.lx, h.ly) ~= h.pending
        if slid then
            if not isKey(h.pending) then log(string.format('hand %d slid off %s: no tap', hand, h.pending)) end
        else
            if not isKey(h.pending) then log(string.format('hand %d tap (%s) at %.0f, %.0f -> %s', hand, how == 'lost' and 'left the screen on it' or 'lifted', h.sx, h.sy, h.pending)) end
            r:TouchPress(h.pending)
            pressed = true
        end
    elseif h.zone ~= '' then
        -- Over a list, on nothing (2026-12-22: these left no trace; off a list startTouch logs them).
        log(string.format('hand %d tap on no button in %s at %.0f, %.0f', hand, h.zone, h.sx, h.sy))
    end
    h.zone = nil
    h.touching = false
    return pressed
end

local function stepGlide(dt, r)
    if not glide or dt <= 0 then return end
    local moved = scrollBy(r, glide.zone, glide.v * dt)
    glide.v = glide.v * math.exp(-GLIDE_DECAY * dt)
    if not moved or math.abs(glide.v) < GLIDE_STOP * perMetre(r) then glide = nil end
end

-- The screen's outward normal, as the port works it out: the native UI faces -Y, unless the
-- component has a custom face vector.
local function facing(component, m)
    local nx, ny, nz = -m.Y.x, -m.Y.y, -m.Y.z
    local ok, props = pcall(function() return component.sceneWidgetProperties end)
    if ok and props and props.useCustomFaceVector then
        local f = props.faceVector
        nx = m.X.x * f.x + m.Y.x * f.y + m.Z.x * f.z
        ny = m.X.y * f.x + m.Y.y * f.y + m.Z.y * f.z
        nz = m.X.z * f.x + m.Y.z * f.y + m.Z.z * f.z
    end
    local n = math.sqrt(nx * nx + ny * ny + nz * nz)
    if n <= 0.001 then return nil end
    return Vector4.new(nx / n, ny / n, nz / n, 0)
end

local function press(hand, s)
    local r = registry()
    if not r then return end
    local button = r:TouchButtonAt(s.x, s.y)
    if not isKey(button) then log(string.format('hand %d at %.0f, %.0f -> %s', hand, s.x, s.y, button ~= '' and button or 'no button')) end
    if button == '' then return end
    scrollAt(r, s)   -- records where the touch was, for NET's web page (Core.reds TouchedAt)
    r:TouchPress(button)
end

-- Our own fingertips on the glass (fingertip.lua): all the time in a vehicle; on foot only when asked
-- for (onFoot: TOO DEEP FOR THE PORT). nil before the screen's width is known, or when they can't be
-- worked out (logged once): then the port's are used.
local tipError = nil
local function ourFingertips(tablet, onFoot)
    local ok, found = pcall(function()
        local player = Game.GetPlayer()
        if not player or not (onFoot or player:GetMountedVehicle()) then return nil end
        local width = units(registry()) * GLASS_W
        return width > 0 and Fingertip.onGlass(player, tablet, width) or nil
    end)
    if ok then return found end
    if tipError ~= tostring(found) then tipError = tostring(found); log('our own fingertips: ' .. tipError) end
    return nil
end

-- TOO DEEP FOR THE PORT (2026-12-24). The port loses a fingertip 3.5 cm behind the glass. To endTouch
-- that was a finger gone off the screen's edge, so a tap; and coming back out, "in over the edge", it
-- tapped again. So when the port loses a finger in the middle of a touch, our own look says whether it
-- is still over the glass, only deeper: then the touch goes on, down to THROUGH.
local function deeper(tablet, hand)
    local found = ourFingertips(tablet, true)
    local s = found and found[hand * 2 - 1]
    return s and s.w >= 0.5 and s.z < 0 and s or nil
end

-- This hand has no fingertip to go by this frame (not seen, too deep, or too long a frame).
local function noFinger(h, hand, s, dt)
    local seenNow = s and s.w >= 0.5
    -- STRAIGHT THROUGH (2026-12-17): ready to press and in front of the glass last frame,
    -- past THROUGH this frame: the finger crossed the glass in between, quickly. That is
    -- a tap (at once, even over a list: it can't be a drag), not a hand going through.
    if seenNow and s.z < THROUGH and dt > 0 and dt <= MAX_GAP
        and h.armed and not h.down and not h.touching and h.previous ~= nil and h.previous > PRESS then
        press(hand, s)
        h.spent = SPENT
    end
    -- A touch going on ends here too (endTouch): over a scroller a vanished fingertip is a
    -- lift (the port's rule), so a flick off the screen still glides; through the glass or
    -- a long frame ends it without a tap.
    if h.touching then
        local r = registry()
        local how = not seenNow and 'lost' or (s.z < THROUGH and 'through' or 'gap')
        local pressed = r and endTouch(h, hand, r, how)
        if how == 'through' or (how == 'lost' and pressed) then h.spent = SPENT end
    end
    reset(h)
end

-- IN OVER THE EDGE (2026-12-19). The port sees the fingertip only over the screen's
-- mesh, which ends well inside the tablet's frame: a finger coming down over the top
-- edge (to the bar's HOME and clock) first shows already near the glass, or through
-- it, and was never armed (that needs RELEASE in front): the user's taps there went
-- missing, without a trace in the log. Now a fingertip that first shows in front of
-- the glass is armed, and one that first shows pressed in starts a touch there (not
-- over a list, where a hand sliding in would drag it); the tap waits for the lift.
-- ONE TAP, ONE PRESS (2026-12-24): the same finger, lost at the edge or pushed through while it
-- pressed something, shows again behind the glass on its way out, and pressed a second time (twice
-- in a day's log). h.spent: seconds left in which that starts no touch; in front of the glass it ends.
local function firstSeen(h, hand, s)
    if s.z > PRESS then
        h.armed = true
        h.down = false
        return
    end
    if (h.spent or 0) > 0 then return end
    local r = registry()
    local over = r and scrollAt(r, s) or ''
    -- In over the bottom edge onto the open shade's list: a swipe up, never a tap.
    local swipe = over ~= '' and shadeGrab(r, s, over) ~= 0
    if not r or (over ~= '' and not swipe) then return end
    h.armed = false
    h.down = true
    startTouch(h, hand, s, over, r)
    if swipe then
        h.pending = ''
    elseif h.pending ~= '' and not isKey(h.pending) then
        log(string.format('hand %d came in over the edge already pressed: touch on %s', hand, h.pending))
    end
end

-- This hand's fingertip is over the screen: a touch begins, goes on or ends.
local function stepFinger(h, hand, s, dt)
    local d = s.z
    if not seen and SamuraiTabletDebug then
        seen = true
        log(string.format('first fingertip on the tablet screen: hand %d at %.0f, %.0f, %.1f cm in front', hand, s.x, s.y, d * 100))
    end
    if d > PRESS then h.spent = 0 end
    if h.previous == nil and not h.touching then firstSeen(h, hand, s) end
    if d >= RELEASE then
        h.armed = true
        h.down = false
    end
    local click = h.armed and not h.down and h.previous ~= nil and h.previous > PRESS and d <= PRESS
    h.previous = d
    if not click and not h.touching then return end
    local r = registry()
    if click then
        h.armed = false
        h.down = true
        -- Every tap waits for the lift (EVERY TAP ON THE LIFT); over a scroller the touch
        -- may become a drag.
        if r then startTouch(h, hand, s, scrollAt(r, s) or '', r) end
    end
    if not h.touching then return end
    if not r then
        h.zone = nil
        h.touching = false
    elseif d > LIFT then
        endTouch(h, hand, r, 'lift')
    else
        stepTouch(h, hand, s, dt, r)
    end
end

-- Lights the button under the nearest finger (nil: none near the glass).
local function hover(nearest, dt)
    if not nearest then
        lastHit.x = nil
        setHover('')
        return
    end
    -- Not while a list moves under the finger (the test walks every widget, and a scrolled list
    -- holds all its rows): nothing is lit meanwhile.
    local dragging = (hands[1].touching and hands[1].moved) or (hands[2].touching and hands[2].moved)
    if dragging or glide or shade then setHover(''); return end
    lastHit.age = lastHit.age + dt
    local still = lastHit.x ~= nil and lastHit.age < 0.25
        and math.abs(nearest.x - lastHit.x) < 2 and math.abs(nearest.y - lastHit.y) < 2
    if not still then
        local r = registry()
        lastHit.button = r and r:TouchButtonAt(nearest.x, nearest.y) or ''
        lastHit.x, lastHit.y, lastHit.age = nearest.x, nearest.y, 0
    end
    setHover(lastHit.button, nearest.z)
end

function M.tick(dt)
    dt = tonumber(dt) or 0
    local state = Tablet.state()
    if not (state and state.phase == 'open' and state.id) then resetAll(); return end
    if type(VRWorldTouchPointer) ~= 'function' then
        if not warned then warned = true; log('the VR port has no VRWorldTouchPointer: no finger touch') end
        return
    end
    local entity = Game.FindEntityByID(state.id)
    screenName = screenName or CName.new(SCREEN)
    local component = entity and entity:FindComponentByName(screenName)
    if not component or not component:IsEnabled() then resetAll(); return end

    local m = component:GetLocalToWorld()
    local normal = facing(component, m)
    if not normal then resetAll(); return end
    local samples = VRWorldTouchPointer(component, m.W, normal)
    if not samples then resetAll(); return end
    -- In a vehicle the port's fingertips are a frame of driving behind: our own instead (fingertip.lua).
    -- None from the port at all = its menus have the hands: none from us either.
    local ours = #samples > 0 and ourFingertips(entity) or nil
    samples = ours or samples

    local nearest = nil
    -- The hand holding the tablet takes no part in touch; a pinned tablet (pinning,
    -- 2026-12-17: tablet\pin.lua) is held by neither, so both hands may tap it.
    local tabletHand = state.pinned and 0 or VRPort.offHand().touch
    for hand = 1, 2 do
        local h = hands[hand]
        local s = samples[hand * 2 - 1]
        h.spent = math.max(0, (h.spent or 0) - dt)
        if hand == tabletHand then
            reset(h)
        else
            if h.touching and not ours and s and s.w < 0.5 then s = deeper(entity, hand) or s end
            if not s or s.w < 0.5 or dt <= 0 or dt > MAX_GAP or s.z < THROUGH then
                noFinger(h, hand, s, dt)
            else
                stepFinger(h, hand, s, dt)
                if s.z < HOVER and (not nearest or math.abs(s.z) < math.abs(nearest.z)) then nearest = s end
            end
        end
    end

    local r = registry()
    if r then stepGlide(dt, r); stepShade(dt, r) end
    hover(nearest, dt)
end

return M
