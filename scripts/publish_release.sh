#!/usr/bin/env bash
# BloodCut 1-Command Local, LAN & GitHub Releases Publisher
# Builds BloodCut (--release), signs BloodCut.app, packages BloodCut-<ver>-arm64.zip,
# computes SHA-256, and writes latest.json so every installed BloodCut.app shows the
# in-app update callout and self-updates atomically.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BLOOD_BIN="${BLOOD_BIN:-$HOME/.blood/bin/blood}"
RELEASES_HOME="${BLOODCUT_RELEASES_DIR:-$HOME/.bloodcut/releases}"
DIST_RELEASES="$ROOT_DIR/dist/releases"

VERSION=""
BUILD_NUM=""
TITLE="Nueva actualización de BloodCut"
NOTES_RAW=""
FEED_URL=""
BASE_URL=""
GITHUB_REPO=""
SERVE_MODE=0
SERVE_PORT=8787
SKIP_BUILD=0
INSTALL_LOCAL=0

usage() {
  cat <<EOF
Uso: ./scripts/publish_release.sh [opciones]

Opciones:
  --version <X.Y.Z>      Versión semver (ej: 1.1.0). Si se omite, incrementa el patch actual.
  --build <N>            Número de compilación entero (auto-incrementa si se omite).
  --title "<texto>"      Título corto de la versión para el callout y novedades.
  --notes "A|B|C"        Lista de cambios separados por "|".
  --feed-url <url>       URL de latest.json que queda embebida en Info.plist de esta build.
  --base-url <url>       URL base pública para download_url (ej: https://releases.tudominio.com).
  --github <owner/repo>  Publica en GitHub Releases vía gh CLI (para todos los usuarios).
  --serve [puerto]       Publica para red local/LAN y levanta servidor HTTP (default: 8787).
  --skip-build           Reusa el binario bc_app ya compilado (empaquetado rápido).
  --install-local        También instala la nueva build en /Applications/BloodCut.app.
  -h, --help             Muestra esta ayuda.

Ejemplos:
  # 1. Publicar localmente (feed file://~/.bloodcut/releases/latest.json)
  ./scripts/publish_release.sh --version 1.1.0 --title "Preview 540p y audio limpio" \\
    --notes "Preview 960x540 nativo|Audio CoreAudio 64-bit|Auto-update con firma SHA-256"

  # 2. Publicar y servir para toda tu red Wi-Fi / Tailscale
  ./scripts/publish_release.sh --version 1.1.0 --serve 8787

  # 3. Publicar públicamente en GitHub Releases para todo el mundo
  ./scripts/publish_release.sh --version 1.1.0 --github nicookenny/bloodcut
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --build) BUILD_NUM="$2"; shift 2 ;;
    --title) TITLE="$2"; shift 2 ;;
    --notes) NOTES_RAW="$2"; shift 2 ;;
    --feed-url) FEED_URL="$2"; shift 2 ;;
    --base-url) BASE_URL="$2"; shift 2 ;;
    --github) GITHUB_REPO="$2"; shift 2 ;;
    --serve)
      SERVE_MODE=1
      if [[ $# -ge 2 && "$2" =~ ^[0-9]+$ ]]; then
        SERVE_PORT="$2"; shift 2
      else
        shift 1
      fi
      ;;
    --skip-build) SKIP_BUILD=1; shift 1 ;;
    --install-local) INSTALL_LOCAL=1; shift 1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Opción desconocida: $1" >&2; usage; exit 1 ;;
  esac
done

mkdir -p "$RELEASES_HOME" "$DIST_RELEASES"

