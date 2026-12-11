// Light for everything opaque, and the sky behind it.
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"
#include "/lib/light.glsl"
#include "/lib/sun.glsl"
#ifdef VSH
out vec2 uv;
void main() {
    uv = gl_MultiTexCoord0.xy;
    loadWeather();
    loadLight();
    gl_Position = ftransform();
}
#endif
#ifdef FSH
#include "/lib/water.glsl"
#include "/lib/trace.glsl"
#include "/lib/voxels.glsl"
#ifdef RAY_TRACING_ON
uniform sampler2D colortex9, colortex10, colortex13;
#endif
uniform sampler2D colortex0, colortex1, colortex2, colortex3, colortex6, colortex7;
uniform sampler2D depthtex0;
in vec2 uv;
/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;

float stars(vec3 d) {
    // The stars turn with the sun.
    vec3 axis = normalize(vec3(0.0, sin(radians(sunPathRotation)), cos(radians(sunPathRotation))));
    float angle = -atan(vSun.y, vSun.x);
    float c = cos(angle), s = sin(angle);
    vec3 p = (d * c + cross(axis, d) * s + axis * dot(axis, d) * (1.0 - c)) * 170.0;
    vec3 cell = floor(p);
    float h = hash13(cell);
    if (h < 0.9962) return 0.0;
    vec3 centre = vec3(hash13(cell + 3.1), hash13(cell + 7.7), hash13(cell + 13.3)) * 0.5 + 0.25;
    float r = length(p - cell - centre);
    float size = (h - 0.9962) / 0.0038;
    float twinkle = 0.75 + 0.25 * sin(frameTimeCounter * (2.0 + 4.0 * hash13(cell + 1.0)) + h * 900.0);
    return smoothstep(0.32, 0.0, r) * (0.15 + size * size * 1.3) * twinkle;
}

vec3 drawSky(vec3 d) {
#if defined WORLD_NETHER
    return hazeColor(d);
#elif defined WORLD_END
    // Turned against the axes of the noise, and bent by itself: threads of gas rather than blots.
    const mat3 TURN = mat3(0.36, 0.48, -0.80, -0.80, 0.60, 0.0, 0.48, 0.64, 0.60);
    vec3 q = TURN * d * 0.42 + frameTimeCounter * 0.0003;
    q += (vec3(softNoise(cloudNoise, q * 0.7, 0), softNoise(cloudNoise, q.yzx * 0.7 + 0.3, 0), softNoise(cloudNoise, q.zxy * 0.7 + 0.6, 0)) - 0.5) * 0.42;
    float n = 0.0, a = 0.5;
    vec3 r = q;
    for (int i = 0; i < 4; i++) {
        n += softNoise(cloudNoise, r, 0) * a;
        r = TURN * r * 2.1 + 0.17;
        a *= 0.5;
    }
    float m = softNoise(cloudNoise, TURN * q * 0.5 + 0.37, 0);
    vec3 nebula = mix(vec3(0.060, 0.014, 0.095), vec3(0.010, 0.042, 0.078), smoothstep(0.35, 0.65, m)) * pow(sat(n * 2.1 - 0.62), 2.2) * 1.3;
    return vec3(0.0055, 0.0035, 0.0095) + nebula + stars(d) * vec3(0.9, 0.8, 1.0) * 0.30 + stars(d.zxy) * vec3(0.8, 0.9, 1.0) * 0.22;
#else
    vec3 sky = clearSky(d);
    vec3 air = transmittance(max(d.y, 0.0));
    float night = smoothstep(0.02, -0.16, vSun.y);
    if (d.y > -0.02) {
        float c = dot(d, vSun);
        float disc = smoothstep(0.99962, 0.99975, c);
        float limb = sqrt(sat((c - 0.99962) / 0.00038)) * 0.5 + 0.5;
        sky += SUN_LIGHT * SUN_BRIGHTNESS * air * disc * limb * 42.0 * smoothstep(-0.012, 0.0, d.y);

        vec3 moon = -vSun;
        if (dot(d, moon) > 0.9990) {
            vec3 side = normalize(cross(moon, vec3(0.0, 0.0, 1.0))), up = cross(side, moon);
            vec2 q = vec2(dot(d, side), dot(d, up)) / 0.036;
            float r2 = dot(q, q);
            if (r2 < 1.0) {
                vec3 n = vec3(q, sqrt(1.0 - r2));
                float phase = float(moonPhase) / 8.0 * TAU;
                float lit = smoothstep(-0.06, 0.16, dot(n, vec3(sin(phase), 0.0, cos(phase))));
                float seas = textureLod(cloudNoise, vec3(q * 0.21 + 0.4, 0.3), 0.0).r * 0.6 + textureLod(cloudNoise, vec3(q * 0.6, 0.8), 0.0).g * 0.4;
                sky = mix(sky, sky * 0.35, smoothstep(1.0, 0.97, r2) * (0.3 + 0.7 * night));
                sky += vec3(0.95, 0.97, 1.0) * air * lit * (0.45 + 0.65 * smoothstep(0.25, 0.7, seas)) * smoothstep(1.0, 0.95, r2) * mix(0.35, 0.75, night);
            }
        }
        if (night > 0.0 && STARS > 0.0) {
            float milky = pow(sat(1.0 - abs(dot(d, normalize(vec3(0.5, 0.35, 0.8)))) * 2.4), 2.0) * textureLod(cloudNoise, d * 0.7, 0.0).r;
            sky += (stars(d) * vec3(0.9, 0.95, 1.0) * 0.55 + milky * vec3(0.010, 0.011, 0.016)) * STARS * night * air * smoothstep(0.0, 0.15, d.y);
        }
    }
    float wisps = cirrus(d);
    if (wisps > 0.0) {
        float c = dot(d, vLight);
        vec3 lit = vDirect * (phaseHG(c, 0.65) * 0.5 + 0.075) * 1.1 + vAverage * 0.55;
        sky = mix(sky, lit, wisps);
    }
    // Where the sky is closed the horizon is grey too, not blue below the last cloud.
    float low = exp(-max(d.y, 0.0) * 11.0);
    vec3 haze = hazeColor(d);
    return d.y < 0.0 ? farLand(d, haze) : mix(sky, haze, low);
#endif
}

