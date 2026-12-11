// The weather of the Climora mod, from the textures it shares (docs/SHADERS.md of the mod describes them).
// Without the mod, or where it is inactive, the same functions give a sky made from the vanilla rain strength.
uniform sampler2D climoraClouds;
uniform sampler2D climoraWeather;
uniform sampler2D climoraState;
uniform sampler3D cloudNoise;

const float CLOUD_MAP_SIZE = 6144.0;
const float WEATHER_MAP_SIZE = 2048.0;
const float PATTERN_PERIOD = 12288.0;

bool clOn;
vec2 clCloudUv, clWeatherUv;
vec2 clPattern;       // camera in the drifting cloud pattern, blocks
float clRain, clThunder, clGrey;
vec2 clWind;          // wind at the camera, m/s
vec2 clBlown;         // how far the wind has blown, blocks
float clCloudHeight;  // underside of the clouds, block height
float clTemperature;  // at the camera, °C
float clCover, clPrecip, clHail, clGround;

vec4 clBytes(int i) { return floor(texelFetch(climoraState, ivec2(i, 0), 0) * 255.0 + 0.5); }
float cl32(int i) { return dot(clBytes(i), vec4(1.0 / 256.0, 1.0 / 65536.0, 1.0 / 16777216.0, 1.0 / 4294967296.0)); }
vec2 cl16(int i) { vec4 b = clBytes(i); return vec2(b.x * 256.0 + b.y, b.z * 256.0 + b.w) / 65535.0; }

/** Call first: fills the variables above. */
void loadWeather() {
    clOn = clBytes(0) == vec4(67.0, 76.0, 73.0, 77.0) && textureSize(climoraState, 0).x == 16;
    if (clOn) {
        clCloudUv = vec2(cl32(2), cl32(3));
        clWeatherUv = vec2(cl32(4), cl32(5));
        clPattern = vec2(cl32(6), cl32(7)) * PATTERN_PERIOD;
        vec2 p = cl16(8);
        clRain = p.x;
        clThunder = p.y;
        clGrey = cl16(9).x;
        clWind = (cl16(10) - 0.5) * 128.0;
        p = cl16(11);
        clCloudHeight = p.x * 1024.0;
        clTemperature = (p.y - 0.5) * 128.0;
        clBlown = vec2(cl32(12), cl32(13)) * 4096.0;
        p = cl16(14);
        clCover = p.x;
        clPrecip = p.y;
        p = cl16(15);
        clHail = p.x;
        clGround = p.y * 512.0 - 64.0;
    } else {
        clRain = rainStrength;
        clThunder = 0.0;
        clGrey = rainStrength;
        clWind = vec2(3.0, 1.6) * (1.0 + 2.0 * rainStrength);
        clBlown = vec2(3.0, 1.6) * frameTimeCounter;
        clPattern = cameraPosition.xz - vec2(1.2, 0.5) * frameTimeCounter;
        clCloudHeight = 192.0;
        clTemperature = 15.0;
        clCover = mix(0.42, 1.0, rainStrength);
        clPrecip = rainStrength * 0.6;
        clHail = 0.0;
        clGround = 64.0;
    }
    if (clCloudHeight < 1.0) clCloudHeight = 192.0;
}

/** Clouds over a place: x cover minus pattern (-1..1, a cloud where it is above 0), y height of the top, z rain, w storm. */
vec4 cloudMap(vec2 offset) {
    if (clOn) {
        vec4 m = textureLod(climoraClouds, clCloudUv + offset / CLOUD_MAP_SIZE, 0.0);
        return vec4(m.x * 2.0 - 1.0, m.yzw);
    }
    vec2 p = (clPattern + offset) / 1400.0;
    float n = textureLod(cloudNoise, vec3(p, 0.37), 0.0).r * 0.62 + textureLod(cloudNoise, vec3(p * 2.7, 0.71), 0.0).r * 0.38;
    float shape = textureLod(cloudNoise, vec3(p * 0.8, 0.13), 0.0).g;
    return vec4(clCover - (1.0 - n) * 1.05, shape, clPrecip, 0.0);
}

/** The same without creases between the texels of the map (a B-spline in four reads), for clouds seen up close. */
vec4 cloudMapSmooth(vec2 offset) {
    if (!clOn) return cloudMap(offset);
    vec2 p = (clCloudUv + offset / CLOUD_MAP_SIZE) * 256.0 - 0.5;
    vec2 f = fract(p), i = p - f;
    vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0, w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 w3 = f * f * f / 6.0, w2 = 1.0 - w0 - w1 - w3;
    vec2 g0 = w0 + w1, g1 = w2 + w3;
    vec4 at = (i.xxyy + vec4(-0.5, 1.5, -0.5, 1.5) + vec4(w1 / g0, w3 / g1).xzyw) / 256.0;
    vec4 m = (textureLod(climoraClouds, at.xz, 0.0) * g0.x + textureLod(climoraClouds, at.yz, 0.0) * g1.x) * g0.y
            + (textureLod(climoraClouds, at.xw, 0.0) * g0.x + textureLod(climoraClouds, at.yw, 0.0) * g1.x) * g1.y;
    return vec4(m.x * 2.0 - 1.0, m.yzw);
}

/** Near the ground: x radiation fog, y temperature °C, z terrain height, w hail. */
vec4 groundWeather(vec2 offset) {
    if (clOn) {
        vec4 m = textureLod(climoraWeather, clWeatherUv + offset / WEATHER_MAP_SIZE, 0.0);
        return vec4(m.x, (m.y - 0.5) * 64.0, m.z * 512.0 - 64.0, m.w);
    }
    return vec4(0.0, 15.0, 64.0, 0.0);
}

/** How closed the sky is over a place, 0..1, from the pattern itself. */
float skyCover(vec4 map) { return smoothstep(-0.15, 0.35, map.x); }
