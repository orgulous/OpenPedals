#pragma once
#include "SmallAmp.hpp"
#include "Plate.hpp"
#include <algorithm>
#include <array>
#include <atomic>

// Stored in signal order: common input, top row, bottom row, common output.
// Swift's Effect.rawValue and these constants are the preset bridge ABI.
enum Kind { Pickup=1, Compressor, Wah, Muff, Rat, DS, Heavy, Face, Screamer,
            Preamp, Combo, MidEQ, Tape, DoubleTrack, PlateVerb, Echo, Boost, Cabinet, Chorus, Acoustic, Tremolo, Spring, Sparkle };
constexpr int MaxPedals=16;
struct Pedal {
    int kind=0, path=0;
    float a=0,b=0,level=1,on=1;
};
struct Patch {
    float level=0,master=0;
    bool bypass=false;
    int count=0;
    float blend=0;
    Pedal pedals[MaxPedals]{};
    bool sameLayout(const Patch& p) const {
        if(count!=p.count)return false;
        for(int i=0;i<count;i++)
            if(pedals[i].kind!=p.pedals[i].kind || pedals[i].path!=p.pedals[i].path)return false;
        return true;
    }
};

// One UI writer and one audio reader. Each owns one buffer exclusively.
// Only the middle index crosses threads, so the callback never waits.
struct PatchBus {
    Patch slots[3]{};
    static constexpr unsigned dirty=4;
    std::atomic<unsigned> middle{1};
    unsigned front=0,back=2;
    void publish(const Patch& p){
        slots[back]=p;
        back=middle.exchange(back|dirty,std::memory_order_acq_rel)&3;
    }
    const Patch& read(){
        if(middle.load(std::memory_order_acquire)&dirty)
            front=middle.exchange(front,std::memory_order_acq_rel)&3;
        return slots[front];
    }
};

struct Pole {
    float z=0;
    float lp(float x,float f,float hz){
        z+=(1-std::exp(-6.2831853f*f/hz))*(x-z);
        return z;
    }
};
struct Peak {
    float lo=0,band=0;
    float bp(float x,float hz,float f,float damping){
        float g=std::tan(3.14159265f*f/hz);
        float b=(band+g*(x-lo))/(1+g*(g+damping));
        float l=lo+g*b;
        band=2*b-band;lo=2*l-lo;
        return b;
    }
};
// Linear interpolation and filtered decimation around hard clipping.
struct HardClip {
    float prev=0,y=0,z=0;
    float tick(float x,float hz,float threshold){
        float k=1-std::exp(-30000.f/hz);
        auto step=[&](float u){
            y+=k*(std::clamp(u,-threshold,1.f)-y);
            z+=k*(y-z);
            return z;
        };
        float last=z, mid=step(.5f*(x+prev));
        prev=x;
        return .25f*(last+2*mid+step(x));
    }
};

