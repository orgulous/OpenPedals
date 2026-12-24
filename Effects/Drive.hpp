#pragma once
#include <cmath>

// Evaluate clipping at 2x with linear interpolation. Two low-pass stages
// and a three-tap averaging filter precede decimation.
struct Drive {
    float previous=0, first=0, second=0;
    float tick(float x,float hz,float bias) {
        float a=1-std::exp(-31416.f/hz);
        auto stage=[&](float u){
            float z=std::tanh(u*(u<0 ? 1-bias : 1.f));
            first+=a*(z-first);
            second+=a*(first-second);
            return second;
        };
        float last=second;
        float middle=stage(.5f*(previous+x));
        previous=x;
        return .25f*(last+2*middle+stage(x));
    }
};
