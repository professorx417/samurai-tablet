// SamuraiOS panel: draws on the floating hologram panel below the tablet.
//
// The panel entity is spawned, attached and placed by the Lua companion
// (the CET mod SamuraiOS, modules\panel.lua); its UI is SamuraiOS's own blank UI file
// (samuraios\panel\panel.inkwidget: one empty 2000 x 1200 canvas, no game controller).
// The Lua side asks ShouldShow() every frame and hands over the panel's UI component
// ("ui") to Update(), which redraws only when something changed.
//
// WHAT IT SHOWS: the dialogue reply choices, while you are talking on the tablet - the
// tablet in your hand and a call ringing or running (the same condition that hides the
// game's floating copy, HudHide.reds). Read only: picking stays with the game's own
// scroll and select; the panel follows the game's selection.
//
// THE GAME'S OWN LIST, MOVED (UseGameList): the game's choice list container ("hubVert",
// dialogWidgetGameController's root) is taken off the HUD onto this panel, fitted to it,
// and given back exactly as found (parent, place, anchor, margin, scale) when the replies
// go, the panel is hidden or removed, or the panel's UI is set up again. The whole
// container moves, never one list's "hub" widget: vr-world-ui found that the game reuses
// those and crashed when one was taken (port 0.2.7, 2026-12-01). It is taken only once
// the panel's UI has settled (the game sets it up again just after it is switched on,
// which would drop anything put in it). Only the game's widget shows: no backing of ours;
// it sits at the top of the panel, centred left to right, scaled to fit (at most MaxListScale),
// and is hidden on its first frame there (Fit). While it is here, HudHide leaves its opacity
// alone (Lend); back on the HUD it is hidden again. If another mod has it (vr-world-ui's
// holder), or takes it from here, it is left where it is and our own drawing shows.
//
// OUR OWN DRAWING (the fallback, when the game's list is not known or not ours to take),
// one for one with the game's choice list (dialogWidgetGameController,
// DialogHubLogicController, DialogChoiceLogicController):
//   data      UIInteractions blackboard: DialogChoiceHubs (hubs, each a title and its
//             choices), ActiveChoiceHubID and SelectedIndex (the selected choice)
//   order     hubs in order, each its title (if any) then its choices
//   text      the choice's caption tags, else a leading "[Tag]" in its text, then the text
//   colour    quest-important yellow, possessed (Johnny) red, the rest cyan
//   selected  a filled bar in that colour, dark text; the others a thin edge
//   dimmed    40% for inactive, failed checks, and already-read non-quest choices
//   locked    the hub's phone lock: greyed

module SamuraiOS.Panel
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.Phone.*
import SamuraiOS.HudHide.*
import SamuraiOS.Minimap.*   // SamuraiOSMovedWidget: one HUD element moved, and put back

public class SamuraiOSPanelSystem extends ScriptableSystem {
  // The game's choice list container (dialogWidgetGameController's root), and it moved here.
  private let m_gameList: wref<inkWidget>;
  private let m_moved: ref<SamuraiOSMovedWidget>;
  private let m_stage: wref<inkCanvas>;   // our full-panel canvas holding the list
  private let m_fitted: String;           // the list's size and scale last logged
  private let m_fits: Int32;              // fits since it was moved here (hidden on the first)
  private let m_refusedLogged: Bool;
  private let m_drawn: String;   // what is on the panel now (to redraw only on change)
  private let m_logged: String;  // the choices last written to the log (once per set)
  // The countdown on timed choices (updated every frame while shown).
  private let m_timer: wref<IVisualizerTimeProvider>;
  private let m_timerBar: wref<inkRectangle>;
  private let m_timerText: wref<inkText>;
  private let m_timerWidth: Float;
  private let m_timerHeight: Float;

  // About how wide one character of the panel's font (Rajdhani) is, as a share of the font
  // size: measured in game at about 0.39 ("What's life like in a human's world?", 36
  // characters at 90 px, about 1250 px wide), plus a margin so a line is never
  // estimated shorter than it is. Decides when a choice wraps onto another line.
  public static func CharWidth() -> Float { return 0.45; }

  // The selected choice's bar, drawn dimmer than its colour: the panel's screen material
  // glows (emissive), and a full-strength yellow bar was glaring.
  public static func BarStrength() -> Float { return 0.6; }

  // A new panel was spawned (its UI is empty): draw it afresh next time.
  public final func Forget() -> Void { this.m_drawn = ""; }

  // true: the game's own list is moved onto the panel; false: always our own drawing.
  public static func UseGameList() -> Bool { return true; }
  // The game's list is never shown larger than this (it is fitted to the panel below that).
  public static func MaxListScale() -> Float { return 2.0; }

