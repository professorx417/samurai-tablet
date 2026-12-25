// SamuraiOS NET: the game's own web browser on the tablet (first try, 2026-12-02).
//
//   top    BACK (the page before), HOME (the site list), the page's address; ▲ ▼ scroll
//   below  the game's browser, as the game draws it: its pages and links (its own address
//          bar hidden, as the top row does its job)
//
// TWO TABS (2026-12-22), if SamuraiTabletWeb.dll is there: CITY, all of the above, and WEB, the real
// web under the same top row (Web.reds has how; the parts here say WEB).
//
// WHAT IT USES (read in the game's scripts 2026-12-02):
//   The tablet is a computer, and every computer's screen (ComputerMainLayoutWidgetController)
//   already holds the game's browser (m_internetData, the widget DevicesUIDefinitions.
//   InternetBrowserWidget; its BrowserController loads pages). Pages are journal entries
//   (JournalInternetPage) found by address; "NETdir://ncity.pub" is the home page listing the
//   sites the story has made visible. Links are the game's own LinkControllers, pressed with
//   the same "click" as our buttons.
//   NET borrows that browser into its screen while open and puts it back on close, as the
//   reply panel borrows the game's choice list (SamuraiOSMovedWidget). Nothing is copied.
// OTHER MODS ON THE SAME BROWSER:
//   - Samurai's tablet fits each page to the screen every 0.25 s (SamuraiBrowserFit; its Lua
//     sets the browser to the screen's size, 3840 x 1646 measured, and scales the page). NET
//     shows the browser at that size, scaled into its area, so his fit keeps working.
//   - Samurai's TV plays inside this browser: it is closed first, as the TV app does.
//   - BrowserExtension (if installed) adds sites to the home page; nothing here depends on it.

module SamuraiOS.Net
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.HudHide.*
import SamuraiOS.Keyboard.*
import SamuraiOS.TextWidth.*
import SamuraiOS.Minimap.*   // SamuraiOSMovedWidget: a game widget moved onto our screen, and put back

// The computer screen's browser widget (protected there).
@addMethod(ComputerMainLayoutWidgetController)
public final func SamuraiOSBrowserWidget() -> wref<inkWidget> {
  return this.m_internetData;
}

// Loads a page by address, as the browser's own links and home button do (its method is private).
@addMethod(BrowserController)
public final func SamuraiOSLoad(address: String) -> Void {
  this.LoadWebPage(address);
}

// The address of the page shown (or being loaded), from the browser's own address line:
// BrowserExtension's added sites show theirs there too but have no journal page.
@addMethod(BrowserController)
public final func SamuraiOSAddress() -> String {
  let page = this.m_currentRequestedPage;
  if IsDefined(page) { return page.GetAddress(); }
  if IsDefined(this.m_currentPage) { return inkTextRef.GetText(this.m_addressText); }
  return "";
}

// A page is shown or being loaded.
@addMethod(BrowserController)
public final func SamuraiOSHasPage() -> Bool {
  return IsDefined(this.m_currentPage) || IsDefined(this.m_currentRequestedPage);
}

// The page's widget, as shown (its root, inside the browser's page_content).
@addMethod(BrowserController)
public final func SamuraiOSPage() -> wref<inkCompoundWidget> {
  return this.m_currentPage;
}

