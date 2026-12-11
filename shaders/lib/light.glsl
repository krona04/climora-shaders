// Light on surfaces: sun or moon with shadows, the sky, lamps, and how materials answer it.
uniform sampler2D colortex4;
uniform sampler2D shadowtex0, shadowtex1, shadowcolor0;

vec3 clearSky(vec3 d) { return textureLod(colortex4, skyUv(d), 0.0).rgb; }

/** An eye in the shade gets used to the blue of the sky; a picture that keeps all of it looks cold. */
vec3 paler(vec3 c) { return mix(c, vec3(luma(c)), 0.30); }

/** Average light of the clear sky over the upper half. */
vec3 skyAverage() {
    vec3 sum = clearSky(vec3(0.0, 1.0, 0.0)) * 1.5;
    for (int i = 0; i < 6; i++) {
        float a = float(i) * TAU / 6.0;
        sum += clearSky(normalize(vec3(cos(a), 0.9, sin(a)))) * 1.1 + clearSky(normalize(vec3(cos(a + 0.5), 0.25, sin(a + 0.5)))) * 0.45;
    }
    return paler(sum) / (1.5 + 6.0 * 1.55) * AMBIENT_BRIGHTNESS + vec3(0.0011, 0.0016, 0.0028) * NIGHT_BRIGHTNESS;
}

/** Light below a closed cloud deck: grey, and darker the harder it rains. */
vec3 greyLight(vec3 average, vec3 direct, float lightHeight, float rain, float storm) {
    float l = luma(average) * 0.50 + luma(direct) * max(lightHeight, 0.0) * 0.042;
    return l * vec3(0.93, 1.0, 1.085) * (1.0 - 0.40 * rain) * (1.0 - 0.34 * storm);
}

// --- Shadows. The shadow map is squeezed so the area around the player gets most of it.
vec3 shadowSpace(vec3 world) { return (shadowProjection * (shadowModelView * vec4(world, 1.0))).xyz; }
float shadowSqueeze(vec2 p) { return length(p) * 0.90 + 0.10; }
vec3 distortShadow(vec3 p) { return vec3(p.xy / shadowSqueeze(p.xy), p.z * 0.25); }

/** Water the sun passes writes this into the shadow picture instead of a colour. */
bool waterMark(vec3 c) { return c.r > 0.99 && c.g < 0.01 && c.b > 0.99; }

#include "/lib/water.glsl"

