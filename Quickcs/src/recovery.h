// NPC movement recovery adapted from TrueFPS smooth.h (see TrueFPS-LICENSE).
// Windower supplies a render sequence and player index. Use elapsed milliseconds
// for the stall threshold so foreground and background clients agree.
struct MoveSite { unsigned rva; unsigned char operand; bool distance; };
static constexpr MoveSite moves[]={
    {0xb303e,20,true},{0xb308e,20,false},{0xb30d1,24,false},
    {0xb3398,20,true},{0xb33e0,20,false},{0xb3423,24,false},{0xb3466,24,false},
    {0xb57e2,20,true},{0xb58ed,20,false},{0xb5930,24,false},{0xb596d,24,false}
};
static bool validateMoves(uintptr_t b){
    for(auto m:moves){
        auto p=reinterpret_cast<const unsigned char*>(b+m.rva);
        int32_t offset; memcpy(&offset,p+1,4);
        if(p[0]!=0xe8 || m.rva+5+offset!=0x14cf0 || p[5]!=0xd8 ||
           p[6]!=0x4c || p[7]!=0x24 || p[8]!=m.operand) return false;
        unsigned char tail[]={0x8b,0x86,0x60,2,0,0};
        if(m.distance){
            uintptr_t addr=b+0x32c160;
            tail[0]=0xd8; tail[1]=0x0d; memcpy(tail+2,&addr,4);
        }
        if(memcmp(p+9,tail,6)) return false;
    }
    return true;
}
static volatile LONG playerIndex=0, frameNo=0, generation=0, helps=0, samples=0;
static bool movesValid=false;
struct MoveState {
    uintptr_t runner,actor;
    DWORD last,start,frame,epoch;
    unsigned short index,cursor;
    float pos[3];
    int result;
};
static thread_local MoveState clocks[64]={};
// Return 1 for ordinary QCS scaling, or the bits of a positive replacement step.
static int moveStep(uintptr_t runner,DWORD now){
    const LONG me=playerIndex;
    if(!movesValid || me<=0 || me>=0x1000 || runner<65536 || runner>0xffffffffu-0x264) return 1;
    MoveState s={};
    float base;
    __try {
        s.index=*reinterpret_cast<const unsigned short*>(runner+2);
        if(s.index==me || s.index>=0x1000) return 1;
        s.cursor=*reinterpret_cast<const unsigned short*>(runner+0x256);
        s.actor=*reinterpret_cast<const uintptr_t*>(runner+0x260);
        if(s.actor<65536 || s.actor>0xffffffffu-0x150) return 1;
        memcpy(s.pos,reinterpret_cast<void*>(s.actor+0x140),sizeof s.pos);
        auto app=*reinterpret_cast<const uintptr_t*>(image+0x457aac);
        base=*reinterpret_cast<const float*>(app+0x28);
    } __except(EXCEPTION_EXECUTE_HANDLER) { return 1; }
    if(!(base>=0 && base<20)) return 1;
    base=(base<1?1:base)*factor;
    s.runner=runner; s.frame=frameNo; s.epoch=generation;
    s.start=s.last=now; s.result=1;
    MoveState* slot=nullptr;
    for(auto& c:clocks){
        if(c.runner==runner){slot=&c;break;}
        if(!slot && (!c.runner || c.epoch!=s.epoch || now-c.last>2000)) slot=&c;
    }
    if(!slot) return 1;
    auto& old=*slot;
    if(old.runner==runner && old.epoch==s.epoch && old.actor==s.actor && old.index==s.index){
        if(old.frame==s.frame) return old.result;
        if(s.frame-old.frame<=2 && now-old.last<400 && old.cursor==s.cursor &&
           memcmp(s.pos,old.pos,sizeof s.pos)==0) s.start=old.start;
    }
    InterlockedIncrement(&samples);
    DWORD level=(now-s.start)/500;
    if(level && base<20){
        float value=base*(1+level);
        if(value>20) value=20;
        memcpy(&s.result,&value,4);
        InterlockedIncrement(&helps);
    }
    old=s;
    return s.result;
}
