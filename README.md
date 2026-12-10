# Gun Sound Decrease

Project Zomboid (Build 42) mod that adds a sandbox option to turn down the gunshots you hear.

- Covers every vanilla gun, including the M16's full-auto loop, and gun mods that use their own sound scripts.
- Only changes what you hear. Zombies hear your shots exactly as before (vanilla **Firearm Noise Multiplier**).
- Reload, rack, equip and other gun sounds are left alone. They are quiet already.
- Can be added to existing saves.

## Sandbox options

| Option | Values | Default |
|---|---|---|
| Gunshot Volume (%) | 0-100 | 50 |

100 leaves gunshots as they are, 0 mutes them. Volume is linear, and our ears are not: 50 is clearly quieter but not half as loud. About 30 sounds half as loud.

The value is read when the game loads and then once per in-game minute, so an MP admin changing it takes effect right away. In MP the server's value applies to everyone.

## How it works

Every game sound has a user volume (`GameSound.userVolume`, 0 to 2, default 1). What you hear is the sound script's volume times that user volume (`GameSoundClip.getEffectiveVolume`, B42.23). The game's own per-sound panel (Options > Audio > Advanced) sets it and saves it to `Zomboid/sounds.ini`. That panel is hidden in release builds (`SystemDisabler.getEnableAdvancedSoundOptions`), so most players never touch it.

At game start the mod collects the gunshot sounds and sets each one's user volume to the player's own value times the sandbox percent:

- **Which sounds:** the `SwingSound` of every ranged weapon script, plus `<SwingSound>FullAuto` when that sound exists. In automatic fire mode `ISReloadWeaponAction.attackHook` loops it instead of the single shot. Only sounds the game knows are kept, because `GameSounds.getSound` creates any sound it is asked for.
- **Staying out of other saves:** leaving a save resets every sound (`IngameState.exit` and `Core.ResetLua` call `GameSounds.Reset`, and reloaded sound scripts start at 1), and `sounds.ini` is read again on the next load. So the lowered volumes never reach the main menu or another save.
- **Keeping `sounds.ini` clean:** `GameSounds.saveINI` writes the current volume of every sound, so it is wrapped. It puts back the player's own gunshot volumes, saves, then lowers them again. A gunshot changed in the per-sound panel during the game counts as the player's own value: it is saved as set, and the sandbox percent then applies on top of it.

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
  harness.lua         assertions and mocks of GameSounds, the script manager and events
  test_client.lua
```

## Tests

```
bash tests/run_tests.sh
```

Needs a JDK 17+ `javac` (only for compiling the small runner). Set `PZ_DIR` if the game is not in `D:/Games/Steam/steamapps/common/ProjectZomboid`.
