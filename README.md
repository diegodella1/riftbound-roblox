# RIFTBOUND v2.0 — Co-op Night Survival & Trap-Defense Game for Roblox (Luau)

[![Version](https://img.shields.io/badge/Version-v2.0%20Night%20Survival-8A4FFF?style=for-the-badge)](#night-survival-mode-99-noches--v20)
[![Roblox Studio](https://img.shields.io/badge/Engine-Roblox%20Studio-00A2FF?style=for-the-badge&logo=roblox)](https://create.roblox.com/)
[![Language](https://img.shields.io/badge/Language-Luau%20(Strict)-2B5B84?style=for-the-badge)](https://luau-lang.org/)
[![Players](https://img.shields.io/badge/Co--op-1--4%20Players-529B5C?style=for-the-badge)](#core-features)
[![Tests](https://img.shields.io/badge/Integration%20Tests-30%2F30%20Passing-brightgreen?style=for-the-badge)](docs/RED_BLUE_AUDIT.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-F5C658?style=for-the-badge)](LICENSE)

> **RIFTBOUND** is an original **1–4 player co-op third-person Night Survival & trap-defense game** built in **Roblox Studio (Luau)** — blending *Orcs Must Die*-style tactical trap defense with *99 Nights*-inspired survival tension: dynamic Day/Night lighting cycles, 5 random Night Events, a campfire-style **Core Refuge** healing aura, 1-click **99 Nights** entry, 15 surface-snapped traps, elemental combos, flow-field BFS pathfinding, 5 dark-fantasy maps, 26 achievements, and a server-authoritative anti-exploit architecture.
>
> *Juego cooperativo de supervivencia nocturna y defensa con trampas en tercera persona (1–4 jugadores) construido en Roblox Studio con Luau modular: ciclo Día/Noche dinámico, 5 Eventos de Noche aleatorios, Núcleo Refugio curativo, entrada en 1 click a **99 Noches**, 5 mapas, 8 armas, 15 trampas, 8 arquetipos de enemigos y combos elementales.*

---

## Visual Showcase (Captured Live in Roblox Studio)

| Dawn Preparation & Core Refuge (v2.0) | Night Survival & Refuge Healing HUD (v2.0) | Lobby Sanctuary & Social Hooks | 3D Textured Meshes Showcase |
| :---: | :---: | :---: | :---: |
| ![Riftbound v2.0 Dawn Prep](assets/screenshots/day_prep_v2.jpg) | ![Riftbound v2.0 Night Survival](assets/screenshots/night_survival_v2.jpg) | ![Riftbound Lobby](assets/screenshots/lobby.jpg) | ![3D Textured Meshes](assets/screenshots/meshes_showcase.jpg) |

---

## Night Survival Mode ("99 Noches" — v2.0)

- **1-Click Instant Entry (`▶ SOBREVIVIR AHORA`):** Jump straight into **99 Nights Survival** from the Lobby with zero friction (unlocked from session 1, with Campaign maps always available as an alternate mode).
- **Dynamic Day / Night Cycle:** Smooth `TweenService` atmosphere transitions from **Warm Golden Dawn** (Preparation & Intermission build phases) into **Midnight** when the horde awakens.
- **Core Refuge Healing Aura ("Núcleo Refugio"):** A glowing sanctuary ring (18-stud radius) surrounds the Rift Core on every map — standing inside regenerates **+8 HP/s** and lights up the **`REFUGIO +HP`** indicator on the HUD.
- **5 Random Night Events** (`NightEventsConfig.luau` — rolled dynamically from Night 2+, with *Noche del Alcaide* guaranteed every 5 nights):

| Night Event | Atmosphere | Gameplay Twist |
| :--- | :--- | :--- |
| **Luna de Sangre** (*Blood Moon*) | Crimson midnight sky & red fog | Enemies +20% speed & +15% HP, **+40% gold** |
| **Niebla Abismal** (*Abyssal Fog*) | Dense eerie teal-indigo fog | Enemies +15% damage, traps recharge **15% faster** & **+25% gold** |
| **Tormenta Eléctrica** (*Lightning Storm*) | Stormy sky + ambient lightning flashes | Every enemy spawns **Wet** (instant Electric & Freeze combos!) & **+20% gold** |
| **Lluvia de Grieta** (*Rift Rain*) | Arcane violet-gold night | **2 bonus Rift Supply Chests** drop mid-night (team gold, heal & frenzy) |
| **Noche del Alcaide** (*Warden Night*) | Obsidian-violet eclipse | Extra **Elite Brutes** invade with **+50% gold** & guaranteed Supply Chests |

- **Milestone Extraction Votes:** Every 5 nights survived, permanent coins are secured idempotently and the squad votes to extract with the loot or push deeper toward **Night 99**.

---

## Core Features

### 5 Original Dark-Fantasy Campaign Maps
| # | Map | Waves | Tactical Identity |
| :-: | :--- | :-: | :--- |
| 1 | **THE GATE** | 6 | Monumental single-lane chokepoint — learn combat, traps & elemental combos |
| 2 | **BROKEN BRIDGE** | 8 | Dual flanks & abyssal side pits — lethal knockback & launcher opportunities |
| 3 | **IRON FOUNDRY** | 10 | Crossing bridges over molten lava channels + forged machinery |
| 4 | **HOLLOW CATACOMBS** | 10 | Tight crypt intersections — Wall & Ceiling trap paradise |
| 5 | **THE LAST BASTION** | 12 | Three converging fronts, elevated catwalks & the **Rift Warden Boss** |

### 15 Custom Textured 3D Meshes (`ReplicatedStorage.Riftbound.Assets.Meshes`)
- **All 8 Weapons** (`Sword`, `Bow`, `Hammer`, `Spear`, `Crossbow`, `ScrapShotgun`, `FireStaff`, `LightningGauntlet`), **4 Signature Traps** (`Spikes`, `Barricade`, `Decoy`, `AmpTotem`), and **3 World/Loot Props** (`RiftCoreCrystal`, `Brazier`, `SupplyChest`) use real sculpted & textured 3D `MeshPart` assets integrated directly into the place!

### 8 Distinct Weapons (Equip 2)
- **Melee:** *Runic Sword* (3-hit combo + 360° sweep), *Forge Hammer* (heavy cleave + glacial shatter + seismic slam), *Bastion Spear* (long-range line pierce + charged thrust)
- **Ranged:** *Watcher Bow* (precision + piercing arrow), *Repeating Crossbow* (12-bolt clip + animated reload + triple burst), *Scrap Shotgun* (6-pellet spread + knockback + reload)
- **Arcane:** *Ash Fire Staff* (explosive orb + 5s burning zone + tar ignition), *Voltaic Gauntlet* (chain lightning + Wet overload + storm pulse)

### 15 Surface-Aware Traps (Equip 5, 3 Upgrade Tiers Each)
- **Floor (5):** Iron Spikes, Tar Pit, Ember Grate, Frost Tile, Flip Launcher
- **Wall (4):** Arrow Wall, Flame Jet, Hydraulic Pusher, Ricochet Sawblades
- **Ceiling (3):** Reaper Pendulum, Stone Crusher, Shock Coil (targets flyers!)
- **Utility (3):** Runic Barricade (instant BFS path check — **never blocks the last route**), Arcane Decoy, Amp Totem (+25%/+40%/+55% aura)

### Elemental Combos & Dynamic Combat Hooks
- **Tar + Fire** → *Tar Ignite* AoE blast + temporary tar recovery
- **Freeze + Hammer / Crusher** → *Glacial Shatter* massive bonus burst
- **Wet (post-thaw) + Electric** → *Electric Overload* extended chain lightning
- **Launcher / Pusher + Pit / Lava** → *Lethal Displacement* instant kill + bonus attribution
- **Rift Killstreaks (`x3 / x5 / x8 / x12`)** → bonus match gold + dynamic announcer banners
- **Mid-Wave Rift Supply Chests** → dropped by Brutes & Bosses for team gold, heal & 8s Runic Frenzy speed boost
- **Social & Retention Hooks** → Daily Login Streak (`+80+` coins), **+25% Co-op Squad Coin Bonus**, one-click Roblox Friend Invite (`SocialService:PromptGameInvite`), **5 Tactical Wave Mutators** (*Standard, Double Gold, Low Gravity, Volatile Enemies, Turbo Waves*), **Shareable End-of-Match MVP Cards** (*Destroyer, Lethal Architect, Reaper*), **Overhead Unlockable Titles**, and **Victory Emote (`[V]`)**!

### 8 Articulated Enemy Archetypes + Boss Mechanics
- Grunt, Runner, Armored (physical resist, weak to electric/fire), Saboteur (targets barricades/decoys), Shaman (heals & hastes allies), Brute (knockback-resistant), Flyer (bypasses floor traps), and **Rift Warden Boss** (3 telegraphed attacks + post-slam vulnerability window).

---

## Architecture

```mermaid
flowchart LR
    Client["StarterPlayerScripts/Riftbound<br/>ClientMain + 6 Controllers<br/>(UI, Camera, Combat, Build, VFX, Audio)"]
    Remotes["ReplicatedStorage/Riftbound<br/>Remotes + 9 Configs + TrapGrid"]
    Server["ServerScriptService/Riftbound<br/>Main + 13 Authoritative Services"]
    Nav["NavigationService<br/>Grid Flow-Field BFS"]
    Data["PlayerDataService<br/>DataStore + Safe Local Fallback"]

    Client <-->|Rate-Limited & Validated| Remotes
    Remotes <--> Server
    Server --> Nav
    Server --> Data
```

### Repository Structure
```text
Riftbound/
├── Riftbound.rbxlx                  # Complete playable Roblox Studio place file
├── src/
│   ├── ReplicatedStorage/Riftbound/ # 9 Config modules (incl. NightEventsConfig) + TrapGrid
│   ├── ServerScriptService/Riftbound/ # Main + 13 server-authoritative services
│   └── StarterPlayerScripts/Riftbound/ # ClientMain + 6 client controllers
├── assets/screenshots/              # Live Studio captures
├── docs/
│   ├── IMPLEMENTATION_STATUS.md     # Verified status report
│   └── RED_BLUE_AUDIT.md            # Security, dynamism, visual & retention audit
└── LICENSE
```

---

## Controls

| Action | PC (Keyboard & Mouse) | Gamepad | Touch |
| :--- | :--- | :--- | :--- |
| Move / Sprint / Jump | `WASD` / `Shift` / `Space` | Left Stick / `A` | Virtual Thumbstick |
| Dash (Server-Validated) | `Ctrl` or `C` | `B` | `DASH` Button |
| Primary / Secondary Attack | `LMB` / `RMB` | `R2` / `L2` | `ATACAR` / `HAB` |
| Swap Weapon / Reload | `Q` / `R` | `Y` / `X` | Weapon HUD Buttons |
| Select Trap Slot | `1` – `5` | HUD | Trap Hotbar |
| Rotate / Place / Cancel Trap | `R` / `LMB` / `RMB` or `Esc` | `X` / `R2` / `L2` | HUD |
| Inspect / Upgrade / Sell Trap | `F` | — | HUD |
| Ready Up (Skip Dawn Prep) | `G` | — | `LISTO` Button |
| Co-op Pings (Danger / Help) | `Z` / `X` | — | `PELIGRO` / `AYUDA` |
| Victory Emote | `V` | — | — |

---

## Quick Start (Roblox Studio)

1. Clone this repository:
   ```bash
   git clone https://github.com/diegodella1/riftbound-roblox.git
   ```
2. Open `Riftbound.rbxlx` in **Roblox Studio**.
3. Press **Play (F5)** — the game boots directly into the Lobby Sanctuary with an automatic in-memory profile fallback (no DataStore setup required for local testing).

---

## Security & Quality Verification

Read the full **[Red Team / Blue Team & Game Feel Audit](docs/RED_BLUE_AUDIT.md)** covering:
- Loadout-enforced server trap placement & NaN/Inf payload sanitization
- Atomic purchase/refund & idempotent reward ledger (zero double-grants)
- O(1) Flow-Field enemy steering & BFS anti-blockade barricade validation
- 30/30 automated Server integration tests passing (including a **38-enemy + Boss dense wave stress test** averaging `19.1ms` heartbeat) with zero Console errors

---

## License

MIT License — see [LICENSE](LICENSE).
