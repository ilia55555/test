// Droplet erosion over the raw height field; writes heights (float32) and masks (nx, nz, forest, flow as bytes).
// gcc -O3 -march=native erode.c -lm -o erode && ./erode <dir>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <string.h>
#define N 2048
#define CELL 20.f
static float h[N*N], w[N*N], flow[N*N], h0[N*N]; static unsigned char m[N*N*4];
static unsigned s = 7; static float rnd() { s = s*1664525u + 1013904223u; return (s >> 8) / 16777216.f; }
static float ss(float a, float b, float x) { x = (x-a)/(b-a); x = x<0?0:x>1?1:x; return x*x*(3-2*x); }
static void grad(float x, float z, float *H, float *gx, float *gz) {
  int i = x, j = z; float u = x-i, v = z-j; float *p = h + j*N + i, a=p[0], b=p[1], c=p[N], d=p[N+1];
  *gx = (b-a)*(1-v) + (d-c)*v; *gz = (c-a)*(1-u) + (d-b)*u; *H = a*(1-u)*(1-v)+b*u*(1-v)+c*(1-u)*v+d*u*v; }
static void add(float x, float z, float q) { int i=x, j=z; float u=x-i, v=z-j; float *p=h+j*N+i; p[0]+=q*(1-u)*(1-v); p[1]+=q*u*(1-v); p[N]+=q*(1-u)*v; p[N+1]+=q*u*v; }
static void rd(const char *d, const char *n, float *b) { char p[512]; sprintf(p,"%s/%s",d,n); FILE *f=fopen(p,"rb"); if(!f||fread(b,4,N*N,f)!=N*N) exit(1); fclose(f); }
int main(int c, char **v) {
  rd(v[1],"h.f32",h); rd(v[1],"w.f32",w); memcpy(h0,h,sizeof h);
  for (int k=0;k<N*N;k++) h[k]/=CELL;
  for (int n=0;n<3600000;n++) {
    float x=3+rnd()*(N-8), z=3+rnd()*(N-8), dx=0,dz=0,sp=1,wa=1,sed=0,H,gx,gz; grad(x,z,&H,&gx,&gz); if (H<.4f) continue;
    for (int t=0;t<70;t++) {
      grad(x,z,&H,&gx,&gz); dx=dx*.08f-gx*.92f; dz=dz*.08f-gz*.92f; float l=sqrtf(dx*dx+dz*dz); if (l<1e-6f) break; dx/=l; dz/=l;
      float ox=x,oz=z,H2,a,b; x+=dx; z+=dz; if (x<3||z<3||x>N-5||z>N-5) break; grad(x,z,&H2,&a,&b); float dh=H2-H;
      flow[(int)oz*N+(int)ox]+=wa; float cap=fmaxf(-dh,.004f)*sp*wa*5.f;
      if (H2<0) { break; }
      if (sed>cap||dh>0) { float q=dh>0?fminf(dh,sed):(sed-cap)*.25f; sed-=q; add(ox,oz,q); }
      else { float q=fminf((cap-sed)*.22f,-dh)*.8f; sed+=q; int i=ox,j=oz; for(int jj=-1;jj<=2;jj++)for(int ii=-1;ii<=2;ii++){ float r=hypotf(i+ii-ox,j+jj-oz),k=fmaxf(0,1.9f-r)/7.6f; h[(j+jj)*N+i+ii]-=q*k; } }
      sp=sqrtf(fmaxf(0,sp*sp-dh*2.f)); if (sp>4) sp=4; wa*=.985f; } }
  for (int j=0;j<N;j++) for (int i=0;i<N;i++) { int k=j*N+i; h[k]*=CELL; if (h0[k]<2) h[k]=h0[k]; else if (h[k]<1) h[k]=1;
    float r=hypotf(i-N/2,j-N/2)*CELL, e=ss(16500,20000,r); h[k]=h[k]*(1-e)-90*e; h[k]=roundf(h[k]*16)/16; } // the map ends in open sea
  memcpy(h0,h,sizeof h); // soften single-cell speckle
  for (int j=1;j<N-1;j++) for (int i=1;i<N-1;i++) { int k=j*N+i; if (h0[k]>2) h[k]=roundf((h0[k]*.5f+(h0[k-1]+h0[k+1]+h0[k-N]+h0[k+N])*.125f)*16)/16; }
  float mx=0;
  for (int j=0;j<N;j++) for (int i=0;i<N;i++) { int k=j*N+i, i0=i?i-1:0,i1=i<N-1?i+1:i,j0=j?j-1:0,j1=j<N-1?j+1:j;
    float gx=(h[j*N+i1]-h[j*N+i0])/(2*CELL), gz=(h[j1*N+i]-h[j0*N+i])/(2*CELL), l=1/sqrtf(1+gx*gx+gz*gz), H=h[k]; if(H>mx)mx=H;
    m[k*4]=(-gx*l*.5f+.5f)*255; m[k*4+1]=(-gz*l*.5f+.5f)*255;
    float f=ss(-.12,.16,w[k])*ss(10,32,H)*(1-ss(560,820,H))*ss(.68,.82,l); m[k*4+2]=f*255; m[k*4+3]=1+254*fminf(1,log2f(1+flow[k]*.25f)/7); }
  char p[512]; FILE *f; sprintf(p,"%s/h2.f32",v[1]); f=fopen(p,"wb"); fwrite(h,4,N*N,f); fclose(f); sprintf(p,"%s/m.rgba",v[1]); f=fopen(p,"wb"); fwrite(m,1,N*N*4,f); fclose(f); printf("top %.0f m\n",mx); }
