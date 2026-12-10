# Gun Sound Decrease

Project Zomboid (Build 42) mod that adds a sandbox option to turn down the gunshots you hear.

- Covers every vanilla gun, including the M16's full-auto loop, and gun mods that use their own sound scripts.
- Only changes what you hear. Zombies hear your shots exactly as before (vanilla **Firearm Noise Multiplier**).
- Reload, rack, equip and other gun sounds are left alone. They are quiet already.
- Can be added to existing saves.

## Sandbox options

| Option | Values | Default |
|---|---|---|
| Gunshot Volume | 0-100 | 50 |

100 leaves gunshots as they are, 0 mutes them. Volume is linear, and our ears are not: 50 is clearly quieter but not half as loud. About 30 sounds half as loud.

The value is checked every tick, so a change (an MP admin, or a sandbox editor mod) takes effect right away. In MP the server's value applies to everyone.

## How it works

Every game sound has a user volume (`GameSound.userVolume`, 0 to 2, default 1). What you hear is the sound script's volume times that user volume (`GameSoundClip.getEffectiveVolume`, B42.23). The sound emitter reads it every tick and pushes it to the FMOD event, before the event starts. The game's own per-sound screen (Options > Audio > Advanced) sets it and saves it to `Zomboid/sounds.ini`.

The catch: `GameSound.getUserVolume()` answers 1 unless `SystemDisabler.getEnableAdvancedSoundOptions()` is on, and the released game never turns it on. It is the only thing in Java that reads that flag. The same flag draws the Advanced button (`MainOptions:addSoundPanel`). So setting a user volume does nothing until the flag is on. The mod turns it on ("the gate"), and that comes with obligations:

- **The gate is global.** Every sound's stored volume starts being read, including values loaded from `sounds.ini` that the game was ignoring. So when the mod opens the gate itself, it first sets every sound to 1, which is what the game was playing them at.
- **The gate shows the hidden Advanced button.** Its per-sound screen saves every sound's stored volume, so it would save the lowered gunshots. While the gate is the mod's, `MainOptions:addSoundPanel` runs with the gate shut, so the button stays hidden.
- **Other mods may hold the gate.** Shadowcopter does for its helicopter volume slider, and advanced sound options mods turn it on at boot. A gate found open is left as it is: its stored volumes are the player's, and the gunshots are scaled from them. If its owner shuts it (Shadowcopter does when its slider goes back to 100), the mod opens it again on the next tick. The mod never shuts the gate. Leaving a save does (`IngameState.exit` calls `SystemDisabler.Reset`).
- **The per-sound screen under another mod's gate.** While it is open, the gunshots go back to what the game would play them at, so the screen shows and saves those. A change made there is kept, and the sandbox percent applies to it once the screen closes.

`GameSounds.saveINI` is not wrapped. From B42.23, `ConfigFile.write` refuses to run while any mod function is on the call stack (`LuaManager.disallowModCallers`), so a wrapper would stop the screen from saving.

Other details:

- **Which sounds:** the `SwingSound` of every ranged weapon script, plus `<SwingSound>FullAuto` when that sound exists. In automatic fire mode `ISReloadWeaponAction.attackHook` loops it instead of the single shot. Only sounds the game knows are kept, because `GameSounds.getSound` creates any sound it is asked for.
- **Staying out of other saves:** leaving a save resets every sound (`IngameState.exit` and `Core.ResetLua` call `GameSounds.Reset`, and reloaded sound scripts start at 1) and the gate, and `sounds.ini` is read again on the next load. So the lowered volumes never reach the main menu or another save.
- **Checks:** sandbox options have no change event, so every tick (`OnTickEvenPaused`) checks the percent, the gate and the per-sound screen. That costs a few table lookups and one Java call. The sounds themselves are only touched when one of those changed. At 100 the mod does nothing at all.

Zombie hearing comes from the weapon's `SoundRadius` and the Firearm Noise Multiplier, which the mod does not touch.

Guns from mods that play their shots from Lua, or from a sound file instead of a sound script, are not covered.

## Files

```
Contents/mods/PZGunSoundDecrease/
  42/mod.info
  common/media/sandbox-options.txt
  common/media/lua/client/GunSoundDecrease/GSD_Client.lua
  common/media/lua/shared/Translate/EN/Sandbox.json
tests/
  run_tests.sh        runs the tests with Kahlua from the game's jar
  KahluaRunner.java
  harness.lua         assertions and mocks of GameSounds (with the advanced sound gate), the script manager, MainOptions and events
  test_client.lua
```

## Tests

```
bash tests/run_tests.sh
```

Needs a JDK 17+ `javac` (only for compiling the small runner). Set `PZ_DIR` if the game is not in `D:/Games/Steam/steamapps/common/ProjectZomboid`.
