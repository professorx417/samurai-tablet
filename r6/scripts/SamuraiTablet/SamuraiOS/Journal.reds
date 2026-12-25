// SamuraiOS Journal: V's jobs and the shards V has collected, on the tablet (2026-12-16).
//
//   tabs    JOBS | SHARDS at the top, the open one outlined in the selection colour.
//   JOBS    left (2026-12-23, after the game's own quest log, the user's pick of two sketches):
//           tabs, an icon and a count each: ALL | MAIN (main and side jobs) | GIGS (fixers' gigs, NCPD,
//           cyberpsychos, apartments, deliveries) | DONE; vehicle jobs are under ALL only, as in
//           the game. The tracked job on top, outlined and tagged in yellow, then the nearest or
//           the newest first (the SORT button; remembered in the settings). Each row: the name in
//           full, the distance, NEW until it is opened, and under it what to do next.
//           right: the open job: TRACK / UNTRACK, its description (dragged by a finger, or moved
//           with up / down), and under it, pinned, its active objectives; a tap tracks one, or
//           untracks the tracked one. The left list scrolls by touch too (2026-12-16).
//   SHARDS  left: a menu of the game's own categories, each with "k NEW // n" (2026-12-16, the
//           user's design), NEW on top while anything is unread (every unread shard, newest
//           first); a tap lists that category, "< CATEGORIES" (the row, or the tablet's back
//           button) returns to the menu. right: the open shard's text, dragged by a finger or
//           moved with up / down, or on the menu a summary. The first read happens in the game when one is slotted;
//           this is reading them again, as the game's DATABASE does.
//
// THE DATA IS THE GAME'S OWN JOURNAL, call for call:
//   jobs         JournalManager.GetQuests (active; finished = succeeded + failed), as the quest log
//                (questLogGameController.OnJournalReady), grouped by JournalQuest.GetType as its
//                GetDisplayedCategory groups them
//   objectives   the quest's phases' children that are Active JournalQuestObjectives (as the MAP's list)
//   distance     GetDistanceToNearestMappin over those, the smallest above 0 (QuestListItemData)
//   description  QuestLogUtils.GetDescriptions, each different text once (QuestDetailsPanelController)
//   tracking     as questLogGameController.OnRequestChangeTrackedObjective: TrackEntry / UntrackEntry,
//                never for a finished job. The HUD tracker and the map pins follow the journal by
//                themselves: no event is needed.
//   shards       GetOnscreens (active, fallback group "others"), as CodexUtils.GetShardsDataArray,
//                with the category names of its GetLocalizedTag
//   NEW          !IsEntryVisited; opening a job or a shard marks it visited (SetEntryVisited), as
//                the game's quest log and DATABASE do

module SamuraiOS.Journal
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.Messages.*
import SamuraiOS.Crimes.*      // a job tracked, or taken to the MAP, ends following a crime there
import SamuraiOS.TextWidth.*   // the font's real letter widths, for line breaks (2026-12-16)

public class SamuraiOSJob extends IScriptable {
  public let questEntry: wref<JournalQuest>;
  public let hash: Int32;
  public let title: String;
  public let kind: Int32;       // by its type: 1 main, 2 gig, 3 other
  public let icon: CName;       // its type's icon in the game's map-pin sheet; n"None" = it has none
  public let group: Int32;      // 0 tracked, 1-3 its kind, 4 finished
  public let distance: Float;   // metres to its nearest objective's marker; 0 = none
  public let step: String;      // what to do next: the tracked objective, or its first active one
  public let rank: Int32;       // its place in the list, the lowest first
  public let isNew: Bool;
}

public class SamuraiOSShard extends IScriptable {
  public let entry: wref<JournalOnscreen>;
  public let hash: Int32;
  public let title: String;
  public let category: String;  // localized
  public let tag: String;       // the category's tag (GetOnscreens' group)
  public let isNew: Bool;
  public let at: Float;         // when V got it (game seconds)
}

// A line of the SHARDS menu: one of the game's categories and its counts.
public class SamuraiOSShardCategory extends IScriptable {
  public let tag: String;
  public let name: String;
  public let total: Int32;
  public let unread: Int32;
}

// One row of the left list: kind 1 a job / shard (index: its place in the list),
// 2 a SHARDS menu line (index: its category; -1 NEW), 3 the "< CATEGORIES" row.
public class SamuraiOSJournalRow extends IScriptable {
  public let kind: Int32;
  public let index: Int32;
}

public abstract class SamuraiOSJournal extends IScriptable {
  // The game calls GetLocalizedText on every journal string, keys like "UI-Shards-Notes"
  // included (Messenger.Loc only translates "LocKey#..."). A string it doesn't know comes back
  // empty: then the string itself.
  // Line breaks: the game's texts hold them as the two characters \ and n (2026-12-16: an
  // archived conversation shard reads "you've seen Gaspar?\nTIM BRENT: ..." in onscreens.json;
  // the game's ink text turns them into breaks itself). They become real breaks here, so our
  // own line counting (titles, rows, the estimate of a text's height) sees them too.
  public static func Loc(text: String) -> String {
    let t = GetLocalizedText(text);
    if StrLen(t) == 0 { t = text; }
    return StrReplaceAll(t, "\\n", "\n");
  }

  // The icon the quest log gives a job of this type (GetDisplayedCategory and
  // QuestTypeIconUtils.GetIcon; all in mappin_icons, 64 x 64 cells). Vehicle jobs have none there.
  public static func TypeIcon(questType: gameJournalQuestType) -> CName {
    switch questType {
      case gameJournalQuestType.MainQuest: return n"quest";
      case gameJournalQuestType.SideQuest: return n"minor_quest";
      case gameJournalQuestType.MinorQuest: return n"minor_quest";
      case gameJournalQuestType.CourierSideQuest: return n"minor_quest";
      case gameJournalQuestType.StreetStory: return n"gigs";
      case gameJournalQuestType.CyberPsycho: return n"hunt_for_psycho";
      case gameJournalQuestType.Contract: return n"map_bounty";
      case gameJournalQuestType.ApartmentQuest: return n"apartment_to_buy";
      case gameJournalQuestType.CourierQuest: return n"courier";
    }
    return n"None";
  }

  // The quest log's groups (questLogGameController.GetDisplayedCategory): MAIN is its main and
  // side jobs, GIGS its gig, NCPD, cyberpsycho, apartment and courier filters; the rest (vehicle
  // jobs) it shows under ALL only.
  public static func Kind(questType: gameJournalQuestType) -> Int32 {
    switch questType {
      case gameJournalQuestType.MainQuest:
      case gameJournalQuestType.SideQuest:
      case gameJournalQuestType.MinorQuest:
      case gameJournalQuestType.CourierSideQuest:
        return 1;
      case gameJournalQuestType.StreetStory:
      case gameJournalQuestType.CyberPsycho:
      case gameJournalQuestType.Contract:
      case gameJournalQuestType.ApartmentQuest:
      case gameJournalQuestType.CourierQuest:
        return 2;
    }
    return 3;
  }

  // What the game calls a job of this type (its map's names for them), for the label over an open
  // job, here and on the MAP.
  public static func TypeName(questType: gameJournalQuestType) -> String {
    switch questType {
      case gameJournalQuestType.MainQuest: return "MAIN JOB";
      case gameJournalQuestType.SideQuest: return "SIDE JOB";
      case gameJournalQuestType.MinorQuest: return "SIDE JOB";
      case gameJournalQuestType.CourierSideQuest: return "SIDE JOB";
      case gameJournalQuestType.StreetStory: return "GIG";
      case gameJournalQuestType.CyberPsycho: return "CYBERPSYCHO";
      case gameJournalQuestType.Contract: return "NCPD";
      case gameJournalQuestType.ApartmentQuest: return "APARTMENT";
      case gameJournalQuestType.CourierQuest: return "COURIER";
      case gameJournalQuestType.VehicleQuest: return "VEHICLE";
    }
    return "JOB";
  }

  public static func IsFinished(journal: ref<JournalManager>, questEntry: wref<JournalQuest>) -> Bool {
    let state = journal.GetEntryState(questEntry);
    return Equals(state, gameJournalEntryState.Succeeded) || Equals(state, gameJournalEntryState.Failed);
  }

  // The quest the tracked entry belongs to (the quest log's GetTopQuestEntry walks up from the
  // entry's parent, so it is given the objective, never the quest), or 0.
  public static func TrackedQuestHash(journal: ref<JournalManager>) -> Int32 {
    let tracked = journal.GetTrackedEntry();
    if !IsDefined(tracked) { return 0; }
    let questEntry = questLogGameController.GetTopQuestEntry(journal, tracked);
    return IsDefined(questEntry) ? journal.GetEntryHash(questEntry) : 0;
  }

