// SamuraiOS Minimap app: the game's own live minimap, with the tracked quest and its
// objectives beside it, on the tablet.
//
// HOW. The map is not redrawn or copied: the game's HUD minimap is moved, live, off
// the HUD onto this screen (Reparent) with its own game controller, so it keeps
// updating as on the HUD (the map, its markers). The same move ArmHud makes for its
// hand screen (ArmHud 1.7.0, a CET mod for the VR port). The objectives are our own
// text, read from the journal the way the game's quest tracker reads it (the tracker
// itself stays on the HUD; until 2026-12-01 it was moved here too, but its text was
// too small to read and could not wrap to the panel).
//
// WHEN. Only while the tablet shows it: this app open and the tablet out (in hand, or pinned
// in a vehicle). Any other time, and whenever this screen closes, the map goes back to its
// saved place on the HUD. In a vehicle too since 2026-12-17: until then the app left the map
// to the VR port, which projects it over the hood (or a bike's bars) while driving, and said
// "IN A VEHICLE / THE MAP IS ON THE DASH". With the minimap hidden in the HUD that left no map
// at all while driving, and the tablet now stays out in a vehicle (the pin experiment). While
// the tablet shows it, the port's projection has no map; it gets it back when this closes.
//
// KEPT VISIBLE. The game hides the HUD's minimap in some states. This was written for
// the tablet's cursor mode, the game's device zoom (UIGameContext.DeviceZoom; seen
// 2026-12-01: it switches it off); cursor mode was removed on 2026-12-04, and the guard
// stays for any other state that hides it. While it is on the tablet: its hide animation is swapped for an
// empty one, the end of a hide animation no longer hides it, and every frame it is
// shown again if the game hid it. Each of these is logged.
//
// FINDING IT. Its controller registers itself when the game builds the HUD (the wrap
// of its OnInitialize at the bottom).

module SamuraiOS.Minimap
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.HudHide.*
import SamuraiOS.Crimes.*    // a crime followed instead of the tracked job (2026-12-23)
import SamuraiOS.TextWidth.*   // the job's name on two lines
import SamuraiOS.Journal.*   // the job's label as the Journal writes it (SamuraiOSJournal.TypeName)

// ---------------------------------------------------------------- the HUD pieces
public class SamuraiOSHudPieces extends ScriptableSystem {
  public let minimap: wref<inkGameController>;
  public let minimapOnTablet: Bool;
  // THE ONE MINIMAP MOVER of the session (2026-12-17), not one per MAP app: the game can build the
  // tablet's screen again by itself (it did 3 s after the tablet was pinned in a car), and the old
  // SamuraiOS screen then goes without closing its apps. Its MAP app held the minimap and the HUD
  // place to put it back to; the new screen's MAP app knew neither, found the minimap stranded on
  // the dead screen ("has no parent on the HUD"), and showed NO MAP YET for the rest of the game.
  // Kept here, the new app puts it back first (Build) and takes it from there.
  private let m_minimapMover: ref<SamuraiOSMovedWidget>;
  public final func MinimapMover() -> ref<SamuraiOSMovedWidget> {
    if !IsDefined(this.m_minimapMover) {
      this.m_minimapMover = new SamuraiOSMovedWidget();
      this.m_minimapMover.label = "minimap";
    }
    return this.m_minimapMover;
  }
  // The HUD quest tracker: hidden (opacity 0) while the MAP app shows our objectives.
  public let quest: wref<inkGameController>;
  public let questHidden: Bool;
  public let questOpacity: Float;   // its opacity before hiding

  public final func HideQuest(hide: Bool) -> Void {
    let root = IsDefined(this.quest) ? this.quest.GetRootWidget() : null;
    if hide {
      if !this.questHidden {
        if !IsDefined(root) { return; }
        this.questHidden = true;
        this.questOpacity = root.GetOpacity();
        SamuraiOSLog.Info("minimap: HUD quest tracker hidden (the MAP app shows the objectives)");
      }
      if IsDefined(root) && root.GetOpacity() > 0.0 { root.SetOpacity(0.0); }
    } else if this.questHidden {
      this.questHidden = false;
      if IsDefined(root) { root.SetOpacity(this.questOpacity); }
      SamuraiOSLog.Info("minimap: HUD quest tracker back");
    }
  }

  public static func Get() -> ref<SamuraiOSHudPieces> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Minimap.SamuraiOSHudPieces") as SamuraiOSHudPieces;
  }

  // The name of the piece this controller is, if it is on the tablet now; "" if not.
  public static func OnTablet(controller: ref<inkGameController>) -> String {
    let pieces = SamuraiOSHudPieces.Get();
    if !IsDefined(pieces) || !IsDefined(controller) { return ""; }
    if pieces.minimapOnTablet && pieces.minimap == controller { return "minimap"; }
    return "";
  }
}

// One HUD element moved onto our screen, and everything needed to put it back.
public class SamuraiOSMovedWidget extends IScriptable {
  public let label: String;
  // Held strongly while moved: if our screen is freed first, the element survives
  // until it is put back.
  private let m_widget: ref<inkWidget>;
  private let m_parent: wref<inkCompoundWidget>;
  private let m_index: Int32;
  private let m_anchor: inkEAnchor;
  private let m_anchorPoint: Vector2;
  private let m_margin: inkMargin;
  private let m_scale: Vector2;
  private let m_pivot: Vector2;
  private let m_translation: Vector2;
  private let m_inner: wref<inkCanvas>;
  // Parts of it hidden while it is here (HidePart), and whether each was visible.
  private let m_parts: array<wref<inkWidget>>;
  private let m_partsVisible: array<Bool>;
  // What the game did to it while it was here (logged once per change).
  private let m_sawHidden: Bool;
  private let m_sawFaded: Bool;
  private let m_sawMoved: Bool;

  // The log's topic ("minimap" if not set) and whether the game may move it about in
  // its place (translation; the minimap's is kept at none, see Keep).
  public let topic: String;
  public let freeTranslation: Bool;

  public final func IsMoved() -> Bool { return IsDefined(this.m_widget); }
  public final func Widget() -> wref<inkWidget> { return this.m_widget; }
  public final func Inner() -> wref<inkCanvas> { return this.m_inner; }

  private final func Topic() -> String { return StrLen(this.topic) > 0 ? this.topic : "minimap"; }

