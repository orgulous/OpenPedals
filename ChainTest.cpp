#include "Effects/Chain.hpp"
#include <cassert>
#include <cstdio>
#include <memory>
#include <thread>
#include <vector>

static void snapshots(){
    PatchBus bus;
    std::thread writer([&]{
        for(int i=1;i<=20000;i++){
            Patch p; p.blend=float(i);
            for(auto& pedal:p.pedals)pedal.a=p.blend;
            bus.publish(p);
        }
    });
    float last=0;
    while(last<20000){
        const Patch& p=bus.read();
        assert(p.blend>=last);
        for(auto& pedal:p.pedals)assert(pedal.a==p.blend);
        last=p.blend;
    }
    writer.join();
}
static void routing(float hz){
    auto rack=std::make_unique<Rack>();
    Patch p;p.count=4;
    // Linear gain blocks verify the common input, parallel sum and output.
    for(int i=0;i<4;i++)p.pedals[i]={Boost,i,.125f,.5f,1,1};
    p.pedals[0].level=.5f;p.pedals[1].level=.2f;
    p.pedals[2].level=.8f;p.pedals[3].level=1.5f;
    for(float blend:{0.f,.25f,1.f}){
        p.blend=blend;rack->load(p);
        float expected=.1f*.5f*(.2f+.6f*blend)*1.5f;
        assert(std::abs(rack->tick(.1f,hz)-expected)<1e-6f);
    }
    p.count=1;
    for(int kind=Pickup;kind<=Acoustic;kind++){
        p.pedals[0]={kind,0,.7f,.55f,1,1};
        rack->load(p);
        unsigned seed=13;double energy=0;
        for(int i=0;i<hz*.65f;i++){
            seed=seed*1664525u+1013904223u;
            float x=(float(seed)/2147483648.f-1)*.12f;
            float y=rack->tick(x,hz);
            assert(std::isfinite(y));
            energy+=(y-x)*(y-x);
        }
        assert(energy>.0001);
        rack->patch.pedals[0].on=0;
        for(int i=0;i<hz*.2f;i++)rack->tick(0,hz);
        assert(std::abs(rack->tick(.1f,hz)-.1f)<1e-5f);
        rack->load(p);
        for(int i=0;i<hz*.62f;i++)assert(rack->tick(0,hz)==0);
    }
    p.count=2;
    p.pedals[0]={Muff,0,.8f,.48f,.74f,1};
    p.pedals[1]={Rat,0,.25f,.52f,.86f,1};
    auto reverse=std::make_unique<Rack>();
    rack->load(p);
    std::swap(p.pedals[0],p.pedals[1]);reverse->load(p);
    double difference=0;
    for(int i=0;i<12000;i++){
        float x=i%97==0 ? .15f : 0;
        float delta=rack->tick(x,hz)-reverse->tick(x,hz);
        difference+=delta*delta;
    }
    assert(difference>1);
    auto engine=std::make_unique<Engine>();
    p.level=.28f;p.master=.12f;
    for(int block=0;block<1000;block++){
        if(block%7==0)p.pedals[0].kind=1+block%Acoustic;
        if(block>500)p.bypass=true;
        engine->begin(p);
        for(int i=0;i<64;i++){
            float y=engine->tick(.12f,hz);
            assert(std::isfinite(y) && std::abs(y)<.121f);
            if(block>950)assert(std::abs(y-.0144f)<1e-5f);
        }
    }
    printf("%.0f Hz: routing, all 20 effects, bypass, edits and order OK\n",hz);
}
int main(){
    snapshots();
    for(float hz:{44100.f,48000.f,96000.f})routing(hz);
}
