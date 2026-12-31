# Servidor MCP en Tiempo Real (`bloodcut-mcp`)

BloodCut incluye un servidor **Model Context Protocol (`2024-11-05`)** en [mcp/bloodcut-mcp.mjs](../mcp/bloodcut-mcp.mjs) que permite a cualquier agente de IA (Antigravity, Claude Desktop, Cursor, Codex, etc.) controlar **el 100 % de la app macOS en vivo** con latencia de ~16 ms: importar material, editar clips, escuchar audio y detectar silencios, graduar color en 5 nodos, inventar nuevas transiciones/animaciones y ver el cuadro renderizado en Apple Metal.

---

## 1. Cómo conectarlo

1. Abrí **BloodCut** (`/Applications/BloodCut.app`). Al iniciar crea automáticamente `~/.bloodcut/ipc/req/` y `~/.bloodcut/ipc/res/` y escribe `~/.bloodcut/ipc/heartbeat.json`.
2. Agregá el bloque en tu configuración MCP (`mcp_config.json`, `claude_desktop_config.json`, `.cursor/mcp.json`, etc.):

```json
{
  "mcpServers": {
    "bloodcut": {
      "command": "node",
      "args": ["/ruta/a/bloodcut/mcp/bloodcut-mcp.mjs"]
    }
  }
}
```

> Requiere únicamente Node.js 18+ (`bloodcut-mcp.mjs` no tiene dependencias externas de npm).

---

## 2. Protocolo IPC local (`~/.bloodcut/ipc/`)

Cada llamada de un tool MCP se traduce a un archivo atómico (`.tmp` → `rename` → `.json`) en `~/.bloodcut/ipc/req/<id>.json`. El loop principal de BloodCut ([main.blood](../pkg/bc_app/main.blood)) lo lee de forma no bloqueante, ejecuta el comando directo sobre el `AppState` en vivo, actualiza Metal + CoreAudio y responde atómicamente en `~/.bloodcut/ipc/res/<id>.json`.

---

## 3. Recursos MCP (4)

| URI | Contenido |
| --- | --- |
| `bloodcut://state` | Estado vivo del estudio + JSON completo del proyecto activo |
| `bloodcut://projects` | Catálogo de proyectos `.bcut` en `~/.bloodcut/projects/` |
| `bloodcut://catalog` | Catálogo persistente `~/.bloodcut/catalog/catalog.json` |
| `bloodcut://fonts` | Catálogo completo de fuentes instaladas en macOS (CoreText) |

---

## 4. Catálogo completo de Tools (29)

### Estado y visión en vivo
- **`bloodcut_get_state`** — Devuelve playhead, duración, clips seleccionados, LUFS, luminancia promedio y el JSON completo del proyecto.
- **`bloodcut_capture_viewport`** — Renderiza el fotograma actual en Metal (con color grading, título CoreText y recorte *Detrás de la persona*) y devuelve el PNG en base64 directo al agente.

### Proyectos, navegación y transporte
- **`bloodcut_projects`** — `list`, `create`, `open`, `save` proyectos `.bcut`.
- **`bloodcut_navigate`** — Cambiar pantalla (`projects`, `editor`, `export`), workspace (`edit`, `color`, `audio`), tema (`obsidian`, `drafting_stock`), pestañas, aspecto (`16:9`, `9:16`, `4:5`, `1:1`, `2.39:1`) y modales.
- **`bloodcut_transport`** — `play`, `pause`, `toggle_play`, `seek`, `step_frame`, `prev_cut`, `next_cut`, `set_zoom`.

### Media, línea de tiempo y montaje
- **`bloodcut_import_media`** — Importa videos, fotos o audio reales desde disco vía AVFoundation (sondea resolución, fps, duración y audio real).
- **`bloodcut_generate_or_solid`** — Suma fondos sólidos, barras SMPTE o genera una toma cinematográfica local.
- **`bloodcut_timeline_select`** — Selección simple, múltiple o `select_all` / `deselect`.
- **`bloodcut_timeline_edit`** — `split_at_playhead`, `split_clip`, `move_clip`, `trim_in`, `trim_out`, `trim_left`, `trim_right`, `delete_clip`, `duplicate_clip`, `freeze_frame`, `toggle_reverse`, `toggle_disable`, `extract_audio`, `create_compound`, `pack_gaps`, `add_adjustment_layer`, `split_scenes`, `set_transition`, `undo`, `redo`.
- **`bloodcut_markers_and_guides`** — Marcadores de timeline, fotograma de portada, guías del cuadro y sub-carriles de keyframes.

