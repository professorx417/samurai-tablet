// SamuraiOS WEB (2026-12-22): the real web, in NET's second tab (Net.reds).
//
// HOW A PAGE GETS HERE. The page is drawn by a browser running beside the game (Chromium), and its
// pictures are painted over a looping video of the game's, the CANVAS, as the game decodes it
// (SamuraiTabletWeb.dll, source\web-plugin). NET plays that video at the page's place; a finger's taps
// and drags go back to the browser as lines of text.
//
// This system is where the two sides meet: NET says what it wants (Want, Send, Drag, TapAt), and the
// CET side (modules\os\web.lua) carries it to the DLL and brings the news (Report). The scripts can't
// name the DLL's functions themselves: without the DLL they would not compile, and it is optional.
// No DLL, no Poll: Present stays false and NET shows no tabs.
//
// Nothing is saved: the address last shown is kept only until the game is closed or a save loaded.

module SamuraiOS.Net
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.TextWidth.*

public class SamuraiOSWeb extends ScriptableSystem {
  private let m_present: Bool;
  private let m_session: Int32;           // counts the browser starts asked for
  private let m_on: Bool;
  private let m_height: Int32;            // the page's height in web pixels (its width is always 720)
  private let m_commands: array<String>;  // for the browser (source\web-plugin\browser\main.cpp)
  private let m_drag: Float;              // dragged since the last Take, in page heights
  // The news.
  private let m_shown: Int32;             // the canvases that got a picture so far; 0: this one gets none now
  private let m_shownLast: Int32;         // ... as last seen above 0
  private let m_shownBefore: Int32;       // ... when NET last made a canvas
  private let m_running: Bool;
  private let m_back: Bool;
  private let m_loading: Bool;
  private let m_typing: Int32;            // a text box of the page was tapped: a new number each time; 0 = none
  private let m_address: String;
  private let m_error: String;
  private let m_app: wref<SamuraiOSNetApp>;

