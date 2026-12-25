// SamuraiOS call view: a phone call, full screen on the tablet.
//
// It has no home tile. Its Watch (twice a second, from the shell) follows the
// game's call state - the UI_ComDevice blackboard's PhoneCallInformation, what
// the HUD's phone reads - and takes over the screen when a call starts, from
// whatever app or screen is open. When the call is over it shows how it ended for
// a moment, then returns to where you were.
//
//   CALLING...      you called, it rings (phase "incoming", player calling)
//   INCOMING CALL   someone calls you: green ANSWER, red REJECT (grey and not pressable
//                   when the game says the call cannot be rejected); both send the game's
//                   own PickupPhoneRequest. The game's phone buttons work as always.
//                   Taking the tablet out answers too (a Mod Settings switch, 2026-12-23).
//   CONNECTED       the call runs: the live holocall video (the game's 256 x 256
//                   holocall camera, the same image the HUD shows) on video calls,
//                   the contact's portrait on audio calls
//   NO ANSWER / CALL ENDED   a moment, then back
//
// The bar's top-left button reads "< CONTACTS" (to the Phone app). Not shown while
// a call is ringing for you. Away from this view during a call, every screen shows
// the shell's status strip "RETURN TO CALL" (StatusText below), which leads back.
// The game runs the call: this view shows it, and passes on ANSWER and REJECT.
//
// LAYOUT. Split: the picture on the left (as big as fits), the call's details and
// the subtitles on the right.
//
// SUBTITLES. Under the status, the last spoken lines with the speaker's name.
// Listening to the UIGameData blackboard (ShowDialogLine) received nothing in game:
// the game hands lines to its subtitle HUD through the native SubtitleHandlerSystem.
// So the HUD's own methods are wrapped (pass-through: the HUD works exactly as
// before) and a copy of each line goes to the call view while it is open. Same
// rules as the game's subtitles: the same main-dialogue filter (no radio, overhead
// or TV lines), translated text for foreign lines, and nothing at all if subtitles
// are off in the game's settings (Accessibility > Subtitles).

module SamuraiOS.Call
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.Phone.*
import SamuraiOS.TextWidth.*   // the font's real letter widths (2026-12-16)

// MISSED CALLS for the notification shade (2026-12-18; Notices.reds). A call leaves no record in
// the game, so this watches the call state (the UI_ComDevice blackboard, as the call view does) a
// few times a second whether the tablet is out or not: the CET side ticks it
// (modules\os\companion.lua). A call that rang for V (IncomingCall, not V calling) and ended
// without ever connecting (StartCall) is a missed call, unless it was rejected on the tablet
// (RejectedHere). (Rejected with the game's own phone button it looks the same as missed: it is
// posted as missed.)
public class SamuraiOSCallWatch extends ScriptableSystem {
  private let m_ringing: Bool;
  private let m_connected: Bool;
  private let m_rejected: Bool;
  private let m_caller: String;
  private let m_callerId: String;   // the contact's id, for the Phone app to open on
  private let m_count: Int32;

  public static func Get() -> ref<SamuraiOSCallWatch> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Call.SamuraiOSCallWatch") as SamuraiOSCallWatch;
  }

  // The call ringing now was rejected on the tablet (SamuraiOSCallApp's REJECT).
  public final func RejectedHere() -> Void { if this.m_ringing { this.m_rejected = true; } }

  // The player took the tablet out: a call ringing for V is answered (Mod Settings, "Taking it out
  // answers a call"; tablet.lua takeOutByHand). At once: a quest may end a call after 6 s (2026-12-23).
  public final func AnswerRinging() -> Bool { return SamuraiOSCallApp.PickUp(false, "by taking the tablet out"); }

  public final func Tick() -> Void {
    let info: PhoneCallInformation;
    let known = SamuraiOSPhone.CallInfo(info);
    let incoming = known && Equals(info.callPhase, questPhoneCallPhase.IncomingCall) && !info.isPlayerCalling;
    if incoming && !this.m_ringing {
      this.m_ringing = true;
      this.m_connected = false;
      this.m_rejected = false;
      this.m_caller = SamuraiOSCallWatch.NameOf(info.contactName);
      this.m_callerId = NameToString(info.contactName);
    }
    if !this.m_ringing { return; }
    if known && Equals(info.callPhase, questPhoneCallPhase.StartCall) { this.m_connected = true; return; }
    if incoming { return; }
    // Over (ended, or no call at all now).
    this.m_ringing = false;
    if this.m_connected { return; }
    if this.m_rejected { SamuraiOSLog.Info("call: '" + this.m_caller + "' rejected on the tablet: not a missed call"); return; }
    this.m_count += 1;
    SamuraiOSLog.Info("call: missed from '" + this.m_caller + "'");
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) { return; }
    let now = SamuraiOSNotice.Now();
    notices.Post(SamuraiOSNotice.Make("call:" + ToString(this.m_count) + ":" + ToString(GameTime.GetSeconds(now)), "call",
      this.m_caller, "", now, "phone", this.m_callerId));
  }

  // The caller as the Phone app names them (its contact), else the game's id for them.
  private static func NameOf(id: CName) -> String {
    let wanted = NameToString(id);
    for c in SamuraiOSPhone.Contacts() {
      if Equals(c.id, wanted) { return c.name; }
    }
    return wanted;
  }
}

