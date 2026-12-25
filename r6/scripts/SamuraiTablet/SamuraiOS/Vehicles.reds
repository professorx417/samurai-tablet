// SamuraiOS Vehicles app: pick one of V's vehicles and call it.
//
// LAYOUT (responsive, same shape as Radio). A wide app area puts a grid of
// vehicle tiles on the left two thirds and the "selected" panel on the right
// third; a square or tall one puts the panel on top. Tiles are landscape-shaped
// (vehicle pictures are wide). The grid scrolls (2026-12-16; Scroll.reds,
// SamuraiOSScrollGrid): every vehicle is drawn, a finger drags the list and slim
// up / down arrows beside it jump to its ends. Until then it was
// paged, and a page turn redrew the screen.
//
//   tile:  favorite heart (left, the game's), CAR / BIKE / ARMED tag (right), picture, name,
//          REPAIR m:ss while wrecked, the selected tile look when selected, ON ITS WAY (live) when called
//   panel: SELECTED + type, picture, name, status (READY / BEING REPAIRED /
//          CAN'T CALL HERE / ON ITS WAY), ACTIVE mark, big CALL button; the heart button
//          (2026-12-24) changes the game's OWN favorites, the ones in its vehicle popup. The list
//          takes its new order the next time the app opens, not under the finger.
//
// Two steps on purpose: tap a tile to select it, then CALL. A stray touch on a
// tile must not send a car to you. Opens with your active vehicle (the one the
// D-pad calls) selected.
//
// GAME FUNCTIONS (all from the game's own scripts, as its vehicle popup and the
// VR port's working vehicle menu use them):
//   list      VehiclesManagerDataHelper.GetVehicles: name, picture, data,
//             can-be-active, repair seconds left
//   order     the popup's own rule: forced favorites, favorites in order, then A-Z
//   call      QuickSlotsManager.SetActiveVehicle + SummonActiveVehicle, or
//             SummonVehicle for vehicles that cannot be the active one
//   favorite  VehicleSystem.TogglePlayerFavoriteVehicle (the popup's own; not for forced ones)
//   blocked   VehicleSystem.IsSummoningVehiclesRestricted
//   active    VehicleSystem.GetActivePlayerVehicle(active type)

module SamuraiOS.Vehicles
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.VehicleArt.*

// ---------------------------------------------------------------- vehicle data
public class SamuraiOSVehicle extends IScriptable {
  public let data: PlayerVehicle;
  public let name: String;
  public let atlas: ResRef;
  public let part: CName;
  public let hasPicture: Bool;
  public let kind: Int32;          // 0 car, 1 bike, 2 car with mounted weapons
  public let canBeActive: Bool;
  public let repair: Float;        // seconds of repair left when last read
}

