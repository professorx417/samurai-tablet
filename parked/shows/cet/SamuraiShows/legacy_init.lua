if require('migration_compat').install(function() return Game end).enabled == false then return {} end
local Catalogue=require('modules/show_catalogue')
local Player=require('modules/show_player')
local Speaker=require('modules/episode_speaker')
local sessions={}
local retiredSpeakers={}
local age,reportAt=0,0
local lastError=nil
local function categories(s)
 s.player:cancel();s.group=nil
 s.controller:SamuraiShowsMenu('Shows — choose a group')
 for i,g in ipairs(Catalogue.groups)do s.controller:SamuraiShowsAdd(g.title,100+i,i-1)end
end
local function episodes(s,index)
 local g=Catalogue.groups[index];if not g then return end
 s.player:cancel();s.group=index
 s.controller:SamuraiShowsMenu(g.title..' — select a clip or PLAY ALL')
 s.controller:SamuraiShowsAdd('PLAY ALL — no advertisements',3,0)
 s.controller:SamuraiShowsAdd('BACK TO SHOWS',4,1)
 for i,id in ipairs(g.entries)do s.controller:SamuraiShowsAdd(Catalogue.entries[id].title,1000+id,i+1)end
end
local function create(c,owner)
 local s={controller=c,owner=owner,queued=0,rejected=0}
 local function transform(o)
  local mesh=o:FindComponentByName(CName.new('computer'))
  local position=mesh and mesh:GetLocalToWorld().W or o:GetWorldPosition()
  local t=WorldTransform.new();t:SetPosition(Vector4.new(position.x,position.y,position.z,1));t:SetOrientation(Quaternion.new(0,0,0,1))
  return t,position
 end
 s.speaker=Speaker.new({
  spawn=function(o)
   local t,point=transform(o)
   local signature=Vector4.new(point.x+.137,point.y+.241,point.z+.359,1)
   t:SetPosition(signature);Game.SamuraiTVVoiceBegin(signature)
   return exEntitySpawner.Spawn([[samurai\tablet\audio_follow.ent]],t,'')
  end,
  find=function(id)return Game.FindEntityByID(id)end,
  move=function(object,o)
   local t,point=transform(o)
   local target=Vector4.new(point.x,point.y,point.z,1)
   local signature=Vector4.new(point.x+.137,point.y+.241,point.z+.359,1)
   -- The speaker asset now binds its sound component to a real "root" transform;
   -- move that root (not the component) so the engine's voice emitter follows.
   local root=object:FindComponentByName(CName.new('root'))
   if root and root.GetLocalToWorld and root.GetLocalPosition and root.SetLocalPosition then
    local world=root:GetLocalToWorld().W
    if not s.voiceParentOffset then
     local lp=root:GetLocalPosition()
     s.voiceParentOffset={x=world.x-lp.x,y=world.y-lp.y,z=world.z-lp.z}
    end
    local off=s.voiceParentOffset
    root:SetLocalPosition(Vector4.new(signature.x-off.x,signature.y-off.y,signature.z-off.z,1))
   else
    Game.GetTeleportationFacility():Teleport(object,signature,EulerAngles.new(0,0,0))
   end
   local audio=object:FindComponentByName(CName.new('audio'))
   if audio and audio.GetLocalToWorld then
    local world=audio:GetLocalToWorld().W
    s.voiceComponentPosition={x=world.x,y=world.y,z=world.z}
   end
   s.voiceStatus=Game.SamuraiTVVoiceMove(target,signature)
  end,
  bind=function(object)s.owner:SamuraiShowsSetSpeaker(object)end,
  unbind=function()Game.SamuraiTVVoiceClear();s.owner:SamuraiShowsSetSpeaker(nil)end,
  remove=function(id)local object=Game.FindEntityByID(id);if object then exEntitySpawner.Despawn(object)else retiredSpeakers[#retiredSpeakers+1]=id end end})
 s.player=Player.new(Catalogue.entries,{
  play=function(e)
   s.entry=e.index;s.queued=0;s.rejected=0;s.startedAt=age
   s.voiceParentOffset=nil;s.voiceComponentPosition=nil
   s.controller:SamuraiTVStop()
   s.pending=e;s.speaker:begin(s.owner)
   print('[Samurai Shows] play '..e.title..' lines='..#e.lines)
  end,
  speak=function(line,seek)
   local ok=s.owner:SamuraiShowsSpeak(line.id,line.context,line.expression,line.custom,seek)
   if ok then s.queued=s.queued+1 else s.rejected=s.rejected+1 end
   print('[Samurai Shows] dialogue '..line.id..' queued='..tostring(ok)..' seek='..string.format('%.3f',seek))
  end,
  stop=function()s.controller:SamuraiTVStop();s.speaker:clear();s.pending=nil;s.entry=nil end})
 return s
end
local function tick(dt)
 age=age+math.max(0,math.min(dt or .016,.1))
 if not Game.GetPlayer()or not Game.VRInkWorldControllers then return end
 for i=#retiredSpeakers,1,-1 do
  local object=Game.FindEntityByID(retiredSpeakers[i])
  if object then exEntitySpawner.Despawn(object);table.remove(retiredSpeakers,i)end
 end
 local seen={}
 for _,c in ipairs(Game.VRInkWorldControllers())do
  if c:IsA('ComputerInkGameController')and c.SamuraiShowsTakeCommand then
   local owner=c:GetOwnerEntity()
   if owner and owner:GetDevicePS():SamuraiPCIsFloating()then
    local key=tostring(owner:GetEntityID().hash);seen[key]=true
    local s=sessions[key]
    if not s then s=create(c,owner);sessions[key]=s end
    s.controller=c;s.owner=owner
    if not c:SamuraiTVIsOpen()then if s.entry then s.player:cancel()end
    else
     local command=c:SamuraiShowsTakeCommand()
     if command==1 or command==4 then categories(s)
     elseif command==2 then s.player:cancel();c:SamuraiTVChannel(0)
     elseif command==3 and s.group then
      local queue={};for _,id in ipairs(Catalogue.groups[s.group].entries)do queue[#queue+1]=id end
      s.player:start(queue)
     elseif command>100 and command<=100+#Catalogue.groups then episodes(s,command-100)
     elseif command>1000 and Catalogue.entries[command-1000]then s.player:start({command-1000})end
     if s.entry and s.speaker:update() and s.pending then
      local e=s.pending;s.pending=nil;s.startedAt=age
      s.controller:SamuraiShowsPlay(e.video,e.audio_event,e.title)
     end
     if s.pending and age-s.startedAt>10 then
      print('[Samurai Shows] episode speaker startup timed out');s.player:cancel();categories(s)
     end
     if s.entry and not s.pending then
      local v=c:SamuraiShowsPlayback();s.time=v.x;s.duration=v.y
      s.player:update(v.x,v.y,v.z>.5,v.w>.5)
      if v.w<.5 then s.entry=nil end
      if s.entry and not s.player.seenPlaying and age-s.startedAt>10 then
       print('[Samurai Shows] video startup timed out');s.player:cancel();categories(s)
      end
     end
    end
   end
  end
 end
 for key,s in pairs(sessions)do if not seen[key]then if s.entry then pcall(function()s.player:cancel()end)end;sessions[key]=nil end end
 if age>=reportAt then
  reportAt=age+1;local data={at=os.time(),groups=#Catalogue.groups,clips=#Catalogue.entries,error=lastError,sessions={}}
  local voicePoint=Game.SamuraiTVVoiceRead()
  for key,s in pairs(sessions)do data.sessions[key]={clip=s.entry,time=s.time,duration=s.duration,voicesQueued=s.queued,voicesRejected=s.rejected,buttons=s.controller:SamuraiShowsGeometry(),voiceSourceStatus=s.voiceStatus,voiceSourcePosition={x=voicePoint.x,y=voicePoint.y,z=voicePoint.z,valid=voicePoint.w},voiceComponentPosition=s.voiceComponentPosition}end
  local f=io.open('shows-status.json','w');if f then f:write(json.encode(data));f:close()end
 end
end
registerForEvent('onUpdate',function(dt)
 local ok,why=pcall(tick,dt)
 if not ok and lastError~=tostring(why)then lastError=tostring(why);print('[Samurai Shows] '..lastError)end
end)
registerForEvent('onShutdown',function()for _,s in pairs(sessions)do pcall(function()s.player:cancel()end)end;sessions={}end)
