# Samurai Tablet

A working tablet for Cyberpunk 2077 in VR. Take it from your shoulder with your off hand, and use it with your other
hand's fingertip: read and answer texts, call contacts and cars, track jobs, watch TV, or leave it on your dashboard
with the map open.

It runs **SamuraiOS**, ten apps built from the game's own data, on **Samurai's** tablet from [Use tablet in VR](https://www.nexusmods.com/cyberpunk2077/mods/39448), used
with his permission. A mod for the [Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port); it does nothing
outside VR.

## Features

- **Take it, hold it, leave it anywhere.** Reach to your shoulder, squeeze the grip and pull. Let go at a desk or wall
  to set it down, or in a vehicle to pin it there. Each kind of vehicle remembers its spot for the next time you drive.
- **Real touch:** tap, drag and flick with your fingertip, also while driving.
- **Ten apps:** Phone, Messages, Email, Journal, Map, Vehicles, Radio, TV, NET (the game's own web) and Settings.
- **Calls on the tablet**, with video, subtitles and a panel with your reply choices.
- **Notifications:** swipe down for texts, mails, missed calls and NCPD crimes nearby, and tap one to open it. For a
  crime, the game's own GPS line shows the way.
- **Left-handed play**, with the VR port's left-handed mode.
- **Settings** for the text size, colors, clock and sounds on the tablet, and for the gestures and grip in Mod Settings.

## Requirements

- **Cyberpunk 2077 2.51, exactly.** On another version the game stops at start-up, because the mod's sound plugin is
  built for 2.51.
- [Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port) 0.3.2 or later
- [Cyber Engine Tweaks](https://www.nexusmods.com/cyberpunk2077/mods/107)
- [RED4ext](https://www.nexusmods.com/cyberpunk2077/mods/2380)
- [redscript](https://www.nexusmods.com/cyberpunk2077/mods/1511)
- [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780)
- [Mod Settings](https://www.nexusmods.com/cyberpunk2077/mods/4885) (recommended: without it the gestures and grip use
  their defaults)

**Remove Samurai's original tablet mod first** if you have it ([Use tablet in VR](https://www.nexusmods.com/cyberpunk2077/mods/39448), or a Samurai VR Tablet build). This mod contains the same tablet, and the two can't run together.

## Install

Download `SamuraiTablet-<version>.zip` from this repository's Releases page, not the source code: the source doesn't
contain the built game archive.

- **With Vortex:** close the game, install the zip and enable the mod.
- **By hand:** close the game, then copy the zip's `archive`, `bin`, `r6` and `red4ext` folders into your Cyberpunk 2077
  folder, merging the folders.

The [user guide](docs/USER-GUIDE.md) has every gesture, app and setting, the known issues, and how to uninstall. The
[changelog](CHANGELOG.md) lists what's new.

## Reporting a problem

Open an issue with what you did, what you expected, your VR port version and whether you play left-handed. Attach
`tablet-live.log` from `bin\x64\plugins\cyber_engine_tweaks\mods\SamuraiTablet\`, or `tablet-live.prev.log` if you've
started the game again since. Each game start replaces them, so copy them first.

## Building from source

The scripts (redscript and CET Lua) are the files the game loads; the game archive and the C++ plugins are built.
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how it works, the checks, and how the release zip is made.

## Credits

- **Samurai** ([TheVirtualSamurai on Nexus](https://www.nexusmods.com/cyberpunk2077/mods/39448)): the original tablet mod, Use tablet in VR: the tablet and its artwork, holding it in the hand, the TV sound and its
  audio plugin, and the ON DEMAND show catalogue.
- **[dariulone](https://github.com/dariulone):** the Cyberpunk VR Port, which this mod is built on. Some picture
  sizes and lists come from its menu (MIT licence, [LICENSE-CyberpunkVRPort.txt](LICENSE-CyberpunkVRPort.txt)).
- **[RED4ext.SDK](https://github.com/WopsS/RED4ext.SDK)** (Octavian Dima, MIT) and
  **[MinHook](https://github.com/TsudaKageyu/minhook)** (Tsuda Kageyu, BSD 2-Clause, with the Hacker Disassembler Engine
  by Vyacheslav Patkov), used in the plugins. Their licences are in `source/audio-plugin/licenses`.
- Cyber Engine Tweaks, RED4ext, redscript, Codeware and Mod Settings, by their authors.
- Written with the help of Claude (Anthropic).

## Licence

MIT (see [LICENSE](LICENSE)) for the mod's own code and documentation. Not covered by it:

- **Samurai's work**, used here with his permission: the tablet assets in `source/archive/samurai`, the audio plugin's
  original code in `source/audio-plugin`, his TV add-on in `parked/shows`, and what remains of his original scripts in
  `modules/tablet` and `Tablet`. Ask him before reusing it.
- **Material from Cyberpunk 2077**, which belongs to CD Projekt RED: files made from the game's own (parts of
  `source/archive`), the hand poses in `modules/tablet/grips.lua`, the lists of the game's shows, and the pictures of the
  game's interface in `docs/ui-overhaul`.
- **Third-party code**, under its own licence (see Credits).

Not affiliated with CD Projekt RED.
