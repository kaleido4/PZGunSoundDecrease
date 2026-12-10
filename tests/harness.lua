--[[
    Test harness: assertions and a mock of the bits of the Project Zomboid API
    the mod uses. The sound mock follows the game code (B42.23):
      * GameSound keeps a stored user volume as a float, clamped to 0..2,
        default 1;
      * GameSound.getUserVolume() answers 1 unless
        SystemDisabler.getEnableAdvancedSoundOptions() is on (the gate), and
        what the game plays is what getUserVolume() answers;
      * GameSounds.getSound creates a sound that does not exist;
      * GameSounds.saveINI writes the stored volume of every sound, as read
        through getUserVolume;
      * MainOptions:addSoundPanel draws the "Advanced" button when the gate is
        open.
--]]

MOD_FILE = ROOT .. "/Contents/mods/PZGunSoundDecrease/common/media/lua/client/GunSoundDecrease/GSD_Client.lua"

local passed, failed = 0, 0

function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("  ok   " .. name)
    else
        failed = failed + 1
        print("  FAIL " .. name .. ": " .. tostring(err))
    end
end

function finish(suite)
    print(suite .. ": " .. passed .. " passed, " .. failed .. " failed")
    if failed > 0 then error(suite .. ": " .. failed .. " test(s) failed") end
end

function eq(actual, expected, what)
    if actual ~= expected then
        error((what or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

function near(actual, expected, what)
    if math.abs(actual - expected) > 0.0001 then
        error((what or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

function javaList(t)
    return {
        size = function() return #t end,
        get = function(_, i) return t[i + 1] end,
    }
end

-- Rounds like a Java float, so code that compares with what it computed
-- instead of what the game reads back fails.
local function toFloat(v)
    return math.floor(v * 2 ^ 23 + 0.5) / 2 ^ 23
end

local function newItem(ranged, swingSound)
    return {
        isRanged = function() return ranged end,
        getSwingSound = function() return swingSound end,
    }
end

--[[
    Sets up a fresh game, before OnGameStart:
      soundNames  sounds that exist
      items       { { ranged, swingSound }, ... }
      sandbox     SandboxVars.PZGunSoundDecrease, or nil for none
    Returns the game state:
      sounds      by name; sound.stored is the stored user volume
      gate        SystemDisabler's advanced sound options flag
      created     names getSound made
      saved       the last sounds.ini written, by name
      handlers    by event
      panelGates  the gate seen by each addSoundPanel call
      screen      the per-sound screen ({ visible = bool }) once opened
--]]
function newGame(soundNames, items, sandbox)
    local game = { sounds = {}, gate = false, created = {}, handlers = {}, panelGates = {} }

    SystemDisabler = {
        getEnableAdvancedSoundOptions = function() return game.gate end,
        setEnableAdvancedSoundOptions = function(b) game.gate = b end,
    }

    local function newSound(name)
        local sound = { name = name, stored = 1 }
        function sound:getName() return self.name end
        function sound:getUserVolume()
            if not game.gate then return 1 end
            return self.stored
        end
        function sound:setUserVolume(v) self.stored = toFloat(math.max(0, math.min(2, v))) end
        return sound
    end
    for _, name in ipairs(soundNames) do game.sounds[name] = newSound(name) end

    local function sortedSounds()
        local list = {}
        for _, sound in pairs(game.sounds) do list[#list + 1] = sound end
        table.sort(list, function(a, b) return a.name < b.name end)
        return list
    end

    GameSounds = {
        isKnownSound = function(name) return game.sounds[name] ~= nil end,
        getSound = function(name)
            if not game.sounds[name] then
                game.sounds[name] = newSound(name)
                game.created[#game.created + 1] = name
            end
            return game.sounds[name]
        end,
        getCategories = function() return javaList({ "Item" }) end,
        getSoundsInCategory = function() return javaList(sortedSounds()) end,
        saveINI = function()
            game.saved = {}
            for name, sound in pairs(game.sounds) do game.saved[name] = sound:getUserVolume() end
        end,
    }
    game.saveINI = GameSounds.saveINI

    local itemList = {}
    for _, item in ipairs(items) do itemList[#itemList + 1] = newItem(item[1], item[2]) end
    getScriptManager = function()
        return { getAllItems = function() return javaList(itemList) end }
    end

    SandboxVars = sandbox and { PZGunSoundDecrease = sandbox } or {}

    MainOptions = { instance = {} }
    function MainOptions:addSoundPanel()
        game.panelGates[#game.panelGates + 1] = SystemDisabler.getEnableAdvancedSoundOptions()
    end

    local function event(name)
        game.handlers[name] = {}
        return { Add = function(fn) table.insert(game.handlers[name], fn) end }
    end
    Events = { OnGameStart = event("OnGameStart"), OnTickEvenPaused = event("OnTickEvenPaused") }

    GSD = nil
    dofile(MOD_FILE)
    return game
end

function fire(game, name)
    for _, fn in ipairs(game.handlers[name]) do fn() end
end

-- What the game plays the sound at (its user volume, through the gate).
function heard(game, name)
    return game.sounds[name]:getUserVolume()
end

-- Opens or closes vanilla's per-sound volume screen.
function showSoundScreen(game, visible)
    game.screen = game.screen or {}
    game.screen.visible = visible
    function game.screen:isReallyVisible() return self.visible end
    MainOptions.instance.gameSounds = game.screen
end

-- The vanilla firearms that matter for the tests, plus non-guns.
VANILLA_SOUNDS = {
    "M9Shoot", "M16Shoot", "M16ShootFullAuto", "JS2000ShotgunShoot",
    "M9Rack", "BaseballBatSwing", "PipeBombThrow", "Helicopter",
}
VANILLA_ITEMS = {
    { true, "M9Shoot" },
    { true, "M16Shoot" },
    { true, "JS2000ShotgunShoot" },
    { true, "JS2000ShotgunShoot" },   -- Shotgun and JS3T_Shotgun share it
    { false, "BaseballBatSwing" },
    { false, "PipeBombThrow" },
}