#ifdef RAY_TRACING_ON
/** Traced light on this pixel, and in w how much it counts. */
vec4 tracedLight(vec3 world, vec3 n, vec3 flat_, bool thin) {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec4 light = vec4(0.0);
    vec2 color = vec2(0.0);
    float total = 0.0;
#if RAY_TRACING == 1
    ivec2 size = textureSize(colortex9, 0);
    vec2 at = (gl_FragCoord.xy - 0.5) * 0.5;
    ivec2 base = ivec2(floor(at));
    float distance = length(world), flatness = 1.0 / (0.03 + distance * 0.004);
    for (int i = 0; i < 4; i++) {
        ivec2 p = min(base + ivec2(i & 1, i >> 1), size - 1);
        vec4 place = texelFetch(colortex13, p, 0);
        if (place.x < 0.5) continue;
        vec2 w2 = 1.0 - abs(at - vec2(p));
        vec3 q = normalize(worldDir(toView(fullUv(p), 0.5))) * place.y;
        float w = (max(w2.x, 0.0) * max(w2.y, 0.0) + 0.02) * (exp(-abs(dot(q - world, flat_)) * flatness) * pow(sat(dot(flat_, decodeNormal(place.zw))), 8.0) + 1e-4);
        light += texelFetch(colortex9, p, 0) * w;
        color += texelFetch(colortex10, p, 0).xy * w;
        total += w;
    }
    if (total <= 0.0) return vec4(0.0);
    light /= total;
    color /= total;
#else
    if (texelFetch(colortex13, pixel, 0).x < 0.5) return vec4(0.0);
    light = texelFetch(colortex9, pixel, 0);
    color = texelFetch(colortex10, pixel, 0).xy;
#endif
    // The relief of a texture turns towards or away from where the light comes from.
    float relief = 1.0;
    if (!thin && light.w > 1e-6) {
        vec3 d = light.xyz / light.w;
        float a = 0.35;
        relief = clamp((a + max(dot(n, d), 0.0)) / (a + max(dot(flat_, d), 0.0)), 0.4, 1.8);
    }
    return vec4(max(fromYcc(vec3(light.w, color)), 0.0) * relief, volumeShare(world));
}
#endif

