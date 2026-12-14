#include <intrin.h>
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdint>
#include <cstdio>
#include <cstring>
struct lua_State;
extern "C" int lua_tointeger(lua_State*,int);
extern "C" void lua_pushstring(lua_State*,const char*);
template<typename T> bool readAt(uintptr_t addr,T& dst){
    SIZE_T n=0;
    return addr>=65536 && ReadProcessMemory(GetCurrentProcess(),(void*)addr,&dst,sizeof dst,&n) && n==sizeof dst;
}
static bool supported(uintptr_t b){
    IMAGE_DOS_HEADER dos={}; IMAGE_NT_HEADERS32 nt={};
    DWORD table=0;
    return b && readAt(b,dos) && dos.e_magic==IMAGE_DOS_SIGNATURE &&
      readAt(b+dos.e_lfanew,nt) && nt.Signature==IMAGE_NT_SIGNATURE &&
      nt.FileHeader.TimeDateStamp==0x6b113b4b && nt.OptionalHeader.SizeOfImage==0xc17000 &&
      readAt(b+0xbce64,table) && table==b+0x481ca0;
}
struct Row {
    DWORD id,flags,actor,runner;
    WORD pc,slot,saved,priority;
    BYTE op;
    bool loaded,script,verified;
};
static Row sample(uintptr_t b,unsigned idx,DWORD id){
    Row r={}; DWORD a=0,code=0;
    if(idx>=4096 || !readAt(b+0x481ca0+4*idx,a) || !a ||
       !readAt(a+0x78,r.id) || r.id!=id || !readAt(a+0x120,r.flags)) return r;
    r.loaded=true;
    readAt(a+0xa0,r.actor);
    if(!readAt(a+0xd4,r.runner) || !r.runner) return r;
    auto v=r.runner;
    if(!readAt(v+0x258,r.slot) || r.slot>=16 || !readAt(v+0x256,r.pc) ||
       !readAt(v+0x24+32*r.slot,r.priority) || !readAt(v+0x26+32*r.slot,r.saved) ||
       !readAt(v+0x20,code) || !code || !readAt(code+r.pc,r.op)) return r;
    r.script=true;
    if(id==17871213){
        const BYTE expected[]={0x80,0x6e,0xb1,0x10,1,0x80,0xf0,0xff,0xff,0x7f,0x48,0x15,0x80,0x23};
        BYTE data[sizeof expected];
        r.verified=readAt(code+0x1ac,data) && !memcmp(data,expected,sizeof data);
    }
    return r;
}
static Row npcRow(uintptr_t b,DWORD id){
    unsigned expected=id & 0xfff;
    Row r=sample(b,expected,id);
    if(r.loaded) return r;
    // A cutscene may relocate an actor. Only inspect rows matching the full ID.
    DWORD entries[4096];
    if(!readAt(b+0x481ca0,entries)) return r;
    for(unsigned i=0;i<4096;i++){
        if(!entries[i] || i==expected) continue;
        DWORD found=0;
        if(readAt(entries[i]+0x78,found) && found==id) return sample(b,i,id);
    }
    return r;
}
#ifdef ICE_TEST
static void formatRow(char* out,size_t n,const char* tag,const Row& r){
    if(!r.loaded){sprintf_s(out,n,"%s unavailable",tag);return;}
    int k=sprintf_s(out,n,"%s flags=%08lX model=%d",tag,r.flags,r.actor!=0);
    if(k<0)return;
    if(!r.script){sprintf_s(out+k,n-k," no cursor");return;}
    sprintf_s(out+k,n-k," pc=%04X op=%02X stack=%u/%u/%04X%s",r.pc,r.op,r.slot,r.priority,r.saved,r.verified?" DAT-match":"");
}

