# Developing Samurai Tablet

For what the mod does and how to install it, see the [README](../README.md) and the [user guide](USER-GUIDE.md).

## The parts

The repository's folders mirror the game folder. `modlink.json` lists what goes into the game:

| Path | What |
|---|---|
| `bin\x64\plugins\cyber_engine_tweaks\mods\SamuraiTablet\` | CET Lua. `modules\tablet\` is the tablet in the hand; `modules\os\` is SamuraiOS's companion. `init.lua` starts both |
| `r6\scripts\SamuraiTablet\` | redscript. `SamuraiOS\` is the screen and its apps, `Tablet\` the tablet's computer, input and TV sound, `ModSettings.reds` the settings page |
| `red4ext\plugins\SamuraiTablet\SamuraiTabletAudio.dll` | the TV's sound from the tablet, and ON DEMAND's voices. Required: the scripts declare its functions |
| `red4ext\plugins\SamuraiTablet\SamuraiTabletGps.dll` | the game's GPS line to a crime. Optional |
| `archive\pc\mod\SamuraiTablet.archive` | the game assets. Built, so not in git |

Not shipped: `source\` (the archive's sources and the plugins' C++), `tools\`, `docs\` and `parked\` (Samurai's original
on-demand TV; its show list is the source for `ShowCatalogue.reds`).

## How it works

- **The tablet is a game computer.** `tablet.lua` spawns it, `carrier.lua` puts it on the off hand's slot, and
  `Install.reds` draws SamuraiOS in front of the computer's own screen. Other computers are left alone.
- **SamuraiOS** (`Core.reds`) has a shell (top bar, home screen, router, notifications) and one class per app. An app
  builds its screen from the helpers in `Ui.reds` and `Scroll.reds`; its buttons are widgets named
  `samuraios/<app>/<action>`, and a press reaches the app's `OnPress`. New apps are listed in `Apps.reds`.
- **Touch** (`touch.lua`) takes the fingertip from the VR port, works out where it meets the glass, and asks the shell
  which button is there. In a moving vehicle the fingertip is worked out here (`fingertip.lua`), because the port's is a
  frame behind.
- **Lua and redscript** talk one way at a time: Lua calls the scripts' `ScriptableSystem`s a few times a second or every
  frame and takes what they have waiting. `companion.lua` lists what runs and how often.
- **The gestures** are `shoulder.lua` (taking it out), `letgo.lua` (what the grip means) and `pin.lua` (setting it down
  or pinning it); `cars.lua` keeps the spots in vehicles.
- **The game's data only.** Apps read and change the game through the functions its own menus use. The top of each file
  says which ones, and what was found out about them.

The look of the screens is described in [ui-overhaul/design-system.md](ui-overhaul/design-system.md).

## Settings and logs

Written beside `init.lua` while the game runs, ignored by git and never shipped: `settings.json` (the tablet's own
settings), `car_spots.json` (the spots in vehicles), `tablet-live.log` and `tablet-live.prev.log`. The log is written
line by line, so it survives a game crash. Set `"debug": true` in `settings.json` for more of it. The Mod Settings
choices are in Mod Settings' own `user.ini`.

## Tools

The scripts in `tools\` were written for the author's workspace and expect:

- a `workspace.json` in the folder above this repository: `{ "gameDir": "<game folder>", "toolsDir": "<tools folder>" }`.
  Without `toolsDir` it is `%USERPROFILE%\Documents\cyberpunk-modding-tools`;
- in the tools folder, `redscript-cli-0.5.32\` and `WolvenKit.Console-10.0.0-beta.1\`;
- for linking only, the workspace's `modlink.cmd` beside `workspace.json`. It isn't part of this repository. Without it,
  link or copy the paths in `modlink.json` into the game folder yourself.

| Script | What it does |
|---|---|
| `deploy.ps1` | builds the archive, checks the redscript together with every other installed script mod, and links the mod into the game. `-DryRun` leaves out the linking |
| `undeploy.ps1` | removes the links |
| `tools\build-archive.ps1` | builds `SamuraiTablet.archive` from `source\archive` |
| `tools\release.ps1 -Version x.y.z` | builds and verifies `dist\SamuraiTablet-x.y.z.zip` |
| `tools\make-*.ps1` | generate the shape sheet, the vehicle picture sizes and the show catalogue |

Linked files are live at the next game start, checked or not, and one redscript error disables every script mod. So run
`deploy.ps1` before each launch.

**The plugins** are built separately, each for exactly one game version: see
[source/audio-plugin](../source/audio-plugin/README.md) and [source/gps-plugin](../source/gps-plugin/README.md).
[source/web-plugin](../source/web-plugin/README.md) is an experiment with the real web in NET. It isn't shipped; without
it, NET shows only the game's own pages.

## Making a release

1. Set the version in `init.lua` (`local VERSION`) and in the user guide's title, and add a `## <version>` entry to
   `CHANGELOG.md`.
2. Commit, then run `tools\release.ps1 -Version <version>`. The zip holds the committed files, the freshly built archive,
   the guide, the changelog and the licences. The script refuses if a shipped file isn't committed or a player's own file
   is in git, and compares every entry with its source.
3. Test the zip in a game folder without the links (`undeploy.ps1` first: Vortex would otherwise write through them
   into the repository).
4. Tag the commit `v<version>`, push, and attach the zip to the GitHub release and the Nexus page
   ([NEXUS.md](NEXUS.md)).
