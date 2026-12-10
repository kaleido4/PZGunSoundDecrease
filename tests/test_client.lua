dofile(ROOT .. "/tests/harness.lua")

local function startGame(sandbox, soundNames, items)
    local game = newGame(soundNames or VANILLA_SOUNDS, items or VANILLA_ITEMS, sandbox)
    fire(game, "OnGameStart")
    return game
end

print("GSD_Client")

test("finds the shot sounds of ranged weapons, with their full-auto loop", function()
    newGame(VANILLA_SOUNDS, VANILLA_ITEMS, nil)
    local names = GSD.findGunshotSounds()
    eq(table.concat(names, ","), "JS2000ShotgunShoot,M16Shoot,M16ShootFullAuto,M9Shoot", "sounds")
end)

test("skips sounds that do not exist and never creates one", function()
    local game = startGame({ GunshotVolume = 50 }, { "M9Shoot" }, {
        { true, "M9Shoot" },
        { true, "ModdedGunShoot" },   -- a gun mod whose sound script is missing
        { true, "" },
        { true, nil },
    })
    eq(table.concat(GSD.sounds, ","), "M9Shoot", "sounds")
    eq(#game.created, 0, "sounds created")
end)

test("sets gunshots to the sandbox percent and leaves other sounds alone", function()
    local game = startGame({ GunshotVolume = 50 })
    near(volume(game, "M9Shoot"), 0.5, "M9Shoot")
    near(volume(game, "M16Shoot"), 0.5, "M16Shoot")
    near(volume(game, "M16ShootFullAuto"), 0.5, "M16ShootFullAuto")
    near(volume(game, "JS2000ShotgunShoot"), 0.5, "JS2000ShotgunShoot")
    eq(volume(game, "M9Rack"), 1, "M9Rack")
    eq(volume(game, "BaseballBatSwing"), 1, "BaseballBatSwing")
    eq(volume(game, "PipeBombThrow"), 1, "PipeBombThrow")
end)

test("0 mutes, 100 leaves them as they are", function()
    local game = startGame({ GunshotVolume = 0 })
    eq(volume(game, "M9Shoot"), 0, "at 0")
    game = startGame({ GunshotVolume = 100 })
    eq(volume(game, "M9Shoot"), 1, "at 100")
end)

test("uses 50 when the option is missing, and clamps odd values", function()
    eq(startGame(nil) and GSD.getFactor(), 0.5, "missing")
    startGame({ GunshotVolume = 250 })
    eq(GSD.getFactor(), 1, "too high")
    startGame({ GunshotVolume = -5 })
    eq(GSD.getFactor(), 0, "too low")
end)

test("scales the player's own per-sound volume", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    game.sounds.M9Shoot:setUserVolume(0.8)   -- from sounds.ini
    game.sounds.M16Shoot:setUserVolume(1.6)
    fire(game, "OnGameStart")
    near(volume(game, "M9Shoot"), 0.4, "M9Shoot")
    near(volume(game, "M16Shoot"), 0.8, "M16Shoot")
end)

test("does not compound when applied again", function()
    local game = startGame({ GunshotVolume = 50 })
    GSD.apply(0.5)
    GSD.apply(0.5)
    near(volume(game, "M9Shoot"), 0.5, "M9Shoot")
end)

test("picks up a changed sandbox value on the next in-game minute", function()
    local game = startGame({ GunshotVolume = 50 })
    SandboxVars.PZGunSoundDecrease.GunshotVolume = 20
    fire(game, "EveryOneMinute")
    near(volume(game, "M9Shoot"), 0.2, "after the change")
    SandboxVars.PZGunSoundDecrease.GunshotVolume = 100
    fire(game, "EveryOneMinute")
    eq(volume(game, "M9Shoot"), 1, "back to 100")
end)

test("does nothing on a minute when the value did not change", function()
    local game = startGame({ GunshotVolume = 50 })
    local applies = 0
    local apply = GSD.apply
    GSD.apply = function(f) applies = applies + 1; apply(f) end
    fire(game, "EveryOneMinute")
    fire(game, "EveryOneMinute")
    eq(applies, 0, "applies")
end)

test("sounds.ini gets the player's own volumes, and the game stays lowered", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 30 })
    game.sounds.M9Shoot:setUserVolume(0.8)
    fire(game, "OnGameStart")
    GameSounds.saveINI()
    eq(game.saveCount, 1, "saves")
    near(game.saved.M9Shoot, 0.8, "saved M9Shoot")
    eq(game.saved.M16Shoot, 1, "saved M16Shoot")
    eq(game.saved.M9Rack, 1, "saved M9Rack")
    near(volume(game, "M9Shoot"), 0.24, "M9Shoot after the save")
    near(volume(game, "M16Shoot"), 0.3, "M16Shoot after the save")
end)

test("a gunshot changed in the per-sound panel is saved as the player's own", function()
    local game = startGame({ GunshotVolume = 50 })
    game.sounds.M9Shoot:setUserVolume(0.6)   -- dragged in Options > Audio > Advanced
    GameSounds.saveINI()                     -- the panel saves on close
    near(game.saved.M9Shoot, 0.6, "saved M9Shoot")
    eq(game.saved.M16Shoot, 1, "saved M16Shoot")
    near(volume(game, "M9Shoot"), 0.3, "M9Shoot after the save")
end)

test("saving before the game started writes the volumes unchanged", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    GameSounds.saveINI()
    eq(game.saveCount, 1, "saves")
    eq(game.saved.M9Shoot, 1, "saved M9Shoot")
    eq(volume(game, "M9Shoot"), 1, "M9Shoot")
end)

test("re-lowers the gunshots even when the save fails", function()
    local game = startGame({ GunshotVolume = 50 })
    GSD.originalSaveINI = function() error("disk full") end
    local ok = pcall(GameSounds.saveINI)
    eq(ok, false, "error passed on")
    near(volume(game, "M9Shoot"), 0.5, "M9Shoot")
end)

test("wraps saveINI only once when the file is loaded again", function()
    local game = startGame({ GunshotVolume = 50 })
    dofile(MOD_FILE)
    GameSounds.saveINI()
    eq(game.saveCount, 1, "saves")
    eq(game.saved.M9Shoot, 1, "saved M9Shoot")
end)

finish("GSD_Client")
