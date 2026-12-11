// What lies between the eye and the world: water, reflections, haze, fog, shafts of rain and a rainbow.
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
#include "/lib/voxels.glsl"
#if defined LAMP_VOLUME && defined RT_REFLECTIONS && defined RAY_TRACING_ON
#define TRACE_MIRRORS
uniform sampler3D voxelLightSampler;
vec4 keptLight(ivec3 p) { return texelFetch(voxelLightSampler, p, 0); }
#include "/lib/hit.glsl"
#endif
uniform sampler2D colortex0, colortex1, colortex2, colortex3;
uniform sampler2D depthtex0, depthtex1;
in vec2 uv;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

float mirrorPath = 0.0;
#ifdef REFLECTIONS
/** Positive when the ray is behind visible opaque geometry. */
float reflectionDepthGap(vec3 viewPos, vec2 screenPos, bool overWater) {
    float z = textureLod(depthtex1, screenPos, 0.0).r;
    if (z >= 1.0 || z <= 0.56) return 0.0;
    // Rays reflected above water cannot hit geometry hidden under the surface.
    if (overWater && textureLod(depthtex0, screenPos, 0.0).r < z - 1e-6) return 0.0;
    return toView(screenPos, z).z - viewPos.z;
}
#endif

/** Reflection on the screen; w tells how far it can be trusted. */
vec4 traceScreen(vec3 origin, vec3 dir, float offset, bool overWater) {
#ifdef REFLECTIONS
    float stepLength = 0.35 + 0.02 * length(origin);
    float previous = 0.0;
    float travel = stepLength * mix(0.6, 1.0, offset);
    bool inFront = true;
    for (int i = 0; i < REFLECTION_STEPS; i++) {
        vec3 p = origin + dir * travel;
        if (p.z > -near) break;
        vec3 s = toScreen(p);
        if (any(greaterThan(abs(s.xy - 0.5), vec2(0.5))) || s.z >= 1.0) break;
        float gap = reflectionDepthGap(p, s.xy, overWater);
        if (inFront && gap > 0.0) {
            // Refine between the samples on either side of the crossing, keeping the UV of the back sample.
            float front = previous, back = travel;
            vec3 hitPos = p;
            vec2 hitUv = s.xy;
            float hitGap = gap;
            for (int j = 0; j < 7; j++) {
                float middle = (front + back) * 0.5;
                vec3 midPos = origin + dir * middle;
                vec2 midUv = toScreen(midPos).xy;
                bool onScreen = all(lessThanEqual(abs(midUv - 0.5), vec2(0.5)));
                float midGap = onScreen ? reflectionDepthGap(midPos, midUv, overWater) : 0.0;
                if (midGap > 0.0) {
                    back = middle;
                    hitPos = midPos;
                    hitUv = midUv;
                    hitGap = midGap;
                } else {
                    front = middle;
                }
            }
            // At a silhouette the ray can jump behind a foreground block without touching it.
            float pixelWidth = 2.0 * abs(hitPos.z) / (viewHeight * abs(gbufferProjection[1][1]));
            float tolerance = 0.035 + 2.0 * pixelWidth;
            vec2 edge = smoothstep(vec2(0.0), vec2(0.08), min(hitUv, 1.0 - hitUv));
            float confidence = (1.0 - smoothstep(tolerance * 0.5, tolerance, hitGap)) * edge.x * edge.y;
            if (confidence > 0.0) {
                mirrorPath = back;
                return vec4(textureLod(colortex0, hitUv, 0.0).rgb, confidence);
            }
        }
        inFront = gap <= 0.0;
        previous = travel;
        stepLength *= 1.32;
        travel += stepLength;
    }
#endif
    return vec4(0.0);
}

/** Share of light a water surface throws back (Fresnel, both polarisations); from below it is a full mirror at flat angles. */
float waterMirror(float c, bool under) {
    float eta = under ? WATER_INDEX : 1.0 / WATER_INDEX;
    float k = 1.0 - eta * eta * (1.0 - c * c);
    if (k <= 0.0) return 1.0;
    k = sqrt(k);
    float a = (eta * c - k) / (eta * c + k), b = (c - eta * k) / (c + eta * k);
    return sat(0.5 * (a * a + b * b));
}

