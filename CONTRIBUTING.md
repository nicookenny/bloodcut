# Contribuir a BloodCut

¡Las contribuciones son bienvenidas! BloodCut es un proyecto open-source bajo licencia MIT.

## Requisitos de desarrollo

- **macOS 14.0+** (Apple Silicon recomendado)
- Toolchain de **[Blood Lang](https://blood-lang.org/)** (`blood`)
- Xcode Command Line Tools (`clang`, Metal & AVFoundation SDKs)
- `ffmpeg` (`brew install ffmpeg`) para exportación y proxies
- `node` 18+ para el servidor MCP (`mcp/bloodcut-mcp.mjs`)

## Flujo de desarrollo

```bash
# 1. Verificar tipos en los 5 paquetes
blood check

# 2. Correr los 26 tests (unitarios, Metal GPU, Vision, CoreAudio, timeline stress, MCP y updater)
blood test --release

# 3. Compilar el binario nativo
blood build pkg/bc_app --release

# 4. Empaquetar y probar localmente en /Applications/BloodCut.app
./scripts/publish_release.sh --version 1.1.1 --skip-build --install-local
open -a /Applications/BloodCut.app
```

## Principios de ingeniería y diseño

1. **Memoria y CPU acotados:** toda caché nueva debe tener techo explícito y liberar recursos en `bc_av_purge_caches()` / `bc_av_trim_idle_memory()`. Nunca bloquear el hilo principal de UI con I/O de disco ni con decodificación 4K sincrónica; mantener el CPU en reposo por debajo del `1 %`.
2. **Audio RT-safe:** ningún `malloc`, `free`, bloqueo o Objective-C alloc dentro de `bc_audio_render_cb`. Usar únicamente reloj entero de 64 bits (`int64_t`) a `48 000 Hz`.
3. **Sistema de diseño BloodCut:** respetar los tokens de `pkg/bc_app/theme.blood` (temas **Obsidian** y **Drafting Stock**), las 4 apariciones del rojo (símbolo, Exportar, selección y playhead), paneles separados por `8 pt` de aire y copy en español rioplatense claro, directo y con coma decimal y signo menos real `−`.
4. **Tests antes de abrir PR:** toda nueva feature o fix debe pasar `blood check && blood test --release` sin regresiones.