// Passes the game's subtitle lines to the call view while it is open.
//
// LINES ALREADY ON SCREEN (2026-12-17). It also remembers the lines the game's subtitles show
// right now, whether or not a call view listens, and hands them over when one starts
// listening (SetReceiver). Before, a line spoken when the tablet came out (or when the call
// screen was opened from another app) never reached the call view: only the next one did
// (the user's test). A remembered line is dropped when the game hides it, or once it has run
// a second past its own duration, in case a hide never came: an old line must not appear at
// the start of a later call. Time is the game's (sim time): it stops while the game is paused,
// as the spoken line does.
public class SamuraiOSSubtitleBus extends ScriptableSystem {
  private let m_receiver: wref<SamuraiOSCallApp>;
  private let m_onScreen: array<scnDialogLineData>;   // oldest first
  private let m_shownAt: array<Float>;                 // when each was shown (sim time, seconds)

  public static func Get() -> ref<SamuraiOSSubtitleBus> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Call.SamuraiOSSubtitleBus") as SamuraiOSSubtitleBus;
  }

  // Starts passing lines to `app`, beginning with those on screen now.
  public final func SetReceiver(app: wref<SamuraiOSCallApp>) -> Void {
    this.m_receiver = app;
    this.DropExpired();
    if ArraySize(this.m_onScreen) > 0 && IsDefined(app) {
      SamuraiOSLog.Info("call: " + ToString(ArraySize(this.m_onScreen)) + " line(s) already on screen, handed over");
      app.AddLines(this.m_onScreen);
    }
  }

  private final func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetSimTime(this.GetGameInstance()));
  }

  // Lines past their duration (plus a second); persistent lines and lines without a duration
  // stay until the game hides them.
  private final func DropExpired() -> Void {
    let now = this.Now();
    let i = ArraySize(this.m_onScreen) - 1;
    while i >= 0 {
      let line = this.m_onScreen[i];
      if !line.isPersistent && line.duration > 0.0 && now - this.m_shownAt[i] > line.duration + 1.0 {
        ArrayErase(this.m_onScreen, i);
        ArrayErase(this.m_shownAt, i);
      }
      i -= 1;
    }
  }

  private final func Remember(lines: array<scnDialogLineData>) -> Void {
    let now = this.Now();
    for line in lines {
      this.Forget(line.id);   // shown again (the game updates a line in place): keep one
      ArrayPush(this.m_onScreen, line);
      ArrayPush(this.m_shownAt, now);
    }
    // A handful at most: the game shows two or three lines at a time.
    while ArraySize(this.m_onScreen) > 8 {
      ArrayErase(this.m_onScreen, 0);
      ArrayErase(this.m_shownAt, 0);
    }
  }

  private final func Forget(id: CRUID) -> Void {
    let i = ArraySize(this.m_onScreen) - 1;
    while i >= 0 {
      if Equals(this.m_onScreen[i].id, id) {
        ArrayErase(this.m_onScreen, i);
        ArrayErase(this.m_shownAt, i);
      }
      i -= 1;
    }
  }

  // For the Lua companion's ring vibration (modules/ring.lua): a call ringing for you.
  public final func IsRinging() -> Bool { return SamuraiOSCallApp.Ringing(); }

  // Only the current receiver can stop receiving (an older, retiring call view
  // must not unhook the current one).
  public final func ClearReceiver(app: wref<SamuraiOSCallApp>) -> Void {
    if this.m_receiver == app { this.m_receiver = null; }
  }

  public final func Show(lines: array<scnDialogLineData>) -> Void {
    this.Remember(lines);
    let app = this.m_receiver;
    if IsDefined(app) { app.AddLines(lines); }
  }

  public final func Hide(ids: array<CRUID>) -> Void {
    for id in ids { this.Forget(id); }
    let app = this.m_receiver;
    if IsDefined(app) { app.RemoveLines(ids); }
  }
}

