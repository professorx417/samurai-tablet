// SamuraiOS Email: V's mail, as V's apartment computer holds it, on the tablet.
//
//   left   INBOX // n UNREAD: the mails the story has sent, in the computer's own order
//          (a tap opens one; a finger drags the list, 2026-12-16)
//   right  the open mail: sender, title and its text, dragged by a finger or moved with the
//          up / down buttons
//
// WHERE V'S MAIL IS (measured 2026-12-01; notes in memory, email-app-research). The game has
// no inbox for V: mail lives on computers. V's is the H10 apartment computer, the one
// Samurai's tablet links. Its mail is split in two places:
//   - the game's world data holds its list: one document per folder, each naming a journal
//     email (sector base\worlds\03_night_city\_compiled\default\exterior_-22_19_1_0
//     .streamingsector, node {v_computer}); that list is built in below (H10MailPaths);
//   - the save holds each document's flags, in the same order: isEnabled (the story turns
//     it on when it "sends" the mail), wasRead, isEncrypted. Read through the computer's
//     saved state, so it works anywhere in the city.
//   The journal entry (JournalEmail) gives the sender, title and text. (Every email's own
//   journal state stays Inactive; it is not the "sent" switch.)
// So a mail shows when its document is enabled: mails the game hasn't sent yet stay hidden.
// READ is the game's own flag: opening a mail here sets it, as reading it on V's computer
// does. A mail's picture (a UI icon record) is shown after its text.

module SamuraiOS.Email
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.TextWidth.*   // the font's real letter widths (2026-12-16)

// The computer's mail folders, read through its own class (the field is protected).
@addMethod(ComputerControllerPS)
public final func SamuraiOSMailFolders() -> array<GenericDataContent> {
  return this.m_computerSetup.m_mailsStructure;
}

// Marks one document read: the flag the game's own SetOpenedMailAdress sets (that one
// also refreshes the computer's own screen through its blackboard, which may not exist
// while the computer is far away; this sets only the flag, kept in the save). True if it
// was unread.
@addMethod(ComputerControllerPS)
public final func SamuraiOSMarkMailRead(folder: Int32, document: Int32) -> Bool {
  if folder < 0 || folder >= ArraySize(this.m_computerSetup.m_mailsStructure) { return false; }
  if document < 0 || document >= ArraySize(this.m_computerSetup.m_mailsStructure[folder].content) { return false; }
  if this.m_computerSetup.m_mailsStructure[folder].content[document].wasRead { return false; }
  this.m_computerSetup.m_mailsStructure[folder].content[document].wasRead = true;
  return true;
}

public class SamuraiOSMailItem extends IScriptable {
  public let index: Int32;      // the document's folder number on the computer
  public let sender: String;
  public let title: String;
  public let body: String;
  public let read: Bool;
  public let hasImage: Bool;
  public let atlas: ResRef;     // the picture (a UI icon record, as Messages' pictures)
  public let part: CName;
  public let hasVideo: Bool;
}

public abstract class SamuraiOSMail extends IScriptable {
  // V's H10 apartment computer (the path Samurai VR Tablet 2.0.0-beta1 uses).
  public static func H10Path() -> String {
    return "$/03_night_city/c_watson/little_china/loc_megabuilding_a_prefab4KCU2IQ/loc_megabuilding_a_gameplay_prefab2GWVWSA/#loc_megabuilding_a_devices/vs_livingroom_computer_prefabVVIDWVQ/#q001_v_room_computer;#computer_lttlechina";
  }

