--[[
    Gun Sound Decrease - lowers the gunshots you hear, by a sandbox option.

    Every game sound has a user volume (GameSound.userVolume, 0 to 2, default
    1). What you hear is the sound script's volume times it
    (GameSoundClip.getEffectiveVolume, B42.23), so the mod sets the user volume
    of each gunshot sound to the sandbox percent of what the game would play.

    The catch: GameSound.getUserVolume() answers 1 unless
    SystemDisabler.getEnableAdvancedSoundOptions() is on, and the released game
    never turns it on. So the mod turns it on ("the gate"), which owes:
      * The gate is global: every sound's stored user volume starts being read,
        including values loaded from sounds.ini that the game was ignoring. So
        when the mod opens the gate itself, every sound is set to 1 first,
        which is what the game was playing them at.
      * The gate draws the hidden "Advanced" button in Options > Audio. Its
        per-sound screen saves every sound's stored volume to sounds.ini, so it
        would save the lowered gunshots. While the gate is the mod's,
        MainOptions:addSoundPanel (the only place the button is drawn) runs with
        the gate shut.
      * Another mod may hold the gate: Shadowcopter does for its helicopter
        slider, and advanced sound options mods do. A gate found open is left
        as it is, and its stored volumes are the player's. If its owner shuts
        it, the mod opens it again on the next tick. The mod never shuts it
        itself: leaving a save does (IngameState.exit -> SystemDisabler.Reset).
      * Under another mod's gate the per-sound screen can be shown. While it is
        open the gunshots go back to what the game would play them at, so the
        screen shows and saves those. A change made there is kept and lowered
        once the screen closes.

    GameSounds.saveINI is not wrapped: from B42.23, ConfigFile.write refuses to
    run while any mod function is on the call stack (LuaManager.
    disallowModCallers), so a wrapper would stop the screen from saving.

    Zombies are not affected: what they hear comes from the weapon's
    SoundRadius and the Firearm Noise Multiplier sandbox option.

    Gunshot sounds are the SwingSound of every ranged weapon script (all vanilla
    firearms, and gun mods that bring their own sound scripts), plus its
    "FullAuto" variant, which ISReloadWeaponAction.attackHook loops in
    automatic fire mode.

    Leaving a save resets every sound and the gate (GameSounds.Reset,
    SystemDisabler.Reset), so nothing reaches the main menu or another save.

    Sandbox options have no change event, so every tick (paused too) checks the
    percent, the gate and the per-sound screen. That is a few table lookups and
    one Java call; the sounds themselves are only touched when one changed.
--]]

GSD = GSD or {}

GSD.DEFAULT_PERCENT = 50

-- State for this game session (the Lua state is rebuilt for each save):
--   sounds   names of the gunshot sounds, found on the first apply
--   base     [name] = what the game would play the sound at without the mod
--   applied  [name] = the user volume the mod set, as the game read it back
--   factor   the factor applied, nil while the gunshots are not lowered
--   ownGate  the mod opened the gate (it was shut)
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

-- Opens the gate if it is shut. Until now the game played every sound at 1,
-- whatever its stored volume, so stored volumes other than 1 are set to 1.
function GSD.openGate()
    if SystemDisabler.getEnableAdvancedSoundOptions() then return end
    SystemDisabler.setEnableAdvancedSoundOptions(true)
    GSD.ownGate = true
    local categories = GameSounds.getCategories()
    for i = 0, categories:size() - 1 do
        local sounds = GameSounds.getSoundsInCategory(categories:get(i))
        for j = 0, sounds:size() - 1 do
            local sound = sounds:get(j)
            if sound:getUserVolume() ~= 1 then sound:setUserVolume(1) end
        end
    end
end

-- Lowers every gunshot sound to factor times what the game would play it at.
function GSD.apply(factor)
    GSD.openGate()
    GSD.sounds = GSD.sounds or GSD.findGunshotSounds()
    for _, name in ipairs(GSD.sounds) do
        local sound = GameSounds.getSound(name)
        local current = sound:getUserVolume()
        -- Not set by the mod yet, or changed since (the gate was opened again,
        -- the per-sound screen): it is what the game plays the sound at.
        if current ~= GSD.applied[name] then
            GSD.base[name] = current
        end
        sound:setUserVolume(math.max(0, math.min(2, GSD.base[name] * factor)))
        -- The game keeps a float: compare with what it reads back.
        GSD.applied[name] = sound:getUserVolume()
    end
    GSD.factor = factor
end

-- Puts the gunshots back to what the game would play them at. A sound changed
-- by someone else since keeps the new value.
function GSD.release()
    for name, applied in pairs(GSD.applied) do
        if GameSounds.isKnownSound(name) then
            local sound = GameSounds.getSound(name)
            if sound:getUserVolume() == applied then
                sound:setUserVolume(GSD.base[name])
            end
        end
    end
    GSD.applied = {}
    GSD.factor = nil
end

-- Is vanilla's per-sound volume screen on screen?
function GSD.soundScreenOpen()
    local options = MainOptions and MainOptions.instance
    local screen = options and options.gameSounds
    return screen ~= nil and screen:isReallyVisible() == true
end

function GSD.tick()
    local factor = GSD.getFactor()
    if factor >= 1 or GSD.soundScreenOpen() then
        if GSD.factor then GSD.release() end
    elseif factor ~= GSD.factor or not SystemDisabler.getEnableAdvancedSoundOptions() then
        GSD.apply(factor)
    end
end

-- Keeps the "Advanced" button hidden while the gate is the mod's. The guard is
-- on the MainOptions table, which a debug Lua reload replaces with a fresh one.
function GSD.hookSoundPanel()
    if not (MainOptions and MainOptions.addSoundPanel) or MainOptions.GSD_hooked then return end
    MainOptions.GSD_hooked = true
    local addSoundPanel = MainOptions.addSoundPanel
    function MainOptions:addSoundPanel(...)
        local ours = GSD.ownGate and SystemDisabler.getEnableAdvancedSoundOptions()
        if ours then SystemDisabler.setEnableAdvancedSoundOptions(false) end
        addSoundPanel(self, ...)
        if ours then SystemDisabler.setEnableAdvancedSoundOptions(true) end
    end
end

-- At file load, because vanilla builds the options screen from its own
-- OnGameStart handler, before ours runs; again at game start in case
-- MainOptions was not defined yet.
GSD.hookSoundPanel()
-- Added once, and calling through GSD so a debug Lua reload runs the new code.
if not GSD.eventsAdded then
    GSD.eventsAdded = true
    Events.OnGameStart.Add(function()
        GSD.hookSoundPanel()
        GSD.tick()
    end)
    Events.OnTickEvenPaused.Add(function() GSD.tick() end)
end
