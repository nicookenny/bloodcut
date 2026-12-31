# Arquitectura de BloodCut

BloodCut está construido en **Blood Lang** con un core 100 % tipado, memoria acotada y FFI directa hacia frameworks nativos de macOS — sin capas de navegador, sin recolector de basura pesado y sin copiar frames innecesarios en CPU.

---

## 1. Grafo de paquetes del workspace

```text
pkg/bc_time        (Base de tiempo exacta en Flicks + SMPTE DF/NDF)
   ▲
pkg/bc_color       (Motor 32-bit float DWG/DI, JzAzBz, LUTs 3D, 5 scopes)
   ▲
pkg/bc_timeline    (Pistas, clips, keyframes, ripple, undo, .bcut, CapCut, AiCatalog)
   ▲
pkg/bc_media       (FFI Metal + VideoToolbox + CoreAudio + Vision + CoreText + Updater)
   ▲
pkg/bc_app         (UI GPU nativa `pkg/ui`, loop desktop, MCP IPC, 26 tests)
```

| Paquete | Responsabilidad |
| --- | --- |
| `bc_time` | Tiempo exacto en **Flicks** (`705 600 000/s`, divisible exacto por 24, 25, 30, 48, 50, 60, 120 fps y `48 kHz`), timecode SMPTE y conversión microsegundos CapCut. |
| `bc_color` | Ciencia de color 32-bit float en Blood puro: CST Bradford + DaVinci DRT, HDR perceptual `JzAzBz`, ruedas Primary/Log, curvas Fritsch-Butland YRGB + 6 HSL, 8-band HSL + ColorSlice, calificador HSL, Power Windows, Film Look Creator, `.cube` 33³ y 5 scopes. |
| `bc_timeline` | Modelo de proyecto (`Project`, `SceneTracks`, `Clip`, `Transform2D`, `AudioParams`, `TitleParams`), ripple editing, historial compuesto de undo/redo, serialización `.bcut` JSON, import/export CapCut `draft_content.json` y catálogo programable `AiCatalog`. |
| `bc_media` | Bridges Objective-C/C nativos (`native/bc_metal.m`, `bc_audio.m`, `bc_vision.m`, `bc_fonts.m`, `bc_updater.m`), compositor de animaciones/transiciones/FX, extracción de audio/silencios/pulsos, Whisper local y exportador FFmpeg. |
| `bc_app` | Interfaz GPU nativa con `pkg/ui` (Obsidian y Drafting Stock), manejo de eventos, trackpad pinch, loop de reproducción bloqueado al reloj de audio, servidor IPC para MCP y suite de tests headless + estrés. |

---

## 2. Pipeline de Video y Preview (`960×540` 1:1 Retina)

```text
Archivo 4K (.MP4) ──▶ [Proxy 540p SSD si existe] ──▶ AVAssetReader (VideoToolbox HW)
                                                            │
                                                            ▼ (kCVPixelBufferWidth/Height = 960×540)
                                              Zero-Scale NEON BGRA→RGBA (~0,12 ms)
                                                            │
                                                            ▼ (Ring acotado 8 frames / 2 streams)
                                        ¿Transform/Anim/FX = identidad?
                                          ├── SÍ (95%): Zero-Copy directo a Metal GPU
                                          └── NO: Compositor + Apple Vision + FX
                                                            │
                                                            ▼
                                     Metal Compute Shader (`bc_grade_kernel`)
                                     (LUT 3D 17³ tetraédrica cacheada + halation +
                                      bloom + sharpen + vignette + grain + wipe/QC)
                                                            │
                                                            ▼
                                      `SLOT_VIEWPORT` Metal Texture (presentación GPU)
```

### Decisiones clave de rendimiento (ingeniería inspirada en CapCut & DaVinci)

1. **Decodificación unificada en silicio (`kCVPixelBufferWidthKey/HeightKey`):** VideoToolbox escala y convierte YUV→BGRA en hardware al tamaño del preview (`960×540`), reduciendo cada `IOSurface` de `33,2 MB` (4K) a `2,07 MB` (**16× menos RAM**).
2. **Zero-Scale NEON:** cuando el buffer decodificado ya coincide 1:1 con `960×540` (todos los proxies 540p y 4K 16:9 escalados por VideoToolbox), `cvpixelbuffer_to_rgba8_vimage` saltea `vImageScale_ARGB8888` y corre únicamente un permutado NEON `vImagePermuteChannels_ARGB8888` (~`0,12 ms`).
3. **Tres modos de decodificación (`bc_av_decode_frame_ex_rgba8`):**
   - `mode = 0`: bloqueante exacto (exportación, snapshots MCP, tests).
   - `mode = 1`: asíncrono coalescido *latest-only* para scrub y salto cuadro a cuadro (`0 ms` de bloqueo de UI).
   - `mode = 2`: streaming de reproducción en vivo con tolerancia de `65 ms`, seguimiento atómico del playhead (`g_vp_live_ms`) y **hardware fast-skip (`pullOneFrameSkipScale:YES`)** que saltea escalado en frames pasados para alcanzar el playhead a >150 fps en clips 4K sin proxy.
