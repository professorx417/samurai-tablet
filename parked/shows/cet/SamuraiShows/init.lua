-- CET events are registered during initial evaluation. Legacy modules load once
-- Game exists, with their callbacks collected into these initial dispatchers.
local handlers={onInit={},onUpdate={},onShutdown={},onDraw={},onOverlayOpen={},onOverlayClose={}}
local implementation={}
local overlay,started=false,false
local realRegister=registerForEvent
local function emit(event,...)
 for _,callback in ipairs(handlers[event])do callback(...)end
end
realRegister('onInit',function()
 registerForEvent=function(event,callback)
  assert(handlers[event],'Unsupported migrated lifecycle event '..tostring(event))
  handlers[event][#handlers[event]+1]=callback
 end
 local ok,result,why=pcall(require,'legacy_init')
 registerForEvent=realRegister
 if not ok or type(result)~='table' then error('Migrated addon startup: '..tostring(ok and why or result))end
 implementation=result
 emit('onInit')
 started=true
end)
realRegister('onUpdate',function(dt)if started then emit('onUpdate',dt)end end)
realRegister('onShutdown',function()emit('onShutdown')end)
realRegister('onOverlayOpen',function()overlay=true;if started then emit('onOverlayOpen')end end)
realRegister('onOverlayClose',function()overlay=false;if started then emit('onOverlayClose')end end)
realRegister('onDraw',function()
 if started and overlay and Game.GetPlayer() and not GetSingleton('inkMenuScenario'):GetSystemRequestsHandler():IsPreGame()then emit('onDraw')end
end)
return setmetatable({},{__index=function(_,key)return implementation[key]end})
