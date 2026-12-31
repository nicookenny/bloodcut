# BloodCut Real-Time MCP Server (`bloodcut-mcp`)

Servidor **Model Context Protocol (MCP 2024-11-05)** en tiempo real para controlar **el 100 % de BloodCut Studio** directamente desde agentes de IA (Antigravity, Claude Desktop, Cursor, Codex, etc.) con latencia de ~16 ms sobre el estudio macOS en vivo.

## Cómo conectarlo en tu agente

Agregá este bloque en tu configuración MCP (`mcp_config.json`, `claude_desktop_config.json`, `.cursor/mcp.json`, etc.):

```json
{
  "mcpServers": {
    "bloodcut": {
      "command": "node",
      "args": ["/path/to/bloodcut/mcp/bloodcut-mcp.mjs"]
    }
  }
}
```

## Herramientas disponibles (28 tools + 4 recursos)

- **Estado y visión en vivo**: `bloodcut_get_state`, `bloodcut_capture_viewport` (devuelve la imagen PNG renderizada en Metal directamente al agente), `bloodcut://state`, `bloodcut://projects`, `bloodcut://catalog`, `bloodcut://fonts`
- **Catálogo de fuentes del Mac**: `bloodcut_fonts` (lista y busca todas las fuentes instaladas en macOS vía CoreText y aplica cualquiera en tiempo real con render nativo y exportación)
- **Catálogo persistente extensible por IA (`~/.bloodcut/catalog/catalog.json`)**: `bloodcut_catalog_create` y `bloodcut_catalog_manage` (la IA puede inventar y guardar nuevas animaciones, transiciones, shaders/estilos y efectos con parámetros matemáticos exactos o por descripción, y quedan disponibles en el catálogo de la app)
- **Escucha y análisis acústico de audio para agentes**: `bloodcut_audio_listen_and_analyze` (detección real de silencios con FFmpeg `silencedetect`, medición real `ebur128` LUFS + True Peak, envolvente RMS dB con timestamps, detección real de pulsos PCM, extracción de fragmentos `.wav` en disco o base64 para escuchar directamente, marcado de silencios/pulsos en la línea de tiempo y corte sincronizado por rangos)
- **Suite IA Pro, 24 Transiciones, 24 Efectos de Video y 10 Plantillas**: `bloodcut_ai_pro_fx` (Chroma Key, Smart Relight, Face Beauty, Eliminación IA / inpainting, Deflicker, Flujo óptico, Seguimiento de sujeto/rostro con Apple Vision, 24 efectos de video, Modificador de voz CoreAudio 7 modos, Texto a voz nativo macOS -> A4, Traducción de subtítulos Whisper, 10 plantillas multipista)
- **Interop local con CapCut Desktop**: `bloodcut_capcut_local` (detecta, abre e importa tus propios borradores locales de `~/Movies/CapCut` y tus `.cube` LUTs locales en 1 paso)
- **Proyectos y navegación**: `bloodcut_projects` (`list/create/open/save`), `bloodcut_navigate` (pantallas, workspaces, temas Obsidian / Drafting Stock, tabs, modales), `bloodcut_transport` (`play/pause/seek/step_frame/prev_cut/next_cut`)
- **Media e IA generativa**: `bloodcut_import_media` (video/foto/audio reales con AVFoundation), `bloodcut_generate_or_solid` (fondos lisos, barras SMPTE, toma generada local)
- **Línea de tiempo completa**: `bloodcut_timeline_select` (single, multi-select, all), `bloodcut_timeline_edit` (cortar, mover, trim in/out, Q/W, ripple delete, duplicar, congelar, invertir, desactivar, extraer audio, clip combinado, cerrar huecos, capa de ajuste, separar por escenas FFmpeg, transiciones, undo/redo), `bloodcut_markers_and_guides`
- **Transformación, IA visual, estilos y animaciones**: `bloodcut_clip_transform` (escala, pos, rotación, opacidad, mezcla, recorte), `bloodcut_clip_ai_and_style` (segmentación de persona con Apple Vision Neural Engine, 7 shaders artísticos + 4 *A tu manera*, 4K/sin ruido, estabilización, reencuadre vertical 9:16), `bloodcut_clip_animation_and_speed` (62 animaciones + velocidad + rampa de 4 puntos)
- **Títulos, Stickers, Whisper y Cortar por texto**: `bloodcut_titles_and_stickers` (incluye *Detrás de la persona*), `bloodcut_subtitles_and_transcript` (Whisper Large-v3-Turbo + Silero VAD local, `.srt`, tachar palabras/silencios y corte sincronizado)
- **Color Grading DaVinci completo (5 nodos)**: `bloodcut_color_primary_and_wheels`, `bloodcut_color_nodes_cst_hdr`, `bloodcut_color_curves_hsl_window`, `bloodcut_color_look_and_lut` (CST, 6 zonas JzAzBz HDR, 4 ruedas, YRGB+6 curvas HSL, recorte suave, 8 bandas HSL, calificador, ventana de potencia, máscara, looks, `.cube`, automático e igualar color)
- **Audio 48 kHz CoreAudio**: `bloodcut_audio_mix_and_dsp` (faders, mute/solo, EQ 4 bandas + 6 presets, limpieza de voz, auto-duck, LUFS, detección de pulsos, grabación en vivo de micrófono)
- **Exportación y acciones rápidas**: `bloodcut_export` (H.264 / H.265 / ProRes 422 HQ + subtítulos quemados o `.srt` + borrador CapCut), `bloodcut_run_action` (las 37 acciones de `⌘K`)
