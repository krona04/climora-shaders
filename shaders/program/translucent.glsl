// Water, ice, glass and other see-through things. Water leaves only its shape here: what is seen through it and
// in it is worked out in program/fog.glsl, when the world behind it is finished.
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"
#include "/lib/light.glsl"
#include "/lib/sun.glsl"

#ifdef VSH
in vec4 mc_Entity;
out vec2 uv, lm;
out vec4 tint;
out vec3 normal, worldPos;
flat out int block;
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 1.0667 - 0.0333);
    tint = gl_Color;
    normal = worldDir(normalize(gl_NormalMatrix * gl_Normal));
    block = 0;
#ifdef TERRAIN
    block = int(mc_Entity.x + 0.5);
#endif
    loadWeather();
    loadLight();
    worldPos = toWorld((gl_ModelViewMatrix * gl_Vertex).xyz);
    gl_Position = ftransform();
    gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif

#ifdef FSH
#include "/lib/water.glsl"
uniform sampler2D gtexture;
uniform float alphaTestRef;
uniform vec4 entityColor;
in vec2 uv, lm;
in vec4 tint;
in vec3 normal, worldPos;
flat in int block;
/* RENDERTARGETS: 0,1,2,3 */
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outAlbedo;
layout(location = 2) out vec4 outNormal;
layout(location = 3) out vec4 outMaterial;

void main() {
    loadWeather();
    vec3 n = normalize(normal);
    if (!gl_FrontFacing) n = -n;
    float distance = length(worldPos);
    vec3 absolute = worldPos + cameraPosition;

    if (block == 10001 || block == 10008) {
        bool puddle = block == 10008;
        vec4 map = cloudMap(worldPos.xz);
        float rain = smoothstep(0.05, 0.7, map.z) * smoothstep(0.85, 1.0, lm.y);
        float lost = 0.002;
        if (abs(n.y) > 0.5) {
            // Rivers in caves and puddles are out of the wind.
            float calm = puddle ? 0.04 : mix(0.12, 1.0, smoothstep(0.4, 0.95, lm.y));
            vec3 w = waterNormal(absolute, distance, abs(worldPos.y) / max(distance, 0.1), rain, calm, lost);
            n = n.y > 0.0 ? w : vec3(w.x, -w.y, w.z);
        }
        outColor = vec4(0.0);
        outAlbedo = vec4(tint.rgb, 1.0);
        outNormal = vec4(encodeNormal(n), lm);
        // Smoothness of water: how steep the waves are that are too small to draw.
        outMaterial = vec4(min(sqrt(lost) * 3.0, 1.0), 0.02, 0.0, float(puddle ? MAT_PUDDLE : MAT_WATER) / 255.0);
        return;
    }

    vec4 color = texture(gtexture, uv) * tint;
    if (color.a < max(alphaTestRef, 0.01)) discard;
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
    vec3 albedo = toLinear(color.rgb);
    float offset = dither(gl_FragCoord.xy);
    vec3 light = forwardLight(worldPos, n, lm, 0.35, offset);
    bool ice = block == 10006 || block == 10009;
    outColor = vec4(albedo * light, color.a);
    outAlbedo = vec4(color.rgb, 1.0);
    outNormal = vec4(encodeNormal(n), lm);
#ifdef TERRAIN
    outMaterial = vec4(ice ? 0.92 : 0.95, 0.03, 0.0, float(ice ? MAT_ICE : MAT_GLASS) / 255.0);
#else
    outMaterial = vec4(0.0, 0.02, 0.0, float(MAT_DONE) / 255.0);
#endif
}
#endif
