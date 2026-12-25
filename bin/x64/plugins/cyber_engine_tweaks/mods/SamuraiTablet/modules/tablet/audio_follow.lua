local Session=require('modules/tablet/session')
local M={}
local native={}
local COMPUTER   -- CName, made on first use
function native.key(o)return tostring(o:GetEntityID().hash)end
function native.transform(owner)
    -- An attached entity's stored world position can be stale. Read the drawn mesh.
    COMPUTER=COMPUTER or CName.new('computer')
    local mesh=owner:FindComponentByName(COMPUTER)
    if not mesh then return nil end
    local p=mesh:GetLocalToWorld().W
    local t=WorldTransform.new()
    t:SetPosition(Vector4.new(p.x,p.y,p.z,1))
    t:SetOrientation(Quaternion.new(0,0,0,1))
    return t
end
function native.spawn(t)return exEntitySpawner.Spawn([[samurai\tablet\audio_follow.ent]],t,'')end
function native.entity(id)return Game.FindEntityByID(id)end
function native.bind(owner,proxy)return owner:SamuraiTVSetAudioProxy(proxy)end
function native.unbind(owner)
    if Game.SamuraiTVAudioClear then Game.SamuraiTVAudioClear()end
    owner:SamuraiTVSetAudioProxy(nil)
end
function native.move(proxy,t)
    local p=WorldPosition.ToVector4(t.Position)
    -- This object has no hand attachment or visual model. Moving it cannot disturb the tablet.
    Game.GetTeleportationFacility():Teleport(proxy,p,EulerAngles.new(0,0,0))
    if Game.SamuraiTVAudioMove then Game.SamuraiTVAudioMove(p)end
end
-- Where the sound is vs where the screen is, every 5 s while playing: debug only (settings.json "debug").
function native.report(owner,proxy,t)
    if not SamuraiTabletDebug then return end
    if not owner.SamuraiTVAudioIsPlaying or not owner:SamuraiTVAudioIsPlaying()then return end
    local target=WorldPosition.ToVector4(t.Position)
    local actual=proxy:GetWorldPosition()
    local status=Game.SamuraiTVAudioStatus and Game.SamuraiTVAudioStatus()or -99
    local engine=Game.SamuraiTVAudioRead and Game.SamuraiTVAudioRead()
    if engine then print(string.format('[Tablet audio engine] status=%d world=%.2f %.2f %.2f valid=%s',status,engine.x,engine.y,engine.z,tostring(engine.w)))end
    print(string.format('[Tablet audio] screen %.2f %.2f %.2f; source %.2f %.2f %.2f',target.x,target.y,target.z,actual.x,actual.y,actual.z))
end
function native.remove(proxy)exEntitySpawner.Despawn(proxy)end
function M.new()
    local a={}
    local backend={spawn=native.spawn,exists=function(id)return native.entity(id)~=nil end,input=function()end}
    function backend.prepare(id)
        local proxy=native.entity(id)
        if not proxy or not a.owner then return false end
        return native.bind(a.owner,proxy)
    end
    function backend.remove(id)
        local proxy=native.entity(id)
        if not proxy then return false end
        native.remove(proxy);return true
    end
    local session=Session.new(backend)
    function a:ensure(owner)
        local key=native.key(owner)
        if self.owner and self.key~=key then self:close()end
        self.owner=owner;self.key=key
        if session.phase=='closed'then
            local t=native.transform(owner)
            if not t then return false end
            session:toggle(t)
        end
        session:update(0)
        return session.phase=='open'
    end
    function a:update(dt)
        -- Retry after the audio thread has registered a new emitter/listener pair.
        -- This also serves the stationary Samurai screen while the tablet is closed.
        if Game and Game.SamuraiTVAudioPump then Game.SamuraiTVAudioPump()end
        session:update(dt)
        self.reportAge=(self.reportAge or 0)+dt
        if self.owner and session.phase=='open'then
            -- Every frame while the TV plays (the sound follows the hand); twice a second otherwise,
            -- so a sound that starts is never far off (2026-12-04; it moved every frame).
            self.moveAge=(self.moveAge or 0)+dt
            local playing=self.owner.SamuraiTVAudioIsPlaying~=nil and self.owner:SamuraiTVAudioIsPlaying()
            if playing or self.moveAge>=.5 then
                self.moveAge=0
                local proxy=native.entity(session.id)
                local t=native.transform(self.owner)
                if proxy and t then
                    native.move(proxy,t)
                    if self.reportAge>=5 then self.reportAge=0;native.report(self.owner,proxy,t)end
                end
            end
        end
    end
    function a:close(owner)
        if not self.owner or(owner and native.key(owner)~=self.key)then return end
        -- Guarded: unbinding a tablet that is gone (after a load) throws, and must not leave the
        -- old owner behind (then every later ensure() closed it again and failed the same way).
        pcall(native.unbind,self.owner)
        session:close();self.owner=nil;self.key=nil
    end
    -- Forgets the owner and the sound proxy (the player unloaded).
    function a:reset()
        pcall(session.close,session)
        session:reset()
        self.owner=nil;self.key=nil
    end
    return a
end
return M
