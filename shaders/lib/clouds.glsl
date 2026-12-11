// Volumetric clouds over the cloud map of the mod: where a block cloud would be, there is a real one here.
// All positions are relative to the camera.

float cloudThickness(vec4 m, float core) {
    return (mix(42.0, 112.0, m.y) * mix(0.4, 1.0, core) + 45.0 * m.z + 150.0 * m.w * core) * CLOUD_THICKNESS;
}
float cloudBase(vec4 m) { return clCloudHeight - 14.0 * m.z - cameraPosition.y; }
// No cloud around is higher than this above the base; set from the weather, so a fair sky is not searched for storm towers.
float cloudRoom = 280.0;
float cloudTopMax() { return clCloudHeight - cameraPosition.y + cloudRoom * CLOUD_THICKNESS + 18.0; }

/** Density at a point, 0..1; detail 2 has the fine wisps, 1 only a smooth outline, 0 is for far away. heightIn receives the height inside the cloud, 0..1. */
float cloudDensity(vec3 p, int detail, out vec4 m, out float heightIn) {
    heightIn = 0.0;
    m = cloudMap(p.xz);
    if (m.x < -0.30) return 0.0;
    vec3 q = vec3(clPattern.x + p.x, p.y + cameraPosition.y, clPattern.y + p.z);
    // The map gives banks of clouds; noise bends their outline, differently at every height.
    vec2 bend = vec2(textureLod(cloudNoise, q / 460.0, 0.0).r, textureLod(cloudNoise, q.zxy / 460.0 + 0.37, 0.0).r) - 0.5;
    m = detail == 0 ? cloudMap(p.xz + bend * 48.0) : cloudMapSmooth(p.xz + bend * 48.0);
    // A rain cloud fills all of its place on the map; fair ones are ragged at the edge.
    float rainy = smoothstep(0.02, 0.30, m.z);
    float edge = m.x + 0.19 + 0.06 * rainy;
    if (edge <= 0.0) return 0.0;
    float core = sat(m.x * 2.4 + 0.25);
    // Closed decks and rain clouds are whole, fair-weather clouds are tufts.
    float whole = max(smoothstep(0.25, 0.80, m.x), rainy * smoothstep(-0.15, 0.12, m.x));
    float h = (p.y - cloudBase(m) - (bend.x + bend.y) * 16.0) / cloudThickness(m, core);
    heightIn = sat(h);
    if (h <= 0.0 || h >= 1.0) return 0.0;

    // Flat below, rounded on top; thin cover stays low.
    float body = sat(edge * mix(1.9, 2.6, rainy)) * smoothstep(0.0, 0.10, h) * (1.0 - h * h * mix(0.95, 0.60, core));
    float billow = textureLod(cloudNoise, (q + vec3(0.0, -frameTimeCounter * 0.35, 0.0)) / 150.0, 0.0).r;
    float eaten = (1.0 - billow) * mix(0.82, 0.40, whole);
    float density = sat((body - eaten) / (1.0 - eaten));
    if (density <= 0.0) return 0.0;
    if (detail == 2) {
        float fine = textureLod(cloudNoise, (q + vec3(frameTimeCounter * 0.5, -frameTimeCounter * 0.8, 0.0)) / 46.0, 0.0).g * 0.62
                + textureLod(cloudNoise, (q.zxy - vec3(0.0, frameTimeCounter, 0.0)) / 19.0, 0.0).g * 0.38;
        float wisps = mix(fine, 1.0 - fine, sat(h * 3.5)) * 0.62 * (1.0 - density * 0.85);
        density = sat((density - wisps) / (1.0 - wisps));
    }
    return sqrt(density) * mix(0.6, 1.0, h) * (1.0 + 0.6 * m.z + 0.8 * m.w);
}

const float CLOUD_SIGMA = 0.10;

/** Share of direct light that reaches a place below the clouds. */
float cloudShadow(vec3 p, vec3 light) {
#ifdef CLOUD_SHADOWS
#endif
#if defined CLOUDS && defined CLOUD_SHADOWS
    float rise = clCloudHeight + 12.0 - cameraPosition.y - p.y;
    if (rise < 0.0) return 1.0;
    vec4 m = cloudMapSmooth(p.xz + light.xz / max(light.y, 0.12) * rise);
    float core = sat(m.x * 2.4 + 0.25);
    float column = sqr(linstep(-0.24, 0.70, m.x)) * cloudThickness(m, core) * (1.0 + m.z);
    return mix(exp(-column * CLOUD_SIGMA * 0.75), 1.0, 0.015);
#else
    return 1.0 - 0.9 * clRain;
#endif
}

/** Light of the sun inside a cloud: straight light, plus two weaker, softer orders of scattered light. */
vec3 cloudScatter(float depth, float c, vec3 direct) {
    float forward = mix(phaseHG(c, 0.78), phaseHG(c, -0.22), 0.38);
    float soft = mix(phaseHG(c, 0.38), phaseHG(c, -0.12), 0.45);
    return direct * (exp(-depth) * forward + 0.50 * exp(-depth * 0.35) * soft + 0.26 * exp(-depth * 0.17) * 0.0796) * 3.2;
}

/**
 * Marches the clouds along a ray. Returns light and, in w, how much of what is behind shows through;
 * distance receives how far away the cloud is.
 */
