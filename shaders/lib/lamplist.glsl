// All lamps of the volume, and for every region of it which of them are near. Filled by the shadow pass.
layout(std430, binding = 0) buffer LampList {
    uint lampCount, lampTotal, lampSpare0, lampSpare1;
    uvec2 lamps[MOST_LAMPS];      // x: cell, 8 bits each, and level; y: colour, square roots
    uint nearCount[2048];
    uint nearLamps[2048 * REGION_LAMPS];
};