  // Still in our holder (another mod may have taken it from there meanwhile).
  public final func IsStillHere() -> Bool {
    let widget = this.m_widget;
    let inner = this.m_inner;
    return IsDefined(widget) && IsDefined(inner) && widget.GetParentWidget() == inner;
  }

  // Ours, but in no tree at all (2026-12-17): the screen it was on was built again (a car camera
  // switch rebuilds the in-world screens) and its holder went with it. Not someone else's to keep:
  // PutBack gives it its HUD place again (Drop would leave it lost: the reply panel then never
  // took the game's choice list again, and drew its own for the rest of the conversation).
  public final func IsOrphaned() -> Bool {
    let widget = this.m_widget;
    if !IsDefined(widget) { return false; }
    let parent = widget.GetParentWidget();
    return !IsDefined(parent);
  }

  // Lets go of it WITHOUT moving it: for when someone else has it now. Our holder goes.
  public final func Drop(reason: String) -> Void {
    if !this.IsMoved() { return; }
    SamuraiOSLog.Warn(this.Topic() + ": let go of the " + this.label + " where it is (" + reason + ")");
    this.Release();
  }

  // The end of Drop and PutBack: its hidden parts as they were, our holder gone.
  private final func Release() -> Void {
    let i = 0;
    while i < ArraySize(this.m_parts) {
      let part = this.m_parts[i];
      if IsDefined(part) { part.SetVisible(this.m_partsVisible[i]); }
      i += 1;
    }
    ArrayClear(this.m_parts);
    ArrayClear(this.m_partsVisible);
    let inner = this.m_inner;
    if IsDefined(inner) {
      let box = inner.GetParentWidget() as inkCompoundWidget;
      if IsDefined(box) { box.RemoveChild(inner); }
    }
    this.m_widget = null;
    this.m_inner = null;
  }

  // The element's own size: a HUD root that reports none (or a whole screen) gets
  // the size it lays out at.
  public static func SizeOf(widget: wref<inkWidget>) -> Vector2 {
    let size = widget.GetSize();
    if size.X < 8.0 || size.Y < 8.0 || size.X > 8000.0 || size.Y > 8000.0 { size = widget.GetDesiredSize(); }
    if size.X < 8.0 || size.Y < 8.0 || size.X > 8000.0 || size.Y > 8000.0 { size = new Vector2(600.0, 600.0); }
    return size;
  }

  // Moves `widget` into `box`: its top-left corner at (x, y) in the box, shown at
  // `scale`. Returns false if there is nothing to move.
  public final func MoveInto(widget: wref<inkWidget>, box: ref<inkCanvas>, scale: Float, x: Float, y: Float) -> Bool {
    if this.IsMoved() || !IsDefined(widget) || !IsDefined(box) { return false; }
    let parent = widget.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) {
      SamuraiOSLog.Warn(this.Topic() + ": the " + this.label + " has no parent on the HUD; not moved");
      return false;
    }
    this.m_widget = widget;
    this.m_parent = parent;
    this.m_index = -1;
    let n = parent.GetNumChildren();
    let i = 0;
    while i < n {
      if parent.GetWidgetByIndex(i) == widget { this.m_index = i; }
      i += 1;
    }
    this.m_anchor = widget.GetAnchor();
    this.m_anchorPoint = widget.GetAnchorPoint();
    this.m_margin = widget.GetMargin();
    this.m_scale = widget.GetScale();
    this.m_pivot = widget.GetRenderTransformPivot();
    this.m_translation = widget.GetTranslation();
    this.m_sawHidden = false;
    this.m_sawFaded = false;
    this.m_sawMoved = false;
    let wasVisible = widget.IsVisible();
    let wasOpacity = widget.GetOpacity();

    let size = SamuraiOSMovedWidget.SizeOf(widget);
    let inner = new inkCanvas();
    inner.SetName(StringToName("samuraios_" + this.label));
    inner.SetAnchor(inkEAnchor.TopLeft);
    inner.SetAnchorPoint(0.0, 0.0);
    inner.SetSize(size.X, size.Y);
    inner.SetRenderTransformPivot(new Vector2(0.0, 0.0));
    inner.SetScale(new Vector2(scale, scale));
    inner.SetMargin(inkMargin(x, y, 0.0, 0.0));
    inner.SetInteractive(false);
    inner.Reparent(box);
    this.m_inner = inner;

    widget.Reparent(inner);
    widget.SetAnchor(inkEAnchor.TopLeft);
    widget.SetAnchorPoint(0.0, 0.0);
    widget.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
    widget.SetScale(new Vector2(1.0, 1.0));
    widget.SetTranslation(new Vector2(0.0, 0.0));
    widget.SetVisible(true);
    widget.SetOpacity(1.0);

