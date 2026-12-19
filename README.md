# Game Development

Cross-platform (**Windows & Linux**) narrative mystery game repository built with a plain-text, automation-friendly stack:

- **Engine:** Godot 4
- **3D Models & Animation:** Blender (`.blend` source + `.glb` exports + Python `bpy` scripts)
- **2D Art & Portraits:** Krita (`.png` exports)
- **Story & Dialogue:** Ink (`.ink`) + Markdown Story Bible

## Folder Structure

```text
Game_Development/
├── project.godot          # Godot 4 project config
├── scenes/                # Godot scenes (.tscn)
├── scripts/               # GDScript logic (.gd)
├── story/
│   ├── STORY_BIBLE.md     # Characters, world, clues, timeline & mystery rules
│   └── story.ink          # Branching dialogue & interrogation script
├── assets/
│   ├── blender/           # Blender source files (.blend) & Python scripts
│   ├── models/            # Exported 3D models (.glb) for Godot
│   ├── art/               # 2D art, textures, portraits, UI
│   └── audio/             # Music & sound effects
└── docs/                  # Game design & puzzle documentation
```

## Quick Start (Windows or Linux)

1. Clone this repository:
   ```bash
   git clone https://github.com/karthikvinti/Game_Development.git
   ```
2. Open **Godot 4** → **Import** → select `project.godot`.
3. Open `story/story.ink` in **Inky** (or any text editor) to write dialogue and branches.
4. Store source Blender files in `assets/blender/` and export `.glb` meshes into `assets/models/`.
