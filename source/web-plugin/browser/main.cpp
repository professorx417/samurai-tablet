// SamuraiBrowser: the web page of SamuraiOS's NET app, as a phone held sideways sees it, drawn by CEF
// without a window. Run by SamuraiTabletWeb.dll (..\Main.cpp), which talks to it through two pipes:
//   stdout  messages, each a header (uint32 kind, uint32 bytes) and its bytes:
//             1  a picture, raw YUV 4:2:0, always 1920 x 1080 (a lower page fills its top part), sent
//                only when the page changed
//             2  a line of text: "<can go back 0/1> <loading 0/1> <typing> <address>" ("home": the start page;
//                typing: 0, or a number that changes each time a text box is tapped)
//   stdin   commands, a line each, places as 0..1 of the page:
//             tap <x> <y>  scroll <dy>  top  bottom  back  home  height <web pixels>  quit
//             go <what was typed in the address bar: an address, or words to search for>
//             text <letters>  key backspace|enter   (typed into the page)
//             (stdin closed = quit)
// Nothing is kept: a context in memory only, and CEF's own folder (%TEMP%\SamuraiTabletWeb) is emptied
// at every start. Downloads, file dialogs and message boxes refused, new windows opened in place; the
// microphone, camera, location and the like always denied; only web addresses and our own start page
// (start.html, beside the program). The sandbox is on.
#include <windows.h>
#include <atomic>
#include <condition_variable>
#include <cstdio>
#include <filesystem>
#include <mutex>
#include <string>
#include <thread>
#include <vector>
#include "include/base/cef_callback.h"
#include "include/cef_app.h"
#include "include/cef_client.h"
#include "include/cef_command_line.h"
#include "include/cef_parser.h"
#include "include/cef_permission_handler.h"
#include "include/cef_request_context.h"
#include "include/cef_request_handler.h"
#include "include/cef_sandbox_win.h"
#include "include/wrapper/cef_closure_task.h"
#include "include/wrapper/cef_helpers.h"

