// CRIMES (2026-12-23): the game's own NCPD alerts ("Assault in Progress" / "Neutralize the perps and
// secure evidence."), kept on the notification shade after their pop-up is gone, and on the status strip
// while V is near. A tap opens the MAP, which then follows the crime.
//
// WHEN. The game announces a crime by tracking its pin once V is about 35 m from it; its notification
// queue then shows the pop-up (JournalNotificationQueue.OnTrackedMappinUpdated). This follows that, with
// the same words, and has no distance of its own (the user: the game's alerts are right as they are).
// The game has its own sound for it, so the tablet doesn't buzz.
//
// ONE NOTICE A CRIME. Coming back to a crime announces it again (seen in the game, 19 s apart): its notice
// is renewed, with the new time, also one opened or cleared before.
//
// FOLLOWED (Follow; the MAP's job column shows it instead of the tracked job): the game draws its own GPS
// line to the crime, beside the tracked job's, until it is done, STOP FOLLOWING is pressed, a job is tracked
// or taken to the MAP in the Journal, or the player tracks something else on the full screen map.
//
// THE LINE (2026-12-24). The game keeps two tracked things: the journal's (jobs), and one map pin that isn't
// a job (a shop, a crime; MappinSystem.GetManuallyTrackedMappinID). Scripts can only empty the second: the
// full screen map fills it with a native call of its own. SamuraiTabletGps.dll makes the same call
// (source\gps-plugin), handed the pin by modules\os\gps.lua. Without the DLL, or on a game version it isn't
// for, there is no line and nothing is followed: a tap only opens the MAP.
//
// GONE when V has left it more than 500 m behind (ClearFar), and when the crime is done: the game sends NCPDJobDoneEvent, and marks the pin completed up to 4 s later.
// So the pins are read twice after the event, and only then (all the map's pins take 4 ms).

module SamuraiOS.Crimes
import SamuraiOS.Core.*
import SamuraiOS.Log.*

public class SamuraiOSCrime extends IScriptable {
  public let key: String;                    // its notice's: "crime:<n>"
  public let kind: gamedataMappinVariant;
  public let place: Vector4;

  // As the game's pop-up has them, in the player's language.
  public final func Title() -> String { return GetLocalizedText(NameToString(MappinUIUtils.MappinToString(this.kind))); }
  public final func Text() -> String { return GetLocalizedText(NameToString(MappinUIUtils.MappinToObjectiveString(this.kind))); }

  // Metres from V, or -1.
  public final func Distance() -> Float {
    let player = GetPlayer(GetGameInstance());
    return IsDefined(player) ? Vector4.Distance(player.GetWorldPosition(), this.place) : -1.0;
  }

  // Its pin on the full screen map, or null (reads all the map's pins: 4 ms, at a tap only).
  public final func Pin() -> ref<IMappin> {
    let pins: array<ref<IMappin>>;
    GameInstance.GetMappinSystem(GetGameInstance()).GetMappins(gamemappinsMappinTargetType.Map, pins);
    let best: ref<IMappin>;
    let distance = 5.0;
    for pin in pins {
      if IsDefined(pin) && SamuraiOSCrimeWatch.IsCrime(pin.GetVariant()) {
        let d = Vector4.Distance(pin.GetWorldPosition(), this.place);
        if d < distance { distance = d; best = pin; }
      }
    }
    return best;
  }
}

public class SamuraiOSCrimeWatch extends ScriptableSystem {
  private let m_crimes: array<ref<SamuraiOSCrime>>;   // announced since the load
  private let m_followed: ref<SamuraiOSCrime>;        // on the MAP
  private let m_gps: Bool;       // the DLL is there (gps.lua says so)
  private let m_wanted: Uint64;  // the followed crime's pin, for gps.lua to hand to the DLL; 0 = none
  private let m_line: Uint64;    // the pin our line leads to; 0 = no line of ours

