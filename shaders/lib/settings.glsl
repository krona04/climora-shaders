// Climora Shaders: everything the player can change. Names and texts are in /lang.

// --- Shadows
const int shadowMapResolution = 2048; // [1024 1536 2048 3072 4096 6144]
const float shadowDistance = 160.0; // [80.0 112.0 160.0 224.0 320.0]
#define SHADOW_SAMPLES 10 // [4 6 10 16 24]
#define SHADOW_SOFTNESS 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0]

// --- Sky and clouds
#define CLOUDS
#define CLOUD_STEPS 24 // [12 16 24 36 48]
#define CLOUD_THICKNESS 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define CLOUD_SHADOWS
#define CIRRUS
#define STARS 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define RAINBOW

// --- Weather
#define WEATHER_FOG 1.0 // [0.0 0.5 0.75 1.0 1.25 1.5]
#define HAZE 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0]
#define FOG_STEPS 12 // [6 8 12 18 26]
#define WET_SURFACES
#define PUDDLES 1.0 // [0.0 0.5 1.0 1.5]
#define WAVING 1.0 // [0.0 0.5 1.0 1.5 2.0]

// --- Ray tracing
#define RAY_TRACING 1 // [0 1 2]
#define RT_STEPS 64 // [32 48 64 96 128]
#define LAMP_SHADOWS
#define RT_REFLECTIONS

// --- Light
#define SUN_BRIGHTNESS 1.0 // [0.5 0.75 1.0 1.25 1.5]
#define AMBIENT_BRIGHTNESS 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define NIGHT_BRIGHTNESS 1.0 // [0.25 0.5 1.0 1.5 2.0 3.0]
#define BLOCK_LIGHT 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
#define BLOCK_LIGHT_WARMTH 1.0 // [0.0 0.5 1.0 1.5]
#define HAND_LIGHT
#define COLORED_LIGHT
#define COLORED_LIGHT_RANGE 64 // [48 64 96 128]
#define COLORED_LIGHT_STRENGTH 1.0 // [0.25 0.5 0.75 1.0]
#define LAMP_GLOW 1.0 // [0.0 0.5 1.0 1.5 2.0 3.0]
#define AMBIENT_OCCLUSION
#define AO_STRENGTH 1.0 // [0.5 1.0 1.5 2.0]
#define CAVE_LIGHT 1.0 // [0.0 0.5 1.0 2.0 4.0]

// --- Materials
#define AUTO_BUMP 0.6 // [0.0 0.3 0.6 1.0 1.5]
#define REFLECTIONS
#define REFLECTION_STEPS 20 // [10 14 20 32 48]

// --- Water
#define WATER_WAVES 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define WATER_CLARITY 1.0 // [0.5 0.75 1.0 1.5 2.0]
#define CAUSTICS

// --- Camera
#define TAA
#define SHARPNESS 0.4 // [0.0 0.2 0.4 0.6 0.8 1.0]
#define BLOOM 1.0 // [0.0 0.5 1.0 1.5 2.0]
#define EXPOSURE 1.0 // [0.5 0.65 0.8 1.0 1.25 1.5 2.0]
#define SATURATION 1.0 // [0.6 0.8 0.9 1.0 1.1 1.2 1.4]
#define CONTRAST 1.0 // [0.8 0.9 1.0 1.1 1.2]
#define VIGNETTE 0.5 // [0.0 0.25 0.5 1.0]

const float sunPathRotation = -32.0; // [-60.0 -45.0 -32.0 -20.0 0.0 20.0 32.0 45.0 60.0]
const float shadowDistanceRenderMul = 1.0;
// The land this near is always drawn into the shadow pass: it fills the volume of coloured light.
#if COLORED_LIGHT_RANGE == 48
const float voxelDistance = 48.0;
#elif COLORED_LIGHT_RANGE == 64
const float voxelDistance = 64.0;
#elif COLORED_LIGHT_RANGE == 96
const float voxelDistance = 96.0;
#else
const float voxelDistance = 128.0;
#endif
const float shadowIntervalSize = 2.0;
const float ambientOcclusionLevel = 1.0;
const float wetnessHalflife = 120.0;
const float drynessHalflife = 60.0;
const float eyeBrightnessHalflife = 4.0;