// The only place that talks to the game's vehicle system.
public abstract class SamuraiOSGarage extends IScriptable {
  // quick: only what changes (data and repair), in the game's order.
  public static func Vehicles(opt quick: Bool) -> array<ref<SamuraiOSVehicle>> {
    let out: array<ref<SamuraiOSVehicle>>;
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) { return out; }
    let list = VehiclesManagerDataHelper.GetVehicles(player);
    for item in list {
      let d = item as VehicleListItemData;
      if IsDefined(d) {
        let v = new SamuraiOSVehicle();
        v.data = d.m_data;
        v.repair = d.m_repairTimeRemaining;
        ArrayPush(out, v);
        if !quick {
          v.name = GetLocalizedTextByKey(d.m_displayName);
          if StrLen(v.name) == 0 { v.name = NameToString(d.m_displayName); }
          let icon = d.m_icon;
          if IsDefined(icon) {
            v.atlas = icon.AtlasResourcePath();
            v.part = icon.AtlasPartName();
            v.hasPicture = true;
          }
          v.canBeActive = d.m_canBeActive;
          v.kind = SamuraiOSGarage.KindOf(d.m_data);
          // Each put in its place, in the game's own vehicle-list order.
          let j = ArraySize(out) - 2;
          while j >= 0 && SamuraiOSGarage.Before(v, out[j]) { out[j + 1] = out[j]; j -= 1; }
          out[j + 1] = v;
        }
      }
    }
    return out;
  }

  // The game's vehicle popup order: forced favorites, favorites by their slot, then A-Z.
  private static func Before(a: ref<SamuraiOSVehicle>, b: ref<SamuraiOSVehicle>) -> Bool {
    if a.data.forcedFavorite { return !b.data.forcedFavorite || UnicodeStringLessThan(a.name, b.name); }
    if b.data.forcedFavorite { return false; }
    if a.data.uiFavoriteIndex == b.data.uiFavoriteIndex { return UnicodeStringLessThan(a.name, b.name); }
    if a.data.uiFavoriteIndex == -1 { return false; }
    if b.data.uiFavoriteIndex == -1 { return true; }
    return a.data.uiFavoriteIndex < b.data.uiFavoriteIndex;
  }

  public static func IsFavorite(v: ref<SamuraiOSVehicle>) -> Bool {
    return v.data.forcedFavorite || v.data.uiFavoriteIndex >= 0;
  }

  // Makes it one of the game's favorites, or no longer one. False: the game refused.
  public static func ToggleFavorite(v: ref<SamuraiOSVehicle>) -> Bool {
    if v.data.forcedFavorite { return false; }
    return GameInstance.GetVehicleSystem(GetGameInstance()).TogglePlayerFavoriteVehicle(Cast<GarageVehicleID>(v.data.recordID));
  }

  // The same three kinds the game's vehicle popup shows.
  private static func KindOf(data: PlayerVehicle) -> Int32 {
    if Equals(data.vehicleType, gamedataVehicleType.Bike) { return 1; }
    let record = TweakDBInterface.GetVehicleRecord(data.recordID);
    if IsDefined(record) {
      let package = record.VehDataPackageHandle();
      if IsDefined(package) {
        let combat = package.DriverCombat();
        if IsDefined(combat) && Equals(combat.Type(), gamedataDriverCombatType.MountedWeapons) { return 2; }
      }
    }
    return 0;
  }

  public static func KindName(kind: Int32) -> String {
    if kind == 1 { return "BIKE"; }
    if kind == 2 { return "ARMED"; }
    return "CAR";
  }

  public static func Restricted() -> Bool {
    return VehicleSystem.IsSummoningVehiclesRestricted(GetGameInstance());
  }

  // The record of the vehicle the D-pad calls (the active one of the active type).
  public static func ActiveRecord() -> TweakDBID {
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) { return t""; }
    let type = player.GetQuickSlotsManager().GetActiveVehicleType();
    let active = GameInstance.GetVehicleSystem(GetGameInstance()).GetActivePlayerVehicle(type);
    return active.recordID;
  }

  public static func Call(v: ref<SamuraiOSVehicle>) -> Void {
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) { return; }
    let slots = player.GetQuickSlotsManager();
    if v.canBeActive {
      slots.SetActiveVehicle(v.data);
      slots.SummonActiveVehicle(true);
    } else {
      slots.SummonVehicle(true, v.data.vehicleType, v.data.recordID, v.data.spawnOnlyOnValidRoad);
    }
  }

  // Show a vehicle's picture in image, as large as fits boxW x boxH without stretching.
  public static func ShowPicture(image: ref<inkImage>, v: ref<SamuraiOSVehicle>, boxW: Float, boxH: Float) -> Void {
    if !IsDefined(v) || !v.hasPicture {
      image.SetVisible(false);
      return;
    }
    let size = SamuraiOSVehicleArt.Size(v.part);
    let scale = MinF(boxW / size.X, boxH / size.Y);
    image.SetAtlasResource(v.atlas);
    image.SetTexturePart(v.part);
    image.SetSize(size.X * scale, size.Y * scale);
    image.SetVisible(true);
  }

  public static func Clock(seconds: Float) -> String {
    let total = CeilF(seconds);
    return ToString(total / 60) + ":" + SamuraiOSStyle.TwoDigits(total % 60);
  }
}

// ---------------------------------------------------------------- the app
public class SamuraiOSVehiclesApp extends SamuraiOSGridApp {
  private let m_vehicles: array<ref<SamuraiOSVehicle>>;
  private let m_selected: Int32;                   // index into m_vehicles, -1 = none
  private let m_selectionChosen: Bool;             // false until the opening selection is picked
  private let m_calledID: TweakDBID;               // what was last called ...
  private let m_calledUntil: Float;                // ... and until when (sim time) to say ON ITS WAY

