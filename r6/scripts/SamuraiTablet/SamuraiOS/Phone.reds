// SamuraiOS Phone app: V's contacts, and calling them.
//

// GAME FUNCTIONS (all from the game's own scripts; the VR port's menu, MIT
// licensed, CyberpunkVRPort_Menu\modules\data.lua, uses the same ones):
//   contacts   MessengerUtils.GetCallableAndNonEmptyContacts - the list the game's
//              new phone shows: known contacts that can be called or have texts
//   quest      ContactData.questRelated (tied to the tracked quest) or
//              ContactData.hasQuestImportantReply
//   unread     MessengerUtils.GetUnreadMessagesCount on the contact's journal entry
//   avatar     ContactData.avatarID -> TweakDBInterface.GetUIIconRecord
//   calling    PhoneSystem.IsCallingEnabled (phone on, no call running, not blocked)
//   call state the UI_ComDevice blackboard's PhoneCallInformation, as the HUD reads it
//
// No new mechanics: everything shown is what the game itself tracks. One game rule
// is adjusted, see THE TABLET IS NOT A TERMINAL below.

module SamuraiOS.Phone
import SamuraiOS.Core.*
import SamuraiOS.Log.*


public class SamuraiOSContact extends IScriptable {
  public let name: String;
  public let id: String;          // the contact's journal id (what a call is addressed to)
  public let hash: Int32;         // the contact's journal entry hash
  public let callable: Bool;
  public let quest: Bool;
  public let unread: Int32;
  public let atlas: ResRef;
  public let part: CName;
  public let hasAvatar: Bool;
}

public abstract class SamuraiOSPhone extends IScriptable {
  // The game phone's contact list, sorted A-Z (case-insensitive). quick: unsorted and without
  // pictures, for refreshing flags and badges every second (2026-12-04; it sorted every time).
  public static func Contacts(opt quick: Bool) -> array<ref<SamuraiOSContact>> {
    let out: array<ref<SamuraiOSContact>>;
    let journal = GameInstance.GetJournalManager(GetGameInstance());
    if !IsDefined(journal) { return out; }
    let list = MessengerUtils.GetCallableAndNonEmptyContacts(journal);
    for item in list {
      let d = item as ContactData;
      if IsDefined(d) {
        let c = new SamuraiOSContact();
        c.name = GetLocalizedText(d.localizedName);
        if StrLen(c.name) == 0 { c.name = d.localizedName; }
        c.id = d.contactId;
        c.hash = d.hash;
        c.callable = d.isCallable;
        c.quest = d.questRelated || d.hasQuestImportantReply;
        let entry = journal.GetEntry(Cast<Uint32>(d.hash)) as JournalContact;
        if IsDefined(entry) { c.unread = MessengerUtils.GetUnreadMessagesCount(journal, entry); }
        if !quick {
          let icon = TweakDBInterface.GetUIIconRecord(d.avatarID);
          if IsDefined(icon) {
            c.atlas = icon.AtlasResourcePath();
            c.part = icon.AtlasPartName();
            c.hasAvatar = true;
          }
        }
        if StrLen(c.name) > 0 {
          ArrayPush(out, c);
          // Each put in its place, A-Z (not when quick).
          let j = ArraySize(out) - 2;
          while !quick && j >= 0 && UnicodeStringLessThan(StrLower(c.name), StrLower(out[j].name)) { out[j + 1] = out[j]; j -= 1; }
          out[j + 1] = c;
        }
      }
    }
    return out;
  }

