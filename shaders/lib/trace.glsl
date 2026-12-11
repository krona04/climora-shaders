// Which pixel of the full picture a pixel of the light buffers stands for, and how their light is written down:
// brightness with its mean direction in colortex9, colour and spread in colortex10.
#if RAY_TRACING == 1
ivec2 fullPixel(ivec2 p) {
    const ivec2 TURN[4] = ivec2[4](ivec2(0, 0), ivec2(1, 1), ivec2(1, 0), ivec2(0, 1));
    return min(p * 2 + TURN[frameCounter & 3], ivec2(viewWidth, viewHeight) - 1);
}
#else
ivec2 fullPixel(ivec2 p) { return p; }
#endif
vec2 fullUv(ivec2 p) { return (vec2(fullPixel(p)) + 0.5) / vec2(viewWidth, viewHeight); }
vec3 toYcc(vec3 c) { return vec3(dot(c, vec3(0.25, 0.5, 0.25)), dot(c, vec3(0.5, 0.0, -0.5)), dot(c, vec3(-0.25, 0.5, -0.25))); }
vec3 fromYcc(vec3 c) { return vec3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z); }
/** The flat side of a block below the relief of its texture. */
vec3 flatNormal(vec3 n) {
    vec3 a = abs(n);
    float most = max(a.x, max(a.y, a.z));
    return most > 0.80 ? step(vec3(most), a) * sign(n) : n;
}
