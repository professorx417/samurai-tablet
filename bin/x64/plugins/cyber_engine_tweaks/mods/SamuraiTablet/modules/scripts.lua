-- SamuraiOS's redscript systems, looked up by name in one place (2026-12-24): Scripts.get('SamuraiOS.X.Y'),
-- nil when the game has none (yet). Only the names are kept, made on first use: each load makes the
-- systems anew.
local M = {}
local names = {}

function M.get(system)
    local n = names[system]
    if not n then n = CName.new(system); names[system] = n end
    return Game.GetScriptableSystemsContainer():Get(n)
end

return M