// The main subtitle HUD only (not the chatter one): pass through, then a copy.
@wrapMethod(BaseSubtitlesGameController)
public final func ShowDialogLines(const linesToShow: script_ref<array<scnDialogLineData>>) -> Void {
  wrappedMethod(linesToShow);
  if IsDefined(this as SubtitlesGameController) {
    let bus = SamuraiOSSubtitleBus.Get();
    if IsDefined(bus) { bus.Show(Deref(linesToShow)); }
  }
}

@wrapMethod(BaseSubtitlesGameController)
public final func HideDialogLine(const linesToHide: script_ref<array<CRUID>>) -> Void {
  wrappedMethod(linesToHide);
  if IsDefined(this as SubtitlesGameController) {
    let bus = SamuraiOSSubtitleBus.Get();
    if IsDefined(bus) { bus.Hide(Deref(linesToHide)); }
  }
}

@wrapMethod(BaseSubtitlesGameController)
public final func HideDialogLinesByData(const linesToHide: script_ref<array<scnDialogLineData>>) -> Void {
  wrappedMethod(linesToHide);
  if IsDefined(this as SubtitlesGameController) {
    let bus = SamuraiOSSubtitleBus.Get();
    if IsDefined(bus) {
      let ids: array<CRUID>;
      for line in Deref(linesToHide) { ArrayPush(ids, line.id); }
      bus.Hide(ids);
    }
  }
}

public class SamuraiOSCallApp extends SamuraiOSApp {
  // The call, as last seen by Watch.
  private let m_info: PhoneCallInformation;
  private let m_active: Bool;          // ringing or running
  private let m_connected: Bool;       // reached "in call" at some point
  private let m_ended: Bool;           // over: showing how it ended
  private let m_endTicks: Int32;       // watch ticks left before returning
  private let m_contact: ref<SamuraiOSContact>;
  private let m_returnTo: String;      // the screen before the call ("" = home)

  // The view (built by Build, filled by Show).
  private let m_header: ref<inkText>;
  private let m_box: ref<inkCanvas>;
  private let m_picture: ref<inkImage>;
  private let m_initials: ref<inkText>;
  private let m_name: ref<inkText>;
  private let m_nameLines: Int32;   // 1 or 2: the lines the screen was last built for
  private let m_nameSize: Int32;    // the name's font size and line width, for NameLines
  private let m_nameW: Float;


  // The lines a name takes at font size `size` in a line `w` wide, at most 2: measured with the
  // font's real letter widths (2026-12-16; it was a count of characters at 0.45 x the size, which
  // could reserve a second line the game's wrapping didn't need).
  public static func NameLines(name: String, size: Int32, w: Float) -> Int32 {
    let lines = SamuraiOSTextWidth.Lines(name, size, w);
    return Min(ArraySize(lines), 2);
  }
  private let m_status: ref<inkText>;
  private let m_size: Float;
  private let m_answer: ref<inkCanvas>;
  private let m_reject: ref<inkCanvas>;
  private let m_rejectOff: ref<inkCanvas>;   // reject, greyed (the call cannot be rejected)

  // Subtitles: the lines on screen (parallel arrays, oldest first) and their texts.
  private let m_lineIds: array<CRUID>;
  private let m_lineSpeakers: array<String>;
  private let m_lineTexts: array<String>;
  private let m_subSpeaker: array<ref<inkText>>;
  private let m_subText: array<ref<inkText>>;

  public func Id() -> String { return "call"; }
  public func KeptId() -> String { return Equals(this.m_returnTo, this.Id()) ? "" : this.m_returnTo; }
  public func Title() -> String { return "CALL"; }
  public func BackLabel() -> String { return "< CONTACTS"; }
  public func ShowBack() -> Bool { return !this.IsIncoming(); }