4. **Agencia de proxies 540p en reposo (`~/.bloodcut/cache/proxies/`):** genera proxies `h264_videotoolbox` (`g=12, bf=0`) + audio `aac 192k 48 kHz` con 1 solo proceso serializado, lockfile atómico (`O_CREAT|O_EXCL`), limpieza `atexit` y pausa automática mientras editás o reproducís. Si desconectás el disco externo, BloodCut sigue reproduciendo los proxies locales y reconecta automáticamente el original al enchufarlo.
5. **Zero-Copy Identity + LUT Cache en Metal:** cuando el clip no tiene transformaciones/FX, `s.raw_v1` se pasa directo al compute shader Metal sin copiar `2 MB` en CPU; además `bc_metal_grade_rgba8` evita re-subir la LUT de `58 KB` si la firma del grado no cambió.

---

## 3. Pipeline de Audio (`CoreAudio` 48 kHz Bit-Perfect)

Ubicado en [`pkg/bc_media/native/bc_audio.m`](../pkg/bc_media/native/bc_audio.m):

- **Reloj maestro entero de 64 bits (`_Atomic int64_t g_play_sample`):** avanza exactamente `+1` muestra por iteración a `48 000 Hz`. Evita completamente la pérdida de precisión de `float32` (que después de los 16 s genera artefactos de muestreo/distorsión).
- **Audio como Master Clock:** durante la reproducción, `TickPlayback` lee `bc_audio_get_playhead_ms()` para mantener `0,0 ms` de drift A/V incluso en timelines largos.
- **Doble slot con streaming incremental + precarga de cortes:** `bc_audio_prepare_v1_clip` publica el buffer inmediatamente y actualiza `_Atomic size_t valid_frames` por cada `CMSampleBuffer` decodificado; `2,5 s` antes de cada corte, `bc_audio_prefetch_v1_clip` llena el slot secundario para conmutar en la muestra exacta del corte (`0,02 ms`).
- **RT-safe:** el callback `bc_audio_render_cb` usa `os_unfair_lock_trylock` (nunca bloquea el hilo de tiempo real de CoreAudio) y libera buffers viejos fuera del lock.
- **Compatibilidad Sony XAVC `pcm_s16be` (`twos`):** fuerza `AVLinearPCMIsBigEndianKey: @NO` en `AVAssetReader`, entregando correlación de Pearson **`1.00000000`** contra FFmpeg.
- **Camino limpio de cámara (`V1`):** ganancia independiente de `A1`, EQ plano cuando no hay pista de locución y limitador brickwall suave que actúa solo por encima de `±0,95`.

---

## 4. Modelo de Memoria y CPU en Reposo

| Estructura | Límite acotado | Comportamiento en reposo |
| --- | --- | --- |
| Streams VideoToolbox (`g_streams[2]`) | `8` frames por stream (`BC_RING_CAP = 8`) | A los 5 s de pausa, `bc_av_trim_idle_memory()` libera el stream secundario y sus `IOSurface`s |
| Still Cache (`g_stills`) | `6` frames LRU (`BC_STILL_CAP = 6`) | Mantiene caliente el cuadro actual para color grading instantáneo |
| Filmstrip Timeline (`g_tiles` / `g_tile_gens`) | `96` tiles (`96×54`, ~`1,9 MB`) / `4` generators | Libera los 4 `AVAssetImageGenerator` tras 5 s en pausa |
| Audio V1 Ping-Pong (`g_v1_bufs[2]`) | Acotado al largo del clip (≤ 60 s) | Liberado al cambiar de proyecto (`bc_audio_clear_clips`) |
| Loop principal (`main.blood`) | `wait_ms = 50 ms` en reposo (0 ms en eventos OS) | Repaint 100 % on-demand → **`0,1 % – 0,3 %` CPU en reposo** |

---

## 5. Auto-Updater Nativo (`bc_updater.m`)

Usa `NSURLSession` efímero (sin caché) + `CommonCrypto` `CC_SHA256` + `ditto -x -k` + script desacoplado de reemplazo atómico con backup `.prev`. Ver detalles completos en [RELEASES.md](RELEASES.md).