  public static func Get() -> ref<SamuraiOSWeb> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Net.SamuraiOSWeb") as SamuraiOSWeb;
  }
  public static func PageWidth() -> Float { return 720.0; }

  // ---- the CET side

  // Several times a second: the browser wanted, as a number that changes with every start; 0 = none.
  public final func Poll() -> Int32 {
    this.m_present = true;
    return this.m_on ? this.m_session : 0;
  }
  public final func Height() -> Int32 { return this.m_height; }
  // Where a start begins: the page last shown, or the browser's start page.
  public final func StartAddress() -> String {
    let n = StrLen(this.m_address);
    return n == 0 || n > 2000 ? "home" : this.m_address;
  }
  // The next command, "" when there is none.
  public final func Take() -> String {
    if AbsF(this.m_drag) > 0.0005 {
      let line = "scroll " + FloatToStringPrec(this.m_drag, 4);
      this.m_drag = 0.0;
      return line;
    }
    if ArraySize(this.m_commands) == 0 { return ""; }
    let first = this.m_commands[0];
    ArrayErase(this.m_commands, 0);
    return first;
  }
  public final func Report(shown: Int32, running: Bool, back: Bool, loading: Bool, typing: Int32,
    address: String) -> Void {
    this.m_shown = shown;
    if shown > 0 { this.m_shownLast = shown; }
    if this.m_running && !running && this.m_on { this.m_error = "The browser stopped"; }
    this.m_running = running;
    this.m_back = back;
    this.m_loading = loading;
    this.m_typing = typing;
    if StrLen(address) > 0 { this.m_address = address; }
    this.Tell();
  }
  public final func Failed(why: String) -> Void {
    this.m_running = false;
    this.m_error = "The browser did not start: " + why;
    SamuraiOSLog.Warn("web: did not start: " + why);
    this.Tell();
  }
  private final func Tell() -> Void {
    let app = this.m_app;
    if IsDefined(app) { app.OnWebNews(); }
  }

  // ---- NET

  public final func Present() -> Bool { return this.m_present; }
  public final func Listen(app: ref<SamuraiOSNetApp>) -> Void { this.m_app = app; }

  public final func Want(on: Bool) -> Void {
    if Equals(on, this.m_on) { return; }
    this.m_on = on;
    this.Fresh();
    if on { this.m_session += 1; }
    SamuraiOSLog.Info(on ? "web: on" : "web: off");
  }
  // After it stopped or failed.
  public final func Restart() -> Void {
    if !this.m_on { return; }
    this.m_session += 1;
    this.Fresh();
  }
  private final func Fresh() -> Void {
    ArrayClear(this.m_commands);
    this.m_drag = 0.0;
    this.m_running = false;
    this.m_back = false;
    this.m_loading = true;
    this.m_typing = 0;
    this.m_error = "";
    this.m_shown = 0;
  }
  // NET makes a new canvas.
  public final func NewCanvas() -> Void {
    this.m_shownBefore = this.m_shownLast;
    this.m_shown = 0;
  }
  public final func SetHeight(height: Int32) -> Void {
    if height == this.m_height { return; }
    this.m_height = height;
    if this.m_on { this.Send("height " + ToString(height)); }
  }
  // The canvas on the screen has the page's picture (until then it shows the game's own video).
  public final func Ready() -> Bool { return this.m_shown > this.m_shownBefore; }
  public final func Running() -> Bool { return this.m_on && this.m_running; }
  public final func Error() -> String { return this.m_error; }
  public final func CanBack() -> Bool { return this.m_on && this.m_back; }
  public final func Typing() -> Int32 { return this.m_typing; }

  public final func Send(command: String) -> Void {
    if this.m_on && ArraySize(this.m_commands) < 32 { ArrayPush(this.m_commands, command); }
  }
  public final func GoHome() -> Void {
    this.m_address = "";
    if StrLen(this.m_error) > 0 { this.Restart(); } else { this.Send("home"); }
  }
  // What was typed in the address bar: an address, or words to search for (the browser decides).
  public final func Go(typed: String) -> Void {
    if StrLen(this.m_error) > 0 { this.Restart(); return; }
    this.m_loading = true;
    this.Send("go " + typed);
  }
  public final func Drag(pages: Float) -> Void { this.m_drag += pages; }

  // A finger at `at` (screen units, SamuraiOSShell.TouchedAt) tapped the page shown in `box`.
  public final func TapAt(box: ref<inkWidget>, at: Vector2) -> Void {
    let size = box.GetSize();
    let scale = SamuraiOSUi.ScaleOf(box);
    let corner = WidgetUtils.LocalToGlobal(box);
    let w = size.X * scale.X;
    let h = size.Y * scale.Y;
    if w <= 0.0 || h <= 0.0 { return; }
    this.Send("tap " + FloatToStringPrec(ClampF((at.X - corner.X) / w, 0.0, 0.999), 4)
      + " " + FloatToStringPrec(ClampF((at.Y - corner.Y) / h, 0.0, 0.999), 4));
  }

  // The address as the top row shows it: without its "https://www.", no wider than `w`.
  public final func AddressLine(font: Int32, w: Float) -> String {
    let text = this.m_address;
    if Equals(text, "home") { text = ""; }
    if StrBeginsWith(text, "https://") { text = StrAfterFirst(text, "https://"); }
    if StrBeginsWith(text, "www.") { text = StrAfterFirst(text, "www."); }
    if this.m_loading { text = StrLen(text) > 0 ? "... " + text : "..."; }
    if StrLen(text) > 200 { text = StrLeft(text, 200); }
    if SamuraiOSTextWidth.Width(text, font) <= w { return text; }
    let n = StrLen(text);
    while n > 1 && SamuraiOSTextWidth.Width(StrLeft(text, n) + "...", font) > w { n -= 1; }
    return StrLeft(text, n) + "...";
  }
}
