// The browser (browser\main.cpp) as the plugin sees it: a program of its own, whose messages (pictures
// and a line about the page) a thread here reads from a pipe, and which takes lines of commands. The
// painter copies the newest picture. The browser goes with the game (a job object).
#pragma once
#include <Windows.h>
#include <atomic>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

struct WebProcess{
 static constexpr uint32_t W=1920,H=1080;
 static constexpr size_t SIZE=size_t(W)*H*3/2;      // Y, Cb, Cr one after another
 std::atomic<uint64_t> pictures{0};
 std::atomic<bool> running{false};
 std::string error;                                 // why open failed

 // `exe` may hold %VARIABLES%; `address`: "home" (the browser's start page) or a web address.
 bool open(const std::string& exe,const std::string& address,int height){
  close();error.clear();
  char a[1024];DWORD len=ExpandEnvironmentStringsA(exe.c_str(),a,sizeof a);
  if(!len||len>sizeof a||GetFileAttributesA(a)==INVALID_FILE_ATTRIBUTES){error="browser not found";return false;}
  if((address!="home"&&address.rfind("https://",0)!=0&&address.rfind("http://",0)!=0&&address.rfind("file:///",0)!=0)
     ||address.size()>8000||address.find_first_of("\"\\ \r\n\t")!=std::string::npos){error="bad address";return false;}
  return launch(a,"\""+std::string(a)+"\" --page-height="+std::to_string(height)+" --start-url=\""+address+"\"");
 }
 // One command. The pipe holds far more than a frame's worth, so this doesn't wait.
 bool send(const std::string& line){
  std::lock_guard l(cm);if(!cmdWr||line.find('\n')!=std::string::npos)return false;std::string s=line+"\n";DWORD n=0;
  return WriteFile(cmdWr,s.data(),DWORD(s.size()),&n,nullptr)&&n==s.size();
 }
 void close(){
  {std::lock_guard l(cm);if(cmdWr){CloseHandle(cmdWr);cmdWr=nullptr;}}
  if(job){TerminateJobObject(job,0);CloseHandle(job);job=nullptr;}   // the pipe breaks, the reader ends
  if(reader.joinable())reader.join();
  if(proc){CloseHandle(proc);proc=nullptr;}
  if(rd){CloseHandle(rd);rd=nullptr;}
  running=false;std::lock_guard l(m);have=false;line.clear();pictures=0;
 }
 // Copies the newest picture with `copy(const uint8_t* yuv)`; false when there is none yet.
 template<class F> bool newest(F copy){std::lock_guard l(m);if(!have)return false;copy(front.data());return true;}
 // "<can go back 0/1> <loading 0/1> <typing> <address>" (browser\main.cpp), "" before the first.
 std::string page(){std::lock_guard l(m);return line;}
 ~WebProcess(){close();}
private:
 HANDLE rd=nullptr,proc=nullptr,job=nullptr,cmdWr=nullptr;std::thread reader;std::mutex m,cm;
 std::vector<uint8_t> front,back;std::string line;bool have=false;
 bool launch(const char* exe,std::string cmd){
  SECURITY_ATTRIBUTES sa{sizeof sa,nullptr,TRUE};HANDLE wr=nullptr,cr=nullptr,cw=nullptr;
  if(!CreatePipe(&rd,&wr,&sa,DWORD(SIZE*2))){rd=nullptr;error="no pipe";return false;}
  SetHandleInformation(rd,HANDLE_FLAG_INHERIT,0);
  if(!CreatePipe(&cr,&cw,&sa,65536)){CloseHandle(rd);rd=nullptr;CloseHandle(wr);error="no pipe";return false;}
  SetHandleInformation(cw,HANDLE_FLAG_INHERIT,0);
  HANDLE nul=CreateFileA("NUL",GENERIC_READ|GENERIC_WRITE,FILE_SHARE_READ|FILE_SHARE_WRITE,&sa,OPEN_EXISTING,0,nullptr);
  // Only these handles go to the browser, none of the game's own.
  SIZE_T n=0;InitializeProcThreadAttributeList(nullptr,1,0,&n);std::vector<char> al(n);
  STARTUPINFOEXA si{};si.StartupInfo.cb=sizeof si;si.StartupInfo.dwFlags=STARTF_USESTDHANDLES;
  si.StartupInfo.hStdInput=cr;si.StartupInfo.hStdOutput=wr;si.StartupInfo.hStdError=nul;
  si.lpAttributeList=(LPPROC_THREAD_ATTRIBUTE_LIST)al.data();HANDLE give[3]={cr,wr,nul};
  InitializeProcThreadAttributeList(si.lpAttributeList,1,0,&n);
  UpdateProcThreadAttribute(si.lpAttributeList,0,PROC_THREAD_ATTRIBUTE_HANDLE_LIST,give,sizeof give,nullptr,nullptr);
  PROCESS_INFORMATION pi{};
  BOOL ok=CreateProcessA(exe,cmd.data(),nullptr,nullptr,TRUE,CREATE_NO_WINDOW|CREATE_SUSPENDED|BELOW_NORMAL_PRIORITY_CLASS|EXTENDED_STARTUPINFO_PRESENT,nullptr,nullptr,&si.StartupInfo,&pi);
  DWORD why=GetLastError();
  DeleteProcThreadAttributeList(si.lpAttributeList);CloseHandle(wr);CloseHandle(nul);CloseHandle(cr);
  if(!ok){CloseHandle(rd);rd=nullptr;CloseHandle(cw);error="it did not start ("+std::to_string(why)+")";return false;}
  job=CreateJobObjectA(nullptr,nullptr);JOBOBJECT_EXTENDED_LIMIT_INFORMATION li{};li.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
  SetInformationJobObject(job,JobObjectExtendedLimitInformation,&li,sizeof li);AssignProcessToJobObject(job,pi.hProcess);
  {std::lock_guard l(cm);cmdWr=cw;}
  front.resize(SIZE);back.resize(SIZE);running=true;
  ResumeThread(pi.hThread);CloseHandle(pi.hThread);proc=pi.hProcess;
  reader=std::thread([this]{read();});
  return true;
 }
 bool take(void* p,size_t size){size_t got=0;while(got<size){DWORD n=0;if(!ReadFile(rd,(uint8_t*)p+got,DWORD(size-got),&n,nullptr)||!n)return false;got+=n;}return true;}
 void read(){
  for(;;){
   uint32_t head[2];if(!take(head,sizeof head))break;
   if(head[0]==1&&head[1]==SIZE){
    if(!take(back.data(),SIZE))break;
    {std::lock_guard l(m);front.swap(back);have=true;}
    pictures.fetch_add(1);
   }else if(head[0]==2&&head[1]>0&&head[1]<65536){
    std::string s(head[1],0);if(!take(s.data(),s.size()))break;
    std::lock_guard l(m);line=std::move(s);
   }else break;   // not our browser's words
  }
  running=false;
 }
};