namespace {
constexpr int W=1920,H=1080;                  // the picture
constexpr int VIEW_W=720;constexpr float SCALE=float(W)/VIEW_W;   // the page's width in web pixels; a phone's density
int viewH=405;                                 // the page's height in web pixels (UI thread): its own shape, 405 at most
const char* PHONE="Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Mobile Safari/537.36";
HANDLE out=INVALID_HANDLE_VALUE,in=INVALID_HANDLE_VALUE;

// The start page's address.
std::string startPage(){
 wchar_t p[MAX_PATH];GetModuleFileNameW(nullptr,p,MAX_PATH);std::wstring s=p;s=s.substr(0,s.find_last_of(L'\\'))+L"\\start.html";
 std::string u=CefString(s).ToString(),o="file:///";for(char c:u){if(c=='\\')o+='/';else if(c==' ')o+="%20";else o+=c;}return o;
}

// ---- messages out: OnPaint only copies; a thread converts and writes the newest picture, and the text
struct Output{
 std::mutex m;std::condition_variable cv;std::vector<uint8_t> latest=std::vector<uint8_t>(size_t(W)*H*4),work=latest;
 std::string text;bool fresh=false,freshText=false,stop=false;std::thread t;
 void put(const void* bgra){{std::lock_guard l(m);std::memcpy(latest.data(),bgra,latest.size());fresh=true;}cv.notify_one();}
 void say(const std::string& s){{std::lock_guard l(m);if(s==text)return;text=s;freshText=true;}cv.notify_one();}
 void start(){t=std::thread([this]{run();});}
 void end(){{std::lock_guard l(m);stop=true;}cv.notify_one();if(t.joinable())t.join();}
 void run(){
  std::vector<uint8_t> yuv(size_t(W)*H*3/2);
  for(;;){
   std::string line;bool picture=false;
   {std::unique_lock l(m);cv.wait(l,[&]{return fresh||freshText||stop;});if(stop)return;
    if(freshText){line=text;freshText=false;}
    if(fresh){std::memcpy(work.data(),latest.data(),work.size());fresh=false;picture=true;}}
   if(!line.empty()&&!message(2,line.data(),line.size()))return;
   if(picture){convert(work.data(),yuv.data());if(!message(1,yuv.data(),yuv.size()))return;}
  }
 }
 static bool write(const void* p,size_t size){
  size_t done=0;while(done<size){DWORD n=0;if(!WriteFile(out,(const uint8_t*)p+done,DWORD(size-done),&n,nullptr)||!n)return false;done+=n;}return true;}
 static bool message(uint32_t kind,const void* p,size_t size){uint32_t head[2]={kind,uint32_t(size)};return write(head,sizeof head)&&write(p,size);}
 // BT.709, limited range, as the video that looked right on the tablet.
 static void convert(const uint8_t* p,uint8_t* o){
  uint8_t* y=o;for(int i=0;i<W*H;++i){int b=p[4*i],g=p[4*i+1],r=p[4*i+2];y[i]=uint8_t((47*r+157*g+16*b+128)/256+16);}
  uint8_t* cb=o+size_t(W)*H;uint8_t* cr=cb+size_t(W)*H/4;
  for(int j=0;j<H/2;++j){const uint8_t* a=p+size_t(j)*2*W*4;const uint8_t* c=a+size_t(W)*4;
   for(int i=0;i<W/2;++i){int b=a[8*i]+a[8*i+4]+c[8*i]+c[8*i+4],g=a[8*i+1]+a[8*i+5]+c[8*i+1]+c[8*i+5],r=a[8*i+2]+a[8*i+6]+c[8*i+2]+c[8*i+6];
    cb[j*(W/2)+i]=uint8_t((-26*r-86*g+112*b+512)/1024+128);cr[j*(W/2)+i]=uint8_t((112*r-102*g-10*b+512)/1024+128);}}
 }
} output;

class Client:public CefClient,public CefRenderHandler,public CefLifeSpanHandler,public CefLoadHandler,public CefDownloadHandler,public CefDialogHandler,public CefJSDialogHandler,public CefRequestHandler,public CefPermissionHandler,public CefDisplayHandler{
public:
 CefRefPtr<CefBrowser> browser;
 CefRefPtr<CefRenderHandler> GetRenderHandler()override{return this;}
 CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler()override{return this;}
 CefRefPtr<CefLoadHandler> GetLoadHandler()override{return this;}
 CefRefPtr<CefDownloadHandler> GetDownloadHandler()override{return this;}
 CefRefPtr<CefDialogHandler> GetDialogHandler()override{return this;}
 CefRefPtr<CefJSDialogHandler> GetJSDialogHandler()override{return this;}
 CefRefPtr<CefRequestHandler> GetRequestHandler()override{return this;}
 CefRefPtr<CefPermissionHandler> GetPermissionHandler()override{return this;}
 CefRefPtr<CefDisplayHandler> GetDisplayHandler()override{return this;}

