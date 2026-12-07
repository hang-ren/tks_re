# Pet visual review package

This folder contains the nine-species low-poly sprite pass, skill-effect atlases, and a high-detail static wolf art review.

- `01_species_current_review.png` shows idle and attack samples for all nine species.
- `02_wolf_attack_hit_death_contact.png` shows wolf attack, hit, and death keyframes.
- `03_all_skill_fx_review.png` shows distinct caster attack/cast and recipient hit/receive animation rows for the thirteen pet skills and the capture effect. Each row composites its own front/back PixelFX layers and shows four representative frames from the 32-frame, 30 FPS layout. The two passive skills have a caster row.
- `04_wolf_high_detail_review.png` shows the PhotoCraft-treated wolf beauty image, 《裂爪》 attack pose, and 《震慑咆哮》 effect.
- `05_wolf_ai_vs_blender.png` directly compares the PhotoCraft-treated AI image with the current Blender render.
- `../wip_review/wolf_beauty_photocraft.png` is a 1254 × 1254 RGBA static beauty image.
- `../wip_review/wolf_attack_claw_rend_photocraft.png` is a 1254 × 1254 RGBA static attack pose with jade claw arcs.
- `../../effects/pets/dread_roar_fx_photocraft.png` is a 1254 × 1254 RGBA standalone skill-effect image.
- `../wolf/wolf_model_beauty.png` is the current 1400 × 1100 transparent Blender render.
- `../../models/pets/sources/wolf_refined.blend` and `wolf_coat_basecolor.png` hold the current 27-bone model and its 1024 × 1024 coat texture.

PhotoCraft 0.23.1 applied brightness 1, contrast 4, vibrance 9, and saturation 0 to these three images. Their alpha channels retain the full 0–255 range, except the roar effect whose maximum alpha is 253.

The refined Blender model now uses one joined, smoothed body mesh with a projected coat texture, reduced eye and muzzle accents, and a 27-bone rig. Its six Blender clips are `idle`, `move`, `attack`, `hit`, `death`, and `cast`. The comparison board records the remaining visual gap. The AI image has fuller fur breakup, a more natural face, and a fluffier silhouette. The Blender model still has a flatter body contour, oversized ear points, and less fur depth. Its 15,732-triangle source render is a work in progress and does not replace the existing GLB or five low-poly action atlases. The high-detail action sequence pass, refined-model GLB export, and Godot atlas playback check remain pending. The LAN sprite gateway did not respond to health or action-preset checks during this review.

The image endpoint returned seven GPT Image models on December 5, 2026. `gpt-image-2.5-sunburst-2026-09-08` was absent from that catalog and returned HTTP 404. The listed `gpt-image-2.5-sunburst` model generated the three source images. The other eight species remain in the existing low-poly pass.
