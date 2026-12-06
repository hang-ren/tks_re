# Pet asset QA report

Date: 2026-12-05

Scope: nine Wild-PC animal species and fourteen skill/capture effect sprites, delivered as 3D source + GLB + orthographic 2D atlases. No battle or story code was changed. No Git commit was created.

## Verdict

**SHIP WITH NOTES** for the asset library; **NO-SHIP** for direct gameplay integration until a Godot playback probe and a second creature-readability pass are complete.

## Verified

| Gate | Result |
|---|---|
| 3D source scenes | 9 `.blend` files, each with a low-poly mesh, coat texture, and 21-bone rig |
| Mesh budget | 680–1,720 triangles per species, within the low-poly creature range |
| Deformation | 20 deform joints sampled on translation, rotation, and scale in every exported clip; frame-difference checks confirm moving frames in all five actions |
| GLB exports | 9 files; each has exactly five own-named clips: `idle`, `move`, `attack`, `hit`, `death`; exported with action filters removed and clean class slots |
| Orthographic renders | 3,024 RGBA frames: 8 directions × 42 frames per species |
| Species sprite atlases | 45 files, 256 × 224 cells, eight direction columns |
| Skill/capture atlases | 14 files, eight frames each, RGBA |
| PhotoCraft pass | Brightness/contrast + vibrance applied to all 45 species and 14 effect atlases |
| Alpha/edge checks | All source frames RGBA and nonblank; the assembled 45 species atlases pass cell-boundary checks |
| Godot GLB parser | `wolf.glb` parsed through `GLTFDocument`: 1 mesh, 1 skeleton, 1 AnimationPlayer, 5 clips; batch GLBs statically checked for root names and own clips |
| Manifest | Single manifest records species, dimensions, directions, frame counts, FPS, anchors, actions, GLB paths, and skill frames |

## Notes and remaining work

1. **Godot atlas playback is not yet validated.** The GLB import was tested; the new 2D atlas layout is deliberately not wired into the existing JVG renderer.
2. **Silhouette pass recommended.** The nine species are visually distinguishable, but the spider, winged serpent and dragon benefit from a second silhouette/proportion pass before final shipping.
3. **Anchor divergence is documented.** Wolf ground anchor projects at `[128, 180]`; the other species project at `[128, 151–158]` because their camera framing is wider. The manifest carries the correct per-species anchor; do not use one global anchor for all species.
4. **Design/art audit found no rule conflict.** The design document defines species and skill behavior, not sprite dimensions. The delivery size and eight-direction layout are asset-pipeline recommendations.
5. **No direct 3D switch.** GLB is an authoring/export artifact; the game remains 2D and the runtime assets are the orthographic sprite atlases.
