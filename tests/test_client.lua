dofile(ROOT .. "/tests/harness.lua")

local function startGame(sandbox, soundNames, items)
    local game = newGame(soundNames or VANILLA_SOUNDS, items or VANILLA_ITEMS, sandbox)
    fire(game, "OnGameStart")
    return game
end

local function tick(game)
    fire(game, "OnTickEvenPaused")
end

print("GSD_Client")

-- The mock itself: the game ignores stored volumes while the gate is shut.
test("a stored volume is not heard while the gate is shut", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, nil)
    game.sounds.M9Shoot:setUserVolume(0.5)
    eq(heard(game, "M9Shoot"), 1, "heard")
end)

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

test("the game plays gunshots at the sandbox percent, other sounds unchanged", function()
    local game = startGame({ GunshotVolume = 50 })
    eq(game.gate, true, "gate")
    near(heard(game, "JS2000ShotgunShoot"), 0.5, "JS2000ShotgunShoot")
    near(heard(game, "M9Shoot"), 0.5, "M9Shoot")
    near(heard(game, "M16Shoot"), 0.5, "M16Shoot")
    near(heard(game, "M16ShootFullAuto"), 0.5, "M16ShootFullAuto")
    eq(heard(game, "M9Rack"), 1, "M9Rack")
    eq(heard(game, "BaseballBatSwing"), 1, "BaseballBatSwing")
    eq(heard(game, "Helicopter"), 1, "Helicopter")
end)

test("0 mutes", function()
    local game = startGame({ GunshotVolume = 0 })
    eq(heard(game, "JS2000ShotgunShoot"), 0, "heard")
end)

test("100 leaves the game as it was: gate shut, nothing touched", function()
    local game = startGame({ GunshotVolume = 100 })
    tick(game)
    eq(game.gate, false, "gate")
    eq(game.sounds.M9Shoot.stored, 1, "stored M9Shoot")
end)

test("uses 50 when the option is missing, and clamps odd values", function()
    eq(startGame(nil) and GSD.getFactor(), 0.5, "missing")
    startGame({ GunshotVolume = 250 })
    eq(GSD.getFactor(), 1, "too high")
    startGame({ GunshotVolume = -5 })
    eq(GSD.getFactor(), 0, "too low")
end)

test("volumes from sounds.ini that the game ignored stay ignored when the mod opens the gate", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    game.sounds.M9Rack:setUserVolume(0.4)    -- loaded from sounds.ini, gate shut
    game.sounds.M9Shoot:setUserVolume(0.8)
    fire(game, "OnGameStart")
    eq(heard(game, "M9Rack"), 1, "M9Rack")
    near(heard(game, "M9Shoot"), 0.5, "M9Shoot")
    eq(GSD.ownGate, true, "own gate")
end)

test("under another mod's gate, keeps the player's volumes and scales them", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    game.gate = true                          -- an advanced sound options mod
    game.sounds.M9Rack:setUserVolume(0.4)
    game.sounds.M9Shoot:setUserVolume(0.8)
    fire(game, "OnGameStart")
    near(heard(game, "M9Rack"), 0.4, "M9Rack")
    near(heard(game, "M9Shoot"), 0.4, "M9Shoot")
    eq(GSD.ownGate, nil, "own gate")
end)

test("rides Shadowcopter's gate and takes it over when Shadowcopter shuts it", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 30 })
    -- Shadowcopter engages first: opens the gate, lowers the helicopter.
    game.gate = true
    game.sounds.Helicopter:setUserVolume(0.2)
    fire(game, "OnGameStart")
    near(heard(game, "JS2000ShotgunShoot"), 0.3, "shotgun while riding")
    near(heard(game, "Helicopter"), 0.2, "helicopter left alone")
    -- Its slider goes back to 100: it restores the helicopter and shuts the gate.
    game.sounds.Helicopter:setUserVolume(1)
    game.gate = false
    tick(game)
    eq(game.gate, true, "gate open again")
    near(heard(game, "JS2000ShotgunShoot"), 0.3, "shotgun after the takeover")
    eq(GSD.ownGate, true, "own gate")
end)

test("does not compound when applied again", function()
    local game = startGame({ GunshotVolume = 50 })
    GSD.apply(0.5)
    GSD.apply(0.5)
    near(heard(game, "M9Shoot"), 0.5, "M9Shoot")
end)

test("picks up a changed sandbox value on the next tick", function()
    local game = startGame({ GunshotVolume = 50 })
    SandboxVars.PZGunSoundDecrease.GunshotVolume = 20
    tick(game)
    near(heard(game, "M9Shoot"), 0.2, "after the change")
end)

test("going to 100 mid-game puts the gunshots back", function()
    local game = startGame({ GunshotVolume = 50 })
    SandboxVars.PZGunSoundDecrease.GunshotVolume = 100
    tick(game)
    eq(heard(game, "M9Shoot"), 1, "M9Shoot")
    SandboxVars.PZGunSoundDecrease.GunshotVolume = 40
    tick(game)
    near(heard(game, "M9Shoot"), 0.4, "lowered again")
end)

test("touches no sound on a tick when nothing changed", function()
    local game = startGame({ GunshotVolume = 50 })
    local applies = 0
    local apply = GSD.apply
    GSD.apply = function(f) applies = applies + 1; apply(f) end
    tick(game)
    tick(game)
    eq(applies, 0, "applies")
end)

test("while the per-sound screen is open the gunshots are the player's, and a change there is kept", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    game.gate = true                          -- the screen needs another mod's gate
    fire(game, "OnGameStart")
    showSoundScreen(game, true)
    tick(game)
    eq(heard(game, "M9Shoot"), 1, "M9Shoot while open")
    game.sounds.M9Shoot:setUserVolume(0.6)    -- dragged by the player
    GameSounds.saveINI()                      -- saved on close
    showSoundScreen(game, false)
    tick(game)
    near(game.saved.M9Shoot, 0.6, "saved M9Shoot")
    eq(game.saved.M16Shoot, 1, "saved M16Shoot")
    near(heard(game, "M9Shoot"), 0.3, "M9Shoot after")
    near(heard(game, "M16Shoot"), 0.5, "M16Shoot after")
end)

test("hides the Advanced button while the gate is the mod's", function()
    local game = startGame({ GunshotVolume = 50 })
    MainOptions:addSoundPanel()
    eq(game.panelGates[1], false, "gate while building")
    eq(game.gate, true, "gate after")
end)

test("leaves the Advanced button to another mod's gate", function()
    local game = newGame(VANILLA_SOUNDS, VANILLA_ITEMS, { GunshotVolume = 50 })
    game.gate = true
    fire(game, "OnGameStart")
    MainOptions:addSoundPanel()
    eq(game.panelGates[1], true, "gate while building")
end)

test("does not wrap GameSounds.saveINI (B42.23 blocks writes with a mod on the stack)", function()
    local game = startGame({ GunshotVolume = 50 })
    eq(GameSounds.saveINI, game.saveINI, "saveINI")
end)

test("loading the file again adds no second hook or handler", function()
    local game = startGame({ GunshotVolume = 50 })
    dofile(MOD_FILE)
    MainOptions:addSoundPanel()
    eq(#game.panelGates, 1, "panel builds")
    eq(#game.handlers.OnTickEvenPaused, 1, "tick handlers")
    eq(#game.handlers.OnGameStart, 1, "start handlers")
end)

finish("GSD_Client")
