# export-evtx.ps1 — exporta uma janela recente do registo de Segurança para um .evtx pequeno.
#
# Constroi a consulta por dentro, para os comandos Ansible ficarem sem aspas aninhadas.
# -Id aceita texto separado por virgulas (ex.: -Id 4886,4887), separado por dentro.
#
# Exemplos (via Ansible, a partir do Mac):
#   ... win_shell -a 'powershell -ExecutionPolicy Bypass -File C:\Temp\export-evtx.ps1 -Id 4769 -Minutes 15 -Out kerb-ataque.evtx'
#   ... win_shell -a 'powershell -ExecutionPolicy Bypass -File C:\Temp\export-evtx.ps1 -Id 4886,4887 -Minutes 5 -Out adcs-ataque.evtx'
param(
  [string]$Id = "",
  [int]$Minutes = 15,
  [string]$Out = "amostra.evtx",
  [string]$Log = "Security"
)
$ErrorActionPreference = "Stop"
New-Item -ItemType Directory -Force C:\Temp | Out-Null
$start = (Get-Date).ToUniversalTime().AddMinutes(-$Minutes).ToString("yyyy-MM-ddTHH:mm:ss.000Z")
$idlist = @()
if ($Id) { $idlist = $Id -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }
if ($idlist.Count -gt 0) {
  $ids = ($idlist | ForEach-Object { "EventID=$_" }) -join " or "
  $q = "*[System[($ids) and TimeCreated[@SystemTime>='$start']]]"
} else {
  $q = "*[System[TimeCreated[@SystemTime>='$start']]]"
}
$path = "C:\Temp\$Out"
wevtutil epl $Log $path /q:$q /ow:true
$n = (Get-WinEvent -Path $path -ErrorAction SilentlyContinue | Measure-Object).Count
Write-Output "Exportados $n eventos ($Log, ultimos $Minutes min, IDs: $Id) -> $path"
