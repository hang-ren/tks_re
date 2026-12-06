# Manifest maintenance note

This asset batch was authored on 2026-12-05. The final canonical metadata is `game/assets/hd/pets/manifest.json` (schema 1.1).

The manifest is generated from the actual delivered files, not from design placeholders:

- 9 low-poly `.blend` sources with 21-bone rigs.
- 9 GLBs, each with exactly five own-named clips.
- 45 species action atlases (9 species × 5 actions), 256×224 cell size, 8 direction columns.
- 14 skill/capture effect atlases, 8 frames each.
- Per-species anchor pixels and world-space bounds are measured from the source scene, not assumed.
- All statuses remain `pending_godot_code_integration`; no battle/story code was changed and no commit was made.

For a future rebuild, render frames to the OS temp directory and assemble the canonical manifest from the same metadata fields used here. Do not reuse a global anchor across species: wolf is `[128, 180]`, other species are `[128, 151–158]` under their wider camera framing.
