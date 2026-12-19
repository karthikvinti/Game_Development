# Character Creation & Animation Pipeline (Windows & Linux)

This workflow is built for **Blender → Godot 4** using clean, open formats (`.blend`, `.glb`, `.gd`, `.tscn`) so you can work on **Windows or Linux** and let me script or inspect assets directly.

---

## 1. Create the 3D Character (Fast Realistic Method)
1. **Install Blender** (4.x) on Windows or Linux.
2. Install the free **MPFB2 (MakeHuman Plugin for Blender 2)** extension inside Blender:
   - Lets you dial in age, face shape, body proportions, hair, and realistic clothes (parka, cardigan, trench coat) in minutes—already rigged!
3. Save the editable source file to:
   - `assets/blender/characters/<character_name>.blend`

*(Alternative: Sculpt/model directly in Blender, or export a base mesh from **Character Creator / Daz 3D** on Windows into Blender.)*

---

## 2. Rig & Animate Realistic Movement
Choose one (or mix both):
- **Mixamo (Free, browser-based):**
  1. Export the character as `.fbx` (T-pose, no animations).
  2. Upload to Mixamo → auto-rig → download realistic motion clips:
     - `Idle` (subtle breathing)
     - `Walk` / `Slow_Walk`
     - `Flashlight_Idle`
     - `Talk` / `Gesture`
     - `Inspect_Low` (crouching to examine a clue)
  3. Import the animations back into Blender's **NLA Editor** (Non-Linear Animation) as named actions.
- **Custom Blender Keyframes / Lip Sync:**
  - Use **Shape Keys** on the head mesh (`jaw_open`, `blink`, `frown`, `surprise`) so Godot can animate facial expressions & blinking directly from dialogue!

---

## 3. Export Cleanly to Godot 4
Export as **glTF 2.0 Binary (`.glb`)**:
- Destination: `assets/models/characters/<character_name>.glb`
- Settings:
  - Include: **Selected Objects** (mesh + armature)
  - Transform: **+Y Up** (checked)
  - Animation: **Export NLA Strips / All Actions**
  - Apply Modifiers: **On**

---

## 4. Animate in Godot 4
1. Drag `<character_name>.glb` into a Godot scene (`scenes/characters/<character_name>.tscn`).
2. Add an **`AnimationTree`** node with a `StateMachine` switching smoothly between `Idle`, `Walk`, `Talk`, and `Inspect`.
3. Trigger animations and facial shape-key weights directly from GDScript (`scripts/`) when `story/story.ink` advances!

---

## 5. Automation (Optional Python `bpy` Scripts)
Store batch-export, material-fix, or graybox room generator scripts in:
- `assets/blender/scripts/`
Run headlessly on either OS:
```bash
blender --background assets/blender/lobby.blend --python assets/blender/scripts/export_glb.py
```
