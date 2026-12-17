# itch.io & Public Portfolio Release Guide

Your single-threaded **WebGL 2.0** release archive is ready at:
- `build/kenta-sunny-neighborhood-web.zip` (**9.41 MB**)

Rebuild anytime with:
```powershell
.\scripts\package_itch.ps1
```

---

## 1. Recommended itch.io Project Settings

| Setting | Value |
|---|---|
| **Kind of project** | HTML |
| **Upload file** | `build/kenta-sunny-neighborhood-web.zip` |
| **This file will be played in the browser** | Checked |
| **Viewport dimensions** | `1280 × 720` (with **Fullscreen button** enabled) |
| **Mobile friendly** | Checked (auto-enables virtual thumbstick + buttons) |
| **SharedArrayBuffer support** | **Unchecked** (single-threaded export — works everywhere, including Safari & standard iframes) |

---

## 2. Ready-to-Paste Store Page Description

### Tagline
> Explore a sunlit 3D neighborhood, follow paw prints to reunite with your fluffy dog Mochi, play Fetch, and help your neighbors—right in your browser!

### About the Game
Welcome to **Kenta's Sunny Neighborhood**, a cozy 3D third-person exploration adventure built in **Godot 4 (GDScript, WebGL 2.0)**.

- **3 Playable Story Chapters:**
  1. **Where's Mochi?** — Talk to Mom at the front gate, inspect muddy paw prints down the sandy lane, and reunite with Mochi by the park swings.
  2. **Robo-Beetle Hunt** — With Mochi trotting happily beside you, search the park for 4 missing Robo-Beetle parts.
  3. **Sunny Bakery Delivery** — Cross the street to visit Baker Kenji and deliver warm Melon Bread across the neighborhood.
- **Playable Fetch Mini-Game (`F`):** Toss a bouncy ball for Mochi to chase and bring back for bonus XP and Snacks!
- **Cozy Sandbox Details:** Switch between **Fresh Morning**, **Sunny Afternoon**, and **Golden Sunset** (`T`), fast-travel via the **Neighborhood Map** (`M`), buy chilled Melon Soda at the vending machine, bounce on the park spring pad, and snap borderless shots in **Photo Mode** (`F2`).
- **Explorer Profile & Pet Search History (`P`):** Track your Explorer Level, Rank, collected snacks/items, and a chronological clue journal saved safely in your browser.

### Controls
- **Move:** `WASD` / Arrow Keys / Gamepad Left Stick / Mobile Touch Stick
- **Look:** Mouse (click canvas) / Right Stick
- **Jump / Sprint / Dash:** `Space` / `Shift` / `Q`
- **Talk / Inspect / Use:** `E`
- **Toss Fetch Ball:** `F` (after reuniting with Mochi)
- **Explorer Profile & Search History:** `P` or `Tab`
- **Neighborhood Map & Fast-Travel:** `M`
- **Time of Day:** `T`
- **Photo Mode (Hide HUD):** `F2`
- **Pause Menu:** `Esc`

### Attribution
Warmly inspired by the cozy Japanese suburban spirit of *Crayon Shin-chan* by Yoshito Usui. All characters, pets, props, and dialogue (Kenta, Mochi, Robo-Beetle) are original IP.

---

## 3. Recommended Portfolio Screenshots (Using Built-In `[F2]` Photo Mode)

1. **Cover Shot (`1280×720`):** Press `F2` on the sunny dirt lane framing Kenta, the left garden wall, boxwood hedges, and the park swings in the background.
2. **Reunion & Fetch Shot:** Press `F` near the swings so Mochi is mid-chase after the red-and-yellow fetch ball.
3. **Golden Sunset Shot:** Press `T` to switch to **Golden Sunset** with glowing house windows and streetlights, framing Sunny Bakery across the crosswalk.
4. **HUD & Journal Shot:** Capture one shot with the clean HUD + circular minimap visible, and one with the `[P]` Explorer Profile & Pet Search History modal open.

---

## 4. Optional Blender `.glb` Art Upgrade Checklist
- Export rigged Kenta mesh to `assets/models/kenta.glb` (4k–8k tris, 1024×1024 albedo, vertex-baked AO) — `PlayerVisual.gd` loads it automatically.
- Optional custom `.ogg` music loop at `assets/audio/neighborhood_theme.ogg` — `AudioManager.gd` plays it automatically.
- In Godot Editor, select `LightmapGI` in `scenes/main/Main.tscn` and click **Bake Lightmaps** for bounced sunlight before running `.\scripts\package_itch.ps1`.
