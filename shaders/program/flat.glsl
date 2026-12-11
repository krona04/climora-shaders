// Things that shine or are drawn over the world without light: lines, spider eyes, beacon beams, lightning.
#include "/lib/common.glsl"
#ifdef VSH
out vec2 uv, lm;
out vec4 tint;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 1.0667 - 0.0333);
    tint = gl_Color;
    gl_Position = ftransform();
    gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
uniform float alphaTestRef;
in vec2 uv, lm;
in vec4 tint;
/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outMaterial;
void main() {
#ifdef UNTEXTURED
    vec4 color = tint;
#else
    vec4 color = texture(gtexture, uv) * tint;
#endif
#ifdef SOLID_ONLY
    if (color.a < 0.5) discard;
#endif
    if (color.a < max(alphaTestRef, 0.01)) discard;
    vec3 light = vec3(GLOW);
#ifdef UNTEXTURED
    light *= max(0.08, max(lm.x * 0.8, lm.y * lm.y * 1.2));
#endif
    outColor = vec4(toLinear(color.rgb) * light, color.a);
    outMaterial = vec4(0.0, 0.0, 0.0, float(MAT_DONE) / 255.0);
}
#endif
