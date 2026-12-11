// Coloured light of lamps. Around the camera lies a volume of one cell per block: the shadow pass writes into it which
// blocks shine and which faces are closed (program/shadow.glsl), and light spreads through it from cell to cell, a few
// blocks every frame (program/lamps.glsl). The game still says how bright a place is; the volume says in which colour.
#if defined COLORED_LIGHT && defined IRIS_FEATURE_CUSTOM_IMAGES && defined IRIS_FEATURE_COMPUTE_SHADERS
#define LAMP_VOLUME
#if RAY_TRACING > 0 && defined IRIS_FEATURE_SSBO
#define RAY_TRACING_ON
#endif
#endif

#if COLORED_LIGHT_RANGE == 48
const ivec3 LAMP_SIZE = ivec3(96, 64, 96);
#elif COLORED_LIGHT_RANGE == 64
const ivec3 LAMP_SIZE = ivec3(128, 64, 128);
#elif COLORED_LIGHT_RANGE == 96
const ivec3 LAMP_SIZE = ivec3(192, 96, 192);
#else
const ivec3 LAMP_SIZE = ivec3(256, 128, 256);
#endif

/** Colour of the light of a block or an item, by the numbers of block.properties; below 0 where the pack does not know it. */
vec3 lampColor(int id) {
    if (id == 10022) return vec3(1.00, 0.30, 0.05);       // lava
    if (id < 10100 || id > 10149) return vec3(-1.0);
    if (id >= 10124 && id < 10140) {                      // candles: a flame seen through coloured wax
        const vec3 DYES[16] = vec3[16](
            vec3(1.00, 0.95, 0.88), vec3(1.00, 0.36, 0.04), vec3(0.90, 0.14, 0.80), vec3(0.12, 0.55, 1.00),
            vec3(1.00, 0.78, 0.06), vec3(0.36, 1.00, 0.06), vec3(1.00, 0.34, 0.55), vec3(0.55, 0.60, 0.66),
            vec3(0.78, 0.82, 0.86), vec3(0.03, 0.72, 0.80), vec3(0.46, 0.08, 1.00), vec3(0.06, 0.12, 1.00),
            vec3(0.66, 0.34, 0.12), vec3(0.20, 0.78, 0.04), vec3(1.00, 0.05, 0.04), vec3(0.50, 0.30, 0.42));
        return mix(vec3(1.00, 0.52, 0.24), DYES[id - 10124], 0.78);
    }
    switch (id) {
        case 10100: return vec3(1.00, 0.60, 0.26);        // glowstone, redstone lamp, copper bulb
        case 10101: return vec3(0.42, 0.80, 1.00);        // sea lantern
        case 10102: return vec3(1.00, 0.38, 0.10);        // shroomlight
        case 10103: return vec3(1.00, 0.74, 0.22);        // froglights
        case 10104: return vec3(0.38, 1.00, 0.36);
        case 10105: return vec3(1.00, 0.42, 0.90);
        case 10106: return vec3(0.55, 0.90, 1.00);        // beacon, conduit
        case 10107: return vec3(1.00, 0.84, 0.94);        // end rod
        case 10108: return vec3(0.55, 0.14, 1.00);        // respawn anchor
        case 10109: return vec3(0.66, 1.00, 0.50);        // weathered copper bulbs
        case 10120: return vec3(1.00, 0.52, 0.24);        // flames
        case 10121: return vec3(1.00, 0.08, 0.03);        // redstone
        case 10123: return vec3(1.00, 0.28, 0.05);        // magma
        case 10140: return vec3(0.06, 0.56, 1.00);        // soul fire
        case 10141: return vec3(0.50, 0.08, 1.00);        // nether portal, crying obsidian
        case 10142: return vec3(0.64, 0.34, 1.00);        // amethyst
        case 10143: return vec3(0.40, 0.86, 0.60);        // glow lichen, sea pickles
        case 10144: return vec3(1.00, 0.60, 0.14);        // glow berries
        case 10145: return vec3(0.03, 0.62, 0.74);        // sculk
        case 10146: return vec3(0.70, 0.22, 1.00);        // enchanting table
        case 10147: return vec3(0.18, 0.95, 0.60);        // ender chest, end portal
    }
    return vec3(1.00, 0.52, 0.24);
}

