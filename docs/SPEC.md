# Especificação Técnica — Navegador Nativo Leve (WPE WebKit) para LG webOS 3.4

Use este documento como especificação completa para desenvolver, compilar (via GitHub Actions) e empacotar (`.ipk`) um navegador web nativo moderno e leve para Smart TV **LG `70UH6350-SA` (`webOS 3.4.3`)**.


## 1. Alvo de Hardware e Sistema (Verificado na TV Real)

| Propriedade | Valor exato na TV |
| - | - |
| **Modelo** | LG `70UH6350-SA` (2016) |
| **SoC / Plataforma** | `K2L` (`HE_DTV_W16K_AFADATAA`), ARMv7-A quad-core `1.0 GHz` (`vfpv3`, `vfpv4`, `neon`, `idiva`, `idivt`) |
| **ABI** | **ARMv7 `softfp`** — dynamic linker `/lib/ld-linux.so.3` (NÃO usar `armhf` / `ld-linux-armhf.so.3`) |
| **Sistema** | `webOS 3.4.3-570913` (*dreadlocks-digya*), firmware `05.70.55` |
| **Kernel Linux** | `3.10.19-p.57.digya.k2l.2` (sem `/dev/kvm`, sem `user namespaces`, sem `seccomp`) |
| **C Library (Host)** | **`glibc 2.19`** (2014) — binários que exijam `GLIBC_2.24+` falham ao carregar |
| **OpenSSL (Host)** | `OpenSSL 1.0.1p` (obsoleto — o app deve empacotar **OpenSSL 3.x** + `ca-certificates` atualizados) |
| **Memória RAM** | `1572 MiB` utilizáveis + `557 MiB` `zram0` (`lz4`) |
| **Armazenamento livre** | `~457 MiB` em `/mnt/lg/appstore` (`/media/developer`) |
| **Compositor Gráfico** | Wayland (`surface-manager-starfish`) em `/tmp/xdg/wayland-0` (`wl_compositor v3`, `wl_shm v1`, `wl_output v2` 1920x1080@60, `wl_shell v1`, `wl_drm v2`, `wl_webos_shell v1`, `wl_seat v4`) |
| **GPU / Drivers Host** | `/usr/lib/libEGL.so.1.4` (EGL 1.4), `/usr/lib/libGLESv2.so.2.0`, `/usr/lib/libwayland-client.so.0.3.0`, `/usr/lib/libwayland-egl.so.1.0.0`, `/dev/dri/card0` |



## 2. Objetivo do Projeto

Construir um aplicativo nativo webOS (`"type": "native"`) empacotado em `.ipk` que rode um **navegador moderno completo** com foco em conseguir abrir a max:

- **JavaScript moderno (ES2023+)** via JavaScriptCore (WPE WebKit);

- **CSS moderno** (Grid, Flexbox, Custom Properties) e **HTML5 / MSE**;

- **HTTPS moderno (TLS 1.3)** com bundle de certificados raiz (`ca-certificates.crt`) próprios;

- **Renderização acelerada** conectada ao compositor Wayland (`/tmp/xdg/wayland-0`) e drivers EGL/GLESv2 nativos da TV;

- **Consumo enxuto de memória** (~150–250 MB de RAM) adequado a uma TV de 2 GB de RAM;

- **Controle amigável para TV:** ponteiro do Magic Remote (`wl_pointer`), setas direcionais, OK/Back, rolagem (wheel) e barra de endereço/favoritos acessível pelo controle.

> **Escopo e Limitações Conhecidas:**

> - Este projeto é um abridor da max hbo bypassado baseado em **WPE WebKit + Cog**.

### 2.1 Requisitos Arquiteturais para Streaming com DRM (HBO Max / Netflix — Referência Técnica)

Para que outra IA entenda exatamente **onde termina o navegador open-source** e **o que a arquitetura de streaming protegido (Max / Netflix) exige** (evitando perder tempo em caminhos inviáveis):

1. **O que o WPE WebKit open-source já resolve (interface e navegação):**

   - Renderização moderna (HTML5, CSS Grid/Flexbox), JavaScript atual (`JavaScriptCore`), `OpenSSL 3.x` (TLS 1.3 + CAs atualizados) e **MSE** (Media Source Extensions via GStreamer).

2. **O que seria necessário para reproduzir vídeos protegidos por DRM (Max / Netflix):**

   - **EME (Encrypted Media Extensions) no WPE WebKit:** flags de build `-DENABLE_ENCRYPTED_MEDIA=ON` e backend **OpenCDM / Thunder (`WPEFramework`)** conectado à API `navigator.requestMediaKeySystemAccess()`.

   - **Pipeline GStreamer com CENC/CBCS:** demuxers (`dashdemux` / `qtdemux`) com suporte a Common Encryption ligados a um elemento decryptor OpenCDM (ou caminho seguro de vídeo SVP no decodificador hardware `uMediaServer`/`VDEC` da placa `K2L`).

   - **Widevine CDM licenciado (Google CWIP/NDA):** biblioteca proprietária do Google compilada para `ARMv7 softfp` + `glibc 2.19`, licenciada exclusivamente a fabricantes/parceiros (não disponível em projetos open-source). OU algum bypass 

   - **Certificado de dispositivo válido e homologação no servidor:** o servidor de licenças da Warner/Max e da Netflix valida o certificado/chave do dispositivo (TrustZone/Keybox); o Widevine embarcado de fábrica nesta TV (`libwvcdm_shared.so.2.202905`, de 2015) já está revogado para esses serviços. Precisa de algum bypass

