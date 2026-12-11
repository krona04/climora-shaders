// Light by rays: from every point one ray in a random direction, to the sky or to another block and the light on it, and one
// to a lamp nearby. What single rays miss is made up for by the frames before (program/gather.glsl) and the pixels around
// (program/smooth.glsl).
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"
#include "/lib/light.glsl"
#include "/lib/sun.glsl"
#include "/lib/voxels.glsl"
#include "/lib/trace.glsl"
#ifdef VSH
void main() {
    loadWeather();
    loadLight();
    gl_Position = ftransform();
}
#endif
#ifdef FSH
/* RENDERTARGETS: 9,10 */
layout(location = 0) out vec4 outLight;
layout(location = 1) out vec4 outColor;
#if defined LAMP_VOLUME && defined RAY_TRACING_ON
#include "/lib/lamplist.glsl"
layout(rgba16f) uniform image3D voxelLight;
vec4 keptLight(ivec3 p) { return imageLoad(voxelLight, p); }
#include "/lib/hit.glsl"
uniform sampler2D colortex2, colortex3;
uniform sampler2D depthtex0;


/** One of the lamps near, chosen by how much it gives here, and whether it is seen. */
vec3 askLamp(vec3 at, vec3 n, float wrap, vec2 r, out vec3 dir) {
    dir = n;
    ivec3 region = ivec3(at) / REGION;
    int index = region.x + REGIONS.x * (region.y + REGIONS.y * region.z);
    uint total = nearCount[index];
    if (total == 0u) return vec3(0.0);
    uint kept = min(total, uint(REGION_LAMPS)), asks = min(kept, 20u), start = uint(r.x * float(kept));
    float sum = 0.0, chosenWeight = 0.0, pick = r.y;
    vec3 chosen = vec3(0.0), color = vec3(0.0);
    for (uint i = 0u; i < asks; i++) {
        uvec2 l = lamps[nearLamps[uint(index * REGION_LAMPS) + (start + i) % kept]];
        float level = float((l.x >> 24u) & 15u), reach = lampReach(level);
        vec3 p = vec3(l.x & 255u, (l.x >> 8u) & 255u, (l.x >> 16u) & 255u) + 0.5;
        vec3 v = p - at;
        float d2 = dot(v, v);
        if (d2 >= reach * reach) continue;
        float facing = mix(sat(dot(n, v) / sqrt(d2) + 0.04), 1.0, wrap);
        // The case of a lantern is lit by its own flame.
        if (all(lessThan(abs(v), vec3(0.5)))) facing = 0.35;
        vec3 c = vec3(l.y & 255u, (l.y >> 8u) & 255u, (l.y >> 16u) & 255u) / 255.0;
        c = lampEven(c * c) * lampPower(level) * facing / (d2 + 0.35) * sqr(1.0 - sqr(d2 / (reach * reach)));
        float w = luma(c);
        if (w <= 0.0) continue;
        sum += w;
        // Keeps one of all that came by, each with the chance of its weight.
        float chance = w / sum;
        if (pick < chance) { pick /= chance; chosen = p; color = c; chosenWeight = w; }
        else pick = (pick - chance) / max(1.0 - chance, 1e-5);
    }
    if (chosenWeight <= 0.0) return vec3(0.0);
    color *= sum / chosenWeight * float(total) / float(asks);
    // Towards any point of the lamp: far from a wall its shadow is soft.
    vec3 v = chosen + (vec3(r.y, r.x, fract(r.x + r.y * 7.3)) - 0.5) * 0.45 - at;
    float d = length(v);
    dir = v / d;
#ifdef LAMP_SHADOWS
    ivec3 cell = ivec3(floor(chosen));
    if (ivec3(floor(at)) != cell) {
        Hit h = traceCells(at, dir, d, 48, cell, r.x);
        if (h.found) return vec3(0.0);
        color *= h.tint;
    }
#endif
    return color;
}