    SamuraiOSLog.Info(this.Topic() + ": moved the " + this.label + " (" + NameToString(widget.GetName())
      + ") onto the tablet: size " + ToString(RoundF(size.X)) + " x " + ToString(RoundF(size.Y))
      + " at " + ToString(RoundF(x)) + ", " + ToString(RoundF(y)) + " in a "
      + ToString(RoundF(box.GetWidth())) + " x " + ToString(RoundF(box.GetHeight())) + " box, scale " + ToString(scale)
      + "; on the HUD it had translation " + ToString(this.m_translation.X) + ", " + ToString(this.m_translation.Y)
      + ", margin " + ToString(this.m_margin.left) + ", " + ToString(this.m_margin.top)
      + ", scale " + ToString(this.m_scale.X) + ", opacity " + ToString(wasOpacity) + ", visible " + ToString(wasVisible)
      + ", child " + ToString(this.m_index) + " of " + NameToString(parent.GetName()));
    return true;
  }

  // Logs its widget tree three levels deep: each widget's class, name, size, anchor,
  // margin, translation, scale and visibility, as the game has them now. Debug only
  // (settings.json "debug"): a measuring tool, up to 60 lines each time.
  public final func LogLayout() -> Void {
    if !SamuraiOSLog.IsDebug() { return; }
    let widget = this.m_widget;
    if !IsDefined(widget) { return; }
    let lines = 0;
    SamuraiOSMovedWidget.LogWidget(this.label, widget, 0, 3, lines);
  }

  private static func LogWidget(label: String, w: wref<inkWidget>, depth: Int32, maxDepth: Int32, out lines: Int32) -> Void {
    if !IsDefined(w) || lines >= 60 { return; }
    lines += 1;
    let indent = "";
    let i = 0;
    while i < depth { indent += ". "; i += 1; }
    let size = w.GetSize();
    let margin = w.GetMargin();
    let ap = w.GetAnchorPoint();
    let t = w.GetTranslation();
    let sc = w.GetScale();
    let desired = w.GetDesiredSize();
    SamuraiOSLog.Info("minimap: layout of the " + label + ": " + indent + NameToString(w.GetClassName()) + " '"
      + NameToString(w.GetName()) + "' size " + ToString(size.X) + " x " + ToString(size.Y)
      + " (desired " + ToString(RoundF(desired.X)) + " x " + ToString(RoundF(desired.Y)) + ")"
      + ", anchor " + ToString(EnumInt(w.GetAnchor())) + " at " + ToString(ap.X) + "," + ToString(ap.Y)
      + ", margin L" + ToString(margin.left) + " T" + ToString(margin.top) + " R" + ToString(margin.right)
      + " B" + ToString(margin.bottom) + ", translation " + ToString(t.X) + "," + ToString(t.Y)
      + ", scale " + ToString(sc.X) + "," + ToString(sc.Y) + ", visible " + ToString(w.IsVisible())
      + ", opacity " + ToString(w.GetOpacity()));
    if depth >= maxDepth { return; }
    let compound = w as inkCompoundWidget;
    if !IsDefined(compound) { return; }
    let n = compound.GetNumChildren();
    let k = 0;
    while k < n {
      SamuraiOSMovedWidget.LogWidget(label, compound.GetWidgetByIndex(k), depth + 1, maxDepth, lines);
      k += 1;
    }
  }

  // Hides one of its parts (a path of widget names below its root, such as
  // n"location/timeAndSMS") while it is here; put back with it.
  public final func HidePart(path: CName) -> Void {
    let root = this.m_widget as inkCompoundWidget;
    if !IsDefined(root) { return; }
    this.HideWidget(root.GetWidgetByPathName(path), "part " + NameToString(path));
  }

  // The same for a part found some other way (the minimap's fluff text, through its controller).
  public final func HideWidget(part: wref<inkWidget>, what: String) -> Void {
    if !IsDefined(part) {
      SamuraiOSLog.Warn(this.Topic() + ": the " + this.label + " has no " + what + " to hide");
      return;
    }
    ArrayPush(this.m_parts, part);
    ArrayPush(this.m_partsVisible, part.IsVisible());
    part.SetVisible(false);
  }

  // Every frame while here: if the game hid or faded it, show it again (and say so,
  // once per change); the parts hidden here stay hidden.
  public final func Keep() -> Void {
    let widget = this.m_widget;
    if !IsDefined(widget) { return; }
    for part in this.m_parts {
      if IsDefined(part) && part.IsVisible() { part.SetVisible(false); }
    }
    if !widget.IsVisible() {
      if !this.m_sawHidden {
        this.m_sawHidden = true;
        SamuraiOSLog.Info(this.Topic() + ": the game hid the " + this.label + " (visible false); shown again");
      }
      widget.SetVisible(true);
    }
    // The HUD gives the minimap an offset (40, 40 on 2026-12-01) and seems to set it
    // again after the move: kept at none here, or it draws 40 units low and right.
    let t = widget.GetTranslation();
    if !this.freeTranslation && (AbsF(t.X) > 0.01 || AbsF(t.Y) > 0.01) {
      if !this.m_sawMoved {
        this.m_sawMoved = true;
        SamuraiOSLog.Info(this.Topic() + ": the game moved the " + this.label + " (translation " + ToString(t.X) + ", "
          + ToString(t.Y) + "); put back in place");
      }
      widget.SetTranslation(new Vector2(0.0, 0.0));
    }
    let opacity = widget.GetOpacity();
    if opacity < 0.999 {
      if !this.m_sawFaded {
        this.m_sawFaded = true;
        SamuraiOSLog.Info(this.Topic() + ": the game faded the " + this.label + " (opacity " + ToString(opacity) + "); made opaque again");
      }
      widget.SetOpacity(1.0);
    }
  }

  // Back to its saved place on the HUD. It goes back shown: if the game still wants
  // it hidden, it hides it again at its next change of state.
  public final func PutBack(reason: String) -> Void {
    let widget = this.m_widget;
    if !IsDefined(widget) { return; }
    let parent = this.m_parent;
    if IsDefined(parent) {
      if this.m_index >= 0 { widget.Reparent(parent, this.m_index); } else { widget.Reparent(parent); }
      widget.SetAnchor(this.m_anchor);
      widget.SetAnchorPoint(this.m_anchorPoint);
      widget.SetMargin(this.m_margin);
      widget.SetScale(this.m_scale);
      widget.SetRenderTransformPivot(this.m_pivot);
      widget.SetTranslation(this.m_translation);
      SamuraiOSLog.Info(this.Topic() + ": the " + this.label + " is back on the HUD (" + reason + ")");
    } else {
      SamuraiOSLog.Warn(this.Topic() + ": the " + this.label + "'s HUD place is gone; dropped (" + reason + ")");
    }
    this.Release();
  }
}

