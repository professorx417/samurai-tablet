public native func SamuraiTVVoiceBegin(signature: Vector4) -> Void;
public native func SamuraiTVVoiceClear() -> Void;
public native func SamuraiTVVoiceMove(position: Vector4, signature: Vector4) -> Int32;
public native func SamuraiTVVoiceRead() -> Vector4;
@addField(ComputerInkGameController)
private let samuraiShowMenu: ref<inkCanvas>;
@addField(ComputerInkGameController)
private let samuraiShowVideo: ref<inkVideo>;
@addField(ComputerInkGameController)
private let samuraiShowCommand: Int32;
@addField(ComputerInkGameController)
private let samuraiShowAudioStarted: Bool;
@addField(Computer)
private let samuraiShowSpeaker: wref<GameObject>;
@addField(Computer)
private let samuraiShowLines: array<CRUID>;

@addMethod(ComputerInkGameController)
private final func SamuraiShowButton(parent: ref<inkCompoundWidget>, text: String, command: Int32, x: Float, y: Float, width: Float) -> Void {
  let button = SamuraiComputerTVUI.Button(parent, StringToName("samuraiShowCmd_" + ToString(command)), text, this,
    n"SamuraiShowOnButton", inkEAnchor.TopLeft, x, y, width);
  button.SetSizeRule(inkESizeRule.Fixed);
  if command >= 3 {
    button.SetAnchorPoint(0.0, 0.0);
    button.SetSize(width, 160.0);
    button.GetWidgetByIndex(0).SetSize(width, 160.0);
    let label = button.GetWidgetByIndex(1) as inkText;
    label.SetSize(width, 160.0);
    label.SetFontSize(64);
  };
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsHeader() -> Void {
  let s = this.samuraiTVState;
  if !IsDefined(s) || !s.open { return; };
  if !IsDefined(s.panel.GetWidget(n"samuraiShowCmd_1")) {
    this.SamuraiShowButton(s.panel, "SHOWS", 1, 1450.0, 10.0, 300.0);
    this.SamuraiShowButton(s.panel, "LIVE TV", 2, 1770.0, 10.0, 300.0);
  };
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsCommand(command: Int32) -> Void { this.samuraiShowCommand = command; }
@addMethod(ComputerInkGameController)
public final func SamuraiShowsTakeCommand() -> Int32 {
  let command = this.samuraiShowCommand; this.samuraiShowCommand = 0; return command;
}
@addMethod(ComputerInkGameController)
protected cb func SamuraiShowOnButton(event: ref<inkPointerEvent>) -> Bool {
  if event.IsAction(n"click") || event.IsAction(n"click_devices") || event.IsAction(n"tap") {
    let target = event.GetCurrentTarget();
    if IsDefined(target) {
      this.SamuraiShowsCommand(ParseInt32(StrMid(NameToString(target.GetName()), 15, 12)));
      return true;
    };
  };
  return false;
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsMenu(title: String) -> Void {
  this.SamuraiTVStop();
  let s = this.samuraiTVState;
  if !IsDefined(s) || !s.open { return; };
  if !s.fullscreen { this.SamuraiTVSetFullscreen(true); };
  s.label.SetText(title);
  this.samuraiShowMenu = new inkCanvas();
  this.samuraiShowMenu.SetAnchor(inkEAnchor.TopLeft);
  this.samuraiShowMenu.SetAnchorPoint(0.0, 0.0);
  this.samuraiShowMenu.SetSizeRule(inkESizeRule.Fixed);
  this.samuraiShowMenu.SetSize(s.slot.GetSize());
  this.samuraiShowMenu.SetInteractive(false);
  this.samuraiShowMenu.Reparent(s.slot);
  s.stage = "shows-menu";
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsAdd(title: String, command: Int32, position: Int32) -> Void {
  if !IsDefined(this.samuraiShowMenu) { return; };
  this.SamuraiShowButton(this.samuraiShowMenu, title, command, 0.0, 0.0, 100.0);
  this.SamuraiShowsLayout();
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsLayout() -> Void {
  let menu = this.samuraiShowMenu;
  if !IsDefined(menu) { return; };
  let size = this.samuraiTVState.slot.GetSize();
  menu.SetSize(size);
  let count = menu.GetNumChildren();
  let rows = (count + 1) / 2;
  if rows < 1 { return; };
  let gap = size.X * 0.02;
  let width = (size.X - gap * 3.0) * 0.5;
  let top = size.Y * 0.10;
  let rowHeight = MinF(240.0, size.Y * 0.72 / Cast<Float>(rows));
  let height = rowHeight * 0.78;
  let i: Int32 = 0;
  while i < count {
    let button = menu.GetWidgetByIndex(i) as inkCompoundWidget;
    let column: Int32 = i % 2;
    let row: Int32 = i / 2;
    button.SetAnchor(inkEAnchor.TopLeft);
    button.SetAnchorPoint(0.0, 0.0);
    button.SetSizeRule(inkESizeRule.Fixed);
    button.SetMargin(inkMargin(gap + Cast<Float>(column) * (width + gap), top + Cast<Float>(row) * rowHeight, 0.0, 0.0));
    button.SetSize(width, height);
    let j: Int32 = 0;
    while j < button.GetNumChildren() {
      let child = button.GetWidgetByIndex(j);
      child.SetAnchor(inkEAnchor.TopLeft);
      child.SetAnchorPoint(0.0, 0.0);
      child.SetSizeRule(inkESizeRule.Fixed);
      child.SetSize(width, height);
      child.SetInteractive(false);
      j += 1;
    };
    let label = button.GetWidgetByIndex(1) as inkText;
    label.SetFontSize(Cast<Int32>(MinF(64.0, MinF(height * 0.45, width / 24.0))));
    button.SetInteractive(true);
    i += 1;
  };
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsPlay(path: String, audio: String, title: String) -> Void {
  this.SamuraiTVStop();
  let s = this.samuraiTVState;
  if !IsDefined(s) || !s.open { return; };
  let owner = this.GetOwnerEntity() as Computer;
  this.samuraiShowVideo = new inkVideo();
  this.samuraiShowVideo.SetName(n"samuraiShowVideo");
  this.samuraiShowVideo.SetSize(s.slot.GetSize());
  this.samuraiShowVideo.SetInteractive(false);
  this.samuraiShowVideo.SetLoop(false);
  this.samuraiShowVideo.SetSyncToAudio(false);
  this.samuraiShowVideo.SetVideoPath(ResRef.FromString(path));
  this.samuraiShowVideo.Reparent(s.slot);
  this.samuraiShowVideo.Play();
  s.audio = StringToName(audio);
  this.samuraiShowAudioStarted = false;
  s.label.SetText(title);
  s.stage = "on-demand:" + path;
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsPlayback() -> Vector4 {
  if !IsDefined(this.samuraiShowVideo) { return Vector4(0.0, 0.0, 0.0, 0.0); };
  let info = this.samuraiShowVideo.GetVideoWidgetSummary();
  let playing: Float = 0.0;
  if this.samuraiShowVideo.IsPlayingVideo() {
    playing = 1.0;
    if !this.samuraiShowAudioStarted {
      let s = this.samuraiTVState;
      if IsDefined(s) && IsNameValid(s.audio) { (this.GetOwnerEntity() as Computer).SamuraiTVPlayAudio(s.audio); };
      this.samuraiShowAudioStarted = true;
    };
  };
  return Vector4(Cast<Float>(info.currentTimeMs), Cast<Float>(info.totalTimeMs), playing, 1.0);
}
@addMethod(Computer)
public final func SamuraiShowsSpeak(id: String, context: String, expression: String, custom: String, seek: Float) -> Bool {
  let target: ref<GameObject> = this.samuraiShowSpeaker;
  if !IsDefined(target) { return false; };
  let event = new DialogLineEvent();
  event.data.stringId = HashToCRUID(ParseUint64(id));
  event.data.context = IntEnum<locVoiceoverContext>(Cast<Int32>(EnumValueFromString("locVoiceoverContext", context)));
  // Keep voices on the moving entity route. Room loudspeakers and GlobalTV
  // use different spatial routing from an entity speaking as it moves.
  event.data.expression = locVoiceoverExpression.Vo_Expression_Spoken;
  event.data.customVoEvent = StringToName(custom);
  event.data.seekTime = seek;
  event.data.playbackSpeedParameter = 1.0;
  ArrayPush(this.samuraiShowLines, event.data.stringId);
  target.QueueEvent(event);
  return true;
}
@addMethod(Computer)
public final func SamuraiShowsStopVoices() -> Void {
  let target: ref<GameObject> = this.samuraiShowSpeaker;
  if !IsDefined(target) { target = this; };
  let i: Int32 = 0;
  while i < ArraySize(this.samuraiShowLines) {
    let event = new gameaudioeventsStopDialogLine();
    event.stringId = this.samuraiShowLines[i];
    event.fadeOut = 0.05;
    target.QueueEvent(event);
    i += 1;
  };
  ArrayClear(this.samuraiShowLines);
}
@addMethod(ComputerInkGameController)
public final func SamuraiShowsCleanup() -> Void {
  if IsDefined(this.samuraiShowVideo) { this.samuraiShowVideo.Stop(); this.samuraiShowVideo = null; };
  let owner = this.GetOwnerEntity() as Computer;
  if IsDefined(owner) { owner.SamuraiShowsStopVoices(); };
  this.samuraiShowMenu = null;
}

@addMethod(ComputerInkGameController)
public final func SamuraiShowsGeometry() -> String {
  let menu = this.samuraiShowMenu;
  if !IsDefined(menu) { return ""; };
  let result = "";
  let i: Int32 = 0;
  while i < menu.GetNumChildren() {
    let button = menu.GetWidgetByIndex(i);
    let point = menu.GetChildPosition(button);
    let size = menu.GetChildSize(button);
    result += NameToString(button.GetName()) + ":" + ToString(point.X) + "," + ToString(point.Y) + "," + ToString(size.X) + "," + ToString(size.Y) + ";";
    i += 1;
  };
  return result;
}

@addMethod(Computer)
public final func SamuraiShowsSetSpeaker(speaker: ref<GameObject>) -> Void {
  this.SamuraiShowsStopVoices();
  this.samuraiShowSpeaker = speaker;
}