 // the screen
 void GetViewRect(CefRefPtr<CefBrowser>,CefRect& r)override{r=CefRect(0,0,VIEW_W,viewH);}
 bool GetScreenInfo(CefRefPtr<CefBrowser>,CefScreenInfo& i)override{
  i.device_scale_factor=SCALE;i.depth=24;i.depth_per_component=8;i.rect=CefRect(0,0,VIEW_W,viewH);i.available_rect=i.rect;return true;}
 // a dropdown's list comes as a picture of its own, laid over the page
 std::vector<uint8_t> page=std::vector<uint8_t>(size_t(W)*H*4,255),popup;CefRect popupAt;int popW=0,popH=0;bool popupOn=false;
 void OnPopupShow(CefRefPtr<CefBrowser> b,bool show)override{popupOn=show;if(!show){popup.clear();b->GetHost()->Invalidate(PET_VIEW);}}
 void OnPopupSize(CefRefPtr<CefBrowser>,const CefRect& r)override{popupAt=r;}
 void OnPaint(CefRefPtr<CefBrowser>,PaintElementType type,const RectList&,const void* buffer,int w,int h)override{
  const uint8_t* s=(const uint8_t*)buffer;
  if(type==PET_VIEW){   // the page fills the picture's width; what is below it is black
   if(w<W-2)return;     // (a scale rounded up may give a pixel more)
   int rows=h<H?h:H,cols=w<W?w:W;
   for(int j=0;j<rows;++j)std::memcpy(&page[size_t(j)*W*4],s+size_t(j)*w*4,size_t(cols)*4);
   if(rows<H)std::memset(&page[size_t(rows)*W*4],0,size_t(H-rows)*W*4);
   if(!popupOn){output.put(page.data());return;}
  }
  else{popup.assign(s,s+size_t(w)*h*4);popW=w;popH=h;}
  std::vector<uint8_t> both=page;
  if(!popup.empty())for(int j=0;j<popH;++j){int y=int(popupAt.y*SCALE)+j;if(y<0||y>=H)continue;for(int i=0;i<popW;++i){int x=int(popupAt.x*SCALE)+i;if(x<0||x>=W)continue;std::memcpy(&both[(size_t(y)*W+x)*4],&popup[(size_t(j)*popW+i)*4],4);}}
  output.put(both.data());
 }

 // what the tablet shows about the page
 std::string address;bool canBack=false,loading=false;int typing=0,asked=0;
 void tell(){output.say(std::string(canBack?"1 ":"0 ")+(loading?"1 ":"0 ")+std::to_string(typing)+" "+address);}
 // A text box was tapped, or left.
 void OnVirtualKeyboardRequested(CefRefPtr<CefBrowser>,TextInputMode mode)override{typing=mode==CEF_TEXT_INPUT_MODE_NONE?0:++asked;tell();}
 void OnAddressChange(CefRefPtr<CefBrowser>,CefRefPtr<CefFrame> f,const CefString& url)override{
  if(!f->IsMain())return;std::string u=url;if(u.rfind("data:",0)==0)return;   // our "did not load" page keeps the address asked for
  address=u.rfind(startPage(),0)==0?"home":u;tell();}
 void OnLoadingStateChange(CefRefPtr<CefBrowser>,bool isLoading,bool back,bool)override{loading=isLoading;canBack=back;tell();}

 // the one page
 void OnAfterCreated(CefRefPtr<CefBrowser> b)override{browser=b;phone();b->GetHost()->SetFocus(true);}
 bool DoClose(CefRefPtr<CefBrowser>)override{return false;}
 void OnBeforeClose(CefRefPtr<CefBrowser>)override{browser=nullptr;CefQuitMessageLoop();}
 bool OnBeforePopup(CefRefPtr<CefBrowser> b,CefRefPtr<CefFrame>,int,const CefString& url,const CefString&,CefLifeSpanHandler::WindowOpenDisposition,bool gesture,const CefPopupFeatures&,CefWindowInfo&,CefRefPtr<CefClient>&,CefBrowserSettings&,CefRefPtr<CefDictionaryValue>&,bool*)override{
  if(gesture&&!url.empty())b->GetMainFrame()->LoadURL(url);   // a new window opens in place, if a tap asked for it
  return true;}
 void OnLoadError(CefRefPtr<CefBrowser>,CefRefPtr<CefFrame> f,ErrorCode code,const CefString& text,const CefString& url)override{
  if(!f->IsMain()||code==ERR_ABORTED)return;
  address=url;tell();
  f->LoadURL("data:text/html,<body style='font:20px sans-serif;background:%23051014;color:%235ef6ff;padding:40px'>This page did not load ("+std::to_string(code)+")");}

