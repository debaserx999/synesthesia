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

// Polar log space, nested mirrored wedges, torn dichroic foil.
mat2 spin(float a) { float c=cos(a),s=sin(a); return mat2(c,-s,s,c); }
void main() {
    vec2 uv=(2.*FlutterFragCoord().xy-uSize)/uSize.y;
    float t=.33*uTime+uSeed*6.28;
    float hit=uBeat*uIntensity;
    float travel=.27*uTravel;
    float radius=max(.0001,length(uv));
    float z=log(radius)-travel-.055*hit;
    float sector=3.14159265/(3.+floor(5.*uSeed));
    float angle=atan(uv.y,uv.x)+.37*sin(t*.7)+.14*sin(2.*z+t)+.05*uWidth;
    angle=abs(mod(angle+sector,2.*sector)-sector);
    vec3 light=vec3(.006,.002,.018);
    for(int i=0;i<4;i++) {
        float l=float(i);
        float h=fract(z*.53+.25*l);
        float fade=smoothstep(.1,.48,h)*(1.-smoothstep(.52,.88,h));
        fade*=fade;
        vec2 p=exp((h-.5)*1.95)*vec2(cos(angle),sin(angle));
        p.x-=1.+.085*uBass*uIntensity;
        p.y-=.15+.065*sin(t+l);
        float twist=t*.32+l*1.9+.17*uMid;
        float edge=1.;
        float tint=0.;
        for(int j=0;j<4;j++) {
            p=spin(twist+float(j)*.81)*abs(p);
            p=p*1.32-vec2(.34,.24+.04*sin(t));
            float facet=abs(p.x-.32*p.y);
            edge=min(edge,facet);
            tint+=.38*sin(5.*p.x+2.*p.y);
        }
        float lum=.005/(.008+edge);
        float cut=smoothstep(-.01,.01,p.y+.31*p.x);
        float ir=.5+.5*cos(13.*p.y+tint*3.+t);
        float spark=pow(ir,12.)*(.15+uHigh+.55*uFlux);
        vec3 pigment=.5+.5*cos(vec3(.2,2.3,4.)+l*.46+tint*1.1+t*.72+7.*edge);
        pigment=pow(pigment,vec3(2.7));
        light+=fade*(pigment*(lum*(1.+hit)+cut*(.12+.45*ir+spark))+
                     vec3(.67,.92,1.)*lum*lum*(.4+spark));
    }
    light*=smoothstep(.07,.35,radius)*(1.-.48*smoothstep(.85,2.,radius));
    fragColor=vec4(1.-exp(-light*(1.+uIntensity*(.85+uEnergy))),1.);
}
