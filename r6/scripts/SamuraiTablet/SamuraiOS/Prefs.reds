// SamuraiOS preferences: what the Settings app changes (Settings.reds), read by everything
// that draws or makes a sound.
//
// WHERE THEY ARE KEPT. Not in the save: they are the player's, the same in every save. The
// CET companion (modules\os\settings.lua) keeps them in settings.json beside itself. It pushes
// them in with Load() as soon as this system exists (every game start and every load makes
// a new one), and writes the file again whenever TakeChanged() says they changed. Without
// CET they are simply the defaults and are not kept.
//
// EVERY DEFAULT IS 0 / false (redscript fields start there), so a new system is the
// defaults until Load() arrives.
//
// THE TEXT SIZE scales every font SamuraiOS draws (SamuraiOSMetrics.Font), and with it every
// box that holds text (SamuraiOSMetrics.T): rows, bars and buttons grow with their text, so
// lists show fewer rows per page instead of letting text run out of its box. Picture and
// map boxes, gaps and the pixel grid stay as they are.
//
// Same module as Core.reds, so every SamuraiOS file that imports SamuraiOS.Core.* has it.

module SamuraiOS.Core
import SamuraiOS.Log.*

public class SamuraiOSPrefs extends ScriptableSystem {
  private let m_textStep: Int32;      // -1 small, 0 normal, 1 large, 2 extra large
  private let m_selectColour: Int32;  // index into SelectionColours (0 = yellow)
  private let m_clock12: Bool;        // false = 24-hour clock
  private let m_quietTaps: Bool;      // false = taps click
  private let m_noBuzz: Bool;         // false = the left hand buzzes for calls and texts
  private let m_tvVolume: Int32;      // the TV app's volume + 1 (1..301); 0 = not set yet
  private let m_avSync: Int32;        // ON DEMAND's A/V SYNC: the show voices' lead, tenths of a second
  private let m_jobsByNewest: Bool;   // the Journal's JOBS: false = the nearest first
  private let m_noRadioBar: Bool;     // false = the status strip shows the playing station
  private let m_favStations: array<String>;   // RADIO's favourites, by station list number
  private let m_favContacts: array<String>;   // PHONE's favourites, by contact id
  private let m_loaded: Bool;         // Load() has run on this system
  private let m_changed: Bool;        // changed since the companion last saved
  private let m_version: Int32;       // goes up on every change; screens rebuild when it moves

