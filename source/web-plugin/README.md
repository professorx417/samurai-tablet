# The web on the tablet (SamuraiTabletWeb.dll and SamuraiBrowser)

NET's WEB tab (2026-12-22). **Not in a release yet**: it runs on the developer's PC only.

| Path | What |
|---|---|
| `Main.cpp` | the RED4ext plugin: paints the browser's pictures over a looping game video, natives `SamuraiWeb*` |
| `web_process.hpp` | starts the browser in its own process; pictures and news in, commands out, through pipes |
| `browser\main.cpp`, `browser\start.html` | the browser: Chromium (CEF) without a window, as a phone; its start page |
| `web_test.cpp` | runs the browser outside the game (its first lines say how) |

The scripts' side is `SamuraiOS\Web.reds` and `Net.reds`, joined to the DLL by `modules\os\web.lua`.
Without the DLL NET shows no tabs.

## Building

The plugin, with the same SDK as `source\audio-plugin` (its README has how to get it):

    cmake -S source\web-plugin -B source\web-plugin\build -G "Visual Studio 18 2026" -A x64
    cmake --build source\web-plugin\build --config Release

The browser, with CEF 156.0.35 (windows64, minimal) from https://cef-builds.spotifycdn.com, unpacked anywhere:

    cmake -S source\web-plugin\browser -B source\web-plugin\browser\build -G "Visual Studio 18 2026" -A x64 -DCEF_ROOT=<folder>
    cmake --build source\web-plugin\browser\build --config Release

To run, the browser's folder holds: CEF's `Release\*.dll`, `*.bin`, `*.json`, `Resources\*.pak`,
`icudtl.dat`, `locales\en-US.pak`, its `bootstrap.exe` renamed `SamuraiBrowser.exe` (that is what keeps
the sandbox on), our `SamuraiBrowser.dll` and `start.html`. `web.lua` has the folder's place.

## Before it can ship

- The browser is about 360 MB unpacked, and must be updated often: an old Chromium has known holes.
- Where it goes in a player's game, and the plugin's own link in `modlink.json`.
- CEF's and Chromium's licences (`LICENSE.txt`, `CREDITS.html`) go with it.
- Its sound plays from Windows, not from the tablet.
