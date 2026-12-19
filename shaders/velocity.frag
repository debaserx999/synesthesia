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

const float tau = 6.28318530718;
const vec3 ice = vec3(0.035, 0.84, 1.38);
const vec3 rose = vec3(1.35, 0.018, 0.42);
const vec3 uvLight = vec3(0.32, 0.045, 1.12);

float hash(float n) {
    vec3 p = fract(vec3(n) * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

vec2 track(float z) {
    return vec2(2.22, 1.38) * sin(z * vec2(0.195, 0.241) + uSeed * vec2(5.0, 9.0))
         + vec2(1.51, 1.28) * sin(z * vec2(0.102, 0.133) + vec2(0.71, 3.3));
}

float twist(float z) {
    return 0.52 * sin(z * 0.21 + uSeed * tau) + z * 0.066 + 0.085 * uTime;
}

// The radial lobes bend the light rails around the racing line.
float radius(float a, float z) {
    return 2.22 + (0.29 + 0.19 * uMid) * cos(3.0 * a + sin(0.31 * z))
         + 0.16 * sin(5.0 * a - z * 0.23) + 0.1 * sin(z * 0.83) - 0.17 * uBass;
}

float beam(float d, float w) {
    float x = d / w;
    return 1.0 / (1.0 + x * x);
}

vec3 rail(float a, float z, float depth, float edge) {
    float s = a * (12.0 / tau) + 0.18 * sin(z * 0.65 + 2.0 * a);
    float id = mod(floor(s), 12.0);
    float r = hash(id + 4.3 + floor(uSeed * 51.0));
    float x = fract(s) - 0.5;
    float px = 0.001 + depth * 1.8 / uSize.y;
    float spectral = 0.5 + 0.5 * sin(2.0 * a + sin(z * 0.39) + uSeed * tau);
    vec3 dye = mix(ice, rose, smoothstep(0.23, 0.77, spectral));
    vec3 neon = mix(uvLight, dye, 0.3 + 0.7 * r);
    float y = z * (0.38 + 0.2 * r) + id * 3.71;
    float shutter = smoothstep(0.09, 0.23, abs(fract(y) - 0.5));
    float pulse = pow(0.5 + 0.5 * cos(y * 1.7 - uTime * 3.0), 4.0);
    float w = 0.008 + 0.022 * r * r + 0.012 * uBeat;
    float k = x + (r - 0.5) * 0.46;
    float line = beam(k, w + px) * w / (w + px);
    float spill = beam(k, 0.125 + 0.07 * uBass);
    float thread = beam(abs(k) - 0.1 - 0.08 * r, 0.004 + px) * 0.006 / (0.006 + px);
    float hot = (0.15 + 1.85 * r * r) * (0.3 + shutter + pulse) * (0.66 + 0.52 * uEnergy);
    vec3 c = 0.016 * uvLight + 0.026 * neon;
    c += (neon + 0.34 * dye) * (0.24 * spill + 0.034 * beam(k, 0.39)) * (hot + 0.4);
    c += (dye + vec3(0.43)) * line * hot * 2.9;
    c += (neon + 0.22) * thread * (0.11 + 1.1 * shutter * r + uHigh);
    // Narrow transverse glints over darker recessed flutes.
    float ribs = beam(fract(y * 2.0) - 0.5, 0.012 + px);
    c += (neon + 0.08) * ribs * (0.12 + 0.8 * pulse) * spill;
    c *= 0.24 + 0.76 * smoothstep(0.01, 0.19, 0.5 - abs(x));
    return c * (1.0 + edge * 0.48);
}

void main() {
    vec2 uv = (2.0 * FlutterFragCoord().xy - uSize) / uSize.y;
    float z0 = 4.3 * uTravel + uSeed * 71.0;
    float bank = 0.4 * sin(0.13 * z0) + 0.23 * sin(0.27 * z0 + uSeed * tau);
    vec2 ray = mat2(cos(bank), sin(bank), -sin(bank), cos(bank)) * uv;
    ray *= 0.79 + 0.09 * uBass + 0.042 * uBeat + 0.055 * uWidth;
    vec2 eye = track(z0);
    vec2 forward = (track(z0 + 5.5) - eye) / 5.5;
    ray += forward;

    float t = 0.16;
    float a = 0.0;
    float gap = 0.0;
    float haze = 0.0;
    float stepScale = 0.82 / (length(ray) + 0.84);
    for (int i = 0; i < 30; i++) {
        float z = z0 + t;
        vec2 p = eye + ray * t - track(z);
        a = atan(p.y, p.x) + twist(z);
        gap = radius(a, z) - length(p);
        if (gap < 0.0035 || t > 28.0) break;
        float dt = min(1.5, gap * stepScale);
        haze += dt / (0.19 + 3.3 * gap * gap);
        t += dt;
    }
    float fog = 1.0 - exp(-0.009 * t * t);
    vec3 c = rail(a, z0 + t, t, min(1.0, haze * 0.24)) * (1.0 - fog);
    vec2 vp = (track(z0 + 10.0) - eye) * 0.1 - ray;
    float solar = dot(vp, vp);
    c += vec3(0.23, 0.04, 0.57) * (0.014 * haze + 0.32 * fog);
    c += mix(rose, ice, 0.48 + 0.42 * sin(0.155 * z0)) * (0.015 + 0.31 * fog);
    c += (vec3(0.38, 0.48, 1.0) + 0.46 * uBeat) * (0.047 + 0.035 * uBass) / (solar + 0.023);

    // Fixed cross-sections in world space keep the shards anchored as we pass.
    float plane = floor(z0 / 1.12);
    for (int i = 1; i <= 16; i++) {
        float id = plane + float(i);
        float z = id * 1.12;
        float d = z - z0;
        if (d > t + 0.45) break;
        vec2 p = eye + ray * d - track(z);
        float l = length(p);
        float angle = atan(p.y, p.x) + twist(z);
        float sector = angle * (17.0 / tau) + 13.0 * hash(id);
        float n = id * 17.0 + mod(floor(sector), 17.0);
        float r = hash(n);
        float j = hash(n + 0.73);
        float h = 0.074 + 0.51 * r * r;
        vec2 q = vec2(fract(sector) - 0.5, l - 0.82 - 1.28 * j);
        q.x += (j - 0.5) * q.y * 0.56;
        q.x /= 0.014 + 0.12 * j * j;
        q.y /= h;
        float sd = abs(q.x) + abs(q.y);
        float fade = smoothstep(0.25, 1.52, d) * exp(-0.19 * d) * smoothstep(0.0, 0.6, t - d);
        fade *= 1.0 - smoothstep(15.0, 17.9, d);
        float aa = 0.055 + 0.034 * d;
        float face = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, sd);
        vec3 glint = mix(ice, rose, smoothstep(0.26, 0.75, r));
        float facets = 0.07 + 0.54 * step(0.0, q.x) + 0.36 * step(0.0, q.y);
        c += fade * (glint + 0.25) * (0.38 + 1.4 * uHigh + 1.6 * uFlux)
             * (face * facets + 0.8 * beam(sd - 1.0, aa) + 0.19 * beam(sd, 1.46));
    }
    c *= (0.88 + 0.2 * uEnergy) * uIntensity / (1.0 + 0.18 * dot(uv, uv));
    c = 1.0 - exp(-max(c, vec3(0.0)));
    fragColor = vec4(pow(c, vec3(0.9)), 1.0);
}