  public static func System() -> ref<PhoneSystem> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance()).Get(n"PhoneSystem") as PhoneSystem;
  }

  public static func CallingEnabled() -> Bool {
    let ps = SamuraiOSPhone.System();
    return IsDefined(ps) && ps.IsCallingEnabled();
  }

  // Call a contact exactly as the game's own phone does
  // (NewHudPhoneGameController.CallContact / CallSelectedContact): only a callable
  // contact, only while the game allows calls, then the same request to the
  // PhoneSystem. Quests react to that request, so nothing is added or skipped.
  // Returns false (and does nothing) when the game would not call either.
  public static func Call(c: ref<SamuraiOSContact>) -> Bool {
    if !IsDefined(c) || !c.callable { return false; }
    let ps = SamuraiOSPhone.System();
    if !IsDefined(ps) || !ps.IsCallingEnabled() { return false; }
    let request = new questTriggerCallRequest();
    request.addressee = StringToName(c.id);
    request.caller = n"Player";
    request.callPhase = questPhoneCallPhase.IncomingCall;
    request.callMode = questPhoneCallMode.Video;
    ps.QueueRequest(request);
    return true;
  }

  // Call, with a line in the log from `app`.
  public static func CallLogged(c: ref<SamuraiOSContact>, app: String) -> Void {
    if SamuraiOSPhone.Call(c) {
      SamuraiOSLog.Info(app + ": calling '" + c.name + "' (id " + c.id + ")");
    } else {
      SamuraiOSLog.Info(app + ": call to '" + c.name + "' refused (callable: " + ToString(c.callable)
        + ", calling allowed: " + ToString(SamuraiOSPhone.CallingEnabled()) + ")");
    }
  }

  // True when the contact has a message thread: it is in the game messenger's full
  // contact list (MessengerUtils.GetSimpleContactDataArray, read ones included), the same
  // list the Messages app shows.
  public static func HasMessages(hash: Int32) -> Bool {
    let journal = GameInstance.GetJournalManager(GetGameInstance());
    if !IsDefined(journal) { return false; }
    for item in MessengerUtils.GetSimpleContactDataArray(journal, true, true, true) {
      let d = item as ContactData;
      if IsDefined(d) && d.hash == hash { return true; }
    }
    return false;
  }

  // The current call, as the game's HUD reads it. False when nothing is known yet.
  public static func CallInfo(out info: PhoneCallInformation) -> Bool {
    let bb = GameInstance.GetBlackboardSystem(GetGameInstance()).Get(GetAllBlackboardDefs().UI_ComDevice);
    if !IsDefined(bb) { return false; }
    let v = bb.GetVariant(GetAllBlackboardDefs().UI_ComDevice.PhoneCallInformation);
    if !IsDefined(v) { return false; }
    info = FromVariant<PhoneCallInformation>(v);
    return true;
  }

  // True while a call rings or runs.
  public static func CallActive() -> Bool {
    let info: PhoneCallInformation;
    if !SamuraiOSPhone.CallInfo(info) { return false; }
    return Equals(info.callPhase, questPhoneCallPhase.IncomingCall) || Equals(info.callPhase, questPhoneCallPhase.StartCall);
  }

  public static func PhaseName(phase: questPhoneCallPhase) -> String {
    switch phase {
      case questPhoneCallPhase.IncomingCall: return "incoming";
      case questPhoneCallPhase.StartCall: return "in call";
      case questPhoneCallPhase.EndCall: return "ended";
      default: return "none";
    }
  }

  // A contact's initials (for tiles without a picture): first letters of the
  // first two words, e.g. "Judy Alvarez" -> "JA". Words with digits are skipped
  // ("Megabuilding H10 Administrator" -> "MA", not "MH" like Mr. Hands).
  public static func Initials(name: String) -> String {
    let out = "";
    let words = StrSplit(name, " ");
    for word in words {
      let w = StrReplaceAll(word, "\"", "");
      if StrLen(w) > 0 && StrLen(out) < 2 && !SamuraiOSPhone.HasDigit(w) { out += StrUpper(StrLeft(w, 1)); }
    }
    return out;
  }

  private static func HasDigit(text: String) -> Bool {
    let digits = "0123456789";
    let i = 0;
    while i < 10 {
      if StrFindFirst(text, StrMid(digits, i, 1)) >= 0 { return true; }
      i += 1;
    }
    return false;
  }

  // The contact's picture into image (as large as fits size x size), or false
  // when the game has none for it (no picture, or its "unknown" placeholder).
  public static func ShowAvatar(image: ref<inkImage>, c: ref<SamuraiOSContact>, size: Float) -> Bool {
    if !IsDefined(c) || !c.hasAvatar || Equals(c.part, n"unknown") || Equals(c.part, n"None") {
      image.SetVisible(false);
      return false;
    }
    image.SetAtlasResource(c.atlas);
    image.SetTexturePart(c.part);
    image.SetSize(size, size);
    image.SetVisible(true);
    return true;
  }
}