// Keep long buffers outside the resettable state. Their read heads ignore
// data predating a topology change, including after rapid preset changes.
struct History {
    float line[65536];
    Plate plate;
};
struct Slot {
    Pedal p;
    Pole bass,high,dc,tone,extra;
    Peak mid,second;
    Drive soft,soft2;
    HardClip hard;
    SmallAmp amp;
    float dispersion[2][24]={};
    Pole damping[2];
    float env=0,phase=0,drift=0;
    unsigned pos=0,valid=0;
    float envelope(float x,float hz,float attack,float release){
        float v=std::abs(x);
        env+=(v-env)*(v>env?attack:release)/hz;
        return env;
    }
    float delay(History& h,float x,float samples,float feedback){
        unsigned n=unsigned(samples);
        float copy=0;
        if(valid>n){
            unsigned i=(pos-n)&65535;
            copy=h.line[i]+(samples-n)*(h.line[(i-1)&65535]-h.line[i]);
        }
        h.line[pos]=x+feedback*copy;
        pos=(pos+1)&65535;
        if(valid<65536)++valid;
        return copy;
    }
    float process(float x,float hz,History& h){
        float a=p.a,b=p.b;
        auto ac=[&](float v){return v-dc.lp(v,23,hz);};
        switch(p.kind){
        case Pickup:
            return 1.24f*high.lp(x,1400+4900*b,hz)-.76f*a*bass.lp(x,279,hz);
        case Compressor:{
            float e=envelope(x,hz,155,2+10*b);
            float v=x*(1+1.85f*e/(e+.004f))/std::sqrt(1+7*e);
            return x+(a/.65f)*(v-x);
        }
        case Wah:{
            float e=envelope(x,hz,260,3+16*b);
            float pedal=e/(e+.095f);
            float v=mid.bp(x,hz,340+1850*pedal*pedal,.38f-.15f*pedal);
            return x+a*(.88f*v-.74f*x);
        }
        case Muff:{
            // Two successive soft clipping stages, interstage treble loss,
            // then a low/high blend with a recessed middle.
            float v=soft.tick((x-.38f*bass.lp(x,160,hz))*(2+42*a*a),hz,.08f);
            v=soft2.tick(high.lp(v,3800,hz)*(1.7f+3*a),hz,.05f);
            float bottom=tone.lp(v,460,hz),bright=v-extra.lp(v,1450,hz);
            return ac(1.42f*((1-b)*bottom+b*bright));
        }
        case Rat:{
            float v=x-.78f*bass.lp(x,710,hz);
            float z=hard.tick(high.lp(v,4300,hz)*(2+62*a*a),hz,.93f);
            return ac(tone.lp(z,570+6800*(1-b)*(1-b),hz));
        }
        case DS:{
            float z=hard.tick((x-.62f*bass.lp(x,440,hz))*(1.4f+37*a*a),hz,.79f);
            return ac(1.4f*((1-b)*tone.lp(z,520,hz)+b*(z-high.lp(z,1050,hz))));
        }
        case Heavy:{
            float z=soft.tick((x-.32f*bass.lp(x,200,hz))*(2+30*a*a),hz,.28f);
            z=hard.tick(z*3.2f,hz,.85f);
            return ac(.66f*z+b*(.48f*mid.bp(z,hz,110,.8f)+.58f*second.bp(z,hz,1050,.68f)));
        }
        case Face:{
            float v=soft.tick((x-.38f*bass.lp(x,183,hz))*(1.6f+31*a*a),hz,.36f);
            return tone.lp(ac(v),1050+4900*b,hz);
        }
        case Screamer:{
            float v=x-.86f*bass.lp(x,720,hz);
            return ac(tone.lp(.26f*x+.88f*soft.tick(v*(2+25*a*a),hz,.14f),850+4700*b,hz));
        }
        case Preamp:return ac(soft.tick(x*(1+13*a/.94f),hz,.36f*b));
        case Combo:return tone.lp(amp.tick(x*(.25f+1.5f*a),hz),1600+15000*b,hz);
        case MidEQ:return x+(2*b-1)*.95f*mid.bp(x,hz,730+2000*a,.95f);
        case Tape:return tone.lp(soft.tick((.68f+a)*x,hz,0),1900+5100*b,hz);
        case DoubleTrack:{
            phase+=(.17f+b*1.1f)/hz;drift+=(.107f+b*.23f)/hz;
            if(phase>=1)--phase;
            if(drift>=1)--drift;
            float lag=hz*(.019f+.00135f*std::sin(phase*6.283185f)+.0021f*std::sin(drift*6.283185f));
            float v=delay(h,x,lag,0);
            return (x+.78f*a*v)/(1+.53f*a);
        }
        case PlateVerb:return x+.35f*a*h.plate.tick(x,hz,.55f+.4f*b);
        case Tremolo:{
            phase+=(1.5f+7.5f*b)/hz;
            if(phase>=1)phase-=1;
            return x*(1-.5f*a*(1-std::cos(6.2831853f*phase)));
        }
        case Spring:{
            // Two unequal spring paths. Dispersive allpasses spread each
            // reflection in time, with treble loss on each round trip.
            float send=x-bass.lp(x,165,hz);
            float wet=0;
            for(unsigned j=0;j<2;j++){
                float* line=h.line+32768*j;
                unsigned n=unsigned(hz*(j ? .0437f : .0313f));
                float v=valid>=n ? line[(pos-n)&32767] : 0;
                float k=j ? .71f : .81f;
                for(float& state:dispersion[j]){
                    float y=state-k*v;
                    state=v+k*y;
                    v=y;
                }
                v=damping[j].lp(v,j ? 4150 : 5300,hz);
                line[pos]=send+(.46f+.47f*b)*v;
                wet+=v;
            }
            pos=(pos+1)&32767;
            if(valid<32768)++valid;
            return x+.41f*a*wet;
        }
        case Sparkle:{
            // Two gentle shelves ahead of compression leave the bass audible
            // without letting the lowest strings dominate the detector.
            float v=x-.89f*a*bass.lp(x,510,hz);
            v-=.84f*a*extra.lp(v,580,hz);
            // Reinforce the ringing mids with a small, bounded even harmonic
            // component. Remove the rectifier's DC before the resonator.
            float band=high.lp(v,1600,hz);
            float harmonic=std::abs(band)*std::tanh(9.f*std::abs(band));
            float acHarmonic=harmonic-dc.lp(harmonic,460,hz);
            return v+b*.88f*mid.bp(v+.55f*acHarmonic,hz,1030,.68f);
        }
        case Acoustic:{
            // Two damped resonances suggest an air cavity and a wooden top.
            float body=.30f*mid.bp(x,hz,112,.38f)+.41f*second.bp(x,hz,218,.52f);
            // Emphasize the string transient more than the sustained treble.
            float fast=envelope(x,hz,900,75);
            float slow=extra.lp(fast,6,hz);
            float attack=std::max(0.f,fast-slow)/(.008f+fast);
            float edge=x-high.lp(x,2400,hz);
            float core=x-.32f*bass.lp(x,620,hz);
            return tone.lp(core+a*body+b*(.65f+1.9f*attack)*edge,9000,hz);
        }
        case Chorus:{
            // Keep the dry pick attack immediate. A slow secondary sweep
            // varies the pitch of the delayed copy without a fixed wobble.
            phase+=(.18f+1.85f*b)/hz;
            drift+=(.09f+.22f*b)/hz;
            if(phase>=1)--phase;
            if(drift>=1)--drift;
            float lag=.014f+.00155f*std::sin(6.283185f*phase)+.00058f*std::sin(6.283185f*drift);
            float v=delay(h,high.lp(x,6000,hz),lag*hz,0);
            return (x+a*v)/(1+.34f*a);
        }
        case Echo:return x+a*.72f*delay(h,x,hz*(.055f+.5f*b),.37f);
        case Boost:return (x+(b-.5f)*(x-bass.lp(x,900,hz)))*(.5f+4*a);
        case Cabinet:{
            float v=x-bass.lp(x,65+100*a,hz);
            return extra.lp(tone.lp(v,2000+4200*b,hz),4800,hz);
        }
        default:return x;
        }
    }
    float tick(float x,float hz,const Pedal& target,History& h){
        float k=150/hz;
        p.a+=k*(target.a-p.a);p.b+=k*(target.b-p.b);
        p.level+=k*(target.level-p.level);p.on+=k*(target.on-p.on);
        float y=process(x,hz,h);
        return x+p.on*(std::clamp(y*p.level,-3.f,3.f)-x);
    }
};

