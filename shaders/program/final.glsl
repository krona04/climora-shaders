// From light to the picture on the screen.
/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA8;
const int colortex2Format = RGBA16;
const int colortex3Format = RGBA8;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
const int colortex6Format = RGBA16F;
const int colortex7Format = R32F;
const int colortex8Format = R11F_G11F_B10F;
const int colortex9Format = RGBA16F;
const int colortex10Format = RGBA16F;
const int colortex11Format = RGBA16F;
const int colortex12Format = RGBA16F;
const int colortex13Format = RGBA16F;
*/
#include "/lib/common.glsl"
#ifdef VSH
out vec2 uv;
void main() { uv = gl_MultiTexCoord0.xy; gl_Position = ftransform(); }
#endif
#ifdef FSH
const bool colortex4Clear = false;
const bool colortex5Clear = false;
const bool colortex6Clear = false;
const bool colortex7Clear = false;
const bool colortex9Clear = false;
const bool colortex10Clear = false;
const bool colortex11Clear = false;
const bool colortex12Clear = false;
const bool colortex13Clear = false;
const vec4 colortex0ClearColor = vec4(0.0, 0.0, 0.0, 1.0);
const vec4 colortex3ClearColor = vec4(0.0, 0.0, 0.0, 0.0);
uniform sampler2D colortex0, colortex5, colortex8;
in vec2 uv;
layout(location = 0) out vec4 outColor;

// A film-like curve (AgX): bright colours fade to white instead of clipping. The result is display light.
vec3 curve(vec3 c) {
    const mat3 IN = mat3(0.842479, 0.0423283, 0.0423757, 0.0784336, 0.878469, 0.0784336, 0.0792237, 0.0791661, 0.879143);
    const mat3 OUT = mat3(1.19688, -0.0528969, -0.0529716, -0.0980209, 1.15190, -0.0980435, -0.0990297, -0.0989612, 1.15107);
    c = clamp(log2(max(IN * c, 1e-10)), -12.47393, 4.026069);
    c = (c + 12.47393) / 16.5;
    vec3 x2 = c * c, x4 = x2 * x2;
    c = 15.5 * x4 * x2 - 40.14 * x4 * c + 31.96 * x4 - 6.868 * x2 * c + 0.4298 * x2 + 0.1191 * c - 0.00232;
    // A little more punch than the plain curve.
    c = pow(max(c, 0.0), vec3(1.06 * CONTRAST));
    c = mix(vec3(luma(c)), c, 1.06 * SATURATION);
    return OUT * c;
}

void main() {
    ivec2 p = ivec2(gl_FragCoord.xy), last = ivec2(viewWidth, viewHeight) - 1;
    vec3 c = texelFetch(colortex0, p, 0).rgb;
#ifdef TAA
    if (SHARPNESS > 0.0) {
        vec3 around = texelFetch(colortex0, min(p + ivec2(1, 0), last), 0).rgb + texelFetch(colortex0, max(p - ivec2(1, 0), ivec2(0)), 0).rgb
                + texelFetch(colortex0, min(p + ivec2(0, 1), last), 0).rgb + texelFetch(colortex0, max(p - ivec2(0, 1), ivec2(0)), 0).rgb;
        vec3 edge = (c - around * 0.25) * SHARPNESS * 0.75;
        c = max(c + clamp(edge, -c * 0.35, c * 0.35), 0.0);
    }
#endif
    vec3 glow = textureLod(colortex8, uv, 0.0).rgb;
    c = mix(c, glow, sat(0.035 * BLOOM * (1.0 + 1.2 * clamp(rainStrength, 0.0, 1.0))));
    // In the dark the eye sees hardly any colour, and what it sees is bluish.
    float l = luma(c);
    c = mix(c, l * vec3(0.74, 0.92, 1.30), 0.65 * smoothstep(0.030, 0.002, l));
    c *= texelFetch(colortex5, ivec2(0), 0).a * EXPOSURE;
    vec2 q = uv - 0.5;
    c *= 1.0 - dot(q, q) * 0.65 * VIGNETTE;
    c = sat(curve(c));
    c += (ign(gl_FragCoord.xy) - 0.5) / 255.0;
    outColor = vec4(c, 1.0);
}
#endif