// ---------------------------------------------------------------- the app
public class SamuraiOSMinimapApp extends SamuraiOSApp {
  private let m_map: ref<SamuraiOSMovedWidget>;
  private let m_mapBox: wref<inkCanvas>;
  private let m_mapNote: wref<inkText>;
  private let m_metrics: wref<SamuraiOSMetrics>;
  // The job column (Build): the tracked job's name, label and objectives (RefreshObjectives).
  private let m_cardTitle: wref<inkText>;
  // A long name's second line (PlaceHead): the red line and the objectives under it move down by one.
  private let m_cardTitle2: wref<inkText>;
  private let m_headLine: wref<inkRectangle>;
  private let m_headLineY: Float;          // the red line's place under a one-line name
  private let m_titleWidth: Float;         // the name's first line, beside the Journal's button
  private let m_columnX: Float;
  private let m_objectivesEnd: Float;
  private let m_stop: wref<inkCanvas>;     // STOP FOLLOWING, only while a crime is followed
  private let m_cardKey: String;           // what is shown; set again when it changes
  private let m_jobLabel: wref<inkText>;    // "SIDE JOB // TRACKED"
  private let m_objectives: wref<inkVerticalPanel>;   // the tracked job's active objectives
  private let m_objectivesWidth: Float;
  // The map's header text hidden (HideAboveTop), and how many looks for it so far.
  private let m_headerHidden: Bool;
  private let m_headerLooks: Int32;
  private let m_distance: wref<inkText>;
  private let m_area: wref<inkText>;
  private let m_mapScale: Float;
  private let m_distanceSource: String;   // logged when it changes
  private let m_heading: wref<inkText>;
  private let m_headingWhole: Int32;       // the degrees shown (-1 = none yet)
  private let m_headingLogs: Int32;        // the first few readings are logged
  public func Id() -> String { return "minimap"; }
  public func Title() -> String { return "MAP"; }
  public func Letter() -> String { return "M"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's own map icon from its main menu hub (the VR port's menu uses it too).
    image.SetAtlasResource(r"base\\gameplay\\gui\\fullscreen\\hub_menu\\hub_atlas.inkatlas");
    image.SetTexturePart(n"ico_map");
    return true;
  }
  // From the VR port's GLYPH table: the icon fills its 57 x 57 cell.
  public func IconCell() -> Vector2 { return new Vector2(57.0, 57.0); }
  public func IconBox() -> Vector4 { return new Vector4(0.0, 0.0, 57.0, 57.0); }

  // LAYOUT E, THE MAP AND THE JOB COLUMN (2026-12-18, the end of a day of trying: back to the
  // map on the left and the job on the right of 2026-12-01, the panel's frame gone and the job
  // shown as the Journal shows it, so the two pages mirror each other):
  //   map      the game's 450 x 450 square with everything it draws (compass and header above
  //            it, corner mark below: DrawTop / DrawBottom) fitted to the app area's height, 12 px
  //            from the left. Its clock is hidden (the bar shows the time), and any text above
  //            it but the compass's (HideAboveTop).
  //   column   right of the map, no frame: the head as the Journal's (BuildJob): "SIDE JOB //
  //            TRACKED" over the job's name in yellow, and the Journal's button (its home icon)
  //            at the right, as tall as both, where the Journal has its MAP button. Under it the
  //            active objectives (the tracked one yellow); at the bottom DISTANCE and HEADING
  //            side by side, AREA under them.
  // Tried the same day and dropped: the square as wide as the screen allowed with V low and the
  // rest cut off (a clipping frame for that drew nothing but V's arrow); a job card over the map;
  // the whole map centred with the job and the heading in the bands at its sides.
  public static func MapSquare() -> Float { return 450.0; }
  // Everything the map draws, in its units from the square's top: its compass and header start
  // 30 above the square, its corner mark ends 20 below it (measured 2026-12-01).
  public static func DrawTop() -> Float { return -30.0; }
  public static func DrawBottom() -> Float { return 470.0; }
  // ... and its compass dial right of the square's top-right corner, about 60 units out
  // (measured off a screenshot 2026-12-19: it lay over the job column's label).
  public static func DrawRight() -> Float { return 70.0; }
  // MEASURED 2026-12-01: on the tablet the whole map draws about 40 of its units lower
  // (and right) than its widget says, the same (40, 40) the HUD places it with. Its
  // widget reports no offset (layout logged; the per-frame check never fired), so the
  // HUD's placement still applies somewhere scripts can't read (likely its show
  // animation). It was shifted back by this much.
  // 0 since 2026-12-05: the per-frame check (Keep) now catches that offset as the widget's
  // translation (40, 40) and sets it back to none, so shifting back as well put the map
  // 40 units (20 tablet px) too high and left: its square overlapped the header line and
  // the HOME button (vr-20261205-145524-421.jpg). If it ever draws low and right again
  // without the check's log line, the offset came back from somewhere scripts can't read.
  public static func DrawShift() -> Float { return 0.0; }

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    // The session's one mover (SamuraiOSHudPieces.MinimapMover): put back first, whichever
    // screen had the minimap, an old one that went without closing included.
    if !IsDefined(this.m_map) {
      let pieces = SamuraiOSHudPieces.Get();
      if IsDefined(pieces) { this.m_map = pieces.MinimapMover(); }
      else { this.m_map = new SamuraiOSMovedWidget(); this.m_map.label = "minimap"; }
    }
    this.PutBackAll("screen rebuilt", true);
    let m = shell.Metrics();
    this.m_metrics = m;
    let px = SamuraiOSStyle.Pixel();
    let area = shell.AppArea();

    // The map: its whole drawing fitted to the area's height (8 px clear above, from 2 on
    // 2026-12-19: the compass sat close to the bar's red line; 2 px below), its
    // square at the left.
    let drawH = SamuraiOSMinimapApp.DrawBottom() - SamuraiOSMinimapApp.DrawTop();
    let viewH = SamuraiOSStyle.SnapDown(area.Y);
    let s = (viewH - 10.0 * px) / drawH;
    this.m_mapScale = s;
    let side = SamuraiOSMinimapApp.MapSquare() * s;
    let mapX = 12.0 * px;   // on the left; the job column takes the rest
    let mapTop = SamuraiOSStyle.Snap(8.0 * px - SamuraiOSMinimapApp.DrawTop() * s);
    let mapBox = new inkCanvas();
    mapBox.SetName(n"map");
    mapBox.SetSize(side, side);
    mapBox.SetInteractive(false);
    mapBox.Reparent(screen);
    SamuraiOSUi.Place(mapBox, mapX, mapTop);
    this.m_mapBox = mapBox;
    // In the middle of the square (seen only while the map is not here).
    let mapNote = SamuraiOSStyle.Text(mapBox, "", m.Font(100.0), SamuraiOSStyle.Dim());
    mapNote.SetAnchor(inkEAnchor.Centered);
    mapNote.SetAnchorPoint(0.5, 0.5);
    mapNote.SetHorizontalAlignment(textHorizontalAlignment.Center);
    this.m_mapNote = mapNote;

    // The job column, right of the map, no frame: the tracked job as the Journal shows it, in the
    // Journal's right column (RightColumn), so the head and the button line up going back and
    // forth (2026-12-19); its left edge moved right if the map and its compass reach further.
    let column = SamuraiOSJournalApp.RightColumn(m, area);
    let colX = SamuraiOSStyle.Snap(MaxF(column.X, mapX + side + SamuraiOSMinimapApp.DrawRight() * s + 8.0 * px));
    let colW = SamuraiOSStyle.SnapDown(column.X + column.Z - colX);
    let colTop = column.Y;
    let colBottom = column.Y + column.W;
    // The head, as the Journal's (BuildJob): "SIDE JOB // TRACKED" over the job's name, and
    // the Journal's button at the right, as tall as both (where the Journal has its MAP button).
    let labelFont = m.Font(70.0);
    let titleFont = m.Font(110.0);
    let labelH = SamuraiOSMetrics.LineH(labelFont);
    let headH = labelH + m.U(10.0) + SamuraiOSMetrics.LineH(titleFont);
    let journalButton = SamuraiOSUi.Button(shell, screen, "samuraios/minimap/journal", headH, headH);
    let jk = journalButton.GetWidth();
    SamuraiOSUi.Place(journalButton, colX + colW - jk, colTop);
    let journal = shell.AppFor("journal");
    if IsDefined(journal) {
      SamuraiOSShell.AppIcon(journalButton, journal, jk * 0.45, jk * 0.7, jk * 0.7, jk / 2.0, jk / 2.0, jk * 0.55);
    }
    let headW = colW - jk - m.U(30.0);
    this.m_jobLabel = SamuraiOSStyle.OneLine(screen, "", labelFont, SamuraiOSStyle.Label(), headW);
    SamuraiOSUi.Place(this.m_jobLabel, colX, colTop);
    this.m_cardTitle = SamuraiOSStyle.OneLine(screen, "", titleFont, SamuraiOSStyle.Highlight(), headW);
    SamuraiOSUi.Place(this.m_cardTitle, colX, colTop + labelH + m.U(10.0));
    // Under the button, so it has the column's whole width.
    this.m_cardTitle2 = SamuraiOSStyle.OneLine(screen, "", titleFont, SamuraiOSStyle.Highlight(), colW);
    SamuraiOSUi.Place(this.m_cardTitle2, colX, colTop + headH);
    this.m_titleWidth = headW;
    // A red line under the head, as the Journal's, and one over the info (the user: something to
    // break the column up, 2026-12-19).
    this.m_columnX = colX;
    this.m_headLineY = colTop + headH + m.U(20.0);
    this.m_headLine = SamuraiOSUi.Divider(screen, colX, this.m_headLineY, colW);

    // At the bottom: DISTANCE and HEADING side by side, AREA under them (labels red, values as
    // information). Everything between the head and these is the objectives'.
    let infoRowH = SamuraiOSMinimapApp.InfoRowHeight(m);
    let infoTop = SamuraiOSStyle.SnapDown(colBottom - 2.0 * infoRowH);
    let half = SamuraiOSStyle.SnapDown((colW - 8.0 * px) / 2.0);
    this.m_distance = this.InfoRow(screen, m, "DISTANCE", colX, infoTop, half);
    this.m_heading = this.InfoRow(screen, m, "HEADING", colX + half + 8.0 * px, infoTop, half);
    this.m_headingWhole = -1;
    this.RefreshHeading();
    this.m_area = this.InfoRow(screen, m, "AREA", colX, infoTop + infoRowH, colW);
    SamuraiOSUi.Divider(screen, colX, infoTop - m.U(30.0), colW);

    // The objectives, from under the head down to the info (RefreshObjectives fills it).
    let list = new inkVerticalPanel();
    list.SetName(n"objective");
    list.SetInteractive(false);
    list.Reparent(screen);
    this.m_objectives = list;
    this.m_objectivesWidth = colW;
    this.m_objectivesEnd = infoTop - m.U(60.0);
    // At the foot of the objectives' space (a crime has one short line of them).
    let stopFont = m.Font(80.0);
    let stopH = SamuraiOSStyle.Snap(MaxF(m.U(170.0), SamuraiOSMetrics.LineH(stopFont) + m.U(50.0)));
    let stop = SamuraiOSUi.LabelButton(shell, screen, "samuraios/minimap/stop", "STOP FOLLOWING", stopFont,
      colX, this.m_objectivesEnd - stopH, colW, stopH);
    stop.SetVisible(false);
    this.m_stop = stop;
    this.PlaceHead(m, "");
    this.m_cardKey = "";

    this.Update(shell);
  }

  // The job's name on one line or two (2026-12-23), the red line under it and the objectives from
  // there down. Again whenever the tracked job changes (RefreshObjectives).
  private final func PlaceHead(m: ref<SamuraiOSMetrics>, title: String) -> Void {
    let font = m.Font(110.0);
    let names = SamuraiOSListText.TwoLines(title, font, this.m_titleWidth);
    let two = ArraySize(names) > 1;
    if IsDefined(this.m_cardTitle) { this.m_cardTitle.SetText(names[0]); }
    if IsDefined(this.m_cardTitle2) { this.m_cardTitle2.SetText(two ? names[1] : ""); }
    let lineY = this.m_headLineY + (two ? SamuraiOSMetrics.LineH(font) : 0.0);
    if IsDefined(this.m_headLine) { SamuraiOSUi.Place(this.m_headLine, this.m_columnX, lineY); }
    if IsDefined(this.m_objectives) {
      let top = SamuraiOSStyle.Snap(lineY + m.U(30.0));
      this.m_objectives.SetSize(this.m_objectivesWidth, MaxF(this.m_objectivesEnd - top, SamuraiOSStyle.Pixel()));
      SamuraiOSUi.Place(this.m_objectives, this.m_columnX, top);
    }
  }

  // One info row's height: its label, its value (one line) and a gap.
  public static func InfoRowHeight(m: ref<SamuraiOSMetrics>) -> Float {
    return SamuraiOSMetrics.LineH(m.Font(70.0)) + SamuraiOSMetrics.LineH(m.Font(120.0)) + m.U(50.0);
  }

  // A small red label with a value under it (information: not pressable), cut to `width`.
  private final func InfoRow(parent: ref<inkCanvas>, m: ref<SamuraiOSMetrics>, label: String,
    x: Float, y: Float, width: Float) -> ref<inkText> {
    let titleFont = m.Font(70.0);
    let title = SamuraiOSStyle.Text(parent, label, titleFont, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(title, x, y);
    let value = SamuraiOSStyle.OneLine(parent, "", m.Font(120.0), SamuraiOSStyle.Dim(), width);
    SamuraiOSUi.Place(value, x, y + SamuraiOSMetrics.LineH(titleFont));
    return value;
  }

  public func OnClose() -> Void {
    this.PutBackAll("map closed");
  }

  // ---- a crime (Crimes.reds, 2026-12-23): on the status strip while V is near it, on the MAP too (a tap
  // there makes the MAP follow it). Over a text, under a call: it is about here and now.

  private final func NearCrime() -> ref<SamuraiOSCrime> {
    let watch = SamuraiOSCrimeWatch.Get();
    return IsDefined(watch) ? watch.Near() : null;
  }
  public func StatusText() -> String {
    let crime = this.NearCrime();
    return IsDefined(crime) ? "NCPD // " + StrUpper(crime.Title()) : "";
  }
  public func StatusItem() -> String {
    let crime = this.NearCrime();
    return IsDefined(crime) ? crime.key : "";
  }
  public func StatusPriority() -> Int32 { return 60; }
  public func StatusHere() -> Bool { return true; }
  // Opened at a crime (the shade, the strip): its notice's key.
  public func Target(target: String) -> Void {
    let watch = SamuraiOSCrimeWatch.Get();
    if IsDefined(watch) { watch.Follow(target); }
  }

  private static func FollowedCrime() -> ref<SamuraiOSCrime> {
    let watch = SamuraiOSCrimeWatch.Get();
    return IsDefined(watch) ? watch.Followed() : null;
  }

  // The job card (Build): the Journal, on the tracked job (2026-12-18).
  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    if Equals(action, "stop") {
      let watch = SamuraiOSCrimeWatch.Get();
      if IsDefined(watch) { watch.Unfollow("the button"); }
      this.RefreshInfo();
      return;
    }
    if Equals(action, "journal") {
      SamuraiOSLog.Info("minimap: to the Journal (the tracked job)");
      shell.OpenAppAt("journal", "tracked");
    }
  }

  // Twice a second, open or not: keeps the HUD pieces where they belong.
  // And the crimes V has left behind leave the shade.
  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    let crimes = SamuraiOSCrimeWatch.Get();
    if IsDefined(crimes) { crimes.ClearFar(); }
    this.Update(shell);
  }

  private final func Update(shell: ref<SamuraiOSShell>) -> Void {
    if !IsDefined(this.m_map) { return; }
    let open = Equals(shell.CurrentId(), this.Id()) && IsDefined(this.m_mapBox);
    if open { this.RefreshInfo(); }
    let held = SamuraiOSHudHide.TabletOut();
    if !open || !held {
      let reason = "map closed";
      if open && !held { reason = "tablet put away"; }
      this.PutBackAll(reason);
      return;
    }
    let pieces = SamuraiOSHudPieces.Get();
    if !this.m_map.IsMoved() {
      let ok = false;
      if IsDefined(pieces) && IsDefined(pieces.minimap) {
        let shift = -SamuraiOSMinimapApp.DrawShift() * this.m_mapScale;
        ok = this.m_map.MoveInto(pieces.minimap.GetRootWidget(), this.m_mapBox,
          this.m_mapScale, shift, shift);
        if ok {
          this.m_headerHidden = false;   // looked for again on every move here
          this.m_headerLooks = 0;
          // The game's clock (and message count) above the map: the bar shows the time.
          this.m_map.HidePart(n"location/timeAndSMS");
          // Its compass stays (layout D, 2026-12-18: hidden 2026-12-01 to 12-18).
          // Where its pieces really are, to lay the screen out by measurement.
          this.m_map.LogLayout();
        }
      }
      if ok { this.Note(this.m_mapNote, ""); } else { this.Note(this.m_mapNote, "NO MAP YET"); }
    }
    if IsDefined(pieces) {
      pieces.minimapOnTablet = this.m_map.IsMoved();
      pieces.HideQuest(true);   // our objectives replace it here
    }
    // Its header text ("CONNECTION 55198.20") stands up into the bar (layout C puts the map's top
    // edge at the app area's top, 2026-12-18). Looked for twice a second until found (its place
    // is known only once the game has laid it out on this screen), a few times at most.

    if this.m_map.IsMoved() && !this.m_headerHidden && this.m_headerLooks < 6 {
      this.m_headerLooks += 1;
      this.m_headerHidden = this.HideAboveTop();
    }
  }

  // Hides every text in the moved map that sits above the map's top edge (its header and
  // anything else up there: the controller's own field for it, m_fluffText1, is empty on this
  // minimap, as logged 2026-12-18). True if one was found. Each is logged with its name and
  // text, so the part can be named directly later.
  private final func HideAboveTop() -> Bool {
    let root = this.m_map.Widget();
    let box = this.m_mapBox;
    if !IsDefined(root) || !IsDefined(box) { return false; }
    let boxAt = WidgetUtils.LocalToGlobal(box);
    let top = boxAt.Y;
    let found: array<wref<inkText>>;
    SamuraiOSMinimapApp.TextsAbove(root, top, 0, found);
    for t in found {
      SamuraiOSLog.Info("minimap: hid a text above the map: '" + NameToString(t.GetName()) + "' (" + t.GetText() + ")");
      this.m_map.HideWidget(t, "text above the map");
    }
    return ArraySize(found) > 0;
  }

  private static func TextsAbove(w: wref<inkWidget>, top: Float, depth: Int32, out found: array<wref<inkText>>) -> Void {
    if !IsDefined(w) || depth > 12 || !w.IsVisible() { return; }
    let text = w as inkText;
    if IsDefined(text) {
      let at = WidgetUtils.LocalToGlobal(text);
      if StrLen(text.GetText()) > 0 && at.Y < top - 1.0 { ArrayPush(found, text); }
      return;
    }
    let compound = w as inkCompoundWidget;
    if !IsDefined(compound) { return; }
    if Equals(compound.GetName(), n"compassContainer") { return; }   // the compass keeps its letters
    let i = 0;
    while i < compound.GetNumChildren() {
      SamuraiOSMinimapApp.TextsAbove(compound.GetWidgetByIndex(i), top, depth + 1, found);
      i += 1;
    }
  }

  // ---- the job column (our own text)

  // The tracked job: its label ("SIDE JOB // TRACKED", as the Journal's), its name (as the
  // Journal writes it), and its current objectives, read the way the game's quest tracker reads
  // them (QuestTrackerGameController.UpdateTrackerData): the active objectives of the tracked
  // quest's active phases, with the counter ("[2/5]") and "[Optional]" the tracker adds. The
  // tracked objective is yellow with a yellow mark, the others dim. Wrapped to the column;
  // rebuilt only when the text changes.
  private final func RefreshObjectives() -> Void {
    let list = this.m_objectives;
    let m = this.m_metrics;
    if !IsDefined(list) || !IsDefined(m) { return; }
    let journal = GameInstance.GetJournalManager(GetGameInstance());
    let title = "";
    let label = "";
    let lines: array<String>;
    let trackedLine = -1;
    let crime = SamuraiOSMinimapApp.FollowedCrime();
    if IsDefined(crime) {
      title = crime.Title();
      label = "NCPD // FOLLOWING";
      let what = crime.Text();
      if StrLen(what) > 0 { ArrayPush(lines, what); trackedLine = 0; }
    }
    let tracked = IsDefined(journal) && !IsDefined(crime) ? journal.GetTrackedEntry() as JournalQuestObjective : null;
    if IsDefined(tracked) {
      let phase = journal.GetParentEntry(tracked) as JournalQuestPhase;
      let quest = IsDefined(phase) ? journal.GetParentEntry(phase) as JournalQuest : null;
      if IsDefined(quest) {
        title = GetLocalizedText(quest.GetTitle(journal));
        label = SamuraiOSJournal.TypeName(quest.GetType()) + " // TRACKED";
        for objective in SamuraiOSJournal.Objectives(journal, quest) {
          if objective == tracked { trackedLine = ArraySize(lines); }
          ArrayPush(lines, SamuraiOSMinimapApp.ObjectiveText(journal, objective));
        }
      }
    }
    let key = label + "|" + title + "|" + ToString(trackedLine);
    for line in lines { key += "|" + line; }
    if Equals(key, this.m_cardKey) { return; }
    this.m_cardKey = key;

    if IsDefined(this.m_jobLabel) { this.m_jobLabel.SetText(StrLen(title) > 0 ? label : "JOB"); }
    this.PlaceHead(m, StrLen(title) > 0 ? title : "No tracked job");
    if IsDefined(this.m_stop) { this.m_stop.SetVisible(IsDefined(crime)); }
    if IsDefined(this.m_cardTitle) {
      this.m_cardTitle.SetTintColor(StrLen(title) > 0 ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Dim());
    }
    list.RemoveAllChildren();
    let px = SamuraiOSStyle.Pixel();
    let width = this.m_objectivesWidth;
    if StrLen(title) == 0 {
      let none = SamuraiOSStyle.Text(list, "Pick one in the Journal.", m.Font(90.0), SamuraiOSStyle.Dim());
      none.SetWrappingAtPosition(width);
      return;
    }
    let i = 0;
    while i < ArraySize(lines) {
      let isTracked = i == trackedLine;
      let color = isTracked ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Dim();
      let row = new inkHorizontalPanel();
      row.SetMargin(inkMargin(0.0, 4.0 * px, 0.0, 0.0));
      row.SetInteractive(false);
      row.Reparent(list);
      // The mark: a 3 px square level with the first line.
      let mark = new inkRectangle();
      mark.SetSize(3.0 * px, 3.0 * px);
      mark.SetTintColor(color);
      mark.SetVAlign(inkEVerticalAlign.Top);
      mark.SetMargin(inkMargin(0.0, 4.0 * px, 3.0 * px, 0.0));
      mark.SetInteractive(false);
      mark.Reparent(row);
      let text = SamuraiOSStyle.Text(row, lines[i], m.Font(90.0), color);
      text.SetWrappingAtPosition(width - 6.0 * px);
      i += 1;
    }
    SamuraiOSLog.Info("minimap: job: '" + title + "' (" + label + "), " + ToString(ArraySize(lines))
      + " objective(s), tracked #" + ToString(trackedLine + 1));
  }

  // An objective's text as the game's tracker shows it (QuestTrackerObjectiveLogicController.SetData).
  public static func ObjectiveText(journal: ref<JournalManager>, objective: ref<JournalQuestObjective>) -> String {
    let text = GetLocalizedText(objective.GetDescription());
    let total = journal.GetObjectiveTotalCounter(objective);
    if total > 0 {
      text += " [" + IntToString(journal.GetObjectiveCurrentCounter(objective)) + "/" + IntToString(total) + "]";
    }
    if journal.GetIsObjectiveOptional(objective) {
      text += " [" + GetLocalizedText("UI-ScriptExports-Optional0") + "]";
    }
    return text;
  }

  // The distance to the tracked objective's nearest marker (the journal's own count)
  // and the area V is in (the game's map data, as the HUD minimap reads it).
  private final func RefreshInfo() -> Void {
    this.RefreshObjectives();
    let game = GetGameInstance();
    let distance = "-";
    let source = "no tracked objective";
    let d = -1.0;
    let journal = GameInstance.GetJournalManager(game);
    let crime = SamuraiOSMinimapApp.FollowedCrime();
    if IsDefined(crime) {
      d = crime.Distance();
      source = "the followed crime";
    }
    let tracked = IsDefined(journal) && !IsDefined(crime) ? journal.GetTrackedEntry() : null;
    if IsDefined(tracked) {
      source = "no marker for the tracked " + NameToString(tracked.GetClassName());
      // 1. The journal's own count (the quest list's way), for a full objective.
      let objective = tracked as JournalQuestObjective;
      if IsDefined(objective) {
        d = journal.GetDistanceToNearestMappin(objective, QuestLogUtils.GetDefaultFilter());
        if d > 0.0 { source = "the journal"; }
      }
      // 2. The world map's way: the objective's marker positions, nearest to V.
      if d <= 0.0 {
        let positions: array<Vector3>;
        let player = GetPlayer(game);
        let mappins = GameInstance.GetMappinSystem(game);
        if IsDefined(player) && IsDefined(mappins)
          && mappins.GetQuestMappinPositionsByObjective(Cast<Uint32>(journal.GetEntryHash(tracked)), positions) {
          let here = player.GetWorldPosition();
          for p in positions {
            let e = Vector4.Distance(here, Vector4.Vector3To4(p));
            if d <= 0.0 || e < d { d = e; }
          }
          if d > 0.0 { source = "the objective's markers (" + ToString(ArraySize(positions)) + ")"; }
        }
      }
    }
    if d > 0.0 { distance = SamuraiOSJournal.DistanceText(d); }
    if NotEquals(source, this.m_distanceSource) {
      this.m_distanceSource = source;
      SamuraiOSLog.Info("minimap: distance from " + source);
    }
    if IsDefined(this.m_distance) { this.m_distance.SetText(distance); }
    let area = "";
    let defs = GetAllBlackboardDefs().UI_Map;
    let board = GameInstance.GetBlackboardSystem(game).Get(defs);
    if IsDefined(board) { area = board.GetString(defs.currentLocation); }
    if StrLen(area) == 0 { area = "-"; }
    if IsDefined(this.m_area) { this.m_area.SetText(area); }
  }

  // ---- kept visible, every frame while a piece is here
  //
  // Every frame from the CET side (FrameTick, through the shell). Until 2026-12-03 this was a
  // chain of DelayCallbackNextFrame callbacks, each scheduling the next: the log showed the
  // chain ran once per opening and stopped (one "keep tick 1", never more), so the heading
  // only changed when the map was opened.

  public func FrameTick(shell: ref<SamuraiOSShell>) -> Void {
    if !IsDefined(this.m_map) || !this.m_map.IsMoved() { return; }
    this.m_map.Keep();
    let pieces = SamuraiOSHudPieces.Get();
    if IsDefined(pieces) { pieces.HideQuest(true); }   // kept hidden if the game shows it again
    this.RefreshHeading();
  }

  // ---- the heading

  // The camera's heading (the minimap turns with it), clockwise from north: north is
  // the world's +Y, east +X. Set only when the text changes.
  private final func RefreshHeading() -> Void {
    let heading = this.m_heading;
    if !IsDefined(heading) { return; }
    let camera = GameInstance.GetCameraSystem(GetGameInstance());
    if !IsDefined(camera) { return; }
    let f = camera.GetActiveCameraForward();
    if AbsF(f.X) + AbsF(f.Y) < 0.001 { return; }   // looking straight up or down
    let degrees = Rad2Deg(AtanF(f.X, f.Y));
    if degrees < 0.0 { degrees += 360.0; }
    let whole = RoundF(degrees) % 360;
    // Every frame: the text is made only when the degrees change.
    if whole == this.m_headingWhole { return; }
    this.m_headingWhole = whole;
    let text = SamuraiOSMinimapApp.Point(whole) + " " + SamuraiOSMinimapApp.ThreeDigits(whole) + "°";
    heading.SetText(text);
    if this.m_headingLogs < 6 {
      this.m_headingLogs += 1;
      SamuraiOSLog.Info("minimap: heading " + text + " (camera forward " + ToString(f.X) + ", " + ToString(f.Y) + ")");
    }
  }

  // The 8-point compass name of a heading in whole degrees.
  public static func Point(degrees: Int32) -> String {
    let i = ((degrees + 22) / 45) % 8;
    switch i {
      case 0: return "N";
      case 1: return "NE";
      case 2: return "E";
      case 3: return "SE";
      case 4: return "S";
      case 5: return "SW";
      case 6: return "W";
      default: return "NW";
    }
  }

  public static func ThreeDigits(n: Int32) -> String {
    if n < 10 { return "00" + ToString(n); }
    if n < 100 { return "0" + ToString(n); }
    return ToString(n);
  }

  // Puts the minimap back on the HUD, and the quest tracker back. Only from this app's own screen
  // (the mover is shared: an older screen's app must not take it off the current one), unless
  // `force` (Build: this app's screen is new, so the minimap is on an older one, or nowhere).
  private final func PutBackAll(reason: String, opt force: Bool) -> Void {
    if IsDefined(this.m_map) && this.m_map.IsMoved() && !force && !this.HasTheMap() { return; }
    if IsDefined(this.m_map) { this.m_map.PutBack(reason); }
    let pieces = SamuraiOSHudPieces.Get();
    if IsDefined(pieces) {
      pieces.minimapOnTablet = false;
      pieces.HideQuest(false);
    }
  }

  // The minimap is on this app's screen (in its map box).
  private final func HasTheMap() -> Bool {
    let inner = this.m_map.Inner();
    let box = this.m_mapBox;
    return IsDefined(inner) && IsDefined(box) && inner.GetParentWidget() == box;
  }

  private final func Note(note: wref<inkText>, text: String) -> Void {
    if IsDefined(note) { note.SetText(text); }
  }
}