  public func OnBack(shell: ref<SamuraiOSShell>) -> Bool {
    shell.OpenApp("phone");
    return true;
  }

  // The status strip on other screens while a call rings or runs.
  public func StatusText() -> String {
    if this.m_active { return "RETURN TO CALL"; }
    return "";
  }
  public func StatusPriority() -> Int32 { return 100; }

  // ---- the call

  private final func IsIncoming() -> Bool {
    return this.m_active && Equals(this.m_info.callPhase, questPhoneCallPhase.IncomingCall) && !this.m_info.isPlayerCalling;
  }

  // The contact for the call's id (from the game phone's list), or null.
  private final func FindContact(id: CName) -> ref<SamuraiOSContact> {
    let wanted = NameToString(id);
    for c in SamuraiOSPhone.Contacts() {
      if Equals(c.id, wanted) { return c; }
    }
    return null;
  }

  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    let info: PhoneCallInformation;
    let known = SamuraiOSPhone.CallInfo(info);
    let active = known && (Equals(info.callPhase, questPhoneCallPhase.IncomingCall)
      || Equals(info.callPhase, questPhoneCallPhase.StartCall));
    let here = Equals(shell.CurrentId(), this.Id());

    if active && !this.m_active {
      // A call starts: take over the screen.
      this.m_connected = false;
      this.m_ended = false;
      this.m_contact = this.FindContact(info.contactName);
      this.m_info = info;
      this.m_active = true;
      if !here {
        this.m_returnTo = shell.CurrentId();
        SamuraiOSLog.Info("call: '" + NameToString(info.contactName) + "' - call screen opened (from '" + this.m_returnTo + "')");
        shell.OpenApp(this.Id());
        return;
      }
    }
    if !active && this.m_active {
      // The call is over: show how it ended for a moment (if we are on screen).
      this.m_active = false;
      this.m_ended = true;
      this.m_endTicks = 4;   // 2 seconds
      SamuraiOSLog.Info("call: over (" + this.EndText() + ")");
    }
    if active { this.m_info = info; }
    if Equals(info.callPhase, questPhoneCallPhase.StartCall) && active { this.m_connected = true; }