  // Per tile, every vehicle (parallel arrays).
  private let m_tileIndex: array<Int32>;
  private let m_tileSelect: array<ref<inkCanvas>>;
  private let m_tileRepair: array<ref<inkText>>;
  private let m_tilePicture: array<ref<inkImage>>;
  private let m_tileLive: array<ref<inkCanvas>>;   // the ON ITS WAY live state
  private let m_tileFavorite: array<ref<inkImage>>; // the favorite's heart

  // Panel
  private let m_picture: ref<inkImage>;
  private let m_pictureW: Float;
  private let m_pictureH: Float;
  private let m_heartButton: ref<inkCanvas>;       // null = no room for it
  private let m_typeText: ref<inkText>;
  private let m_nameText: ref<inkText>;
  private let m_statusText: ref<inkText>;
  private let m_activeChip: ref<inkCanvas>;
  private let m_callButton: ref<inkCanvas>;        // disabled while restricted or being repaired


  public func Id() -> String { return "vehicles"; }
  public func Title() -> String { return "VEHICLES"; }
  public func Letter() -> String { return "V"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The car icon from the game's map-pin icons (the VR port's menu uses the same one).
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    image.SetTexturePart(n"car");
    return true;
  }
  // Measured off the texture (alpha > 40): the flat car fills only a strip of its cell.
  public func IconCell() -> Vector2 { return new Vector2(64.0, 64.0); }
  public func IconBox() -> Vector4 { return new Vector4(1.0, 22.0, 63.0, 42.0); }
  public func IconCentre() -> Vector2 { return new Vector2(30.4, 32.6); }   // its ink's centre (2026-12-16)

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    ArrayClear(this.m_tileIndex);
    ArrayClear(this.m_tileSelect);
    ArrayClear(this.m_tileRepair);
    ArrayClear(this.m_tilePicture);
    ArrayClear(this.m_tileLive);
    ArrayClear(this.m_tileFavorite);

    // Keep the selection (by vehicle) across rebuilds; when the app opens, select
    // the active vehicle.
    let keep: TweakDBID;
    let hadSelection = this.m_selectionChosen && this.m_selected >= 0 && this.m_selected < ArraySize(this.m_vehicles);
    if hadSelection { keep = this.m_vehicles[this.m_selected].data.recordID; }
    let fresh = SamuraiOSGarage.Vehicles();
    this.m_vehicles = this.m_selectionChosen ? this.SameOrder(fresh) : fresh;
    if !hadSelection { keep = SamuraiOSGarage.ActiveRecord(); }
    this.m_selected = this.FindVehicle(keep);
    if this.m_selected < 0 && ArraySize(this.m_vehicles) > 0 { this.m_selected = 0; }
    if !this.m_selectionChosen {
      SamuraiOSLog.Info("vehicles: " + ToString(ArraySize(this.m_vehicles)) + " owned");
      this.m_selectionChosen = true;
    }

    let m = shell.Metrics();
    let grid: Vector4;
    let panel: Vector4;
    this.Places(shell, grid, panel);

    if ArraySize(this.m_vehicles) == 0 {
      let none = SamuraiOSStyle.Text(screen, "No vehicles yet", m.BodyText(), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.Centered);
      none.SetAnchorPoint(0.5, 0.5);
      return;
    }
    this.BuildTiles(screen, shell, "vehicles", grid, 1.5, 600.0, this.m_selected);
    this.BuildPanel(screen, shell, panel.X, panel.Y, panel.Z, panel.W);
    this.Refresh();
  }

  // `fresh` in the order the list has now (a redraw while the app is open: a new favorite stays
  // put); vehicles that are new come last.
  private final func SameOrder(fresh: array<ref<SamuraiOSVehicle>>) -> array<ref<SamuraiOSVehicle>> {
    let out: array<ref<SamuraiOSVehicle>>;
    for v in this.m_vehicles {
      for f in fresh {
        if Equals(f.data.recordID, v.data.recordID) && !ArrayContains(out, f) { ArrayPush(out, f); }
      }
    }
    for f in fresh {
      if !ArrayContains(out, f) { ArrayPush(out, f); }
    }
    return out;
  }

  private final func FindVehicle(record: TweakDBID) -> Int32 {
    let i = 0;
    while i < ArraySize(this.m_vehicles) {
      if Equals(this.m_vehicles[i].data.recordID, record) { return i; }
      i += 1;
    }
    return -1;
  }

  public func GridCount() -> Int32 { return ArraySize(this.m_vehicles); }

  public func GridTileName(index: Int32) -> String { return "samuraios/vehicles/select/" + ToString(index); }

  public func GridBuildTile(tile: ref<inkCanvas>, index: Int32, width: Float, height: Float, shell: ref<SamuraiOSShell>) -> Void {
    let v = this.m_vehicles[index];

    // The top row, as on RADIO's and PHONE's tiles: the favorite's heart left (set by Refresh), ON
    // ITS WAY in the middle, the type tag right (a red "tech" label). The tag follows the text
    // size up to LARGE and the chip up to NORMAL, so the three keep apart.
    let m = shell.Metrics();
    let topScale = MinF(m.textScale, 1.15);
    let tag = SamuraiOSStyle.Text(tile, SamuraiOSGarage.KindName(v.kind), Max(RoundF(height * 0.11 * topScale), 8), SamuraiOSStyle.Label());
    tag.SetAnchor(inkEAnchor.TopRight);
    tag.SetAnchorPoint(1.0, 0.0);
    tag.SetMargin(inkMargin(0.0, height * 0.04, width * 0.05, 0.0));
    let favorite = SamuraiOSUi.TileHeart(tile, width, height);

    let picture = new inkImage();
    SamuraiOSStyle.TopCentre(picture, height * 0.15);
    picture.SetFitToContent(false);
    picture.SetInteractive(false);
    picture.Reparent(tile);
    // The picture gives up some height to bigger name text (Settings), so a two-line name never reaches it.
    SamuraiOSGarage.ShowPicture(picture, v, width * 0.84, height * (0.45 - 0.35 * (m.textScale - 1.0)));

    SamuraiOSUi.TileName(tile, v.name, m.FontOf(height * 0.14), SamuraiOSStyle.Accent(), width);

    // REPAIR m:ss over the picture while the vehicle is wrecked (set by Refresh).
    let repair = SamuraiOSStyle.Text(tile, "", m.FontOf(height * 0.12), SamuraiOSStyle.Label());
    SamuraiOSStyle.TopCentre(repair, height * 0.34);

    // Selected: the design system's selected tile (yellow outline, lit notch).
    let select = SamuraiOSUi.TileSelected(tile, width, height);
    // Live: the design system's live state while the vehicle is on its way.
    let live = SamuraiOSUi.TileLive(tile, "ON ITS WAY", width, height, Max(RoundF(height * 0.08 * MinF(m.textScale, 1.0)), 8), true);

    ArrayPush(this.m_tileIndex, index);
    ArrayPush(this.m_tileSelect, select);
    ArrayPush(this.m_tileRepair, repair);
    ArrayPush(this.m_tilePicture, picture);
    ArrayPush(this.m_tileLive, live);
    ArrayPush(this.m_tileFavorite, favorite);
  }

  private final func BuildPanel(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // Not pressable itself: the design system's panel, in the label red.
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);

    // LAYOUT, from the text sizes (so nothing overlaps at any text size): the header at the
    // top, CALL at the bottom, and between them the picture (whatever room is left) over the
    // name (two lines), the status and the ACTIVE chip.
    let headFont = m.Font(70.0);
    let nameFont = m.Font(110.0);
    let statusFont = m.Font(95.0);
    let chipFont = m.Font(80.0);
    let gap = m.U(35.0);
    let headY = m.U(40.0);
    let bh = SamuraiOSStyle.Snap(MaxF(h * 0.18, SamuraiOSMetrics.LineH(m.Font(150.0)) + m.U(40.0)));
    let callY = h - m.U(70.0) - bh;
    let chipY = callY - gap - Cast<Float>(chipFont) * 1.4;
    let statusY = chipY - gap - SamuraiOSMetrics.LineH(statusFont);
    let nameY = statusY - 2.0 * SamuraiOSMetrics.LineH(nameFont);
    let pictureTop = headY + SamuraiOSMetrics.LineH(m.Font(105.0)) + gap;

    let header = SamuraiOSStyle.Text(panel, "SELECTED", headFont, SamuraiOSStyle.Label());
    SamuraiOSStyle.TopCentre(header, headY);

    // The selected vehicle's type, top-right over the heart button (as RADIO's channel), larger
    // than the tiles' tags (up to LARGE: at X-LARGE "ARMED" ran into SELECTED).
    this.m_typeText = SamuraiOSStyle.Text(panel, "", RoundF(m.U(105.0) * MinF(m.textScale, 1.15)), SamuraiOSStyle.Label());
    this.m_typeText.SetAnchor(inkEAnchor.TopRight);
    this.m_typeText.SetAnchorPoint(1.0, 0.0);
    this.m_typeText.SetMargin(inkMargin(0.0, headY, w * 0.05, 0.0));

    // The picture: up to its old size, in the room left above the name. It stands on the name, so
    // only its empty top corner is under the heart: narrowed to fit beside it (as RADIO's logo),
    // the wide car pictures would lose a third of their size.
    let pictureRoom = nameY - gap - pictureTop;
    this.m_pictureW = w * 0.84;
    this.m_pictureH = MaxF(MinF(h * 0.26, pictureRoom), 0.0);
    this.m_picture = new inkImage();
    SamuraiOSStyle.TopCentre(this.m_picture, pictureTop + pictureRoom - this.m_pictureH);
    this.m_picture.SetFitToContent(false);
    this.m_picture.SetInteractive(false);
    this.m_picture.Reparent(panel);
    this.m_heartButton = SamuraiOSUi.HeartButton(shell, panel, "samuraios/vehicles/favourite", w, SamuraiOSUi.HeartY(m),
      nameY - gap - SamuraiOSUi.HeartY(m));

    this.m_nameText = SamuraiOSStyle.WrappedText(panel, "", nameFont, SamuraiOSStyle.Accent(), w * 0.90, 2);
    SamuraiOSStyle.TopCentre(this.m_nameText, nameY);

    this.m_statusText = SamuraiOSStyle.Text(panel, "", statusFont, SamuraiOSStyle.Accent());
    SamuraiOSStyle.TopCentre(this.m_statusText, statusY);

    this.m_activeChip = SamuraiOSUi.Chip(panel, "ACTIVE", chipFont, SamuraiOSStyle.Highlight());
    SamuraiOSUi.Place(this.m_activeChip, (panel.GetWidth() - this.m_activeChip.GetWidth()) / 2.0, chipY);

    // The big CALL button: the screen's primary button.
    let bw = w * 0.84;
    this.m_callButton = SamuraiOSUi.Primary(shell, panel, "samuraios/vehicles/call", bw, bh, SamuraiOSStyle.Accent());
    SamuraiOSUi.Place(this.m_callButton, (panel.GetWidth() - this.m_callButton.GetWidth()) / 2.0, callY);
    let label = SamuraiOSStyle.Text(this.m_callButton, "CALL", m.Font(150.0), SamuraiOSStyle.Accent());
    SamuraiOSStyle.Centre(label);
  }

  // ---- keeping it current

  public func Refresh() -> Void {
    if !IsDefined(this.m_statusText) { return; }

    // Fresh repair times and favorites (the list order is kept; vehicles are matched by record).
    let fresh = SamuraiOSGarage.Vehicles(true);
    for f in fresh {
      let i = this.FindVehicle(f.data.recordID);
      if i >= 0 {
        this.m_vehicles[i].repair = f.repair;
        this.m_vehicles[i].data = f.data;
      }
    }

    let t = 0;
    while t < ArraySize(this.m_tileIndex) {
      let v = this.m_vehicles[this.m_tileIndex[t]];
      this.m_tileSelect[t].SetVisible(this.m_tileIndex[t] == this.m_selected);
      this.m_tileLive[t].SetVisible(this.OnItsWay(v));
      this.m_tileFavorite[t].SetVisible(SamuraiOSGarage.IsFavorite(v));
      if v.repair > 0.0 {
        this.m_tileRepair[t].SetText("REPAIR " + SamuraiOSGarage.Clock(v.repair));
        this.m_tilePicture[t].SetOpacity(0.25);
      } else {
        this.m_tileRepair[t].SetText("");
        this.m_tilePicture[t].SetOpacity(1.0);
      }
      t += 1;
    }

    if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_vehicles) { return; }
    let v = this.m_vehicles[this.m_selected];
    let restricted = SamuraiOSGarage.Restricted();
    let repairing = v.repair > 0.0;


    this.m_typeText.SetText(SamuraiOSGarage.KindName(v.kind));
    this.m_nameText.SetText(v.name);
    SamuraiOSGarage.ShowPicture(this.m_picture, v, this.m_pictureW, this.m_pictureH);
    if repairing { this.m_picture.SetOpacity(0.25); } else { this.m_picture.SetOpacity(1.0); }
    // The game's forced favorites can't be changed: lit but greyed out.
    SamuraiOSUi.SetHeart(this.m_heartButton, SamuraiOSGarage.IsFavorite(v));
    SamuraiOSUi.SetEnabled(this.m_heartButton, !v.data.forcedFavorite);

    if restricted {
      this.m_statusText.SetText("CAN'T CALL HERE");
      this.m_statusText.SetTintColor(SamuraiOSStyle.Label());
    } else if repairing {
      this.m_statusText.SetText("BEING REPAIRED " + SamuraiOSGarage.Clock(v.repair));
      this.m_statusText.SetTintColor(SamuraiOSStyle.Label());
    } else if this.OnItsWay(v) {
      this.m_statusText.SetText("ON ITS WAY");
      this.m_statusText.SetTintColor(SamuraiOSStyle.Highlight());
    } else {
      this.m_statusText.SetText("READY");
      this.m_statusText.SetTintColor(SamuraiOSStyle.Accent());
    }
    this.m_activeChip.SetVisible(Equals(v.data.recordID, SamuraiOSGarage.ActiveRecord()));
    SamuraiOSUi.SetEnabled(this.m_callButton, !restricted && !repairing);
  }

  private static func Now() -> Float { return EngineTime.ToFloat(GameInstance.GetSimTime(GetGameInstance())); }
  // For ten seconds after it was called, whether VEHICLES stays open or not.
  private final func OnItsWay(v: ref<SamuraiOSVehicle>) -> Bool {
    return Equals(this.m_calledID, v.data.recordID) && SamuraiOSVehiclesApp.Now() < this.m_calledUntil;
  }

  public func OnClose() -> Void {
    this.m_selectionChosen = false;   // next time, open with the active vehicle selected ...
    super.OnClose();                  // ... and scrolled to it
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    if this.GridArrow(action) { return; }   // nothing is redrawn
    if StrBeginsWith(action, "select/") {
      let index = StringToInt(StrAfterFirst(action, "select/"), -1);
      if index < 0 || index >= ArraySize(this.m_vehicles) { return; }
      this.m_selected = index;
      SamuraiOSLog.Info("vehicles: select '" + this.m_vehicles[index].name + "'");
      this.Refresh();
      return;
    }
    if Equals(action, "favourite") {
      if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_vehicles) { return; }
      let v = this.m_vehicles[this.m_selected];
      let was = SamuraiOSGarage.IsFavorite(v);
      let done = SamuraiOSGarage.ToggleFavorite(v);
      this.Refresh();   // reads the game's favorites again
      SamuraiOSLog.Info("vehicles: favorite '" + v.name + "': " + ToString(was) + " -> " + ToString(SamuraiOSGarage.IsFavorite(v))
        + (done ? "" : " (the game refused)"));
      return;
    }
    if Equals(action, "call") {
      if this.m_selected < 0 || this.m_selected >= ArraySize(this.m_vehicles) { return; }
      let v = this.m_vehicles[this.m_selected];
      if SamuraiOSGarage.Restricted() {
        SamuraiOSLog.Info("vehicles: call '" + v.name + "' refused, can't call here");
        return;
      }
      if v.repair > 0.0 {
        SamuraiOSLog.Info("vehicles: call '" + v.name + "' refused, being repaired");
        return;
      }
      SamuraiOSLog.Info("vehicles: call '" + v.name + "' (" + SamuraiOSGarage.KindName(v.kind)
        + ", can be active: " + ToString(v.canBeActive) + ")");
      SamuraiOSGarage.Call(v);
      this.m_calledID = v.data.recordID;
      this.m_calledUntil = SamuraiOSVehiclesApp.Now() + 10.0;
      this.Refresh();
    }
  }
}
