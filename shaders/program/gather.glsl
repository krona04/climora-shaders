// Joins the traced light with that of the frames before: colortex11 and 12 keep it, colortex13 how many frames it has, how far
// away it was and which way it faced.
#include "/lib/common.glsl"
#include "/lib/trace.glsl"
#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif
#ifdef FSH
uniform sampler2D colortex2, colortex3, colortex9, colortex10, colortex11, colortex12, colortex13;
uniform sampler2D depthtex0;
/* RENDERTARGETS: 9,10,11,12,13 */
layout(location = 0) out vec4 outLight;
layout(location = 1) out vec4 outColor;
layout(location = 2) out vec4 keptLight;
layout(location = 3) out vec4 keptColor;
layout(location = 4) out vec4 keptPlace;
const float MOST_FRAMES = 48.0;
void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy), full = fullPixel(pixel), size = textureSize(colortex9, 0);
    float depth = texelFetch(depthtex0, full, 0).r;
    vec4 light = texelFetch(colortex9, pixel, 0), color = texelFetch(colortex10, pixel, 0);
    outLight = keptLight = light;
    outColor = keptColor = color;
    keptPlace = vec4(0.0);
    if (color.a < 0.5) return;

    vec2 uv = fullUv(pixel);
    vec3 world = toWorld(toView(uv, depth));
    bool thin = int(texelFetch(colortex3, full, 0).a * 255.0 + 0.5) == MAT_PLANT;
    vec3 n = thin ? vec3(0.0, 1.0, 0.0) : flatNormal(decodeNormal(texelFetch(colortex2, full, 0).xy));
    float distance = length(world);

    vec3 past = world + cameraPosition - previousCameraPosition;
    vec4 q = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(past, 1.0));
    vec2 before = (q.xy / q.w * 0.5 + 0.5 - uv) * vec2(size) + gl_FragCoord.xy - 0.5;
    ivec2 base = ivec2(floor(before));
    vec2 f = before - vec2(base);
    float was = length(past), facing = max(abs(dot(n, world)) / max(distance, 1e-3), 0.05);
    float tolerance = 0.06 + was * 5.0 / viewHeight / facing;
    vec4 oldLight = vec4(0.0), oldColor = vec4(0.0);
    float frames = 0.0, total = 0.0;
    if (q.w > 0.0) for (int i = 0; i < 4; i++) {
        ivec2 o = ivec2(i & 1, i >> 1), p = base + o;
        if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, size))) continue;
        vec4 place = texelFetch(colortex13, p, 0);
        if (place.x < 0.5 || abs(place.y - was) > tolerance || dot(decodeNormal(place.zw), n) < 0.85) continue;
        vec2 w2 = mix(1.0 - f, f, vec2(o));
        float w = w2.x * w2.y + 1e-3;
        oldLight += texelFetch(colortex11, p, 0) * w;
        oldColor += texelFetch(colortex12, p, 0) * w;
        frames += place.x * w;
        total += w;
    }
    float count = 1.0;
    vec4 joined = light;
    vec3 rest = vec3(color.xy, light.w * light.w);
    if (total > 0.01) {
        oldLight /= total;
        oldColor /= total;
        if (!any(isnan(oldLight)) && !any(isnan(oldColor)) && !any(isinf(oldLight)) && !any(isinf(oldColor))) {
            count = min(frames / total + 1.0, MOST_FRAMES);
            joined = mix(oldLight, light, 1.0 / count);
            rest = mix(oldColor.xyz, rest, 1.0 / count);
        }
    }
    // How much the light still jumps about. After few frames that is not known yet.
    float spread = max(rest.z - joined.w * joined.w, 0.0);
    if (count < 6.0) spread = max(spread, joined.w * joined.w * 2.0 / count);
    keptLight = joined;
    keptColor = vec4(rest, 1.0);
    keptPlace = vec4(count, distance, encodeNormal(n));
    outLight = joined;
    outColor = vec4(rest.xy, spread, 1.0);
}
#endif
