# RIFTBOUND — Estado de Implementación y Verificación

Proyecto en Roblox Studio: `/home/diego/Work/roblox/Riftbound/Riftbound.rbxlx`

## Resumen de Arquitectura en Studio
- `ReplicatedStorage.Riftbound.Config`:
  - `GameConfig`, `AudioConfig`, `WeaponsConfig` (8 armas), `TrapsConfig` (15 trampas), `EnemiesConfig` (8 arquetipos), `MapsConfig` (5 mapas), `AchievementsConfig` (26 logros), `CombosConfig` (5 reglas de combo).
- `ReplicatedStorage.Riftbound.Shared`: `TrapGrid`.
- `ReplicatedStorage.Riftbound.Remotes`: `RequestAction`, `StateSync`, `CombatFX`, `GetProfile`.
- `ServerScriptService.Riftbound`:
  - `Main` + 11 servicios en `Services/`: `PlayerDataService`, `ProgressionService`, `AchievementService`, `EconomyService`, `NavigationService`, `MapBuilderService`, `MapService`, `StatusEffectService`, `EnemyService`, `TrapService`, `CombatService`, `WaveService`, `MatchService`.
- `StarterPlayer.StarterPlayerScripts.Riftbound`:
  - `ClientMain` + 6 controladores en `Controllers/`: `AudioController`, `VFXController`, `CameraController`, `CombatController`, `BuildController`, `UIController`.

## Pruebas Ejecutadas (19/19 PASS)
- Carga y descarga limpia de los 5 mapas (`TheGate`, `BrokenBridge`, `IronFoundry`, `HollowCatacombs`, `TheLastBastion`) sin acumulación de instancias.
- Inicio de partida, oro inicial, colocación válida e inválida por superficie, bloqueo BFS de última ruta con Barricadas, mejora a nivel 2, venta con reembolso 100% en preparación.
- Combos elementales verificados en servidor: Brea+Fuego, Congelación+Martillo, Mojado+Electricidad.
- Economía con conservación exacta de enteros y recompensas idempotentes (sin duplicación).
- Inspección visual mediante `screen_capture`: Lobby, HUD de combate y arquitectura de `THE GATE` (corredor, portal, núcleo, iluminación).

## Limitaciones y Elementos No Validados
- **Persistencia Cloud (DataStore)**: NO VALIDADO en servidor publicado (el lugar es un archivo local `.rbxlx` sin publicar; `PlayerDataService` detecta esto automáticamente y usa el adaptador en memoria).
- **Multicliente real (2–4 jugadores simultáneos)**, **Gamepad físico** y **Mobile real**: NO VALIDADOS en hardware real (los sistemas y controles táctiles por `PreferredInput` están implementados).
- **Animaciones y modelos 3D**: Los modelos de armas, enemigos y trampas están construidos con geometría procedural articulada de Roblox (piezas con animación procedural por `CFrame`/tweens), no con mallas esculpidas ni animaciones KeyframeSequence publicadas.
- **Audio**: Todos los IDs configurados en `AudioConfig` fueron verificados como gratuitos en Creator Store (APMOfficial, ProSoundEffects y creadores verificados), sin IDs inventados.