vec4 marchClouds(vec3 origin, vec3 dir, float maxDistance, int steps, float offset, vec3 light, vec3 direct,
                 vec3 ambientUp, vec3 ambientDown, vec3 haze, out float cloudDistance) {
    cloudDistance = 1e5;
    float low = clCloudHeight - 16.0 - cameraPosition.y - origin.y, high = cloudTopMax() - origin.y;
    if (abs(dir.y) < 1e-4) dir.y = 1e-4;
    float a = low / dir.y, b = high / dir.y;
    float from = max(min(a, b), 0.0), to = min(max(a, b), maxDistance);
    const float RANGE = 3600.0;
    to = min(to, RANGE);
    if (from >= to) return vec4(0.0, 0.0, 0.0, 1.0);
    to = min(to, from + 700.0);

    float stepLength = (to - from) / float(steps);
    float c = dot(dir, light);
    vec3 sum = vec3(0.0);
    float through = 1.0, weight = 0.0, distanceSum = 0.0;
    float bolt = lightningBoltPosition.w;
    for (int i = 0; i < steps; i++) {
        float t = from + (float(i) + offset) * stepLength;
        vec3 p = origin + dir * t;
        vec4 m;
        float h;
        float density = cloudDensity(p, t > 1600.0 ? 0 : 2, m, h);
        if (density <= 0.002) continue;

        // Towards the sun in growing steps.
        float depth = 0.0, s = 5.0, walked = 0.0;
        for (int j = 0; j < 5; j++) {
            walked += s;
            vec4 lm;
            float lh;
            depth += cloudDensity(p + light * (walked - s * 0.5), j < 3 && t < 1200.0 ? 1 : 0, lm, lh) * s;
            s *= 1.9;
        }
        // What is left of the cloud above, straight from the map: a storm tower is far thicker than this walk.
        float rest = cloudThickness(m, sat(m.x * 2.4 + 0.25)) * (1.0 - h) / max(light.y, 0.2) - walked;
        depth = (depth + max(rest, 0.0) * 0.55 * smoothstep(0.0, 0.5, m.x)) * CLOUD_SIGMA;
        float sigma = density * CLOUD_SIGMA;
        vec3 glow = cloudScatter(depth, c, direct);
        // Light of the sky from above fades into the cloud, light of the ground comes from below.
        float above = cloudThickness(m, sat(m.x * 2.4 + 0.25)) * (1.0 - h) * CLOUD_SIGMA * 0.5;
        float gloom = 1.0 - 0.45 * m.z - 0.25 * m.w;
        // A closed deck is never evenly thick: darker and lighter folds on its underside.
        vec3 f = vec3(clPattern.x + p.x, frameTimeCounter * 0.6, clPattern.y + p.z);
        float folds = textureLod(cloudNoise, f / 330.0, 0.0).r * 0.65 + textureLod(cloudNoise, f.zyx / 120.0 + 0.4, 0.0).r * 0.35;
        gloom *= mix(1.0, 0.45 + 1.15 * folds, smoothstep(0.1, 0.6, m.x) * (1.0 - h));
        glow += (ambientUp * (0.20 + 0.80 * exp(-above * 0.5)) * mix(0.65, 1.0, h) + ambientDown * 0.25 * (1.0 - h)) * gloom;
        if (bolt > 0.5) {
            vec2 away = p.xz - lightningBoltPosition.xz;
            glow += vec3(0.75, 0.82, 1.0) * 26.0 * exp(-dot(away, away) / 9000.0);
        }
        float stepThrough = exp(-sigma * stepLength);
        float part = through * (1.0 - stepThrough);
        sum += glow * part;
        weight += part;
        distanceSum += t * part;
        through *= stepThrough;
        if (through < 0.015) { through = 0.0; break; }
    }
    if (weight <= 0.0) return vec4(0.0, 0.0, 0.0, 1.0);
    cloudDistance = distanceSum / weight;
    // Far clouds sink into the haze of the horizon.
    float clear = exp(-cloudDistance * 0.00070 * (0.5 + 0.5 * HAZE)) * (1.0 - smoothstep(RANGE * 0.6, RANGE * 0.95, cloudDistance));
    float cover = 1.0 - through;
    float seen = smoothstep(0.0, 0.25, clear);
    return vec4(mix(haze * cover, sum, clear) * seen, mix(1.0, through, seen));
}

/** Thin ice clouds far above, only as a texture on the sky. */
float cirrus(vec3 dir) {
#ifdef CIRRUS
    if (dir.y < 0.03) return 0.0;
    vec2 p = (clPattern * 0.6 + dir.xz / (dir.y + 0.08) * 1500.0) / 900.0;
    p = mat2(0.8, 0.6, -0.6, 0.8) * p;
    vec2 bend = vec2(noise2(p * 0.9), noise2(p * 0.9 + 31.0)) - 0.5;
    p += bend * 1.1;
    float sum = 0.0, amplitude = 0.5;
    vec2 q = p * vec2(0.45, 1.6);
    for (int i = 0; i < 5; i++) {
        sum += noise2(q) * amplitude;
        q = mat2(0.96, 0.28, -0.28, 0.96) * q * vec2(1.9, 2.3) + 7.3;
        amplitude *= 0.5;
    }
    float patches = smoothstep(0.42, 0.78, noise2(p * 0.23 + 11.0) + 0.25 * (clCover - 0.35));
    return smoothstep(0.42, 0.95, sum) * patches * smoothstep(0.03, 0.25, dir.y) * 0.65;
#else
    return 0.0;
#endif
}