  // The computer's mail list from the game's world data (ComputerControllerPS
  // .computerSetup.mailsStructure of node {v_computer}; read 2026-12-01). One document per
  // folder, in folder order. Folders: Misty, Q101 new email, spam1-3, four_tankmen,
  // four_tankmen_photo, sq028_kerry_present, vehicle_metaquest_intro, (unnamed: mq060).
  // Confirmed against a save the same day: its 9 documents' flags line up with the first
  // 9 (a save made before the 10th existed simply has no 10th).
  public static func H10MailPaths() -> array<String> {
    let p: array<String>;
    ArrayPush(p, "onscreens/emails/quests/main_quest/prologue/q001_intro/q001_intro_emails/misty_ab_visit");
    ArrayPush(p, "onscreens/emails/quests/main_quest/act_01/q101/q101_emails/new_email_after_death");
    ArrayPush(p, "onscreens/emails/generic/generic_emails_ads/generic_spam_04");
    ArrayPush(p, "onscreens/emails/generic/generic_emails_ads/generic_spam_07");
    ArrayPush(p, "onscreens/emails/generic/generic_emails_ads/generic_spam_11");
    ArrayPush(p, "onscreens/emails/quests/main_quest/act_01/q114/q114_panam_romance_extension_emails/rudy_102");
    ArrayPush(p, "onscreens/emails/quests/main_quest/act_01/q114/q114_panam_romance_extension_emails/rudy_102_image");
    ArrayPush(p, "onscreens/emails/quests/side_quest/sq028_kerry/sq028_kerry_emails/kerry_romance_present");
    ArrayPush(p, "onscreens/emails/quests/vehicle_metaquest/muamar_introduction/muamar_introduction");
    ArrayPush(p, "onscreens/emails/quests/minor_quest/mq060/mq060_email_hook/email");
    return p;
  }

  // Marks V's mail number `index` read on the computer (its save), as reading it there does.
  public static func MarkRead(index: Int32) -> Bool {
    let ps = SamuraiOSMail.Computer(SamuraiOSMail.H10Path());
    return IsDefined(ps) && ps.SamuraiOSMarkMailRead(index, 0);
  }

  // The computer's state: live if it is loaded nearby, else as saved. Null if not found.
  public static func Computer(path: String) -> ref<ComputerControllerPS> {
    let game = GetGameInstance();
    let id = Cast<EntityID>(ResolveNodeRef(CreateNodeRef(path), Cast<GlobalNodeRef>(GlobalNodeID.GetRoot())));
    if !EntityID.IsDefined(id) { return null; }
    let live = GameInstance.FindEntityByID(game, id) as Computer;
    if IsDefined(live) { return live.GetDevicePS(); }
    return GameInstance.GetPersistencySystem(game)
      .GetConstAccessToPSObject(CreatePersistentID(id, n"controller"), n"ComputerControllerPS") as ComputerControllerPS;
  }

  // (Until 2026-12-05 a test switch here also listed the mails not sent yet and set one spam
  // mail back to unread once per save, to test reading and that mark-read is kept in the
  // save. Tested in game 2026-12-05: kept. Removed; saves from those tests hold the harmless
  // fact samuraios_email_test_unread.)

  // The mails the story has sent, in the computer's order. `found` is false when the
  // computer could not be read at all.
  // quick: without the texts' bodies, pictures and videos (looking for new mail).
  public static func Inbox(out found: Bool, opt quick: Bool) -> array<ref<SamuraiOSMailItem>> {
    let items: array<ref<SamuraiOSMailItem>>;
    found = false;
    let ps = SamuraiOSMail.Computer(SamuraiOSMail.H10Path());
    let journal = GameInstance.GetJournalManager(GetGameInstance());
    if !IsDefined(ps) || !IsDefined(journal) { return items; }
    found = true;
    let folders = ps.SamuraiOSMailFolders();
    let paths = SamuraiOSMail.H10MailPaths();
    let f = 0;
    while f < ArraySize(folders) && f < ArraySize(paths) {
      if ArraySize(folders[f].content) > 0 {
        let doc = folders[f].content[0];
        if doc.isEnabled {
          let mail = journal.GetEntryByString(paths[f], "gameJournalEmail") as JournalEmail;
          if IsDefined(mail) {
            let item = new SamuraiOSMailItem();
            item.index = f;
            item.sender = GetLocalizedText(mail.GetSender());
            item.title = GetLocalizedText(mail.GetTitle());
            item.read = doc.wasRead;
            ArrayPush(items, item);
            if !quick {
              // Line breaks held as \ and n become real ones (2026-12-16; see Messenger.Loc).
              item.body = StrReplaceAll(GetLocalizedText(mail.GetContent()), "\\n", "\n");
              // The picture: a UI icon record (e.g. UIJournalIcons.four_tankers).
              let img = mail.GetImageTweak();
              if TDBID.IsValid(img) {
                let icon = TweakDBInterface.GetUIIconRecord(img);
                if IsDefined(icon) {
                  item.hasImage = true;
                  item.atlas = icon.AtlasResourcePath();
                  item.part = icon.AtlasPartName();
                }
              }
              item.hasVideo = ResRef.IsValid(mail.GetVideoResourcePath());
            }
          }
        }
      }
      f += 1;
    }
    return items;
  }
}

