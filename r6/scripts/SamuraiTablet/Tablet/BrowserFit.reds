// Fit website content only on the Samurai computer instances. The browser's
// native scroll area continues to own scrolling and pointer dispatch.
@addField(BrowserController)
private let samuraiFitPage: wref<inkCompoundWidget>;
@addField(BrowserController)
private let samuraiFitNatural: Vector2;
@addField(BrowserController)
private let samuraiFitViewport: Vector2;
@addField(BrowserController)
private let samuraiFitScale: Float;
@addField(BrowserController)
private let samuraiFitApplied: wref<inkCompoundWidget>;

@addMethod(BrowserController)
public final func SamuraiBrowserMeasure(viewport: Vector2) -> Vector4 {
  if !IsDefined(this.m_currentPage) || !IsDefined(this.m_gameController) {
    return Vector4(0.0, 0.0, 0.0, 0.0);
  };
  let owner = this.m_gameController.GetOwnerEntity() as Computer;
  if !IsDefined(owner) || !owner.GetDevicePS().SamuraiPCIsFloating() {
    return Vector4(0.0, 0.0, 0.0, 0.0);
  };
  if this.samuraiFitPage != this.m_currentPage {
    this.samuraiFitPage = this.m_currentPage;
    this.samuraiFitNatural = this.m_currentPage.GetSize();
    this.samuraiFitScale = -1.0;
    this.samuraiFitApplied = null;
  };
  if this.samuraiFitViewport.X != viewport.X || this.samuraiFitViewport.Y != viewport.Y {
    this.samuraiFitScale = -1.0;
  };
  this.samuraiFitViewport = viewport;
  return Vector4(viewport.X, viewport.Y, this.samuraiFitNatural.X, this.samuraiFitNatural.Y);
}

@addMethod(BrowserController)
public final func SamuraiBrowserApplyFit(scale: Float, inset: Float) -> Bool {
  let page = this.m_currentPage;
  if !IsDefined(page) || page != this.samuraiFitPage || scale < 1.0 || scale > 3.0 { return false; };
  if this.samuraiFitApplied == page && AbsF(this.samuraiFitScale - scale) < 0.001 { return true; };
  let host = inkWidgetRef.Get(this.m_pageContentRoot) as inkCompoundWidget;
  let root = this.GetRootWidget();
  if !IsDefined(host) || !IsDefined(root) { return false; };
  // The screenshot/live query showed a 1920-wide website in a 3840-wide UI.
  // Expand its browser viewport, then enlarge the page, not just its wallpaper.
  root.SetSize(this.samuraiFitViewport);
  root.SetAnchor(inkEAnchor.Fill);
  root.SetAnchorPoint(0.0, 0.0);
  root.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
  page.SetAnchor(inkEAnchor.TopCenter);
  page.SetAnchorPoint(0.5, 0.0);
  page.SetRenderTransformPivot(Vector2(0.5, 0.0));
  page.SetSizeRule(inkESizeRule.Fixed);
  page.SetSize(this.samuraiFitNatural);
  let topInset = (this.samuraiFitViewport.Y - this.samuraiFitNatural.Y * scale) * 0.5;
  if topInset < 0.0 { topInset = 0.0; };
  page.SetMargin(inkMargin(0.0, topInset - 160.0, 0.0, 0.0));
  page.SetScale(Vector2(scale, scale));
  // The content extent, rather than text shrinking, accounts for long pages.
  host.SetSize(Vector2(this.samuraiFitViewport.X, this.samuraiFitNatural.Y * scale + topInset * 2.0));
  this.samuraiFitApplied = page;
  this.samuraiFitScale = scale;
  return true;
}

@addMethod(Computer)
public final func SamuraiBrowserMeasure() -> Vector4 {
  let controller = this.SamuraiPCController();
  if !IsDefined(controller) { return Vector4(0.0, 0.0, 0.0, 0.0); };
  let layout = controller.GetMainLayoutController();
  if !IsDefined(layout) { return Vector4(0.0, 0.0, 0.0, 0.0); };
  let browser = layout.GetInternetController();
  if !IsDefined(browser) { return Vector4(0.0, 0.0, 0.0, 0.0); };
  return browser.SamuraiBrowserMeasure(layout.GetRootWidget().GetSize());
}

@addMethod(Computer)
public final func SamuraiBrowserApplyFit(scale: Float, inset: Float) -> Bool {
  let controller = this.SamuraiPCController();
  if !IsDefined(controller) { return false; };
  let layout = controller.GetMainLayoutController();
  if !IsDefined(layout) { return false; };
  let browser = layout.GetInternetController();
  if !IsDefined(browser) { return false; };
  return browser.SamuraiBrowserApplyFit(scale, inset);
}
