local F={}
local function positive(v)return type(v)=='number'and v==v and v>0 and v<100000 end
function F.compute(m)
    if not m or not(positive(m.x)and positive(m.y)and positive(m.z)and positive(m.w))then return nil end
    local scale=math.max(1,math.min(3,m.x*.975/m.z))
    return{scale=scale,inset=math.max(0,(m.x-m.z*scale)/2)}
end
return F
