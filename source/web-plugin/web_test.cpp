// The browser outside the game: does a page come, do taps and scrolling land, how fast is it?
// web_test <SamuraiBrowser.exe> <address> <page height> <out folder> [steps]: "wait <ms>", "shot <name>",
// "info", "burst" (30 scrolls down and up a second), or a browser command.
#include <chrono>
#include <cstdio>
#include "web_process.hpp"
int main(int argc,char** argv){
 if(argc<5){puts("web_test <browser> <address> <page height> <out folder> [steps]");return 2;}
 using C=std::chrono::steady_clock;WebProcess v;std::string out=argv[4];auto t0=C::now();
 auto ms=[&]{return std::chrono::duration<double,std::milli>(C::now()-t0).count();};
 if(!v.open(argv[1],argv[2],atoi(argv[3]))){printf("open: %s\n",v.error.c_str());return 1;}
 while(!v.pictures&&v.running&&ms()<20000)Sleep(5);
 printf("first picture after %.0f ms, running %d\n",ms(),int(v.running));
 for(int i=5;i<argc;++i){std::string c=argv[i];
  if(c.rfind("wait ",0)==0)Sleep(atoi(c.c_str()+5));
  else if(c=="info")printf("[%6.0f ms] %s\n",ms(),v.page().c_str());
  else if(c.rfind("shot ",0)==0){FILE* f=nullptr;fopen_s(&f,(out+"\\"+c.substr(5)+".yuv").c_str(),"wb");bool ok=f&&v.newest([&](const uint8_t* p){fwrite(p,1,WebProcess::SIZE,f);});if(f)fclose(f);
   printf("[%6.0f ms] shot %s %s, %llu pictures; %s\n",ms(),c.c_str()+5,ok?"ok":"NONE",(unsigned long long)v.pictures.load(),v.page().c_str());}
  else if(c=="burst"){uint64_t a=v.pictures;auto s=C::now();for(int k=0;k<120;++k){v.send(k<60?"scroll -0.03":"scroll 0.03");Sleep(25);}double d=std::chrono::duration<double>(C::now()-s).count();printf("scrolling: %.1f pictures/s\n",(v.pictures-a)/d);}
  else if(!v.send(c))printf("send failed: %s\n",c.c_str());
 }
 auto a=C::now();v.close();printf("closed in %.0f ms\n",std::chrono::duration<double,std::milli>(C::now()-a).count());return 0;
}
