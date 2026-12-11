// Plants move with the wind of the mod: the same gusts that carry arrows and tear off leaves.
vec3 waveOffset(vec3 world, float strength, float stiffness) {
    float speed = length(clWind);
    vec2 along = speed > 0.1 ? clWind / speed : vec2(1.0, 0.0);
    float power = sat(speed / 22.0);
    vec2 p = world.xz - clBlown * 1.4;
    // Gusts cross the field as broad waves; every plant trembles on its own as well.
    float gust = noise2(p * 0.07) * 0.75 + noise2(p * 0.21) * 0.35;
    float bend = power * (0.35 + 1.1 * gust);
    float phase = hash12(floor(world.xz)) * TAU;
    // A fixed rate: scaling time by the wind would jump the phase every time a gust comes or goes.
    float rate = frameTimeCounter * 4.2 + phase;
    vec2 tremble = vec2(sin(rate + world.y * 1.3), cos(rate * 0.83 + world.x * 0.7)) * (0.035 + 0.10 * bend);
    vec2 push = along * bend * 0.42 + tremble;
    vec2 xz = push * strength * stiffness * WAVING;
    return vec3(xz.x, -dot(xz, xz) * 0.6 + sin(rate * 0.7 + world.x) * 0.012 * stiffness * strength, xz.y);
}
