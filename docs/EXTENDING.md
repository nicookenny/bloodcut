# Cómo extender BloodCut: Plantillas, Animaciones, Transiciones, Estilos y Efectos

BloodCut está diseñado para crecer en **dos niveles**:

1. **Sin recompilar (en caliente, al instante):** sumando animaciones, transiciones, estilos artísticos, efectos, LUTs `.cube`, plantillas `.bcut` y borradores CapCut — ya sea editando JSON locales o pidiéndoselo en tiempo real a un agente de IA vía MCP.
2. **Nativos en Blood Lang (compilados):** sumando nuevas plantillas multipista en la barra lateral, plantillas de proyecto en el Hub de Inicio o shaders de píxel propios.

---

## 1. Sumar Plantillas (Templates)

En BloodCut hay **tres tipos de plantillas**, según lo que quieras reutilizar:

### 1A. Plantillas de proyecto reutilizables (`.bcut`, sin compilar)

Cualquier proyecto guardado en `~/.bloodcut/projects/*.bcut` funciona como base reutilizable (pistas, color grading de 5 nodos, títulos, transiciones, animaciones, subtítulos y mezcla de audio).

1. Armá tu estructura base en BloodCut (por ejemplo: intro con título detrás de la persona, capa de ajuste con tu LUT 3D, pistas `T1 / V2 / V1 / A1–A3`, relación `9:16` a `30 fps`, destino `-14 LUFS`).
2. Guardalo con `⌘S` (o `Archivo → Exportar .bcut` / MCP `bloodcut_projects(operation="save")`).
3. Para compartirlo con alguien, pasale el archivo `.bcut`: desde la pantalla de **Inicio** puede tocar **Importar proyecto** (o **Duplicar** sobre una tarjeta existente) y empezar sobre esa base en 1 clic.

### 1B. Plantillas multipista en la pestaña `Plantillas` del Editor (en código Blood)

El panel izquierdo **Plantillas** (`LibraryTab.Templates`) aplica configuraciones completas sobre la línea de tiempo activa (título con fuente CoreText, animación de entrada, efecto de video, aspecto `16:9`/`9:16`, pulsos de audio, rampa de velocidad, etc.).

Para agregar una plantilla nueva (por ejemplo, `idx = 10`, *"Entrevista YouTube 4K"*):

**Paso 1 — Agregá la tarjeta en [`pkg/bc_app/views_edit.blood`](../pkg/bc_app/views_edit.blood)** (`draw_lib_templates_pane`):

```blood
let items: [(u8, str, str); 11] = [
    (0u8, "Apertura cine", "Título detrás de la persona en Impact"),
    // ... plantillas 1..9 ...
    (10u8, "Entrevista YouTube", "Tercio inferior Inter + Voz clara + Kodak 2383"),
]
for i in 0..11u64 {
    let (id, t, d) = items[i]
    v.col_ix(i, ui.Box { w: .Fill, h: .Hug, gap: 2.0, style: card_st }) { mut v =>
        v.on_click(.ApplyTitleTemplate { idx: id })
        v.text("t", t, v.style(ui.Style { color: .Some(pal.ink), font: font_label() }))
        v.text("d", d, v.style(ui.Style { color: .Some(pal.ink3), font: font_ruler() }))
    }
}
```

**Paso 2 — Definí su comportamiento en [`pkg/bc_app/state.blood`](../pkg/bc_app/state.blood)** (`.ApplyTitleTemplate { idx }`):

```blood
let (txt, sz, yn, sk, anim_i, behind, fam): (str, f32, f32, u8, u8, bool, str) = match idx {
    0u8 => ("ROMPIENTE", 78.0, 0.56, 0u8, 1u8, true, "Impact")
    // ...
    10u8 => ("NOMBRE · CARGO", 28.0, 0.86, 3u8, 15u8, false, "Inter")
    _ => ("FIN", 48.0, 0.50, 0u8, 1u8, false, "Helvetica Neue")
}
```

En ese mismo bloque podés encadenar cualquier modificación de proyecto de forma atómica (porque ya corre dentro de `s.history.push("Aplicar plantilla", s.proj)`, así que `⌘Z` deshace toda la plantilla en un solo paso):
- Cambiar relación de aspecto (`s.proj.aspect = .R9x16`)
- Aplicar un preset de color (`mc.grade = bc_color.preset_kodak_2383()`)
- Activar un efecto de video (`mc.transform.video_fx_id = 2u8` para VHS)
- Activar transición de entrada (`mc.transition_in = 10u8`) o rampa de velocidad (`mc.speed_ramp_on = true`)
- Aplicar preset de EQ (`apply_eq_preset_idx(mut s, 2u8)` para *Voz clara*)

