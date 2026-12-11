// The clear sky of this frame, as a small picture of all directions (colortex4).
#include "/lib/common.glsl"
#include "/lib/atmosphere.glsl"
#ifdef VSH
out vec2 uv;
void main() { uv = gl_MultiTexCoord0.xy; gl_Position = ftransform(); }
#endif
#ifdef FSH
in vec2 uv;
/* RENDERTARGETS: 4 */
layout(location = 0) out vec4 outSky;
void main() {
    vec3 d = skyDirection(uv);
    vec3 sun = sunDirection();
    // Below the horizon the haze goes on; it is only seen past the edge of the world.
    vec3 up = normalize(vec3(d.x, max(d.y, 0.0), d.z));
    vec3 color = scatterSky(up, sun, SUN_LIGHT * SUN_BRIGHTNESS);
    color += scatterSky(up, -sun, MOON_LIGHT * NIGHT_BRIGHTNESS * moonBrightness()) * smoothstep(0.10, -0.12, sun.y);
    color += vec3(0.0007, 0.0011, 0.0021) * NIGHT_BRIGHTNESS * (1.0 + 1.5 * (1.0 - up.y));
    if (d.y < 0.0) color *= mix(1.0, 0.35, smoothstep(0.0, -0.5, d.y));
    outSky = vec4(max(color, 0.0), 1.0);
}
#endif
