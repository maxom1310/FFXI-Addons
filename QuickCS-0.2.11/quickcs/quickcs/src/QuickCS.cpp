// QuickCS for the verified December 2026 US FFXI client.
// TrueFPS non-smooth step and menu policy adapted for Windower. See TrueFPS-LICENSE.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <cstring>
#include <cstdio>

struct lua_State;
extern "C" {
int lua_tointeger(lua_State*,int);
int lua_toboolean(lua_State*,int); void lua_pushboolean(lua_State*,int);
void lua_pushstring(lua_State*,const char*); void lua_pushnumber(lua_State*,double);
void lua_createtable(lua_State*,int,int); void lua_pushcclosure(lua_State*,int(*)(lua_State*),int);
void lua_setfield(lua_State*,int,const char*);
}
static uintptr_t image=0, eventFlag=0, menuFocus=0, stockTick=0;
static volatile LONG armed=0, deadline=0, installed=0, scaled=0, guarded=0;

static volatile LONG expired=0, unfocused=0, noEvent=0, menu=0, unreadable=0;
#ifdef CSTEMPO_TEST
static bool testForeground=true;
#endif
static const char* reason="not initialized";

static volatile LONG background=0, factor=6;
static bool pauseMenu(uintptr_t window) {
    auto def=*reinterpret_cast<const uintptr_t*>(window+4);
    if(def<65536) return true;
    auto raw=reinterpret_cast<const char*>(def+0x46);
    if(memcmp(raw,"menu    ",8)) return false;
    char name[9]={};
    for(int i=0;i<8 && raw[i+8] && raw[i+8]!=' ';++i) name[i]=raw[i+8];
    return !_stricmp(name,"query") || !_stricmp(name,"evitem") ||
           !_stricmp(name,"evitem01") || !_stricmp(name,"comyn");
}
static bool foreground() {
#ifdef CSTEMPO_TEST
    return testForeground;
#else
    DWORD pid=0;
    HWND hwnd=GetForegroundWindow();
    return hwnd && GetWindowThreadProcessId(hwnd,&pid) && pid==GetCurrentProcessId();
#endif
}
static volatile LONG* eventGuard() {
    __try {
        if (!*reinterpret_cast<const volatile unsigned char*>(eventFlag)) return &noEvent;
        auto window=*reinterpret_cast<const volatile uintptr_t*>(menuFocus);
        if (window && *reinterpret_cast<const volatile int*>(window+0x10)!=0xE &&
                      *reinterpret_cast<const volatile unsigned char*>(window+0x70)==0 && pauseMenu(window)) return &menu;
        return nullptr;
    } __except(EXCEPTION_EXECUTE_HANDLER) { return &unreadable; }
}
#include "recovery.h"
extern "C" int __cdecl shouldScale(uintptr_t ret,uintptr_t runner) {
    if (!armed) return 0;
    volatile LONG* blocked=nullptr;
    // Windower dispatches Lua on a different thread from the game clocks.
    if (static_cast<LONG>(static_cast<DWORD>(deadline)-GetTickCount())<=0) blocked=&expired;
    else if (!background && !foreground()) blocked=&unfocused;
    else blocked=eventGuard();
    if (blocked) {
        InterlockedIncrement(&generation);
        InterlockedIncrement(blocked);InterlockedIncrement(&guarded);return 0;
    }
    InterlockedIncrement(&scaled);
    const auto rva=ret-image-5;
    if(rva>=moves[0].rva && rva<=0xb596d)
        for(auto m:moves) if(rva==m.rva) return moveStep(runner,GetTickCount());
    return 1;
}
__declspec(naked) static void tickHook() {
    __asm {
        pushfd
        cmp dword ptr [armed],0
        je stock
        pushad
        mov ebp, esp
        sub esp, 528
        and esp, 0FFFFFFF0h
        fxsave [esp]
        push esi
        push dword ptr [ebp+36]
        call shouldScale
        add esp,8
        fxrstor [esp]
        mov esp,ebp
        cmp eax,1
        jbe ordinary
        push eax
        fld dword ptr [esp]
        add esp,4
        popad
        popfd
        ret
    ordinary:
        test eax,eax
        jnz faster
        popad
    stock:
        popfd
        jmp dword ptr [stockTick]
    faster:
        popad
        popfd
        call dword ptr [stockTick]
        fimul dword ptr [factor]
        ret
    }
}
static bool validate(uintptr_t b) {
    constexpr uint32_t tick=0x14cf0, timestamp=0x6b113b4b, size=0xc17000;
    const auto dos=reinterpret_cast<const IMAGE_DOS_HEADER*>(b);
    if (dos->e_magic!=IMAGE_DOS_SIGNATURE || dos->e_lfanew<=0 || dos->e_lfanew>0x1000) return false;
    const auto nt=reinterpret_cast<const IMAGE_NT_HEADERS32*>(b+dos->e_lfanew);
    if(nt->Signature!=IMAGE_NT_SIGNATURE || nt->FileHeader.Machine!=IMAGE_FILE_MACHINE_I386 ||
       nt->FileHeader.TimeDateStamp!=timestamp || nt->OptionalHeader.SizeOfImage!=size) return false;
    // Exact expected clock code, adjusted only for the loader's relocation of absolute operands.
    unsigned char expect[]={0x8b,0x0d,0,0,0,0,0xd9,0x41,0x28,0xd8,0x1d,0,0,0,0,0xdf,0xe0,0xf6,0xc4,0x05,0x7a,0x07,0xd9,0x05,0,0,0,0,0xc3,0xd9,0x41,0x28,0xc3};
    uint32_t app=static_cast<uint32_t>(b+0x457aac), one=static_cast<uint32_t>(b+0x32a61c);
    memcpy(expect+2,&app,4); memcpy(expect+11,&one,4); memcpy(expect+24,&one,4);
    if(memcmp(reinterpret_cast<void*>(b+tick),expect,sizeof expect)) return false;
    // Recognize the two independently found event-flag references and the menu-focus reference.
    uint32_t flag=0, cleanup=0, focus=0;
    memcpy(&flag,reinterpret_cast<void*>(b+0x87161),4);
    memcpy(&cleanup,reinterpret_cast<void*>(b+0xae91d),4);
    memcpy(&focus,reinterpret_cast<void*>(b+0x1614b2),4);
    if(flag!=b+0x488ff8 || cleanup!=flag || focus!=b+0x622a44 ||
       *reinterpret_cast<const unsigned char*>(b+0x87160)!=0xa0 ||
       *reinterpret_cast<const unsigned char*>(b+0x1614b0)!=0x3b) return false;

    return !memcmp(reinterpret_cast<void*>(b+0x14d20),expect,sizeof expect)
        && *reinterpret_cast<const float*>(one)==1.f;
}
// Both accessors have identical position-independent bodies. Keep the fallback
// and DLL alive for calls in flight during unload or a Lua reload.
struct Entry { volatile LONG64* address; LONG64 stock, jump; };
static Entry entries[2];
static bool swapEntry(Entry e,bool enable) {
    auto p=const_cast<LONG64*>(e.address);
    DWORD old=0,unused=0;
    if(!VirtualProtect(p,8,PAGE_EXECUTE_READWRITE,&old)) return false;
    LONG64 from=enable?e.stock:e.jump, to=enable?e.jump:e.stock;
    auto observed=InterlockedCompareExchange64(e.address,to,from);
    FlushInstructionCache(GetCurrentProcess(),p,8);
    VirtualProtect(p,8,old,&unused);
    return observed==from || (!enable && observed==to);
}
static void detach(){
    InterlockedExchange(&armed,0);
    if(!installed) return;
    bool ok=swapEntry(entries[1],false);
    ok=swapEntry(entries[0],false) && ok;
    installed=0;
    reason=ok?"stock restored":"inactive - timing site changed, restart client";
}
static bool installAt(uintptr_t b) {
    if(installed) return true;
    if(!b || !validate(b)){reason="unsupported build or timing hook present (restart client after old QCS)";return false;}
    if(!stockTick){
        HMODULE self=nullptr;
        if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,reinterpret_cast<LPCWSTR>(&tickHook),&self)){
            reason="could not pin module";return false;
        }
        auto original=VirtualAlloc(nullptr,64,MEM_COMMIT|MEM_RESERVE,PAGE_READWRITE);
        if(!original){reason="fallback allocation failed";return false;}
        memcpy(original,reinterpret_cast<void*>(b+0x14cf0),33);
        DWORD old=0;
        if(!VirtualProtect(original,64,PAGE_EXECUTE_READ,&old)){
            VirtualFree(original,0,MEM_RELEASE);reason="fallback protection failed";return false;
        }
        FlushInstructionCache(GetCurrentProcess(),original,33);
        stockTick=reinterpret_cast<uintptr_t>(original);
        image=b;eventFlag=b+0x488ff8;menuFocus=b+0x622a44;
    }
    if(image!=b){reason="game reloaded, restart client";return false;}
    for(int i=0;i<2;++i){
        auto at=b+(i?0x14d20:0x14cf0);
        unsigned char jump[8]={0xe9,0,0,0,0,0x90,0x90,0x90};
        uint32_t disp=reinterpret_cast<uintptr_t>(&tickHook)-at-5;
        memcpy(jump+1,&disp,4);
        auto& e=entries[i];
        e.address=reinterpret_cast<volatile LONG64*>(at);
        memcpy(&e.stock,reinterpret_cast<void*>(stockTick),8);
        memcpy(&e.jump,jump,8);
        if(!swapEntry(e,true)){
            if(i) swapEntry(entries[0],false);
            reason="could not enable both game clocks";return false;
        }
    }
    movesValid=validateMoves(b);
    InterlockedIncrement(&generation);
    playerIndex=helps=samples=0;
    scaled=guarded=expired=unfocused=noEvent=menu=unreadable=0;
    installed=1; reason="both clocks installed";return true;
}
static bool install() {
    if(GetModuleHandleW(L"truefps.dll") || GetModuleHandleW(L"framefix.dll") || GetModuleHandleW(L"xiris.dll")) {
        reason="another timing module is active";return false;
    }
    return installAt(reinterpret_cast<uintptr_t>(GetModuleHandleW(L"FFXiMain.dll")));
}
static int init(lua_State* L){lua_pushboolean(L,install());lua_pushstring(L,reason);return 2;}
static int pulse(lua_State* L){
    if(installed && lua_toboolean(L,1)){
        InterlockedExchange(&playerIndex,lua_tointeger(L,4));
        InterlockedIncrement(&frameNo);
        background=lua_toboolean(L,2); factor=lua_toboolean(L,3)?6:2;

        InterlockedExchange(&deadline,static_cast<LONG>(GetTickCount()+400));
        InterlockedExchange(&armed,1);
    }else detach();
    return 0;
}
static int status(lua_State* L){
    char counts[192];
    sprintf_s(counts,"pulse timeout %ld | not focused %ld | event off %ld | menu %ld | unreadable %ld",
        expired,unfocused,noEvent,menu,unreadable);
    char state[128];
    sprintf_s(state,"%s | NPC recovery %s | samples %ld | boosts %ld",reason,
        !movesValid?"unavailable":playerIndex<=0?"waiting for player":"ready",samples,helps);
    lua_pushstring(L,state);lua_pushnumber(L,scaled);lua_pushnumber(L,guarded);lua_pushstring(L,counts);return 4;
}
extern "C" int __cdecl luaopen__quickcs(lua_State* L){
    lua_createtable(L,0,3);
    lua_pushcclosure(L,init,0);lua_setfield(L,-2,"init");
    lua_pushcclosure(L,pulse,0);lua_setfield(L,-2,"pulse");
    lua_pushcclosure(L,status,0);lua_setfield(L,-2,"status");
    return 1;
}

