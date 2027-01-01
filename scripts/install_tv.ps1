# Instala o .ipk na TV via OpenSSH do Windows (par do install_tv.sh em Linux).
# Uso: .\scripts\install_tv.ps1 [-IPK output\wpebrowser_0.1.0_armv7.ipk] [-TV 192.168.0.134]
param(
  [string]$IPK = "",
  [string]$TV = "192.168.0.134",
  [string]$User = "root"
)
if (-not $IPK) {
  $IPK = (Get-ChildItem output\*.ipk | Sort-Object LastWriteTime | Select-Object -Last 1).FullName
}
if (-not $IPK) { throw "nenhum .ipk em output\" }
$name = Split-Path -Leaf $IPK
Write-Host "Instalando $name em $User@$TV"
scp $IPK "${User}@${TV}:/tmp/"
$remote = "set -e; T=/tmp/wpebrowser-install; rm -rf `$T; mkdir -p `$T; cd `$T; " +
  "tar -xzf /tmp/$name data.tar.gz; tar -xzf data.tar.gz; " +
  "DST=/media/developer/apps/usr/palm/applications/com.custom.wpebrowser; rm -rf `$DST; " +
  "mkdir -p /media/developer/apps/usr/palm/applications; " +
  "cp -a usr/palm/applications/com.custom.wpebrowser `$DST; " +
  "chmod +x `$DST/bin/run.sh `$DST/bin/cog 2>/dev/null; " +
  "command -v devman >/dev/null && { devman regenerate; } || true; echo instalado"
ssh "${User}@${TV}" $remote
