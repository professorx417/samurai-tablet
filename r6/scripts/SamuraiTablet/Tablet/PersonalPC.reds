// The tablet's computer (Samurai's "Personal PC"): a world computer spawned in the hand and
// set up here. Scoped to the tablet; existing computers are unchanged.
//
// Its own screen (the game's computer layout) is hidden under SamuraiOS (SamuraiOS\
// Install.reds), so only what SamuraiOS uses is set up: the browser (NET) and the screen's
// controller. Removed on 2026-12-04 with the native screen's extras: the CLOSE PC button and
// its close request, the hologram style, and the copy of the H10 computer's inbox (SamuraiOS's
// Email reads V's H10 computer directly).

@addField(ComputerControllerPS)
private let samuraiPersonalPC: Bool;

@addMethod(ComputerControllerPS)
public final func SamuraiPCConfigure() -> Bool {
  this.samuraiPersonalPC = true;
  // Not zoomed in: used by touch only.
  this.m_isAdvancedInteractionModeOn = false;
  this.m_computerSetup.m_ignoreSleepMode = true;
  this.m_isInSleepMode = false;
  this.m_computerSetup.m_systemMenu = false;
  this.m_computerSetup.m_filesMenu = false;
  this.m_computerSetup.m_newsFeedMenu = false;
  this.m_computerSetup.m_mailsMenu = false;
  this.m_computerSetup.m_internetMenu = true;
  this.m_computerSetup.m_hideTopNavigationBar = false;
  this.m_computerSetup.m_startingMenu = EComputerMenuType.MAIN;
  this.m_computerSetup.m_internetSubnet.startingPage = "NETdir://ncity.pub";
  this.m_computerUIpreset = TweakDBInterface.GetComputerStyleUIDefinitionRecord(this.m_computerSetup.m_stylePreset);
  return true;
}

@addMethod(ComputerControllerPS)
public final const func SamuraiPCIsFloating() -> Bool {
  return this.samuraiPersonalPC || Equals(this.m_deviceName, "Samurai Personal PC");
}

@addMethod(Computer)
public final func SamuraiPCRefresh() -> Bool {
  if !IsDefined(this.GetDevicePS()) || !this.GetDevicePS().SamuraiPCIsFloating() {
    return false;
  };
  if !IsDefined(this.m_uiComponent) || !this.IsLogicReady() || !this.IsReadyForUI() {
    return false;
  };
  this.m_isInsideLogicArea = true;
  this.m_isPlayerAround = true;
  this.RefreshUI();
  return true;
}

// The tablet screen's controller (was SamuraiTVGetController, in the removed TV site file).
@addMethod(Computer)
public final func SamuraiPCController() -> ref<ComputerInkGameController> {
  if IsDefined(this.m_uiComponent) {
    return this.m_uiComponent.GetGameController() as ComputerInkGameController;
  };
  return null;
}

// No HUD marker for the tablet (2026-12-05). Looking at the tablet showed a small teal device
// icon over its screen (vr-20261205-153018-089.jpg, -170857-253.jpg): the game draws role icons
// and highlights only for devices that register with the HUD, and Device.ShouldRegisterToHUD
// (no override on the way down to Computer) said yes for it. The tablet's computer now never
// registers; every other device gets the game's answer. If the icon still shows, it comes from
// somewhere else (its interaction or a role mappin) and needs another look.
@wrapMethod(Device)
protected const func ShouldRegisterToHUD() -> Bool {
  let pc = this as Computer;
  if IsDefined(pc) && IsDefined(pc.GetDevicePS()) && pc.GetDevicePS().SamuraiPCIsFloating() {
    return false;
  }
  return wrappedMethod();
}

// The tablet goes away when its computer is switched off (e.g. by a quest or an EMP).
@addMethod(Computer)
public final const func SamuraiPCShouldClose() -> Bool {
  return NotEquals(this.GetDevicePS().GetDeviceState(), EDeviceStatus.ON);
}
