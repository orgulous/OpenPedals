#pragma once
#include <cmath>

// Mono plate approximation. Two allpasses diffuse the arrival before
// four damped delay lines exchange energy through a Householder matrix.
struct Plate {
    float lines[4][8192]={}, diffusion[2][1024]={}, damp[4]={};
    unsigned pos=0,valid=0;
    void reset(){
        pos=valid=0;
        for(float& d:damp)d=0;
    }
    float tick(float x,float hz,float feedback=.79f){
        for(int i=0;i<2;i++){
            unsigned delay=unsigned(hz*(i ? .00473f : .00837f));
            float delayed=valid<delay ? 0.f : diffusion[i][(pos-delay)&1023];
            float y=delayed-.65f*x;
            diffusion[i][pos&1023]=x+.65f*y;
            x=y;
        }
        constexpr float seconds[]={.0297f,.0371f,.0411f,.0533f};
        float sum=0;
        float a=1-std::exp(-28800.f/hz);
        for(int i=0;i<4;i++){
            unsigned delay=unsigned(hz*seconds[i]);
            damp[i]+=a*((valid<delay ? 0.f : lines[i][(pos-delay)&8191])-damp[i]);
            sum+=damp[i];
        }
        for(int i=0;i<4;i++)
            lines[i][pos&8191]=.38f*x+feedback*(damp[i]-.5f*sum);
        ++pos;
        if(valid<8192)++valid;
        return damp[0]-damp[1]+damp[2]-damp[3];
    }
};

