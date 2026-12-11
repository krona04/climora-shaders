// The clear sky: sunlight scattered by air (Rayleigh), haze (Mie) and coloured by ozone.
const float PLANET = 6371e3, ATMOSPHERE = 6471e3;
const vec3 BETA_R = vec3(5.8e-6, 13.5e-6, 33.1e-6);
const float BETA_M = 4.5e-6;
const vec3 BETA_O = vec3(0.65e-6, 1.88e-6, 0.085e-6);
const float H_R = 8000.0, H_M = 1200.0;
const vec3 SUN_LIGHT = vec3(1.0, 0.975, 0.95) * 20.0;
const vec3 MOON_LIGHT = vec3(0.62, 0.78, 1.0) * 0.13;

// Air between a height and space towards an angle, relative to straight up (Chapman function, Schüler's form).
float airMass(float x, float mu) {
    float c = sqrt(1.5707963 * x);
    if (mu >= 0.0) return c / ((c - 1.0) * mu + 1.0);
    float s = sqrt(max(1.0 - mu * mu, 0.0)) * x;
    return min(2.0 * sqrt(1.5707963 * s) * exp(min(x - s, 40.0)) - c / (1.0 - (c - 1.0) * mu), 1e9);
}
vec3 opticalDepth(float height, float mu) {
    float r = PLANET + height;
    vec3 rayleigh = BETA_R * H_R * exp(-height / H_R) * min(airMass(r / H_R, mu), 1e5);
    float mie = BETA_M * 1.1 * H_M * exp(-height / H_M) * min(airMass(r / H_M, mu), 1e5);
    vec3 ozone = BETA_O * 15000.0 / sqrt(mu * mu + 0.012) * (mu < 0.0 ? 1.5 : 1.0);
    return rayleigh + mie + ozone;
}
vec3 transmittance(float mu) { return exp(-opticalDepth(10.0, mu)); }

float phaseR(float c) { return 0.0596831 * (1.0 + c * c); }
float phaseHG(float c, float g) { return 0.0795775 * (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * c, 1e-4), 1.5); }

vec3 scatterSky(vec3 dir, vec3 sun, vec3 light) {
    const int STEPS = 20;
    float r0 = PLANET + 60.0;
    float b = r0 * dir.y;
    float d = sqrt(b * b - r0 * r0 + ATMOSPHERE * ATMOSPHERE) - b;
    float ground = b * b - r0 * r0 + PLANET * PLANET;
    if (dir.y < 0.0 && ground > 0.0) d = min(d, -b - sqrt(ground));
    float c = dot(dir, sun);
    float pr = phaseR(c), pm = phaseHG(c, 0.76);
    vec3 sum = vec3(0.0), more = vec3(0.0), depth = vec3(0.0);
    float previous = 0.0;
    for (int i = 0; i < STEPS; i++) {
        float t = sqr((float(i) + 1.0) / float(STEPS)) * d;
        float dt = t - previous;
        vec3 p = vec3(0.0, r0, 0.0) + dir * (previous + dt * 0.5);
        previous = t;
        float r = length(p), h = max(r - PLANET, 0.0);
        float dr = exp(-h / H_R), dm = exp(-h / H_M);
        vec3 extinction = BETA_R * dr + BETA_M * 1.1 * dm;
        vec3 here = exp(-(depth + extinction * dt * 0.5));
        depth += extinction * dt;
        vec3 toSun = exp(-opticalDepth(h, dot(p / r, sun)));
        // The second sum stands for light scattered more than once: without it the horizon is dim and yellow at noon.
        sum += here * dt * toSun * (BETA_R * dr * pr + BETA_M * dm * pm);
        more += sqrt(here) * dt * (BETA_R * dr + BETA_M * dm) * vec3(0.026, 0.030, 0.040) * exp(-opticalDepth(h, max(dot(p / r, sun), -0.02) + 0.08) * 0.7);
    }
    return (sum + more * smoothstep(-0.28, 0.1, sun.y)) * light;
}

// The sky is computed once per frame into colortex4; more rows near the horizon, where it changes most.
vec2 skyUv(vec3 d) {
    float v = asin(clamp(d.y, -1.0, 1.0)) / 1.5707963;
    return vec2(clamp(atan(d.z, d.x) / TAU + 0.5, 0.002, 0.998), 0.5 + 0.5 * sign(v) * sqrt(abs(v)) * 0.98);
}
vec3 skyDirection(vec2 uv) {
    float v = (uv.y - 0.5) / 0.49;
    float e = clamp(sign(v) * v * v, -1.0, 1.0) * 1.5707963, a = (uv.x - 0.5) * TAU;
    return vec3(cos(e) * cos(a), sin(e), cos(e) * sin(a));
}

vec3 sunDirection() { return normalize(mat3(gbufferModelViewInverse) * sunPosition); }
vec3 lightDirection() { return normalize(mat3(gbufferModelViewInverse) * shadowLightPosition); }
float moonBrightness() { return 0.35 + 0.65 * abs(float(moonPhase) - 4.0) * 0.25; }

/** Light arriving from the sun, or from the moon once the sun is down, above the clouds. */
vec3 directLight() {
    vec3 sun = sunDirection();
    float fade = smoothstep(0.0, 0.09, abs(sun.y));
    vec3 light = sun.y > 0.0 ? SUN_LIGHT * SUN_BRIGHTNESS * transmittance(sun.y)
            : MOON_LIGHT * NIGHT_BRIGHTNESS * moonBrightness() * transmittance(-sun.y);
    return light * fade;
}
