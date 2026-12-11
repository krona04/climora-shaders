// Cracks while breaking a block and the glint of enchantments, blended into the colour of the surface.
#include "/lib/common.glsl"
#ifdef VSH
out vec2 uv;
out vec4 tint;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tint = gl_Color;
    gl_Position = ftransform();
    gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
uniform float alphaTestRef;
in vec2 uv;
in vec4 tint;
/* RENDERTARGETS: 1 */
layout(location = 0) out vec4 outAlbedo;
void main() {
    vec4 color = texture(gtexture, uv) * tint;
    if (color.a < max(alphaTestRef, 0.01)) discard;
    outAlbedo = color;
}
#endif
