// Joins this frame with the ones before it, which smooths edges and noise. Also measures the light for the exposure.
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#ifdef VSH
out vec2 uv;
void main() { uv = gl_MultiTexCoord0.xy; gl_Position = ftransform(); }
#endif
#ifdef FSH
const bool colortex0MipmapEnabled = true;
uniform sampler2D colortex0, colortex5;
uniform sampler2D depthtex0;
in vec2 uv;
/* RENDERTARGETS: 0,5 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outHistory;

vec3 squash(vec3 c) { return c / (1.0 + luma(c)); }
vec3 unsquash(vec3 c) { return c / max(1.0 - luma(c), 1e-3); }
vec3 toYcc(vec3 c) { return vec3(dot(c, vec3(0.25, 0.5, 0.25)), dot(c, vec3(0.5, 0.0, -0.5)), dot(c, vec3(-0.25, 0.5, -0.25))); }
vec3 fromYcc(vec3 c) { return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }

vec3 history(vec2 p) {
    // Catmull-Rom in five taps, so the picture does not blur with every frame.
    vec2 size = vec2(viewWidth, viewHeight), pos = p * size, c = floor(pos - 0.5) + 0.5, f = pos - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f), w12 = w1 + w2;
    vec2 t0 = (c - 1.0) / size, t3 = (c + 2.0) / size, t12 = (c + w2 / w12) / size;
    vec4 sum = vec4(texture(colortex5, vec2(t12.x, t0.y)).rgb, 1.0) * w12.x * w0.y
            + vec4(texture(colortex5, vec2(t0.x, t12.y)).rgb, 1.0) * w0.x * w12.y
            + vec4(texture(colortex5, t12).rgb, 1.0) * w12.x * w12.y
            + vec4(texture(colortex5, vec2(t3.x, t12.y)).rgb, 1.0) * w3.x * w12.y
            + vec4(texture(colortex5, vec2(t12.x, t3.y)).rgb, 1.0) * w12.x * w3.y;
    return max(sum.rgb / sum.a, 0.0);
}

void main() {
    vec3 now = texelFetch(colortex0, ivec2(gl_FragCoord.xy), 0).rgb;

    // Exposure: the middle of the picture counts more.
    float sum = 0.0, weight = 0.0;
    for (int x = 0; x < 5; x++) for (int y = 0; y < 5; y++) {
        vec2 p = (vec2(x, y) + 0.5) / 5.0;
        // The land counts more than the sky: an eye looks at things, not at clouds.
        float w = exp(-dot(p - 0.5, p - 0.5) * 5.0) * mix(1.5, 0.45, smoothstep(0.35, 0.75, p.y));
        sum += log2(luma(textureLod(colortex0, p, 6.0).rgb) + 0.0012) * w;
        weight += w;
    }
    float light = exp2(sum / weight);
    // Not all the way: night stays darker than day, a cave darker than a room.
    loadWeather();
    // Under a storm the day is gloomy, however well the eye adapts.
    float gloom = (1.0 - 0.26 * clRain) * (1.0 - 0.30 * clThunder);
    float target = clamp(0.21 / pow(light, 0.60) * gloom, 0.07, 2.6);
    float old = texelFetch(colortex5, ivec2(0), 0).a;
    if (!(old > 0.001 && old < 100.0)) old = target;
    float exposure = mix(old, target, 1.0 - exp(-frameTime * (target < old ? 2.6 : 1.1)));

    vec3 color = now;
#ifdef TAA
    float z = 1.0;
    vec2 texel = 1.0 / vec2(viewWidth, viewHeight), nearest = uv;
    vec3 mean = vec3(0.0), square = vec3(0.0);
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
        vec2 p = uv + vec2(x, y) * texel;
        float d = textureLod(depthtex0, p, 0.0).r;
        if (d < z) { z = d; nearest = p; }
        vec3 c = toYcc(squash(textureLod(colortex0, p, 0.0).rgb));
        mean += c;
        square += c * c;
    }
    mean /= 9.0;
    vec3 spread = sqrt(max(square / 9.0 - mean * mean, 0.0)) * 1.25;
    vec2 before = uv;
    if (z > 0.56) {
        vec4 p = gbufferProjectionInverse * vec4(nearest * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
        vec3 world = toWorld(p.xyz / p.w) + (z >= 1.0 ? vec3(0.0) : cameraPosition - previousCameraPosition);
        vec4 q = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(world, 1.0));
        before = q.xy / q.w * 0.5 + 0.5 - nearest + uv;
    }
    if (all(greaterThan(before, vec2(0.0))) && all(lessThan(before, vec2(1.0)))) {
        vec3 past = clamp(toYcc(squash(history(before))), mean - spread, mean + spread);
        float keep = mix(0.93, 0.80, sat(length((before - uv) * vec2(viewWidth, viewHeight)) * 0.05));
        color = unsquash(max(mix(squash(now), fromYcc(past), keep), 0.0));
    }
    if (any(isnan(color)) || any(isinf(color))) color = now;
#endif
    outColor = vec4(color, 1.0);
    outHistory = vec4(color, exposure);
}
#endif
