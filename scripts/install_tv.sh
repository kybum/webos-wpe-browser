#!/bin/bash
# Instala o .ipk na TV (192.168.0.134) via root SSH — método da casa:
# extrai em /media/developer/apps e pede regenerate no devman.
# (appInstallService só responde de dentro do jail; root SSH sempre funciona.)
#
# Uso: TV=tvroot scripts/install_tv.sh arquivo.ipk
set -euo pipefail
IPK=${1:?uso: install_tv.sh <ipk>}
TV=${TV:-tvroot}
APP=com.custom.wpebrowser

[ -f "$IPK" ] || { echo "ipk não encontrado: $IPK"; exit 1; }
echo "== Enviando $(basename "$IPK") =="
scp -q "$IPK" "$TV:/tmp/"

echo "== Instalando na TV =="
timeout 120 ssh "$TV" "
  set -e
  T=/tmp/wpebrowser-install
  rm -rf \$T && mkdir -p \$T
  cd \$T && tar -xzf /tmp/$(basename "$IPK") data.tar.gz
  tar -xzf data.tar.gz
  DST=/media/developer/apps/usr/palm/applications/$APP
  rm -rf \$DST
  mkdir -p /media/developer/apps/usr/palm/applications
  cp -a usr/palm/applications/$APP \$DST
  chmod +x \$DST/bin/run.sh \$DST/bin/cog 2>/dev/null || true
  command -v devman >/dev/null && devman regenerate || echo '(devman ausente — aparecera como Legacy Dev App no reboot)'
  echo instalado: \$(du -sh \$DST | cut -f1)
"
echo "== Pronto. Abra 'WPE Browser' (Legacy Dev Apps / HBC) ou:"
echo "   (veja README: launch via appinfo; root luna-send e' limitado fora do jail)"
