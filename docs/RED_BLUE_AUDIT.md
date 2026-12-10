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

## 3. Mejoras de Replayability, MVP y Stress Test (Implementadas en v1.2)

- **5 Mutadores de Oleada (`MutatorsConfig`):** *Estándar*, *Fiebre del Oro (x2 oro / +25% HP)*, *Gravedad de Grieta (`Gravity = 75`)*, *Horda Volátil (explosión al morir)* y *Ritmo Frenético (+20% velocidad / -25% cooldown trampas)* con bonos de monedas (+15% a +25%).
- **Tarjetas MVP compartibles al final de la partida:** cálculo automático de `DESTRUCTOR` (mayor daño), `ARQUITECTO LETAL` (más bajas con trampas) y `SEGADOR` (más bajas totales) en la pantalla de Resultados.
- **Títulos sobre la cabeza + Selector en Lobby + Emote de Victoria (`[V]`):** los títulos desbloqueados por logros se equipan desde `RECORDS` y aparecen sobre el personaje.
- **Prueba de Estrés de Oleada Densa (38 enemigos + Jefe simultáneos):** `avg = 19.1ms` por Heartbeat (~52 FPS en Wine/HD 5500) y limpieza total a 0 enemigos al volver al Lobby.

## 4. Pendientes de Arte Externo y Producción Live

### Arte, Modelos y Animaciones (Activos externos)
- **Modelos 3D esculpidos (`MeshPart` + PBR `SurfaceAppearance`):** Reemplazar los proxies procedurales por mallas esculpidas en Blender (`.glb`/`.fbx` vía `rbx-import-asset`).
- **Animaciones R15 publicadas (`KeyframeSequence` / `AnimationGraph`):** Reemplazar los tweens procedurales por sets de animación publicados.
- **Iconos 2D ilustrados (`ImageLabel`):** Reemplazar badges de texto por ilustraciones propias.

### Validaciones pendientes antes de publicar
- Prueba multicliente real (2–4 jugadores en Studio Local Server).
- Validación de `DataStoreService` en experiencia publicada (staging).
- Prueba de rendimiento en dispositivo mobile físico real.
