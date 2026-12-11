// Which groups of 4x4x4 cells hold anything at all? (lib/voxels.glsl)
#include "/lib/common.glsl"
#include "/lib/lamps.glsl"
#include "/lib/voxels.glsl"
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
#if defined LAMP_VOLUME && defined RAY_TRACING_ON
#if COLORED_LIGHT_RANGE == 48
const ivec3 workGroups = ivec3(6, 4, 6);
#elif COLORED_LIGHT_RANGE == 64
const ivec3 workGroups = ivec3(8, 4, 8);
#elif COLORED_LIGHT_RANGE == 96
const ivec3 workGroups = ivec3(12, 6, 12);
#else
const ivec3 workGroups = ivec3(16, 8, 16);
#endif
layout(r32ui) readonly uniform uimage3D lampFaces;
layout(r32ui) writeonly uniform uimage3D voxelGroups;
void main() {
    ivec3 g = ivec3(gl_GlobalInvocationID);
    uint any_ = 0u;
    for (int i = 0; i < 64 && any_ == 0u; i++) any_ = imageLoad(lampFaces, g * 4 + ivec3(i & 3, (i >> 2) & 3, i >> 4)).r;
    imageStore(voxelGroups, g, uvec4(any_ != 0u ? 1u : 0u));
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