float occlusion(vec3 view, vec3 n, float offset, float radius) {
#ifdef AMBIENT_OCCLUSION
    // How high does the horizon rise around this point? Two slices through the screen, different ones every frame.
    const int SLICES = 2, STEPS = 4;
    float size = min(radius * gbufferProjection[1][1] * 0.5 / max(-view.z, 0.3), 0.22);
    float sum = 0.0;
    vec3 v = normalize(-view);
    for (int s = 0; s < SLICES; s++) {
        float a = (float(s) + offset) * PI / float(SLICES);
        vec2 dir = vec2(cos(a), sin(a));
        vec3 axis = normalize(cross(vec3(dir, 0.0), v));
        vec3 projected = n - axis * dot(n, axis);
        float len = max(length(projected), 1e-3);
        vec3 tangent = cross(v, axis);
        float gamma = sign(dot(projected, tangent)) * acos(clamp(dot(projected, v) / len, -1.0, 1.0));
        vec2 horizon = vec2(-1.0);
        for (int side = 0; side < 2; side++) {
            float best = -1.0;
            for (int i = 0; i < STEPS; i++) {
                float t = sqr((float(i) + fract(offset * 7.3 + 0.5 * float(side))) / float(STEPS)) * size + 1.5 / viewHeight;
                vec2 p = uv + dir * (side == 0 ? -1.0 : 1.0) * t * vec2(viewHeight / viewWidth, 1.0);
                if (any(greaterThan(abs(p - 0.5), vec2(0.5)))) break;
                vec3 q = toView(p, textureLod(depthtex0, p, 0.0).r) - view;
                float d = length(q);
                best = max(best, mix(dot(q, v) / max(d, 1e-4), -1.0, smoothstep(radius * 0.4, radius, d)));
            }
            if (side == 0) horizon.x = best; else horizon.y = best;
        }
        // Angles of the two horizons from the line of sight, held inside the half space of the surface.
        float h0 = gamma + max(-acos(clamp(horizon.x, -1.0, 1.0)) - gamma, -1.5708);
        float h1 = gamma + min(acos(clamp(horizon.y, -1.0, 1.0)) - gamma, 1.5708);
        sum += len * 0.25 * (-cos(2.0 * h0 - gamma) + cos(gamma) + 2.0 * h0 * sin(gamma) - cos(2.0 * h1 - gamma) + cos(gamma) + 2.0 * h1 * sin(gamma));
    }
    return pow(sat(sum / float(SLICES)), AO_STRENGTH);
#else
    return 1.0;
#endif
}