    if !here { return; }
    if this.m_ended {
      this.m_endTicks -= 1;
      if this.m_endTicks <= 0 {
        this.m_ended = false;
        let back = this.m_returnTo;
        if StrLen(back) == 0 || Equals(back, this.Id()) { shell.ShowHome(); } else { shell.OpenApp(back); }
        return;
      }
    }
    this.Show(shell);
  }

  private final func EndText() -> String {
    if this.m_connected { return "CALL ENDED"; }
    if this.m_info.isPlayerCalling { return "NO ANSWER"; }
    return "CALL ENDED";
  }

  // ---- the view

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    let m = shell.Metrics();
    let area = shell.AppArea();

    // Split: the picture box on the left, as tall as the screen allows; on the
    // right the header, name, status, a divider and two subtitle rows (speaker over
    // text, the older row dimmed).
    let pad = area.X * 0.04;
    this.m_size = MinF(area.Y * 0.80, area.X * 0.45);
    let top = (area.Y - this.m_size) / 2.0;
    let x = pad + this.m_size + pad;           // the right column's left edge
    let w = area.X - x - pad;                  // and its width

    // The portrait: the design system's panel, yellow (live).
    this.m_box = SamuraiOSUi.Panel(screen, this.m_size, this.m_size, SamuraiOSStyle.Highlight());
    SamuraiOSUi.Place(this.m_box, pad, top);
    this.m_box.SetInteractive(false);
    this.m_picture = new inkImage();
    this.m_picture.SetAnchor(inkEAnchor.Centered);
    this.m_picture.SetAnchorPoint(0.5, 0.5);
    this.m_picture.SetFitToContent(false);
    this.m_picture.SetInteractive(false);
    this.m_picture.Reparent(this.m_box);
    this.m_initials = SamuraiOSStyle.Text(this.m_box, "", Max(RoundF(this.m_size * 0.30), 8), SamuraiOSStyle.Accent());
    SamuraiOSStyle.Centre(this.m_initials);
    // The panel's yellow outline over the picture (the video fills the box).
    let outline = this.m_box.GetWidget(n"frame");
    if IsDefined(outline) { this.m_box.ReorderChild(outline, this.m_box.GetNumChildren() - 1); }

    this.m_header = SamuraiOSStyle.Text(screen, "", m.Font(90.0), SamuraiOSStyle.Label());
    this.m_header.SetAnchor(inkEAnchor.TopLeft);
    this.m_header.SetMargin(inkMargin(x, top, 0.0, 0.0));

    // The name: one line, or two for a long name (Show counts its lines and rebuilds when
    // that changes); everything under it moves down by the second line.
    let nameSize = m.Font(170.0);
    this.m_nameSize = nameSize;
    this.m_nameW = w;
    this.m_nameLines = SamuraiOSCallApp.NameLines(this.CurrentName(), nameSize, w);
    // Each step down is the height of the text above it, so nothing overlaps at any text
    // size (at the normal size these are the old 120 / 350 / 530 / 590).
    let nameLines = this.m_nameLines;
    let nameTop = top + SamuraiOSMetrics.LineH(m.Font(90.0)) + m.U(5.0);
    this.m_name = SamuraiOSStyle.WrappedText(screen, "", nameSize, SamuraiOSStyle.Accent(), w, nameLines);
    this.m_name.SetAnchor(inkEAnchor.TopLeft);
    this.m_name.SetHorizontalAlignment(textHorizontalAlignment.Left);
    this.m_name.SetJustificationType(textJustificationType.Left);
    this.m_name.SetMargin(inkMargin(x, nameTop, 0.0, 0.0));

    let statusFont = m.Font(110.0);
    let statusTop = nameTop + Cast<Float>(nameLines) * SamuraiOSMetrics.LineH(nameSize) + m.U(5.0);
    this.m_status = SamuraiOSStyle.Text(screen, "", statusFont, SamuraiOSStyle.Highlight());
    this.m_status.SetAnchor(inkEAnchor.TopLeft);
    this.m_status.SetMargin(inkMargin(x, statusTop, 0.0, 0.0));

    let dividerTop = statusTop + SamuraiOSMetrics.LineH(statusFont) + m.U(35.0);
    let divider = new inkRectangle();
    divider.SetAnchor(inkEAnchor.TopLeft);
    divider.SetMargin(inkMargin(x, dividerTop, 0.0, 0.0));
    divider.SetSize(w, MaxF(m.BorderThickness(), 1.0));
    divider.SetTintColor(SamuraiOSStyle.Dim());
    divider.SetInteractive(false);
    divider.Reparent(screen);

    // Subtitles: two rows in the space left under the divider, each the speaker
    // (red, in capitals) over the line (white, as many lines as fit, up to 3).
    ArrayClear(this.m_subSpeaker);
    ArrayClear(this.m_subText);
    let subTop = dividerTop + m.U(60.0);
    let rowH = (top + this.m_size - subTop) / 2.0;
    let speakerH = m.T(95.0);
    let textSize = m.Font(90.0);
    let lines = Clamp(FloorF((rowH - speakerH) / SamuraiOSMetrics.LineH(textSize)), 1, 3);
    let y = subTop;
    let row = 0;
    while row < 2 {
      let speaker = SamuraiOSStyle.Text(screen, "", m.Font(70.0), SamuraiOSStyle.Label());
      speaker.SetAnchor(inkEAnchor.TopLeft);
      speaker.SetMargin(inkMargin(x, y, 0.0, 0.0));
      speaker.SetLetterCase(textLetterCase.UpperCase);   // the engine's capitals handle accents
      let text = SamuraiOSStyle.WrappedText(screen, "", textSize, SamuraiOSCallApp.LineColor(), w, lines);
      text.SetAnchor(inkEAnchor.TopLeft);
      text.SetHorizontalAlignment(textHorizontalAlignment.Left);
      text.SetJustificationType(textJustificationType.Left);
      text.SetMargin(inkMargin(x, y + speakerH, 0.0, 0.0));
      ArrayPush(this.m_subSpeaker, speaker);
      ArrayPush(this.m_subText, text);
      y += rowH;
      row += 1;
    }

    // Answer / reject, while a call rings for you (in the subtitles' space: nobody has
    // spoken yet). Reject is grey and not pressable when the game says the call cannot
    // be rejected (its HUD shows no reject hint then).
    let btnH = MinF(m.T(260.0), (top + this.m_size - subTop - m.U(60.0)) / 2.0);   // holds its label
    let btnGap = m.U(60.0);
    this.m_answer = this.CallButton(screen, shell, "samuraios/call/answer", "ANSWER", SamuraiOSCallApp.Green(), x, subTop, w, btnH, true);
    this.m_reject = this.CallButton(screen, shell, "samuraios/call/reject", "REJECT", SamuraiOSStyle.Label(), x, subTop + btnH + btnGap, w, btnH, true);
    this.m_rejectOff = this.CallButton(screen, shell, "", "REJECT", SamuraiOSStyle.Label(), x, subTop + btnH + btnGap, w, btnH, false);

    this.Show(shell);
    this.ShowSubtitles();
  }

  // ANSWER's green: the design system's one green.
  public static func Green() -> HDRColor { return SamuraiOSStyle.Green(); }

  // The design system's primary button with a centred label, in `colour`; not pressable =
  // the same button disabled (35%, not pressable).
  private final func CallButton(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, label: String,
    colour: HDRColor, x: Float, y: Float, w: Float, h: Float, pressable: Bool) -> ref<inkCanvas> {
    let m = shell.Metrics();
    let button = SamuraiOSUi.Primary(shell, screen, name, w, h, colour);
    SamuraiOSUi.Place(button, x, y);
    if !pressable { SamuraiOSUi.SetEnabled(button, false); }
    let text = SamuraiOSStyle.Text(button, label, m.Font(110.0), colour);
    SamuraiOSStyle.Centre(text);
    button.SetVisible(false);
    return button;
  }

  // The game's own answer / reject: exactly what its HUD sends on the phone buttons
  // (NewHudPhoneGameController: PhoneInteract released / PhoneReject held during an
  // incoming call) - a PickupPhoneRequest with the call's information.
  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let reject = Equals(action, "reject");
    if reject || Equals(action, "answer") { SamuraiOSCallApp.PickUp(reject, "on the tablet"); }
  }

  // Answers or rejects the call ringing for you; false (and nothing done) if none is. `how` is for the log.
  public static func PickUp(reject: Bool, how: String) -> Bool {
    let info: PhoneCallInformation;
    if !SamuraiOSPhone.CallInfo(info) || !Equals(info.callPhase, questPhoneCallPhase.IncomingCall) || info.isPlayerCalling {
      return false;
    }
    if reject && !info.isRejectable { return false; }
    let system = SamuraiOSPhone.System();
    if !IsDefined(system) { return false; }
    let request = new PickupPhoneRequest();
    request.CallInformation = info;
    request.shouldBeRejected = reject;
    system.QueueRequest(request);
    SamuraiOSLog.Info("call: " + (reject ? "rejected " : "answered ") + how + " ('" + NameToString(info.contactName) + "')");
    // Rejected on the tablet: not a missed call (SamuraiOSCallWatch).
    let watch = SamuraiOSCallWatch.Get();
    if reject && IsDefined(watch) { watch.RejectedHere(); }
    return true;
  }

  // ---- subtitles

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    let bus = SamuraiOSSubtitleBus.Get();
    if IsDefined(bus) {
      bus.SetReceiver(this);
      SamuraiOSLog.Info("call: listening for dialogue lines");
    }
  }

  public func OnClose() -> Void {
    let bus = SamuraiOSSubtitleBus.Get();
    if IsDefined(bus) { bus.ClearReceiver(this); }
    ArrayClear(this.m_lineIds);
    ArrayClear(this.m_lineSpeakers);
    ArrayClear(this.m_lineTexts);
  }

  // The game's subtitles switch (Settings > Accessibility > Subtitles).
  private final func SubtitlesOn() -> Bool {
    let v = GameInstance.GetSettingsSystem(GetGameInstance()).GetVar(n"/accessibility/subtitles", n"Cinematic") as ConfigVarBool;
    return !IsDefined(v) || v.GetValue();
  }

  // "Force Kiroshi translations": with subtitles off, the game still shows
  // translated foreign lines when this is on (BaseSubtitlesGameController.ShowDialogLines).
  private final func ForceKiroshiOn() -> Bool {
    let v = GameInstance.GetSettingsSystem(GetGameInstance()).GetVar(n"/accessibility/subtitles", n"CinematicForceKiroshiTexts") as ConfigVarBool;
    return IsDefined(v) && v.GetValue();
  }

  // The game's Kiroshi rule (BaseSubtitlesGameController.IsKiroshiEnabled): Creole
  // is translated only once the quest fact creole_translator_unlocked is set.
  private final func KiroshiTranslates(line: scnDialogLineData) -> Bool {
    let shown = scnDialogLineData.GetDisplayText(line);
    if NotEquals(shown.language, scnDialogLineLanguage.Creole) { return true; }
    return GameInstance.GetQuestsSystem(GetGameInstance()).GetFact(n"creole_translator_unlocked") > 0;
  }

  // The game's own rule for main dialogue (SubtitlesGameController.ShouldDisplayLine
  // with BaseSubtitlesGameController.IsMainDialogLine): no radio, overhead or TV.
  private final func IsMainLine(line: scnDialogLineData) -> Bool {
    if Equals(line.type, scnDialogLineType.AlwaysCinematicNoSpeaker)
      || Equals(line.type, scnDialogLineType.GlobalTVAlwaysVisible) { return true; }
    if Equals(line.type, scnDialogLineType.OwnerlessRegular) { return true; }
    return IsDefined(line.speaker)
      && NotEquals(line.type, scnDialogLineType.Radio)
      && NotEquals(line.type, scnDialogLineType.OverHead)
      && NotEquals(line.type, scnDialogLineType.OverHeadAlwaysVisible)
      && NotEquals(line.type, scnDialogLineType.GlobalTV)
      && NotEquals(line.type, scnDialogLineType.Invisible);
  }

  public final func AddLines(lines: array<scnDialogLineData>) -> Void {
    let subtitlesOn = this.SubtitlesOn();
    let forceKiroshi = this.ForceKiroshiOn();
    for line in lines {
      // Subtitles off: only translated foreign lines, and only with "force Kiroshi
      // translations" on (radio lines have their own switch and never reach here).
      let allowed = subtitlesOn || (forceKiroshi && scnDialogLineData.HasKiroshiTag(line));
      // The same line can arrive twice (more than one subtitle HUD): keep one.
      if allowed && this.IsMainLine(line) && !ArrayContains(this.m_lineIds, line.id) {
        let speaker = line.speakerName;
        if StrLen(speaker) == 0 && IsDefined(line.speaker) { speaker = line.speaker.GetDisplayName(); }
        let text = line.text;
        if scnDialogLineData.HasKiroshiTag(line) {
          // Kiroshi lines: the translation, or the untranslated original for Creole
          // before the translator is unlocked (as the game's subtitles show it).
          let shown = scnDialogLineData.GetDisplayText(line);
          if this.KiroshiTranslates(line) {
            if StrLen(shown.translation) > 0 { text = shown.preTranslatedText + shown.translation + shown.postTranslatedText; }
          } else {
            text = shown.text;
          }
        } else if scnDialogLineData.HasMothertongueTag(line) {
          // Mother-tongue lines: the translation.
          let shown = scnDialogLineData.GetDisplayText(line);
          if StrLen(shown.translation) > 0 { text = shown.preTranslatedText + shown.translation + shown.postTranslatedText; }
        }
        ArrayPush(this.m_lineIds, line.id);
        ArrayPush(this.m_lineSpeakers, speaker);   // capitals: the speaker widget's letter case
        ArrayPush(this.m_lineTexts, text);
        while ArraySize(this.m_lineIds) > 4 {
          ArrayErase(this.m_lineIds, 0);
          ArrayErase(this.m_lineSpeakers, 0);
          ArrayErase(this.m_lineTexts, 0);
        }
        SamuraiOSLog.Info("call: subtitle from '" + speaker + "' (" + ToString(StrLen(text)) + " chars)");
      }
    }
    this.ShowSubtitles();
  }

  public final func RemoveLines(ids: array<CRUID>) -> Void {
    for id in ids {
      let i = ArraySize(this.m_lineIds) - 1;
      while i >= 0 {
        if Equals(this.m_lineIds[i], id) {
          ArrayErase(this.m_lineIds, i);
          ArrayErase(this.m_lineSpeakers, i);
          ArrayErase(this.m_lineTexts, i);
        }
        i -= 1;
      }
    }
    this.ShowSubtitles();
  }

  public static func LineColor() -> HDRColor { return new HDRColor(0.92, 0.95, 0.96, 1.0); }

  // The newest two lines, older on top and dimmed.
  private final func ShowSubtitles() -> Void {
    let count = ArraySize(this.m_lineIds);
    let first = Max(count - 2, 0);
    let row = 0;
    while row < ArraySize(this.m_subText) {
      let i = first + row;
      if i < count {
        let older = i < count - 1;
        this.m_subSpeaker[row].SetText(this.m_lineSpeakers[i]);
        this.m_subSpeaker[row].SetOpacity(older ? 0.5 : 1.0);
        this.m_subText[row].SetText(this.m_lineTexts[i]);
        this.m_subText[row].SetTintColor(older ? SamuraiOSStyle.Dim() : SamuraiOSCallApp.LineColor());
      } else {
        this.m_subSpeaker[row].SetText("");
        this.m_subText[row].SetText("");
      }
      row += 1;
    }
  }

  private final func CurrentName() -> String {
    if IsDefined(this.m_contact) { return this.m_contact.name; }
    return NameToString(this.m_info.contactName);
  }

  private final func Show(shell: ref<SamuraiOSShell>) -> Void {
    if !IsDefined(this.m_status) { return; }
    shell.RefreshBack();   // hidden while a call rings for you, "< CONTACTS" otherwise
    let c = this.m_contact;
    let name = this.CurrentName();
    // The name changed to one needing another line count than the screen was built for:
    // rebuild (Build lays out for it, then shows again).
    if SamuraiOSCallApp.NameLines(name, this.m_nameSize, this.m_nameW) != this.m_nameLines && Equals(shell.CurrentId(), this.Id()) {
      shell.RebuildCurrent();
      return;
    }
    this.m_name.SetText(name);

    let video = this.m_active && Equals(this.m_info.callPhase, questPhoneCallPhase.StartCall)
      && Equals(this.m_info.callMode, questPhoneCallMode.Video);
    if video {
      this.m_picture.SetAtlasResource(r"base\\gameplay\\gui\\widgets\\phone\\holocall_camera_texture_atlas.inkatlas");
      this.m_picture.SetTexturePart(n"whole");
      this.m_picture.SetSize(this.m_size, this.m_size);
      this.m_picture.SetVisible(true);
      this.m_initials.SetVisible(false);
    } else {
      let pictured = SamuraiOSPhone.ShowAvatar(this.m_picture, c, this.m_size);
      this.m_initials.SetText(SamuraiOSPhone.Initials(name));
      this.m_initials.SetVisible(!pictured);
    }

    if this.m_ended {
      this.m_header.SetText("CALL");
      this.m_status.SetText(this.EndText());
      this.m_status.SetTintColor(SamuraiOSStyle.Label());
    } else if this.IsIncoming() {
      this.m_header.SetText("INCOMING CALL");
      this.m_status.SetText("RINGING...");
      this.m_status.SetTintColor(SamuraiOSStyle.Highlight());
    } else if this.m_active && Equals(this.m_info.callPhase, questPhoneCallPhase.IncomingCall) {
      this.m_header.SetText("CALL");
      this.m_status.SetText("CALLING...");
      this.m_status.SetTintColor(SamuraiOSStyle.Highlight());
    } else if this.m_active {
      if video { this.m_header.SetText("HOLOCALL"); } else { this.m_header.SetText("CALL"); }
      this.m_status.SetText("CONNECTED");
      this.m_status.SetTintColor(SamuraiOSStyle.Highlight());
    } else {
      this.m_header.SetText("CALL");
      this.m_status.SetText("NO CALL");
      this.m_status.SetTintColor(SamuraiOSStyle.Dim());
    }

    // The answer / reject buttons only while a call rings for you.
    let ringing = !this.m_ended && this.IsIncoming();
    if IsDefined(this.m_answer) {
      this.m_answer.SetVisible(ringing);
      this.m_reject.SetVisible(ringing && this.m_info.isRejectable);
      this.m_rejectOff.SetVisible(ringing && !this.m_info.isRejectable);
    }
  }

  // ---- ringing (read by the Lua companion's ring vibration, modules/ring.lua)

  // A call is ringing for you (not one you are making).
  public static func Ringing() -> Bool {
    let info: PhoneCallInformation;
    return SamuraiOSPhone.CallInfo(info) && Equals(info.callPhase, questPhoneCallPhase.IncomingCall) && !info.isPlayerCalling;
  }
}
