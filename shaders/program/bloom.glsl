// The glow around bright things, from ever smaller copies of the picture.
#include "/lib/common.glsl"
#ifdef VSH
out vec2 uv;
void main() { uv = gl_MultiTexCoord0.xy; gl_Position = ftransform(); }
#endif
#ifdef FSH
const bool colortex0MipmapEnabled = true;
uniform sampler2D colortex0;
in vec2 uv;
/* RENDERTARGETS: 8 */
layout(location = 0) out vec4 outBloom;
void main() {
    vec3 sum = vec3(0.0);
    float total = 0.0;
    for (int level = 2; level <= 7; level++) {
        vec2 texel = exp2(float(level)) / vec2(viewWidth, viewHeight);
        float w = level < 4 ? 1.0 : 0.8;
        for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) {
            float k = (2.0 - abs(float(x))) * (2.0 - abs(float(y))) / 16.0;
            sum += min(textureLod(colortex0, uv + vec2(x, y) * texel, float(level)).rgb, 400.0) * k * w;
        }
        total += w;
    }
    outBloom = vec4(sum / total, 1.0);
}
#endif
