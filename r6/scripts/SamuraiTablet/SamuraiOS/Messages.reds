// SamuraiOS Messages: the game's messenger on the tablet, as a split view.
//
//   left   THREADS // n UNREAD: the threads as the game's phone lists them (quest ones first, then
//          unread, then newest), all of them in a list a finger scrolls (2026-12-16; until then
//          paged); under it, the footer button shows or hides the read ones (the phone's own
//          last row does the same).
//   right  the selected thread: its messages (theirs on the left with a cyan edge, V's on the
//          right in green, quest ones yellow, pictures shown), scrolled with the up / down
//          buttons, opening at the newest; under it, pinned, the reply options stacked as the
//          game stacks them; a tap sends one (step 2).
//
// THE DATA IS THE VR PORT'S MESSENGER, call for call (CyberpunkVRPort_Menu/modules/data.lua,
// D.threads / D.thread / D.markRead / D.reply), which is itself the game's own phone code:
//   threads   MessengerUtils.GetSimpleContactDataArray(journal, true, true, showAll)
//   a thread  JournalManager.GetFlattenedMessagesAndChoices (one thread per contact) or
//             GetMessagesAndChoices (a contact with several threads: its conversation entry)
//   read      opening a thread marks its messages visited (SetEntryVisited), as the game's
//             messenger does (MessengerDialogViewController.SetVisited)
//   reply     the chosen reply visited and Succeeded, the other options visited and
//             Inactive, each with the journal's notify (MessengerDialogViewController.ActivateReply)

module SamuraiOS.Messages
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.Phone.*
import SamuraiOS.TextWidth.*   // the font's real letter widths (2026-12-16)

public class SamuraiOSThread extends IScriptable {
  public let name: String;
  public let preview: String;
  public let unread: Int32;
  public let canReply: Bool;
  public let quest: Bool;
  public let time: String;
  public let at: Float;
  public let multi: Bool;
  public let hash: Int32;
  public let conversationHash: Int32;
  public let callable: Bool;
  public let contactId: String;
  public let atlas: ResRef;
  public let part: CName;
  public let hasAvatar: Bool;

  public final func Same(other: ref<SamuraiOSThread>) -> Bool {
    return IsDefined(other) && this.hash == other.hash && this.conversationHash == other.conversationHash;
  }
}

public class SamuraiOSMessage extends IScriptable {
  public let entry: wref<JournalEntry>;
  public let text: String;
  public let player: Bool;
  public let quest: Bool;
  public let hasImage: Bool;
  public let atlas: ResRef;
  public let part: CName;
}

public class SamuraiOSReply extends IScriptable {
  public let entry: wref<JournalEntry>;
  public let hash: Int32;
  public let text: String;
  public let quest: Bool;
}

public abstract class SamuraiOSMessenger extends IScriptable {
  public static func Journal() -> ref<JournalManager> {
    return GameInstance.GetJournalManager(GetGameInstance());
  }

  // Line breaks held as the two characters \ and n (the game's journal texts do this; seen in
  // shards, 2026-12-16) become real breaks, as the game's own screens show them (the
  // conversation was drawn a line at a time then; it is game-wrapped since 2026-12-17, and the
  // estimate of its height counts these breaks).
  public static func Loc(text: String) -> String {
    let t = text;
    if StrBeginsWith(text, "LocKey#") {
      let found = GetLocalizedText(text);
      if StrLen(found) > 0 { t = found; }
    }
    return StrReplaceAll(t, "\\n", "\n");
  }