#if defined LAMP_VOLUME && defined FSH
uniform sampler3D lampFieldSampler;

/** Light at a place, and in w how far inside the volume it is. */
vec4 lampField(vec3 world) {
    vec3 at = (world + fract(cameraPosition)) / vec3(LAMP_SIZE) + 0.5;
    vec3 edge = abs(at - 0.5) * 2.0;
    float inside = 1.0 - smoothstep(0.80, 0.97, max(edge.x, max(edge.y, edge.z)));
    if (inside <= 0.0) return vec4(0.0);
    return vec4(textureLod(lampFieldSampler, at, 0.0).rgb, inside);
}
#endif

/** Brightness of lamp light from the light level of the game. */
float lampStrength(float level) {
    float x = sat(level);
    float d = 14.0 * (1.0 - x) + 0.5;
    return (x * x * x * 0.85 + 3.6 / (1.2 + d * d) * x) * BLOCK_LIGHT;
}
vec3 lampWarm(float level) { return max(mix(vec3(1.0), vec3(1.0, 0.56, 0.24), min(BLOCK_LIGHT_WARMTH, 1.5) * (0.85 - 0.25 * sat(level))), 0.0); }
/** The same for one lamp on its own: its strength one block away, and how far it reaches. */
float lampPower(float level) { return 5.0 * sqr(level / 15.0) * BLOCK_LIGHT; }
float lampReach(float level) { return 2.0 + 1.3 * level; }
/** Blue light looks darker than yellow of the same strength; this evens out a part of it. */
vec3 lampEven(vec3 hue) { return mix(vec3(1.0), hue, COLORED_LIGHT_STRENGTH) / mix(1.0, luma(hue) / 0.60, 0.55); }

/** Lamp light on a surface: level is the block light of the game, normal may be 0. */
vec3 lampLight(vec3 world, vec3 normal, float level) {
    vec3 warm = lampWarm(level);
#if defined LAMP_VOLUME && defined FSH
    if (level > 0.0) {
        vec4 f = lampField(world + normal * 0.55);
        float most = max(f.r, max(f.g, f.b));
        float known = f.w * smoothstep(0.0, 2e-5, most);
        if (known > 0.0) {
            vec3 hue = lampEven(f.rgb / most);
            // Near a lamp the colour field itself adds a little: two lamps side by side are brighter than one.
            return mix(warm, hue, known) * lampStrength(level) + lampEven(vec3(1.0)) * f.rgb * 0.25 * f.w * BLOCK_LIGHT;
        }
    }
#endif
    return warm * lampStrength(level);
}

vec3 handLamp(float level, int id, float d) {
    if (level <= 0.0) return vec3(0.0);
    float x = sat(level / 15.0 - d / 16.0);
    vec3 hue = lampColor(id);
#ifdef COLORED_LIGHT
    return (hue.r < 0.0 ? lampWarm(x) : lampEven(hue)) * lampStrength(x);
#else
    return lampWarm(x) * lampStrength(x);
#endif
}
vec3 handLight(vec3 world, vec3 normal) {
#ifdef HAND_LIGHT
    if (max(heldBlockLightValue, heldBlockLightValue2) <= 0) return vec3(0.0);
    float d = length(world);
    vec3 light = max(handLamp(float(heldBlockLightValue), heldItemId, d), handLamp(float(heldBlockLightValue2), heldItemId2, d));
    return light * (0.5 + 0.5 * sat(dot(normal, -world / max(d, 0.1))));
#else
    return vec3(0.0);
#endif
}
