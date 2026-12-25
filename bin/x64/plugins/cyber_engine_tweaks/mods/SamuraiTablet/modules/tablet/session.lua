local M={}
function M.new(backend)
    local s={phase='closed',retiring={},age=0,status='Closed'}
    local function remove(id)
        local ok,result=pcall(backend.remove,id)
        return ok and result~=false
    end
    function s:close()
        local id=self.id
        self.id=nil;self.phase='closed';self.age=0
        -- Guarded: a failure here (e.g. a dead tablet after a load) must not skip the removal below.
        pcall(backend.input,false)
        if id then
            local there=backend.exists(id)
            if not there and backend.gone then pcall(backend.gone)end   -- nothing to remove, but something to forget
            if not there or not remove(id) then
                self.retiring[#self.retiring+1]={id=id,age=0}
            end
        end
    end
    -- Forgets everything (the player unloaded: whatever was spawned is gone with the world).
    function s:reset()
        self.id=nil;self.phase='closed';self.age=0;self.retiring={};self.status='Closed'
    end
    function s:toggle(transform)
        if self.phase~='closed' then self:close();return false end
        self.id=backend.spawn(transform)
        if not self.id then self.status='Screen could not spawn';return false end
        self.phase='spawning';self.age=0;self.status='Opening Personal PC'
        return true
    end
    function s:update(dt)
        -- Given-up spawns are watched until they arrive, then removed (2026-12-06). They used
        -- to be dropped after 30 s, and a spawn that came later stayed in the world: dead tablets
        -- floating where the hand had been, one per try, while spawning was slow after a load.
        -- A load or death clears the list (reset), since the world goes with it.
        for i=#self.retiring,1,-1 do
            local retired=self.retiring[i];retired.age=retired.age+dt
            if backend.exists(retired.id) and remove(retired.id) then
                table.remove(self.retiring,i)
                if backend.log and retired.age>1 then
                    backend.log(string.format('late spawn removed (it arrived %.0f s after it was given up)',retired.age))
                end
            end
        end
        if self.phase=='spawning' then
            self.age=self.age+dt
            if backend.exists(self.id) then
                local ok,reason=backend.prepare(self.id)
                if ok then self.phase='open';self.status=reason or 'Personal PC';backend.input(true)
                else
                    self.status=reason or 'Waiting for computer'
                    if self.age>8 then self:close();self.status='Opening stopped: '..self.status end
                end
            elseif self.age>8 then self:close();self.status='Computer spawn timed out' end
        elseif self.phase=='open' and not backend.exists(self.id) then
            self:close();self.status='Screen detached'
        end
    end
    return s
end
return M