  public static func Get() -> ref<SamuraiOSPrefs> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Core.SamuraiOSPrefs") as SamuraiOSPrefs;
  }

  // ---- the choices

  public static func TextSteps() -> array<Int32> { return [-1, 0, 1, 2]; }
  public static func TextStepName(step: Int32) -> String {
    switch step {
      case -1: return "SMALL";
      case 1: return "LARGE";
      case 2: return "X-LARGE";
      default: return "NORMAL";
    }
  }
  public static func TextStepScale(step: Int32) -> Float {
    switch step {
      case -1: return 0.85;
      case 1: return 1.15;
      case 2: return 1.3;
      default: return 1.0;
    }
  }

  public static func ColourCount() -> Int32 { return 8; }
  public static func ColourName(i: Int32) -> String {
    switch i {
      case 1: return "CYAN";
      case 2: return "RED";
      case 3: return "GREEN";
      case 4: return "MAGENTA";
      case 5: return "ORANGE";
      case 6: return "VIOLET";
      case 7: return "WHITE";
      default: return "YELLOW";
    }
  }
  public static func Colour(i: Int32) -> HDRColor {
    switch i {
      case 1: return new HDRColor(0.37, 0.96, 1.0, 1.0);
      case 2: return new HDRColor(1.0, 0.38, 0.33, 1.0);
      case 3: return new HDRColor(0.30, 0.86, 0.46, 1.0);
      case 4: return new HDRColor(1.0, 0.32, 0.86, 1.0);
      case 5: return new HDRColor(1.0, 0.60, 0.16, 1.0);
      case 6: return new HDRColor(0.66, 0.48, 1.0, 1.0);
      case 7: return new HDRColor(0.95, 0.96, 0.96, 1.0);
      default: return new HDRColor(0.96, 0.90, 0.20, 1.0);   // the design system's yellow
    }
  }

  // ---- reading (safe to call any time: no system = the defaults)

  public static func TextScale() -> Float {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) ? SamuraiOSPrefs.TextStepScale(p.m_textStep) : 1.0;
  }
  public static func SelectionColour() -> HDRColor {
    let p = SamuraiOSPrefs.Get();
    return SamuraiOSPrefs.Colour(IsDefined(p) ? p.m_selectColour : 0);
  }
  public static func Clock12() -> Bool {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) && p.m_clock12;
  }
  public static func TapSound() -> Bool {
    let p = SamuraiOSPrefs.Get();
    return !IsDefined(p) || !p.m_quietTaps;
  }
  public static func Version() -> Int32 {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) ? p.m_version : 0;
  }
  // The TV app's volume, 0-300%; -1 = not set yet (TV.reds then adopts the old save fact).
  public static func TvVolume() -> Int32 {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) ? p.m_tvVolume - 1 : -1;
  }
  // ON DEMAND's A/V SYNC (2026-12-05): how many tenths of a second early the show voices start
  // (negative: late); 0 = as the catalogue times them.
  public static func AvSync() -> Int32 {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) ? p.m_avSync : 0;
  }
  public static func JobsByNewest() -> Bool {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) && p.m_jobsByNewest;
  }
  // The NOW PLAYING strip under the bar (Settings, 2026-12-24).
  public static func RadioBar() -> Bool {
    let p = SamuraiOSPrefs.Get();
    return !IsDefined(p) || !p.m_noRadioBar;
  }

  // FAVOURITES (2026-12-24): stations and contacts with a heart, first in their lists. `list` is
  // the app's id: "radio" (a station's list number) or "phone" (a contact's id). The vehicles'
  // are the game's own (Vehicles.reds). Changing one redraws nothing: the lists take their
  // new order the next time they are opened, so no tile moves under the finger.
  public static func Favourites(list: String) -> array<String> {
    let none: array<String>;
    let p = SamuraiOSPrefs.Get();
    if !IsDefined(p) { return none; }
    return Equals(list, "radio") ? p.m_favStations : p.m_favContacts;
  }
  public static func IsFavourite(list: String, id: String) -> Bool {
    let ids = SamuraiOSPrefs.Favourites(list);
    return ArrayContains(ids, id);
  }
  public static func ToggleFavourite(list: String, id: String) -> Void {
    let p = SamuraiOSPrefs.Get();
    if !IsDefined(p) || StrLen(id) == 0 { return; }
    let was = SamuraiOSPrefs.IsFavourite(list, id);
    if Equals(list, "radio") {
      if was { ArrayRemove(p.m_favStations, id); } else { ArrayPush(p.m_favStations, id); }
    } else {
      if was { ArrayRemove(p.m_favContacts, id); } else { ArrayPush(p.m_favContacts, id); }
    }
    p.m_changed = true;
    SamuraiOSLog.Info(list + ": '" + id + "' " + (was ? "no longer a favourite" : "is a favourite"));
  }
  // The favourites as one text, and back (settings.json).
  private static func Joined(ids: array<String>) -> String {
    let text = "";
    for id in ids { text += (StrLen(text) > 0 ? "," : "") + id; }
    return text;
  }
  private static func Split(text: String) -> array<String> {
    let ids: array<String>;
    for id in StrSplit(text, ",") {
      if StrLen(id) > 0 && !ArrayContains(ids, id) { ArrayPush(ids, id); }
    }
    return ids;
  }

  public static func AvSyncSteps() -> array<Int32> { return [-4, -2, 0, 2, 4]; }
  public static func AvSyncName(tenths: Int32) -> String {
    if tenths == 0 { return "0"; }
    let a = Abs(tenths);
    return (tenths < 0 ? "-" : "+") + ToString(a / 10) + "." + ToString(a % 10);
  }
  // Whether the saved settings have arrived (before that a change would be overwritten).
  public static func Ready() -> Bool {
    let p = SamuraiOSPrefs.Get();
    return IsDefined(p) && p.m_loaded;
  }

  public final func TextStep() -> Int32 { return this.m_textStep; }
  public final func SelectColourIndex() -> Int32 { return this.m_selectColour; }
  public final func IsClock12() -> Bool { return this.m_clock12; }
  public final func IsQuietTaps() -> Bool { return this.m_quietTaps; }
  public final func IsNoBuzz() -> Bool { return this.m_noBuzz; }
  public final func TvVolumeSaved() -> Int32 { return this.m_tvVolume - 1; }   // for the companion
  public final func AvSyncSaved() -> Int32 { return this.m_avSync; }   // for the companion
  public final func IsJobsByNewest() -> Bool { return this.m_jobsByNewest; }
  public final func IsNoRadioBar() -> Bool { return this.m_noRadioBar; }
  public final func FavStationsSaved() -> String { return SamuraiOSPrefs.Joined(this.m_favStations); }   // for the companion
  public final func FavContactsSaved() -> String { return SamuraiOSPrefs.Joined(this.m_favContacts); }   // for the companion

  // ---- changing (the Settings app)

  public final func SetTextStep(step: Int32) -> Void {
    this.m_textStep = Clamp(step, -1, 2);
    this.Changed("text size " + SamuraiOSPrefs.TextStepName(this.m_textStep));
  }
  public final func SetSelectColour(i: Int32) -> Void {
    this.m_selectColour = Clamp(i, 0, SamuraiOSPrefs.ColourCount() - 1);
    this.Changed("selection colour " + SamuraiOSPrefs.ColourName(this.m_selectColour));
  }
  public final func SetClock12(on: Bool) -> Void { this.m_clock12 = on; this.Changed("clock " + (on ? "12-hour" : "24-hour")); }
  public final func SetQuietTaps(on: Bool) -> Void { this.m_quietTaps = on; this.Changed("tap sound " + (on ? "off" : "on")); }
  public final func SetNoBuzz(on: Bool) -> Void { this.m_noBuzz = on; this.Changed("vibration " + (on ? "off" : "on")); }
  public final func SetNoRadioBar(on: Bool) -> Void { this.m_noRadioBar = on; this.Changed("now playing bar " + (on ? "off" : "on")); }
  public final func SetAvSync(tenths: Int32) -> Void {
    this.m_avSync = Clamp(tenths, -10, 10);
    this.Changed("A/V sync " + SamuraiOSPrefs.AvSyncName(this.m_avSync) + " s");
  }
  // The TV app's volume (not on the Settings screen; kept with the settings since 2026-12-04,
  // before that a quest fact in each save). Saved without rebuilding screens.
  public final func SetTvVolume(percent: Int32) -> Void {
    this.m_tvVolume = Clamp(percent, 0, 300) + 1;
    this.m_changed = true;
  }
  // The Journal's SORT button (2026-12-23), kept the same way.
  public final func SetJobsByNewest(on: Bool) -> Void {
    this.m_jobsByNewest = on;
    this.m_changed = true;
  }
  // The Settings screen's choices only: favourites, the TV's volume and the job order stay.
  public final func Reset() -> Void {
    this.m_textStep = 0;
    this.m_selectColour = 0;
    this.m_clock12 = false;
    this.m_quietTaps = false;
    this.m_noBuzz = false;
    this.m_noRadioBar = false;
    this.m_avSync = 0;
    this.Changed("all back to the defaults");
  }

  private final func Changed(what: String) -> Void {
    this.m_changed = true;
    this.m_version += 1;
    SamuraiOSLog.Info("settings: " + what);
  }

  // ---- the CET companion (modules\os\settings.lua)

  public final func IsLoaded() -> Bool { return this.m_loaded; }

  // The saved values, once per system (each game start and load). Out-of-range values
  // (an edited file) fall back to the defaults.
  public final func Load(textStep: Int32, selectColour: Int32, clock12: Bool, quietTaps: Bool, noBuzz: Bool,
    tvVolume: Int32, avSync: Int32, jobsByNewest: Bool, noRadioBar: Bool, favStations: String, favContacts: String) -> Void {
    this.m_loaded = true;
    this.m_textStep = (textStep >= -1 && textStep <= 2) ? textStep : 0;
    this.m_selectColour = (selectColour >= 0 && selectColour < SamuraiOSPrefs.ColourCount()) ? selectColour : 0;
    this.m_clock12 = clock12;
    this.m_quietTaps = quietTaps;
    this.m_noBuzz = noBuzz;
    this.m_tvVolume = (tvVolume >= 0 && tvVolume <= 300) ? tvVolume + 1 : 0;
    this.m_avSync = (avSync >= -10 && avSync <= 10) ? avSync : 0;
    this.m_jobsByNewest = jobsByNewest;
    this.m_noRadioBar = noRadioBar;
    this.m_favStations = SamuraiOSPrefs.Split(favStations);
    this.m_favContacts = SamuraiOSPrefs.Split(favContacts);
    this.m_version += 1;   // screens already drawn with the defaults rebuild
    SamuraiOSLog.Info("settings: loaded - text " + SamuraiOSPrefs.TextStepName(this.m_textStep)
      + ", selection " + SamuraiOSPrefs.ColourName(this.m_selectColour) + ", clock " + (clock12 ? "12h" : "24h")
      + ", tap sound " + (quietTaps ? "off" : "on") + ", vibration " + (noBuzz ? "off" : "on")
      + ", now playing bar " + (noRadioBar ? "off" : "on") + ", A/V sync " + SamuraiOSPrefs.AvSyncName(this.m_avSync)
      + ", favourites: " + ToString(ArraySize(this.m_favStations)) + " station(s), "
      + ToString(ArraySize(this.m_favContacts)) + " contact(s)");
  }

  // True once after each change: the companion then writes the file.
  public final func TakeChanged() -> Bool {
    let was = this.m_changed;
    this.m_changed = false;
    return was;
  }
}