  // The threads, as the phone lists them: every one (showAll) or only those still unread or
  // waiting for a reply (port: D.threads). Quest first, then unread, then newest.
  public static func Threads(showAll: Bool) -> array<ref<SamuraiOSThread>> {
    let out: array<ref<SamuraiOSThread>>;
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return out; }
    let list = MessengerUtils.GetSimpleContactDataArray(journal, true, true, showAll);
    let you = GetLocalizedTextByKey(n"UI-Phone-LabelYou");
    if StrLen(you) == 0 { you = "You"; }
    for item in list {
      let c = item as ContactData;
      if IsDefined(c) {
        let t = new SamuraiOSThread();
        t.name = SamuraiOSMessenger.Loc(c.localizedName);
        if c.hasValidTitle {
          t.preview = SamuraiOSMessenger.Loc(c.localizedPreview);
        } else {
          t.preview = SamuraiOSMessenger.Loc(c.lastMesssagePreview);
          if c.playerIsLastSender { t.preview = you + ": " + t.preview; }
        }
        t.unread = ArraySize(c.unreadMessages);
        t.canReply = c.playerCanReply;
        t.quest = c.questRelated || c.hasQuestImportantReply;
        t.time = SamuraiOSShell.ClockText(c.timeStamp);
        t.at = Cast<Float>(GameTime.GetSeconds(c.timeStamp));
        t.multi = Equals(c.type, MessengerContactType.MultiThread);
        t.hash = c.hash;
        t.conversationHash = c.conversationHash;
        t.callable = c.isCallable;
        t.contactId = c.contactId;
        let icon = TweakDBInterface.GetUIIconRecord(c.avatarID);
        if IsDefined(icon) {
          t.atlas = icon.AtlasResourcePath();
          t.part = icon.AtlasPartName();
          t.hasAvatar = NotEquals(t.part, n"unknown") && NotEquals(t.part, n"None");
        }
        ArrayPush(out, t);
        // Each put in its place: quest first, then unread, then newest.
        let j = ArraySize(out) - 2;
        while j >= 0 && SamuraiOSMessenger.Before(t, out[j]) { out[j + 1] = out[j]; j -= 1; }
        out[j + 1] = t;
      }
    }
    return out;
  }

  private static func Before(a: ref<SamuraiOSThread>, b: ref<SamuraiOSThread>) -> Bool {
    if NotEquals(a.quest, b.quest) { return a.quest; }
    if NotEquals(a.unread > 0, b.unread > 0) { return a.unread > 0; }
    return a.at > b.at;
  }

  // A thread's messages, oldest first, and the replies V can send now (port: D.thread).
  public static func Read(t: ref<SamuraiOSThread>, out messages: array<ref<SamuraiOSMessage>>, out replies: array<ref<SamuraiOSReply>>) -> Void {
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) || !IsDefined(t) { return; }
    let msgs: array<wref<JournalEntry>>;
    let choices: array<wref<JournalEntry>>;
    if t.multi {
      journal.GetMessagesAndChoices(journal.GetEntry(Cast<Uint32>(t.conversationHash)), msgs, choices);
    } else {
      journal.GetFlattenedMessagesAndChoices(journal.GetEntry(Cast<Uint32>(t.hash)), msgs, choices);
    }
    for e in msgs {
      let m = new SamuraiOSMessage();
      m.entry = e;
      let phone = e as JournalPhoneMessage;
      if IsDefined(phone) {
        m.text = SamuraiOSMessenger.Loc(phone.GetText());
        m.player = Equals(phone.GetSender(), gameMessageSender.Player);
        m.quest = phone.IsQuestImportant();
        let img = phone.GetImageID();
        if TDBID.IsValid(img) {
          let icon = TweakDBInterface.GetUIIconRecord(img);
          if IsDefined(icon) {
            m.atlas = icon.AtlasResourcePath();
            m.part = icon.AtlasPartName();
            m.hasImage = true;
          }
        }
      } else {
        // A reply V already sent.
        let choice = e as JournalPhoneChoiceEntry;
        if IsDefined(choice) {
          m.text = SamuraiOSMessenger.Loc(choice.GetText());
          m.quest = choice.IsQuestImportant();
        }
        m.player = true;
      }
      ArrayPush(messages, m);
    }
    for e in choices {
      let choice = e as JournalPhoneChoiceEntry;
      if IsDefined(choice) {
        let r = new SamuraiOSReply();
        r.entry = e;
        r.hash = journal.GetEntryHash(e);
        r.text = SamuraiOSMessenger.Loc(choice.GetText());
        r.quest = choice.IsQuestImportant();
        ArrayPush(replies, r);
      }
    }
  }

  // Send `pick`, one of `replies`: the others are dropped, exactly as the game's messenger
  // does it (MessengerDialogViewController.ActivateReply; port: D.reply). The answer then
  // comes the way it does in the game: the journal schedules it.
  public static func Reply(replies: array<ref<SamuraiOSReply>>, pick: ref<SamuraiOSReply>) -> Bool {
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) || !IsDefined(pick) || !IsDefined(pick.entry) { return false; }
    for r in replies {
      if r.hash != pick.hash && IsDefined(r.entry) {
        journal.SetEntryVisited(r.entry, true);
        journal.ChangeEntryStateByHash(Cast<Uint32>(r.hash), gameJournalEntryState.Inactive, JournalNotifyOption.Notify);
      }
    }
    journal.SetEntryVisited(pick.entry, true);
    journal.ChangeEntryStateByHash(Cast<Uint32>(pick.hash), gameJournalEntryState.Succeeded, JournalNotifyOption.Notify);
    return true;
  }

  // The oldest message not read yet (an index into `messages`), or -1: where a thread opens
  // (2026-12-15). Read before MarkRead, which marks them all.
  public static func FirstUnread(messages: array<ref<SamuraiOSMessage>>) -> Int32 {
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return -1; }
    let i = 0;
    while i < ArraySize(messages) {
      let e = messages[i].entry;
      if IsDefined(e) && !journal.IsEntryVisited(e) { return i; }
      i += 1;
    }
    return -1;
  }

  // Opening a thread marks its messages read, as the game's messenger does (port: D.markRead).
  public static func MarkRead(messages: array<ref<SamuraiOSMessage>>) -> Int32 {
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return 0; }
    let marked = 0;
    for m in messages {
      let e = m.entry;
      if IsDefined(e) && !journal.IsEntryVisited(e) {
        journal.SetEntryVisited(e, true);
        marked += 1;
      }
    }
    return marked;
  }
}

public class SamuraiOSMessagesApp extends SamuraiOSSplitApp {
  private let m_threads: array<ref<SamuraiOSThread>>;
  private let m_selected: ref<SamuraiOSThread>;
  private let m_messages: array<ref<SamuraiOSMessage>>;
  private let m_replies: array<ref<SamuraiOSReply>>;
  private let m_showRead: Bool;
  // Both halves scroll by touch (2026-12-16; Scroll.reds): the thread list ("messages-threads",
  // ListPane; until then it was paged) and the conversation ("messages", TextPane; its place -1 =
  // where it opens).
  private let m_firstUnread: Int32;  // the oldest message unread when the thread was opened; -1 = none

  private let m_pendingHash: Int32;  // a contact to open at (from Phone's MESSAGES); 0 = none
  private let m_pageToSelected: Bool;   // scroll the thread list to the selected thread (once)