void main() {
    outLight = outColor = vec4(0.0);
    ivec2 pixel = ivec2(gl_FragCoord.xy), full = fullPixel(pixel);
    float depth = texelFetch(depthtex0, full, 0).r;
    if (depth >= 1.0 || depth < 0.56) return;
    vec4 material = texelFetch(colortex3, full, 0);
    int id = int(material.a * 255.0 + 0.5);
    if (id == MAT_DONE) return;
    vec3 world = toWorld(toView(fullUv(pixel), depth));
    if (volumeShare(world) <= 0.0) return;
    loadWeather();
    bool thin = id == MAT_PLANT;
    vec4 nl = texelFetch(colortex2, full, 0);
    vec3 n = thin ? vec3(0.0, 1.0, 0.0) : flatNormal(decodeNormal(nl.xy));
    // Under water: how much water lies above, so that rays leaving upwards lose light in it (the volume marks only
    // the top layer of water), and the sky light of the game, which drops a level per block, does not shut them off.
    float deep = waterAbove(world, vLight) * max(vLight.y, 0.25);
    float skyGate = smoothstep(0.0, 0.30, min(1.0, nl.w + deep / 15.0));
#if defined WORLD_NETHER || defined WORLD_END
    skyGate = 1.0;
#endif
    vec3 at = toCells(world) + n * (0.012 + length(world) * 0.0006);
    float f = float(frameCounter & 1023);
    vec4 r = fract(vec4(ign(vec2(pixel)), ign(vec2(pixel.yx) + 71.3), ign(vec2(pixel) + 37.7), ign(vec2(pixel.yx) + 113.9))
            + f * vec4(0.8566749, 0.7338919, 0.6287067, 0.5385973));

    // A direction over the surface, more often straight up from it than along it.
    float a = r.x * TAU, z = sqrt(1.0 - r.y), s = sqrt(r.y);
    vec3 side = normalize(abs(n.y) > 0.9 ? cross(n, vec3(1.0, 0.0, 0.0)) : cross(n, vec3(0.0, 1.0, 0.0)));
    vec3 dir = normalize(side * cos(a) * s + cross(n, side) * sin(a) * s + n * z);
    Hit h = traceCells(at, dir, 200.0, RT_STEPS, ivec3(-1), r.z);
    vec3 light = h.found ? hitLight(h, false, false) : missLight(h, dir) * skyGate;
    float inWater = deep > 0.0 ? (dir.y > 0.05 ? deep / max(dir.y, 0.15) : 0.0) : 0.0;
    if (h.found) inWater = dir.y > 0.05 ? min(inWater, h.t) : (deep > 0.0 ? h.t : 0.0);
    light *= h.tint * exp(-WATER_ABSORB / WATER_CLARITY * max(h.wet, inWater));
    vec3 lampDir;
    vec3 lamp = askLamp(at, n, thin ? 0.6 : 0.0, r.zw, lampDir);

    // What arrived here is kept for rays that will meet this place later.
    vec3 found = min(light + lamp, 16.0);
    if (!any(isnan(found)) && !any(isinf(found))) {
        float round_;
        ivec3 p = keptCell(ivec3(floor(at)), round_);
        vec4 old = imageLoad(voxelLight, p);
        imageStore(voxelLight, p, vec4(abs(old.w - round_) < 0.5 ? mix(old.rgb, found, 0.06) : found, round_));
    }
    vec3 one = toYcc(min(light, 24.0)), two = toYcc(min(lamp, 24.0));
    if (any(isnan(one)) || any(isinf(one))) one = vec3(0.0);
    if (any(isnan(two)) || any(isinf(two))) two = vec3(0.0);
    outLight = vec4(dir * one.x + lampDir * two.x, one.x + two.x);
    outColor = vec4(one.yz + two.yz, 0.0, 1.0);
}
#else
void main() { outLight = outColor = vec4(0.0); }
#endif
#endif