### 1C. Plantillas de proyecto inicial en el Hub de Inicio

Las tarjetas de **Inicio → Plantillas** viven en:
- UI: `draw_projects_hub` en [`pkg/bc_app/projects.blood`](../pkg/bc_app/projects.blood) (`draw_template_card(...)` enviando `.CreateFromTemplate { idx }`)
- Creación: `.CreateFromTemplate { idx }` en [`pkg/bc_app/state.blood`](../pkg/bc_app/state.blood) llamando a `create_and_save_project(name, aspect, fps, is_4k, dwg_managed, from_demo, salt)`.

---

## 2. Catálogo Programable Persistente (Sin recompilar + Creable por IA)

BloodCut carga y guarda un catálogo JSON extensible en:

```text
~/.bloodcut/catalog/catalog.json
```

Todo lo que agregues ahí — a mano, desde el campo *Crear con IA* dentro de la app, o vía el tool MCP `bloodcut_catalog_create` — aparece **inmediatamente en la UI**, se renderiza en vivo en el preview y **se exporta de forma idéntica** en H.264 / H.265 / ProRes.

### Rangos de IDs reservados

| Tipo | IDs built-in | IDs personalizados (`catalog.json`) |
| --- | --- | --- |
| **Animaciones** | `1..62` (Entrada / Salida / Combinado) | **`100..254`** |
| **Transiciones** | `1..9` (básicas) y `50..73` (pro) | **`10..49`** o **`100..254`** |
| **Estilos artísticos** | `1..11` (7 shaders + 4 *A tu manera*) | **`20..254`** |
| **Efectos rápidos** | `1..24` (efectos de video) | **`10..254`** |

### Ejemplo completo de `~/.bloodcut/catalog/catalog.json`

```json
{
  "version": 1,
  "animations": [
    {
      "id": 100,
      "name": "Golpe elástico",
      "description": "Zoom rápido con rebote sutil y blur inicial",
      "group": "In",
      "easing": "elastic",
      "dx_start": 0.0,
      "dx_end": 0.0,
      "dy_start": 0.08,
      "dy_end": 0.0,
      "scale_start": 1.24,
      "scale_end": 1.0,
      "rot_start": -2.5,
      "rot_end": 0.0,
      "opacity_start": 0.0,
      "opacity_end": 1.0,
      "flash_white": 0.15,
      "flash_black": 0.0,
      "blur": 0.35,
      "rgb_split": 0.12,
      "osc_freq": 0.0,
      "osc_amp": 0.0,
      "wipe_mode": 0,
      "created_by": "Equipo"
    }
  ],
  "transitions": [
    {
      "id": 10,
      "name": "Látigo diagonal cine",
      "description": "Whip blur diagonal con flash cálido sutil",
      "mode": "whip_blur",
      "angle_deg": 25.0,
      "softness": 0.12,
      "dip_hex": 16769240,
      "zoom_amount": 0.35,
      "rot_deg": 0.0,
      "blur_amount": 0.65,
      "rgb_split": 0.25,
      "flash_peak": 0.30,
      "default_ms": 480,
      "created_by": "Equipo"
    }
  ],
  "styles": [
    {
      "id": 20,
      "name": "Nocturno Buenos Aires",
      "description": "Contraste cinematográfico con borde tinta y grano fino",
      "base_shader": 0,
      "palette_c0": 1053208,
      "palette_c1": 3894924,
      "palette_c2": 13745292,
      "palette_c3": 16118507,
      "use_palette": false,
      "contrast": 1.18,
      "saturation": 0.92,
      "warmth": 0.14,
      "tint": -0.04,
      "grain": 0.22,
      "vignette": 0.28,
      "posterize_levels": 0,
      "scanlines": 0.0,
      "chroma_shift": 0.08,
      "edge_ink": 0.0,
      "created_by": "Equipo"
    }
  ],
  "effects": [
    {
      "id": 10,
      "name": "Documental B&N",
      "description": "Monocromo contrastado con viñeta suave",
      "vignette": 0.35,
      "blur": 0.0,
      "mono": true,
      "art_style_id": 0,
      "art_intensity": 0.85,
      "exposure": 0.10,
      "contrast": 1.22,
      "saturation": 0.0,
      "temp": 0.0,
      "created_by": "Equipo"
    }
  ]
}
```

