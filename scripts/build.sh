#!/bin/bash
# Build completo: Buildroot 2024.02.x (toolchain interno gcc 12) + WPE/Cog.
# Roda no runner ARM do GitHub Actions (ou local com ~8 GB livres).
#
# Variáveis:
#   BRANCH    branch do Buildroot (padrão: 2024.02.x)
#   WORK      diretório de trabalho (padrão: ./build)
#   USE_SDK   1 = toolchain EXTERNO webosbrew (experimental; gcc antigo
#             pode não compilar wpewebkit). Padrão 0 = interno.
#   SDK_TAG   release do webosbrew/native-toolchain (se USE_SDK=1)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BRANCH=${BRANCH:-2024.02.x}
WORK=${WORK:-$ROOT/build}
USE_SDK=${USE_SDK:-0}
SDK_TAG=${SDK_TAG:-webos-d7ed7ee.6}
mkdir -p "$WORK"

# ---------- 1) (opcional) SDK externo webosbrew ----------
if [ "$USE_SDK" = "1" ]; then
  SDK_DIR=/opt/wpe-sdk
  SYSROOT_DIR=/opt/wpe-sysroot
  if [ ! -f "$SDK_DIR/.ready" ]; then
    echo "== Baixando SDK webosbrew ($SDK_TAG) =="
    curl -fsSL -o "$WORK/sdk.tar.bz2" \
      "https://github.com/webosbrew/native-toolchain/releases/download/$SDK_TAG/arm-webos-linux-gnueabi_sdk-buildroot_linux-aarch64.tar.bz2"
    mkdir -p "$WORK/sdk" "$SDK_DIR"
    tar -xjf "$WORK/sdk.tar.bz2" -C "$WORK/sdk"
    SDK_TOP=$(find "$WORK/sdk" -maxdepth 1 -type d -name 'arm-*' | head -1)
    mv "$SDK_TOP"/* "$SDK_DIR"/
    "$SDK_DIR/relocate-sdk.sh"
    mkdir -p "$SYSROOT_DIR"
    cp -a "$SDK_DIR/arm-webos-linux-gnueabi/sysroot/." "$SYSROOT_DIR/"
    touch "$SDK_DIR/.ready"
  fi
  export PATH="$SDK_DIR/usr/bin:$PATH"
fi

# ---------- 2) Buildroot ----------
BR=$WORK/buildroot
if [ ! -d "$BR" ]; then
  echo "== Clonando Buildroot ($BRANCH) =="
  # URL canônico + mirrors de fallback (o antigo git.busybox.net saiu do ar).
  cloned=0
  for url in \
    https://github.com/buildroot/buildroot.git \
    https://git.buildroot.net/buildroot \
    https://git.busybox.net/buildroot ; do
    echo "-- tentando $url"
    if git clone --depth 1 --branch "$BRANCH" "$url" "$BR"; then
      cloned=1; break
    else
      rm -rf "$BR"
    fi
  done
  [ "$cloned" = "1" ] || { echo "ERRO: falhou clonar Buildroot em todos os mirrors"; exit 1; }
fi

cp "$ROOT/buildroot/webos34_wpe_defconfig" "$BR/configs/webos34_wpe_defconfig"
( cd "$BR" && make webos34_wpe_defconfig )
if [ "$USE_SDK" = "1" ]; then
  ( cd "$BR" && \
    sed -i \
      -e "s|^# BR2_TOOLCHAIN_EXTERNAL is not set|BR2_TOOLCHAIN_EXTERNAL=y|" \
      .config && \
    echo 'BR2_TOOLCHAIN_EXTERNAL_PATH="/opt/wpe-sysroot"' >> .config && \
    echo 'BR2_TOOLCHAIN_EXTERNAL_PREFIX="arm-webos-linux-gnueabi"' >> .config && \
    make olddefconfig )
fi
( cd "$BR" && make olddefconfig )
cp "$BR/.config" "$ROOT/buildroot/effective.config"

# ---------- 3) Compilação ----------
( cd "$BR" && make -j"$(nproc)" )

# ---------- 4) Empacotamento .ipk ----------
"$ROOT/scripts/package_ipk.sh" "$BR/output/images/rootfs.tar.gz" "$ROOT/output"

echo "== Artefatos =="
ls -lh "$ROOT"/output/*.ipk
