-- WHERE THE TABLET WAITS IN EACH VEHICLE (2026-12-24, the user's rules; tablet.lua THE CAR KEEPS IT uses this).
--
-- One spot per kind of vehicle, in the vehicle's own frame as pin.lua keeps it, in car_spots.json in this mod's
-- folder: the same for every save. No spot = it was never let go of there, or was put away there since.
--
-- THE KIND, from the record's name: Vehicle.v_sport2_quadra_type66_nomad_player_03 -> v_sport2_quadra_type66_nomad.
-- The class, the make and the model, and of the rest only the words that mean another cabin (the game's archives
-- have an interior of their own for these, 2026-12-24); so the player's car, a street one and a gang's share a spot.
-- (Not the record's own Model: the game's list of models lacks many cars, the Hella, the Caliburn, the Porsche.)
-- Any other name, such as a car another mod adds, is a kind of its own.
local C={}
local FILE='car_spots.json'
local CABINS={nomad=true,pickup=true,suv=true,cabrio=true,targa=true,bmf=true,hearse=true}
local spots=nil   -- kind -> {x, y, z, i, j, k, r}
local function log(s)print('[Samurai Tablet] cars: '..s)end

function C.key(record)
    local name=tostring(record or ''):gsub('^Vehicle%.','')
    if name==''then return nil end
    local words={}
    for w in name:gmatch('[^_]+')do words[#words+1]=w end
    if words[1]~='v'or #words<4 then return name end
    local key=table.concat(words,'_',1,4)
    for i=5,#words do if CABINS[words[i]]then key=key..'_'..words[i]end end
    return key
end

-- Seven numbers that can be a place in a vehicle: within 15 m, and a true rotation.
local function sound(t)
    if type(t)~='table'then return false end
    for i=1,7 do if type(t[i])~='number'or t[i]~=t[i]then return false end end
    local n=t[4]^2+t[5]^2+t[6]^2+t[7]^2
    return math.abs(t[1])<15 and math.abs(t[2])<15 and math.abs(t[3])<15 and math.abs(n-1)<.05
end
local function read()
    if spots then return end
    spots={}
    local f=io.open(FILE,'r')
    if not f then return end
    local text=f:read('*a')or''
    f:close()
    local ok,data=pcall(json.decode,text)
    if not ok or type(data)~='table'then log('could not read '..FILE..': no spots');return end
    local n=0
    for key,t in pairs(data)do if type(key)=='string'and sound(t)then spots[key]=t;n=n+1 end end
    log(n..' vehicle(s) with a spot')
end
local function write()
    local keys={}
    for key in pairs(spots)do keys[#keys+1]=key end
    table.sort(keys)
    local lines={}
    for _,key in ipairs(keys)do
        local t=spots[key]
        lines[#lines+1]=string.format('  "%s": [%.4f, %.4f, %.4f, %.6f, %.6f, %.6f, %.6f]',(key:gsub('[%c"\\]','')),t[1],t[2],t[3],t[4],t[5],t[6],t[7])
    end
    local f=io.open(FILE,'w')
    if not f then log('could not write '..FILE);return end
    f:write('{\n'..table.concat(lines,',\n')..'\n}\n')
    f:close()
end

-- The spot of a kind: its position and rotation in the vehicle's frame, or nil.
function C.get(key)
    read()
    local t=spots[key]
    if not t then return nil end
    return {t[1],t[2],t[3]},Quaternion.new(t[4],t[5],t[6],t[7])
end
function C.save(key,pos,rot)
    read()
    local t={pos[1],pos[2],pos[3],rot.i,rot.j,rot.k,rot.r}
    if not sound(t)then log('not kept: no true place');return false end
    spots[key]=t
    write()
    log(string.format('%s keeps it here (%.2f, %.2f, %.2f)',key,pos[1],pos[2],pos[3]))
    return true
end
function C.forget(key)
    read()
    if not spots[key]then return false end
    spots[key]=nil
    write()
    log(key..': put away there, it no longer comes out by itself')
    return true
end
return C
