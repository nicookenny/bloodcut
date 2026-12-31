# Publicación de Releases y Auto-Update Nativo

BloodCut incluye un pipeline completo para **compilar, firmar, empaquetar, publicar y actualizar automáticamente** la app en cualquier Mac con aviso in-app (callout flotante + modal de novedades), verificación criptográfica `SHA-256` y reemplazo atómico de `BloodCut.app`.

---

## 1. Cómo funciona el auto-update

1. Al abrir BloodCut (1,2 s después de pintar la ventana para no frenar el arranque) y luego cada 6 horas, `bc_updater.m` consulta el archivo `latest.json` configurado en un hilo de fondo (`NSURLSession` sin caché).
2. Compara `version` (semver `major.minor.patch`) y `build` contra el `Info.plist` de la app instalada.
3. Si hay una versión nueva (y no fue omitida por el usuario):
   - Aparece el **callout flotante** en la esquina inferior derecha con la versión, el título de la release, el tamaño en MB y botones `Actualizar` y `Ver novedades`.
   - Si el usuario lo cierra, queda un acceso discreto `Actualizar a X.Y.Z` en la barra superior.
4. Al tocar **Actualizar** (o **Descargar e instalar** desde el modal):
   - Descarga `BloodCut-<ver>-arm64.zip` con barra de progreso real en MB.
   - Verifica el hash **`SHA-256`** por streaming (`CommonCrypto` `CC_SHA256`, 64 KB de RAM). Si no coincide, aborta sin tocar la app instalada.
   - Descomprime con `/usr/bin/ditto -x -k` (preservando firma y metadatos macOS) y valida `BloodCut.app/Contents/MacOS/BloodCut`.
   - Lanza un script desacoplado que espera la salida limpia del proceso actual, hace respaldo `BloodCut.app.prev`, mueve el nuevo `.app` a su lugar (con rollback automático si fallara), limpia cuarentena y abre la nueva versión sola (`open -n -a`).

---

## 2. Prioridad de resolución del feed (`latest.json`)

El actualizador resuelve la URL del feed en este orden:

1. Variable de entorno `BLOODCUT_UPDATE_URL` (útil para testing puntual).
2. Campo `feed_url` guardado por el usuario en `~/.bloodcut/updater.json` (editable desde **Preferencias → Actualizaciones**).
3. Clave `BCUpdateFeedURL` embebida en `BloodCut.app/Contents/Info.plist` al momento de publicar con `publish_release.sh`.
4. Fallback local por defecto: `file://$HOME/.bloodcut/releases/latest.json`.

> **Tip para distribuir a otras personas:** cuando publicás con `--github nicookenny/bloodcut` o `--base-url https://...`, `publish_release.sh` embebe esa URL automáticamente en `BCUpdateFeedURL` dentro del `Info.plist` del `.zip`. Quien descargue ese `.zip` nunca tiene que configurar nada: todas las actualizaciones futuras le avisan solas.

---

## 3. Publicar en 1 comando (`scripts/publish_release.sh`)

### A. Publicar en GitHub Releases (para todos los usuarios)

Requiere `gh` autenticado (`gh auth login`).

```bash
./scripts/publish_release.sh \
  --version 1.2.0 \
  --title "Mejoras de color y nuevas plantillas" \
  --notes "Nuevas plantillas de YouTube y Reels|Exportación H.265 más rápida|Correcciones en curvas HSL" \
  --github nicookenny/bloodcut
```

Sube `BloodCut-1.2.0-arm64.zip` y `latest.json` a `https://github.com/nicookenny/bloodcut/releases/latest`.

### B. Publicar y servir en red local (Wi-Fi / oficina / Tailscale)

```bash
./scripts/publish_release.sh \
  --version 1.2.0 \
  --title "Build interna de prueba" \
  --notes "Nuevo visor 540p|Audio sin cortes" \
  --serve 8787
```

Esto empaqueta la release y levanta [scripts/release_server.py](../scripts/release_server.py) en `0.0.0.0:8787`, imprimiendo:
- `http://127.0.0.1:8787/latest.json`
- `http://<tu-ip-lan>:8787/latest.json`
- `http://<tu-ip-tailscale>:8787/latest.json` (si Tailscale está activo)
- `http://127.0.0.1:8787/status` (estado + contador de descargas)

Cualquier Mac en la misma red apunta **Preferencias → Actualizaciones → Origen** a esa URL y actualiza en 1 clic.

### C. Publicar localmente (sin servidor, `file://`)

```bash
./scripts/publish_release.sh \
  --version 1.2.0 \
  --title "Prueba local" \
  --notes "Cambio A|Cambio B"
```

Escribe el `.zip` y `latest.json` en `~/.bloodcut/releases/` y `dist/releases/`. Agregando `--skip-build` reutiliza el binario `bc_app` ya compilado en ~1 segundo; agregando `--install-local` también reemplaza `/Applications/BloodCut.app`.

---

## 4. Esquema del manifiesto `latest.json`

```json
{
  "version": "1.1.0",
  "build": 2,
  "published_at": "2026-12-30T22:45:00Z",
  "channel": "stable",
  "title": "Preview 540p nativo y audio sin cortes",
  "notes": [
    "Preview 960×540 1:1 con Zero-Copy Metal y 0,2 % CPU en reposo",
    "Audio CoreAudio 64-bit bit-perfect sin cortes entre clips",
    "Auto-update nativo con verificación SHA-256 y reinicio automático"
  ],
  "download_url": "https://github.com/nicookenny/bloodcut/releases/download/v1.1.0/BloodCut-1.1.0-arm64.zip",
  "sha256": "<64 caracteres hex en minúscula>",
  "size_bytes": 6145134,
  "min_macos": "14.0"
}
```

- `download_url` puede ser absoluto (`https://...`, `http://...`, `file:///...`) o relativo al directorio donde vive `latest.json` (por ejemplo `"BloodCut-1.1.0-arm64.zip"`).
- Si `sha256` tiene 64 caracteres hexadecimales, la verificación es obligatoria antes de descomprimir.
