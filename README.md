# Climora Shaders

A realistic shader pack for [Iris](https://www.curseforge.com/minecraft/mc-mods/irisshaders), made for the weather of
[Climora](https://www.curseforge.com/minecraft/mc-mods/climora).

Every other shader pack knows one thing about the weather: how hard it rains next to the camera. So their skies
ignore Climora, and rain falls from a clear sky while a storm cloud hangs over a dry field. Climora Shaders reads the
local weather straight from the mod and draws exactly that: clouds where the clouds are, a curtain of rain where it
rains, fog where it is foggy, waves and leaves going with the wind.

## Two versions, one project

| File | For |
|---|---|
| `ClimoraShaders-0.3.zip` | The full pack, with ray tracing. |
| `ClimoraShaders-Lite-0.3.zip` | The same pack with ray tracing off in every profile, for slower graphics cards. |

Both are on the **Files** tab: pick the one for your graphics card. Everything else is the same in both, and ray
tracing can be switched on or off in either one under *Shader Pack Settings → Ray tracing*.

## Sky and clouds

- **Volumetric clouds** exactly where the mod's clouds are: the same banks, gaps and towers, the same for every player
  on a server. They cast shadows on the ground, the water and the haze.
- **Physical sky:** sunsets, stars, cirrus, the moon between the clouds.
- **Rain curtains** under showers, a **rainbow** opposite the sun, snowfall and morning fog where the mod has them.
- The ground is **wet only where it actually rains**, and puddles mirror the sky.
- Leaves, grass and waves follow Climora's wind: its direction, strength and gusts.

## Ray tracing

No RTX card needed. Light from the sky and the sun bounces off walls and takes their colour, rooms are lit through
their windows, torches and lamps cast soft shadows, and reflections show blocks that are not on the screen. Three modes:
off, half resolution (default) and full resolution.

## Water

- Waves that move like real ones and grow with the wind.
- Real **refraction:** the bottom bends and shifts under the surface; from below, the surface is a window overhead and a
  mirror further off.
- Water swallows red light first and takes the tint of its biome.
- Waves gather sunlight into **patterns on the bottom** and shafts of light under water.

## Coloured light

Every lamp shines in its own colour: blue soul fire, red redstone, each froglight and candle its own. Light spreads
from block to block, walls stop it, stained glass colours it, and two colours mix where they meet. Lamps from other
mods take the colour of their texture. The air around lamps glows in rain and fog.

## Profiles and performance

Four profiles, Low to Ultra, and 48 settings. Measured on an RTX 4070 SUPER at 1920×1080:

| Profile | Frames per second | Ray tracing |
|---|---|---|
| Low | 290–580 | off |
| Medium | 190–380 | half resolution |
| High | 135–320 | half resolution, reflections off the screen |
| Ultra | 80–160 | full resolution |

## Requirements

- Minecraft 1.21.1, Fabric or NeoForge.
- [Iris](https://www.curseforge.com/minecraft/mc-mods/irisshaders) 1.8 or newer, with [Sodium](https://www.curseforge.com/minecraft/mc-mods/sodium).
- [Climora](https://www.curseforge.com/minecraft/mc-mods/climora) 0.3 or newer for the synchronised sky. Without it the
  pack still works, with a sky that follows the vanilla weather.
- Ray tracing and coloured light need OpenGL 4.3, so they are not available on macOS. Everything else works there.
- OptiFine is not supported.

## Install

1. Install Iris and Sodium.
2. Put the zip into the `shaderpacks` folder.
3. Choose it in *Options → Video Settings → Shader Packs*.

## Links

- [Website and wiki](https://krona04.github.io/climora/shaders.html): every setting, screen by screen.
- [For shader pack authors](https://krona04.github.io/climora/wiki/shader-api.html): read Climora's weather from your own pack.
- [Source code and issues](https://github.com/krona04/climora)
- [Support on Ko-fi](https://ko-fi.com/krona04)

Written from scratch for Climora. MIT licence.