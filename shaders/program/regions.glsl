// Which lamps can reach a region of the volume? With more than fit, every frame keeps other ones, all with the same chance.
#include "/lib/common.glsl"
#include "/lib/lamps.glsl"
#include "/lib/voxels.glsl"
#if defined LAMP_VOLUME && defined RAY_TRACING_ON
#include "/lib/lamplist.glsl"
layout(local_size_x = 1) in;
#if COLORED_LIGHT_RANGE == 48
const ivec3 workGroups = ivec3(6, 4, 6);
#elif COLORED_LIGHT_RANGE == 64
const ivec3 workGroups = ivec3(8, 4, 8);
#elif COLORED_LIGHT_RANGE == 96
const ivec3 workGroups = ivec3(12, 6, 12);
#else
const ivec3 workGroups = ivec3(16, 8, 16);
#endif
void main() {
    ivec3 r = ivec3(gl_GlobalInvocationID);
    int region = r.x + REGIONS.x * (r.y + REGIONS.y * r.z);
    vec3 low = vec3(r * REGION), high = low + float(REGION);
    uint found = 0u;
    uint seed = uint(frameCounter) * 7919u + uint(region) * 104729u;
    for (uint i = 0u; i < lampTotal; i++) {
        uint a = lamps[i].x;
        vec3 p = vec3(a & 255u, (a >> 8u) & 255u, (a >> 16u) & 255u) + 0.5;
        vec3 away = p - clamp(p, low, high);
        if (dot(away, away) > sqr(lampReach(float((a >> 24u) & 15u)))) continue;
        uint slot = found++;
        if (slot >= uint(REGION_LAMPS)) {
            seed = seed * 1664525u + 1013904223u;
            slot = (seed >> 8u) % found;
            if (slot >= uint(REGION_LAMPS)) continue;
        }
        nearLamps[region * REGION_LAMPS + int(slot)] = i;
    }
    nearCount[region] = found;
}
#else
layout(local_size_x = 1) in;
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