  // The active jobs, in the game's own order (the app ranks them).
  public static func Jobs() -> array<ref<SamuraiOSJob>> {
    let out: array<ref<SamuraiOSJob>>;
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return out; }
    let trackedHash = SamuraiOSJournal.TrackedQuestHash(journal);
    let context: JournalRequestContext;
    context.stateFilter.active = true;
    let entries: array<wref<JournalEntry>>;
    journal.GetQuests(context, entries);
    for e in entries {
      let job = SamuraiOSJournal.MakeJob(journal, e as JournalQuest);
      if IsDefined(job) {
        job.group = job.hash == trackedHash ? 0 : job.kind;
        let objectives = SamuraiOSJournal.Objectives(journal, job.questEntry);
        job.distance = SamuraiOSJournal.Nearest(journal, objectives);
        job.step = SamuraiOSJournal.StepText(journal, job.group == 0, objectives);
        ArrayPush(out, job);
      }
    }
    return out;
  }

  // What to do next: the tracked objective on the tracked job, else the first, the one its TRACK
  // JOB button tracks.
  // Never "let x = a ? b : null" with a wref, as this was at first (2026-12-23, a crash): redscript
  // 0.5.32 writes a ref's null there, which lets go of what the wref held before as if it owned it.
  // In a loop that is the last round's value, and the game's own journal entries were freed.
  private static func StepText(journal: ref<JournalManager>, isTracked: Bool, objectives: array<wref<JournalQuestObjective>>) -> String {
    if isTracked {
      let tracked = journal.GetTrackedEntry() as JournalQuestObjective;
      if IsDefined(tracked) { return StrReplaceAll(SamuraiOSJournal.ObjectiveText(journal, tracked), "\n", " "); }
    }
    if ArraySize(objectives) == 0 { return ""; }
    return StrReplaceAll(SamuraiOSJournal.ObjectiveText(journal, objectives[0]), "\n", " ");
  }

  // The finished ones: succeeded and failed.
  public static func FinishedEntries(journal: ref<JournalManager>) -> array<wref<JournalEntry>> {
    let context: JournalRequestContext;
    let done: array<wref<JournalEntry>>;
    let failed: array<wref<JournalEntry>>;
    context.stateFilter = QuestLogUtils.GetSuccessFilter();
    journal.GetQuests(context, done);
    context.stateFilter = QuestLogUtils.GetFailedFilter();
    journal.GetQuests(context, failed);
    for e in failed { ArrayPush(done, e); }
    return done;
  }

  // As jobs, the newest first by the quest entry's own date (when it finished, by the look of it;
  // not checked).
  public static func Finished(journal: ref<JournalManager>, entries: array<wref<JournalEntry>>) -> array<ref<SamuraiOSJob>> {
    let out: array<ref<SamuraiOSJob>>;
    for e in entries {
      let job = SamuraiOSJournal.MakeJob(journal, e as JournalQuest);
      if IsDefined(job) {
        job.group = 4;
        job.rank = -GameTime.GetSeconds(journal.GetEntryTimestamp(e));
        ArrayPush(out, job);
      }
    }
    return SamuraiOSJournal.ByRank(out);
  }

  // When a job last changed: the newest date of anything under it, as the game's own Newest
  // (QuestListItemData's m_lastUpdateTimestamp).
  public static func LastUpdate(journal: ref<JournalManager>, questEntry: wref<JournalQuest>) -> Int32 {
    let newest = 0;
    let entries: array<wref<JournalEntry>>;
    QuestLogUtils.UnpackRecursive(journal, questEntry, entries);
    for e in entries { newest = Max(newest, GameTime.GetSeconds(journal.GetEntryTimestamp(e))); }
    return newest;
  }

  // Sorted by rank, the lowest first; equal ones keep their order.
  public static func ByRank(jobs: array<ref<SamuraiOSJob>>) -> array<ref<SamuraiOSJob>> {
    let out: array<ref<SamuraiOSJob>>;
    for job in jobs {
      ArrayPush(out, job);
      let j = ArraySize(out) - 2;
      while j >= 0 && out[j].rank > job.rank { out[j + 1] = out[j]; j -= 1; }
      out[j + 1] = job;
    }
    return out;
  }

  private static func MakeJob(journal: ref<JournalManager>, questEntry: wref<JournalQuest>) -> ref<SamuraiOSJob> {
    if !IsDefined(questEntry) { return null; }
    let job = new SamuraiOSJob();
    job.questEntry = questEntry;
    job.hash = journal.GetEntryHash(questEntry);
    job.title = SamuraiOSJournal.Loc(questEntry.GetTitle(journal));
    job.kind = SamuraiOSJournal.Kind(questEntry.GetType());
    job.icon = SamuraiOSJournal.TypeIcon(questEntry.GetType());
    job.isNew = !journal.IsEntryVisited(questEntry);
    return job;
  }

  // The quest's active objectives: quest -> phases -> objectives (the MAP's walk, Minimap.reds).
  public static func Objectives(journal: ref<JournalManager>, questEntry: wref<JournalQuest>) -> array<wref<JournalQuestObjective>> {
    let out: array<wref<JournalQuestObjective>>;
    if !IsDefined(questEntry) { return out; }
    let filter: JournalRequestStateFilter;
    filter.active = true;
    let phases: array<wref<JournalEntry>>;
    journal.GetChildren(questEntry, filter, phases);
    for p in phases {
      let children: array<wref<JournalEntry>>;
      journal.GetChildren(p, filter, children);
      for e in children {
        let objective = e as JournalQuestObjective;
        if IsDefined(objective) && Equals(journal.GetEntryState(objective), gameJournalEntryState.Active) {
          ArrayPush(out, objective);
        }
      }
    }
    return out;
  }

  // An objective as the quest log writes it (QuestDetailsObjectiveController): " 2/5" with a
  // counter, the game's word for optional after an optional one.
  public static func ObjectiveText(journal: ref<JournalManager>, objective: wref<JournalQuestObjective>) -> String {
    let text = SamuraiOSJournal.Loc(objective.GetDescription());
    let total = journal.GetObjectiveTotalCounter(objective);
    if total > 0 { text += " " + ToString(journal.GetObjectiveCurrentCounter(objective)) + "/" + ToString(total); }
    if journal.GetIsObjectiveOptional(objective) {
      let optional = GetLocalizedText("UI-ScriptExports-Optional0");
      text += " (" + StrUpper(StrLen(optional) > 0 ? optional : "optional") + ")";
    }
    return text;
  }

  // Metres to the nearest marker of any of a quest's active objectives; 0 = none.
  public static func Nearest(journal: ref<JournalManager>, objectives: array<wref<JournalQuestObjective>>) -> Float {
    let best = 0.0;
    for objective in objectives {
      let d = journal.GetDistanceToNearestMappin(objective, QuestLogUtils.GetDefaultFilter());
      if d > 0.0 && (best <= 0.0 || d < best) { best = d; }
    }
    return best;
  }

  // "350 M" below a kilometre, "1.2 KM" above (one decimal by hand, as the MAP: ToString of a
  // Float prints six); "" for none.
  public static func DistanceText(d: Float) -> String {
    if d <= 0.0 { return ""; }
    if d < 1000.0 { return ToString(RoundF(d)) + " M"; }
    let tenths = RoundF(d / 100.0);
    return ToString(tenths / 10) + "." + ToString(tenths % 10) + " KM";
  }

  // The quest's description: each different text once, in order. The game joins them with a
  // space (its "\\n" line is a no-op); here each starts a paragraph of its own.
  public static func Description(journal: ref<JournalManager>, questEntry: wref<JournalQuest>) -> String {
    let seen: array<String>;
    let text = "";
    if !IsDefined(questEntry) { return text; }
    for d in QuestLogUtils.GetDescriptions(journal, questEntry) {
      if IsDefined(d) {
        let s = SamuraiOSJournal.Loc(d.GetDescription());
        if StrLen(s) > 0 && !ArrayContains(seen, s) {
          ArrayPush(seen, s);
          text = StrLen(text) > 0 ? text + "\n\n" + s : s;
        }
      }
    }
    return text;
  }

  // The shards, category by category in the game's order; inside a category the unread first,
  // then the newest (sorted within categories, so every category stays under one heading).
  // Encrypted shards are not in GetOnscreens (the DATABASE lists them by another way, from the
  // inventory, until they are cracked): left out on purpose, there is no text to read yet.
  public static func Shards() -> array<ref<SamuraiOSShard>> {
    let out: array<ref<SamuraiOSShard>>;
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return out; }
    let context: JournalRequestContext;
    context.stateFilter.active = true;
    let groups: array<ref<JournalOnscreensStructuredGroup>>;
    journal.GetOnscreens(context, groups, n"others");
    for g in groups {
      if IsDefined(g) {
        let category = SamuraiOSJournal.Category(g.GetTag());
        let first = ArraySize(out);
        for e in g.GetEntries() {
          if IsDefined(e) {
            let s = new SamuraiOSShard();
            s.entry = e;
            s.hash = journal.GetEntryHash(e);
            s.title = SamuraiOSJournal.Loc(e.GetTitle());
            s.category = category;
            s.tag = NameToString(g.GetTag());
            s.isNew = !journal.IsEntryVisited(e);
            s.at = Cast<Float>(GameTime.GetSeconds(journal.GetEntryTimestamp(e)));
            ArrayPush(out, s);
            let j = ArraySize(out) - 2;
            while j >= first && SamuraiOSJournal.Before(s, out[j]) { out[j + 1] = out[j]; j -= 1; }
            out[j + 1] = s;
          }
        }
      }
    }
    return out;
  }

  private static func Before(a: ref<SamuraiOSShard>, b: ref<SamuraiOSShard>) -> Bool {
    if NotEquals(a.isNew, b.isNew) { return a.isNew; }
    return a.at > b.at;
  }

  // The category's name, the table of CodexUtils.GetLocalizedTag.
  public static func Category(tag: CName) -> String {
    let key = "UI-Shards-Others";
    switch tag {
      case n"literature_fiction": key = "UI-Shards-LiteratureFiction"; break;
      case n"night_city_people": key = "UI-Shards-NightCityPeople"; break;
      case n"world": key = "UI-Shards-World"; break;
      case n"technology": key = "UI-Shards-Technology"; break;
      case n"notes": key = "UI-Shards-Notes"; break;
      case n"articles": key = "UI-Shards-Articles"; break;
      case n"leaflets": key = "UI-Shards-Leaflets"; break;
      case n"cyberpsycho": key = "LocKey#31788"; break;
      case n"religion_philosophy": key = "UI-Shards-ReligionPhilosophy"; break;
      case n"poetry": key = "UI-Shards-Poetry"; break;
    }
    return SamuraiOSJournal.Loc(key);
  }
}

public class SamuraiOSJournalApp extends SamuraiOSSplitApp {
  private let m_shardsTab: Bool;
  private let m_jobs: array<ref<SamuraiOSJob>>;
  private let m_shards: array<ref<SamuraiOSShard>>;
  private let m_rows: array<ref<SamuraiOSJournalRow>>;
  private let m_job: ref<SamuraiOSJob>;          // the open job, found again by its hash each build
  private let m_shard: ref<SamuraiOSShard>;
  private let m_jobHash: Int32;                  // 0 = none
  private let m_shardHash: Int32;
  private let m_picked: Bool;                    // the tracked job was opened on this visit
  private let m_objectives: array<wref<JournalQuestObjective>>;   // the open job's active ones
  private let m_objectiveTexts: array<String>;
  private let m_trackedHash: Int32;              // the tracked entry; 0 = none
  private let m_filter: Int32;                   // the JOBS list's tab: 0 ALL, 1 MAIN, 2 GIGS, 3 DONE
  private let m_counts: array<Int32>;            // each tab's count
  private let m_order: array<Int32>;             // the active jobs' hashes as last sorted
  private let m_sorted: Bool;                    // false: sort them again at the next build
  // Touch scrolling (2026-12-16; Scroll.reds): the left list and the open job's or shard's text
  // are drawn in full in scrollers that a finger drags (until then the list was paged and the
  // text drawn from a first line, and every arrow redrew the screen): "journal-list" (ListPane)
  // and "journal-text" (TextPane). A redraw keeps each one's place; the list's -1 means where it
  // opens: with the open job in view.
  // SHARDS (2026-12-16): the menu and the open category.
  private let m_all: array<ref<SamuraiOSShard>>;            // every shard, by category
  private let m_categories: array<ref<SamuraiOSShardCategory>>;
  private let m_total: Int32;
  private let m_unread: Int32;
  private let m_category: String;      // the open category's tag; "" = the menu, "#new" = NEW
  private let m_categoryName: String;
  private let m_newSet: array<Int32>;  // the shards unread when NEW was entered: they stay in it