  public static func Get() -> ref<SamuraiOSPanelSystem> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Panel.SamuraiOSPanelSystem") as SamuraiOSPanelSystem;
  }

  // The game built its choice list (a new game or a load builds a new one).
  public final func SetGameList(list: wref<inkWidget>) -> Void {
    if this.m_gameList == list { return; }
    this.GiveBack("the game built a new choice list");
    this.m_gameList = list;
    SamuraiOSLog.Info("reply panel: found the game's choice list ('" + NameToString(list.GetName()) + "')");
  }

  // The game's own list is on the panel now.
  public final func ShowsGameList() -> Bool {
    let moved = this.m_moved;
    return IsDefined(moved) && moved.IsMoved();
  }

  // Gives the game's list back to its place on the HUD, if it is here. Called by the Lua
  // companion before the panel is hidden or removed, and here when the panel's UI is reset.
  public final func GiveBack(reason: String) -> Void {
    let moved = this.m_moved;
    this.m_moved = null;
    this.m_drawn = "";
    if !IsDefined(moved) || !moved.IsMoved() { return; }
    if moved.IsStillHere() {
      moved.PutBack(reason);
    } else if moved.IsOrphaned() {
      // Its holder went with a rebuilt screen (a car camera switch): back to its HUD place, and
      // taken again from there on the next frame (ShowGameList), not lost (2026-12-17).
      moved.PutBack("its place on the panel went with a rebuilt screen; " + reason);
    } else {
      moved.Drop("someone else has it now; " + reason);
    }
    let hide = SamuraiOSHudHide.Get();
    if IsDefined(hide) { hide.Unlend(); }
    let stage = this.m_stage;
    if IsDefined(stage) {
      let parent = stage.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) { parent.RemoveChild(stage); }
    }
    this.m_stage = null;
  }

  // Shows the game's own list on the panel (moving it here if needed). False when it
  // cannot: then our own drawing shows instead.
  private final func ShowGameList(root: ref<inkCompoundWidget>, size: Vector2, settled: Bool) -> Bool {
    let list = this.m_gameList;
    if !SamuraiOSPanelSystem.UseGameList() || !IsDefined(list) {
      if this.ShowsGameList() { this.GiveBack("the game's list is not known"); }
      return false;
    }
    let moved = this.m_moved;
    if IsDefined(moved) && moved.IsMoved() {
      let stage = this.m_stage;
      if !moved.IsStillHere() {
        // Not on the panel now: another mod took it (left with them), or a rebuilt screen left it
        // in no tree (put back on the HUD, taken again next frame): GiveBack tells the two apart.
        this.GiveBack("it was taken from the panel");
        return false;
      }
      if !IsDefined(stage) || stage.GetParentWidget() != root {
        // The panel's UI was set up again: back to the HUD, taken again below once settled.
        this.GiveBack("the panel's UI was set up again");
      } else {
        this.Fit(size);
        moved.Keep();
        return true;
      }
    }
    // Only from the game's own place, never from another mod's holder.
    let home = list.GetParentWidget();
    if !IsDefined(home) { return false; }
    if StrBeginsWith(NameToString(home.GetName()), "VRWorldUI") {
      if !this.m_refusedLogged {
        this.m_refusedLogged = true;
        SamuraiOSLog.Info("reply panel: the game's choice list is in vr-world-ui's holder; drawing our own instead");
      }
      return false;
    }
    this.m_refusedLogged = false;
    // Until the panel's UI has settled, show nothing (the game's list waits on the HUD, hidden).
    if !settled {
      if root.GetNumChildren() > 0 { root.RemoveAllChildren(); }
      this.m_drawn = "";
      return true;
    }

    root.RemoveAllChildren();
    this.m_timer = null;
    this.m_timerBar = null;
    this.m_timerText = null;
    let stage = new inkCanvas();
    stage.SetName(n"samuraios_reply_stage");
    stage.SetAnchor(inkEAnchor.TopLeft);
    stage.SetSize(size.X, size.Y);
    stage.SetInteractive(false);
    stage.SetOpacity(0.0);   // shown from the second fit (Fit)
    this.m_fits = 0;
    stage.Reparent(root);
    this.m_stage = stage;
    // Nothing of ours behind it: only the game's own widget shows on the panel.

    let m = new SamuraiOSMovedWidget();
    m.label = "game's choice list";
    m.topic = "reply panel";
    m.freeTranslation = true;   // the game animates its list in place
    let pad = size.Y * 0.06;
    if !m.MoveInto(list, stage, 1.0, pad, pad) {
      this.GiveBack("it could not be moved");
      return false;
    }
    this.m_moved = m;
    let hide = SamuraiOSHudHide.Get();
    if IsDefined(hide) { hide.Lend(list); }
    this.m_fitted = "";
    m.LogLayout();
    this.Fit(size);
    return true;
  }

  // Scales the game's list to fit the panel and places it there (it grows and shrinks with
  // its choices, so this follows it every frame).
  //
  // 2026-12-06: at the TOP of the panel (centred left to right), so the replies sit close
  // under the tablet. They were centred up and down: a usual list (917 x 304 at scale 2)
  // then started 296 px down the 1200 px panel, about 4.4 cm below its top edge; now 72 px.
  // A list that changes size now grows and shrinks at its bottom edge only.
  //
  // 2026-12-06: HIDDEN ON ITS FIRST FRAME here. In the frame it is moved onto the panel the
  // game has not laid it out yet and reports the size of its box, 600 x 600; its real size
  // (e.g. 917 x 304) arrives the next frame (log, 14:42:32 and 14:42:50). It was drawn for
  // that one frame from the wrong size, a flash higher up the panel before it dropped into
  // place (the user). The stage stays clear until the second fit.
  private final func Fit(size: Vector2) -> Void {
    let moved = this.m_moved;
    let list = IsDefined(moved) ? moved.Widget() : null;
    let inner = IsDefined(moved) ? moved.Inner() : null;
    if !IsDefined(list) || !IsDefined(inner) { return; }
    let d = list.GetDesiredSize();
    if d.X < 8.0 || d.Y < 8.0 || d.X > 8000.0 || d.Y > 8000.0 { d = SamuraiOSMovedWidget.SizeOf(list); }
    let pad = size.Y * 0.06;
    let scale = MinF(MinF((size.X - 2.0 * pad) / d.X, (size.Y - 2.0 * pad) / d.Y), SamuraiOSPanelSystem.MaxListScale());
    inner.SetSize(d.X, d.Y);
    inner.SetScale(new Vector2(scale, scale));
    // The holder scales from its top-left corner: half the leftover width in from the left,
    // the padding down from the top.
    inner.SetMargin(inkMargin((size.X - d.X * scale) / 2.0, pad, 0.0, 0.0));
    this.m_fits += 1;
    let stage = this.m_stage;
    if IsDefined(stage) {
      stage.SetOpacity(this.m_fits >= 2 ? 1.0 : 0.0);
      if this.m_fits == 2 {
        SamuraiOSLog.Info("reply panel: shown from its second frame on the panel (" + ToString(RoundF(d.X)) + " x "
          + ToString(RoundF(d.Y)) + ")");
      }
    }
    let key = ToString(RoundF(d.X)) + " x " + ToString(RoundF(d.Y));
    if NotEquals(key, this.m_fitted) {
      this.m_fitted = key;
      SamuraiOSLog.Info("reply panel: the game's list is " + key + " (desired), shown at scale " + ToString(scale)
        + " on the " + ToString(RoundF(size.X)) + " x " + ToString(RoundF(size.Y)) + " panel");
    }
  }

  // Talking on the tablet: tablet in hand, a call ringing or running, choices on screen.
  public final func ShouldShow() -> Bool {
    if !SamuraiOSHudHide.TabletOut() || !SamuraiOSPhone.CallActive() { return false; }
    let hubs: DialogChoiceHubs;
    let active: Int32;
    let selected: Int32;
    return this.ReadChoices(hubs, active, selected) && ArraySize(hubs.choiceHubs) > 0;
  }

  private final func ReadChoices(out hubs: DialogChoiceHubs, out active: Int32, out selected: Int32) -> Bool {
    let boards = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    if !IsDefined(boards) { return false; }
    let def = GetAllBlackboardDefs().UIInteractions;
    let bb = boards.Get(def);
    if !IsDefined(bb) { return false; }
    let v = bb.GetVariant(def.DialogChoiceHubs);
    if !IsDefined(v) { return false; }
    hubs = FromVariant<DialogChoiceHubs>(v);
    active = bb.GetInt(def.ActiveChoiceHubID);
    selected = bb.GetInt(def.SelectedIndex);
    return true;
  }

  // The choice's tag and text, as the game's choice list splits them.
  private final func Split(choice: ListChoiceData, out tag: String, out text: String) -> Void {
    tag = GetCaptionTagsFromArray(choice.captionParts.parts);
    text = choice.localizedName;
    if Equals(tag, "") && StrBeginsWith(text, "[") {
      let t: String;
      let rest: String;
      if StrSplitFirst(text, "]", t, rest) {
        tag = StrFrontToUpper(StrAfterFirst(t, "["));
        text = rest;
        if StrBeginsWith(text, " ") { text = StrAfterFirst(text, " "); }
      }
    }
  }

  private final func IsDimmed(type: ChoiceTypeWrapper) -> Bool {
    return ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.Inactive)
      || ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.CheckFailed)
      || !ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.QuestImportant)
        && ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.AlreadyRead)
        && !ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.Glowline);
  }

  private final func ColourOf(type: ChoiceTypeWrapper, locked: Bool) -> HDRColor {
    if locked { return SamuraiOSStyle.Dim(); }
    if ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.QuestImportant) { return SamuraiOSStyle.Highlight(); }
    if ChoiceTypeWrapper.IsType(type, gameinteractionsChoiceType.PossessedDialog) { return SamuraiOSStyle.Label(); }
    return SamuraiOSStyle.Accent();
  }

  // Shows the game's own list on the panel, else redraws ours if the choices or the
  // selection changed. `settled`: the panel's UI has been on long enough that the game will
  // not set it up again (the Lua companion: half a second and a bit). True when the UI is ready.
  public final func Update(component: ref<IComponent>, settled: Bool) -> Bool {
    let ui = component as IWorldWidgetComponent;
    if !IsDefined(ui) { return false; }
    let root = ui.GetWidget() as inkCompoundWidget;
    if !IsDefined(root) { return false; }
    let size = root.GetSize();
    if size.X < 10.0 || size.Y < 10.0 {
      // A world UI draws at its root's size (the UI file sets it; this covers an old build).
      size = new Vector2(2000.0, 1200.0);
      root.SetSize(size);
    }

    let hubs: DialogChoiceHubs;
    let active: Int32;
    let selected: Int32;
    if !this.ReadChoices(hubs, active, selected) { return true; }

    if this.ShowGameList(root, size, settled) { return true; }

    // What would be drawn, as one string: redraw only when it differs.
    let timer = this.TimeProvider(hubs);
    let key = ToString(active) + "/" + ToString(selected) + "/timed " + ToString(IsDefined(timer));
    let lines = 0;
    for hub in hubs.choiceHubs {
      key += "|" + ToString(hub.id) + ":" + hub.title + ":" + ToString(hub.isPhoneLockActive);
      if StrLen(hub.title) > 0 { lines += 1; }
      for choice in hub.choices {
        key += ";" + choice.localizedName + "#" + this.CaptionKey(choice)
          + "#" + ToString(this.IsDimmed(choice.type)) + ToString(ChoiceTypeWrapper.IsType(choice.type, gameinteractionsChoiceType.QuestImportant))
          + ToString(ChoiceTypeWrapper.IsType(choice.type, gameinteractionsChoiceType.PossessedDialog));
        lines += 1;
      }
    }
    // An empty UI (just set up again by the game) is always drawn.
    if NotEquals(key, this.m_drawn) || root.GetNumChildren() == 0 {
      this.m_drawn = key;
      this.Draw(root, size, hubs, active, selected, lines, timer);
    }
    this.UpdateTimer();
    return true;
  }

  // ---- the countdown on timed choices (as DialogHubLogicController.SetupTimeBar and
  // DialogChoiceTimerController: the game's time provider gives the duration and the
  // progress so far, 0..1; the bar shows what is left, with the seconds left).

  private final func TimeProvider(hubs: DialogChoiceHubs) -> wref<IVisualizerTimeProvider> {
    for hub in hubs.choiceHubs {
      if IsDefined(hub.timeProvider) { return hub.timeProvider; }
      for choice in hub.choices {
        if IsDefined(choice.timeProvider) { return choice.timeProvider; }
      }
    }
    return null;
  }

  private final func UpdateTimer() -> Void {
    let timer = this.m_timer;
    let bar = this.m_timerBar;
    if !IsDefined(timer) || !IsDefined(bar) { return; }
    let left = ClampF(1.0 - timer.GetCurrentProgress(), 0.0, 1.0);
    bar.SetSize(this.m_timerWidth * left, this.m_timerHeight);
    let text = this.m_timerText;
    if IsDefined(text) {
      let seconds = RoundF(left * timer.GetDuration());
      text.SetText(seconds < 10 ? "00:0" + ToString(seconds) : "00:" + ToString(seconds));
    }
  }

  // ---- caption parts (as DialogChoiceLogicController.SetCaptionParts and
  // CaptionImageIconsLogicController): icons, skill checks, payments, life paths.

  private final func CaptionKey(choice: ListChoiceData) -> String {
    let key = GetCaptionTagsFromArray(choice.captionParts.parts);
    for part in choice.captionParts.parts {
      key += "," + ToString(EnumInt(part.GetType()));
      let blue = part as InteractionChoiceCaptionBluelinePart;
      if IsDefined(blue) && IsDefined(blue.blueline) && ArraySize(blue.blueline.parts) > 0 {
        let first = blue.blueline.parts[0];
        key += ToString(first.passed);
        let build = first as BuildBluelinePart;
        if IsDefined(build) { key += ToString(build.m_lhsValue) + "/" + ToString(build.m_rhsValue); }
        let pay = first as PaymentBluelinePart;
        if IsDefined(pay) { key += "$" + ToString(pay.m_paymentMoney); }
      }
    }
    return key;
  }

  // An icon from a caption icon record (its texture part, else its map pin variant).
  private final func AddIcon(line: ref<inkCompoundWidget>, record: wref<ChoiceCaptionIconPart_Record>, size: Float,
    colour: HDRColor) -> Float {
    if !IsDefined(record) { return 0.0; }
    let image = new inkImage();
    image.SetSize(size, size);
    image.SetFitToContent(false);
    image.SetInteractive(false);
    image.SetTintColor(colour);
    image.SetMargin(inkMargin(0.0, 0.0, size * 0.25, 0.0));
    image.SetVAlign(inkEVerticalAlign.Center);
    let tex = record.TexturePartID();
    if IsDefined(tex) && TDBID.IsValid(tex.GetID()) && tex.GetID() != t"ChoiceCaptionParts.None" {
      image.SetAtlasResource(tex.AtlasResourcePath());
      image.SetTexturePart(tex.AtlasPartName());
    } else {
      let part = MappinUIUtils.MappinToTexturePart(record.MappinVariant().Type());
      if Equals(part, n"invalid") || Equals(part, n"None") { return 0.0; }
      image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
      image.SetTexturePart(part);
    }
    image.Reparent(line);
    return size * 1.25;
  }

  // A button / arrow icon from the game's input icons (the atlas the game's choice list
  // uses for its hint, icons_durango.inkatlas). Not placed yet.
  private final func HintImage(part: CName, size: Float, colour: HDRColor) -> ref<inkImage> {
    let image = new inkImage();
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\input\\icons_durango.inkatlas");
    image.SetTexturePart(part);
    image.SetSize(size, size);
    image.SetFitToContent(false);
    image.SetInteractive(false);
    image.SetTintColor(colour);
    return image;
  }

  // About how wide a choice's line is at a font size: its caption parts (as AddCaptions
  // draws them) and its text. Used to pick the one font size that fits every line.
  private final func EstimateLine(choice: ListChoiceData, font: Int32, iconSize: Float) -> Float {
    let f = Cast<Float>(font);
    let width = 0.0;
    for part in choice.captionParts.parts {
      let type = part.GetType();
      if Equals(type, gamedataChoiceCaptionPartType.Icon) {
        width += iconSize * 1.25;
      } else if Equals(type, gamedataChoiceCaptionPartType.Blueline) {
        let blue = part as InteractionChoiceCaptionBluelinePart;
        if IsDefined(blue) && IsDefined(blue.blueline) && ArraySize(blue.blueline.parts) > 0 {
          let first = blue.blueline.parts[0];
          let life = first as LifePathBluelinePart;
          let build = first as BuildBluelinePart;
          let pay = first as PaymentBluelinePart;
          if IsDefined(life) && life.passed {
            width += iconSize * 1.25 + Cast<Float>(StrLen(GetLocalizedTextByKey(life.m_record.DisplayName()))) * f * SamuraiOSPanelSystem.CharWidth() + f * 0.5;
          } else if IsDefined(build) {
            let level = build.passed ? ToString(build.m_lhsValue) : ToString(build.m_lhsValue) + " / " + ToString(build.m_rhsValue);
            width += iconSize * 1.25 + Cast<Float>(StrLen(level)) * f * SamuraiOSPanelSystem.CharWidth() + f * 0.5;
          } else if IsDefined(pay) {
            width += Cast<Float>(StrLen("€$" + ToString(pay.m_paymentMoney))) * f * SamuraiOSPanelSystem.CharWidth() + f * 0.5;
          }
        }
      }
    }
    let tag: String;
    let text: String;
    this.Split(choice, tag, text);
    let shown = text;
    if StrLen(tag) > 0 { shown = "[" + StrUpper(tag) + "] " + text; }
    return width + Cast<Float>(StrLen(shown)) * f * SamuraiOSPanelSystem.CharWidth();
  }

  private final func AddChipText(line: ref<inkCompoundWidget>, text: String, font: Int32, colour: HDRColor) -> Float {
    let t = SamuraiOSStyle.Text(line, text, font, colour);
    t.SetVAlign(inkEVerticalAlign.Center);
    t.SetMargin(inkMargin(0.0, 0.0, Cast<Float>(font) * 0.5, 0.0));
    return Cast<Float>(StrLen(text)) * Cast<Float>(font) * SamuraiOSPanelSystem.CharWidth() + Cast<Float>(font) * 0.5;
  }

  // The caption parts before the text; returns about how wide they are.
  private final func AddCaptions(line: ref<inkCompoundWidget>, choice: ListChoiceData, iconSize: Float, font: Int32,
    colour: HDRColor) -> Float {
    let width = 0.0;
    for part in choice.captionParts.parts {
      let type = part.GetType();
      if Equals(type, gamedataChoiceCaptionPartType.Icon) {
        width += this.AddIcon(line, (part as InteractionChoiceCaptionIconPart).iconRecord, iconSize, colour);
      } else if Equals(type, gamedataChoiceCaptionPartType.Blueline) {
        let blue = part as InteractionChoiceCaptionBluelinePart;
        if IsDefined(blue) && IsDefined(blue.blueline) && ArraySize(blue.blueline.parts) > 0 {
          let first = blue.blueline.parts[0];
          let life = first as LifePathBluelinePart;
          let build = first as BuildBluelinePart;
          let pay = first as PaymentBluelinePart;
          if IsDefined(life) {
            // A life path line the player does not have is not shown at all (as the game).
            if life.passed {
              width += this.AddIcon(line, life.m_record.CaptionIcon(), iconSize, colour);
              width += this.AddChipText(line, StrUpper(GetLocalizedTextByKey(life.m_record.DisplayName())), font, colour);
            }
          } else if IsDefined(build) {
            // Skill check: the attribute's icon and the player's level; failed: "level / needed", red.
            let checkColour = build.passed ? colour : SamuraiOSStyle.Label();
            width += this.AddIcon(line, build.m_record.CaptionIcon(), iconSize, checkColour);
            let level = build.passed ? ToString(build.m_lhsValue) : ToString(build.m_lhsValue) + " / " + ToString(build.m_rhsValue);
            width += this.AddChipText(line, level, font, checkColour);
          } else if IsDefined(pay) {
            // Payment: the price; red when V cannot pay it.
            width += this.AddChipText(line, "€$" + ToString(pay.m_paymentMoney), font, pay.passed ? colour : SamuraiOSStyle.Label());
          }
        }
      }
    }
    return width;
  }

  private final func Draw(root: ref<inkCompoundWidget>, size: Vector2, hubs: DialogChoiceHubs,
    active: Int32, selected: Int32, lines: Int32, timer: wref<IVisualizerTimeProvider>) -> Void {
    root.RemoveAllChildren();
    let w = size.X;
    let h = size.Y;

    // The design system's panel (red: information), on a faint see-through dark backing.
    let box = SamuraiOSUi.PanelFilled(root, w, h, new HDRColor(0.02, 0.03, 0.05, 0.55), SamuraiOSStyle.Label());
    box.SetInteractive(false);

    let pad = h * 0.06;
    let gap = h * 0.02;
    let y = pad;

    // Timed choices: a countdown strip across the top - the bar shrinks as time runs out,
    // the seconds left at its right (yellow, like the game's).
    this.m_timer = timer;
    this.m_timerBar = null;
    this.m_timerText = null;
    if IsDefined(timer) {
      let stripH = h * 0.07;
      this.m_timerHeight = stripH * 0.35;
      let secondsW = h * 0.22;
      this.m_timerWidth = w - 2.0 * pad - secondsW;
      let track = new inkRectangle();
      track.SetAnchor(inkEAnchor.TopLeft);
      track.SetMargin(inkMargin(pad, y + (stripH - this.m_timerHeight) / 2.0, 0.0, 0.0));
      track.SetSize(this.m_timerWidth, this.m_timerHeight);
      track.SetTintColor(SamuraiOSStyle.FaintEdge());
      track.SetInteractive(false);
      track.Reparent(box);
      let bar = new inkRectangle();
      bar.SetAnchor(inkEAnchor.TopLeft);
      bar.SetMargin(inkMargin(pad, y + (stripH - this.m_timerHeight) / 2.0, 0.0, 0.0));
      bar.SetSize(this.m_timerWidth, this.m_timerHeight);
      bar.SetTintColor(SamuraiOSStyle.Highlight());
      bar.SetInteractive(false);
      bar.Reparent(box);
      this.m_timerBar = bar;
      let seconds = SamuraiOSStyle.Text(box, "", Max(RoundF(stripH * 0.8), 10), SamuraiOSStyle.Highlight());
      seconds.SetAnchor(inkEAnchor.TopRight);
      seconds.SetAnchorPoint(1.0, 0.0);
      seconds.SetMargin(inkMargin(0.0, y, pad, 0.0));
      this.m_timerText = seconds;
      y += stripH + gap;
    }

    // ONE FONT SIZE, ALWAYS: a long choice wraps onto more lines and its row grows taller
    // (up to 3 lines). Only if a set needs more height than the panel has does everything
    // shrink together, once, for that set.
    // Fixed columns on every row, as the game's list: the button hint on the LEFT (its
    // button, and an up / down arrow column beside it), then the text, so the text lines up.
    let scale = 1.0;
    let font = RoundF(h * 0.075);   // 90 on the 1200-tall canvas
    let lineH = SamuraiOSMetrics.LineH(font);
    let rowPad = Cast<Float>(font) * 0.25;
    let edge = MaxF(lineH * 0.06, 3.0);
    let hintSize = lineH * 0.8;
    let arrowSize = lineH * 0.42;
    let hintCol = edge * 3.0 + hintSize + arrowSize + edge * 3.0;
    let textW = w - 2.0 * pad - hintCol - edge * 3.0;
    let iconSize = lineH * 0.8;

    // How many lines each choice needs at that size, and whether they all fit.
    let lineCounts: array<Int32>;
    let needH = 0.0;
    for hub in hubs.choiceHubs {
      if StrLen(hub.title) > 0 { needH += lineH + gap; }
      for choice in hub.choices {
        let n = Clamp(CeilF(this.EstimateLine(choice, font, iconSize) / textW), 1, 3);
        ArrayPush(lineCounts, n);
        needH += Cast<Float>(n) * lineH + 2.0 * rowPad + gap;
      }
    }
    let room = h - y - pad + gap;
    if needH > room {
      scale = room / needH;
      font = Max(FloorF(Cast<Float>(font) * scale), 12);
      lineH *= scale; rowPad *= scale; hintSize *= scale; arrowSize *= scale; iconSize *= scale;
      gap *= scale;
    }
    let titleSize = Max(RoundF(lineH * 0.6), 10);

    // For the button hint: every choice's place across all hubs (as the game's list).
    let total = 0;
    for hub in hubs.choiceHubs { total += ArraySize(hub.choices); }
    let index = 0;
    let hubIndex = 0;

    for hub in hubs.choiceHubs {
      if StrLen(hub.title) > 0 {
        let title = SamuraiOSStyle.Text(box, StrUpper(hub.title), titleSize, SamuraiOSStyle.Label());
        title.SetAnchor(inkEAnchor.TopLeft);
        title.SetMargin(inkMargin(pad, y + lineH * 0.15, 0.0, 0.0));
        y += lineH + gap;
      }
      let i = 0;
      for choice in hub.choices {
        let isSelected = hub.id == active && i == selected;
        let colour = this.ColourOf(choice.type, hub.isPhoneLockActive);
        let lineCount = lineCounts[index];
        let rowH = Cast<Float>(lineCount) * lineH + 2.0 * rowPad;
        let row = new inkCanvas();
        row.SetAnchor(inkEAnchor.TopLeft);
        row.SetMargin(inkMargin(pad, y, 0.0, 0.0));
        row.SetSize(w - 2.0 * pad, rowH);
        row.SetInteractive(false);
        row.Reparent(box);
        if this.IsDimmed(choice.type) { row.SetOpacity(0.4); }

        let bar = new inkRectangle();
        bar.SetInteractive(false);
        bar.SetTintColor(colour);
        if isSelected {
          SamuraiOSStyle.Fill(bar);
          let k = SamuraiOSPanelSystem.BarStrength();
          bar.SetTintColor(new HDRColor(colour.Red * k, colour.Green * k, colour.Blue * k, colour.Alpha));
        } else {
          bar.SetAnchor(inkEAnchor.LeftFillVerticaly);
          bar.SetSize(edge, rowH);
        }
        bar.Reparent(row);

        let tag: String;
        let text: String;
        this.Split(choice, tag, text);
        let shown = text;
        if StrLen(tag) > 0 { shown = "[" + StrUpper(tag) + "] " + text; }
        let textColour = colour;
        if isSelected { textColour = SamuraiOSStyle.Background(); }

        // The button hint, in the left column (as the game's InteractionsInputView):
        //   the first choice while no hub is active: the d-pad up/down icon, no arrows;
        //   a choice with its own button (inputActionName): that button (the game's "y");
        //   otherwise the game's default "x".
        // Shown on the selected choice, and always on those two kinds. Beside the button,
        // an arrow column: up when there are choices above, down when below, both between.
        let overridden = hubIndex == 0 && i == 0 && active == -1;
        let dedicated = NotEquals(choice.inputActionName, n"None");
        if isSelected || dedicated || overridden {
          let part = n"x";
          if overridden { part = n"dpad_up_down"; } else { if dedicated { part = n"y"; } }
          let button = this.HintImage(part, hintSize, new HDRColor(1.0, 1.0, 1.0, 1.0));   // its own colours: tinted, its letter disappeared
          button.SetAnchor(inkEAnchor.CenterLeft);
          button.SetAnchorPoint(0.0, 0.5);
          button.SetMargin(inkMargin(edge * 3.0, 0.0, 0.0, 0.0));
          button.Reparent(row);
          if !overridden {
            let arrowX = edge * 3.0 + hintSize + edge;
            if index != 0 {
              let up = this.HintImage(n"arrow_up", arrowSize, textColour);
              up.SetAnchor(inkEAnchor.CenterLeft);
              up.SetAnchorPoint(0.0, 1.0);
              up.SetMargin(inkMargin(arrowX, 0.0, 0.0, 0.0));
              up.Reparent(row);
            }
            if index != total - 1 {
              let down = this.HintImage(n"arrow_down", arrowSize, textColour);
              down.SetAnchor(inkEAnchor.CenterLeft);
              down.SetAnchorPoint(0.0, 0.0);
              down.SetMargin(inkMargin(arrowX, 0.0, 0.0, 0.0));
              down.Reparent(row);
            }
          }
        }

        // The text column: the caption parts (checks, prices, icons), then the text, in
        // the one font size, wrapping onto as many lines as its row was given.
        let line = new inkHorizontalPanel();
        line.SetAnchor(inkEAnchor.CenterLeft);
        line.SetAnchorPoint(0.0, 0.5);
        line.SetMargin(inkMargin(hintCol, 0.0, 0.0, 0.0));
        line.SetInteractive(false);
        line.Reparent(row);
        let used = this.AddCaptions(line, choice, iconSize, font, textColour);
        let labelW = MaxF(textW - used, lineH);
        let label = SamuraiOSStyle.Text(line, shown, font, textColour);
        label.SetWrapping(true, labelW);
        label.SetFitToContent(false);
        label.SetSize(labelW, Cast<Float>(lineCount) * lineH);
        label.textOverflowPolicy = textOverflowPolicy.DotsEndLastLine;   // only if the estimate fell short
        label.SetHorizontalAlignment(textHorizontalAlignment.Left);
        label.SetVerticalAlignment(textVerticalAlignment.Center);
        label.SetVAlign(inkEVerticalAlign.Center);

        y += rowH + gap;
        i += 1;
        index += 1;
      }
      hubIndex += 1;
    }
    // Each choice's own flags from the game, once per set of choices: to check the
    // colours against the game's data (quest = yellow, possessed = red).
    let set = "";
    for hub in hubs.choiceHubs {
      for choice in hub.choices { set += choice.localizedName + "|"; }
    }
    if NotEquals(set, this.m_logged) {
      this.m_logged = set;
      for hub in hubs.choiceHubs {
        for choice in hub.choices {
          let tag: String;
          let text: String;
          this.Split(choice, tag, text);
          SamuraiOSLog.Info("reply panel: '" + text + "' quest " + ToString(ChoiceTypeWrapper.IsType(choice.type, gameinteractionsChoiceType.QuestImportant))
            + ", already read " + ToString(ChoiceTypeWrapper.IsType(choice.type, gameinteractionsChoiceType.AlreadyRead))
            + ", possessed " + ToString(ChoiceTypeWrapper.IsType(choice.type, gameinteractionsChoiceType.PossessedDialog))
            + ", dimmed " + ToString(this.IsDimmed(choice.type)));
        }
      }
    }
  }
}

