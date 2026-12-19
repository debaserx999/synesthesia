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

// Project a curved sheet of parallel fibres. The inverse projection gives
// the thread index analytically, so the cost doesn't grow with the count.
vec3 sheet(vec2 p, mat2 jac, float k, float t, float phase, float heat) {
    float x = p.x;
    float turn = 3.5*x - 0.58*t + 0.32*phase + 1.38*k;
    float sweep = sin(2.7*x + 0.48*t + phase*0.43 - k);
    float cant = sin(turn + 0.76*sweep);
    float bend = sin(5.6*x - t + 0.4*k + phase);
    float axis = (0.092 + 0.04*uBass)*sweep + 0.057*bend +
                 0.064*sin(3.8*x + k*2.1 + 0.34*t) + 0.024*k;
    float fan = 0.5 + 0.5*cos(2.86*x + 0.67*t + 0.55*phase + 0.9*k);
    float spread = 0.098 + (0.245 + 0.071*uWidth + 0.022*uMid)*fan;
    float radius = spread * sqrt(0.0025 + cant*cant);
    float y = p.y - axis;
    float edge = abs(y) - radius;
    float d = clamp(y/radius, -1.0, 1.0);
    float z = sqrt(max(0.0, 1.0-d*d));
    // Estimate the projected pixel footprint without screen derivatives.
    float slope = 2.7*cos(2.7*x + 0.48*t + phase*0.43 - k);
    float arc = spread * cant * cos(turn + 0.76*sweep) * (3.5 + 0.76*slope)
                / sqrt(0.0025 + cant*cant) - abs(cant)*0.4*sin(2.86*x + 0.67*t + 0.55*phase + 0.9*k);
    float incline = (0.092 + 0.04*uBass)*slope + 0.3192*cos(5.6*x - t + 0.4*k + phase)
                  + 0.2432*cos(3.8*x + k*2.1 + 0.34*t) + d*arc;
    float pixel = max(0.64, length(jac[1] - incline*jac[0]))/uSize.y;
    float proj = 0.72*d + 0.28*asin(d)*0.63662;
    float n = 31.0 - k*3.5;
    float id = n*(proj + 0.076*sin(2.7*proj + turn) +
                        0.015*sin(7.0*proj - bend + k + 0.59*t));
    float spacing = radius/(n*(0.72 + 0.18/max(z, 0.035) +
                    0.205*cos(2.7*proj + turn) + 0.105*cos(7.0*proj - bend + k + 0.59*t)));
    float coverage = min(1.0, 1.14*pixel/spacing);
    float dist = abs(fract(id + 0.5)-0.5);
    float strand = exp2(-2.2*dist*dist/(0.001 + coverage*coverage*0.47));
    strand = mix(strand, 0.6, smoothstep(0.43, 0.93, coverage));
    float g = cos(0.77*id + 3.6*k + bend);
    float glint = sin(9.0*x + 1.19*id - 2.8*uTravel + phase + k);
    float sparks = pow(max(0.0, glint), 38.0) * pow(max(0.0, g), 8.0);
    float detail = 1.0 - smoothstep(0.70,1.0,coverage);
    float core = strand * (0.43 + detail*(0.24*g + 0.14*glint +
                           sparks*(0.6 + 3.2*uHigh + 2.6*uFlux)));
    float density = (0.086 + core) * (1.0-smoothstep(-pixel, pixel, edge));
    float e = abs(edge);
    float silk = 0.33*exp2(-e*69.0) + 0.48*exp2(-e*275.0) +
                 1.95*exp2(-e/(0.70*pixel));
    float focus = 0.062/(0.022 + radius);
    float glare = 0.075*exp2(-e*18.0) + 0.24*focus*exp2(-abs(y)*33.0);
    float tint = 0.5 + 0.5*sin(5.3*x + 2.1*proj + t - k*1.9 + phase);
    vec3 blue = mix(vec3(0.55,0.10,1.0), vec3(0.071,0.38,1.0), tint);
    vec3 fire = mix(vec3(0.38,0.022,0.95), vec3(1.0,0.018,0.175), tint);
    fire = mix(fire, vec3(1.0,0.28,0.012), smoothstep(0.69,1.0,tint));
    float localHeat = smoothstep(0.20,0.80,heat + 0.31*sin(3.1*x - 0.7*t + 2.6*k + proj));
    vec3 hue = mix(blue, fire, localHeat);
    vec3 sheen = mix(hue, mix(vec3(0.45,0.8,1.0), vec3(1.0,0.39,0.042), localHeat), 0.48);
    float pulse = 0.5 + 0.5*sin(6.4*x + 2.5*proj - 1.7*uTravel + phase - 2.8*k);
    float light = (0.30 + 1.04*pulse*pulse + 0.64*focus)*(1.0 - 0.21*k);
    float flare = pow(pulse, 28.0)*exp2(-e*145.0)*(0.73 + 2.8*uHigh + 2.2*uFlux);
    return light*(hue*(density + glare) + sheen*(silk*(0.15 + 0.81*pulse*pulse) +
                  0.66*focus*density + flare));
}

void main() {
    vec2 p = (FlutterFragCoord().xy - 0.5*uSize)/uSize.y;
    float t = 0.35*uTravel + 0.071*uTime;
    float phase = 6.283185*uSeed;
    float heat = smoothstep(0.29, 0.86, 0.72*uEnergy + 0.31*uBass + 0.14*uBeat);
    vec2 pivot = vec2(0.35*sin(0.51*t + phase - 1.2), 0.072*cos(0.91*t + phase));
    vec2 q = p - pivot;
    float torque = 1.7 + 0.77*sin(0.8*t + phase) + 0.27*uBass + 0.105*uBeat;
    float angle = torque * exp2(-dot(q,q)*6.2) + 0.20*sin(0.62*t + phase);
    vec2 r = vec2(cos(angle),sin(angle));
    vec2 spun = mat2(r.x,r.y,-r.y,r.x)*q;
    vec2 uv = pivot + spun;
    vec2 da = -8.595*torque*exp2(-dot(q,q)*6.2)*q;
    vec2 dx = vec2(r.x,-r.y) - spun.y*da;
    vec2 dy = r.yx + spun.x*da + 0.163*cos(3.13*uv.x + 0.7*t + phase)*dx;
    mat2 jac = mat2(dx,dy);
    uv.y += 0.052*sin(3.13*uv.x + 0.7*t + phase);
    vec3 c = sheet(uv, jac, 0.0, t, phase, heat);
    c += sheet(uv, jac, 1.0, t, phase, heat);
    c += sheet(uv, jac, 2.0, t, phase, heat);
    c += sheet(uv, jac, 3.0, t, phase, heat);
    float gain = (1.65 + 0.52*uEnergy + 0.45*uBeat)*uIntensity;
    c *= gain*exp2(-0.67*dot(p,p));
    fragColor = vec4(1.0-exp2(-c), 1.0);
}