 // refused
 bool OnBeforeBrowse(CefRefPtr<CefBrowser>,CefRefPtr<CefFrame> f,CefRefPtr<CefRequest> r,bool,bool)override{
  std::string u=r->GetURL();if(!f->IsMain())return false;
  return !(u.rfind("https://",0)==0||u.rfind("http://",0)==0||u.rfind("data:text/html,<body style='font:20px",0)==0||u.rfind("data:text/html,%3Cbody",0)==0||u.rfind(startPage(),0)==0||testPage(u));}
 static bool testPage(const std::string& u){return u.rfind("file:///",0)==0&&u==CefCommandLine::GetGlobalCommandLine()->GetSwitchValue("start-url").ToString();}
 bool OnRequestMediaAccessPermission(CefRefPtr<CefBrowser>,CefRefPtr<CefFrame>,const CefString&,uint32_t,CefRefPtr<CefMediaAccessCallback> c)override{c->Cancel();return true;}
 bool OnShowPermissionPrompt(CefRefPtr<CefBrowser>,uint64_t,const CefString&,uint32_t,CefRefPtr<CefPermissionPromptCallback> c)override{c->Continue(CEF_PERMISSION_RESULT_DENY);return true;}
 bool CanDownload(CefRefPtr<CefBrowser>,const CefString&,const CefString&)override{return false;}
 bool OnFileDialog(CefRefPtr<CefBrowser>,FileDialogMode,const CefString&,const CefString&,const std::vector<CefString>&,const std::vector<CefString>&,const std::vector<CefString>&,CefRefPtr<CefFileDialogCallback> c)override{c->Cancel();return true;}
 bool OnJSDialog(CefRefPtr<CefBrowser>,const CefString&,JSDialogType,const CefString&,const CefString&,CefRefPtr<CefJSDialogCallback>,bool& suppress)override{suppress=true;return false;}
 bool OnBeforeUnloadDialog(CefRefPtr<CefBrowser>,const CefString&,bool,CefRefPtr<CefJSDialogCallback> c)override{c->Continue(true,CefString());return true;}

