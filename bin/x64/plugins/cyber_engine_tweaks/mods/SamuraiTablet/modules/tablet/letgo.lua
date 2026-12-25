-- LETTING GO (2026-12-23, the user's plan: "you hold the grip to keep holding the tablet"). What the
-- holding hand's grip means for a tablet in the hand; tablet.lua (letGoStep) does what it says.
--
-- how: what keeps it in the hand
--   'grip'    it was taken with the grip (at the shoulder, or at its rim)
--   'stay'    it came back by itself (a game menu closed) and that hand may not be squeezing: it
--             stays until that hand has squeezed once, then it is 'grip'
--   'button'  the d-pad took it out: it stays, as it always did, whatever the grip does
-- The setting (Mod Settings, "Keep holding the tablet"):
--   hold      opening the hand lets go of it
--   toggle    a short squeeze lets go of it (longer ones are the d-pad shortcuts')
--
-- step() is called every frame and answers with one of
--   'open'     let go, this frame: the moment to read where it is
--   'settled'  still let go SETTLE later: put it down where it was at 'open'. The wait is for a game
--              menu: the port reads every grip as open while one is up, and the menu puts the
--              tablet away itself a tenth of a second later (tablet.lua menuStep)
--   'late'     still let go HOME_DELAY later: a hand that only relaxed has squeezed again by then
--   'kept'     squeezed again in time
--   'tap'      a short squeeze of a 'button' tablet (at the shoulder it puts it away)
local L={HOME_DELAY=1.0,SETTLE=.12,TAP=.5}
function L.new()
    local s={how=nil,was=true}
    -- The tablet is in the hand now. The squeeze that took it is going on, and isn't a new one.
    function s:bind(how)self.how=how;self.was=true;self.pressedAt=nil;self.openAt=nil;self.settled=false end
    -- This squeeze was for something else (a d-pad shortcut).
    function s:used()self.pressedAt=nil end
    function s:step(clock,held,toggle)
        local fresh,opened=held and not self.was,self.was and not held
        self.was=held
        if self.openAt then
            if fresh then self.openAt=nil;self.pressedAt=nil;self.how='grip';return 'kept'end
            local since=clock-self.openAt
            if not self.settled and since>=L.SETTLE then self.settled=true;return 'settled'end
            if since>=L.HOME_DELAY then self.openAt=nil;return 'late'end
            return nil
        end
        if fresh then
            self.pressedAt=clock
            if self.how=='stay'then self.how='grip'end
        end
        if not opened then return nil end
        local short=self.pressedAt~=nil and clock-self.pressedAt<=L.TAP
        self.pressedAt=nil
        if self.how=='button'then return short and 'tap' or nil end
        if self.how~='grip'then return nil end
        if toggle and not short then return nil end
        self.openAt=clock;self.settled=false
        return 'open'
    end
    return s
end
return L
