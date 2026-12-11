// The world as the sun sees it.
#include "/lib/common.glsl"
#include "/lib/climora.glsl"
#include "/lib/lamps.glsl"
#include "/lib/voxels.glsl"
uniform mat4 shadowModelViewInverse;

#ifdef VSH
#include "/lib/wind.glsl"
in vec4 mc_Entity;
in vec4 mc_midTexCoord;
out vec2 uv;
out vec4 tint;
flat out int block;
#ifdef LAMP_VOLUME
in vec4 at_midBlock;
uniform sampler2D gtexture;
layout(r32ui) uniform uimage3D lampFaces;
layout(r32ui) uniform uimage3D lampBlocks;
#ifdef RAY_TRACING_ON
#ifdef RT_REFLECTIONS
layout(r32ui) uniform uimage3D voxelSprites;
#endif
#include "/lib/lamplist.glsl"
#endif

/** Notes down what this corner of a block tells about it: does it shine, does it colour light, which face does it close? */
void fillVolume(vec3 world) {
    // Entities have no block to belong to.
    if (dot(abs(at_midBlock.xyz), vec3(1.0)) < 0.5) return;
    ivec3 p = ivec3(floor(world + at_midBlock.xyz / 64.0 + fract(cameraPosition))) + LAMP_SIZE / 2;
    if (any(lessThan(p, ivec3(0))) || any(greaterThanEqual(p, LAMP_SIZE))) return;
    if (block == 10008) return;
    if (block == 10001) {
        if (gl_Normal.y > 0.5) imageAtomicOr(lampFaces, p, CELL_WATER);
        return;
    }
    vec3 corner = -at_midBlock.xyz / 32.0;
    vec4 middle = textureLod(gtexture, mc_midTexCoord.xy, 0.0);
    vec4 mean = textureLod(gtexture, mc_midTexCoord.xy, 3.0);
#ifdef IRIS_FEATURE_BLOCK_EMISSION_ATTRIBUTE
    int level = int(at_midBlock.w + 0.5);
#else
    int level = lampColor(block).r >= 0.0 ? 14 : 0;
#endif
    uint kind = 0u;
    vec3 own = sat(mean.rgb / max(mean.a, 0.1) * gl_Color.rgb);
    vec3 color = vec3(1.0);
    if (level > 0) {
        kind = 3u;
        color = lampColor(block);
        if (color.r < 0.0) {
            // A lamp of another mod: the colour of its texture, strengthened.
            vec3 c = toLinear(mean.rgb * gl_Color.rgb / max(mean.a, 0.1));
            c = pow(c / max(max(c.r, max(c.g, c.b)), 0.02), vec3(1.6));
            color = mix(c, vec3(1.0, 0.62, 0.30), 0.15);
        }
    } else if (block == 10002) {
        kind = 1u;
        imageAtomicOr(lampFaces, p, CELL_LEAVES);
    } else if (middle.a > 0.02 && middle.a < 0.98) {
        kind = 2u;
        vec3 c = toLinear(middle.rgb * gl_Color.rgb);
        color = pow(c / max(max(c.r, max(c.g, c.b)), 0.02), vec3(0.9));
        color *= 0.92;
        imageAtomicOr(lampFaces, p, CELL_GLASS);
    }
#ifdef RT_REFLECTIONS
#ifdef RAY_TRACING_ON
    if (kind != 2u && middle.a > 0.1) {
        vec2 atlas = vec2(textureSize(gtexture, 0));
        vec2 half_ = abs(gl_MultiTexCoord0.xy - mc_midTexCoord.xy) * atlas;
        uvec2 at = uvec2(mc_midTexCoord.xy * atlas + 0.5);
        uint size = uint(clamp(log2(max(max(half_.x, half_.y) * 2.0, 8.0)) + 0.5 - 3.0, 0.0, 7.0));
        imageAtomicMax(voxelSprites, p, (abs(gl_Normal.y) < 0.5 ? 1u << 31u : 0u) | size << 28u | (at.y & 16383u) << 14u | (at.x & 16383u));
    }
#endif
#endif
    if (kind >= 2u) {
        uvec3 c = uvec3(sqrt(sat(color)) * 255.0 + 0.5);
        uint packed_ = kind << 30u | uint(clamp(level, 0, 15)) << 24u | c.z << 16u | c.y << 8u | c.x;
        uint old = imageAtomicMax(lampBlocks, p, packed_);
        if (kind == 3u) {
            if (all(greaterThan(abs(corner), vec3(0.96))) && middle.a > 0.5) imageAtomicOr(lampFaces, p, CELL_SHINES);
#ifdef RAY_TRACING_ON
            // The first corner of a lamp also puts it on the list.
            if (old >> 30u != 3u) {
                uint i = atomicAdd(lampCount, 1u);
                if (i < uint(MOST_LAMPS)) lamps[i] = uvec2(uint(p.x) | uint(p.y) << 8u | uint(p.z) << 16u
                        | uint(block == 10022 ? 10 : clamp(level, 0, 15)) << 24u, packed_ & 0xFFFFFFu);   // lava comes in lakes: each block gives little
            }
#endif
        }
        return;
    }
    // What it is and how the game lights it, for rays that meet it. The side seen from above counts first.
    vec2 light = sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).xy * 1.0667 - 0.0333);
    uvec3 q = uvec3(sqrt(toLinear(own)) * 127.0 + 0.5);
    imageAtomicMax(lampBlocks, p, kind << 30u | (gl_Normal.y > 0.5 ? 1u << 29u : 0u) | uint(light.y * 15.0 + 0.5) << 25u | uint(light.x * 15.0 + 0.5) << 21u
            | q.z << 14u | q.y << 7u | q.x);
    if (kind == 1u) return;
    if (mean.a < 0.9) {
        // A door or trapdoor with windows: some rays go through it, as through leaves.
        if (mean.a > 0.3 && all(greaterThan(abs(corner), vec3(0.96)))) imageAtomicOr(lampFaces, p, CELL_LEAVES);
        return;
    }
    if (middle.a < 0.98) return;
    if (gl_Normal.y > 0.9 && corner.y < 0.96 && min(abs(corner.x), abs(corner.z)) > 0.96) {
        // A top inside the cell: slabs, paths, snow, the lower step of stairs.
        imageAtomicOr(lampFaces, p, uint(clamp(corner.y * 8.0 + 8.5, 0.0, 15.0)) << 24u);
        return;
    }
    // A corner of the block itself, and of a face that lies on its outside?
    if (any(lessThan(abs(corner), vec3(0.96)))) return;
    vec3 n = abs(gl_Normal);
    int axis = n.x > 0.9 ? 0 : n.y > 0.9 ? 1 : n.z > 0.9 ? 2 : -1;
    if (axis < 0) return;
    vec2 side = axis == 0 ? corner.yz : axis == 1 ? corner.xz : corner.xy;
    int face = axis * 2 + (corner[axis] > 0.0 ? 1 : 0);
    int which = (side.x > 0.0 ? 1 : 0) + (side.y > 0.0 ? 2 : 0);
    imageAtomicOr(lampFaces, p, 1u << uint(face * 4 + which));
}
#endif
float squeeze(vec2 p) { return length(p) * 0.90 + 0.10; }
void main() {
    uv = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    tint = gl_Color;
    block = int(mc_Entity.x + 0.5);
    vec4 view = gl_ModelViewMatrix * gl_Vertex;
#ifdef LAMP_VOLUME
    fillVolume((shadowModelViewInverse * view).xyz);
#endif
    if (WAVING > 0.0 && block >= 10002 && block <= 10010 && block != 10006 && block != 10009) {
        loadWeather();
        vec3 world = (shadowModelViewInverse * view).xyz;
        float open = smoothstep(0.45, 0.95, sat((gl_TextureMatrix[1] * gl_MultiTexCoord1).y * 1.0667 - 0.0333));
        bool top = gl_MultiTexCoord0.y < mc_midTexCoord.y;
        float stiff = block == 10002 ? 0.28 : block == 10010 ? 0.35 : block == 10005 ? (top ? 1.5 : 0.8) : (top ? 0.8 : 0.0);
        world += waveOffset(world + cameraPosition, open, stiff);
        view = shadowModelView * vec4(world, 1.0);
    }
    gl_Position = gl_ProjectionMatrix * view;
    gl_Position.xy /= squeeze(gl_Position.xy);
    gl_Position.z *= 0.25;
}
#endif
#ifdef FSH
uniform sampler2D gtexture;
in vec2 uv;
in vec4 tint;
flat in int block;
/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;
void main() {
    // Water lets the light through. The mark tells lib/light.glsl to work out what happens to it on the way down.
    if (block == 10008) discard;
    if (block == 10001) {
        outColor = vec4(1.0, 0.0, 1.0, 1.0);
        return;
    }
    vec4 color = texture(gtexture, uv) * tint;
    if (color.a < 0.1) discard;
    outColor = color;
}
#endif
