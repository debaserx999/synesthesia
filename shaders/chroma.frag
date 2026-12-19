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

// Carry two spatial tangents along with the paint. They pick out highlights
// on the ridges and filter the finest dye bands when they fold together.
mat2 spin(float a) {
    float c = cos(a), s = sin(a);
    return mat2(c,s,-s,c);
}

void whirl(inout vec2 p, inout mat2 j, vec2 centre, float size, float twist) {
    vec2 v = p - centre;
    float r = dot(v,v)*size;
    float a = twist / (1.0 + r);
    mat2 m = spin(a);
    vec2 grad = (-2.0*size*a/(1.0+r))*v;
    vec2 normal = vec2(-v.y,v.x);
    j = m * mat2(j[0]+normal*dot(grad,j[0]), j[1]+normal*dot(grad,j[1]));
    p = centre + m*v;
}

vec3 pigment(float h) {
    float offset = 6.283185*h;
    offset -= 0.48*cos(offset - 0.83);
    vec3 wave = 0.5 + 0.5*cos(offset + vec3(0.0, 2.54, 4.41));
    return wave*wave*vec3(1.12,0.84,1.31);
}

void main() {
    vec2 st = (FlutterFragCoord().xy - 0.5*uSize)/uSize.y;
    float seed = 6.283185*uSeed;
    float t = 0.166*uTravel + 0.045*uTime;
    float beat = 0.55*uBeat + 0.45*uBass;
    mat2 j = spin(t*0.17 + seed) * (1.04 - 0.035*beat);
    vec2 p = j*st;
    vec2 wobble = 7.1*p.yx + vec2(1.2*t,seed - t);
    p += 0.042*sin(wobble);
    vec2 stretch = 0.2982*cos(wobble);
    j = mat2(j[0] + stretch*j[0].yx, j[1] + stretch*j[1].yx);
    vec2 flow = vec2(cos(t*0.71 + seed), sin(t*0.51 - seed));
    vec2 drift = vec2(sin(t*0.92 + 3.2), cos(t*0.62 + seed));
    whirl(p,j, flow*0.30, 26.0, 4.7 + 1.2*sin(0.63*t) + 0.28*uBass);
    whirl(p,j, drift*0.46, 35.0, -4.4 + 1.3*cos(0.86*t) - 0.28*uMid);
    whirl(p,j, -flow.yx*0.48, 47.0, 3.4 + 1.1*flow.y + 0.32*uWidth);

    // Successive rotated shears stretch large pools into fine marbling.
    mat2 roll = mat2(0.80,0.60,-0.60,0.80);
    float freq = 5.2;
    float amount = 1.00 + 0.12*uEnergy;
    vec2 ph = vec2(t*0.86 + seed, -0.73*t);
    for (int i=0; i<7; ++i) {
        p = roll*p;
        j = roll*j;
        vec2 a = freq*p.yx + ph;
        // Damp octave-scale ripples as soon as a fold becomes subpixel.
        float rate = freq / uSize.y;
        float filterWidth = rate*rate*(dot(j[0],j[0])+dot(j[1],j[1]));
        float strength = amount / (1.0 + 0.29*filterWidth);
        vec2 g = strength*cos(a);
        j = mat2(j[0] + g*j[0].yx, j[1] + g*j[1].yx);
        p += (strength/freq)*sin(a);
        freq *= 1.93;
        amount *= 0.82;
        ph = ph.yx*vec2(-1.03,1.07) + vec2(3.72,1.61);
    }

    vec2 undulation = 3.2*p + vec2(t*0.77,-t*0.51);
    vec2 ridge = vec2(4.3,1.9) + 3.2*cos(undulation);
    float ink = dot(vec2(4.3,1.9),p) + dot(sin(undulation),vec2(1.0));
    vec2 slope = vec2(dot(ridge,j[0]),dot(ridge,j[1]));
    float area = dot(slope,slope)/(uSize.y*uSize.y);
    float pool = 0.5 + 0.5*cos(ink + 1.3*sin(4.4*p.y - t));
    float vein = ink*5.2 + 1.23*sin(ink*2.3 + seed) - t*0.84;
    float band = 0.5 + 0.5*cos(vein);
    float line = 0.5 + 0.5*cos(4.6*vein + 1.7*sin(vein*1.5));
    float fine = exp2(-720.0*area);
    float trace = fine*pow(line, 5.0);
    float thick = exp2(-52.0*area);
    float seam = thick*pow(band, 6.0);

    float hue = 0.147*ink + 0.49*p.y + 0.12*t + seed + 0.075*uEnergy;
    vec3 base = pigment(hue);
    vec3 pearl = pigment(hue + 0.23 + 0.08*sin(vein)*thick);
    vec3 paint = mix(base, pearl, 0.81*seam + 0.18*trace);
    vec2 gradient = 0.127*slope*inversesqrt(1.0 + 0.0014*dot(slope,slope));
    vec3 n = normalize(vec3(gradient * (sin(ink) + 0.52*sin(vein)*thick), 1.0));
    vec3 light = normalize(vec3(-0.56, -0.67, 0.81));
    float shine = pow(max(dot(n,light),0.0), 16.0);
    float fresnel = pow(max(0.0,1.0-n.z), 3.0);
    vec3 pearlLight = mix(vec3(1.0), pearl, 0.50);
    float opacity = 0.032 + 1.06*pool*pool + 0.41*seam + 0.16*trace;
    vec3 c = paint*opacity*(1.48 + 0.68*uEnergy);
    c += pearlLight * (0.88*shine + 0.37*fresnel + 0.79*trace*seam)
                    * (0.68 + 0.84*uHigh + 0.60*uFlux);
    c *= uIntensity*(1.16 + 0.32*beat)*exp2(-0.85*dot(st,st));
    fragColor = vec4(1.0 - exp2(-1.82*c), 1.0);
}
