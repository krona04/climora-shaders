// The world around the camera as cells of one block, filled in by the shadow pass (program/shadow.glsl), and rays through it.
//
// lampFaces   bits 0-23: corners of the six faces (order -x +x -y +y -z +z, four bits each); a face with all four is closed.
//             24-27: height of a top inside the cell (slab, path, snow), in 16ths. 28 surface of water, 29 full block that
//             shines, 30 leaves, 31 coloured glass.
// lampBlocks  bits 30-31 kind: 3 shines, 2 coloured glass, 1 leaves, 0 anything else.
//             Shining and glass: 24-27 light level, 0-23 colour. Others: 29 seen from above, 25-28 sky light, 21-24 block
//             light, 0-20 colour, seven bits each. Colours are square roots.
// voxelGroups 1 for every group of 4x4x4 cells that holds anything: rays jump over the others.
// voxelLight light the rays found in front of surfaces, kept over frames: rays that meet a block take it from here, so light
//             bounces on as often as it likes and never through a door the game itself lets light through. The volume
//             wraps around the world instead of moving with the camera; w tells which round of it a cell belongs to.
// voxelSprites where the picture of the block lies in the atlas: 14 bits across, 14 bits down, 28-30 log2 of its size less 3,
//             31 the picture of a side.
const uint CELL_WATER = 1u << 28u, CELL_SHINES = 1u << 29u, CELL_LEAVES = 1u << 30u, CELL_GLASS = 1u << 31u;

#if defined LAMP_VOLUME && defined RAY_TRACING_ON
// Lamps near every region of 16 blocks, so a surface can ask them one by one.
const int REGION = 16, REGION_LAMPS = 64, MOST_LAMPS = 16384;
const ivec3 REGIONS = LAMP_SIZE / REGION;
#endif

#if defined LAMP_VOLUME && defined FSH
uniform usampler3D lampFacesSampler, lampBlocksSampler;
#ifdef RAY_TRACING_ON
uniform usampler3D voxelGroupsSampler;
#endif
#ifdef RT_REFLECTIONS
uniform usampler3D voxelSpritesSampler;
uniform sampler2D blockAtlas;
#endif

struct Hit {
    bool found;
    float t;
    vec3 at;       // in cells of the volume
    ivec3 cell;
    vec3 normal;
    vec3 tint;     // of coloured glass on the way
    float wet;     // blocks of water on the way
};

/** Where a cell of the volume is kept in voxelLight, and the round it belongs to. */
ivec3 keptCell(ivec3 c, out float round_) {
    ivec3 a = c + ivec3(floor(cameraPosition)) - LAMP_SIZE / 2;
    ivec3 kept = ((a % LAMP_SIZE) + LAMP_SIZE) % LAMP_SIZE;
    ivec3 r = (a - kept) / LAMP_SIZE;
    round_ = float((r.x * 3 + r.y * 7 + r.z * 5) & 1023) + 1.0;
    return kept;
}
vec3 toCells(vec3 world) { return world + fract(cameraPosition) + vec3(LAMP_SIZE / 2); }
vec3 fromCells(vec3 p) { return p - fract(cameraPosition) - vec3(LAMP_SIZE / 2); }
bool inVolume(ivec3 p) { return all(greaterThanEqual(p, ivec3(0))) && all(lessThan(p, LAMP_SIZE)); }
/** 1 inside the volume, 0 at its edge. */
float volumeShare(vec3 world) {
    vec3 edge = abs(world / vec3(LAMP_SIZE)) * 2.0;
    return 1.0 - smoothstep(0.78, 0.94, max(edge.x, max(edge.y, edge.z)));
}
bool closedFace(uint cell, int face) { return ((cell >> uint(face * 4)) & 15u) == 15u; }
vec3 glassColor(ivec3 c) {
    uint b = texelFetch(lampBlocksSampler, c, 0).r;
    vec3 q = vec3(b & 255u, (b >> 8u) & 255u, (b >> 16u) & 255u) / 255.0;
    return q * q;
}

