#!/usr/bin/env node
/**
 * BloodCut Real-Time MCP Server (Model Context Protocol 2024-11-05, stdio JSON-RPC 2.0)
 *
 * Controls a live running macOS BloodCut.app studio in real time (~16 ms latency)
 * via atomic IPC mailbox (~/.bloodcut/ipc/req -> ~/.bloodcut/ipc/res):
 *   - Projects, Workspaces, Theme, Navigation & Modals
 *   - Media Import (video/photo/audio), Solid Backgrounds, Local AI Shot Generation
 *   - Full Multi-Track Timeline Editing (split, trim, move, ripple delete, pack gaps, freeze, reverse, scenes)
 *   - Transforms, Crop, Masks, 62 Live Animations, Speed & 4-Point Ramps
 *   - On-Device AI: Apple Vision Person Segmentation, 7 Artistic Shaders (+ A tu manera),
 *     Whisper Large-v3-Turbo Subtitles & Text-Based Editing ("Cortar por texto")
 *   - Full 5-Node DaVinci Color Grading (CST, 6-Zone JzAzBz HDR, LGG/Offset Wheels, YRGB+HSL Curves,
 *     Soft Clip, 8-Band HSL, Qualifier, Power Windows, Mask View, Film Looks, .cube LUTs, Auto/Match)
 *   - Audio Mixing (Faders, 4-Band EQ, 6 Presets, Voice DSP, LUFS Normalization, Beats, Live Mic Rec)
 *   - Multi-Codec Export (H.264, H.265, ProRes 422 HQ + Burn-in/.srt) & Live PNG Viewport Capture!
 */

import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import crypto from "node:crypto";
import { spawn } from "node:child_process";
import readline from "node:readline";

const IPC_ROOT = path.join(os.homedir(), ".bloodcut", "ipc");
const REQ_DIR = path.join(IPC_ROOT, "req");
const RES_DIR = path.join(IPC_ROOT, "res");
const HEARTBEAT = path.join(IPC_ROOT, "heartbeat.json");
const APP_PATH = "/Applications/BloodCut.app";

fs.mkdirSync(REQ_DIR, { recursive: true });
fs.mkdirSync(RES_DIR, { recursive: true });

function sleep(ms) {
  return new Promise((r) => setTimeout(r, ms));
}

function isHeartbeatRecent(maxAgeMs = 60000) {
  try {
    const st = fs.statSync(HEARTBEAT);
    return Date.now() - st.mtimeMs < maxAgeMs;
  } catch {
    return false;
  }
}

async function ensureAppRunning() {
  if (isHeartbeatRecent(15000)) return;
  if (fs.existsSync(APP_PATH)) {
    spawn("open", ["-a", APP_PATH], { detached: true, stdio: "ignore" }).unref();
    for (let i = 0; i < 40; i++) {
      await sleep(150);
      if (isHeartbeatRecent(10000)) return;
    }
  }
}

async function sendIpcCommand(cmdObj, timeoutMs = 45000) {
  fs.mkdirSync(REQ_DIR, { recursive: true });
  fs.mkdirSync(RES_DIR, { recursive: true });

  const id = `${Date.now()}_${crypto.randomBytes(4).toString("hex")}`;
  const reqTmp = path.join(REQ_DIR, `${id}.tmp`);
  const reqFile = path.join(REQ_DIR, `${id}.json`);
  const resFile = path.join(RES_DIR, `${id}.json`);

  const payload = {
    action: "get_state",
    id: 0,
    id2: 0,
    idx: 0,
    name: "",
    text: "",
    path: "",
    mode: "",
    start_ms: 0,
    end_ms: 0,
    dur_ms: 0,
    value: 0.0,
    v2: 0.0,
    v3: 0.0,
    v4: 0.0,
    flag: false,
    flag2: false,
    int_val: 0,
    hex: 0,
    ...cmdObj,
  };

  fs.writeFileSync(reqTmp, JSON.stringify(payload), "utf8");
  fs.renameSync(reqTmp, reqFile);

  const deadline = Date.now() + timeoutMs;
  let autoLaunched = false;
  while (Date.now() < deadline) {
    if (fs.existsSync(resFile)) {
      const raw = fs.readFileSync(resFile, "utf8");
      try { fs.unlinkSync(resFile); } catch {}
      return JSON.parse(raw);
    }
    if (!autoLaunched && Date.now() - (deadline - timeoutMs) > 800) {
      autoLaunched = true;
      await ensureAppRunning();
    }
    await sleep(18);
  }
  try { fs.unlinkSync(reqFile); } catch {}
  throw new Error(
    "BloodCut.app no respondió a tiempo. Abrí /Applications/BloodCut.app y volvé a intentar."
  );
}

// ============================================================================
// Tool Definitions (25 Comprehensive Tools covering 100% of BloodCut!)
// ============================================================================

