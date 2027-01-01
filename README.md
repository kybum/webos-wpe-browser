# webos-wpe-browser

Navegador nativo leve (WPE WebKit + Cog) para **LG 70UH6350-SA** —
webOS 3.4.3, plataforma K2L (ARMv7-A **softfp**, glibc 2.19, 1.5 GiB RAM).
Objetivo: abrir a **HBO Max** com bypass de DRM. Especificação completa em
[`docs/SPEC.md`](docs/SPEC.md).

## Por que WPE e não Chromium

O build de Chromium (v1.2.36) passou em glibc/Wayland na K2L mas fechou com
`SIGTRAP` 0,7 s após iniciar (diagnóstico na spec §6). WPE WebKit é leve
(~150–250 MB), usa JavaScriptCore e GStreamer, e fala Wayland direto com o
`surface-manager-starfish` da TV (`/tmp/xdg/wayland-0`).

## Build (GitHub Actions — notebook local não tem toolchain)

- Workflow: `.github/workflows/build.yml` (runner `ubuntu-24.04-arm`).
- Sistema: Buildroot `2024.02.x` com **toolchain interno** (gcc 12, glibc novo
  construído para ARMv7 softfp). Motivo: o SDK webosbrew carrega o gcc antigo
  do SDK LG (4.8/5.x) e wpewebkit 2.4x exige gcc ≥ 10. O `.ipk` LEVA o runtime
  (ld.so + libc + libstdc++ + Mesa-software), então a glibc 2.19 da TV não é
  limite de build — o limite real é o kernel 3.10 (headers fixados em 3.10).
  `USE_SDK=1` no `build.sh` religa a rota da spec (toolchain externo
  [webosbrew/native-toolchain](https://github.com/webosbrew/native-toolchain)
  `webos-d7ed7ee.6`), ainda como experimental.
- Artefatos: `wpebrowser_<ver>_armv7.ipk` + `.config` efetivo.

```bash
bash scripts/build.sh          # local (se um dia houver gcc/make aqui)
# ou: GitHub Actions → "build-wpe-ipk" → Run workflow
```

## Instalação na TV (192.168.0.134, root SSH = `tvroot`)

```bash
scripts/install_tv.sh output/wpebrowser_0.1.0_armv7.ipk
```

O instalador extrai em `/media/developer/apps/usr/palm/applications/com.custom.wpebrowser`
e roda `devman regenerate`. O app aparece como **WPE Browser** (Legacy Dev
Apps no Homebrew Channel). A alternativa oficial (`luna://com.webos.appInstallService/dev/install`)
só responde de dentro do jail (Dev Mode app aberto).

## Estrutura

```
webos-wpe-browser/
├── .github/workflows/build.yml     # CI (Buildroot + artefato .ipk)
├── buildroot/webos34_wpe_defconfig # Defconfig webOS 3.4 / K2L
├── app/
│   ├── appinfo.json                # Manifesto nativo webOS
│   └── bin/run.sh                  # Launcher Wayland/EGL/WPE (log em /tmp/com.custom.wpebrowser/browser.log)
├── scripts/
│   ├── build.sh                    # SDK + Buildroot + empacota
│   ├── package_ipk.sh              # Gera .ipk válido (ar + control + data)
│   ├── mkar.py                     # Empacotador "ar" determinístico
│   ├── install_tv.sh               # Instala na TV (Linux/root-SSH) ★
│   └── install_tv.ps1              # Par para Windows
└── docs/SPEC.md                    # Especificação técnica (entrada do projeto)
```

## Critérios de validação (spec §7)

1. `.ipk` instala via `appInstallService` (ou extração root como aqui).
2. `bin/run.sh` sobe `cog` + `WPEWebProcess` sem erro `GLIBC_2.24+`/`SIGTRAP`
   → conferir `/tmp/com.custom.wpebrowser/browser.log`.
3. Janela 1920×1080 no compositor da TV.
4. HTTPS TLS 1.3 + JS moderno carregam; Magic Remote (ponteiro/scroll) funciona.
5. RAM estável dentro de 1572 MiB + zram.
6. **Max abre e dá play tranquilo.**

## Riscos conhecidos

- **Kernel 3.10 vs runtime novo:** glibc/gcc atuais rodam (mín. kernel 3.2),
  mas sem `user namespaces`/`seccomp` o sandbox do WPE fica DESLIGADO
  (`BR2_PACKAGE_WPEWEBKIT_SANDBOX=n`) — por design, não é falha.
- **Loader:** binários usam o `ld-linux.so.3` da TV (2.19) para carregar a
  libc bundled; `package_ipk.sh` roda `patchelf` apontando PT_INTERP/RPATH
  para o diretório do app. Se mesmo assim surgirem erros `GLIBC_2.xx not
  found`, mudar o toolchain interno para **musl** (2 linhas no defconfig).
- **Mesa/EGL:** primeiro bring-up usa Mesa-software embalada (sem GPU).
  `KEEP_TV_EGL=1` no empacotador → usa `/usr/lib/libEGL.so.1.4` nativo da K2L.
- **DRM:** sem CDM licenciado, a página da Max carrega mas o player pode
  recusar — plano de bypass (chaves + `libwidevinecdm.so` armhf em
  `~/tv-dump/arquivos/`: pacotes 4.10.2662.3/4.10.2252.0 já baixados).
- **DNS da TV** resolve poucos domínios LG; para a web da Max usar DNS público
  no roteador ou `dnsmasq` local se `www.max.com` falhar.
- **Áudio:** `gst1-plugins-good/pulse` assume o PulseAudio interno do webOS;
  se o daemon não estiver acessível ao app, ajustar `PULSE_SERVER`.
