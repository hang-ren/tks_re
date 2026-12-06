# Pet orthographic sprite exports

All nine 3D animal sources are presented here as game-facing 2D RGBA sprite-sheet atlases. The game remains Godot 2D. The source scene, GLB, and HD animal sprite atlases are authoring and replacement assets, while the current runtime continues to draw the original `Awt/Awk/Aa/Fa` JVG frames. The skill and capture effect atlases are integrated as runtime overlays.

- One animation atlas per species/action: `*_idle_atlas.png`, `*_move_atlas.png`, `*_attack_atlas.png`, `*_hit_atlas.png`, and `*_death_atlas.png`.
- Each source atlas uses 256 × 224 px cells; d1–d8 are horizontal columns and the animation frames are vertical rows.
- All five loops/actions run at 50/3 fps (16.67 fps), matching the existing 60 ms animation tick.
- The anchor pixel is recorded per species in `manifest.json`; frames preserve transparent alpha and share a registered ground origin.
- `pet_species_preview.png` shows the nine species silhouettes. `wolf_preview.png` shows the full wolf view set; `pet_skill_fx_preview.png` presents all skill and capture effects.