const TOOLS = [
  {
    name: "bloodcut_get_state",
    description:
      "Read the complete live BloodCut studio state: current screen/workspace/theme, playhead, selection, LUFS, exposure stats, and the full JSON project (assets, V1/V2/T1/S1/A1-A4 tracks & clips, subtitles, transcript tokens, markers, color grades).",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "bloodcut_capture_viewport",
    description:
      "Capture the current live Metal-graded video frame from BloodCut as a PNG image so you can visually inspect cuts, titles, shaders, person segmentation, and color grading in real time.",
    inputSchema: {
      type: "object",
      properties: {
        path: { type: "string", description: "Optional output PNG path (defaults to ~/.bloodcut/ipc/viewport_latest.png)." },
        include_image: { type: "boolean", description: "If true (default), return the PNG inline as an MCP image block." },
      },
    },
  },
  {
    name: "bloodcut_projects",
    description: "List, create, open, or save BloodCut projects (.bcut).",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["list", "create", "open", "save"] },
        name: { type: "string", description: "Project name (for create or open by name)." },
        idx: { type: "integer", description: "Project catalog index (for open)." },
        aspect: { type: "string", enum: ["16:9", "9:16", "4:5", "1:1", "2.39:1"] },
        fps: { type: "integer", enum: [24, 30, 60] },
        is_4k: { type: "boolean" },
        dwg_managed: { type: "boolean" },
        path: { type: "string", description: "Optional .bcut file path for save." },
      },
    },
  },
  {
    name: "bloodcut_navigate",
    description:
      "Navigate BloodCut live UI: switch screen (projects/editor/export), workspace (edit/color/audio), theme (obsidian/drafting_stock), library tab, inspector tab, sequence aspect ratio, or open/close modals (prefs/new_project/record/palette/none).",
    inputSchema: {
      type: "object",
      properties: {
        screen: { type: "string", enum: ["projects", "editor", "export"] },
        workspace: { type: "string", enum: ["edit", "color", "audio"] },
        theme: { type: "string", enum: ["obsidian", "drafting_stock"] },
        library_tab: { type: "string", enum: ["media", "audio", "text", "stickers", "captions", "effects", "templates"] },
        library_sub_tab: { type: "integer", description: "0=first, 1=second (e.g. Fondos/Transcripción/Looks), 2=third (Generar/Efectos)." },
        inspector_tab: { type: "string", enum: ["video", "audio", "speed", "animation", "adjust", "style", "text", "sticker"] },
        aspect: { type: "string", enum: ["16:9", "9:16", "4:5", "1:1", "2.39:1"] },
        modal: { type: "string", enum: ["prefs", "new_project", "record", "palette", "none"] },
        prefs_tab: { type: "integer", description: "0=Apariencia, 1=Rendimiento, 2=Color, 3=Audio, 4=Atajos." },
      },
    },
  },
  {
    name: "bloodcut_transport",
    description: "Control playback and timeline playhead in real time.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["play", "pause", "toggle_play", "seek", "step_frame", "prev_cut", "next_cut"] },
        time_ms: { type: "integer", description: "Target timestamp in ms (for seek)." },
        frames: { type: "integer", description: "Frame delta, e.g. +1 or -5 (for step_frame)." },
      },
    },
  },
  {
    name: "bloodcut_import_media",
    description:
      "Import a local video (.mp4/.mov/.mkv), image (.png/.jpg/.webp), or audio (.wav/.mp3/.m4a) file into BloodCut, generate its thumbnail, load audio into CoreAudio, and optionally append it onto the timeline.",
    inputSchema: {
      type: "object",
      required: ["path"],
      properties: {
        path: { type: "string", description: "Absolute local path to media file." },
        pool_only: { type: "boolean", description: "If true, only add to Media Pool without appending to timeline." },
      },
    },
  },
  {
    name: "bloodcut_generate_or_solid",
    description: "Add a solid color / SMPTE color bars background or generate a local AI cinematic shot (.png) and append it to the timeline.",
    inputSchema: {
      type: "object",
      required: ["kind"],
      properties: {
        kind: { type: "string", enum: ["solid", "smpte_bars", "ai_shot"] },
        name: { type: "string" },
        hex: { type: "integer", description: "RGB hex integer for solid (e.g. 0x0a0a0b or 0xe12631)." },
        prompt: { type: "string", description: "Atmospheric prompt for ai_shot (e.g. 'Atardecer dorado en el mar')." },
        duration_sec: { type: "integer", description: "Duration in seconds (3, 5, or 8)." },
      },
    },
  },
  {
    name: "bloodcut_timeline_select",
    description: "Select a clip, multi-select toggle, select all clips, or deselect.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["select", "toggle", "select_all", "deselect"] },
        clip_id: { type: "integer" },
      },
    },
  },
  {
    name: "bloodcut_timeline_edit",
    description:
      "Perform core NLE timeline operations in real time: split, trim, move, ripple delete, duplicate, freeze frame, reverse, disable, extract audio, compound clip, pack V1 gaps, add adjustment layer, auto scene detection, transitions, undo/redo.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: {
          type: "string",
          enum: [
            "split_at_playhead", "split_clip", "move_clip", "trim_in", "trim_out",
            "trim_left", "trim_right", "delete_clip", "duplicate_clip", "freeze_frame",
            "toggle_reverse", "toggle_disable", "extract_audio", "create_compound",
            "pack_gaps", "add_adjustment_layer", "split_scenes", "cycle_transition",
            "append_asset", "undo", "redo",
          ],
        },
        clip_id: { type: "integer" },
        asset_id: { type: "integer", description: "For append_asset." },
        start_ms: { type: "integer", description: "Timestamp in ms (for split_clip, move_clip, trim_in)." },
        dur_ms: { type: "integer", description: "Duration in ms (for trim_out)." },
        ripple: { type: "boolean", description: "Close gap on delete_clip." },
      },
    },
  },
  {
    name: "bloodcut_markers_and_guides",
    description: "Add markers, set cover frame (Portada), toggle rule-of-thirds/safe-area guides, expand keyframe lanes, or toggle scale keyframe.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["add_marker", "set_cover_frame", "set_guides", "set_keyframes_expanded", "toggle_scale_keyframe"] },
        label: { type: "string" },
        time_ms: { type: "integer" },
        enabled: { type: "boolean" },
      },
    },
  },
  {
    name: "bloodcut_clip_transform",
    description: "Set live 2D transform (scale, position X/Y, rotation), opacity, crop rectangle, or blend mode on a video/overlay clip.",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        scale_pct: { type: "number", description: "10..400" },
        pos_x: { type: "number", description: "-960..960" },
        pos_y: { type: "number", description: "-540..540" },
        rotation_deg: { type: "number", description: "-180..180" },
        opacity: { type: "number", description: "0..100" },
        blend_mode: { type: "string", enum: ["normal", "multiply", "screen", "overlay", "soft_light", "hard_light", "darken", "lighten", "add", "difference"] },
        crop: {
          type: "object",
          properties: { l: { type: "number" }, t: { type: "number" }, r: { type: "number" }, b: { type: "number" } },
        },
      },
    },
  },
  {
    name: "bloodcut_clip_ai_and_style",
    description:
      "Apply on-device AI & visual styles live: Apple Vision person segmentation background (0=Original, 1=Sin fondo, 2=Desenfocado, 3=Color liso), 7 live artistic pixel shaders (1=Gouache, 2=Carbonilla, 3=Trama, 4=Serigrafía, 5=Cianotipo, 6=Super 8, 7=Térmica, 8..11=A tu manera 1..4), 4K definition/denoise, stabilization, quick FX, or vertical 9:16 auto-reframe.",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        bg_mode: { type: "integer", description: "0=Original, 1=Sin fondo, 2=Desenfocado, 3=Color liso" },
        bg_color_hex: { type: "integer", description: "RGB hex when bg_mode=3 (e.g. 0x0f3d39)" },
        art_style: { type: "integer", description: "0=Original, 1=Gouache, 2=Carbonilla, 3=Trama, 4=Serigrafía, 5=Cianotipo, 6=Super 8, 7=Térmica, 8..11=A tu manera" },
        art_intensity: { type: "number", description: "0.0..1.0" },
        definition_mode: { type: "integer", description: "0=Original, 1=Subida a 4K, 2=Sin ruido" },
        stabilize_mode: { type: "integer", description: "0=Original, 1=Estable, 2=Cámara fija" },
        quick_fx: { type: "integer", description: "Toggle: 0=Viñeta, 1=Desenfoque, 2=Monocromo, 3=Espejo" },
        auto_reframe_vertical: { type: "boolean", description: "Reframe whole sequence to 9:16 with safe guides." },
      },
    },
  },
  {
    name: "bloodcut_clip_animation_and_speed",
    description: "Apply any of the 62 live Entrada (1..22), Salida (23..42), or Combinado/Bucle (43..62) animations, or set constant speed / 4-point Speed Ramp.",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        anim_group: { type: "string", enum: ["in", "out", "combo"] },
        anim_id: { type: "integer", description: "0=Ninguna, 1..22 Entrada, 23..42 Salida, 43..62 Combinado" },
        anim_dur_ms: { type: "integer", description: "100..5000 ms" },
        speed: { type: "number", description: "0.25..4.0" },
        speed_ramp: {
          type: "object",
          properties: { enabled: { type: "boolean" }, p0: { type: "number" }, p1: { type: "number" }, p2: { type: "number" }, p3: { type: "number" } },
        },
      },
    },
  },
  {
    name: "bloodcut_titles_and_stickers",
    description: "Add or edit on-screen titles (incl. 'Detrás de la persona' depth behind segmented person!) or add any of the 12 vector stickers onto S1.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["add_title", "edit_title", "add_sticker"] },
        clip_id: { type: "integer" },
        text: { type: "string" },
        preset: { type: "integer", description: "0=Título Anton, 1=Tercio inferior, 2=Capítulo" },
        font_id: { type: "integer", description: "0=Anton, 1=Inter, 2=Mono" },
        align: { type: "integer", description: "0=Izquierda, 1=Centro, 2=Derecha" },
        color_hex: { type: "integer", description: "RGB hex (e.g. 0xf3f1ec, 0xd1bc8c, 0xe12631)" },
        behind_person: { type: "boolean", description: "Place title BEHIND the segmented person foreground!" },
        sticker_id: { type: "integer", description: "0..11 vector sticker index" },
      },
    },
  },
  {
    name: "bloodcut_subtitles_and_transcript",
    description:
      "Run REAL local Whisper Large-v3-Turbo + Silero VAD transcription, import/export .srt, add subtitle cues, or perform text-based editing ('Cortar por texto': strike words/silences and synced ripple-cut video+audio).",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: {
          type: "string",
          enum: ["generate_whisper", "add_cue", "import_srt", "export_srt", "mark_token", "mark_silences", "cut_marked", "cut_all_silences"],
        },
        lang: { type: "string", enum: ["es", "en", "pt", "auto"] },
        path: { type: "string", description: ".srt path for import/export" },
        start_ms: { type: "integer" },
        end_ms: { type: "integer" },
        text: { type: "string" },
        token_id: { type: "integer", description: "TranscriptToken id for mark_token" },
        struck: { type: "boolean", description: "Mark or unmark token/silences" },
      },
    },
  },
  {
    name: "bloodcut_color_primary_and_wheels",
    description:
      "Grade clip Primaries in 32-bit float Metal/DWG: Exposure, Contrast, Pivot, Temp, Tint, Saturation, Color Boost, Highlights, Shadows, Lum Mix, and 4 Color Wheels (0=Lift, 1=Gamma, 2=Gain, 3=Offset).",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        exposure: { type: "number" },
        contrast: { type: "number" },
        pivot: { type: "number" },
        temp: { type: "number" },
        tint: { type: "number" },
        saturation: { type: "number" },
        color_boost: { type: "number" },
        highlights: { type: "number" },
        shadows: { type: "number" },
        wheel: {
          type: "object",
          properties: { which: { type: "integer", description: "0=Lift, 1=Gamma, 2=Gain, 3=Offset" }, x: { type: "number" }, y: { type: "number" }, master: { type: "number" } },
        },
        auto_color: { type: "boolean", description: "Run real histogram auto-tone solver." },
        match_clip_id: { type: "integer", description: "Run real Reinhard statistical Color Match against ref clip." },
        apply_to_all: { type: "boolean", description: "Apply active grade to all V1/V2 clips." },
      },
    },
  },
  {
    name: "bloodcut_color_nodes_cst_hdr",
    description: "Control Color Node Graph (0=Entrada, 1=Primarias, 2=Curvas, 3=HSL, 4=Look), Camera CST (0=Rec709, 1=AppleLog, 2=SLog3, 3=LogC3), 6-Zone JzAzBz HDR stops, and Viewer QC (Wipe, Original, FalseColor, Zebra).",
    inputSchema: {
      type: "object",
      properties: {
        select_node: { type: "integer", description: "0..4" },
        toggle_node: { type: "object", properties: { idx: { type: "integer" }, enabled: { type: "boolean" } } },
        reset_node: { type: "integer", description: "0..4" },
        cst_preset: { type: "integer", description: "0=Rec709, 1=AppleLog->DWG, 2=SLog3->DWG, 3=LogC3->DWG" },
        hdr_zone: { type: "object", properties: { zone: { type: "integer", description: "0=Negro..5=Especular" }, stops: { type: "number" } } },
        viewer: {
          type: "object",
          properties: { wipe_enabled: { type: "boolean" }, wipe_x: { type: "number" }, show_original: { type: "boolean" }, qc_mode: { type: "string", enum: ["normal", "false_color", "zebra"] } },
        },
      },
    },
  },
  {
    name: "bloodcut_color_curves_hsl_window",
    description: "Control YRGB + 6 Resolve HSL Curves, Soft Clip, 8-Band HSL + ColorSlice Density, HSL Qualifier, Power Windows (circle/rect/gradient), and Mask View.",
    inputSchema: {
      type: "object",
      properties: {
        curve_point: { type: "object", properties: { ch: { type: "integer", description: "0=Y,1=R,2=G,3=B,4=HxS,5=LxS,6=HxH,7=HxL,8=SxS" }, pt_ix: { type: "integer" }, y: { type: "number" } } },
        soft_clip: { type: "object", properties: { which: { type: "integer", description: "0=high,1=high_soft,2=low,3=low_soft" }, value: { type: "number" } } },
        hsl_band: { type: "object", properties: { band: { type: "integer", description: "0=Rojo..7=Magenta" }, hue: { type: "number" }, sat: { type: "number" }, lum: { type: "number" }, density: { type: "number" } } },
        qualifier: { type: "object", properties: { enabled: { type: "boolean" }, invert: { type: "boolean" }, hue_center: { type: "number" }, hue_width: { type: "number" }, sat_low: { type: "number" }, lum_low: { type: "number" } } },
        show_mask: { type: "boolean" },
        power_window: { type: "object", properties: { shape: { type: "string", enum: ["none", "circle", "rect", "gradient"] }, cx: { type: "number" }, cy: { type: "number" }, softness: { type: "number" }, invert: { type: "boolean" } } },
      },
    },
  },
  {
    name: "bloodcut_color_look_and_lut",
    description: "Apply Film Stock Looks (0=Kodak 2383, 1=Fuji 3513DI, 2=Bleach Bypass, 3=Apple Log, 4=Neutro), adjust Film FX (stock_blend, halation, bloom, grain, vignette, sharpen, midtone_detail), or load/export 33³ .cube 3D LUTs.",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        look_preset: { type: "integer", description: "0=Kodak2383, 1=Fuji3513, 2=Bleach, 3=AppleLog, 4=Neutro" },
        stock_blend: { type: "number" },
        halation: { type: "number" },
        bloom: { type: "number" },
        grain: { type: "number" },
        vignette: { type: "number" },
        sharpen: { type: "number" },
        midtone_detail: { type: "number" },
        load_cube_path: { type: "string" },
        load_cube_intensity: { type: "number" },
        export_cube_path: { type: "string" },
      },
    },
  },
  {
    name: "bloodcut_audio_mix_and_dsp",
    description:
      "Control live 48 kHz CoreAudio mixer: track gains (0=Voz, 1=Música, 2=Olas, 3=A4, 99=Master), mute/solo, 4-band EQ + 6 presets (0=A mano, 1=Plano, 2=Voz clara, 3=Cálido, 4=Más aire, 5=Teléfono), voice DSP (isolate/echo/de-ess/leveler/pan), clean voice, auto-duck, LUFS normalization, beat detection, and live mic recording.",
    inputSchema: {
      type: "object",
      properties: {
        track_gain: { type: "object", properties: { track_ix: { type: "integer", description: "0..3 or 99=Master" }, db: { type: "number" } } },
        track_mute_solo: { type: "object", properties: { track_ix: { type: "integer" }, muted: { type: "boolean" }, solo: { type: "boolean" } } },
        eq_band: { type: "object", properties: { band: { type: "integer", description: "0=80Hz, 1=320Hz, 2=2.4kHz, 3=9kHz" }, db: { type: "number" } } },
        eq_preset: { type: "integer", description: "0=A mano, 1=Plano, 2=Voz clara, 3=Cálido, 4=Más aire, 5=Teléfono" },
        voice_dsp: { type: "object", properties: { isolate: { type: "number" }, echo: { type: "number" }, de_ess: { type: "number" }, leveler: { type: "number" }, pan: { type: "number" } } },
        clean_voice: { type: "boolean" },
        auto_duck: { type: "boolean" },
        normalize_lufs: { type: "number", description: "Normalize mix to target LUFS (e.g. -14, -16, -23)." },
        detect_beats: { type: "boolean" },
        record_voice: { type: "string", enum: ["start", "stop"] },
      },
    },
  },
  {
    name: "bloodcut_export",
    description: "Render & export the current timeline to playable H.264 / H.265 / ProRes 422 HQ video (with optional burned-in or .srt sidecar subtitles) or export a CapCut Desktop draft_content.json.",
    inputSchema: {
      type: "object",
      required: ["kind", "path"],
      properties: {
        kind: { type: "string", enum: ["video", "capcut_draft"] },
        path: { type: "string", description: "Output file path (e.g. /Users/you/Desktop/corte.mp4)." },
        preset: { type: "string", enum: ["youtube", "reels", "instagram", "master"] },
        codec: { type: "integer", description: "0=H.264, 1=H.265, 2=ProRes 422 HQ" },
        sub_mode: { type: "integer", description: "0=Sin subtítulos, 1=Sobre la imagen, 2=Archivo .srt aparte" },
        is_4k: { type: "boolean" },
        max_seconds: { type: "number", description: "Max seconds to render (default 4.0 for fast previews; set higher for full export)." },
      },
    },
  },
  {
    name: "bloodcut_run_action",
    description: "Execute any of the 37 Command Palette actions (1..37) directly by ID (e.g. 1=Cortar acá, 4=Separar escenas, 5=Cortar silencios, 6=Cerrar huecos, 7=Whisper subs, 10=Detrás persona, 22=Pulsos, 29=Quitar fondo, 30=4K, 32=Vertical 9:16, 33=Capa ajuste).",
    inputSchema: {
      type: "object",
      required: ["action_id"],
      properties: { action_id: { type: "integer", minimum: 1, maximum: 37 } },
    },
  },
  {
    name: "bloodcut_fonts",
    description:
      "List/search ALL installed font families on this Mac (CoreText catalog, 200+ fonts) and apply ANY installed system font family to a title clip with real live CoreText rendering & export.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["list", "set_title_font"] },
        search: { type: "string", description: "Optional substring filter for operation=list (e.g. 'Futura', 'Helvetica', 'Serif')." },
        font_family: { type: "string", description: "Exact macOS font family name for operation=set_title_font (e.g. 'Futura', 'Didot', 'Avenir Next', 'Menlo')." },
        clip_id: { type: "integer", description: "Optional title clip ID (defaults to selected/first title)." },
      },
    },
  },
  {
    name: "bloodcut_catalog_create",
    description:
      "Invent & permanently save a brand-new procedural Animation, Cut Transition, Artistic Style/Shader, or Quick Effect into BloodCut's persistent catalog (~/.bloodcut/catalog/catalog.json) so it appears immediately in the UI and can be reused forever. Supply either exact mathematical parameters in `spec` OR a natural-language `prompt`!",
    inputSchema: {
      type: "object",
      required: ["kind", "name"],
      properties: {
        kind: { type: "string", enum: ["animation", "transition", "style", "effect"] },
        name: { type: "string", description: "Display name in BloodCut's catalog (e.g. 'Látigo Neón', 'Rebote Elástico', 'Cómic Ink')." },
        prompt: { type: "string", description: "Optional Spanish/English description if not supplying full numeric spec." },
        group: { type: "string", enum: ["in", "out", "combo"], description: "For animation: Entrance (in), Exit (out), or Loop/Combo (combo)." },
        spec: {
          type: "object",
          description:
            "Exact procedural definition JSON! Animation: {easing, dx_start, dx_end, dy_start, dy_end, scale_start, scale_end, rot_start, rot_end, opacity_start, opacity_end, flash_white, flash_black, blur, rgb_split, osc_freq, osc_amp, wipe_mode}. Transition: {mode: crossfade|dip_color|wipe|slide|zoom_punch|whip_blur|flash|glitch|iris_circle|spin, angle_deg, softness, dip_hex, zoom_amount, rot_deg, blur_amount, rgb_split, flash_peak, default_ms}. Style: {base_shader, use_palette, palette_c0..c3, contrast, saturation, warmth, tint, grain, vignette, posterize_levels, scanlines, chroma_shift, edge_ink}. Effect: {vignette, blur, mono, art_style_id, exposure, contrast, saturation, temp}.",
        },
        apply_now: { type: "boolean", description: "If true, immediately apply the newly created item to clip_id (or selected clip)." },
        clip_id: { type: "integer" },
      },
    },
  },
  {
    name: "bloodcut_catalog_manage",
    description: "List all persistent AI-created animations, transitions, styles & effects in BloodCut's catalog, apply a saved transition/effect by ID, or delete a catalog entry.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["list", "apply_transition", "apply_effect", "delete"] },
        kind: { type: "string", enum: ["animation", "transition", "style", "effect"], description: "Required for operation=delete." },
        item_id: { type: "integer", description: "Catalog item ID (transitions 0..254, animations 100..254, styles 20..254, effects 10..254)." },
        clip_id: { type: "integer" },
        dur_ms: { type: "integer", description: "Optional transition duration in ms." },
      },
    },
  },
  {
    name: "bloodcut_audio_listen_and_analyze",
    description:
      "Acoustic listening & intelligent audio-editing toolkit for AI agents: run real FFmpeg silencedetect, ebur128 Integrated LUFS + True Peak, timestamped PCM RMS dB energy envelope, real PCM beat onset detection, extract raw 16 kHz mono .wav slices to listen to directly, drop timeline markers on silences/beats, or synchronously ripple-cut any [start_ms, end_ms] range across video+audio!",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: {
          type: "string",
          enum: ["analyze_full", "detect_silences", "extract_wav", "mark_beats", "add_marker", "ripple_cut_range"],
        },
        clip_id: { type: "integer", description: "Optional clip ID to inspect (defaults to track_ix or active primary audio)." },
        track_ix: { type: "integer", description: "Audio track index (0=A1 Voz, 1=A2 Música, 2=A3 Olas, 3=A4 Grabada)." },
        threshold_db: { type: "number", description: "Silence threshold in dBFS (default -35)." },
        min_silence_ms: { type: "integer", description: "Minimum silence duration in ms (default 350)." },
        bin_ms: { type: "integer", description: "RMS envelope time bucket in ms (default 200)." },
        mark_on_timeline: { type: "boolean", description: "For detect_silences: drop named timeline markers on every silence." },
        cut_silences: { type: "boolean", description: "For detect_silences: immediately ripple-cut all detected silences across video+audio." },
        start_ms: { type: "integer", description: "Start time in ms (for extract_wav, add_marker, ripple_cut_range)." },
        end_ms: { type: "integer", description: "End time in ms (for extract_wav, ripple_cut_range)." },
        label: { type: "string", description: "Marker label for add_marker." },
        out_path: { type: "string", description: "Optional output .wav path for extract_wav." },
        include_base64_wav: { type: "boolean", description: "If true on extract_wav, returns base64 WAV audio so multimodal audio agents can listen directly." },
      },
    },
  },
  {
    name: "bloodcut_ai_pro_fx",
    description:
      "Full CapCut Pro AI & Clean-Room Effects toolkit: Chroma Key (green/blue screen), Smart Relight (0..5), Face Beauty (skin smooth/brighten), AI Object Removal (harmonic inpainting), Temporal Deflicker, Optical Flow, Apple Vision Subject/Face Tracking, 24 built-in Video Effects (1..24), CoreAudio Voice Changer (0..6), macOS Native TTS Voiceover -> Track A4, Whisper Subtitle Translation (en/pt/es), and 10 Multi-Track Templates (0..9).",
    inputSchema: {
      type: "object",
      properties: {
        clip_id: { type: "integer" },
        chroma_key: { type: "object", properties: { enabled: { type: "boolean" }, hex: { type: "integer" }, strength: { type: "number" }, spill: { type: "number" } } },
        relight: { type: "object", properties: { mode: { type: "integer", description: "0=Off, 1=Cálida, 2=Fría, 3=Atardecer, 4=Estudio, 5=Neón" }, intensity: { type: "number" }, x: { type: "number" }, y: { type: "number" } } },
        beauty: { type: "object", properties: { smooth: { type: "number" }, brighten: { type: "number" } } },
        inpaint: { type: "object", properties: { enabled: { type: "boolean" }, x: { type: "number" }, y: { type: "number" }, w: { type: "number" }, h: { type: "number" } } },
        deflicker: { type: "boolean" },
        optical_flow: { type: "boolean" },
        track_subject: { type: "object", properties: { apply_reframe: { type: "boolean" } } },
        video_fx: { type: "object", properties: { id: { type: "integer", description: "0=Off, 1..24 built-in effects (1=35mm, 2=VHS, 3=CRT, 4=FilmBurn, 8=Halación, 11=Glow, 12=Anamórfico, 13=Fisheye, 14=TiltShift, 16=GlitchRGB, 19=Quad2x2, 23=NeónSobel...)" }, intensity: { type: "number" } } },
        voice_fx: { type: "integer", description: "0=Normal, 1=Grave, 2=Aguda, 3=Eco, 4=Megáfono, 5=Lo-Fi, 6=Robot" },
        tts: { type: "object", properties: { text: { type: "string" }, voice_idx: { type: "integer", description: "0=Paulina(ES), 1=Mónica(ES), 2=Samantha(EN), 3=Luciana(PT)" } } },
        translate_subtitles: { type: "string", enum: ["en", "pt", "es"] },
        apply_template: { type: "integer", description: "0..9 multi-track video templates" },
      },
    },
  },
  {
    name: "bloodcut_capcut_local",
    description: "Discover, open, and import the user's OWN local CapCut Desktop drafts (~/Movies/CapCut/User Data/Projects/com.lveditor.draft/) and local .cube 3D LUTs (~/Movies/CapCut/User Data/Resources/Lut/) directly inside BloodCut!",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["list", "open_draft", "apply_lut"] },
        name: { type: "string", description: "Draft folder name or LUT name from list." },
        idx: { type: "integer", description: "0-based index from list." },
      },
    },
  },
  {
    name: "bloodcut_updates",
    description: "Check for BloodCut updates, configure the release feed URL (local file://, LAN http://, or GitHub Releases https://), inspect status, open release notes modal, or trigger atomic SHA-256 self-update.",
    inputSchema: {
      type: "object",
      required: ["operation"],
      properties: {
        operation: { type: "string", enum: ["status", "check", "set_feed", "open_modal", "install"] },
        feed_url: { type: "string", description: "URL to latest.json (for check or set_feed)." },
      },
    },
  },
];