  public func Id() -> String { return "journal"; }
  public func Title() -> String { return "JOURNAL"; }
  public func Letter() -> String { return "J"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's journal glyph: the quest log's ALL filter (QuestTypeIconUtils.GetIcon names
    // the part "journal_all"; the atlas is the map-pin icons, as the VR port's menu uses it).
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    image.SetTexturePart(n"journal_all");
    return true;
  }
  // Measured off the texture (alpha > 40), as the VR port's menu measured it (its GLYPH "load").
  public func IconCell() -> Vector2 { return new Vector2(64.0, 64.0); }
  public func IconBox() -> Vector4 { return new Vector4(8.0, 10.0, 56.0, 52.0); }
  public func IconCentre() -> Vector2 { return new Vector2(31.7, 33.0); }   // its ink's centre (2026-12-16)

  // (The shell builds the screen first, then calls this: the lists are read.)
  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    this.LogCounts("opened on");
  }

  // Opened at something by another app (Core.reds OpenAppAt). "tracked": the JOBS tab, on the
  // tracked job, as a fresh open shows it (the MAP app's JOURNAL button, 2026-12-18).
  public func Target(target: String) -> Void {
    if !Equals(target, "tracked") { return; }
    this.m_shardsTab = false;
    this.m_filter = 0;
    this.m_sorted = false;
    this.m_jobHash = 0;
    this.m_picked = false;
    this.ListPane().SetStart(-1.0);
    this.TextPane().SetStart(0.0);
  }

  private final func LogCounts(what: String) -> Void {
    SamuraiOSLog.Info("journal: " + what + (this.m_shardsTab ? " SHARDS, " + ToString(this.m_total) + " shard(s)"
      : " JOBS, " + ToString(ArraySize(this.m_jobs)) + " job(s)") + " listed");
  }

  // Closed: next time it opens on the tracked job again, or on the SHARDS menu, nothing else
  // open, and JOBS is back on ALL, where the tracked job is. Switching tabs keeps the open category.
  // The list opens with the open job in view, the text at its top (2026-12-16).
  public func OnClose() -> Void {
    this.m_filter = 0;
    this.m_sorted = false;
    this.m_jobHash = 0;
    this.m_shardHash = 0;
    this.m_picked = false;
    this.ListPane().Clear();
    this.ListPane().SetStart(-1.0);
    this.TextPane().Clear();
    this.TextPane().SetStart(0.0);
    this.m_category = "";
    ArrayClear(this.m_newSet);
  }

  // The tablet's top button is always HOME (2026-12-16, the user: inside a category it said
  // "< CATEGORIES"; the way back to the SHARDS menu is the list's own "< CATEGORIES" row).
  // So no BackLabel / OnBack here: the shell's defaults.

  private final func InCategory() -> Bool { return this.m_shardsTab && StrLen(this.m_category) > 0; }

  private final func LeaveCategory() -> Void {
    this.m_category = "";
    ArrayClear(this.m_newSet);
    this.ListPane().SetStart(0.0);
    SamuraiOSLog.Info("journal: shards - categories");
    this.Rebuild();
  }

  // Opens a SHARDS menu line: a category (index into m_categories) or NEW (-1), which keeps the
  // shards unread right now, so one read inside NEW stays there until NEW is left.
  private final func EnterCategory(index: Int32) -> Void {
    let total = 0;
    let unread = 0;
    if index < 0 {
      ArrayClear(this.m_newSet);
      for s in this.m_all { if s.isNew { ArrayPush(this.m_newSet, s.hash); } }
      this.m_category = "#new";
      this.m_categoryName = "NEW";
      total = ArraySize(this.m_newSet);
      unread = total;
    } else {
      if index >= ArraySize(this.m_categories) { return; }
      let c = this.m_categories[index];
      this.m_category = c.tag;
      this.m_categoryName = c.name;
      total = c.total;
      unread = c.unread;
    }
    this.ListPane().SetStart(0.0);
    SamuraiOSLog.Info("journal: shards - category '" + this.m_categoryName + "' (" + ToString(total) + ", " + ToString(unread) + " new)");
    this.Rebuild();
  }


  // ---- the data

  // Reads the open page's list again, finds the open job or shard by its hash and lays out the
  // left list's rows.
  private final func Load() -> Void {
    let journal = SamuraiOSMessenger.Journal();
    ArrayClear(this.m_rows);
    ArrayClear(this.m_objectives);
    ArrayClear(this.m_objectiveTexts);
    let before = this.m_job;
    this.m_job = null;
    this.m_shard = null;
    if this.m_shardsTab {
      this.LoadShards();
      return;
    }
    ArrayClear(this.m_jobs);
    this.m_counts = [0, 0, 0, 0];
    if !IsDefined(journal) { return; }
    let active = this.Sorted(journal, SamuraiOSJournal.Jobs());
    // Opening the app shows the tracked job, opened like a tap (the game tracks a new job by
    // itself, so it is often still NEW).
    for job in active {
      if job.group == 0 && this.m_jobHash == 0 && !this.m_picked { this.OpenJob(job, " (the tracked one)"); }
    }
    this.m_picked = true;
    let done = SamuraiOSJournal.FinishedEntries(journal);
    this.m_counts[0] = ArraySize(active);
    this.m_counts[3] = ArraySize(done);
    for job in active {
      if job.kind < 3 { this.m_counts[job.kind] += 1; }
      if job.hash == this.m_jobHash { this.m_job = job; }
      if this.m_filter == 0 || this.m_filter == job.kind { ArrayPush(this.m_jobs, job); }
    }
    // (Kind 3, OTHER, has no tab of its own: the third tab is DONE.)
    if this.m_filter == 3 {
      this.m_jobs = SamuraiOSJournal.Finished(journal, done);
      for job in this.m_jobs { if job.hash == this.m_jobHash { this.m_job = job; } }
    }
    // The open job stays open on the right whatever the tab lists: one that is in neither list
    // is finished (opened under DONE, or finished while open).
    if !IsDefined(this.m_job) && IsDefined(before) && before.hash == this.m_jobHash && IsDefined(before.questEntry) {
      before.group = 4;
      this.m_job = before;
    }
    let i = 0;
    while i < ArraySize(this.m_jobs) { this.AddRow(1, i); i += 1; }
    let tracked = journal.GetTrackedEntry();
    this.m_trackedHash = IsDefined(tracked) ? journal.GetEntryHash(tracked) : 0;
    if IsDefined(this.m_job) {
      this.m_objectives = SamuraiOSJournal.Objectives(journal, this.m_job.questEntry);
      for o in this.m_objectives { ArrayPush(this.m_objectiveTexts, SamuraiOSJournal.ObjectiveText(journal, o)); }
    }
  }

  // The active jobs as listed: the tracked one, then the nearest first (those without a marker
  // last) or the newest first. Sorted when the list is opened, or its tab or sorting changes, and
  // the order kept until then: every tap redraws the list, and the rows would trade places under
  // the finger as V travels. A job that came in since is put under the tracked one.
  private final func Sorted(journal: ref<JournalManager>, jobs: array<ref<SamuraiOSJob>>) -> array<ref<SamuraiOSJob>> {
    let newest = SamuraiOSPrefs.JobsByNewest();
    for job in jobs {
      if this.m_sorted {
        job.rank = -1;   // not there yet
        let i = 0;
        while i < ArraySize(this.m_order) { if this.m_order[i] == job.hash { job.rank = i; } i += 1; }
      } else {
        if newest { job.rank = -SamuraiOSJournal.LastUpdate(journal, job.questEntry); }
        else { job.rank = job.distance > 0.0 ? RoundF(job.distance) : 2000000000; }
      }
      if job.group == 0 { job.rank = -2000000000; }
    }
    let out = SamuraiOSJournal.ByRank(jobs);
    ArrayClear(this.m_order);
    for job in out { ArrayPush(this.m_order, job.hash); }
    return out;
  }

  // Opens a job: visited, as the quest log marks a quest it shows (QuestListItemData.SetVisited).
  private final func OpenJob(job: ref<SamuraiOSJob>, why: String) -> Void {
    if job.hash != this.m_jobHash { this.TextPane().SetStart(0.0); }
    this.m_jobHash = job.hash;
    let journal = SamuraiOSMessenger.Journal();
    let marked = IsDefined(journal) && IsDefined(job.questEntry) && !journal.IsEntryVisited(job.questEntry);
    if marked { journal.SetEntryVisited(job.questEntry, true); job.isNew = false; }
    SamuraiOSLog.Info("journal: opened job '" + job.title + "'" + why + (marked ? " - marked seen" : ""));
  }

  // SHARDS: every shard, the menu's categories in the game's group order with their counts, and
  // the list: the menu (NEW on top while anything is unread), or the open category's shards
  // under a "< CATEGORIES" row. A category keeps the game's sorting (unread first, then newest);
  // NEW is newest first only, so a shard read inside it stays where it was.
  private final func LoadShards() -> Void {
    this.m_all = SamuraiOSJournal.Shards();
    ArrayClear(this.m_categories);
    ArrayClear(this.m_shards);
    this.m_total = ArraySize(this.m_all);
    this.m_unread = 0;
    let found = Equals(this.m_category, "#new");
    for s in this.m_all {
      if s.hash == this.m_shardHash { this.m_shard = s; }
      if s.isNew { this.m_unread += 1; }
      let last = ArraySize(this.m_categories) - 1;
      if last < 0 || !Equals(this.m_categories[last].tag, s.tag) {
        let c = new SamuraiOSShardCategory();
        c.tag = s.tag;
        c.name = s.category;
        ArrayPush(this.m_categories, c);
        last += 1;
      }
      this.m_categories[last].total += 1;
      if s.isNew { this.m_categories[last].unread += 1; }
      if Equals(s.tag, this.m_category) {
        found = true;
        this.m_categoryName = s.category;
        ArrayPush(this.m_shards, s);
      }
      if ArrayContains(this.m_newSet, s.hash) && Equals(this.m_category, "#new") {
        ArrayPush(this.m_shards, s);
        let j = ArraySize(this.m_shards) - 2;
        while j >= 0 && this.m_shards[j].at < s.at { this.m_shards[j + 1] = this.m_shards[j]; j -= 1; }
        this.m_shards[j + 1] = s;
      }
    }
    if !found {
      // Its category is gone: the menu, from its top (on the menu itself nothing is "found").
      if StrLen(this.m_category) > 0 { this.ListPane().SetStart(0.0); }
      this.m_category = "";
      ArrayClear(this.m_newSet);
    }
    if StrLen(this.m_category) == 0 {
      if this.m_unread > 0 { this.AddRow(2, -1); }
      let i = 0;
      while i < ArraySize(this.m_categories) { this.AddRow(2, i); i += 1; }
      return;
    }
    this.AddRow(3, -1);
    let k = 0;
    while k < ArraySize(this.m_shards) { this.AddRow(1, k); k += 1; }
  }