public class SamuraiOSNetApp extends SamuraiOSApp {
  private let m_shell: wref<SamuraiOSShell>;
  private let m_moved: ref<SamuraiOSMovedWidget>;
  private let m_open: Bool;
  private let m_history: array<String>;   // the pages before this one, oldest first
  private let m_address: String;          // the page shown, as last seen
  private let m_goingBack: Bool;          // the next change of page is BACK, not a new page
  private let m_back: wref<inkCanvas>;
  private let m_up: wref<inkCanvas>;
  private let m_down: wref<inkCanvas>;
  private let m_addressText: wref<inkText>;
  // Scrolling (see Scroll): how far the whole page is moved up in the frame, in screen
  // units, and the frame's size and the browser's place in it.
  private let m_offset: Float;
  private let m_boxW: Float;
  private let m_boxH: Float;
  private let m_holderX: Float;
  private let m_area: wref<inkScrollArea>;   // the page's scroll area (ScrollArea)
  private let m_areaAddress: String;         // ... for this address
  private let m_areaLooks: Int32;            // ... found the same this many times
  // WEB
  private let m_web: Bool;                   // the WEB tab is chosen
  private let m_screen: wref<inkCanvas>;
  private let m_canvas: ref<inkVideo>;       // the clip the page is painted on; kept through rebuilds of the screen
  private let m_canvasOn: wref<inkCanvas>;   // ... made for this screen
  private let m_stalled: Int32;              // half seconds without a picture on it
  private let m_tries: Int32;                // new ones made because of that
  private let m_page: wref<inkCanvas>;       // the page's place on the screen
  private let m_cover: wref<inkCanvas>;      // over the canvas until it has the page's picture
  private let m_coverText: wref<inkText>;
  private let m_addressFont: Int32;
  private let m_addressW: Float;
  private let m_zone: wref<inkCanvas>;       // the scroller zone around m_page
  private let m_pageH: Float;                // the page's height now (less while the keyboard is up)
  private let m_keyboard: ref<SamuraiOSKeyboard>;
  private let m_typing: Int32;               // the keyboard types into: 0 nothing (hidden), 1 the address bar, 2 the page
  private let m_typed: String;               // in the address bar so far
  private let m_typingSeen: Int32;           // the page's text box last answered (SamuraiOSWeb.Typing)

  public func Id() -> String { return "net"; }
  public func Title() -> String { return "NET"; }
  public func Letter() -> String { return "N"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's own NET icon, a wireframe globe: the one on a computer screen's NET button.
    image.SetAtlasResource(r"base\\gameplay\\gui\\world\\computers\\miltech_os.inkatlas");
    image.SetTexturePart(n"iconInternet");
    return true;
  }
  // Measured off the texture (alpha > 40): the globe fills its whole 140 x 141 cell.
  public func IconCell() -> Vector2 { return new Vector2(140.0, 141.0); }
  public func IconBox() -> Vector4 { return new Vector4(0.0, 0.0, 140.0, 141.0); }

  public static func Home() -> String { return "NETdir://ncity.pub"; }

  // ---- the browser

  private final func Controller() -> ref<ComputerInkGameController> {
    let shell = this.m_shell;
    if !IsDefined(shell) { return null; }
    return shell.Receiver() as ComputerInkGameController;
  }

  private final func Layout() -> ref<ComputerMainLayoutWidgetController> {
    let c = this.Controller();
    if !IsDefined(c) { return null; }
    return c.GetMainLayoutController();
  }

  private final func BrowserWidget() -> wref<inkWidget> {
    let moved = this.m_moved;
    if IsDefined(moved) && moved.IsMoved() { return moved.Widget(); }
    let layout = this.Layout();
    if !IsDefined(layout) { return null; }
    return layout.SamuraiOSBrowserWidget();
  }

  private final func Browser() -> ref<BrowserController> {
    let w = this.BrowserWidget();
    if !IsDefined(w) { return null; }
    return w.GetController() as BrowserController;
  }

  private final func Address() -> String {
    let b = this.Browser();
    if !IsDefined(b) { return ""; }
    return b.SamuraiOSAddress();
  }

  private final func Load(address: String) -> Void {
    let b = this.Browser();
    if !IsDefined(b) {
      SamuraiOSLog.Warn("net: no browser to load " + address);
      return;
    }
    SamuraiOSLog.Info("net: load " + address);
    b.SamuraiOSLoad(address);
  }

  // Back where the game keeps it (inside the hidden computer screen).
  private final func GiveBack(reason: String) -> Void {
    let moved = this.m_moved;
    if IsDefined(moved) && moved.IsMoved() { moved.PutBack(reason); }
  }

  // ---- the app's life