// ============================================================================
// Tool Execution Router
// ============================================================================

async function callTool(name, args = {}) {
  let reply = null;

  switch (name) {
    case "bloodcut_get_state":
      reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_capture_viewport": {
      reply = await sendIpcCommand({ action: "capture_viewport", path: args.path || "" });
      const content = [{ type: "text", text: JSON.stringify(reply, null, 2) }];
      if (args.include_image !== false && reply.ok && reply.screenshot_path && fs.existsSync(reply.screenshot_path)) {
        const b64 = fs.readFileSync(reply.screenshot_path).toString("base64");
        content.push({ type: "image", data: b64, mimeType: "image/png" });
      }
      return { content };
    }

    case "bloodcut_projects":
      if (args.operation === "list") reply = await sendIpcCommand({ action: "list_projects" });
      else if (args.operation === "create")
        reply = await sendIpcCommand({
          action: "create_project",
          name: args.name || "Nuevo proyecto",
          mode: args.aspect || "16:9",
          int_val: args.fps || 24,
          flag: !!args.is_4k,
          flag2: !!args.dwg_managed,
        });
      else if (args.operation === "open")
        reply = await sendIpcCommand({ action: "open_project", idx: args.idx || 0, name: args.name || "" });
      else reply = await sendIpcCommand({ action: "save_project", path: args.path || "" });
      break;

    case "bloodcut_navigate":
      if (args.screen) reply = await sendIpcCommand({ action: "set_screen", mode: args.screen });
      if (args.workspace) reply = await sendIpcCommand({ action: "set_workspace", mode: args.workspace });
      if (args.theme) reply = await sendIpcCommand({ action: "set_theme", mode: args.theme });
      if (args.library_tab)
        reply = await sendIpcCommand({ action: "set_library_tab", mode: args.library_tab, int_val: args.library_sub_tab || 0 });
      if (args.inspector_tab) reply = await sendIpcCommand({ action: "set_inspector_tab", mode: args.inspector_tab });
      if (args.aspect) reply = await sendIpcCommand({ action: "set_aspect", mode: args.aspect });
      if (args.modal) reply = await sendIpcCommand({ action: "open_modal", mode: args.modal, idx: args.prefs_tab || 0 });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_transport":
      reply = await sendIpcCommand({
        action: args.operation,
        start_ms: args.time_ms || 0,
        int_val: args.frames || 1,
      });
      break;

    case "bloodcut_import_media":
      reply = await sendIpcCommand({ action: "import_media", path: args.path, flag: !!args.pool_only });
      break;

    case "bloodcut_generate_or_solid":
      if (args.kind === "ai_shot")
        reply = await sendIpcCommand({
          action: "generate_ai_shot",
          text: args.prompt || "Ola al amanecer",
          int_val: args.duration_sec || 5,
        });
      else
        reply = await sendIpcCommand({
          action: "add_solid_background",
          name: args.name || (args.kind === "smpte_bars" ? "Barras SMPTE" : "Fondo"),
          hex: args.kind === "smpte_bars" ? 1 : (args.hex ?? 0x0a0a0b),
        });
      break;

    case "bloodcut_timeline_select":
      if (args.operation === "select_all") reply = await sendIpcCommand({ action: "select_all" });
      else if (args.operation === "deselect") reply = await sendIpcCommand({ action: "deselect" });
      else reply = await sendIpcCommand({ action: "select_clip", id: args.clip_id || 0, flag: args.operation === "toggle" });
      break;

    case "bloodcut_timeline_edit":
      reply = await sendIpcCommand({
        action: args.operation,
        id: args.operation === "append_asset" ? (args.asset_id || 0) : (args.clip_id || 0),
        start_ms: args.start_ms || 0,
        dur_ms: args.dur_ms || 0,
        flag: !!args.ripple,
      });
      break;

    case "bloodcut_markers_and_guides":
      reply = await sendIpcCommand({
        action: args.operation,
        text: args.label || "",
        start_ms: args.time_ms ?? -1,
        flag: !!args.enabled,
      });
      break;

    case "bloodcut_clip_transform":
      if (args.scale_pct !== undefined || args.pos_x !== undefined || args.pos_y !== undefined || args.rotation_deg !== undefined) {
        reply = await sendIpcCommand({
          action: "set_transform",
          id: args.clip_id || 0,
          value: args.scale_pct ?? 0,
          v2: args.pos_x ?? 0,
          v3: args.pos_y ?? 0,
          v4: args.rotation_deg ?? 0,
        });
      }
      if (args.opacity !== undefined) reply = await sendIpcCommand({ action: "set_opacity", id: args.clip_id || 0, value: args.opacity });
      if (args.blend_mode) reply = await sendIpcCommand({ action: "set_blend_mode", id: args.clip_id || 0, mode: args.blend_mode });
      if (args.crop) {
        reply = await sendIpcCommand({
          action: "set_crop",
          id: args.clip_id || 0,
          value: args.crop.l ?? 0,
          v2: args.crop.t ?? 0,
          v3: args.crop.r ?? 1,
          v4: args.crop.b ?? 1,
        });
      }
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_clip_ai_and_style":
      if (args.bg_mode !== undefined)
        reply = await sendIpcCommand({ action: "set_background_ai", id: args.clip_id || 0, int_val: args.bg_mode, hex: args.bg_color_hex || 0 });
      if (args.art_style !== undefined)
        reply = await sendIpcCommand({ action: "set_art_style", id: args.clip_id || 0, int_val: args.art_style, value: args.art_intensity ?? 0.85 });
      if (args.definition_mode !== undefined)
        reply = await sendIpcCommand({ action: "set_definition", id: args.clip_id || 0, int_val: args.definition_mode });
      if (args.stabilize_mode !== undefined)
        reply = await sendIpcCommand({ action: "set_stabilize", id: args.clip_id || 0, int_val: args.stabilize_mode });
      if (args.quick_fx !== undefined)
        reply = await sendIpcCommand({ action: "set_quick_fx", id: args.clip_id || 0, int_val: args.quick_fx });
      if (args.auto_reframe_vertical)
        reply = await sendIpcCommand({ action: "auto_reframe_vertical" });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_clip_animation_and_speed":
      if (args.anim_id !== undefined)
        reply = await sendIpcCommand({
          action: "set_animation",
          id: args.clip_id || 0,
          mode: args.anim_group || "in",
          int_val: args.anim_id,
          dur_ms: args.anim_dur_ms || 800,
        });
      if (args.speed !== undefined)
        reply = await sendIpcCommand({ action: "set_speed", id: args.clip_id || 0, value: args.speed });
      if (args.speed_ramp)
        reply = await sendIpcCommand({
          action: "set_speed_ramp",
          id: args.clip_id || 0,
          flag: !!args.speed_ramp.enabled,
          value: args.speed_ramp.p0 ?? 1.0,
          v2: args.speed_ramp.p1 ?? 1.0,
          v3: args.speed_ramp.p2 ?? 1.0,
          v4: args.speed_ramp.p3 ?? 1.0,
        });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_titles_and_stickers":
      if (args.operation === "add_sticker")
        reply = await sendIpcCommand({ action: "add_sticker", int_val: args.sticker_id || 0, hex: args.color_hex || 0xf3f1ec });
      else if (args.operation === "add_title")
        reply = await sendIpcCommand({
          action: "add_title",
          text: args.text || "ROMPIENTE",
          name: args.font_family || "",
          int_val: args.preset || 0,
          hex: args.color_hex || 0xf3f1ec,
          flag: !!args.behind_person,
        });
      else
        reply = await sendIpcCommand({
          action: "edit_title",
          id: args.clip_id || 0,
          text: args.text || "",
          name: args.font_family || "",
          int_val: args.font_id ?? 0,
          idx: args.align ?? 1,
          hex: args.color_hex || 0,
          flag: !!args.behind_person,
        });
      break;

    case "bloodcut_subtitles_and_transcript":
      if (args.operation === "generate_whisper")
        reply = await sendIpcCommand({ action: "generate_subtitles", mode: args.lang || "es" }, 120000);
      else if (args.operation === "add_cue")
        reply = await sendIpcCommand({ action: "add_subtitle", start_ms: args.start_ms ?? -1, end_ms: args.end_ms ?? 0, text: args.text || "" });
      else if (args.operation === "import_srt")
        reply = await sendIpcCommand({ action: "import_srt", path: args.path || "" });
      else if (args.operation === "export_srt")
        reply = await sendIpcCommand({ action: "export_srt", path: args.path || "" });
      else if (args.operation === "mark_token")
        reply = await sendIpcCommand({ action: "transcript_mark", id: args.token_id || 0, flag: args.struck !== false });
      else if (args.operation === "mark_silences")
        reply = await sendIpcCommand({ action: "transcript_mark", id: 0, flag: args.struck !== false });
      else if (args.operation === "cut_marked")
        reply = await sendIpcCommand({ action: "cut_marked_transcript" });
      else reply = await sendIpcCommand({ action: "cut_all_silences" });
      break;

    case "bloodcut_color_primary_and_wheels": {
      const fields = ["exposure", "contrast", "pivot", "temp", "tint", "saturation", "color_boost", "highlights", "shadows"];
      for (const f of fields) {
        if (args[f] !== undefined) {
          reply = await sendIpcCommand({ action: "set_primary_color", id: args.clip_id || 0, mode: f, value: args[f] });
        }
      }
      if (args.wheel) {
        reply = await sendIpcCommand({
          action: "set_color_wheel",
          id: args.clip_id || 0,
          int_val: args.wheel.which ?? 0,
          value: args.wheel.x ?? 0,
          v2: args.wheel.y ?? 0,
          v3: args.wheel.master ?? 0,
        });
      }
      if (args.auto_color) reply = await sendIpcCommand({ action: "auto_color" });
      if (args.match_clip_id) reply = await sendIpcCommand({ action: "color_match", id: args.match_clip_id });
      if (args.apply_to_all) reply = await sendIpcCommand({ action: "apply_color_to_all" });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;
    }

    case "bloodcut_color_nodes_cst_hdr":
      if (args.select_node !== undefined) reply = await sendIpcCommand({ action: "select_color_node", idx: args.select_node });
      if (args.toggle_node) reply = await sendIpcCommand({ action: "toggle_color_node", idx: args.toggle_node.idx, flag: !!args.toggle_node.enabled });
      if (args.reset_node !== undefined) reply = await sendIpcCommand({ action: "reset_color_node", idx: args.reset_node });
      if (args.cst_preset !== undefined) reply = await sendIpcCommand({ action: "apply_cst", int_val: args.cst_preset });
      if (args.hdr_zone) reply = await sendIpcCommand({ action: "set_hdr_zone", int_val: args.hdr_zone.zone, value: args.hdr_zone.stops });
      if (args.viewer)
        reply = await sendIpcCommand({
          action: "set_color_viewer",
          flag: !!args.viewer.wipe_enabled,
          value: args.viewer.wipe_x ?? 0.5,
          flag2: !!args.viewer.show_original,
          mode: args.viewer.qc_mode || "",
        });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_color_curves_hsl_window":
      if (args.curve_point)
        reply = await sendIpcCommand({ action: "set_curve_point", int_val: args.curve_point.ch, idx: args.curve_point.pt_ix, value: args.curve_point.y });
      if (args.soft_clip)
        reply = await sendIpcCommand({ action: "set_soft_clip", int_val: args.soft_clip.which, value: args.soft_clip.value });
      if (args.hsl_band)
        reply = await sendIpcCommand({
          action: "set_hsl_band",
          idx: args.hsl_band.band,
          value: args.hsl_band.hue ?? 0,
          v2: args.hsl_band.sat ?? 0,
          v3: args.hsl_band.lum ?? 0,
          v4: args.hsl_band.density ?? 0,
        });
      if (args.qualifier)
        reply = await sendIpcCommand({
          action: "set_qualifier",
          flag: !!args.qualifier.enabled,
          flag2: !!args.qualifier.invert,
          value: args.qualifier.hue_center ?? 30,
          v2: args.qualifier.hue_width ?? 40,
          v3: args.qualifier.sat_low ?? 0.1,
          v4: args.qualifier.lum_low ?? 0.05,
        });
      if (args.show_mask !== undefined) reply = await sendIpcCommand({ action: "set_hsl_mask_view", flag: !!args.show_mask });
      if (args.power_window)
        reply = await sendIpcCommand({
          action: "set_power_window",
          mode: args.power_window.shape || "none",
          value: args.power_window.cx ?? 0.5,
          v2: args.power_window.cy ?? 0.5,
          v3: args.power_window.softness ?? 0.15,
          flag: !!args.power_window.invert,
        });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_color_look_and_lut": {
      if (args.look_preset !== undefined)
        reply = await sendIpcCommand({ action: "apply_look", id: args.clip_id || 0, int_val: args.look_preset });
      const fx = ["stock_blend", "halation", "bloom", "grain", "vignette", "sharpen", "midtone_detail"];
      for (const k of fx) {
        if (args[k] !== undefined) reply = await sendIpcCommand({ action: "set_film_fx", mode: k, value: args[k] });
      }
      if (args.load_cube_path)
        reply = await sendIpcCommand({ action: "load_cube_lut", path: args.load_cube_path, value: args.load_cube_intensity ?? 1.0 });
      if (args.export_cube_path)
        reply = await sendIpcCommand({ action: "export_cube_lut", path: args.export_cube_path });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;
    }

    case "bloodcut_audio_mix_and_dsp":
      if (args.track_gain) reply = await sendIpcCommand({ action: "set_track_gain", idx: args.track_gain.track_ix, value: args.track_gain.db });
      if (args.track_mute_solo)
        reply = await sendIpcCommand({ action: "set_track_mute_solo", idx: args.track_mute_solo.track_ix, flag: !!args.track_mute_solo.muted, flag2: !!args.track_mute_solo.solo });
      if (args.eq_band) reply = await sendIpcCommand({ action: "set_eq_band", int_val: args.eq_band.band, value: args.eq_band.db });
      if (args.eq_preset !== undefined) reply = await sendIpcCommand({ action: "set_eq_preset", int_val: args.eq_preset });
      if (args.voice_dsp) {
        reply = await sendIpcCommand({
          action: "set_voice_dsp",
          value: args.voice_dsp.isolate ?? 0.35,
          v2: args.voice_dsp.echo ?? 0.2,
          v3: args.voice_dsp.de_ess ?? 0.3,
          v4: args.voice_dsp.leveler ?? 0.4,
        });
        if (args.voice_dsp.pan !== undefined) reply = await sendIpcCommand({ action: "set_voice_pan", value: args.voice_dsp.pan });
      }
      if (args.clean_voice) reply = await sendIpcCommand({ action: "clean_voice" });
      if (args.auto_duck !== undefined) reply = await sendIpcCommand({ action: "set_auto_duck", flag: !!args.auto_duck });
      if (args.normalize_lufs !== undefined) reply = await sendIpcCommand({ action: "normalize_lufs", value: args.normalize_lufs });
      if (args.detect_beats) reply = await sendIpcCommand({ action: "detect_beats" });
      if (args.record_voice === "start") reply = await sendIpcCommand({ action: "record_voice_start" });
      if (args.record_voice === "stop") reply = await sendIpcCommand({ action: "record_voice_stop" });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_export":
      if (args.kind === "capcut_draft") reply = await sendIpcCommand({ action: "export_capcut", path: args.path });
      else
        reply = await sendIpcCommand(
          {
            action: "export_video",
            path: args.path,
            mode: args.preset || "youtube",
            int_val: args.codec ?? 0,
            idx: args.sub_mode ?? 0,
            flag: !!args.is_4k,
            value: args.max_seconds ?? 4.0,
          },
          180000
        );
      break;

    case "bloodcut_run_action":
      reply = await sendIpcCommand({ action: "run_palette_action", int_val: args.action_id });
      break;

    case "bloodcut_fonts":
      if (args.operation === "set_title_font")
        reply = await sendIpcCommand({ action: "set_title_font_family", id: args.clip_id || 0, name: args.font_family || "Helvetica Neue" });
      else reply = await sendIpcCommand({ action: "list_system_fonts", text: args.search || "" });
      break;

    case "bloodcut_catalog_create": {
      const actMap = {
        animation: "catalog_create_animation",
        transition: "catalog_create_transition",
        style: "catalog_create_style",
        effect: "catalog_create_effect",
      };
      const payload = args.spec ? JSON.stringify({ name: args.name, ...args.spec }) : (args.prompt || args.name || "");
      reply = await sendIpcCommand({
        action: actMap[args.kind] || "catalog_create_animation",
        name: args.name || "",
        mode: args.group || "in",
        text: payload,
        id: args.clip_id || 0,
        flag: args.apply_now !== false,
      });
      break;
    }

    case "bloodcut_catalog_manage":
      if (args.operation === "list") reply = await sendIpcCommand({ action: "catalog_list" });
      else if (args.operation === "apply_transition")
        reply = await sendIpcCommand({ action: "apply_transition", id: args.clip_id || 0, int_val: args.item_id ?? 0, dur_ms: args.dur_ms || 0 });
      else if (args.operation === "apply_effect")
        reply = await sendIpcCommand({ action: "apply_custom_effect", id: args.clip_id || 0, int_val: args.item_id ?? 0 });
      else reply = await sendIpcCommand({ action: "catalog_delete", mode: args.kind || "animation", int_val: args.item_id ?? 0 });
      break;

    case "bloodcut_audio_listen_and_analyze": {
      if (args.operation === "analyze_full") {
        reply = await sendIpcCommand(
          {
            action: "audio_analyze_full",
            id: args.clip_id || 0,
            idx: args.track_ix ?? 0,
            value: args.threshold_db ?? -35,
            dur_ms: args.min_silence_ms ?? 350,
            int_val: args.bin_ms ?? 200,
          },
          60000
        );
      } else if (args.operation === "detect_silences") {
        reply = await sendIpcCommand(
          {
            action: "audio_detect_silences",
            id: args.clip_id || 0,
            idx: args.track_ix ?? 0,
            value: args.threshold_db ?? -35,
            dur_ms: args.min_silence_ms ?? 350,
            flag: !!args.mark_on_timeline,
            flag2: !!args.cut_silences,
          },
          60000
        );
      } else if (args.operation === "extract_wav") {
        reply = await sendIpcCommand(
          {
            action: "audio_extract_segment_wav",
            id: args.clip_id || 0,
            idx: args.track_ix ?? 0,
            start_ms: args.start_ms ?? 0,
            end_ms: args.end_ms ?? 4000,
            path: args.out_path || "",
          },
          30000
        );
        const content = [{ type: "text", text: JSON.stringify(reply, null, 2) }];
        if (args.include_base64_wav && reply.ok && reply.screenshot_path && fs.existsSync(reply.screenshot_path)) {
          const b64 = fs.readFileSync(reply.screenshot_path).toString("base64");
          content.push({ type: "audio", data: b64, mimeType: "audio/wav" });
        }
        return { content };
      } else if (args.operation === "mark_beats") {
        reply = await sendIpcCommand({ action: "audio_mark_ranges", mode: "mark_beats" }, 30000);
      } else if (args.operation === "add_marker") {
        reply = await sendIpcCommand({ action: "audio_mark_ranges", mode: "marker", start_ms: args.start_ms ?? -1, text: args.label || "Marca IA" });
      } else {
        reply = await sendIpcCommand({ action: "audio_ripple_cut_range", start_ms: args.start_ms ?? 0, end_ms: args.end_ms ?? 0 });
      }
      break;
    }

    case "bloodcut_ai_pro_fx":
      if (args.chroma_key)
        reply = await sendIpcCommand({
          action: "set_chroma_key",
          id: args.clip_id || 0,
          flag: !!args.chroma_key.enabled,
          hex: args.chroma_key.hex || 0x00b140,
          value: args.chroma_key.strength ?? 0.42,
          v2: args.chroma_key.spill ?? 0.55,
        });
      if (args.relight)
        reply = await sendIpcCommand({
          action: "set_relight",
          id: args.clip_id || 0,
          int_val: args.relight.mode ?? 0,
          value: args.relight.intensity ?? 0.55,
          v2: args.relight.x ?? 0.72,
          v3: args.relight.y ?? 0.28,
        });
      if (args.beauty)
        reply = await sendIpcCommand({
          action: "set_beauty",
          id: args.clip_id || 0,
          value: args.beauty.smooth ?? 0.4,
          v2: args.beauty.brighten ?? 0.2,
        });
      if (args.inpaint)
        reply = await sendIpcCommand({
          action: "set_inpaint",
          id: args.clip_id || 0,
          flag: !!args.inpaint.enabled,
          value: args.inpaint.x ?? 0.76,
          v2: args.inpaint.y ?? 0.8,
          v3: args.inpaint.w ?? 0.16,
          v4: args.inpaint.h ?? 0.1,
        });
      if (args.deflicker !== undefined)
        reply = await sendIpcCommand({ action: "set_deflicker", id: args.clip_id || 0, flag: !!args.deflicker });
      if (args.optical_flow !== undefined)
        reply = await sendIpcCommand({ action: "set_optical_flow", id: args.clip_id || 0, flag: !!args.optical_flow });
      if (args.track_subject)
        reply = await sendIpcCommand({ action: "track_subject_vision", id: args.clip_id || 0, flag: !!args.track_subject.apply_reframe });
      if (args.video_fx)
        reply = await sendIpcCommand({ action: "set_video_fx", id: args.clip_id || 0, int_val: args.video_fx.id ?? 0, value: args.video_fx.intensity ?? 0.82 });
      if (args.voice_fx !== undefined)
        reply = await sendIpcCommand({ action: "set_voice_fx", int_val: args.voice_fx });
      if (args.tts)
        reply = await sendIpcCommand({ action: "generate_tts", text: args.tts.text || "", int_val: args.tts.voice_idx ?? 0 }, 30000);
      if (args.translate_subtitles)
        reply = await sendIpcCommand({ action: "translate_subtitles", mode: args.translate_subtitles }, 60000);
      if (args.apply_template !== undefined)
        reply = await sendIpcCommand({ action: "apply_template", int_val: args.apply_template });
      if (!reply) reply = await sendIpcCommand({ action: "get_state" });
      break;

    case "bloodcut_capcut_local":
      if (args.operation === "open_draft")
        reply = await sendIpcCommand({ action: "open_local_capcut_draft", idx: args.idx || 0, name: args.name || "" });
      else if (args.operation === "apply_lut")
        reply = await sendIpcCommand({ action: "apply_local_capcut_lut", idx: args.idx || 0, name: args.name || "" });
      else reply = await sendIpcCommand({ action: "list_local_capcut" });
      break;

    case "bloodcut_updates":
      if (args.operation === "check")
        reply = await sendIpcCommand({ action: "check_updates", path: args.feed_url || "" });
      else if (args.operation === "set_feed")
        reply = await sendIpcCommand({ action: "set_update_feed", path: args.feed_url || "" });
      else if (args.operation === "open_modal")
        reply = await sendIpcCommand({ action: "open_update_modal" });
      else if (args.operation === "install")
        reply = await sendIpcCommand({ action: "install_update" });
      else reply = await sendIpcCommand({ action: "get_update_status" });
      break;

    default:
      throw new Error(`Unknown BloodCut MCP tool: ${name}`);
  }

  return { content: [{ type: "text", text: JSON.stringify(reply, null, 2) }] };
}

