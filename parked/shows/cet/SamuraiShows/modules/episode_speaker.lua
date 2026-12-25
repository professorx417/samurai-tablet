local M={}
function M.new(api)
 local s={}
 function s:clear()
  if self.id then api.unbind();api.remove(self.id)end
  self.id=nil;self.ready=false
 end
 function s:begin(owner)
  self:clear();self.owner=owner
  self.id=api.spawn(owner)
  return self.id~=nil
 end
 function s:update()
  if not self.id then return false end
  local object=api.find(self.id)
  if not object then return false end
  api.move(object,self.owner)
  if not self.ready then api.bind(object);self.ready=true end
  return true
 end
 return s
end
return M