  public func Id() -> String { return "messages"; }
  public func Title() -> String { return "MESSAGES"; }
  public func Letter() -> String { return "M"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's chat bubble (map-pin icons, as the VR port's menu uses for messages).
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    image.SetTexturePart(n"talk");
    return true;
  }
  // Measured off the texture (alpha > 40), as the VR port's menu measured it.
  public func IconCell() -> Vector2 { return new Vector2(64.0, 64.0); }
  public func IconBox() -> Vector4 { return new Vector4(5.0, 7.0, 59.0, 58.0); }
  public func IconCentre() -> Vector2 { return new Vector2(30.4, 27.2); }   // its ink's centre (2026-12-16)

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    // Opening Messages answers the notice.
    this.m_notify = "";
    this.CheckUnread();
    this.m_notify = "";   // CheckUnread may have raised it again for the unread being opened now
    this.m_seenUnread = this.m_unreadTotal;
    this.Remember();
    SamuraiOSLog.Info("messages: " + ToString(ArraySize(this.m_threads)) + " thread(s) listed");
  }

  public func Target(target: String) -> Void {
    this.m_pendingHash = StringToInt(target, 0);
  }

  public func OnClose() -> Void {
    this.m_selected = null;
    ArrayClear(this.m_messages);
    ArrayClear(this.m_replies);
    this.ListPane().Clear();
    this.ListPane().SetStart(0.0);
    this.TextPane().Clear();
    this.TextPane().SetStart(-1.0);
    this.m_firstUnread = -1;
  }

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    this.m_shell = shell;
    let was = -1;   // the open thread's place in the list so far
    if IsDefined(this.m_selected) {
      let k = 0;
      while k < ArraySize(this.m_threads) {
        if this.m_threads[k].Same(this.m_selected) { was = k; }
        k += 1;
      }
    }
    this.m_threads = SamuraiOSMessenger.Threads(this.m_showRead);
    // Opened at a contact (Phone's MESSAGES): its newest thread, read ones included.
    if this.m_pendingHash != 0 {
      let want = this.m_pendingHash;
      this.m_pendingHash = 0;
      let best: ref<SamuraiOSThread>;
      for t in SamuraiOSMessenger.Threads(true) {
        if t.hash == want && (!IsDefined(best) || t.at > best.at) { best = t; }
      }
      if IsDefined(best) {
        this.Open(best);
        // The list was read before it was opened just now: again, for its new place among the read
        // ones (with SHOW READ off it would drop out: it stays where it is), and no count on it.
        if this.m_showRead { this.m_threads = SamuraiOSMessenger.Threads(true); }
        for t in this.m_threads { if t.Same(best) { t.unread = 0; } }
        this.m_pageToSelected = true;   // the thread list scrolls to show it
      }
    }
    // The open thread stays listed, in its place, even once read and answered (it would drop out
    // with SHOW READ off), until another is opened. Read afresh, so its count and REPLY go: the
    // copy from before it was opened still had them (the user's find, 2026-12-23).
    if IsDefined(this.m_selected) {
      let found = false;
      for t in this.m_threads { if t.Same(this.m_selected) { found = true; } }
      if !found {
        let open = this.m_selected;
        for t in SamuraiOSMessenger.Threads(true) {
          if t.Same(open) { this.m_selected = t; }
        }
        if was >= 0 && was < ArraySize(this.m_threads) {
          ArrayInsert(this.m_threads, was, this.m_selected);
        } else {
          ArrayPush(this.m_threads, this.m_selected);
        }
      }
    }

    let m = shell.Metrics();
    let area = shell.AppArea();
    let pad = m.U(60.0);
    let leftW = area.X * SamuraiOSMetrics.ListShare();   // the conversation takes the rest
    let rightX = pad * 2.0 + leftW;
    let rightW = area.X - rightX - pad;
    let top = pad;
    let height = area.Y - 2.0 * pad;

    this.BuildThreads(screen, shell, pad, top, leftW, height);
    this.BuildConversation(screen, shell, rightX, top, rightW, height);
  }

  // A column: the design system's panel, in the label red. Drawn first, behind its contents.
  private final func Brackets(screen: ref<inkCanvas>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let box = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(box, x, y);
  }

  private final func Label(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, text: String, x: Float, y: Float) -> Void {
    let t = SamuraiOSStyle.Text(screen, text, shell.Metrics().Font(70.0), SamuraiOSStyle.Label());
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
  }

  // ---- left: the threads

  private final func BuildThreads(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    this.Brackets(screen, x, y, w, h);
    let inner = m.U(40.0);
    let unread = 0;
    for t in this.m_threads { unread += t.unread; }
    this.Label(screen, shell, "THREADS // " + ToString(unread) + " UNREAD", x + inner, y + inner);

    let gap = m.U(24.0);
    let listTop = y + inner + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(30.0);   // under the label
    // Its buttons 50% taller than until 2026-12-18 (hard to hit): T(225) - U(60) each.
    let footH = m.T(225.0) - m.U(20.0);   // the SHOW READ row and the scroll arrows (holds its text)
    let viewH = y + h - inner - footH - listTop;   // where the rows are seen, down to the footer
    let rowW = w - 2.0 * inner;
    let count = ArraySize(this.m_threads);
    // A row is as tall as its name needs (ThreadRowH): where each one starts, and its height.
    let tops: array<Float>;
    let heights: array<Float>;
    let contentH = 0.0;
    for t in this.m_threads {
      let rh = SamuraiOSMessagesApp.ThreadRowH(m, t, rowW);
      ArrayPush(tops, contentH);
      ArrayPush(heights, rh);
      contentH += rh + gap;
    }
    contentH -= gap;
    this.ListPane().Clear();

    let more = false;   // the list is longer than the view: the arrows are shown
    if count == 0 {
      let none = SamuraiOSStyle.Text(screen, this.m_showRead ? "No messages" : "No unread messages", m.Font(80.0), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.TopLeft);
      none.SetMargin(inkMargin(x + inner, listTop, 0.0, 0.0));
    } else {
      // ALL THE THREADS in a scroller (2026-12-16; Scroll.reds): every row is drawn, the frame
      // shows a window of it, and a finger (or the arrows) moves it. Until then a page of rows
      // was drawn and the arrows redrew the screen at the next page. The frame reaches half the
      // margin past the rows on the right, so its bar sits beside them rather than on them.
      let scroller = SamuraiOSScroller.Make(screen, "messages-threads", x + inner, listTop, rowW + inner / 2.0, viewH, contentH);
      this.ListPane().Hold("messages-threads", scroller);
      let into = scroller.content;
      if IsDefined(into) {
        let i = 0;
        while i < count {
          this.ThreadRow(into, shell, i, 0.0, tops[i], rowW, heights[i]);
          i += 1;
        }
      }
      if this.m_pageToSelected {
        // Opened at a contact: scrolled just as far as it takes to show its thread.
        this.m_pageToSelected = false;
        let k = 0;
        while k < count {
          if this.m_threads[k].Same(this.m_selected) { this.ListPane().Reveal(tops[k], heights[k], viewH); }
          k += 1;
        }
      }
      this.ListPane().Apply();
      more = scroller.MaxOffset() > 0.5;
    }

    // Footer: the scroll arrows (when the list is longer than the view) and SHOW / HIDE READ.
    let footY = y + h - inner - footH + m.U(20.0);
    let toggleW = w - 2.0 * inner;
    if more {
      toggleW -= 2.0 * (SamuraiOSSplitApp.ListArrowW(m) + m.U(20.0));
      this.ListArrows(screen, shell, x, w, inner, footY, footH - m.U(40.0));
    }
    let toggleX = x + (w - toggleW) / 2.0;
    this.SmallButton(screen, shell, "samuraios/messages/showread", this.m_showRead ? "[ HIDE READ ]" : "[ SHOW READ ]",
      toggleX, footY, toggleW, footH - m.U(40.0), true);
  }


  // ---- a thread's row (2026-12-23, the user's pick of several sketches): a small picture with the
  // unread count on its corner, the name in full beside it, on two lines when one is too short, and
  // under it the message with REPLY (waiting for V) or the time at its right end. Until then the
  // picture and the room kept for "REPLY" took half the row, and most names were cut.

  private static func PictureSize(m: ref<SamuraiOSMetrics>) -> Float { return m.U(150.0); }   // at every text size
  private static func ThreadTextX(m: ref<SamuraiOSMetrics>) -> Float {
    return m.U(60.0) + SamuraiOSMessagesApp.PictureSize(m);
  }

  private static func ThreadName(m: ref<SamuraiOSMetrics>, t: ref<SamuraiOSThread>, w: Float) -> array<String> {
    let font = m.Font(100.0);
    let mark = t.quest ? "  !" : "";   // kept with the last word
    let room = w - SamuraiOSMessagesApp.ThreadTextX(m) - m.U(30.0) - SamuraiOSTextWidth.Width(mark, font);
    let lines = SamuraiOSListText.TwoLines(t.name, font, room);
    let last = ArraySize(lines) - 1;
    lines[last] = lines[last] + mark;
    return lines;
  }

  private static func ThreadInkH(m: ref<SamuraiOSMetrics>, lines: Int32) -> Float {
    return SamuraiOSListText.InkH(lines, m.Font(100.0), 1, m.Font(75.0));
  }

  private static func ThreadRowH(m: ref<SamuraiOSMetrics>, t: ref<SamuraiOSThread>, w: Float) -> Float {
    let lines = SamuraiOSMessagesApp.ThreadName(m, t, w);
    return SamuraiOSStyle.Snap(MaxF(SamuraiOSMessagesApp.ThreadInkH(m, ArraySize(lines)) + m.T(54.0),
      SamuraiOSMessagesApp.PictureSize(m) + m.U(50.0)));
  }

  private final func ThreadRow(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, index: Int32, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let t = this.m_threads[index];
    let selected = t.Same(this.m_selected);
    let row = SamuraiOSUi.Row(shell, screen, "samuraios/messages/thread/" + ToString(index), w, h);
    SamuraiOSUi.Place(row, x, y);
    // Read and not waiting for a reply: dimmed, as the phone dims them.
    if t.unread == 0 && !t.canReply && !selected { row.SetOpacity(0.6); }

    SamuraiOSUi.RowEdge(row, h, t.quest ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.FaintEdge());
    // The open conversation: the design system's selected look (yellow outline).
    if selected { SamuraiOSUi.RowSelected(row, w, h); }

    let nameFont = m.Font(100.0);
    let smallFont = m.Font(75.0);
    let lines = SamuraiOSMessagesApp.ThreadName(m, t, w);
    let inkH = SamuraiOSMessagesApp.ThreadInkH(m, ArraySize(lines));
    let top = SamuraiOSListText.Top(h, inkH, nameFont);

    // The picture, or the initials, level with the name's first line.
    let av = SamuraiOSMessagesApp.PictureSize(m);
    let ax = m.U(30.0);
    let ay = SamuraiOSStyle.Snap(MinF((h - inkH) / 2.0, (h - av) / 2.0));
    let pic = new inkImage();
    pic.SetAnchor(inkEAnchor.TopLeft);
    pic.SetMargin(inkMargin(ax, ay, 0.0, 0.0));
    pic.SetSize(av, av);
    pic.SetFitToContent(false);
    pic.SetInteractive(false);
    pic.Reparent(row);
    if t.hasAvatar {
      pic.SetAtlasResource(t.atlas);
      pic.SetTexturePart(t.part);
    } else {
      pic.SetVisible(false);
      // Below the middle: clear of the count on the corner.
      let ini = SamuraiOSStyle.Text(row, SamuraiOSPhone.Initials(t.name), RoundF(m.U(80.0)), SamuraiOSStyle.Accent());
      ini.SetAnchor(inkEAnchor.TopLeft);
      ini.SetAnchorPoint(0.5, 0.5);
      ini.SetMargin(inkMargin(ax + av / 2.0, ay + av * 0.66, 0.0, 0.0));
    }

    // The unread count, dark on red, over the picture's top right corner. One size at every text
    // size, as the picture: grown with the text it covered the face.
    if t.unread > 0 {
      let count = ToString(Min(t.unread, 99));
      let countFont = RoundF(m.U(70.0));
      let badgeH = SamuraiOSStyle.Snap(m.U(76.0));
      let badgeW = SamuraiOSStyle.Snap(MaxF(badgeH, SamuraiOSTextWidth.Width(count, countFont) + m.U(36.0)));
      let badgeX = ax + av + m.U(15.0) - badgeW;   // half into the gap before the name
      let badgeY = ay - m.U(15.0);
      this.Tag(row, badgeX, badgeY, badgeW, badgeH, count, countFont, SamuraiOSStyle.Label());
    }

    let textX = SamuraiOSMessagesApp.ThreadTextX(m);
    let textW = w - textX - m.U(30.0);
    let pitch = SamuraiOSListText.LinePitch() * Cast<Float>(nameFont);
    let i = 0;
    while i < ArraySize(lines) {
      let name = SamuraiOSStyle.OneLine(row, lines[i], nameFont, t.quest ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent(), textW);
      name.SetAnchor(inkEAnchor.TopLeft);
      name.SetMargin(inkMargin(textX, top + Cast<Float>(i) * pitch, 0.0, 0.0));
      i += 1;
    }

    // Under it, at the right: REPLY (waiting for V, read or not) as a solid tag, else the time.
    let under = top + Cast<Float>(ArraySize(lines)) * pitch;
    let middle = under + SamuraiOSListText.InkMiddle() * Cast<Float>(smallFont);
    let rightFont = m.Font(70.0);
    let rightW = 0.0;
    if t.canReply {
      rightW = SamuraiOSStyle.Snap(SamuraiOSTextWidth.Width("REPLY", rightFont) + m.U(40.0));
      let tagH = SamuraiOSStyle.Snap(m.T(76.0));
      this.Tag(row, w - m.U(30.0) - rightW, middle - tagH / 2.0, rightW, tagH, "REPLY", rightFont, SamuraiOSStyle.Accent());
    } else {
      if StrLen(t.time) > 0 {
        rightW = SamuraiOSTextWidth.Width(t.time, rightFont);
        let time = SamuraiOSStyle.Text(row, t.time, rightFont, SamuraiOSStyle.Dim());
        time.SetAnchor(inkEAnchor.TopRight);
        time.SetAnchorPoint(1.0, 0.5);
        time.SetMargin(inkMargin(0.0, middle, m.U(30.0), 0.0));
      }
    }
    let prev = SamuraiOSStyle.OneLine(row, t.preview, smallFont, SamuraiOSStyle.Dim(), textW - (rightW > 0.0 ? rightW + m.U(30.0) : 0.0));
    prev.SetAnchor(inkEAnchor.TopLeft);
    prev.SetMargin(inkMargin(textX, under, 0.0, 0.0));
  }

  // A solid box with dark text in its middle, at x, y in the row.
  private final func Tag(row: ref<inkCanvas>, x: Float, y: Float, w: Float, h: Float, text: String, font: Int32, colour: HDRColor) -> Void {
    let box = new inkRectangle();
    box.SetAnchor(inkEAnchor.TopLeft);
    box.SetMargin(inkMargin(x, y, 0.0, 0.0));
    box.SetSize(w, h);
    box.SetTintColor(colour);
    box.SetInteractive(false);
    box.Reparent(row);
    let label = SamuraiOSStyle.Text(row, text, font, SamuraiOSStyle.Background());
    label.SetAnchor(inkEAnchor.TopLeft);
    label.SetAnchorPoint(0.5, 0.5);
    label.SetMargin(inkMargin(x + w / 2.0, y + h / 2.0, 0.0, 0.0));
  }

  // ---- right: the conversation

  private final func BuildConversation(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    this.Brackets(screen, x, y, w, h);
    let inner = m.U(40.0);
    if !IsDefined(this.m_selected) {
      let hint = SamuraiOSStyle.Text(screen, "Select a thread", m.Font(90.0), SamuraiOSStyle.Dim());
      hint.SetAnchor(inkEAnchor.TopLeft);
      hint.SetAnchorPoint(0.5, 0.5);   // centred, whatever its size
      hint.SetMargin(inkMargin(x + w / 2.0, y + h / 2.0, 0.0, 0.0));
      return;
    }
    // The title row: the label and CALL, three scroll buttons wide and tall enough to tap.
    // Live only when the game's own phone would call this contact now; plain cyan, with a
    // yellow "!" for a quest contact (as the Phone app's CALL).
    let scrollW = m.U(220.0);   // big enough to hit reliably
    let titleH = m.T(220.0);   // holds CALL
    let callW = scrollW * 3.0;
    let callLive = this.m_selected.callable && SamuraiOSPhone.CallingEnabled();
    // The design system's primary button; disabled (35%, not pressable) when not live.
    let call = SamuraiOSUi.Primary(shell, screen, "samuraios/messages/call", callW, titleH, SamuraiOSStyle.Accent());
    SamuraiOSUi.Place(call, x + w - inner - callW, y + inner);
    SamuraiOSUi.SetEnabled(call, callLive);
    let bang = SamuraiOSUi.CallLabel(call, m.Font(110.0));
    bang.SetVisible(this.m_selected.quest);
    this.Label(screen, shell, StrUpper(this.m_selected.name) + " // CONVERSATION", x + inner,
      y + inner + (titleH - SamuraiOSMetrics.LineH(m.Font(70.0))) / 2.0);

    // The replies, pinned at the bottom, one tap target each.
    let font = m.Font(100.0);   // the conversation and its replies
    let lineH = SamuraiOSMetrics.LineH(font);
    let replyRow = lineH + m.U(110.0);   // tall enough to tap reliably
    let replyGap = m.U(28.0);
    let replyHead = m.T(110.0);          // the divider and the "REPLY" label above the replies
    let convTop = y + inner + titleH + m.U(30.0);
    let replies = Cast<Float>(ArraySize(this.m_replies));
    let repliesH = 0.0;
    if ArraySize(this.m_replies) > 0 {
      // The conversation keeps at least three lines: at the larger text sizes many replies
      // get slimmer rows (still a line and some padding to tap) rather than push it away.
      let room = y + h - inner - convTop - 3.0 * lineH;
      let fullH = replyHead + replies * (replyRow + replyGap);
      if fullH > room { replyRow = MaxF(lineH + m.U(30.0), (room - replyHead) / replies - replyGap); }
      repliesH = replyHead + replies * (replyRow + replyGap);
    }
    let convBottom = y + h - inner - repliesH;
    let msgW = w - 2.0 * inner - scrollW - m.U(30.0);
    this.DrawMessages(screen, shell, x + inner, convTop, msgW, convBottom - convTop, font, lineH);

    // The scroll buttons, at the conversation's right edge (smaller when it is short).
    let sx = x + w - inner - scrollW;
    let sh = MaxF(MinF(m.U(260.0), (convBottom - convTop - m.U(40.0)) / 2.0), m.U(60.0));
    this.TextArrows(screen, shell, sx, convTop, convBottom - sh - m.U(20.0), scrollW, sh);

    if ArraySize(this.m_replies) > 0 {
      this.BuildReplies(screen, shell, x + inner, convBottom, w - 2.0 * inner, replyHead, replyRow, replyGap, font);
    }
  }

  // The replies, from y down: a line and "REPLY" (`head` tall), then a row each, `rowH` tall.
  private final func BuildReplies(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float,
    head: Float, rowH: Float, gap: Float, font: Int32) -> Void {
    let m = shell.Metrics();
    let divider = new inkRectangle();
    divider.SetAnchor(inkEAnchor.TopLeft);
    divider.SetMargin(inkMargin(x, y + m.U(10.0), 0.0, 0.0));
    divider.SetSize(w, MaxF(m.BorderThickness(), 1.0));
    divider.SetTintColor(SamuraiOSStyle.Label());
    divider.SetInteractive(false);
    divider.Reparent(screen);
    this.Label(screen, shell, "REPLY", x, y + m.U(25.0));
    let ry = y + head;
    for r in this.m_replies {
      let colour = r.quest ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent();
      // A shell button: tapped, it flashes and sends this reply. Named by the reply itself, not its
      // number: the replies may have changed in the moment between the tap and the press.
      let row = SamuraiOSUi.Row(shell, screen, "samuraios/messages/reply/" + ToString(r.hash), w, rowH);
      SamuraiOSUi.Place(row, x, ry);
      SamuraiOSUi.RowEdge(row, rowH, colour);
      // A long one a little smaller: the column is narrower than it was until 2026-12-23, and what
      // fitted then still does.
      let textW = w - m.U(60.0);
      let size = font;
      while size > m.Font(86.0) && SamuraiOSTextWidth.Width(r.text, size) > textW * 0.97 { size -= 1; }
      let t = SamuraiOSStyle.OneLine(row, r.text, size, colour, textW);
      t.SetAnchor(inkEAnchor.CenterLeft);
      t.SetAnchorPoint(0.0, 0.5);
      t.SetMargin(inkMargin(m.U(40.0), 0.0, 0.0, 0.0));
      ry += rowH + gap;
    }
  }

  // V's own lines: the design system's one green.
  public static func Green() -> HDRColor { return SamuraiOSStyle.Green(); }

  // ---- the conversation
  //
  // The conversation is a stack of blocks in a scroller (Scroll.reds), each message its name
  // tag, its text, a picture, then a gap; the scroller clips it to the area, a finger drags it
  // (and it glides on), and the up / down buttons jump to its ends. It opens
  // at the newest, or at the oldest unread. A message's text is one block the game wraps itself
  // (2026-12-17, Scroll.reds THE STACK): until then each message was broken into lines here by
  // our own measure, and a line it thought would fit could come out wider and be cut with
  // "(...)". Its height is the game's, read once laid out; the stack then settles.


  private final func DrawMessages(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float,
    font: Int32, lineH: Float) -> Void {
    let m = shell.Metrics();
    this.TextPane().Clear();
    if ArraySize(this.m_messages) == 0 { return; }
    let textW = w * 0.8;
    let lineW = textW - m.U(40.0);   // a message's text width (the game wraps it there)
    let imageH = MinF(h * 0.45, m.U(500.0));
    let tagH = lineH * 0.75;
    let gapH = lineH * 0.4;

    // THE WHOLE CONVERSATION in a scroller (2026-12-16; Scroll.reds): every message is drawn, the
    // frame shows a window of it, and a finger (or the arrows) moves it. Until then only the
    // rows in view were drawn and the arrows redrew the screen a few rows further on.
    let scroller = SamuraiOSScroller.Make(screen, "messages", x, y, w, h, 0.0);
    this.TextPane().Hold("messages", scroller);
    let into = scroller.content;
    if !IsDefined(into) { return; }

    let senderTheirs = StrUpper(this.m_selected.name);
    let bodyColour = SamuraiOSStyle.Body();
    let firstUnreadBlock = -1;   // the oldest unread message's name tag, in the stack
    let i = 0;
    while i < ArraySize(this.m_messages) {
      let msg = this.m_messages[i];
      let colour = msg.quest ? SamuraiOSStyle.Highlight() : (msg.player ? SamuraiOSMessagesApp.Green() : SamuraiOSStyle.Accent());
      let left = msg.player ? w - textW : m.U(30.0);
      let edgeX = msg.player ? w - m.U(8.0) : 0.0;   // the edge beside the message: theirs left, V's right
      let hasText = StrLen(msg.text) > 0;
      if i == this.m_firstUnread { firstUnreadBlock = scroller.BlockCount(); }
      // The name tag (red for theirs, green for V's), on V's side for V.
      let tag = SamuraiOSStyle.Text(into, msg.player ? "V" : senderTheirs, m.Font(68.0), msg.player ? SamuraiOSMessagesApp.Green() : SamuraiOSStyle.Label());
      if msg.player {
        tag.SetHorizontalAlignment(textHorizontalAlignment.Right);
        tag.SetFitToContent(false);
        tag.SetSize(textW - m.U(30.0), tagH);
      }
      scroller.Add(tag, left, tagH, (hasText || msg.hasImage) ? 0.0 : gapH);
      if hasText {
        let textColour = msg.player ? SamuraiOSMessagesApp.Green() : (msg.quest ? SamuraiOSStyle.Highlight() : bodyColour);
        let box = scroller.AddText(msg.text, font, textColour, left, lineW, msg.hasImage ? 0.0 : gapH, msg.player);
        SamuraiOSMessagesApp.Edge(box, edgeX - left, colour);
      }
      if msg.hasImage {
        // A canvas the width of the conversation, so the edge sits where the text's does.
        let picBox = new inkCanvas();
        picBox.SetSize(w, imageH + lineH * 0.3);
        picBox.SetInteractive(false);
        picBox.Reparent(into);
        SamuraiOSMessagesApp.Edge(picBox, edgeX, colour);
        let pic = new inkImage();
        pic.SetAnchor(inkEAnchor.TopLeft);
        pic.SetMargin(inkMargin(left, lineH * 0.15, 0.0, 0.0));
        pic.SetSize(imageH * 1.6, imageH);
        pic.SetFitToContent(false);
        pic.SetInteractive(false);
        pic.SetAtlasResource(msg.atlas);
        pic.SetTexturePart(msg.part);
        pic.Reparent(picBox);
        scroller.Add(picBox, 0.0, imageH + lineH * 0.3, gapH);
      }
      i += 1;
    }
    scroller.Listen(this);

    // Where a thread opens (2026-12-15): at its oldest unread message, that message's name tag
    // at the top, so a notification's thread doesn't have to be scrolled back up to where the
    // new messages start. With nothing unread, or the unread all in the newest view anyway: the
    // newest view (the bottom), as before; the scroller keeps it there while the texts' real
    // heights arrive (KeepAt), until it is scrolled. After that, wherever it was scrolled to.
    if this.TextPane().Offset() < 0.0 {
      SamuraiOSLog.Info("messages: conversation laid out for scrolling: " + ToString(ArraySize(this.m_messages)) + " messages, "
        + ToString(scroller.BlockCount()) + " blocks, about " + FloatToStringPrec(scroller.MaxOffset() + h, 0) + " tall in a "
        + FloatToStringPrec(h, 0) + " view");
      if firstUnreadBlock >= 0 { scroller.KeepAtBlock(firstUnreadBlock); } else { scroller.KeepAtEnd(); }
      this.TextPane().Changed();   // (not Apply: it would end the KeepAt)
    } else {
      this.TextPane().Apply();
    }
  }

  // A thin line down the side of a message's block, `x` from the block's left (it may lie
  // outside the block), as tall as the block: it follows the text's real height.
  private static func Edge(box: ref<inkCanvas>, x: Float, colour: HDRColor) -> Void {
    let edge = new inkRectangle();
    edge.SetAnchor(inkEAnchor.LeftFillVerticaly);
    edge.SetMargin(inkMargin(x, 0.0, 0.0, 0.0));
    edge.SetSize(SamuraiOSStyle.Pixel(), 0.0);
    edge.SetTintColor(colour);
    edge.SetInteractive(false);
    edge.Reparent(box);
  }

  // The texts' real heights arrived (Scroll.reds THE STACK): the arrows and the kept position follow.
  public func OnScrollerChanged(zone: String) -> Void {
    if Equals(zone, "messages") { this.TextPane().Changed(); }
  }


  // ---- keeping it current
  //
  // While Messages is on screen, once a second (every other shell watch tick): a short
  // signature of what is shown - each thread's unread count and reply state, the open
  // thread's message and reply counts. When it changes (an answer arrived, a new thread),
  // the open thread is read again (its new messages marked read, as the game does while a
  // thread is open) and the screen redrawn; a new message there opens it at the oldest unread.

  private let m_sig: String;
  private let m_watchTicks: Int32;

  private final func Signature() -> String {
    let sig = "";
    for t in SamuraiOSMessenger.Threads(this.m_showRead) {
      sig += ToString(t.hash) + ":" + ToString(t.unread) + ":" + ToString(t.canReply) + "|";
    }
    if IsDefined(this.m_selected) {
      let msgs: array<ref<SamuraiOSMessage>>;
      let reps: array<ref<SamuraiOSReply>>;
      SamuraiOSMessenger.Read(this.m_selected, msgs, reps);
      sig += "#" + ToString(ArraySize(msgs)) + "/" + ToString(ArraySize(reps));
      sig += SamuraiOSPhone.CallingEnabled() ? "+call" : "-call";   // CALL goes live / grey
    }
    return sig;
  }

  // ---- new-message notices (on every screen)
  //
  // Every two seconds, wherever SamuraiOS is: the unread total (the home tile's badge) and
  // whether a message arrived since Messages was last opened (the status strip's
  // "NEW MESSAGE // NAME", which goes once Messages is opened). Unread messages from before
  // the load are not "new"; those stamped after it are (by the game time of the load, the
  // shell registry's LoadedAt, 2026-12-05; until then a text in the seconds between the load
  // and the tablet's first time out gave no notice). What was seen is kept
  // in the shell registry between tablet opens (2026-12-05; until then each new screen took
  // the unread count as seen, so a text that came while the tablet was away gave no notice).

  private let m_unreadTotal: Int32;
  private let m_seenUnread: Int32;     // the unread total when Messages was last opened
  private let m_baselineSet: Bool;
  private let m_notify: String;        // who the newest unread message is from ("" = no notice)
  private let m_notifyHash: Int32;     // ... their conversation (SamuraiOSThread.hash)

  public func StatusText() -> String {
    if StrLen(this.m_notify) == 0 { return ""; }
    // Only while it is on the notification shade, not seen there yet (cleared, opened: gone here too).
    let notices = SamuraiOSNotices.Get();
    if this.m_notifyHash != 0 && IsDefined(notices) && !notices.UnseenFor("messages", ToString(this.m_notifyHash)) { return ""; }
    return "NEW MESSAGE // " + StrUpper(this.m_notify);
  }
  // The notice opens Messages at that conversation (Target, as Phone's MESSAGES does).
  public func StatusItem() -> String {
    if StrLen(this.m_notify) == 0 || this.m_notifyHash == 0 { return ""; }
    return ToString(this.m_notifyHash);
  }
  public func StatusPriority() -> Int32 { return 50; }   // a call (100) wins
  public func TileBadge() -> String {
    if this.m_unreadTotal <= 0 { return ""; }
    return ToString(Min(this.m_unreadTotal, 99));
  }

  private final func CheckUnread() -> Void {
    let registry = SamuraiOSShellRegistry.Get();
    // The first look since this load: texts newer than the load are new (see LoadedAt).
    let firstAfterLoad = !this.m_baselineSet && (!IsDefined(registry) || StrLen(registry.Kept("messages.seen")) == 0);
    let loadedAt = (firstAfterLoad && IsDefined(registry)) ? registry.LoadedAt() : -1.0;
    let total = 0;
    let sinceLoad = 0;
    let newestAt = -1.0;
    let newestName = "";
    let newestHash = 0;
    let threads = SamuraiOSMessenger.Threads(false);
    for t in threads {
      total += t.unread;
      if t.unread > 0 && t.at > newestAt { newestAt = t.at; newestName = t.name; newestHash = t.hash; }
      if t.unread > 0 && loadedAt >= 0.0 && t.at > loadedAt { sinceLoad += t.unread; }
    }
    this.m_unreadTotal = total;
    if !this.m_baselineSet {
      this.m_baselineSet = true;
      if firstAfterLoad {
        // Unread texts from before the save stay quiet; those since the load are new.
        this.m_seenUnread = total - sinceLoad;
        if sinceLoad > 0 {
          SamuraiOSLog.Info("messages: " + ToString(sinceLoad) + " unread since the load (game time "
            + ToString(RoundF(loadedAt)) + ")");
        }
      } else {
        // An earlier screen this session: carry on from what it had seen.
        this.m_seenUnread = StringToInt(registry.Kept("messages.seen"), total);
        this.m_notify = registry.Kept("messages.notify");
        this.m_notifyHash = StringToInt(registry.Kept("messages.notifyHash"), 0);
      }
    }
    if total > this.m_seenUnread && StrLen(newestName) > 0 {
      if NotEquals(this.m_notify, newestName) { SamuraiOSLog.Info("messages: new message from '" + newestName + "'"); }
      this.m_notify = newestName;
      this.m_notifyHash = newestHash;
    }
    if total < this.m_seenUnread { this.m_seenUnread = total; }   // read elsewhere (the game's phone)
    this.SyncNotices(threads);
    this.Remember();
  }

  // THE SHADE'S TEXTS (2026-12-18; Notices.reds): every unread text, each with the game's own time
  // for it (GetEntryTimestamp), so a text that came while the tablet was away shows when it came;
  // those read since (here, or on the game's phone) taken back out. Read again only when the unread
  // conversations change.
  private final func SyncNotices(threads: array<ref<SamuraiOSThread>>) -> Void {
    let notices = SamuraiOSNotices.Get();
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(notices) || !IsDefined(journal) { return; }
    let sig = "";
    for t in threads { if t.unread > 0 { sig += ToString(t.hash) + ":" + ToString(t.unread) + ";"; } }
    if Equals(sig, notices.textSig) { return; }
    notices.textSig = sig;
    let keep: array<String>;
    for t in threads {
      if t.unread > 0 {
        let messages: array<ref<SamuraiOSMessage>>;
        let replies: array<ref<SamuraiOSReply>>;
        SamuraiOSMessenger.Read(t, messages, replies);
        for msg in messages {
          let e = msg.entry;
          if IsDefined(e) && !msg.player && !journal.IsEntryVisited(e) {
            let key = "text:" + ToString(journal.GetEntryHash(e));
            ArrayPush(keep, key);
            let preview = StrLen(msg.text) > 0 ? msg.text : (msg.hasImage ? "[picture]" : "");
            notices.Post(SamuraiOSNotice.Make(key, "text", t.name, preview, journal.GetEntryTimestamp(e), "messages", ToString(t.hash)));
          }
        }
      }
    }
    notices.KeepOnly("text", keep);
  }

  // What was seen and the notice, for the next screen (see the shell registry's Keep).
  private final func Remember() -> Void {
    let registry = SamuraiOSShellRegistry.Get();
    if !IsDefined(registry) { return; }
    registry.Keep("messages.seen", ToString(this.m_seenUnread));
    registry.Keep("messages.notify", this.m_notify);
    registry.Keep("messages.notifyHash", ToString(this.m_notifyHash));
  }

  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    this.m_watchTicks += 1;
    // Every 2 s, from the first tick on a new screen (so a text that came while the tablet was
    // away shows at once); Email scans a tick later.
    if this.m_watchTicks % 4 == 1 { this.CheckUnread(); }
    if !Equals(shell.CurrentId(), this.Id()) { this.m_sig = ""; return; }
    // On Messages itself, everything that arrives is being seen: no notice for it.
    if StrLen(this.m_notify) > 0 || this.m_unreadTotal > this.m_seenUnread {
      this.m_notify = "";
      if this.m_unreadTotal > this.m_seenUnread { this.m_seenUnread = this.m_unreadTotal; }
      this.Remember();
    }
    if this.m_watchTicks % 2 != 0 { return; }
    let sig = this.Signature();
    if StrLen(this.m_sig) == 0 { this.m_sig = sig; return; }   // first look after opening
    if Equals(sig, this.m_sig) { return; }
    this.m_sig = sig;
    if IsDefined(this.m_selected) {
      let before = ArraySize(this.m_messages);
      let keepOffset = this.TextPane().Offset();
      this.Open(this.m_selected);
      if ArraySize(this.m_messages) == before { this.TextPane().SetStart(keepOffset); }   // nothing new here: stay where you were
    }
    SamuraiOSLog.Info("messages: something changed - redrawn");
    this.Rebuild();
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let prefix = "thread/";
    if StrBeginsWith(action, prefix) {
      let index = StringToInt(StrAfterFirst(action, prefix));
      if index < 0 || index >= ArraySize(this.m_threads) { return; }
      this.Open(this.m_threads[index]);
      this.Rebuild();
      return;
    }
    let replyPrefix = "reply/";
    if StrBeginsWith(action, replyPrefix) {
      let pick: ref<SamuraiOSReply>;
      for r in this.m_replies { if Equals(ToString(r.hash), StrAfterFirst(action, replyPrefix)) { pick = r; } }
      if !IsDefined(pick) || !IsDefined(this.m_selected) { return; }
      if SamuraiOSMessenger.Reply(this.m_replies, pick) {
        SamuraiOSLog.Info("messages: replied '" + pick.text + "' to '" + this.m_selected.name + "'");
      }
      // Read the thread again: the sent reply is now V's message, the options are gone.
      this.Open(this.m_selected);
      this.Rebuild();
      return;
    }
    if Equals(action, "call") {
      // The same request as the Phone app's CALL; the call view opens itself when it starts.
      if !IsDefined(this.m_selected) { return; }
      let c = new SamuraiOSContact();
      c.name = this.m_selected.name;
      c.id = this.m_selected.contactId;
      c.hash = this.m_selected.hash;
      c.callable = this.m_selected.callable;
      SamuraiOSPhone.CallLogged(c, "messages");
      this.Rebuild();
      return;
    }
    if Equals(action, "showread") {
      this.m_showRead = !this.m_showRead;
      this.ListPane().SetStart(0.0);   // another list: from its top
      this.Rebuild();
      return;
    }
    this.ScrollPress(action);
  }

  // Opens a thread: reads it, and marks its messages read, as the game does on opening one.
  private final func Open(t: ref<SamuraiOSThread>) -> Void {
    this.m_selected = t;
    ArrayClear(this.m_messages);
    ArrayClear(this.m_replies);
    SamuraiOSMessenger.Read(t, this.m_messages, this.m_replies);
    this.TextPane().SetStart(-1.0);
    this.m_firstUnread = SamuraiOSMessenger.FirstUnread(this.m_messages);
    let marked = SamuraiOSMessenger.MarkRead(this.m_messages);
    SamuraiOSLog.Info("messages: opened '" + t.name + "': " + ToString(ArraySize(this.m_messages)) + " message(s), "
      + ToString(ArraySize(this.m_replies)) + " reply option(s), " + ToString(marked) + " marked read"
      + (this.m_firstUnread >= 0 ? ", opens at message " + ToString(this.m_firstUnread + 1) + " (the oldest unread)" : ""));
    this.m_sig = this.Signature();   // what opening it changed is about to be drawn: Watch needn't draw it again
  }
}
