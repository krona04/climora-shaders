// Uniforms, constants and small helpers shared by every program.
#include "/lib/settings.glsl"

uniform mat4 gbufferModelView, gbufferModelViewInverse, gbufferProjection, gbufferProjectionInverse;
uniform mat4 gbufferPreviousModelView, gbufferPreviousProjection;
uniform mat4 shadowModelView, shadowProjection;
uniform vec3 cameraPosition, previousCameraPosition;
uniform vec3 sunPosition, shadowLightPosition;
uniform vec3 fogColor, skyColor;
uniform vec4 lightningBoltPosition;
uniform ivec2 eyeBrightnessSmooth;
uniform float viewWidth, viewHeight, near, far;
uniform float frameTimeCounter, frameTime;
uniform float rainStrength, wetness, nightVision, blindness, darknessFactor, screenBrightness;
uniform int frameCounter, isEyeInWater, moonPhase, heldBlockLightValue, heldBlockLightValue2, heldItemId, heldItemId2;

const float PI = 3.14159265;
const float TAU = 6.2831853;

// Material numbers in the last channel of colortex3, in 255ths.
const int MAT_DEFAULT = 0, MAT_LEAVES = 1, MAT_PLANT = 2, MAT_WATER = 3, MAT_GLASS = 4, MAT_ICE = 5,
          MAT_METAL = 6, MAT_HAND = 8, MAT_DONE = 9, MAT_PUDDLE = 10;

float sat(float x) { return clamp(x, 0.0, 1.0); }
vec2 sat(vec2 x) { return clamp(x, 0.0, 1.0); }
vec3 sat(vec3 x) { return clamp(x, 0.0, 1.0); }
float sqr(float x) { return x * x; }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float linstep(float a, float b, float x) { return sat((x - a) / (b - a)); }
vec3 toLinear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 toSrgb(vec3 c) { return mix(c * 12.92, 1.055 * pow(max(c, 1e-6), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

// --- Dithering: a different pattern every frame, which TAA averages out.
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float dither(vec2 p) {
#ifdef TAA
    return ign(p + 5.588238 * float(frameCounter & 63));
#else
    return ign(p);
#endif
}
float hash12(vec2 p) {
    vec3 q = fract(p.xyx * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float hash13(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return fract((p.x + p.y) * p.z);
}
float noise2(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}
float softNoise(sampler3D t, vec3 p, int channel) {
    vec3 q = p * 64.0 + 0.5, i = floor(q), f = q - i;
    vec4 v = textureLod(t, (i + f * f * f * (f * (f * 6.0 - 15.0) + 10.0) - 0.5) / 64.0, 0.0);
    return channel == 0 ? v.r : v.g;
}
vec2 vogel(int i, int n, float angle) {
    float r = sqrt((float(i) + 0.5) / float(n));
    float a = float(i) * 2.39996323 + angle;
    return r * vec2(cos(a), sin(a));
}

// --- Normals in two numbers
vec2 encodeNormal(vec3 n) {
    n /= abs(n.x) + abs(n.y) + abs(n.z);
    vec2 e = n.z >= 0.0 ? n.xy : (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
    return e * 0.5 + 0.5;
}
vec3 decodeNormal(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
    float t = max(-n.z, 0.0);
    n.xy += vec2(n.x >= 0.0 ? -t : t, n.y >= 0.0 ? -t : t);
    return normalize(n);
}

// --- Space. "World" directions and positions are relative to the camera unless a name says otherwise.
vec2 taaJitter() {
#ifdef TAA
    vec2 h = fract(vec2(0.5) + vec2(0.754877669, 0.569840296) * float(frameCounter & 15));
    return (h * 2.0 - 1.0) * 0.9 / vec2(viewWidth, viewHeight);
#else
    return vec2(0.0);
#endif
}
vec3 toView(vec2 uv, float depth) {
    vec4 p = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0 - taaJitter(), depth * 2.0 - 1.0, 1.0);
    return p.xyz / p.w;
}
vec3 toWorld(vec3 view) { return (gbufferModelViewInverse * vec4(view, 1.0)).xyz; }
vec3 toScreen(vec3 view) {
    vec4 p = gbufferProjection * vec4(view, 1.0);
    return vec3(p.xy / p.w + taaJitter(), p.z / p.w) * 0.5 + 0.5;
}
vec3 worldDir(vec3 viewDir) { return mat3(gbufferModelViewInverse) * viewDir; }
vec3 eyeOffset() { return gbufferModelViewInverse[3].xyz; }