### Transformación, animaciones, velocidad, IA y efectos
- **`bloodcut_clip_transform`** — Escala, posición X/Y, rotación, opacidad, modo de mezcla (16 modos), recorte, espejado y keyframes.
- **`bloodcut_clip_ai_and_style`** — Segmentación de persona con Apple Vision (sin fondo, desenfoque, color sólido), 7 shaders artísticos + 4 *A tu manera*, subida 4K, denoise, estabilización y reencuadre vertical `9:16`.
- **`bloodcut_clip_animation_and_speed`** — Las 62 animaciones built-in + custom del catálogo, velocidad constante y rampa de velocidad de 4 puntos.
- **`bloodcut_ai_pro_fx`** — Chroma Key + spill suppression, Smart Relight con máscara de persona, Face Beauty, Eliminación IA (inpainting armónico), Deflicker, Flujo óptico, Seguimiento de sujeto/rostro con Apple Vision, 24 efectos de video, Modificador de voz CoreAudio (7 modos), TTS nativo macOS → pista `A4`, traducción de subtítulos y 10 plantillas multipista.

### Títulos, fuentes del Mac, subtítulos y catálogo extensible
- **`bloodcut_titles_and_stickers`** — Crear/editar títulos (incluye `behind_person: true`), stickers vectoriales y posición/estilo.
- **`bloodcut_fonts`** — Listar/buscar las 200+ familias CoreText del Mac y aplicar cualquiera al título activo.
- **`bloodcut_subtitles_and_transcript`** — Transcripción local Whisper Large-v3-Turbo + Silero VAD, importar/exportar `.srt`, tachar palabras o silencios y corte sincronizado por texto.
- **`bloodcut_catalog_create`** — Inventar y persistir en `~/.bloodcut/catalog/catalog.json` nuevas animaciones, transiciones, estilos artísticos y efectos (por spec exacto o por prompt).
- **`bloodcut_catalog_manage`** — Listar, aplicar o eliminar ítems del catálogo persistente.

### Color Grading DaVinci (5 nodos)
- **`bloodcut_color_primary_and_wheels`** — Exposición, contraste, pivote, saturación, temperatura, tinte, sombras/altas luces, ruedas Lift/Gamma/Gain/Offset y modo Primary/Log/HDR.
- **`bloodcut_color_nodes_cst_hdr`** — Activar/desactivar nodos, Color Space Transform (Entrada/Salida), 6 zonas `JzAzBz` HDR, cortina A/B, ver original y modos QC (`false_color`, `zebra`).
- **`bloodcut_color_curves_hsl_window`** — Curvas YRGB + 6 curvas HSL, 8 bandas HSL + ColorSlice, calificador HSL, vista de máscara y Power Windows (círculo/rectángulo/gradiente).
- **`bloodcut_color_look_and_lut`** — Looks de película (Kodak 2383, Fujifilm 3513DI, Bleach Bypass), halación, bloom, grano 35 mm, viñeta, nitidez, detalle de medios tonos, cargar/exportar `.cube`, auto-color e igualar color contra clip de referencia.

### Audio, escucha acústica, exportación, CapCut y actualizaciones
- **`bloodcut_audio_mix_and_dsp`** — Faders `A1–A4` y master, mute/solo, EQ 4 bandas + 6 presets, limpieza de voz, auto-ducking, normalización LUFS, detección de pulsos y grabación de micrófono.
- **`bloodcut_audio_listen_and_analyze`** — Permite al agente **escuchar y analizar el audio real**: detección de silencios (`silencedetect`), medición real `ebur128` LUFS + True Peak, envolvente RMS dB con timestamps, pulsos PCM, extracción de fragmentos `.wav` (en disco o base64), marcado automático de silencios/pulsos en la timeline y corte sincronizado por rangos.
- **`bloodcut_export`** — Exportación real H.264 / H.265 / ProRes 422 HQ, subtítulos quemados o `.srt` y exportación a CapCut `draft_content.json`.
- **`bloodcut_capcut_local`** — Descubrir, abrir e importar borradores locales de CapCut Desktop y LUTs `.cube`.
- **`bloodcut_run_action`** — Ejecutar cualquiera de las 37 acciones de la paleta `⌘K`.
- **`bloodcut_updates`** — Consultar estado del actualizador, configurar URL del feed (`latest.json`), buscar actualizaciones, abrir modal de novedades o disparar la instalación atómica con reinicio.

---

## 5. Ejemplo de flujo automatizado con un agente

1. El agente llama `bloodcut_import_media` sobre una carpeta de clips 4K.
2. Usa `bloodcut_audio_listen_and_analyze(operation="detect_silences")` para encontrar pausas muertas y cortarlas con `cut_ranges`.
3. Aplica `bloodcut_color_look_and_lut` (Kodak 2383 + halación + grano sutil) y verifica el resultado visualmente con `bloodcut_capture_viewport`.
4. Agrega un título detrás de la persona (`bloodcut_titles_and_stickers`), genera subtítulos con Whisper (`bloodcut_subtitles_and_transcript`) y exporta en H.264 (`bloodcut_export`).
