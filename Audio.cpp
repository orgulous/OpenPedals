#include "Bridge.h"
#include "Effects/Chain.hpp"
#include <memory>
#include <CoreAudio/CoreAudio.h>
#include <atomic>
#include <cstring>
#include <string>
#include <vector>
static AudioDeviceID dev;
static AudioDeviceIOProcID proc;
static std::atomic<float> peak[2]{};
static std::atomic<int> fault{0},frames{0};
static PatchBus bus;
static std::unique_ptr<Engine> engine;
static double hz;
static int channel;
void openPedalsSet(float l,float v,int bypass,float blend,const OpenPedalsPedal *pedals,int count){
    Patch p;
    p.level=l*.01f;
    p.master=v*.01f;
    p.bypass=bypass;
    p.blend=blend*.01f;
    p.count=std::clamp(count,0,MaxPedals);
    for(int i=0;i<p.count;i++){
        auto s=pedals[i];
        p.pedals[i]={s.kind,s.path,s.a*.01f,s.b*.01f,s.level*.02f,s.on};
    }
    bus.publish(p);
}
float openPedalsPeak(int i){return peak[i].exchange(0);}
int openPedalsRate(){return int(hz);}
int openPedalsFrames(){return frames.exchange(0);}
int openPedalsFault(){return fault.load();}
static OSStatus render(AudioDeviceID,const AudioTimeStamp*,const AudioBufferList* in,
 const AudioTimeStamp*,AudioBufferList* out,const AudioTimeStamp*,void*){
    if(!out)return 0;
    for(UInt32 j=0;j<out->mNumberBuffers;j++){
        auto &b=out->mBuffers[j];if(b.mData)std::memset(b.mData,0,b.mDataByteSize);
    }
    if(!in||!in->mNumberBuffers||!out->mNumberBuffers)return 0;
    auto &src=in->mBuffers[0];
    if(!src.mData||src.mNumberChannels<=unsigned(channel)){fault=1;return 0;}
    unsigned n=src.mDataByteSize/(sizeof(float)*src.mNumberChannels);
    frames=int(n);
    engine->begin(bus.read());
    float ip=0,op=0;
    for(unsigned i=0;i<n;i++){
        float x=static_cast<float*>(src.mData)[i*src.mNumberChannels+channel];
        float y=engine->tick(x,float(hz));
        ip=std::max(ip,std::abs(x));op=std::max(op,std::abs(y));
        for(UInt32 j=0;j<out->mNumberBuffers;j++){
            auto &b=out->mBuffers[j];
            if(b.mData && (i+1)*b.mNumberChannels<=b.mDataByteSize/sizeof(float))
                for(unsigned k=0;k<b.mNumberChannels;k++)
                    static_cast<float*>(b.mData)[i*b.mNumberChannels+k]=y;
        }
    }
    if(ip>peak[0])peak[0]=ip;
    if(op>peak[1])peak[1]=op;
    return 0;
}
template<class T> static bool readProp(AudioObjectID id,UInt32 key,T &v,UInt32 scope=kAudioObjectPropertyScopeGlobal){
    AudioObjectPropertyAddress addr{key,scope,0};
    UInt32 size=sizeof(v);
    return !AudioObjectGetPropertyData(id,&addr,0,nullptr,&size,&v);
}
static UInt32 previousFrames = 0, requestedFrames = 0;

static bool setBuffer(UInt32 size) {
    AudioObjectPropertyAddress address{kAudioDevicePropertyBufferFrameSize,
                                       kAudioObjectPropertyScopeGlobal, 0};
    return AudioObjectSetPropertyData(dev, &address, 0, nullptr, sizeof(size), &size) == noErr;
}

static void configureBuffer(int target) {
    UInt32 current = 0;
    AudioValueRange range{};
    if (target <= 0 || !readProp(dev, kAudioDevicePropertyBufferFrameSize, current) ||
        !readProp(dev, kAudioDevicePropertyBufferFrameSizeRange, range)) return;

    UInt32 size = std::clamp(double(target), range.mMinimum, range.mMaximum);
    if (current && current != size && setBuffer(size)) {
        previousFrames = current;
        requestedFrames = size;
    }
}

void openPedalsStop(){
    if(proc){AudioDeviceStop(dev,proc);AudioDeviceDestroyIOProcID(dev,proc);proc=nullptr;}
    // Leave changes made by another audio client in place.
    UInt32 current = 0;
    if (previousFrames && readProp(dev, kAudioDevicePropertyBufferFrameSize, current)
        && current == requestedFrames) {
        setBuffer(previousFrames);
    }
    previousFrames = requestedFrames = 0;
}
int openPedalsStart(int ch, int bufferFrames){
    openPedalsStop();fault=0;frames=0;channel=ch;engine=std::make_unique<Engine>();
    AudioObjectPropertyAddress a{kAudioHardwarePropertyDevices,kAudioObjectPropertyScopeGlobal,0};
    UInt32 size=0;
    if(AudioObjectGetPropertyDataSize(kAudioObjectSystemObject,&a,0,nullptr,&size))return 1;
    std::vector<AudioDeviceID> ids(size/sizeof(AudioDeviceID));
    if(AudioObjectGetPropertyData(kAudioObjectSystemObject,&a,0,nullptr,&size,ids.data()))return 1;
    dev=0;
    for(auto id:ids){
        CFStringRef name=nullptr;
        if(!readProp(id,kAudioObjectPropertyName,name)||!name)continue;
        char s[256]={};CFStringGetCString(name,s,sizeof s,kCFStringEncodingUTF8);CFRelease(name);
        if(std::string(s).find("iRig USB")!=std::string::npos){dev=id;break;}
    }
    if(!dev)return 1;
    if(!readProp(dev,kAudioDevicePropertyNominalSampleRate,hz)||hz<44100||hz>96000)return 2;
    for(auto scope:{kAudioDevicePropertyScopeInput,kAudioDevicePropertyScopeOutput}){
        AudioStreamBasicDescription fmt{};
        if(!readProp(dev,kAudioDevicePropertyStreamFormat,fmt,scope)||
           fmt.mFormatID!=kAudioFormatLinearPCM||!(fmt.mFormatFlags&kAudioFormatFlagIsFloat)||
           fmt.mBitsPerChannel!=32||fmt.mSampleRate!=hz)return 2;
        if(scope==kAudioDevicePropertyScopeInput&&fmt.mChannelsPerFrame<=unsigned(ch))return 3;
    }
    configureBuffer(bufferFrames);
    if(AudioDeviceCreateIOProcID(dev,render,nullptr,&proc)){openPedalsStop();return 4;}
    if(AudioDeviceStart(dev,proc)){openPedalsStop();return 4;}
    return 0;
}
