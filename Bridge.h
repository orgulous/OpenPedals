#ifdef __cplusplus
extern "C" {
#endif
int openPedalsStart(int channel, int bufferFrames);
void openPedalsStop(void);
typedef struct { int kind,path; float a,b,level,on; } OpenPedalsPedal;
void openPedalsSet(float level,float master,int bypass,float blend,const OpenPedalsPedal *pedals,int count);
float openPedalsPeak(int output);
int openPedalsRate(void);
int openPedalsFrames(void);
int openPedalsFault(void);
#ifdef __cplusplus
}
#endif
