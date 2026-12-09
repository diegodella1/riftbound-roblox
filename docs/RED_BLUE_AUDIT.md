# RIFTBOUND — Auditoría Red Team / Blue Team, Dinamismo, Visuales y Hooks Sociales

Este documento registra la auditoría adversarial (Red/Blue Team) y de diseño de producto realizada sobre **RIFTBOUND**, junto con las correcciones y mejoras ya implementadas y verificadas en Roblox Studio, y la hoja de ruta priorizada para llevar el proyecto a lanzamiento comercial.

---

## 1. Auditoría Red Team / Blue Team (Seguridad y Exploits)

| # | Hallazgo Red Team (Vector de Ataque) | Severidad | Mitigación Blue Team | Estado |
| :-: | :--- | :---: | :--- | :---: |
| 1 | **Colocación de trampas bloqueadas o no equipadas:** Un cliente modificado podía enviar `PlaceTrap` con cualquier `TrapId` válido aunque no estuviera en `EquippedTraps` ni en `UnlockedTraps`. | Alta | `TrapService.TryPlaceTrap` ahora valida contra `PlayerDataService.GetProfile(uid)` que la trampa esté desbloqueada Y equipada en el loadout activo. | **CORREGIDO Y PROBADO** |
| 2 | **Inyección de `NaN` / `math.huge` en rotación o vectores:** `math.huge % 4` produce `NaN`, lo que corrompía `CFrame.Angles`. | Media | Validación explícita de números finitos (`rot == rot and math.abs(rot) < 1e6`) en `TrapService` y `TrapGrid.IsFiniteVector3`. | **CORREGIDO Y PROBADO** |
| 3 | **Construcción o combate fuera de fase (Lobby / Results):** Un cliente podía disparar `Attack` o `PlaceTrap` estando en Lobby o pantalla de resultados. | Media | Hooks `TrapService.IsBuildAllowed()` y `CombatService.IsCombatAllowed()` restringen acciones a `Preparation`, `WaveActive` e `Intermission`. | **CORREGIDO Y PROBADO** |
| 4 | **Bloqueo total de ruta con Barricadas:** Intentar encerrar por completo los portales de spawn. | Alta | Validación BFS instantánea en `NavigationService.CanPlaceBarricade` antes de cobrar oro; si bloquea cualquier spawn, rechaza sin descontar. | **PROBADO (PASS)** |
| 5 | **Duplicación de monedas por doble muerte o reconexión:** Cobrar múltiples veces un hito o victoria. | Alta | Ledger idempotente `PlayerDataService.RecordRewardIdempotent(uid, txId)` validado con prueba de doble disparo. | **PROBADO (PASS)** |
| 6 | **Rate limiting de remotos:** Spam de ataques/pings/compras por frame. | Media | Rate limiter por usuario y acción en `Main.server.luau` + cooldowns autoritativos en servidor. | **IMPLEMENTADO** |

---

## 2. Mejoras de Dinamismo, Game Feel y Hooks (Implementadas en v1.1)

1. **Rachas de Combate (*Rift Killstreaks* `x3 / x5 / x8 / x12`):**
   - Encadenar bajas dentro de una ventana de 5.5s dispara anuncios épicos (`RACHA DE COMBATE!`, `MASACRE RUNICA!`, `IMPARABLE!`, `DIOS DE LA GRIETA!`) y otorga oro extra inmediato (`+36g` a `+144g`).
2. **Cofres de Grieta dinámicos en oleada (*Mid-Wave Supply Chests*):**
   - Al derrotar Brutos o Jefes aparece un cofre dorado luminoso en el campo de batalla; recogerlo otorga `+120 oro` a todo el escuadrón, cura `+45 HP` y activa **Frenesí Rúnico (+velocidad por 8s)**.
3. **Bono Diario con Racha (1–7 días):**
   - Botón `BONO DIARIO (+80+ M)` directo en el Lobby con cooldown autoritativo de 24h y escalado por racha diaria (`+80` hasta `+230` monedas).
4. **Hook Social y Compartible con Amigos:**
   - Botón `INVITAR AMIGOS (+25% COOP)` integrado con `SocialService:PromptGameInvite`.
   - Multiplicador real en servidor: completar partidas en escuadrón de 2–4 jugadores otorga **+25% Monedas Permanentes** (idempotente).
5. **Núcleo de la Grieta animado:**
   - El cristal del Núcleo levita y rota suavemente en tiempo real, dando vida al punto focal de todos los mapas.
6. **UI 100% Responsive verificada visualmente:**
   - Refactorización completa del Lobby y HUD de combate con layout basado en `Scale` tras detectar solapamientos en viewport angosto durante la inspección con `screen_capture`.

---

## 3. Hoja de Ruta Priorizada para Escalar a Lanzamiento Comercial

### Arte, Modelos y Animaciones (Mayor impacto visual)
- **Modelos 3D esculpidos (`MeshPart` + PBR `SurfaceAppearance`):** Reemplazar los proxies procedurales de las 8 armas, 15 trampas y 8 enemigos por mallas estilizadas de fantasía oscura (usando Blender + `rbx-import-asset` o `generate_mesh`).
- **Animaciones R15 dedicadas (`KeyframeSequence` / `AnimationGraph`):** Reemplazar los tweens procedurales de swing/marcha por animaciones con peso, anticipación y *follow-through* reales para cada arma y arquetipo.
- **Iconos 2D ilustrados (`ImageLabel`):** Reemplazar los códigos de 3 letras (`ESP`, `PIN`, `BRE`) por iconos vectoriales estilizados de cada arma y trampa.

### Dinamismo y Rejugabilidad con Amigos
- **Mutadores de Oleada semanales / por mapa** (ej.: *Gravedad Baja*, *Enemigos Explosivos*, *Oro Doble*).
- **Tarjetas de MVP al final de la partida** (*Mayor daño*, *Arquitecto de Trampas*, *Maestro de Combos*, *Salvador del Equipo*) — genera capturas compartibles entre amigos.
- **Emotes de Victoria y Títulos visibles sobre la cabeza** en el Lobby Santuario.
- **Modo Foto / Cámara Libre en Lobby** + badge de récord personal en Modo Infinito.

### Validaciones pendientes antes de publicar
- Prueba multicliente real (2–4 jugadores en Studio Local Server).
- Validación de `DataStoreService` en experiencia publicada (privada/staging).
- Perfilado con MicroProfiler (`rbx-perf-profiling`) en oleada densa de 38 enemigos + Jefe en PC y dispositivo mobile real.
