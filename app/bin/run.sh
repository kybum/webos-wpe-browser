#!/bin/sh
# Launcher do WPE Browser (Cog) na LG webOS 3.4 / K2L.
# webOS "native": executa este script; argv chega em $1..$9 (ex.: URL passada pela UI).
# Log exigido pela spec (critério 2): /tmp/com.custom.wpebrowser/browser.log
set -eu

APP=com.custom.wpebrowser
BASE_DIR=${BASE_DIR:-/media/developer/apps/usr/palm/applications/$APP}
LOG_DIR=/tmp/$APP
LOG=$LOG_DIR/browser.log
WPE=${WPE_DIR:-$BASE_DIR/bin}
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp/xdg}
export WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-0}

# --- TLS/CAs próprios (spec: OpenSSL 3.x + ca-certificates empacotados) -------
[ -f "$BASE_DIR/etc/ssl/certs/ca-certificates.crt" ] && \
  export SSL_CERT_FILE="$BASE_DIR/etc/ssl/certs/ca-certificates.crt"

# --- Bibliotecas do app (runtime próprio: ld.so/glibc/libstdc++/mesa) -------
# A TV tem glibc 2.19; nós levamos o runtime inteiro, então os caminhos
# próprios vêm ANTES dos do sistema (o ld.so da TV acha os nossos via isso).
export LD_LIBRARY_PATH="$BASE_DIR/lib:$BASE_DIR/usr/lib:${LD_LIBRARY_PATH:-}"

# --- Wayland/EGL: usar os drivers NATIVOS da TV (spec remove libEGL do Mesa) -
export COG_PLATFORM=wayland
export WPE_BACKEND=libwpe
export GDK_BACKEND=wayland
# Se o hardware compositor falhar na K2L, descomente para software:
# export WPE_BACKEND_DISABLE_ACCELERATION=1

# --- Orçamento de memória (1.5 GiB + zram) -----------------------------------
export COG_APPLICATION_ID=$APP
export WEBKIT_FORCE_COMPOSITING_MODE=1
export GALLIUM_THREADS=0

# --- URL padrão: atalho da Max (HBO Max) --------------------------------------
URL=${1:-${WPE_URL:-https://www.max.com}}

mkdir -p "$LOG_DIR"
{
  echo "===== $APP $(date) ==========================="
  echo "cog: $WPE/cog  url: $URL"
  echo "XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR WAYLAND_DISPLAY=$WAYLAND_DISPLAY"
  echo "LD_LIBRARY_PATH=$LD_LIBRARY_PATH"
} >>"$LOG" 2>&1

exec "$WPE/cog" --platform=wayland "$URL" >>"$LOG" 2>&1
