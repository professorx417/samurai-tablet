# Samurai Tablet 1.2.0

A handheld tablet for Cyberpunk 2077 in VR. You take it from your shoulder with your off hand and tap it with the
other hand's fingertip. It runs **SamuraiOS**: Phone, Messages, Email, Journal, Map, Vehicles, Radio, TV, NET (the
game's own web) and Settings. During calls, the reply choices appear on a panel under the tablet.

The tablet itself began as **Samurai's** ([Use tablet in VR](https://www.nexusmods.com/cyberpunk2077/mods/39448)). SamuraiOS is built on top of it, with his permission,
and the two are now one mod.

## What you need

- **Cyberpunk 2077 2.51, exactly.** The tablet's sound plugin is built for 2.51. On any other version RED4ext skips
  it, and the game then stops at start-up.
- **[Cyberpunk VR Port](https://github.com/dariulone/cyberpunk-vr-port) 0.3.2 or later.**
- [Cyber Engine Tweaks](https://www.nexusmods.com/cyberpunk2077/mods/107),
  [RED4ext](https://www.nexusmods.com/cyberpunk2077/mods/2380),
  [redscript](https://www.nexusmods.com/cyberpunk2077/mods/1511) and
  [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780), in their versions for game 2.51. Tested with CET
  1.39.2, RED4ext 1.32.0 and Codeware 1.22.1.
- [Mod Settings](https://www.nexusmods.com/cyberpunk2077/mods/4885) (recommended): the settings for how you take the
  tablet out and hold it. Without it, the defaults below are used.

**Not together with Samurai's original tablet mod** ([Use tablet in VR](https://www.nexusmods.com/cyberpunk2077/mods/39448), or a Samurai VR Tablet build). This mod contains Samurai's tablet. Remove his original mod first, or the
same tablet is loaded twice.

## Install

**With Vortex:** close the game, install the zip and enable the mod. Start the game in VR.

**By hand:** close the game, then copy the zip's four folders (`archive`, `bin`, `r6` and `red4ext`) into your
Cyberpunk 2077 folder, merging the folders. Nothing of yours is replaced; the mod only adds its own `SamuraiTablet`
files and folders.

**Updating from a playtest build (1.1.0 or older):** remove the old version first, in Vortex or by hand (see
"Uninstall"). To keep your tablet settings, leave `settings.json` in the mod's CET folder. The Tablet Positioner and
the CET key bindings are gone; pick a grip style in Mod Settings instead.

## Taking it out and putting it away

"Off hand" is the hand that doesn't hold your weapon: the left, or the right with the VR port's left-handed mode.

- **Take it out:** reach across your chest with your off hand to the shoulder on your weapon side, like reaching for a
  backpack strap. You feel a light buzz when your hand is there. Squeeze the **grip** and pull.
- **Hold it:** keep the grip squeezed. (Or choose "Squeeze once" in Mod Settings.)
- **Let go**, and where you are decides what happens:
  - at the shoulder: it goes back;
  - in a vehicle: it stays exactly where you left it and rides along;
  - at a desk, counter or wall (within about 15 cm): it is set down there;
  - anywhere else: it goes home to your shoulder after a second. Squeeze again in time to keep it.
- **Take it back:** squeeze either grip at the edge of a tablet that is set down or pinned, or reach to your shoulder
  again: that fetches it from anywhere.
- **Pass it over:** squeeze your free hand's grip at the tablet's edge.

**It puts itself away** when its hand takes a weapon (a weapon in the other hand is fine), when you walk 5 m from
where you set it down, and in cutscenes, photo mode and braindances. A game menu (pause, inventory, map) also puts it
away, and it comes back by itself, on the screen it was on, when the menu closes.

**In your vehicles:** let go of the tablet while you drive, and that kind of vehicle remembers the spot. The next time
you get behind the wheel of one, the tablet is already there. Move it to change the spot. Put it away while driving,
and it stops coming out in that vehicle.

**D-pad shortcuts:** hold the grip of the tablet's hand and press the d-pad: **down** takes the tablet out or puts it
away, **up** pins it or sets it down, **left** goes HOME, **right** goes to the MAP. A tablet taken out this way stays
in your hand without squeezing. Without the grip, the d-pad does what it always does. You can switch these off.

## Using the screen

- **Tap** with the index finger of your other hand. Buttons light up when your finger is close, and count when you
  lift it. Slide off a button to cancel.
- **Scroll** by dragging or flicking a list or a long text. The arrows jump to its top or bottom.
- **Notifications:** swipe down from the top bar, or tap the clock, for unread texts, new mails, missed calls and
  crimes nearby. Tap one to open it. CLEAR ALL empties the list; it doesn't mark anything as read. Swipe up from the
  bottom edge to close it.
- **HOME** is at the top left.

## The apps

- **PHONE:** your contacts. Tap one to select it, then call it or open its messages. The heart marks a favorite;
  favorites come first the next time you open the app.
- **Calls:** while the tablet is out, a call shows on its screen with the video or portrait and the subtitles, instead
  of on the HUD. Taking the tablet out while someone is calling answers the call. Choose replies on the panel under
  the tablet as you always do, with the d-pad and your usual button.
- **MESSAGES:** your conversations, with replies. **EMAIL:** the mail on V's apartment computer, from anywhere.
- **JOURNAL:** JOBS, with tabs for all, main and side jobs, gigs, and finished ones, sorted by nearest or newest. Track
  a job or a single objective from here. SHARDS lists every shard you've picked up, by category.
- **MAP:** the game's live minimap and the job you're tracking. A crime opened from a notification is followed here
  instead, with the game's own GPS line, until it's done or you press STOP FOLLOWING.
- **VEHICLES:** select one of your vehicles, then CALL. The heart is the game's own favorite.
- **RADIO:** the pocket radio's stations, favorites and volume.
- **TV:** the city's channels, and ON DEMAND with the game's own shows. The sound comes from the tablet.
- **NET:** the game's own web pages.
- **SETTINGS:** below.

## Settings

**On the tablet** (the same in every save):

| Setting | Choices | Default |
|---|---|---|
| TEXT SIZE | small, normal, large, x-large | normal |
| SELECTION COLOUR | the outline of what is selected | yellow |
| CLOCK | 24-hour or 12-hour, for every time shown | 24-hour |
| NOW PLAYING BAR | the radio station under the top bar | on |
| TAP SOUND | a click on every press | on |
| VIBRATION | the left controller buzzes for calls and texts | on |
| A/V SYNC | ON DEMAND: voices earlier or later than the picture | 0 |

**In the game's Mod Settings, "Samurai Tablet":**

| Setting | What it does | Default |
|---|---|---|
| Keep holding the tablet | Hold the grip: opening your hand lets go. Squeeze once: it stays, and a short squeeze lets go | Hold the grip |
| Grip style | Loose, Flat or Curled: how your hand holds it | Loose |
| Vibrate on gestures | a buzz when you reach for, grab or place the tablet, or switch hands | on |
| Take the tablet from your shoulder | the shoulder grab. If it's off, the d-pad shortcuts are always on | on |
| D-pad shortcuts (legacy) | see above | on |
| Taking out the tablet answers a call | if it's off, choose ANSWER or REJECT on the screen | on |
| The tablet waits in your vehicles | see above | on |

## Recommended for immersion

The tablet replaces several things on your HUD. The mod already hides the phone icon. In the VR port's in-game VR
settings, HUD section, you can also switch off:

- **Minimap** and **Quest tracker**: the MAP app has both, and still works with them hidden;
- **Radio** and **Vehicle summon**: RADIO and VEHICLES show the same.

Leave **Phone / messages** on: calls show there while the tablet is away.

If the d-pad shortcuts get in your way, switch them off in Mod Settings and use only your shoulder.

## Known issues

- **Clicking the left stick while you squeeze the left grip lets go of the tablet.** The VR port uses that combination
  itself, and reports the grip as open.
- **Grip + d-pad down while reply choices are up** works, but the highlighted reply may move one step too. It doesn't
  pick that reply.
- **The notification list starts afresh when you load a save:** your unread texts come back, but mails that were
  already waiting don't. EMAIL still shows them.
- **A call you reject with the game's own phone button** shows as a missed call. One rejected on the tablet doesn't.
- **At the X-LARGE text size**, some buttons make room for the text; for example, the heart in RADIO and PHONE is
  hidden while a notice shows under the top bar.
- Tested in English only.

## Reporting a problem

Please say what you were doing and roughly when (the time on your PC's clock), which VR port version you have, whether
you play left-handed, and add these files from `bin\x64\plugins\cyber_engine_tweaks\mods\SamuraiTablet\` in your
Cyberpunk 2077 folder:

- `tablet-live.log`: the tablet's log from your last game;
- `tablet-live.prev.log`: the game before that. **After a crash, this is the one we need** if you've started the game
  again since. Copy the files first; each game start replaces them.
- For TV or sound problems, also the newest `red4ext\logs\samuraitabletaudio-*.log`.

The logs stay on your PC until you send them. They mention what you opened in the game (contacts, mails, jobs), your
replies in texts, and how your hands moved around the tablet. The first line says which version you have: `[Samurai Tablet] 1.2.0`.

## Uninstall

**With Vortex:** disable or remove the mod.

**By hand:** delete these from your Cyberpunk 2077 folder:

- `archive\pc\mod\SamuraiTablet.archive`
- `bin\x64\plugins\cyber_engine_tweaks\mods\SamuraiTablet\` (also your tablet settings and the spots in your vehicles)
- `r6\scripts\SamuraiTablet\`
- `red4ext\plugins\SamuraiTablet\`
