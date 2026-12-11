// Opaque things: terrain, block entities, entities, the hand. Only what they are is written down here; light comes
// later, once for every pixel (program/light.glsl).
#include "/lib/common.glsl"
#include "/lib/climora.glsl"

#ifdef VSH
#include "/lib/wind.glsl"
in vec4 mc_Entity;
in vec4 mc_midTexCoord;
in vec4 at_tangent;
out vec2 uv, lm;
out vec4 tint;
out vec3 normal, tangent, bitangent, worldPos;
flat out vec2 spriteMid, spriteHalf;
flat out int block;

void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    lm = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 1.0667 - 0.0333);
    tint = gl_Color;
    normal = worldDir(normalize(gl_NormalMatrix * gl_Normal));
    tangent = worldDir(normalize(gl_NormalMatrix * at_tangent.xyz));
    bitangent = cross(tangent, normal) * (at_tangent.w < 0.0 ? -1.0 : 1.0);
    spriteMid = mc_midTexCoord.xy;
    spriteHalf = abs(uv - spriteMid);
    block = 0;
#ifdef TERRAIN
    block = int(mc_Entity.x + 0.5);
#endif
    vec3 world = toWorld((gl_ModelViewMatrix * gl_Vertex).xyz);
#ifdef TERRAIN
    if (WAVING > 0.0 && block >= 10002 && block <= 10010 && block != 10006 && block != 10009) {
        loadWeather();
        bool top = gl_MultiTexCoord0.y < mc_midTexCoord.y;
        float open = smoothstep(0.45, 0.95, lm.y);
        float stiff = block == 10002 ? 0.28 : block == 10010 ? 0.35 : block == 10005 ? (top ? 1.5 : 0.8) : block == 10004 ? (top ? 0.8 : 0.0) : (top ? 0.8 : 0.0);
        world += waveOffset(world + cameraPosition, open, stiff);
    }
#endif
    worldPos = world;
    gl_Position = gl_ProjectionMatrix * (gbufferModelView * vec4(world, 1.0));
    gl_Position.xy += taaJitter() * gl_Position.w;
}
#endif

#ifdef FSH
#include "/lib/materials.glsl"
uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;
uniform float alphaTestRef;
uniform vec4 entityColor;
uniform int entityId, blockEntityId;
in vec2 uv, lm;
in vec4 tint;
in vec3 normal, tangent, bitangent, worldPos;
flat in vec2 spriteMid, spriteHalf;
flat in int block;
/* RENDERTARGETS: 1,2,3 */
#if defined HAND || defined ENTITY
uniform int currentRenderedItemId;
#endif
layout(location = 0) out vec4 outAlbedo;
layout(location = 1) out vec4 outNormal;
layout(location = 2) out vec4 outMaterial;

float bumpLuma(vec2 p) { return luma(textureLod(gtexture, clamp(p, spriteMid - spriteHalf * 0.98, spriteMid + spriteHalf * 0.98), 0.0).rgb); }

void main() {
    vec4 color = texture(gtexture, uv);
#ifdef ENTITY
    color *= tint;
    if (color.a < max(alphaTestRef, 0.1)) discard;
    color.rgb = mix(color.rgb, entityColor.rgb, entityColor.a);
    float ao = 1.0;
#else
    if (color.a * (block == 0 ? tint.a : 1.0) < max(alphaTestRef, 0.1)) discard;
    color.rgb *= tint.rgb;
    float ao = 1.0;
#ifdef TERRAIN
    ao = tint.a;
#endif
#endif
    int id = block;
#ifdef BLOCK
    id = blockEntityId;
#endif
#if defined HAND || defined ENTITY
    id = currentRenderedItemId;
#endif
    Material m = materialOf(id, color.rgb, lm.x > 0.9);
    vec3 n = normalize(normal);
    if (!gl_FrontFacing) n = -n;
    vec3 surface = n;

#ifdef MC_NORMAL_MAP
    vec3 map = textureLod(normals, uv, 0.0).xyz;
    if (map.x + map.y > 0.001) {
        vec2 xy = map.xy * 2.0 - 1.0;
        surface = normalize(tangent * xy.x + bitangent * xy.y + n * sqrt(max(1.0 - dot(xy, xy), 0.02)));
        ao *= map.z;
    }
#elif !defined ENTITY && !defined HAND
    // Vanilla textures have no relief of their own: read it from their brightness.
    if (AUTO_BUMP > 0.0 && m.id != MAT_LEAVES && m.id != MAT_PLANT && m.emission < 0.1) {
        float distance = length(worldPos);
        if (distance < 40.0) {
            vec2 texel = 1.0 / vec2(textureSize(gtexture, 0));
            float here = bumpLuma(uv);
            vec2 slope = vec2(bumpLuma(uv + vec2(texel.x, 0.0)) - bumpLuma(uv - vec2(texel.x, 0.0)),
                              bumpLuma(uv + vec2(0.0, texel.y)) - bumpLuma(uv - vec2(0.0, texel.y)));
            slope *= AUTO_BUMP * 1.1 * (1.0 - smoothstep(16.0, 40.0, distance));
            if (length(tangent) > 0.5) surface = normalize(n - tangent * slope.x - bitangent * slope.y);
        }
    }
#endif
#ifdef MC_SPECULAR_MAP
    vec4 s = textureLod(specular, uv, 0.0);
    if (s.r + s.g > 0.0) {
        m.smoothness = s.r;
        m.metal = s.g >= 0.898 ? 0.95 : max(s.g, 0.02);
        if (s.a < 0.999) m.emission = max(m.emission, s.a);
    }
#endif
#ifdef HAND
    m.id = MAT_HAND;
#endif
#ifdef ENTITY
    m.smoothness = 0.2;
    m.metal = 0.02;
#endif
    outAlbedo = vec4(color.rgb, ao);
    outNormal = vec4(encodeNormal(surface), lm);
    outMaterial = vec4(m.smoothness, m.metal, m.emission, float(m.id) / 255.0);
}
#endif