  private final func AddRow(kind: Int32, index: Int32) -> Void {
    let r = new SamuraiOSJournalRow();
    r.kind = kind;
    r.index = index;
    ArrayPush(this.m_rows, r);
  }

  // ---- building

  // The right column (the open job or shard), x, y, width, height in the app area. The MAP's job
  // column takes the same place, so the two pages' heads and buttons line up (2026-12-19).
  public static func RightColumn(m: ref<SamuraiOSMetrics>, area: Vector2) -> Vector4 {
    let pad = m.U(60.0);
    let x = pad * 2.0 + area.X * SamuraiOSMetrics.ListShare();
    return new Vector4(x, pad, area.X - x - pad, area.Y - 2.0 * pad);
  }

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    this.m_shell = shell;
    this.Load();

    let m = shell.Metrics();
    let area = shell.AppArea();
    let pad = m.U(60.0);
    let leftW = area.X * SamuraiOSMetrics.ListShare();   // the open job or shard takes the rest
    let column = SamuraiOSJournalApp.RightColumn(m, area);

    // The tabs over the list: the open one outlined in the selection colour (as TV's LIVE / ON DEMAND).
    let tabFont = m.Font(80.0);
    let tabH = SamuraiOSStyle.Snap(MaxF(m.U(170.0), SamuraiOSMetrics.LineH(tabFont) + m.U(50.0)));
    let tabGap = m.U(30.0);
    let tabW = (leftW - tabGap) / 2.0;
    let jobs = SamuraiOSUi.LabelButton(shell, screen, "samuraios/journal/tab_jobs", "JOBS", tabFont, pad, pad, tabW, tabH);
    let shards = SamuraiOSUi.LabelButton(shell, screen, "samuraios/journal/tab_shards", "SHARDS", tabFont, pad + tabW + tabGap, pad, tabW, tabH);
    SamuraiOSUi.RowSelected(this.m_shardsTab ? shards : jobs, tabW, tabH);