#ifdef RAY_TRACING_ON
/** Walks from cell to cell until something is in the way. target is a cell that ends the walk without a hit. */
Hit traceCells(vec3 o, vec3 d, float far, int steps, ivec3 target, float chance) {
    Hit h = Hit(false, far, vec3(0.0), ivec3(0), vec3(0.0), vec3(1.0), 0.0);
    d = mix(d, vec3(1e-5), lessThan(abs(d), vec3(1e-5)));
    ivec3 c = ivec3(floor(o)), s = ivec3(sign(d)), ahead = max(s, ivec3(0)), group = ivec3(-1);
    if (!inVolume(c)) return h;
    vec3 inverse = 1.0 / d;
    uint here = texelFetch(lampFacesSampler, c, 0).r;
    float t = 0.0, waterFrom = -1.0;
    int axis = 1;
    for (int i = 0; i < steps; i++) {
        if (group != c >> 2) {
            group = c >> 2;
            if (texelFetch(voxelGroupsSampler, group, 0).r == 0u) {
                vec3 out_ = (vec3((group + ahead) * 4) - o) * inverse;
                axis = out_.x < out_.y ? (out_.x < out_.z ? 0 : 2) : (out_.y < out_.z ? 1 : 2);
                t = out_[axis];
                if (t > far) { t = far; break; }
                c = clamp(ivec3(floor(o + d * t)), group * 4, group * 4 + 3);
                c[axis] = s[axis] > 0 ? group[axis] * 4 + 4 : group[axis] * 4 - 1;
                if (!inVolume(c) || c == target) break;
                here = texelFetch(lampFacesSampler, c, 0).r;
                // Straight into the next group: is its first cell in the way?
                group = ivec3(-1);
                if (closedFace(here, axis * 2 + (s[axis] > 0 ? 0 : 1)) || (here & CELL_SHINES) != 0u) {
                    h.found = true;
                    h.normal[axis] = -float(s[axis]);
                    break;
                }
                continue;
            }
        }
        vec3 next = (vec3(c + ahead) - o) * inverse;
        float leave = min(next.x, min(next.y, next.z));
        uint top = (here >> 24u) & 15u;
        if (top > 0u) {
            float y = float(c.y) + float(top) / 16.0;
            if (i > 0 && o.y + d.y * t < y) {
                h.found = true;
                h.normal[axis] = -float(s[axis]);
                break;
            } else if (d.y < 0.0) {
                float at = (y - o.y) * inverse.y;
                if (at >= t - 1e-4 && at <= leave && at > 1e-3) {
                    h.found = true;
                    h.normal = vec3(0.0, 1.0, 0.0);
                    t = at;
                    break;
                }
            }
        }
        axis = next.x < next.y ? (next.x < next.z ? 0 : 2) : (next.y < next.z ? 1 : 2);
        if (leave > far) { t = far; break; }
        int face = axis * 2 + ahead[axis];
        bool stop = closedFace(here, face);
        t = leave;
        if ((here & CELL_WATER) != 0u && waterFrom < 0.0) {
            if (d.y > 0.0) h.wet = t; else waterFrom = t;
        }
        if (!stop) {
            c[axis] += s[axis];
            if (c == target || !inVolume(c)) break;
            here = texelFetch(lampFacesSampler, c, 0).r;
            stop = closedFace(here, face ^ 1) || (here & CELL_SHINES) != 0u;
            if (!stop && (here & CELL_LEAVES) != 0u) {
                chance = fract(chance + 0.61803399);
                stop = chance < 0.62;
            }
            if ((here & CELL_GLASS) != 0u) h.tint *= glassColor(c);
        }
        if (stop) {
            h.found = true;
            h.normal[axis] = -float(s[axis]);
            break;
        }
    }
    h.t = t;
    h.cell = c;
    h.at = o + d * t;
    if (waterFrom >= 0.0) h.wet = max(t - waterFrom, 0.0);
    return h;
}
#endif

/** What the block that was hit is: its colour, and the light of the game on it (x lamps, y sky). */
vec3 hitAlbedo(Hit h, out vec2 level, out float shines) {
    uint b = texelFetch(lampBlocksSampler, h.cell, 0).r;
    uint kind = b >> 30u;
    shines = 0.0;
    vec3 c;
    if (kind >= 2u) {
        c = vec3(b & 255u, (b >> 8u) & 255u, (b >> 16u) & 255u) / 255.0;
        level = vec2(1.0);
        if (kind == 3u) shines = float((b >> 24u) & 15u) / 15.0;
    } else {
        c = vec3(b & 127u, (b >> 7u) & 127u, (b >> 14u) & 127u) / 127.0;
        level = vec2((b >> 21u) & 15u, (b >> 25u) & 15u) / 15.0;
    }
    c *= c;
    return c;
}

#ifdef RT_REFLECTIONS
/** The same with the picture of the block on it. */
vec3 hitTexture(Hit h, vec3 albedo) {
    uint s = texelFetch(voxelSpritesSampler, h.cell, 0).r;
    if (s == 0u) return albedo;
    vec2 size = vec2(textureSize(blockAtlas, 0));
    float edge = exp2(float((s >> 28u) & 7u) + 3.0);
    vec3 f = fract(h.at);
    vec2 q = abs(h.normal.y) > 0.5 ? f.xz : vec2(abs(h.normal.x) > 0.5 ? f.z : f.x, 1.0 - f.y);
    vec2 middle = vec2(s & 16383u, (s >> 14u) & 16383u);
    vec2 uv = (middle + (clamp(q, 0.02, 0.98) - 0.5) * edge) / size;
    vec4 here = textureLod(blockAtlas, uv, h.t > 24.0 ? 1.0 : 0.0);
    vec4 mean = textureLod(blockAtlas, middle / size, 3.0);
    if (here.a < 0.3) return albedo * 0.5;
    return albedo * clamp(toLinear(here.rgb) / max(toLinear(mean.rgb), 0.01), 0.0, 3.0);
}
#endif
#endif
