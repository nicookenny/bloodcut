# Pipeline de Color Grading 32-bit Float (`bc_color` + Metal GPU)

El motor de color de BloodCut está implementado en Blood puro de precisión `f32` ([pkg/bc_color/](../pkg/bc_color/)) y acelerado en tiempo real por un compute shader de **Apple Metal** ([pkg/bc_media/native/bc_metal.m](../pkg/bc_media/native/bc_metal.m)).

---

## 1. Gestión de Color (CST y Espacio de Trabajo)

BloodCut soporta dos flujos de color configurables por proyecto (y por nodo de entrada):

- **DaVinci Wide Gamut (DWG) / DaVinci Intermediate (DI):** preserva todo el rango dinámico de material Log de cámara (Sony S-Log3 / S-Gamut3.Cine, ARRI LogC, Apple Log, Rec.709) mediante matriz de adaptación cromática **Bradford CAT** y curva de mapeo tonal **DaVinci DRT**.
- **Rec.709 directo:** flujo rápido sin conversión de entrada para entrega directa a web/redes.

---

## 2. Grafo de 5 Nodos por Clip (y Capas de Ajuste)

Cada clip de video (y cada capa de ajuste en `V2`) posee un `ColorNodeGraph` de 5 nodos seriales con activación independiente y bypass global (`O` para comparar con el original):

| Nodo | Función |
| --- | --- |
| **1. Entrada** | Color Space Transform (CST): espacio de entrada (S-Log3, Rec.709, DWG) → espacio de trabajo. |
| **2. Primarias** | Ruedas **Lift / Gamma / Gain / Offset** (modo Primary, Log $C^1$ Hermite y **HDR perceptual `JzAzBz`** en 6 zonas: Negro, Oscuros, Sombras, Luz, Altas luces, Especulares) + Exposición (EV), Contraste, Pivote, Temperatura, Tinte, Saturación, Recorte suave. |
| **3. Curvas** | Curvas monotónicas **Fritsch-Butland** `Y`, `R`, `G`, `B` + 5 curvas secundarias (`Hue vs Sat`, `Lum vs Sat`, `Hue vs Hue`, `Hue vs Lum`, `Sat vs Sat`). |
| **4. HSL / Máscara** | Calificador HSL (matiz/saturación/luminancia con suavizado y vista de máscara), 8 bandas HSL trapezoidales (**ColorSlice**) y **Power Windows** geométricas (círculo, rectángulo, gradiente) invertibles. |
| **5. Look** | Film Look Creator (**Kodak 2383**, **Fujifilm 3513DI**, **Bleach Bypass**), **Halación**, **Bloom**, **Grano 35 mm**, **Viñeta**, **Nitidez**, **Detalle de medios tonos** y carga/intensidad de LUTs 3D `.cube`. |

---

## 3. Aceleración Apple Metal GPU (Interpolación Tetraédrica)

- El grafo completo de operaciones puntuales se hornea **una sola vez por grado único** en una **LUT 3D 17³** (`17 × 17 × 17 × 3` floats = `58 KB`) cacheada por hash (`graph.cache_hash()`).
- En cada fotograma de reproducción, el compute shader `bc_grade_kernel` ejecuta:
  1. Interpolación **tetraédrica exacta** de la LUT 3D (orden Adobe/Resolve red-fastest).
  2. Acabado espacial en la misma pasada GPU: **Nitidez**, **Detalle de medios tonos**, **Halación** (sangrado cálido en altas luces), **Bloom**, **Viñeta radial** y **Grano fílmico** determinístico.
  3. Modos de control de calidad en vivo: **Cortina A/B** (`W`), **Original** (`O`), **Falso color IRE** y **Cebra** de sobreexposición.
- Cuando se activan **Power Windows** o **Vista de máscara HSL**, BloodCut conmuta automáticamente al evaluador exacto por píxel en Blood CPU con paridad numérica.

---

## 4. Scopes en Tiempo Real y Exportación `.cube`

El espacio **Color** renderiza dos scopes simultáneos seleccionables entre los 5 implementados:
- **RGB Parade**
- **Forma de onda (Luma / RGB)**
- **Vectorscopio** (con línea de tono de piel a 123°)
- **Histograma RGB**
- **Diagrama cromático CIE xy**

Cualquier grado creado en BloodCut puede exportarse como una **LUT 3D `.cube` 33³** estándar (compatible con DaVinci Resolve, Premiere, Final Cut y CapCut) desde la UI o por CLI:

```bash
./bc_app --export-lut ./MiLook_33.cube
```