# Auto-derive version & build number from existing latest.json if omitted
if [[ -z "$VERSION" || -z "$BUILD_NUM" ]]; then
  read -r AUTO_VER AUTO_BUILD < <(python3 - "$RELEASES_HOME/latest.json" <<'PY'
import json, os, sys
p = sys.argv[1]
ver, bld = "1.0.1", 2
if os.path.exists(p):
    try:
        d = json.load(open(p))
        parts = [int(x) for x in str(d.get("version", "1.0.0")).lstrip("v").split(".")[:3]]
        while len(parts) < 3: parts.append(0)
        parts[2] += 1
        ver = f"{parts[0]}.{parts[1]}.{parts[2]}"
        bld = int(d.get("build", 1)) + 1
    except Exception:
        pass
print(ver, bld)
PY
)
  [[ -z "$VERSION" ]] && VERSION="$AUTO_VER"
  [[ -z "$BUILD_NUM" ]] && BUILD_NUM="$AUTO_BUILD"
fi

LAN_IP="$(python3 - <<'PY'
import socket
try:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.connect(("8.8.8.8", 80))
    print(s.getsockname()[0])
    s.close()
except Exception:
    print("127.0.0.1")
PY
)"

ZIP_NAME="BloodCut-${VERSION}-arm64.zip"

if [[ -n "$GITHUB_REPO" ]]; then
  [[ -z "$FEED_URL" ]] && FEED_URL="https://github.com/${GITHUB_REPO}/releases/latest/download/latest.json"
  DOWNLOAD_URL="https://github.com/${GITHUB_REPO}/releases/download/v${VERSION}/${ZIP_NAME}"
elif [[ -n "$BASE_URL" ]]; then
  CLEAN_BASE="${BASE_URL%/}"
  [[ -z "$FEED_URL" ]] && FEED_URL="${CLEAN_BASE}/latest.json"
  DOWNLOAD_URL="${CLEAN_BASE}/${ZIP_NAME}"
elif [[ "$SERVE_MODE" -eq 1 ]]; then
  [[ -z "$FEED_URL" ]] && FEED_URL="http://${LAN_IP}:${SERVE_PORT}/latest.json"
  DOWNLOAD_URL="http://${LAN_IP}:${SERVE_PORT}/${ZIP_NAME}"
else
  [[ -z "$FEED_URL" ]] && FEED_URL="file://${RELEASES_HOME}/latest.json"
  DOWNLOAD_URL="file://${RELEASES_HOME}/${ZIP_NAME}"
fi

echo "==> Publicando BloodCut v${VERSION} (compilación ${BUILD_NUM})"
echo "    Feed embebido: ${FEED_URL}"
echo "    Descarga:      ${DOWNLOAD_URL}"

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  echo "==> Verificando, testeando y compilando en --release..."
  (cd "$ROOT_DIR" && "$BLOOD_BIN" check && "$BLOOD_BIN" test --release && "$BLOOD_BIN" build pkg/bc_app --release)
else
  echo "==> Reusando binario existente $ROOT_DIR/bc_app (--skip-build)"
fi

if [[ ! -x "$ROOT_DIR/bc_app" ]]; then
  echo "Error: no existe el binario compilado $ROOT_DIR/bc_app" >&2
  exit 1
fi

# Assemble clean BloodCut.app bundle inside staging dir
STAGE_APP="$ROOT_DIR/dist/BloodCut.app"
rm -rf "$STAGE_APP"
mkdir -p "$STAGE_APP/Contents/MacOS" "$STAGE_APP/Contents/Resources"

cp "$ROOT_DIR/bc_app" "$STAGE_APP/Contents/MacOS/BloodCut"
chmod +x "$STAGE_APP/Contents/MacOS/BloodCut"

# Copy app icon & demo resources from installed bundle or repo assets
if [[ -f "/Applications/BloodCut.app/Contents/Resources/BloodCut.icns" ]]; then
  cp "/Applications/BloodCut.app/Contents/Resources/BloodCut.icns" "$STAGE_APP/Contents/Resources/BloodCut.icns"
fi
if [[ -d "$ROOT_DIR/assets/demo" ]]; then
  cp -R "$ROOT_DIR/assets/demo" "$STAGE_APP/Contents/Resources/demo"
elif [[ -d "/Applications/BloodCut.app/Contents/Resources/demo" ]]; then
  cp -R "/Applications/BloodCut.app/Contents/Resources/demo" "$STAGE_APP/Contents/Resources/demo"