/** Depth in a shadow map between its texels: what lies under water does not change in steps of a texel. */
float shadowDepthSmooth(sampler2D map, vec2 uv) {
    vec2 px = uv * float(shadowMapResolution) - 0.5, f = fract(px);
    ivec2 i = ivec2(floor(px)), last = ivec2(shadowMapResolution - 1);
    float a = texelFetch(map, clamp(i, ivec2(0), last), 0).r, b = texelFetch(map, clamp(i + ivec2(1, 0), ivec2(0), last), 0).r;
    float c = texelFetch(map, clamp(i + ivec2(0, 1), ivec2(0), last), 0).r, d = texelFetch(map, clamp(i + ivec2(1, 1), ivec2(0), last), 0).r;
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
/** Whether a point sees the light, filtered between four texels instead of jumping at their edges. */
float shadowSeenSmooth(sampler2D map, vec2 uv, float z) {
    vec2 px = uv * float(shadowMapResolution) - 0.5, f = fract(px);
    ivec2 i = ivec2(floor(px)), last = ivec2(shadowMapResolution - 1);
    vec4 s = step(vec4(z), vec4(texelFetch(map, clamp(i, ivec2(0), last), 0).r, texelFetch(map, clamp(i + ivec2(1, 0), ivec2(0), last), 0).r,
            texelFetch(map, clamp(i + ivec2(0, 1), ivec2(0), last), 0).r, texelFetch(map, clamp(i + ivec2(1, 1), ivec2(0), last), 0).r));
    return mix(mix(s.x, s.y, f.x), mix(s.z, s.w, f.x), f.y);
}

/**
 * Blocks of water between a point and the light, read from the shadow map; 0 where there is none, where something
 * solid lies above, or outside the map. Smooth from texel to texel, unlike the sky light of the game, which loses a
 * whole level with every block of water and so draws the outline of every block on a sea floor.
 */
float waterAbove(vec3 world, vec3 light) {
#if defined WORLD_NETHER || defined WORLD_END
    return 0.0;
#else
    vec3 p = distortShadow(shadowSpace(world + light * 0.1)) * 0.5 + 0.5;
    if (any(greaterThan(abs(p - 0.5), vec3(0.499))) || length(world.xz) > shadowDistance * 0.9) return 0.0;
    if (!waterMark(texelFetch(shadowcolor0, ivec2(p.xy * float(shadowMapResolution)), 0).rgb)) return 0.0;
    if (shadowSeenSmooth(shadowtex1, p.xy, p.z - 0.0005) < 0.5) return 0.0;
    return max(p.z - shadowDepthSmooth(shadowtex0, p.xy), 0.0) * 1024.0;
#endif
}

vec3 shadowLight(vec3 world, vec3 normal, vec3 light, float offset, bool thin) {
    float d = length(world.xz);
    float edge = smoothstep(shadowDistance * 0.82, shadowDistance * 0.97, d);
    if (edge >= 1.0) return vec3(1.0);
    vec3 plain = shadowSpace(world);
    float squeeze = shadowSqueeze(plain.xy);
    float texel = 2.0 * shadowDistance / float(shadowMapResolution) * squeeze * 1.1;
    float slope = sqrt(sat(1.0 - sqr(dot(normal, light))));
    vec3 p = distortShadow(shadowSpace(world + normal * texel * (0.6 + 2.2 * slope)));
    p = p * 0.5 + 0.5;
    p.z -= 0.00006 / max(squeeze, 0.1) * 0.2 + 0.00004;
    if (any(greaterThan(abs(p - 0.5), vec3(0.499)))) return vec3(1.0);

    float angle = offset * TAU;
    // How far away is what throws the shadow? The farther, the softer its edge.
    float radius = 0.35 * SHADOW_SOFTNESS / squeeze / shadowDistance * 0.5;
    float blockers = 0.0, found = 0.0;
#if SHADOW_SAMPLES > 4
    for (int i = 0; i < 5; i++) {
        float z = textureLod(shadowtex0, p.xy + vogel(i, 5, angle) * radius * 6.0, 0.0).r;
        if (z < p.z) { blockers += z; found += 1.0; }
    }
    float gap = found > 0.0 ? max(p.z - blockers / found, 0.0) * 1024.0 : 0.0;
#else
    float gap = 4.0;
#endif
    float spread = clamp(radius * (0.22 + gap * 0.06), 0.7 / float(shadowMapResolution), radius * 6.0);
    if (thin) spread *= 1.6;
    vec3 sum = vec3(0.0);
    float wet = 0.0, wetDepth = 0.0;
    for (int i = 0; i < SHADOW_SAMPLES; i++) {
        vec2 uv = p.xy + vogel(i, SHADOW_SAMPLES, angle) * spread;
        float solid = step(p.z, textureLod(shadowtex1, uv, 0.0).r);
        float first = textureLod(shadowtex0, uv, 0.0).r;
        if (solid > step(p.z, first)) {
            vec4 tint = texelFetch(shadowcolor0, ivec2(uv * float(shadowMapResolution)), 0);
            if (waterMark(tint.rgb)) {
                wet += 1.0;
                wetDepth += max(p.z - shadowDepthSmooth(shadowtex0, uv), 0.0) * 1024.0;
            } else {
                sum += toLinear(tint.rgb) * (1.0 - tint.a * tint.a * 0.6);
            }
        } else {
            sum += solid;
        }
    }
    if (wet > 0.0) {
        float depth = wetDepth / wet;
        vec3 through = exp(-WATER_ABSORB / WATER_CLARITY * depth);
#ifdef CAUSTICS
        if (depth > 0.05) through *= caustics((world + light * depth + cameraPosition).xz, depth * light.y, 1.0);
#endif
        sum += through * wet;
    }
    return mix(sum / float(SHADOW_SAMPLES), vec3(1.0), edge);
}

// --- Lamps
#include "/lib/lamps.glsl"
vec3 caveLight() {
    return vec3(0.0030, 0.0032, 0.0040) * CAVE_LIGHT * (0.5 + screenBrightness) + vec3(0.22, 0.24, 0.26) * nightVision;
}

// --- Surfaces (GGX)
float ggx(vec3 n, vec3 v, vec3 l, float roughness, float f0) {
    vec3 h = normalize(v + l);
    float nl = sat(dot(n, l)), nv = max(dot(n, v), 1e-3), nh = sat(dot(n, h)), lh = sat(dot(l, h));
    float a = max(roughness * roughness, 0.002), a2 = a * a;
    float d = a2 / (PI * sqr(nh * nh * (a2 - 1.0) + 1.0) + 1e-7);
    float k = a * 0.5;
    float g = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
    float f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
    return min(d * g * f * nl, 60.0);
}
vec3 fresnel(vec3 f0, float nv, float roughness) {
    return f0 + (max(vec3(1.0 - roughness), f0) - f0) * pow(1.0 - sat(nv), 5.0);
}
