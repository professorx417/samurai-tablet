// SamuraiOS NOTIFICATIONS (2026-12-18): the log behind the notification shade (Shade.reds).
//
// WHY OUR OWN. The game keeps no history of its notifications: its on-screen queues
// (JournalNotificationQueue and the rest) show each one for a few seconds and forget it. What
// it does keep: every text's own time stamp and read state (JournalManager.GetEntryTimestamp,
// IsEntryVisited), every mail's read state; a call leaves nothing. So the apps that already
// notice new things post them here (Messages: each unread text; Email: a new mail; the call
// watch in Call.reds: a missed call; Crimes.reds: an NCPD alert), and the shade lists what is here.
//
// WHAT STAYS. A notice stays until it is opened from the shade, cleared (CLEAR ALL), or the
// thing itself is seen (a text read, a mail opened: the apps take theirs back out). Opened or
// cleared, its key is remembered for the session, so the next scan doesn't post it again. The
// log lasts the game session, not across a load: after one, the unread texts come back from
// the game's own data on the first scan, with their times.
//
// ONE ROW PER CONVERSATION (2026-12-24, the user: Jefferson's five texts in a row were five rows).
// Every unread text is still a notice of its own here, remembered, cleared and read by itself;
// Rows() gives the shade one per conversation: its newest text, and how many it stands for
// ("5 NEW"). The bar's count is of rows too. Mails, calls and crimes are a row each.

module SamuraiOS.Core
import SamuraiOS.Log.*

public class SamuraiOSNotice extends IScriptable {
  public let key: String;       // what it is about, once: "text:<entry hash>", "mail:<index>", "call:<n>", "crime:<n>"
  public let kind: String;      // "text" | "mail" | "call" | "crime"
  public let title: String;     // who or what: the sender, the caller, the kind of crime
  public let preview: String;   // the text, the mail's subject, what to do about the crime; "" for a call
  public let at: Float;         // game time, seconds (for the order); -1 = not known
  public let stamp: GameTime;   // the same, for Time()
  public let day: Int32;        // the game's day number it came on (the shade says "yesterday")
  public let app: String;       // the app a tap opens
  public let target: String;    // ... at what (SamuraiOSShell.OpenAppAt); "" = just the app
  public let seen: Bool;        // V has had the shade down with it there: no longer on the status strip
  public let texts: Int32;      // how many texts its row on the shade stands for (SamuraiOSNotices.Rows)

  public static func Make(key: String, kind: String, title: String, preview: String, at: GameTime,
    app: String, target: String) -> ref<SamuraiOSNotice> {
    let n = new SamuraiOSNotice();
    n.key = key;
    n.kind = kind;
    n.title = title;
    n.preview = preview;
    n.at = Cast<Float>(GameTime.GetSeconds(at));
    n.stamp = at;
    n.day = GameTime.Days(at);
    n.app = app;
    n.target = target;
    return n;
  }

  // As the tablet's clock shows it. Not kept as text: the clock's setting may change meanwhile.
  public final func Time() -> String { return SamuraiOSShell.ClockText(this.stamp); }

  // Stamped with the game's clock now: for what carries no time of its own (a mail, a call).
  public static func Now() -> GameTime {
    return GameInstance.GetTimeSystem(GetGameInstance()).GetGameTime();
  }
}

public class SamuraiOSNotices extends ScriptableSystem {
  private let m_list: array<ref<SamuraiOSNotice>>;   // in the order posted
  private let m_done: array<String>;                 // keys opened or cleared this session
  private let m_version: Int32;                       // changes with every change (the shade redraws)
  // The unread conversations Messages last read the texts of (Messages.SyncNotices): kept here,
  // for the session, so a new tablet screen (a new Messages app) doesn't read them all again.
  public let textSig: String;