void main() {
    loadWeather();
    float depth = textureLod(depthtex0, uv, 0.0).r;
    vec4 material = textureLod(colortex3, uv, 0.0);
    outMaterial = material;
    float offset = dither(gl_FragCoord.xy);
    vec4 clouds = textureLod(colortex6, uv, 0.0);
    float cloudAt = textureLod(colortex7, uv, 0.0).r;

    if (depth >= 1.0) {
        vec3 sky = drawSky(normalize(worldDir(toView(uv, 1.0))));
        sky = sky * clouds.a + clouds.rgb;
        // A bolt lights the whole sky for a moment.
        sky += vec3(0.55, 0.62, 0.8) * flash() * (0.25 + 0.5 * clCover);
        outColor = vec4(sky, 1.0);
        outMaterial = vec4(0.0, 0.0, 0.0, float(MAT_DONE) / 255.0);
        return;
    }
    int id = int(material.a * 255.0 + 0.5);
    if (id == MAT_DONE) {
        outColor = vec4(textureLod(colortex0, uv, 0.0).rgb, 1.0);
        return;
    }

    bool hand = depth < 0.56;
    vec3 view = toView(uv, hand ? (depth * 2.0 - 1.0) / 0.125 * 0.5 + 0.5 : depth);
    vec3 world = toWorld(view);
    vec3 v = -normalize(world - eyeOffset());
    vec4 g = textureLod(colortex1, uv, 0.0);
    vec4 nl = textureLod(colortex2, uv, 0.0);
    vec3 n = decodeNormal(nl.xy);
    vec2 lm = nl.zw;
#if defined WORLD_NETHER || defined WORLD_END
    lm.y = 1.0;
#endif
    // Under water the sky light of the game drops a level with every block, in steps along the blocks: take back
    // what the water above took and let the water itself dim the light, smoothly with its depth.
    float deep = hand ? 0.0 : waterAbove(world, vLight) * max(vLight.y, 0.25);
    vec3 waterLoss = vec3(1.0);
    if (deep > 0.0) {
        lm.y = min(1.0, max(lm.y, nl.w + deep / 15.0));
        waterLoss = exp(-WATER_ABSORB / WATER_CLARITY * deep * 1.15);
    }
    vec3 albedo = toLinear(g.rgb);
    float smoothness = material.r, metal = material.g, emission = material.b;
    vec4 map = cloudMap(world.xz);
    vec4 ground = groundWeather(world.xz);
    vec3 absolute = world + cameraPosition;

#ifdef WET_SURFACES
#endif
#if defined WET_SURFACES && !defined WORLD_NETHER && !defined WORLD_END
    // Wet by the rain that falls here, not by rain somewhere in the world.
    if (!hand && id != MAT_PLANT) {
        float rain = max(smoothstep(0.04, 0.35, map.z), wetness * exp(-length(world.xz) * 0.006));
        float open = smoothstep(0.88, 0.97, lm.y);
        float mild = smoothstep(0.0, 2.0, ground.y - max(absolute.y - ground.z, 0.0) * 0.03);
        float wet = rain * open * mild * (0.45 + 0.55 * smoothstep(-0.2, 0.6, n.y));
        if (wet > 0.0) {
            float pools = smoothstep(0.80 - 0.30 * PUDDLES * rain, 0.92 - 0.25 * PUDDLES * rain, noise2(absolute.xz * 0.23) * 0.65 + noise2(absolute.xz * 0.71) * 0.35)
                    * smoothstep(0.93, 0.995, n.y) * sat(PUDDLES) * (id == MAT_LEAVES ? 0.0 : 1.0);
            albedo *= mix(1.0, 0.62, wet * (metal > 0.9 ? 0.0 : 1.0));
            smoothness = max(smoothness, mix(0.45, 0.965, pools) * wet);
            if (pools > 0.0) {
                vec2 ring = rainRipples(absolute.xz, smoothstep(0.04, 0.6, map.z)) * exp(-length(world) * 0.06);
                n = normalize(mix(n, vec3(-ring.x, 1.0, -ring.y), pools * wet));
            }
            outMaterial.r = smoothness;
        }
    }
#endif

    bool thin = id == MAT_LEAVES || id == MAT_PLANT;
    vec4 traced = vec4(0.0);
#ifdef RAY_TRACING_ON
    if (!hand) traced = tracedLight(world, n, id == MAT_PLANT ? vec3(0.0, 1.0, 0.0) : flatNormal(n), id == MAT_PLANT);
#endif
    // Rays know blocks, not what is smaller; near corners and things the picture itself still tells.
    float ao = hand ? 1.0 : occlusion(view, normalize(mat3(gbufferModelView) * n), offset, mix(1.6, 0.55, traced.w));
    float fine = mix(ao, 1.0, 0.25);
    ao *= mix(g.a, 1.0, 0.35);
    float sky = lm.y * lm.y * (0.25 + 0.75 * lm.y);
    vec3 ambient = ambientAt(map);
    // Surfaces facing up see the sky; those facing down only what the ground gives back.
    vec3 bounce = (vDirect / PI * sat(vLight.y) * cloudShadow(world, vLight) + ambient) * vec3(0.17, 0.16, 0.13);
    vec3 light = mix(bounce, ambient, n.y * 0.5 + 0.5) * sky * ao * waterLoss;
    light += lampLight(world, n, lm.x) * mix(ao, 1.0, 0.3);
    light = mix(light, traced.rgb * fine * (id == MAT_PLANT ? mix(g.a, 1.0, 0.5) : 1.0), traced.w);
    light += handLight(world, n) * ao + caveLight() * ao;
    light += vec3(0.8, 0.87, 1.0) * flash() * sky * (0.6 + 0.4 * n.y) * 2.2;

    vec3 color = albedo * light;
#if !defined WORLD_NETHER
    if (luma(vDirect) > 0.0) {
        float facing = dot(n, vLight);
        vec3 shadow = vec3(0.0);
        if (facing > 0.0 || thin) {
#ifdef WORLD_END
            shadow = vec3(ao);
#else
            shadow = shadowLight(hand ? vec3(0.0) : world, hand ? vLight : thin ? vec3(0.0, 0.3, 0.0) : n, vLight, offset, thin);
            // Past the shadow map the sky light tells whether a place lies open.
            float past = smoothstep(shadowDistance * 0.8, shadowDistance * 0.97, length(world.xz));
            shadow *= mix(smoothstep(0.02, 0.25, lm.y), smoothstep(0.80, 0.95, lm.y), past);
            shadow *= cloudShadow(world, vLight);
#endif
        }
        vec3 direct = vDirect * shadow;
        color += albedo / PI * direct * sat(facing) * (metal > 0.9 ? 0.25 : 1.0);
        if (thin) {
            // Light shines through leaves, brightest when you look towards the sun.
            float through = 0.28 + 4.8 * phaseHG(-dot(v, vLight), 0.45);
            color += albedo * (0.7 + 0.6 * albedo) / PI * direct * through * (1.0 - 0.6 * sat(facing)) * mix(1.0, g.a, 0.6);
        }
        vec3 f = metal > 0.9 ? albedo : vec3(1.0);
        color += f * direct * ggx(n, v, vLight, 1.0 - smoothness, metal > 0.9 ? 1.0 : metal) * (thin ? 0.4 : 1.0);
    }
#endif
    color += albedo * emission * (2.0 + 5.0 * emission) * BLOCK_LIGHT;

    // Mountains reach into the clouds.
    if (!hand && cloudAt < length(world)) {
        color = mix(color, color * clouds.a + clouds.rgb, smoothstep(0.0, 40.0, length(world) - cloudAt));
    }
    outColor = vec4(max(color, 0.0), 1.0);
}
#endif