/** The sky with its clouds, as a mirror shows it. */
vec3 mirrorSky(vec3 origin, vec3 d, bool clouds, float offset, int steps) {
    d.y = max(d.y, 0.004);
    d = normalize(d);
#if defined WORLD_NETHER || defined WORLD_END
    return hazeColor(d);
#else
    vec3 sky = mix(clearSky(d), hazeColor(d), exp(-d.y * 11.0));
#ifdef CLOUDS
    if (clouds) {
        float distance;
        vec4 c = marchClouds(origin, d, 1e5, steps, offset, vLight, vDirect, vAverage * 1.1, vAverage * 0.15, hazeColor(d), distance);
        return sky * c.a + c.rgb;
    }
#endif
    vec4 m = cloudMap(d.xz / (d.y + 0.12) * 110.0);
    return mix(sky, greyLight(vAverage, vDirect, vLight.y, m.z, m.w) * 1.15, skyCover(m) * 0.9);
#endif
}

/** x how thick the air is at a point, y how much of that is rain or snow. near is the share of common haze; the sky has its own. */
vec2 fogDensity(vec3 p, float near) {
    float y = p.y + cameraPosition.y;
    vec4 map = cloudMap(p.xz);
    vec4 ground = groundWeather(p.xz);
    float haze = near * (0.00075 + 0.0010 * map.z) * exp(-max(y - 62.0, 0.0) / 70.0) * HAZE;
    // Radiation fog lies on the ground, as the mod has it: thick up to 12 blocks, gone at 40.
    float lying = 0.0;
    if (ground.x > 0.004) {
        vec3 q = vec3(p.x + cameraPosition.x + clBlown.x, y * 2.0, p.z + cameraPosition.z + clBlown.y);
        float drift = textureLod(cloudNoise, q / 150.0, 0.0).r;
        lying = ground.x * (0.2 + 0.8 * ground.x) * 0.13 * (1.0 - smoothstep(ground.z + 10.0, ground.z + 40.0, y + (drift - 0.5) * 22.0)) * (0.35 + 1.3 * drift);
    }
    float shaft = 0.0;
    if (map.z > 0.03 && y < clCloudHeight) {
        float snow = 1.0 - smoothstep(-0.5, 1.5, ground.y - max(y - ground.z, 0.0) * 0.03);
        float hard = smoothstep(0.04, 1.0, map.z);
        // Streaks that lean and fall, so a shower is not an even wall.
        vec2 q = p.xz + cameraPosition.xz + clWind * (clCloudHeight - y) * 0.06;
        float streak = textureLod(cloudNoise, vec3(q.x / 260.0, (y + frameTimeCounter * 26.0) / 2400.0, q.y / 260.0), 0.0).r;
        // Seen from outside a shower is a dark column; standing in it you still see some way.
        float outside = 1.0 - smoothstep(0.03, 0.35, clPrecip);
        shaft = hard * mix(0.0065, 0.038, snow) * (1.0 + 2.4 * outside) * (0.15 + 1.7 * streak) * (0.35 + 0.65 * hard);
    }
    return vec2(haze + (lying + shaft) * WEATHER_FOG, shaft * WEATHER_FOG);
}

