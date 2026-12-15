<#
  make-assets-pack.ps1 - builds WuWa-Companion-assets.zip: the pictures and game data the app downloads from other sites
  (portraits, icons, echo and Sonata icons, item icons, build guides, echo list...), taken from a wuwa-data folder.

  A new install downloads this one file from the "assets" release on GitHub instead of hundreds of files from those
  sites, so it still works if one of them is down. Only what the app's own lists point to goes in; thumbnails and the
  build-card copies are left out (every PC makes its own), and so are the update check and redemption codes.

  Usage:  powershell -ExecutionPolicy Bypass -File tools\make-assets-pack.ps1 [-From <wuwa-data>] [-To <zip>]
  Then:   gh release upload assets WuWa-Companion-assets.zip --clobber   (the release is a pre-release, tag "assets")
#>
param(
    [string]$From = (Join-Path (Split-Path $PSScriptRoot) "wuwa-data"),
    [string]$To = (Join-Path (Get-Location) "WuWa-Companion-assets.zip")
)
$ErrorActionPreference = "Stop"
$From = (Resolve-Path -LiteralPath $From).Path
$files = New-Object 'System.Collections.Generic.SortedSet[string]'
# the lists, and every picture they point to
$lists = @("icons\roster.json", "icons\sonata.json") + @(Get-ChildItem -LiteralPath (Join-Path $From "official") -Filter *.json -File |
    Where-Object { $_.Name -notin @("update.json", "codes.json") } | ForEach-Object { "official\" + $_.Name })
foreach ($l in $lists) {
    $p = Join-Path $From $l
    if (-not (Test-Path -LiteralPath $p)) { Write-Host "missing $l" -ForegroundColor Yellow; continue }
    [void]$files.Add($l)
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($p), '"((?:icons|official)/[^"]+\.(?:png|webp|jpg))"')) {
        $rel = $m.Groups[1].Value -replace '/', '\'
        if (Test-Path -LiteralPath (Join-Path $From $rel)) { [void]$files.Add($rel) } else { Write-Host "listed but missing: $rel" -ForegroundColor DarkGray }
    }
}
# item icons (Astrite, Coral, Transducer...), the official notices the banner info is read from, and the folders no list
# names file by file: namecards, title pictures, skill tree icons and the recorded title effects (with their index)
foreach ($g in @(@("official\items", "*"), @("official", "*.txt"), @("official\namecards", "*"), @("official\titles", "*"), @("official\forte", "*"), @("official\titlefx", "*"))) {
    Get-ChildItem -LiteralPath (Join-Path $From $g[0]) -Filter $g[1] -File -ErrorAction SilentlyContinue | ForEach-Object { [void]$files.Add($g[0] + "\" + $_.Name) }
}
if (Test-Path -LiteralPath $To) { Remove-Item -LiteralPath $To -Force }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::Open($To, "Create")
try {
    foreach ($f in $files) {
        # pictures are compressed already: storing them is as small and much faster to unpack
        $lvl = $(if ($f -match '\.(png|webp|jpg)$') { "NoCompression" } else { "Optimal" })
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, (Join-Path $From $f), ($f -replace '\\', '/'), $lvl)
    }
} finally { $zip.Dispose() }
"{0} files, {1:N1} MB -> {2}" -f $files.Count, ((Get-Item -LiteralPath $To).Length / 1MB), $To