struct Rack {
    Slot slots[MaxPedals];
    History history[MaxPedals];
    Patch patch;
    float blend=0;
    void load(const Patch& next){
        patch=next;
        blend=next.blend;
        for(int i=0;i<patch.count;i++){
            slots[i]=Slot{};
            slots[i].p=patch.pedals[i];
            history[i].plate.reset();
        }
    }
    float tick(float x,float hz){
        int i=0;
        auto run=[&](int path,float v){
            while(i<patch.count && patch.pedals[i].path==path){
                v=slots[i].tick(v,hz,patch.pedals[i],history[i]);
                ++i;
            }
            return v;
        };
        float input=run(0,x);
        float a=run(1,input),b=run(2,input);
        blend+=150/hz*(patch.blend-blend);
        return run(3,a+blend*(b-a));
    }
};

struct Engine {
    Rack racks[2];
    int current=0;
    float fade=1,hp=0,wet=0,master=0,level=0;
    Patch target;
    bool fresh=true;
    void begin(const Patch& next){
        target=next;
        if(fresh){
            racks[current].load(next);
            fresh=false;
        }else{
            if(racks[current].patch.sameLayout(next))racks[current].patch=next;
            else if(fade>=1){
                current^=1;
                racks[current].load(next);
                fade=0;
            }
        }
    }
    float tick(float x,float hz){
        const float k=120/hz;
        hp+=450/hz*(x-hp);
        wet+=k*(float(!target.bypass)-wet);
        master+=k*(target.master-master);
        level+=k*(target.level-level);
        float routed=racks[current].tick(x-hp,hz);
        if(fade<1){
            float prev=racks[current^1].tick(x-hp,hz);
            fade=std::min(1.f,fade+80/hz);
            routed=prev+fade*(routed-prev);
        }
        float processed=level*routed;
        return master*std::clamp(x+wet*(processed-x),-1.f,1.f);
    }
};
