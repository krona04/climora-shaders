// Particles, rain, snow and hail: lit where they are, drawn over the finished world.
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"
#include "/lib/light.glsl"
#include "/lib/sun.glsl"
#ifdef VSH
out vec2 uv, lm;
out vec4 tint;
out vec3 worldPos;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 1.0667 - 0.0333);
    tint = gl_Color;
    loadWeather();
    loadLight();
    worldPos = toWorld((gl_ModelViewMatrix * gl_Vertex).xyz);
    gl_Position = ftransform();
    gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
uniform float alphaTestRef;
in vec2 uv, lm;
in vec4 tint;
in vec3 worldPos;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    loadWeather();
    vec4 color = texture(gtexture, uv) * tint;
    float distance = length(worldPos);
#ifdef WEATHER
    if (color.a < 0.004) discard;
    // A drop right before the eye would be a wide bar across the picture.
    color.a *= 0.55 * smoothstep(0.6, 4.0, distance);
    vec4 map = cloudMap(worldPos.xz);
    // Rain is water: it shows the light behind it more than a colour of its own.
    vec3 d = worldPos / max(distance, 0.01);
    float through = pow(sat(dot(d, vLight)), 12.0);
    vec3 light = ambientAt(map) * max(lm.y * lm.y, 0.05) * 1.25 + lampLight(worldPos, vec3(0.0), lm.x)
            + vDirect * (0.04 + 0.35 * through) * cloudShadow(worldPos, vLight) * lm.y + vec3(0.8, 0.87, 1.0) * flash() * 2.0 + caveLight();
    outColor = vec4(mix(vec3(0.85), toLinear(color.rgb), 0.25) * light, color.a);
#else
    if (color.a < max(alphaTestRef, 0.02)) discard;
    vec3 albedo = toLinear(color.rgb);
    vec3 light = forwardLight(worldPos, vec3(0.0, 1.0, 0.0), lm, 0.6, dither(gl_FragCoord.xy));
    // Sparks and flames shine: they are drawn with full lamp light and a warm, bright colour.
    float shine = smoothstep(0.92, 1.0, lm.x) * smoothstep(0.55, 1.0, color.r) * step(color.b, color.r);
    outColor = vec4(albedo * (light + shine * 5.0), color.a);
#endif
}
#endif
