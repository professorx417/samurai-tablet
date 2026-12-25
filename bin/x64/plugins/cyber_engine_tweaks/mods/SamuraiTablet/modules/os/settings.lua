-- SamuraiOS settings, the CET half (the redscript half: r6\scripts\SamuraiTablet\SamuraiOS\Prefs.reds; the
-- app: Settings.reds).
--
-- The player's SamuraiOS settings are kept in settings.json in this folder, the same for every
-- save. Twice a second (companion.lua):
--   * a new SamuraiOS.Core.SamuraiOSPrefs system (each game start and each load makes one)
--     gets the saved values pushed in with Load();
--   * when the Settings app changed something (TakeChanged), the file is written again.
-- Other modules read the current values with M.get (ring.lua: vibration).
--
-- "debug" (2026-12-04; no switch in the app, set it in settings.json by hand): extra logging
-- for testing. It sets the global SamuraiTabletDebug for the Lua side and is pushed to the
-- redscript log (SamuraiOSLogSystem.SetDebug: SamuraiOSLog.Debug lines).
--
-- (How the tablet is taken out and held is not here: that is the game's Mod Settings page, mod_settings.lua.)

local M = {}

local SYSTEM = 'SamuraiOS.Core.SamuraiOSPrefs'
local LOG_SYSTEM = 'SamuraiOS.Log.SamuraiOSLogSystem'
local FILE = 'settings.json'
local Scripts = require('modules/scripts')

-- Every setting: its name in the file, its default and SamuraiOSPrefs' getter, in the file's order (a
-- new one also goes into the Load call in M.tick). debug has no getter: it is not the tablet's to change.
local SETTINGS = {
    { 'textStep', 0, 'TextStep' },
    { 'selectColour', 0, 'SelectColourIndex' },
    { 'clock12', false, 'IsClock12' },
    { 'quietTaps', false, 'IsQuietTaps' },
    { 'noBuzz', false, 'IsNoBuzz' },
    { 'tvVolume', -1, 'TvVolumeSaved' },
    { 'avSync', 0, 'AvSyncSaved' },
    { 'jobsByNewest', false, 'IsJobsByNewest' },
    { 'noRadioBar', false, 'IsNoRadioBar' },
    { 'favStations', '', 'FavStationsSaved' },
    { 'favContacts', '', 'FavContactsSaved' },
    { 'debug', false },
}
-- The saved values (defaults until the file is read).
local saved = {}
for _, s in ipairs(SETTINGS) do saved[s[1]] = s[2] end
local readDone = false

local function log(text) print('[SamuraiOS] settings: ' .. text) end

-- The favourites are texts (ids with commas between); without what would break the file.
local function plain(value) return (tostring(value or ''):gsub('[%c"\\]', '')) end

-- A value as its setting keeps it (default: that setting's), or nil when it is of another kind.
local function kept(value, default)
    if type(value) ~= type(default) then return nil end
    if type(value) == 'number' then return math.floor(value) end
    if type(value) == 'string' then return plain(value) end
    return value
end

local function readFile()
    readDone = true
    local f = io.open(FILE, 'r')
    if not f then log('no ' .. FILE .. ' yet: the defaults'); return end
    local text = f:read('*a') or ''
    f:close()
    -- CET's JSON reader (2026-12-04; was hand-written patterns). Only known keys of the
    -- right type are taken; anything else (an edited or damaged file) keeps the default.
    local ok, data = pcall(json.decode, text)
    if not ok or type(data) ~= 'table' then
        log('could not read ' .. FILE .. ': the defaults')
        return
    end
    for _, s in ipairs(SETTINGS) do
        local value = kept(data[s[1]], s[2])
        if value ~= nil then saved[s[1]] = value end
    end
    SamuraiTabletDebug = saved.debug == true
    log('read ' .. FILE .. (SamuraiTabletDebug and ' (debug on)' or ''))
end

local function writeFile()
    local lines = {}
    for _, s in ipairs(SETTINGS) do
        local value = saved[s[1]]
        local text = type(value) == 'number' and string.format('%d', value) or type(value) == 'string' and '"' .. value .. '"' or tostring(value)
        lines[#lines + 1] = '  "' .. s[1] .. '": ' .. text
    end
    local f = io.open(FILE, 'w')
    if not f then log('could not write ' .. FILE); return end
    f:write('{\n' .. table.concat(lines, ',\n') .. '\n}\n')
    f:close()
    log('saved to ' .. FILE)
end

-- The current value of one setting (the saved ones; updated as the app changes them).
function M.get(key) return saved[key] end

function M.tick()
    if not readDone then readFile() end
    local system = Scripts.get(SYSTEM)
    if not system then return end
    if not system:IsLoaded() then
        system:Load(saved.textStep, saved.selectColour, saved.clock12, saved.quietTaps, saved.noBuzz, saved.tvVolume, saved.avSync,
            saved.jobsByNewest, saved.noRadioBar, saved.favStations, saved.favContacts)
        -- The log system is made anew with the prefs (each game start and load): debug with it.
        local logs = Scripts.get(LOG_SYSTEM)
        if logs then logs:SetDebug(saved.debug == true) end
        return
    end
    if system:TakeChanged() then
        for _, s in ipairs(SETTINGS) do
            if s[3] then
                local value = kept(system[s[3]](system), s[2])
                if value ~= nil then saved[s[1]] = value end
            end
        end
        writeFile()
    end
end

return M
