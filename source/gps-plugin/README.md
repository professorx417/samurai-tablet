# GPS plugin (SamuraiTabletGps.dll)

The source of `red4ext\plugins\SamuraiTablet\SamuraiTabletGps.dll`: it draws the game's own GPS line to a
crime, which the scripts can't ask for. What it calls and why is in `Main.cpp`; who uses it, in
`SamuraiOS\Crimes.reds`. Without it everything else works, and a crime alert only opens the MAP.

For game 2.51 only. Needs the same tools and SDK as the audio plugin (`source\audio-plugin\README.md`):

    cmake -S source\gps-plugin -B source\gps-plugin\build -G "Visual Studio 18 2026" -A x64
    cmake --build source\gps-plugin\build --config Release

With the game closed, copy `build\Release\SamuraiTabletGps.dll` to `red4ext\plugins\SamuraiTablet\` and commit
the DLL with the source change. After a game update, the three addresses at the top of `Main.cpp` have to be
found again.