  // The browser's "page not found" (where a computer with no starting page opens).
  public static func IsError(address: String) -> Bool {
    return StrLen(address) == 0 || StrContains(address, "page_not_found");
  }

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    this.m_open = true;
    if this.m_web { this.SyncWeb(); return; }
    // Nothing real shown yet (the tablet's computer has no starting page): the site list.
    let b = this.Browser();
    if IsDefined(b) && (!b.SamuraiOSHasPage() || SamuraiOSNetApp.IsError(this.Address())) {
      this.Load(SamuraiOSNetApp.Home());
    }
    this.m_address = this.Address();
    this.Refresh();
  }

  public func OnClose() -> Void {
    this.m_open = false;
    this.SyncWeb();
    this.m_canvas = null;
    this.m_tries = 0;
    this.GiveBack("NET closed");
  }

  // Twice a second while open: keeps the browser shown (the computer screen may hide it),
  // and notices a new page (a link was pressed) for BACK and the address line.
  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    if !this.m_open { return; }
    if this.m_web { this.SyncWeb(); this.WatchCanvas(shell); return; }
    let moved = this.m_moved;
    if IsDefined(moved) && moved.IsMoved() {
      if !moved.IsStillHere() { moved.Drop("someone else has the browser now"); return; }
      moved.Keep();
    }
    let now = this.Address();
    if !Equals(now, this.m_address) {
      if this.m_goingBack {
        this.m_goingBack = false;
      } else if !SamuraiOSNetApp.IsError(this.m_address) {
        ArrayPush(this.m_history, this.m_address);
        if ArraySize(this.m_history) > 30 { ArrayErase(this.m_history, 0); }
      }
      SamuraiOSLog.Info("net: page " + now + " (from " + this.m_address + ")");
      this.m_address = now;
      this.m_offset = 0.0;   // a new page starts at its top
    }
    this.Refresh();
  }

  // The address line, BACK and the scroll buttons, as the page is now (also puts the
  // page where the scrolling has it, as Samurai's fit may have resized it meanwhile).
  private final func Refresh() -> Void {
    let text = this.m_addressText;
    if IsDefined(text) { text.SetText(this.m_address); }
    let back = this.m_back;
    if IsDefined(back) { SamuraiOSUi.SetEnabled(back, ArraySize(this.m_history) > 0); }
    this.PlacePage();
    let area = this.ScrollArea();
    let canInner = IsDefined(area) && SamuraiOSNetApp.Scrollable(area);
    let pos = canInner ? area.GetVerticalScrollPosition() : 0.0;
    let up = this.m_up;
    if IsDefined(up) { SamuraiOSUi.SetEnabled(up, this.m_offset > 0.5 || (canInner && pos > 0.001)); }
    let down = this.m_down;
    if IsDefined(down) { SamuraiOSUi.SetEnabled(down, this.m_offset < this.MaxOffset() - 0.5 || (canInner && pos < 0.999)); }
  }

  // ---- scrolling
  //
  // Two kinds, one after the other (▼ first the page, then inside it; ▲ the reverse):
  //   the page    Samurai's fit scales a page to the screen's width, so a tall one can run
  //               past the frame's bottom: ▼ moves the whole page up inside the frame (the
  //               frame clips it, so it never covers the buttons above).
  //   inside it   a page's text sits in its own scroll area (the scroll bar on its right
  //               edge); ▼ moves that, as the mouse wheel does on a computer
  //               (inkScrollArea.ScrollVertical, 0 = top .. 1 = bottom).

  // The page's bottom edge, in frame units (0 if no page).
  private final func PageBottom() -> Float {
    let b = this.Browser();
    let moved = this.m_moved;
    if !IsDefined(b) || !IsDefined(moved) || !moved.IsMoved() { return 0.0; }
    let page = b.SamuraiOSPage();
    let inner = moved.Inner();
    if !IsDefined(page) || !IsDefined(inner) { return 0.0; }
    let content = page.GetParentWidget();
    let pageMargin = page.GetMargin();
    let top = pageMargin.top;
    let h = page.GetHeight();
    if IsDefined(content) {
      let contentMargin = content.GetMargin();
      top += contentMargin.top;
      if h < 8.0 { h = content.GetHeight(); }
    }
    let pageScale = page.GetScale();
    let innerScale = inner.GetScale();
    return (top + h * pageScale.Y) * innerScale.X;
  }

  private final func MaxOffset() -> Float {
    return MaxF(0.0, this.PageBottom() - this.m_boxH);
  }

  // The browser in its frame, moved up by the page's scroll.
  private final func PlacePage() -> Void {
    let moved = this.m_moved;
    if !IsDefined(moved) || !moved.IsMoved() { return; }
    let inner = moved.Inner();
    if !IsDefined(inner) { return; }
    this.m_offset = ClampF(this.m_offset, 0.0, this.MaxOffset());
    inner.SetMargin(inkMargin(this.m_holderX, -this.m_offset, 0.0, 0.0));
  }

  // The page's biggest scroll area that has more than it shows (none: null).
  // Found by walking the page; kept per address once it has been the same for a few looks
  // (about 2 s at the watch's 2 Hz: a page may still be filling in), and looked for again when
  // it goes or stops scrolling (2026-12-04; the page was walked twice a second).
  private final func ScrollArea() -> wref<inkScrollArea> {
    let cached = this.m_area;
    if IsDefined(cached) && Equals(this.m_address, this.m_areaAddress) && this.m_areaLooks >= 4
      && SamuraiOSNetApp.Scrollable(cached) {
      return cached;
    }
    let b = this.Browser();
    if !IsDefined(b) { return null; }
    let page = b.SamuraiOSPage();
    if !IsDefined(page) { return null; }
    let areas: array<wref<inkScrollArea>>;
    SamuraiOSNetApp.FindScrollAreas(page, 0, areas);
    let best: wref<inkScrollArea>;
    let bestH = 0.0;
    for a in areas {
      let v = a.GetViewportSize();
      if SamuraiOSNetApp.Scrollable(a) && v.Y > bestH { best = a; bestH = v.Y; }
    }
    if Equals(this.m_address, this.m_areaAddress) && best == cached {
      this.m_areaLooks += 1;
    } else {
      this.m_areaAddress = this.m_address;
      this.m_areaLooks = 0;
    }
    this.m_area = best;
    return best;
  }

  private static func Scrollable(a: wref<inkScrollArea>) -> Bool {
    let c = a.GetContentSize();
    let v = a.GetViewportSize();
    return c.Y > v.Y + 1.0;
  }

  private static func FindScrollAreas(w: wref<inkWidget>, depth: Int32, out areas: array<wref<inkScrollArea>>) -> Void {
    if !IsDefined(w) || depth > 14 { return; }
    let area = w as inkScrollArea;
    if IsDefined(area) { ArrayPush(areas, area); }
    let compound = w as inkCompoundWidget;
    if !IsDefined(compound) { return; }
    let n = compound.GetNumChildren();
    let i = 0;
    while i < n {
      SamuraiOSNetApp.FindScrollAreas(compound.GetWidgetByIndex(i), depth + 1, areas);
      i += 1;
    }
  }

  // The page's own scroll bars follow a scroll made here.
  private static func UpdateScrollBars(w: wref<inkWidget>, depth: Int32) -> Void {
    if !IsDefined(w) || depth > 14 { return; }
    let c = w.GetController() as inkScrollController;
    if IsDefined(c) { c.UpdateScrollPositionFromScrollArea(); }
    let compound = w as inkCompoundWidget;
    if !IsDefined(compound) { return; }
    let n = compound.GetNumChildren();
    let i = 0;
    while i < n {
      SamuraiOSNetApp.UpdateScrollBars(compound.GetWidgetByIndex(i), depth + 1);
      i += 1;
    }
  }

  // ▼ (down true) or ▲: straight to the page's bottom or top (2026-12-18, as every list's arrows;
  // until then most of a frame's height a press): the page moved in its frame, and the page's
  // own scroll area, if it has one, scrolled to its end.
  private final func Scroll(down: Bool) -> Void {
    let maxOffset = this.MaxOffset();
    let area = this.ScrollArea();
    let canInner = IsDefined(area) && SamuraiOSNetApp.Scrollable(area);
    this.m_offset = down ? maxOffset : 0.0;
    if canInner { area.ScrollVertical(down ? 1.0 : 0.0); }
    let what = "page at " + ToString(RoundF(this.m_offset)) + " of " + ToString(RoundF(maxOffset))
      + (canInner ? ", scroll area at " + ToString(area.GetVerticalScrollPosition()) : "");
    let b = this.Browser();
    if IsDefined(b) { SamuraiOSNetApp.UpdateScrollBars(b.SamuraiOSPage(), 0); }
    SamuraiOSLog.Info("net: " + (down ? "to the bottom" : "to the top") + ": " + what);
    this.Refresh();
  }

  // ---- WEB

  // The browser runs only while its page can be seen: NET open on WEB, the tablet out.
  private final func SyncWeb() -> Void {
    let web = SamuraiOSWeb.Get();
    if !IsDefined(web) { return; }
    let on = this.m_open && this.m_web && SamuraiOSHudHide.TabletOut();
    if !on { this.TypeInto(0); }
    web.Want(on);
    if this.m_web { this.OnWebNews(); }
  }

  // The canvas gets no pictures though the browser runs: a new one, three times at most (2026-12-22:
  // CONNECTING stayed after the notification shade closed, until NET was opened again).
  private final func WatchCanvas(shell: ref<SamuraiOSShell>) -> Void {
    let web = SamuraiOSWeb.Get();
    if !IsDefined(web) || !IsDefined(shell) { return; }
    if web.Ready() { this.m_stalled = 0; this.m_tries = 0; return; }
    if !web.Running() || shell.ShadeOpen() { this.m_stalled = 0; return; }
    this.m_stalled += 1;
    if this.m_stalled < 6 || this.m_tries >= 3 { return; }
    this.m_stalled = 0;
    this.m_tries += 1;
    SamuraiOSLog.Warn("net: no picture on the canvas, making a new one (" + ToString(this.m_tries) + ")");
    this.m_canvas = null;
    shell.RebuildCurrent();
  }

  // Something changed in the browser (Web.reds): the top row and the cover follow.
  public final func OnWebNews() -> Void {
    if !this.m_web { return; }
    let web = SamuraiOSWeb.Get();
    if !IsDefined(web) { return; }
    let failed = StrLen(web.Error()) > 0;
    let text = this.m_addressText;
    if IsDefined(text) {
      if this.m_typing == 1 {
        text.SetText(this.TypedLine());
        text.SetTintColor(StrLen(this.m_typed) > 0 ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Dim());
      } else {
        let line = web.AddressLine(this.m_addressFont, this.m_addressW);
        text.SetText(StrLen(line) > 0 ? line : "Search or type an address");
        text.SetTintColor(SamuraiOSStyle.Dim());
      }
    }
    // A text box in the page: tapped (each tap a new number), or left (0).
    if web.Typing() != this.m_typingSeen {
      this.m_typingSeen = web.Typing();
      if this.m_typingSeen > 0 { this.TypeInto(2); } else if this.m_typing == 2 { this.TypeInto(0); }
    }
    let back = this.m_back;
    if IsDefined(back) { SamuraiOSUi.SetEnabled(back, web.CanBack() && !failed); }
    let cover = this.m_cover;
    if IsDefined(cover) { cover.SetVisible(failed || !web.Ready()); }
    let word = this.m_coverText;
    if IsDefined(word) { word.SetText(failed ? web.Error() + ". HOME starts it again."
      : (this.m_tries >= 3 && this.m_stalled >= 6 ? "No picture. HOME tries again." : "CONNECTING...")); }
  }

  // A drag on the page. Always "moved": the browser doesn't say where the page ends.
  public func OnTouchScroll(zone: String, dy: Float) -> Bool {
    let web = SamuraiOSWeb.Get();
    if !this.m_web || !Equals(zone, "web") || !IsDefined(web) || this.m_pageH <= 0.0 { return false; }
    web.Drag(dy / this.m_pageH);
    return true;
  }

  // ---- typing (Keyboard.reds)

  // The keyboard up for the address bar (1) or the page (2), or away (0). The page keeps to the part
  // above it, so the box typed in stays in sight.
  private final func TypeInto(what: Int32) -> Void {
    if what == this.m_typing { return; }
    this.m_typing = what;
    this.m_typed = "";
    this.ShowKeyboard();
    this.OnWebNews();
  }
  private final func ShowKeyboard() -> Void {
    let web = SamuraiOSWeb.Get();
    let keyboard = this.m_keyboard;
    if !IsDefined(web) || !IsDefined(keyboard) || this.m_boxW <= 0.0 { return; }
    let up = this.m_typing > 0;
    if up { keyboard.Show(this.m_typing == 1 ? "GO" : "ENTER"); } else { keyboard.Close(); }
    this.m_pageH = up ? this.m_boxH - SamuraiOSKeyboard.Height() : this.m_boxH;
    let zone = this.m_zone;
    if IsDefined(zone) { zone.SetSize(this.m_boxW, this.m_pageH); }
    let page = this.m_page;
    if IsDefined(page) { page.SetSize(this.m_boxW, this.m_pageH); }
    web.SetHeight(this.PageHeight());
  }
  private final func PageHeight() -> Int32 {
    return CeilF(SamuraiOSWeb.PageWidth() * this.m_pageH / this.m_boxW);
  }
  private final func PressKey(which: String) -> Void {
    let web = SamuraiOSWeb.Get();
    let keyboard = this.m_keyboard;
    if !IsDefined(web) || !IsDefined(keyboard) || this.m_typing == 0 { return; }
    let key = keyboard.Press(which);
    if StrLen(key) == 0 { return; }
    if Equals(key, SamuraiOSKeyboard.Hide()) { this.TypeInto(0); return; }
    let address = this.m_typing == 1;
    if Equals(key, SamuraiOSKeyboard.Go()) {
      if !address { web.Send("key enter"); return; }
      let typed = this.m_typed;
      if StrLen(typed) > 0 { web.Go(typed); }
      this.TypeInto(0);
      return;
    }
    if Equals(key, SamuraiOSKeyboard.Backspace()) {
      if !address { web.Send("key backspace"); return; }
      this.m_typed = StrLeft(this.m_typed, Max(StrLen(this.m_typed) - 1, 0));
    } else {
      if !address { web.Send("text " + key); return; }
      if StrLen(this.m_typed) < 500 { this.m_typed += key; }
    }
    this.OnWebNews();
  }
  // What is typed in the address bar, its end in sight.
  private final func TypedLine() -> String {
    let text = this.m_typed;
    if StrLen(text) == 0 { return "_"; }
    while StrLen(text) > 1 && SamuraiOSTextWidth.Width(text + "_", this.m_addressFont) > this.m_addressW {
      text = StrRight(text, StrLen(text) - 1);
    }
    return text + "_";
  }

  // The page's place, in the frame's box: the canvas video, wider than high as it is, its lower part
  // cut off by the frame; one button in a scroller zone, for the finger; the cover.
  private final func BuildPage(box: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    let web = SamuraiOSWeb.Get();
    let w = this.m_boxW;
    let h = this.m_boxH;
    this.m_pageH = this.m_typing > 0 ? h - SamuraiOSKeyboard.Height() : h;
    web.SetHeight(this.PageHeight());
    // A rebuild (the status strip came or went) moves the canvas it has, as ON DEMAND does its video.
    let video = this.m_canvas;
    if IsDefined(video) && this.m_canvasOn == this.m_screen {
      video.SetSize(w, w * 9.0 / 16.0);
      video.Reparent(box);
    } else {
      web.NewCanvas();
      video = new inkVideo();
      video.SetName(n"net_web_canvas");
      video.SetAnchor(inkEAnchor.TopLeft);
      video.SetSize(w, w * 9.0 / 16.0);
      video.SetInteractive(false);
      video.SetLoop(true);
      video.SetSyncToAudio(false);
      video.SetVideoPath(r"base\\movies\\misc\\q113\\loop_nameplates.bk2");
      video.Reparent(box);
      video.Play();
      this.m_canvas = video;
      this.m_canvasOn = this.m_screen;
      this.m_stalled = 0;
    }
    let zone = new inkCanvas();
    zone.SetName(StringToName(SamuraiOSScroller.Prefix() + "web"));
    zone.SetSize(w, h);
    zone.Reparent(box);
    let page = new inkCanvas();
    page.SetName(n"samuraios/net/page");
    page.SetSize(w, h);
    page.SetInteractive(true);
    page.Reparent(zone);
    this.m_zone = zone;
    this.m_page = page;
    let cover = new inkCanvas();
    cover.SetSize(w, h);
    cover.SetInteractive(false);
    cover.Reparent(box);
    let back = new inkRectangle();
    back.SetSize(w, h);
    back.SetTintColor(SamuraiOSStyle.Background());
    back.SetInteractive(false);
    back.Reparent(cover);
    let word = SamuraiOSStyle.Text(cover, "", shell.Metrics().BodyText(), SamuraiOSStyle.Dim());
    word.SetAnchor(inkEAnchor.Centered);
    word.SetAnchorPoint(0.5, 0.5);
    this.m_cover = cover;
    this.m_coverText = word;
    this.m_keyboard = SamuraiOSKeyboard.Make(shell, box, "samuraios/net/", 0.0, h - SamuraiOSKeyboard.Height(), w);
    this.ShowKeyboard();   // built again while typing (the status strip came or went): still up
  }

  private final func SwitchTab(web: Bool) -> Void {
    let screen = this.m_screen;
    let shell = this.m_shell;
    if Equals(web, this.m_web) || !IsDefined(screen) || !IsDefined(shell) { return; }
    this.GiveBack("NET tab");
    this.m_canvas = null;
    this.m_tries = 0;
    this.m_web = web;
    this.SyncWeb();
    screen.RemoveAllChildren();
    this.Build(screen, shell);
    this.OnOpen(shell);
  }

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    this.m_shell = shell;
    this.m_screen = screen;
    let web = SamuraiOSWeb.Get();
    let tabs = IsDefined(web) && web.Present();
    if !tabs { this.m_web = false; } else { web.Listen(this); }
    this.m_cover = null;
    this.m_keyboard = null;
    this.m_page = null;
    if !IsDefined(this.m_moved) {
      this.m_moved = new SamuraiOSMovedWidget();
      this.m_moved.label = "browser";
      this.m_moved.topic = "net";
    }
    // A rebuild (text size) left the browser in the old screen: back first, then here again.
    this.GiveBack("NET rebuilt");
    let m = shell.Metrics();
    let px = SamuraiOSStyle.Pixel();
    let area = shell.AppArea();
    let pad = 4.0 * px;

    let font = m.Font(90.0);
    let rowH = SamuraiOSStyle.Snap(MaxF(m.U(150.0), SamuraiOSMetrics.LineH(font) + m.U(30.0)));
    let top = SamuraiOSStyle.Snap(pad + rowH + pad);

    // The browser's frame, below the top row: a scroll area used only for its mask, so a
    // page moved up (Scroll) is clipped at the frame's top instead of covering the buttons.
    // (Its own scrolling is not used: its content, the canvas, is exactly its size.)
    let boxW = area.X;
    let boxH = area.Y - top;
    this.m_boxW = boxW;
    this.m_boxH = boxH;
    this.m_offset = 0.0;
    let frame = new inkScrollArea();
    let box = new inkCanvas();
    box.SetName(n"net_browser");
    box.SetSize(boxW, boxH);
    if IsDefined(frame) {
      frame.SetName(n"net_frame");
      frame.SetSize(boxW, boxH);
      frame.SetUseInternalMask(true);
      frame.Reparent(screen);
      SamuraiOSUi.Place(frame, 0.0, top);
      box.Reparent(frame);
      SamuraiOSUi.Place(box, 0.0, 0.0);
    } else {
      SamuraiOSLog.Warn("net: could not make the clipping frame; the page is not clipped");
      box.Reparent(screen);
      SamuraiOSUi.Place(box, 0.0, top);
    }

    // The top row, drawn after the frame so it is always on top: BACK, HOME, the address;
    // ▲ ▼ (scroll) at the right end.
    let bw = SamuraiOSStyle.Snap(m.T(380.0));
    let back = this.TextButton(screen, shell, "samuraios/net/back", "< BACK", font, pad, pad, bw, rowH);
    this.m_back = back;
    this.TextButton(screen, shell, "samuraios/net/home", "HOME", font, pad + bw + pad, pad, bw, rowH);
    let addressX = pad + 2.0 * (bw + pad) + 2.0 * px;
    if tabs {
      let tw = SamuraiOSStyle.Snap(m.T(260.0));
      let city = this.TextButton(screen, shell, "samuraios/net/tab_city", "CITY", font, addressX, pad, tw, rowH);
      let real = this.TextButton(screen, shell, "samuraios/net/tab_web", "WEB", font, addressX + tw + pad, pad, tw, rowH);
      SamuraiOSUi.RowSelected(this.m_web ? real : city, tw, rowH);
      addressX += 2.0 * (tw + pad) + 2.0 * px;
    }
    let sw = SamuraiOSStyle.Snap(rowH * 1.4);
    let downX = area.X - pad - sw;
    let upX = downX - pad - sw;
    this.m_up = this.ArrowButton(screen, shell, "samuraios/net/up", false, upX, pad, sw, rowH);
    this.m_down = this.ArrowButton(screen, shell, "samuraios/net/down", true, downX, pad, sw, rowH);
    if this.m_web {
      // The address is a bar to tap.
      let bar = SamuraiOSUi.Button(shell, screen, "samuraios/net/address", upX - pad - addressX, rowH);
      SamuraiOSUi.Place(bar, addressX, pad);
      addressX += 5.0 * px;
    }
    let address = SamuraiOSStyle.Text(screen, "", m.Font(75.0), SamuraiOSStyle.Dim());
    SamuraiOSUi.Place(address, addressX, pad + (rowH - SamuraiOSMetrics.LineH(m.Font(75.0))) / 2.0);
    this.m_addressText = address;
    this.m_addressFont = m.Font(75.0);
    this.m_addressW = MaxF(upX - addressX - 9.0 * px, 0.0);

    if this.m_web {
      this.BuildPage(box, shell);
      this.OnWebNews();
      return;
    }

    let widget = this.BrowserWidget();
    if !IsDefined(widget) {
      let none = SamuraiOSStyle.Text(box, "This tablet's computer has no browser", m.BodyText(), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.Centered);
      none.SetAnchorPoint(0.5, 0.5);
      SamuraiOSLog.Warn("net: the tablet's computer screen has no browser widget");
      this.Refresh();
      return;
    }
    let size = SamuraiOSMovedWidget.SizeOf(widget);
    let scale = MinF(boxW / size.X, boxH / size.Y);
    let x = (boxW - size.X * scale) / 2.0;
    this.m_holderX = x;
    if this.m_moved.MoveInto(widget, box, scale, x, 0.0) {
      // The browser lays itself out to fill its holder (as in the computer screen).
      widget.SetAnchor(inkEAnchor.Fill);
      // The game's own address bar (home button, KEYSTONE, address): our top row does its
      // job, and Samurai's fit lifts every page over it anyway. Shown again on the way back.
      this.m_moved.HidePart(n"browser_bar");
    }
    this.Refresh();
  }

  private final func ArrowButton(parent: ref<inkCompoundWidget>, shell: ref<SamuraiOSShell>, name: String, down: Bool,
    x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    return SamuraiOSUi.ArrowButton(shell, parent, name, down ? "down" : "up", x, y, w, h);
  }

  private final func TextButton(parent: ref<inkCompoundWidget>, shell: ref<SamuraiOSShell>, name: String, label: String,
    font: Int32, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    return SamuraiOSUi.LabelButton(shell, parent, name, label, font, x, y, w, h);
  }

  // ---- presses

  private final func PressWeb(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let web = SamuraiOSWeb.Get();
    if !IsDefined(web) { return; }
    let page: ref<inkWidget> = this.m_page;
    if Equals(action, "page") && IsDefined(page) && web.Ready() { web.TapAt(page, shell.TouchedAt()); return; }
    if StrBeginsWith(action, "key/") { this.PressKey(StrAfterFirst(action, "key/")); return; }
    if Equals(action, "address") { this.TypeInto(1); return; }
    if Equals(action, "home") { this.TypeInto(0); this.m_tries = 0; web.GoHome(); this.OnWebNews(); return; }
    if Equals(action, "back") { this.TypeInto(0); web.Send("back"); return; }
    if Equals(action, "up") { web.Send("top"); return; }
    if Equals(action, "down") { web.Send("bottom"); return; }
  }

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    if Equals(action, "tab_city") { this.SwitchTab(false); return; }
    if Equals(action, "tab_web") { this.SwitchTab(true); return; }
    if this.m_web { this.PressWeb(action, shell); return; }
    if Equals(action, "down") { this.Scroll(true); return; }
    if Equals(action, "up") { this.Scroll(false); return; }
    if Equals(action, "home") {
      this.Load(SamuraiOSNetApp.Home());
      return;
    }
    if Equals(action, "back") {
      let n = ArraySize(this.m_history);
      if n == 0 { return; }
      let address = this.m_history[n - 1];
      ArrayErase(this.m_history, n - 1);
      this.m_goingBack = true;
      this.Load(address);
      this.Refresh();
      return;
    }
  }
}
