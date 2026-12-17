# Kenta's Sunny Neighborhood (Godot 4 WebGL 2.0)

A cozy 3D third-person neighborhood exploration & pet-search adventure built with **Godot 4.x (GDScript only, Compatibility / WebGL 2.0 renderer, single-threaded HTML5 export)**.

## Features
- **3D Third-Person Controller** (`scripts/player/Player.gd`): camera-relative movement, smooth `lerp_angle` turning, coyote-time & buffered variable-height jumping, sprint toggle, air dash, soft dust VFX, and smooth RPG dialogue camera framing.
- **Stylized Vinyl-Toy Visuals & Lighting** (`shaders/`): wrapped subsurface vinyl shading (`vinyl_toy.gdshader`), sunlit translucent foliage with breeze sway (`stylized_foliage.gdshader`), sandy-earth micro-normal ground (`neighborhood_ground.gdshader`), procedural cumulus sky (`cozy_sky.gdshader`), radial contact shadows, and `LightmapGI` readiness.
- **Playable 3-Chapter Story Loop**:
  - **Chapter 1 (*Where's Mochi?*):** Talk to Mom at the front gate, inspect paw-print clues down the lane, talk to Neighbor Hana, and reunite with Mochi—who then trots happily behind Kenta as an active companion.
  - **Chapter 2 (*Robo-Beetle Hunt*):** Collect 4 Robo-Beetle parts around the park and return to Mom to unlock the *Master Neighborhood Explorer* rank.
  - **Chapter 3 (*Sunny Bakery Delivery*):** Cross the street to visit Baker Kenji at Sunny Bakery, deliver warm Melon Bread to Hana, and return to unlock the *Grand Neighborhood Champion* rank.
- **Interactive Sandbox & World Polish**: Cozy Melon Soda vending machine (`SnackStand`), Park Spring Bounce Toy (`BounceToy`), Park Rest Bench (`RestBench`), diegetic 3D `ObjectiveBeacon`, distance-based `ChunkLoader`, fluttering butterflies (`AmbientLife`), and live 3D orbiting `TitleScreen`.
- **Progression, Economy & Browser-Safe Persistence** (`GameManager.gd`, `QuestManager.gd`): Explorer XP & Levels, collectible snacks, interactive Melon Soda vending machine (`SnackStand`), Explorer Profile & Historical Pet Search Journal (`[P]` / `[Tab]`), and 3-tier save fallback (`user://` atomic write + `.bak` → browser `localStorage` → session memory).
- **Audio & Mobile Support**: `AudioManager.gd` synthesizes cozy marimba SFX and a looping afternoon BGM track with zero external dependencies, and `TouchControls.gd` auto-enables on touchscreens (or via the `Esc` Pause menu).

## Controls
- **Move:** `WASD` / Arrow Keys / Left Stick / Touch Thumbstick
- **Camera:** Mouse (click canvas to capture) / Right Stick
- **Jump / Sprint / Dash:** `Space` / `Shift` / `Q`
- **Interact / Talk / Inspect Clue:** `E`
- **Explorer Profile & Pet Search History:** `P` or `Tab`
- **Pause Menu (Save, Sound, Touch Toggle, Photo Mode, Title):** `Esc` (`F2` for Photo Mode)

## Running & Testing (Godot 4.8)
- **Play in Editor:** Open `project.godot` in Godot 4.8 (Standard GDScript build) and press **F5**.
- **Run Headless Automated Tests:**
  ```powershell
  & "C:\Users\user\Documents\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path . --script "res://tests/test_core_systems.gd"
  ```
- **Export & Preview in Browser:** Install `4.8.stable` Web export templates in Godot (**Editor → Manage Export Templates**), then run:
  ```powershell
  .\scripts\export_web.ps1
  ```

- **Package for itch.io (`build/kenta-sunny-neighborhood-web.zip`):**
  ```powershell
  .\scripts\package_itch.ps1
  ```

## Creative Inspiration
Warmly inspired by the cozy Japanese suburban spirit of *Crayon Shin-chan* by Yoshito Usui. All characters, pets, props, and dialogue (Kenta, Mochi, Robo-Beetle) are original IP.