// ---------------------------------------------------------------- the app
// The contacts screen (build steps 2-3). CALL sends the game's own call request
// (SamuraiOSPhone.Call); the call itself then runs as in the game.
//
// LAYOUT (same shape as Vehicles and Radio): a grid of square contact tiles on the left
// two thirds, the "selected" panel on the right third. The grid scrolls (2026-12-16;
// Scroll.reds, SamuraiOSScrollGrid): every contact is drawn, a finger drags the list and
// slim up / down arrows beside it jump to its ends. Until then it was paged, and a
// page turn redrew the screen.
//   tile:  picture (or initials), name, a favourite's heart top-left, yellow quest "!" there
//          too (after the heart), unread count top-right, the selected tile look (yellow
//          outline, lit notch) when selected
//   panel: "Select a contact" until one is picked; then picture, the heart button beside it,
//          name, badges, status, CALL, and MESSAGES (opens the Messages app at the contact)
//
// FAVOURITES (2026-12-24) come first, then the rest, each A-Z. The order is settled when the
// app opens: a contact made a favourite moves up the next time, not under the finger.
//
// Panel status, checked every second, first match wins:
//   IN CALL / CALLING / INCOMING CALL   a call is running or ringing (any contact)
//   TEXT ONLY                           the contact can't be called
//   CAN'T CALL NOW                      the game allows no calls (combat, scene...)
//   READY                               CALL is live
// Otherwise CALL is disabled (SamuraiOSUi.SetEnabled: 35%, and not interactive, so
// neither touch nor the cursor can press it). MESSAGES likewise without a thread.
public class SamuraiOSPhoneApp extends SamuraiOSGridApp {
  private let m_contacts: array<ref<SamuraiOSContact>>;
  private let m_selected: Int32;       // index into m_contacts, -1 = none
  private let m_selectedHash: Int32;   // the selected contact, kept across rebuilds
  private let m_pendingId: String;     // the contact to open on (Target), until the next Build
  private let m_first: array<String>;  // the favourites this opening's list starts with ...
  private let m_firstSet: Bool;        // ... once it is open

  // Per tile, every contact (parallel arrays).
  private let m_tileIndex: array<Int32>;
  private let m_tileSelect: array<ref<inkCanvas>>;
  private let m_tileQuest: array<ref<inkText>>;
  private let m_tileHeart: array<ref<inkImage>>;
  private let m_questX: Float;         // where the "!" stands: alone, ...
  private let m_questHeartX: Float;    // ... and after a heart
  private let m_questY: Float;
  private let m_tileUnreadText: array<ref<inkText>>;

  // Panel
  private let m_empty: ref<inkText>;
  private let m_content: ref<inkCanvas>;
  private let m_avatar: ref<inkImage>;
  private let m_avatarSize: Float;
  private let m_heartButton: ref<inkCanvas>;       // null = no room for it
  private let m_initials: ref<inkText>;
  private let m_nameText: ref<inkText>;
  private let m_questChip: ref<inkCanvas>;
  private let m_unreadChip: ref<inkCanvas>;
  private let m_badgeGap: Float;
  private let m_statusText: ref<inkText>;
  private let m_callButton: ref<inkCanvas>;        // disabled (SamuraiOSUi.SetEnabled) unless READY
  private let m_callBang: ref<inkText>;
  private let m_msgButton: ref<inkCanvas>;         // disabled unless the contact has a thread
  private let m_msgFor: String;        // "hash:unread" the MESSAGES check was last made for
  private let m_msgLive: Bool;

