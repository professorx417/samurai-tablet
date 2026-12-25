-- Per-add-on standalone CET bridge; never starts the old VR Lua host or mechanics.
local M={}
local cfg,game,reached
local function record(state)
 local out=io.open('migration-status.json','w')
 if out then out:write(json.encode({schema=1,addon=cfg.addon,at=os.time(),state=state,target=cfg.target}));out:close() end
end
function M.install(gameApi)
 local f=io.open('migration.json','rb')
 assert(f,'Missing migration.json')
 local raw=f:read('*a');f:close()
 cfg=json.decode(raw)
 assert(cfg and cfg.schema==1,'Unsupported migration configuration')
 game=gameApi;reached=false
 if cfg.enabled==false then record('disabled-in-migration-config')
 else record('loaded-awaiting-game');print('[Samurai migration] '..cfg.addon..' loaded through standalone CET') end
 return cfg
end
function M.native(name)
 local allowed=false
 for _,candidate in ipairs(cfg.native_globals or {}) do if candidate==name then allowed=true;break end end
 assert(allowed,'Unlisted migration native: '..name)
  -- Cache only after the native's first use: registration can finish after CET loads files.
  local resolved
  return function(...)
   local api=type(game)=='function' and game() or game
   assert(api,'CET game API is not ready yet')
   resolved=resolved or api[name]
   assert(resolved,'VR native unavailable: '..name)
   if not reached then
    local function firstResult(...)
     reached=true;record('native-call-succeeded')
     return ...
    end
    return firstResult(resolved(...))
   end
   return resolved(...)
  end
end
return M
