#pragma once
#include "Drive.hpp"

// Small combo voicing for a real speaker. Low-end shelf before breakup,
// envelope-dependent gain sag, then an AC-coupled output.
struct SmallAmp {
    Drive tube;
    float bottom=0, sag=0, dc=0;
    float tick(float x,float hz){
        bottom+=(1-std::exp(-1382.f/hz))*(x-bottom);
        float level=std::abs(x);
        sag+=(level-sag)*(level>sag ? 75.f : 8.f)/hz;
        float y=tube.tick((x-.48f*bottom)*2.35f/(1+.85f*sag),hz,.23f);
        dc+=185.f/hz*(y-dc);
        return .92f*(y-dc);
    }
};