#endif
// Breaking the Ice only. Leave the interpreter to perform its normal cleanup.
static const char* dismiss(uintptr_t b,bool request,DWORD now,bool reset=false){
    static DWORD since=0,owner=0;
    static bool used[2]={};
    static WORD lastPc=0;
    static DWORD previous=0;
    if(reset){
        owner=0; used[0]=used[1]=false;
        return "reset";
    }
    if(now-previous>350) owner=0;
    previous=now;
    BYTE handler[17]={0x0f,0xbe,0x05,0,0,0,0,0x56,0x83,0xe8,0,0x8b,0xf1,0x74,0x2c,0x48,0x74};
    uintptr_t flag=b+0x4893b8;
    memcpy(handler+3,&flag,4);
    BYTE live[17],state=0,active=0;
    auto r=npcRow(b,17871213);
    const bool back=r.pc==0x4f9;
    if(back){
        const BYTE expected[]={0x1c,0x16,0x80,0x48,0x15,0x80,0x23,0x29,8,0xf0,0xff,0xff,0x7f,0x0b};
        DWORD code=0;
        BYTE actual[sizeof expected];
        if(!readAt(r.runner+0x20,code) || !readAt(code+0x4f3,actual) ||
           memcmp(actual,expected,sizeof actual)) r.verified=false;
    }
    if(!r.verified || (!back && r.pc!=0x1b9) || r.saved!=r.pc || r.slot!=0 || r.priority!=16 ||
       r.op!=0x23 || !readAt(b+0xb2ec0,live) || memcmp(handler,live,17) ||
       !readAt(flag,state) || state!=1 || !readAt(b+0x488ff8,active) || !active){
        owner=0;return "No matching empty dialogue wait. No change.";
    }
    if(used[back])return "Already tried once. No change.";
    if(owner!=r.runner || lastPc!=r.pc){lastPc=r.pc;owner=r.runner;since=now;}
    if(now-since<500)return "Empty message pending. Checking for 500 ms.";
    if(!request)return "Empty message confirmed. Manual recovery ready.";
    used[back]=true;
    return _InterlockedCompareExchange8((volatile char*)flag,0,1)==1 ?
        (back?"released return 04F9":"released outbound 01B9") : "Wait changed. No action.";
}
#ifndef ICE_TEST
extern "C" __declspec(dllexport) int __cdecl luaopen_qcsice(lua_State* L){
    const int zone=lua_tointeger(L,1), event=lua_tointeger(L,2);
    uintptr_t b=(uintptr_t)GetModuleHandleW(L"FFXiMain.dll");
    if(zone!=267 || event!=26) lua_pushstring(L,dismiss(b,false,0,true));
    else lua_pushstring(L,supported(b)?dismiss(b,true,GetTickCount()):"Unsupported build");
    return 1;
}
#else
#include <cassert>
int main(int argc,char** argv){
    assert(argc==2);
    uintptr_t b=(uintptr_t)VirtualAlloc((void*)0x10000000,0xc17000,MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);
    FILE* f=nullptr;assert(b==0x10000000 && fopen_s(&f,argv[1],"rb")==0);
    assert(fread((void*)b,1,0xc17000,f)==0xc17000);fclose(f);assert(supported(b));
    DWORD a=b+0x700000,v=a+4096,code=v+4096;
    *(DWORD*)(b+0x481ca0+365*4)=a;*(DWORD*)(a+0x78)=17871213;*(DWORD*)(a+0xd4)=v;
    *(DWORD*)(v+32)=code;*(WORD*)(v+0x258)=1;
    memcpy((void*)(code+0x1ac),"\x80\x6e\xb1\x10\x01\x80\xf0\xff\xff\x7f\x48\x15\x80\x23",14);
    for(int i=0;i<3;i++){
        *(WORD*)(v+0x256)=*(WORD*)(v+0x46)=(WORD)(i==0?0x1ac:i==1?0x1b1:0x1b9);
        Row r=npcRow(b,17871213);assert(r.verified && r.op==(i==2?0x23:0x80));
        char line[160];formatRow(line,sizeof line,"Director",r);puts(line);
    }

    *(WORD*)(v+0x258)=0;*(WORD*)(v+0x24)=16;*(WORD*)(v+0x26)=0x1b9;
    auto& flag=*(BYTE*)(b+0x4893b8);flag=1;*(BYTE*)(b+0x488ff8)=1;
    auto cursor=[&](WORD pc){*(WORD*)(v+0x256)=*(WORD*)(v+0x26)=pc;};
    auto poll=[&](DWORD t){return dismiss(b,true,t);};
    cursor(0x1ac);poll(1);assert(flag==1);
    cursor(0x1b9);poll(100);poll(350);poll(599);assert(flag==1);
    flag=2;poll(600);assert(flag==2);
    flag=1;poll(650);poll(1100);poll(1350);assert(flag==1);
    puts(poll(1600));assert(!flag && *(WORD*)(v+0x256)==0x1b9);
    flag=1;poll(1700);poll(2000);poll(2300);assert(flag==1);
    cursor(0x48d);*(BYTE*)(code+0x48d)=0x25;
    poll(2400);poll(2700);poll(3000);assert(flag==1);
    cursor(0x4f9);*(BYTE*)(code+0x4f9)=0x23;
    poll(3100);poll(3400);poll(3700);assert(flag==1);
    memcpy((void*)(code+0x4f3),"\x1c\x16\x80\x48\x15\x80\x23\x29\x08\xf0\xff\xff\x7f\x0b",14);
    poll(3800);poll(4050);assert(flag==1);
    puts(poll(4300));assert(flag==0);
    flag=1;poll(4400);poll(4700);poll(5000);assert(flag==1);
    dismiss(b,false,0,true);poll(5100);poll(5350);assert(flag==1);
    poll(5600);assert(flag==0);
    puts("PASS return wait, choice exclusion, signature, delay and one shot");
    *(DWORD*)(b+0x481ca0+365*4)=0;
    *(DWORD*)(b+0x481ca0+500*4)=a;
    assert(npcRow(b,17871213).verified && !npcRow(b,17871214).loaded);
    *(DWORD*)(a+0x78)=17871214;
    assert(npcRow(b,17871214).loaded && !npcRow(b,17871213).loaded);
    puts("PASS relocated actor and ID mismatch");
    assert(!sample(b,500,42).loaded && !sample(b,4096,0).loaded);
}
#endif
