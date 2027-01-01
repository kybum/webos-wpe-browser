#!/bin/bash
# Gera um .ipk webOS (formato OpenWrt: ar + control + data.tar.gz) a partir
# do rootfs.tar.gz do Buildroot + app/ nativo do repositório.
#
# Uso: scripts/package_ipk.sh <rootfs.tar.gz> <dir-saida> [versao]
#
# Conteúdo final no dispositivo (spec §5):
#   /media/developer/apps/usr/palm/applications/com.custom.wpebrowser/
#     appinfo.json  bin/{run.sh,cog}  usr/lib/*  etc/ssl/certs/ca-certificates.crt
set -euo pipefail
ROOTFS=${1:?uso: package_ipk.sh <rootfs.tar.gz> <saida> [versao]}
OUT=${2:?falta diretório de saída}
VER=${3:-0.1.0}
APP=com.custom.wpebrowser
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
APPS="media/developer/apps"
DEST="$STAGE/$APPS/usr/palm/applications/$APP"
mkdir -p "$DEST/bin" "$DEST/usr" "$DEST/etc/ssl/certs"

echo "== Extraindo runtime do rootfs =="
# Extrai o rootfs inteiro (Buildroot: só pacotes selecionados, pouco MB) —
# evita diferenças de glob entre busybox-tar e GNU-tar.
tar -xzf "$ROOTFS" -C "$DEST"
# Remove casca de sistema que o app não usa (mantém usr/ e etc/ssl)
rm -rf "$DEST/bin" "$DEST/sbin" "$DEST/linuxrc" "$DEST/dev" "$DEST/var" 2>/dev/null || true
find "$DEST/etc" -mindepth 1 -maxdepth 1 ! -name ssl -exec rm -rf {} + 2>/dev/null || true

# O binário do cog pode estar em /usr/bin; garante acesso simples p/ run.sh
if [ -f "$DEST/usr/bin/cog" ]; then
  mkdir -p "$DEST/bin"
  cp -a "$DEST/usr/bin/cog" "$DEST/bin/cog"
fi

echo "== Montando app nativo =="
cp "$ROOT/app/appinfo.json" "$DEST/"
cp -a "$ROOT/app/bin/run.sh" "$DEST/bin/"
chmod +x "$DEST/bin/run.sh" "$DEST/bin/cog" 2>/dev/null || true
if [ -f "$ROOT/app/icon/icon.png" ]; then
  mkdir -p "$DEST/icon"
  cp "$ROOT/app/icon/icon.png" "$DEST/icon/"
fi
echo "version=$VER build=$(date -u +%Y%m%d.%H%M) sha=${GITHUB_SHA:-local}" >"$DEST/VERSION"

# Mesa: por padrão o EGL/GLES Mesa (software) VAI EMBALADO (comportamento
# previsível no primeiro bring-up). KEEP_TV_EGL=1 remove e força o uso do
# EGL nativo da TV (/usr/lib/libEGL.so.1.4), como pedia a spec §3.2.
if [ "${KEEP_TV_EGL:-0}" = "1" ]; then
  find "$DEST/usr/lib" -maxdepth 1 \
       \( -name 'libEGL.so*' -o -name 'libGLESv2.so*' -o -name 'libglapi*' -o -name 'swrast*' \) \
       -delete 2>/dev/null || true
fi

# ---- Runtime móvel: apontar PT_INTERP e RPATH para as libs do app ----------
# (a TV só tem glibc 2.19; binários do BR apontariam para /lib/ld-linux.so.3
#  do sistema. patchelf existe no CI; sem ele, LD_LIBRARY_PATH ainda salva.)
BASE_ABS=/media/developer/apps/usr/palm/applications/$APP
if command -v patchelf >/dev/null 2>&1 && [ -f "$DEST/lib/ld-linux.so.3" ]; then
  find "$DEST" -type f \( -name 'cog' -o -name 'WPEWebProcess' -o -name 'WPENetworkProcess' \) \
    -print0 | while IFS= read -r -d '' b; do
      patchelf --set-interpreter "$BASE_ABS/lib/ld-linux.so.3" \
               --set-rpath "$BASE_ABS/lib:$BASE_ABS/usr/lib" "$b" \
        || echo "AVISO: patchelf falhou em $b (usando LD_LIBRARY_PATH)"
    done
else
  echo "NOTA: patchelf ausente ou sem lib/ld-linux.so.3 — binários ficam com loader do sistema"
fi

echo "== Empacotando =="
mkdir -p "$STAGE/control-work"
cat >"$STAGE/control-work/control" <<EOF
Package: $APP
Version: $VER
Architecture: armv7
Section: application
Priority: optional
Description: Navegador WPE WebKit (Cog) para LG webOS 3.4 / K2L
EOF
( cd "$STAGE/control-work" && tar -czf "$STAGE/control.tar.gz" control )
( cd "$STAGE/$APPS" && tar -czf "$STAGE/data.tar.gz" . )
echo "2.0" >"$STAGE/debian-binary"

mkdir -p "$OUT"
IPK="$OUT/wpebrowser_${VER}_armv7.ipk"
python3 "$ROOT/scripts/mkar.py" --out "$IPK" "$STAGE"
echo "== $IPK ($(du -h "$IPK" | cut -f1)) =="
