# Leech specimen jar

The final set was rendered in Blender 5.3.1, Cycles OptiX on an RTX 5090, with 1,024 samples and OpenImageDenoise. All 11 frames took 17.777 s in one Blender process, excluding transfer.

All coordinates are 2× pixels, measured from the top left. The canvas is **352 × 440** (176 × 220 points at 2×). PNGs contain straight-alpha sRGB RGBA. Use normal source-over blending. Premultiply once on upload if the renderer expects premultiplied textures.

## Fill geometry

| Feature | Pixels |
|---|---|
| Liquid bounds | x = 66 to 286, center 176 |
| Empty / full centerline | y = 396 / 124 |
| Graduations, bottom to top | y = 328, 260, 192, 124 |
| Usable height | 272 |
| Surface and base | 220 × 32; radii 110, 16 |
| Plug end / glass foot | y = 92 / 424 |
| Contact shadow | y = 416 to 438 |

Let `b` and `t` be the visible blood and ash heights, with `0 ≤ b + t ≤ 272`. For fractional quantities, round the blood and total heights once, then subtract to get `t`. Set `B = 396 - b` and `T = B - t`. Skip a liquid's base, column, and surface when its height is zero. Omit bubbles when blood is absent.

| Paint order | PNG | Size | Destination (x, y) and contents |
|---:|---|---|---|
| 1 | `jar_back.png` | 352 × 440 | (0, 0) — rear wall and lip, interior shading, well, underside, contact shadow |
| 2 | `liquid_blood_base.png` | 220 × 32 | (66, 380) — curved lower edge |
| 3 | `liquid_blood_col.png` | 220 × 272 | (66, B) — use the **bottom** `b` rows, starting at source y = `272 - b` |
| 4 | `bubble.png` | 16 × 16 | Position within the blood; clip to its shape |
| 5 | `liquid_trash_base.png` | 220 × 32 | (66, B − 16) — frosted bottom, covered by the crimson surface in mixed fills |
| 6 | `liquid_trash_col.png` | 220 × 272 | (66, T) — use the **top** `t` rows, starting at source y = 0 |
| 7 | `liquid_blood_meniscus.png` | 220 × 32 | (66, B − 16) — wet crimson interface |
| 8 | `liquid_trash_meniscus.png` | 220 × 32 | (66, T − 16) — smooth matte ash with a pale bevel |
| 9 | `jar_stopper.png` | 160 × 96 | (96, 8) — fluted smoked-glass knob, flange and ground plug |
| 10 | `jar_front.png` | 352 × 440 | (0, 0) — collar, shoulder, highlight ribbons, four etched marks and beveled foot |

Keep the column scales at 1:1 when cropping. The blood has a vertical light gradient anchored to the base. The ash's 45° bands have a 14 px perpendicular pitch. Scale the assembled jar as a unit. At very low fills the ellipses overlap; keep their size and paint order.

## Reference and source

`preview.png` is one Cycles camera render with **109 px blood + 68 px ash** (40.07% + 25%), `B = 287`, `T = 219`, without animated bubbles. Compare geometry and hatch registration to this render. The single scene also traces light through the glass, so highlights, the plug, and refracted edges vary slightly from independently composited sprites.

The camera uses the orthographic option in the brief, pitched down 10° with the 85 mm lens setting retained. The model's depth scale is `16 / (110 × sin(10°))`, keeping all ellipses aligned without perspective taper. The liquid pieces use static cylinders and shaded contact surfaces. A cutaway in the preview's ash material exposes the crimson meniscus at the seam; the export disables it for the continuous strip. The ash base has muted bands because the column's bottom pattern phase varies with fill height.

`src/jar.blend` is self-contained. The studio, vessel, etching, UV pattern and materials are native to the file; there are no external textures. Each sprite has its own collection. The closed blood volume uses absorption (4.0), scattering (0.2), a transmitting coated surface and an internal graded light. `src/render_layers.py` switches visibility, renders the whole film gate, then crops to the specified pixels. It preserves all rows of the blood gradient, stabilizes ash coverage and smooths film-alpha noise on flat translucent areas.

Transparent Glass is enabled at a 0.25 roughness threshold. In the central 110 × 176 px barrel region the front averages 1.61% alpha and the back 0.77%. All four etched marks use 0.55 opacity. At their centers the exported front layer measures 0.57 for the lower three and 0.65 at 100%, where the shoulder overlaps the etching.

Run from this directory with Blender 5.3:

```sh
blender -b src/jar.blend --python-exit-code 1 -P src/render_layers.py -- --out . --device OPTIX --samples 1024
```

Use `--device CUDA`, `METAL`, `CPU`, or `AUTO` as appropriate. Add `--only jar_front preview` to regenerate selected files. The script does not save changes to the source blend.

## The light set

`src/jar-light.blend` is the same jar in a bright-field studio, for the app's light look. Only its glass (`jar_back`, `jar_stopper`, `jar_front`) is used, in `app/assets/jar-light/`: glass shows the room, but its liquid renders went grey at the base. The light look's liquids are the dark set's with their shadows lifted instead, by `src/derive.sh` (gamma 1.3 for the blood, 1.24 for the ash), since a bright room lights what sits in it.

- `whiteroom()`: a warm white world (0.86, 0.85, 0.82) at strength 1, the plum and rose fills made neutral and halved, two black flags (hidden from the camera) beyond the frame's left and right so the walls keep crisp dark edges, and the acid etch frosted grey instead of glowing.
- `flag_reflections(0.15)`: glossy rays see the room at 0.15 of its strength, as flags above the set would, so the blood's surface stays crimson instead of mirroring the ceiling.
- The contact card is 0.04 higher (z = −2.311) so its shadow meets the foot. The dark set's `jar_back.png` had its shadow lifted the same 4 px after rendering.

```sh
blender -b src/jar-light.blend --python-exit-code 1 -P src/render_layers.py -- --out ../../app/assets/jar-light --device METAL --samples 512 --only jar_back jar_stopper jar_front
```

## How the app departs from the paint order

- With ash over blood, the app skips the ash base and the blood meniscus, and draws `ash_belly_K.png` at (66, B): the ash's rounded underside down to the near edge's arc, antialiased, with K = round(t mod 19.8) so its stripes carry on from the column. Bubbles rise only to clear of that arc and go without popping.
- `src/derive.sh` makes the belly strips for both sets, the light set's liquids, and the blood column, whose wall highlight it carries down to the bottom (the render stopped it 40 px short, leaving a dark block at the foot; the render is kept as `liquid_blood_col.orig.png`). Run it after rendering either set.
- A moving surface deepens (its ellipse grows taller, up to 30%) but never widens, so it stays inside the glass.
