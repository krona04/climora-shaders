// Water: its waves, what it swallows, and how waves gather sunlight on the bottom.
#ifndef WATER_LIB
#define WATER_LIB
// Lost per block on the way through: red first, blue last. What is left over scatters back as a dark blue-green.
const vec3 WATER_ABSORB = vec3(0.340, 0.104, 0.050);
const vec3 WATER_SCATTER = vec3(0.0065, 0.0300, 0.0400);
const float WATER_INDEX = 1.333;

// Waves are many rounded trains one over the other, each shorter and steeper-sided than the last. They run as real ones do:
// long ones faster. The wind says how steep the water is (after Cox and Munk), which way the high ones run and how high the long ones are.
struct Waves {
    vec2 slope;
    vec3 curve;      // second derivatives: xx, zz, xz
    float lost;      // slope of waves too small to be drawn at this distance, squared
};

/** width is the size of a pixel on the water, in blocks; calm 0..1 is how open it lies to the wind. */
Waves waves(vec2 p, float width, float calm, int count) {
    Waves w = Waves(vec2(0.0), vec3(0.0), 0.0);
    float speed = length(clWind);
    vec2 along = speed > 0.1 ? clWind / speed : vec2(1.0, 0.0);
    // Gusts darken the water in patches that wander with the wind.
    float gust = noise2((p - clBlown * 0.8) / 37.0) * 0.7 + noise2((p - clBlown * 0.8) / 13.0 + 5.3) * 0.3;
    float steep = (0.0020 + 0.0026 * speed * calm * (0.35 + 1.3 * gust)) * WATER_WAVES * WATER_WAVES;
    steep = min(steep, 0.085);
    float grow = sat(speed * calm / 16.0);
    float share = sqrt(steep / (12.0 * 0.108));
    // Wind changes the amplitude of each train. Its phase evolves continuously with time.
    float k = TAU / 12.0;
    float full = 0.0, kept = 0.0;
    for (int i = 0; i < count; i++) {
        float r1 = fract(float(i) * 0.7548777 + 0.21), r2 = fract(float(i) * 0.5698403 + 0.67);
        float angle = float(i) * 2.39996 + 0.31 + (r1 - 0.5) * 0.9;
        vec2 d = vec2(cos(angle), sin(angle));
        float base = mix(1.28, 0.55, float(i) / 11.0) * mix(0.65, 1.35, r2) * (i < 3 ? mix(0.15, 1.0, grow) : 1.0);
        float align = mix(0.35, 1.0, sqr(dot(d, along) * 0.5 + 0.5));
        float each = share * base * align;
        full += base * base;
        kept += sqr(base * align);
        // Two oblique phase offsets bend neighboring crests by different amounts. Their gradients also bend the normals.
        vec2 across = vec2(-d.y, d.x);
        vec2 bendA = (across + d * (r1 - 0.25)) * (0.63 * k);
        vec2 bendB = (d - across * (r2 + 0.2)) * (0.39 * k);
        float travel = sqrt(9.81 * k) * frameTimeCounter * 0.85;
        vec2 bend = vec2(dot(p, bendA) - 0.18 * travel, dot(p, bendB) + 0.24 * travel) + vec2(r2, r1) * TAU;
        vec2 offset = sin(bend) * vec2(1.55, 0.95);
        vec2 gradient = cos(bend) * vec2(1.55, 0.95);
        float phase = dot(p, d) * k - travel + float(i) * 2.39 + offset.x + offset.y;
        vec2 phaseSlope = d + (gradient.x * bendA + gradient.y * bendB) / k;
        float sn = sin(phase), cs = cos(phase), e = exp(sn - 1.0);
        float seen = 1.0 - smoothstep(1.1, 3.2, width * k * max(1.0, length(phaseSlope)));
        // Compensate for the additional slope variance from the phase offsets.
        float amplitude = each * e * seen * 0.78;
        w.slope += phaseSlope * (amplitude * cs);
        vec3 phaseCurve = -(offset.x * vec3(bendA * bendA, bendA.x * bendA.y)
                          + offset.y * vec3(bendB * bendB, bendB.x * bendB.y)) / k;
        w.curve += amplitude * (vec3(phaseSlope * phaseSlope, phaseSlope.x * phaseSlope.y) * (k * (cs * cs - sn))
                              + phaseCurve * cs);
        w.lost += each * each * 0.108 * (1.0 - seen * seen);
        k *= 1.27 + 0.30 * r2;
    }
    // As steep in all as when every train ran with the wind.
    float lift = sqrt(full / max(kept, 1e-6));
    w.slope *= lift;
    w.curve *= lift;
    w.lost *= lift * lift;
    return w;
}
/** Rings of raindrops. */
vec2 rainRipples(vec2 p, float rain) {
    vec2 sum = vec2(0.0);
    if (rain <= 0.02) return sum;
    for (int i = 0; i < 2; i++) {
        vec2 q = p * (2.2 + float(i) * 1.1) + float(i) * 7.7;
        vec2 cell = floor(q), f = fract(q) - 0.5;
        float seed = hash12(cell + float(i) * 31.0);
        float t = frameTimeCounter * 1.4 + seed * 10.0;
        float life = fract(t);
        vec2 centre = vec2(hash12(cell + floor(t) * 3.1), hash12(cell.yx + floor(t) * 5.7)) * 0.4 - 0.2;
        vec2 d = f - centre;
        float r = length(d);
        float ring = sin((r - life * 0.45) * 42.0) * smoothstep(0.09, 0.0, abs(r - life * 0.45)) * (1.0 - life);
        sum += d / max(r, 0.02) * ring * step(hash12(cell + floor(t) * 1.7), rain);
    }
    return sum * 0.28;
}

/** The normal of the surface, and in lost how rough it is below what can be drawn. */
vec3 waterNormal(vec3 world, float distance, float facing, float rain, float calm, out float lost) {
    float width = distance * 1.4 / viewHeight / max(sqrt(facing), 0.12);
    Waves w = waves(world.xz, width, calm, 10);
    lost = w.lost + 0.00008 + rain * 0.004 * smoothstep(8.0, 40.0, distance);
    vec2 slope = w.slope + rainRipples(world.xz, rain) * exp(-distance * 0.05);
    return normalize(vec3(-slope.x, 1.0, -slope.y));
}
/**
 * Sunlight on the bottom: every wave is a lens. Where the rays of a patch of surface come closer together it is brighter by as
 * much as the patch has shrunk. surface is the place the light came in, depth its way down from there.
 */
vec3 caustics(vec2 surface, float depth, float calm) {
    // The sun is no point: the deeper, the wider every edge.
    Waves w = waves(surface, 0.05 + depth * 0.016, calm, 9);
    vec3 light;
    for (int i = 0; i < 3; i++) {
        float bend = depth * (0.245 + 0.006 * float(i)) * 1.25;
        float area = (1.0 - bend * w.curve.x) * (1.0 - bend * w.curve.y) - sqr(bend * w.curve.z);
        light[i] = 1.0 / (abs(area) + 0.30);
    }
    return mix(vec3(1.0), min(light, 3.0) * 1.08, exp(-depth * 0.05));
}
#endif
