#ifdef __cplusplus
extern "C" {
#endif
int twinStart(int channel, int bufferFrames);
void twinStop(void);
typedef struct { int kind,path; float a,b,level,on; } TwinPedal;
void twinSet(float level,float master,int bypass,float blend,const TwinPedal *pedals,int count);
float twinPeak(int output);
int twinRate(void);
int twinFrames(void);
int twinFault(void);
#ifdef __cplusplus
}
#endif