// ---------------------------------------------------------------- the app
public class SamuraiOSEmailApp extends SamuraiOSSplitApp {
  private let m_mails: array<ref<SamuraiOSMailItem>>;
  private let m_found: Bool;
  private let m_selected: Int32;   // the open mail's document number; -1 = none
  private let m_started: Bool;
  // Both halves scroll by touch (2026-12-16; Scroll.reds), each drawn in full in its own
  // scroller: the inbox ("email-list", ListPane) and the open mail's text ("email-body",
  // TextPane). Until then the inbox was paged and the text drawn from a first line, and every
  // arrow press redrew the screen. Each pane keeps how far down it is scrolled, so a redraw (a
  // tap on a mail, a new mail arriving) leaves it where it was.
  private let m_listReveal: Bool;             // at the next build, scroll the open mail into view

  public func Id() -> String { return "email"; }
  public func Title() -> String { return "EMAIL"; }
  public func Letter() -> String { return "E"; }   // shown only if the icon cannot be set
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's envelope icon (its own spelling: "envelelope").
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\atlas_common.inkatlas");
    image.SetTexturePart(n"ico_envelelope");
    return true;
  }
  // Measured off the texture (alpha > 40): cut tight.
  public func IconCell() -> Vector2 { return new Vector2(40.0, 28.0); }
  public func IconBox() -> Vector4 { return new Vector4(0.0, 0.0, 40.0, 28.0); }

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    // Opening Email answers the notice.
    this.m_notify = "";
    this.CheckMail();
    this.m_notify = "";   // CheckMail may have raised it again for the mail being opened now
    this.m_seen = this.m_sentKey;
    this.Remember();
    SamuraiOSLog.Info("email: " + ToString(ArraySize(this.m_mails)) + " mail(s) in V's inbox");
  }

  public func OnClose() -> Void {
    this.m_selected = -1;
    this.m_listReveal = false;
    this.ListPane().Clear();
    this.ListPane().SetStart(0.0);   // Email opens again at the top of the inbox (as the first page did)
    this.TextPane().Clear();
    this.TextPane().SetStart(0.0);
  }

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    this.m_shell = shell;
    if !this.m_started { this.m_started = true; this.m_selected = -1; }   // (fields start at 0)
    let found: Bool;
    this.m_mails = SamuraiOSMail.Inbox(found);
    this.m_found = found;
    // Opened at a mail (the notice, Target): shown and marked read, as when pressed.
    if this.m_pendingIndex > 0 {
      let want = this.m_pendingIndex - 1;
      this.m_pendingIndex = 0;
      for mail in this.m_mails {
        if mail.index == want {
          this.m_selected = mail.index;
          this.TextPane().SetStart(0.0);   // its text opens at the top
          this.m_listReveal = true;   // and the inbox scrolls to show its row
          let marked = SamuraiOSMail.MarkRead(mail.index);
          if marked { mail.read = true; }
          SamuraiOSLog.Info("email: opened at '" + mail.title + "' from '" + mail.sender + "' (the notice)");
        }
      }
    }
    if !IsDefined(this.Selected()) { this.m_selected = -1; }

    let m = shell.Metrics();
    let area = shell.AppArea();
    let pad = m.U(60.0);
    let leftW = area.X * SamuraiOSMetrics.ListShare();   // the open mail takes the rest
    let rightX = pad * 2.0 + leftW;
    let rightW = area.X - rightX - pad;
    let height = area.Y - 2.0 * pad;
    this.BuildInbox(screen, shell, pad, pad, leftW, height);
    this.BuildMail(screen, shell, rightX, pad, rightW, height);
  }

  private final func Selected() -> ref<SamuraiOSMailItem> {
    for mail in this.m_mails { if mail.index == this.m_selected { return mail; } }
    return null;
  }

  private final func Label(parent: ref<inkCompoundWidget>, m: ref<SamuraiOSMetrics>, text: String, x: Float, y: Float) -> Void {
    let t = SamuraiOSStyle.Text(parent, text, m.Font(70.0), SamuraiOSStyle.Label());
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
  }

  // ---- left: the inbox

  private final func BuildInbox(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);
    let inner = m.U(40.0);
    this.Label(screen, m, "INBOX // " + ToString(this.Unread()) + " UNREAD", x + inner, y + inner);

    let gap = m.U(24.0);
    let listTop = y + inner + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(30.0);   // under the label
    // Its buttons 50% taller than until 2026-12-18 (hard to hit): T(225) - U(60) each.
    let footH = m.T(225.0) - m.U(20.0);   // the arrows under the list
    this.ListPane().Clear();

    let n = ArraySize(this.m_mails);
    if n == 0 {
      let text = this.m_found ? "No mail yet" : "V's computer could not be read";
      let none = SamuraiOSStyle.Text(screen, text, m.Font(80.0), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.TopLeft);
      none.SetMargin(inkMargin(x + inner, listTop, 0.0, 0.0));
      return;
    }

    // EVERY MAIL in a scroller (2026-12-16; Scroll.reds), the rows as before, one under the
    // other: a finger drags the list, and a row is still an ordinary button, tapped to open
    // (the touch code tells a tap from a drag). The arrows show only when the list is longer
    // than the panel; they then take the bottom of it, as the page arrows did.
    let listW = w - 2.0 * inner;
    // A row is as tall as its sender's name needs (MailRowH): where each one starts, and its height.
    let tops: array<Float>;
    let heights: array<Float>;
    let total = 0.0;
    for mail in this.m_mails {
      let rh = SamuraiOSEmailApp.MailRowH(m, mail, listW);
      ArrayPush(tops, total);
      ArrayPush(heights, rh);
      total += rh + gap;
    }
    total -= gap;
    let viewH = y + h - inner - listTop;
    let arrows = total > viewH + 0.5;
    if arrows { viewH -= footH; }
    // The frame reaches half way into the panel's margin, so the scroll bar on its right edge
    // sits beside the rows rather than on them.
    let scroller = SamuraiOSScroller.Make(screen, "email-list", x + inner, listTop, listW + inner * 0.5, viewH, total);
    this.ListPane().Hold("email-list", scroller);
    let into = scroller.content;
    if IsDefined(into) {
      let i = 0;
      while i < n {
        this.MailRow(into, shell, i, 0.0, tops[i], listW, heights[i]);
        i += 1;
      }
    }
    // Opened at a mail (the notice, Target): its row is brought into view.
    if this.m_listReveal {
      this.m_listReveal = false;
      let k = 0;
      while k < n {
        let mail = this.m_mails[k];
        if mail.index == this.m_selected { this.ListPane().Reveal(tops[k], heights[k], viewH); }
        k += 1;
      }
    }
    this.ListPane().Apply();
    if arrows { this.ListArrows(screen, shell, x, w, inner, y + h - inner - footH + m.U(20.0), footH - m.U(40.0)); }
  }

  // A mail's row (2026-12-23): the sender in full, on two lines when one is too short, NEW beside
  // the first while unread, and the subject under it.
  private static func MailNewW(m: ref<SamuraiOSMetrics>, mail: ref<SamuraiOSMailItem>) -> Float {
    return mail.read ? 0.0 : SamuraiOSTextWidth.Width("NEW", m.Font(75.0)) + m.U(40.0);
  }

  private static func MailSender(m: ref<SamuraiOSMetrics>, mail: ref<SamuraiOSMailItem>, w: Float) -> array<String> {
    return SamuraiOSListText.TwoLines(mail.sender, m.Font(95.0), w - m.U(70.0) - SamuraiOSEmailApp.MailNewW(m, mail));
  }

  private static func MailInkH(m: ref<SamuraiOSMetrics>, lines: Int32) -> Float {
    return SamuraiOSListText.InkH(lines, m.Font(95.0), 1, m.Font(75.0));
  }

  private static func MailRowH(m: ref<SamuraiOSMetrics>, mail: ref<SamuraiOSMailItem>, w: Float) -> Float {
    let lines = SamuraiOSEmailApp.MailSender(m, mail, w);
    return SamuraiOSStyle.Snap(SamuraiOSEmailApp.MailInkH(m, ArraySize(lines)) + m.T(54.0));
  }

  private final func MailRow(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, index: Int32, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let mail = this.m_mails[index];
    let row = SamuraiOSUi.Row(shell, screen, "samuraios/email/mail/" + ToString(index), w, h);
    SamuraiOSUi.Place(row, x, y);
    if mail.read && mail.index != this.m_selected { row.SetOpacity(0.6); }   // read: dimmed, as Messages
    SamuraiOSUi.RowEdge(row, h, SamuraiOSStyle.FaintEdge());
    if mail.index == this.m_selected { SamuraiOSUi.RowSelected(row, w, h); }

    let font = m.Font(95.0);
    let lines = SamuraiOSEmailApp.MailSender(m, mail, w);
    let top = SamuraiOSListText.Top(h, SamuraiOSEmailApp.MailInkH(m, ArraySize(lines)), font);
    // On the right: NEW (red) while unread.
    if !mail.read {
      let tag = SamuraiOSStyle.Text(row, "NEW", m.Font(75.0), SamuraiOSStyle.Label());
      tag.SetAnchor(inkEAnchor.TopRight);
      tag.SetAnchorPoint(1.0, 0.5);
      tag.SetMargin(inkMargin(0.0, top + SamuraiOSListText.InkMiddle() * Cast<Float>(font), m.U(30.0), 0.0));
    }
    let textX = m.U(40.0);
    let textW = w - textX - m.U(30.0);
    let pitch = SamuraiOSListText.LinePitch() * Cast<Float>(font);
    let i = 0;
    while i < ArraySize(lines) {
      let from = SamuraiOSStyle.OneLine(row, lines[i], font, SamuraiOSStyle.Accent(), textW - SamuraiOSEmailApp.MailNewW(m, mail));
      from.SetAnchor(inkEAnchor.TopLeft);
      from.SetMargin(inkMargin(textX, top + Cast<Float>(i) * pitch, 0.0, 0.0));
      i += 1;
    }
    let subject = SamuraiOSStyle.OneLine(row, mail.title, m.Font(75.0), SamuraiOSStyle.Dim(), textW);
    subject.SetAnchor(inkEAnchor.TopLeft);
    subject.SetMargin(inkMargin(textX, top + Cast<Float>(ArraySize(lines)) * pitch, 0.0, 0.0));
  }

  // ---- right: the open mail; a long one scrolls

  private final func BuildMail(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);
    let inner = m.U(40.0);
    let mail = this.Selected();
    this.TextPane().Clear();
    if !IsDefined(mail) {
      let hint = SamuraiOSStyle.Text(screen, ArraySize(this.m_mails) > 0 ? "Select a mail" : "", m.Font(90.0), SamuraiOSStyle.Dim());
      hint.SetAnchor(inkEAnchor.TopLeft);
      hint.SetAnchorPoint(0.5, 0.5);
      hint.SetMargin(inkMargin(x + w / 2.0, y + h / 2.0, 0.0, 0.0));
      return;
    }
    this.Label(screen, m, "FROM // " + StrUpper(mail.sender), x + inner, y + inner);
    let scrollW = m.U(220.0);
    let textW = w - 2.0 * inner - scrollW - m.U(30.0);
    // Under the FROM label: the title, a divider, then the body (each step the height of
    // the text above it, so they never overlap at any text size).
    let titleFont = m.Font(110.0);
    let titleY = y + inner + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(10.0);
    let title = SamuraiOSStyle.OneLine(screen, mail.title, titleFont, SamuraiOSStyle.Accent(), textW);
    title.SetAnchor(inkEAnchor.TopLeft);
    title.SetMargin(inkMargin(x + inner, titleY, 0.0, 0.0));
    let dividerY = titleY + SamuraiOSMetrics.LineH(titleFont) + m.U(15.0);
    SamuraiOSUi.Divider(screen, x + inner, dividerY, textW);

    // The text, then the picture and the video note, ALL of it in a scroller (2026-12-16;
    // Scroll.reds): the frame shows a window of it, a finger drags it, and the arrows jump to its
    // ends. Until then only the lines in view were drawn, from a first line the arrows
    // changed, and the picture only once the whole of it was in view; the frame now clips
    // whatever is part way out. The text is one block the game wraps itself (2026-12-17, THE
    // STACK): our own line breaking could let a line run wide, and the game cut it with "(...)".
    let font = m.Font(95.0);
    let lineH = SamuraiOSMetrics.LineH(font);
    let bodyTop = dividerY + m.U(40.0);
    let bodyBottom = y + h - inner;
    let bodyH = bodyBottom - bodyTop;
    let fits = Max(FloorF(bodyH / lineH), 1);
    // The picture, after a blank line: the height of the view less two lines (at least three
    // lines), as before, so it can be seen whole.
    let picH = Cast<Float>(Max(fits - 2, 3)) * lineH;
    // The frame reaches into the gap before the arrows, so the scroll bar on its right edge
    // sits beside the text rather than on it.
    let scroller = SamuraiOSScroller.Make(screen, "email-body", x + inner, bodyTop, textW + m.U(15.0), bodyH, 0.0);
    this.TextPane().Hold("email-body", scroller);
    let into = scroller.content;
    if IsDefined(into) {
      let bodyColour = SamuraiOSStyle.Body();
      // A blank line after the text when something follows it, and after the picture before the note.
      scroller.AddText(mail.body, font, bodyColour, 0.0, textW, (mail.hasImage || mail.hasVideo) ? lineH : 0.0, false);
      if mail.hasImage {
        let pic = new inkImage();
        pic.SetSize(MinF(picH * 1.6, textW), picH);
        pic.SetFitToContent(false);
        pic.SetInteractive(false);
        pic.SetAtlasResource(mail.atlas);
        pic.SetTexturePart(mail.part);
        pic.Reparent(into);
        scroller.Add(pic, 0.0, picH, mail.hasVideo ? lineH : 0.0);
      }
      if mail.hasVideo {
        let v = SamuraiOSStyle.OneLine(into, "[ VIDEO ATTACHED: on V's computer ]", font, bodyColour, textW);
        scroller.Add(v, 0.0, lineH, 0.0);
      }
    }
    scroller.Listen(this);
    this.TextPane().Apply();

    // The scroll buttons, at the right edge.
    let sh = m.U(260.0);
    this.TextArrows(screen, shell, x + w - inner - scrollW, bodyTop, bodyBottom - sh, scrollW, sh);
  }

  // (Until 2026-12-16 a marker line, ImageMark, stood for the picture in the body's line list;
  // the scroller lays the picture out by its height, so it went.)


  // ---- the notice and the badge (every two seconds, wherever SamuraiOS is)
  //
  // A mail the story sends while the tablet is about (a document newly enabled) puts
  // "NEW MAIL // SENDER" on the status strip until Email is opened. Mails already sent when
  // the tablet first comes out after a load are not "new"; what was seen is kept in the shell
  // registry between tablet opens (2026-12-05). The tile's badge counts unread mails.

  private let m_watchTicks: Int32;
  private let m_sentKey: String;    // which documents are sent, e.g. "1,2,3,4,8,"
  private let m_seen: String;       // m_sentKey when Email was last opened (or first read)
  private let m_baselineSet: Bool;
  private let m_notify: String;
  private let m_notifyIndex: Int32;   // the new mail's number (SamuraiOSMailItem.index)
  private let m_unread: Int32;
  private let m_pendingIndex: Int32;  // a mail to open at (Target), +1; 0 = none

  private final func Unread() -> Int32 {
    let n = 0;
    for mail in this.m_mails { if !mail.read { n += 1; } }
    return n;
  }

  private final func CheckMail() -> Void {
    let found: Bool;
    let mails = SamuraiOSMail.Inbox(found, true);
    if !found { return; }
    // The first look on this screen: carry on from an earlier screen this session, if any
    // (before the loop below, which compares each mail with what was seen).
    let first = !this.m_baselineSet;
    let looked = false;   // an earlier screen looked, even at an empty inbox
    if first {
      this.m_baselineSet = true;
      let registry = SamuraiOSShellRegistry.Get();
      if IsDefined(registry) {
        looked = StrLen(registry.Kept("email.looked")) > 0;
        registry.Keep("email.looked", "yes");
        this.m_seen = registry.Kept("email.seen");
        if StrLen(this.m_seen) > 0 {
          this.m_notify = registry.Kept("email.notify");
          this.m_notifyIndex = StringToInt(registry.Kept("email.notifyIndex"), -1);
        }
      }
    }
    let key = "";
    let unread = 0;
    let newest = "";
    let newestIndex = -1;
    let newestTitle = "";
    // The shade (Notices.reds, 2026-12-18): a mail opened is taken off it.
    let notices = SamuraiOSNotices.Get();
    for mail in mails {
      key += ToString(mail.index) + ",";
      if !mail.read { unread += 1; }
      if mail.read && IsDefined(notices) { notices.Remove("mail:" + ToString(mail.index)); }
      if !StrContains("," + this.m_seen, "," + ToString(mail.index) + ",") { newest = mail.sender; newestIndex = mail.index; newestTitle = mail.title; }
    }
    this.m_unread = unread;
    let changed = NotEquals(key, this.m_sentKey);
    this.m_sentKey = key;
    // The first look this session: what is there now is not new.
    // KNOWN EXCEPTION (2026-12-05): Messages counts texts stamped after the load as new (the
    // shell registry's LoadedAt), but mails carry no time in our data (SamuraiOSMailItem), so a
    // mail sent between the load and the tablet's first time out gets no "NEW MAIL" strip.
    // Its badge still counts it, and mails that arrive later are noticed as usual.
    if first && !looked { this.m_seen = key; this.Remember(); return; }
    if changed && StrLen(newest) > 0 && NotEquals(key, this.m_seen) {
      if NotEquals(this.m_notify, newest) { SamuraiOSLog.Info("email: new mail from '" + newest + "' (sent: " + key + ")"); }
      this.m_notify = newest;
      this.m_notifyIndex = newestIndex;
      // On the shade too, stamped now: a mail carries no time of its own.
      if IsDefined(notices) {
        notices.Post(SamuraiOSNotice.Make("mail:" + ToString(newestIndex), "mail", newest, newestTitle,
          SamuraiOSNotice.Now(), "email", ToString(newestIndex)));
      }
    }
    this.Remember();
  }

  // What was seen and the notice, for the next screen (see the shell registry's Keep).
  private final func Remember() -> Void {
    let registry = SamuraiOSShellRegistry.Get();
    if !IsDefined(registry) { return; }
    registry.Keep("email.seen", this.m_seen);
    registry.Keep("email.notify", this.m_notify);
    registry.Keep("email.notifyIndex", ToString(this.m_notifyIndex));
  }

  public func StatusText() -> String {
    if StrLen(this.m_notify) == 0 { return ""; }
    // Only while it is on the notification shade, not seen there yet (cleared, opened: gone here too).
    let notices = SamuraiOSNotices.Get();
    if this.m_notifyIndex >= 0 && IsDefined(notices) && !notices.UnseenFor("email", ToString(this.m_notifyIndex)) { return ""; }
    return "NEW MAIL // " + StrUpper(this.m_notify);
  }
  public func StatusPriority() -> Int32 { return 40; }   // under a call (100) and a text (50)
  // The notice opens Email at that mail.
  public func StatusItem() -> String {
    if StrLen(this.m_notify) == 0 || this.m_notifyIndex < 0 { return ""; }
    return ToString(this.m_notifyIndex);
  }
  public func Target(target: String) -> Void {
    this.m_pendingIndex = StringToInt(target, -1) + 1;
  }
  public func TileBadge() -> String {
    if this.m_unread <= 0 { return ""; }
    return ToString(Min(this.m_unread, 99));
  }

  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    this.m_watchTicks += 1;
    // Every 2 s, a tick after Messages' own scan (2026-12-04: both ran on the same tick).
    if this.m_watchTicks % 4 != 2 { return; }
    let before = this.m_sentKey;
    this.CheckMail();
    if !Equals(shell.CurrentId(), this.Id()) { return; }
    // On Email itself, a new mail is being seen: no notice, and the list is redrawn.
    if StrLen(this.m_notify) > 0 || NotEquals(this.m_seen, this.m_sentKey) {
      this.m_notify = "";
      this.m_seen = this.m_sentKey;
      this.Remember();
    }
    if NotEquals(before, this.m_sentKey) {
      SamuraiOSLog.Info("email: the inbox changed - redrawn");
      this.Rebuild();
    }
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let prefix = "mail/";
    if StrBeginsWith(action, prefix) {
      let i = StringToInt(StrAfterFirst(action, prefix));
      if i < 0 || i >= ArraySize(this.m_mails) { return; }
      let mail = this.m_mails[i];
      this.m_selected = mail.index;
      this.TextPane().SetStart(0.0);   // its text opens at the top; the inbox stays where it was
      // Read, as on V's computer: the game's own flag, kept in the save.
      let marked = SamuraiOSMail.MarkRead(mail.index);
      if marked { mail.read = true; }
      SamuraiOSLog.Info("email: opened '" + mail.title + "' from '" + mail.sender + "'"
        + (marked ? " - marked read on V's computer" : ""));
      this.CheckMail();   // the badge drops at once
      this.Rebuild();
      return;
    }
    this.ScrollPress(action);
  }

  // The body's real height arrived (Scroll.reds THE STACK): its length may have changed.
  public func OnScrollerChanged(zone: String) -> Void {
    if Equals(zone, "email-body") { this.TextPane().Changed(); }
  }
}
