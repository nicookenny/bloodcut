# BloodCut

**Native macOS video editor, 32-bit float color grading suite, and real-time audio studio written in [Blood Lang](https://blood-lang.org/) on Apple Metal, VideoToolbox, CoreAudio, and Apple Vision.**

BloodCut combines the speed and accessibility of modern timeline editors with DaVinci-class color science, ultra-low memory and CPU footprint on Apple Silicon, a real-time **Model Context Protocol (MCP)** server for AI-driven editing, and a built-in atomic auto-updater.

![BloodCut Editor — Obsidian Workspace](docs/images/edit_obsidian.jpg)

---

## Highlights

- **Apple Silicon Native & Featherweight** — Written in Blood Lang with direct Objective-C/C FFI into Apple Metal, VideoToolbox, Accelerate NEON, CoreText, CoreAudio, and Apple Vision Neural Engine. Zero Electron, zero Chromium, zero webview overhead.
- **960×540 1:1 Retina Preview + 540p Agency Proxies** — Hardware VideoToolbox streaming ring, zero-scale NEON BGRA→RGBA path, zero-copy Metal identity pass, hardware fast-skip catchup on raw 4K XAVC, and automatic background 540p proxy building with AAC audio.
- **DaVinci-Class 32-bit Float Color Pipeline** — DaVinci Wide Gamut (DWG) / DaVinci Intermediate (DI), 5-node color graph, Primary + Log + perceptual `JzAzBz` 6-zone HDR wheels, Fritsch-Butland YRGB & 6 HSL curves, 8-band HSL + ColorSlice, HSL Qualifier + Power Windows, Film Look Creator (Kodak 2383, Fujifilm 3513DI, Bleach Bypass, halation, bloom, 35 mm grain), 33³ `.cube` LUT export, and 5 real-time scopes.
- **Bit-Perfect 48 kHz CoreAudio Studio** — Exact 64-bit integer sample master clock (`0.0 ms` A/V drift), dual-slot chunked streaming with preloaded cuts (`0 ms` gap), 4-band biquad EQ, auto-ducking, live microphone recording (`A4`), voice changer FX, and LUFS normalization.
- **On-Device AI (Zero Cloud Required)** — Apple Vision person segmentation (*Título detrás de la persona*, background removal/blur/replace, subject tracking, smart relight), local Whisper Large-v3-Turbo subtitles & text-based cutting, FFmpeg silence & scene detection, and native macOS TTS.
- **Real-Time AI Agent Control (MCP)** — 29 live MCP tools + 4 resources (`mcp/bloodcut-mcp.mjs`) over `~/.bloodcut/ipc/` (~16 ms latency) letting agents inspect the live Metal viewport, listen to/analyze audio, cut clips, grade color, and invent persistent transitions, animations, styles, and effects.
- **Extensible Templates & Catalog** — Built-in project & multi-track templates, persistent programmable catalog (`~/.bloodcut/catalog/catalog.json`), full macOS CoreText system font selector (200+ fonts), and local CapCut Desktop draft & `.cube` LUT import/export.
- **Built-In Publisher & Atomic Auto-Updater** — One-command publishing (`scripts/publish_release.sh`) for local folders, LAN/Tailscale HTTP feeds, or GitHub Releases, with an in-app callout, release notes modal, streaming `SHA-256` verification, and atomic `.app` swap + relaunch.

---

## Real-World Performance (Apple Silicon M5, 5-min 27-Clip 4K Sony XAVC Project)

Measured live with macOS `ps`, `sample`, `heap`, and `footprint` on real 4K 10-bit 4:2:2 Sony `.MP4` footage from an external USB drive:

| Metric | BloodCut (`960×540` 1:1 Retina) |
| --- | --- |
| **Idle CPU (paused)** | `0.1 % – 0.3 %` |
| **4K Playback & Crossfade CPU** | `8.1 % – 9.7 %` |
| **Playback with Apple Vision Person Cutout** | `24.2 %` |
| **Idle RAM (RSS)** | `25 – 40 MB` (`0.2 %` system RAM) |
| **Active 4K Playback RAM (RSS)** | `110 – 168 MB` |
| **Physical Footprint (`footprint`)** | `172 MB` (auto-trimmed after 5 s idle) |
| **Audio Fidelity @ `t = 150 s` vs FFmpeg Master** | Pearson `1.00000000` (`max_diff = 0.00000000`) |
| **Rapid 5-min Timeline Scrub (19 seeks)** | `71.9 ms` avg seek, zero UI stalls |

---

## Workspaces

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/color_grading.jpg" alt="Color Grading Workspace" />
      <p align="center"><b>Color</b> — 5-node graph, 4 wheels, A/B wipe, RGB Parade & Vectorscope</p>
    </td>
    <td width="50%">
      <img src="docs/images/audio_studio.jpg" alt="Audio Studio Workspace" />
      <p align="center"><b>Audio</b> — 4-band EQ, beat markers, faders, LUFS & live mic recording</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/projects_hub.jpg" alt="Projects Hub" />
      <p align="center"><b>Inicio</b> — Recent projects, templates & local CapCut drafts</p>
    </td>
    <td width="50%">
      <img src="docs/images/drafting_stock.jpg" alt="Drafting Stock Light Theme" />
      <p align="center"><b>Drafting Stock</b> — Warm light presentation theme</p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/command_palette.jpg" alt="Command Palette" />
      <p align="center"><b>Todas las acciones (⌘K)</b> — 37 instant editorial, AI & audio commands</p>
    </td>
    <td width="50%">
      <img src="docs/images/export_screen.jpg" alt="Export Screen" />
      <p align="center"><b>Exportar</b> — H.264, H.265, ProRes 422 HQ, burned/sidecar .srt & CapCut</p>
    </td>
  </tr>
</table>

---

## Quick Start

### Option 1 — Download Prebuilt macOS App (Apple Silicon)

1. Download the latest `BloodCut-*-arm64.zip` from [**GitHub Releases**](https://github.com/nicookenny/bloodcut/releases/latest).
2. Unzip and move `BloodCut.app` into `/Applications/`.
3. Open BloodCut — future updates will notify you automatically via the in-app callout and self-update with `SHA-256` verification.

> **Requirements:** macOS 14.0+ (Apple Silicon recommended). Install `ffmpeg` (`brew install ffmpeg`) for hardware 540p proxy generation, scene/silence analysis, and H.264/H.265/ProRes export.

### Option 2 — Build from Source

Requires the [Blood Lang](https://blood-lang.org/) toolchain (`blood`), Xcode Command Line Tools (`clang`), and optionally `ffmpeg` + `node` (for the MCP server).

```bash
git clone https://github.com/nicookenny/bloodcut.git
cd bloodcut

# Typecheck all 5 packages
blood check

# Run the full release test suite (26 tests: Metal GPU, Vision, CoreAudio, timeline stress, MCP, updater)
blood test --release

# Build optimized native macOS binary
blood build pkg/bc_app --release

# Package, sign & install /Applications/BloodCut.app
./scripts/publish_release.sh --version 1.1.0 --skip-build --install-local
open -a /Applications/BloodCut.app
```

### CLI Modes

```bash
# Capture Retina 2x headless Apple Metal screenshots of all studio screens
./bc_app --headless-render ./screenshots

# Bake and export the active grade as a 33x33x33 .cube 3D LUT
./bc_app --export-lut ./BloodCut_Look.cube

# Export project as a CapCut Desktop draft_content.json
./bc_app --export-capcut ./draft_content.json

# Render graded video via Apple Metal + FFmpeg
./bc_app --export-video ./output.mp4
```

---

## Documentation

| Guide | What it covers |
| --- | --- |
| [**docs/EXTENDING.md**](docs/EXTENDING.md) | **How to add Templates, Animations, Transitions, Artistic Styles, Video Effects, LUTs & CapCut Drafts** (both zero-code JSON/MCP and native Blood code) |
| [**docs/ARCHITECTURE.md**](docs/ARCHITECTURE.md) | Workspace packages, Flicks timebase, Metal compute shaders, VideoToolbox streaming/proxies, CoreAudio 64-bit clock, Vision IA & memory model |
| [**docs/MCP.md**](docs/MCP.md) | Complete Real-Time MCP Server guide (29 tools + 4 resources, IPC protocol, Claude/Cursor/Antigravity setup, AI editing recipes) |
| [**docs/RELEASES.md**](docs/RELEASES.md) | Publishing releases locally, over Wi-Fi/LAN/Tailscale, or on GitHub Releases + how the atomic `SHA-256` auto-updater works |
| [**docs/COLOR_PIPELINE.md**](docs/COLOR_PIPELINE.md) | DaVinci Wide Gamut / Intermediate, 5-node serial graph, `JzAzBz` HDR, curves, 8-band HSL, Power Windows, LUTs & scopes |
| [**docs/SHORTCUTS.md**](docs/SHORTCUTS.md) | Complete keyboard shortcuts, trackpad pinch-to-zoom, frame stepping & timeline controls |
| [**CONTRIBUTING.md**](CONTRIBUTING.md) | Dev workflow, testing, code structure, and BloodCut UI/brand guidelines |

---

## Repository Structure

```text
bloodcut/
├── workspace.blood           # Blood workspace manifest (5 packages)
├── pkg/
│   ├── bc_time/              # Exact Flicks timebase (705,600,000/s) & SMPTE timecode
│   ├── bc_color/             # Pure-Blood 32-bit float color engine, CST, HDR, LUTs & 5 scopes
│   ├── bc_timeline/          # Tracks, clips, keyframes, undo history, .bcut, CapCut & AI Catalog
│   ├── bc_media/             # Metal GPU compute, VideoToolbox, CoreAudio, Vision, CoreText & Updater FFI
│   └── bc_app/               # Native GPU desktop UI, 66 views/modals, MCP IPC loop & tests
├── mcp/
│   ├── bloodcut-mcp.mjs      # Real-time stdio MCP server (29 tools + 4 resources)
│   └── README.md             # Quick MCP setup
├── scripts/
│   ├── publish_release.sh    # 1-command local / LAN / GitHub release publisher
│   └── release_server.py     # Zero-dependency LAN/local release feed server
├── assets/demo/              # Built-in cinema plates & cutouts for the demo project
├── brand/                    # Brand book HTML showcase, SVG logos & icon kit
└── docs/                     # Full engineering, templates, MCP, color & release docs
```

---

## License

Released under the [MIT License](LICENSE).