// The game's dialogue choice list: its root ("hubVert") is what moves onto the panel.
@wrapMethod(dialogWidgetGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let panel = SamuraiOSPanelSystem.Get();
  if IsDefined(panel) { panel.SetGameList(this.GetRootWidget()); }
  return result;
}

// THE SELECTION BAR ON THE PANEL. The game shows a choice being selected with a wipe: a
// LinearWipe effect on the row's text and on its selected bar, animated from 0 to 1 (selected)
// or 1 to 0 (no longer selected) (DialogChoiceLogicController.AnimateSelection). On the panel
// those wipes stopped part-way: the selected bar covered only the start of its text, and the
// row left behind kept a block over its start (captures 2026-12-02 15:06:16 to 15:06:42).
// So while the list is on the panel, a selection change is shown at once: the game's wipe is
// stopped and set to where it would have ended. On the HUD nothing changes. Logged: where the
// last wipe had stopped, to see whether the game's animations still finish on the panel.
@wrapMethod(DialogChoiceLogicController)
public final func AnimateSelection() {
  let changing = NotEquals(this.m_prevIsSelected, this.m_isSelected) && !this.m_isPreserveSelectionFadeOut;
  let before = -1.0;
  if changing && IsDefined(this.m_InActiveTextRoot) {
    before = this.m_InActiveTextRoot.GetEffectParamValue(inkEffectType.LinearWipe, n"LinearWipe_0", n"transition");
  }
  wrappedMethod();
  if !changing { return; }
  let panel = SamuraiOSPanelSystem.Get();
  if !IsDefined(panel) || !panel.ShowsGameList() { return; }
  let end = this.m_isSelected ? 1.0 : 0.0;
  if IsDefined(this.m_animActiveTextProxy) { this.m_animActiveTextProxy.Stop(); }
  if IsDefined(this.m_animSelectedBgProxy) { this.m_animSelectedBgProxy.Stop(); }
  if IsDefined(this.m_animSelectedJohnnyBgProxy) { this.m_animSelectedJohnnyBgProxy.Stop(); }
  if IsDefined(this.m_InActiveTextRoot) {
    this.m_InActiveTextRoot.SetEffectParamValue(inkEffectType.LinearWipe, n"LinearWipe_0", n"transition", end);
  }
  if IsDefined(this.m_SelectedBg) {
    this.m_SelectedBg.SetEffectParamValue(inkEffectType.LinearWipe, n"LinearWipe_0", n"transition", end);
  }
  if IsDefined(this.m_SelectedBgJohnny) {
    this.m_SelectedBgJohnny.SetEffectParamValue(inkEffectType.LinearWipe, n"LinearWipe_0", n"transition", end);
  }
  if SamuraiOSLog.IsDebug() {
    SamuraiOSLog.Debug("reply panel: '" + inkTextRef.GetText(this.m_ActiveTextRef) + "' "
      + (this.m_isSelected ? "selected" : "no longer selected") + "; its wipe was at " + ToString(before)
      + " (where the last one stopped), set to " + ToString(end));
  }
}
