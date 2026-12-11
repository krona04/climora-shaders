// Clouds at half size, smoothed over several frames (colortex6: light and transparency, colortex7: distance).
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"
#include "/lib/light.glsl"
#include "/lib/sun.glsl"
#ifdef VSH
out vec2 uv;
void main() {
    uv = gl_MultiTexCoord0.xy;
    loadWeather();
    loadLight();
    gl_Position = ftransform();
}
#endif
#ifdef FSH
uniform sampler2D colortex6, colortex7;
uniform sampler2D depthtex0;
in vec2 uv;
/* RENDERTARGETS: 6,7 */
layout(location = 0) out vec4 outClouds;
layout(location = 1) out vec4 outDistance;
void main() {
    outClouds = vec4(0.0, 0.0, 0.0, 1.0);
    outDistance = vec4(1e5, 0.0, 0.0, 1.0);
#if defined CLOUDS && !defined WORLD_NETHER && !defined WORLD_END
    loadWeather();
    cloudRoom = vRoom;
    // Without the shift of the anti-aliasing: the picture of the last frames then fits this one exactly and stays sharp.
    vec4 plain = gbufferProjectionInverse * vec4(uv * 2.0 - 1.0, 1.0, 1.0);
    vec3 dir = normalize(worldDir(plain.xyz / plain.w));
    bool below = cameraPosition.y < clCloudHeight - 16.0;
    if (below && (dir.y < 0.004 || eyeBrightnessSmooth.y < 2)) return;

    vec3 ambientUp = mix(vAverage, vec3(luma(vAverage)), 0.12) * 1.1 + vec3(luma(vDirect)) * sat(vLight.y) * 0.015;
    vec3 ambientDown = vDirect / PI * sat(vLight.y) * 0.12 + vAverage * 0.12;
    float offset = fract(ign(gl_FragCoord.xy) + 0.61803399 * float(frameCounter & 63));
    float distance;
    vec4 c = marchClouds(vec3(0.0), dir, 1e5, CLOUD_STEPS, offset, vLight, vDirect, ambientUp, ambientDown, hazeColor(dir), distance);

    // Where was this cloud a frame ago?
    float at = distance < 1e4 ? distance : abs(clCloudHeight + 25.0 - cameraPosition.y) / max(abs(dir.y), 0.02);
    vec3 moved = dir * min(at, 4000.0) + cameraPosition - previousCameraPosition;
    vec4 before = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(moved, 1.0));
    vec2 old = before.xy / before.w * 0.5 + 0.5;
    float keep = 0.0;
#ifdef TAA
    if (before.w > 0.0 && all(greaterThan(old, vec2(0.0))) && all(lessThan(old, vec2(1.0)))) {
        keep = 0.90 * exp(-length((old - uv) * vec2(viewWidth, viewHeight)) * 0.012);
    }
#endif
    if (keep > 0.0) {
        vec4 h = texture(colortex6, old);
        float hd = texture(colortex7, old).r;
        if (!any(isnan(h)) && !any(isinf(h)) && lightningBoltPosition.w < 0.5) {
            c = mix(c, h, keep);
            distance = (distance > 1e4 || hd > 1e4) ? min(distance, hd) : mix(distance, hd, keep);
        }
    }
    outClouds = c;
    outDistance = vec4(c.a > 0.995 ? 1e5 : distance, 0.0, 0.0, 1.0);
#endif
}
#endif
