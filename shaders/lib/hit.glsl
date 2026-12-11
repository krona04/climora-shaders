// The light a ray brings back, from a block it met or from outside the volume.
#include "/lib/water.glsl"

vec3 hitLight(Hit h, bool picture, bool glow) {
    vec2 level;
    float shines;
    vec3 albedo = hitAlbedo(h, level, shines);
    vec3 world = fromCells(h.at), n = h.normal;
#if defined WORLD_NETHER || defined WORLD_END
    level.y = 1.0;
#endif
#ifdef RT_REFLECTIONS
    if (picture) albedo = hitTexture(h, albedo);
#endif
    // Lamps are asked one by one for diffuse light; only a mirror shows how they shine.
    if (shines > 0.0) return glow ? albedo * (0.5 + 4.0 * shines) * BLOCK_LIGHT : vec3(0.0);
    vec3 light;
    float round_;
    vec4 kept = keptLight(keptCell(h.cell + ivec3(n), round_));
    if (abs(kept.w - round_) < 0.5) {
        light = kept.rgb + caveLight();
    } else {
        // Not seen yet: what the game says, a little less, as its light also passes doors and glass.
        float sky = level.y * level.y * (0.25 + 0.75 * level.y);
        light = (ambientAt(cloudMap(world.xz)) * sky * (0.65 + 0.35 * n.y) + lampLight(world, n, level.x)) * 0.6 + caveLight();
    }
#if !defined WORLD_NETHER
    // Leaves are bright on the side away from the sun as well.
    bool leaves = (texelFetch(lampFacesSampler, h.cell, 0).r & CELL_LEAVES) != 0u;
    float facing = leaves ? mix(abs(dot(n, vLight)), 0.6, 0.5) : dot(n, vLight);
    if (facing > 0.0 && luma(vDirect) > 0.0) {
#ifdef WORLD_END
        light += vDirect / PI * facing * 0.6;
#else
        vec3 s = distortShadow(shadowSpace(world + (leaves ? vLight * 0.7 : n * 0.12))) * 0.5 + 0.5;
        bool mapped = all(lessThan(abs(s - 0.5), vec3(0.499)));
        float seen = mapped ? step(s.z - 0.0001, textureLod(shadowtex1, s.xy, 0.0).r) : smoothstep(0.8, 0.95, level.y);
        // Sun that reaches a block under water has come through it.
        vec3 through = vec3(1.0);
        if (mapped && seen > 0.0) {
            float first = textureLod(shadowtex0, s.xy, 0.0).r;
            if (first < s.z - 0.0001 && waterMark(texelFetch(shadowcolor0, ivec2(s.xy * float(shadowMapResolution)), 0).rgb))
                through = exp(-WATER_ABSORB / WATER_CLARITY * (s.z - first) * 1024.0);
        }
        if (seen > 0.0) light += vDirect / PI * facing * seen * through * cloudShadow(world, vLight);
#endif
    }
#endif
    return albedo * light;
}

/** Nothing was met: the sky, or the land further out. */
vec3 missLight(Hit h, vec3 d) {
#if defined WORLD_NETHER || defined WORLD_END
    return vAverage;
#else
    vec3 sky = skyTowards(d);
    if (d.y > 0.10) return sky;
    vec4 map = cloudMap(d.xz * h.t);
    vec3 land = vec3(0.085, 0.095, 0.060) * (ambientAt(map) + vDirect / PI * sat(vLight.y) * cloudShadow(d * h.t, vLight));
    return mix(land, sky, smoothstep(-0.02, 0.10, d.y));
#endif
}
