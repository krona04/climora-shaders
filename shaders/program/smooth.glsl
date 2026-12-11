// Evens out what is left of the noise, over ever wider steps, but never across an edge or a shadow that has settled.
#include "/lib/common.glsl"
#include "/lib/trace.glsl"
#ifdef VSH
void main() { gl_Position = ftransform(); }
#endif
#ifdef FSH
uniform sampler2D colortex9, colortex10, colortex13;
uniform sampler2D depthtex0;
/* RENDERTARGETS: 9,10 */
layout(location = 0) out vec4 outLight;
layout(location = 1) out vec4 outColor;
vec3 placeOf(ivec2 p, float distance) {
    vec2 uv = fullUv(p);
    return normalize(worldDir(toView(uv, 0.5))) * distance;
}
void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy), size = textureSize(colortex9, 0);
    vec4 light = texelFetch(colortex9, pixel, 0), color = texelFetch(colortex10, pixel, 0);
    outLight = light;
    outColor = color;
    vec4 place = texelFetch(colortex13, pixel, 0);
    if (place.x < 0.5) return;
    vec3 n = decodeNormal(place.zw), here = placeOf(pixel, place.y);
    // The spread itself is noisy: take that of the neighbours along.
    float spread = color.z * 0.25;
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
        if (x == 0 && y == 0) continue;
        spread += texelFetch(colortex10, clamp(pixel + ivec2(x, y), ivec2(0), size - 1), 0).z * (x == 0 || y == 0 ? 0.125 : 0.0625);
    }
    float tolerance = 1.0 / (3.2 * sqrt(spread) + 0.02 * light.w + 1e-5);
    float flatness = 1.0 / (0.012 + place.y * 0.004);
    vec4 sum = light;
    vec3 rest = color.xyz;
    float total = 1.0;
    for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
        if (x == 0 && y == 0) continue;
        ivec2 p = pixel + ivec2(x, y) * STEP;
        if (any(lessThan(p, ivec2(0))) || any(greaterThanEqual(p, size))) continue;
        vec4 other = texelFetch(colortex13, p, 0);
        if (other.x < 0.5) continue;
        vec4 l = texelFetch(colortex9, p, 0), c = texelFetch(colortex10, p, 0);
        float w = (x == 0 || y == 0 ? 0.5 : 0.25) * pow(sat(dot(n, decodeNormal(other.zw))), 24.0)
                * exp(-abs(dot(placeOf(p, other.y) - here, n)) * flatness - abs(l.w - light.w) * tolerance);
        sum += l * w;
        rest += vec3(c.xy, c.z * w) * w;
        total += w;
    }
    outLight = sum / total;
    outColor = vec4(rest.xy / total, rest.z / (total * total), 1.0);
}
#endif