### Referencia rápida de parámetros procedurales

- **`CustomAnimDef.group`:** `"In"` | `"Out"` | `"Combo"`
- **`CustomAnimDef.easing`:** `"linear"` | `"ease_in"` | `"ease_out"` | `"ease_in_out"` | `"bounce"` | `"elastic"` | `"spring"` | `"pulse"` | `"step"`
- **`CustomAnimDef.wipe_mode`:** `0` (ninguno), `1` (apertura horizontal), `2` (apertura vertical)
- **`CustomTransDef.mode`:** `"crossfade"` | `"dip_color"` | `"wipe"` | `"slide"` | `"zoom_punch"` | `"whip_blur"` | `"flash"` | `"glitch"` | `"iris_circle"` | `"spin"`
- **`CustomStyleDef.base_shader`:** `0` (grado/FX propio), `1` (Gouache Kuwahara), `2` (Carbonilla), `3` (Trama), `4` (Serigrafía), `5` (Cianotipo), `6` (Super 8), `7` (Térmica)

### Crearlos en 1 paso desde un agente de IA (MCP)

```json
{
  "tool": "bloodcut_catalog_create",
  "arguments": {
    "kind": "transition",
    "name": "Látigo Neón",
    "apply_to_selected": true,
    "spec": {
      "mode": "whip_blur",
      "angle_deg": 18,
      "blur_amount": 0.7,
      "rgb_split": 0.38,
      "flash_peak": 0.4,
      "default_ms": 420
    }
  }
}
```

O solo con descripción natural (BloodCut sintetiza automáticamente los parámetros):

```json
{
  "tool": "bloodcut_catalog_create",
  "arguments": {
    "kind": "animation",
    "name": "Entrada elástica",
    "prompt": "rebote elástico suave con flash blanco y zoom 1.2",
    "apply_to_selected": true
  }
}
```

---

## 3. Sumar LUTs 3D (`.cube`) y Borradores de CapCut

### LUTs 3D `.cube`
- **Desde la UI:** `Color → Nodo Look → Cargar .cube` o `Preferencias → Color → Cargar .cube`.
- **Carpeta predeterminada:** `~/Movies/BloodCut/LUTs/` (soporta tamaños estándar 17³, 33³ y 65³ con interpolación tetraédrica en Metal GPU).
- **Auto-descubrimiento CapCut:** BloodCut detecta automáticamente cualquier `.cube` que ya tengas instalado en `~/Movies/CapCut/User Data/Resources/Lut/`.

### Borradores de CapCut Desktop (`draft_content.json`)
- En **Inicio → Borradores CapCut**, BloodCut escanea automáticamente tus proyectos locales en:
  `~/Movies/CapCut/User Data/Projects/com.lveditor.draft/`
- También podés importar cualquier `draft_content.json` con **Importar proyecto**, o exportar cualquier proyecto de BloodCut a formato CapCut desde **Exportar** o con `./bc_app --export-capcut ./draft_content.json`.

---

## 4. Sumar un Efecto o Shader Nativo en Blood Lang

Si querés agregar un nuevo efecto de píxel nativo compilado (más allá de los 24 incluidos y los estilos del catálogo):

1. Agregá un nuevo `match` branch en `apply_video_effect_rgba8` dentro de [`pkg/bc_media/compositor.blood`](../pkg/bc_media/compositor.blood) (ID `25u8` en adelante).
2. Agregá su nombre en la grilla de Efectos en [`pkg/bc_app/views_edit.blood`](../pkg/bc_app/views_edit.blood).
3. Verificá y testeá con `blood check && blood test --release`.

---

## 5. Compartir packs de plantillas y catálogo con tu equipo

Todo lo extensible por usuario vive en `~/.bloodcut/`:

```text
~/.bloodcut/
├── catalog/catalog.json       # Animaciones, transiciones, estilos y efectos custom
├── projects/*.bcut            # Proyectos y plantillas reutilizables
└── updater.json               # Canal de actualizaciones configurado
```

Para distribuir un pack de marca o de equipo, alcanza con compartir `catalog.json` + tus `.bcut` + tus `.cube` (o incluirlos en tu release de BloodCut).