// ============================================================================
// Stdio JSON-RPC 2.0 MCP Server Loop
// ============================================================================

function sendRpc(obj) {
  process.stdout.write(JSON.stringify(obj) + "\n");
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });

rl.on("line", async (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  let req;
  try {
    req = JSON.parse(trimmed);
  } catch {
    return;
  }
  const { id, method, params } = req;
  if (id === undefined || id === null) return; // Notification (e.g. notifications/initialized)

  try {
    if (method === "initialize") {
      sendRpc({
        jsonrpc: "2.0",
        id,
        result: {
          protocolVersion: "2024-11-05",
          capabilities: { tools: {}, resources: {} },
          serverInfo: { name: "bloodcut-mcp", version: "1.0.0" },
        },
      });
    } else if (method === "ping") {
      sendRpc({ jsonrpc: "2.0", id, result: {} });
    } else if (method === "tools/list") {
      sendRpc({ jsonrpc: "2.0", id, result: { tools: TOOLS } });
    } else if (method === "tools/call") {
      const result = await callTool(params?.name, params?.arguments || {});
      sendRpc({ jsonrpc: "2.0", id, result });
    } else if (method === "resources/list") {
      sendRpc({
        jsonrpc: "2.0",
        id,
        result: {
          resources: [
            { uri: "bloodcut://state", name: "BloodCut Live State & Project JSON", mimeType: "application/json" },
            { uri: "bloodcut://projects", name: "BloodCut Project Catalog", mimeType: "application/json" },
            { uri: "bloodcut://catalog", name: "BloodCut Persistent AI Catalog (Animations, Transitions, Styles, Effects)", mimeType: "application/json" },
            { uri: "bloodcut://fonts", name: "Installed macOS System Font Catalog (CoreText)", mimeType: "application/json" },
          ],
        },
      });
    } else if (method === "resources/read") {
      const uri = params?.uri || "";
      const act =
        uri === "bloodcut://projects" ? "list_projects" :
        uri === "bloodcut://catalog" ? "catalog_list" :
        uri === "bloodcut://fonts" ? "list_system_fonts" :
        "get_state";
      const rep = await sendIpcCommand({ action: act });
      sendRpc({
        jsonrpc: "2.0",
        id,
        result: { contents: [{ uri, mimeType: "application/json", text: JSON.stringify(rep, null, 2) }] },
      });
    } else {
      sendRpc({ jsonrpc: "2.0", id, error: { code: -32601, message: `Method not found: ${method}` } });
    }
  } catch (err) {
    sendRpc({
      jsonrpc: "2.0",
      id,
      result: {
        isError: true,
        content: [{ type: "text", text: String(err?.message || err) }],
      },
    });
  }
});
