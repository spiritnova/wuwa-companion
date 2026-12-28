<#
  wuwa-pulls.ps1 - Fetch your Wuthering Waves convene (gacha) history locally.
  No website needed. Saves full history, CSV export, and prints pity per banner.

  This file is built from the src folder by tools/build.js (node tools/build.js): edit the files there, not this one.

  BEFORE RUNNING: open the game -> Convene -> History once, so the game writes a fresh link to its log.

  Usage (from the folder this script is in):
    powershell -ExecutionPolicy Bypass -File .\wuwa-pulls.ps1
    powershell -ExecutionPolicy Bypass -File .\wuwa-pulls.ps1 -Url "https://aki-gm-resources-oversea.aki-game.net/aki/gacha/index.html#/record?..."
    powershell -ExecutionPolicy Bypass -File .\wuwa-pulls.ps1 -GamePath "D:\Wuthering Waves\Wuthering Waves Game"
#>
param(
    [string]$Url,
    [string]$GamePath,
    [string]$OutDir,
    [string]$Import,   # optional: path to a wuwatracker "...wuwatracker-pulls.json" export
    [switch]$Update,   # download and install the newest release (update-wuwa.bat runs this)
    [switch]$FromPage, # -Update started by the page's Update button: progress goes to the page, then the new version runs
    [switch]$NoOpen,   # don't open a new browser tab (the page is already open)
    [switch]$Serve     # run the save helper (started hidden by run-wuwa.bat or the page; see Invoke-SaveHelper)
)

$ErrorActionPreference = "Stop"
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ScriptDir = $PSScriptRoot
if (-not $ScriptDir) { $ScriptDir = (Get-Location).Path }
if (-not $OutDir) { $OutDir = [IO.Path]::Combine($ScriptDir, "wuwa-data") }

# The app's version, and the public GitHub repository ("owner/name") its releases come from.
# Raise $AppVersion for every release; the tag on GitHub must match (e.g. v1.1.0). Empty $UpdateRepo = no update check.
$AppVersion = "1.5.15"
$UpdateRepo = "spiritnova/wuwa-companion"

$UrlPattern = 'https?://[^\s"''<>]*aki[^\s"''<>]*gacha[^\s"''<>]*record\?[^\s"''<>]+'

$PoolNames = @{
    1 = "Featured Resonator"
    2 = "Featured Weapon"
    3 = "Standard Resonator Convene"
    4 = "Standard Weapon Convene"
    5 = "Beginner"
    6 = "Beginner's Choice"
    7 = "Beginner's Choice (Giveback)"
    10 = "Collab Resonator Convene"
    12 = "Resonator Reverb Convene"
    # Other types (8+) are newer/event banners; add their names here if you like.
}
# wuwatracker's banner names that differ from the in-game ones
$BannerRenames = @{
    "Permanent Resonator" = "Standard Resonator Convene"
    "Permanent Weapon"    = "Standard Weapon Convene"
}

# ---------------------------------------------------------------- find the link

function Get-GameFolders {
    $gp = $GamePath
    if (-not $gp) {   # the folder found on an earlier run
        $f = [IO.Path]::Combine($OutDir, "game-path.txt")
        if (Test-Path -LiteralPath $f) { $gp = ([string](Get-Content -LiteralPath $f -Raw)).Trim() }
    }
    if ($gp) {
        $quick = @($gp, [IO.Path]::Combine($gp, "Wuthering Waves Game")) |
            Where-Object { Test-Path -LiteralPath ([IO.Path]::Combine($_, "Client")) }
        if ($quick) { return $quick }
    }
    $c = New-Object System.Collections.Generic.List[string]
    if ($gp) { $c.Add($gp); $c.Add([IO.Path]::Combine($gp, "Wuthering Waves Game")) }

    $regRoots = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    foreach ($r in $regRoots) {
        Get-ItemProperty $r -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like "*Wuthering*" -and $_.InstallLocation } |
            ForEach-Object {
                $c.Add($_.InstallLocation)
                $c.Add([IO.Path]::Combine($_.InstallLocation, "Wuthering Waves Game"))
            }
    }

    $rel = @(
        "Wuthering Waves\Wuthering Waves Game",
        "Program Files\Wuthering Waves\Wuthering Waves Game",
        "Program Files (x86)\Wuthering Waves\Wuthering Waves Game",
        "Games\Wuthering Waves\Wuthering Waves Game",
        "Games\WutheringWavesj3oFh",
        "Games\WutheringWavesj3oFh\Wuthering Waves Game",
        "Epic Games\WutheringWavesj3oFh",
        "Epic Games\WutheringWavesj3oFh\Wuthering Waves Game",
        "Program Files\Epic Games\WutheringWavesj3oFh",
        "Program Files\Epic Games\WutheringWavesj3oFh\Wuthering Waves Game",
        "Program Files (x86)\Steam\steamapps\common\Wuthering Waves",
        "Program Files (x86)\Steam\steamapps\common\Wuthering Waves\Wuthering Waves Game",
        "SteamLibrary\steamapps\common\Wuthering Waves",
        "SteamLibrary\steamapps\common\Wuthering Waves\Wuthering Waves Game"
    )
    foreach ($d in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        foreach ($p in $rel) { $c.Add([IO.Path]::Combine($d.Root, $p)) }
        # Shallow scan: any folder with "Wuthering" in its name, up to 2 levels deep
        try {
            Get-ChildItem -LiteralPath $d.Root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $lvl1 = $_
                if ($lvl1.Name -like "*Wuthering*") {
                    $c.Add($lvl1.FullName); $c.Add([IO.Path]::Combine($lvl1.FullName, "Wuthering Waves Game"))
                }
                Get-ChildItem -LiteralPath $lvl1.FullName -Directory -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -like "*Wuthering*" } | ForEach-Object {
                        $c.Add($_.FullName); $c.Add([IO.Path]::Combine($_.FullName, "Wuthering Waves Game"))
                    }
            }
        } catch { }
    }

    $c | Where-Object { $_ -and (Test-Path -LiteralPath ([IO.Path]::Combine($_, "Client")) -ErrorAction SilentlyContinue) } |
        Select-Object -Unique
}

if (-not ('WuwaXor' -as [type])) {
    Add-Type -TypeDefinition @"
public static class WuwaXor {
    // Client.log is obfuscated: odd bytes XOR 0xA5, even bytes XOR 0xEF
    public static byte[] Decode(byte[] src) {
        byte[] d = new byte[src.Length];
        for (int i = 0; i < src.Length; i++) {
            byte b = src[i];
            d[i] = (byte)(b ^ (((b & 1) != 0) ? 0xA5 : 0xEF));
        }
        return d;
    }
}
"@
}

function Read-LockedBytes([string]$path) {
    # The game keeps the log open, so open it with shared read/write.
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        $ms = New-Object IO.MemoryStream
        $fs.CopyTo($ms)
        return ,$ms.ToArray()
    } finally { $fs.Dispose() }
}

function ConvertFrom-LogBytes([byte[]]$bytes) {
    # UTF-16 (BOM or lots of zero bytes) vs UTF-8
    $zeros = 0
    $sample = [Math]::Min($bytes.Length, 4096)
    for ($i = 0; $i -lt $sample; $i++) { if ($bytes[$i] -eq 0) { $zeros++ } }
    if (($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($sample -gt 0 -and $zeros -gt $sample / 4)) {
        $text = [Text.Encoding]::Unicode.GetString($bytes)
    } else {
        $text = [Text.Encoding]::UTF8.GetString($bytes)
    }
    return $text.Replace([string][char]0, '')
}

function Get-LogText([string]$path) {
    $raw = Read-LockedBytes $path
    # Plain text first, XOR-decoded text last, so links from the decoded log count as newest.
    $t = (ConvertFrom-LogBytes $raw) + "`n" + (ConvertFrom-LogBytes ([WuwaXor]::Decode($raw)))
    # undo common escaping so links written inside JSON etc. still match
    return $t.Replace('\/', '/').Replace('&', '&').Replace('&amp;', '&')
}

function Hide-Key([string]$s) { return ($s -replace 'record_id=[^&\s"]+', 'record_id=***') }

function Find-GachaUrls {
    # Client.log only (newest link first). debug.log is a fallback because it usually holds old links.
    $found = New-Object System.Collections.Generic.List[string]
    $folders = @(Get-GameFolders)
    $passes = @(
        @($folders | ForEach-Object { [IO.Path]::Combine($_, "Client\Saved\Logs\Client.log") }),
        @($folders | ForEach-Object { [IO.Path]::Combine($_, "Client\Binaries\Win64\ThirdParty\KrPcSdk_Global\KRSDKRes\KRSDKWebView\debug.log") })
    )
    foreach ($logs in $passes) {
        foreach ($log in $logs) {
            if (-not (Test-Path -LiteralPath $log)) { continue }
            $m = [regex]::Matches((Get-LogText $log), $UrlPattern)
            Write-Host ("Checked {0}: {1} link(s)" -f $log, $m.Count) -ForegroundColor DarkGray
            if ($m.Count -and -not $GamePath) {   # remember where the game is for next time
                try { [IO.File]::WriteAllText([IO.Path]::Combine($OutDir, "game-path.txt"), ($log -replace '\\Client\\.*$', '')) } catch { }
            }
            for ($i = $m.Count - 1; $i -ge 0; $i--) {
                if (-not $found.Contains($m[$i].Value)) { $found.Add($m[$i].Value) }
            }
        }
        if ($found.Count -gt 0) { break }
    }
    return $found
}

function Show-GachaLines {
    # Diagnostic: show how the game writes gacha-related lines (key hidden)
    foreach ($g in @(Get-GameFolders)) {
        $f = [IO.Path]::Combine($g, "Client\Saved\Logs\Client.log")
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $txt = Get-LogText $f
        Write-Host ("Client.log size: {0:N0} bytes, decoded length: {1:N0} chars" -f (Get-Item -LiteralPath $f).Length, $txt.Length) -ForegroundColor Yellow
        $lines = $txt -split "`n" | Where-Object { $_ -match 'gacha|record_id|aki-gm' }
        Write-Host ""
        Write-Host "Lines in Client.log mentioning gacha: $(@($lines).Count). Last 5:" -ForegroundColor Yellow
        @($lines) | Select-Object -Last 5 | ForEach-Object {
            $l = Hide-Key $_.Trim()
            if ($l.Length -gt 300) { $l = $l.Substring(0, 300) + "..." }
            Write-Host "  $l"
        }
    }
}

function ConvertTo-Escaped([string]$s) {
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $s.ToCharArray()) {
        if ([int]$ch -lt 128) { [void]$sb.Append($ch) } else { [void]$sb.Append(('\u{0:x4}' -f [int]$ch)) }
    }
    return $sb.ToString()
}

function ConvertFrom-GachaUrl([string]$u) {
    $q = $u.Substring($u.IndexOf("?") + 1)
    $p = @{}
    foreach ($kv in $q.Split("&")) {
        $i = $kv.IndexOf("=")
        if ($i -gt 0) { $p[$kv.Substring(0, $i)] = [Uri]::UnescapeDataString($kv.Substring($i + 1)) }
    }
    foreach ($k in "player_id", "svr_id", "record_id", "resources_id") {
        if (-not $p[$k]) { throw "The link is missing '$k'. Is it the full convene history URL?" }
    }
    if (-not $p["lang"]) { $p["lang"] = "en" }
    return $p
}

# ---------------------------------------------------------------- API

function Get-PoolRecords($p, [int]$type) {
    $apiHost = "https://gmserver-api.aki-game2.net"
    if ($p["svr_area"] -eq "cn") { $apiHost = "https://gmserver-api.aki-game2.com" }

    $body = @{
        playerId     = $p["player_id"]
        cardPoolId   = $p["resources_id"]
        cardPoolType = $type
        serverId     = $p["svr_id"]
        languageCode = $p["lang"]
        recordId     = $p["record_id"]
    } | ConvertTo-Json -Compress

    $resp = Invoke-WebRequest -UseBasicParsing -Method Post `
        -Uri "$apiHost/gacha/record/query" `
        -ContentType "application/json;charset=UTF-8" `
        -Headers @{ "User-Agent" = "Mozilla/5.0" } `
        -Body ([Text.Encoding]::UTF8.GetBytes($body))

    $text = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray())
    $json = $text | ConvertFrom-Json
    if ($json.code -ne 0) { throw "API error $($json.code): $(ConvertTo-Escaped $json.message)" }

    $list = @($json.data | Where-Object { $_ })
    if ($list.Count -gt 1) { [array]::Reverse($list) }   # API is newest-first; we store oldest-first
    return $list
}

# ---------------------------------------------------------------- HTML report

