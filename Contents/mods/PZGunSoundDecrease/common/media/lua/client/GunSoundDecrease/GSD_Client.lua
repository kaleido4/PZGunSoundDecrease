--[[
    Gun Sound Decrease - lowers the gunshots you hear, by a sandbox option.

    Every game sound has a user volume (GameSound.userVolume, 0 to 2, default 1).
    What you hear is the sound script's volume times that user volume
    (GameSoundClip.getEffectiveVolume, B42.23). The game's own per-sound panel
    (Options > Audio > Advanced, hidden in release builds) sets it and saves it
    to Zomboid/sounds.ini. The mod sets the user volume of each gunshot sound to
    the player's own value times the sandbox percent.

    Zombies are not affected: what they hear comes from the weapon's
    SoundRadius and the Firearm Noise Multiplier sandbox option, not from these
    volumes.

    Gunshot sounds are the SwingSound of every ranged weapon script (all vanilla
    firearms, and gun mods that bring their own sound scripts), plus its
    "FullAuto" variant, which ISReloadWeaponAction.attackHook loops in automatic
    fire mode.

    Leaving a save resets every sound (IngameState.exit and Core.ResetLua call
    GameSounds.Reset, and reloaded sound scripts start at 1) and sounds.ini is
    read again on the next load, so the lowered volumes never reach the main
    menu or another save. They could only leak through GameSounds.saveINI,
    which writes the current volumes of all sounds, so it is wrapped to write
    the player's own values instead.

    Sandbox options have no change event, so the percent is checked once per
    in-game minute: an admin changing it in MP takes effect right away.
--]]

GSD = GSD or {}

GSD.DEFAULT_PERCENT = 50

-- State for this game session (the Lua state is rebuilt for each save):
--   sounds   names of the gunshot sounds, found on the first apply
--   base     [name] = the player's own user volume, the one sounds.ini holds
--   applied  [name] = the user volume the mod set, as the game read it back
--   factor   the factor in use, nil before the first apply
GSD.base = GSD.base or {}
GSD.applied = GSD.applied or {}

-- The sandbox percent as a factor, 0 to 1.
function GSD.getFactor()
    local vars = SandboxVars and SandboxVars.PZGunSoundDecrease
    local percent = tonumber(vars and vars.GunshotVolume) or GSD.DEFAULT_PERCENT
    return math.max(0, math.min(100, percent)) / 100
end

-- Names of the gunshot sounds this game has, sorted. Only known sounds are
-- kept: GameSounds.getSound creates a sound that does not exist.
function GSD.findGunshotSounds()
    local names, seen = {}, {}
    local function add(name)
        if name and name ~= "" and not seen[name] and GameSounds.isKnownSound(name) then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    local items = getScriptManager():getAllItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if item:isRanged() then
            local sound = item:getSwingSound()
            if sound and sound ~= "" then
                add(sound)
                add(sound .. "FullAuto")
            end
        end
    end
    table.sort(names)
    return names
end

-- Sets every gunshot sound to the player's own volume times factor.
function GSD.apply(factor)
    GSD.sounds = GSD.sounds or GSD.findGunshotSounds()
    for _, name in ipairs(GSD.sounds) do
        local sound = GameSounds.getSound(name)
        local current = sound:getUserVolume()
        -- Not set by the mod yet, or changed in the per-sound panel since: it
        -- is the player's own volume.
        if current ~= GSD.applied[name] then
            GSD.base[name] = current
        end
        sound:setUserVolume(math.max(0, math.min(2, GSD.base[name] * factor)))
        -- The game keeps a float: compare with what it reads back.
        GSD.applied[name] = sound:getUserVolume()
    end
    GSD.factor = factor
end

-- Puts back the player's own volumes. A sound changed in the per-sound panel
-- keeps the new value, which becomes their own.
function GSD.restore()
    for name, applied in pairs(GSD.applied) do
        if GameSounds.isKnownSound(name) then
            local sound = GameSounds.getSound(name)
            local current = sound:getUserVolume()
            if current == applied then
                sound:setUserVolume(GSD.base[name])
            else
                GSD.base[name] = current
            end
        end
    end
    GSD.applied = {}
end

-- Applies the sandbox percent if it changed.
function GSD.update()
    local factor = GSD.getFactor()
    if factor ~= GSD.factor then
        GSD.apply(factor)
    end
end

-- Makes sounds.ini get the player's own volumes, not the lowered ones.
function GSD.wrapSaveINI()
    if GSD.originalSaveINI or not (GameSounds and GameSounds.saveINI) then return end
    GSD.originalSaveINI = GameSounds.saveINI
    GameSounds.saveINI = function()
        local factor = GSD.factor
        if factor == nil then return GSD.originalSaveINI() end
        GSD.restore()
        local ok, err = pcall(GSD.originalSaveINI)
        GSD.apply(factor)
        if not ok then error(err) end
    end
end

GSD.wrapSaveINI()
Events.OnGameStart.Add(GSD.update)
Events.EveryOneMinute.Add(GSD.update)
