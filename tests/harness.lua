--[[
    Test harness: assertions and a mock of the bits of the Project Zomboid API
    the mod uses. The sound mock follows the game code (B42.23):
      * GameSound keeps its user volume as a float, clamped to 0..2, default 1;
      * GameSounds.getSound creates a sound that does not exist;
      * GameSounds.saveINI writes the current user volume of every sound.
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

local function newSound(name)
    local sound = { name = name, userVolume = 1 }
    function sound:getName() return self.name end
    function sound:getUserVolume() return self.userVolume end
    function sound:setUserVolume(v) self.userVolume = toFloat(math.max(0, math.min(2, v))) end
    return sound
end

local function newItem(ranged, swingSound)
    return {
        isRanged = function() return ranged end,
        getSwingSound = function() return swingSound end,
    }
end

--[[
    Sets up a fresh game:
      soundNames  sounds that exist
      items       { { ranged, swingSound }, ... }
      sandbox     SandboxVars.PZGunSoundDecrease, or nil for none
    Returns the game state: sounds by name, created (names getSound made),
    saved (the last sounds.ini written, by name), handlers (by event).
--]]
function newGame(soundNames, items, sandbox)
    local game = { sounds = {}, created = {}, saved = nil, saveCount = 0, handlers = {} }
    for _, name in ipairs(soundNames) do game.sounds[name] = newSound(name) end

    GameSounds = {
        isKnownSound = function(name) return game.sounds[name] ~= nil end,
        getSound = function(name)
            if not game.sounds[name] then
                game.sounds[name] = newSound(name)
                game.created[#game.created + 1] = name
            end
            return game.sounds[name]
        end,
        saveINI = function()
            game.saveCount = game.saveCount + 1
            game.saved = {}
            for name, sound in pairs(game.sounds) do game.saved[name] = sound.userVolume end
        end,
    }

    local itemList = {}
    for _, item in ipairs(items) do itemList[#itemList + 1] = newItem(item[1], item[2]) end
    getScriptManager = function()
        return { getAllItems = function() return javaList(itemList) end }
    end

    SandboxVars = sandbox and { PZGunSoundDecrease = sandbox } or {}

    local function event(name)
        game.handlers[name] = {}
        return { Add = function(fn) table.insert(game.handlers[name], fn) end }
    end
    Events = { OnGameStart = event("OnGameStart"), EveryOneMinute = event("EveryOneMinute") }

    GSD = nil
    dofile(MOD_FILE)
    return game
end

function fire(game, name)
    for _, fn in ipairs(game.handlers[name]) do fn() end
end

function volume(game, name)
    return game.sounds[name].userVolume
end

-- The vanilla firearms that matter for the tests, plus non-guns.
VANILLA_SOUNDS = {
    "M9Shoot", "M16Shoot", "M16ShootFullAuto", "JS2000ShotgunShoot",
    "M9Rack", "BaseballBatSwing", "PipeBombThrow", "AmbientRain",
}
VANILLA_ITEMS = {
    { true, "M9Shoot" },
    { true, "M16Shoot" },
    { true, "JS2000ShotgunShoot" },
    { true, "JS2000ShotgunShoot" },   -- Shotgun and JS3T_Shotgun share it
    { false, "BaseballBatSwing" },
    { false, "PipeBombThrow" },
}