# ---------------------------------------------------------------- assets pack
# The pictures and game data the app gets from other sites (portraits, icons, build guides, the echo list...), as they
# were at a recent release: WuWa-Companion-assets.zip on the "assets" release (a pre-release, so the update check skips
# it). A new install downloads that one file from GitHub instead of hundreds from those sites, so a site being down
# doesn't leave it without pictures. Nothing is overwritten, and the sites are still checked afterwards for anything newer.
function Restore-AssetPack([string]$outDir) {
    if (-not $UpdateRepo) { return }
    if (Test-Path -LiteralPath ([IO.Path]::Combine($outDir, "icons", "roster.json"))) { return }   # not a new install
    $url = "https://github.com/$UpdateRepo/releases/download/assets/WuWa-Companion-assets.zip"
    $tmp = [IO.Path]::Combine($outDir, "assets-download.zip")
    $ProgressPreference = "SilentlyContinue"
    try {
        $mb = ""
        try { $h = Invoke-WebRequest -UseBasicParsing -Method Head -Uri $url -TimeoutSec 20 -Headers @{ "User-Agent" = "WuWa-Companion" }; $len = [long]$h.Headers["Content-Length"]; if ($len -gt 0) { $mb = " ({0:N0} MB)" -f ($len / 1MB) } } catch { }
        Write-Host "First run: downloading pictures and game data$mb from GitHub, once..." -ForegroundColor Cyan
        Set-Status "loading" "Downloading pictures and game data$mb, just this once..."
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $tmp -TimeoutSec 900 -Headers @{ "User-Agent" = "WuWa-Companion" }
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $root = [IO.Path]::GetFullPath($outDir).TrimEnd('\') + '\'
        $n = 0; $z = [IO.Compression.ZipFile]::OpenRead($tmp)
        try {
            foreach ($e in $z.Entries) {
                if (-not $e.Name) { continue }   # a folder
                $dest = [IO.Path]::GetFullPath([IO.Path]::Combine($outDir, ($e.FullName -replace '/', '\')))
                if (-not $dest.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { continue }   # stays inside wuwa-data
                if (Test-Path -LiteralPath $dest) { continue }
                New-Item -ItemType Directory -Force ([IO.Path]::GetDirectoryName($dest)) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest); $n++
            }
        } finally { $z.Dispose() }
        Write-Host "Got $n pictures and data files." -ForegroundColor Green
    } catch {
        Write-Host "Couldn't get the pictures from GitHub ($($_.Exception.Message)) - getting them one by one from their sites instead." -ForegroundColor DarkGray
    } finally { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
}

function Sync-Images($outDir) {
    # Full roster from wuwatracker's public lists, downloaded once into wuwa-data\icons.
    #   icons = square 256px head icons, art = tall portraits. Maps are keyed by normalized name.
    $iconDir = [IO.Path]::Combine($outDir, "icons")
    New-Item -ItemType Directory -Force -Path $iconDir | Out-Null
    $indexFile = [IO.Path]::Combine($iconDir, "roster.json")
    $result = @{ icons = @{}; art = @{}; names = @{} }
    if (Test-Path -LiteralPath $indexFile) {
        try {
            $old = Get-Content -LiteralPath $indexFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($kind in "icons", "art", "names") {
                if ($old.$kind) { foreach ($pr in $old.$kind.PSObject.Properties) { $result[$kind][$pr.Name] = $pr.Value } }
            }
        } catch { }
    }

    $sets = @(
        @{ kind = "icons"; collection = "character-icons" },
        @{ kind = "icons"; collection = "weapon-icons" },
        @{ kind = "art"; collection = "character-portraits" },
        @{ kind = "art"; collection = "weapon-portraits" }
    )
    # Gather everything first (one entry per kind+name; prefer names without " Icon"/" Portrait")
    $pick = @{}
    foreach ($set in $sets) {
        try {
            $j = Invoke-RestMethod -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } `
                -Uri "https://wuwatracker.com/api/$($set.collection)`?limit=1000&depth=0"
        } catch {
            Write-Host "Couldn't load $($set.collection) (offline?) - using what's already downloaded." -ForegroundColor DarkGray
            continue
        }
        foreach ($d in @($j.docs)) {
            if (-not $d.filename) { continue }
            $display = ([string]$d.alt) -replace '\s+(icon|portrait)\s*$', ''
            $key = Get-NameKey $display
            if (-not $key) { continue }
            $plain = ([string]$d.alt) -notmatch '\s(icon|portrait)\s*$'
            $pk = "$($set.kind)|$key"
            if ($pick.ContainsKey($pk) -and -not $plain) { continue }
            $pick[$pk] = (@{ kind = $set.kind; key = $key; display = $display; weapon = ($set.collection -like "weapon-*");
                         url = "https://wuwatracker.com/api/$($set.collection)/file/$($d.filename)"; file = "$($set.collection)-$($d.filename)" })
        }
    }
    $todo = @($pick.Values)

    $new = 0; $i = 0
    foreach ($t in $todo) {
        $i++
        $dest = [IO.Path]::Combine($iconDir, $t.file)
        if (-not (Test-Path -LiteralPath $dest)) {
            Write-Progress -Activity "Downloading roster images" -Status $t.display -PercentComplete ([int]($i / $todo.Count * 100))
            if (($new % 5) -eq 0) { Set-Status "loading" "Downloading images $i/$($todo.Count)..." }
            try { Invoke-WebRequest -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } -Uri $t.url -OutFile $dest; $new++ }
            catch { continue }
        }
        $result[$t.kind][$t.key] = "icons/" + $t.file
        $result.names[$t.key] = @{ name = $t.display; weapon = $t.weapon }
    }
    Write-Progress -Activity "Downloading roster images" -Completed
    if ($new -gt 0) { Write-Host "Downloaded $new new image(s)." -ForegroundColor DarkGray }
    $result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $indexFile -Encoding UTF8
    return $result
}

function Get-NameKey([string]$s) { return ($s.ToLower() -replace '[^a-z0-9]', '') }
# game data saved from the wiki and game8 is kept for a week, but not past a new game version: anything fetched before
# the current version came out (its first banner phase) is fetched again, so a new resonator's build, weapon, set and
# echoes all arrive on launch day together. $script:VersionStart is set from the saved banner schedule before fetching.
$script:VersionStart = ""
function Test-Fresh([string]$fetched) { return $fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd") -and (-not $script:VersionStart -or $fetched -ge $script:VersionStart) }
function Get-VersionStart($phases) {
    $today = Get-Date -Format "yyyy-MM-dd"; $best = ""
    if ($phases) { foreach ($p in $phases.PSObject.Properties) { foreach ($x in @($p.Value)) { if ($x -and $x.n -eq 1 -and $x.start -and [string]$x.start -le $today -and [string]$x.start -gt $best) { $best = [string]$x.start } } } }
    return $best
}

function Write-JsFile([string]$path, [string]$content) {
    # write to a temp file then swap, so the page never reads a half-written file
    $tmp = "$path.tmp"
    [IO.File]::WriteAllText($tmp, $content, (New-Object Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $tmp -Destination $path -Force
}

function Set-Status([string]$state, [string]$msg, [string]$stamp = "") {
    if (-not $script:PageDir) { return }
    try {
        $o = [pscustomobject]@{ state = $state; msg = $msg; t = $stamp }
        Write-JsFile ([IO.Path]::Combine($script:PageDir, "status.js")) ("window.__wuwaStatus(" + ($o | ConvertTo-Json -Compress) + ");")
    } catch { }
}

# ---------------------------------------------------------------- save helper
# A small web server on this PC only (127.0.0.1, no admin needed), so the page can write wuwa-data\saved.js in any
# browser: Firefox has no way to write files itself. It runs hidden, and stops by itself about 5 minutes after the
# last open page stopped checking in. helper.js (next to the page) gives the page its port and a random key; other
# websites can't read that file, so they can't save or read anything through it.
$HelperPorts = 27961..27970
function Test-SaveHelper([string]$outDir) {
    # the running helper ({ port, key, v }) if it answers, else $null
    $f = [IO.Path]::Combine($outDir, "helper.js")
    if (-not (Test-Path -LiteralPath $f)) { return $null }
    try {
        $t = [IO.File]::ReadAllText($f)
        if ($t -notmatch '"port":(\d+),"key":"([0-9a-f]+)","v":"([^"]*)"') { return $null }
        $h = @{ port = [int]$matches[1]; key = $matches[2]; v = $matches[3] }
        $ProgressPreference = "SilentlyContinue"
        $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 -Uri "http://127.0.0.1:$($h.port)/ping?k=$($h.key)"
        if ([string]$r.Content -eq "wuwa-ok") { return $h }
    } catch { }
    return $null
}
function Start-SaveHelper([string]$outDir) {
    # starts it hidden; a helper of this version that's already running is kept (the new one sees it and stops)
    try {
        Start-Process -FilePath ([IO.Path]::Combine($PSHOME, "powershell.exe")) -WindowStyle Hidden -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
            "-File", ('"' + [IO.Path]::Combine($ScriptDir, "wuwa-pulls.ps1") + '"'), "-Serve", "-OutDir", ('"' + $outDir + '"'))
    } catch { Write-Host "Couldn't start saving to the PC ($($_.Exception.Message))." -ForegroundColor DarkGray }
}
function Invoke-SaveHelper([string]$outDir) {
    $old = Test-SaveHelper $outDir
    if ($old -and $old.v -eq $AppVersion) { return }   # already running
    if ($old) {   # an older version: ask it to stop
        try { $ProgressPreference = "SilentlyContinue"; $null = Invoke-WebRequest -UseBasicParsing -TimeoutSec 3 -Method Post -Uri "http://127.0.0.1:$($old.port)/quit?k=$($old.key)" } catch { }
        Start-Sleep -Milliseconds 500
    }
    $l = $null; $port = 0
    foreach ($p in $HelperPorts) {
        $try = New-Object Net.HttpListener
        $try.Prefixes.Add("http://127.0.0.1:$p/")
        try { $try.Start(); $l = $try; $port = $p; break } catch { try { $try.Close() } catch { } }
    }
    if (-not $l) { return }
    $rnd = New-Object byte[] 24
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rnd)
    $key = -join ($rnd | ForEach-Object { $_.ToString("x2") })
    $helperFile = [IO.Path]::Combine($outDir, "helper.js")
    $savedFile = [IO.Path]::Combine($outDir, "saved.js")
    Write-JsFile $helperFile ('window.__wuwaHelper && window.__wuwaHelper({"port":' + $port + ',"key":"' + $key + '","v":"' + $AppVersion + '"});')
    $idle = 0; $prevDone = $false; $quit = $false
    try {
        while (-not $quit) {
            $task = $l.GetContextAsync()
            # counted in 5-second waits, so time the PC spends asleep doesn't count: 60 = 5 minutes with no page checking in
            while (-not $task.Wait(5000)) { $idle++; if ($idle -ge 60) { $quit = $true; break } }
            if ($quit) { break }
            $c = $task.Result; $q = $c.Request; $res = $c.Response
            $code = 200; $out = "wuwa-ok"
            try {
                $res.Headers.Add("Access-Control-Allow-Origin", "*")
                $res.Headers.Add("Access-Control-Allow-Private-Network", "true")
                $res.Headers.Add("Cache-Control", "no-store")
                $path = $q.Url.AbsolutePath
                if ($q.HttpMethod -eq "OPTIONS") { $out = "" }
                elseif ($q.Headers["Host"] -ne "127.0.0.1:$port" -or $q.QueryString["k"] -ne $key) { $code = 403; $out = "Not allowed" }
                elseif ($path -eq "/ping") { $idle = 0 }   # only the page (it has the key) keeps the helper running
                elseif ($path -eq "/quit" -and $q.HttpMethod -eq "POST") { $quit = $true }
                elseif ($path -eq "/save" -and $q.HttpMethod -eq "POST") {
                    $idle = 0
                    if ($q.ContentLength64 -gt 64MB) { $code = 413; $out = "Too big" }
                    else {
                        $sr = New-Object IO.StreamReader($q.InputStream, (New-Object Text.UTF8Encoding($false)))
                        $body = $sr.ReadToEnd(); $sr.Close()
                        if (-not $body.StartsWith("// WuWa Companion") -or $body.IndexOf("window.__wuwaSaved = {") -lt 0) { $code = 400; $out = "Not WuWa Companion data" }
                        else {
                            if (-not $prevDone) {   # once per run, keep the file as it was before, in case something goes wrong today
                                if ((Test-Path -LiteralPath $savedFile) -and (Get-Item -LiteralPath $savedFile).Length -gt 60) {
                                    Copy-Item -LiteralPath $savedFile -Destination ([IO.Path]::Combine($outDir, "saved-prev.js")) -Force
                                }
                                $prevDone = $true
                            }
                            try { Write-JsFile $savedFile $body } catch { Start-Sleep -Milliseconds 300; Write-JsFile $savedFile $body }
                        }
                    }
                } elseif ($path -eq "/import" -and $q.HttpMethod -eq "POST") {
                    # pull history from the page's Import button: saved in wuwa-data, then the app runs hidden to add it
                    $idle = 0
                    if ($q.ContentLength64 -gt 100MB) { $code = 413; $out = "Too big" }
                    else {
                        $sr = New-Object IO.StreamReader($q.InputStream, (New-Object Text.UTF8Encoding($false)))
                        $body = $sr.ReadToEnd(); $sr.Close()
                        $head = $body.Substring(0, [Math]::Min($body.Length, 1048576))
                        if ($head -notmatch '"pulls"\s*:' -or $head -notmatch '"cardPoolType"') { $code = 400; $out = "That file has no pull history" }
                        else {
                            $f = [IO.Path]::Combine($outDir, "import-" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-wuwatracker-pulls.json")
                            [IO.File]::WriteAllText($f, $body, (New-Object Text.UTF8Encoding($false)))
                            Start-Process -FilePath ([IO.Path]::Combine($PSHOME, "powershell.exe")) -WindowStyle Hidden -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
                                "-File", ('"' + [IO.Path]::Combine($ScriptDir, "wuwa-pulls.ps1") + '"'), "-NoOpen", "-OutDir", ('"' + $outDir + '"'))
                            $out = "started"
                        }
                    }
                } else { $code = 404; $out = "Unknown" }
            } catch { $code = 500; $out = [string]$_.Exception.Message }
            try {
                $b = [Text.Encoding]::UTF8.GetBytes($out)
                $res.StatusCode = $code; $res.ContentType = "text/plain; charset=utf-8"
                $res.OutputStream.Write($b, 0, $b.Length); $res.Close()
            } catch { }
        }
    } finally {
        if ($quit) { Start-Sleep -Milliseconds 200 }   # let the last answer go out first
        try { $l.Stop(); $l.Close() } catch { }
        # take helper.js away, unless a newer helper has replaced it already
        try { if ((Test-Path -LiteralPath $helperFile) -and ([IO.File]::ReadAllText($helperFile)).Contains($key)) { Remove-Item -LiteralPath $helperFile -Force } } catch { }
    }
}

function Open-Page([string]$outDir) {
    # Write the page (data comes from data.js) and open it right away
    $script:PageDir = $outDir
    $page = [IO.Path]::Combine($outDir, "report.html")
    [IO.File]::WriteAllText($page, $ReportTemplate, (New-Object Text.UTF8Encoding($false)))
    $savedFile = [IO.Path]::Combine($outDir, "saved.js")   # written by the page itself; only created empty here so it always exists
    if (-not (Test-Path -LiteralPath $savedFile)) { [IO.File]::WriteAllText($savedFile, "window.__wuwaSaved = null;`r`n", (New-Object Text.UTF8Encoding($false))) }
    $dataFile = [IO.Path]::Combine($outDir, "data.js")
    if (-not (Test-Path -LiteralPath $dataFile)) {
        # No data.js yet: build one from saved history so the page shows your old data while we fetch
        $null = Write-JsFile $dataFile "window.__wuwaData(null);"
        $saved = Get-ChildItem -LiteralPath $outDir -Filter *.json -File -ErrorAction SilentlyContinue |
            Where-Object { $_.BaseName -match '^\d+$' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($saved) {
            try { $null = Write-Report $saved.BaseName (Read-History $saved.FullName) $outDir -Quick } catch { }
        }
    }
    Set-Status "loading" "Starting..."
    Start-SaveHelper $outDir
    if (-not $NoOpen) { Start-Process $page }
}

function Get-CachedImages($outDir) {
    # images already on disk (no downloading)
    $result = @{ icons = @{}; art = @{}; names = @{} }
    $indexFile = [IO.Path]::Combine($outDir, "icons\roster.json")
    if (Test-Path -LiteralPath $indexFile) {
        try {
            $old = Get-Content -LiteralPath $indexFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($kind in "icons", "art", "names") {
                if ($old.$kind) { foreach ($pr in $old.$kind.PSObject.Properties) { $result[$kind][$pr.Name] = $pr.Value } }
            }
        } catch { }
    }
    return $result
}

function Read-History([string]$file) {
    $history = @{}
    if (Test-Path -LiteralPath $file) {
        $saved = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $saved.PSObject.Properties) { $history[[int]$prop.Name] = @($prop.Value) }
    }
    return $history
}

function Get-JsonValue($o, [string]$key) {
    if ($null -eq $o) { return $null }
    if ($o -is [System.Collections.IList]) {
        $i = 0
        if ([int]::TryParse($key, [ref]$i) -and $i -lt $o.Count) { return ,$o[$i] }
        return $null
    }
    $pr = $o.PSObject.Properties[$key]
    if ($pr) { return ,$pr.Value }
    return $null
}

function Read-BannerCache([string]$cache) {
    $h = @{}
    if (Test-Path -LiteralPath $cache) {
        try {
            $c = Get-Content -LiteralPath $cache -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($pr in $c.PSObject.Properties) { $h[$pr.Name] = $pr.Value }
        } catch { }
    }
    return $h
}

function Get-CurrentBanners([string]$outDir, [switch]$CacheOnly) {
    # Current banners (featured 5*, banner name, end date) from wuwatracker's tracker page data.
    $cache = [IO.Path]::Combine($outDir, "banners.json")
    if ($CacheOnly) { return (Read-BannerCache $cache) }
    # wuwatracker's banner type names, in the game's cardPoolType order (1..13)
    $types = @("Featured Character", "Featured Weapon", "Permanent Character", "Permanent Weapon", "Beginner",
               "Beginner Choice", "Selector Ticket", "New Voyage Resonator", "New Voyage Weapon",
               "Collab Resonator Convene", "Collab Weapon Convene", "Reverb Resonator Convene", "Reverb Weapon Convene")
    try {
        $resp = Invoke-WebRequest -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } -Uri "https://wuwatracker.com/tracker"
        $html = [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray())

        # Next.js streams page data as self.__next_f.push([1,"..."]) chunks
        $sb = New-Object Text.StringBuilder
        foreach ($m in [regex]::Matches($html, 'self\.__next_f\.push\(\[1,("(?:[^"\\]|\\.)*")\]\)')) {
            $lit = $m.Groups[1].Value
            try { $str = [string]($lit | ConvertFrom-Json) } catch { $str = [regex]::Unescape($lit.Substring(1, $lit.Length - 2)) }
            [void]$sb.Append($str)
        }
        $row = $null; $rowId = $null
        foreach ($line in ($sb.ToString() -split "`n")) {
            if ($line.Contains('"rawBanners"')) {
                $i = $line.IndexOf(':'); $rowId = $line.Substring(0, $i); $row = $line.Substring($i + 1); break
            }
        }
        if (-not $row) { throw "banner data not found on the page" }
        $root = $row | ConvertFrom-Json
        $props = $root
        if ($root -is [System.Collections.IList]) { $props = $root[3] }   # React element: ["$", type, key, props]
        $banners = @($props.rawBanners)

        $ci = [Globalization.CultureInfo]::InvariantCulture
        $now = [DateTime]::UtcNow.AddHours(8).ToString('yyyy-MM-dd HH:mm:ss', $ci)   # banner times are China time
        $result = @{}
        foreach ($b in $banners) {
            $idx = [array]::IndexOf($types, [string]$b.cardPoolType)
            if ($idx -lt 0 -or -not $b.time) { continue }
            $start = [string]$b.time.startDate; $end = [string]$b.time.endDate
            if ($start -gt $now) { continue }   # not started yet
            # Prefer the banner running now; between patches (old one ended, next not listed yet)
            # keep the most recent one, like wuwatracker itself does.
            $active = ($now -le $end)
            $type = "$($idx + 1)"
            $prev = $result[$type]
            if ($prev) {
                if ($prev.active -and -not $active) { continue }
                if ($prev.active -eq $active -and $prev.start -gt $start) { continue }
            }

            # first featured 5*; repeats are references like "$36:props:rawBanners:9:rateUp:5stars:0:value"
            $feat = $null
            $fives = Get-JsonValue $b.rateUp '5stars'
            foreach ($x in @($fives)) {
                $v = $x.value; $guard = 0
                while ($v -is [string] -and $v.StartsWith('$') -and $guard -lt 5) {
                    $guard++
                    $parts = $v.Substring(1).Split(':')
                    if ($parts[0] -ne $rowId -or $parts[1] -ne 'props') { $v = $null; break }
                    $o = $props
                    foreach ($k in $parts[2..($parts.Count - 1)]) { $o = Get-JsonValue $o $k }
                    $v = $o
                }
                if ($v -and $v.name) { $feat = [string]$v.name; break }
            }
            $result[$type] = @{ name = [string]$b.name; title = [string]$b.alt; featured = $feat; start = $start; end = $end; active = $active }
        }
        if ($result.Count -gt 0) { $result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $cache -Encoding UTF8 }
        return $result
    } catch {
        Write-Host "Couldn't load current banners ($($_.Exception.Message)) - using cached ones." -ForegroundColor DarkGray
        return (Read-BannerCache $cache)
    }
}

# ---------------------------------------------------------------- official site (banner notices)
# The official site's news comes from public JSON on Kuro's CDN. Every banner announcement lists the featured
# 5-star/4-stars and the exact dates (server time); we cache each article, so later runs only fetch new ones.
$OfficialBase = "https://hw-media-cdn-mingchao.kurogame.com/akiwebsite/website2.0/json/G152/en/"

function Get-OfficialText([string]$url) {
    $wc = New-Object Net.WebClient
    $wc.Headers["User-Agent"] = "Mozilla/5.0"
    return [Text.Encoding]::UTF8.GetString($wc.DownloadData($url))
}
function ConvertFrom-ArticleHtml([string]$html) {
    $t = $html -replace '(?i)<br\s*/?>|</p>|</div>|</li>|</h\d>', "`n" -replace '<[^>]+>', ''
    $t = [Net.WebUtility]::HtmlDecode($t) -replace ("[ `t" + [char]0xA0 + "]+"), ' ' -replace '\s*\n\s*', "`n"
    return $t.Trim()
}
function ConvertTo-ServerDate([string]$s) {
    $m = [regex]::Match($s, '(\d{4})[/-](\d{1,2})[/-](\d{1,2}) (\d{1,2}):(\d{2})')
    if (-not $m.Success) { return $null }
    return "{0}-{1:D2}-{2:D2} {3:D2}:{4}:00" -f $m.Groups[1].Value, [int]$m.Groups[2].Value, [int]$m.Groups[3].Value, [int]$m.Groups[4].Value, $m.Groups[5].Value
}
function Split-Names([string]$s) {
    return @(($s -replace '[\[\]]', '') -split '\s*,\s*|\s+and\s+' | ForEach-Object { ($_ -replace '^\s*and\s+', '').Trim() } | Where-Object { $_ })
}
# One article can hold several banners; each starts with "During the event, ... 5-Star X, 4-Star A, B and C ..."
function Read-BannerNotice([string]$text, [string]$published, [string]$title) {
    $out = @()
    $version = ([regex]::Match($title, 'Version (\d+\.\d+)')).Groups[1].Value
    foreach ($blk in [regex]::Split($text, '(?=During the event)')) {
        $m = [regex]::Match($blk, '(?is)5-star (resonator|weapon)s?\s*:?\s*(.+?),?\s*(?:and\s+)?4-star (?:resonator|weapon)s?\s*:?\s*(.+?)\s*(?:receive|!|\n)')
        if (-not $m.Success) { continue }
        $d = [regex]::Match($blk, '(?i)(\d{4}[/-]\d{1,2}[/-]\d{1,2} \d{1,2}:\d{2}|version [\d.]+ update)\s*[-~]\s*(\d{4}[/-]\d{1,2}[/-]\d{1,2} \d{1,2}:\d{2})')
        if (-not $d.Success) { continue }
        $k = [regex]::Match($blk, '(?i)(Featured|Anniversary|Collab|Reverb)\s+(Resonator|Weapon)\s+Convene')
        $start = ConvertTo-ServerDate $d.Groups[1].Value
        # "Version 3.1 update - ...": starts when that version's update maintenance ends (Get-OfficialData fills that in);
        # until then, when the article went up (it often goes up the day before the update, so that alone is too early)
        $fromUpd = -not $start
        if ($fromUpd) { $start = $published }
        $out += [pscustomobject]@{
            kind    = $(if ($k.Success) { $k.Groups[1].Value.ToLower() } else { "featured" })
            item    = $m.Groups[1].Value.ToLower()
            five    = @(Split-Names $m.Groups[2].Value)
            four    = @(Split-Names $m.Groups[3].Value)
            start   = $start
            end     = ConvertTo-ServerDate $d.Groups[2].Value
            version = $version
            upd     = $fromUpd
        }
    }
    return $out
}
# New 5-stars launch with the version update and are announced in the "Version X.Y Update Maintenance Notice",
# not in the [Featured Convene] notice (that one lists the reruns). Returns version, item and name of each, what the notice
# says in brackets (tag: "Fusion/Rectifier", or the weapon type) and the day the version starts (the end of the maintenance).
function Read-NewFiveStars([string]$text, [string]$title) {
    $version = ([regex]::Match($title, 'Version (\d+\.\d+)')).Groups[1].Value
    $starts = ([regex]::Match($text, '(?i)Maintenance Time\s*:\s*\d{4}-\d\d-\d\d \d\d:\d\d\s*(?:to|\S)\s*(\d{4}-\d\d-\d\d) \d\d:\d\d')).Groups[1].Value
    $out = @()
    foreach ($m in [regex]::Matches($text, '(?im)^\s*5-Star (Resonator|Weapon)\s*:\s*([^(\r\n]+)(?:\(([^)\r\n]*)\))?')) {
        $after = $text.Substring($m.Index, [Math]::Min(1500, $text.Length - $m.Index))
        # the next "N-Star ...:" heading ends this item's section
        $next = [regex]::Match($after.Substring(1), '(?im)^\s*\d-Star (Resonator|Weapon)\s*:')
        if ($next.Success) { $after = $after.Substring(0, $next.Index + 1) }
        if ($after -notmatch '(?i)Featured (Resonator|Weapon) Convene') { continue }
        $out += [pscustomobject]@{ version = $version; item = $m.Groups[1].Value.ToLower(); name = $m.Groups[2].Value.Trim(); tag = $m.Groups[3].Value.Trim(); starts = $starts }
    }
    return $out
}
# Which phase of a version each banner is expected in (game8's banner schedule page): { "4.0": [{ n, res, wpn, start, end }] }.
# The official notice names a version's new 5-stars but not their phase. Kept per version in official\phases.json, so what was
# known stays known once the page moves on. The page itself is kept for this run (Get-UpcomingChars takes weapon pictures from it).
function Get-GamePhases([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official"); $file = [IO.Path]::Combine($dir, "phases.json")
    $old = $null
    if (Test-Path -LiteralPath $file) { try { $old = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly) { return $old }
    try {
        $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"
        $html = [Net.WebUtility]::HtmlDecode([Text.Encoding]::UTF8.GetString($wc.DownloadData("https://game8.co/games/Wuthering-Waves/archives/453303"))).Replace([string][char]0x2019, "'")
        $script:BannerPage = $html
        $new = @{}; $st = [string][char]0x2605; $inv = [Globalization.CultureInfo]::InvariantCulture
        foreach ($p in [regex]::Split($html, '<h[23][^>]*>')) {
            if ($p -notmatch '^\s*Phase \d') { continue }
            $txt = [regex]::Replace([regex]::Replace($p, '<[^>]+>', ' '), '\s+', ' ')
            $v = [regex]::Match($txt, 'Phase (\d) of Version (\d+\.\d+)'); if (-not $v.Success) { continue }
            # the 5-star names: the first rate-up list has the resonators, the second the weapons
            $five = @([regex]::Split($p, "5$st Limited Rate-Up:") | Select-Object -Skip 1 | ForEach-Object {
                $part = ($_ -split "4$st")[0]
                ,@([regex]::Matches($part, '<a [^>]*>(?:\s*<img [^>]*>)?\s*([^<>]+?)\s*</a>') | ForEach-Object { $_.Groups[1].Value }) })
            $a = ""; $b = ""
            $d = [regex]::Match($txt, '([A-Z][a-z]+ \d{1,2}, \d{4}) until ([A-Z][a-z]+ \d{1,2}, \d{4})')
            if ($d.Success) {
                try {
                    $x = [datetime]::ParseExact($d.Groups[1].Value, "MMMM d, yyyy", $inv); $y = [datetime]::ParseExact($d.Groups[2].Value, "MMMM d, yyyy", $inv)
                    if ($x -lt $y.AddDays(-60)) { $x = $x.AddYears(1) }   # "January 14, 2026 until February 1, 2027": the year is a typo
                    if ($x -lt $y -and $x -ge $y.AddDays(-60)) { $a = $x.ToString("yyyy-MM-dd"); $b = $y.ToString("yyyy-MM-dd") }
                } catch { }
            }
            $k = $v.Groups[2].Value
            $new[$k] = @($new[$k] | Where-Object { $_ }) + [pscustomobject]@{ n = [int]$v.Groups[1].Value; res = @($five[0]); wpn = @($five[1]); start = $a; end = $b }
        }
        if (-not $new.Count) { return $old }
        $out = [ordered]@{}
        if ($old) { foreach ($pr in $old.PSObject.Properties) { $out[$pr.Name] = @($pr.Value) } }
        foreach ($k in $new.Keys) { $ns = @($new[$k] | ForEach-Object { $_.n }); $out[$k] = @(@($out[$k] | Where-Object { $_ -and $ns -notcontains $_.n }) + @($new[$k]) | Sort-Object n) }
        New-Item -ItemType Directory -Force $dir | Out-Null
        ConvertTo-Json ([pscustomobject]$out) -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
        return (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load the banner schedule ($($_.Exception.Message)) - using the saved one." -ForegroundColor DarkGray; return $old }
}
function Get-OfficialData([string]$outDir, $phases, [switch]$CacheOnly) {
    $dir = Join-Path $outDir "official"
    $cacheFile = Join-Path $dir "official.json"
    $cached = $null
    if (Test-Path -LiteralPath $cacheFile) { try { $cached = Get-Content -LiteralPath $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch {} }
    if ($CacheOnly) { return $cached }
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $menu = Get-OfficialText ($OfficialBase + "ArticleMenu.json") | ConvertFrom-Json
        $recent = (Get-Date).AddDays(-30).ToString("yyyy-MM-dd")
        $banners = @(); $reviews = @{}; $newFive = @(); $upcoming = @(); $maintEnd = @{}
        $dash = [string][char]0x2014
        foreach ($a in ($menu | Sort-Object startTime)) {
            $title = [string]$a.articleTitle
            if ($title -match '^Resonator Review') {
                $n = ([regex]::Split($title, '\s*' + $dash + '\s*|\s+-\s+'))[-1].Trim()
                if ($n -and $n -ne $title) { $reviews[$n] = [int]$a.articleId }
                continue
            }
            $isMaint = $title -match 'Version \d+\.\d+ Update Maintenance Notice'
            if (-not $isMaint -and ($title -notmatch 'Convene' -or $title -match 'Convene Details')) { continue }
            $file = Join-Path $dir "$($a.articleId).txt"
            if ((Test-Path -LiteralPath $file) -and ([string]$a.startTime) -lt $recent) {
                $text = Get-Content -LiteralPath $file -Raw -Encoding UTF8
            } else {
                $j = Get-OfficialText ($OfficialBase + "article/$($a.articleId).json") | ConvertFrom-Json
                $text = ConvertFrom-ArticleHtml ([string]$j.articleContent)
                Set-Content -LiteralPath $file -Value $text -Encoding UTF8
            }
            if ($isMaint) {
                $newFive += Read-NewFiveStars $text $title
                # "Maintenance Time: 2026-12-22 04:00 - 2026-12-22 11:00 (UTC+8)": the version starts at the end
                $me = [regex]::Match($text, '(?i)Maintenance Time\s*:\s*\d{4}-\d\d-\d\d \d\d:\d\d\s*(?:to|\S)\s*(\d{4}-\d\d-\d\d \d\d:\d\d)')
                $mv = ([regex]::Match($title, 'Version (\d+\.\d+)')).Groups[1].Value
                if ($me.Success -and $mv) { $maintEnd[$mv] = $me.Groups[1].Value + ":00" }
                continue
            }
            $banners += Read-BannerNotice $text ([string]$a.startTime) $title
        }
        # Banners that start with the version update: at the end of its maintenance. That time is UTC+8 on every server, so it
        # goes in start8 too and the page turns it into the player's server time.
        foreach ($bn in $banners) {
            if ($bn.upd -and $maintEnd[$bn.version]) { $bn.start = $maintEnd[$bn.version]; $bn | Add-Member start8 $bn.start -Force }
            $bn.PSObject.Properties.Remove('upd')
        }
        # A new 5-star runs alongside the reruns of its phase (same dates and 4-stars). Its phase: the one on the banner
        # schedule, otherwise a version with two new ones has one per phase, in the notice's order.
        $vn = { param($v) $m = [regex]::Matches([string]$v, '\d+'); $x = 0; for ($i = 0; $i -lt [Math]::Min(3, $m.Count); $i++) { $x += [int]$m[$i].Value * @(1000000, 1000, 1)[$i] }; $x }
        $maxV = 0; foreach ($bn in $banners) { $maxV = [Math]::Max($maxV, (& $vn $bn.version)) }
        $fmt = "yyyy-MM-dd HH:mm:ss"; $official0 = @($banners)
        foreach ($nf in $newFive) {
            $sib = @($newFive | Where-Object { $_.version -eq $nf.version -and $_.item -eq $nf.item })
            $sch = @(@($phases.($nf.version)) | Where-Object { $_ -and @($(if ($nf.item -eq "weapon") { $_.wpn } else { $_.res })) -contains $nf.name })[0]
            $no = $(if ($sch) { [int]$sch.n } elseif ($sib.Count -eq 2) { 1 + [array]::IndexOf(@($sib | ForEach-Object { $_.name }), $nf.name) } else { 1 })
            $nf | Add-Member -NotePropertyMembers @{ phase = $(if ($sch -or $sib.Count -eq 2) { $no } else { 0 }); from = [string]$sch.start; to = [string]$sch.end } -Force
            if (@($banners | Where-Object { $_.item -eq $nf.item -and $_.version -eq $nf.version -and @($_.five) -contains $nf.name }).Count) { continue }
            $ph = @($banners | Where-Object { $_.kind -eq 'featured' -and $_.item -eq $nf.item -and $_.version -eq $nf.version } | Sort-Object start)
            if (-not $ph.Count) { $upcoming += $nf; continue }   # announced, banner dates not out yet
            if ($no -gt 1) {
                # the second phase's own notice (it often has no version number) already has them, with the real dates
                $lim = [datetime]::Parse($ph[0].start).AddDays(60).ToString($fmt)
                if (@($official0 | Where-Object { $_.item -eq $nf.item -and @($_.five) -contains $nf.name -and $_.start -gt $ph[0].start -and $_.start -lt $lim }).Count) { continue }
                $later = @($ph | Where-Object { $_.start -gt $ph[0].start })
                if ($later.Count) { $ph = $later } else {
                    # no notice for the second phase (yet): it starts the minute the first one ends
                    $s0 = [datetime]::Parse($ph[0].end).AddMinutes(1)
                    if ((& $vn $nf.version) -ge $maxV -and (Get-Date) -lt $s0) { if (-not $nf.from) { $nf.from = $s0.ToString("yyyy-MM-dd") }; $nf | Add-Member held $true -Force; $upcoming += $nf; continue }
                    $next = @($official0 | Where-Object { $_.kind -eq "featured" -and [string]$_.start -gt $s0.ToString($fmt) } | Sort-Object start)[0]
                    $e0 = $s0.AddDays(20); if ($nf.to) { $e0 = [datetime]::Parse($nf.to).AddHours(11).AddMinutes(59) } elseif ($next -and [datetime]::Parse($next.start) -lt $e0) { $e0 = [datetime]::Parse($next.start) }
                    $ph = @([pscustomobject]@{ start = $s0.ToString($fmt); end = $e0.ToString($fmt); four = @() })
                }
            }
            $nb = [pscustomobject]@{ kind = 'featured'; item = $nf.item; five = @($nf.name); four = @($ph[0].four); start = $ph[0].start; end = $ph[0].end; version = $nf.version }
            if ($ph[0].start8) { $nb | Add-Member start8 $ph[0].start8 }
            $banners += $nb
        }
        # only new 5-stars of a version that has no banners yet, or waiting for this version's second phase (older notices
        # whose banners weren't matched don't count)
        $upcoming = @($upcoming | Where-Object { $_.held -or (& $vn $_.version) -gt $maxV })
        $result =[pscustomobject]@{ banners = $banners; reviews = $reviews; upcoming = @($upcoming); fetched = (Get-Date -Format "yyyy-MM-dd HH:mm") }
        $result | ConvertTo-Json -Depth 5 -Compress | Set-Content -LiteralPath $cacheFile -Encoding UTF8
        return $result
    } catch {
        Write-Host "Couldn't load the official banner list ($($_.Exception.Message)) - using the saved copy." -ForegroundColor DarkGray
        return $cached
    }
}

# Smaller copies of the tall portraits for the Collection cards. The originals are ~700px wide but shown at ~200px,
# and Chrome shrinks them with a cheap filter (jagged hair and outlines); a smooth Fant resample at 2x looks clean.
function Write-Thumbs([string]$outDir, $art) {
    Add-Type -AssemblyName PresentationCore, WindowsBase
    $dir = [IO.Path]::Combine($outDir, "icons", "thumb")
    New-Item -ItemType Directory -Force $dir | Out-Null
    $map = @{}; $W = 440
    foreach ($rel in @($art.Values | ForEach-Object { [string]$_ } | Where-Object { $_ } | Select-Object -Unique)) {
        $full = [IO.Path]::Combine($outDir, $rel.Replace('/', '\'))
        if (-not (Test-Path -LiteralPath $full)) { continue }
        $name = [IO.Path]::GetFileNameWithoutExtension($full) + ".png"
        $dest = [IO.Path]::Combine($dir, $name)
        if (-not (Test-Path -LiteralPath $dest)) {
            try {
                $src = New-Object Windows.Media.Imaging.BitmapImage
                $src.BeginInit(); $src.CacheOption = [Windows.Media.Imaging.BitmapCacheOption]::OnLoad; $src.UriSource = New-Object Uri($full); $src.EndInit()
                if ($src.PixelWidth -le $W * 1.2) { continue }   # already small enough
                $h = [int][Math]::Round($src.PixelHeight * $W / $src.PixelWidth)
                $dv = New-Object Windows.Media.DrawingVisual
                [Windows.Media.RenderOptions]::SetBitmapScalingMode($dv, [Windows.Media.BitmapScalingMode]::HighQuality)
                $dc = $dv.RenderOpen(); $dc.DrawImage($src, (New-Object Windows.Rect 0, 0, $W, $h)); $dc.Close()
                $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap $W, $h, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
                $rtb.Render($dv)
                $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
                $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
                $fs = [IO.File]::Create($dest); try { $enc.Save($fs) } finally { $fs.Close() }
            } catch { continue }
        }
        $map[$rel] = "icons/thumb/$name"
    }
    return $map
}

# ---------------------------------------------------------------- Sonata icons + pictures for the build card
# Sonata set icons come from the Wuthering Waves fandom wiki (MediaWiki API); refreshed once a week.
function Get-SonataIcons([string]$outDir, [switch]$CacheOnly) {
    $iconDir = [IO.Path]::Combine($outDir, "icons")
    $index = [IO.Path]::Combine($iconDir, "sonata.json")
    $map = @{}; $fresh = $false
    if (Test-Path -LiteralPath $index) {
        try {
            $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($p in $old.icons.PSObject.Properties) { $map[$p.Name] = $p.Value }
            $fresh = Test-Fresh ([string]$old.fetched)
        } catch { }
    }
    # Some sets' icons aren't in the wiki's icon category; their infobox image (saved by Get-SonataSets) fills the gap.
    $images = @{}
    $setsFile = [IO.Path]::Combine($outDir, "official", "sonata-sets.json")
    if (Test-Path -LiteralPath $setsFile) {
        try {
            $sj = Get-Content -LiteralPath $setsFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($sj.images) { foreach ($p in $sj.images.PSObject.Properties) { $images[$p.Name] = [string]$p.Value } }
        } catch { }
    }
    $lacking = @($images.Keys | Where-Object { $k = Get-NameKey $_; $k -and -not $map.ContainsKey($k) })
    if ($CacheOnly -or ($fresh -and -not $lacking.Count)) { return $map }
    try {
        New-Item -ItemType Directory -Force $iconDir | Out-Null
        if (-not $fresh) {
        $api = "https://wutheringwaves.fandom.com/api.php?action=query&generator=categorymembers&gcmtitle=Category:Sonata_Icons&gcmlimit=500&gcmtype=file&prop=imageinfo&iiprop=url&format=json"
        $j = Get-OfficialText $api | ConvertFrom-Json
        foreach ($pg in $j.query.pages.PSObject.Properties) {
            $p = $pg.Value
            $name = ([string]$p.title) -replace '^File:Icon ', '' -replace '\.\w+$', ''
            if ($name -eq 'Sun-sinking Eclipse') { $name = 'Havoc Eclipse' }   # the wiki files Havoc Eclipse's icon under this name
            $key = Get-NameKey $name
            if (-not $key -or -not $p.imageinfo) { continue }
            $file = "sonata-$key.png"
            $dest = [IO.Path]::Combine($iconDir, $file)
            if (-not (Test-Path -LiteralPath $dest)) {
                $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"
                $wc.DownloadFile([string]@($p.imageinfo)[0].url, $dest)
            }
            $map[$key] = "icons/$file"
        }
        }
        $lacking = @($images.Keys | Where-Object { $k = Get-NameKey $_; $k -and -not $map.ContainsKey($k) })
        foreach ($set in $lacking) {
            $img = $images[$set] -replace '^(File|Image):', ''
            $api = "https://wutheringwaves.fandom.com/api.php?action=query&titles=" + [uri]::EscapeDataString("File:$img") + "&prop=imageinfo&iiprop=url&format=json"
            $j = Get-OfficialText $api | ConvertFrom-Json
            foreach ($pg in $j.query.pages.PSObject.Properties) {
                if (-not $pg.Value.imageinfo) { continue }
                $key = Get-NameKey $set
                $file = "sonata-$key.png"
                $dest = [IO.Path]::Combine($iconDir, $file)
                if (-not (Test-Path -LiteralPath $dest)) {
                    $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"
                    $wc.DownloadFile([string]@($pg.Value.imageinfo)[0].url, $dest)
                }
                $map[$key] = "icons/$file"
            }
        }
        [pscustomobject]@{ icons = $map; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $index -Encoding UTF8
    } catch { Write-Host "Couldn't load Sonata icons ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray }
    return $map
}
# What each Sonata set does at 1/2/3/5 pieces, from the "Sonata Infobox" of every set page on the fandom wiki.
# Cached in official\sonata-sets.json as { sets: { name: { "2": text, "5": text } }, fetched }, refreshed weekly.
function Get-SonataSets([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "sonata-sets.json")
    $old = $null; $fetched = ""
    if (Test-Path -LiteralPath $index) { try { $j = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json; $old = $j.sets; $fetched = [string]$j.fetched; if (-not $j.images) { $fetched = "" } } catch { $old = $null } }
    if ($CacheOnly -or ($old -and (Test-Fresh $fetched))) { return $old }
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $api = "https://wutheringwaves.fandom.com/api.php?format=json&formatversion=2&action=query"
        $titles = @((Get-OfficialText "$api&list=embeddedin&eititle=Template:Sonata_Infobox&eilimit=500&einamespace=0" | ConvertFrom-Json).query.embeddedin | ForEach-Object { [string]$_.title })
        $sets = [ordered]@{}; $images = [ordered]@{}
        for ($i = 0; $i -lt $titles.Count; $i += 40) {
            $batch = ($titles[$i..([Math]::Min($i + 39, $titles.Count - 1))] | ForEach-Object { [uri]::EscapeDataString($_) }) -join '%7C'
            $pages = (Get-OfficialText "$api&prop=revisions&rvprop=content&rvslots=main&titles=$batch" | ConvertFrom-Json).query.pages
            foreach ($pg in $pages) {
                $t = [string]$pg.revisions[0].slots.main.content
                $fx = [ordered]@{}
                foreach ($m in [regex]::Matches($t, '(?m)^\|\s*(\d)pc\s*=\s*(.+)$')) {
                    $s = $m.Groups[2].Value
                    $s = [regex]::Replace($s, '\{\{Color\|([^|}]+)(\|[^}]*)?\}\}', '$1')     # {{Color|Havoc DMG|nobold=1}} -> Havoc DMG
                    $s = [regex]::Replace($s, '\[\[[^\]|]+\|([^\]]+)\]\]', '$1')              # [[Page|text]] -> text
                    $s = [regex]::Replace($s, '\[\[([^\]]+)\]\]', '$1')                       # [[Page]] -> Page
                    $s = [regex]::Replace($s, '\{\{[^}]*\}\}|<[^>]+>', '') -replace "'''?", '' -replace '\s+', ' '
                    $fx[$m.Groups[1].Value] = $s.Trim()
                }
                if ($fx.Count) { $sets[[string]$pg.title] = $fx }
                $img = [regex]::Match($t, '(?m)^\|\s*image\s*=\s*(.+)$').Groups[1].Value.Trim()
                if ($img) { $images[[string]$pg.title] = $img }   # for icons missing from the wiki's icon category
            }
        }
        if (-not $sets.Count) { throw "no sets found" }
        [pscustomobject]@{ sets = $sets; images = $images; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json).sets
    } catch {
        Write-Host "Couldn't load Sonata set effects ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray
        return $old
    }
}
# Every echo with its cost, the Sonata sets it can roll and its icon, read from the "Echo Infobox" of each
# "<name>/Echo" page on the fandom wiki. Refreshed once a week; icons are only downloaded once.
function Get-EchoList([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $iconDir = [IO.Path]::Combine($outDir, "icons")
    $index = [IO.Path]::Combine($dir, "echoes.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = @((Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json).echoes); $fetched = [string](Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json).fetched } catch { $old = $null } }
    if ($CacheOnly -or ($old -and (Test-Fresh $fetched))) { return $old }
    try {
        $api = "https://wutheringwaves.fandom.com/api.php?format=json&action=query"
        # echoes have an "X/Echo" page, except some newer ones (e.g. Reminiscence: Kronaclaw) whose main page is the echo
        $all = @((Get-OfficialText "$api&list=categorymembers&cmtitle=Category:Echoes&cmtype=page&cmlimit=500" | ConvertFrom-Json).query.categorymembers | ForEach-Object { [string]$_.title })
        $subs = @{}; $all | Where-Object { $_ -like '*/Echo' } | ForEach-Object { $subs[$_ -replace '/Echo$', ''] = 1 }
        $titles = @($all | Where-Object { $_ -like '*/Echo' -or ($_ -notlike '*/*' -and -not $subs.ContainsKey($_)) })
        $list = New-Object System.Collections.ArrayList
        for ($i = 0; $i -lt $titles.Count; $i += 40) {
            $batch = ($titles[$i..([Math]::Min($i + 39, $titles.Count - 1))] | ForEach-Object { [uri]::EscapeDataString($_) }) -join '%7C'
            $j = Get-OfficialText "$api&prop=revisions&rvprop=content&rvslots=main&titles=$batch" | ConvertFrom-Json
            foreach ($p in $j.query.pages.PSObject.Properties.Value) {
                if (-not $p.revisions) { continue }
                $t = [string]@($p.revisions)[0].slots.main.'*'
                $name = if ($t -match '\|\s*name\s*=\s*([^\r\n|]+)') { $Matches[1].Trim() } else { ([string]$p.title) -replace '/Echo$', '' }
                if ($t -notmatch '\{\{Echo Infobox' -or $t -notmatch '\|\s*cost\s*=\s*(\d)') { continue }   # skips items and NPCs in the category
                $cost = [int]$Matches[1]
                $sets = @([regex]::Matches($t, '\|\s*sonata_eff\d*\s*=\s*([^\r\n|]*)') | ForEach-Object { $_.Groups[1].Value -split ',' } |
                    ForEach-Object { $_.Trim() -replace '^Sun-sinking Eclipse$', 'Havoc Eclipse' } | Where-Object { $_ } | Select-Object -Unique)
                $img = if ($t -match '\|\s*image\s*=[ \t]*([^\r\n|<]+\.(png|webp|jpg))') { $Matches[1].Trim() }
                       elseif ($t -match '<gallery>\s*([^\r\n|]+\.(png|webp|jpg))') { $Matches[1].Trim() } else { "$name Icon.png" }
                [void]$list.Add([pscustomobject]@{ n = $name; c = $cost; s = $sets; img = $img; i = "" })
            }
        }
        if ($list.Count -lt 100) { throw "the wiki returned only $($list.Count) echoes" }
        # icon URLs, then the pictures themselves (only the ones not saved yet)
        New-Item -ItemType Directory -Force $iconDir, $dir | Out-Null
        $urls = @{}
        $files = @($list | ForEach-Object { "File:" + $_.img } | Select-Object -Unique)
        for ($i = 0; $i -lt $files.Count; $i += 40) {
            $batch = ($files[$i..([Math]::Min($i + 39, $files.Count - 1))] | ForEach-Object { [uri]::EscapeDataString($_) }) -join '%7C'
            $j = Get-OfficialText "$api&prop=imageinfo&iiprop=url&titles=$batch" | ConvertFrom-Json
            $norm = @{}; foreach ($n in @($j.query.normalized)) { if ($n) { $norm[[string]$n.to] = [string]$n.from } }
            foreach ($p in $j.query.pages.PSObject.Properties.Value) {
                if (-not $p.imageinfo) { continue }
                $u = [string]@($p.imageinfo)[0].url
                $urls[[string]$p.title] = $u
                if ($norm.ContainsKey([string]$p.title)) { $urls[$norm[[string]$p.title]] = $u }
            }
        }
        foreach ($e in $list) {
            $u = $urls["File:" + $e.img]
            if (-not $u) { continue }
            $file = "echo-" + (Get-NameKey $e.n) + ".png"
            $dest = [IO.Path]::Combine($iconDir, $file)
            try {
                if (-not (Test-Path -LiteralPath $dest)) { $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"; $wc.DownloadFile($u, $dest) }
                $e.i = "icons/$file"
            } catch { }
        }
        $out = @($list | Sort-Object n | Select-Object n, c, s, i)
        [pscustomobject]@{ echoes = $out; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return $out
    } catch { Write-Host "Couldn't load the echo list ($($_.Exception.Message)) - using the saved one." -ForegroundColor DarkGray; return $old }
}
# The wiki is a few days behind when a version comes out: echoes and Sonata sets it doesn't have yet come from encore.moe
# (read from the game files), so a new resonator's best set and echo are known on launch day. Only real echoes (ids
# 6000000-6000999): Phantom skins and test entries are left out. Kept like the wiki data (Test-Fresh). Returns the
# three lists with the missing entries added; the wiki's own entries always win.
function Add-EncoreEchoes([string]$outDir, $setFx, $echoes, $sonata, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official"); $iconDir = [IO.Path]::Combine($outDir, "icons")
    $index = [IO.Path]::Combine($dir, "encore-echoes.json")
    $enc = $null; if (Test-Path -LiteralPath $index) { try { $enc = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $known = @{}; foreach ($e in @($echoes)) { if ($e) { $known[[string]$e.n] = 1 } }
    $setNames = @{}; if ($setFx) { foreach ($pr in $setFx.PSObject.Properties) { $setNames[$pr.Name] = 1 } }
    $save = { param($u, $file) $dest = [IO.Path]::Combine($iconDir, $file)
        if (-not (Test-Path -LiteralPath $dest)) { $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"; $wc.DownloadFile($u, $dest) }
        return "icons/$file" }
    if (-not $CacheOnly -and -not ($enc -and (Test-Fresh ([string]$enc.fetched)))) {
        try {
            $base = "https://api-v2.encore.moe/api/en/echo"
            $all = @((Get-OfficialText $base | ConvertFrom-Json).Echo)
            if ($all.Count -lt 100) { throw "encore.moe returned only $($all.Count) echoes" }
            New-Item -ItemType Directory -Force $dir, $iconDir | Out-Null
            $costOf = @{ 0 = 1; 1 = 3; 2 = 4; 3 = 4 }
            $list = New-Object System.Collections.ArrayList; $sets = [ordered]@{}; $icons = [ordered]@{}
            foreach ($e in $all) {
                $n = [string]$e.Name; $id = [long]$e.Id
                if ($id -lt 6000000 -or $id -ge 6001000 -or [string]$e.Type -ne "Echo" -or $known.ContainsKey($n) -or -not $costOf.ContainsKey([int]$e.Rarity)) { continue }
                $fg = @($e.FetterGroups | Where-Object { $_ -and $_.Name }); if (-not $fg.Count) { continue }
                [void]$list.Add([pscustomobject]@{ n = $n; c = $costOf[[int]$e.Rarity]; s = @($fg | ForEach-Object { [string]$_.Name }); i = ""; u = ([string]$e.IconMiddle -replace '^https://api-v2\.encore\.moe/', 'https://s3-storage-api.encore.moe/') })
                foreach ($g in $fg) {
                    $gn = [string]$g.Name; if ($setNames.ContainsKey($gn) -or $sets.Contains($gn)) { continue }
                    # the list leaves the numbers out ("Fusion DMG + {0}"); an echo's own page has them filled in
                    try {
                        $d = (Get-OfficialText "$base/$id" | ConvertFrom-Json).FetterDetails.$gn
                        $fx = [ordered]@{}; $ks = @($d.EffectKeys); $ds = @($d.EffectDescriptions)
                        for ($k = 0; $k -lt [Math]::Min($ks.Count, $ds.Count); $k++) { $fx[[string]$ks[$k]] = [string]$ds[$k] }
                        if ($fx.Count) { $sets[$gn] = $fx }
                        if ($g.Icon) { $icons[(Get-NameKey $gn)] = & $save ([string]$g.Icon) ("sonata-" + (Get-NameKey $gn) + ".webp") }
                    } catch { }
                }
            }
            $enc = [pscustomobject]@{ echoes = @($list); sets = [pscustomobject]$sets; icons = [pscustomobject]$icons; fetched = (Get-Date -Format "yyyy-MM-dd") }
            $enc | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $index -Encoding UTF8
            $enc = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch { Write-Host "Couldn't load new echoes from encore.moe ($($_.Exception.Message))." -ForegroundColor DarkGray }
    }
    if (-not $enc) { return @{ setFx = $setFx; echoes = $echoes; sonata = $sonata } }
    # pictures come from encore.moe's storage server (its API server gets a new version's pictures later); one that
    # isn't there yet is tried again once a day (also as "..._0_UI.webp", like older echoes' names), until the wiki has the echo
    $today = Get-Date -Format "yyyy-MM-dd"
    if (-not $CacheOnly -and [string]$enc.tried -ne $today) {
        $got = $false; $enc | Add-Member tried $today -Force; $got = $true   # once a day
        foreach ($x in @($enc.echoes)) {
            if (-not $x -or $x.i -or -not $x.u -or $known.ContainsKey([string]$x.n)) { continue }
            foreach ($u in @([string]$x.u, ([string]$x.u -replace '_UI\.webp$', '_0_UI.webp'))) {
                try { $x.i = & $save $u ("echo-" + (Get-NameKey ([string]$x.n)) + ".webp"); $got = $true; break } catch { }
            }
        }
        if ($got) { $enc | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $index -Encoding UTF8 }
    }
    $outE = @(@($echoes) | Where-Object { $_ }) + @(@($enc.echoes) | Where-Object { $_ -and -not $known.ContainsKey([string]$_.n) } | Select-Object n, c, s, i)
    if (-not $setFx) { $setFx = [pscustomobject]@{} }
    if ($enc.sets) { foreach ($pr in $enc.sets.PSObject.Properties) { if (-not $setNames.ContainsKey($pr.Name)) { $setFx | Add-Member -NotePropertyName $pr.Name -NotePropertyValue $pr.Value -Force } } }
    if (-not $sonata) { $sonata = @{} }
    if ($enc.icons) { foreach ($pr in $enc.icons.PSObject.Properties) { if (-not $sonata[$pr.Name]) { $sonata[$pr.Name] = [string]$pr.Value } } }
    return @{ setFx = $setFx; echoes = @($outE | Sort-Object n); sonata = $sonata }
}
# Weapon type (Broadblade, Sword, Pistols, Gauntlets, Rectifier) of every weapon and resonator, from the fandom wiki's
# categories, so a build only offers weapons the character can equip. Refreshed once a week.
function Get-WeaponTypes([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "weapon-types.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly -or ($old -and (Test-Fresh ([string]$old.fetched)))) { return $old }
    try {
        $members = {
            param($cat)
            $api = "https://wutheringwaves.fandom.com/api.php?action=query&list=categorymembers&cmtype=page&cmlimit=500&format=json&cmtitle=Category:" + [uri]::EscapeDataString($cat)
            @((Get-OfficialText $api | ConvertFrom-Json).query.categorymembers | ForEach-Object { [string]$_.title })
        }
        $stars = @{}
        foreach ($s in 3, 4, 5) { foreach ($t in (& $members "$s-star Weapons")) { $stars[$t] = $s } }
        $weapons = [ordered]@{}; $res = [ordered]@{}
        $types = @(@("Broadblade", "Broadblades", "Broadblade Resonators"), @("Sword", "Swords", "Sword Resonators"), @("Pistols", "Pistols", "Pistol Resonators"),
                   @("Gauntlets", "Gauntlets", "Gauntlets Resonators"), @("Rectifier", "Rectifiers", "Rectifier Resonators"))
        foreach ($p in $types) {
            foreach ($t in (& $members $p[1])) { if ($stars.ContainsKey($t)) { $weapons[$t] = @($p[0], $stars[$t]) } }
            foreach ($t in (& $members $p[2])) { $k = Get-NameKey $t; if ($k) { $res[$k] = $p[0] } }
        }
        if ($weapons.Count -lt 50 -or $res.Count -lt 30) { throw "the wiki returned too few ($($weapons.Count) weapons, $($res.Count) resonators)" }
        $out = [pscustomobject]@{ weapons = $weapons; resonators = $res; fetched = (Get-Date -Format "yyyy-MM-dd") }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return $out
    } catch { Write-Host "Couldn't load weapon types ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# Each resonator's 8 once-only stat nodes on the skill tree (the small nodes above Normal Attack, Resonance Skill,
# Resonance Liberation and Intro Skill), from encore.moe's game data. Two stats per resonator: A sits on the Normal
# Attack and Intro Skill columns, B on Resonance Skill and Liberation; the lower node gives the small value, the upper
# one the big value. Also each resonator's Resonance Chain: six nodes, [name, effect], from the same game data.
# Cached in official\skill-trees.json as { trees: { key: [[label, stat, low, high] x2] }, chains: { key: [[name, text] x6] }, icons, fetched }.
# icons: key -> 11 x [game picture path, name]: Normal Attack, Resonance Skill, Forte Circuit, Liberation, Intro, Inherent 1 and 2, Outro, Tune Break,
# then the two stat nodes. cicons: key -> the six Resonance Chain pictures' paths. The pictures themselves are saved by Sync-ForteIcons.
function Get-SkillTrees([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "skill-trees.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly -or ($old -and $old.chains -and $old.icons -and $old.cicons -and $old.els -and (Test-Fresh ([string]$old.fetched)))) { return $old }
    try {
        $enc = "https://api-v2.encore.moe/api/en/character"
        $out = [ordered]@{}; $chains = [ordered]@{}; $icons = [ordered]@{}; $cicons = [ordered]@{}; $els = [ordered]@{}   # els: each one's element
        $cp = { param($u) if ([string]$u -match 'UIResources/Common/(.+?)(\.webp|\.png)?$') { $Matches[1] } else { "" } }
        foreach ($c in @((Get-OfficialText $enc | ConvertFrom-Json).roleList)) {
            $nm = ([string]$c.Name) -replace '^Rover:\s*(.+)$', 'Rover ($1)'
            $k = Get-NameKey $nm
            if (-not $k -or $out.Contains($k)) { continue }
            if ($c.Element -and $c.Element.Name -and -not $els.Contains($k)) { $els[$k] = [string]$c.Element.Name }
            try {
                $d = Get-OfficialText "$enc/$($c.Id)" | ConvertFrom-Json
                $rc = @($d.ResonantChain | Sort-Object { [int]$_.GroupIndex } | ForEach-Object {
                    , @((([string]$_.NodeName) -replace '\s+', ' ').Trim(), (([string]$_.AttributesDescription -replace '<[^>]+>', '') -replace '\s+', ' ').Trim()) })
                if ($rc.Count -eq 6 -and -not $chains.Contains($k)) { $chains[$k] = @($rc) }
                $ci = @($d.ResonantChain | Sort-Object { [int]$_.GroupIndex } | ForEach-Object { & $cp $_.NodeIcon })
                if ($ci.Count -eq 6 -and -not $cicons.Contains($k)) { $cicons[$k] = @($ci) }
                $nodes = @($d.SkillTree | ForEach-Object {
                    [pscustomobject]@{ id = [int]$_.Id; ic = [string]$_.PropertyNodeIcon; t = ([string]$_.PropertyNodeTitle -replace '\s*(\+|Up)\s*$', '' -replace 'Crit\.', 'Crit').Trim()
                                       v = [double]([regex]::Match([string]$_.PropertyNodeDescribe, '([\d.]+)%').Groups[1].Value) } })
                if ($nodes.Count -ne 8) { continue }
                $nodes = @($nodes | Sort-Object v, id)
                $lo = @($nodes[0..3] | Sort-Object id); $hi = @($nodes[4..7] | Sort-Object id)
                $pair = foreach ($i in 0, 1) {
                    $t = $lo[$i].t
                    $s = switch -regex ($t) { '^ATK' { 'atkP' } '^HP' { 'hpP' } '^DEF' { 'defP' } 'Crit Rate' { 'cr' } 'Crit DMG' { 'cd' }
                                             'Healing' { 'heal' } 'Energy' { 'er' } 'DMG Bonus' { 'elem' } default { '' } }
                    , @($t, $s, $lo[$i].v, $hi[$i].v)
                }
                $out[$k] = @($pair)
                $sk = @($d.Skills | Sort-Object { [int]$_.SkillId })
                $one = { param($t, $n) $s = @($sk | Where-Object { [string]$_.SkillType -eq $t }); if ($s.Count -gt $n) { , @((& $cp $s[$n].Icon), ((([string]$s[$n].SkillName) -replace '<[^>]+>', '') -replace '\s+', ' ').Trim()) } else { , @("", "") } }
                $icons[$k] = @((& $one 'Normal Attack' 0), (& $one 'Resonance Skill' 0), (& $one 'Forte Circuit' 0), (& $one 'Resonance Liberation' 0), (& $one 'Intro Skill' 0),
                    (& $one 'Inherent Skill' 0), (& $one 'Inherent Skill' 1), (& $one 'Outro Skill' 0), (& $one 'Tune Break' 0), @((& $cp $lo[0].ic), $lo[0].t), @((& $cp $lo[1].ic), $lo[1].t))
            } catch { }
            Start-Sleep -Milliseconds 150
        }
        if ($out.Count -lt 30) { throw "only $($out.Count) resonators came back" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        [pscustomobject]@{ trees = $out; chains = $chains; icons = $icons; cicons = $cicons; els = $els; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load skill trees ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# The skill tree pictures (skills, inherent skills, stat nodes) and the Resonance Chain ones from the game files on encore.moe, saved once to official\forte
function Sync-ForteIcons([string]$outDir, $trees) {
    if (-not $trees -or -not $trees.icons) { return }
    $dir = [IO.Path]::Combine($outDir, "official", "forte")
    $file = { param($p) [IO.Path]::Combine($dir, [IO.Path]::GetFileName($p) + ".png") }
    $paths = @($trees.icons.PSObject.Properties | ForEach-Object { @($_.Value) | ForEach-Object { [string]$_[0] } })
    if ($trees.cicons) { $paths += @($trees.cicons.PSObject.Properties | ForEach-Object { @($_.Value) | ForEach-Object { [string]$_ } }) }
    $paths = @($paths | Where-Object { $_ } | Select-Object -Unique)
    $todo = @($paths | Where-Object { -not (Test-Path -LiteralPath (& $file $_)) })
    if (-not $todo.Count) { return }
    New-Item -ItemType Directory -Force $dir | Out-Null
    Set-Status "loading" "Downloading skill and chain icons, just this once..."
    # eight at a time: one after the other, a few hundred small pictures take minutes. encore.moe has moved to WebP
    # (newer resonators have no PNG): a WebP is saved under the same .png name, which browsers read by its contents.
    $root = "https://s3-storage-api.encore.moe/resource/Data/Game/Aki/UI/UIResources/Common/"
    [Net.ServicePointManager]::FindServicePoint([Uri]$root).ConnectionLimit = 8
    foreach ($ext in ".png", ".webp") {
        $todo = @($todo | Where-Object { -not (Test-Path -LiteralPath (& $file $_)) }); if (-not $todo.Count) { break }
        for ($i = 0; $i -lt $todo.Count; $i += 8) {
            $jobs = @($todo[$i..([Math]::Min($i + 7, $todo.Count - 1))] | ForEach-Object {
                $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"
                [pscustomobject]@{ p = $_; wc = $wc; t = $wc.DownloadDataTaskAsync($root + $_ + $ext) } })
            try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($jobs | ForEach-Object { $_.t }), 30000) } catch { }
            foreach ($j in $jobs) {
                try { if ($j.t.Status -eq "RanToCompletion") { $b = $j.t.Result
                    $ok = $b.Length -gt 12 -and ($b[0] -eq 0x89 -or ($b[0] -eq 0x52 -and $b[1] -eq 0x49 -and $b[8] -eq 0x57 -and $b[9] -eq 0x45))   # PNG or RIFF....WE(BP)
                    if ($ok) { [IO.File]::WriteAllBytes((& $file $j.p), $b) } } else { $j.wc.CancelAsync() } } catch { }
                $j.wc.Dispose()
            }
        }
    }
}
# The redemption codes that work right now, from game8's Redeem Codes List: each code with its rewards. Livestream codes
# only last a few days, so the list is checked once a day. Cached in official\codes.json as { codes: [{ c, r: [[item, n]], ast }], fetched }.
function Get-RedeemCodes([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "codes.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly -or ($old -and [string]$old.fetched -ge (Get-Date).ToString("yyyy-MM-dd"))) { return $old }
    try {
        $html = Get-OfficialText "https://game8.co/games/Wuthering-Waves/archives/453149"
        $a = $html.IndexOf("id='hl_1'"); $b = $html.IndexOf("id='hl_2'", [Math]::Max(0, $a))
        if ($a -lt 0 -or $b -lt 0) { throw "the active codes section wasn't found" }
        $sec = $html.Substring($a, $b - $a)
        $codes = @()
        $parts = [regex]::Split($sec, "(?=<input[^>]*a-clipboard__textInput)")
        foreach ($p in $parts) {
            $m = [regex]::Match($p, "a-clipboard__textInput'?`"?[^>]*value='([^']+)'")
            if (-not $m.Success) { continue }
            $p = $p -replace '(?s)</td>.*$', ''
            $r = @(); $ast = 0
            foreach ($x in [regex]::Matches($p, "(?s)alt='([^']+)'[^>]*>\s*[^<]*</a>.*?<b class='a-bold'>\s*x?([\d,]+)\s*</b>")) {
                $item = ($x.Groups[1].Value -replace '^Wuthering Waves-\s*', '' -replace '\s*Icon$', '').Trim()
                $n = [int]($x.Groups[2].Value -replace ',', '')
                $r += , @($item, $n)
                if ($item -match '^Astrite$') { $ast += $n }
            }
            $codes += [pscustomobject]@{ c = $m.Groups[1].Value.Trim().ToUpper(); r = $r; ast = $ast }
        }
        if (-not $codes.Count) { throw "no codes found" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        [pscustomobject]@{ codes = $codes; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load redemption codes ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# The newest release of this app on GitHub ($UpdateRepo). Cached in official\update.json, checked twice a day.
function Get-UpdateInfo([string]$outDir, [switch]$CacheOnly) {
    if (-not $UpdateRepo) { return $null }
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "update.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($old -and [string]$old.repo -ne $UpdateRepo) { $old = $null }
    $fresh = $false
    if ($old) { try { $fresh = ((Get-Date) - [datetime][string]$old.checked).TotalHours -lt 12 } catch { } }
    if ($CacheOnly -or $fresh) { return $old }
    try {
        $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$UpdateRepo/releases/latest" -UseBasicParsing -TimeoutSec 15 -Headers @{ "User-Agent" = "WuWa-Companion"; "Accept" = "application/vnd.github+json" }
        $zip = @($r.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1)
        $notes = [string]$r.body; if ($notes.Length -gt 3000) { $notes = $notes.Substring(0, 3000) + "..." }
        $pub = [string]$r.published_at; if ($pub.Length -ge 10) { $pub = $pub.Substring(0, 10) }
        $o = [pscustomobject]@{ repo = $UpdateRepo; tag = [string]$r.tag_name; name = [string]$r.name; url = [string]$r.html_url
            zip = $(if ($zip.Count) { [string]$zip[0].browser_download_url } else { [string]$r.zipball_url }); published = $pub; notes = $notes
            checked = (Get-Date -Format "yyyy-MM-dd HH:mm") }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $o | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $index -Encoding UTF8
        return $o
    } catch { Write-Host "Couldn't check for updates ($($_.Exception.Message))." -ForegroundColor DarkGray; return $old }
}
# The page's "Update now" button is a wuwacompanion: link, and its "Save to PC" button a wuwasave: link (it starts the
# save helper when the app wasn't opened with run-wuwa.bat). Registered for the current Windows user only (no admin
# needed). Nothing from the link itself is passed on. Re-done if the folder moves.
function Register-PageLink([string]$scheme, [string]$title, [string]$runArgs, [string]$window) {
    try {
        $root = "HKCU:\Software\Classes\$scheme"
        $cmd = '"' + [IO.Path]::Combine($PSHOME, "powershell.exe") + '" -NoProfile -ExecutionPolicy Bypass -WindowStyle ' + $window + ' -File "' + [IO.Path]::Combine($ScriptDir, "wuwa-pulls.ps1") + '" ' + $runArgs
        $cur = (Get-ItemProperty -LiteralPath "$root\shell\open\command" -ErrorAction SilentlyContinue).'(default)'
        if ($cur -eq $cmd) { return }
        New-Item -Path "$root\shell\open\command" -Force | Out-Null
        Set-Item -LiteralPath $root -Value "URL:$title"
        New-ItemProperty -LiteralPath $root -Name "URL Protocol" -Value "" -Force | Out-Null
        Set-Item -LiteralPath "$root\shell\open\command" -Value $cmd
    } catch { Write-Host "Couldn't set up the page's $title button ($($_.Exception.Message))." -ForegroundColor DarkGray }
}
function Register-UpdateLink {
    if ($UpdateRepo) { Register-PageLink "wuwacompanion" "WuWa Companion update" "-Update -FromPage" "Minimized" }
    Register-PageLink "wuwasave" "WuWa Companion saving" "-Serve" "Hidden"
}
# "1.10.0" is newer than "v1.9.2"
function Test-NewerVersion([string]$a, [string]$b) {
    $pa = @([regex]::Matches($a, '\d+') | ForEach-Object { [int]$_.Value }); $pb = @([regex]::Matches($b, '\d+') | ForEach-Object { [int]$_.Value })
    for ($i = 0; $i -lt [Math]::Max($pa.Count, $pb.Count); $i++) {
        $x = $(if ($i -lt $pa.Count) { $pa[$i] } else { 0 }); $y = $(if ($i -lt $pb.Count) { $pb[$i] } else { 0 })
        if ($x -ne $y) { return $x -gt $y }
    }
    return $false
}
# Downloads the newest release and puts its files next to this script. wuwa-data (pulls, builds, settings) is never touched;
# the files being replaced are kept in wuwa-data\old-versions\<version> first.
function Update-App {
    if (-not $UpdateRepo) { Write-Host "Updates aren't set up in this copy (no GitHub repository given)." -ForegroundColor Yellow; return }
    Write-Host "Checking for a new version..." -ForegroundColor Cyan
    $u = Get-UpdateInfo $OutDir
    if (-not $u -or -not $u.tag) { throw "couldn't get the newest version from GitHub (no internet, or no release published yet)" }
    if (-not (Test-NewerVersion $u.tag $AppVersion)) { Write-Host "You already have the newest version ($AppVersion)." -ForegroundColor Green; return $false }
    Write-Host "Updating $AppVersion -> $($u.tag)..." -ForegroundColor Cyan
    $tmp = [IO.Path]::Combine([IO.Path]::GetTempPath(), "wuwa-update-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        $zipFile = [IO.Path]::Combine($tmp, "update.zip")
        Invoke-WebRequest -Uri $u.zip -OutFile $zipFile -UseBasicParsing -TimeoutSec 180 -Headers @{ "User-Agent" = "WuWa-Companion" }
        $ex = [IO.Path]::Combine($tmp, "x")
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zipFile, $ex)
        $ps = Get-ChildItem -LiteralPath $ex -Recurse -File -Filter "wuwa-pulls.ps1" | Select-Object -First 1
        if (-not $ps) { throw "the download doesn't contain wuwa-pulls.ps1" }
        $keep = [IO.Path]::Combine([IO.Path]::Combine($OutDir, "old-versions"), $AppVersion)
        New-Item -ItemType Directory -Force $keep | Out-Null
        foreach ($item in @(Get-ChildItem -LiteralPath $ps.DirectoryName)) {
            if ($item.Name -eq "wuwa-data" -or $item.Name -like ".git*") { continue }
            $dest = [IO.Path]::Combine($ScriptDir, $item.Name)
            if (Test-Path -LiteralPath $dest) { Copy-Item -LiteralPath $dest -Destination $keep -Recurse -Force }
            Copy-Item -LiteralPath $item.FullName -Destination $ScriptDir -Recurse -Force
            Write-Host "  updated $($item.Name)" -ForegroundColor DarkGray
        }
        Write-Host ""
        Write-Host "Updated to $($u.tag). Your pulls, builds and settings in wuwa-data were kept." -ForegroundColor Green
        Write-Host "Run run-wuwa.bat as usual to open the new version." -ForegroundColor Green
        return $true
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
# Every weapon's Lv 90 stats and passive, from the fandom wiki. Base ATK and the 2nd stat come from the data module
# behind each page's "Ascensions and Stats" table (Lv 1 values; Lv 90 = x12.5 and x4.5, as that module computes them).
# The passive text and its R1-R5 numbers come from each page's Weapon Infobox. Cached in official\weapon-stats.json
# as { weapons: { name: { q, atk, st, sv, fx, v: [[r1..r5 of var1], ...] } }, fetched }, refreshed weekly.
function Get-WeaponStats([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "weapon-stats.json")
    $old = $null; $fetched = ""
    if (Test-Path -LiteralPath $index) { try { $j = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json; $old = $j.weapons; $fetched = [string]$j.fetched; if ([int]$j.enc -lt 3) { $fetched = "" } } catch { $old = $null } }
    if ($CacheOnly -or ($old -and (Test-Fresh $fetched))) { return $old }
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $api = "https://wutheringwaves.fandom.com/api.php?format=json&formatversion=2&action=query&prop=revisions&rvprop=content&rvslots=main&titles="
        $mod = [string](Get-OfficialText ($api + [uri]::EscapeDataString("Module:Weapon Ascensions and Stats/data")) | ConvertFrom-Json).query.pages[0].revisions[0].slots.main.content
        $out = [ordered]@{}
        $re = "\['([^']+)'\]\s*=\s*\{(.*?)\n\s*\},"
        foreach ($m in [regex]::Matches($mod, $re, 'Singleline')) {
            $body = $m.Groups[2].Value
            $q = [regex]::Match($body, "\['rarity'\]\s*=\s*(\d)").Groups[1].Value
            $a = [regex]::Match($body, "\['base_atk'\]\s*=\s*([\d.]+)").Groups[1].Value
            $st = [regex]::Match($body, "\['2nd_stat_type'\]\s*=\s*'([^']*)'").Groups[1].Value
            $sv = [regex]::Match($body, "\['2nd_stat'\]\s*=\s*([\d.]+)").Groups[1].Value
            if (-not $q -or -not $a) { continue }
            $out[$m.Groups[1].Value] = [ordered]@{ q = [int]$q; atk = [Math]::Floor([double]$a * 12.5); st = $st
                sv = $(if ($sv) { [Math]::Floor([double]$sv * 4.5 * 10) / 10 } else { 0 }); fx = ""; v = @() }
        }
        if ($out.Count -lt 50) { throw "the wiki returned only $($out.Count) weapons" }
        # the wiki's stats table lags behind new weapons (e.g. Firstlight's Herald): take those from encore.moe's game data
        try {
            $enc = "https://api-v2.encore.moe/api/en/weapon"
            foreach ($w in @((Get-OfficialText $enc | ConvertFrom-Json).weapons)) {
                if ($out.Contains([string]$w.Name) -or [int]$w.QualityId -lt 3) { continue }
                try {
                    $d = Get-OfficialText "$enc/$($w.Id)" | ConvertFrom-Json
                    $p = @($d.Properties); if ($p.Count -lt 2) { continue }
                    $a = [double](($p[0].GrowthValues | Select-Object -Last 1).Value -replace '[^\d.]', '')
                    $sv = [double](($p[1].GrowthValues | Select-Object -Last 1).Value -replace '[^\d.]', '')
                    $cnt = [ref]0
                    $fx = [regex]::Replace([string]$d.Desc, '<span[^>]*>[^<]*</span>', { param($m) $cnt.Value++; "(var$($cnt.Value))" + $(if ($m.Value -match '%') { '%' } else { '' }) })
                    $fx = ($fx -replace '<[^>]+>', '' -replace '\s+', ' ').Trim()
                    $vars = @(@($d.DescParams) | ForEach-Object { , @($_.ArrayString | ForEach-Object { $_ -replace '%', '' }) })
                    $out[[string]$w.Name] = [ordered]@{ q = [int]$w.QualityId; atk = [Math]::Floor($a); st = [string]$p[1].Name
                        sv = [Math]::Floor($sv * 10) / 10; fx = $fx; v = $vars }
                } catch { }
            }
        } catch { }
        $names = @($out.Keys)
        for ($i = 0; $i -lt $names.Count; $i += 40) {
            $batch = ($names[$i..([Math]::Min($i + 39, $names.Count - 1))] | ForEach-Object { [uri]::EscapeDataString($_) }) -join '%7C'
            $pages = (Get-OfficialText ($api + $batch) | ConvertFrom-Json).query.pages
            foreach ($pg in $pages) {
                if (-not $pg.revisions -or -not $out.Contains([string]$pg.title)) { continue }
                $t = [string]$pg.revisions[0].slots.main.content
                $fx = [regex]::Match($t, '(?m)^\|\s*effect\s*=\s*(.+)$').Groups[1].Value.Trim()
                $fx = [regex]::Replace($fx, '(?i)\{\{Color\|([^|}]+)(\|[^}]*)?\}\}', '$1')
                $fx = [regex]::Replace($fx, '\[\[[^\]|]+\|([^\]]+)\]\]', '$1')
                $fx = [regex]::Replace($fx, '\[\[([^\]]+)\]\]', '$1')
                $fx = [regex]::Replace($fx, '\{\{[^}]*\}\}|<[^>]+>', ' ') -replace "'''?", '' -replace '\s+', ' '
                $vars = @()
                for ($n = 1; $n -le 9; $n++) {
                    $r = @(1..5 | ForEach-Object { [regex]::Match($t, "(?m)^\|\s*eff_rank$($_)_var$n\s*=\s*(.+)$").Groups[1].Value.Trim() })
                    if (-not $r[0]) { break }
                    $vars += , $r
                }
                if ($fx.Trim()) { $out[[string]$pg.title].fx = $fx.Trim(); $out[[string]$pg.title].v = $vars }
                # whose signature weapon it is ("|resonator = Suisui")
                $out[[string]$pg.title].r = [regex]::Match($t, '(?m)^\|\s*resonator\s*=\s*([^|{}\r\n]+)$').Groups[1].Value.Trim()
            }
        }
        [pscustomobject]@{ weapons = $out; fetched = (Get-Date -Format "yyyy-MM-dd"); enc = 3 } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json).weapons
    } catch { Write-Host "Couldn't load weapon stats ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# game8.co's Wuthering Waves guides (the user's source for builds): the character tier list, and from each character's
# build page their teams (members, roles, echo sets, stand-ins), the substat tuning priority and the weapon ranking.
# Cached in official\game8.json, refreshed weekly. One page every ~0.4s, so a refresh takes about half a minute.
function ConvertTo-G8Text([string]$html) {
    $t = [regex]::Replace($html, '(?s)<script.*?</script>|<style.*?</style>', ' ')
    $t = [regex]::Replace($t, '<img[^>]*?alt="([^"]*?) Icon"[^>]*>', ' [[$1]] ')
    $t = [regex]::Replace($t, '<[^>]+>', ' ')
    $t = [Net.WebUtility]::HtmlDecode($t) -replace [char]0xA0, ' '
    return ([regex]::Replace($t, '\s+', ' '))
}
function Read-G8Character([string]$text, [string[]]$names, [string[]]$weapons, [string[]]$sets, [string[]]$echoes) {
    $alt = ($names | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_) }) -join '|'
    $out = [ordered]@{ teams = @(); subs = @(); wpn = @(); er = 0; mains = @(); base = @(); skills = [ordered]@{} }
    # the guide itself ends where the team tables start (those mention other resonators' goals, e.g. Brant's 250% ER)
    $own = $text; $ti = $text.IndexOf(" Character / Role Echo Set "); if ($ti -gt 0) { $own = $text.Substring(0, $ti) }
    # Energy Regen goal, from the first mention: "aim for 115-120% Energy Regen", "250% ER", "Energy Regen 120-125%" -> the upper value
    $best = $null; $bestV = 0
    foreach ($re in @('(\d{3})(?:\s*%?\s*(?:-|to|~)\s*(\d{3}))?\s*%\s*(?:Energy Regen|ER)\b', '\bEnergy Regen\s+(\d{3})(?:\s*%?\s*(?:-|to|~)\s*(\d{3}))?\s*%')) {
        foreach ($m in [regex]::Matches($own, $re)) {
            $v = [double]$(if ($m.Groups[2].Success) { $m.Groups[2].Value } else { $m.Groups[1].Value })
            if ($v -le 100 -or $v -gt 400) { continue }   # 100% is everyone's base value
            if (-not $best -or $m.Index -lt $best.Index) { $best = $m; $bestV = $v }
        }
    }
    if ($best) { $out.er = $bestV }
    # stat goals: "Max HP 48,000 - 50,000 or better", "Crit DMG 250% to 270% or better" and "Aim for 70:270 Crit Ratio" -> the upper value
    $out.goals = [ordered]@{}
    $gk = @{ "max hp" = "hp"; "hp" = "hp"; "max atk" = "atk"; "atk" = "atk"; "def" = "def"; "crit rate" = "cr"; "crit dmg" = "cd"; "energy regen" = "er" }
    foreach ($m in [regex]::Matches($own, '(?i)\b(Max HP|HP|Max ATK|ATK|DEF|Crit\.? Rate|Crit\.? DMG|Energy Regen)\s+([\d,]+)\s*%?\s*(?:(?:-|to|~)\s*([\d,]+)\s*%?\s*)?or (?:better|higher|more)\b')) {
        $k = $gk[($m.Groups[1].Value.ToLower() -replace '\.', '')]
        $v = [double]((@($m.Groups[3].Value, $m.Groups[2].Value) | Where-Object { $_ } | Select-Object -First 1) -replace ',', '')
        if ($k -and $v -gt 0 -and -not $out.goals.Contains($k)) { $out.goals[$k] = $v }
    }
    $cm = [regex]::Match($own, '(?i)\b(\d{2,3})\s*(?:-|:|/)\s*(\d{3})\s*Crit\.? Ratio')
    if ($cm.Success -and [int]$cm.Groups[1].Value -le 100 -and [int]$cm.Groups[2].Value -ge 150) {
        if (-not $out.goals.Contains("cr")) { $out.goals.cr = [double]$cm.Groups[1].Value }
        if (-not $out.goals.Contains("cd")) { $out.goals.cd = [double]$cm.Groups[2].Value }
    }
    if ($out.goals.Contains("er")) { if (-not $out.er) { $out.er = $out.goals.er }; $out.goals.Remove("er") }
    # main stats: "Echo Main Stats Priority 4 COST 3 COST 1 COST Crit Rate or Crit DMG Electro DMG and ATK ATK% Echo Substats ..."
    # -> one group per cost (4, 3, 1); "or" / "and" / "&" join options of the same cost, "-" is no advice
    $i = $own.IndexOf("Echo Main Stats Priority")
    if ($i -ge 0) {
        $a = $own.IndexOf("1 COST", $i); $z = $own.IndexOf("Echo Substats", $i)
        if ($a -gt 0 -and $z -gt $a) {
            $seg = $own.Substring($a + 6, $z - $a - 6)
            $tok = '(?i)(crit\.? rate|crit\.? dmg|healing bonus|energy regen|(?:glacio|fusion|electro|aero|spectro|havoc) dmg|atk\s?%?|hp\s?%?|def\s?%?|(?<=\s|^)-(?=\s|$))|\b(?:or|and)\b|&'
            $groups = @(); $cur = $null; $join = $false
            foreach ($m in [regex]::Matches($seg, $tok)) {
                if (-not $m.Groups[1].Success) { $join = $true; continue }
                $x = $m.Groups[1].Value.ToLower() -replace '\s', ''
                $k = switch -regex ($x) { '^crit\.?rate' { 'cr'; break } '^crit\.?dmg' { 'cd'; break } '^healing' { 'heal'; break } '^energy' { 'er'; break } 'dmg$' { 'el'; break } '^atk' { 'atkP'; break } '^hp' { 'hpP'; break } '^def' { 'defP'; break } default { '' } }
                if ($join -and $null -ne $cur) { $cur += $k } else { if ($null -ne $cur) { $groups += , @($cur | Where-Object { $_ }) }; $cur = @($k) }
                $join = $false
            }
            if ($null -ne $cur) { $groups += , @($cur | Where-Object { $_ }) }
            if ($groups.Count -eq 3) { $out.mains = $groups }
        }
    }
    # substat tuning priority: "1. CRIT Rate *** 2. CRIT DMG *** 3. Resonance Skill DMG **"
    $i = $text.IndexOf("Echo Substats Tuning Priority")
    if ($i -ge 0) {
        $seg = $text.Substring($i, [Math]::Min(500, $text.Length - $i))
        foreach ($m in [regex]::Matches($seg, '\d\.\s+([A-Za-z%. ]+?)\s*(' + [char]0x2605 + '+)')) { $out.subs += , @($m.Groups[1].Value.Trim(), $m.Groups[2].Value.Length) }
    }
    # weapon ranking: "<Name> Ranked Weapon Skill 1 The Last Dance Silent Eulogy ... 2 Phasic Homogenizer ..."
    $i = $text.IndexOf("Ranked Weapon")
    if ($i -ge 0 -and $weapons.Count) {
        $seg = $text.Substring($i, [Math]::Min(6000, $text.Length - $i))
        $wre = ($weapons | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $n = 1
        foreach ($m in [regex]::Matches($seg, '\b(\d{1,2}) (' + $wre + ') ')) {
            if ([int]$m.Groups[1].Value -ne $n) { if ($n -gt 1) { break } else { continue } }
            $out.wpn += $m.Groups[2].Value; $n++
        }
    }
    # newer guides have no ranked list, only the build box: "Best Weapon Blooming Jadehaven Alt. Weapons Lethean Elegy Stringmaster ... Sonata Effect"
    $i = $text.IndexOf("Best Weapon ")
    if (-not $out.wpn.Count -and $i -ge 0 -and $weapons.Count) {
        $e = $text.IndexOf("Sonata Effect", $i); if ($e -lt 0 -or $e - $i -gt 400) { $e = [Math]::Min($text.Length, $i + 400) }
        $wre = ($weapons | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_) }) -join '|'
        foreach ($m in [regex]::Matches($text.Substring($i, $e - $i), "(?<![\w'])($wre)(?![\w'])")) { if ($out.wpn -notcontains $m.Groups[1].Value) { $out.wpn += $m.Groups[1].Value } }
    }
    # their ratings on the guide: "Rankings Overall Role Endgame [[SS Rank]] Main DPS: [[SS Rank]] Sub-DPS: [[S Rank]] ToA: ..."
    $out.roles = [ordered]@{}
    $i = $text.IndexOf("Rankings Overall Role")
    if ($i -ge 0) {
        $seg = $text.Substring($i, [Math]::Min(400, $text.Length - $i))
        $o = [regex]::Match($seg, '^Rankings Overall Role Endgame \[\[(SS|S\+|S|A|B|C) Rank\]\]'); if ($o.Success) { $out.roles.all = $o.Groups[1].Value }
        foreach ($m in [regex]::Matches($seg, '(Main DPS|Sub-DPS|Support|Healer): \[\[(SS|S\+|S|A|B|C) Rank\]\]')) { $out.roles[$m.Groups[1].Value] = $m.Groups[2].Value }
    }
    # their Resonance Chain ratings: "Recommended Sequence Nodes Why We Recommend It S1 (stars) - Okay <why> S2 ..."
    $out.seq = @()
    $i = $text.IndexOf("Recommended Sequence Nodes")
    if ($i -ge 0) {
        $e = $text.IndexOf("All Sequence Node Effects", $i); if ($e -lt 0) { $e = [Math]::Min($text.Length, $i + 6000) }
        $seg = $text.Substring($i, $e - $i)
        $st = "[" + [char]0x2605 + [char]0x2606 + "]{4,5}"   # 4: a typo on some guides (Anna's S5 "two filled, two empty")
        $rows = @([regex]::Matches($seg, "S([1-6]) ($st) ?- "))   # " ?": some guides drop the space before the dash (Shorekeeper's S4, Rover (Aero)'s S6)
        for ($r = 0; $r -lt $rows.Count; $r++) {
            $a = $rows[$r].Index + $rows[$r].Length; $b = $(if ($r + 1 -lt $rows.Count) { $rows[$r + 1].Index } else { $seg.Length })
            $body = $seg.Substring($a, $b - $a).Trim()
            $lbl = [regex]::Match($body, '^(Must[- ]Have|Amazing|Excellent|Great|Good|Decent|Okay|Average|Mediocre|Poor|Bad|Weak|Useless)')
            $label = $(if ($lbl.Success) { $lbl.Groups[1].Value } else { ($body -split ' ')[0] })
            $why = $body.Substring([Math]::Min($body.Length, $label.Length)).Trim()
            $stars = ($rows[$r].Groups[2].Value.ToCharArray() | Where-Object { $_ -eq [char]0x2605 }).Count
            $out.seq += , @([int]$rows[$r].Groups[1].Value, $stars, $label, $why)
        }
    }
    # recommended Sonata sets, best first: "Dream of the Lost (3-pc) Havoc Eclipse (2-pc) *** - Best ... Recommended Main Echo: Nightmare: Hecate"
    $out.sets = @()
    $i = $text.IndexOf("Best Sonata Effects")
    if ($i -ge 0 -and $sets.Count) {
        $e = $text.IndexOf("List of All Echoes", $i); if ($e -lt 0) { $e = [Math]::Min($text.Length, $i + 8000) }
        $seg = $text.Substring($i, $e - $i)
        $sre = ($sets | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $ere = ($echoes | Sort-Object { -$_.Length } | ForEach-Object { [regex]::Escape($_) }) -join '|'
        $star = [string][char]0x2605; $hollow = [string][char]0x2606
        foreach ($m in [regex]::Matches($seg, "((?:(?:$sre) \(\d-pc\)\s*)+)($star[$star$hollow]*)")) {
            $pcs = @([regex]::Matches($m.Groups[1].Value, "($sre) \((\d)-pc\)") | ForEach-Object { , @($_.Groups[1].Value, [int]$_.Groups[2].Value) })
            $rest = $seg.Substring($m.Index + $m.Length)
            $nextSet = [regex]::Match($rest, "(?:$sre) \(\d-pc\)"); if ($nextSet.Success) { $rest = $rest.Substring(0, $nextSet.Index) }
            $main = $(if ($ere) { [regex]::Match($rest, "Recommended Main Echo: ($ere)").Groups[1].Value } else { "" })
            $out.sets += [ordered]@{ p = $pcs; r = ($m.Groups[2].Value -replace $hollow, '').Length; e = $main }
        }
    }
    # teams: every "<Team name> Character / Role Echo Set" table
    $mk = " Character / Role Echo Set "
    $starts = @(); $p = $text.IndexOf($mk)
    while ($p -ge 0) { $starts += $p; $p = $text.IndexOf($mk, $p + 1) }
    for ($s = 0; $s -lt $starts.Count; $s++) {
        $i = $starts[$s]; $next = $(if ($s + 1 -lt $starts.Count) { $starts[$s + 1] } else { [Math]::Min($text.Length, $i + 9000) })
        # the team's name is the words just before its table, after the previous sentence ("... are left. Hsin F2P Team")
        $name = $text.Substring([Math]::Max(0, $i - 120), [Math]::Min(120, $i))
        $cut = [regex]::Matches($name, '(?:[.!?]|\b\d+|' + [char]0x25B2 + ') ')
        if ($cut.Count) { $last = $cut[$cut.Count - 1]; $name = $name.Substring($last.Index + $last.Length) }
        $name = $name -replace '^.*\bBest Teams? ', '' -replace '^Teams? ', ''
        if ($name.Split(' ').Count -gt 7) { $name = ($name.Split(' ') | Select-Object -Last 6) -join ' ' }
        $blk = $text.Substring($i + $mk.Length, [Math]::Max(0, $next - $i - $mk.Length))
        $oi = $blk.IndexOf("Other Recommended Characters")
        $head = $blk.Substring(0, [Math]::Min($blk.Length, $(if ($oi -ge 0) { [Math]::Min($oi, 1500) } else { 1500 })))
        $mem = @(); $cur = $null
        foreach ($m in [regex]::Matches($head, "([A-Z*][\w'.:&\- ]*?(?: \([A-Za-z]+\))?) \(([^)]+)\)")) {
            $n = $m.Groups[1].Value -replace '^\*\s*', ''; $r = $m.Groups[2].Value
            if ($r -match '\d-pc') { if ($cur) { $cur.s += "$($n.Trim()) $r" }; continue }
            $nm = [regex]::Match($n.Trim(), "($alt)$")
            if ($nm.Success -and $mem.Count -lt 3) { $cur = [ordered]@{ c = $nm.Groups[1].Value; r = $r; s = @() }; $mem += $cur }
        }
        $alts = @()
        if ($oi -ge 0) {
            $seg = $blk.Substring($oi, [Math]::Min(4000, $blk.Length - $oi))
            foreach ($m in [regex]::Matches($seg, "($alt) (Main DPS|Sub-DPS|Support|Healer|DPS)[A-Za-z\- ]*? Replacement")) { $alts += , @($m.Groups[1].Value, $m.Groups[2].Value) }
        }
        if ($mem.Count -eq 3) { $out.teams += [ordered]@{ n = $name.Trim(); m = $mem; alt = $alts } }
    }
    # Lv 90 base stats: "Stats Lv. 1 Lv. 90 HP 831 10,387 ATK 37 462 DEF 90 1,099" or "Stats Lv. 90 HP 10300 ATK 462 DEF 1112"
    $b = [regex]::Match($text, 'Stats Lv\. (?:1 Lv\. )?90 HP (?:[\d,]+ )?([\d,]+) ATK (?:[\d,]+ )?([\d,]+) DEF (?:[\d,]+ )?([\d,]+)')
    if ($b.Success) { $out.base = @(1..3 | ForEach-Object { [int]($b.Groups[$_].Value -replace ',', '') }) }
    # skill levelling priority: "Skill Priority Explanation Normal Attack *** .. Resonance Skill ***** .. Intro Skill * .." (filled stars out of 5)
    $i = $text.IndexOf("Skill Priority Explanation")
    if ($i -ge 0) {
        $seg = $text.Substring($i, [Math]::Min(5000, $text.Length - $i))
        $keys = @{ "Normal Attack" = "na"; "Basic Attack" = "na"; "Resonance Skill" = "skill"; "Forte Circuit" = "forte"; "Resonance Liberation" = "lib"; "Intro Skill" = "intro" }
        foreach ($m in [regex]::Matches($seg, '(Normal Attack|Basic Attack|Resonance Skill|Forte Circuit|Resonance Liberation|Intro Skill)\s+(' + [char]0x2605 + '+)')) {
            $k = $keys[$m.Groups[1].Value]; if (-not $out.skills.Contains($k)) { $out.skills[$k] = $m.Groups[2].Value.Length }
        }
    }
    return $out
}
# Characters teased for coming versions, before any official notice about their banners (game8's "All New and Upcoming
# Characters" page): name, version, element, weapon and picture, and the next version's release date when the page gives it.
# Cached in official\upcoming.json (pictures in official\upcoming\), read again on every full run.
# $announced: the new 5-stars from the official notice (Get-OfficialData's upcoming); its weapons get their picture here too,
# from the banner schedule page (wpns), as nothing else has them before the version is out.
function Get-UpcomingChars([string]$outDir, $announced, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "upcoming.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly) { return $old }
    try {
        $ua = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"
        $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = $ua
        $html = [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://game8.co/games/Wuthering-Waves/archives/452883"))
        $i = $html.IndexOf("Upcoming WuWa Characters</h2>"); if ($i -lt 0) { throw "the upcoming list wasn't on the page" }
        $e = $html.IndexOf("<h2", $i); if ($e -lt 0) { $e = $html.Length }
        $picDir = [IO.Path]::Combine($dir, "upcoming"); New-Item -ItemType Directory -Force $picDir | Out-Null
        $els = "Glacio|Fusion|Electro|Aero|Spectro|Havoc"; $wps = "Broadblade|Sword|Pistols?|Gauntlets|Rectifier"
        $list = @(); $icons = [ordered]@{}   # icons: the element and weapon type pictures shown beside them
        # a picture saved once (official\upcoming\<file>.<png|jpg|webp|gif>) -> its path from the page, or "" if it couldn't be loaded
        $save = {
            param($url, $file)
            if (-not $file) { return "" }
            $have = @(Get-ChildItem -LiteralPath $picDir -Filter "$file.*" -File -ErrorAction SilentlyContinue)
            if (-not $have.Count) {
                try {
                    $wc.Headers["User-Agent"] = $ua; $b = $wc.DownloadData($url)
                    $ext = $(if ($b[0] -eq 0x89) { "png" } elseif ($b[0] -eq 0xFF) { "jpg" } elseif ($b[0] -eq 0x52) { "webp" } elseif ($b[0] -eq 0x47) { "gif" } else { "" })
                    if ($ext) { [IO.File]::WriteAllBytes([IO.Path]::Combine($picDir, "$file.$ext"), $b); $have = @(Get-Item -LiteralPath ([IO.Path]::Combine($picDir, "$file.$ext"))) }
                } catch { }
            }
            if ($have.Count) { return "official/upcoming/" + $have[0].Name } else { return "" }
        }
        # one part per "Version 4.0 Characters" / "Five More Characters in Version 4.1+" heading
        foreach ($p in [regex]::Split($html.Substring($i, $e - $i), '<h3[^>]*>')) {
            $v = [regex]::Match($p, '^[^<]*?Version (\d+\.\d+\+?)'); if (-not $v.Success) { continue }
            $cur = $null
            foreach ($m in [regex]::Matches($p, "<img [^>]*?alt='([^']*)'[^>]*?data-src='([^']+)'[^>]*?width='(\d+)'[^>]*/>\s*([^<]*?)\s*</a>|($([char]0x2605){4,5})")) {
                if ($m.Groups[5].Success) { if ($cur) { $cur.q = $m.Groups[5].Value.Length }; continue }
                $txt = [Net.WebUtility]::HtmlDecode($m.Groups[4].Value).Trim() -creplace '^IYA$', 'I.YA'   # as on their poster
                if ([int]$m.Groups[3].Value -ge 40 -and $txt) {
                    $cur = [ordered]@{ name = $txt; ver = $v.Groups[1].Value; q = 0; el = ""; wpn = ""; img = ""; id = "" }
                    # their own page, from the link around the picture
                    $pre = $p.Substring([Math]::Max(0, $m.Index - 200), [Math]::Min(200, $m.Index))
                    $cur.id = [regex]::Match($pre, 'archives/(\d+)[''"]?>\s*$').Groups[1].Value
                    $cur.img = & $save $m.Groups[2].Value ($txt -replace '[^\w-]', '')
                    $list += $cur
                } elseif ($cur -and $txt -match "^($els)$") { $cur.el = $txt; if (-not $icons.Contains($txt)) { $icons[$txt] = & $save $m.Groups[2].Value "el-$txt" } }
                elseif ($cur -and $txt -match "^($wps)$") {
                    $txt = $txt -replace '^Pistol$', 'Pistols'   # the game calls the weapon type Pistols
                    $cur.wpn = $txt; if (-not $icons.Contains($txt)) { $icons[$txt] = & $save $m.Groups[2].Value "wp-$txt" }
                }
            }
        }
        # every element and weapon type icon (from the element and weapon list pages), downloaded once
        $want = [ordered]@{ "452792" = @("Glacio", "Fusion", "Electro", "Aero", "Spectro", "Havoc"); "453307" = @("Broadblade", "Sword", "Pistols", "Gauntlets", "Rectifier") }
        foreach ($pg in $want.Keys) {
            $pre = $(if ($pg -eq "452792") { "el-" } else { "wp-" })
            foreach ($n in $want[$pg]) { $f0 = @(Get-ChildItem -LiteralPath $picDir -Filter "$pre$n.*" -File -ErrorAction SilentlyContinue); if ($f0.Count) { $icons[$n] = "official/upcoming/" + $f0[0].Name } }
            if (-not @($want[$pg] | Where-Object { -not $icons[$_] }).Count) { continue }
            try {
                $wc.Headers["User-Agent"] = $ua; $ph = [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://game8.co/games/Wuthering-Waves/archives/$pg"))
                foreach ($m in [regex]::Matches($ph, "alt='(?:Wuthering Waves - )?(Glacio|Fusion|Electro|Aero|Spectro|Havoc|Broadblade|Sword|Pistol|Gauntlet|Rectifier)(?: Characters)?'[^>]*?data-src='([^']+)'[^>]*?width='(?:[2-9]\d)'")) {
                    $n = $m.Groups[1].Value -replace '^Pistol$', 'Pistols' -replace '^Gauntlet$', 'Gauntlets'
                    if ($want[$pg] -contains $n -and -not $icons[$n]) { $icons[$n] = & $save $m.Groups[2].Value "$pre$n" }
                }
            } catch { }
        }
        if (-not $list.Count) { throw "no characters in the upcoming list" }
        # "Ver. 4.0 releases Dec. 22!" -> 4.0 starts on that day (this year, or next if that's long past)
        $rel = [ordered]@{}
        foreach ($m in [regex]::Matches([regex]::Replace($html, '<[^>]+>', ''), 'Ver\. (\d+\.\d+) releases ([A-Z][a-z]{2})[a-z]*\.? (\d{1,2})\b')) {
            try {
                $d = [datetime]::ParseExact("$($m.Groups[2].Value) $($m.Groups[3].Value) $((Get-Date).Year)", "MMM d yyyy", [Globalization.CultureInfo]::InvariantCulture)
                if ($d -lt (Get-Date).AddDays(-60)) { $d = $d.AddYears(1) }
                if (-not $rel.Contains($m.Groups[1].Value)) { $rel[$m.Groups[1].Value] = $d.ToString("yyyy-MM-dd") }
            } catch { }
        }
        $wpns = @()
        foreach ($w in @($announced | Where-Object { $_ -and $_.item -eq "weapon" -and $_.name })) {
            $o = [ordered]@{ name = [string]$w.name; img = ""; id = "" }
            $file = "w-" + ($o.name -replace '[^\w-]', '')
            $was = @($old.wpns | Where-Object { $_ -and $_.name -eq $o.name })[0]
            if ($was) { $o.id = [string]$was.id; $o.img = & $save "" $file }
            if (-not $o.img) {
                try {
                    $ph = [string]$script:BannerPage   # loaded by Get-GamePhases
                    $m = [regex]::Match($ph, 'archives/(\d+)["'']?[^>]*>\s*<img [^>]*?data-src=["'']([^"'']+)["''][^>]*>\s*' + [regex]::Escape($o.name.Replace([string][char]0x2019, "'")) + '\s*</a>')
                    if ($m.Success) { $o.id = $m.Groups[1].Value; $o.img = & $save $m.Groups[2].Value $file }
                } catch { }
            }
            $wpns += $o
        }
        $out = [pscustomobject]@{ chars = $list; wpns = $wpns; icons = $icons; rel = $rel; fetched = (Get-Date -Format "yyyy-MM-dd HH:mm") }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load upcoming characters ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# Big art of every resonator from the wiki, released or not: their poster ("<name> Card", 9:16) and, for 5-stars, their splash
# art, at the sizes the page shows them at. Saved once in official\art, listed in official\art.json: [{ name, po, sp }].
# What the wiki doesn't have (yet) is asked for again once a day.
function Get-ResonatorArt([string]$outDir, $names, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official", "art"); $index = [IO.Path]::Combine($outDir, "official", "art.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly) { return $(if ($old) { @($old.arts) }) }
    $who = @($names | Where-Object { $_ -and $_ -notmatch '^Rover' } | ForEach-Object { ([string]$_).Replace(":", "") } | Select-Object -Unique)
    if (-not $who.Count) { return $(if ($old) { @($old.arts) }) }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $today = (Get-Date).ToString("yyyy-MM-dd"); $asked = @($(if ($old -and $old.day -eq $today) { $old.asked }))
    $file = { param($k, $n) $k + "-" + ($n -replace '[^\w-]', '') }
    $have = @{}; foreach ($f in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) { $have[$f.BaseName] = "official/art/" + $f.Name }
    $kinds = @(@("po", 800, @("Card.png", "Card.jpg")), @("sp", 1200, @("Splash Art.png")))
    $todo = @(); $ua = "Mozilla/5.0"   # the picture server refuses a full browser one
    foreach ($k in $kinds) {
        $miss = @($who | Where-Object { -not $have[(& $file $k[0] $_)] -and $asked -notcontains ($k[0] + "|" + $_) })
        foreach ($suf in $k[2]) {
            for ($i = 0; $i -lt $miss.Count; $i += 50) {
                $part = @($miss[$i..([Math]::Min($i + 49, $miss.Count - 1))] | Where-Object { $m = $_; -not @($todo | Where-Object { $_.k -eq $k[0] -and $_.n -eq $m }).Count })
                if (-not $part.Count) { continue }
                try {
                    $tt = (@($part) | ForEach-Object { "File:$_ $suf" }) -join "|"
                    $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = $ua
                    $j = [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://wutheringwaves.fandom.com/api.php?action=query&prop=imageinfo&iiprop=url&iiurlwidth=$($k[1])&format=json&titles=" + [uri]::EscapeDataString($tt))) | ConvertFrom-Json
                    foreach ($pg in $j.query.pages.PSObject.Properties.Value) {
                        if ($pg.imageinfo) { $n = $pg.title.Substring(5, $pg.title.Length - 6 - $suf.Length); $todo += [pscustomobject]@{ k = $k[0]; n = $n; u = [string]$pg.imageinfo[0].thumburl } }
                    }
                } catch { $miss = @() }
            }
        }
        $asked += @($miss | ForEach-Object { $k[0] + "|" + $_ })
    }
    if ($todo.Count) {
        if ($todo.Count -gt 12) { Write-Host "Downloading resonator art ($($todo.Count) pictures, once)..." -ForegroundColor DarkGray }
        [Net.ServicePointManager]::FindServicePoint([Uri]$todo[0].u).ConnectionLimit = 6
        for ($i = 0; $i -lt $todo.Count; $i += 6) {
            if ($todo.Count -gt 12) { Set-Status "loading" "Downloading resonator art $([Math]::Min($i + 6, $todo.Count))/$($todo.Count), just this once..." }
            $jobs = @($todo[$i..([Math]::Min($i + 5, $todo.Count - 1))] | ForEach-Object { $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = $ua; [pscustomobject]@{ x = $_; wc = $wc; t = $wc.DownloadDataTaskAsync($_.u) } })
            try { [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($jobs | ForEach-Object { $_.t }), 60000) } catch { }
            foreach ($jb in $jobs) {
                $b = $null; try { if ($jb.t.Status -eq "RanToCompletion") { $b = $jb.t.Result } else { $jb.wc.CancelAsync() } } catch { }
                $ext = $(if (-not $b -or $b.Length -lt 100) { "" } elseif ($b[0] -eq 0x89) { "png" } elseif ($b[0] -eq 0xFF) { "jpg" } elseif ($b[0] -eq 0x52) { "webp" } else { "" })
                $key = & $file $jb.x.k $jb.x.n
                if ($ext) { [IO.File]::WriteAllBytes([IO.Path]::Combine($dir, "$key.$ext"), $b); $have[$key] = "official/art/$key.$ext" }
                else { $asked = @($asked | Where-Object { $_ -ne ($jb.x.k + "|" + $jb.x.n) }) }   # failed: try again on the next run
                $jb.wc.Dispose()
            }
        }
    }
    $arts = @(foreach ($n in $who) { $p = $have[(& $file "po" $n)]; $q = $have[(& $file "sp" $n)]; if ($p -or $q) { [pscustomobject]@{ name = $n; po = [string]$p; sp = [string]$q } } })
    [pscustomobject]@{ day = $today; asked = @($asked | Select-Object -Unique); arts = $arts } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $index -Encoding UTF8
    return $arts
}
# currency pictures (Astrite, Lunite, Tides, Corals, the Transducer, the Tuner, the Lunite Subscription) from the wiki, saved once in official\items -> key = path from the page
function Get-ItemIcons([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official", "items")
    $want = [ordered]@{ ast = "Astrite"; lun = "Lunite"; rt = "Radiant Tide"; ft = "Forging Tide"; lt = "Lustrous Tide"; osc = "Oscillated Coral"; ag = "Afterglow Coral"; td = "Transducer"; tun = "Premium Tuner"; sub = "Lunite Subscription" }
    # game icons under their own file names: the Endstate Matrix bosses' weak points (Echo Skill, Unison, Tune Break, Negative Status)
    $files = [ordered]@{ "mx-echo" = "Icon Echo Skill Damage.png"; "mx-unison" = "Icon Unison.png"; "mx-tune" = "Icon Tune Break Boost.png"; "mx-neg" = "Negative Status.png" }
    $titleOf = [ordered]@{}; foreach ($k in $want.Keys) { $titleOf[$k] = "File:Item $($want[$k]).png" }; foreach ($k in $files.Keys) { $titleOf[$k] = "File:" + $files[$k] }
    $have = { param($k) @(Get-ChildItem -LiteralPath $dir -Filter "$k.*" -File -ErrorAction SilentlyContinue) }
    if (-not $CacheOnly -and @($titleOf.Keys | Where-Object { -not (& $have $_).Count }).Count) {
        try {
            New-Item -ItemType Directory -Force $dir | Out-Null
            $ua = "Mozilla/5.0"   # the picture server refuses a full browser one
            $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = $ua
            $titles = @($titleOf.Values) -join "|"
            $j = [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://wutheringwaves.fandom.com/api.php?action=query&prop=imageinfo&iiprop=url&iiurlwidth=64&format=json&titles=" + [uri]::EscapeDataString($titles))) | ConvertFrom-Json
            foreach ($pg in $j.query.pages.PSObject.Properties.Value) {
                $k = @($titleOf.Keys | Where-Object { $titleOf[$_] -eq $pg.title })[0]
                if (-not $k -or (& $have $k).Count -or -not $pg.imageinfo) { continue }
                $b = $null
                foreach ($u in @($pg.imageinfo[0].thumburl, $pg.imageinfo[0].thumburl, $pg.imageinfo[0].url) | Where-Object { $_ }) { try { Start-Sleep -Milliseconds 400; $wc.Headers["User-Agent"] = $ua; $b = $wc.DownloadData($u); break } catch { } }   # the small copy, else the full one (the small one is sometimes busy)
                if (-not $b) { continue }
                $ext = $(if ($b[0] -eq 0x89) { "png" } elseif ($b[0] -eq 0x52) { "webp" } elseif ($b[0] -eq 0xFF) { "jpg" } else { "" })
                if ($ext) { [IO.File]::WriteAllBytes([IO.Path]::Combine($dir, "$k.$ext"), $b) }
            }
        } catch { Write-Host "Item pictures skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    }
    $out = [ordered]@{}
    foreach ($k in $titleOf.Keys) { $f = @(& $have $k); if ($f.Count) { $out[$k] = "official/items/" + $f[0].Name } }
    return [pscustomobject]$out
}
# Pictures of the game's own themes (Resonance, Homebound) from the official site, saved in official\theme. The page's style names these files
# itself and looks fine without them. The site's file names change with every version, so its main script says where they are now.
# The landscape is the site's own top picture, looked up once a day: it changes with the game's versions.
function Get-ThemeArt([string]$outDir) {
    $dir = [IO.Path]::Combine($outDir, "official", "theme"); $index = [IO.Path]::Combine($dir, "theme.json")
    $want = [ordered]@{ "bg.jpg" = "news-bg-5e0dc97a.jpg"; "line.png" = "line-86e492b1.png"; "logo.png" = "logo-small-en-36113913.png"
        "crest-1.webp" = "logo-xjxy-big-ddbed192.webp"; "crest-2.png" = "logo-hl-big1-d1a2da46.png"; "crest-3.png" = "logo-linaxita-big-86b895f6.png"
        "crest-4.webp" = "logo-lyr-big-03ab933c.webp"; "crest-5.webp" = "logo-zy-big-12373a0d.webp"; "crest-6.webp" = "logo-xlb-big-d9b1d6b1.webp"
        "crest-7.webp" = "logo-cxh-big-4e7ed75e.webp"; "crest-8.png" = "logo-other-big1-71aa044d.png"; "crest-9.webp" = "logo-lhsk-big-e149e131.webp"
        "crest-10.png" = "logo-hha-big1-ac99937a.png"; "crest-11.webp" = "logo-qq-big-2f711973.webp" }
    $old = $null; if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $today = (Get-Date).ToString("yyyy-MM-dd"); if ($old -and $old.day -eq $today) { return }
    New-Item -ItemType Directory -Force $dir | Out-Null
    $save = {   # only a real picture is kept: a file that moved answers with a web page
        param($u, $name)
        try {
            $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0"; $b = $wc.DownloadData($u)
            if ($b.Length -lt 500 -or @(0x89, 0xFF, 0x52) -notcontains $b[0]) { return $false }
            [IO.File]::WriteAllBytes([IO.Path]::Combine($dir, $name), $b); return $true
        } catch { return $false }
    }
    $miss = @($want.Keys | Where-Object { -not (Test-Path -LiteralPath ([IO.Path]::Combine($dir, $_))) })
    if ($miss.Count) {
        try {
            $m = [regex]::Match((Get-OfficialText "https://wutheringwaves.kurogames.com/en/main"), 'https://[^"]+/assets/index-[0-9a-f]{8}\.js')
            if (-not $m.Success) { throw "the site has changed" }
            $js = Get-OfficialText $m.Value; $base = $m.Value.Substring(0, $m.Value.LastIndexOf("/") + 1)
            foreach ($k in $miss) {
                $n = $want[$k]
                if (-not $js.Contains($n)) { $x = [regex]::Match($js, [regex]::Escape(($n -replace '-[0-9a-f]{8}\.\w+$', '')) + '-[0-9a-f]{8}\.(png|jpg|webp)'); if ($x.Success) { $n = $x.Value } else { continue } }   # redrawn since: the same name with a new ending
                [void](& $save ($base + $n) $k)
            }
        } catch { Write-Host "Theme pictures skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    }
    $land = $(if ($old) { [string]$old.land } else { "" })
    try {
        $u = [string]((Get-OfficialText ($OfficialBase + "MainMenu.json")) | ConvertFrom-Json).pcTopPicture.coverImage
        if ($u -match '^https://[\w.-]+\.kurogame\.com/' -and ($u -ne $land -or -not (Test-Path -LiteralPath ([IO.Path]::Combine($dir, "land.jpg")))) -and (& $save $u "land.jpg")) { $land = $u }
    } catch { }
    [pscustomobject]@{ day = $today; land = $land } | ConvertTo-Json | Set-Content -LiteralPath $index -Encoding UTF8
}
# profile cards: the game's namecards and titles (lists from encore.moe), each picture saved once in official\namecards and official\titles
# namecard: id, name, number of its T_Card picture; title: id, name, background, left decoration, character, right decoration, text size, animated
$NameCards = @(
    , @(80060000, 'Sigil of the Wanderer', 1)
    , @(80060001, 'You''tan', 2)
    , @(80060002, 'Perceptive Eyes', 3)
    , @(80060003, 'Qingloong', 5)
    , @(80060004, 'Mirrors of Clarity', 6)
    , @(80060005, 'Exploration', 7)
    , @(80060006, 'Fiamma', 8)
    , @(80060007, 'Justice Served', 9)
    , @(80060008, 'Falling Snow', 10)
    , @(80060009, 'Napping Time', 11)
    , @(80060010, 'Breeze', 12)
    , @(80060011, 'Healthy Lifestyle', 13)
    , @(80060012, 'Fairytale', 14)
    , @(80060013, 'Fangs', 15)
    , @(80060014, 'Fiery Dance', 16)
    , @(80060015, 'Crimson Fury', 17)
    , @(80060016, 'Zapstring', 19)
    , @(80069001, 'Jinzhou Records', 18)
    , @(80061002, 'Footprints in Huanglong I', 20)
    , @(80063002, 'Battle Skills I', 22)
    , @(80063003, 'Battle Skills II', 23)
    , @(80064002, 'Echo Collection', 21)
    , @(80065001, 'En Route', 25)
    , @(80065002, 'Rhythmic Echoes', 24)
    , @(80069002, 'Among the Clouds', 26)
    , @(80069003, 'Moonlit Haven', 27)
    , @(80065003, 'Cross-Realm Ties', 29)
    , @(80069004, 'Sound of Tides', 30)
    , @(80069005, 'To the Next Dream', 31)
    , @(80063006, 'Battle Skills III', 28)
    , @(80069006, 'A Three-act Play for the Sea Breeze', 32)
    , @(80061008, 'Traveler From Afar', 33)
    , @(80063007, 'Art of Sword Fighting: Replay', 34)
    , @(80065004, 'Memories about the Isles', 35)
    , @(80065005, 'Sigil: Peach Blossom', 37)
    , @(80065006, 'Waves of Flavor', 38)
    , @(80061009, 'Land of Lantern', 36)
    , @(80069007, 'A Whale''s Song', 39)
    , @(80069008, 'Noble Exhortation', 40)
    , @(80069009, 'Cube, Cubic n Cubie', 41)
    , @(80065008, 'Once Together', 43)
    , @(80069010, 'Destiny Reclaimed', 46)
    , @(80061010, 'Septimont Fighter', 45)
    , @(80065009, 'Card Duelist', 44)
    , @(80069011, 'She and Her Dream', 47)
    , @(80065010, 'The Dreamland', 48)
    , @(80065007, 'Deep Dreams Film Festival', 42)
    , @(80069012, 'Burning Hunt', 49)
    , @(80069013, 'Twilight of Tomorrow', 50)
    , @(80065012, '"Lighthouse and Blake Bloom" Medal', 51)
    , @(80069014, 'Dawn Within Amber', 52)
    , @(80065013, 'Voyager of the World', 54)
    , @(80061011, 'Iron Symphony', 55)
    , @(80061012, 'Knight of the Wilds', 56)
    , @(80069015, 'Pioneers', 53)
    , @(80069016, 'Fly, Until Snow Melts', 57)
    , @(80065014, 'A Night to Remember', 58)
    , @(80065015, 'Favor of Stars', 59)
    , @(80065016, 'Concealed Starlight', 60)
    , @(80069017, 'Sunlit Pursuit', 62)
    , @(80065017, 'Astral Flight', 61)
    , @(80065018, 'Past the Endstate: Doomsday Cycle', 63)
    , @(80069018, 'I, Lahai-Roi', 65)
    , @(80065019, 'Irreplaceable Memories', 64)
    , @(80065020, 'Golden Tide', 66)
    , @(80065021, 'Mellow Shorelight', 67)
    , @(80065022, 'Offshore Echoes', 68)
    , @(80065023, 'Where Did Your Love Go?', 70)
    , @(80069019, 'We Choose the Sky', 69)
    , @(80065024, 'From Reality to Virtuality', 71)
    , @(80065025, 'Paths and Possibilities', 74)
    , @(80069020, 'Mountains and Waters Ring the Hold', 73)
    , @(80065026, 'Past the Endstate: Adversity Vanguard', 76)
    , @(80065027, 'Space and Blake Bloom Medal', 72)
    , @(80065028, 'Xuanfang Wonder', 75)
    , @(80065029, 'Starlit Encore', 77)
    , @(80069021, 'A Song for Quiet Dreams', 78)
    , @(80069022, 'Heart''s Nature', 79)
    , @(80061013, 'All Forms in One Heart', 81)
    , @(80065030, 'Showtime!', 80)
    , @(80065031, 'Not Even Close', 82)
    , @(80069023, 'Lullaby of Dreams', 83)
    , @(80065032, 'Graduation Season', 84)
)
$TitleCards = @(
    , @(100063, 'Spectrum of the Dark', 'TitleDesc/CardBg/T_TitleCardBg_DaNiYa', '', 'TitleDesc/Avatar/T_ActivityRoleDaNiYa', '', 25, 1)
    , @(100064, 'Till the Moonlight Dims', 'TitleDesc/CardBg/T_TitleCardBg_Luxi', '', 'TitleDesc/Avatar/T_ActivityRoleLuxi', '', 23, 1)
    , @(100065, 'Rowdy Rebel', 'TitleDesc/CardBg/T_TitleCardBg_LiBeiKa', '', 'TitleDesc/Avatar/T_ActivityRoleLiBeiKa', '', 36, 1)
    , @(100066, 'The Witness', 'TitleDesc/CardBg/T_TitleCardBg_LuoSeLa', '', 'TitleDesc/Avatar/T_ActivityRoleLuoSeLa', '', 36, 1)
    , @(100067, 'Votary of the Voice', 'TitleDesc/CardBg/T_TitleCardBg_xuanling', '', 'TitleDesc/Avatar/T_ActivityRolexuanling', '', 28, 1)
    , @(100068, 'Mist and Verdure', 'TitleDesc/CardBg/T_TitleCardBg_SuiSui', '', 'TitleDesc/Avatar/T_ActivityRoleSuiSui', '', 31, 1)
    , @(100069, 'Lightning in Prism', 'TitleDesc/CardBg/T_TitleCardBg_Thunderzhu', '', 'TitleDesc/Avatar/T_ActivityRoleNanzhu', '', 30, 1)
    , @(100070, 'Immortal''s Mortal Dream', 'TitleDesc/CardBg/T_TitleCardBg_qingxiao', '', 'TitleDesc/Avatar/T_ActivityRoleqingxiao', '', 21, 1)
    , @(100071, 'Dust and Nether', 'TitleDesc/CardBg/T_TitleCardBg_jingran', '', 'TitleDesc/Avatar/T_ActivityRolejingran', '', 32, 1)
    , @(100072, 'A Heart Goes On', 'TitleDesc/CardBg/T_TitleCardBg_xin', '', 'TitleDesc/Avatar/T_ActivityRolexin', '', 32, 1)
    , @(100073, 'Everlasting Seal', 'TitleDesc/CardBg/T_TitleCardBg_suoming', '', 'TitleDesc/Avatar/T_ActivityRolesuoming', '', 33, 1)
    , @(100074, 'Lullaby of the Dream Cradle', 'TitleDesc/CardBg/T_TitleCardBg_lili', '', 'TitleDesc/Avatar/T_ActivityRolelili', '', 19, 1)
    , @(100062, 'Scorching Frost', 'TitleDesc/CardBg/T_TitleCardBg_FeiXue', '', 'TitleDesc/Avatar/T_ActivityRoleFeiXue', '', 34, 1)
    , @(100061, 'Yogurt, Oranges, and Frosting', 'TitleDesc/CardBg/T_TitleCardBg_XiGeLiKa', '', 'TitleDesc/Avatar/T_ActivityRoleXiGeLiKa', '', 18, 1)
    , @(100059, 'Wings to Spring', 'TitleDesc/CardBg/T_TitleCardBg_AiMiSi', '', 'TitleDesc/Avatar/T_ActivityRoleAIMiSi', '', 34, 1)
    , @(100060, 'Golden Diagnosis', 'TitleDesc/CardBg/T_TitleCardBg_LuHeSi', '', 'TitleDesc/Avatar/T_ActivityRoleLuHeSi', '', 30, 1)
    , @(100057, 'Colorful Dawn', 'TitleDesc/CardBg/T_TitleCardBg_linNai', '', 'TitleDesc/Avatar/T_ActivityRoleLinNai', '', 36, 1)
    , @(100058, 'Anchor of Ideals', 'TitleDesc/CardBg/T_TitleCardBg_MoNing', '', 'TitleDesc/Avatar/T_ActivityRoleMoNing', '', 32, 1)
    , @(100046, 'The Nevermore', 'TitleDesc/CardBg/T_TitleCardBg_Fuluoluo', '', 'TitleDesc/Avatar/T_ActivityRoleFuluoluo', '', 34, 1)
    , @(100047, 'Eternal Blazing Sun', 'TitleDesc/CardBg/T_TitleCardBg_Aogusita', '', 'TitleDesc/Avatar/T_ActivityRoleAogusita', '', 27, 1)
    , @(100048, 'Defier of Fated End', 'TitleDesc/CardBg/T_TitleCardBg_Younuo', '', 'TitleDesc/Avatar/T_ActivityRoleYounuo', '', 28, 1)
    , @(100050, 'Flame Undying', 'TitleDesc/CardBg/T_TitleCardBg_Jiabeilina', '', 'TitleDesc/Avatar/T_ActivityRoleJiabeilina', '', 36, 1)
    , @(100051, 'Blade Within Bamboo', 'TitleDesc/CardBg/T_TitleCardBg_Qiuyuan', '', 'TitleDesc/Avatar/T_ActivityRoleQiuyuan', '', 24, 1)
    , @(100053, 'Where the Red Thread Binds', 'TitleDesc/CardBg/T_TitleCardBg_QianXiao', '', 'TitleDesc/Avatar/T_ActivityRoleQianXiao', '', 18, 1)
    , @(100044, 'The Death Defier', 'TitleDesc/CardBg/T_TitleCardBg_Katixiya', '', 'TitleDesc/Avatar/T_ActivityRoleKatixiya', '', 31, 1)
    , @(100045, 'Lupus Firestar', 'TitleDesc/CardBg/T_TitleCardBg_Lupa', '', 'TitleDesc/Avatar/T_ActivityRoleLupa', '', 36, 1)
    , @(100019, 'Whispers Amidst the Blooms', 'TitleDesc/CardBg/T_TitleCardBg_Weilinai', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Weilinai', 'TitleDesc/Avatar/T_ActivityRoleWeilinai', 'TitleDesc/CardDecorateRight/T_DecorateRight_Weilinai', 18, 1)
    , @(100020, 'Wooly Warrior', 'TitleDesc/CardBg/T_TitleCardBg_Anke', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Anke', 'TitleDesc/Avatar/T_ActivityRoleAnke', 'TitleDesc/CardDecorateRight/T_DecorateRight_Anke', 36, 1)
    , @(100021, 'Fangs in Shadow', 'TitleDesc/CardBg/T_TitleCardBg_Kakaluo', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Kakaluo', 'TitleDesc/Avatar/T_ActivityRoleKakaluo', 'TitleDesc/CardDecorateRight/T_DecorateRight_Kakaluo', 32, 1)
    , @(100022, 'Lion Dancer', 'TitleDesc/CardBg/T_TitleCardBg_Lingyang', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Lingyang', 'TitleDesc/Avatar/T_ActivityRoleLingyang', 'TitleDesc/CardDecorateRight/T_DecorateRight_Lingyang', 36, 1)
    , @(100023, 'Heart of Clear Mirror', 'TitleDesc/CardBg/T_TitleCardBg_Jianxin', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Jianxin', 'TitleDesc/Avatar/T_ActivityRoleJianxin', 'TitleDesc/CardDecorateRight/T_DecorateRight_Jianxin', 25, 1)
    , @(100024, 'Loong with the Wind', 'TitleDesc/CardBg/T_TitleCardBg_Jiyan', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Jiyan', 'TitleDesc/Avatar/T_ActivityRoleJiyan', 'TitleDesc/CardDecorateRight/T_DecorateRight_Jiyan', 26, 1)
    , @(100025, 'Silent Judge', 'TitleDesc/CardBg/T_TitleCardBg_Yinlin', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Yinlin', 'TitleDesc/Avatar/T_ActivityRoleYinlin', 'TitleDesc/CardDecorateRight/T_DecorateRight_Yinlin', 36, 1)
    , @(100026, 'Chrono Thawbringer', 'TitleDesc/CardBg/T_TitleCardBg_Jinxi', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Jinxi', 'TitleDesc/Avatar/T_ActivityRoleJinxi', 'TitleDesc/CardDecorateRight/T_DecorateRight_Jinxi', 25, 1)
    , @(100027, 'Eternal Fire', 'TitleDesc/CardBg/T_TitleCardBg_Changli', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Changli', 'TitleDesc/Avatar/T_ActivityRoleChangli', 'TitleDesc/CardDecorateRight/T_DecorateRight_Changli', 36, 1)
    , @(100028, 'Vision of Truth', 'TitleDesc/CardBg/T_TitleCardBg_Xiangliyao', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Xiangliyao', 'TitleDesc/Avatar/T_ActivityRoleXiangliyao', 'TitleDesc/CardDecorateRight/T_DecorateRight_Xiangliyao', 36, 1)
    , @(100029, 'Ink Dyed Nature', 'TitleDesc/CardBg/T_TitleCardBg_ZheZhi', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_ZheZhi', 'TitleDesc/Avatar/T_ActivityRoleZheZhi', 'TitleDesc/CardDecorateRight/T_DecorateRight_ZheZhi', 32, 1)
    , @(100030, 'Stellar Roamer', 'TitleDesc/CardBg/T_TitleCardBg_Shouanren', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Shouanren', 'TitleDesc/Avatar/T_ActivityRoleShouanren', 'TitleDesc/CardDecorateRight/T_DecorateRight_Shouanren', 35, 1)
    , @(100032, 'Camellya Rouge', 'TitleDesc/CardBg/T_TitleCardBg_Chun', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Chun', 'TitleDesc/Avatar/T_ActivityRoleChun', 'TitleDesc/CardDecorateRight/T_DecorateRight_Chun', 33, 1)
    , @(100034, 'Overflowing Opal', 'TitleDesc/CardBg/T_TitleCardBg_Kelaita', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Kelaita', 'TitleDesc/Avatar/T_ActivityRoleKelaita', 'TitleDesc/CardDecorateRight/T_DecorateRight_Kelaita', 30, 1)
    , @(100035, 'Dancer in the Starlight', 'TitleDesc/CardBg/T_TitleCardBg_Luokeke', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Luokeke', 'TitleDesc/Avatar/T_ActivityRoleLuokeke', 'TitleDesc/CardDecorateRight/T_DecorateRight_Luokeke', 24, 1)
    , @(100036, 'The Merry Fool', 'TitleDesc/CardBg/T_TitleCardBg_Bulante', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Bulante', 'TitleDesc/Avatar/T_ActivityRoleBulante', 'TitleDesc/CardDecorateRight/T_DecorateRight_Bulante', 35, 1)
    , @(100037, 'Envoy of Light', 'TitleDesc/CardBg/T_TitleCardBg_Feibi', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Feibi', 'TitleDesc/Avatar/T_ActivityRoleFeibi', 'TitleDesc/CardDecorateRight/T_DecorateRight_Feibi', 36, 1)
    , @(100038, 'Diver of Dreams', 'TitleDesc/CardBg/T_TitleCardBg_Kanteleila', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Kanteleila', 'TitleDesc/Avatar/T_ActivityRoleKanteleila', 'TitleDesc/CardDecorateRight/T_DecorateRight_Kanteleila', 33, 1)
    , @(100039, 'Soloist of Fate', 'TitleDesc/CardBg/T_TitleCardBg_Xiakong', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Xiakong', 'TitleDesc/Avatar/T_ActivityRoleXiakong', 'TitleDesc/CardDecorateRight/T_DecorateRight_Xiakong', 36, 1)
    , @(100040, 'Night Aflame', 'TitleDesc/CardBg/T_TitleCardBg_Zanni', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_Zanni', 'TitleDesc/Avatar/T_ActivityRoleZanni', 'TitleDesc/CardDecorateRight/T_DecorateRight_Zanni', 36, 1)
    , @(100009, 'Astral Modulator', 'TitleDesc/CardBg/T_TitleCardBg_RoleMain', 'TitleDesc/CardDecorateLeft/T_DecorateLeft_RoleMain', 'TitleDesc/Avatar/T_ActivityRoleNanzhu', 'TitleDesc/CardDecorateRight/T_DecorateRight_RoleMain', 31, 1)
    , @(100041, 'Havoc Reaper', 'TitleDesc/CardBg/T_TitleCardBg_Yanmiewanlv', '', 'TitleDesc/Avatar/T_ActivityRoleNanzhu', '', 36, 1)
    , @(100042, 'The Vanguard Gale', 'TitleDesc/CardBg/T_TitleCardBg_Yongsuiwujian', '', 'TitleDesc/Avatar/T_ActivityRoleNanzhu', '', 28, 1)
    , @(100054, 'Heeded by Divinities and Demons', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleBuLing', '', 15, 0)
    , @(100010, 'Lark Among Clouds', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleYangyang', '', 27, 0)
    , @(100011, 'Hero Play Hero', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleZhixia', '', 35, 0)
    , @(100012, 'Bloom in Snow', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleBaizhi', '', 36, 0)
    , @(100013, 'Crimson Jadeite', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleDanjin', '', 32, 0)
    , @(100014, 'Unhindered Perception', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleSanhua', '', 23, 0)
    , @(100015, 'Leisurely Observer', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleTaoqi', '', 28, 0)
    , @(100016, 'Flaming Intellect', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleMofeite', '', 31, 0)
    , @(100017, 'Grand Master', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleYuanwu', '', 36, 0)
    , @(100018, 'Market Maker', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleQiushui', '', 36, 0)
    , @(100031, 'Keen Conservator', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleYouhu', '', 29, 0)
    , @(100033, 'Courier of Dawn', 'Com/Titles/T_TitlesComBgGlod', '', 'TitleDesc/Avatar/T_ActivityRoleDengdeng', '', 32, 0)
    , @(110010, 'Beyond the Dreamfield', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 30, 0)
    , @(110005, 'Legend Smasher', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(110006, 'Knock on Gate Fissure', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 31, 0)
    , @(110009, 'Resonance! Best Combo', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 28, 0)
    , @(110004, 'Fantasy Weaver', 'TitleDesc/CardBg/T_TitleCardBg_Rogue', '', 'TitleDesc/Avatar/T_ActivityRoleRogue', '', 33, 0)
    , @(110003, 'Supernova Launcher', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 33, 0)
    , @(110002, 'Matrix Ranger', 'TitleDesc/CardBg/T_TitleCardBg_Tower', '', '', '', 36, 1)
    , @(110008, '"Until We Meet Again"', 'TitleDesc/CardBg/T_TitleCardBg_MTSeeYouNext', '', '', '', 32, 1)
    , @(110000, 'Law of Stars', 'TitleDesc/CardBg/T_TitleCardBg_HuanXing', '', '', '', 36, 1)
    , @(110001, 'Roving Lodestar', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(100055, 'Calamity Ender', 'TitleDesc/CardBg/T_TitleCardBg_Lordgym1', '', '', '', 36, 1)
    , @(100056, 'Bathed in Pain', 'TitleDesc/CardBg/T_TitleCardBg_Lordgym2', '', '', '', 36, 1)
    , @(100052, 'Honami Doom Walker', 'TitleDesc/CardBg/T_TitleCardBg_Bozai', '', 'TitleDesc/Avatar/T_ActivityRoleBozai', '', 24, 0)
    , @(100049, 'Catcher in the Tide', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(100043, 'Virtual Vanquisher', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(100001, 'Virtual Trailblazer', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(110007, 'Virtual Beacon', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(100003, 'Legend of the Deep', 'Com/Titles/T_TitlesComBgGlod', '', '', '', 36, 0)
    , @(100008, 'Nightkeeper of Oceans', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 30, 0)
    , @(100007, 'Overwatcher of Tides', 'Com/Titles/T_TitlesComBgCopper', '', '', '', 31, 0)
    , @(100002, 'Ruler of the Tower', 'Com/Titles/T_TitlesComBgGlod', '', '', '', 36, 0)
    , @(100006, 'Darkness Repeller', 'Com/Titles/T_TitlesComBgSilver', '', '', '', 36, 0)
    , @(100005, 'Adversity Expeditioner', 'Com/Titles/T_TitlesComBgCopper', '', '', '', 30, 0)
)
function Get-CardArt([string]$outDir, [switch]$CacheOnly) {
    $ncDir = [IO.Path]::Combine($outDir, "official", "namecards"); $ttDir = [IO.Path]::Combine($outDir, "official", "titles"); $fxDir = [IO.Path]::Combine($outDir, "official", "titlefx")
    $base = "https://s3-storage-api.encore.moe/resource/Data/Game/Aki/UI/UIResources/Common/Image/"
    $tFile = { param($p) if ($p) { [IO.Path]::GetFileName($p) + ".png" } else { "" } }
    if (-not $CacheOnly) {
        $wc = New-Object Net.WebClient
        $get = { param($u) $wc.Headers["User-Agent"] = "Mozilla/5.0"; $wc.DownloadData($u) }
        # titles: small see-through pictures, kept as they are
        $parts = @($TitleCards | ForEach-Object { $_[2], $_[3], $_[4], $_[5] } | Where-Object { $_ } | Select-Object -Unique)
        $todo = @($parts | Where-Object { -not (Test-Path -LiteralPath ([IO.Path]::Combine($ttDir, (& $tFile $_)))) })
        if ($todo.Count) {
            New-Item -ItemType Directory -Force $ttDir | Out-Null
            Set-Status "loading" "Downloading title pictures, just this once..."
            foreach ($p in $todo) { try { $b = & $get ($base + $p + ".png"); if ($b[0] -eq 0x89) { [IO.File]::WriteAllBytes([IO.Path]::Combine($ttDir, (& $tFile $p)), $b) } } catch { } }
        }
        # namecards: big pictures, saved smaller as JPG
        $todo = @($NameCards | Where-Object { -not (Test-Path -LiteralPath ([IO.Path]::Combine($ncDir, "$($_[0]).jpg"))) })
        if ($todo.Count) {
            New-Item -ItemType Directory -Force $ncDir | Out-Null
            Add-Type -AssemblyName PresentationCore, WindowsBase
            $i = 0
            foreach ($c in $todo) {
                $i++; if ($i -eq 1 -or ($i % 10) -eq 0) { Set-Status "loading" "Downloading namecards $i/$($todo.Count), just this once..." }
                try {
                    $b = & $get ($base + "Card/T_Card$($c[2]).png"); if ($b[0] -ne 0x89) { continue }
                    $ms = New-Object IO.MemoryStream (, $b)
                    $src = New-Object Windows.Media.Imaging.BitmapImage
                    $src.BeginInit(); $src.CacheOption = [Windows.Media.Imaging.BitmapCacheOption]::OnLoad; $src.StreamSource = $ms; $src.EndInit()
                    $enc = New-Object Windows.Media.Imaging.JpegBitmapEncoder; $enc.QualityLevel = 86
                    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create((New-Object Windows.Media.Imaging.FormatConvertedBitmap $src, ([Windows.Media.PixelFormats]::Bgr24), $null, 0)))
                    $fs = [IO.File]::Create([IO.Path]::Combine($ncDir, "$($c[0]).jpg")); try { $enc.Save($fs) } finally { $fs.Close() }
                } catch { }
            }
        }
        # the animated titles' effects, recorded as picture strips and kept in the app's repo (titlefx\index.json lists them).
        # Each file is fetched once; a newer index (its "v") fetches them all again.
        if ($UpdateRepo) {
            try {
                $fxUrl = "https://raw.githubusercontent.com/$UpdateRepo/main/titlefx/"
                $ixB = & $get ($fxUrl + "index.json"); $ix = [Text.Encoding]::UTF8.GetString($ixB) | ConvertFrom-Json
                $ixFile = [IO.Path]::Combine($fxDir, "index.json"); $oldV = 0
                if (Test-Path -LiteralPath $ixFile) { try { $oldV = [int](Get-Content -LiteralPath $ixFile -Raw | ConvertFrom-Json).v } catch { } }
                New-Item -ItemType Directory -Force $fxDir | Out-Null
                $want = @($ix.t.PSObject.Properties | ForEach-Object { $id = $_.Name; $k = @($_.Value); if ($k[0]) { "$id-b.webp" }; if ($k[1]) { "$id-f.webp" } })
                $todo = @($want | Where-Object { [int]$ix.v -gt $oldV -or -not (Test-Path -LiteralPath ([IO.Path]::Combine($fxDir, $_))) })
                if ($todo.Count) { Set-Status "loading" "Downloading title effects, just this once..." }
                foreach ($f in $todo) { try { $b = & $get ($fxUrl + $f); if ($b.Length -gt 12 -and $b[8] -eq 0x57) { [IO.File]::WriteAllBytes([IO.Path]::Combine($fxDir, $f), $b) } } catch { } }
                [IO.File]::WriteAllBytes($ixFile, $ixB)
            } catch { }
        }
    }
    $has = { param($dir, $f) $f -and (Test-Path -LiteralPath ([IO.Path]::Combine($dir, $f))) }
    $tp = { param($p) $f = & $tFile $p; if (& $has $ttDir $f) { "official/titles/" + $f } else { "" } }
    $nc = @($NameCards | Where-Object { & $has $ncDir "$($_[0]).jpg" } | ForEach-Object { , @($_[0], $_[1], "official/namecards/$($_[0]).jpg") })
    $tt = @($TitleCards | ForEach-Object { $bg = & $tp $_[2]; if ($bg) { , @($_[0], $_[1], $bg, (& $tp $_[3]), (& $tp $_[4]), (& $tp $_[5]), $_[6], $_[7]) } })
    # the recorded effects on disk: { g: strip layout, t: { id: [back, front] } }, each "sh" (a strip), "st" (one still picture) or ""
    $fx = $null; $ixFile = [IO.Path]::Combine($fxDir, "index.json")
    if (Test-Path -LiteralPath $ixFile) {
        try {
            $ix = Get-Content -LiteralPath $ixFile -Raw | ConvertFrom-Json; $t = [ordered]@{}
            foreach ($p in $ix.t.PSObject.Properties) {
                $k = @($p.Value); $l = @(0, 1 | ForEach-Object { if ($k[$_] -and (& $has $fxDir "$($p.Name)-$(@('b', 'f')[$_]).webp")) { [string]$k[$_] } else { "" } })
                if ($l[0] -or $l[1]) { $t[$p.Name] = $l }
            }
            if ($t.Count) { $fx = [pscustomobject]@{ g = $ix.g; t = $t } }
        } catch { }
    }
    return [pscustomobject]@{ nc = $nc; tt = $tt; fx = $fx }
}
function Get-Game8([string]$outDir, $wstats, $setFx, $echoList, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "game8.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $G8V = 5   # raise when Read-G8Character reads something new, so the saved guides are fetched again
    if ($CacheOnly -or ($old -and [int]$old.v -ge $G8V -and (Test-Fresh ([string]$old.fetched)))) { return $old }
    try {
        $base = "https://game8.co/games/Wuthering-Waves/archives/"
        $get = { param($id) $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"; [Text.Encoding]::UTF8.GetString($wc.DownloadData($base + $id)) }
        $tierHtml = & $get "454729"
        $ids = [ordered]@{}
        foreach ($m in [regex]::Matches($tierHtml, '<a[^>]+href="https://game8\.co/games/Wuthering-Waves/archives/(\d+)"[^>]*>\s*<img[^>]*alt="([^"]+?) Icon"')) {
            if (-not $ids.Contains($m.Groups[2].Value)) { $ids[$m.Groups[2].Value] = $m.Groups[1].Value }
        }
        if ($ids.Count -lt 30) { throw "the tier list had only $($ids.Count) characters" }
        # the first tier table is Overall (role ratings come from each character's own guide)
        $tiers = [ordered]@{}
        $tables = (ConvertTo-G8Text $tierHtml) -split ' Tier Characters '
        $cols = @("all")
        for ($t = 1; $t -lt [Math]::Min($tables.Count, 2); $t++) {
            $tier = ""
            foreach ($m in [regex]::Matches($tables[$t], '\[\[([^\]]+)\]\]')) {
                $x = $m.Groups[1].Value
                if ($x -match '^(SS|S\+|S|A|B|C) Rank$') { $tier = $Matches[1]; continue }
                if (-not $tier -or -not $ids.Contains($x)) { continue }
                if (-not $tiers.Contains($x)) { $tiers[$x] = [ordered]@{} }
                if (-not $tiers[$x].Contains($cols[$t - 1])) { $tiers[$x][$cols[$t - 1]] = $tier }
            }
        }
        $names = @($ids.Keys)
        $weapons = @(); if ($wstats) { $weapons = @($wstats.PSObject.Properties.Name) }
        $setNames = @(); if ($setFx) { $setNames = @($setFx.PSObject.Properties.Name) }
        $echoNames = @($echoList | ForEach-Object { [string]$_.n } | Where-Object { $_ })
        $chars = [ordered]@{}
        foreach ($n in $names) {
            try {
                $c = Read-G8Character (ConvertTo-G8Text (& $get $ids[$n])) $names $weapons $setNames $echoNames
                $c.id = $ids[$n]; $chars[$n] = $c
            } catch { if ($old -and $old.chars.$n) { $chars[$n] = $old.chars.$n } }
            Start-Sleep -Milliseconds 400
        }
        # a brand-new resonator's guide can come without its stat table: their Lv 90 HP / ATK / DEF from encore.moe (the game
        # files), rounded down like game8's own numbers
        $noBase = @($chars.Keys | Where-Object { -not @($chars[$_].base).Count })
        if ($noBase.Count) {
            try {
                $roles = @((Get-OfficialText "https://api-v2.encore.moe/api/en/character" | ConvertFrom-Json).roleList)
                foreach ($n in $noBase) {
                    $r = $roles | Where-Object { (Get-NameKey ([string]$_.Name)) -eq (Get-NameKey $n) } | Select-Object -First 1; if (-not $r) { continue }
                    try {
                        $d = Get-OfficialText "https://api-v2.encore.moe/api/en/character/$($r.Id)" | ConvertFrom-Json
                        $v = @(foreach ($sn in "HP", "ATK", "DEF") { $pp = @($d.Properties | Where-Object { $_.Name -eq $sn })[0]; $g = @($pp.GrowthValues | Where-Object { [int]$_.level -eq 90 }); if ($g.Count) { [int][Math]::Floor([double]$g[-1].value) } })
                        if ($v.Count -eq 3 -and $v[0] -gt 0) { $chars[$n].base = $v }
                    } catch { }
                }
            } catch { }
        }
        $out = [pscustomobject]@{ tiers = $tiers; chars = $chars; fetched = (Get-Date -Format "yyyy-MM-dd"); v = $G8V }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load game8 guides ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# The Endstate Matrix this version, from game8's two Matrix pages (the user's source): the bosses in order (element,
# what they're weak to, game8's tip), the Power Circuit buffs with game8's recommended teams for each, the boosted
# resonators and who has 2 Vigor. Cached in official\matrix.json, refreshed daily; boss pictures in official\matrix\.
function ConvertTo-MxText([string]$html) {
    $t = [regex]::Replace($html, '(?s)<script.*?</script>|<style.*?</style>', ' ')
    $t = [regex]::Replace($t, '<[^>]+>', ' ')
    $t = [Net.WebUtility]::HtmlDecode($t) -replace [char]0xA0, ' ' -replace [char]0x3000, ' '
    return ([regex]::Replace($t, '\s+', ' ') -replace '\s+([.,:)])', '$1').Trim()
}
function Split-MxBullets([string]$t) {
    return @($t -split ('\s*[' + [char]0x2022 + ']\s*') | ForEach-Object { ($_ -replace '^\s*-\s+', '').Trim() } | Where-Object { $_.Length -gt 3 })
}
function Get-MxNames([string]$html) {
    return @([regex]::Matches($html, 'alt=["'']Wuthering Waves - ([^"'']+)["'']') | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups[1].Value).Trim() })
}
function Get-Matrix([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "matrix.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $MXV = 5   # raise when the reader below learns something new
    if ($CacheOnly -or ($old -and [int]$old.v -ge $MXV -and [string]$old.fetched -eq (Get-Date -Format "yyyy-MM-dd"))) { return $old }
    try {
        $get = { param($id) $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"; [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://game8.co/games/Wuthering-Waves/archives/" + $id)) }
        $stage = & $get "572519"; Start-Sleep -Milliseconds 400
        $reset = & $get "572518"
        $elems = @("Glacio", "Fusion", "Electro", "Aero", "Spectro", "Havoc")
        $ver = [regex]::Match($stage, 'Enemy Order for Version ([\d.]+)').Groups[1].Value
        if (-not $ver) { throw "no boss list on the stage page" }
        # ---- the bosses, in order: the order table, then each boss's own section
        $i = $stage.IndexOf("Enemy Order for Version"); $tb = $stage.Substring($i); $tb = $tb.Substring(0, $tb.IndexOf("</table>"))
        $bosses = @()
        foreach ($r in [regex]::Matches($tb, '(?s)<tr>\s*<th[^>]*>\s*(\d+)\s*</th>(.*?)</tr>')) {
            $cells = @([regex]::Matches($r.Groups[2].Value, '(?s)<td[^>]*>(.*?)</td>') | ForEach-Object { $_.Groups[1].Value })
            if ($cells.Count -lt 2) { continue }
            $c0 = $cells[0]; $nm = ConvertTo-MxText (($c0 -split '<hr')[0])
            $el = ""; foreach ($m in [regex]::Matches($c0, 'alt=["''](?:Wuthering Waves - )?([^"'']+)["'']')) { if ($elems -contains $m.Groups[1].Value) { $el = $m.Groups[1].Value } }
            $img = [regex]::Match($c0, 'data-src=["'']([^"'']+)["'']').Groups[1].Value
            $bosses += [ordered]@{ n = $nm; el = $el; img = $img; sum = @(Split-MxBullets (ConvertTo-MxText $cells[1])); mech = @(); fx = @(); tip = ""; tipP = "" }
        }
        if ($bosses.Count -lt 3) { throw "only $($bosses.Count) bosses" }
        $secs = [regex]::Split($stage, '<h[23][^>]*>')
        foreach ($s in $secs) {
            $m = [regex]::Match($s, '^\s*(?:<[^>]+>\s*)*Boss \d+:\s*([^<]+)<'); if (-not $m.Success) { continue }
            $b = $bosses | Where-Object { $_.n -eq $m.Groups[1].Value.Trim() } | Select-Object -First 1; if (-not $b) { continue }
            $h4 = [regex]::Match($s, '(?s)<h4[^>]*>(.*?)</h4>(.*)$')
            $body = ConvertTo-MxText $(if ($h4.Success) { $s.Substring(0, $h4.Index) } else { $s })
            $mm = [regex]::Match($body, 'Main Mechanics:\s*(.*?)\s*(?:Matrix Buffs and Characteristics|Viral Infection)\s*(.*)$')
            if ($mm.Success) {
                $b.mech = @(Split-MxBullets $mm.Groups[1].Value)
                $b.fx = @(Split-MxBullets ($mm.Groups[2].Value -replace '^\s*Singularity Expansion\s*:\s*', ''))
            }
            if ($h4.Success) {
                $b.tip = ConvertTo-MxText $h4.Groups[1].Value
                $ps = @([regex]::Matches($h4.Groups[2].Value, '(?s)<p[^>]*>(.*?)</p>') | ForEach-Object { ConvertTo-MxText $_.Groups[1].Value } | Where-Object { $_.Length -gt 40 })
                $b.tipP = ($ps -join " ")
            }
        }
        # ---- the buffs: the summary table, then each buff's section with its team tables
        $rt = [regex]::Match($stage, '<h2[^>]*>(?:<[^>]+>|\s)*Recommended Teams and Buffs').Index; if ($rt -le 0) { throw "no team section" } $rend = $stage.IndexOf("<h2", $rt + 40); if ($rend -lt 0) { $rend = $stage.Length }
        $rec = $stage.Substring($rt, $rend - $rt)
        $parts = [regex]::Split($rec, '<h3[^>]*>')
        $buffs = @()
        $sumT = $parts[1].Substring(0, [Math]::Max(0, $parts[1].IndexOf("</table>")))
        foreach ($r in [regex]::Matches($sumT, '(?s)<tr>\s*<td[^>]*>(.*?)</td>\s*<td[^>]*>(.*?)</td>\s*</tr>')) {
            $n = ConvertTo-MxText $r.Groups[1].Value
            if ($n) { $buffs += [ordered]@{ n = $n; fx = @(Split-MxBullets (ConvertTo-MxText $r.Groups[2].Value)); dmg = ""; teams = @(); img = [regex]::Match($r.Groups[1].Value, 'data-src=["'']([^"'']+)["'']').Groups[1].Value; pic = "" } }
        }
        if ($buffs.Count -lt 2) { throw "only $($buffs.Count) buffs" }
        for ($p = 2; $p -lt $parts.Count; $p++) {
            $s = $parts[$p]; $tx = ConvertTo-MxText $s
            $bi = $tx.IndexOf("Power Circuit Buff Details"); if ($bi -lt 0) { continue }
            $after = $tx.Substring($bi + 26).Trim()
            $buff = $buffs | Where-Object { $after.StartsWith($_.n) } | Select-Object -First 1; if (-not $buff) { continue }
            $dm = [regex]::Match($tx, 'DMG Type II\s+(.+?)\s+-\s'); if ($dm.Success) { $buff.dmg = $dm.Groups[1].Value.Trim() }
            foreach ($t in [regex]::Matches($s, '(?s)<table[^>]*>(.*?)</table>')) {
                if ($t.Groups[1].Value -notmatch '>\s*Main DPS\s*<') { continue }
                foreach ($r in [regex]::Matches($t.Groups[1].Value, '(?s)<tr>(.*?)</tr>')) {
                    $cells = @([regex]::Matches($r.Groups[1].Value, '(?s)<td[^>]*>(.*?)</td>') | ForEach-Object { $_.Groups[1].Value })
                    if ($cells.Count -lt 3) { continue }
                    $main = @(Get-MxNames $cells[0]); if (-not $main.Count) { continue }
                    $note = [regex]::Match((ConvertTo-MxText $cells[0]), '\(([^)]+)\)').Groups[1].Value
                    $buff.teams += [ordered]@{ m = $main[0]; note = $note; sub = @(Get-MxNames $cells[1]); sup = @(Get-MxNames $cells[2]) }
                }
            }
        }
        # ---- the phase, the boosted resonators and who has 2 Vigor (the reset page)
        $ph = [regex]::Match((ConvertTo-MxText $reset), 'Current Challenge Cycle\s+(.+?)\s+Phase (\d+)\s*\(Current[^)]*\)\s*Version ([\d.]+)\s+(\w+ \d+, \d{4})\s*-\s*(\w+ \d+, \d{4})')
        $boost = @()
        $rm = [regex]::Match($reset, '<h3[^>]*>[^<]*?Resonator Enhancements'); $ri = $(if ($rm.Success) { $rm.Index } else { -1 })
        if ($ri -ge 0) {
            $rtb = $reset.Substring($ri); $rtb = $rtb.Substring(0, $rtb.IndexOf("</table>"))
            foreach ($r in [regex]::Matches($rtb, '(?s)<tr>\s*<td[^>]*>(.*?)</td>\s*<td[^>]*>(.*?)</td>\s*</tr>')) {
                $who = @(Get-MxNames $r.Groups[1].Value); if (-not $who.Count) { continue }
                $fxH = $r.Groups[2].Value
                $bn = ConvertTo-MxText ([regex]::Match($fxH, '(?s)<b[^>]*>(.*?)</b>').Groups[1].Value); $bfx = ConvertTo-MxText (($fxH -split '<hr[^>]*>', 2)[-1])
                if ($bn -and $bfx.StartsWith($bn)) { $bfx = $bfx.Substring($bn.Length).Trim() }
                $boost += [ordered]@{ c = $who[0]; new = [bool]($r.Groups[1].Value -match '>\s*NEW\s*<'); n = $bn; fx = $bfx }
            }
        }
        $vig = @()
        $vi = $reset.IndexOf("Permanent 2 Vigor Characters")
        if ($vi -ge 0) { $vtb = $reset.Substring($vi); $vig = @(Get-MxNames ($vtb.Substring(0, $vtb.IndexOf("</table>")))) }
        # ---- boss pictures, saved once each
        $pd = [IO.Path]::Combine($dir, "matrix"); New-Item -ItemType Directory -Force $pd | Out-Null
        # the wiki's "<name> Icon" first: sharper, with no frame (game8's can be an echo icon with its Cost on it); game8's
        # if the wiki has none. format=original gets the PNG, not a WebP copy.
        $wikiAs = @{ "matrix-mimic" = "Chest Mimic" }   # the wiki's Matrix Mimic icon is its Phantom (gold) skin
        foreach ($b in $bosses) {
            $k = ($b.n.ToLower() -replace '[^a-z0-9]+', '-').Trim('-'); $f = $k + "-wiki.png"; $dest = [IO.Path]::Combine($pd, $f)
            if (-not (Test-Path -LiteralPath $dest)) {
                try {
                    $wn = $(if ($wikiAs[$k]) { $wikiAs[$k] } else { $b.n })
                    $j = Get-OfficialText ("https://wutheringwaves.fandom.com/api.php?action=query&prop=imageinfo&iiprop=url&format=json&titles=" + [uri]::EscapeDataString("File:$wn Icon.png")) | ConvertFrom-Json
                    $u = @($j.query.pages.PSObject.Properties | ForEach-Object { $_.Value.imageinfo } | Where-Object { $_ } | ForEach-Object { $_.url })[0]
                    if ($u) { Invoke-WebRequest -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } -Uri ($u + $(if ($u.Contains("?")) { "&" } else { "?" }) + "format=original") -OutFile $dest }
                } catch { if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Force } }
            }
            if (-not (Test-Path -LiteralPath $dest)) { $f = $k + ".png"; $dest = [IO.Path]::Combine($pd, $f) }
            if ($b.img -and -not (Test-Path -LiteralPath $dest)) { try { Invoke-WebRequest -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } -Uri $b.img -OutFile $dest } catch { } }
            $b.pic = $(if (Test-Path -LiteralPath $dest) { "official/matrix/" + $f } else { "" })
        }
        foreach ($b in $buffs) {
            $f = "buff-" + ($b.n.ToLower() -replace '[^a-z0-9]+', '-').Trim('-') + ".png"; $dest = [IO.Path]::Combine($pd, $f)
            if ($b.img -and -not (Test-Path -LiteralPath $dest)) { try { Invoke-WebRequest -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" } -Uri $b.img -OutFile $dest } catch { } }
            $b.pic = $(if (Test-Path -LiteralPath $dest) { "official/matrix/" + $f } else { "" })
        }
        $out = [ordered]@{ v = $MXV; fetched = (Get-Date -Format "yyyy-MM-dd"); ver = $ver; bosses = $bosses; buffs = $buffs; boost = $boost; vigor2 = $vig
                           cycle = $ph.Groups[1].Value; phase = $ph.Groups[2].Value; pver = $ph.Groups[3].Value; from = $ph.Groups[4].Value; to = $ph.Groups[5].Value }
        $out | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load the Endstate Matrix guide ($($_.Exception.Message)) - using the saved one." -ForegroundColor DarkGray; return $old }
}
# Every picture also saved as a tiny script holding it as a data URL. The page loads these to draw the build
# card: browsers refuse to export a canvas that used pictures from file:// paths, but data URLs are fine.
function Write-ImageData([string]$outDir, $extra) {
    $iconDir = [IO.Path]::Combine($outDir, "icons")
    if (-not (Test-Path -LiteralPath $iconDir)) { return }
    $dataDir = [IO.Path]::Combine($iconDir, "data")
    New-Item -ItemType Directory -Force $dataDir | Out-Null
    $mime = @{ ".png" = "image/png"; ".webp" = "image/webp"; ".jpg" = "image/jpeg"; ".jpeg" = "image/jpeg"; ".gif" = "image/gif" }
    $files = @(Get-ChildItem -LiteralPath $iconDir -File)
    $up = [IO.Path]::Combine($outDir, "official", "upcoming")
    if (Test-Path -LiteralPath $up) { $files += @(Get-ChildItem -LiteralPath $up -File -Filter "el-*.png") }
    $fo = [IO.Path]::Combine($outDir, "official", "forte")   # the skill tree icons, for the tree on the card
    if (Test-Path -LiteralPath $fo) { $files += @(Get-ChildItem -LiteralPath $fo -File -Filter "*.png") }
    foreach ($x in @($extra | Where-Object { $_ })) { $xp = [IO.Path]::Combine($outDir, ([string]$x).Replace("/", "\")); if (Test-Path -LiteralPath $xp) { $files += @(Get-Item -LiteralPath $xp) } }
    foreach ($f in $files) {
        $m = $mime[$f.Extension.ToLower()]
        if (-not $m -or $f.Name -match '["\\]') { continue }
        $dest = [IO.Path]::Combine($dataDir, $f.Name + ".js")
        if ((Test-Path -LiteralPath $dest) -and (Get-Item -LiteralPath $dest).LastWriteTime -ge $f.LastWriteTime) { continue }
        $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($f.FullName))
        [IO.File]::WriteAllText($dest, "window.__img&&window.__img(`"$($f.Name)`",`"data:$m;base64,$b64`");", (New-Object Text.UTF8Encoding($false)))
    }
}

function Write-Report($player, $history, $outDir, [switch]$Quick, [switch]$Fresh) {
    $imgs = Get-CachedImages $outDir
    $sonata = Get-SonataIcons $outDir -CacheOnly
    $wtypes = Get-WeaponTypes $outDir -CacheOnly
    $echoes = Get-EchoList $outDir -CacheOnly
    $setFx = Get-SonataSets $outDir -CacheOnly
    $ex = Add-EncoreEchoes $outDir $setFx $echoes $sonata -CacheOnly; $setFx = $ex.setFx; $echoes = $ex.echoes; $sonata = $ex.sonata
    $wstats = Get-WeaponStats $outDir -CacheOnly
    $game8 = Get-Game8 $outDir $wstats $setFx $echoes -CacheOnly
    $matrix = Get-Matrix $outDir -CacheOnly
    $trees = Get-SkillTrees $outDir -CacheOnly
    $codes = Get-RedeemCodes $outDir -CacheOnly
    $upd = Get-UpdateInfo $outDir -CacheOnly
    $leaks = Get-UpcomingChars $outDir -CacheOnly
    $items = Get-ItemIcons $outDir -CacheOnly
    $cards = Get-CardArt $outDir -CacheOnly
    $arts = Get-ResonatorArt $outDir -CacheOnly
    if (-not $Quick) {
        try { $imgs = Sync-Images $outDir } catch { Write-Host "Images skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
        $script:VersionStart = Get-VersionStart (Get-GamePhases $outDir -CacheOnly)
        $setFx = Get-SonataSets $outDir
        $sonata = Get-SonataIcons $outDir
        $wtypes = Get-WeaponTypes $outDir
        $echoes = Get-EchoList $outDir
        $ex = Add-EncoreEchoes $outDir $setFx $echoes $sonata; $setFx = $ex.setFx; $echoes = $ex.echoes; $sonata = $ex.sonata
        $wstats = Get-WeaponStats $outDir
        $trees = Get-SkillTrees $outDir
        try { Sync-ForteIcons $outDir $trees } catch { }
        $codes = Get-RedeemCodes $outDir
        $upd = Get-UpdateInfo $outDir
        $script:UpdateInfo = $upd
        Set-Status "loading" "Checking game8 build guides..."
        $game8 = Get-Game8 $outDir $wstats $setFx $echoes
        Set-Status "loading" "Checking the Endstate Matrix guide..."
        $matrix = Get-Matrix $outDir
        Set-Status "loading" "Checking current banners..."
        $banners = Get-CurrentBanners $outDir
        Set-Status "loading" "Checking official banner notices..."
        $phases = Get-GamePhases $outDir
        $official = Get-OfficialData $outDir $phases
        $leaks = Get-UpcomingChars $outDir $(if ($official) { $official.upcoming })
        $items = Get-ItemIcons $outDir
        try { Get-ThemeArt $outDir } catch { }
        try {
            $gn = @(); if ($game8 -and $game8.chars) { $gn = @($(if ($game8.chars -is [array]) { $game8.chars | ForEach-Object { $_.name } } elseif ($game8.chars -is [Collections.IDictionary]) { $game8.chars.Keys } else { $game8.chars.PSObject.Properties.Name })) }
            $arts = Get-ResonatorArt $outDir @($gn + @($leaks.chars | ForEach-Object { $_.name }) + @($official.upcoming | Where-Object { $_.item -ne "weapon" } | ForEach-Object { $_.name }))
        } catch { Write-Host "Resonator art skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
        try { $cards = Get-CardArt $outDir } catch { Write-Host "Namecards and titles skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
        Set-Status "loading" "Building report..."
    } else {
        $banners = Get-CurrentBanners $outDir -CacheOnly
        $official = Get-OfficialData $outDir -CacheOnly
        $phases = Get-GamePhases $outDir -CacheOnly
    }
    $mkPools = {
        param($h)
        $pools = @()
        foreach ($type in ($h.Keys | Sort-Object)) {
            $name = $PoolNames[$type]
            if ($banners["$type"] -and $banners["$type"].name) { $name = [string]$banners["$type"].name }
            if ($BannerRenames[$name]) { $name = $BannerRenames[$name] }   # use the in-game name
            if (-not $name) { $name = "Pool $type" }
            $recs = @($h[$type] | ForEach-Object {
                $o = [pscustomobject]@{ t = $_.time; n = $_.name; q = [int]$_.qualityLevel; k = $_.resourceType }
                if ($_.manual) { $o | Add-Member -NotePropertyName m -NotePropertyValue 1 }   # added by hand from a screenshot
                $o
            })
            $pools += [pscustomobject]@{ type = [int]$type; name = $name; records = $recs }
        }
        return , $pools
    }
    # every account fetched on this PC (one <uid>.json each); the page shows the one its profile is linked to
    $accounts = [ordered]@{}
    foreach ($hf in @(Get-ChildItem -LiteralPath $outDir -Filter *.json -File -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -match '^\d+$' })) {
        $h = $(if ($hf.BaseName -eq [string]$player) { $history } else { try { Read-History $hf.FullName } catch { $null } })
        if (-not $h) { continue }
        $accounts[$hf.BaseName] = [pscustomobject]@{ pools = (& $mkPools $h); updated = $hf.LastWriteTime.ToString("yyyy-MM-dd HH:mm") }
    }
    if ($player -and -not $accounts.Contains([string]$player)) { $accounts[[string]$player] = [pscustomobject]@{ pools = (& $mkPools $history); updated = (Get-Date -Format "yyyy-MM-dd HH:mm") } }
    try { Write-ImageData $outDir @($arts | ForEach-Object { $_.sp }) } catch { Write-Host "Build card pictures skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    $thumbs = @{}
    try { $thumbs = Write-Thumbs $outDir $imgs.art } catch { Write-Host "Portrait thumbnails skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    $stamp = [string](Get-Date).Ticks
    $data = [pscustomobject]@{ player = [string]$player; fresh = [bool]$Fresh; generated = (Get-Date -Format "yyyy-MM-dd HH:mm"); t = $stamp
                               accounts = $accounts; icons = $imgs.icons; art = $imgs.art; roster = $imgs.names; banners = $banners; official = $official
                               sonata = $sonata; wtypes = $wtypes; echoes = $echoes; thumbs = $thumbs; setFx = $setFx; wstats = $wstats; g8 = $game8; trees = $(if ($trees) { $trees.trees } else { $null }); chains = $(if ($trees -and $trees.chains) { $trees.chains } else { $null }); forte = $(if ($trees -and $trees.icons) { $trees.icons } else { $null }); chainIcons = $(if ($trees -and $trees.cicons) { $trees.cicons } else { $null }); els = $(if ($trees -and $trees.els) { $trees.els } else { $null })
                               codes = $(if ($codes) { @($codes.codes) } else { @() })
                               app = [pscustomobject]@{ version = $AppVersion; repo = $UpdateRepo }; update = $upd; leaks = $leaks; phases = $phases; arts = $(if ($arts) { @($arts) } else { @() }); items = $items; echoIc = $(try { $ef = [IO.Path]::Combine($outDir, "official", "items", "mx-echo.webp"); if (Test-Path -LiteralPath $ef) { "data:image/webp;base64," + [Convert]::ToBase64String([IO.File]::ReadAllBytes($ef)) } else { "" } } catch { "" }); cards = $cards; mx = $matrix }
    $json = ($data | ConvertTo-Json -Depth 8 -Compress).Replace('</', '<\/')
    Write-JsFile ([IO.Path]::Combine($outDir, "data.js")) ("window.__wuwaData(" + $json + ");")
    return $stamp
}

$ReportTemplate = @'
<!-- build:page -->
'@

# ---------------------------------------------------------------- wuwatracker import

function Import-WuwaTracker([string]$file, $history, [string]$player) {
    Write-Host "Importing $file ..." -ForegroundColor Cyan
    $j = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($j.playerId -and $player -and [string]$j.playerId -ne $player) { throw "this export is for UID $($j.playerId), but the game is signed in as UID $player" }
    $items = @($j.pulls)
    if ($items.Count -eq 0) { throw "No pulls found in that file. Use the *pulls* export, not the profile one." }

    $ci = [Globalization.CultureInfo]::InvariantCulture
    $parsed = New-Object System.Collections.ArrayList
    $styles = [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal
    foreach ($x in $items) {
        $tv = $x.time
        if ($tv -is [DateTime]) { $utc = $tv.ToUniversalTime() }
        elseif ($tv -is [DateTimeOffset]) { $utc = $tv.UtcDateTime }
        else {
            $ts = ([string]$tv).Trim()
            $dto = [DateTimeOffset]::MinValue
            if ([DateTimeOffset]::TryParse($ts, $ci, $styles, [ref]$dto)) { $utc = $dto.UtcDateTime }
            else { throw "Can't read the time '$ts'" }
        }
        [void]$parsed.Add([pscustomobject]@{
            type = [int]$x.cardPoolType
            utc  = $utc
            g    = [int]$x.group
            x    = $x
        })
    }

    # wuwatracker stores UTC; the game API uses server time. Find the offset by matching pulls we already have.
    $keys = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($t in $history.Keys) { foreach ($r in @($history[$t])) { [void]$keys.Add("$t|$($r.name)|$($r.time)") } }
    $sample = @($parsed | Sort-Object utc -Descending | Select-Object -First 600)
    $best = 0; $bestHits = 0
    if ($keys.Count -gt 0) {
        for ($m = -12 * 60; $m -le 14 * 60; $m += 30) {
            $hits = 0
            foreach ($pp in $sample) {
                if ($keys.Contains("$($pp.type)|$($pp.x.name)|$($pp.utc.AddMinutes($m).ToString('yyyy-MM-dd HH:mm:ss', $ci))")) { $hits++ }
            }
            if ($hits -gt $bestHits) { $bestHits = $hits; $best = $m }
        }
    }
    if ($bestHits -eq 0) {
        Write-Host "Couldn't line up times with the game's data; keeping wuwatracker's UTC times." -ForegroundColor Yellow
    }

    $byType = @{}
    foreach ($pp in ($parsed | Sort-Object type, utc, g)) {
        $rid = [long]$pp.x.resourceId
        $kind = "Weapons"; if ($rid -lt 100000) { $kind = "Resonators" }
        $rec = [pscustomobject]@{
            cardPoolType = $pp.type; resourceId = $rid; qualityLevel = [int]$pp.x.qualityLevel
            resourceType = $kind; name = [string]$pp.x.name; count = 1
            time = $pp.utc.AddMinutes($best).ToString('yyyy-MM-dd HH:mm:ss', $ci)
        }
        $tk = [int]$pp.type
        if (-not $byType.ContainsKey($tk)) { $byType[$tk] = New-Object System.Collections.ArrayList }
        [void]$byType[$tk].Add($rec)
    }

    # Keep only imported pulls older than what we already have for each banner.
    $added = 0
    foreach ($tk in @($byType.Keys)) {
        $t = [int]$tk
        $imp = $byType[$t].ToArray()
        $local = @()
        if ($history.ContainsKey($t)) { $local = @($history[$t]) }
        if ($local.Count -gt 0) {
            $earliest = $local[0].time
            $keep = @($imp | Where-Object { $_.time -lt $earliest })
        } else {
            $keep = $imp
        }
        $merged = New-Object System.Collections.ArrayList
        foreach ($r in $keep) { [void]$merged.Add($r) }
        foreach ($r in $local) { [void]$merged.Add($r) }
        $history[$t] = $merged.ToArray()
        $added += $keep.Count
    }
    $script:ImportAdded += $added
    $h = [math]::Round($best / 60, 1)
    $note = "Imported $added older pull(s) (server time = UTC$(if ($h -ge 0) {'+'})$h, matched $bestHits)"
    Write-Host $note -ForegroundColor Green
    return $note
}

# ---------------------------------------------------------------- log
# Every run is written to wuwa-data\logs\<date>.log, one file per day, so when something goes wrong for someone the newest
# file shows what happened. Files older than 14 days are deleted, and the oldest ones too once the folder is over 5 MB.
# A run is recorded to a temporary file first and copied in when it ends, with login links, the Windows user name and
# the PC's name left out. A run that never ended (window closed) is copied in by the next one.
$LogDays = 14
$LogMaxBytes = 5MB
function Hide-Private([string]$t) {
    $t = [regex]::Replace($t, 'https?://[^\s"''<>]*(gacha|record)[^\s"''<>]*', '<convene link>')
    $t = [regex]::Replace($t, '(?i)\b(record_?id|svr_?id|resources_?id)=[^&\s"]+', '$1=...')
    if ($env:USERPROFILE) { $t = $t.Replace($env:USERPROFILE, '%USERPROFILE%') }
    $t
}
# a finished (or abandoned) run's recording, without PowerShell's own header and footer, added to its day's file
function Save-LogPart([string]$tmp, [string]$note) {
    $t = [IO.File]::ReadAllText($tmp)
    $t = [regex]::Replace($t, '(?s)\*{10,}\r?\n(Windows )?PowerShell transcript (start|end).*?\*{10,}\r?\n?', '')
    $t = [regex]::Replace($t, '(?m)^Transcript started, output file is .*\r?\n', '')
    $t = (Hide-Private $t).TrimEnd()
    if ($note) { $t += "`r`n($note)" }
    $day = (Get-Item -LiteralPath $tmp).LastWriteTime.ToString("yyyy-MM-dd")
    [IO.File]::AppendAllText([IO.Path]::Combine([IO.Path]::GetDirectoryName($tmp), "$day.log"), $t + "`r`n`r`n", (New-Object Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $tmp -Force
}
function Start-Log {
    try {
        $dir = [IO.Path]::Combine($OutDir, "logs")
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $old = [IO.Path]::Combine($OutDir, "last-run.log")   # the single log of older versions
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter "run-*.tmp" -File)) {   # runs that never ended (skipped while still running)
            try { $h = [IO.File]::Open($f.FullName, "Open", "ReadWrite", "None"); $h.Close() } catch { continue }
            try { Save-LogPart $f.FullName "this run stopped before it finished: the window was closed or the PC shut down" } catch { }
        }
        $kept = 0L
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter "*.log" -File | Sort-Object LastWriteTime -Descending)) {
            if ($f.LastWriteTime -lt (Get-Date).AddDays(-$LogDays) -or $kept + $f.Length -gt $LogMaxBytes) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
            else { $kept += $f.Length }
        }
        $script:LogTmp = [IO.Path]::Combine($dir, "run-$PID.tmp")
        Start-Transcript -LiteralPath $script:LogTmp -Force | Out-Null
        $os = "Windows"
        try { $cv = Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; $os = "$($cv.ProductName) $($cv.DisplayVersion) (build $($cv.CurrentBuild))" } catch { }
        $folder = Hide-Private $ScriptDir
        Write-Host ("==== " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss") + " | WuWa Companion $AppVersion | $os | PowerShell $($PSVersionTable.PSVersion) | " + [Globalization.CultureInfo]::CurrentCulture.Name + " | options: " + $(if ($script:RunArgs) { $script:RunArgs } else { "none" }) + " | folder: $folder") -ForegroundColor DarkGray
    } catch { $script:LogTmp = $null }
}
function Stop-Log {
    if (-not $script:LogTmp) { return }
    try { Stop-Transcript | Out-Null } catch { }
    try { Save-LogPart $script:LogTmp "" } catch { }
    $script:LogTmp = $null
}

# ---------------------------------------------------------------- main

function Invoke-Main {
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Open-Page $OutDir
Register-UpdateLink
Restore-AssetPack $OutDir

# wuwatracker exports to import: -Import <file>, or a wuwatracker pulls export (.json) in the app folder, wuwa-data,
# the folder around the app (unzipping often makes two) or Downloads, where the browser saved it.
function Get-DownloadsDir {
    try {
        $p = (Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -ErrorAction Stop)."{374DE290-123F-4565-9164-39C4925E467B}"
        if ($p) { $p = [Environment]::ExpandEnvironmentVariables([string]$p); if (Test-Path -LiteralPath $p) { return $p } }
    } catch { }
    $p = [IO.Path]::Combine($env:USERPROFILE, "Downloads")
    if (Test-Path -LiteralPath $p) { return $p }
    return $null
}
# a pulls export, not the profile one: it has a "pulls" list with cardPoolType in it (only the first 1 MB is read)
function Test-WuwaTrackerPulls([string]$f) {
    try {
        $fi = Get-Item -LiteralPath $f
        if ($fi.Length -lt 20 -or $fi.Length -gt 100MB) { return $false }
        $sr = New-Object IO.StreamReader($f, [Text.Encoding]::UTF8)
        try { $buf = New-Object char[] 1048576; $n = $sr.Read($buf, 0, $buf.Length); $head = New-Object string($buf, 0, $n) } finally { $sr.Dispose() }
        return ($head -match '"pulls"\s*:' -and $head -match '"cardPoolType"')
    } catch { return $false }
}
# exports found outside the app's folders aren't renamed afterwards (they're the user's files): they're listed here instead
$importsDone = [IO.Path]::Combine($OutDir, "imports-done.txt")
$doneKeys = @{}
if (Test-Path -LiteralPath $importsDone) { Get-Content -LiteralPath $importsDone -ErrorAction SilentlyContinue | ForEach-Object { if ($_) { $doneKeys[$_] = $true } } }
function Get-ImportKey($fi) { return "{0}|{1}|{2}" -f $fi.FullName, $fi.Length, $fi.LastWriteTimeUtc.Ticks }
$importFiles = @(); $importOutside = @{}
if ($Import) { $importFiles += (Resolve-Path -LiteralPath $Import).Path }
$scanDirs = @($ScriptDir, $OutDir)
$up = [IO.Path]::GetDirectoryName($ScriptDir.TrimEnd('\'))
if ($up -and [IO.Path]::GetPathRoot($up) -ne $up) { $scanDirs += $up }
$dl = Get-DownloadsDir
if ($dl) { $scanDirs += $dl }
$scanned = @()
foreach ($dir in $scanDirs) {
    if (-not $dir -or $scanned -contains $dir.TrimEnd('\')) { continue }
    $scanned += $dir.TrimEnd('\')
    $inApp = ($dir.TrimEnd('\') -eq $ScriptDir.TrimEnd('\')) -or ($dir.TrimEnd('\') -eq $OutDir.TrimEnd('\'))
    # in the app's folders it's named like one; elsewhere any recent .json is checked, since browsers may rename it
    $L = @(Get-ChildItem -LiteralPath $dir -File -Filter *.json -ErrorAction SilentlyContinue)
    if ($inApp) { $L = @($L | Where-Object { $_.Name -like "*wuwatracker*" }) } else { $L = @($L | Sort-Object LastWriteTime -Descending | Select-Object -First 300) }
    foreach ($fi in $L) {
        if (-not $inApp -and $doneKeys.ContainsKey((Get-ImportKey $fi))) { continue }
        if (-not $inApp -and -not (Test-WuwaTrackerPulls $fi.FullName)) { continue }
        if ($inApp -and $fi.Name -notlike "*wuwatracker-pulls*" -and -not (Test-WuwaTrackerPulls $fi.FullName)) { continue }
        $importFiles += $fi.FullName
        if (-not $inApp) { $importOutside[$fi.FullName] = Get-ImportKey $fi }
    }
}
$importFiles = @($importFiles | Select-Object -Unique)
$script:ImportAdded = 0
Write-Host "Looking for wuwatracker exports in: $($scanned -join ' ; ') -> found $($importFiles.Count)" -ForegroundColor DarkGray
foreach ($f in $importFiles) { Write-Host "  $f" -ForegroundColor DarkGray }
$importNote = ""

# ---- find a working convene link (optional: without one we still import + build the report)
Set-Status "loading" "Looking for your convene link..."
$params = $null
$candidates = @()
if ($Url) { $candidates = @($Url) } else { $candidates = @(Find-GachaUrls) }
if ($candidates.Count -eq 0) {
    Write-Host "Couldn't find a convene link in the game logs." -ForegroundColor Yellow
} else {
    $lastErr = $null
    foreach ($u in $candidates) {
        try {
            $p = ConvertFrom-GachaUrl $u
            $null = Get-PoolRecords $p 1      # test the link
            $params = $p
            Write-Host "Link works (gacha_id=$($p['gacha_id']))." -ForegroundColor Green
            break
        } catch {
            $lastErr = $_.Exception.Message
            $gid = ""
            if ($u -match 'gacha_id=(\d+)') { $gid = $matches[1] }
            Write-Host "Link with gacha_id=$gid rejected, trying next..." -ForegroundColor DarkGray
        }
    }
    if (-not $params) { Write-Host "None of the $($candidates.Count) link(s) worked. Last error: $lastErr" -ForegroundColor Yellow }
}
if (-not $params) {
    Write-Host "Not fetching new pulls this time (open Convene -> History in game, keep it open, and run again to update)." -ForegroundColor Yellow
}

# ---- which player?
$player = $null
if ($params) { $player = $params["player_id"] }
if (-not $player -and $importFiles.Count -gt 0) {
    try { $player = [string]((Get-Content -LiteralPath $importFiles[0] -Raw -Encoding UTF8 | ConvertFrom-Json).playerId) } catch { }
}
if (-not $player) {
    $existing = Get-ChildItem -LiteralPath $OutDir -Filter *.json -File -ErrorAction SilentlyContinue |
        Where-Object { $_.BaseName -match '^\d+$' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($existing) { $player = $existing.BaseName }
}
if (-not $player) {
    Write-Host "No game link, no saved data and no wuwatracker export - nothing to show yet." -ForegroundColor Red
    Write-Host ""
    Write-Host "To fix it, do one of these:" -ForegroundColor Yellow
    Write-Host "  - In the game, open Convene, then History, leave it open and run run-wuwa.bat again." -ForegroundColor Yellow
    Write-Host "  - Or, with a wuwatracker export: put the pulls .json file next to run-wuwa.bat (in $ScriptDir) and run again." -ForegroundColor Yellow
    Write-Host "  - Or click Import pull history on the Home page." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Getting pictures and banner info so the page is ready..." -ForegroundColor DarkGray
    $stamp = ""
    try { $stamp = Write-Report "" @{} $OutDir } catch { Write-Host "Couldn't get them: $($_.Exception.Message)" -ForegroundColor DarkGray }
    Set-Status "error" "No pulls yet. Open Convene > History in game and run run-wuwa.bat again, or click Import pull history on Home." $stamp
    $script:HadError = $true
    return
}
$historyFile = [IO.Path]::Combine($OutDir, "$player.json")

# Load saved history so pulls older than the API's ~6-month window are kept.
$history = Read-History $historyFile

# ---- fetch from the game
if ($params) {
    Write-Host "Player $player - fetching..." -ForegroundColor Cyan
    foreach ($type in 1..15) {
        $pn = $PoolNames[$type]; if (-not $pn) { $pn = "banner $type" }
        Set-Status "loading" "Fetching $pn..."
        try {
            $fresh = Get-PoolRecords $params $type
        } catch {
            if ($type -eq 1) { Write-Host "Fetch failed: $($_.Exception.Message)" -ForegroundColor Yellow; break }
            continue   # pool type doesn't exist / not available
        }
        if ($fresh.Count -eq 0) { continue }

        $old = @()
        if ($history.ContainsKey($type)) { $old = @($history[$type]) }
        $earliest = $fresh[0].time
        $keep = @($old | Where-Object { $_.time -lt $earliest })
        $history[$type] = @($keep + $fresh)
        Start-Sleep -Milliseconds 100
    }
}

# ---- import
foreach ($f in $importFiles) {
    Set-Status "loading" "Importing wuwatracker data..."
    try {
        $importNote = [string](@(Import-WuwaTracker $f $history ([string]$player)) | Select-Object -Last 1)
        if ($importOutside.ContainsKey($f)) { Add-Content -LiteralPath $importsDone -Value $importOutside[$f] -Encoding UTF8 }   # left where it is
        else { Rename-Item -LiteralPath $f -NewName ([IO.Path]::GetFileName($f) + ".imported") -ErrorAction SilentlyContinue }
    } catch {
        $importNote = "Import failed: $($_.Exception.Message)"
        $script:HadError = $true
        # one sent from the page isn't tried again on every run
        if ([IO.Path]::GetFileName($f) -like "import-*") { Rename-Item -LiteralPath $f -NewName ([IO.Path]::GetFileName($f) + ".failed") -ErrorAction SilentlyContinue }
        Write-Host "Import failed for ${f}: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkGray
        Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
    }
}

# Save JSON (keys as strings)
$out = [ordered]@{}
foreach ($k in ($history.Keys | Sort-Object)) { $out["$k"] = $history[$k] }
$out | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $historyFile -Encoding UTF8

# Build CSV + summary
$rows = New-Object System.Collections.Generic.List[object]
Write-Host ""
foreach ($type in ($history.Keys | Sort-Object)) {
    $name = $PoolNames[$type]; if (-not $name) { $name = "Pool $type" }
    $recs = @($history[$type])
    $p5 = 0; $p4 = 0
    $fives = @()
    foreach ($r in $recs) {
        $p5++; $p4++
        $rows.Add([pscustomobject]@{
            Banner = $name; Time = $r.time; Name = $r.name; Rarity = $r.qualityLevel
            Type = $r.resourceType; Pity = $p5
        })
        if ($r.qualityLevel -eq 5) { $fives += [pscustomobject]@{ Name = $r.name; Pity = $p5; Time = $r.time }; $p5 = 0; $p4 = 0 }
        elseif ($r.qualityLevel -eq 4) { $p4 = 0 }
    }

    Write-Host "== $name ==" -ForegroundColor Yellow
    Write-Host ("  Total pulls: {0}   Current 5* pity: {1}/80   4* pity: {2}/10" -f $recs.Count, $p5, $p4)
    if ($fives.Count -gt 0) {
        $avg = ($fives | Measure-Object Pity -Average).Average
        foreach ($f in $fives) { Write-Host ("    {0,-22} pity {1,2}   {2}" -f $f.Name, $f.Pity, $f.Time) -ForegroundColor Magenta }
        Write-Host ("  Avg 5* pity: {0:N1}" -f $avg)
    }
    Write-Host ""
}

$csv = [IO.Path]::Combine($OutDir, "$player.csv")
$rows | Export-Csv -LiteralPath $csv -NoTypeInformation -Encoding UTF8
Write-Host "Saved: $historyFile" -ForegroundColor Green
Write-Host "Saved: $csv" -ForegroundColor Green
# show the new pulls right away from what is already on this PC, then check banners, guides and pictures online and refresh again
if ($params -or $importFiles.Count -gt 0) {
    try {
        $early = Write-Report $player $history $OutDir -Quick -Fresh:([bool]$params)
        Set-Status "loading" "Pulls updated. Checking banners and build guides..." $early
    } catch { Write-Host "Quick refresh skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
}
$stamp = Write-Report $player $history $OutDir -Fresh:([bool]$params)
$doneMsg = "Up to date"
if (-not $params) { $doneMsg = "Showing saved data (couldn't reach the game)" }
if ($importNote -like "Import failed*") { $doneMsg = $importNote }
elseif ($importFiles.Count -gt 0) {
    if ($script:ImportAdded -gt 0) { $doneMsg = "Imported {0:N0} pulls from your file" -f $script:ImportAdded }
    else { $doneMsg = "Nothing new in that file: you already have those pulls" }
}
if ($script:HadError) { Set-Status "error" $doneMsg $stamp } else { Set-Status "done" $doneMsg $stamp }
Write-Host "Report updated: $([IO.Path]::Combine($OutDir, 'report.html'))" -ForegroundColor Green
$u = $script:UpdateInfo
if ($u -and $u.tag -and (Test-NewerVersion $u.tag $AppVersion)) {
    Write-Host ""
    Write-Host "A new version is out: $($u.tag) (you have $AppVersion). Click Update now on the Home page (or double-click update-wuwa.bat) to install it." -ForegroundColor Cyan
}
}

if ($Serve) { Invoke-SaveHelper $OutDir; exit 0 }
$script:HadError = $false
$script:UpdateInfo = $null
$script:RunArgs = (@($PSBoundParameters.Keys) | ForEach-Object { "-$_" }) -join " "
Start-Log
if ($Update) {
    if ($FromPage) { $script:PageDir = $OutDir; Set-Status "loading" "Downloading the new version..." }
    try { $did = [bool](Update-App | Select-Object -Last 1) } catch {
        Write-Host ""; Write-Host "Update failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Nothing was changed. You can also download the newest version from GitHub by hand." -ForegroundColor Yellow
        Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
        if ($FromPage) { Set-Status "error" ("Update failed: " + $_.Exception.Message) }
        Stop-Log; exit 1
    }
    if ($FromPage) {   # run the new version (this process still has the old one loaded): it rewrites the page, which then reloads
        if ($did) {
            Set-Status "loading" "Installed - starting the new version..."
            Start-Process -FilePath ([IO.Path]::Combine($PSHOME, "powershell.exe")) -WindowStyle Minimized -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ('"' + [IO.Path]::Combine($ScriptDir, "wuwa-pulls.ps1") + '"'), "-NoOpen")
        } else { Set-Status "done" "You already have the newest version" }
    }
    Stop-Log; exit 0
}
try {
    Invoke-Main
} catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    Set-Status "error" ("Error: " + $_.Exception.Message)
    $script:HadError = $true
    Write-Host $_.InvocationInfo.PositionMessage -ForegroundColor DarkGray
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkGray
}
Stop-Log
if ($script:HadError) { exit 1 } else { exit 0 }