  public static func Get() -> ref<SamuraiOSCrimeWatch> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Crimes.SamuraiOSCrimeWatch") as SamuraiOSCrimeWatch;
  }

  // A load: the notices start afresh too (SamuraiOSNotices).
  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) -> Void {
    ArrayClear(this.m_crimes);
    this.m_followed = null;
    this.m_wanted = 0ul;
    this.m_line = 0ul;
    let left = SamuraiOSCrimeWatch.Tracked();
    if left != 0ul { SamuraiOSLog.Info("crimes: the game has pin " + ToString(left) + " tracked at the load"); }
  }

  private final func Find(key: String) -> ref<SamuraiOSCrime> {
    for c in this.m_crimes { if Equals(c.key, key) { return c; } }
    return null;
  }

  // ---- followed on the MAP

  public final func Followed() -> ref<SamuraiOSCrime> { return this.m_followed; }

  // Its notice was tapped: off the shade and the strip, onto the MAP.
  public final func Follow(key: String) -> Void {
    let crime = this.Find(key);
    if !IsDefined(crime) { return; }
    let notices = SamuraiOSNotices.Get();
    if IsDefined(notices) { notices.Done(key); }
    if !this.m_gps {
      SamuraiOSLog.Info("crimes: " + key + " opened the MAP, no GPS line (no SamuraiTabletGps.dll)");
      return;
    }
    let pin = crime.Pin();
    if !IsDefined(pin) || Equals(pin.GetPhase(), gamedataMappinPhase.CompletedPhase) {
      SamuraiOSLog.Info("crimes: " + key + " opened the MAP, no GPS line (" + (IsDefined(pin) ? "it is done" : "no pin there") + ")");
      return;
    }
    // Another crime's line: the game moves it to the new pin, as when its map tracks one after another.
    this.m_followed = crime;
    let id = pin.GetNewMappinID();
    this.m_wanted = id.value;
    SamuraiOSLog.Info("crimes: following " + key + ", " + ToString(RoundF(crime.Distance())) + " m");
  }

  public final func Unfollow(why: String) -> Void {
    if !IsDefined(this.m_followed) { return; }
    // Ours only: the player may have tracked something else on the full screen map since.
    let ours = this.m_line != 0ul && SamuraiOSCrimeWatch.Tracked() == this.m_line;
    if ours { GameInstance.GetMappinSystem(GetGameInstance()).UntrackMappin(); }
    SamuraiOSLog.Info("crimes: no longer following " + this.m_followed.key + " (" + why + ")" + (ours ? ", its GPS line removed" : ""));
    this.m_followed = null;
    this.m_wanted = 0ul;
    this.m_line = 0ul;
  }

  // ---- its GPS line (THE LINE, above); gps.lua's side

  // The pin the game has tracked that isn't a job's; 0 = none.
  private static func Tracked() -> Uint64 {
    let system = GameInstance.GetMappinSystem(GetGameInstance());
    if !IsDefined(system) { return 0ul; }
    let id = system.GetManuallyTrackedMappinID();
    return id.value;
  }

  // Four times a second, while the DLL is there. Returns a pin for it to track, once, as text (Lua would
  // round a number this long), else "".
  public final func Gps() -> String {
    this.m_gps = true;
    if this.m_wanted != 0ul {
      this.m_line = this.m_wanted;
      this.m_wanted = 0ul;
      return ToString(this.m_line);
    }
    if this.m_line != 0ul && SamuraiOSCrimeWatch.Tracked() != this.m_line {
      this.Unfollow("the game no longer has it tracked");
    }
    return "";
  }

  // What the DLL said: "" when the game took the call, else why not.
  public final func GpsDone(why: String) -> Void {
    let drawn = StrLen(why) == 0 && SamuraiOSCrimeWatch.Tracked() == this.m_line;
    if drawn { SamuraiOSLog.Info("crimes: GPS line drawn"); return; }
    this.Unfollow("no GPS line: " + (StrLen(why) > 0 ? why : "the game didn't track the pin"));
  }

  // ---- the status strip

  // The newest crime on the shade, not seen there yet, with V within 150 m of it, or null: one V has
  // left behind doesn't hold the strip (it stays on the shade).
  public final func Near() -> ref<SamuraiOSCrime> {
    if ArraySize(this.m_crimes) == 0 { return null; }
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) { return null; }
    let newest = notices.Newest();
    for n in newest {
      if !n.seen && Equals(n.kind, "crime") {
        let crime = this.Find(n.key);
        if IsDefined(crime) && crime.Distance() < 150.0 { return crime; }
      }
    }
    return null;
  }

  // Twice a second while the tablet is on (the MAP's Watch): a crime V has left more than 500 m behind
  // leaves the shade, or they pile up there (the user, 2026-12-24). Back near it, the game announces it
  // again. The followed one has no notice, and stays on the MAP however far.
  public final func ClearFar() -> Void {
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) { return; }
    for c in this.m_crimes {
      if notices.Has(c.key) && c.Distance() > 500.0 {
        notices.Remove(c.key);
        SamuraiOSLog.Info("crimes: " + c.key + " is " + ToString(RoundF(c.Distance())) + " m away, taken off the shade");
      }
    }
  }

  // ---- announced, and done

  // The kinds the game's minimap counts as NCPD scanner pins (MinimapPOIMappinController.IsNcpdScanner).
  public static func IsCrime(v: gamedataMappinVariant) -> Bool {
    return Equals(v, gamedataMappinVariant.MinorActivityVariant)
      || Equals(v, gamedataMappinVariant.Zzz06_NCPDGigVariant)
      || Equals(v, gamedataMappinVariant.GangWatchVariant)
      || Equals(v, gamedataMappinVariant.OutpostVariant)
      || Equals(v, gamedataMappinVariant.HiddenStashVariant);
  }

  // The known crime at this place, or null. A pin's place: the same each time the game announces it
  // (seen in the game), give or take a few metres to be safe.
  private final func At(place: Vector4) -> ref<SamuraiOSCrime> {
    for c in this.m_crimes { if Vector4.Distance(c.place, place) < 5.0 { return c; } }
    return null;
  }

  // The game tracks a pin and shows its pop-up. Any pin: the player can track a shop on the map too.
  public final func Announced(pin: ref<IMappin>) -> Void {
    let kind = pin.GetVariant();
    if !SamuraiOSCrimeWatch.IsCrime(kind) || Equals(pin.GetPhase(), gamedataMappinPhase.CompletedPhase) { return; }
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) { return; }
    let place = pin.GetWorldPosition();
    let crime = this.At(place);
    let again = IsDefined(crime);
    if !again {
      crime = new SamuraiOSCrime();
      crime.key = "crime:" + ToString(ArraySize(this.m_crimes));
      crime.place = place;
      crime.kind = kind;
      ArrayPush(this.m_crimes, crime);
    }
    // Followed already: V is there because the MAP led here, no news.
    let followed = IsDefined(this.m_followed) && Equals(this.m_followed.key, crime.key);
    SamuraiOSLog.Info("crimes: announced, " + crime.key + (again ? " again" : "") + ", at "
      + ToString(RoundF(place.X)) + ", " + ToString(RoundF(place.Y)) + (followed ? " (followed: no notice)" : ""));
    if followed { return; }
    notices.Renew(SamuraiOSNotice.Make(crime.key, "crime", crime.Title(), crime.Text(),
      SamuraiOSNotice.Now(), "minimap", crime.key));
  }

  // The game says a crime is done, not which one: the pins say so a few seconds later.
  public final func JobDone() -> Void {
    if ArraySize(this.m_crimes) == 0 { return; }
    let delays = GameInstance.GetDelaySystem(GetGameInstance());
    delays.DelayCallback(new SamuraiOSCrimeCheck(), 4.0, false);
    delays.DelayCallback(new SamuraiOSCrimeCheck(), 10.0, false);
  }

  // Takes the crimes whose pins are completed off the shade and the MAP.
  public final func Check() -> Void {
    let notices = SamuraiOSNotices.Get();
    let system = GameInstance.GetMappinSystem(GetGameInstance());
    if ArraySize(this.m_crimes) == 0 || !IsDefined(notices) || !IsDefined(system) { return; }
    let pins: array<ref<IMappin>>;
    system.GetMappins(gamemappinsMappinTargetType.Map, pins);
    for pin in pins {
      if IsDefined(pin) && SamuraiOSCrimeWatch.IsCrime(pin.GetVariant())
        && Equals(pin.GetPhase(), gamedataMappinPhase.CompletedPhase) {
        let crime = this.At(pin.GetWorldPosition());
        if IsDefined(crime) {
          if notices.Has(crime.key) {
            notices.Remove(crime.key);
            SamuraiOSLog.Info("crimes: done, " + crime.key + " taken off the shade");
          }
          if IsDefined(this.m_followed) && Equals(this.m_followed.key, crime.key) { this.Unfollow("done"); }
        }
      }
    }
  }
}

public class SamuraiOSCrimeCheck extends DelayCallback {
  public func Call() -> Void {
    let watch = SamuraiOSCrimeWatch.Get();
    if IsDefined(watch) { watch.Check(); }
  }
}

@wrapMethod(JournalNotificationQueue)
protected cb func OnTrackedMappinUpdated(value: Variant) -> Bool {
  let pin = FromVariant<ref<IScriptable>>(value) as IMappin;
  let watch = SamuraiOSCrimeWatch.Get();
  if IsDefined(watch) && IsDefined(pin) { watch.Announced(pin); }
  return wrappedMethod(value);
}

@wrapMethod(JournalNotificationQueue)
protected cb func OnNCPDJobDoneEvent(evt: ref<NCPDJobDoneEvent>) -> Bool {
  let watch = SamuraiOSCrimeWatch.Get();
  if IsDefined(watch) { watch.JobDone(); }
  return wrappedMethod(evt);
}