 // A phone, not just a small window: the page lays itself out for one, and is told so.
 void phone(){
  auto host=browser->GetHost();
  auto d=CefDictionaryValue::Create();d->SetInt("width",VIEW_W);d->SetInt("height",viewH);d->SetDouble("deviceScaleFactor",SCALE);d->SetBool("mobile",true);
  host->ExecuteDevToolsMethod(0,"Emulation.setDeviceMetricsOverride",d);
  auto sb=CefDictionaryValue::Create();sb->SetBool("hidden",true);host->ExecuteDevToolsMethod(0,"Emulation.setScrollbarsHidden",sb);
  auto t=CefDictionaryValue::Create();t->SetBool("enabled",true);t->SetInt("maxTouchPoints",1);
  host->ExecuteDevToolsMethod(0,"Emulation.setTouchEmulationEnabled",t);
  auto u=CefDictionaryValue::Create();u->SetString("userAgent",PHONE);
  auto meta=CefDictionaryValue::Create();meta->SetString("platform","Android");meta->SetString("platformVersion","10");meta->SetString("architecture","");meta->SetString("model","K");meta->SetBool("mobile",true);
  auto brands=CefListValue::Create();auto brand=CefDictionaryValue::Create();brand->SetString("brand","Chromium");brand->SetString("version","156");brands->SetDictionary(0,brand);meta->SetList("brands",brands);
  u->SetDictionary("userAgentMetadata",meta);
  host->ExecuteDevToolsMethod(0,"Emulation.setUserAgentOverride",u);
 }
 void showBox(){if(browser)browser->GetMainFrame()->ExecuteJavaScript("document.activeElement&&document.activeElement!==document.body&&document.activeElement.scrollIntoView({block:'nearest'})","",0);}
 // One key, down and up, with the letter it types.
 void press(int key,char16_t ch,uint32_t modifiers=0){
  CefKeyEvent e;e.windows_key_code=key;e.native_key_code=int(MapVirtualKeyW(key,MAPVK_VK_TO_VSC)<<16|1);e.modifiers=modifiers;e.focus_on_editable_field=true;
  e.character=e.unmodified_character=ch;e.type=KEYEVENT_RAWKEYDOWN;browser->GetHost()->SendKeyEvent(e);
  CefKeyEvent c=e;c.type=KEYEVENT_CHAR;c.windows_key_code=ch;browser->GetHost()->SendKeyEvent(c);
  e.type=KEYEVENT_KEYUP;e.native_key_code|=int(0xC0000000);browser->GetHost()->SendKeyEvent(e);
 }
 void letter(wchar_t ch){if(ch<32)return;SHORT k=VkKeyScanW(ch);press(k==-1?0:k&0xFF,ch,k!=-1&&(k&0x100)?EVENTFLAG_SHIFT_DOWN:0);}
 // What was typed in the address bar: an address as it is or without its https://, anything else a search.
 static std::string destination(std::string s){
  while(!s.empty()&&s.back()==' ')s.pop_back();size_t a=s.find_first_not_of(' ');if(a==std::string::npos)return "";s=s.substr(a);
  std::string low=s;for(char& c:low)c=char(tolower((unsigned char)c));
  bool words=s.find(' ')!=std::string::npos;
  if(!words&&(low.rfind("https://",0)==0||low.rfind("http://",0)==0))return s;
  size_t dot=s.find('.');std::string host=s.substr(0,s.find_first_of("/?#"));
  if(!words&&dot!=std::string::npos&&dot>0&&dot<host.size()-1&&host.find('@')==std::string::npos)return "https://"+s;
  return "https://duckduckgo.com/?q="+CefURIEncode(s,true).ToString();
 }
 static int height(int asked){return asked<60?60:asked>405?405:asked;}
 void touch(cef_touch_event_type_t type,float x,float y){CefTouchEvent e;e.id=1;e.x=x;e.y=y;e.radius_x=e.radius_y=8;e.pressure=1;e.type=type;e.pointer_type=CEF_POINTER_TYPE_TOUCH;browser->GetHost()->SendTouchEvent(e);}
 void release(float x,float y){if(browser)touch(CEF_TET_RELEASED,x,y);}
 void command(std::string line){
  CEF_REQUIRE_UI_THREAD();if(!browser)return;float x=0,y=0;
  if(sscanf_s(line.c_str(),"tap %f %f",&x,&y)==2){x*=VIEW_W;y*=viewH;touch(CEF_TET_PRESSED,x,y);CefPostDelayedTask(TID_UI,base::BindOnce(&Client::release,this,x,y),60);}
  else if(sscanf_s(line.c_str(),"scroll %f",&y)==1){CefMouseEvent e;e.x=VIEW_W/2;e.y=viewH/2;e.modifiers=EVENTFLAG_PRECISION_SCROLLING_DELTA;
   carry+=y*viewH*1.2f;   // measured: a wheel delta of 120 moves the page 100
   int whole=int(carry);carry-=whole;if(whole)browser->GetHost()->SendMouseWheelEvent(e,0,whole);}
  else if(line=="top"||line=="bottom"){CefMouseEvent e;e.x=VIEW_W/2;e.y=viewH/2;e.modifiers=EVENTFLAG_PRECISION_SCROLLING_DELTA;browser->GetHost()->SendMouseWheelEvent(e,0,line=="top"?1000000:-1000000);}
  else if(sscanf_s(line.c_str(),"height %f",&y)==1){int to=height(int(y));if(to!=viewH){viewH=to;phone();browser->GetHost()->WasResized();
   // the box being typed in stays in sight above the keyboard
   if(typing)CefPostDelayedTask(TID_UI,base::BindOnce(&Client::showBox,this),150);}}
  else if(line=="back"){if(browser->CanGoBack())browser->GoBack();}
  else if(line=="home")browser->GetMainFrame()->LoadURL(startPage());
  else if(line.rfind("go ",0)==0){std::string to=destination(line.substr(3));if(!to.empty())browser->GetMainFrame()->LoadURL(to);}
  else if(line.rfind("text ",0)==0){for(wchar_t ch:CefString(line.substr(5)).ToWString())letter(ch);}
  else if(line=="key backspace")press(VK_BACK,8);
  else if(line=="key enter")press(VK_RETURN,13);
  else if(line=="quit")browser->GetHost()->CloseBrowser(true);
 }
private:
 float carry=0;
 IMPLEMENT_REFCOUNTING(Client);
};

class App:public CefApp,public CefBrowserProcessHandler{
public:
 CefRefPtr<Client> client;
 CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler()override{return this;}
 void OnBeforeCommandLineProcessing(const CefString& type,CefRefPtr<CefCommandLine> c)override{
  if(!type.empty())return;
  c->AppendSwitch("disable-gpu");c->AppendSwitch("disable-gpu-compositing");   // the graphics card is the game's
  c->AppendSwitchWithValue("touch-events","enabled");c->AppendSwitch("disable-smooth-scrolling");   // the list follows the finger at once
  c->AppendSwitch("disable-background-networking");c->AppendSwitch("disable-component-update");
 }
 void OnContextInitialized()override{
  std::string url=CefCommandLine::GetGlobalCommandLine()->GetSwitchValue("start-url");if(url.empty()||url=="home")url=startPage();
  std::string h=CefCommandLine::GetGlobalCommandLine()->GetSwitchValue("page-height");if(!h.empty())viewH=Client::height(atoi(h.c_str()));
  client=new Client;CefWindowInfo wi;wi.SetAsWindowless(nullptr);CefBrowserSettings bs;bs.windowless_frame_rate=30;bs.background_color=CefColorSetARGB(255,255,255,255);
  // A context of its own with no cache path: in memory only. (The global one, with no cache path either,
  // kept its cache on disk under the root path: seen 2026-12-22.)
  CefRequestContextSettings cs;
  CefBrowserHost::CreateBrowser(wi,client,url,bs,nullptr,CefRequestContext::CreateContext(cs,nullptr));
  auto c=client;std::thread([c]{commands(c);}).detach();
 }
private:
 static void commands(CefRefPtr<Client> c){
  std::string line;char b[512];DWORD n=0;
  while(ReadFile(in,b,sizeof b,&n,nullptr)&&n)for(DWORD i=0;i<n;++i){if(b[i]=='\n'){CefPostTask(TID_UI,base::BindOnce(&Client::command,c,line));line.clear();}else if(b[i]!='\r')line+=b[i];}
  CefPostTask(TID_UI,base::BindOnce(&Client::command,c,std::string("quit")));
 }
 IMPLEMENT_REFCOUNTING(App);
};
}

