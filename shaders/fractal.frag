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

const float pi = 3.14159265359;

mat2 turn(float a) {
    return mat2(cos(a), sin(a), -sin(a), cos(a));
}

vec3 spectrum(float v) {
    vec3 c = 0.51 + 0.49 * cos(2.0 * pi * (v + vec3(0.0, 0.32, 0.58)));
    return c * c + 0.014;
}

// Each level folds a new generation of slanted, beveled crystal faces.
// The orbit minima also locate the emissive seams, independent of step size.
vec4 field(vec3 p, mat2 hinge, mat2 tilt, float wedge) {
    float z = p.z;
    float a = atan(p.y, p.x) + 0.17 * z + 0.16 * sin(z * 1.6 + uTime * 0.21);
    a = abs(mod(a + wedge, 2.0 * wedge) - wedge);
    p.xy = length(p.xy) * vec2(cos(a), sin(a));
    // Keep a clear central bore even on bass peaks.
    p.x -= 1.47 - 0.115 * uBass + 0.23 * cos(1.8 * z + 0.21 * uTravel);
    p.z = abs(mod(p.z + 1.28, 2.56) - 1.28) - 0.64;
    p.xz = tilt * p.xz;
    float scale = 1.0;
    float dist = 5.0;
    float seam = 5.0;
    float material = 0.0;
    float cavity = 1.0;
    for (int j = 0; j < 4; j++) {
        p = abs(p);
        if (p.y > p.x) p.xy = p.yx;
        if (p.z > p.x) p.xz = p.zx;
        if (p.z > p.y) p.yz = p.zy;
        vec3 q = p - vec3(0.87, 0.265, 0.192);
        float d = max(max(q.x, q.y), max(q.z, (q.x + q.y + q.z + 0.13) * 0.57735));
        d = max(d, (q.y + q.z + 0.059) * 0.7071);
        if (d * scale < dist) {
            dist = d * scale;
            material = float(j) + 0.58 * p.x;
        }
        seam = min(seam, (length(vec2(q.y + 0.04, q.z + 0.018)) + max(q.x + 0.145, 0.0)) * scale);
        cavity = min(cavity, length(p.yz));
        p -= vec3(0.39, 0.32, 0.141);
        p.xy = hinge * p.xy;
        p.zx = tilt * p.zx;
        p *= 2.16;
        scale *= 0.462963;
    }
    return vec4(dist, seam, material, cavity);
}

void main() {
    vec2 uv = (2.0 * FlutterFragCoord().xy - uSize) / uSize.y;
    float phase = 0.38 * uTime + 2.0 * pi * uSeed;
    mat2 hinge = turn(0.62 + 0.46 * sin(phase) + 0.22 * uMid);
    mat2 tilt = turn(0.36 + 0.3 * cos(phase * 0.73) + 0.1 * uBass);
    float wedge = pi / (5.0 + floor(uSeed * 3.0));
    vec3 ro = vec3(0.0, 0.0, 0.14 * uTravel);
    vec3 rd = normalize(vec3(turn(0.105 * uTime + 0.15 * sin(phase)) * uv,
                        1.74 - 0.15 * uWidth - 0.075 * uBeat));
    float t = 0.15;
    float glow = 0.0;
    float steps = 0.0;
    float eps = 0.001;
    vec4 hit = vec4(0.0);
    for (int i = 0; i < 57; i++) {
        hit = field(ro + rd * t, hinge, tilt, wedge);
        eps = max(0.0006, t * 0.66 / uSize.y);
        if (hit.x < eps || t > 12.0) break;
        float ds = 0.60 * hit.x;
        glow += ds / (0.001 + hit.y * hit.y);
        t += ds;
        steps += 1.0;
    }

    float palette = 0.13 * sin(phase * 0.67) + uSeed + 0.085 * uMid;
    vec3 lamp = spectrum(palette + 0.37 + 0.083 * t);
    vec3 ambient = vec3(0.012, 0.006, 0.037) + 0.012 * lamp;
    vec3 c = ambient;
    if (hit.x <= eps * 2.0 && t < 12.0) {
        vec3 p = ro + rd * t;
        vec2 k = vec2(1.0, -1.0) * max(0.0035, 1.6 * eps);
        vec3 normal = k.xyy * field(p + k.xyy, hinge, tilt, wedge).x
                    + k.yyx * field(p + k.yyx, hinge, tilt, wedge).x
                    + k.yxy * field(p + k.yxy, hinge, tilt, wedge).x
                    + k.xxx * field(p + k.xxx, hinge, tilt, wedge).x;
        vec3 n = normal * inversesqrt(max(1e-24, dot(normal, normal)));
        vec3 r = reflect(rd, n);
        float facing = abs(dot(n, rd));
        float rim = pow(max(0.0, 1.0 - facing), 3.0);
        float diffuse = 0.5 + 0.5 * dot(n, normalize(vec3(-0.45, -0.75, -0.61)));
        float ao = exp(-steps * 0.019) * (0.46 + 0.54 * smoothstep(0.07, 0.26, hit.w));
        float coat = palette + hit.z * 0.119 + 0.31 * facing + 0.07 * t;
        vec3 tint = spectrum(coat);
        float sky = dot(r, vec3(0.48, 0.64, 0.6));
        float strip = abs(abs(sky) - 0.57);
        float spec = 0.047 / (0.049 + 37.0 * strip * strip) + pow(abs(sky), 24.0);
        vec3 enamel = (0.035 + tint * 0.64) * (0.055 + 0.61 * diffuse * diffuse);
        vec3 chrome = (0.38 + 1.4 * spectrum(coat + 0.16)) * (1.75 * spec + 0.7 * rim);
        // The facets reflect a second, rippling ring of cold light.
        float band = r.z + 0.23 * sin(7.0 * r.x + phase) + 0.15 * r.y;
        float film = 0.004 / (0.004 + band * band);
        float hair = abs(band) - 0.16;
        film += 0.00012 / (0.00012 + hair * hair);
        chrome += (0.42 + spectrum(coat - 0.23)) * film * 1.7;
        c = (enamel + chrome) * ao;
        float veins = 0.000002 / (0.000002 + hit.y * hit.y);
        c += (lamp + vec3(0.26)) * veins * (1.55 + 1.85 * uHigh + 2.3 * uFlux);
        c = mix(c, ambient, 1.0 - exp(-0.15 * t * t));
    }
    c += (lamp + 0.035) * glow * (0.0007 + 0.00052 * uEnergy + 0.00071 * uBeat) * exp(-0.15 * t * t);
    c += (0.22 + spectrum(palette + 0.61)) * (0.016 + 0.012 * uBass) / (0.006 + dot(uv, uv));
    c *= uIntensity * (1.13 + 0.43 * uEnergy) / (1.0 + 0.26 * dot(uv, uv));
    c = 1.0 - exp(-max(c, vec3(0.0)));
    fragColor = vec4(pow(c, vec3(0.82)), 1.0);
}