  // A load (or a new game) attaches the player: the log starts afresh, whether or not the game
  // keeps this system across the load (the shell registry marks a load the same way).
  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) -> Void {
    ArrayClear(this.m_list);
    ArrayClear(this.m_done);
    this.textSig = "";
    this.m_version += 1;
  }

  public static func Get() -> ref<SamuraiOSNotices> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Core.SamuraiOSNotices") as SamuraiOSNotices;
  }

  public final func Version() -> Int32 { return this.m_version; }

  // The shade's rows, newest first: one per conversation, every other notice its own.
  public final func Rows() -> array<ref<SamuraiOSNotice>> {
    let rows: array<ref<SamuraiOSNotice>>;
    for n in this.Newest() {
      n.texts = 1;
      let i = ArraySize(rows) - 1;
      while i >= 0 && !this.SameRow(rows[i], n) { i -= 1; }
      if i < 0 {
        ArrayPush(rows, n);
      } else {
        let row = rows[i];
        row.texts += 1;
        // Two with the same time: the later one in the conversation is the one to show.
        if n.at == row.at { n.texts = row.texts; rows[i] = n; }
      }
    }
    return rows;
  }

  public final func Count() -> Int32 {
    let rows = this.Rows();
    return ArraySize(rows);
  }

  private final func SameRow(a: ref<SamuraiOSNotice>, b: ref<SamuraiOSNotice>) -> Bool {
    return Equals(a.kind, "text") && Equals(b.kind, "text") && Equals(a.target, b.target);
  }

  // Newest first (by game time; those without a time after the timed ones).
  public final func Newest() -> array<ref<SamuraiOSNotice>> {
    let out: array<ref<SamuraiOSNotice>>;
    for n in this.m_list {
      let i = 0;
      while i < ArraySize(out) && out[i].at >= n.at { i += 1; }
      ArrayInsert(out, i, n);
    }
    return out;
  }

  // A new notice; nothing if its key is here already or was opened or cleared.
  public final func Post(n: ref<SamuraiOSNotice>) -> Void {
    if !IsDefined(n) || ArrayContains(this.m_done, n.key) || this.Has(n.key) { return; }
    ArrayPush(this.m_list, n);
    this.m_version += 1;
    SamuraiOSLog.Info("notices: " + n.kind + " from '" + n.title + "' at " + n.Time() + " (" + ToString(ArraySize(this.m_list)) + " in the shade)");
  }

  // Announced again: the old one goes and this one is new, also if it was opened or cleared (a crime
  // V comes back to: Crimes.reds).
  public final func Renew(n: ref<SamuraiOSNotice>) -> Void {
    if !IsDefined(n) { return; }
    ArrayRemove(this.m_done, n.key);
    this.Remove(n.key);
    this.Post(n);
  }

  public final func Has(key: String) -> Bool {
    for n in this.m_list { if Equals(n.key, key) { return true; } }
    return false;
  }

  // Is anything not yet seen on the shade about this (an app and what in it: a conversation's hash,
  // a mail's index)? The status strip shows a text or a mail only while there is (Messages/Email
  // StatusText), so CLEAR ALL and a row opened take it off the strip too (the user's note, 2026-12-18).
  public final func UnseenFor(app: String, target: String) -> Bool {
    for n in this.m_list { if !n.seen && Equals(n.app, app) && Equals(n.target, target) { return true; } }
    return false;
  }

  // The shade was down and goes up again: what is on it leaves the status strip, and stays on the
  // shade (the user's note, 2026-12-23). A newer text, or a crime announced again, is a new notice.
  public final func SeenAll() -> Void {
    let count = 0;
    for n in this.m_list { if !n.seen { n.seen = true; count += 1; } }
    if count > 0 { SamuraiOSLog.Info("notices: " + ToString(count) + " seen on the shade"); }
  }

  // Gone without being remembered: the thing itself was seen (a text read, a mail opened).
  public final func Remove(key: String) -> Void {
    let i = ArraySize(this.m_list) - 1;
    while i >= 0 {
      if Equals(this.m_list[i].key, key) { ArrayErase(this.m_list, i); this.m_version += 1; }
      i -= 1;
    }
  }

  // Every notice of `kind` whose key isn't in `keep`: what the app no longer has (read since).
  public final func KeepOnly(kind: String, keep: array<String>) -> Void {
    let i = ArraySize(this.m_list) - 1;
    while i >= 0 {
      let n = this.m_list[i];
      if Equals(n.kind, kind) && !ArrayContains(keep, n.key) { ArrayErase(this.m_list, i); this.m_version += 1; }
      i -= 1;
    }
  }

  // Opened from the shade: gone, and not posted again this session.
  public final func Done(key: String) -> Void {
    if !ArrayContains(this.m_done, key) { ArrayPush(this.m_done, key); }
    this.Remove(key);
  }

  // A row opened from the shade: all the texts it stands for (a notice of another kind, itself).
  public final func DoneRow(row: ref<SamuraiOSNotice>) -> Void {
    let keys: array<String>;
    ArrayPush(keys, row.key);
    for n in this.m_list { if this.SameRow(row, n) { ArrayPush(keys, n.key); } }
    for key in keys { this.Done(key); }
  }

  // CLEAR ALL: every notice gone, none posted again this session. The game's own read state is
  // left as it is (a text stays unread until its conversation is opened, as the game has it).
  public final func ClearAll() -> Void {
    for n in this.m_list { if !ArrayContains(this.m_done, n.key) { ArrayPush(this.m_done, n.key); } }
    let count = ArraySize(this.m_list);
    ArrayClear(this.m_list);
    this.m_version += 1;
    SamuraiOSLog.Info("notices: cleared (" + ToString(count) + ")");
  }
}
