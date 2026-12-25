# Audio plugin (SamuraiTabletAudio.dll)

The source of `red4ext\plugins\SamuraiTablet\SamuraiTabletAudio.dll`, the RED4ext plugin that
plays the TV's sound from the tablet and moves it with the hand, and replays ON DEMAND's voice
lines there so they can be cut.

Written by **Samurai**, who handed over the source on 2026-12-06 and gave permission to use it
as our own.

## What is here

| Path | What |
|---|---|
| `Main.cpp` | the plugin: the TV sound emitter, the natives (`SamuraiTVAudio*`, `SamuraiTVVoice*`), the hooks on the game's Wwise calls |
| `audio_core.hpp`, `audio_gain.hpp`, `voice_follow.hpp` | the emitter, the volume, and the old speaker-follow code, each with a test (`*_test.cpp`) |
| `exe-audio-exports.txt`, `wwise-addresses.json` | Samurai's reference lists of the game's audio exports and addresses |
| `third_party\minhook\` | MinHook (BSD 2-clause, `licenses\MinHook-LICENSE.txt`) |
| `third_party\RED4ext.SDK\` | not in the repository (42 MB), see below |
| `licenses\` | the licences that ship with the DLL (`tools\release.ps1` puts them in the zip) |

## Building

Needs Visual Studio Build Tools with C++ (2026 on this PC; Samurai used 2022), a Windows SDK and
CMake 3.21 or later (the Build Tools include it).

**The SDK decides the game build** (2026-12-14). The SDK finds game functions by address
hashes, and those change between game builds, so a DLL is for exactly one build and says so to
RED4ext (`SAMURAI_RUNTIME` in `Main.cpp`, taken from the SDK). RED4ext skips a DLL made for
another build, and the game then stops at the script check, because `TVSound.reds` declares
the plugin's natives.

| Game | SDK | Folder (git-ignored) | Build folder | DLL |
|---|---|---|---|---|
| 2.50 | `a34f0ad0a9e4f37cbe1fe001e4ff68c2949d0665` (WopsS/RED4ext.SDK) | `third_party\RED4ext.SDK` | `build` | 1.1.0 |
| 2.51 | `b7dcc7406965258dcf65539e6a753c4b910b94e6`, **unmerged** pull request [#241](https://github.com/wopss/RED4ext.SDK/pull/241) (alphanin9/RED4ext.SDK, branch patch-2.51) | `third_party\RED4ext.SDK-2.51` | `build-2.51` | 1.2.0, the one in `red4ext\plugins` |

Temporary: once #241 (or another 2.51 fix) is in the official SDK, build 2.51 against that.
For the 2.51 SDK, use the steps below with that folder, `-DRED4EXT_SDK_DIR=<folder>` and the
`build-2.51` folder. Check a new build with the hash check: every address hash the DLL holds
must be in the game's `bin\x64\cyberpunk2077_addresses.json`.

1. Get RED4ext.SDK at commit `a34f0ad0a9e4f37cbe1fe001e4ff68c2949d0665` (the exact one Samurai
   built with; MIT licence) into `third_party\RED4ext.SDK` (git-ignored):

       git clone https://github.com/WopsS/RED4ext.SDK source\audio-plugin\third_party\RED4ext.SDK
       git -C source\audio-plugin\third_party\RED4ext.SDK checkout a34f0ad0a9e4f37cbe1fe001e4ff68c2949d0665

   or pass `-DRED4EXT_SDK_DIR=<folder>` to the first cmake call.
2. Build and test (the build folder can be anywhere; `build\` here is git-ignored):

       cmake -S source\audio-plugin -B source\audio-plugin\build -G "Visual Studio 18 2026" -A x64
       cmake --build source\audio-plugin\build --config Release
       ctest --test-dir source\audio-plugin\build -C Release

3. With the game closed, copy `build\Release\SamuraiTabletAudio.dll` over
   `red4ext\plugins\SamuraiTablet\SamuraiTabletAudio.dll` and commit the DLL with the source
   change.

The game's audio exports are looked up by name in the game's exe at load; the plugin stops
loading (RED4ext logs it) if one is missing after a game update.

## Changes since Samurai's source

2026-12-06, voice replay scope (each marked "SamuraiOS 2026-12-06" in `Main.cpp`):
- a voice line is replayed onto the tablet only if ON DEMAND announced it just before
  (`SamuraiTVVoiceSeek`); every other voice line in the game is left alone; an announcement no
  line took within 1 s expires;
- starting the TV's sound no longer arms the replay (it took over every voice in the game
  while live TV played); the first announcement does, and the voice clear or the sound's clear
  turns it off;
- `vo_global_tv` lines (the city's TVs) are no longer stopped;
- the TV sound's moves (`SamuraiTVAudioMove`) also set where the next replayed line starts;
- smaller log budgets; new log lines: "Voice replay armed", "VoicePass" (a line left alone),
  "VoiceExpired", "Voice replay cleared".

Tested in game on 2026-12-05.
