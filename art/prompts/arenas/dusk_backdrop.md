# Dusk sky and city backdrop (issue #455)

No AI image is used in this version, so nothing here needs the Steam AI disclosure yet.
Sky (`assets/arenas/dusk_sky.gdshader`), skyline (`assets/arenas/skyline.gdshader`,
`scenes/match/arena_skyline.gd`), ferris wheel and pier lights are all procedural.
Look target: `art/concept/Neon Raccoon Boardwalk Arena.png`.

## Optional upgrade: a painted skyline panorama
If the procedural skyline reads too plain, generate a panorama and replace the box ring with
a ring of cards. Attach the concept art as reference. Log the chosen output below.

Prompt 1 (skyline strip):
> Seamless horizontal tile, 4096x512 pixels, a distant city skyline silhouette at dusk seen from a
> rooftop: dark purple and navy high-rise buildings with warm orange, pink and teal lit windows,
> hazy orange glow at the base, transparent or flat purple-orange gradient sky above, no people,
> no text, no logos, left and right edges match exactly. Match the attached concept art's palette.

Prompt 2 (sky panorama):
> Seamless equirectangular 2048x1024 dusk sky: deep indigo at the top to magenta to burning orange
> at the horizon, thin streaky clouds lit pink from below, a few faint stars, empty horizon, no
> buildings, no sun disc, no text.

| Date | Tool | Prompt | Output kept |
|------|------|--------|-------------|
| - | - | not used yet | - |
