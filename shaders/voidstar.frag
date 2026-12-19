#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform float uTime;
uniform float uTravel;
uniform float uBass;
uniform float uMid;
uniform float uHigh;
uniform float uBeat;
uniform float uEnergy;
uniform float uFlux;
uniform float uWidth;
uniform float uSeed;
uniform float uIntensity;
out vec4 fragColor;

// The caustics of a rotating, corrugated shell, integrated front to back.
mat2 spin(float a) { float c=cos(a),s=sin(a); return mat2(c,-s,s,c); }
float grain(vec2 p) { return fract(52.982*fract(dot(p,vec2(.06711,.005837)))); }
void main() {
    vec2 uv=(2.*FlutterFragCoord().xy-uSize)/uSize.y;
    float t=uTime*.24+6.28*uSeed;
    float bass=uIntensity*(uBass+.24*uBeat);
    uv+=vec2(.34*sin(t*.51),.13*cos(t*.81));
    uv=spin(.4*sin(t*.66)+uSeed*1.5)*uv;
    uv.y*=1.15+.22*sin(t*.61)-.1*uWidth;
    float r=length(uv);
    float lens=.34+.05*sin(t)+.04*bass;
    float impact=r-lens;
    vec2 p=uv*(1.-.46*lens*lens/(.01+r*r));
    vec3 sum=vec3(0.);
    float jitter=.5+.48*(grain(FlutterFragCoord().xy)-.5);
    float phase=.32*uTravel;
    mat2 a=spin(t*.67);
    mat2 b=spin(.47+.35*sin(t*.91)+.08*uMid);
    float density=0.;
    for (int i=0;i<34;i++) {
        float z=(float(i)+jitter-17.)*.088;
        vec3 q=vec3(p,z);
        q.xz=a*q.xz;
        q.yz=b*q.yz;
        float d=length(q);
        q*=2.6;
        q+=.4*sin(q.zxy*1.7+vec3(t,-t,phase));
        q+=.17*cos(q.yzx*3.2+vec3(phase,t,t));
        float g=dot(sin(q*2.2),cos(q.zxy*2.2));
        float v=d-.84-.15*g-.07*bass;
        float w=.0024/(.0024+v*v);
        float ripples=.5+.5*cos(79.*v+6.*g-4.*t);
        w*=.035+.17*ripples*ripples+.22*pow(.5+.5*cos(g*7.+phase),8.);
        vec3 dye=.5+.5*cos(vec3(2.1,.4,0.)+g*1.7+z*2.+t*.75+uSeed*5.);
        dye=mix(dye*dye,vec3(.85,1.,1.),.32*ripples*ripples);
        sum+=w*dye*(1.-density);
        density+=w*.32*(1.-density);
    }
    vec3 col=sum*(1.3+uIntensity*(uMid+.4*uEnergy));
    col*=smoothstep(-.05,.22,impact);
    vec3 corona=mix(vec3(.1,.38,1.),vec3(1.,.38,.12),.5+.5*sin(t+uv.x*4.));
    col+=corona*(.0015+.001*uHigh)/(.0017+abs(impact))*(1.+uFlux*uIntensity);
    col+=vec3(.08,.13,.32)*exp(-9.*abs(impact));
    col+=max(0.,jitter-.73)*1.7;
    col=1.-exp(-col*(.55+.75*uIntensity));
    fragColor=vec4(pow(max(col,vec3(0.)),vec3(.83)),1.);
}
