# AGENTS.md — Godot 4 Browser Game Development Rules

## 1. Project Overview & Target Platform
- **Engine:** Godot 4.x (GDScript ONLY — do NOT use C# or `.NET` dependencies).
- **Target Platform:** HTML5 / WebGL 2.0 (`gl_compatibility` renderer) for public web portfolio deployment (itch.io / static web hosting).
- **Architecture Constraints:**
  - Single-threaded web export ONLY (`Thread` / `WorkerThreadPool` / `SharedArrayBuffer` features are strictly forbidden).
  - Renderer must remain `Compatibility` (`gl_compatibility`). Do not use Forward+ or Mobile-only features (no SDFGI, VoxelGI, SSR, or compute shaders).
- **IP & Attribution Rule:** All character names, pet names, prop names, and dialogue must remain original IP (e.g., Kenta, Mochi, Robo-Beetle). Keep credit to the creative inspiration (*Crayon Shin-chan* by Yoshito Usui) strictly inside the Title Screen / About modal.

---

## 2. Directory & Scene Structure
Keep scenes modular and flat so scenes can be edited independently without merge conflicts:

```text
res://
├── assets/
│   ├── models/        # .glb / .gltf 3D models and animations
│   ├── textures/      # Compressed textures (<= 1024x1024)
│   ├── audio/         # .ogg (music/loops) and .wav (short SFX)
│   └── fonts/         # UI fonts (.ttf / .otf)
├── scenes/
│   ├── main/          # Main.tscn, TitleScreen.tscn
│   ├── player/        # Player.tscn (CharacterBody3D + SpringArm3D rig)
│   ├── world/         # Modular neighborhood chunks (Yard, Street, Park, Gazebo)
│   ├── interactables/ # CollectibleSnack.tscn, InteractableClue.tscn, NPC.tscn
│   └── ui/            # HUD.tscn, Minimap.tscn, CreditsModal.tscn
├── scripts/
│   ├── autoload/      # GameManager.gd, QuestManager.gd, AudioManager.gd
│   ├── player/        # Player.gd, CameraRig.gd
│   ├── world/         # ChunkLoader.gd, ClueTrigger.gd
│   └── ui/            # HUD.gd, Minimap.gd, TitleScreen.gd
└── shaders/           # WebGL 2.0 compatible .gdshader files