  private let m_lastPhase: String;     // for the log: the call phase last seen

  public func Id() -> String { return "phone"; }
  public func Title() -> String { return "PHONE"; }
  public func Letter() -> String { return "P"; }   // shown only if the icon cannot be set
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The phone icon from the game's phone UI (the VR port's menu uses the same one).
    image.SetAtlasResource(r"base\\gameplay\\gui\\widgets\\phone\\new_phone_assets.inkatlas");
    image.SetTexturePart(n"phone_icon");
    return true;
  }
  // Measured off the texture (alpha > 40): cut tight.
  public func IconCell() -> Vector2 { return new Vector2(47.0, 44.0); }
  public func IconBox() -> Vector4 { return new Vector4(0.0, 0.0, 47.0, 44.0); }
  public func IconCentre() -> Vector2 { return new Vector2(21.2, 25.0); }   // its ink's centre (2026-12-16)

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    ArrayClear(this.m_tileIndex);
    ArrayClear(this.m_tileSelect);
    ArrayClear(this.m_tileQuest);
    ArrayClear(this.m_tileHeart);
    ArrayClear(this.m_tileUnreadText);

    if !this.m_firstSet { this.m_first = SamuraiOSPrefs.Favourites("phone"); this.m_firstSet = true; }
    this.m_contacts = this.FavouritesFirst(SamuraiOSPhone.Contacts());
    // Here, not in Target: a Phone app already open is closed in between, which clears the selection.
    if StrLen(this.m_pendingId) > 0 {
      this.m_selectedHash = 0;   // nobody, if the caller isn't among the contacts
      for c in this.m_contacts {
        if Equals(c.id, this.m_pendingId) { this.m_selectedHash = c.hash; }
      }
      SamuraiOSLog.Info("phone: open on '" + this.m_pendingId + "'" + (this.m_selectedHash == 0 ? ": not a contact" : ""));
      this.m_pendingId = "";
    }
    this.m_selected = this.FindContact(this.m_selectedHash);

    let m = shell.Metrics();
    let grid: Vector4;
    let panel: Vector4;
    this.Places(shell, grid, panel);

    if ArraySize(this.m_contacts) == 0 {
      let none = SamuraiOSStyle.Text(screen, "No contacts yet", m.BodyText(), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.Centered);
      none.SetAnchorPoint(0.5, 0.5);
      return;
    }
    this.BuildTiles(screen, shell, "phone-contacts", grid, 1.0, 540.0, this.m_selected);
    this.BuildPanel(screen, shell, panel.X, panel.Y, panel.Z, panel.W);
    this.Refresh();
  }

  // Opened on a contact, by the id a call has (a missed call tapped in the shade, 2026-12-23): selected,
  // and the list opens with its row in view.
  public func Target(target: String) -> Void { this.m_pendingId = target; }

  private final func FavouritesFirst(contacts: array<ref<SamuraiOSContact>>) -> array<ref<SamuraiOSContact>> {
    let out: array<ref<SamuraiOSContact>>;
    let rest: array<ref<SamuraiOSContact>>;
    for c in contacts {
      if ArrayContains(this.m_first, c.id) { ArrayPush(out, c); } else { ArrayPush(rest, c); }
    }
    for c in rest { ArrayPush(out, c); }
    return out;
  }

  private final func FindContact(hash: Int32) -> Int32 {
    if hash == 0 { return -1; }
    let i = 0;
    while i < ArraySize(this.m_contacts) {
      if this.m_contacts[i].hash == hash { return i; }
      i += 1;
    }
    return -1;
  }

  public func GridCount() -> Int32 { return ArraySize(this.m_contacts); }

  public func GridTileName(index: Int32) -> String { return "samuraios/phone/select/" + ToString(index); }

  public func GridBuildTile(tile: ref<inkCanvas>, index: Int32, width: Float, height: Float, shell: ref<SamuraiOSShell>) -> Void {
    let c = this.m_contacts[index];

    // Picture, or initials when the game has none.
    // The picture gives up some height to bigger name text (Settings), so a two-line name
    // never reaches it.
    let size = height * (0.50 - 0.25 * (shell.Metrics().textScale - 1.0));
    let box = new inkCanvas();
    size = SamuraiOSStyle.Snap(size);
    SamuraiOSUi.Place(box, (width - size) / 2.0, height * 0.12);   // its well on whole pixels
    box.SetSize(size, size);
    box.SetInteractive(false);
    box.Reparent(tile);
    let picture = new inkImage();
    picture.SetAnchor(inkEAnchor.Centered);
    picture.SetAnchorPoint(0.5, 0.5);
    picture.SetFitToContent(false);
    picture.SetInteractive(false);
    picture.Reparent(box);
    if !SamuraiOSPhone.ShowAvatar(picture, c, size) {
      SamuraiOSUi.Well(box, size, size);
      let initials = SamuraiOSStyle.Text(box, SamuraiOSPhone.Initials(c.name), Max(RoundF(size * 0.36), 8), SamuraiOSStyle.Accent());
      SamuraiOSStyle.Centre(initials);
    }

    SamuraiOSUi.TileName(tile, c.name, shell.Metrics().FontOf(height * 0.11), SamuraiOSStyle.Accent(), width);

    // Favourite: the heart top-left. Quest: a yellow "!" there, after a heart (both set by Refresh).
    let heart = SamuraiOSUi.TileHeart(tile, width, height);
    let quest = SamuraiOSStyle.Text(tile, "!", shell.Metrics().FontOf(height * 0.17), SamuraiOSStyle.Highlight());
    quest.SetAnchor(inkEAnchor.TopLeft);
    this.m_questX = width * 0.07;
    this.m_questHeartX = width * 0.06 + heart.GetWidth() + 2.0 * SamuraiOSStyle.Pixel();
    this.m_questY = height * 0.03;

    // Unread: the count as plain red text top-right (red = information; set by Refresh).
    let count = SamuraiOSStyle.Text(tile, "", shell.Metrics().FontOf(height * 0.12), SamuraiOSStyle.Label());
    count.SetAnchor(inkEAnchor.TopRight);
    count.SetAnchorPoint(1.0, 0.0);
    count.SetMargin(inkMargin(0.0, height * 0.04, width * 0.07, 0.0));

    // Selected: the design system's selected tile (yellow outline, lit notch).
    let select = SamuraiOSUi.TileSelected(tile, width, height);

    ArrayPush(this.m_tileIndex, index);
    ArrayPush(this.m_tileSelect, select);
    ArrayPush(this.m_tileQuest, quest);
    ArrayPush(this.m_tileHeart, heart);
    ArrayPush(this.m_tileUnreadText, count);
  }

  private final func BuildPanel(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // Not pressable itself: the design system's panel, in the label red.
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);
    w = panel.GetWidth();   // whole pixels from here on
    h = panel.GetHeight();

    // LAYOUT, from the text sizes (so nothing overlaps at any text size): the header at the
    // top, MESSAGES and CALL at the bottom, and between them the picture (whatever room is
    // left) over the name (two lines), the badges and the status.
    let gap = m.U(35.0);
    let headFont = m.Font(70.0);
    let nameFont = m.Font(110.0);
    let chipFont = m.Font(80.0);
    let statusFont = m.Font(95.0);
    let headY = m.U(40.0);
    let mh = SamuraiOSStyle.Snap(MaxF(h * 0.10, SamuraiOSMetrics.LineH(m.Font(90.0)) + m.U(40.0)));
    let bh = SamuraiOSStyle.Snap(MaxF(h * 0.14, SamuraiOSMetrics.LineH(m.Font(150.0)) + m.U(40.0)));
    let msgY = h - m.U(70.0) - mh;
    let callY = msgY - gap - bh;
    let nameH = 2.0 * SamuraiOSMetrics.LineH(nameFont);
    let chipH = Cast<Float>(chipFont) * 1.4;
    let statusH = SamuraiOSMetrics.LineH(statusFont);
    let textH = nameH + gap + chipH + gap + statusH;
    let avatarTop = headY + SamuraiOSMetrics.LineH(headFont) + gap;
    let avatarRoom = callY - gap - textH - gap - avatarTop;

    let header = SamuraiOSStyle.Text(panel, "SELECTED", headFont, SamuraiOSStyle.Label());
    SamuraiOSStyle.TopCentre(header, headY);

    this.m_empty = SamuraiOSStyle.Text(panel, "Select a contact", m.Font(100.0), SamuraiOSStyle.Dim());
    this.m_empty.SetAnchor(inkEAnchor.Centered);
    this.m_empty.SetAnchorPoint(0.5, 0.5);
    this.m_empty.SetHorizontalAlignment(textHorizontalAlignment.Center);

    this.m_content = new inkCanvas();
    SamuraiOSStyle.Fill(this.m_content);
    this.m_content.SetInteractive(false);
    this.m_content.Reparent(panel);
    let content = this.m_content;

    // Picture, or initials (set by Refresh).
    this.m_avatarSize = SamuraiOSStyle.SnapDown(MaxF(MinF(avatarRoom, MinF(w * 0.60, SamuraiOSUi.HeartPictureW(w))), 0.0));
    // The heart beside it; from the header's line down (empty on the right) where the text leaves
    // the picture less room than the heart needs.
    let heartY = avatarRoom >= SamuraiOSUi.HeartSize() ? SamuraiOSUi.HeartY(m) : headY;
    this.m_heartButton = SamuraiOSUi.HeartButton(shell, content, "samuraios/phone/favourite", w, heartY, avatarTop + avatarRoom - heartY);
    let box = new inkCanvas();
    SamuraiOSUi.Place(box, (w - this.m_avatarSize) / 2.0, avatarTop);
    box.SetVisible(this.m_avatarSize >= m.U(80.0));   // no room left at all: no picture
    box.SetSize(this.m_avatarSize, this.m_avatarSize);
    box.SetInteractive(false);
    box.Reparent(content);
    SamuraiOSUi.Well(box, this.m_avatarSize, this.m_avatarSize);
    this.m_avatar = new inkImage();
    this.m_avatar.SetAnchor(inkEAnchor.Centered);
    this.m_avatar.SetAnchorPoint(0.5, 0.5);
    this.m_avatar.SetFitToContent(false);
    this.m_avatar.SetInteractive(false);
    this.m_avatar.Reparent(box);
    this.m_initials = SamuraiOSStyle.Text(box, "", Max(RoundF(this.m_avatarSize * 0.36), 8), SamuraiOSStyle.Accent());
    SamuraiOSStyle.Centre(this.m_initials);

    this.m_nameText = SamuraiOSStyle.WrappedText(content, "", nameFont, SamuraiOSStyle.Accent(), w * 0.90, 2);
    SamuraiOSStyle.TopCentre(this.m_nameText, callY - gap - textH);

    // Badges on one centered line, as chips: "! QUEST" in yellow, "n UNREAD" in red. A
    // horizontal panel lays them side by side and skips the hidden one.
    let badges = new inkHorizontalPanel();
    SamuraiOSStyle.TopCentre(badges, callY - gap - textH + nameH + gap);
    badges.SetFitToContent(true);
    badges.SetInteractive(false);
    badges.Reparent(content);
    this.m_questChip = SamuraiOSUi.Chip(badges, "! QUEST", chipFont, SamuraiOSStyle.Highlight());
    this.m_unreadChip = SamuraiOSUi.Chip(badges, "0 UNREAD", chipFont, SamuraiOSStyle.Label());
    this.m_badgeGap = m.U(70.0);

    this.m_statusText = SamuraiOSStyle.Text(content, "", statusFont, SamuraiOSStyle.Accent());
    SamuraiOSStyle.TopCentre(this.m_statusText, callY - gap - statusH);

    // CALL: the screen's primary button; disabled (35%, not pressable) unless READY.
    let bw = w * 0.84;
    // (bh: the CALL button's height, worked out above)
    let bx = (w - bw) / 2.0;
    let by = callY;
    this.m_callButton = SamuraiOSUi.Primary(shell, content, "samuraios/phone/call", bw, bh, SamuraiOSStyle.Accent());
    SamuraiOSUi.Place(this.m_callButton, bx, by);
    this.m_callBang = SamuraiOSUi.CallLabel(this.m_callButton, m.Font(150.0));   // shown for "! QUEST" (Refresh)

    // MESSAGES: opens Messages at this contact's thread; disabled when there is none.
    // (mh: the MESSAGES button's height, worked out above)
    this.m_msgButton = SamuraiOSUi.LabelButton(shell, content, "samuraios/phone/messages", "MESSAGES", m.Font(90.0), bx, msgY, bw, mh);
    this.m_msgFor = "";   // re-check on the next Refresh
  }

  // ---- keeping it current

  public func Refresh() -> Void {
    if !IsDefined(this.m_statusText) { return; }

    // Fresh badges and callable flags (the list order is kept; matched by hash).
    let fresh = SamuraiOSPhone.Contacts(true);
    for f in fresh {
      let i = this.FindContact(f.hash);
      if i >= 0 {
        this.m_contacts[i].unread = f.unread;
        this.m_contacts[i].quest = f.quest;
        this.m_contacts[i].callable = f.callable;
      }
    }

    let favourites = SamuraiOSPrefs.Favourites("phone");
    let t = 0;
    while t < ArraySize(this.m_tileIndex) {
      let c = this.m_contacts[this.m_tileIndex[t]];
      let favourite = ArrayContains(favourites, c.id);
      this.m_tileHeart[t].SetVisible(favourite);
      this.m_tileQuest[t].SetMargin(inkMargin(favourite ? this.m_questHeartX : this.m_questX, this.m_questY, 0.0, 0.0));
      this.m_tileSelect[t].SetVisible(this.m_tileIndex[t] == this.m_selected);
      this.m_tileQuest[t].SetVisible(c.quest);
      this.m_tileUnreadText[t].SetVisible(c.unread > 0);
      this.m_tileUnreadText[t].SetText(ToString(Min(c.unread, 99)));
      t += 1;
    }

    let has = this.m_selected >= 0 && this.m_selected < ArraySize(this.m_contacts);
    this.m_empty.SetVisible(!has);
    this.m_content.SetVisible(has);
    if !has { return; }
    let c = this.m_contacts[this.m_selected];

    this.m_nameText.SetText(c.name);
    SamuraiOSUi.SetHeart(this.m_heartButton, ArrayContains(favourites, c.id));
    let pictured = SamuraiOSPhone.ShowAvatar(this.m_avatar, c, this.m_avatarSize);
    this.m_initials.SetText(SamuraiOSPhone.Initials(c.name));
    this.m_initials.SetVisible(!pictured);

    this.m_questChip.SetVisible(c.quest);
    this.m_unreadChip.SetVisible(c.unread > 0);
    SamuraiOSUi.ChipText(this.m_unreadChip, ToString(c.unread) + " UNREAD");
    let gap = 0.0;
    if c.quest && c.unread > 0 { gap = this.m_badgeGap; }
    this.m_unreadChip.SetMargin(inkMargin(gap, 0.0, 0.0, 0.0));

    // Status: first match wins.
    let live = false;
    let info: PhoneCallInformation;
    let known = SamuraiOSPhone.CallInfo(info);
    let phase = "none";
    if known { phase = SamuraiOSPhone.PhaseName(info.callPhase) + " (" + NameToString(info.contactName)
      + ", video " + ToString(Equals(info.callMode, questPhoneCallMode.Video)) + ", rejectable " + ToString(info.isRejectable) + ")"; }
    if NotEquals(phase, this.m_lastPhase) {
      SamuraiOSLog.Info("phone: call phase " + phase);
      this.m_lastPhase = phase;
    }
    if known && Equals(info.callPhase, questPhoneCallPhase.StartCall) {
      this.SetStatus("IN CALL", SamuraiOSStyle.Highlight());
    } else if known && Equals(info.callPhase, questPhoneCallPhase.IncomingCall) && info.isPlayerCalling {
      this.SetStatus("CALLING", SamuraiOSStyle.Highlight());
    } else if known && Equals(info.callPhase, questPhoneCallPhase.IncomingCall) {
      this.SetStatus("INCOMING CALL", SamuraiOSStyle.Highlight());
    } else if !c.callable {
      this.SetStatus("TEXT ONLY", SamuraiOSStyle.Dim());
    } else if !SamuraiOSPhone.CallingEnabled() {
      this.SetStatus("CAN'T CALL NOW", SamuraiOSStyle.Label());
    } else {
      this.SetStatus("READY", SamuraiOSStyle.Accent());
      live = true;
    }
    SamuraiOSUi.SetEnabled(this.m_callButton, live);
    this.m_callBang.SetVisible(c.quest);

    // MESSAGES: checked again only when the contact or its unread count changes.
    let key = ToString(c.hash) + ":" + ToString(c.unread);
    if NotEquals(key, this.m_msgFor) {
      this.m_msgFor = key;
      this.m_msgLive = SamuraiOSPhone.HasMessages(c.hash);
    }
    SamuraiOSUi.SetEnabled(this.m_msgButton, this.m_msgLive);
  }

  private final func SetStatus(text: String, color: HDRColor) -> Void {
    this.m_statusText.SetText(text);
    this.m_statusText.SetTintColor(color);
  }

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    SamuraiOSLog.Info("phone: " + ToString(ArraySize(this.m_contacts)) + " contact(s), calling allowed: "
      + ToString(SamuraiOSPhone.CallingEnabled()));
    super.OnOpen(shell);
  }

  public func OnClose() -> Void {
    this.m_selected = -1;        // next time, open on "Select a contact" ...
    this.m_selectedHash = 0;
    this.m_firstSet = false;     // ... with the favourites of then first ...
    super.OnClose();             // ... and at the top of the list
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    if this.GridArrow(action) { return; }   // nothing is redrawn
    if StrBeginsWith(action, "select/") {
      let index = StringToInt(StrAfterFirst(action, "select/"), -1);
      if index < 0 || index >= ArraySize(this.m_contacts) { return; }
      this.m_selected = index;
      this.m_selectedHash = this.m_contacts[index].hash;
      SamuraiOSLog.Info("phone: select '" + this.m_contacts[index].name + "'");
      this.Refresh();
      return;
    }
    if Equals(action, "favourite") {
      if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_contacts) { return; }
      SamuraiOSPrefs.ToggleFavourite("phone", this.m_contacts[this.m_selected].id);
      this.Refresh();
      return;
    }
    if Equals(action, "messages") {
      if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_contacts) || !this.m_msgLive { return; }
      let c = this.m_contacts[this.m_selected];
      SamuraiOSLog.Info("phone: messages for '" + c.name + "'");
      shell.OpenAppAt("messages", ToString(c.hash));
      return;
    }
    if Equals(action, "call") {
      if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_contacts) { return; }
      SamuraiOSPhone.CallLogged(this.m_contacts[this.m_selected], "phone");
      this.Refresh();
    }
  }
}
