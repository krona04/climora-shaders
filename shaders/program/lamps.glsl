// Spreads the light of lamps through the volume of lib/lamps.glsl: every cell takes the mean of its neighbours, except
// through closed faces. Runs twice after the shadow pass; the first time it also moves the light of the last frame along
// with the camera.
#include "/lib/common.glsl"
#include "/lib/lamps.glsl"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
#ifdef LAMP_VOLUME
#if COLORED_LIGHT_RANGE == 48
const ivec3 workGroups = ivec3(12, 8, 12);
#elif COLORED_LIGHT_RANGE == 64
const ivec3 workGroups = ivec3(16, 8, 16);
#elif COLORED_LIGHT_RANGE == 96
const ivec3 workGroups = ivec3(24, 12, 24);
#else
const ivec3 workGroups = ivec3(32, 16, 32);
#endif
layout(r32ui) readonly uniform uimage3D lampFaces;
layout(r32ui) readonly uniform uimage3D lampBlocks;
#ifdef FIRST_STEP
layout(rgba16f) readonly uniform image3D lampField;
layout(rgba16f) writeonly uniform image3D lampFieldBack;
#define FROM lampField
#define TO lampFieldBack
#else
layout(rgba16f) readonly uniform image3D lampFieldBack;
layout(rgba16f) writeonly uniform image3D lampField;
#define FROM lampFieldBack
#define TO lampField
#endif

bool within(ivec3 p) { return all(greaterThanEqual(p, ivec3(0))) && all(lessThan(p, LAMP_SIZE)); }
/** Faces in the order -x +x -y +y -z +z; a face is closed where all of its four corners were drawn. */
bool closed(uint faces, int face) { return ((faces >> uint(face * 4)) & 15u) == 15u; }

void main() {
    ivec3 p = ivec3(gl_GlobalInvocationID);
    uint block = imageLoad(lampBlocks, p).r;
    uint kind = block >> 30u;
    vec3 color = vec3(block & 255u, (block >> 8u) & 255u, (block >> 16u) & 255u) / 255.0;
    if (kind == 3u) {
        float level = float((block >> 24u) & 15u) / 15.0;
        imageStore(TO, p, vec4(color * color * (0.05 + level * level), 1.0));
        return;
    }
    uint faces = imageLoad(lampFaces, p).r;
#ifdef FIRST_STEP
    ivec3 moved = ivec3(floor(cameraPosition) - floor(previousCameraPosition));
#else
    const ivec3 moved = ivec3(0);
#endif
    const ivec3 AROUND[6] = ivec3[6](ivec3(-1, 0, 0), ivec3(1, 0, 0), ivec3(0, -1, 0), ivec3(0, 1, 0), ivec3(0, 0, -1), ivec3(0, 0, 1));
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        if (closed(faces, i)) continue;
        ivec3 q = p + AROUND[i];
        if (!within(q) || !within(q + moved) || closed(imageLoad(lampFaces, q).r, i ^ 1)) continue;
        sum += imageLoad(FROM, q + moved).rgb;
    }
    vec3 light = sum / 6.0 * 0.975;
    if (kind == 2u) light *= color * color;   // stained glass
    else if (kind == 1u) light *= 0.8;        // leaves
    if (any(isnan(light)) || any(isinf(light))) light = vec3(0.0);
    imageStore(TO, p, vec4(min(light, 8.0), 1.0));
}
#else
const ivec3 workGroups = ivec3(1, 1, 1);
void main() {}
#endif
