-- THE TABLET'S GLASS: its size and its middle, in one place (2026-12-22). Read from our own model,
-- source\archive\samurai\tablet: tablet_large.mesh is 38.1 x 27.1 cm with the frame, and
-- handheld_tablet.ent puts the screen (terminalui) at MID on it, 32.5 x 18.3 cm. Until then every
-- file had its own copy of the numbers of tablet_c_neo_military.mesh, the game's tablet ours is made
-- from, which is 1.39 times smaller: 23.4 x 13.15 cm, its middle 3.8 cm too low on the picture.
local V=require('modules/tablet/space')
local M={W=.3252,H=.1829}
local MID={.0068,-.1356,.0108}   -- in the mesh's own space
-- The glass's middle and the mesh's axes in the world, or nil: x along the width (to the reader's
-- LEFT), y DOWN the picture, z out of the screen.
local COMPUTER   -- CName, made on first use
function M.of(object)
    COMPUTER=COMPUTER or CName.new('computer')
    local c=object and object:FindComponentByName(COMPUTER)
    if not c then return nil end
    local at,x,y,z=V.axes(c:GetLocalToWorld())
    if not at then return nil end
    return V.add(at,V.add(V.mul(x,MID[1]),V.add(V.mul(y,MID[2]),V.mul(z,MID[3])))),x,y,z
end
return M