// ---------------------------------------------------------------- registration
// The HUD minimap (and the alternate one a single quest uses: the newest wins).
@wrapMethod(MinimapContainerController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let pieces = SamuraiOSHudPieces.Get();
  if IsDefined(pieces) {
    pieces.minimap = this;
    SamuraiOSLog.Info("minimap: found the HUD minimap (" + NameToString(this.GetClassName()) + ")");
  }
  return result;
}

// ---------------------------------------------------------------- kept visible
// The game's ways of hiding a HUD piece (inkHUDGameController). For the pieces this app uses,
// only while they are on the tablet; every other HUD piece is untouched.

// The fade-out the HUD plays when its state changes: none while on the tablet.
@wrapMethod(inkHUDGameController)
public func GetOutroAnimation() -> ref<inkAnimDef> {
  let piece = SamuraiOSHudPieces.OnTablet(this);
  if NotEquals(piece, "") {
    SamuraiOSLog.Info("minimap: the game asked for the " + piece + "'s fade-out; none while on the tablet");
    return new inkAnimDef();
  }
  return wrappedMethod();
}

// The end of a hide animation, which would hide the piece: skipped while on the tablet.
@wrapMethod(inkHUDGameController)
protected cb func OnHideAnimationFinished(anim: ref<inkAnimProxy>) -> Bool {
  let piece = SamuraiOSHudPieces.OnTablet(this);
  if NotEquals(piece, "") {
    SamuraiOSLog.Info("minimap: the " + piece + "'s hide animation ended; kept shown on the tablet");
    return true;
  }
  return wrappedMethod(anim);
}

// The HUD quest tracker (hidden while the MAP app shows our objectives).
@wrapMethod(QuestTrackerGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let pieces = SamuraiOSHudPieces.Get();
  if IsDefined(pieces) {
    pieces.quest = this;
    pieces.questHidden = false;
    SamuraiOSLog.Info("minimap: found the HUD quest tracker");
  }
  return result;
}
