// Light of the frame, worked out once per vertex: what arrives from the sun or moon and from the sky.
#ifdef VSH
flat out vec3 vDirect, vAverage, vLight, vSun;
// Clouds all around, as a smooth function of the direction: the mean, and how much more there is to the east and south.
flat out vec3 vCover, vRain, vStorm;
flat out float vRoom;
void loadSurroundings() {
    vCover = vRain = vStorm = vec3(0.0);
    vec4 here = cloudMap(vec2(0.0));
    vRoom = 45.0 * here.z + 150.0 * here.w;
    for (int i = 0; i < 8; i++) {
        float a = float(i) * TAU / 8.0;
        vec2 d = vec2(cos(a), sin(a));
        vec4 m = (cloudMap(d * 260.0) + cloudMap(d * 620.0)) * 0.5;
        float c = (skyCover(cloudMap(d * 260.0)) + skyCover(cloudMap(d * 620.0)) + skyCover(cloudMap(d * 1000.0))) / 3.0;
        vec3 w = vec3(1.0, d * 1.4) / 8.0;
        for (int j = 1; j < 5; j++) {
            vec4 at = cloudMap(d * float(j * j) * 80.0);
            vRoom = max(vRoom, 45.0 * at.z + 150.0 * at.w);
        }
        vCover += c * w;
        vRain += m.z * w;
        vStorm += m.w * w;
    }
    vRoom = min(vRoom + 114.0, 310.0);
}
void loadLight() {
    loadSurroundings();
    vSun = sunDirection();
    vLight = lightDirection();
#if defined WORLD_NETHER
    vDirect = vec3(0.0);
    vAverage = toLinear(fogColor) * 0.9 + vec3(0.25, 0.150, 0.120);
#elif defined WORLD_END
    vLight = normalize(vec3(0.35, 0.85, 0.25));
    vDirect = vec3(0.85, 0.66, 1.0) * 0.55;
    vAverage = vec3(0.10, 0.08, 0.145);
#else
    vDirect = directLight();
    vAverage = skyAverage();
#endif
}
#endif
#ifdef FSH
flat in vec3 vDirect, vAverage, vLight, vSun, vCover, vRain, vStorm;
flat in float vRoom;

/** Clouds with gaps between them are lit by the sun themselves: below them it is much brighter than below a closed deck. */
float brokenClouds() { return mix(2.3, 1.0, smoothstep(0.45, 0.95, vCover.x)); }

/** Light of the sky at a place with this cloud map. */
vec3 ambientAt(vec4 map) {
#if defined WORLD_NETHER || defined WORLD_END
    return vAverage;
#else
    return mix(vAverage, greyLight(vAverage, vDirect, vLight.y, map.z, map.w) * brokenClouds(), mix(skyCover(map), vCover.x, 0.5));
#endif
}

/** What the sky looks like near the horizon in a direction, clouds of the neighbourhood included: the colour of haze. */
vec3 hazeColor(vec3 d) {
#if defined WORLD_NETHER
    return toLinear(fogColor) * 0.55;
#elif defined WORLD_END
    return vec3(0.020, 0.013, 0.032);
#else
    vec3 w = vec3(1.0, normalize(d.xz + 1e-4));
    // From above the clouds the far haze is open sky again.
    float cover = sat(dot(vCover, w)) * (1.0 - smoothstep(10.0, 90.0, cameraPosition.y - clCloudHeight)), rain = sat(dot(vRain, w)), storm = sat(dot(vStorm, w));
    vec3 clear = clearSky(normalize(vec3(d.x, max(d.y, 0.02), d.z)));
    // Broken clouds are bright; a closed deck is grey, and darker where it rains.
    vec3 grey = greyLight(vAverage, vDirect, vLight.y, rain, storm) * mix(1.9, 1.05, smoothstep(0.55, 1.0, cover));
    return mix(clear, grey, smoothstep(0.15, 0.95, cover));
#endif
}

/** The land past the edge of the loaded world, as it shows below the horizon: far ground that sinks into the haze. */
vec3 farLand(vec3 d, vec3 haze) {
#if defined WORLD_NETHER || defined WORLD_END
    return haze;
#else
    if (d.y >= 0.0) return haze;
    float distance = max(cameraPosition.y - 62.0, 3.0) / max(-d.y, 1e-3);
    vec2 at = d.xz * distance;
    float patches = noise2((at + cameraPosition.xz) / 90.0);
    vec3 land = mix(vec3(0.030, 0.044, 0.024), vec3(0.026, 0.046, 0.066), patches);
    vec3 lit = land * (ambientAt(cloudMap(at)) + vDirect / PI * sat(vLight.y) * cloudShadow(vec3(at.x, 62.0 - cameraPosition.y, at.y), vLight));
    return mix(haze, lit, exp(-distance * 0.0036 * max(HAZE, 0.3)));
#endif
}

/** Light of the sky from one direction, its clouds only as the share they cover. */
vec3 skyTowards(vec3 d) {
#if defined WORLD_NETHER || defined WORLD_END
    return vAverage;
#else
    d = normalize(vec3(d.x, max(d.y, 0.01), d.z));
    vec4 m = cloudMap(d.xz / (d.y + 0.12) * 110.0);
    return mix(mix(paler(clearSky(d)) * AMBIENT_BRIGHTNESS, hazeColor(d), exp(-d.y * 11.0)), greyLight(vAverage, vDirect, vLight.y, m.z, m.w) * brokenClouds(), skyCover(m));
#endif
}

float flash() { return lightningBoltPosition.w > 0.5 ? 1.0 : 0.0; }

/** All the light on a surface that is drawn after the world, like glass and particles. */
vec3 forwardLight(vec3 world, vec3 n, vec2 lm, float wrap, float offset) {
#if defined WORLD_NETHER || defined WORLD_END
    lm.y = 1.0;
#endif
    vec4 map = cloudMap(world.xz);
    float sky = lm.y * lm.y;
    vec3 light = ambientAt(map) * sky * (0.75 + 0.25 * n.y) + lampLight(world, n, lm.x) + handLight(world, n) + caveLight();
#if !defined WORLD_NETHER
    float nl = mix(sat(dot(n, vLight)), 1.0, wrap);
    if (nl > 0.0 && luma(vDirect) > 0.0) {
        vec3 shadow = vec3(1.0);
#ifndef WORLD_END
        shadow = shadowLight(world, n, vLight, offset, false) * smoothstep(0.1, 0.5, lm.y) * cloudShadow(world, vLight);
#endif
        light += vDirect / PI * nl * shadow;
    }
#endif
    return light + vec3(0.8, 0.87, 1.0) * flash() * sky * 2.2;
}
#endif
