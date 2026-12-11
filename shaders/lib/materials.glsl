// What a block is made of. The numbers come from block.properties.
struct Material { float smoothness; float metal; float emission; int id; };

/** metal: below 0.9 the reflection at a right angle, above it a metal with the colour of its texture. */
Material materialOf(int block, vec3 albedo, bool lampLit) {
    Material m = Material(0.12, 0.02, 0.0, MAT_DEFAULT);
    float l = luma(albedo);
    float bright = max(albedo.r, max(albedo.g, albedo.b));
    if (block == 10002) m = Material(0.28, 0.02, 0.0, MAT_LEAVES);
    else if (block == 10003 || block == 10004 || block == 10005 || block == 10010 || block == 10040) m = Material(0.22, 0.02, 0.0, MAT_PLANT);
    else if (block == 10006) m = Material(0.90, 0.02, 0.0, MAT_ICE);
    else if (block == 10009) m = Material(0.93, 0.02, 0.0, MAT_ICE);
    else if (block >= 10100 && block < 10120) m = Material(0.45, 0.03, 0.30 + 0.70 * l, MAT_DEFAULT);
    else if (block >= 10120 && block < 10140) m = Material(0.15, 0.02, smoothstep(0.35, 0.85, bright) * smoothstep(0.25, 0.6, albedo.r), MAT_DEFAULT);
    else if (block == 10022) m = Material(0.20, 0.02, 0.35 + 0.65 * l, MAT_DEFAULT);
    else if (block >= 10140 && block < 10150) m = Material(0.15, 0.02, smoothstep(0.30, 0.75, bright), MAT_DEFAULT);
    else if (block == 10030) m = Material(0.80 + 0.12 * l, 0.95, 0.0, MAT_METAL);
    else if (block == 10031) m = Material(0.76 + 0.14 * l, 0.04, 0.0, MAT_DEFAULT);
    else if (block == 10032) m = Material(0.90, 0.10, 0.0, MAT_DEFAULT);
    else if (block == 10033) m = Material(0.30 + 0.15 * l, 0.03, 0.0, MAT_DEFAULT);
    else if (block == 10034) m = Material(0.35 + 0.25 * l, 0.02, 0.0, MAT_DEFAULT);
    return m;
}