void main() {
    loadWeather();
    cloudRoom = vRoom;
    float offset = dither(gl_FragCoord.xy);
    float z0 = textureLod(depthtex0, uv, 0.0).r, z1 = textureLod(depthtex1, uv, 0.0).r;
    bool hand = z0 < 0.56;
    vec3 view0 = toView(uv, hand ? (z0 * 2.0 - 1.0) / 0.125 * 0.5 + 0.5 : z0);
    vec3 world0 = toWorld(view0);
    vec3 eye = eyeOffset();
    vec3 dir = normalize(world0 - eye);
    vec4 material = textureLod(colortex3, uv, 0.0);
    int id = int(material.a * 255.0 + 0.5);
    vec4 nl = textureLod(colortex2, uv, 0.0);
    vec3 n = decodeNormal(nl.xy);
    vec2 lm = nl.zw;
    vec4 here = cloudMap(vec2(0.0));
    float distance = z0 >= 1.0 ? 1e5 : length(world0 - eye);
    vec3 color = textureLod(colortex0, uv, 0.0).rgb;
    vec3 ambientHere = ambientAt(here);
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;

    // --- Water: the view goes on in another direction, and loses light on the way through.
    bool water = (id == MAT_WATER || id == MAT_PUDDLE) && z0 < 1.0;
    bool under = water && isEyeInWater == 1;
    vec3 view = normalize(view0);
    vec3 vn = normalize(mat3(gbufferModelView) * n);
    float lost = sqr(material.r / 3.0);
    if (water) {
        // Seen at a flat angle some waves turn away from the eye; those are hidden behind others.
        vn = normalize(vn - view * max(0.0, 0.02 + dot(view, vn)));
        vec3 bent = refract(view, vn, under ? WATER_INDEX : 1.0 / WATER_INDEX);
        vec2 at = uv;
        vec3 behind = toView(uv, z1);
        bool open = z1 >= 1.0;
        if (dot(bent, bent) > 0.5) {
            // Where does the bent ray meet what lies behind? Every guess takes the depth the last one found.
            float t = min(length(behind - view0), 60.0);
            for (int i = 0; i < 6; i++) {
                vec3 s = toScreen(view0 + bent * t);
                vec2 p = clamp(s.xy, vec2(0.002), vec2(0.998));
                float z = textureLod(depthtex1, p, 0.0).r;
                vec3 q = toView(p, z);
                // Something before the water: the ray goes on behind it, unseen.
                if (z < 0.56 || q.z > view0.z + 0.05) break;
                at = p;
                behind = q;
                open = z >= 1.0;
                t = open ? 60.0 : mix(t, clamp(dot(q - view0, bent), 0.02, 60.0), 0.8);
            }
            color = textureLod(colortex0, at, 0.0).rgb;
            if (under && (open || any(greaterThan(abs(at - 0.5), vec2(0.495))))) color = mirrorSky(world0, worldDir(bent), true, offset, 8);
        }
        if (!under) {
            float path = open ? 60.0 : length(behind - view0);
            if (id == MAT_PUDDLE) path = min(path, 0.15);
            // The biome colours its water: what it has more of than the sea is let through and scattered back.
            vec3 biome = clamp(toLinear(textureLod(colortex1, uv, 0.0).rgb) / vec3(0.050, 0.181, 0.775), 0.12, 5.0);
            vec3 clear = exp(-WATER_ABSORB / WATER_CLARITY / sqrt(biome) * path);
            vec3 inside = WATER_SCATTER * pow(biome, vec3(0.6));
            vec3 lit = ambientAt(cloudMap(world0.xz)) * lm.y * lm.y + lampLight(world0, vec3(0.0, 1.0, 0.0), lm.x) * 0.5
                    + vDirect / PI * sat(vLight.y) * cloudShadow(world0, vLight) * smoothstep(0.5, 0.95, lm.y) * (0.7 + 1.4 * phaseHG(dot(dir, vLight), 0.5));
            color = color * clear + inside * lit * (1.0 - clear);
        }
    }

    // --- Stained glass colours what is seen through it.
    if (id == MAT_GLASS && z0 < 1.0 && z1 > z0) {
        vec3 c = toLinear(textureLod(colortex1, uv, 0.0).rgb);
        color *= mix(vec3(1.0), c / max(max(c.r, max(c.g, c.b)), 0.02), 0.85);
    }

    // --- Reflections on water, ice, glass, metal and wet ground.
    float smoothness = water ? 1.0 : material.r;
    if (z0 < 1.0 && !hand && id != MAT_DONE && (smoothness > 0.5 || material.g > 0.9)) {
        vec3 upView = mat3(gbufferModelView) * vec3(0.0, 1.0, 0.0);
        float rough = water ? 0.0 : sqr(1.0 - smoothness);
        vec3 mirrorNormal = vn;
        // A polished face is flat: the relief read from a vanilla texture only shatters what it mirrors into grey.
        if (!water && id != MAT_GLASS) {
            vec3 a = abs(n);
            float most = max(a.x, max(a.y, a.z));
            if (most > 0.80) {
                vec3 face = step(vec3(most), a) * sign(n);
                mirrorNormal = normalize(mat3(gbufferModelView) * normalize(mix(face, n, 0.12 + 2.0 * rough)));
            }
        }
        float f64 = float(frameCounter & 63);
        vec2 chance = vec2(fract(ign(gl_FragCoord.yx + 47.3) + f64 * 0.75487767), offset);
        if (!water && rough > 0.004) {
            vec3 wobble = vec3(chance.x, hash12(gl_FragCoord.yx + 17.0 + f64), offset) - 0.5;
            mirrorNormal = normalize(mirrorNormal + wobble * rough * 0.9);
        }
        float nv = sat(-dot(view, mirrorNormal));
        vec3 r = reflect(view, mirrorNormal);
        // A ray mirrored downwards meets the next wave and goes up from there.
        if (water && !under) r -= upView * min(2.0 * dot(r, upView), 0.0);
        if (under) r -= upView * max(2.0 * dot(r, upView), 0.0);
        vec3 f0 = material.g > 0.9 ? toLinear(textureLod(colortex1, uv, 0.0).rgb) : vec3(material.g);
        vec3 f = water ? vec3(waterMirror(nv, under)) : fresnel(f0, nv, rough);
        float strength = water ? 1.0 : smoothstep(0.5, 0.75, smoothness);
        if (max(f.r, max(f.g, f.b)) * strength > 0.01) {
            vec3 wr = worldDir(r);
            float steady = water ? 0.5 : offset;
            vec4 hit = traceScreen(view0 + vn * (0.02 + distance * 0.002), r, steady, water && !under);
            vec3 sky = vec3(0.0);
            if (hit.a < 1.0) {
                float open = smoothstep(0.55, 0.95, lm.y), found = 0.0;
#ifdef TRACE_MIRRORS
                // Off the screen, or hidden on it: the copy of the world around the camera still knows.
                float share = volumeShare(world0);
                if (share > 0.0 && (!water || f.r > 0.035)) {
                    Hit h = traceCells(toCells(world0) + n * 0.03, wr, 200.0, RT_STEPS + 16, ivec3(-1), steady);
                    if (h.found) {
                        sky = hitLight(h, true, true) * h.tint;
                        mirrorPath = hit.a > 0.0 ? mirrorPath : h.t;
                        sky = under ? sky : mix(hazeColor(wr), sky, exp(-h.t * 0.0015 * HAZE));
                        found = share;
                    }
                }
#endif
                if (found < 1.0) {
                    vec3 beyond;
                    if (under) {
                        beyond = WATER_SCATTER * ambientHere * 3.0 * eyeSky;
                    } else {
                        beyond = mirrorSky(world0, wr, (water || smoothness > 0.9) && distance < 260.0, steady, f.g < 0.08 ? 5 : 8) * open;
                        beyond += (ambientHere * 0.03 + lampLight(world0, n, lm.x) * 0.12) * (1.0 - open);
                    }
                    sky = mix(beyond, sky, found);
                }
            }
            vec3 mirror = mix(sky, hit.rgb, hit.a);
            // Waves too small to draw blur the mirror into the mean light around.
            if (water && !under) mirror = mix(mirror, hazeColor(worldDir(r)) * smoothstep(0.55, 0.95, lm.y), sat(lost * 14.0));
            if (under && mirrorPath > 0.0) {
                vec3 clear = exp(-WATER_ABSORB / WATER_CLARITY * mirrorPath);
                mirror = mix(WATER_SCATTER * ambientHere * 2.0 * eyeSky, mirror, clear);
            }
            if (material.g > 0.9) color = mix(color, mirror * f, strength * 0.8);
            else color = mix(color, mirror, f * strength);
        }
#if !defined WORLD_NETHER && !defined WORLD_END
        if (water && !under && luma(vDirect) > 0.0) {
            // Only solid things shade the glint: the water itself is in the shadow map too, and reading it there cut the glint
            // into the texels of the map and laid the light on the bottom over it.
            vec3 sp = distortShadow(shadowSpace(world0 + vec3(0.0, 0.15, 0.0))) * 0.5 + 0.5;
            float seen = all(lessThan(abs(sp - 0.5), vec3(0.499))) ? shadowSeenSmooth(shadowtex1, sp.xy, sp.z - 0.0002) : 1.0;
            seen = mix(seen, 1.0, smoothstep(shadowDistance * 0.82, shadowDistance * 0.97, length(world0.xz)));
            float s = seen * smoothstep(0.5, 0.95, lm.y) * cloudShadow(world0, vLight);
            // A minimum highlight width accounts for the sun disc and ripples finer than the wave model.
            float glintRoughness = pow(2.0 * lost + 0.0008, 0.25);
            if (s > 0.0) color += vDirect * min(s, 1.0) * ggx(n, -dir, vLight, glintRoughness, 0.02);
        }
#endif
    }

    if (isEyeInWater == 1) {
        // Under water, in steps: shafts of sunlight the waves above have gathered.
        vec3 absorb = WATER_ABSORB / WATER_CLARITY;
        float end = min(distance, 70.0), previous = 0.0;
        float side = 0.5 + 2.6 * phaseHG(dot(dir, vLight), 0.65);
        vec3 gathered = vec3(0.0), still = ambientHere * eyeSky * eyeSky + caveLight() * 0.5 + nightVision * 0.3;
        for (int i = 0; i < FOG_STEPS; i++) {
            float edge = pow((float(i) + 1.0) / float(FOG_STEPS), 1.6) * end;
            float t = mix(previous, edge, offset), dt = edge - previous;
            previous = edge;
            vec3 p = dir * t, sun = vec3(0.0);
#if !defined WORLD_NETHER && !defined WORLD_END
            if (luma(vDirect) > 0.0) {
                vec3 s = distortShadow(shadowSpace(p)) * 0.5 + 0.5;
                sun = vec3(eyeSky * eyeSky);
                if (all(lessThan(abs(s - 0.5), vec3(0.499)))) {
                    // Filtered between texels: a single texel per step leaves the shafts in a grid that the frames never smooth.
                    float depth = max(s.z - shadowDepthSmooth(shadowtex0, s.xy), 0.0) * 1024.0;
                    sun = vec3(shadowSeenSmooth(shadowtex1, s.xy, s.z - 0.0002)) * exp(-absorb * depth);
#ifdef CAUSTICS
                    // Only a hint of the bright web in the water itself: sampled at a few points it is noise, not light.
                    if (sun.g > 0.0 && t < 12.0) sun *= mix(vec3(1.0), caustics((p + vLight * depth + cameraPosition).xz, min(depth, 5.0) * vLight.y, 1.0), 0.35 * (1.0 - t / 12.0));
#endif
                }
            }
#endif
            vec3 lit = still + vDirect / PI * sun * side;
            gathered += lit * exp(-absorb * previous) * (1.0 - exp(-absorb * dt));
        }
        color = color * exp(-absorb * end) + WATER_SCATTER * 1.5 * gathered;
    } else if (isEyeInWater == 2) {
        color = mix(vec3(2.6, 0.55, 0.05), color, exp(-distance * 2.2));
    } else if (isEyeInWater == 3) {
        color = mix(ambientHere * 0.9 + 0.02, color, exp(-distance * 1.6));
    } else {
#if defined WORLD_NETHER
        if (z0 < 1.0) color = mix(hazeColor(dir), color, exp(-distance * 0.011 * HAZE));
#elif defined WORLD_END
        if (z0 < 1.0) color = mix(hazeColor(dir), color, exp(-distance * 0.0025 * HAZE));
#else
        // --- The air, in steps: more of them near the eye.
        bool sky = z0 >= 1.0;
        float end = distance;
        if (sky) {
            end = 1500.0;
            if (cameraPosition.y < clCloudHeight) end = dir.y > 0.001 ? (clCloudHeight - cameraPosition.y) / dir.y : end;
            else if (dir.y >= 0.0) end = 0.0;
        }
        end = min(end, 1500.0);
        vec3 haze = hazeColor(dir);
        // The edge of the loaded world melts into the horizon, and from there on the air is that of the sky.
        float border = sky || hand ? 0.0 : smoothstep(far * 0.70, far * 0.97, max(length(world0.xz), abs(world0.y) * 0.8)) * smoothstep(0.0, 0.3, eyeSky + lm.y);
        color = mix(color, farLand(dir, haze), border);
        end = mix(end, 1500.0, border * border);
        float c = dot(dir, vLight);
        float phase = mix(phaseHG(c, 0.70), phaseHG(c, 0.05), 0.55);
        vec3 gathered = vec3(0.0);
        float through = 1.0, bow = 0.0, previous = 0.0;
        if (end > 0.5) {
            for (int i = 0; i < FOG_STEPS; i++) {
                float edge = pow((float(i) + 1.0) / float(FOG_STEPS), 1.9) * end;
                float t = mix(previous, edge, offset), dt = edge - previous;
                previous = edge;
                vec3 p = dir * t;
                vec2 d = fogDensity(p, sky ? 0.0 : 1.0 - border);
                if (!sky && t > distance) d.x = d.y;
                if (d.x <= 1e-6) continue;
                vec4 map = cloudMap(p.xz);
                float sun = 0.0;
                if (luma(vDirect) > 0.0) {
                    sun = cloudShadow(p, vLight);
                    if (t < shadowDistance * 0.9 && sun > 0.02) {
                        vec3 s = distortShadow(shadowSpace(p)) * 0.5 + 0.5;
                        if (all(lessThan(abs(s - 0.5), vec3(0.499)))) sun *= step(s.z - 0.0002, textureLod(shadowtex1, s.xy, 0.0).r);
                    }
                }
                // Haze takes the colour of the sky behind it; fog and rain are lit where they are.
                float rainShare = sat(d.y / d.x);
                vec3 lit = mix(mix(haze * 0.80 + ambientAt(map) * 0.15, haze, smoothstep(60.0, 450.0, t)), ambientAt(map) * 0.95, max(rainShare, sat(d.x * 40.0)));
                if (rainShare > 0.05) {
                    // The deck above is not even, so neither is the light in the rain below it.
                    float folds = textureLod(cloudNoise, vec3(clPattern.x + p.x, frameTimeCounter * 0.6 + p.y * 0.4, clPattern.y + p.z) / 330.0, 0.0).r;
                    lit *= mix(1.0, 0.35 + 1.35 * folds, rainShare);
                }
                lit *= mix(eyeSky, 1.0, smoothstep(4.0, 40.0, t));
                lit += vDirect * sun * phase * mix(1.7, 1.0, rainShare);
                lit += vec3(0.7, 0.78, 1.0) * flash() * 0.7;
                float clear = exp(-d.x * dt);
                gathered += lit * through * (1.0 - clear);
                bow += through * (1.0 - clear) * rainShare * sun * smoothstep(0.5, 2.0, groundWeather(p.xz).y);
                through *= clear;
            }
        }
        color = color * through + gathered;

#ifdef RAINBOW
        // A rainbow stands opposite the sun, where rain is lit.
        if (bow > 0.001 && vSun.y > 0.0 && vSun.y < 0.72) {
            float angle = degrees(acos(clamp(dot(dir, -vSun), -1.0, 1.0)));
            vec3 a = (vec3(angle) - vec3(42.3, 41.4, 40.5)) / 0.62, b = (vec3(angle) - vec3(50.6, 51.9, 53.3)) / 0.95;
            vec3 bands = exp(-a * a) + exp(-b * b) * 0.30 + smoothstep(41.0, 36.0, angle) * 0.05;
            color += bands * min(bow, 0.5) * vDirect * 0.16;
        }
#endif
#endif
    }
#ifdef LAMP_VOLUME
    if (LAMP_GLOW > 0.0 && isEyeInWater != 2) {
        // Air around lamps glows in their colour, faintly in clear air and clearly in rain and fog.
        float reach = min(distance, float(COLORED_LIGHT_RANGE));
        vec3 glow = vec3(0.0);
        for (int i = 0; i < 12; i++) {
            float a = float(i) / 12.0, b = float(i + 1) / 12.0;
            float t = mix(a * a, b * b, offset) * reach;
            vec4 f = lampField(dir * t + eye);
            glow += f.rgb * f.w * (b * b - a * a) * reach * exp(-t * 0.02);
        }
        float thick = 0.010 + 0.030 * clRain + 0.035 * groundWeather(vec2(0.0)).x + (isEyeInWater == 1 ? 0.03 : 0.0);
        color += glow * thick * LAMP_GLOW * BLOCK_LIGHT;
    }
#endif
    if (blindness > 0.0 || darknessFactor > 0.0) color *= exp(-min(distance, 200.0) * max(blindness * 0.8, darknessFactor * 0.25));
    if (any(isnan(color)) || any(isinf(color))) color = vec3(0.0);
    outColor = vec4(clamp(color, 0.0, 2000.0), 1.0);
}
#endif