fi

cat > "$STAGE_APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>es</string>
    <key>CFBundleDisplayName</key>
    <string>BloodCut</string>
    <key>CFBundleExecutable</key>
    <string>BloodCut</string>
    <key>CFBundleIconFile</key>
    <string>BloodCut</string>
    <key>CFBundleIdentifier</key>
    <string>build.bloodcut.studio</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>BloodCut</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>BCUpdateFeedURL</key>
    <string>${FEED_URL}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.video</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>BloodCut necesita acceso al micrófono para grabar voz en off directamente en la pista A4.</string>
    <key>NSCameraUsageDescription</key>
    <string>BloodCut usa la cámara para grabar tomas directas en el proyecto.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$STAGE_APP"

ZIP_OUT="$DIST_RELEASES/$ZIP_NAME"
rm -f "$ZIP_OUT"
ditto -c -k --sequesterRsrc --keepParent "$STAGE_APP" "$ZIP_OUT"

SHA256="$(shasum -a 256 "$ZIP_OUT" | awk '{print $1}')"
SIZE_BYTES="$(stat -f%z "$ZIP_OUT")"

cp "$ZIP_OUT" "$RELEASES_HOME/$ZIP_NAME"

python3 - "$VERSION" "$BUILD_NUM" "$TITLE" "$NOTES_RAW" "$DOWNLOAD_URL" "$SHA256" "$SIZE_BYTES" "$DIST_RELEASES/latest.json" "$RELEASES_HOME/latest.json" "$RELEASES_HOME/v${VERSION}.json" <<'PY'
import datetime, json, os, sys

ver, bld, title, notes_raw, dl_url, sha, sz, out1, out2, out3 = sys.argv[1:11]
notes = [n.strip() for n in notes_raw.split("|") if n.strip()]
if not notes:
    notes = ["Mejoras de rendimiento, estabilidad y correcciones."]

manifest = {
    "version": ver,
    "build": int(bld),
    "published_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "channel": "stable",
    "title": title,
    "notes": notes,
    "download_url": dl_url,
    "sha256": sha,
    "size_bytes": int(sz),
    "min_macos": "14.0",
}
payload = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
for target in (out1, out2, out3):
    tmp = target + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(payload)
    os.replace(tmp, target)
PY

echo ""
echo "==> Release publicada:"
echo "    Versión:  v${VERSION} (compilación ${BUILD_NUM})"
echo "    Paquete:  ${RELEASES_HOME}/${ZIP_NAME} ($(python3 -c "print(f'{${SIZE_BYTES}/1048576:.2f} MB')"))"
echo "    SHA-256:  ${SHA256}"
echo "    Feed:     ${RELEASES_HOME}/latest.json"

if [[ "$INSTALL_LOCAL" -eq 1 ]]; then
  echo "==> Instalando también en /Applications/BloodCut.app..."
  rm -rf /Applications/BloodCut.app.prev
  if [[ -d /Applications/BloodCut.app ]]; then
    mv /Applications/BloodCut.app /Applications/BloodCut.app.prev
  fi
  cp -R "$STAGE_APP" /Applications/BloodCut.app
  rm -rf /Applications/BloodCut.app.prev
fi

if [[ -n "$GITHUB_REPO" ]]; then
  echo "==> Subiendo release v${VERSION} a GitHub (${GITHUB_REPO})..."
  gh release create "v${VERSION}" "$ZIP_OUT" "$DIST_RELEASES/latest.json" \
    --repo "$GITHUB_REPO" \
    --title "BloodCut v${VERSION} — ${TITLE}" \
    --notes "$(printf '%s\n' "${NOTES_RAW//|/$'\n- '}")" \
    --latest
  echo "==> Publicado en GitHub Releases. Todas las apps instaladas recibirán el aviso automáticamente."
fi

if [[ "$SERVE_MODE" -eq 1 ]]; then
  exec python3 "$ROOT_DIR/scripts/release_server.py" --dir "$RELEASES_HOME" --port "$SERVE_PORT"
fi
