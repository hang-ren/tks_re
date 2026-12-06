# Pet 3D source and rendering pipeline

All nine source scenes (`*.blend`), species coat textures (`*_coat.png`), and the retained Blender/PhotoCraft build scripts are stored here. The canonical rigged `.blend` files and final `pet_effects.py`/`pet_pipeline.py` remain; scene construction is retained in the source scenes themselves. Rigged glTF exports live at `../export/`; the game consumes only orthographic 2D render atlases, not direct runtime 3D meshes.

## Pipeline

1. Build or edit a rigged species scene with `pet_pipeline.py`; the final manifest is `game/assets/hd/pets/manifest.json`.
2. Export a GLB with five named actions: `idle`, `move`, `attack`, `hit`, and `death`.
3. Render eight game-facing directions at 16.67 fps with a fixed root/ground anchor.
4. Assemble 256 × 224 transparent frame atlases and grade the PNGs with `photocraft_sprite_grade.json`.
5. Preview and contact-sheet generation is performed by the retained build helpers in this repository session; the canonical manifest is `game/assets/hd/pets/manifest.json`.

The eight facing labels retain the 2002 game's screen-direction order: d1 north, d2 northeast, d3 east, d4 southeast, d5 south, d6 southwest, d7 west, and d8 northwest. Map sprites can select all eight views; four-direction battle rendering can use d1/d3/d5/d7.

The project deliberately keeps `game/assets/` outside Godot's resource importer (`.gdignore`). Runtime integration should continue to read image/data assets through the raw-asset `Assets` service. GLBs can be inspected or loaded explicitly with Godot's `GLTFDocument`; this does not imply a switch to 3D gameplay rendering.

## Batch rendering

The final game-facing sprite/effect atlases and all anchor, frame, size, rarity, skill, and action metadata are recorded in the pet manifest. Temporary render sequences stay under the operating-system temporary directory and are never committed.