    let top = pad + tabH + m.U(30.0);
    let height = area.Y - top - pad;
    this.BuildList(screen, shell, pad, top, leftW, height);
    // The open job or shard takes the full height (2026-12-16): the tabs are over the list only.
    if this.m_shardsTab { this.BuildShard(screen, shell, column.X, column.Y, column.Z, column.W); }
    else { this.BuildJob(screen, shell, column.X, column.Y, column.Z, column.W); }
    this.m_sig = this.Signature();   // what is drawn now; Watch redraws when it changes
    shell.RefreshBack();             // always "< HOME" (see the note where BackLabel used to be)
  }

  private final func Label(parent: ref<inkCompoundWidget>, m: ref<SamuraiOSMetrics>, text: String, x: Float, y: Float) -> Void {
    let t = SamuraiOSStyle.Text(parent, text, m.Font(70.0), SamuraiOSStyle.Label());
    t.SetAnchor(inkEAnchor.TopLeft);
    t.SetMargin(inkMargin(x, y, 0.0, 0.0));
  }


  private final func Hint(screen: ref<inkCanvas>, m: ref<SamuraiOSMetrics>, text: String, x: Float, y: Float, w: Float, h: Float) -> Void {
    let hint = SamuraiOSStyle.Text(screen, text, m.Font(90.0), SamuraiOSStyle.Dim());
    hint.SetAnchor(inkEAnchor.TopLeft);
    hint.SetAnchorPoint(0.5, 0.5);   // centred, whatever its size
    hint.SetMargin(inkMargin(x + w / 2.0, y + h / 2.0, 0.0, 0.0));
  }

  // ---- left: the list, drawn IN FULL in a scroller (2026-12-16; Scroll.reds): a finger drags it
  // (and it glides on), the arrows jump to its ends, nothing is redrawn.
  // Until then it was paged, and an arrow redrew the screen a page further on. The rows stay
  // ordinary buttons, so a tap still opens one (the touch code tells a tap from a drag).

  private final func BuildList(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    this.ListPane().Clear();
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);
    let inner = m.U(40.0);
    let rowW = w - 2.0 * inner;
    let count = this.m_shardsTab ? this.m_total : ArraySize(this.m_jobs);
    let topH = SamuraiOSMetrics.LineH(m.Font(70.0));
    if this.m_shardsTab {
      let label = this.InCategory() ? "SHARDS // " + StrUpper(this.m_categoryName) + " // " + ToString(ArraySize(this.m_shards))
        : "SHARDS // " + ToString(this.m_total) + " // " + ToString(this.m_unread) + " UNREAD";
      this.Label(screen, m, label, x + inner, y + inner);
    } else {
      topH = this.Filters(screen, shell, x + inner, y + inner, rowW);
    }

    let rowH = SamuraiOSStyle.Snap(m.T(170.0));   // one line of title: grows with the text size
    // A shard's row holds two lines of its name (2026-12-16: many names start alike, "Archived
    // Conversation: ...", and one line cut them all to the same words).
    // A job's row is as tall as its name and next step need (JobRowH).
    let twoLineH = SamuraiOSStyle.Snap(rowH + SamuraiOSMetrics.LineH(m.Font(90.0)));
    let gap = m.U(18.0);
    let listTop = y + inner + topH + m.U(30.0);   // under the label or the tabs
    // Its buttons 50% taller than until 2026-12-18 (hard to hit): T(225) - U(60) each.
    let footH = m.T(225.0) - m.U(20.0);   // the page arrows and SORT
    let viewH = MaxF(y + h - inner - footH - listTop, rowH);

    // Every row's place from the list's top, each its own height, with a gap between them.
    let tops: array<Float>;
    let heights: array<Float>;
    let total = 0.0;
    let n = ArraySize(this.m_rows);
    let i = 0;
    while i < n {
      let rh = rowH;
      if this.m_rows[i].kind == 1 {
        rh = this.m_shardsTab ? twoLineH : SamuraiOSJournalApp.JobRowH(m, this.m_jobs[this.m_rows[i].index], rowW);
      }
      if i > 0 { total += gap; }
      ArrayPush(tops, total);
      ArrayPush(heights, rh);
      total += rh;
      i += 1;
    }

    if count == 0 {
      let text = "No shards yet";
      if !this.m_shardsTab {
        switch this.m_filter {
          case 1: text = "No main or side jobs"; break;
          case 2: text = "No gigs"; break;
          case 3: text = "Nothing finished yet"; break;
          default: text = "No active jobs";
        }
      }
      let none = SamuraiOSStyle.Text(screen, text, m.Font(80.0), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.TopLeft);
      none.SetMargin(inkMargin(x + inner, listTop, 0.0, 0.0));
    }
    let more = false;   // longer than the view: the arrows show
    if n > 0 {
      // A little wider than the rows, into the panel's padding, so the scroller's bar on its
      // right edge doesn't lie over the rows' frames.
      let barRoom = MinF(4.0 * SamuraiOSStyle.Pixel(), inner * 0.75);
      let scroller = SamuraiOSScroller.Make(screen, "journal-list", x + inner, listTop, rowW + barRoom, viewH, total);
      let pane = this.ListPane();
      pane.Hold("journal-list", scroller);
      if pane.Offset() < 0.0 {
        // Where the list opens: the open job (on opening, the tracked one) in view, in the
        // middle when it is further down than the first view.
        pane.SetStart(0.0);
        let r = 0;
        while r < n {
          let row = this.m_rows[r];
          if row.kind == 1 {
            let openHash = this.m_shardsTab ? this.m_shardHash : this.m_jobHash;
            let rowHash = this.m_shardsTab ? this.m_shards[row.index].hash : this.m_jobs[row.index].hash;
            let open = openHash != 0 && rowHash == openHash;
            if open && tops[r] + heights[r] > viewH { pane.SetStart(tops[r] - (viewH - heights[r]) / 2.0); }
          }
          r += 1;
        }
      }
      pane.Apply();
      more = scroller.MaxOffset() > 0.5;
      let into = scroller.content;
      if IsDefined(into) {
        i = 0;
        while i < n {
          let row = this.m_rows[i];
          let ry = tops[i];   // in the scroller's content, from its top
          if row.kind == 1 && this.m_shardsTab { this.ShardRow(into, shell, row.index, 0.0, ry, rowW, heights[i]); }
          if row.kind == 1 && !this.m_shardsTab { this.JobRow(into, shell, row.index, 0.0, ry, rowW, heights[i]); }
          if row.kind == 2 && row.index < 0 {
            this.MenuRow(into, shell, "samuraios/journal/category/new", "NEW", SamuraiOSStyle.Label(), ToString(this.m_unread), "",
              0.0, ry, rowW, rowH);
          }
          if row.kind == 2 && row.index >= 0 {
            let c = this.m_categories[row.index];
            this.MenuRow(into, shell, "samuraios/journal/category/" + ToString(row.index), c.name, SamuraiOSStyle.Accent(),
              c.unread > 0 ? ToString(c.unread) + " NEW" : "", c.unread > 0 ? "// " + ToString(c.total) : ToString(c.total),
              0.0, ry, rowW, rowH);
          }
          if row.kind == 3 {
            this.MenuRow(into, shell, "samuraios/journal/categories", "< CATEGORIES", SamuraiOSStyle.Accent(), "", "",
              0.0, ry, rowW, rowH);
          }
          i += 1;
        }
      }
    }

    // Footer: the arrows (when the list is longer than the view; 2026-12-16: they scroll it, the
    // "n / N" page count went with the pages), and SORT between them (JOBS; it says how the list is
    // sorted, a tap changes it. DONE is always the newest first).
    let footY = y + h - inner - footH + m.U(20.0);
    let middleW = w - 2.0 * inner;
    if more {
      middleW -= 2.0 * (SamuraiOSSplitApp.ListArrowW(m) + m.U(20.0));
      this.ListArrows(screen, shell, x, w, inner, footY, footH - m.U(40.0));
    }
    if !this.m_shardsTab {
      let byNewest = this.m_filter == 3 || SamuraiOSPrefs.JobsByNewest();
      this.SmallButton(screen, shell, "samuraios/journal/sort", byNewest ? "SORT: NEWEST" : "SORT: NEAREST",
        x + (w - middleW) / 2.0, footY, middleW, footH - m.U(40.0), this.m_filter != 3);
      if !this.m_sorted {
        this.m_sorted = true;
        this.LogList(m, rowW, viewH, heights, gap);
      }
    }
  }

  // The JOBS list's tabs, as the game's own quest log has them (the user, 2026-12-24): its icon and
  // the count, in its colours, no words; the icons' names are on the right (TypeName). Four of one
  // width. Returns their height. (Until then words: "MAIN" was not right, it holds the side jobs too.)
  private final func Filters(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float) -> Float {
    let m = shell.Metrics();
    // QuestTypeIconUtils.GetFilterIcon's, in mappin_icons.
    let icons = [n"journal_all", n"quest_filter", n"world_activities", n"completed"];
    let colours = [SamuraiOSStyle.Accent(), SamuraiOSStyle.Highlight(), SamuraiOSStyle.Green(), SamuraiOSStyle.Label()];
    let gap = m.U(18.0);
    let tabW = (w - 3.0 * gap) / 4.0;
    let h = SamuraiOSStyle.Snap(m.U(150.0));
    let font = m.Font(80.0);
    let cell = MinF(m.T(100.0), m.U(116.0));   // stays inside the tab at every text size
    let space = m.U(22.0);
    let i = 0;
    while i < 4 {
      let count = ToString(this.m_counts[i]);
      let tab = SamuraiOSUi.Button(shell, screen, "samuraios/journal/filter/" + ToString(i), tabW, h);
      let left = x + Cast<Float>(i) * (tabW + gap);
      SamuraiOSUi.Place(tab, left, y);
      let inkX = (tabW - cell - space - SamuraiOSTextWidth.Width(count, font)) / 2.0;   // the two centred together
      let icon = SamuraiOSJournalApp.TypeImage(tab, icons[i], cell, colours[i]);
      icon.SetMargin(inkMargin(inkX, h / 2.0, 0.0, 0.0));
      let label = SamuraiOSStyle.Text(tab, count, font, colours[i]);
      label.SetAnchor(inkEAnchor.TopLeft);
      label.SetAnchorPoint(0.0, 0.5);
      label.SetMargin(inkMargin(inkX + cell + space, h / 2.0, 0.0, 0.0));
      if i == this.m_filter { SamuraiOSUi.RowSelected(tab, tabW, h); }
      i += 1;
    }
    return h;
  }

  // One of the game's quest icons (mappin_icons), placed by its left edge and its middle.
  private static func TypeImage(parent: ref<inkCanvas>, part: CName, size: Float, colour: HDRColor) -> ref<inkImage> {
    let icon = new inkImage();
    icon.SetAnchor(inkEAnchor.TopLeft);
    icon.SetAnchorPoint(0.0, 0.5);
    icon.SetSize(size, size);
    icon.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    icon.SetTexturePart(part);
    icon.SetTintColor(colour);
    icon.SetInteractive(false);
    icon.Reparent(parent);
    return icon;
  }

  // One line for the log when the list is sorted: the counts, to hold against the game's own quest
  // log, and what the layout made of it (rows that fit the first view, names and steps cut short).
  private final func LogList(m: ref<SamuraiOSMetrics>, w: Float, viewH: Float, heights: array<Float>, gap: Float) -> Void {
    let inView = 0;
    let used = 0.0;
    for h in heights { used += h; if used <= viewH { inView += 1; } used += gap; }
    let namesCut = 0;
    let stepsTwo = 0;
    let stepsCut = 0;
    let full = w - m.U(70.0);
    let nameFont = m.Font(90.0);
    for job in this.m_jobs {
      let lines = SamuraiOSJournalApp.JobName(m, job, w);
      if SamuraiOSTextWidth.Width(lines[ArraySize(lines) - 1], nameFont) > full { namesCut += 1; }
      let steps = SamuraiOSJournalApp.StepLines(m, job, w);
      if ArraySize(steps) > 1 {
        stepsTwo += 1;
        if SamuraiOSTextWidth.Width(steps[1], m.Font(70.0)) > full {
          stepsCut += 1;
          SamuraiOSLog.Info("journal: next step cut short: '" + job.step + "'");
        }
      }
    }
    SamuraiOSLog.Info("journal: list - all " + ToString(this.m_counts[0]) + ", main " + ToString(this.m_counts[1])
      + ", gigs " + ToString(this.m_counts[2]) + ", done " + ToString(this.m_counts[3]) + "; tab " + ToString(this.m_filter)
      + ", " + (SamuraiOSPrefs.JobsByNewest() ? "newest" : "nearest") + " first; " + ToString(inView) + " of "
      + ToString(ArraySize(heights)) + " in view, " + ToString(namesCut) + " name(s) and " + ToString(stepsCut) + " step(s) cut, "
      + ToString(stepsTwo) + " step(s) on two lines");
  }

  private static func EndCrime() -> Void {
    let watch = SamuraiOSCrimeWatch.Get();
    if IsDefined(watch) { watch.Unfollow("a job, in the Journal"); }
  }


  // ---- a job's row (2026-12-23): its type's icon and its name in full, beside its first line the
  // distance and NEW, and under it what to do next. JobName, JobRowH and JobRow share the sizes below; the spacing is
  // ListText.reds'.

  // The room right of a job's name: its distance with the tag's padding, and NEW.
  private static func DistanceW(m: ref<SamuraiOSMetrics>, text: String) -> Float {
    return StrLen(text) == 0 ? 0.0 : SamuraiOSTextWidth.Width(text, m.Font(70.0)) + m.U(60.0);
  }
  private static func NewW(m: ref<SamuraiOSMetrics>, isNew: Bool) -> Float {
    return isNew ? SamuraiOSTextWidth.Width("NEW", m.Font(70.0)) + m.U(40.0) : 0.0;
  }
  // The room the icon takes before the name's first line (the lines under it start at the left).
  private static func IconW(m: ref<SamuraiOSMetrics>, job: ref<SamuraiOSJob>) -> Float {
    return Equals(job.icon, n"None") ? 0.0 : m.T(100.0);
  }
  private static func JobNameW(m: ref<SamuraiOSMetrics>, job: ref<SamuraiOSJob>, w: Float) -> Float {
    return w - m.U(70.0) - SamuraiOSJournalApp.IconW(m, job) - SamuraiOSJournalApp.DistanceW(m, SamuraiOSJournal.DistanceText(job.distance))
      - SamuraiOSJournalApp.NewW(m, job.isNew);
  }

  // A job's name broken into its row's lines: the first beside the distance, the next two the whole
  // width (many names start alike, "Cyberpsycho Sighting: ...", and the end tells them apart). At
  // the normal text size two hold every name seen; the third is for LARGE and X-LARGE.
  private static func JobName(m: ref<SamuraiOSMetrics>, job: ref<SamuraiOSJob>, w: Float) -> array<String> {
    let font = m.Font(90.0);
    let lines = SamuraiOSTextWidth.Lines(job.title, font, SamuraiOSJournalApp.JobNameW(m, job, w));
    let out: array<String>;
    let rest = "";
    let i = 0;
    while i < ArraySize(lines) {
      if i == 0 { ArrayPush(out, lines[i]); } else { rest = StrLen(rest) > 0 ? rest + " " + lines[i] : lines[i]; }
      i += 1;
    }
    if ArraySize(out) == 0 { ArrayPush(out, ""); }
    if StrLen(rest) > 0 {
      for line in SamuraiOSListText.TwoLines(rest, font, w - m.U(70.0)) { ArrayPush(out, line); }
    }
    return out;
  }

  // Its next step, on a second line only when one is too short for it.
  private static func StepLines(m: ref<SamuraiOSMetrics>, job: ref<SamuraiOSJob>, w: Float) -> array<String> {
    let none: array<String>;
    if StrLen(job.step) == 0 { return none; }
    return SamuraiOSListText.TwoLines(job.step, m.Font(70.0), w - m.U(70.0));
  }

  // The height of a row's ink, from the name's capitals to the last line's foot.
  private static func JobInkH(m: ref<SamuraiOSMetrics>, lines: Int32, steps: Int32) -> Float {
    return SamuraiOSListText.InkH(lines, m.Font(90.0), steps, m.Font(70.0));
  }

  private static func JobRowH(m: ref<SamuraiOSMetrics>, job: ref<SamuraiOSJob>, w: Float) -> Float {
    let lines = SamuraiOSJournalApp.JobName(m, job, w);
    let steps = SamuraiOSJournalApp.StepLines(m, job, w);
    let ink = SamuraiOSJournalApp.JobInkH(m, ArraySize(lines), ArraySize(steps));
    return SamuraiOSStyle.Snap(MaxF(ink + m.T(54.0), m.T(150.0)));
  }

  private final func JobRow(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, index: Int32, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let job = this.m_jobs[index];
    let open = job.hash == this.m_jobHash;
    let tracked = job.group == 0;
    let action = "samuraios/journal/item/" + ToString(index);
    // THE LOOKS: yellow is the tracked job's alone (its outline, its name, a solid tag), so the open
    // job, the one on the right, has a full cyan edge instead of the selection's outline, which is
    // yellow too unless the player changed it. No fills of their own (the user, 2026-12-23: the
    // outline is enough, and a finger passing over a row took its fill away).
    let yellow = SamuraiOSStyle.Highlight();
    let row: ref<inkCanvas>;
    if tracked {
      row = shell.Button(screen, action, SamuraiOSStyle.Snap(w), SamuraiOSStyle.Snap(h));
      SamuraiOSUi.Dress(row, "primary", SamuraiOSStyle.Snap(w), SamuraiOSStyle.Snap(h), yellow);
      SamuraiOSUi.RowEdge(row, h, yellow);
    } else {
      row = SamuraiOSUi.Row(shell, screen, action, w, h);
      SamuraiOSUi.RowEdge(row, h, open ? SamuraiOSStyle.Accent() : SamuraiOSStyle.FaintEdge());
    }
    SamuraiOSUi.Place(row, x, y);

    let nameFont = m.Font(90.0);
    let pitch = SamuraiOSListText.LinePitch() * Cast<Float>(nameFont);
    let lines = SamuraiOSJournalApp.JobName(m, job, w);
    let shown = ArraySize(lines);
    let steps = SamuraiOSJournalApp.StepLines(m, job, w);
    let top = SamuraiOSListText.Top(h, SamuraiOSJournalApp.JobInkH(m, shown, ArraySize(steps)), nameFont);
    let nameW = SamuraiOSJournalApp.JobNameW(m, job, w);
    let tagY = top + SamuraiOSListText.InkMiddle() * Cast<Float>(nameFont);   // the middle of its first line
    let iconW = SamuraiOSJournalApp.IconW(m, job);
    if iconW > 0.0 {
      // Its ink is about 0.9 of the cell: from the name's left edge to a small gap before the name.
      let cell = m.T(92.0);
      let icon = SamuraiOSJournalApp.TypeImage(row, job.icon, cell, tracked ? yellow : SamuraiOSStyle.Accent());
      icon.SetMargin(inkMargin(m.U(40.0) - m.T(5.0), tagY, 0.0, 0.0));
    }
    let i = 0;
    while i < shown {
      let part = SamuraiOSStyle.OneLine(row, lines[i], nameFont, tracked ? yellow : SamuraiOSStyle.Accent(), i == 0 ? nameW : w - m.U(70.0));
      part.SetAnchor(inkEAnchor.TopLeft);
      part.SetMargin(inkMargin(m.U(40.0) + (i == 0 ? iconW : 0.0), top + Cast<Float>(i) * pitch, 0.0, 0.0));
      i += 1;
    }

    // Beside the first line, on the middle of its capitals: the distance (dark on solid yellow when
    // tracked, else dim), and NEW (red) left of it while not yet opened.
    let tagFont = m.Font(70.0);
    let distance = SamuraiOSJournal.DistanceText(job.distance);
    let distanceW = SamuraiOSJournalApp.DistanceW(m, distance);
    if StrLen(distance) > 0 {
      if tracked {
        let tag = new inkRectangle();
        tag.SetAnchor(inkEAnchor.TopRight);
        tag.SetAnchorPoint(1.0, 0.5);
        tag.SetSize(SamuraiOSStyle.Snap(distanceW - m.U(20.0)), SamuraiOSStyle.Snap(m.T(84.0)));
        tag.SetMargin(inkMargin(0.0, tagY, m.U(20.0), 0.0));
        tag.SetTintColor(yellow);
        tag.SetInteractive(false);
        tag.Reparent(row);
      }
      let d = SamuraiOSStyle.Text(row, distance, tagFont, tracked ? SamuraiOSStyle.Background() : SamuraiOSStyle.Dim());
      d.SetAnchor(inkEAnchor.TopRight);
      d.SetAnchorPoint(1.0, 0.5);
      d.SetMargin(inkMargin(0.0, tagY, m.U(40.0), 0.0));
    }
    if job.isNew {
      let tag = SamuraiOSStyle.Text(row, "NEW", tagFont, SamuraiOSStyle.Label());
      tag.SetAnchor(inkEAnchor.TopRight);
      tag.SetAnchorPoint(1.0, 0.5);
      tag.SetMargin(inkMargin(0.0, tagY, m.U(30.0) + distanceW, 0.0));
    }
    i = 0;
    while i < ArraySize(steps) {
      // In the reading colour, as the objectives on the right.
      let step = SamuraiOSStyle.OneLine(row, steps[i], tagFont, SamuraiOSStyle.Body(), w - m.U(70.0));
      step.SetAnchor(inkEAnchor.TopLeft);
      step.SetMargin(inkMargin(m.U(40.0), top + Cast<Float>(shown) * pitch
        + Cast<Float>(i) * SamuraiOSListText.LinePitch() * Cast<Float>(tagFont), 0.0, 0.0));
      i += 1;
    }
  }

  // A shard's row: its name on up to two lines, NEW beside the first until it is opened.
  private final func ShardRow(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, index: Int32, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let s = this.m_shards[index];
    let row = SamuraiOSUi.Row(shell, screen, "samuraios/journal/item/" + ToString(index), w, h);
    SamuraiOSUi.Place(row, x, y);
    SamuraiOSUi.RowEdge(row, h, SamuraiOSStyle.FaintEdge());
    if s.hash == this.m_shardHash { SamuraiOSUi.RowSelected(row, w, h); }

    let nameW = w - m.U(70.0) - (s.isNew ? m.T(140.0) : 0.0);
    let nameFont = m.Font(90.0);
    let lineH = SamuraiOSMetrics.LineH(nameFont);
    let lines = SamuraiOSListText.TwoLines(s.title, nameFont, nameW);
    let shown = ArraySize(lines);
    let top = (h - Cast<Float>(shown) * lineH) / 2.0;   // the lines centred as a block
    if s.isNew {
      let tag = SamuraiOSStyle.Text(row, "NEW", m.Font(75.0), SamuraiOSStyle.Label());
      tag.SetAnchor(inkEAnchor.TopRight);
      tag.SetAnchorPoint(1.0, 0.5);
      tag.SetMargin(inkMargin(0.0, top + lineH / 2.0, m.U(30.0), 0.0));
    }
    let i = 0;
    while i < shown {
      let part = SamuraiOSStyle.OneLine(row, lines[i], nameFont, SamuraiOSStyle.Accent(), i == 0 ? nameW : w - m.U(70.0));
      part.SetAnchor(inkEAnchor.TopLeft);
      part.SetMargin(inkMargin(m.U(40.0), top + Cast<Float>(i) * lineH, 0.0, 0.0));
      i += 1;
    }
  }

  // A SHARDS menu line (or "< CATEGORIES"): the name, and on the right `red` (the NEW count, in
  // NEW's red; its edge red too) left of `dim` (the total). Widths estimated at half the font
  // per character.
  private final func MenuRow(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, title: String, colour: HDRColor,
    red: String, dim: String, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let row = SamuraiOSUi.Row(shell, screen, name, w, h);
    SamuraiOSUi.Place(row, x, y);
    SamuraiOSUi.RowEdge(row, h, StrLen(red) > 0 ? SamuraiOSStyle.Label() : SamuraiOSStyle.FaintEdge());   // red: something unread
    let small = m.Font(75.0);
    let charW = Cast<Float>(small) * 0.5;
    let rightW = m.U(30.0);
    if StrLen(dim) > 0 {
      let d = SamuraiOSStyle.Text(row, dim, small, SamuraiOSStyle.Dim());
      d.SetAnchor(inkEAnchor.CenterRight);
      d.SetAnchorPoint(1.0, 0.5);
      d.SetMargin(inkMargin(0.0, 0.0, rightW, 0.0));
      rightW += Cast<Float>(StrLen(dim)) * charW + m.U(20.0);
    }
    if StrLen(red) > 0 {
      let r = SamuraiOSStyle.Text(row, red, small, SamuraiOSStyle.Label());
      r.SetAnchor(inkEAnchor.CenterRight);
      r.SetAnchorPoint(1.0, 0.5);
      r.SetMargin(inkMargin(0.0, 0.0, rightW, 0.0));
      rightW += Cast<Float>(StrLen(red)) * charW + m.U(20.0);
    }
    let t = SamuraiOSStyle.OneLine(row, title, m.Font(90.0), colour, w - m.U(40.0) - rightW);
    t.SetAnchor(inkEAnchor.CenterLeft);
    t.SetAnchorPoint(0.0, 0.5);
    t.SetMargin(inkMargin(m.U(40.0), 0.0, 0.0, 0.0));
  }

  // ---- right: the open job

  private final func BuildJob(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // No frame (2026-12-18, as the MAP's job column, so the two pages mirror each other).
    let inner = 0.0;   // no frame to keep clear of (2026-12-18): the column's own edges (RightColumn)
    this.TextPane().Clear();
    let job = this.m_job;
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(job) || !IsDefined(journal) {
      this.Hint(screen, m, ArraySize(this.m_jobs) > 0 ? "Select a job" : "", x, y, w, h);
      return;
    }
    let finished = SamuraiOSJournal.IsFinished(journal, job.questEntry);
    let isTracked = job.group == 0;

    // The head: its type ("SIDE JOB") and the title on the left; at the right TRACK / UNTRACK as tall as
    // both, and on the tracked job the MAP's button (its home icon, a square) right of it, where
    // the MAP has the Journal's (2026-12-18: the two pages mirror each other). Never live for a
    // finished job, nor for one with no active objective to track.
    let labelH = SamuraiOSMetrics.LineH(m.Font(70.0));
    let titleFont = m.Font(110.0);
    let headH = labelH + m.U(10.0) + SamuraiOSMetrics.LineH(titleFont);
    let trackW = m.U(660.0);
    let gap = m.U(30.0);
    let colour = isTracked ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent();
    // The MAP shows the tracked job, so its button is on the tracked job only.
    let mapW = 0.0;
    if isTracked && !finished {
      let map = SamuraiOSUi.Button(shell, screen, "samuraios/journal/map", headH, headH);
      mapW = map.GetWidth();
      SamuraiOSUi.Place(map, x + w - inner - mapW, y + inner);
      let mapApp = shell.AppFor("minimap");
      if IsDefined(mapApp) {
        // Bigger than the Journal's on the MAP: the map's icon says its whole 57 x 57 cell is
        // drawn (IconBox), but the glyph fills only part of it, and came out tiny (2026-12-19).
        SamuraiOSShell.AppIcon(map, mapApp, mapW * 0.8, mapW * 0.9, mapW * 0.9, mapW / 2.0, mapW / 2.0, mapW * 0.8);
      }
    }
    let trackX = x + w - inner - (mapW > 0.0 ? mapW + gap : 0.0) - trackW;
    let track = SamuraiOSUi.Primary(shell, screen, "samuraios/journal/track", trackW, headH, colour);
    SamuraiOSUi.Place(track, trackX, y + inner);
    SamuraiOSUi.SetEnabled(track, !finished && (isTracked || ArraySize(this.m_objectives) > 0));
    // "TRACK JOB" (its first objective), apart from each objective's own TRACK below (2026-12-16).
    let trackText = SamuraiOSStyle.Text(track, isTracked ? "UNTRACK" : "TRACK JOB", m.Font(100.0), colour);
    trackText.SetAnchor(inkEAnchor.Centered);
    trackText.SetAnchorPoint(0.5, 0.5);
    let headButtons = trackW + (mapW > 0.0 ? mapW + gap : 0.0);
    this.Label(screen, m, SamuraiOSJournal.TypeName(job.questEntry.GetType()) + (finished ? " // FINISHED" : "") + (isTracked ? " // TRACKED" : ""), x + inner, y + inner);
    // A long name takes two lines (2026-12-23), and what is under it moves down by one; the buttons
    // keep their height, so the second line, under them, has the whole width. As the MAP's.
    let titleW = w - 2.0 * inner - headButtons - m.U(30.0);
    let names = SamuraiOSListText.TwoLines(job.title, titleFont, titleW);
    let titleH = SamuraiOSMetrics.LineH(titleFont);
    let t = 0;
    while t < ArraySize(names) {
      let title = SamuraiOSStyle.OneLine(screen, names[t], titleFont, colour, t == 0 ? titleW : w - 2.0 * inner);
      title.SetAnchor(inkEAnchor.TopLeft);
      title.SetMargin(inkMargin(x + inner, y + inner + labelH + m.U(10.0) + Cast<Float>(t) * titleH, 0.0, 0.0));
      t += 1;
    }
    let dividerY = y + inner + headH + (ArraySize(names) > 1 ? titleH : 0.0) + m.U(20.0);
    SamuraiOSUi.Divider(screen, x + inner, dividerY, w - 2.0 * inner);

    // The objectives, pinned at the bottom (as Messages' replies), one tap target each. A long
    // one takes two lines; when they don't all fit that way, one line each and slimmer rows, so
    // the description keeps at least three lines (a job with more than fit shows the first ones).
    let font = m.Font(95.0);
    let lineH = SamuraiOSMetrics.LineH(font);
    let bodyTop = dividerY + m.U(30.0);
    let gap = m.U(24.0);
    let head = m.T(110.0);   // the divider and the "OBJECTIVES" label above them
    let n = ArraySize(this.m_objectives);
    // Each objective row says what a tap does (2026-12-16: tapping one tracked it, which the
    // TRACK button above didn't suggest): "TRACK" on the right, "TRACKING" on the tracked one.
    let tagFont = m.Font(70.0);
    let tagW = m.T(330.0);   // holds "TRACKING"
    let textW = w - 2.0 * inner - m.U(80.0) - tagW;
    let room = y + h - inner - bodyTop - 3.0 * lineH;
    let heights: array<Float>;
    let total = head;
    let k = 0;
    while k < n {
      let wrapped = SamuraiOSTextWidth.Lines(this.m_objectiveTexts[k], font, textW);
      let lines = ArraySize(wrapped) > 1 ? 2.0 : 1.0;
      ArrayPush(heights, lines * lineH + m.U(60.0));
      total += heights[k] + gap;
      k += 1;
    }
    let shown = n;
    if n > 0 && total > room {
      let slim = MaxF(lineH + m.U(30.0), MinF(lineH + m.U(60.0), (room - head) / Cast<Float>(n) - gap));
      shown = Clamp(FloorF((room - head) / (slim + gap)), 0, n);
      total = head;
      k = 0;
      while k < n { heights[k] = slim; if k < shown { total += slim + gap; } k += 1; }
    }
    let objTop = n > 0 ? y + h - inner - total : y + h - inner;
    this.Reader(screen, shell, SamuraiOSJournal.Description(journal, job.questEntry),
      x + inner, bodyTop, w - 2.0 * inner, objTop - bodyTop - m.U(20.0));
    if n == 0 { return; }

    SamuraiOSUi.Divider(screen, x + inner, objTop + m.U(10.0), w - 2.0 * inner);
    this.Label(screen, m, "OBJECTIVES" + (shown < n ? " // FIRST " + ToString(shown) + " OF " + ToString(n) : ""), x + inner, objTop + m.U(25.0));
    let ry = objTop + head;
    k = 0;
    while k < shown {
      let on = journal.GetEntryHash(this.m_objectives[k]) == this.m_trackedHash;
      let rowH = heights[k];
      let row = SamuraiOSUi.Row(shell, screen, "samuraios/journal/objective/" + ToString(k), w - 2.0 * inner, rowH);
      SamuraiOSUi.Place(row, x + inner, ry);
      SamuraiOSUi.SetEnabled(row, !finished);
      let tint = on ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent();
      // Colours (2026-12-16: all one cyan read as one block): the text in the reading colour, as the
      // description above; TRACK in cyan, the colour of what can be pressed; the tracked one all yellow.
      let textColour = on ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Body();
      SamuraiOSUi.RowEdge(row, rowH, tint);
      if on { SamuraiOSUi.RowSelected(row, w - 2.0 * inner, rowH); }   // the tracked one
      // The lines are broken here, by the same estimate that sized the row (2026-12-16: the
      // game's own wrapping fit a "two-line" text on one line, and its row kept an empty second
      // line). A second line holds the rest, cut with "(...)" if it is still too long.
      let lines: array<String>;
      if rowH >= 2.0 * lineH + m.U(60.0) {
        let parts = SamuraiOSTextWidth.Lines(this.m_objectiveTexts[k], font, textW);
        if ArraySize(parts) > 0 { ArrayPush(lines, parts[0]); }
        if ArraySize(parts) > 1 {
          let rest = parts[1];
          let p = 2;
          while p < ArraySize(parts) { rest = rest + " " + parts[p]; p += 1; }
          ArrayPush(lines, rest);
        }
      }
      if ArraySize(lines) == 0 { ArrayPush(lines, this.m_objectiveTexts[k]); }
      let li = 0;
      while li < ArraySize(lines) {
        let t = SamuraiOSStyle.OneLine(row, lines[li], font, textColour, textW);
        t.SetAnchor(inkEAnchor.TopLeft);
        let ty = (rowH - Cast<Float>(ArraySize(lines)) * lineH) / 2.0 + Cast<Float>(li) * lineH;
        t.SetMargin(inkMargin(m.U(40.0), ty, 0.0, 0.0));
        li += 1;
      }
      if !finished {
        let tag = SamuraiOSStyle.Text(row, on ? "TRACKING" : "TRACK", tagFont, on ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent());
        tag.SetAnchor(inkEAnchor.CenterRight);
        tag.SetAnchorPoint(1.0, 0.5);
        tag.SetMargin(inkMargin(0.0, 0.0, m.U(30.0), 0.0));
      }
      ry += rowH + gap;
      k += 1;
    }
  }

  // ---- right: the open shard (as Email's open mail)

  private final func BuildShard(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // No frame, as the open job's (2026-12-18).
    let inner = 0.0;   // no frame to keep clear of (2026-12-18): the column's own edges (RightColumn)
    this.TextPane().Clear();
    let s = this.m_shard;
    if !IsDefined(s) || !IsDefined(s.entry) {
      if this.InCategory() || this.m_total == 0 { this.Hint(screen, m, this.m_total > 0 ? "Select a shard" : "", x, y, w, h); }
      else { this.Summary(screen, m, x + inner, y + inner, w - 2.0 * inner); }
      return;
    }
    this.Label(screen, m, "SHARD // " + StrUpper(s.category), x + inner, y + inner);
    let titleFont = m.Font(110.0);
    let titleY = y + inner + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(10.0);
    // The name on as many lines as it needs (2026-12-16: a long name ran off the panel on one
    // line), broken by words at the font's measured width, as the text below is.
    let titleW = w - 2.0 * inner;
    let titleLineH = SamuraiOSMetrics.LineH(titleFont);
    let titleLines = SamuraiOSTextWidth.Lines(s.title, titleFont, titleW);
    if ArraySize(titleLines) == 0 { ArrayPush(titleLines, s.title); }
    let ty = titleY;
    for line in titleLines {
      let title = SamuraiOSStyle.OneLine(screen, line, titleFont, SamuraiOSStyle.Accent(), titleW);
      title.SetAnchor(inkEAnchor.TopLeft);
      title.SetMargin(inkMargin(x + inner, ty, 0.0, 0.0));
      ty += titleLineH;
    }
    let dividerY = ty + m.U(15.0);
    SamuraiOSUi.Divider(screen, x + inner, dividerY, w - 2.0 * inner);
    // Only the open shard's text is read and localized (a late save holds hundreds).
    let bodyTop = dividerY + m.U(40.0);
    this.Reader(screen, shell, SamuraiOSJournal.Loc(s.entry.GetDescription()), x + inner, bodyTop, w - 2.0 * inner, y + h - inner - bodyTop);
  }

  // On the SHARDS menu with nothing open (2026-12-16): how many shards, how many unread, and the
  // last one read this session.
  private final func Summary(screen: ref<inkCanvas>, m: ref<SamuraiOSMetrics>, x: Float, y: Float, w: Float) -> Void {
    this.Label(screen, m, "SHARDS // SUMMARY", x, y);
    let big = m.Font(110.0);
    let ly = y + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(30.0);
    let total = SamuraiOSStyle.OneLine(screen, ToString(this.m_total) + (this.m_total == 1 ? " SHARD" : " SHARDS"), big, SamuraiOSStyle.Accent(), w);
    total.SetAnchor(inkEAnchor.TopLeft);
    total.SetMargin(inkMargin(x, ly, 0.0, 0.0));
    ly += SamuraiOSMetrics.LineH(big);
    let unread = SamuraiOSStyle.OneLine(screen, this.m_unread > 0 ? ToString(this.m_unread) + " UNREAD" : "ALL READ", big,
      this.m_unread > 0 ? SamuraiOSStyle.Label() : SamuraiOSStyle.Dim(), w);
    unread.SetAnchor(inkEAnchor.TopLeft);
    unread.SetMargin(inkMargin(x, ly, 0.0, 0.0));
    ly += SamuraiOSMetrics.LineH(big) + m.U(60.0);
    let registry = SamuraiOSShellRegistry.Get();
    let lastRead = IsDefined(registry) ? registry.Kept("journal.lastRead") : "";
    if StrLen(lastRead) == 0 { return; }
    this.Label(screen, m, "LAST READ", x, ly);
    let last = SamuraiOSStyle.OneLine(screen, lastRead, m.Font(95.0), SamuraiOSStyle.Accent(), w);
    last.SetAnchor(inkEAnchor.TopLeft);
    last.SetMargin(inkMargin(x, ly + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(10.0), 0.0, 0.0));
  }

  // A long text in a scroller (2026-12-16; Scroll.reds), clipped to its area: a finger drags it
  // (and it glides on), the up / down buttons at its right edge jump to its ends, and nothing is
  // redrawn.
  private final func Reader(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, text: String, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // The buttons' column narrower (220 until 2026-12-18), for room between the text and the
    // scroller's bar (the user: the bar sat too close to the text).
    let scrollW = m.U(170.0);
    let barRoom = 9.0 * SamuraiOSStyle.Pixel();   // the bar (3 px, at the scroller's right edge) and 6 px clear of the text
    let textW = w - scrollW - m.U(30.0) - barRoom;
    let font = m.Font(95.0);
    let lineH = SamuraiOSMetrics.LineH(font);
    // Wider than the text by barRoom, so the scroller's bar on its right edge stands clear of it.
    let scroller = SamuraiOSScroller.Make(screen, "journal-text", x, y, textW + barRoom, MaxF(h, lineH), 0.0);
    this.TextPane().Hold("journal-text", scroller);
    // The text as one block the game wraps itself (2026-12-17, Scroll.reds THE STACK): until
    // then a line at a time, broken by our own measure, and a line it thought would fit was cut
    // with "(...)" (the Phantom Liberty text: "Believe me, been th(...)").
    scroller.AddText(text, font, SamuraiOSStyle.Body(), 0.0, textW, 0.0, false);
    scroller.Listen(this);
    this.TextPane().Apply();   // where it was (a redraw keeps it); the top for a new one
    let sh = MaxF(MinF(m.U(260.0), (h - m.U(40.0)) / 2.0), m.U(60.0));
    this.TextArrows(screen, shell, x + w - scrollW, y, y + h - sh, scrollW, sh);
  }

  // The text's real height arrived (Scroll.reds THE STACK): its length may have changed.
  public func OnScrollerChanged(zone: String) -> Void {
    if Equals(zone, "journal-text") { this.TextPane().Changed(); }
  }

  // ---- keeping it current
  //
  // While the Journal is on screen, once a second (every other shell watch tick): a short
  // signature of what is shown. JOBS: each active quest's hash, how many are finished, the tracked
  // entry and its counter, and the open job's active objectives with their counters (an objective
  // done inside the same job changes nothing else; another job's next step follows at the next
  // redraw). SHARDS: each category's count and unread count. When it changes the
  // screen is redrawn, keeping the open job or shard and where the list and its text were
  // scrolled to.
  // Distances are left out on purpose: they change while V walks and would redraw every second.

  private let m_sig: String;
  private let m_watchTicks: Int32;

  private final func Signature() -> String {
    let journal = SamuraiOSMessenger.Journal();
    if !IsDefined(journal) { return "-"; }
    let sig = "";
    if this.m_shardsTab {
      // Each category's count and unread count, so the menu's numbers follow a shard collected
      // or read elsewhere.
      sig = "S";
      let shardContext: JournalRequestContext;
      shardContext.stateFilter.active = true;
      let groups: array<ref<JournalOnscreensStructuredGroup>>;
      journal.GetOnscreens(shardContext, groups, n"others");
      for g in groups {
        if IsDefined(g) {
          let total = 0;
          let unread = 0;
          for e in g.GetEntries() { total += 1; if IsDefined(e) && !journal.IsEntryVisited(e) { unread += 1; } }
          sig += NameToString(g.GetTag()) + ":" + ToString(total) + "/" + ToString(unread) + ",";
        }
      }
      return sig;
    }
    let tracked = journal.GetTrackedEntry();
    sig = "J" + ToString(IsDefined(tracked) ? journal.GetEntryHash(tracked) : 0);
    let step = tracked as JournalQuestObjective;   // its counter is in the tracked row
    if IsDefined(step) { sig += "/" + ToString(journal.GetObjectiveCurrentCounter(step)); }
    // The finished ones by their number: it is on the DONE tab, whichever is open.
    let done = SamuraiOSJournal.FinishedEntries(journal);
    sig += "|" + ToString(ArraySize(done)) + "|";
    let context: JournalRequestContext;
    context.stateFilter.active = true;
    let entries: array<wref<JournalEntry>>;
    journal.GetQuests(context, entries);
    for e in entries { sig += ToString(journal.GetEntryHash(e)) + ","; }
    if IsDefined(this.m_job) {
      sig += "#";
      for o in SamuraiOSJournal.Objectives(journal, this.m_job.questEntry) {
        sig += ToString(journal.GetEntryHash(o)) + ":" + ToString(journal.GetObjectiveCurrentCounter(o)) + ",";
      }
    }
    return sig;
  }

  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    if !Equals(shell.CurrentId(), this.Id()) { this.m_sig = ""; return; }
    this.m_watchTicks += 1;
    if this.m_watchTicks % 2 != 0 { return; }
    let sig = this.Signature();
    if StrLen(this.m_sig) == 0 { this.m_sig = sig; return; }   // first look after opening
    if Equals(sig, this.m_sig) { return; }
    SamuraiOSLog.Info("journal: something changed - redrawn");
    this.Rebuild();   // Build takes the new signature
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let journal = SamuraiOSMessenger.Journal();
    let itemPrefix = "item/";
    if StrBeginsWith(action, itemPrefix) {
      let i = StringToInt(StrAfterFirst(action, itemPrefix), -1);
      if this.m_shardsTab {
        if i < 0 || i >= ArraySize(this.m_shards) { return; }
        let s = this.m_shards[i];
        if s.hash != this.m_shardHash { this.TextPane().SetStart(0.0); }   // another shard opens at its top
        this.m_shardHash = s.hash;
        let marked = IsDefined(journal) && IsDefined(s.entry) && !journal.IsEntryVisited(s.entry);
        if marked { journal.SetEntryVisited(s.entry, true); }
        let registry = SamuraiOSShellRegistry.Get();   // for LAST READ: until the next load
        if IsDefined(registry) { registry.Keep("journal.lastRead", s.title); }
        SamuraiOSLog.Info("journal: reading shard '" + s.title + "' (" + s.category + ")" + (marked ? " - marked read" : ""));
      } else {
        if i < 0 || i >= ArraySize(this.m_jobs) { return; }
        this.OpenJob(this.m_jobs[i], "");
      }
      this.Rebuild();
      return;
    }
    let categoryPrefix = "category/";
    if StrBeginsWith(action, categoryPrefix) {
      let rest = StrAfterFirst(action, categoryPrefix);
      if Equals(rest, "new") { this.EnterCategory(-1); return; }
      let c = StringToInt(rest, -1);
      if c >= 0 { this.EnterCategory(c); }
      return;
    }
    if Equals(action, "categories") { if this.InCategory() { this.LeaveCategory(); } return; }
    let objectivePrefix = "objective/";
    if StrBeginsWith(action, objectivePrefix) {
      let k = StringToInt(StrAfterFirst(action, objectivePrefix), -1);
      if k < 0 || k >= ArraySize(this.m_objectives) || !IsDefined(this.m_job) || !IsDefined(journal) { return; }
      if SamuraiOSJournal.IsFinished(journal, this.m_job.questEntry) { return; }
      let o = this.m_objectives[k];
      if !IsDefined(o) { return; }
      let tracked = journal.GetTrackedEntry();
      if IsDefined(tracked) && journal.GetEntryHash(tracked) == journal.GetEntryHash(o) {
        journal.UntrackEntry();
        SamuraiOSLog.Info("journal: untracked '" + this.m_objectiveTexts[k] + "'");
      } else {
        journal.TrackEntry(o);
        SamuraiOSJournalApp.EndCrime();
        SamuraiOSLog.Info("journal: tracking '" + this.m_objectiveTexts[k] + "' of '" + this.m_job.title + "'");
      }
      this.Rebuild();
      return;
    }
    if Equals(action, "map") {
      SamuraiOSJournalApp.EndCrime();
      SamuraiOSLog.Info("journal: to the MAP (the tracked job)");
      shell.OpenApp("minimap");
      return;
    }
    if Equals(action, "track") {
      // UNTRACK when the tracked entry is this job's; TRACK its first active objective.
      if !IsDefined(this.m_job) || !IsDefined(journal) || SamuraiOSJournal.IsFinished(journal, this.m_job.questEntry) { return; }
      if SamuraiOSJournal.TrackedQuestHash(journal) == this.m_job.hash {
        journal.UntrackEntry();
        SamuraiOSLog.Info("journal: untracked '" + this.m_job.title + "'");
      } else {
        if ArraySize(this.m_objectives) == 0 || !IsDefined(this.m_objectives[0]) { return; }
        journal.TrackEntry(this.m_objectives[0]);
        SamuraiOSJournalApp.EndCrime();
        SamuraiOSLog.Info("journal: tracking '" + this.m_job.title + "' ('" + this.m_objectiveTexts[0] + "')");
      }
      this.Rebuild();
      return;
    }
    if Equals(action, "tab_jobs") || Equals(action, "tab_shards") {
      let shards = Equals(action, "tab_shards");
      if Equals(shards, this.m_shardsTab) { return; }
      this.m_shardsTab = shards;
      this.m_sorted = false;
      this.ListPane().SetStart(0.0);
      this.TextPane().SetStart(0.0);
      this.Rebuild();
      this.LogCounts("tab");
      return;
    }
    // The list's tabs and its sorting: sorted anew, from the top. The open job stays open.
    let filterPrefix = "filter/";
    if StrBeginsWith(action, filterPrefix) {
      let f = StringToInt(StrAfterFirst(action, filterPrefix), -1);
      if f < 0 || f > 3 || f == this.m_filter { return; }
      this.m_filter = f;
      this.m_sorted = false;
      this.ListPane().SetStart(0.0);
      this.Rebuild();
      return;
    }
    if Equals(action, "sort") {
      let prefs = SamuraiOSPrefs.Get();
      if !IsDefined(prefs) || this.m_filter == 3 { return; }
      prefs.SetJobsByNewest(!SamuraiOSPrefs.JobsByNewest());
      this.m_sorted = false;
      this.ListPane().SetStart(0.0);
      this.Rebuild();
      return;
    }
    this.ScrollPress(action);
  }
}
