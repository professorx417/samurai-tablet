// SamuraiOS logging - the redscript half of the log bridge.
//
// WHY A BRIDGE. In the released game, redscript's own log calls (FTLog, and
// Codeware's Print/ModLog) were tested and reach no file we can read. Lua's
// print() does: it lands in CET's log
//   bin\x64\plugins\cyber_engine_tweaks\scripting.log
// So SamuraiOS code writes lines here, and a small Lua module (the CET mod
// SamuraiOS) collects them every frame and prints them.
//
// USE.   SamuraiOSLog.Info("tablet screen ready");
//        SamuraiOSLog.Warn("..."); SamuraiOSLog.Error("...");
//        SamuraiOSLog.Debug("..."): only with "debug": true in the CET mod's settings.json
//        (modules\os\settings.lua pushes it here: SetDebug). Build costly lines only when
//        SamuraiOSLog.IsDebug().
//
// If the Lua half is not installed, lines simply wait here, capped at MaxLines
// (oldest dropped), so nothing grows without limit.

module SamuraiOS.Log

public class SamuraiOSLogSystem extends ScriptableSystem {
  private let m_lines: array<String>;
  private let m_dropped: Int32;
  private let m_debug: Bool;   // from settings.json "debug" (the CET side, SetDebug)

  public final func SetDebug(on: Bool) -> Void { this.m_debug = on; }
  public final func IsDebug() -> Bool { return this.m_debug; }

  public static func MaxLines() -> Int32 { return 200; }

  public static func Get() -> ref<SamuraiOSLogSystem> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Log.SamuraiOSLogSystem") as SamuraiOSLogSystem;
  }

  public final func Add(level: String, text: String) -> Void {
    ArrayPush(this.m_lines, "[" + level + "] " + text);
    while ArraySize(this.m_lines) > SamuraiOSLogSystem.MaxLines() {
      ArrayErase(this.m_lines, 0);
      this.m_dropped += 1;
    }
  }

  // Called by the Lua half: hands over every waiting line and clears the list.
  public final func Take() -> array<String> {
    let out = this.m_lines;
    if this.m_dropped > 0 {
      ArrayInsert(out, 0, "[WARN] " + ToString(this.m_dropped) + " earlier line(s) were dropped (log reader not running?)");
      this.m_dropped = 0;
    }
    ArrayClear(this.m_lines);
    return out;
  }
}

public abstract class SamuraiOSLog extends IScriptable {
  public static func Info(text: String) -> Void { SamuraiOSLog.Write("INFO", text); }
  public static func Warn(text: String) -> Void { SamuraiOSLog.Write("WARN", text); }
  public static func Error(text: String) -> Void { SamuraiOSLog.Write("ERROR", text); }
  public static func Debug(text: String) -> Void {
    if SamuraiOSLog.IsDebug() { SamuraiOSLog.Write("DEBUG", text); }
  }
  public static func IsDebug() -> Bool {
    let system = SamuraiOSLogSystem.Get();
    return IsDefined(system) && system.IsDebug();
  }

  private static func Write(level: String, text: String) -> Void {
    let system = SamuraiOSLogSystem.Get();
    if IsDefined(system) {
      system.Add(level, text);
    }
  }
}