CEF_BOOTSTRAP_EXPORT int RunWinMain(HINSTANCE instance,LPWSTR,int,void* sandbox,cef_version_info_t*){
 CefMainArgs args(instance);CefRefPtr<App> app(new App);
 int code=CefExecuteProcess(args,app,sandbox);if(code>=0)return code;   // one of CEF's own helper processes
 out=GetStdHandle(STD_OUTPUT_HANDLE);in=GetStdHandle(STD_INPUT_HANDLE);
 SetHandleInformation(out,HANDLE_FLAG_INHERIT,0);SetHandleInformation(in,HANDLE_FLAG_INHERIT,0);   // not to the helpers
 CefSettings s;s.windowless_rendering_enabled=true;s.no_sandbox=false;s.log_severity=LOGSEVERITY_ERROR;
 wchar_t t[MAX_PATH];GetTempPathW(MAX_PATH,t);std::wstring root=std::wstring(t)+L"SamuraiTabletWeb";
 std::error_code gone;std::filesystem::remove_all(root,gone);   // ours alone; what the last run left
 CefString(&s.root_cache_path)=root;CefString(&s.log_file)=root+L"\\debug.log";CefString(&s.user_agent)=PHONE;   // no cache_path: nothing kept
 if(!CefInitialize(args,s,app,sandbox))return CefGetExitCode();
 output.start();CefRunMessageLoop();output.end();app->client=nullptr;CefShutdown();return 0;
}
