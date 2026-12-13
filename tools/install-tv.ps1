# Installs (or updates) Noxo TV on the TV, from this PC, over the network.
#
#   .\tools\install-tv.ps1 -Tv 192.168.1.50
#   .\tools\install-tv.ps1 -Tv 192.168.1.50 -Apk C:\chemin\noxo-tv.apk
#
# Without -Apk, downloads noxo-tv.apk from the latest "tv-N" release on GitHub.
# Needs ADB (winget install Google.PlatformTools) and, on the TV, the
# developer options with USB/network debugging on. The first time, the TV
# asks to allow this PC: accept it with the remote.
param(
    [Parameter(Mandatory = $true)][string]$Tv,
    [int]$Port = 5555,
    [string]$Apk
)

$ErrorActionPreference = 'Stop'
$repo = 'antoine28boel/noxo'

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    throw "ADB introuvable. Installe-le avec : winget install Google.PlatformTools (puis rouvre le terminal)."
}

if (-not $Apk) {
    $releases = Invoke-RestMethod "https://api.github.com/repos/$repo/releases?per_page=30"
    $release = $releases | Where-Object { $_.tag_name -like 'tv-*' } | Select-Object -First 1
    if (-not $release) { throw "Aucune release 'tv-N' sur GitHub : lance d'abord le workflow Build TV." }
    $asset = $release.assets | Where-Object { $_.name -eq 'noxo-tv.apk' } | Select-Object -First 1
    if (-not $asset) { throw "La release $($release.tag_name) n'a pas de noxo-tv.apk." }
    $Apk = Join-Path $env:TEMP 'noxo-tv.apk'
    Write-Host "Téléchargement de $($release.tag_name)…"
    Invoke-WebRequest $asset.browser_download_url -OutFile $Apk
}

$target = "${Tv}:$Port"
Write-Host "Connexion à la TV ($target)… accepte la demande sur la TV si elle s'affiche."
adb connect $target | Write-Host
adb -s $target wait-for-device

Write-Host "Installation de Noxo TV…"
adb -s $target install -r $Apk | Write-Host
if ($LASTEXITCODE -ne 0) { throw "L'installation a échoué (voir le message d'ADB ci-dessus)." }

adb -s $target shell monkey -p fr.noxo.noxo -c android.intent.category.LEANBACK_LAUNCHER 1 | Out-Null
Write-Host "Noxo TV est installé et lancé."
