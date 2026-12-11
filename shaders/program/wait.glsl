// Iris waits for writes to the light volume only after a compute program, so this one stands between the shadow pass that
// fills it and the first program that reads it. It also closes the list of lamps and starts the next one.
#include "/lib/common.glsl"
#include "/lib/lamps.glsl"
#include "/lib/voxels.glsl"
layout(local_size_x = 1) in;
const ivec3 workGroups = ivec3(1, 1, 1);
#if defined LAMP_VOLUME && defined RAY_TRACING_ON
#include "/lib/lamplist.glsl"
void main() {
    lampTotal = min(lampCount, uint(MOST_LAMPS));
    lampCount = 0u;
}
#else
void main() {}
#endif