3. **Diretriz para a IA que receber este documento:**

   - Contornar DRM, construir gambiarras de injeção de chaves/binários Widevine.

   - Focar o desenvolvimento na estabilidade do **WPE WebKit + Cog** (Wayland/EGL 1.4 no `K2L`, baixo consumo de RAM, suporte ao Magic Remote e mídia HTML5 e DRM).


## 3. Arquitetura Recomendada

### 3.1 Toolchain e Cross-Compile (GitHub Actions)

- **Runner:** `ubuntu-24.04-arm` (ou container Linux x86\_64 com `ghcr.io/webosbrew/native-toolchain`).

- **Toolchain oficial da comunidade:** `webosbrew/native-toolchain` (ex.: tag `webos-d7ed7ee.6`, `arm-webos-linux-gnueabi_sdk-buildroot_linux-aarch64.tar.bz2`), que já gera binários compatíveis com **`arm-webos-linux-gnueabi` (`softfp` + `glibc 2.19`)**.

- **Sistema de Build:** **Buildroot `2024.02.9`** configurado com external toolchain apontando para o SDK acima, autodetetando versão do GCC e dos kernel headers do SDK no CI.

### 3.2 Pacotes Buildroot Obrigatórios

- **Motor Web:** `libwpe`, `wpebackend-fdo`, `wpewebkit` (com `WPEWEBKIT_MULTIMEDIA`), `cog` (com `COG_PLATFORM_WL` e `COG_PLATFORM_FDO`).

- **Provedor EGL/GLES em build-time:** `mesa3d` (`OPENGL_EGL`, `OPENGL_ES`, `GALLIUM_DRIVER_SWRAST`) apenas para headers/linkagem em compilação (as `.so` do Mesa **devem ser removidas** na etapa de empacotamento para o binário usar `/usr/lib/libEGL.so.1.4` e `/usr/lib/libGLESv2.so.2.0` nativos da TV).

- **Rede / TLS:** `openssl` (3.x), `ca-certificates`, `glib-networking`, `libsoup3`.

- **Gráficos / Texto:** `wayland`, `wayland-protocols`, `libxkbcommon`, `cairo`, `harfbuzz`, `fontconfig`, `freetype`, `dejavu`, `icu`, `sqlite`, `libxml2`, `libxslt`, `libjpeg`, `libpng`, `webp`.

- **Multimídia HTML5 (sem DRM):** `gstreamer1`, `gst1-plugins-base` (`app`, `audioconvert`, `audioresample`, `playback`, `typefind`, `videoconvert`), `gst1-plugins-good` (`isomp4`, `matroska`, `pulse`), `gst1-plugins-bad` (`dash`, `hls`), `gst1-libav`.




## 5. Estrutura de Pastas Esperada

```
webos-wpe-browser/
├── .github/workflows/build.yml     # CI completo (Buildroot + IPK artifact)
├── buildroot/
│   └── webos34_wpe_defconfig       # Defconfig Buildroot para webOS 3.4 / K2L
├── app/
│   ├── appinfo.json                # Manifesto nativo webOS
│   └── bin/run.sh                  # Launcher Wayland/EGL/WPE
├── scripts/
│   ├── package_ipk.sh              # Gera .ipk válido (ar + tar)
│   └── install_tv.ps1              # Instala via SSH/Luna na TV
└── README.md                       # Instruções de build e instalação
```


## 6. Referências Open-Source Úteis

- **`webosbrew/native-toolchain`** (`https://github.com/webosbrew/native-toolchain`): toolchain cross-compile `arm-webos-linux-gnueabi` (`softfp`, `glibc 2.19`) pronta para LG webOS 3.4.

- **`sarahahzub/WebOS-Chromium`** (`https://github.com/sarahahzub/WebOS-Chromium`): referência de código aberto de navegador nativo para LG webOS 3.4–11 (excelente para consultar os patches de `wl_output` sem `done`, integração com `wl_webos_shell`, teclado virtual LG IME, Magic Remote e `older memory layout` em kernel Linux `< 4.1`). *Nota de diagnóstico já coletado na `70UH6350-SA` (`K2L`): a `v1.2.36` passou em `glibc 2.19`, `GPU probe` e `wl_drm`, mas encerrou com `signal 5` (`SIGTRAP`) 0,7s após o início no `K2L` (`Linux 3.10.19`).*

- **`Igalia/cog`** (`https://github.com/Igalia/cog`) e **WPE WebKit** (`https://wpewebkit.org/`): navegador/shell leve Wayland/EGL sobre WebKit moderno.

- **Buildroot** (`https://buildroot.org/`): geração reproduzível do sysroot e das dependências do WPE WebKit + Cog.


## 7. Critérios de Validação na TV Real (`192.168.0.134`)

1. O `.ipk` instala sem erros via `luna://com.webos.appInstallService/dev/install`.

2. Ao abrir o app, `bin/run.sh` inicia `cog` e `WPEWebProcess` sem erros de símbolo `GLIBC_2.24+` ou `SIGTRAP`/`SIGSEGV` em `/tmp/com.custom.wpebrowser/browser.log`.

3. A janela aparece em tela cheia (`1920x1080`) no `surface-manager-starfish`.

4. Páginas HTTPS modernas (TLS 1.3 + ES2023+) carregam e respondem ao ponteiro e scroll do Magic Remote.

5. Consumo total de RAM permanece estável dentro do orçamento da TV (`1572 MiB` RAM + `557 MiB` ZRAM).

6. Abre a HBO Max na TV e roda TRANQUILO tudo dando play

