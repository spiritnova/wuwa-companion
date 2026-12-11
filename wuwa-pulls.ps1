<#
  wuwa-pulls.ps1 - Fetch your Wuthering Waves convene (gacha) history locally.
  No website needed. Saves full history, CSV export, and prints pity per banner.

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
$AppVersion = "1.4.6"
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
        if (-not $start) { $start = $published }   # "Version 3.1 update - ..." starts when the article went up
        $out += [pscustomobject]@{
            kind    = $(if ($k.Success) { $k.Groups[1].Value.ToLower() } else { "featured" })
            item    = $m.Groups[1].Value.ToLower()
            five    = @(Split-Names $m.Groups[2].Value)
            four    = @(Split-Names $m.Groups[3].Value)
            start   = $start
            end     = ConvertTo-ServerDate $d.Groups[2].Value
            version = $version
        }
    }
    return $out
}
# New 5-stars launch with the version update and are announced in the "Version X.Y Update Maintenance Notice",
# not in the [Featured Convene] notice (that one lists the reruns). Returns version, item and name of each.
function Read-NewFiveStars([string]$text, [string]$title) {
    $version = ([regex]::Match($title, 'Version (\d+\.\d+)')).Groups[1].Value
    $out = @()
    foreach ($m in [regex]::Matches($text, '(?im)^\s*5-Star (Resonator|Weapon)\s*:\s*([^(\r\n]+)')) {
        $after = $text.Substring($m.Index, [Math]::Min(1500, $text.Length - $m.Index))
        # the next "N-Star ...:" heading ends this item's section
        $next = [regex]::Match($after.Substring(1), '(?im)^\s*\d-Star (Resonator|Weapon)\s*:')
        if ($next.Success) { $after = $after.Substring(0, $next.Index + 1) }
        if ($after -notmatch '(?i)Featured (Resonator|Weapon) Convene') { continue }
        $out += [pscustomobject]@{ version = $version; item = $m.Groups[1].Value.ToLower(); name = $m.Groups[2].Value.Trim() }
    }
    return $out
}
function Get-OfficialData([string]$outDir, [switch]$CacheOnly) {
    $dir = Join-Path $outDir "official"
    $cacheFile = Join-Path $dir "official.json"
    $cached = $null
    if (Test-Path -LiteralPath $cacheFile) { try { $cached = Get-Content -LiteralPath $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json } catch {} }
    if ($CacheOnly) { return $cached }
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $menu = Get-OfficialText ($OfficialBase + "ArticleMenu.json") | ConvertFrom-Json
        $recent = (Get-Date).AddDays(-30).ToString("yyyy-MM-dd")
        $banners = @(); $reviews = @{}; $newFive = @(); $upcoming = @()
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
            if ($isMaint) { $newFive += Read-NewFiveStars $text $title; continue }
            $banners += Read-BannerNotice $text ([string]$a.startTime) $title
        }
        # a new 5-star runs alongside that version's Phase I banners (same dates and 4-stars)
        foreach ($nf in $newFive) {
            if (@($banners | Where-Object { $_.item -eq $nf.item -and $_.version -eq $nf.version -and @($_.five) -contains $nf.name }).Count) { continue }
            $ph = @($banners | Where-Object { $_.kind -eq 'featured' -and $_.item -eq $nf.item -and $_.version -eq $nf.version } | Sort-Object start)
            if (-not $ph.Count) { $upcoming += $nf; continue }   # announced, banner dates not out yet
            $banners += [pscustomobject]@{ kind = 'featured'; item = $nf.item; five = @($nf.name); four = @($ph[0].four); start = $ph[0].start; end = $ph[0].end; version = $nf.version }
        }
        # only new 5-stars of a version that has no banners yet (older notices whose banners weren't matched don't count)
        $vn = { param($v) $m = [regex]::Matches([string]$v, '\d+'); $x = 0; for ($i = 0; $i -lt [Math]::Min(3, $m.Count); $i++) { $x += [int]$m[$i].Value * @(1000000, 1000, 1)[$i] }; $x }
        $maxV = 0; foreach ($bn in $banners) { $maxV = [Math]::Max($maxV, (& $vn $bn.version)) }
        $upcoming = @($upcoming | Where-Object { (& $vn $_.version) -gt $maxV })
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
            $fresh = [string]$old.fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd")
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
    if ($CacheOnly -or ($old -and $fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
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
    if ($CacheOnly -or ($old -and $fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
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
# Weapon type (Broadblade, Sword, Pistols, Gauntlets, Rectifier) of every weapon and resonator, from the fandom wiki's
# categories, so a build only offers weapons the character can equip. Refreshed once a week.
function Get-WeaponTypes([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "weapon-types.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly -or ($old -and [string]$old.fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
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
# Cached in official\skill-trees.json as { trees: { key: [[label, stat, low, high] x2] }, chains: { key: [[name, text] x6] }, fetched }.
function Get-SkillTrees([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "skill-trees.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    if ($CacheOnly -or ($old -and $old.chains -and [string]$old.fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
    try {
        $enc = "https://api-v2.encore.moe/api/en/character"
        $out = [ordered]@{}; $chains = [ordered]@{}
        foreach ($c in @((Get-OfficialText $enc | ConvertFrom-Json).roleList)) {
            $nm = ([string]$c.Name) -replace '^Rover:\s*(.+)$', 'Rover ($1)'
            $k = Get-NameKey $nm
            if (-not $k -or $out.Contains($k)) { continue }
            try {
                $d = Get-OfficialText "$enc/$($c.Id)" | ConvertFrom-Json
                $rc = @($d.ResonantChain | Sort-Object { [int]$_.GroupIndex } | ForEach-Object {
                    , @((([string]$_.NodeName) -replace '\s+', ' ').Trim(), (([string]$_.AttributesDescription -replace '<[^>]+>', '') -replace '\s+', ' ').Trim()) })
                if ($rc.Count -eq 6 -and -not $chains.Contains($k)) { $chains[$k] = @($rc) }
                $nodes = @($d.SkillTree | ForEach-Object {
                    [pscustomobject]@{ id = [int]$_.Id; t = ([string]$_.PropertyNodeTitle -replace '\s*(\+|Up)\s*$', '' -replace 'Crit\.', 'Crit').Trim()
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
            } catch { }
            Start-Sleep -Milliseconds 150
        }
        if ($out.Count -lt 30) { throw "only $($out.Count) resonators came back" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        [pscustomobject]@{ trees = $out; chains = $chains; fetched = (Get-Date -Format "yyyy-MM-dd") } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load skill trees ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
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
    if ($CacheOnly -or ($old -and $fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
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
        $st = "[" + [char]0x2605 + [char]0x2606 + "]{5}"
        $rows = @([regex]::Matches($seg, "S([1-6]) ($st) - "))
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
function Get-UpcomingChars([string]$outDir, [switch]$CacheOnly) {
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
                $txt = [Net.WebUtility]::HtmlDecode($m.Groups[4].Value).Trim()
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
        $out = [pscustomobject]@{ chars = $list; icons = $icons; rel = $rel; fetched = (Get-Date -Format "yyyy-MM-dd HH:mm") }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load upcoming characters ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# currency pictures (Astrite, Lunite, Tides, Corals) from the wiki, saved once in official\items -> key = path from the page
function Get-ItemIcons([string]$outDir, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official", "items")
    $want = [ordered]@{ ast = "Astrite"; lun = "Lunite"; rt = "Radiant Tide"; ft = "Forging Tide"; lt = "Lustrous Tide"; osc = "Oscillated Coral"; ag = "Afterglow Coral" }
    $have = { param($k) @(Get-ChildItem -LiteralPath $dir -Filter "$k.*" -File -ErrorAction SilentlyContinue) }
    if (-not $CacheOnly -and @($want.Keys | Where-Object { -not (& $have $_).Count }).Count) {
        try {
            New-Item -ItemType Directory -Force $dir | Out-Null
            $ua = "Mozilla/5.0"   # the picture server refuses a full browser one
            $wc = New-Object Net.WebClient; $wc.Headers["User-Agent"] = $ua
            $titles = (@($want.Values) | ForEach-Object { "File:Item $_.png" }) -join "|"
            $j = [Text.Encoding]::UTF8.GetString($wc.DownloadData("https://wutheringwaves.fandom.com/api.php?action=query&prop=imageinfo&iiprop=url&iiurlwidth=64&format=json&titles=" + [uri]::EscapeDataString($titles))) | ConvertFrom-Json
            foreach ($pg in $j.query.pages.PSObject.Properties.Value) {
                $k = @($want.Keys | Where-Object { "File:Item $($want[$_]).png" -eq $pg.title })[0]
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
    foreach ($k in $want.Keys) { $f = @(& $have $k); if ($f.Count) { $out[$k] = "official/items/" + $f[0].Name } }
    return [pscustomobject]$out
}
function Get-Game8([string]$outDir, $wstats, $setFx, $echoList, [switch]$CacheOnly) {
    $dir = [IO.Path]::Combine($outDir, "official")
    $index = [IO.Path]::Combine($dir, "game8.json")
    $old = $null
    if (Test-Path -LiteralPath $index) { try { $old = Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }
    $G8V = 3   # raise when Read-G8Character reads something new, so the saved guides are fetched again
    if ($CacheOnly -or ($old -and [int]$old.v -ge $G8V -and [string]$old.fetched -gt (Get-Date).AddDays(-7).ToString("yyyy-MM-dd"))) { return $old }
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
        $out = [pscustomobject]@{ tiers = $tiers; chars = $chars; fetched = (Get-Date -Format "yyyy-MM-dd"); v = $G8V }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $index -Encoding UTF8
        return (Get-Content -LiteralPath $index -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch { Write-Host "Couldn't load game8 guides ($($_.Exception.Message)) - using the saved ones." -ForegroundColor DarkGray; return $old }
}
# Every picture also saved as a tiny script holding it as a data URL. The page loads these to draw the build
# card: browsers refuse to export a canvas that used pictures from file:// paths, but data URLs are fine.
function Write-ImageData([string]$outDir) {
    $iconDir = [IO.Path]::Combine($outDir, "icons")
    if (-not (Test-Path -LiteralPath $iconDir)) { return }
    $dataDir = [IO.Path]::Combine($iconDir, "data")
    New-Item -ItemType Directory -Force $dataDir | Out-Null
    $mime = @{ ".png" = "image/png"; ".webp" = "image/webp"; ".jpg" = "image/jpeg"; ".jpeg" = "image/jpeg"; ".gif" = "image/gif" }
    $files = @(Get-ChildItem -LiteralPath $iconDir -File)
    $up = [IO.Path]::Combine($outDir, "official", "upcoming")
    if (Test-Path -LiteralPath $up) { $files += @(Get-ChildItem -LiteralPath $up -File -Filter "el-*.png") }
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
    $wstats = Get-WeaponStats $outDir -CacheOnly
    $game8 = Get-Game8 $outDir $wstats $setFx $echoes -CacheOnly
    $trees = Get-SkillTrees $outDir -CacheOnly
    $codes = Get-RedeemCodes $outDir -CacheOnly
    $upd = Get-UpdateInfo $outDir -CacheOnly
    $leaks = Get-UpcomingChars $outDir -CacheOnly
    $items = Get-ItemIcons $outDir -CacheOnly
    if (-not $Quick) {
        try { $imgs = Sync-Images $outDir } catch { Write-Host "Images skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
        $setFx = Get-SonataSets $outDir
        $sonata = Get-SonataIcons $outDir
        $wtypes = Get-WeaponTypes $outDir
        $echoes = Get-EchoList $outDir
        $wstats = Get-WeaponStats $outDir
        $trees = Get-SkillTrees $outDir
        $codes = Get-RedeemCodes $outDir
        $upd = Get-UpdateInfo $outDir
        $script:UpdateInfo = $upd
        Set-Status "loading" "Checking game8 build guides..."
        $game8 = Get-Game8 $outDir $wstats $setFx $echoes
        Set-Status "loading" "Checking current banners..."
        $banners = Get-CurrentBanners $outDir
        Set-Status "loading" "Checking official banner notices..."
        $official = Get-OfficialData $outDir
        $leaks = Get-UpcomingChars $outDir
        $items = Get-ItemIcons $outDir
        Set-Status "loading" "Building report..."
    } else {
        $banners = Get-CurrentBanners $outDir -CacheOnly
        $official = Get-OfficialData $outDir -CacheOnly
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
    try { Write-ImageData $outDir } catch { Write-Host "Build card pictures skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    $thumbs = @{}
    try { $thumbs = Write-Thumbs $outDir $imgs.art } catch { Write-Host "Portrait thumbnails skipped: $($_.Exception.Message)" -ForegroundColor DarkGray }
    $stamp = [string](Get-Date).Ticks
    $data = [pscustomobject]@{ player = [string]$player; fresh = [bool]$Fresh; generated = (Get-Date -Format "yyyy-MM-dd HH:mm"); t = $stamp
                               accounts = $accounts; icons = $imgs.icons; art = $imgs.art; roster = $imgs.names; banners = $banners; official = $official
                               sonata = $sonata; wtypes = $wtypes; echoes = $echoes; thumbs = $thumbs; setFx = $setFx; wstats = $wstats; g8 = $game8; trees = $(if ($trees) { $trees.trees } else { $null }); chains = $(if ($trees -and $trees.chains) { $trees.chains } else { $null })
                               codes = $(if ($codes) { @($codes.codes) } else { @() })
                               app = [pscustomobject]@{ version = $AppVersion; repo = $UpdateRepo }; update = $upd; leaks = $leaks; items = $items }
    $json = ($data | ConvertTo-Json -Depth 8 -Compress).Replace('</', '<\/')
    Write-JsFile ([IO.Path]::Combine($outDir, "data.js")) ("window.__wuwaData(" + $json + ");")
    return $stamp
}

$ReportTemplate = @'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>WuWa Companion</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<script src="saved.js"></script>
<script>
// Settings, Collection edits, builds and plans are kept in wuwa-data\saved.js on the PC. If the browser's copy is
// missing (browsing data cleared) or older than that file, it's restored from the file before anything reads it.
(function () { try {
  var S = window.__wuwaSaved, ls = localStorage, stamp = +(ls.getItem("wuwa._stamp") || 0), k, i;
  if (S && S.data && +S.at > stamp) {
    for (i = ls.length - 1; i >= 0; i--) { k = ls.key(i); if (/^wuwa\.(?!_)/.test(k) && !(k in S.data)) ls.removeItem(k); }
    for (k in S.data) ls.setItem(k, S.data[k]);
    ls.setItem("wuwa._stamp", String(S.at));
  }
  // every later change is stamped, so the page knows the file needs writing
  var P = Storage.prototype, set0 = P.setItem, rm0 = P.removeItem;
  var touch = function (st, key) { if (st === localStorage && /^wuwa\.(?!_)/.test(key)) { set0.call(st, "wuwa._stamp", String(Date.now())); if (window.__wuwaDirty) window.__wuwaDirty(); } };
  P.setItem = function (key, v) { var old = this.getItem(key); set0.call(this, key, v); if (old !== String(v)) touch(this, key); };
  P.removeItem = function (key) { var had = this.getItem(key) !== null; rm0.call(this, key); if (had) touch(this, key); };
  // Another tab of this page changed something. This tab's copy is out of date now: it saves nothing more and reloads,
  // straight away if it's on screen, or when you come back to it. (Each run opens a new tab, and an old one left open
  // used to save its older Collection, builds or plans over the newer ones.)
  var stale = false, fresh = function () { if (stale && !document.hidden) { stale = false; location.reload(); } };
  addEventListener("storage", function (e) {
    if (e.storageArea !== localStorage || (e.key !== null && !/^wuwa\.(?!_)/.test(e.key))) return;
    if (!stale) { stale = true; window.__wuwaLog && __wuwaLog("tabs", "changed in another tab, reloading this one"); }
    setTimeout(fresh, 300);
  });
  document.addEventListener("visibilitychange", fresh);
  var set1 = P.setItem, rm1 = P.removeItem;
  P.setItem = function (key, v) { if (stale && this === localStorage && /^wuwa\.(?!_)/.test(key)) return; set1.call(this, key, v); };
  P.removeItem = function (key) { if (stale && this === localStorage && /^wuwa\.(?!_)/.test(key)) return; rm1.call(this, key); };
  // A small log of what went wrong on this page, for problem reports (Copy debug info in the footer):
  // the newest 50 entries from the last 14 days. File paths are cut down to the file name.
  window.__wuwaLog = function (kind, msg) {
    try {
      var L = JSON.parse(ls.getItem("wuwa._log") || "[]"), now = Date.now(), m = String(msg == null ? "" : msg).replace(/file:\/\/\/[^\s)]*\//g, "").slice(0, 800);
      L = L.filter(function (x) { return now - x.t < 14 * 864e5; });
      if (L.length && L[L.length - 1].k === kind && L[L.length - 1].m === m) L[L.length - 1].n = (L[L.length - 1].n || 1) + 1;
      else L.push({ t: now, k: kind, m: m });
      set0.call(ls, "wuwa._log", JSON.stringify(L.slice(-50)));
    } catch (e) { }
  };
  addEventListener("error", function (e) {
    if (!e.message) return;   // a picture that didn't load, not a script error
    __wuwaLog("error", e.message + (e.filename ? " @ " + e.filename + ":" + e.lineno + ":" + e.colno : "") + (e.error && e.error.stack ? "\n" + e.error.stack : ""));
  });
  addEventListener("unhandledrejection", function (e) { var r = e.reason; __wuwaLog("error", (r && (r.stack || r.message)) || r); });
} catch (e) { } })();
</script>
<script>try { var th = localStorage.getItem("wuwa.theme"); if (!/^(discord|navy|abyss|midnight|obsidian|graphite|tidal|twilight|aurora|light|paper|frost|blossom)$/.test(th || "")) th = "discord"; document.documentElement.dataset.theme = th; document.documentElement.classList.toggle("light", /^(light|paper|frost|blossom)$/.test(th)); } catch (e) { document.documentElement.dataset.theme = "discord"; }</script>
<style>
  :root{
    color-scheme:dark;
    --bg:oklch(14.08% .009 285.14);
    --card:oklch(19.41% .012 285.23);
    --header:oklch(19.74% .0103 285.16);
    --accent:oklch(27.42% .0175 285.27);
    --input:oklch(37.05% .021 285.07);
    --fg:oklch(92.35% .0112 285.65);
    --fg-75:color-mix(in oklab,var(--fg) 75%,transparent);
    --fg-50:color-mix(in oklab,var(--fg) 50%,transparent);
    --fg-10:color-mix(in oklab,var(--fg) 10%,transparent);
    --primary:oklch(83.3% .1642 83.42); --on-primary:#1d1600;
    --five:#ffd000; --five-soft:rgba(255,208,0,.12);
    --four:#c883ec; --four-soft:rgba(200,131,236,.12);
    --three:#7fa7ee;
    --good:#2f9e63; --mid:#b08a12; --bad:#c0443f;
    --good-t:#5fd394; --mid-t:#f0c85a; --bad-t:#ff7a74;
    --r:6px;
    --hl:inset 0 1px 0 rgba(255,255,255,.05),inset 0 0 0 1px rgba(255,255,255,.02),0 0 0 1px rgba(0,0,0,.15);
    --hl-lg:inset 0 1px 0 rgba(255,255,255,.08),inset 0 0 0 1px rgba(255,255,255,.04),0 0 0 1px rgba(0,0,0,.2),0 8px 24px rgba(0,0,0,.25);
  }
  /* ---------- colour themes (picked in the top bar, saved as wuwa.theme); 5/4-star gold and purple stay the same */
  :root[data-theme="discord"]{--bg:#1e1f22;--card:#2b2d31;--header:#232428;--accent:#3a3c42;--input:#4e5058;--fg:#dbdee1;--primary:#5865f2;--on-primary:#ffffff}
  :root[data-theme="navy"]{--bg:#0a1528;--card:#111f38;--header:#0e1b32;--accent:#1c2e4e;--input:#2b4066;--fg:#e3eaf5;--primary:#f5c451;--on-primary:#1d1600}
  :root[data-theme="abyss"]{--bg:#0a0e17;--card:#111827;--header:#0f1522;--accent:#1e2a3d;--input:#2e3d56;--fg:#e2e8f3;--primary:#6ea8ff;--on-primary:#071a38}
  :root[data-theme="midnight"]{--bg:#05070c;--card:#0d1119;--header:#0a0d14;--accent:#182030;--input:#26324a;--fg:#dfe5f0;--primary:#8fb4ff;--on-primary:#0a1730}
  :root[data-theme="obsidian"]{--bg:#000000;--card:#0e0e10;--header:#09090b;--accent:#1d1d21;--input:#2e2e34;--fg:#ececf0;--primary:#ffd000;--on-primary:#1d1600}
  :root[data-theme="graphite"]{--bg:#111214;--card:#18191c;--header:#16171a;--accent:#26282c;--input:#3a3c42;--fg:#e8e8e8;--primary:#f1f1f1;--on-primary:#141414}
  :root[data-theme="tidal"]{--bg:#0b1416;--card:#111d20;--header:#101c1f;--accent:#1c2c30;--input:#2b4146;--fg:#e3eef0;--primary:#4fd1c5;--on-primary:#06302c}
  :root[data-theme="twilight"]{--bg:#100d18;--card:#181424;--header:#15111f;--accent:#2a2340;--input:#3d3459;--fg:#ece8f6;--primary:#a98bff;--on-primary:#1d0f45}
  /* Aurora: colourful glows behind see-through cards, gradient accents */
  /* light themes: same variables, plus darker 5/4-star, rating and highlight colours so they read on a pale background */
  :root[data-theme="light"]{--bg:#f2f3f5;--card:#ffffff;--header:#ffffff;--accent:#e3e5e8;--input:#c7ccd1;--fg:#2e3338;--primary:#5865f2;--on-primary:#ffffff}
  :root[data-theme="paper"]{--bg:#f3efe6;--card:#fbf8f2;--header:#fbf8f2;--accent:#e7e0d1;--input:#cdc3ae;--fg:#2d2820;--primary:#a86a12;--on-primary:#ffffff}
  :root[data-theme="frost"]{--bg:#eaf0f6;--card:#f9fbfd;--header:#f9fbfd;--accent:#d9e3ee;--input:#b5c5d6;--fg:#1d2935;--primary:#2b78d0;--on-primary:#ffffff}
  :root[data-theme="blossom"]{--bg:#f7eff3;--card:#fffafc;--header:#fffafc;--accent:#efdde6;--input:#d9bccb;--fg:#33242c;--primary:#c94f86;--on-primary:#ffffff}
  :root.light{color-scheme:light;
    --five:#b07d00;--five-soft:rgba(176,125,0,.12);--four:#9149c7;--four-soft:rgba(145,73,199,.1);--three:#3b6fd0;
    --good-t:#1d8a50;--mid-t:#946a00;--bad-t:#c8332d;
    /* secondary text needs more ink on a pale background than on a dark one (50% would be under 3:1) */
    --fg-75:color-mix(in oklab,var(--fg) 86%,transparent);--fg-50:color-mix(in oklab,var(--fg) 68%,transparent);
    --hl:inset 0 0 0 1px rgba(0,0,0,.06),0 1px 2px rgba(0,0,0,.05);
    --hl-lg:inset 0 0 0 1px rgba(0,0,0,.07),0 8px 24px rgba(0,0,0,.1)}
  :root.light .subbar{box-shadow:inset 0 1px 0 var(--fg-10),0 2px 4px rgba(0,0,0,.05)}
  /* cards inside a panel sit on the page colour (in dark themes they use the lighter input colour) */
  :root.light :is(.fc,.tc,.tm-pull,.adv-echo,.sim-row){background:var(--bg)}
  /* text over character art gets a soft light halo instead of a dark shadow */
  :root.light .bfoot{filter:drop-shadow(0 0 4px var(--card)) drop-shadow(0 0 2px var(--card))}
  /* Collection art cards stay dark in every theme, like the game's own cards: the text on them uses the dark colours */
  :root.light .cv{--bg:#17171d;--fg:#ebebf0;--fg-75:rgba(235,235,240,.78);--fg-50:rgba(235,235,240,.6);--fg-10:rgba(235,235,240,.12);
                  --five:#ffd000;--four:#c883ec;--three:#7fa7ee;color:var(--fg);background-color:#17171d}
  :root.light .cv-bd{background:var(--primary);color:var(--on-primary)}
  :root[data-theme="aurora"]{--bg:#0d0b1e;--card:rgba(30,24,64,.6);--header:rgba(16,12,38,.72);--accent:rgba(140,120,240,.22);--input:#4a3f86;--fg:#f1edff;
    --primary:#ff7ad9;--on-primary:#2a0630;--grad:linear-gradient(90deg,#7c5cff,#ff5fa2 55%,#ffb86b)}
  :root[data-theme="aurora"] body{background:radial-gradient(55% 45% at 8% 0%,rgba(124,92,255,.38),transparent 70%),radial-gradient(45% 40% at 96% 8%,rgba(255,95,162,.3),transparent 70%),
    radial-gradient(60% 45% at 50% 100%,rgba(40,200,230,.22),transparent 70%),#0d0b1e;background-attachment:fixed}
  :root[data-theme="aurora"] .topbar{backdrop-filter:blur(14px)}
  :root[data-theme="aurora"] .pill.on,:root[data-theme="aurora"] .btn-pri{background:var(--grad);border-color:transparent}
  :root[data-theme="aurora"] .nav-ink,:root[data-theme="aurora"] .track i{background:var(--grad)}
  :root[data-theme="aurora"] .dd-menu,:root[data-theme="aurora"] .modal-box,:root[data-theme="aurora"] #tip{background:#1b1638}
  :root[data-theme="aurora"] .tile.hero .v{background:var(--grad);-webkit-background-clip:text;background-clip:text;color:transparent}
  /* switching themes fades the colours instead of snapping */
  :root.theme-fade *,:root.theme-fade *::before,:root.theme-fade *::after{transition:background-color .35s ease,color .35s ease,border-color .35s ease,fill .35s ease!important}
  .theme-dd .li-l img,.theme-dd .dd-btn img{border-radius:50%}
  .theme-dd li[data-v="light"]{border-top:1px solid var(--accent);margin-top:4px}
  *{box-sizing:border-box}
  html{scrollbar-color:var(--input) var(--bg);scrollbar-width:thin;scrollbar-gutter:stable}
  ::-webkit-scrollbar{width:10px;height:10px}
  ::-webkit-scrollbar-track{background:transparent}
  ::-webkit-scrollbar-thumb{background:var(--accent);border-radius:99px;border:3px solid transparent;background-clip:padding-box}
  ::-webkit-scrollbar-thumb:hover{background:var(--input);background-clip:padding-box;border:3px solid transparent}
  ::-webkit-scrollbar-corner{background:transparent}
  body{margin:0;background:var(--bg);color:var(--fg);
       font:14px/1.45 Inter,"Segoe UI Variable Text","Segoe UI",system-ui,sans-serif;-webkit-font-smoothing:antialiased}
  button{font:inherit;color:inherit}
  svg{flex:none}

  /* ---------- top bar */
  .topbar{overflow-x:clip;position:sticky;top:0;z-index:40;background:var(--header);box-shadow:0 10px 15px -3px rgba(0,0,0,.1),0 4px 6px -4px rgba(0,0,0,.1)}
  /* page container: grows with the window, max 1536px. Laptops (1280-1800 wide) keep a small margin
     instead of wuwatracker's wide side gutters, which squeezed the page into a narrow strip */
  .bar,.wrap{width:100%;margin-left:auto;margin-right:auto;padding-left:16px;padding-right:16px}
  @media (min-width:640px){.bar,.wrap{max-width:640px;padding-left:0;padding-right:0}}
  @media (min-width:768px){.bar,.wrap{max-width:calc(100vw - 32px);padding-left:16px;padding-right:16px}}
  @media (min-width:1280px){.bar,.wrap{max-width:max(min(100vw - 64px,1280px),min(100vw - 710px,1536px));padding-left:8px;padding-right:8px}}
  body{overflow-x:clip}
  .bar{display:flex;align-items:center;gap:24px}
  .subbar{box-shadow:inset 0 1px 0 var(--fg-10),0 2px 4px rgba(0,0,0,.15)}
  .bar.main{height:56px;gap:20px}
  .brand{display:flex;align-items:center;gap:10px;font-weight:700;font-size:15px;white-space:nowrap}
  .brand .mark{width:24px;height:24px;color:var(--fg)}
  .nav{display:flex;height:100%;margin-left:6px}
  .nav a{position:relative;display:flex;align-items:center;gap:8px;height:100%;padding:0 12px;color:var(--fg);text-decoration:none;font-size:14px}
  .nav a{color:var(--fg-75);transition:color .15s}
  .nav a:hover,.nav a.on{color:var(--fg)}
  .nav{position:relative}
  .nav a .nav-car{width:10px;height:10px;margin-left:-3px;opacity:.6;transition:transform .2s var(--ease),opacity .2s}
  .nav a.dd-open .nav-car{transform:rotate(180deg);opacity:1}
  /* ---------- Extras: WuWa Wrapped, Convene Simulator, Achievements */
  #exTabs{gap:10px}
  #exTabs .pill{height:40px;padding:0 18px;font-size:15px;border-radius:calc(var(--r) + 2px)}
  @media (max-width:520px){.ex-long{display:none}}
  .pill.dot::after{content:"";width:6px;height:6px;border-radius:50%;background:var(--primary);display:inline-block;margin-left:7px;animation:rise .4s var(--ease) backwards}
  @media (max-width:860px){.head-right:has(> #exTabs){flex:1 1 100%}#exTabs{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));width:100%;gap:8px}#exTabs .pill{justify-content:center;height:38px;padding:0 8px;font-size:14px}}
  .wr-top{display:flex;justify-content:space-between;align-items:center;gap:12px;margin-bottom:16px;flex-wrap:wrap}
  .wr-top .btn-pri{display:inline-flex;align-items:center;gap:7px;height:36px}
  .wr-top .btn-pri svg{width:16px;height:16px}
  .wr-png-note:empty{display:none}
  .wr-cover{position:relative;overflow:hidden;border-radius:calc(var(--r) * 2);padding:40px 44px;background:linear-gradient(135deg,#0c1020,#151230 55%,#1d1426);color:#fff;
    display:grid;grid-template-columns:minmax(0,1fr) auto;gap:32px;align-items:end;box-shadow:var(--hl)}
  .wr-glow{position:absolute;inset:-10%;pointer-events:none;background:radial-gradient(40% 50% at 85% 5%,rgba(255,200,60,.26),transparent 70%),radial-gradient(40% 55% at 5% 100%,rgba(170,110,255,.24),transparent 70%);animation:wrGlow 9s ease-in-out infinite alternate}
  @keyframes wrGlow{to{transform:translate3d(-4%,3%,0) scale(1.08)}}
  .wr-cover-t{position:relative;min-width:0}
  .wr-kick{font-size:13px;font-weight:800;letter-spacing:.2em;text-transform:uppercase;color:#ffd25a}
  .wr-cover h2{font-size:clamp(64px,9vw,128px);line-height:1;font-weight:900;margin:8px 0 12px;letter-spacing:-.02em;color:#fff}
  .wr-cover p{margin:0;color:rgba(255,255,255,.75);font-size:16px}
  .wr-cover p b{color:#ffd25a}
  .wr-stats{position:relative;display:grid;grid-template-columns:repeat(2,minmax(150px,1fr));gap:12px}
  .wr-stats > div{background:rgba(255,255,255,.07);border:1px solid rgba(255,255,255,.08);border-radius:14px;padding:14px 18px;display:flex;flex-direction:column;gap:2px;backdrop-filter:blur(4px)}
  .wr-stats b{font-size:30px;line-height:36px;font-weight:800;font-variant-numeric:tabular-nums}
  .wr-stats b.g{color:#ffd25a}
  .wr-stats b.p{color:#d8a6f7}
  .wr-stats span{font-size:12.5px;color:rgba(255,255,255,.65);display:flex;align-items:center;gap:5px}
  .wr-cover .qi{background:rgba(255,255,255,.12);color:rgba(255,255,255,.8);border-color:transparent}
  @media (max-width:860px){.wr-cover{grid-template-columns:1fr;padding:28px 24px;gap:22px}}
  .wr-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(300px,100%),1fr));gap:16px;margin-top:16px}
  .wr-card{background:var(--card);border-radius:var(--r);box-shadow:var(--hl);padding:20px 22px;display:flex;flex-direction:column;gap:14px;min-width:0;transition:transform .22s var(--ease),box-shadow .22s}
  .wr-card:hover{transform:translateY(-2px)}
  .wr-card.wide{grid-column:span 2}
  @media (max-width:700px){.wr-card.wide{grid-column:auto}}
  .wr-h{font-size:12.5px;font-weight:700;color:var(--fg-50);text-transform:uppercase;letter-spacing:.08em;display:flex;align-items:center;justify-content:space-between;gap:10px}
  .wr-n{font-size:22px;line-height:24px;color:var(--five);letter-spacing:0}
  .wr-avs{display:flex;flex-wrap:wrap;gap:12px}
  .wr-avs .av{--s:56px}
  .wr-foot{margin:auto 0 0;font-size:13px;color:var(--fg-75);display:flex;align-items:center;gap:5px;flex-wrap:wrap}
  .wr-foot b{color:var(--fg)}
  .wr-hero{display:flex;align-items:center;gap:16px;min-width:0}
  .wr-hero img{width:84px;height:104px;border-radius:14px;object-fit:cover;object-position:top;background:#141a2e;flex:none;box-shadow:0 6px 18px rgba(0,0,0,.25)}
  .wr-hero-t{display:flex;flex-direction:column;gap:3px;min-width:0}
  .wr-hero-t > b{font-size:20px;line-height:24px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .wr-hero-t span{font-size:14px;color:var(--fg-75)}
  .wr-hero-t span b{color:var(--fg);font-size:18px}
  .wr-hero-t small{font-size:12.5px;color:var(--fg-50)}
  .luck .wr-hero img{box-shadow:0 0 0 2px var(--five),0 6px 18px rgba(0,0,0,.25)}
  .wr-big{display:flex;align-items:baseline;gap:8px}
  .wr-big span{font-size:44px;line-height:48px;font-weight:800;font-variant-numeric:tabular-nums}
  .wr-big i{font-style:normal;color:var(--fg-50);margin-right:14px}
  .wr-coins{display:flex;flex-wrap:wrap;gap:6px}
  .wr-coins i{width:18px;height:18px;border-radius:50%;background:var(--good);box-shadow:inset 0 -2px 0 rgba(0,0,0,.18);animation:coinIn .45s var(--ease) backwards;animation-delay:calc(var(--i) * 45ms)}
  .wr-coins i.lost{background:var(--bad)}
  @keyframes coinIn{from{opacity:0;transform:scale(.2) rotateY(180deg)}}
  .wr-bars{display:grid;grid-template-columns:repeat(12,minmax(0,1fr));gap:6px;height:130px}
  .wr-bar{display:flex;flex-direction:column;justify-content:flex-end;align-items:stretch;gap:5px;min-width:0}
  .wr-bar i{display:block;height:calc(var(--h) * .82);min-height:3px;border-radius:6px 6px 2px 2px;background:color-mix(in oklab,var(--primary) 34%,transparent);transform-origin:bottom;animation:barUp .7s var(--ease) backwards;animation-delay:calc(var(--i) * 40ms)}
  .wr-bar.top i{background:var(--primary)}
  .wr-bar span{font-size:11px;line-height:14px;color:var(--fg-50);text-align:center}
  @keyframes barUp{from{transform:scaleY(0)}}
  .wr-pct{display:flex;align-items:center;gap:14px}
  .wr-pct b{font-size:48px;line-height:52px;font-weight:800;color:var(--five);font-variant-numeric:tabular-nums}
  .wr-pct span{font-size:13px;color:var(--fg-75)}
  .wr-badges{display:flex;flex-wrap:wrap;gap:8px}
  .sim-opts{display:flex;align-items:center;gap:10px;flex-wrap:wrap}
  .sim-dd{min-width:230px}
  .sim-stage{position:relative;border-radius:calc(var(--r) * 1.5);background:radial-gradient(ellipse at 50% 0%,color-mix(in oklab,var(--primary) 9%,var(--bg)),var(--bg) 70%);box-shadow:var(--hl);
    padding:24px;min-height:320px;display:flex;flex-direction:column;justify-content:center;overflow:hidden}
  .sim-stage.gold::before,.sim-stage.purple::before{content:"";position:absolute;inset:-20%;pointer-events:none;background:radial-gradient(circle at 50% 50%,rgba(255,208,0,.5),transparent 60%);animation:simFlash 1.3s ease-out forwards}
  .sim-stage.purple::before{background:radial-gradient(circle at 50% 50%,rgba(200,131,236,.42),transparent 60%)}
  @keyframes simFlash{0%{opacity:0;transform:scale(.5)}25%{opacity:1}100%{opacity:0;transform:scale(1.3)}}
  .sim-cards{position:relative;display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:14px;max-width:900px;margin:0 auto;width:100%;cursor:pointer}
  .sim-cards.few{grid-template-columns:repeat(var(--n),minmax(0,180px));justify-content:center}
  @media (min-width:1800px){.sim-cards{max-width:1120px}}
  @media (max-width:700px){.sim-cards:not(.few){grid-template-columns:repeat(3,minmax(0,1fr))}.sim-cards{gap:10px}.sim-stage{padding:16px}}
  .sim-card{perspective:900px;aspect-ratio:3 / 4;min-width:0}
  .sim-in{position:relative;width:100%;height:100%;transform-style:preserve-3d}
  .sim-cards.flip:not(.shown) .sim-in{animation:simFlip .7s var(--ease) backwards;animation-delay:calc(260ms + var(--i) * 110ms)}
  .sim-cards.flip:not(.shown) .sim-card{animation:rise .35s var(--ease) backwards;animation-delay:calc(var(--i) * 30ms)}
  @keyframes simFlip{from{transform:rotateY(180deg)}}
  .sim-back,.sim-front{position:absolute;inset:0;border-radius:14px;backface-visibility:hidden;-webkit-backface-visibility:hidden;overflow:hidden}
  .sim-back{transform:rotateY(180deg);background:linear-gradient(145deg,#1b2140,#2a2050);display:grid;place-items:center;border:1px solid rgba(255,255,255,.14)}
  .sim-back span{font-size:34px;color:rgba(255,255,255,.35)}
  .sim-front{background:#141a2e;border:2px solid rgba(127,167,238,.55)}
  .sim-card.q4 .sim-front{border-color:#c883ec;box-shadow:0 0 18px rgba(200,131,236,.35)}
  .sim-card.q5 .sim-front{border-color:#ffd000;box-shadow:0 0 0 1px rgba(255,208,0,.4),0 0 28px rgba(255,208,0,.45)}
  .sim-card.q5 .sim-front::after{content:"";position:absolute;inset:0;pointer-events:none;background:linear-gradient(115deg,transparent 35%,rgba(255,255,255,.32) 50%,transparent 65%);background-size:260% 100%;animation:simShine 2.6s ease-in-out infinite}
  @keyframes simShine{from{background-position:160% 0}to{background-position:-100% 0}}
  .sim-card.off .sim-front{border-color:rgba(255,208,0,.55);box-shadow:none}
  .sim-front img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;object-position:top}
  .sim-front img.wp{object-fit:contain;padding:12% 10% 34%}
  .sim-ph{position:absolute;inset:0;display:grid;place-items:center;font-size:40px;color:rgba(255,255,255,.22)}
  .sim-cap{position:absolute;left:0;right:0;bottom:0;padding:24px 10px 9px;background:linear-gradient(transparent,rgba(8,10,20,.94) 48%);color:#fff;display:flex;flex-direction:column;gap:1px}
  .sim-st{font-size:10px;letter-spacing:1px;color:#9dbcf2}
  .sim-card.q4 .sim-st{color:#d8a6f7}
  .sim-card.q5 .sim-st{color:#ffd000}
  .sim-cap b{font-size:13px;line-height:16px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .sim-cap small{font-size:11px;color:rgba(255,255,255,.72)}
  .sim-empty{text-align:center;color:var(--fg-50);max-width:420px;margin:0 auto}
  .sim-empty span{font-size:46px;color:var(--five);opacity:.55;display:block;animation:simPulse 2.4s ease-in-out infinite}
  @keyframes simPulse{50%{transform:scale(1.15) rotate(15deg);opacity:.85}}
  .sim-empty p{margin:8px 0 0}
  .sim-sum{position:relative;margin:0 0 16px;text-align:center;color:var(--fg-75)}
  .sim-btns{display:flex;gap:10px;flex-wrap:wrap;margin:16px 0;align-items:center}
  .sim-btns .btn-sm,.sim-btns .btn-pri{height:38px;padding:0 18px;font-size:14px}
  .sim-gap{flex:1}
  .sim-dbl{position:absolute;left:50%;top:10px;z-index:3;display:flex;align-items:center;gap:8px;padding:6px 16px;border-radius:99px;font-weight:800;font-size:15px;letter-spacing:.02em;white-space:nowrap;
    color:#1b1405;background:linear-gradient(90deg,#ffd76a,#ffb627,#ffd76a);background-size:200% 100%;box-shadow:0 6px 24px rgba(255,190,40,.45);
    transform:translateX(-50%);animation:simDbl .55s var(--ease) var(--d,1.5s) backwards,simDblShine 2.4s linear calc(var(--d,1.5s) + .5s) infinite}
  .sim-dbl span{font-size:12px;letter-spacing:1px}
  .sim-more{font-size:12px;font-weight:500;color:var(--fg-50);margin-left:8px}
  .sim-dbl small{font-size:11.5px;font-weight:700;padding-left:8px;margin-left:2px;border-left:1.5px solid rgba(27,20,5,.3)}
  @keyframes simDbl{from{opacity:0;transform:translateX(-50%) translateY(-10px) scale(.7)}}
  @keyframes simDblShine{to{background-position:-200% 0}}
  .sim-tiles{display:grid;grid-template-columns:repeat(var(--c,4),minmax(0,1fr));gap:10px}
  @media (max-width:700px){.sim-tiles{grid-template-columns:repeat(2,minmax(0,1fr))}}
  .tile .v.g{color:var(--five)}
  .tile .v.p{color:var(--four)}
  .sim-tiles .tile{min-width:0}
  .sim-tiles .v.txt{font-size:20px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .sim-tiles .tile .s{display:block;margin-top:2px;font-size:12px;color:var(--fg-50);font-variant-numeric:tabular-nums}
  .sim-hist{display:flex;flex-wrap:wrap;gap:8px}
  .sim-h{display:inline-flex;align-items:center;gap:8px;padding:5px 14px 5px 5px;border-radius:999px;background:var(--bg);box-shadow:var(--hl);animation:rise .4s var(--ease) backwards}
  .sim-h img{width:30px;height:30px;border-radius:50%;object-fit:cover;background:var(--accent)}
  .sim-h b{font-size:13px}
  .sim-h small{font-size:11.5px;color:var(--fg-50)}
  .sim-h.off{opacity:.6}
  .sim-panel .pn-h{margin:20px 0 10px}
  .ach-sum{display:grid;grid-template-columns:auto auto minmax(120px,1fr);align-items:center;gap:10px;margin-bottom:18px}
  .ach-sum b{font-size:28px;line-height:32px;font-weight:800}
  .ach-sum span{color:var(--fg-75)}
  .ach-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:12px}
  .ach-card{position:relative;display:flex;gap:14px;align-items:center;padding:14px 16px;border-radius:var(--r);background:var(--bg);box-shadow:var(--hl);min-width:0;transition:transform .22s var(--ease),box-shadow .22s}
  .ach-card:hover{transform:translateY(-2px)}
  .ach-card.new{box-shadow:var(--hl),0 0 0 1px color-mix(in oklab,var(--primary) 55%,transparent)}
  .ach-card.off .ach-t b{color:var(--fg-75)}
  .ach-b{flex:none;width:54px;height:54px;border-radius:50%;display:grid;place-items:center;box-shadow:inset 0 -3px 0 rgba(0,0,0,.18),0 3px 10px rgba(0,0,0,.22)}
  .ach-b svg{width:26px;height:26px}
  .ach-b.bronze{background:linear-gradient(145deg,#eab48a,#9a5a33);color:#fff4ea}
  .ach-b.silver{background:linear-gradient(145deg,#f3f6fa,#97a3b3);color:#36404d}
  .ach-b.gold{background:linear-gradient(145deg,#ffe58a,#c98a12);color:#5a3a00}
  .ach-b.prism{background:conic-gradient(from 30deg,#ff9ad5,#ffd36e,#8ef0c2,#8ab8ff,#c79bff,#ff9ad5);color:#2a1b3d;animation:achPrism 6s linear infinite}
  @keyframes achPrism{to{filter:hue-rotate(360deg)}}
  .ach-b.off{background:var(--accent);color:var(--fg-50);box-shadow:none;animation:none}
  .ach-b.sm{width:36px;height:36px}
  .ach-b.sm svg{width:18px;height:18px}
  .ach-t{display:flex;flex-direction:column;gap:2px;min-width:0;flex:1}
  .ach-t b{font-size:14.5px;line-height:19px}
  .ach-t span{font-size:12.5px;line-height:17px;color:var(--fg-75)}
  .ach-t small{font-size:11.5px;color:var(--fg-50)}
  .ach-prog{display:flex;align-items:center;gap:8px;margin-top:4px}
  .ach-prog .track{flex:1}
  .ach-new{position:absolute;top:10px;right:12px;font-size:10.5px;font-weight:800;line-height:16px;padding:0 7px;border-radius:99px;background:var(--primary);color:var(--on-primary);animation:rise .4s var(--ease) backwards}
  @media (max-width:560px){.ach-grid,.wr-grid{grid-template-columns:1fr}.sim-dd{min-width:0;flex:1 1 100%}}
  /* ---------- quick search and What's new */
  .qs-btn{display:inline-flex;align-items:center;gap:8px;height:32px;padding:0 8px 0 10px;border-radius:8px;border:1px solid var(--accent);background:var(--bg);color:var(--fg-50);font:inherit;font-size:13px;cursor:pointer;flex:none;transition:color .15s,border-color .15s,background .15s}
  .qs-btn:hover{color:var(--fg);border-color:var(--input)}
  .qs-btn svg{width:15px;height:15px}
  .qs-btn kbd,.qs-hint kbd{font:inherit;font-size:11px;font-weight:600;line-height:18px;padding:0 6px;border-radius:5px;background:var(--accent);color:var(--fg-75)}
  @media (max-width:1500px){.qs-btn .qs-l,.qs-btn kbd{display:none}.qs-btn{padding:0;width:32px;justify-content:center}}
  .qs.modal{align-items:flex-start;padding-top:min(14vh,120px)}
  .qs-box{width:min(640px,100%);background:var(--card);border:1px solid var(--accent);border-radius:14px;box-shadow:0 24px 64px rgba(0,0,0,.55);overflow:hidden;display:flex;flex-direction:column;max-height:min(70vh,620px)}
  .qs-in{display:flex;align-items:center;gap:12px;padding:0 18px;border-bottom:1px solid var(--accent)}
  .qs-in > svg{width:20px;height:20px;color:var(--fg-50);flex:none}
  .qs-in input{flex:1;min-width:0;height:58px;border:0;background:transparent;color:var(--fg);font:inherit;font-size:17px;outline:none}
  .qs-in input::placeholder{color:var(--fg-50)}
  .qs-list{overflow:auto;padding:8px}
  .qs-head{font-size:11.5px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--fg-50);padding:6px 10px 4px}
  .qs-it{display:grid;grid-template-columns:36px minmax(0,1fr) auto;align-items:center;gap:12px;width:100%;padding:7px 10px;border:0;border-radius:10px;background:transparent;color:var(--fg);font:inherit;text-align:left;cursor:pointer;transition:background .12s}
  .qs-it.on{background:var(--fg-10)}
  .qs-ic{width:36px;height:36px;border-radius:9px;display:grid;place-items:center;background:var(--accent);color:var(--fg-75);overflow:hidden}
  .qs-ic svg{width:17px;height:17px}
  .qs-ic.pic{border-radius:50%}
  .qs-ic img{width:100%;height:100%;object-fit:cover}
  .qs-it.on .qs-ic:not(.pic){background:color-mix(in oklab,var(--primary) 20%,var(--accent));color:var(--primary)}
  .qs-t{display:flex;flex-direction:column;min-width:0}
  .qs-t b{font-size:14.5px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .qs-t b mark{background:none;color:var(--primary)}
  .qs-t small{font-size:12px;color:var(--fg-50);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .qs-k{font-size:11px;font-weight:600;color:var(--fg-50);padding:2px 8px;border-radius:99px;background:var(--accent)}
  .qs-none{padding:28px 12px;text-align:center;color:var(--fg-50)}
  .qs-hint{display:flex;gap:16px;padding:9px 16px;border-top:1px solid var(--accent);font-size:12px;color:var(--fg-50)}
  .qs-hint span{display:inline-flex;align-items:center;gap:5px}
  @media (max-width:560px){.qs.modal{padding:12px}.qs-hint{display:none}.qs-k{display:none}.qs-it{grid-template-columns:36px minmax(0,1fr)}}
  .qs.modal:not([hidden]) .qs-box{animation:qsIn .22s var(--ease)}
  .qs.modal.closing .qs-box{animation:boxOut .16s ease forwards}
  @keyframes qsIn{from{opacity:0;transform:translateY(-10px) scale(.98)}}
  .wn-box{width:min(620px,100%)}
  .wn-v{font-size:12px;font-weight:700;padding:2px 9px;border-radius:99px;background:color-mix(in oklab,var(--primary) 18%,transparent);color:var(--primary);vertical-align:3px;margin-left:6px}
  .wn-list{display:flex;flex-direction:column;gap:6px;padding-top:12px}
  .wn-it{display:grid;grid-template-columns:28px minmax(0,1fr) 16px;gap:12px;align-items:center;padding:10px 12px;border-radius:10px;color:var(--fg);text-decoration:none;background:var(--bg);box-shadow:var(--hl);animation:rise .4s var(--ease) backwards;animation-delay:calc(120ms + var(--i) * 45ms);transition:transform .18s var(--ease),background .15s}
  a.wn-it:hover{transform:translateX(3px);background:var(--fg-10)}
  .wn-n{width:28px;height:28px;border-radius:50%;display:grid;place-items:center;font-size:12.5px;font-weight:800;background:color-mix(in oklab,var(--primary) 18%,transparent);color:var(--primary)}
  .wn-it b{display:block;font-size:14px}
  .wn-it small{display:block;font-size:12.5px;line-height:17px;color:var(--fg-75)}
  /* each change: an icon and a tag for its kind (New / Improved / Fixed), the title and text lined up on the left */
  .wn-it.k-new{--c:var(--primary)} .wn-it.k-imp{--c:var(--four)} .wn-it.k-fix{--c:var(--good-t)}
  .wn-it[class*="k-"]{grid-template-columns:32px minmax(0,1fr) 16px;align-items:start;padding:12px 14px}
  .wn-it[class*="k-"] .wn-go{align-self:center}
  .wn-ic{width:32px;height:32px;border-radius:9px;display:grid;place-items:center;color:var(--c);background:color-mix(in oklab,var(--c) 15%,transparent)}
  .wn-ic svg{width:17px;height:17px}
  @media (max-width:520px){ .wn-it[class*="k-"]{grid-template-columns:28px minmax(0,1fr);gap:10px;padding:10px} .wn-it[class*="k-"] .wn-go{display:none} .wn-ic{width:28px;height:28px;border-radius:8px} .wn-ic svg{width:15px;height:15px} .wn-tag{padding:2px 6px;font-size:9.5px} }
  .wn-h{display:flex;align-items:flex-start;gap:10px;margin-bottom:2px}
  .wn-h b{flex:1;min-width:0}
  .wn-tag{flex:none;margin-top:1px;padding:2px 8px;border-radius:99px;font-size:10.5px;font-weight:800;letter-spacing:.05em;text-transform:uppercase;color:var(--c);background:color-mix(in oklab,var(--c) 15%,transparent)}
  .wn-go{width:16px;height:16px;color:var(--fg-50)}
  .wn-foot{display:flex;justify-content:flex-end;padding-top:16px}
  .wn-foot .btn-pri{height:36px;padding:0 20px}
  /* ---------- hover cards (resonators, weapons, echoes) */
  #tip.hc{min-width:250px;max-width:300px}
  .hc-top{display:grid;grid-template-columns:44px minmax(0,1fr) auto;align-items:center;gap:10px}
  .hc-pic{width:44px;height:44px;border-radius:50%;overflow:hidden;background:var(--accent);box-shadow:0 0 0 1.5px var(--fg-10)}
  .hc-pic.q5{box-shadow:0 0 0 1.5px color-mix(in oklab,var(--five) 70%,transparent)}
  .hc-pic.q4{box-shadow:0 0 0 1.5px color-mix(in oklab,var(--four) 70%,transparent)}
  .hc-pic.wp,.hc-pic.ec{border-radius:10px}
  .hc-pic img{width:100%;height:100%;object-fit:cover}
  .hc-pic.wp img,.hc-pic.ec img{object-fit:contain;padding:3px}
  .hc-id{display:grid;min-width:0}
  .hc-id b{font-size:14px;line-height:18px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .hc-id small{display:flex;align-items:center;flex-wrap:wrap;gap:4px;font-size:11.5px;line-height:16px;color:var(--fg-75)}
  .hc-id small img{width:13px;height:13px;margin-left:4px}
  .hc-st{font-size:10px;letter-spacing:.5px}
  .hc-st.q5{color:var(--five)} .hc-st.q4{color:var(--four)}
  .hc-seq{font-size:11px;font-weight:800;padding:2px 8px;border-radius:99px;background:color-mix(in oklab,var(--primary) 18%,transparent);color:var(--primary);white-space:nowrap}
  .hc-seq.no{font-weight:600;background:var(--accent);color:var(--fg-50)}
  .hc-rows{display:grid;gap:6px;margin-top:10px;padding-top:10px;border-top:1px solid var(--accent)}
  .hc-row{display:grid;grid-template-columns:64px minmax(0,1fr);align-items:center;gap:8px;font-size:12px}
  .hc-row > span{color:var(--fg-50)}
  .hc-row > b{display:flex;align-items:center;flex-wrap:wrap;gap:6px;font-weight:600;min-width:0}
  .hc-row > b small{font-weight:500;color:var(--fg-75)}
  .hc-row > b.dim{color:var(--fg-50);font-weight:500}
  .hc-w img{width:20px;height:20px;object-fit:contain}
  .hc-els{gap:8px !important}
  .hc-els i{display:inline-flex;align-items:center;gap:3px;font-style:normal}
  .hc-els img{width:14px;height:14px}
  .hc-users img{width:22px;height:22px;border-radius:50%;object-fit:cover;background:var(--accent);margin-right:-4px;box-shadow:0 0 0 2px var(--card)}
  .hc-ecs{display:flex;gap:6px;padding-top:2px}
  .hc-ecs img,.hc-ecs i{width:30px;height:30px;border-radius:8px;background:var(--accent);object-fit:contain;padding:2px}
  .hc-fx{margin:0;font-size:11.5px;line-height:16px;color:var(--fg-75)}
  .hc-fx small{display:block;font-size:10.5px;font-weight:700;letter-spacing:.04em;text-transform:uppercase;color:var(--fg-50);margin-bottom:2px}
  .hc-tag{margin-top:10px;font-size:11px;font-weight:700;text-align:center;padding:4px;border-radius:6px;color:var(--five);background:color-mix(in oklab,var(--five) 14%,transparent)}
  .hc-mains{display:grid;gap:3px;margin-top:10px;padding-top:9px;border-top:1px solid var(--accent)}
  .hc-main{display:flex;justify-content:space-between;gap:10px;font-size:12.5px;font-weight:700}
  .hc-main.sec{font-weight:500;color:var(--fg-75);font-size:12px}
  .hc-subs{display:grid;gap:4px;margin-top:8px;padding-top:8px;border-top:1px solid var(--accent)}
  .hc-sub{display:grid;grid-template-columns:minmax(0,1fr) 40px 48px;align-items:center;gap:8px;font-size:12px}
  .hc-sub span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:var(--fg-75)}
  .hc-sub b{text-align:right;font-variant-numeric:tabular-nums}
  .hc-roll{display:block;height:4px;border-radius:2px;background:var(--accent);overflow:hidden}
  .hc-roll i{display:block;height:100%;border-radius:2px;background:var(--fg-50)}
  .hc-roll.hi i{background:var(--four)}
  .hc-roll.top i{background:var(--five)}
  .hc-cv{margin-top:8px;font-size:11.5px;color:var(--fg-75);text-align:right}
  .hc-cv b{color:var(--fg)}
  /* ---------- echoes from screenshots */
  .ei-box{width:min(940px,100%)}
  .ei-drop{display:flex;align-items:center;justify-content:center;gap:14px;min-height:220px;margin-top:14px;padding:24px;border-radius:12px;border:2px dashed var(--input);color:var(--fg-75);text-align:left;cursor:pointer;transition:border-color .15s,background .15s,color .15s}
  .ei-drop:hover,body.ei-drag .ei-drop{border-color:var(--primary);color:var(--fg);background:color-mix(in oklab,var(--primary) 6%,transparent)}
  .ei-drop > svg{width:34px;height:34px;flex:none;color:var(--primary)}
  .ei-drop b{display:block;font-size:16px}
  .ei-drop small{display:block;font-size:13px;color:var(--fg-50);margin-top:2px}
  .ei-drop.sm{min-height:0;padding:10px 14px;margin-top:16px;justify-content:flex-start}
  .ei-drop.sm > svg{width:20px;height:20px}
  .ei-drop.sm b{font-size:13.5px;font-weight:600}
  .ei-nav{display:flex;gap:8px;overflow-x:auto;padding:12px 0 4px}
  .ei-th{flex:none;width:58px;height:44px;padding:0;border-radius:8px;border:2px solid transparent;background:var(--bg);overflow:hidden;cursor:pointer;opacity:.6;transition:opacity .15s,border-color .15s}
  .ei-th img{width:100%;height:100%;object-fit:cover}
  .ei-th.on{opacity:1;border-color:var(--primary)}
  .ei-th.err,.ei-th.none{border-color:var(--bad, #c0392f)}
  .ei-th{position:relative;animation:eiThIn .35s var(--ease)}
  @keyframes eiThIn{from{opacity:0;transform:translateY(6px) scale(.9)}}
  .ei-tag{position:absolute;left:3px;bottom:3px;min-width:16px;height:16px;padding:0 4px;border-radius:5px;background:rgba(0,0,0,.72);color:#fff;font-size:10.5px;line-height:16px;text-align:center}
  .ei-th.sure .ei-tag{background:var(--good);color:#06130a}
  .ei-th.chk .ei-tag{background:var(--five);color:#1a1300}
  .ei-th.read::after{content:"";position:absolute;inset:0;background:linear-gradient(100deg,transparent 30%,rgba(255,255,255,.28) 50%,transparent 70%) 0 0/300% 100%;animation:shim 1.1s linear infinite}
  .ei-dropw{display:flex;flex-direction:column;gap:10px}
  .ei-dropw.sm{flex-direction:row;align-items:stretch;gap:12px}
  .ei-dropw.sm .ei-drop{flex:1;min-width:0;margin-top:16px}
  .ei-dropw.sm .ei-auto{margin-top:16px}
  .ei-drop.sm small{margin-top:0}
  .ei-auto{display:flex;align-items:center;align-self:flex-start}
  .ei-btns kbd{margin-left:8px;padding:1px 5px;border-radius:4px;font:inherit;font-size:10.5px;font-weight:700;background:color-mix(in oklab,var(--on-primary) 14%,transparent);opacity:.75}
  @media (max-width:640px){.ei-dropw.sm{flex-direction:column;gap:0}.ei-btns kbd{display:none}}
  .ei-main{display:grid;grid-template-columns:minmax(0,.9fr) minmax(0,1.1fr);gap:20px;margin-top:12px;align-items:start}
  .ei-pic{position:sticky;top:0;border-radius:10px;overflow:hidden;background:var(--bg);box-shadow:var(--hl);cursor:zoom-in;max-height:62vh}
  .ei-pic img{display:block;width:100%;height:auto;max-height:62vh;object-fit:contain}
  .ei-pic.big{cursor:zoom-out;max-height:none;grid-column:1 / -1}
  .ei-pic.big img{max-height:none}
  .ei-main:has(.ei-pic.big){grid-template-columns:minmax(0,1fr)}
  .ei-busy{display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;min-height:220px;text-align:center;color:var(--fg-75)}
  .ei-busy .track{width:min(260px,80%);height:6px;border-radius:3px;background:var(--accent);overflow:hidden}
  .ei-busy .track i{display:block;height:100%;background:var(--primary);transition:width .25s}
  .ei-form{display:grid;gap:12px}
  .ei-row{display:grid;grid-template-columns:auto minmax(0,1fr);gap:12px}
  .ei-f{display:grid;gap:5px;min-width:0}
  .ei-f > span{display:flex;align-items:center;gap:6px;font-size:12px;font-weight:600;color:var(--fg-50)}
  .ei-chk{display:inline-grid;place-items:center;width:15px;height:15px;border-radius:50%;font-style:normal;font-size:10px;font-weight:800;color:#1b1405;background:var(--five);flex:none}
  .ei-f.warn .dd-btn,.ei-sub.warn .dd-btn{box-shadow:0 0 0 1.5px color-mix(in oklab,var(--five) 70%,transparent)}
  .ei-dd{min-width:0;width:100%}
  .ei-subs{display:grid;gap:6px}
  .ei-sub{display:grid;grid-template-columns:minmax(0,1fr) 104px 15px;gap:6px;align-items:center}
  .ei-sub:not(.warn){grid-template-columns:minmax(0,1fr) 104px}
  .ei-dest{display:grid;gap:8px}
  .ei-dest .pills{justify-self:start}
  .ei-dest .dd + .dd{margin-top:0}
  .ei-btns{display:flex;justify-content:flex-end;flex-wrap:wrap;gap:8px;padding-top:4px}
  .ei-side{min-width:0}
  .ei-btns .btn-pri{height:36px;padding:0 14px}
  .ei-btns .btn-pri:disabled{opacity:.45;cursor:default}
  .ei-open{display:inline-flex;align-items:center;gap:6px}
  .ei-open svg{width:15px;height:15px}
  @media (max-width:700px){.ei-main{grid-template-columns:minmax(0,1fr)}.ei-pic{position:static;max-height:40vh}.ei-pic img{max-height:40vh}}
  /* ---------- pity bar on the banner cards */
  .pbar{position:relative;width:min(170px,62%);height:6px;margin:6px 0 2px;border-radius:99px;background:color-mix(in oklab,var(--fg) 14%,transparent);overflow:visible}
  .pbar .pb-soft{position:absolute;inset:0 0 0 var(--s);border-radius:0 99px 99px 0;
    background:repeating-linear-gradient(-45deg,color-mix(in oklab,var(--five) 60%,transparent) 0 3px,color-mix(in oklab,var(--five) 22%,transparent) 3px 6px)}
  .pbar .pb-med{position:absolute;left:var(--m);top:-3px;bottom:-3px;width:2px;margin-left:-1px;border-radius:2px;background:color-mix(in oklab,var(--fg) 45%,transparent)}
  .pbar .pb-fill{position:absolute;left:0;top:0;bottom:0;width:var(--p);border-radius:99px;background:linear-gradient(90deg,color-mix(in oklab,var(--five) 55%,transparent),var(--five));
    transition:width .7s var(--ease)}
  .pbar .pb-fill::after{content:"";position:absolute;right:-4px;top:50%;width:9px;height:9px;margin-top:-4.5px;border-radius:50%;background:var(--five);
    box-shadow:0 0 0 2px color-mix(in oklab,var(--five) 30%,transparent)}
  .pbar.hot .pb-fill::after{animation:pbHot 1.6s ease-in-out infinite}
  @keyframes pbHot{50%{box-shadow:0 0 0 5px color-mix(in oklab,var(--five) 0%,transparent),0 0 12px var(--five)}}
  .bt-pity{display:grid;gap:4px;margin-top:10px;padding-top:10px;border-top:1px solid var(--accent);font-size:12.5px}
  .bt-pity > div{display:flex;justify-content:space-between;gap:12px} .bt-pity span{color:var(--fg-75)} .bt-pity b{color:var(--five)}
  .bt-pity small{color:var(--fg-50);font-size:11.5px;line-height:1.4}
  :root.light .bt-pity b{color:color-mix(in oklab,var(--five) 60%,var(--fg))}

  /* ---------- jump chips */
  .jump{position:fixed;left:50%;z-index:35;display:flex;gap:4px;max-width:calc(100% - 24px);padding:4px;border-radius:99px;overflow-x:auto;scrollbar-width:none;
    background:color-mix(in oklab,var(--card) 82%,transparent);-webkit-backdrop-filter:blur(10px);backdrop-filter:blur(10px);border:1px solid var(--accent);box-shadow:var(--hl-lg);
    transform:translate(-50%,-12px);opacity:0;pointer-events:none;transition:transform .3s var(--ease),opacity .2s}
  .jump::-webkit-scrollbar{display:none}
  .jump.on{transform:translate(-50%,0);opacity:1;pointer-events:auto}
  .jump button{flex:none;height:28px;padding:0 12px;border:0;border-radius:99px;background:transparent;color:var(--fg-75);font:inherit;font-size:12.5px;font-weight:600;cursor:pointer;
    white-space:nowrap;transition:background-color .2s,color .3s,transform .15s}
  .jump button:hover{background:var(--input);color:var(--fg)}
  .jump-ink{position:absolute;left:4px;top:4px;height:28px;width:0;border-radius:99px;background:var(--primary);pointer-events:none;
    box-shadow:0 2px 10px color-mix(in oklab,var(--primary) 40%,transparent);transition:transform .45s cubic-bezier(.3,1.2,.5,1),width .45s cubic-bezier(.3,1.2,.5,1)}
  .jump-ink.na{transition:none}
  .jump-ink.mv{animation:jumpSquash .4s ease}
  @keyframes jumpSquash{40%{scale:1.08 .82}}
  .jump button{position:relative;z-index:1}
  .jump button.act{color:var(--on-primary)}
  .jump button.act:hover{background:transparent}
  .jump button:active{transform:scale(.94)}
  .jump.on button{animation:jumpIn .4s var(--ease) both;animation-delay:calc(var(--i,0) * 35ms)}
  @keyframes jumpIn{from{opacity:0;transform:translateY(-8px)}}
  @media (max-width:520px){.jump-ink{height:26px}}
  @media (prefers-reduced-motion:reduce){.jump-ink{transition:none}.jump-ink.mv,.jump.on button{animation:none}}
  .jump button:focus-visible{outline:2px solid var(--primary);outline-offset:1px}
  @media (max-width:520px){.jump button{height:26px;padding:0 10px;font-size:12px}}

  /* ---------- pictures shimmer until loaded */
  img[loading="lazy"]:not(.ld){background:linear-gradient(100deg,transparent 30%,color-mix(in oklab,var(--fg) 9%,transparent) 50%,transparent 70%) 0 0/300% 100%,
    color-mix(in oklab,var(--fg) 5%,transparent);animation:shim 1.3s linear infinite}
  @keyframes shim{from{background-position:120% 0,0 0}to{background-position:-180% 0,0 0}}
  @media (prefers-reduced-motion:reduce){img[loading="lazy"]:not(.ld){animation:none}}

  /* ---------- right-click menu */
  .ctx{position:fixed;z-index:1100;min-width:190px;padding:5px;border-radius:12px;background:var(--card);border:1px solid var(--accent);box-shadow:var(--hl-lg),0 12px 32px rgba(0,0,0,.28);
    animation:ctxIn .16s var(--ease)}
  .ctx.out{animation:ctxOut .13s ease forwards}
  @keyframes ctxIn{from{opacity:0;transform:scale(.94)}}
  @keyframes ctxOut{to{opacity:0;transform:scale(.96)}}
  .ctx-h{display:flex;align-items:center;gap:9px;padding:6px 8px 8px;margin-bottom:4px;border-bottom:1px solid var(--accent);font-size:13px}
  .ctx-h img{width:26px;height:26px;border-radius:50%;object-fit:cover;object-position:top;background:var(--input)}
  .ctx button{display:flex;align-items:center;gap:10px;width:100%;height:32px;padding:0 10px;border:0;border-radius:8px;background:transparent;color:var(--fg);
    font:inherit;font-size:13px;font-weight:500;text-align:left;cursor:pointer;transition:background-color .15s}
  .ctx button svg{width:16px;height:16px;flex:none;color:var(--fg-50);transition:color .15s}
  .ctx button:hover,.ctx button:focus-visible{background:var(--input);outline:none}
  .ctx button:hover svg,.ctx button:focus-visible svg{color:var(--primary)}

  /* ---------- compare builds */
  .vs-box{width:min(860px,100%)}
  .vs-head{display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr);gap:16px;align-items:start}
  .vs-pick{display:flex;flex-direction:column;gap:10px;min-width:0;padding:14px;border-radius:12px;background:var(--bg);box-shadow:var(--hl)}
  .vs-pick .vs-dd{width:100%} .vs-pick .vs-dd .dd-btn{width:100%}
  .vs-sub{display:flex;gap:8px;align-items:center} .vs-sub .vs-dd{flex:1;min-width:0} .vs-sub .btn-sm{flex:none}
  .vs-w{display:flex;align-items:center;gap:8px;min-width:0;font-size:13px;font-weight:600}
  .vs-w img{width:26px;height:26px;border-radius:6px;background:var(--input);flex:none}
  .vs-w span{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap} .vs-w small{color:var(--fg-50);font-weight:700}
  .vs-w.none{color:var(--fg-50);font-weight:500}
  .vs-sets{display:flex;gap:6px;flex-wrap:wrap;min-height:22px}
  .vs-set{display:inline-flex;align-items:center;gap:4px;height:22px;padding:0 8px 0 3px;border-radius:99px;background:var(--input);font-size:11.5px;font-weight:700;color:var(--fg-75)}
  .vs-set img{width:16px;height:16px}
  .vs-ecs{flex-wrap:wrap}
  .vs-x{align-self:center;width:44px;height:44px;border-radius:50%;border:1px solid var(--accent);background:var(--card);color:var(--primary);font:inherit;font-weight:800;font-size:13px;
    letter-spacing:.04em;cursor:pointer;box-shadow:var(--hl);transition:transform .35s var(--ease),background-color .2s}
  .vs-x:hover{transform:rotate(360deg);background:var(--input)}
  .vs-rows{display:grid;gap:4px;margin-top:18px}
  .vs-row{display:grid;grid-template-columns:minmax(0,1fr) 130px minmax(0,1fr);align-items:center;gap:10px;min-height:36px}
  .vs-l{text-align:center;font-size:12.5px;font-weight:600;color:var(--fg-50)}
  .vs-l[data-tip]{text-decoration:underline dotted color-mix(in oklab,var(--fg) 30%,transparent);text-underline-offset:3px;cursor:help}
  .vs-v{position:relative;display:flex;align-items:center;gap:8px;height:32px;padding:0 10px;border-radius:8px;font-weight:700;font-size:14px;font-variant-numeric:tabular-nums;isolation:isolate}
  .vs-v::before{content:"";position:absolute;top:0;bottom:0;z-index:-1;width:var(--w,0%);border-radius:8px;background:color-mix(in oklab,var(--fg) 7%,transparent);transition:width .5s var(--ease),background-color .25s}
  .vs-v.a{justify-content:flex-end} .vs-v.a::before{right:0}
  .vs-v.b::before{left:0}
  .vs-v.win{color:var(--good)} .vs-v.win::before{background:color-mix(in oklab,var(--good) 16%,transparent)}
  .vs-v em{font-style:normal;color:var(--fg-25,var(--fg-50));font-weight:500}
  .vs-dmg .vs-v{font-size:16px}
  .vs-dmg{padding-bottom:6px;margin-bottom:4px;border-bottom:1px solid var(--accent)}
  @media (max-width:640px){
    .vs-head{grid-template-columns:1fr} .vs-x{justify-self:center}
    .vs-row{grid-template-columns:minmax(0,1fr) 84px minmax(0,1fr);gap:6px} .vs-v{padding:0 6px;font-size:13px}
    .vs-v .sim-grade{display:none}
  }
  .nav-pop{position:fixed;top:0;left:0;z-index:70;min-width:210px;padding:6px;border-radius:12px;background:var(--card);border:1px solid var(--accent);
    box-shadow:var(--hl),0 12px 32px rgba(0,0,0,.35);display:flex;flex-direction:column;gap:2px;
    opacity:0;transform:translateY(-6px);pointer-events:none;visibility:hidden;transition:opacity .18s,transform .22s var(--ease),visibility 0s .22s}
  .nav-pop.open{opacity:1;transform:none;pointer-events:auto;visibility:visible;transition:opacity .18s,transform .22s var(--ease)}
  .nav-pop::before{content:"";position:absolute;left:0;right:0;top:-8px;height:8px}
  .np-it{display:flex;align-items:center;gap:10px;height:36px;padding:0 12px;border:0;border-radius:8px;background:none;color:var(--fg-75);
    font:inherit;font-size:14px;font-weight:600;text-align:left;cursor:pointer;white-space:nowrap;transition:background .15s,color .15s}
  .np-it:hover,.np-it:focus-visible{background:var(--accent);color:var(--fg);outline:none}
  .np-it.on{background:color-mix(in oklab,var(--primary) 14%,transparent);color:var(--fg)}
  .np-it.on::after{content:"";width:6px;height:6px;border-radius:50%;background:var(--primary);margin-left:auto}
  .np-sep{height:1px;margin:4px 6px;background:var(--accent)}
  .np-bi{display:flex}
  .np-bi svg{width:20px;height:20px}
  .np-n{min-width:22px;height:20px;padding:0 6px;border-radius:10px;background:var(--accent);font-size:11.5px;font-weight:700;color:var(--fg);display:flex;align-items:center;justify-content:center;margin-left:auto;font-variant-numeric:tabular-nums}
  .np-n:empty{display:none}
  .np-it:hover .np-n{background:var(--bg)}
  .np-it.on .np-n{background:var(--primary);color:var(--on-primary)}
  .np-it.on.np-bag::after{display:none}
  @media (prefers-reduced-motion:reduce){.nav-pop,.nav a .nav-car{transition:none}}
  .nav-ink{position:absolute;bottom:0;left:0;width:0;height:3px;border-radius:3px 3px 0 0;background:var(--primary);pointer-events:none;
           transition:transform .4s var(--ease),width .4s var(--ease)}
  .bar .spacer{flex:1}
  .rc-sum{font-size:13px;color:var(--fg-75)}
  .rc-sum b{color:var(--five)}
  .rc-sum.done{color:var(--good-t)}
  .rc-list{display:flex;flex-direction:column;gap:8px}
  .rc-row{display:grid;grid-template-columns:auto minmax(0,1fr) auto;align-items:center;gap:16px;padding:10px 14px;border-radius:10px;border:1px solid var(--accent);
          background:color-mix(in oklab,var(--input) 30%,transparent);transition:opacity .25s,background .25s}
  .rc-row.used{opacity:.55}
  .rc-row.used .rc-code span{text-decoration:line-through;text-decoration-thickness:1.5px}
  .rc-code{justify-self:start;display:inline-flex;align-items:center;gap:10px;height:34px;padding:0 10px 0 12px;border-radius:8px;border:1px dashed color-mix(in oklab,var(--primary) 55%,transparent);
           background:color-mix(in oklab,var(--primary) 10%,transparent);color:var(--fg);font:inherit;font-size:14px;font-weight:700;letter-spacing:.06em;
           font-variant-numeric:tabular-nums;cursor:pointer;transition:background .2s,border-color .2s,transform .15s}
  .rc-code:hover{background:color-mix(in oklab,var(--primary) 18%,transparent);border-color:var(--primary)}
  .rc-code:active{transform:scale(.97)}
  .rc-code i{display:grid;place-items:center;width:16px;height:16px;color:var(--primary)}
  .rc-code i svg{width:15px;height:15px}
  .rc-code.ok{border-style:solid;border-color:var(--good-t);color:var(--good-t)}
  .rc-code.ok i{color:var(--good-t)}
  .rc-rew{display:flex;flex-wrap:wrap;gap:4px 14px;font-size:12.5px;color:var(--fg-50)}
  .rc-rew b{color:var(--fg-75);font-weight:600}
  .rc-rew .rc-ast,.rc-rew .rc-ast b{color:var(--five);font-weight:700}
  .rc-row .sw{margin:0}
  @media (max-width:640px){.rc-row{grid-template-columns:minmax(0,1fr) auto;gap:8px 12px}.rc-rew{grid-column:1/-1;grid-row:2}}
  .bar.sub{height:32px;margin-top:0;justify-content:flex-end;gap:24px}   /* margin-top: not the page subtitle's .sub margin */
  .disk{display:flex;align-items:center;gap:6px;height:24px;padding:0 8px;border-radius:99px;border:1px solid transparent;background:transparent;font:inherit;font-size:12px;font-weight:500;
    letter-spacing:.3px;color:var(--fg-50);cursor:pointer;transition:color .2s var(--ease),background .2s var(--ease),border-color .2s var(--ease)}
  .disk::before{content:"";width:6px;height:6px;border-radius:50%;background:var(--c);flex:none}
  .disk.ok{--c:var(--good);cursor:default}
  .disk.warn{--c:var(--mid);color:var(--fg);border-color:color-mix(in oklab,var(--mid) 45%,transparent);background:color-mix(in oklab,var(--mid) 10%,transparent)}
  .disk.warn::before{animation:diskPulse 1.6s ease-in-out infinite}
  .disk.bad{--c:var(--bad);color:var(--fg-75)}
  .disk.warn:hover,.disk.bad:hover{background:color-mix(in oklab,var(--fg) 8%,transparent)}
  .disk svg{opacity:.85}
  .disk.flip{animation:pop .35s var(--ease) both}
  @keyframes diskPulse{50%{box-shadow:0 0 0 4px color-mix(in oklab,var(--mid) 30%,transparent)}}
  @media (prefers-reduced-motion:reduce){.disk.warn::before,.disk.flip{animation:none}}
  .reset{display:flex;align-items:center;gap:6px;font-size:12px;font-weight:500;letter-spacing:.3px;color:var(--fg-75)}
  .reset b{font-weight:500;color:var(--fg-50);font-variant-numeric:tabular-nums;white-space:nowrap}
  .reset svg{opacity:.85}
  .reset.eg{position:relative;cursor:default;outline:none;border-radius:6px}
  .reset.eg .eg-car{opacity:.6;transition:transform .2s var(--ease)}
  .reset.eg:hover .eg-car,.reset.eg:focus-within .eg-car{transform:rotate(180deg)}
  .reset.eg:focus-visible{box-shadow:0 0 0 2px var(--primary)}
  .eg-pop{position:absolute;top:calc(100% + 10px);right:-8px;z-index:60;width:380px;max-width:calc(100vw - 24px);padding:12px;border-radius:12px;background:var(--card);
    box-shadow:var(--hl),0 12px 32px rgba(0,0,0,.35);border:1px solid var(--accent);display:flex;flex-direction:column;gap:6px;
    opacity:0;transform:translateY(-6px);pointer-events:none;transition:opacity .18s,transform .22s var(--ease);letter-spacing:0;white-space:normal}
  .eg-pop::before{content:"";position:absolute;left:0;right:0;top:-12px;height:12px}
  .reset.eg:hover .eg-pop,.reset.eg:focus-within .eg-pop{opacity:1;transform:none;pointer-events:auto}
  .eg-head{display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700;color:var(--fg);padding:0 2px 4px}
  .eg-row{display:grid;grid-template-columns:34px minmax(0,1fr) auto;align-items:center;gap:10px;padding:8px 10px 8px 8px;border-radius:9px;background:var(--bg);box-shadow:var(--hl)}
  .eg-ico{width:34px;height:34px;padding:7px;border-radius:8px;opacity:1 !important;color:var(--primary);background:color-mix(in oklab,var(--primary) 14%,transparent)}
  .eg-n,.eg-t{display:flex;flex-direction:column;gap:1px;min-width:0}
  .eg-n b{font-size:13px;font-weight:700;color:var(--fg)}
  .eg-n small,.eg-t small{font-size:11px;font-weight:500;color:var(--fg-50);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .eg-t{align-items:flex-end}
  .eg-t b{font-size:13.5px;font-weight:700;color:var(--fg);font-variant-numeric:tabular-nums;white-space:nowrap}
  @media (max-width:640px){.eg-pop{right:auto;left:-8px}}
  @media (prefers-reduced-motion:reduce){.eg-pop,.reset.eg .eg-car{transition:none}}

  /* ---------- page */
  .wrap{padding-top:32px;padding-bottom:60px}
  .page-head{display:flex;flex-wrap:wrap;align-items:flex-start;justify-content:space-between;gap:14px;margin-bottom:24px}
  h1{margin:0;font-size:30px;font-weight:700;line-height:36px}
  .sub{color:var(--fg-50);font-size:16px;line-height:24px;margin-top:8px}
  .head-right{display:flex;gap:8px;align-items:center;flex-wrap:wrap;justify-content:flex-end}
  .chip{display:inline-flex;align-items:center;gap:7px;height:36px;padding:0 13px;border-radius:var(--r);
        border:1px solid var(--input);background:color-mix(in oklab,var(--input) 30%,transparent);font-size:13px;font-weight:500;white-space:nowrap}
  .chip b{font-weight:700;font-variant-numeric:tabular-nums}
  .chip small{color:var(--fg-50);font-size:13px;font-weight:500}
  .chip.g b{color:var(--five)}
  .chip-star{width:17px;height:17px;flex:none;fill:var(--five);filter:drop-shadow(0 0 4px color-mix(in oklab,var(--five) 45%,transparent))}

  /* banner column = 3/12 of the container (4/12 on mid-size screens), like wuwatracker */
  .layout{display:grid;grid-template-columns:25% minmax(0,1fr);gap:24px;align-items:start}
  .col{display:flex;flex-direction:column;gap:24px;min-width:0}

  /* ---------- banner rail */
  /* ---------- banner rail (248px column, 16:9 cards, 24px gap, list fades out at the bottom) */
  .rail{position:sticky;top:96px;min-width:0}
  .rail-label{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}
  .rail-scroll{position:relative;height:75vh;max-height:75lvh}
  #banners{height:100%;overflow-y:auto;overflow-x:hidden;scrollbar-width:none;padding-top:24px;margin-top:-16px;
           -webkit-mask-image:linear-gradient(#000 90%,transparent);mask-image:linear-gradient(#000 90%,transparent)}
  #banners::-webkit-scrollbar{display:none}
  #banners .list{display:flex;flex-direction:column;gap:24px;padding-bottom:40px}
  .more{position:absolute;left:0;right:0;bottom:16px;width:max-content;margin:0 auto;display:flex;flex-direction:column;align-items:center;
        padding:3px 12px 2px;border-radius:12px;background:color-mix(in oklab,var(--card) 82%,transparent);box-shadow:var(--hl);backdrop-filter:blur(6px);
        font-size:12px;color:color-mix(in oklab,var(--fg) 92%,var(--bg));pointer-events:none;animation:bounce 1s infinite;transition:opacity .2s}
  .more.hide{opacity:0}
  @keyframes bounce{0%,100%{transform:translateY(-25%);animation-timing-function:cubic-bezier(.8,0,1,1)}50%{transform:none;animation-timing-function:cubic-bezier(0,0,.2,1)}}
  .bcard{position:relative;flex:none;aspect-ratio:16/9;width:100%;border-radius:var(--r);background:var(--card);border:0;box-shadow:var(--hl);
         cursor:pointer;text-align:left;padding:16px;display:flex;flex-direction:column;justify-content:space-between;
         transition:box-shadow .15s,background .15s}
  .bcard:hover{box-shadow:var(--hl-lg)}
  .bcard.on{background:var(--accent)}
  .bcard .art{position:absolute;right:0;bottom:-8px;width:50%;height:auto;display:block;pointer-events:none;
              -webkit-mask-image:linear-gradient(#000 90%,transparent);mask-image:linear-gradient(#000 90%,transparent);
              transition:transform .15s}
  .bcard .art.wp{bottom:0}
  .bcard .art.m2{width:44%} .bcard .art.m2.i1{right:30%}
  .bcard .art.m3{width:38%} .bcard .art.m3.i1{right:19%} .bcard .art.m3.i2{right:38%}
  .bcard .art.i1,.bcard .art.i2{filter:brightness(.8)}
  /* several featured units: one at a time, crossfading in from the right (the old one drifts off to the left) */
  .bcard .art.sl{opacity:0;transform:translateX(16px);transition:opacity .8s var(--ease),transform 1s var(--ease)}
  .bcard .art.sl.was{transform:translateX(-16px)}
  .bcard .art.sl.cur{opacity:1;transform:none}
  .bcard:hover .art.wp.sl.cur{transform:scale(1.1)}
  .bdots{display:flex;align-items:center;gap:4px;flex:none}
  .bdots i{position:relative;display:block;width:6px;height:6px;border-radius:99px;background:color-mix(in oklab,var(--fg) 28%,transparent);cursor:pointer;
           transition:width .3s var(--ease),background .3s}
  .bdots i::after{content:"";position:absolute;inset:-5px -2px}
  .bdots i:hover{background:var(--fg-50)}
  .bdots i.cur{width:16px;background:var(--primary)}
  .bwho{display:flex;align-items:center;gap:8px;height:16px;font-size:12px;line-height:16px;font-weight:600;color:var(--fg)}
  .bwn{position:relative;flex:1;min-width:0;height:16px}
  .bwn span{position:absolute;left:0;top:0;white-space:nowrap;opacity:0;transform:translateY(4px);transition:opacity .5s var(--ease),transform .5s var(--ease)}
  .bwn span.cur{opacity:1;transform:none}
  @media (prefers-reduced-motion:reduce){.bcard .art.sl,.bwn span,.bdots i{transition:none}}
  .bfoot{position:relative;z-index:10;display:flex;flex-direction:column;gap:2px;filter:drop-shadow(0 1px 6px rgba(0,0,0,.5))}
  .bleft{font-size:12px;line-height:16px;font-weight:600;color:var(--fg-75);white-space:nowrap}
  .bcard:hover .art.wp{transform:scale(1.1)}
  .bcard .pity{position:relative;z-index:1}
  .bcard .pity > div{margin-bottom:8px}
  .big{font-size:20px;line-height:28px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;filter:drop-shadow(0 25px 25px rgba(0,0,0,.15))}
  .lbl{font-size:12px;line-height:16px;font-weight:600;white-space:nowrap}
  .g{color:var(--five)} .p{color:var(--four)}
  .bname{position:relative;z-index:10;max-width:21ch;font-weight:600;font-size:14px;line-height:20px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;
         filter:drop-shadow(0 25px 25px rgba(0,0,0,.15))}

  /* ---------- cards */
  .panel{background:var(--card);border-radius:var(--r);box-shadow:var(--hl);padding:24px;transition:box-shadow .2s}
  .panel:hover{box-shadow:var(--hl-lg)}
  .panel h2{margin:0;font-size:20px;line-height:28px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .panel-head{display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;min-height:28px;margin-bottom:32px}
  /* title | toggle in the middle | the rest on the right; on narrow screens the toggle gets its own centred row */
  .panel-head.ph3{display:grid;grid-template-columns:minmax(max-content,1fr) auto minmax(max-content,1fr);gap:10px 16px}
  .panel-head.ph3 > .seg{justify-self:center}
  .panel-head.ph3 > .ev-right{justify-self:end;flex-wrap:nowrap}
  @media (max-width:980px){.panel-head.ph3{grid-template-columns:minmax(0,1fr) auto}.panel-head.ph3 > .ev-right{flex-wrap:wrap}.panel-head.ph3 > .seg{grid-row:2;grid-column:1/-1}}
  .row2{display:grid;grid-template-columns:1fr 1fr;gap:24px}
  /* overview card (256px tall, 16px rows) */
  .panel.ov{padding:14px 16px;min-height:256px;display:flex;flex-direction:column}
  .panel.ov .panel-head{margin-bottom:22px}
  #overview{flex:1;display:flex;flex-direction:column;gap:8px}
  .kv{display:flex;justify-content:space-between;align-items:baseline;font-size:16px;line-height:24px}
  .kv b{font-weight:400;font-variant-numeric:tabular-nums}
  .kv.g,.kv.g b{color:var(--five)} .kv.p,.kv.p b{color:var(--four)}
  .ov-foot{margin-top:auto;padding-top:16px;align-self:flex-end;font-size:16px;line-height:24px;color:var(--fg-75)}
  .ov-foot b{font-weight:500;color:var(--primary)}
  /* luck card */
  .panel.lk{padding:14px 24px 24px;min-height:256px}
  .panel.lk h2{font-size:18px}
  .panel.lk .panel-head{margin-bottom:24px}
  .meter{display:grid;gap:4px;margin-bottom:12px}
  .meter:last-child{margin-bottom:0}
  .meter .top{display:flex;justify-content:space-between;font-size:14px;line-height:20px}
  .meter .top b{font-weight:500;font-variant-numeric:tabular-nums}
  .track{height:4px;background:var(--accent);border-radius:12px;overflow:hidden}
  .track i{display:block;height:100%;border-radius:12px;background:var(--five);transition:width .7s var(--ease)}
  .meter.p .track i{background:var(--four)}
  .meter .cap{font-size:12px;line-height:16px;font-weight:600;color:var(--five)}
  .meter.p .cap{color:var(--four)}
  .meter .cap.muted{color:var(--fg-50);font-weight:500}
  .arrows{display:flex;gap:2px}
  .ibtn{width:28px;height:28px;border-radius:var(--r);border:0;background:transparent;color:var(--fg-50);cursor:pointer;
        display:flex;align-items:center;justify-content:center;transition:background .15s,color .15s}
  .ibtn:hover:not(:disabled){background:var(--accent);color:var(--fg)}
  .ibtn:disabled{opacity:.35;cursor:default}

  /* ---------- avatars (round, pity badge bottom-right, sparkle = won 50/50) */
  .av{--s:64px;position:relative;width:var(--s);height:var(--s);flex:none}
  .av .img{position:absolute;inset:0;border-radius:50%;overflow:hidden;background:color-mix(in oklab,var(--card),var(--accent))}
  .av .img i{position:absolute;inset:0;background-repeat:no-repeat;background-size:cover;background-position:center}
/* Rover: both looks in one picture, split on a slant (each shifted toward its side, then cut along the line) */
.av .img i.rv-l{transform:translateX(-20%);clip-path:polygon(0 0,75% 0,65% 100%,0 100%)}
.av .img i.rv-r{transform:translateX(20%);clip-path:polygon(35% 0,100% 0,100% 100%,25% 100%)}
  .av.wp .img i{background-size:80%}
  .av .img .ini{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-weight:700;color:var(--fg-50);font-size:calc(var(--s) * .3)}
  .av .badge{position:absolute;right:-4px;bottom:-2px;min-width:24px;height:24px;padding:0 4px;border-radius:99px;
             display:flex;align-items:center;justify-content:center;font-size:11.5px;font-weight:600;color:#fff;
             box-shadow:0 0 0 2px var(--card);font-variant-numeric:tabular-nums}
  .av .spark{position:absolute;left:-3px;top:-5px;width:24px;height:24px;filter:drop-shadow(0 1px 2px rgba(0,0,0,.6))}
  .av.sm{--s:28px}
  .bg-good{background:#4a7d52} .bg-mid{background:#9a7414} .bg-bad{background:#c0392f}
  .t-good{color:var(--good-t)} .t-mid{color:var(--mid-t)} .t-bad{color:var(--bad-t)}

  .grid-av{display:grid;grid-template-columns:repeat(auto-fill,minmax(58px,1fr));gap:16px;min-height:64px}
  @media (min-width:1024px){.grid-av{grid-template-columns:repeat(auto-fill,minmax(64px,1fr))}}
  .grid-av .cell{cursor:default}

  /* ---------- toggles / buttons */
  .pills{display:flex;gap:8px;flex-wrap:wrap}
  .pill{height:28px;padding:0 11px;border-radius:var(--r);border:1px solid var(--accent);background:var(--bg);
        font-weight:600;font-size:14px;cursor:pointer;display:flex;align-items:center;gap:4px;color:var(--fg);
        transition:background .15s,border-color .15s,color .15s;user-select:none;white-space:nowrap;flex:none}
  .pill svg{width:13px;height:13px}
  .pill:hover{background:var(--accent)}
  .pill.on{background:var(--primary);border-color:var(--primary);color:var(--on-primary)}
  .head-right:has(> #ecBagBtn){flex:1 1 100%;justify-content:flex-start}
  #ecTabs{gap:10px}
  #ecTabs .pill{height:40px;padding:0 18px;font-size:15px;border-radius:calc(var(--r) + 2px)}
  .ec-bag{position:relative;height:40px;margin-left:auto;padding:0 14px 0 12px;border-radius:calc(var(--r) + 2px);border:1px solid var(--accent);background:var(--bg);color:var(--fg);
          font-weight:700;font-size:15px;cursor:pointer;display:flex;align-items:center;gap:10px;white-space:nowrap;flex:none;user-select:none;
          transition:background .2s,border-color .2s,box-shadow .2s}
  .ec-bag:hover{background:var(--accent)}
  .ec-bag.on{background:color-mix(in oklab,var(--primary) 14%,var(--bg));border-color:var(--primary);box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 18%,transparent)}
  .ec-bag-i{display:flex;transition:transform .3s var(--ease)}
  .ec-bag-i svg{width:22px;height:22px}
  .ec-bag:hover .ec-bag-i{transform:translateY(-1px) scale(1.08)}
  .ec-bag-n{min-width:24px;height:22px;padding:0 7px;border-radius:11px;background:var(--accent);font-size:12.5px;font-weight:700;display:flex;align-items:center;justify-content:center;font-variant-numeric:tabular-nums;transition:background .2s,color .2s}
  .ec-bag-n:empty{display:none}
  .ec-bag:hover .ec-bag-n{background:var(--bg)}
  .ec-bag.on .ec-bag-n{background:var(--primary);color:var(--on-primary)}
  @media (prefers-reduced-motion:reduce){.ec-bag-i{transition:none}}
  @media (max-width:860px){.ec-bag{height:38px}}
  @media (max-width:860px){#ecTabs{gap:8px}#ecTabs .pill{padding:0 10px;font-size:14px}}
  @media (max-width:860px){.head-right:has(> #ecTabs){flex:1 1 100%}#ecTabs{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));width:100%}#ecTabs .pill{justify-content:center;height:38px}}
  @media (max-width:380px){#ecTabs{grid-template-columns:repeat(2,minmax(0,1fr))}#ecTabs .pill{padding:0 6px}}
  .seg{position:relative;display:inline-grid;grid-auto-flow:column;grid-auto-columns:1fr;flex:none;padding:2px;border-radius:var(--r);
       border:1px solid var(--accent);background:var(--bg);isolation:isolate}
  .seg-ind{position:absolute;z-index:0;top:2px;bottom:2px;left:2px;width:calc((100% - 4px) / var(--n));transform:translateX(calc(var(--i) * 100%));
           border-radius:calc(var(--r) - 2px);background:var(--primary);box-shadow:0 1px 4px rgba(0,0,0,.18);transition:transform .34s cubic-bezier(.3,.85,.25,1)}
  .seg-b{position:relative;z-index:1;height:24px;padding:0 13px;border:0;background:none;border-radius:calc(var(--r) - 2px);font:inherit;
         font-weight:600;font-size:14px;color:var(--fg-75);cursor:pointer;white-space:nowrap;user-select:none;transition:color .25s}
  .seg-b:hover:not(.on){color:var(--fg)}
  .seg-b.on{color:var(--on-primary);cursor:default}
  .seg-b:focus-visible{outline:2px solid var(--primary);outline-offset:1px}
  .seg.sm .seg-b{height:20px;padding:0 10px;font-size:12px}
  :root[data-theme="aurora"] .seg-ind{background:var(--grad)}
  @media (prefers-reduced-motion:reduce){.seg-ind{transition:none}}
.bd-rover{display:flex;flex-wrap:wrap;align-items:center;gap:8px 16px;margin:10px 0 4px}
.bd-rover[hidden]{display:none}
.bd-rover .pills{align-items:center;flex-wrap:wrap}
.bd-rover .pill{display:inline-flex;align-items:center;gap:6px}
.el-dot{width:8px;height:8px;border-radius:50%;flex:none}
  /* Pull History rarity filters keep their rarity colours */
  #histPills .pill.on.q5{background:var(--five);border-color:var(--five);color:#1d1600}
  #histPills .pill.on.q4{background:var(--four);border-color:var(--four);color:#1e0d29}
  .tools{display:flex;gap:8px;flex-wrap:wrap;align-items:center}

  /* dropdown */
  .dd{position:relative}
  .dd-btn{height:36px;min-width:150px;padding:0 10px 0 12px;border-radius:var(--r);border:1px solid var(--input);
          background:color-mix(in oklab,var(--input) 30%,transparent);display:flex;align-items:center;justify-content:space-between;gap:12px;cursor:pointer;
          font-weight:500;font-size:14px;transition:background .15s}
  .dd-btn:hover,.dd.open .dd-btn{background:color-mix(in oklab,var(--input) 50%,transparent)}
  .dd-btn svg{transition:transform .15s;opacity:.6}
  .dd.open .dd-btn svg{transform:rotate(180deg)}
  .dd-menu{position:absolute;z-index:20;top:calc(100% + 6px);left:0;min-width:100%;padding:4px;margin:0;list-style:none;
           background:var(--card);border:1px solid var(--accent);border-radius:var(--r);box-shadow:0 16px 40px rgba(0,0,0,.5);
           opacity:0;transform:translateY(-6px) scale(.98);transform-origin:top center;pointer-events:none;
           transition:opacity .16s var(--ease),transform .22s var(--ease);max-height:320px;overflow:auto}
  .dd.rt .dd-menu{left:auto;right:0;transform-origin:top right}
  .dd.up .dd-menu{top:auto;bottom:calc(100% + 6px);transform-origin:bottom center;transform:translateY(6px) scale(.98)}
  #histPool .dd-menu{left:auto;right:0}
  .dd.open .dd-menu{opacity:1;transform:none;pointer-events:auto}
  .dd-menu li{padding:6px 8px;border-radius:4px;cursor:pointer;white-space:nowrap;font-size:14px;color:var(--fg-75);
              display:flex;align-items:center;justify-content:space-between;gap:16px}
  .dd-menu li:hover{background:var(--accent);color:var(--fg)}
  .dd-menu li.sel{color:var(--fg);font-weight:500}
  .dd-menu li.sel::after{content:"\2713";font-size:12px;color:var(--primary)}
  .li-l{display:inline-flex;align-items:center;gap:8px;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .li-l img{width:20px;height:20px;flex:none;object-fit:contain}

  /* search */
  .search{position:relative;display:block}
  .search svg{position:absolute;left:12px;top:50%;transform:translateY(-50%);opacity:.5;pointer-events:none}
  .search input{height:36px;width:240px;padding:4px 12px 4px 36px;border-radius:var(--r);border:1px solid var(--input);
                background:color-mix(in oklab,var(--input) 20%,transparent);color:var(--fg);font:inherit;font-size:14px;font-weight:500;outline:none;
                box-shadow:0 1px 2px rgba(0,0,0,.05);transition:box-shadow .15s}
  .search input:focus{box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 30%,transparent)}
  .search input::placeholder{color:var(--fg-50)}

  /* table */
  .tw{overflow-x:auto}
  .tbl{width:100%;border-collapse:collapse}
  .tbl th{height:40px;font-size:14px;font-weight:500;color:var(--fg-50);text-align:left;padding:0 16px 0 0;white-space:nowrap;
          border-bottom:1px solid var(--accent)}
  .tbl td{height:48px;padding:6px 16px 6px 0;border-bottom:1px solid var(--accent);font-size:14px;white-space:nowrap}
  .tbl tbody tr{transition:background .1s}
  .tbl tbody tr:hover{background:color-mix(in oklab,var(--accent) 50%,transparent)}
  .tbl td.name .c{display:flex;align-items:center;gap:10px;font-weight:500}
  .tbl tr.q5 td.name{color:var(--five)} .tbl tr.q4 td.name{color:var(--four)}
  .tbl td.num,.tbl th.num{text-align:right}
  .tbl td.num{font-weight:600;font-variant-numeric:tabular-nums}
  .tbl td.muted{color:var(--fg-50)}
  .tbl td.no{color:var(--fg-50);font-variant-numeric:tabular-nums;width:1%}
  .tbl .dot{display:inline-block;width:28px;height:28px;border-radius:var(--r);background:var(--accent);flex:none}
  .tag{display:inline-block;font-size:12px;font-weight:600;padding:1px 6px;border-radius:4px;margin-left:8px}
  .tag.won{background:var(--five-soft);color:var(--five)}
  .tag.lost{background:rgba(255,122,116,.12);color:var(--bad-t)}
  .tag.guar{background:var(--four-soft);color:var(--four)}

  /* pager */
  .pager{display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;margin-top:16px;font-size:14px}
  .pager .left{display:flex;align-items:center;gap:12px;color:var(--fg-75)}
  .pager .left .dd-btn{min-width:64px;height:36px;background:var(--accent);border-color:var(--accent);font-weight:600;color:var(--fg)}
  .pager .right{display:flex;align-items:center;gap:6px}
  .pager .right .info{margin-right:16px;font-weight:600;font-variant-numeric:tabular-nums}
  .pager .right .info span{color:var(--fg-75);font-weight:500}
  .pbtn{width:36px;height:32px;border-radius:var(--r);border:1px solid var(--accent);background:var(--bg);cursor:pointer;
        display:flex;align-items:center;justify-content:center;transition:background .15s}
  .pbtn:hover:not(:disabled){background:var(--accent)}
  .pbtn:disabled{opacity:.5;cursor:default}

  .empty{color:var(--fg-50);font-size:12px;padding:26px 0 6px;text-align:right;width:100%;grid-column:1/-1;align-self:end}
  .tbl .empty{text-align:center;font-size:14px}
  footer{margin-top:48px;padding:24px 0 8px;border-top:1px solid var(--fg-10);color:var(--fg-50);font-size:12px}
  footer .src-h{font-size:12px;font-weight:700;letter-spacing:.04em;text-transform:uppercase;color:var(--fg-75);margin-bottom:12px}
  footer .src{display:grid;grid-template-columns:max-content 1fr;gap:6px 20px;margin:0 0 16px}
  footer .src dt{font-weight:600;color:var(--fg-75)}
  footer .src dd{margin:0;line-height:18px}
  footer .src a{color:var(--fg-75);text-decoration:none;border-bottom:1px solid var(--fg-50);transition:color .15s,border-color .15s}
  footer .src a:hover{color:var(--primary);border-color:var(--primary)}
  footer .src-n{color:var(--fg-50)}
  footer .src-n{display:flex;flex-wrap:wrap;align-items:center;gap:6px 16px}
  footer .dbg{display:inline-flex;align-items:center;gap:6px}
  footer .dbg .lnk{color:var(--fg-75)}
  footer .dbg .lnk:hover{color:var(--primary)}
  @media (max-width:640px){footer .src{grid-template-columns:1fr;gap:2px 0} footer .src dd{margin-bottom:8px}}

  /* live status */
  #statusMsg{overflow:hidden;text-overflow:ellipsis}
  .status{min-width:0;flex-shrink:1;display:flex;align-items:center;gap:8px;height:30px;padding:0 12px;border-radius:var(--r);background:var(--accent);
          font-size:12px;font-weight:500;color:var(--fg-75);transition:opacity .3s;white-space:nowrap}
  .status.hidden{opacity:0;pointer-events:none}
  .status .spin,.boot .spin,.hm-uping .spin,.hm-wait .spin{width:14px;height:14px;border-radius:50%;border:2px solid color-mix(in oklab,var(--primary) 20%,transparent);border-top-color:var(--primary);
          animation:spin .8s linear infinite;flex:none}
  .status:not(.busy) .spin{display:none}
  .status.ok{color:var(--good-t)}
  .status.ok::before{content:"\2713";font-weight:700}
  .status.err{color:var(--bad-t)}
  .status.err::before{content:"!";font-weight:800}
  @keyframes spin{to{transform:rotate(360deg)}}
  #loadbar{position:fixed;top:0;left:0;right:0;height:2px;overflow:hidden;z-index:50;opacity:0;transition:opacity .3s;pointer-events:none}
  #loadbar.on{opacity:1}
  #loadbar::after{content:"";position:absolute;top:0;bottom:0;width:35%;background:linear-gradient(90deg,transparent,var(--primary),transparent);
          animation:slide 1.3s ease-in-out infinite}
  @keyframes slide{from{left:-35%}to{left:100%}}
  .boot{display:none;flex-direction:column;align-items:center;justify-content:center;gap:16px;min-height:55vh;color:var(--fg-50);text-align:center}
  .boot .spin{width:34px;height:34px;border-width:3px}
  .boot b{color:var(--fg);font-size:18px;font-weight:600}
  body.nodata .layout{display:none}
  body.nodata .boot{display:flex}
  body.nopulls .boot{display:none}
  .boot-empty{display:none;flex-direction:column;align-items:center;justify-content:center;gap:14px;min-height:55vh;color:var(--fg-50);text-align:center}
  body.nopulls .boot-empty{display:flex;animation:rise .5s var(--ease) backwards}
  .boot-empty b{color:var(--fg);font-size:18px;font-weight:600;display:inline-flex;align-items:center;gap:6px}
  .prof-dd .dd-btn{color:var(--fg-75);font-weight:600}
  /* profile menu: top right of the navbar */
  #profBox{flex:none;margin-left:-8px}
  #profBox .prof-dd .dd-btn{height:32px;padding:0 10px;gap:8px;font-size:14px;border-radius:8px;color:var(--fg-75);transition:color .15s,background .15s}
  #profBox .prof-dd .dd-btn:hover,#profBox .prof-dd.open .dd-btn{background:var(--fg-10);color:var(--fg)}
  #profBox .prof-dd .dd-btn::before{width:16px;height:16px}
  #profBox .prof-dd .dd-btn > span{max-width:160px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  #profBox .dd-menu{left:auto;right:0;min-width:190px;transform-origin:top right}
  .prof-dd .dd-btn::before{content:"";width:13px;height:13px;flex:none;background:currentColor;
    -webkit-mask:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2.2' stroke-linecap='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21c.8-4 4-6 8-6s7.2 2 8 6'/%3E%3C/svg%3E") center/contain no-repeat;
            mask:url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' stroke='black' stroke-width='2.2' stroke-linecap='round'%3E%3Ccircle cx='12' cy='8' r='4'/%3E%3Cpath d='M4 21c.8-4 4-6 8-6s7.2 2 8 6'/%3E%3C/svg%3E") center/contain no-repeat}
  .prof-dd .dd-menu{min-width:190px}
  .prof-dd li[data-v="__manage"]{border-top:1px solid var(--accent);margin-top:4px;color:var(--fg-50)}
  .pf-box{width:min(640px,100%)}
  .pf-row{display:grid;grid-template-columns:minmax(0,1fr) 150px auto;gap:12px;align-items:end;padding:16px 0;border-bottom:1px solid var(--accent)}
  .pf-row .pf-meta{grid-column:1/-1;margin-top:-4px;font-size:12px;color:var(--fg-50)}
  .pf-row .pf-meta.bad{color:var(--bad-t)}
  .pf-act{display:flex;gap:8px;align-items:center;height:36px}
  .pf-on{font-size:12px;font-weight:600;color:var(--good-t, var(--fg-75));padding:0 6px}
  .pf-add{margin-top:16px}
  @media (max-width:560px){.pf-row{grid-template-columns:1fr 1fr}.pf-act{grid-column:1/-1}}

  /* ---------- custom controls (never the browser's own) */
  *{scrollbar-color:var(--accent) transparent;scrollbar-width:thin}
  input[type=number]{-moz-appearance:textfield;appearance:textfield}
  input[type=number]::-webkit-outer-spin-button,input[type=number]::-webkit-inner-spin-button{-webkit-appearance:none;margin:0}
  .cs{position:relative;min-width:0}
  .cs .dd-btn{width:100%;min-width:0;background:color-mix(in oklab,var(--input) 20%,transparent);text-align:left}
  .cs .dd-btn span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .cs.open .dd-btn{box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 30%,transparent)}
  .cs .dd-menu{max-height:300px;overscroll-behavior:contain}
  .cs .dd-menu li.hide{display:none}
  .cs .dd-menu li.find{position:sticky;top:-4px;margin:-4px -4px 4px;padding:6px;background:var(--card);border-bottom:1px solid var(--accent);border-radius:0;cursor:default;z-index:1}
  .cs .dd-menu li.find:hover{background:var(--card)}
  .cs .dd-menu li.find .inp{height:32px}
  .cs .dd-menu li.act{background:var(--accent);color:var(--fg)}
  .cs .dd-menu li.none{color:var(--fg-50);cursor:default;background:none;font-size:13px}
  .srv-dd .dd-btn{height:24px;min-width:0;width:auto;border:0;background:transparent;padding:0 2px;gap:4px;font-size:12px;color:var(--fg-50);box-shadow:none}
  .srv-dd .dd-btn:hover,.srv-dd.open .dd-btn{background:transparent;color:var(--fg);box-shadow:none}
  .srv-dd .dd-btn svg{width:12px;height:12px}
  .srv-dd .dd-menu{min-width:130px}
  .dd .dd-btn svg.lead,.dd.open .dd-btn svg.lead{flex:none;width:13px;height:13px;margin-right:2px;transform:none;opacity:.85}
  #tip{position:fixed;z-index:1000;left:0;top:0;pointer-events:none;max-width:300px;padding:6px 10px;border-radius:var(--r);background:var(--card);
       border:1px solid var(--accent);box-shadow:0 8px 24px rgba(0,0,0,.45);font-size:12px;line-height:18px;font-weight:500;color:var(--fg);
       white-space:pre-line;opacity:0;transform:translateY(2px);transition:opacity .12s,transform .12s}
  #tip.on{opacity:1;transform:none}
  #tip.rich{max-width:320px;min-width:230px;padding:10px 12px;white-space:normal}
  .bt-h{display:flex;align-items:baseline;justify-content:space-between;gap:12px;font-size:13px}
  .bt-h span{font-size:11.5px;color:var(--fg-75);white-space:nowrap}
  .bt-list{display:grid;gap:6px;margin-top:9px;padding-top:9px;border-top:1px solid var(--accent)}
  .bt-row{display:grid;grid-template-columns:34px minmax(0,1fr) auto;align-items:center;gap:10px}
  .bt-pic{width:34px;height:34px;border-radius:50%;overflow:hidden;background:var(--accent);box-shadow:0 0 0 1px color-mix(in oklab,var(--gold, #e8b84a) 55%,transparent)}
  .bt-pic img{width:100%;height:100%;object-fit:cover}
  .bt-nm{display:grid;min-width:0}
  .bt-nm b{font-size:13px;line-height:17px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .bt-nm small{display:flex;align-items:center;gap:4px;font-size:11px;line-height:15px;color:var(--fg-75)}
  .bt-nm small img{width:13px;height:13px}
  .bt-own{font-size:11px;font-weight:700;padding:1px 7px;border-radius:99px;background:color-mix(in oklab,var(--primary) 18%,transparent);color:var(--primary)}
  .bt-own.no{background:var(--accent);color:var(--fg-50)}
  /* "?" help icons: the explanation shows on hover / tap instead of sitting on the page */
  .qi{flex:none;display:inline-flex;align-items:center;justify-content:center;width:15px;height:15px;border-radius:50%;border:1.5px solid currentColor;
      color:var(--fg-50);font-style:normal;font-size:10px;line-height:1;font-weight:700;cursor:help;user-select:none;transition:color .12s}
  .qi{position:relative;margin-left:6px}   /* never touching the words before it */
  .qi::before{content:"";position:absolute;inset:-9px}   /* bigger tap target than the 15px icon */
  .qi:hover,.qi:focus-visible{color:var(--primary);outline:none}
  .hq{display:flex;align-items:center;gap:8px}
  .hn-mid .qi{margin-left:6px;vertical-align:-2px}
  .diff td > .qi{margin-left:8px;vertical-align:-2px}
  .field > span.hq{gap:5px}
  .it{display:inline-flex;width:20px;height:20px;flex:none;margin:-2px 1px -2px 0}
  .it[hidden]{display:none}
  .it img,.it-in{width:100%;height:100%;object-fit:contain;filter:drop-shadow(0 1px 1px rgba(0,0,0,.35))}
  .it-in{width:18px;height:18px;vertical-align:-4px;margin-right:4px}
  .field > span.hq b{font-weight:inherit;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .src-links{display:flex;flex-wrap:wrap;align-items:center;gap:8px 14px;margin:-4px 0 16px}
  .src-links .lnk{display:inline-flex;align-items:center;gap:4px}
  .lnk.warn{color:var(--bad-t)}

  /* ---------- pages (Tracker / Planner / Collection / Echoes) */
  .view{display:none}
  .view.on{display:block}
  /* ---------- motion: pages, cards, pop-ups, numbers and bars ease in; nothing replays while typing */
  :root{--ease:cubic-bezier(.22,1,.36,1)}
  @keyframes rise{from{opacity:0;transform:translateY(14px)}}
  @keyframes pop{from{opacity:0;transform:translateY(10px) scale(.96)}}
  @keyframes fadeIn{from{opacity:0}}
  @keyframes fadeOut{to{opacity:0}}
  @keyframes boxIn{from{opacity:0;transform:translateY(18px) scale(.96)}}
  @keyframes boxOut{to{opacity:0;transform:translateY(10px) scale(.97)}}
  @keyframes bump{40%{transform:scale(1.35)}}
  @keyframes ping{from{box-shadow:0 0 0 0 color-mix(in oklab,var(--primary) 60%,transparent)}to{box-shadow:0 0 0 14px color-mix(in oklab,var(--primary) 0%,transparent)}}
  .view.on > :not(.modal){animation:rise .5s var(--ease) backwards}
  .view.on > :nth-child(2):not(.modal){animation-delay:.05s}
  .view.on > :nth-child(3):not(.modal){animation-delay:.1s}
  .view.on > :nth-child(4):not(.modal){animation-delay:.15s}
  .view.on > :nth-child(n+5):not(.modal){animation-delay:.2s}
  .pop-in{animation:pop .45s var(--ease) backwards;animation-delay:calc(var(--i,0) * 24ms)}
  .bd-edit.swap > *{animation:rise .38s var(--ease) backwards}
  .bd-edit.swap > :nth-child(2){animation-delay:.06s}
  .bd-slot.ping{animation:ping .7s ease-out}
  .step b.bump{display:inline-block;animation:bump .3s var(--ease)}
  .modal:not([hidden]){animation:fadeIn .2s ease both;animation-delay:0s}
  .modal:not([hidden]) .modal-box{animation:boxIn .34s var(--ease)}
  .modal.closing{animation:fadeOut .18s ease forwards}
  .modal.closing .modal-box{animation:boxOut .18s ease forwards}
  .tile{transition:transform .22s var(--ease),box-shadow .22s}
  .tile:hover{transform:translateY(-2px);box-shadow:var(--hl-lg)}
  .chip{transition:transform .22s var(--ease)}
  .chip:hover{transform:translateY(-1px)}
  .ep-tile{transition:background .15s,color .15s,transform .2s var(--ease)}
  .ep-tile:hover{transform:translateY(-2px)}
  .ep-tile:disabled,.ep-tile:disabled:hover{opacity:.35;cursor:not-allowed;transform:none;background:none;color:inherit}
  .ep-tile:disabled:hover .ep-pic{transform:none}
  #epBody h3 .note{margin-left:8px;font-weight:500;text-transform:none;letter-spacing:0;color:var(--bad-t)}
  .cost-tot{transition:color .2s}
  .cost-tot.over{color:var(--bad-t);font-weight:700}
  .ep-pic{transition:border-color .15s,transform .25s var(--ease)}
  .ep-tile:hover .ep-pic{transform:scale(1.06)}
  button:not(:disabled):active,.pill:active{transform:scale(.97)}
  .bcard:active{transform:scale(.985)}
  @media (prefers-reduced-motion:reduce){
    *,*::before,*::after{animation-duration:1ms!important;animation-delay:0s!important;transition-duration:1ms!important}
  }
  .stack{display:flex;flex-direction:column;gap:24px}
  .stack[hidden]{display:none}

  /* forms */
  .form{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:16px}
  .field{display:flex;flex-direction:column;gap:6px;min-width:0}
  .field > span{font-size:12px;line-height:16px;font-weight:600;color:var(--fg-75);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .field small,.note{font-size:12px;line-height:18px;color:var(--fg-50)}
  .inp{height:36px;width:100%;min-width:0;padding:0 10px;border-radius:var(--r);border:1px solid var(--input);background:color-mix(in oklab,var(--input) 20%,transparent);
       color:var(--fg);font:inherit;font-size:14px;font-weight:500;outline:none;transition:box-shadow .15s}
  .inp:focus{box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 30%,transparent)}
  .lnk{background:none;border:0;padding:0;color:var(--primary);cursor:pointer;font-size:12px;font-weight:600;text-align:left}
  .lnk:hover{text-decoration:underline}
  .g8-btn{display:inline-flex;align-items:center;gap:8px;height:32px;padding:0 12px 0 5px;border-radius:99px;flex:none;
          border:1px solid color-mix(in oklab,var(--primary) 50%,transparent);background:color-mix(in oklab,var(--primary) 14%,transparent);
          color:var(--fg);font-size:13px;font-weight:600;text-decoration:none;white-space:nowrap;
          transition:background .2s,border-color .2s,transform .2s var(--ease),box-shadow .2s}
  .g8-btn:hover{background:color-mix(in oklab,var(--primary) 24%,transparent);border-color:var(--primary);transform:translateY(-1px);
                box-shadow:0 4px 14px color-mix(in oklab,var(--primary) 25%,transparent)}
  .g8-btn img{width:22px;height:22px;border-radius:6px;flex:none;transition:transform .25s var(--ease)}
  .g8-btn:hover img{transform:rotate(-8deg) scale(1.08)}
  .g8-btn svg{width:12px;height:12px;opacity:.6}
  /* the official one in the game's gold */
  .ww-btn{border-color:color-mix(in oklab,var(--five) 55%,transparent);background:color-mix(in oklab,var(--five) 13%,transparent)}
  .ww-btn:hover{border-color:var(--five);background:color-mix(in oklab,var(--five) 22%,transparent);box-shadow:0 4px 14px color-mix(in oklab,var(--five) 25%,transparent)}
  .ww-btn img{border-radius:50%}
  .btn-sm{height:28px;padding:0 12px;border-radius:var(--r);border:1px solid var(--accent);background:var(--bg);color:var(--fg-75);
          font:inherit;font-size:12px;font-weight:600;cursor:pointer;white-space:nowrap;transition:background .12s,color .12s,border-color .12s}
  .btn-sm:hover{background:var(--accent);color:var(--fg)}
  .btn-sm.warn{border-color:var(--bad-t);color:var(--bad-t)}
  .btn-sm.go{background:var(--primary);border-color:var(--primary);color:var(--on-primary);font-weight:700}
  .btn-sm.go:hover:not(:disabled){filter:brightness(1.08)}
  .btn-sm.go:disabled{opacity:.45;cursor:not-allowed}
  .btn-sm.warn:hover{background:transparent}
  #undoBar{position:fixed;left:50%;bottom:24px;z-index:70;display:flex;align-items:center;gap:16px;padding:10px 10px 10px 16px;overflow:hidden;
           border-radius:10px;background:var(--card);border:1px solid var(--accent);box-shadow:var(--hl-lg);color:var(--fg);font-size:13.5px;font-weight:500;
           transform:translate(-50%,calc(100% + 40px));opacity:0;pointer-events:none;transition:transform .35s var(--ease),opacity .25s}
  #undoBar.in{transform:translate(-50%,0);opacity:1;pointer-events:auto}
  #undoBar.out{transform:translate(-50%,calc(100% + 40px));opacity:0}
  .undo-btn{height:28px;padding:0 12px;border-radius:var(--r);border:0;background:var(--primary);color:var(--on-primary);font:inherit;font-weight:600;cursor:pointer;transition:filter .15s}
  .undo-btn:hover{filter:brightness(1.1)}
  .undo-time{position:absolute;left:0;bottom:0;height:2px;width:100%;background:var(--primary);opacity:.6;transform-origin:left}
  #undoBar.in .undo-time{animation:undoTime 6s linear forwards}
  @keyframes undoTime{to{transform:scaleX(0)}}
  .btn-pri{height:32px;padding:0 16px;border-radius:var(--r);border:0;background:var(--primary);color:var(--on-primary);font:inherit;font-size:13px;font-weight:700;
           cursor:pointer;display:inline-flex;align-items:center;gap:8px;white-space:nowrap}
  .btn-pri:hover{filter:brightness(1.08)}
  .btn-danger{height:32px;padding:0 16px;border-radius:var(--r);border:0;background:var(--bad);color:#fff;font:inherit;font-size:13px;font-weight:700;cursor:pointer;transition:filter .15s}
  .btn-danger:hover{filter:brightness(1.1)}
  .cf-box{width:min(440px,100%)}
  .up-box{width:min(620px,100%)}
  .up-when{margin:6px 0 16px;font-size:13px;color:var(--fg-75)}
  .up-when b{color:var(--fg);font-weight:600}
  .up-grid{display:flex;flex-wrap:wrap;justify-content:center;gap:12px}
  .up-card{width:176px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px;padding:16px 12px 14px;border-radius:12px;background:var(--bg);box-shadow:var(--hl);min-width:0}
  .up-pic{width:72px;height:72px;border-radius:50%;object-fit:cover;background:var(--input);border:2px solid var(--accent);margin-bottom:4px}
  .up-name{font-size:15px;font-weight:700}
  .up-q{font-size:12px;font-weight:700;color:var(--fg-50)}
  .up-tags{display:flex;flex-wrap:wrap;justify-content:center;gap:6px}
  .up-tag{display:inline-flex;align-items:center;gap:6px;height:24px;padding:0 9px;border-radius:99px;background:var(--fg-10);font-size:12px;font-weight:600;color:var(--fg-75)}
  .up-src{margin-top:6px}
  .up-ico{width:16px;height:16px;object-fit:contain;flex:none}
  .up-ico.wp{filter:invert(1);mix-blend-mode:screen;border-radius:3px}
  :root.light .up-ico.wp{filter:none;mix-blend-mode:multiply}
  .up-tag.el{color:color-mix(in oklab,var(--ec) 75%,var(--fg));background:color-mix(in oklab,var(--ec) 14%,transparent)}
  :root.light .up-tag.el{color:color-mix(in oklab,var(--ec) 45%,var(--fg));background:color-mix(in oklab,var(--ec) 18%,transparent)}
  .el-ico{width:14px;height:14px;object-fit:contain;flex:none}
  button.hn-up{width:100%;font:inherit;text-align:left;cursor:pointer}
  .hn-up.tz{grid-template-columns:auto minmax(0,1fr) auto auto}
  .hn-up.tz:hover{border-color:color-mix(in oklab,var(--primary) 55%,var(--accent));transform:translateY(-2px)}
  #cfText{margin:6px 0 0;color:var(--fg-75);font-size:14px;line-height:21px}
  .cf-btns{display:flex;justify-content:flex-end;gap:10px;margin-top:20px}
  .cf-btns .btn-sm{height:32px}
  .btn-pri svg{width:15px;height:15px}
  /* ---------- build page */
  .back{display:inline-flex;align-items:center;gap:4px;margin-bottom:10px;font-size:13px;text-decoration:none}
  .bd-prev{padding:16px}
  .bd-prev canvas{display:block;width:100%;height:auto;border-radius:var(--r);background:#0b0b10}
  .bd-prev .note{margin:10px 4px 0}
  /* echo checker: set bonuses the swap breaks or completes */
  .diff tr.dim td{opacity:.45}
  .diff.types .share{height:3px;margin-top:5px;border-radius:3px;background:var(--accent);max-width:160px;overflow:hidden}
  .diff.types .share i{display:block;height:100%;background:var(--primary);border-radius:3px;transition:width .7s var(--ease)}
  .ec-from{gap:12px;justify-content:flex-start;margin:4px 0 18px}
  .ec-from .bd-slot{width:52px;height:52px}
  .ec-from .bd-slot .set{width:22px;height:22px;padding:2px;right:-4px;bottom:-4px}
  .ec-from .bd-slot .cost{width:19px;height:19px;font-size:10px;left:-4px;top:-4px}
  .ec-from .bd-slot .plus{font-size:16px;font-weight:600}
  .ec-from .bd-slotw{font-size:11px;gap:6px}
  .set-chg{display:grid;gap:8px;margin:14px 0 10px}
  .sc{display:flex;gap:10px;align-items:flex-start;padding:10px 12px;border-radius:var(--r);background:var(--bg);box-shadow:var(--hl);border-left:3px solid var(--bad-t)}
  .sc.on{border-left-color:var(--good-t)}
  .sc img{width:28px;height:28px;flex:none}
  .sc b{display:block;font-size:13px;font-weight:600;color:var(--bad-t)}
  .sc.on b{color:var(--good-t)}
  .sc span{font-size:12px;line-height:17px;color:var(--fg-75)}
  .bd-echoes{margin-top:24px}
  /* ---------- Teams page */
  .fc-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(330px,100%),1fr));gap:12px}
  .fc{position:relative;display:grid;grid-template-columns:56px minmax(0,1fr);gap:14px;padding:14px 16px 14px 14px;border-radius:12px;background:var(--input);border:1px solid var(--accent);
    color:inherit;text-decoration:none;transition:border-color .2s var(--ease),transform .2s var(--ease)}
  .fc:hover{border-color:color-mix(in oklab,var(--primary) 55%,var(--accent));transform:translateY(-2px)}
  .fc-n{position:absolute;top:10px;right:12px;font-size:12px;font-weight:800;color:var(--fg-50);font-variant-numeric:tabular-nums}
  .fc-pic,.tm-pic{width:56px;height:56px;border-radius:50%;overflow:hidden;background:var(--card);border:2px solid var(--accent);flex:none}
  .fc-pic img,.tm-pic img{width:100%;height:100%;object-fit:cover;display:block}
  .fc-top{display:flex;align-items:center;gap:6px;flex-wrap:wrap;padding-right:22px}
  .fc-top b{font-size:15px;font-weight:700;margin-right:2px}
  .fc-bar{height:4px;margin:9px 0 2px;border-radius:4px;background:var(--fg-10);overflow:hidden}
  .fc-bar i{display:block;height:100%;border-radius:4px;background:var(--primary);transition:width .7s var(--ease)}
  :root[data-theme="aurora"] .fc-bar i{background:var(--grad)}
  .fc-why{margin:8px 0 0;padding-left:16px;font-size:12.5px;line-height:19px;color:var(--fg-75)}
  .fc-why b{color:var(--fg);font-weight:600}
  .tm-chip{display:inline-flex;align-items:center;height:20px;padding:0 7px;border-radius:99px;font-size:11px;font-weight:800;color:var(--fg-75);background:var(--fg-10)}
  .tm-chip.tier.tSS{color:var(--five);background:var(--five-soft)} .tm-chip.tier.tSp{color:var(--four);background:var(--four-soft)}
  .tm-chip.tier.tS{color:var(--three);background:color-mix(in oklab,var(--three) 14%,transparent)}
  .tm-chip.lim{color:var(--primary);background:color-mix(in oklab,var(--primary) 14%,transparent)}
  .tm-chip.ok{color:var(--good-t);background:color-mix(in oklab,var(--good) 16%,transparent)}
  .tm-tools{display:flex;align-items:center;gap:10px;margin-left:auto;flex-wrap:wrap}
  .tm-who{min-width:220px}
  .tm-who .li-l img{width:24px;height:24px;border-radius:50%;object-fit:cover;background:var(--accent)}
  .tm-count{margin:-6px 0 14px}
  .tc-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(360px,100%),1fr));gap:12px}
  .tc{padding:14px 16px;border-radius:12px;background:var(--input);border:1px solid var(--accent)}
  .tc-head{display:flex;align-items:center;gap:8px;margin-bottom:12px}
  .tc-head b{font-size:14px;font-weight:700;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .tc-link{margin-left:auto;display:inline-flex;align-items:center;gap:4px;font-size:12px;color:var(--fg-50);text-decoration:none;flex:none;transition:color .2s var(--ease)}
  .tc-link:hover{color:var(--fg)}
  .tc-mems{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}
  .tc-aka{margin-top:10px;font-size:11.5px;color:var(--fg-50)}
  .tm-mem{display:flex;flex-direction:column;align-items:center;text-align:center;gap:3px;padding:8px 4px;border-radius:10px;color:inherit;text-decoration:none;transition:background .2s var(--ease)}
  a.tm-mem:hover{background:var(--fg-10)}
  .tm-mem .tm-pic{width:52px;height:52px;margin-bottom:4px}
  .tm-pic.miss{opacity:.35;filter:grayscale(1)}
  .tm-name{font-size:13px;font-weight:600;line-height:17px}
  .tm-role{font-size:11px;color:var(--fg-50)}
  .tm-sub{font-size:11px;color:var(--mid-t)}
  .tm-sets{display:flex;gap:6px;justify-content:center;margin-top:3px}
  .tm-sets span{display:inline-flex;align-items:center;gap:2px;font-size:11px;font-weight:700;color:var(--fg-50)}
  .tm-sets img{width:18px;height:18px}
  .tm-pulls{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(300px,100%),1fr));gap:10px;margin-top:14px}
  .tm-pull{display:flex;gap:12px;align-items:center;padding:10px 12px;border-radius:12px;background:var(--input);border:1px solid var(--accent)}
  .tm-pull .tm-pic{width:44px;height:44px}
  .tm-pull .note{display:block;margin-top:3px}
  .tm-pull{flex-wrap:wrap;cursor:pointer;align-self:start;transition:border-color .2s}
  .tm-pull:hover,.tm-pull:focus-visible,.tm-pull.on{border-color:color-mix(in oklab,var(--primary) 45%,var(--accent));outline:none}
  .tm-pull .tp-body{flex:1;min-width:0}
  .tm-pull .sf-chev{margin-left:auto}
  .tm-pull.on .sf-chev{transform:rotate(180deg);color:var(--primary)}
  .tm-pull>.sf-det{flex:1 1 100%;margin-top:-12px}
  .tm-pull>.sf-det.on{margin-top:0}
  .tp-list{display:flex;flex-direction:column;gap:6px;padding-top:4px}
  .tp-t{display:flex;align-items:center;justify-content:space-between;gap:10px;padding:6px 8px;border-radius:10px;background:color-mix(in oklab,var(--fg) 4%,transparent)}
  .tp-t b{font-size:12.5px;font-weight:600;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .tp-m{display:flex;gap:4px;flex:none}
  .tp-m .tm-pic{width:30px;height:30px;border-width:1.5px}
  .fc-meta{margin-top:6px;font-size:11.5px;color:var(--fg-50)}
  .fc-steps{margin:8px 0 0;padding:0;list-style:none;counter-reset:st;display:flex;flex-direction:column;gap:6px}
  .fc-steps li{counter-increment:st;display:grid;grid-template-columns:18px minmax(0,1fr);column-gap:8px;font-size:12.5px;line-height:18px}
  .fc-steps li::before{content:counter(st);grid-row:span 2;width:18px;height:18px;border-radius:50%;display:grid;place-items:center;font-size:10.5px;font-weight:700;
    color:var(--primary);background:color-mix(in oklab,var(--primary) 15%,transparent)}
  .fc-steps b{font-weight:600}
  .fc-steps small{font-size:11.5px;line-height:16px;color:var(--fg-75)}
  #hmPull{margin-bottom:24px}
  #hmPull .panel-head{margin-bottom:18px}
  .pn-secs{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,600px),1fr));gap:22px 24px}
  .pn-sec{min-width:0;display:flex;flex-direction:column}
  .pn-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,270px),1fr));gap:12px;flex:1}
  .pn-h{display:flex;align-items:baseline;gap:8px;margin:2px 0 10px;font-size:14px;line-height:20px;font-weight:600;color:var(--fg-75)}
  .pn-h small{margin-left:auto;font-size:12px;font-weight:500;color:var(--fg-50)}
  .pn-card{display:flex;flex-direction:column;gap:12px;padding:16px;border-radius:12px;background:var(--input);border:1px solid var(--accent);min-width:0}
  :root.light .pn-card{background:var(--bg)}
  .pn-ban{display:flex;align-items:baseline;justify-content:space-between;gap:8px;font-size:10.5px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--fg-50)}
  .pn-ban small{font-size:10.5px;font-weight:600;letter-spacing:0;text-transform:none;white-space:nowrap}
  .pn-top{display:flex;align-items:center;gap:10px;min-width:0}
  .pn-pic{width:48px;height:48px;border-radius:50%;overflow:hidden;flex:none;background:var(--card);border:2px solid var(--accent)}
  .pn-pic.w{border-radius:12px}
  .pn-pic img{width:100%;height:100%;object-fit:cover;display:block}
  .pn-nm{display:flex;flex-direction:column;min-width:0;flex:1}
  .pn-nm b{font-size:15px;line-height:20px;overflow-wrap:anywhere}
  .pn-node{font-weight:600;color:var(--fg);text-decoration:underline dotted color-mix(in oklab,var(--fg) 40%,transparent);text-underline-offset:3px;cursor:help}
  .pn-nm small{font-size:11.5px;color:var(--fg-50)}
  .pn-v{flex:none;display:inline-flex;align-items:center;height:22px;padding:0 9px;border-radius:99px;font-size:11.5px;font-weight:700;white-space:nowrap}
  .pn-v.sm{height:17px;padding:0 6px;font-size:10px;vertical-align:1px}
  .pn-v.v1{color:var(--good-t);background:color-mix(in oklab,var(--good) 16%,transparent)}
  .pn-v.v2{color:var(--primary);background:color-mix(in oklab,var(--primary) 16%,transparent)}
  .pn-v.v3{color:var(--mid-t);background:color-mix(in oklab,var(--mid) 16%,transparent)}
  .pn-v.v4{color:var(--fg-50);background:color-mix(in oklab,var(--fg) 8%,transparent)}
  .pn-why{margin:0;padding-left:16px;font-size:12.5px;line-height:19px;color:var(--fg-75);display:flex;flex-direction:column;gap:6px}
  .pn-pics{display:flex;flex:none}
  .pn-pics .pn-pic{box-shadow:0 0 0 2px var(--input)}
  :root.light .pn-pics .pn-pic{box-shadow:0 0 0 2px var(--bg)}
  .pn-pics .pn-pic + .pn-pic{margin-left:-14px}
  .pn-nm .pn-pre{font-size:10.5px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--mid-t)}
  .pn-pic.xs{width:28px;height:28px;border-width:1px}
  .pn-pic.xs.w{border-radius:8px}
  .pn-or{display:flex;align-items:center;gap:10px;font-size:12.5px;line-height:18px;color:var(--fg-75)}
  .pn-or b{color:var(--fg);font-weight:600}
  .pn-keep{font-size:12px;line-height:17px;color:var(--fg-50)}
  .pn-now{display:flex;flex-direction:column;gap:10px;margin-top:2px;padding:12px;border-radius:10px;background:color-mix(in oklab,var(--fg) 4%,transparent);border:1px solid color-mix(in oklab,var(--fg) 6%,transparent)}
  .pn-now-h{display:flex;align-items:center;gap:8px;min-width:0;font-size:12.5px;line-height:18px;color:var(--fg-50)}
  .pn-now-h b{color:var(--fg-75);font-weight:600}
  .pn-now .pn-why{color:var(--fg-50)}
  .pn-why b{color:var(--fg);font-weight:600}
  .nx-each{font-size:12.5px;color:var(--fg-50);cursor:help;text-decoration:underline dotted color-mix(in oklab,var(--fg) 30%,transparent);text-underline-offset:3px}
  .cm-sum.nx-sum{margin:0 0 14px}
  .nx-sum b{display:inline}
  .nx-list{columns:560px 2;column-gap:24px}
  .nx-list > .nx-row{break-inside:avoid;margin-bottom:6px}
  .nx-kind{grid-column:span 2;justify-self:end;font-size:12.5px;font-weight:600;color:var(--fg-75);padding:3px 10px;border-radius:999px;background:var(--accent);white-space:nowrap}
  .nx-kind.team{color:var(--good-t);background:color-mix(in oklab,var(--good) 16%,transparent)}
  .nx-row{display:grid;grid-template-columns:22px 28px minmax(140px,1.3fr) minmax(50px,1fr) 62px 66px;align-items:center;gap:12px;padding:8px 12px;border-radius:10px;background:var(--input);border:1px solid transparent;min-width:0;transition:border-color .25s,background-color .25s}
  :root.light .nx-row{background:var(--bg)}
  .nx-row.on{border-color:color-mix(in oklab,var(--good) 65%,var(--accent))}
  .nx-n{font-size:13px;font-weight:700;color:var(--fg-50);text-align:right;font-variant-numeric:tabular-nums}
  .nx-nm{display:flex;flex-direction:column;min-width:0}
  .nx-nm b{font-size:13.5px;line-height:18px;font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .nx-nm small{font-size:11.5px;line-height:16px;color:var(--fg-50);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .nx-nm small .pn-node{color:var(--fg-50);font-weight:500}
  .nx-bar{display:block;min-width:0}
  .nx-bar .track{display:block;height:6px}
  .nx-bar .track i{background:var(--primary)}
  .nx-row.on .nx-bar .track i{background:var(--good)}
  .nx-row.sup .nx-bar .track i{background:var(--fg-50)}
  .nx-g{font-size:15px;font-weight:700;text-align:right;font-variant-numeric:tabular-nums;text-decoration-color:color-mix(in oklab,var(--fg) 25%,transparent)}
  .nx-row.sup .nx-g{color:var(--fg-50)}
  .nx-rt{font-size:11px;text-align:right;white-space:nowrap}
  .nx-rt .pn-node{text-decoration:none}
  .nx-h{margin:18px 0 8px}
  @media (max-width:560px){.nx-row{grid-template-columns:18px 28px minmax(0,1fr) 56px;row-gap:6px}.nx-bar{grid-column:3/5;grid-row:2}.nx-rt{display:none}}
  .cm-st{color:var(--five);letter-spacing:1px}
  .cm-sum{margin:16px 0 0;font-size:13.5px;line-height:21px;color:var(--fg-75)}
  .cm-sum b{color:var(--fg);font-weight:600}
  .pn-also{display:flex;flex-direction:column;gap:8px;margin-top:auto;border-top:1px solid var(--accent);padding-top:12px}
  .pn-also-h{font-size:10.5px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--fg-50)}
  .pn-ar{display:flex;align-items:center;gap:10px;min-width:0}
  .pn-an{display:flex;flex-direction:column;min-width:0;flex:1}
  .pn-an b{font-size:12.5px;line-height:17px;font-weight:600;color:var(--fg-75);overflow-wrap:anywhere}
  .pn-an small{font-size:11px;line-height:15px;color:var(--fg-50)}
  .pn-ar .pn-v{cursor:help}
  .dd-menu li .rec{display:inline-flex;align-items:center;gap:4px;height:18px;margin:0 auto 0 -6px;padding:0 7px 0 6px;border-radius:99px;flex:none;
    font-style:normal;font-size:10.5px;font-weight:700;letter-spacing:.01em;color:var(--primary);
    background:color-mix(in oklab,var(--primary) 14%,transparent);box-shadow:inset 0 0 0 1px color-mix(in oklab,var(--primary) 35%,transparent);transition:background-color .2s}
  .dd-menu li .rec::before{content:"";width:8px;height:8px;flex:none;background:currentColor;
    clip-path:polygon(50% 0,63% 35%,100% 38%,71% 61%,80% 100%,50% 78%,20% 100%,29% 61%,0 38%,37% 35%)}
  .dd-menu li:hover .rec,.dd-menu li.act .rec{background:color-mix(in oklab,var(--primary) 22%,transparent)}
  :root.light .dd-menu li .rec{color:color-mix(in oklab,var(--primary) 65%,var(--fg))}
  .dd-menu li.is-rec + li:not(.is-rec):not(.hide){position:relative;margin-top:9px}
  .dd-menu li.is-rec + li:not(.is-rec):not(.hide)::before{content:"";position:absolute;left:8px;right:8px;top:-5px;height:1px;background:var(--accent);pointer-events:none}
  .ep-rec h3{color:var(--primary)}
  /* ---------- Build page recommendations */
  #bdAdvice{margin-top:24px}
  .adv-lead{margin:0 0 12px;font-size:14px;line-height:21px;color:var(--fg-75)}
  .adv-lead b{font-weight:700}
  .adv-grade{color:var(--g)} :root.light .adv-grade{color:color-mix(in oklab,var(--g) 55%,var(--fg))}
  .adv-echoes{display:flex;flex-direction:column;gap:10px;margin-top:14px}
  .adv-echo{display:grid;grid-template-columns:auto minmax(0,1fr) 52px;gap:16px;align-items:center;padding:12px 16px 12px 12px;border-radius:12px;background:var(--input);border:1px solid var(--accent);transition:border-color .25s var(--ease)}
  .adv-echo.worst{border-color:color-mix(in oklab,var(--primary) 45%,var(--accent))}
  .adv-echo .bd-slot{width:56px;height:56px}
  .adv-top{display:flex;align-items:baseline;gap:10px;flex-wrap:wrap}
  .adv-top b{font-size:14px;font-weight:600}
  .adv-num{margin-left:auto}
  .adv-tag{display:inline-flex;align-items:center;height:20px;padding:0 8px;margin-right:6px;border-radius:99px;font-size:11px;font-weight:700;color:var(--primary);background:color-mix(in oklab,var(--primary) 14%,transparent)}
  .adv-tag.bad{color:var(--bad-t);background:color-mix(in oklab,var(--bad) 16%,transparent)}
  .sk-rows{display:flex;flex-direction:column;gap:6px}
  .sk-row{display:grid;grid-template-columns:minmax(0,1fr) auto 64px 104px;gap:14px;align-items:center;padding:9px 14px;border-radius:10px;background:color-mix(in oklab,var(--input) 30%,transparent);border:1px solid var(--accent)}
  .sk-name{font-size:14px;font-weight:600}
  .sk-stars{color:var(--five);font-size:13px;letter-spacing:1px;white-space:nowrap}
  .sk-stars i{font-style:normal;color:color-mix(in oklab,var(--fg) 24%,transparent)}
  :root.light .sk-stars i{color:color-mix(in oklab,var(--fg) 32%,transparent)}
  .sk-lv{font-size:14px;font-weight:700;text-align:right;white-space:nowrap;font-variant-numeric:tabular-nums}
  .sk-lv small{font-weight:500;color:var(--fg-50)}
  .sk-lv.max{color:var(--fg-50)}
  .sk-row > span:last-child{text-align:right}
  @media (max-width:640px){.sk-row{grid-template-columns:minmax(0,1fr) auto;grid-template-areas:"n s" "t l";gap:6px 10px}.sk-name{grid-area:n}.sk-stars{grid-area:s;text-align:right}.sk-lv{grid-area:l}.sk-row > span:last-child{grid-area:t;text-align:left}}
  .adv-tag.dim{color:var(--fg-50);background:var(--fg-10)}
  .adv-bar{height:6px;margin-top:9px;border-radius:6px;background:var(--fg-10);overflow:hidden}
  .adv-bar i{display:block;height:100%;border-radius:6px;background:var(--c);transition:width .7s var(--ease)}
  .adv-bar.good{--c:var(--good)} .adv-bar.mid{--c:var(--mid)} .adv-bar.bad{--c:var(--bad)}
  .tiles.goals{grid-template-columns:repeat(auto-fit,minmax(118px,1fr));gap:10px;margin:0 0 18px}
  .tile.goal{padding:12px 14px}
  .tile.goal .l{display:flex;align-items:center;gap:4px}
  .tile.goal .v{font-size:20px;line-height:28px}
  .tile.goal .adv-bar{margin:4px 0 6px}
  .adv-score{font-size:18px;font-weight:800;text-align:right;font-variant-numeric:tabular-nums}
  .adv-list{margin:10px 0 0;padding-left:18px;font-size:13px;line-height:20px;color:var(--fg-75)}
  .adv-list li{margin-top:3px}
  .adv-list b{color:var(--fg);font-weight:600}
  .adv-w{display:inline-flex;align-items:center;gap:10px}
  .adv-w img{width:32px;height:32px;border-radius:8px;object-fit:cover;background:var(--input)}
  .adv-w .qi{margin-left:8px}
  .wl{display:flex;flex-direction:column;gap:6px}
  .wl-row,.wl-head{display:grid;grid-template-columns:28px 40px minmax(0,1fr) auto 84px;align-items:center;gap:12px}
  .wl.norank .wl-row{grid-template-columns:40px minmax(0,1fr) auto 84px}
  .wl-head{grid-template-columns:minmax(0,1fr) auto 84px;padding:0 14px;font-size:12px;font-weight:600;color:var(--fg-50);white-space:nowrap}
  .wl-head.sub{margin-top:14px}
  .wl-row{padding:8px 14px;border-radius:10px;border:1px solid var(--accent);background:color-mix(in oklab,var(--input) 30%,transparent);transition:background .2s,border-color .2s}
  .wl-row:hover{border-color:color-mix(in oklab,var(--primary) 40%,var(--accent))}
  .wl-row.cur{border-color:color-mix(in oklab,var(--primary) 55%,transparent);background:color-mix(in oklab,var(--primary) 8%,transparent)}
  .wl-rank{display:grid;place-items:center;width:26px;height:26px;border-radius:50%;font-size:13px;font-weight:700;color:var(--fg-75);background:var(--fg-10);font-variant-numeric:tabular-nums}
  .wl-rank:empty{background:none}
  .adv-lv{display:flex;align-items:flex-start;gap:8px}
  .adv-lv .up{width:16px;height:16px;flex:none;margin-top:2px;padding:2px;border-radius:50%;color:var(--primary);background:color-mix(in oklab,var(--primary) 16%,transparent)}
  .ss-list{display:flex;flex-direction:column;gap:6px}
  .ss-row{display:grid;grid-template-columns:26px minmax(0,1fr) minmax(0,auto) auto;align-items:center;gap:12px;padding:8px 12px;border-radius:10px;
    background:var(--bg);box-shadow:var(--hl);border:1px solid transparent;transition:border-color .25s}
  .ss-row.cur{border-color:color-mix(in oklab,var(--primary) 50%,transparent)}
  .ss-row .adv-tag{margin:0;height:18px;font-size:10.5px}
  .ss-sets{display:flex;flex-wrap:wrap;gap:4px 14px;min-width:0}
  .ss-set{display:inline-flex;align-items:center;gap:6px;font-size:13px;font-weight:500;white-space:nowrap}
  .ss-set img{width:22px;height:22px;object-fit:contain;flex:none}
  .ss-set small{font-size:11px;font-weight:700;color:var(--fg-50)}
  .ss-echo{display:inline-flex;align-items:center;gap:7px;min-width:0;font-size:12.5px;color:var(--fg-75)}
  .ss-echo > span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .ss-echo img{width:28px;height:28px;flex:none;border-radius:50%;object-fit:cover;background:color-mix(in oklab,var(--card),var(--accent));box-shadow:0 0 0 1px var(--input)}
  .ss-echo.on img{box-shadow:0 0 0 2px var(--primary)}
  @media (max-width:640px){.ss-row{grid-template-columns:26px minmax(0,1fr) auto}.ss-echo{grid-column:2/-1;grid-row:2}}
  .wl-rank.top{color:var(--bg);background:var(--five)}
  :root.light .wl-rank.top{color:#fff}
  .wl-ic{width:40px;height:40px;border-radius:9px;overflow:hidden;background:var(--input);border:2px solid transparent}
  .wl-ic.q5{border-color:var(--five)}.wl-ic.q4{border-color:var(--four)}.wl-ic.q3{border-color:var(--three)}
  .wl-ic img{width:100%;height:100%;object-fit:cover;display:block}
  .wl-main{display:flex;flex-direction:column;gap:4px;min-width:0}
  .wl-name{display:flex;align-items:center;gap:8px;font-size:14px;font-weight:600;white-space:nowrap}
  .wl-name .qi{flex:none}
  .wl-tags{display:flex;flex-wrap:wrap;gap:4px}
  .wl-tags .adv-tag{margin:0;height:18px;font-size:10.5px}
  .wl-stat{font-size:13px;color:var(--fg-75);text-align:right;white-space:nowrap;font-variant-numeric:tabular-nums}
  .wl-gain{font-size:13px;font-weight:700;text-align:right;font-variant-numeric:tabular-nums}
  .wl-gain .muted{color:var(--fg-50);font-weight:600}
  .wl-row.off .wl-ic img{filter:grayscale(.5);opacity:.55}
  .wl-row.off .wl-name{color:var(--fg-50)}
  .wl-row.off .wl-stat{color:var(--fg-50)}
  @media (max-width:640px){
    .wl-row{grid-template-columns:24px 36px minmax(0,1fr) auto;gap:4px 10px;padding:8px 10px}
    .wl.norank .wl-row{grid-template-columns:36px minmax(0,1fr) auto}
    .wl-row > .wl-rank,.wl-row > .wl-ic,.wl-row > .wl-gain{grid-row:1/3}
    .wl-row > .wl-stat{grid-row:2;grid-column:3;text-align:left;font-size:12px}
    .wl.norank .wl-row > .wl-stat{grid-column:2}
    .wl-row > .wl-gain{grid-column:4}.wl.norank .wl-row > .wl-gain{grid-column:3}
    .wl-ic{width:36px;height:36px}.wl-rank{width:22px;height:22px;font-size:12px}
    .wl-head .wl-stat{display:none}.wl-head{grid-template-columns:minmax(0,1fr) auto;padding:0 10px}
  }
  /* echo slots (round, like the in-game echo bar) + the editor of the selected one */
  .bd-slots{display:flex;gap:18px;flex-wrap:wrap;justify-content:center;margin-bottom:28px}
  .bd-slotw{display:flex;flex-direction:column;align-items:center;gap:8px;font-size:12px;color:var(--fg-50);font-variant-numeric:tabular-nums}
  .bd-slot{position:relative;width:76px;height:76px;border-radius:50%;border:2px dashed var(--input);padding:0;cursor:pointer;
           background:color-mix(in oklab,var(--input) 25%,transparent);display:flex;align-items:center;justify-content:center;transition:border-color .15s,transform .15s}
  .bd-slot:hover{transform:translateY(-2px)}
  .bd-slot.has{border-style:solid;border-color:var(--accent)}
  .bd-slot.on{border:2px solid var(--primary)}
  .bd-slot .pic{width:100%;height:100%;border-radius:50%;object-fit:cover}
  .bd-slot .plus,.bd-pick .plus{font-size:30px;line-height:1;font-weight:300;color:var(--fg-50)}
  .bd-slot .set{position:absolute;right:-5px;bottom:-5px;width:28px;height:28px;border-radius:50%;padding:3px;background:var(--card);border:1px solid var(--accent)}
  .bd-slot .cost{position:absolute;left:-5px;top:-5px;width:24px;height:24px;border-radius:50%;background:var(--card);border:1px solid var(--accent);
                 font-size:11px;font-weight:800;color:var(--fg-75);display:flex;align-items:center;justify-content:center}
  .bd-slot .todo{position:absolute;right:0;top:2px;width:10px;height:10px;border-radius:50%;background:var(--primary);box-shadow:0 0 0 2px var(--card)}
  .bd-slotw.on{color:var(--primary)}
  .bd-edit{display:grid;grid-template-columns:240px minmax(0,1fr);gap:40px;align-items:start;padding-top:24px;border-top:1px solid var(--accent)}
  .bd-left{display:flex;flex-direction:column;align-items:center;gap:10px;text-align:center}
  .bd-left .field{width:100%;text-align:left;margin-top:8px}
  .bd-pick{width:128px;height:128px;border-radius:50%;border:2px dashed var(--input);padding:0;cursor:pointer;overflow:hidden;
           background:radial-gradient(circle at 50% 45%,oklch(40% .03 285 / .55),transparent 70%);display:flex;align-items:center;justify-content:center;transition:border-color .15s}
  .bd-pick.has{border-style:solid;border-color:var(--accent)}
  .bd-pick:hover{border-color:var(--primary)}
  .bd-pick img{width:100%;height:100%;object-fit:cover}
  .bd-pick .plus{font-size:44px}
  .bd-ename{font-weight:700;font-size:16px;line-height:22px}
  @media (max-width:767px){ .bd-edit{grid-template-columns:minmax(0,1fr);gap:24px} .bd-slots{gap:8px;flex-wrap:nowrap} .bd-slotw{font-size:11px} .bd-slot{width:50px;height:50px}
    .bd-slot .set{width:22px;height:22px;padding:2px} .bd-slot .cost{width:20px;height:20px;font-size:10px} }
  /* echo picker */
  .modal{position:fixed;inset:0;z-index:60;background:rgba(5,5,8,.72);backdrop-filter:blur(4px);display:flex;align-items:center;justify-content:center;padding:24px}
  .modal[hidden]{display:none}
  .modal-box{width:min(780px,100%);max-height:min(86vh,840px);display:flex;flex-direction:column;background:var(--card);border:1px solid var(--accent);
             border-radius:12px;box-shadow:0 24px 64px rgba(0,0,0,.6)}
  .modal-head{display:flex;align-items:center;justify-content:space-between;padding:18px 20px 0}
  .modal-head h2{margin:0;font-size:18px;font-weight:600}
  .modal-x{width:32px;height:32px;border-radius:var(--r);border:1px solid var(--accent);background:var(--bg);color:var(--fg-75);font-size:20px;line-height:1;cursor:pointer}
  .modal-x:hover{color:var(--fg);border-color:var(--input)}
  .modal-tools{display:flex;gap:12px;flex-wrap:wrap;padding:16px 20px;border-bottom:1px solid var(--accent)}
  .modal-tools .inp{flex:1 1 220px;width:auto}
  .modal-tools .dd-btn{min-width:250px}
  .modal-body{overflow:auto;padding:4px 20px 20px}
  .modal-body h3{margin:18px 0 10px;font-size:12px;letter-spacing:.06em;text-transform:uppercase;color:var(--fg-50)}
  .ep-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(92px,1fr));gap:10px 6px}
  .ep-tile{display:flex;flex-direction:column;align-items:center;gap:6px;background:none;border:0;padding:8px 2px;border-radius:var(--r);cursor:pointer;
           color:var(--fg-75);font:inherit;font-size:12px;line-height:15px;text-align:center}
  .ep-tile:hover{background:var(--accent);color:var(--fg)}
  .ep-pic{display:block;width:64px;height:64px;border-radius:50%;overflow:hidden;border:2px solid var(--accent);background:oklch(37% .03 285 / .35)}
  .ep-pic img{width:100%;height:100%;object-fit:cover;display:block}
  .ep-tile.on .ep-pic{border-color:var(--primary)}
  .ep-tile.on{color:var(--primary)}
  body.noscroll{overflow:hidden}
  /* -/+ stepper (skill levels) */
  .step{display:flex;align-items:center;justify-content:space-between;height:36px;padding:0 4px;border-radius:var(--r);border:1px solid var(--input);
        background:color-mix(in oklab,var(--input) 30%,transparent)}
  .step b{font-size:15px;font-variant-numeric:tabular-nums}
  .step-n{width:3ch;min-width:0;height:26px;padding:0;border:0;border-radius:6px;background:transparent;color:var(--fg);font:inherit;font-size:15px;font-weight:700;
    text-align:center;font-variant-numeric:tabular-nums;cursor:text;transition:background-color .15s,box-shadow .15s}
  .step-n:hover{background:color-mix(in oklab,var(--accent) 60%,transparent)}
  .step-n:focus{outline:none;background:var(--input);box-shadow:0 0 0 2px var(--primary)}
  .step-n.bump{animation:bump .3s var(--ease)}
  .step button{width:28px;height:28px;border-radius:6px;border:0;background:none;color:var(--fg-75);font-size:17px;line-height:1;cursor:pointer}
  .step button:hover:not(:disabled){background:var(--accent);color:var(--fg)}
  .step button:disabled{opacity:.3;cursor:default}
  .erow.two{grid-template-columns:max-content minmax(0,1fr)}
  .bd-eico{width:32px;height:32px;border-radius:8px;background:var(--accent);object-fit:contain;margin-right:4px}
  .bd-echoes .panel-head{margin-bottom:20px}
  .bd-echoes h2{font-size:17px}
  .skills{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:16px}
  .stree{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:12px;align-items:end;padding-top:6px}
  .st-col{display:flex;flex-direction:column;align-items:center;min-width:0}
  @media (max-width:520px){
    .stree{gap:6px}
    .st-skill .step{flex-direction:column-reverse;height:auto;padding:2px 0;gap:0}
    .st-skill .step button{width:100%;height:24px}
    .wl-name,.ss-set{white-space:normal}
  }
  .st-lk{width:2px;height:var(--lk);min-height:6px;margin:5px 0;border-radius:1px;background:var(--fg-10)}
  .st-node{display:flex;flex-direction:column;align-items:center;max-width:100%;padding:0;border:0;background:none;color:var(--fg-50);font:inherit;cursor:pointer;transition:color .2s}
  .st-node i{display:grid;place-items:center;width:40px;height:40px;margin-bottom:6px;border-radius:50%;border:2px dashed color-mix(in oklab,var(--fg) 28%,transparent);
             transition:border-color .2s,background .2s,box-shadow .2s}
  .st-node i::before{content:"";width:9px;height:9px;transform:rotate(45deg);border:1.5px solid currentColor;border-radius:1px;transition:background .2s,border-color .2s}
  .st-node.dia i{width:32px;height:32px;margin:4px 0 10px;border-radius:7px;transform:rotate(45deg)}
  .st-node.dia i::before{transform:none}
  .st-node span{max-width:100%;font-size:11px;line-height:14px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .st-node b{font-size:12px;line-height:16px;font-weight:700;font-variant-numeric:tabular-nums}
  .st-node:hover{color:var(--fg-75)}
  .st-node:hover i{border-color:var(--primary)}
  .st-node.on{color:var(--fg-75)}
  .st-node.on i{border:2px solid var(--primary);background:color-mix(in oklab,var(--primary) 18%,transparent);box-shadow:0 0 14px color-mix(in oklab,var(--primary) 30%,transparent)}
  .st-node.on i::before{background:var(--fg);border-color:var(--fg)}
  .st-node.bump{animation:bump .3s var(--ease)}
  .st-skill{display:flex;flex-direction:column;gap:6px;width:100%;text-align:center}
  .st-name{font-size:13px;line-height:18px;font-weight:600;color:var(--fg-75);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .st-name .lg{display:none}
  .st-wrap{container-type:inline-size}
  @container (min-width:700px){.st-name .lg{display:inline}.st-name .sm{display:none}}
  @container (max-width:520px){.stree{gap:6px}.st-skill .step{padding:0 1px}.st-skill .step button{width:22px}}
  .cv[data-build]{cursor:pointer;transition:transform .15s,box-shadow .15s}
  .cv[data-build]:hover{transform:translateY(-3px);box-shadow:var(--hl-lg)}
  .cv-el{width:18px;height:18px;margin-right:5px;vertical-align:-3px;filter:drop-shadow(0 1px 2px rgba(0,0,0,.6))}
  .cv-bd{position:absolute;top:10px;left:10px;z-index:1;font-size:11px;line-height:18px;font-weight:700;padding:1px 8px;border-radius:99px;
         background:rgba(10,10,14,.7);color:var(--primary)}
  h3{margin:0 0 12px;font-size:14px;line-height:20px;font-weight:600;color:var(--fg-75)}
  .warn{color:var(--mid-t)}
  .flag{display:inline-block;font-size:11px;font-weight:600;padding:1px 6px;border-radius:4px;background:rgba(240,200,90,.12);color:var(--mid-t)}

  /* result tiles */
  .tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:16px;margin-bottom:28px}
  .tile{background:var(--bg);border-radius:var(--r);box-shadow:var(--hl);padding:14px 16px;display:flex;flex-direction:column;gap:2px;min-width:0}
  .tile .l{font-size:12px;line-height:16px;font-weight:600;color:var(--fg-50)}
  .tile .v{font-size:24px;line-height:32px;font-weight:700;font-variant-numeric:tabular-nums;white-space:nowrap}
  .tile .s{font-size:12px;line-height:16px;color:var(--fg-75)}
  .tile.hero .v{font-size:36px;line-height:44px}

  /* collection */
  .coll{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:16px}
  .coll-sec{margin-bottom:32px}
  .coll-sec:last-child{margin-bottom:0}
  .ci{position:relative;display:flex;flex-direction:column;align-items:center;gap:8px;padding:16px 8px 10px;border-radius:var(--r);background:var(--bg);box-shadow:var(--hl);min-width:0}
  .ci.off{opacity:.4}
  .ci.off:hover{opacity:.75}
  .ci .nm{font-size:13px;font-weight:600;line-height:18px;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .ci.q5 .nm{color:var(--five)} .ci.q4 .nm{color:var(--four)}
  .ci .rk{position:absolute;top:8px;right:8px;font-size:12px;font-weight:700;padding:1px 6px;border-radius:4px;background:var(--accent)}
  .ci .rk.max{background:var(--five-soft);color:var(--five)}
  .ci .adj,.wb-row .adj{display:flex;align-items:center;gap:6px;font-size:12px;color:var(--fg-50);font-variant-numeric:tabular-nums}
  .ci .adj.ed span,.wb-row .adj span{color:var(--primary)}
  .ci .adj button,.wb-row .adj button{width:22px;height:22px;border-radius:4px;border:1px solid var(--accent);background:var(--card);cursor:pointer;padding:0;
                  display:flex;align-items:center;justify-content:center;font-weight:700;line-height:1;color:var(--fg)}
  .ci .adj button:hover,.wb-row .adj button:hover{background:var(--accent)}
  .ci .adj button:disabled{opacity:.35;cursor:default;background:var(--card)}
  .ci .rk-adj{margin-top:-2px}
  /* edit mode cards: roomier, so names and the steppers fit */
  .ci{gap:10px;padding:22px 10px 14px}
  .ci .av{--s:84px}
  .ci .nm{font-size:14px;line-height:20px}
  .ci .adj{font-size:13px;gap:8px}
  .ci .adj button{width:26px;height:26px}
  .ci .rk{font-size:13px;padding:2px 7px}
  .wb-list{display:flex;flex-direction:column;gap:8px;margin-bottom:16px}
  .wb-row{display:flex;align-items:center;gap:12px;padding:8px 12px;border-radius:var(--r);background:var(--bg);box-shadow:var(--hl)}
  .wb-row .av{--s:36px}
  .wb-row .nm{flex:1;min-width:0;font-size:13px;font-weight:600;color:var(--five);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .tiles.t3{grid-template-columns:repeat(3,minmax(0,1fr));margin-bottom:16px}
  @media (max-width:560px){.tiles.t3{grid-template-columns:repeat(2,minmax(0,1fr))}}
  .sw{display:flex;align-items:center;gap:10px;background:none;border:0;padding:0;margin-top:4px;cursor:pointer;text-align:left;font:inherit;color:var(--fg-75);font-size:12px;font-weight:600;line-height:16px}
  .sw i{flex:none;position:relative;width:34px;height:20px;border-radius:99px;background:var(--accent);transition:background .15s}
  .sw i::after{content:"";position:absolute;left:3px;top:3px;width:14px;height:14px;border-radius:50%;background:var(--fg-50);transition:transform .15s,background .15s}
  .sw[aria-checked="true"] i{background:var(--primary)}
  .sw[aria-checked="true"] i::after{transform:translateX(14px);background:#fff}
  .sw small{display:block;font-weight:400;color:var(--fg-50)}
  .sw:focus-visible i{outline:2px solid var(--primary);outline-offset:2px}
  /* view mode: big portrait cards */
  .coll.big{grid-template-columns:repeat(auto-fill,minmax(168px,1fr));gap:16px}
  .cv{position:relative;aspect-ratio:3/4;border-radius:var(--r);overflow:hidden;box-shadow:var(--hl);min-width:0;
      background:radial-gradient(120% 80% at 50% 25%,oklch(27% .03 285),var(--bg) 75%);transition:transform .15s,box-shadow .15s}
  .cv.q5{background:radial-gradient(120% 80% at 50% 25%,oklch(32% .06 80 / .9),var(--bg) 75%)}
  .cv.q4{background:radial-gradient(120% 80% at 50% 25%,oklch(30% .07 310 / .9),var(--bg) 75%)}
  .cv:hover{box-shadow:var(--hl-lg);transform:translateY(-2px)}
  .cv::after{content:"";position:absolute;left:0;right:0;bottom:0;height:3px;background:var(--fg-10)}
  .cv.q5::after{background:var(--five)} .cv.q4::after{background:var(--four)}
  .cv .pic{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;object-position:50% 12%}
  .cv .pic.wp{object-fit:contain;object-position:center 40%;padding:14% 14% 30%}
  .cv .pic.rv-l{transform:translateX(-22%);clip-path:polygon(0 0,77% 0,67% 100%,0 100%)}
.cv .pic.rv-r{transform:translateX(22%);clip-path:polygon(33% 0,100% 0,100% 100%,23% 100%)}
.cv .pic.ic{inset:12% 15% auto;width:70%;height:auto;aspect-ratio:1;border-radius:50%}
  .cv .ini{position:absolute;inset:0 0 25%;display:flex;align-items:center;justify-content:center;font-size:40px;font-weight:800;color:var(--fg-10)}
  .cv-rank{position:absolute;top:10px;right:10px;font-size:20px;line-height:28px;font-weight:800;padding:0 10px;border-radius:var(--r);
           background:rgba(12,12,16,.72);backdrop-filter:blur(4px);font-variant-numeric:tabular-nums}
  .cv-rank.max{color:var(--five)}
  .cv-foot{position:absolute;left:0;right:0;bottom:0;padding:48px 12px 14px;background:linear-gradient(transparent,rgba(12,12,16,.94) 55%)}
  .cv-name{font-weight:700;font-size:15px;line-height:20px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .cv.q5 .cv-name{color:var(--five)} .cv.q4 .cv-name{color:var(--four)}
  .pips{display:flex;gap:4px;margin-top:8px}
  .pips i{flex:1;height:4px;border-radius:2px;background:rgba(255,255,255,.14)}
  .cv.q5 .pips i.on{background:var(--five)} .cv.q4 .pips i.on{background:var(--four)}
  .cv-x{font-size:11px;font-weight:600;color:var(--fg-50);margin-top:4px}
  .cv.off .pic,.cv.off .ini{filter:grayscale(1);opacity:.35}
  .cv.off .cv-name{color:var(--fg-50)}

  /* echo checker */
  .erow{display:grid;grid-template-columns:minmax(0,1fr) 112px;gap:8px;margin-bottom:8px}
  .erow.three{grid-template-columns:max-content minmax(0,1fr) 112px}
  .fixv{display:flex;align-items:center;height:36px;padding:0 11px;border-radius:var(--r);font-size:14px;font-weight:500;color:var(--fg-75);font-variant-numeric:tabular-nums;
    background:color-mix(in oklab,var(--input) 10%,transparent);cursor:default}
  .sub-lock{grid-column:1/-1;display:flex;align-items:center;gap:8px;height:36px;padding:0 12px;border-radius:var(--r);border:1px dashed var(--input);
    color:var(--fg-50);font-size:13px;animation:pop .35s var(--ease) both}
  .sub-lock .lk,.ev-sub.lock .lk{width:14px;height:14px;flex:none;opacity:.8}
  .ev-sub.none.lock{font-style:normal}
  .ev-lv{margin-left:auto;align-self:flex-start;flex:none;height:18px;padding:0 7px;border-radius:99px;font-size:10.5px;font-weight:700;line-height:18px;
    color:var(--fg-75);background:color-mix(in oklab,var(--fg) 8%,transparent);box-shadow:inset 0 0 0 1px var(--input)}
  .fixv.main{color:var(--fg);font-weight:600;background:color-mix(in oklab,var(--input) 18%,transparent)}
  .erow.sets{grid-template-columns:minmax(0,1fr) 136px}   /* fits "5 echoes" */
  .erow .fixed{display:flex;align-items:center;height:36px;padding:0 10px;font-size:14px;color:var(--fg-75)}
  .verdict{display:flex;align-items:baseline;gap:14px;flex-wrap:wrap;margin-bottom:20px}
  /* ---------- echo tuning simulator */
  .sim{display:grid;grid-template-columns:minmax(0,1fr) 260px;gap:28px;align-items:start}
  @media (max-width:900px){.sim{grid-template-columns:1fr}}
  .sim-echo{display:flex;flex-direction:column;gap:8px}
  .sim-row{--t:var(--fg-50);position:relative;overflow:hidden;display:grid;grid-template-columns:34px minmax(0,1fr) auto 70px;align-items:center;gap:12px;height:42px;padding:0 14px;
    border-radius:var(--r);background:var(--input);border:1px solid var(--accent);transition:border-color .3s var(--ease),box-shadow .3s var(--ease)}
  .sim-row .lv{font-size:11px;font-weight:700;color:var(--fg-50);font-variant-numeric:tabular-nums}
  .sim-row .k{font-size:14px;color:var(--fg);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .sim-row .v{font-size:15px;font-weight:800;font-variant-numeric:tabular-nums;color:var(--t);text-align:right}
  .sim-row .pips{display:flex;gap:3px;justify-content:flex-end}
  .sim-row .pips i{width:6px;height:6px;border-radius:2px;background:var(--fg-10);transition:background .3s var(--ease)}
  .sim-row .pips i.on{background:var(--t)}
  .sim-row.empty .k{color:var(--fg-50)}
  .sim-row.spin .k{color:var(--fg-50);filter:blur(.4px)}
  .sim-row.t0{--t:var(--good)} .sim-row.t1{--t:var(--three)} .sim-row.t2{--t:var(--four)} .sim-row.t3{--t:var(--five)}
  .sim-row.crit .k{font-weight:700}
  .sim-row.t3{border-color:color-mix(in oklab,var(--five) 55%,var(--accent))}
  .sim-row.hit{animation:simHit .5s var(--ease) both}
  .sim-row.hit::after{content:"";position:absolute;inset:0;pointer-events:none;background:linear-gradient(90deg,transparent,color-mix(in oklab,var(--t) 30%,transparent),transparent);transform:translateX(-100%);animation:simSweep .8s var(--ease) both}
  .sim-row.t3.hit{box-shadow:0 0 22px color-mix(in oklab,var(--five) 30%,transparent)}
  @keyframes simHit{0%{transform:scale(.97)}45%{transform:scale(1.015)}100%{transform:none}}
  @keyframes simSweep{to{transform:translateX(100%)}}
  .sim-side{display:flex;flex-direction:column;gap:10px}
  .sim-cv{display:flex;align-items:baseline;gap:10px;margin-bottom:6px}
  .sim-cv .num{font-size:40px;line-height:48px;font-weight:800;font-variant-numeric:tabular-nums}
  .sim-cv .what{font-size:13px;color:var(--fg-50)}
  .sim-grade{display:inline-flex;align-items:center;height:26px;padding:0 10px;border-radius:99px;font-size:12px;font-weight:800;letter-spacing:.04em;text-transform:uppercase;
    color:var(--g);background:color-mix(in oklab,var(--g) 14%,transparent);border:1px solid color-mix(in oklab,var(--g) 40%,transparent)}
  .sim-grade.pop{animation:pop .45s var(--ease) both}
  .sim-rk{display:flex;align-items:center;gap:10px;min-height:26px}
  .sim-rk .ev-rar{margin-left:0;height:26px;padding:0 11px 0 8px;font-size:12px;gap:6px}
  .sim-rk .ev-rar .pips{height:12px}
  .sim-rk .ev-rar .pips i,.sim-rk .ev-rar svg{width:12px;height:12px}
  .sim-rk .note{font-size:12.5px}
  .sim-rk.pop{animation:pop .45s var(--ease) both}
  :root.light .sim-grade{color:color-mix(in oklab,var(--g) 55%,var(--fg))}
  .sim-grade.sm{height:18px;padding:0 7px;font-size:9.5px;letter-spacing:.03em;white-space:nowrap;transition:color .25s,background-color .25s,border-color .25s}
  .sim-grade.sm.none{--g:var(--fg-25,var(--fg-50));visibility:hidden}
  .bd-subh{display:flex;align-items:center;gap:10px}
  .ev-right{display:flex;align-items:center;justify-content:flex-end;flex-wrap:wrap;gap:8px 14px;min-width:0}
  .ev-mode{flex:none}
  .ev-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(196px,1fr));gap:12px}
  .ev-card{display:flex;flex-direction:column;gap:10px;padding:14px;border-radius:12px;background:var(--bg);box-shadow:var(--hl);border:1px solid transparent;cursor:pointer;min-width:0;
    transition:border-color .2s,transform .22s var(--ease),box-shadow .22s}
  .ev-card:hover,.ev-card:focus-visible{border-color:color-mix(in oklab,var(--primary) 55%,var(--accent));transform:translateY(-2px);box-shadow:var(--hl-lg);outline:none}
  .ev-card.empty{align-items:center;justify-content:center;gap:6px;min-height:220px;background:transparent;box-shadow:none;border:1px dashed var(--accent);color:var(--fg-50);font-size:13px}
  .ev-card.empty .plus{font-size:26px;line-height:1}
  .ev-head{display:flex;align-items:center;gap:10px;min-width:0}
  .ev-head .bd-slot{width:48px;height:48px;flex:none;cursor:inherit;pointer-events:none}
  .ev-name{display:flex;flex-direction:column;min-width:0}
  .ev-name b{font-size:13.5px;line-height:18px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .ev-name span{font-size:11.5px;line-height:16px;color:var(--fg-50);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .ev-main{display:flex;justify-content:space-between;align-items:center;gap:8px;padding:6px 8px;border-radius:8px;background:var(--fg-10);font-size:13px;font-weight:600}
  .ev-main.want{background:color-mix(in oklab,var(--primary) 16%,transparent)}
  .ev-main.off{background:color-mix(in oklab,var(--bad) 14%,transparent);color:var(--bad-t)}
  .ev-main.sec{margin-top:-8px;padding:2px 8px;background:none;color:var(--fg-50);font-size:12px;font-weight:500}
  .ev-subs{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:2px}
  .ev-sub{display:flex;justify-content:space-between;align-items:center;gap:8px;padding:3px 8px;border-radius:6px;font-size:12.5px;line-height:18px;color:var(--fg-50)}
  .ev-sub.want{color:var(--fg);background:color-mix(in oklab,var(--primary) 12%,transparent)}
  .ev-sub.none{font-style:italic;opacity:.6}
  .ev-sub .k{display:flex;align-items:center;gap:5px;min-width:0;white-space:nowrap}
  .ev-sub .kl{overflow:hidden;text-overflow:ellipsis;min-width:0}
  .ev-st{font-style:normal;font-size:8.5px;letter-spacing:-.5px;color:var(--primary);flex:none}
  .ev-sub .v{font-variant-numeric:tabular-nums;font-weight:500;flex:none}
  .ev-sub.want .v{font-weight:700}
  .ev-sub .v.t3{color:var(--five)} .ev-sub .v.t2{color:var(--four)}
  :root.light .ev-sub .v.t3{color:color-mix(in oklab,var(--five) 55%,var(--fg))} :root.light .ev-sub .v.t2{color:color-mix(in oklab,var(--four) 70%,var(--fg))}
  .ev-foot{display:flex;align-items:center;gap:6px;margin-top:auto;font-size:11px;color:var(--fg-50);font-variant-numeric:tabular-nums;white-space:nowrap;min-width:0}
  .ev-foot > span:not(.sim-grade){overflow:hidden;text-overflow:ellipsis;min-width:0}
  .ev-foot .sim-grade{flex:none}
  .ev-card{container-type:inline-size}
  .ev-pct{font-weight:700;color:var(--fg-75)}
  .ev-rar{display:inline-flex;align-items:center;gap:4px;flex:none;margin-left:auto;height:18px;padding:0 7px 0 5px;border-radius:99px;font-size:10.5px;font-weight:700;letter-spacing:.01em;
    color:var(--g);background:color-mix(in oklab,var(--g) 14%,transparent);transition:color .25s,background-color .25s}
  .ev-rar .pips{display:inline-flex;align-items:center;gap:1px;height:10px;margin:0;padding:0}
  .ev-rar .pips i{display:block;width:10px;height:10px;margin:0;padding:0;opacity:.28;transition:opacity .25s}
  .ev-rar .pips i.on{opacity:1}
  .ev-rar svg{display:block;width:10px;height:10px;flex:none}
  .ev-foot > .ev-rar{overflow:visible}
  .ev-rar.r4,.ev-rar.r5,.ev-rar.r6{box-shadow:0 0 0 1px color-mix(in oklab,var(--g) 45%,transparent),0 0 10px color-mix(in oklab,var(--g) 30%,transparent)}
  .ev-rar.r5 .w,.ev-rar.r6 .w{background:linear-gradient(90deg,var(--five),var(--four),var(--five));background-size:200% 100%;-webkit-background-clip:text;background-clip:text;color:transparent;animation:rarShine 3s linear infinite}
  .ev-rar.r6{background:color-mix(in oklab,var(--four) 18%,transparent)}
  @keyframes rarShine{to{background-position:-200% 0}}
  /* Mythic and up: the pill's gradient runs round the card's border, with a faint wash of it behind the content */
  .rk-card.my,.rk-row.my,.ev-card.my{position:relative;isolation:isolate;border-color:transparent}
  .rk-card.my::before,.rk-row.my::before,.ev-card.my::before{content:"";position:absolute;inset:-1px;border-radius:inherit;padding:1.5px;pointer-events:none;
    background:linear-gradient(90deg,var(--five),var(--four),var(--five));background-size:200% 100%;animation:rarShine 3s linear infinite;
    -webkit-mask:linear-gradient(#000 0 0) content-box,linear-gradient(#000 0 0);-webkit-mask-composite:xor;mask-composite:exclude}
  .rk-card.my::after,.rk-row.my::after,.ev-card.my::after{content:"";position:absolute;inset:0;z-index:-1;border-radius:inherit;pointer-events:none;opacity:.15;
    background:linear-gradient(115deg,var(--five),var(--four),var(--five),var(--four));background-size:300% 300%;animation:myWash 8s ease-in-out infinite alternate}
  .rk-row.my::after{opacity:.09}
  :root.light .rk-card.my::after,:root.light .rk-row.my::after,:root.light .ev-card.my::after{opacity:.16}
  @keyframes myWash{from{background-position:0% 50%}to{background-position:100% 50%}}
  @media (prefers-reduced-motion:reduce){.rk-card.my::before,.rk-row.my::before,.ev-card.my::before,.rk-card.my::after,.rk-row.my::after,.ev-card.my::after{animation:none}}
  @keyframes rarGlow{50%{box-shadow:var(--hl),0 0 0 1px color-mix(in oklab,var(--four) 55%,transparent),0 0 18px color-mix(in oklab,var(--four) 25%,transparent)}}
  .ev-card.ur{border-color:color-mix(in oklab,var(--five) 40%,transparent)}
  .ev-card.my{border-color:color-mix(in oklab,var(--five) 55%,transparent);animation:rarGlow 4s ease-in-out infinite}
  @media (prefers-reduced-motion:reduce){.ev-rar .w,.ev-card.my{animation:none}}
  .ev-card.flash{outline:2px solid transparent;outline-offset:3px;animation:evFlash 1.8s ease-out}
  .ev-card.my.flash{animation:evFlash 1.8s ease-out,rarGlow 4s ease-in-out infinite}
  @keyframes evFlash{0%,55%{outline-color:var(--primary)}100%{outline-color:transparent}}
  /* Rarest echoes: a podium for the top three, then a ranked list */
  .rk-pod{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px;align-items:end;margin:22px 0 18px}
  .rk-card{position:relative;display:flex;flex-direction:column;align-items:center;text-align:center;gap:9px;padding:26px 14px 16px;border-radius:14px;min-width:0;cursor:pointer;
    background:linear-gradient(180deg,color-mix(in oklab,var(--m) 10%,var(--bg)),var(--bg) 55%);box-shadow:var(--hl);border:1px solid color-mix(in oklab,var(--m) 35%,transparent);
    transition:transform .25s var(--ease),border-color .25s,box-shadow .25s}
  .rk-card:hover,.rk-card:focus-visible{transform:translateY(-3px);border-color:color-mix(in oklab,var(--m) 70%,transparent);outline:none}
  .rk-card.p1{order:2;padding-top:34px;padding-bottom:24px;background:linear-gradient(180deg,color-mix(in oklab,var(--m) 18%,var(--bg)),var(--bg) 65%)}
  .rk-card.p2{order:1} .rk-card.p3{order:3}
  .rk-card.my{animation:rarGlow 4s ease-in-out infinite}
  .rk-medal{position:absolute;top:-15px;left:50%;transform:translateX(-50%);width:30px;height:30px;border-radius:50%;display:flex;align-items:center;justify-content:center;
    font-weight:800;font-size:14px;background:var(--m);color:var(--bg);box-shadow:0 0 0 3px var(--card),0 0 16px color-mix(in oklab,var(--m) 55%,transparent)}
  .rk-card.p1 .rk-medal{width:36px;height:36px;top:-18px;font-size:16px}
  .rk-card .bd-slot,.rk-row .bd-slot{cursor:inherit;border-style:solid}
  .rk-card .bd-slot{width:72px;height:72px}
  .rk-card.p1 .bd-slot{width:92px;height:92px}
  .rk-name{display:flex;flex-direction:column;min-width:0;max-width:100%;line-height:1.3}
  .rk-name b{font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .rk-name span{font-size:11.5px;color:var(--fg-50);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .rk-who{display:inline-flex;align-items:center;gap:7px;min-width:0;font-size:12.5px;color:var(--fg-75)}
  .rk-who > span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .rk-who .av{--s:24px}
  .rk-odds{font-size:22px;font-weight:800;font-variant-numeric:tabular-nums;line-height:1.1;white-space:nowrap}
  .rk-odds small{font-size:11px;font-weight:600;color:var(--fg-50);margin-right:2px}
  .rk-card.p1 .rk-odds{font-size:28px;color:var(--m)}
  :root.light .rk-card.p1 .rk-odds{color:color-mix(in oklab,var(--m) 60%,var(--fg))}
  .rk-tags{display:flex;align-items:center;justify-content:center;gap:6px;flex-wrap:wrap}
  .rk-tags .ev-rar{margin-left:0}
  .rk-subs{display:flex;flex-wrap:wrap;gap:4px;justify-content:center;min-width:0}
  .rk-sub{font-size:11px;line-height:18px;padding:0 7px;border-radius:99px;background:color-mix(in oklab,var(--primary) 12%,transparent);color:var(--fg-75);white-space:nowrap}
  .rk-sub b{font-weight:700;color:var(--fg);font-variant-numeric:tabular-nums}
  .rk-sub.t3 b{color:var(--five)} .rk-sub.t2 b{color:var(--four)}
  :root.light .rk-sub.t3 b{color:color-mix(in oklab,var(--five) 55%,var(--fg))} :root.light .rk-sub.t2 b{color:color-mix(in oklab,var(--four) 70%,var(--fg))}
  .rk-list{display:flex;flex-direction:column;gap:6px}
  .rk-row{display:grid;grid-template-columns:30px 46px minmax(0,1.2fr) minmax(0,1fr) minmax(0,2fr) 120px;align-items:center;gap:12px;padding:8px 12px;border-radius:10px;cursor:pointer;
    background:var(--bg);box-shadow:var(--hl);border:1px solid transparent;transition:border-color .2s,transform .2s var(--ease)}
  .rk-row:hover,.rk-row:focus-visible{border-color:var(--accent);transform:translateX(3px);outline:none}
  .rk-row.ur{border-color:color-mix(in oklab,var(--five) 30%,transparent)}
  .rk-row.my{border-color:color-mix(in oklab,var(--five) 50%,transparent)}
  .rk-n{font-weight:800;font-size:14px;color:var(--fg-50);text-align:center;font-variant-numeric:tabular-nums}
  .rk-row .bd-slot{width:42px;height:42px}
  .rk-row .bd-slot .cost{width:18px;height:18px;left:-4px;top:-4px;font-size:10px}
  .rk-row .bd-slot .set{width:20px;height:20px;right:-4px;bottom:-4px;padding:2px}
  .rk-row .rk-subs{justify-content:flex-start}
  .rk-row .rk-odds{font-size:14px}
  .rk-rar{display:flex;flex-direction:column;align-items:flex-end;gap:3px;min-width:0}
  .rk-rar .ev-rar{margin-left:0}
  .rk-none{font-size:11px;color:var(--fg-50)}
  .rk-g{display:flex;flex-direction:column;align-items:flex-end;justify-content:center;gap:3px}
  .rk-pct{font-size:12px;font-weight:700;color:var(--fg-75);font-variant-numeric:tabular-nums}
  #rkSort{flex:none}
  .rk-sum{display:flex;flex-wrap:wrap;align-items:stretch;gap:8px;margin:-4px 0 28px}
  .rk-fl{margin-left:auto;align-self:center}
  /* bag */
  #ecBag .bd-slots{justify-content:flex-start;gap:18px 20px;flex-wrap:wrap}
  .bg-on{display:flex;align-items:center;gap:5px}
  .bg-on .av{--s:18px}
  .bd-slot.bg-add{border-style:dashed;background:transparent}
  .bd-slot.bg-add:hover{border-color:var(--primary)}
  .bg-fits{display:flex;flex-wrap:wrap;gap:8px}
  .bd-slot .dupw{position:absolute;right:-3px;top:-3px;width:20px;height:20px;border-radius:50%;background:var(--mid);color:var(--card);font-style:normal;
                 font-size:12px;font-weight:800;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px var(--card)}
  .bd-slot .dupw.in{animation:dupIn .45s cubic-bezier(.3,1.6,.5,1)}
  .bd-slot .disw{position:absolute;right:-3px;top:-3px;width:20px;height:20px;border-radius:50%;background:var(--fg-50);color:var(--card);font-style:normal;
                 display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px var(--card)}
  .bd-slot .disw svg{width:11px;height:11px}
  .bd-slotw.dis .bd-slot .pic{opacity:.45;filter:grayscale(.75)}
  .bd-slotw.dis .bd-slot .pic,.bd-slotw.dis .bd-slot.on .pic{transition:opacity .25s,filter .25s}
  .bd-slotw.dis .bd-slot.on .pic,.bd-slotw.dis .bd-slot:hover .pic{opacity:.85;filter:grayscale(.3)}
  .bg-disn{color:var(--fg)}
  .bg-rern{color:var(--primary);font-weight:600}
  .bd-slot .rerw{position:absolute;right:-3px;top:-3px;width:20px;height:20px;border-radius:50%;background:var(--primary);color:var(--card);font-style:normal;
                 display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px var(--card)}
  .bd-slot .rerw svg{width:12px;height:12px}
  .bg-rer{display:flex;align-items:flex-start;gap:8px;margin:0 0 12px}
  .bg-rer svg{width:15px;height:15px;flex:none;margin-top:2px;color:var(--primary)}
  .td-edge{display:inline-flex;align-items:center;height:18px;padding:0 7px;border-radius:99px;font-size:10.5px;font-weight:700;white-space:nowrap;
           color:var(--fg-75);background:color-mix(in oklab,var(--fg) 8%,transparent)}
  .td-edge.hi{color:var(--five);background:color-mix(in oklab,var(--five) 14%,transparent)}
  .td-edge.mid{color:var(--four);background:color-mix(in oklab,var(--four) 14%,transparent)}
  :root.light .td-edge.hi{color:color-mix(in oklab,var(--five) 55%,var(--fg))} :root.light .td-edge.mid{color:color-mix(in oklab,var(--four) 70%,var(--fg))}
  .bg-dis{display:flex;align-items:flex-start;gap:8px;margin:0 0 12px}
  .bg-dis svg{width:15px;height:15px;flex:none;margin-top:2px;color:var(--fg-50)}
  .bg-dup.in{animation:rise .35s var(--ease)}
  @keyframes dupIn{from{transform:scale(0)}}
  @media (prefers-reduced-motion:reduce){.bd-slot .dupw.in,.bg-dup.in{animation:none}}
  .bg-fit{display:inline-flex;align-items:center;gap:8px;padding:4px 10px 4px 4px;border-radius:99px;background:color-mix(in oklab,var(--fg) 5%,transparent);font-size:13px;transition:opacity .2s}
  .bg-fit .av{--s:26px}
  .bg-fit small{font-size:11.5px;font-weight:700;color:var(--fg-75);font-variant-numeric:tabular-nums}
  .bg-fit.off{opacity:.45;cursor:help}
  .sf-bag,.td-bag{display:flex;align-items:center;justify-content:center;flex:none;border-radius:50%;background:color-mix(in oklab,var(--primary) 16%,transparent);color:var(--primary)}
  .sf-bag{width:40px;height:40px} .sf-bag svg{width:20px;height:20px}
  .td-bag{width:20px;height:20px} .td-bag svg{width:13px;height:13px}
  .sf-card:hover .sf-swap.bag svg{transform:translateY(-2px)}
  .sf-side.bag .sf-nm small{cursor:default}
  .sf-ec .bd-slot.none{border-style:dashed}
  /* transducer */
  .tdr-st{flex-direction:column;align-items:flex-start;gap:3px;padding:9px 14px 10px}
  .tdr-st b{font-size:16px} .tdr-st small{font-size:11.5px;color:var(--fg-50)}
  .tdr-list{display:flex;flex-direction:column;gap:8px;container-type:inline-size}
  .td-row{display:grid;grid-template-columns:30px 46px minmax(0,1fr) 112px 128px 124px;align-items:center;gap:10px 20px;padding:10px 12px;border-radius:10px;cursor:pointer;
          background:var(--bg);box-shadow:var(--hl);border:1px solid transparent;transition:border-color .2s,transform .2s var(--ease)}
  .td-row:hover,.td-row:focus-visible{border-color:color-mix(in oklab,var(--primary) 40%,transparent);transform:translateX(2px);outline:none}
  .td-row .bd-slot{width:44px;height:44px}
  .td-nm{display:flex;flex-direction:column;gap:4px;min-width:0}
  .td-nm > b{font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .td-plan > small .td-edge{margin-left:6px}
  .td-who{display:flex;align-items:center;gap:6px;font-size:12px;color:var(--fg-75);min-width:0;white-space:nowrap;overflow:hidden}
  .td-who .av{--s:20px;flex:none}
  .td-whon{min-width:0;overflow:hidden;text-overflow:ellipsis} .td-who .sim-grade{flex:none}
  .td-plan{display:flex;flex-direction:column;gap:5px;min-width:0;grid-column:3/-1;grid-row:2}
  @container (min-width:1100px){.td-row{grid-template-columns:30px 46px minmax(0,1.1fr) minmax(0,2.2fr) 112px 128px 124px}.td-plan{grid-column:auto;grid-row:auto}}
  .td-plan > small{display:flex;align-items:center;gap:4px;font-size:11.5px;color:var(--fg-50)}
  .td-subs{display:flex;flex-wrap:wrap;gap:4px}
  .td-sub{display:inline-flex;align-items:center;gap:4px;font-size:11px;line-height:19px;padding:0 7px;border-radius:99px;white-space:nowrap}
  .td-sub.lk{background:color-mix(in oklab,var(--primary) 16%,transparent);color:var(--fg)}
  .td-sub.lk svg{width:10px;height:10px;color:var(--primary)}
  .td-sub.rr{background:color-mix(in oklab,var(--fg) 5%,transparent);color:var(--fg-50);text-decoration:line-through;text-decoration-color:color-mix(in oklab,var(--fg) 30%,transparent)}
  .td-odds,.td-gain,.td-cost{display:flex;flex-direction:column;align-items:flex-end;gap:2px;text-align:right}
  .td-odds b,.td-gain b,.td-cost b{font-size:18px;font-weight:800;font-variant-numeric:tabular-nums;line-height:1.1}
  .td-odds b{color:var(--primary)} .td-gain b{color:var(--good-t,var(--good))}
  .td-odds small,.td-gain small,.td-cost small{font-size:11px;color:var(--fg-50);white-space:nowrap;max-width:100%}
  .td-cost{cursor:help}
  #ecTd .rk-more{margin:14px auto 0;display:block}
  @media (max-width:760px){.td-row{grid-template-columns:30px 46px minmax(0,1fr) 92px 104px 104px;column-gap:12px}.td-odds small,.td-gain small,.td-cost small{white-space:normal;line-height:1.25}}
  @media (max-width:640px){.td-row{grid-template-columns:26px 42px minmax(0,1fr) 80px}.td-gain,.td-cost{display:none}}
  /* swap finder */
  .sf-list{display:flex;flex-direction:column;gap:12px}
  .sf-card{display:grid;grid-template-columns:minmax(0,1fr) 140px minmax(0,1fr);gap:16px;align-items:center;padding:16px;border-radius:14px;background:var(--bg);box-shadow:var(--hl);
           border:1px solid transparent;transition:border-color .25s,transform .25s var(--ease)}
  .sf-card:hover{border-color:color-mix(in oklab,var(--primary) 35%,transparent)}
  .sf-card>.sf-side{align-self:start}
  .sf-ec[data-sfo]{cursor:pointer;transition:box-shadow .15s,background .15s}
  .sf-ec[data-sfo]:hover,.sf-ec[data-sfo]:focus-visible{box-shadow:inset 0 0 0 1px color-mix(in oklab,var(--primary) 50%,transparent);outline:none}
  .sf-chev{flex:none;margin-left:2px;color:var(--fg-50);transition:transform .25s var(--ease),color .15s}
  .sf-ec[data-sfo]:hover .sf-chev{color:var(--primary)}
  .sf-ec[aria-expanded="true"] .sf-chev{transform:rotate(180deg);color:var(--primary)}
  .sf-det{display:grid;grid-template-rows:0fr;opacity:0;margin-top:-8px;transition:grid-template-rows .28s var(--ease),opacity .2s,margin .28s var(--ease)}
  .sf-det>div{overflow:hidden;min-height:0}
  .sf-det.on{grid-template-rows:1fr;opacity:1;margin-top:0}
  .sf-det .ecs{padding:8px 8px 10px;border-radius:10px;border:1px solid var(--accent);background:color-mix(in oklab,var(--fg) 3%,transparent)}
  .ecs-top{font-size:11.5px;color:var(--fg-50);padding:0 6px 6px}
  .ecs-row{display:flex;justify-content:space-between;align-items:center;gap:10px;font-size:12.5px;line-height:22px;padding:0 6px;border-radius:6px;transition:opacity .2s}
  .ecs-row span{color:var(--fg-75);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .ecs-row b{font-weight:700;font-variant-numeric:tabular-nums;white-space:nowrap}
  .ecs-row.main{background:color-mix(in oklab,var(--primary) 12%,transparent)} .ecs-row.main span{color:var(--fg)}
  .ecs-row.main.sec{background:none} .ecs-row.main.sec span{color:var(--fg-75)}
  .ecs-subs{margin-top:4px;padding-top:4px;border-top:1px solid var(--accent)}
  .ecs-row.t3 b{color:var(--five)} .ecs-row.t2 b{color:var(--four)}
  :root.light .ecs-row.t3 b{color:color-mix(in oklab,var(--five) 55%,var(--fg))} :root.light .ecs-row.t2 b{color:color-mix(in oklab,var(--four) 70%,var(--fg))}
  .ecs-row.off{opacity:.4}
  .ecs-note{font-size:11px;color:var(--fg-50);padding:3px 6px 0}
  .ecp{position:fixed;z-index:95;left:0;top:0;width:260px;padding:12px;border-radius:14px;background:var(--card);border:1px solid var(--accent);
       box-shadow:0 14px 34px rgba(0,0,0,.35);pointer-events:none;opacity:0;transform:translateY(4px);transition:opacity .15s,transform .2s var(--ease)}
  .ecp.on{opacity:1;transform:none}
  :root.light .ecp{box-shadow:0 14px 34px rgba(0,0,0,.14)}
  :root[data-theme="aurora"] .ecp{background:#1b1638}
  .ecs-head{display:flex;align-items:center;gap:10px;margin-bottom:10px}
  .ecs-head .bd-slot{width:46px;height:46px;flex:none}
  .ecs-nm{display:flex;flex-direction:column;min-width:0}
  .ecs-nm b{font-size:14px;line-height:18px}
  .ecs-nm small{font-size:11.5px;color:var(--fg-50)}
  .ecs-g{display:flex;align-items:center;gap:8px;margin-bottom:8px;font-size:12px}
  .ecs-g b{font-variant-numeric:tabular-nums} .ecs-g b small{font-size:10.5px;color:var(--fg-50);font-weight:600}
  .ecs-g>small{color:var(--fg-50);margin-left:auto}
  .ecs-g .ev-rar{margin-left:0}   /* the rarity pill starts the row; only the "for ..." note goes to the right */
  @media (prefers-reduced-motion:reduce){.sf-det,.sf-chev,.ecp{transition:none}}
  .sf-card.hl{position:relative;border-color:var(--primary)}
  .sf-card.hl::after{content:"";position:absolute;inset:-1px;border-radius:inherit;pointer-events:none;
    box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 35%,transparent),0 0 26px color-mix(in oklab,var(--primary) 30%,transparent);animation:sfHl .7s var(--ease) 4 alternate}
  @keyframes sfHl{from{opacity:.15}to{opacity:1}}
  @media (prefers-reduced-motion:reduce){.sf-card.hl::after{animation:none}}
  .sf-side{display:flex;flex-direction:column;gap:8px;min-width:0}
  .sf-who{display:flex;align-items:center;gap:10px;min-width:0;margin-bottom:2px}
  .sf-who .av{--s:40px;flex:none}
  .sf-nm{display:flex;flex-direction:column;min-width:0;flex:1}
  .sf-nm b{font-size:15px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .sf-nm small{font-size:12px;color:var(--fg-50);font-variant-numeric:tabular-nums;width:max-content;cursor:help}
  .sf-d{flex:none;font-weight:800;font-size:15px;font-variant-numeric:tabular-nums;padding:3px 9px;border-radius:8px}
  .sf-d.up,.sf-tot.up{color:var(--good-t,var(--good))} .sf-d.up{background:color-mix(in oklab,var(--good) 14%,transparent)}
  .sf-d.dn,.sf-tot.dn{color:var(--bad-t,var(--bad))} .sf-d.dn{background:color-mix(in oklab,var(--bad) 14%,transparent)}
  .sf-d.eq,.sf-tot.eq{color:var(--fg-50)} .sf-d.eq{background:color-mix(in oklab,var(--fg) 6%,transparent)}
  .sf-ec{display:flex;align-items:center;gap:10px;padding:6px 10px 6px 6px;border-radius:10px;background:color-mix(in oklab,var(--fg) 4%,transparent);min-width:0}
  .sf-ec.in{background:color-mix(in oklab,var(--primary) 10%,transparent)}
  .sf-ec .bd-slot{width:42px;height:42px;flex:none}
  .sf-en{display:flex;flex-direction:column;min-width:0;flex:1}
  .sf-en small{font-size:10px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:var(--fg-50)}
  .sf-en b{font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .sf-g{display:flex;flex-direction:column;align-items:flex-end;gap:2px;flex:none}
  .sf-g small{font-size:11px;font-weight:700;color:var(--fg-75);font-variant-numeric:tabular-nums}
  .sf-mid{display:flex;flex-direction:column;align-items:center;gap:6px;text-align:center}
  .sf-swap{width:36px;height:36px;border-radius:50%;display:flex;align-items:center;justify-content:center;background:color-mix(in oklab,var(--primary) 16%,transparent);color:var(--primary)}
  .sf-swap svg{width:18px;height:18px;transition:transform .5s var(--ease)}
  .sf-card:hover .sf-swap svg{transform:rotate(180deg)}
  .sf-tot{font-size:24px;font-weight:800;font-variant-numeric:tabular-nums;line-height:1;margin-top:4px}
  .sf-mid small{font-size:11px;color:var(--fg-50);margin:-2px 0 4px}
  #ecFind .rk-more{margin:14px auto 0;display:block}
  @media (max-width:760px){.sf-card{grid-template-columns:minmax(0,1fr)}.sf-mid{flex-direction:row;flex-wrap:wrap;justify-content:center;gap:10px}.sf-mid small{margin:0}}
  @media (prefers-reduced-motion:reduce){.sf-swap svg{transition:none}}
  .rk-tot{display:flex;align-items:baseline;gap:6px;padding:8px 14px 8px 2px;margin-right:4px;border-right:1px solid var(--accent);font-size:12px;color:var(--fg-50)}
  .rk-tot b{font-size:22px;font-weight:800;color:var(--fg);font-variant-numeric:tabular-nums;line-height:1}
  .rk-st{position:relative;display:flex;align-items:center;gap:9px;padding:8px 12px 10px;border-radius:10px;overflow:hidden;cursor:default;
         background:color-mix(in oklab,var(--fg) 4%,transparent);border:1px solid color-mix(in oklab,var(--fg) 7%,transparent);animation:rkStIn .35s ease both;animation-delay:var(--d)}
  .rk-st .ev-rar{margin-left:0}
  .rk-st b{font-size:18px;font-weight:800;font-variant-numeric:tabular-nums;line-height:1}
  .rk-st i{position:absolute;left:0;bottom:0;height:3px;width:var(--w);background:var(--gc);opacity:.75;border-radius:0 3px 3px 0;animation:rkStBar .6s cubic-bezier(.3,.8,.25,1) both;animation-delay:calc(var(--d) + 120ms);transform-origin:left}
  @keyframes rkStIn{from{opacity:0;transform:translateY(4px)}to{opacity:1;transform:none}}
  @keyframes rkStBar{from{transform:scaleX(0)}to{transform:scaleX(1)}}
  .sc-pills.off{visibility:hidden;opacity:0}
  .sc-pills.in{animation:scIn .25s ease both}
  @keyframes scIn{from{opacity:0;transform:translateX(-6px)}to{opacity:1;transform:none}}
  .rk-sub{transition:opacity .2s}
  .rk-sub.off{opacity:.4}
  .sim-top .rk-row{grid-template-columns:30px minmax(0,1fr) 72px 120px}
  .sim-top .rk-sub.crit{background:color-mix(in oklab,var(--five) 14%,transparent)}
  .sim-top .rk-row .rk-subs{display:flex}
  .sim-top .st-cv{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
  .sim-top .st-cv small{font-size:11px;color:var(--fg-50);font-weight:600}
  .sim-top .st-cv b{font-size:14px}
  .sim-top .rk-row.new{outline:2px solid transparent;outline-offset:2px;animation:evFlash 1.8s ease-out}
  @media (max-width:640px){.sim-top .rk-row{grid-template-columns:26px minmax(0,1fr) 96px}.sim-top .st-cv{display:none}}
  .rk-more{display:block;margin:14px auto 0}
  .rk-who-sel{min-width:190px}
  .bb-nm{display:inline-flex;align-items:center;gap:6px;max-width:100%;font-size:16px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .bb-el{width:18px;height:18px;object-fit:contain;flex:none}
  .bb-big{font-size:26px;font-weight:800;line-height:1.1;font-variant-numeric:tabular-nums;white-space:nowrap}
  .bb-big small{font-size:12px;font-weight:600;color:var(--fg-50)}
  .bb-tags{display:flex;gap:6px;justify-content:center}
  .bb-stats{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:6px;width:100%;max-width:420px;margin-top:8px}
  .bb-st{display:flex;flex-direction:column;align-items:center;gap:1px;padding:7px 4px;border-radius:8px;min-width:0;background:color-mix(in oklab,var(--fg) 5%,transparent)}
  .bb-st small{font-size:10.5px;font-weight:600;color:var(--fg-50);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%}
  .bb-st b{font-size:14.5px;font-weight:700;font-variant-numeric:tabular-nums}
  .bb-tags .ev-rar{margin-left:0}
  .bb-list{display:flex;flex-direction:column;gap:6px}
  .bb-row{display:grid;grid-template-columns:30px minmax(0,1.2fr) auto 150px 70px;align-items:center;gap:14px;padding:8px 12px;border-radius:10px;cursor:pointer;
    background:var(--bg);box-shadow:var(--hl);border:1px solid transparent;transition:border-color .2s,transform .2s var(--ease)}
  .bb-row:hover,.bb-row:focus-visible{border-color:var(--accent);transform:translateX(3px);outline:none}
  .bb-pc .av{--s:60px} .bb-pc.p1 .av{--s:76px}
  .bb-pc .bb-ecs{justify-content:center;flex-wrap:wrap}
  .bb-pc .bb-ec{width:28px;height:28px}
  .bb-pc .bb-stats{margin-top:2px;gap:5px}
  .bb-pc .bb-st{padding:6px 2px}
  .bb-pc .bb-st b{font-size:13px}
  .bb-row .rk-who{font-size:13.5px;color:var(--fg);font-weight:600}
  .bb-row .rk-who .av{--s:34px}
  .bb-ecs{display:flex;gap:6px}
  .bb-ec{width:30px;height:30px;border-radius:50%;overflow:hidden;flex:none;box-shadow:0 0 0 2px var(--g);background:color-mix(in oklab,var(--card),var(--accent))}
  .bb-ec img{width:100%;height:100%;object-fit:cover;display:block}
  .bb-ec.none{opacity:.45}
  .bb-ec{transition:box-shadow .3s}
  .sim-grade.chg{animation:gradeChg .45s cubic-bezier(.3,1.6,.5,1)}
  :root .sim-grade.dv{color:transparent;border-color:color-mix(in oklab,var(--five) 65%,transparent);
    background-image:linear-gradient(90deg,var(--five),var(--four),var(--five)),linear-gradient(color-mix(in oklab,var(--five) 16%,transparent),color-mix(in oklab,var(--four) 16%,transparent));
    background-size:200% 100%,100% 100%;-webkit-background-clip:text,padding-box;background-clip:text,padding-box;
    box-shadow:0 0 0 1px color-mix(in oklab,var(--four) 30%,transparent),0 0 10px color-mix(in oklab,var(--five) 35%,transparent);animation:rarShine 3s linear infinite}
  :root .sim-grade.dv.chg{animation:gradeChg .45s cubic-bezier(.3,1.6,.5,1),rarShine 3s linear infinite}
  @media (prefers-reduced-motion:reduce){:root .sim-grade.dv{animation:none}}
  @keyframes gradeChg{from{transform:scale(.6);opacity:.3}to{transform:none;opacity:1}}
  .bb-ec.my{animation:ecMy 3s ease-in-out infinite}
  @keyframes ecMy{0%,100%{box-shadow:0 0 0 2px var(--five),0 0 8px color-mix(in oklab,var(--five) 50%,transparent)}50%{box-shadow:0 0 0 2px var(--four),0 0 10px color-mix(in oklab,var(--four) 55%,transparent)}}
  @media (prefers-reduced-motion:reduce){.bb-ec.my{animation:none}}
  .bb-use{display:flex;align-items:center;justify-content:flex-end;gap:8px}
  .bb-use b{font-variant-numeric:tabular-nums;font-size:14px}
  .bb-rar{display:flex;flex-direction:column;align-items:flex-end;gap:3px;min-width:0}
  .bb-rar .ev-rar{margin-left:0}
  .bb-rar .rk-odds{font-size:13px}
  .bb-cv{font-size:12px;color:var(--fg-50);text-align:right;white-space:nowrap}
  .bb-cv b{color:var(--fg);font-variant-numeric:tabular-nums}
  @media (max-width:960px){.bb-row{grid-template-columns:30px minmax(0,1fr) 150px}.bb-row .bb-ecs,.bb-cv{display:none}}
  @media (max-width:640px){.bb-row{grid-template-columns:26px minmax(0,1fr) auto}}
  @media (max-width:1000px){.rk-row{grid-template-columns:30px 46px minmax(0,1.2fr) minmax(0,1fr) 110px}.rk-row .rk-subs{display:none}}
  @media (max-width:640px){.rk-pod{grid-template-columns:1fr;gap:22px}.rk-card.p1,.rk-card.p2,.rk-card.p3{order:0}
    .rk-row{grid-template-columns:26px 42px minmax(0,1fr) 96px}.rk-row .rk-who{display:none}}
  @media (prefers-reduced-motion:reduce){.rk-card.my,.ev-card.flash,.sim-top .rk-row.new{animation:none}}
  @container (max-width:205px){.ev-pct{display:none}}
  @container (max-width:150px){.ev-rar .w{display:none}.ev-rar{padding:0 5px}}
  .bd-subh .ev-rar{margin-left:0;letter-spacing:.01em;text-transform:none}
  :root.light .ev-rar{color:color-mix(in oklab,var(--g) 55%,var(--fg))}
  .ev-rar.r0{padding:0 8px;font-weight:600;background:color-mix(in oklab,var(--fg) 6%,transparent)}
  @container (max-width:150px){.ev-rar.r0 .w{display:inline}}
  .ev-n{margin-left:auto;flex:none}
  .sim-side .kv{font-size:14px;line-height:22px;color:var(--fg-75)}
  .sim-side .kv b{color:var(--fg)}
  .sim-btns{display:flex;gap:8px;align-items:center}
  .sim-btns .btn-pri{min-width:120px}
  .sim-btns .btn-pri:disabled{opacity:.6;cursor:default}
  @media (prefers-reduced-motion:reduce){.sim-row.hit,.sim-row.hit::after,.sim-grade.pop,.sim-rk.pop{animation:none}}
  .verdict .num{font-size:40px;line-height:48px;font-weight:800;font-variant-numeric:tabular-nums}
  .verdict .what{font-size:18px;font-weight:600}
  .diff{width:100%;border-collapse:collapse;font-size:14px;margin-bottom:16px}
  .diff td{height:36px;border-bottom:1px solid var(--accent);white-space:nowrap}
  .diff td.num{text-align:right;font-variant-numeric:tabular-nums;padding-left:16px}
  .diff td.muted{color:var(--fg-50)}

  @media (max-width:1279px){ .layout{grid-template-columns:33.3333% minmax(0,1fr)} }
  @media (max-width:1023px){ .row2{grid-template-columns:minmax(0,1fr)} }
  @media (max-width:767px){
    .layout{grid-template-columns:minmax(0,1fr)}
    .rail{position:relative;top:0}
    .rail-scroll{height:16rem;max-height:20rem}
  }
  /* narrower windows: the brand and the full nav only fit side by side from ~1100px. Below that the nav gets tighter
     (then scrolls sideways if it still doesn't fit), and the sub bar drops words before its labels would wrap */
  .bar.sub > *,.disk span,.reset span{white-space:nowrap}
  /* laptops: the top bar tightens up before the profile button would be pushed off the right edge */
  @media (max-width:1300px){
    .bar.main{gap:12px}
    .bar.main .spacer{display:none}
    .nav{flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}
    .nav::-webkit-scrollbar{display:none}
    .nav a{flex:none;padding:0 9px}
    .bar.main .status{flex:none;padding:0 8px}
    .bar.main #statusMsg{display:none}
  }
  /* safety net for long profile names: the status message shortens first (its full text is in the tooltip),
     then the nav gives way instead of the profile button */
  .bar.main .status{flex-shrink:1000}
  .nav{min-width:0;flex-shrink:1;overflow-x:auto;overflow-y:hidden;scrollbar-width:none}
  .nav::-webkit-scrollbar{display:none}
  .nav a{flex:none}
  @media (max-width:1100px){
    .bar.sub{gap:16px}
    .reset .lbl-long{display:none}
    .bar.main .status{flex:none;padding:0 8px}
    .bar.main #statusMsg{display:none}
  }
  @media (max-width:1023px){ .nav a svg{display:none} }
  @media (max-width:900px){
    .brand span{display:none}
    .disk span{display:none}
    .disk{padding:0 6px}
  }
  @media (max-width:640px){
    .brand span{display:none}
    .nav{margin-left:0}
    .nav a{padding:0 7px;font-size:13px}
    .nav a svg{display:none}
    .bar.main{gap:8px}
    .bar.main .spacer{display:none}
    .nav{flex:1;min-width:0;overflow-x:auto;scrollbar-width:none}
    .nav::-webkit-scrollbar{display:none}
    .nav a{flex:none}
    .bar.main .status{flex:none;padding:0 8px}
    .bar.main .status.hidden{display:none}
    .bar.main #statusMsg{display:none}
    #profBox{margin-left:0}
    #profBox .prof-dd .dd-btn{padding:0 6px}
    #profBox .prof-dd .dd-btn > span,#profBox .prof-dd .dd-btn > svg{display:none}
    .coll.big{grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}
    .cv-rank{font-size:16px;line-height:24px;padding:0 8px}
    .bar.sub{justify-content:flex-start;gap:4px 16px;flex-wrap:wrap;height:auto;min-height:32px;padding-top:4px;padding-bottom:4px}
    .reset .lbl-long{display:none}
    h1{font-size:26px}
    .search input{width:100%}
    .search{flex:1 1 100%}
  }
  /* ---------- Home */
  .inv-box{width:min(720px,100%)}
  .hm-wallet{gap:8px}
  .hm-wal{display:inline-flex;align-items:center;gap:7px;height:36px;padding:0 14px 0 8px;border-radius:99px;background:var(--card);box-shadow:var(--hl);border:1px solid transparent;color:var(--fg);text-decoration:none;white-space:nowrap;transition:border-color .2s,transform .2s var(--ease)}
  .hm-wal:hover{border-color:color-mix(in oklab,var(--primary) 55%,var(--accent));transform:translateY(-1px)}
  .hm-wal .it{width:22px;height:22px;margin:0}
  .hm-wal b{font-size:15px;font-weight:800;font-variant-numeric:tabular-nums}
  .hm-wal small{font-size:12px;font-weight:500;color:var(--fg-50)}
  .hm-wal.add small{color:var(--fg-75);font-weight:600}
  .hm-wal.pulls{border-color:color-mix(in oklab,var(--primary) 45%,transparent)}
  .hm-wal-n{width:8px;height:8px;border-radius:50%;background:var(--mid-t);align-self:center;margin-left:-2px}
  .inv-tiles{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:10px}
  .inv-tile{display:flex;align-items:center;gap:12px;padding:12px 14px;border-radius:12px;background:var(--input);border:1px solid var(--accent);cursor:text;min-width:0;transition:border-color .2s,box-shadow .2s}
  :root.light .inv-tile{background:var(--bg)}
  .inv-tile:hover{border-color:color-mix(in oklab,var(--primary) 35%,var(--accent))}
  .inv-tile:focus-within{border-color:color-mix(in oklab,var(--primary) 70%,var(--accent));box-shadow:0 0 0 3px color-mix(in oklab,var(--primary) 18%,transparent)}
  .inv-tile .it{width:38px;height:38px;margin:0}
  .inv-tl{display:flex;flex-direction:column;gap:2px;min-width:0;flex:1}
  .inv-tl small{display:flex;align-items:center;gap:5px;font-size:12px;font-weight:600;color:var(--fg-50)}
  .inv-tl .qi{width:14px;height:14px;font-size:9px}
  .inv-in{width:100%;height:28px;padding:0;border:0;outline:0;background:none;color:var(--fg);font:inherit;font-size:20px;font-weight:800;font-variant-numeric:tabular-nums}
  .inv-in::placeholder{color:var(--fg-25,var(--fg-50))}
  .inv-more{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px 28px;margin-top:22px}
  .inv-more h3{margin:0 0 10px}
  .inv-ob{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}
  #coPanel.inv-mode .tools > :not(#coKind){display:none}
  .inv-saved{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-top:20px;font-size:12px;color:var(--fg-50)}
  .pl-have{margin:-12px 0 22px;padding-bottom:20px;border-bottom:1px solid var(--accent)}
  .pl-hv-head{display:flex;align-items:center;justify-content:space-between;gap:10px;margin-bottom:10px}
  .pl-hv-head h3{margin:0}
  .pl-hv-row{display:flex;flex-wrap:wrap;gap:8px}
  .pl-hv{display:inline-flex;align-items:center;gap:6px;height:32px;padding:0 11px 0 7px;border-radius:99px;background:var(--input);border:1px solid var(--accent);font-size:12px;color:var(--fg-50);white-space:nowrap}
  :root.light .pl-hv{background:var(--bg)}
  .pl-hv b{color:var(--fg);font-weight:700;font-variant-numeric:tabular-nums}
  .pl-hv.now{border-color:color-mix(in oklab,var(--primary) 65%,var(--accent));background:color-mix(in oklab,var(--primary) 12%,var(--input));color:var(--fg-75);cursor:help}
  .pl-hv.now b{font-size:13.5px;font-weight:800}
  .pl-hv .it{margin:0}
  .pl-hv svg{flex:none;color:var(--fg-50)}
  .pl-hv-at{margin:10px 0 0;font-size:12px;color:var(--fg-50)}
  .pl-hv-at.t-mid{color:var(--mid-t)}
  .hm-grid{display:grid;grid-template-columns:minmax(0,1.35fr) minmax(0,1fr);gap:24px;margin-bottom:24px;align-items:start}
  .hm-grid .panel-head,#hmAcct .panel-head{margin-bottom:18px}
  .hm-sec{margin:24px 0 12px;font-size:14px;line-height:20px;font-weight:600;color:var(--fg-75)}
  .hn-list,.td-list{display:grid;gap:8px}
  .hn-ban,.hn-up,.td{display:grid;align-items:center;gap:14px;padding:10px 14px;border-radius:12px;background:var(--input);border:1px solid var(--accent);color:inherit;text-decoration:none;min-width:0;
    transition:border-color .2s,transform .22s var(--ease),background-color .2s}
  :root.light .hn-ban,:root.light .hn-up,:root.light .td{background:var(--bg)}
  .hn-ban{grid-template-columns:auto minmax(0,1fr) auto auto;gap:12px}
  .hn-up{grid-template-columns:auto minmax(0,1fr) auto;background:transparent;border-style:dashed}
  :root.light .hn-up{background:transparent}
  .hn-ban:hover,.td:hover{border-color:color-mix(in oklab,var(--primary) 55%,var(--accent))}
  .hn-ban:hover{transform:translateY(-2px)}
  .td:hover{transform:translateX(3px)}
  .hn-pics{display:flex;min-width:40px}
  .hn-pics img{width:40px;height:40px;border-radius:50%;object-fit:cover;border:2px solid var(--card);background:var(--card);flex:none}
  .hn-pics img+img{margin-left:-14px}
  .hn-mid,.hn-cm,.td-b,.hn-when{display:flex;flex-direction:column;gap:1px;min-width:0}
  .hn-mid b,.hn-cm b,.td-t{font-size:14px;line-height:20px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .hn-mid span,.hn-cm span,.td-s,.hn-when span{font-size:12.5px;line-height:18px;color:var(--fg-75);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .hn-when{align-items:flex-end;text-align:right}
  .hn-when b{font-size:13px;font-weight:600;white-space:nowrap}
  .hn-pity{display:flex;flex-direction:column;align-items:flex-end;line-height:1.15}
  .hn-pity b{font-size:18px;font-weight:700;font-variant-numeric:tabular-nums;color:var(--five)}
  .hn-pity b small{font-size:12px;font-weight:600;color:var(--fg-50)}
  .hn-pity span{font-size:11px;font-weight:600;color:var(--fg-50)}
  .hn-side{display:flex;flex-direction:column;align-items:flex-end;gap:4px;min-width:84px}
  .hn-left{font-size:12px;color:var(--fg-75);white-space:nowrap}
  .hn-chance{display:flex;align-items:center;gap:16px;margin-top:12px;padding:14px 16px;border-radius:12px;background:var(--bg);box-shadow:var(--hl);color:inherit;text-decoration:none;
    transition:transform .22s var(--ease),box-shadow .22s}
  :root.light .hn-chance{background:color-mix(in oklab,var(--primary) 6%,var(--card));box-shadow:inset 0 0 0 1px var(--accent)}
  .hn-chance:hover{transform:translateY(-2px);box-shadow:var(--hl-lg)}
  .hn-chance .v{font-size:28px;line-height:34px;font-weight:800;font-variant-numeric:tabular-nums;white-space:nowrap}
  .hn-chance .td-go{margin-left:auto}
  .hn-meta{display:flex;flex-wrap:wrap;gap:6px 18px;margin-top:14px;font-size:12.5px;line-height:18px;color:var(--fg-75)}
  .hn-meta b{color:var(--fg);font-weight:600;font-variant-numeric:tabular-nums}
  .hn-meta svg{vertical-align:-2px;margin-right:6px;opacity:.85}
  .hn-none{font-size:13px;line-height:20px;color:var(--fg-75);padding:12px 14px;border-radius:12px;border:1px dashed var(--accent)}
  .td{grid-template-columns:36px minmax(0,1fr) auto;gap:12px}
  .td-ic{width:36px;height:36px;border-radius:10px;display:grid;place-items:center;overflow:hidden;color:var(--primary);background:color-mix(in oklab,var(--primary) 15%,transparent)}
  .td-ic.pic{border-radius:50%;background:var(--card);border:2px solid var(--accent)}
  .td-ic img{width:100%;height:100%;object-fit:cover;display:block}
  .td-go{display:grid;place-items:center;color:var(--fg-50);transition:transform .2s,color .2s}
  .td:hover .td-go,.hn-chance:hover .td-go{color:var(--primary);transform:translateX(2px)}
  .td-done{display:flex;align-items:center;gap:10px;padding:16px;border-radius:12px;font-weight:600;color:var(--good-t);background:color-mix(in oklab,var(--good) 12%,transparent)}
  .td-done svg{width:18px;height:18px}
  .hm-tiles{margin-bottom:0}
  .hm-tiles a.tile{color:inherit;text-decoration:none;cursor:pointer}
  .hm-tiles a.tile:hover{transform:translateY(-2px)}
  .hm-g{color:var(--g);font-weight:700}
  :root.light .hm-g{color:color-mix(in oklab,var(--g) 55%,var(--fg))}
  :root .hm-g.dv{background:linear-gradient(90deg,var(--five),var(--four),var(--five));background-size:200% 100%;-webkit-background-clip:text;background-clip:text;color:transparent;animation:rarShine 3s linear infinite}
  @media (prefers-reduced-motion:reduce){:root .hm-g.dv{animation:none}}
  .tile .s.t-good{color:var(--good-t)} .tile .s.t-mid{color:var(--mid-t)} .tile .s.t-bad{color:var(--bad-t)}
  .hm-tiles .tile .l{display:flex;align-items:center;gap:6px}
  .hm-last{display:flex;flex-wrap:wrap;gap:14px}
  .hm-l{display:flex;flex-direction:column;align-items:center;gap:6px;font-size:11.5px;color:var(--fg-75)}
  .hm-l .av{--s:56px}
  .hm-wait{display:flex;align-items:center;gap:10px;color:var(--fg-75)}
  /* first-visit card */
  .hm-wel{position:relative;margin-bottom:24px;padding:24px;border-radius:var(--r);box-shadow:var(--hl);
    background:linear-gradient(135deg,color-mix(in oklab,var(--primary) 18%,var(--card)),var(--card) 62%)}
  .hm-wel h2{margin:0 44px 18px 0;font-size:20px;line-height:28px;font-weight:700}
  .hm-x{position:absolute;top:18px;right:18px}
  .hm-steps{display:grid;grid-template-columns:repeat(auto-fit,minmax(164px,1fr));gap:12px}
  .hm-step{display:flex;flex-direction:column;gap:8px;padding:14px;border-radius:12px;background:var(--bg);box-shadow:var(--hl);transition:box-shadow .25s}
  :root.light .hm-step{background:var(--card);box-shadow:inset 0 0 0 1px var(--accent)}
  .hm-step b{font-size:14px;line-height:20px}
  .hm-step p{margin:0;font-size:12.5px;line-height:18px;color:var(--fg-75)}
  .hm-step p b{font-weight:600;color:var(--fg)}
  .hm-step code{font-size:12px;padding:1px 5px;border-radius:4px;background:var(--fg-10);color:var(--fg)}
  .hm-step .btn-sm{align-self:flex-start;margin-top:auto}
  .hm-n{width:24px;height:24px;border-radius:50%;display:grid;place-items:center;font-size:12px;font-weight:800;background:var(--fg-10);color:var(--fg-75);transition:background-color .25s,color .25s}
  .hm-n svg{width:14px;height:14px}
  .hm-step.done .hm-n{background:var(--good);color:#fff}
  .hm-step.done b{color:var(--good-t)}
  .hm-sws{display:flex;flex-wrap:wrap;gap:6px}
  .hm-sw{width:26px;height:26px;padding:0;border:0;border-radius:50%;background:none;cursor:pointer;transition:transform .15s var(--ease),box-shadow .15s}
  .hm-sw img{width:100%;height:100%;display:block}
  .hm-sw:hover{transform:scale(1.14)}
  .hm-sw.on{box-shadow:0 0 0 2px var(--card),0 0 0 4px var(--primary)}
  /* update available */
  .hm-upd{display:flex;align-items:center;flex-wrap:wrap;gap:12px 16px;margin-bottom:24px;padding:14px 18px;border-radius:var(--r);
    background:color-mix(in oklab,var(--primary) 12%,var(--card));box-shadow:inset 0 0 0 1px color-mix(in oklab,var(--primary) 40%,transparent);animation:rise .5s var(--ease) backwards}
  .hm-upd > svg{color:var(--primary);flex:none}
  .hm-ut{display:flex;flex-direction:column;gap:1px;flex:1;min-width:180px}
  .hm-ut b{font-size:15px}
  .hm-ut span{font-size:12.5px;color:var(--fg-75)}
  .hm-upbtn{display:inline-flex;align-items:center;height:32px;padding:0 16px;border-radius:99px;background:var(--primary);color:var(--on-primary);font-size:13px;font-weight:700;
    text-decoration:none;white-space:nowrap;transition:transform .2s var(--ease),box-shadow .2s,filter .2s}
  .hm-upbtn:hover{transform:translateY(-1px);filter:brightness(1.08);box-shadow:0 4px 14px color-mix(in oklab,var(--primary) 35%,transparent)}
  .hm-uping{display:inline-flex;align-items:center;gap:8px;font-size:13px;font-weight:600;color:var(--fg-75);animation:rise .3s var(--ease) backwards}
  .hm-upslow{flex-basis:100%;font-size:12.5px;color:var(--mid-t)}
  .nav a .nav-dot{display:none;width:6px;height:6px;border-radius:50%;background:var(--primary);margin:-8px 0 0 -3px;flex:none}
  .nav a.upd .nav-dot{display:block;animation:rise .4s var(--ease) backwards}
  .pf-bk{display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:10px 12px;margin-top:20px;padding-top:16px;border-top:1px solid var(--accent)}
  .pf-bk b{font-size:14px}
  .pf-bk-b{display:flex;gap:8px;flex-wrap:wrap}
  @media (max-width:900px){.hm-grid{grid-template-columns:minmax(0,1fr)}}
  @media (max-width:560px){
    .hn-ban{grid-template-columns:auto minmax(0,1fr) auto;gap:8px 12px}
    .hn-ban,.hn-up,.td{padding:10px 12px}
    .hn-pics img{width:34px;height:34px}
    .hn-pics img+img{margin-left:-16px}
    .hn-mid b,.hn-mid span,.hn-cm b,.hn-cm span,.td-t,.td-s{white-space:normal}
    .hn-chance{gap:12px;padding:12px 14px}
    .hn-chance .v{font-size:24px;line-height:30px}
    .hn-side{grid-column:2 / -1;flex-direction:row;align-items:center;justify-content:flex-start;gap:10px;min-width:0}
    .hn-up{grid-template-columns:auto minmax(0,1fr)}
    .hn-when{grid-column:2;align-items:flex-start;text-align:left}
    .hm-wel{padding:18px}
    .hm-wel h2{font-size:18px;line-height:24px;margin-bottom:14px}
    .hm-x{top:12px;right:12px}
    .hm-steps{grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}
    .hm-step{padding:12px}
    .hm-tiles{grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}
    .hm-tiles .tile .v{font-size:20px;line-height:28px}
  }
</style>
</head>
<body>
<div id="loadbar"></div>
<header class="topbar">
  <div class="bar main">
    <div class="brand">
      <svg class="mark" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="10"/><path d="M12 5.5c.6 3.4 3.1 5.9 6.5 6.5-3.4.6-5.9 3.1-6.5 6.5-.6-3.4-3.1-5.9-6.5-6.5 3.4-.6 5.9-3.1 6.5-6.5Z" fill="currentColor" stroke="none"/></svg>
      <span>WuWa Companion</span>
    </div>
    <nav class="nav">
      <a href="#home" data-view="home" class="on">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 10.5 12 3.5l8.5 7"/><path d="M5.5 9v11.5h13V9"/><path d="M10 20.5v-6h4v6"/></svg>
        Home<i class="nav-dot"></i>
      </a>
      <a href="#tracker" data-view="tracker">
        <svg width="14" height="14" viewBox="0 0 256 256" fill="currentColor"><path d="M208,144a15.78,15.78,0,0,1-10.42,14.94L146,178l-19,51.62a15.92,15.92,0,0,1-29.88,0L78,178l-51.62-19a15.92,15.92,0,0,1,0-29.88L78,110l19-51.62a15.92,15.92,0,0,1,29.88,0L146,110l51.62,19A15.78,15.78,0,0,1,208,144ZM152,48h16V64a8,8,0,0,0,16,0V48h16a8,8,0,0,0,0-16H184V16a8,8,0,0,0-16,0V32H152a8,8,0,0,0,0,16Zm88,32h-8V72a8,8,0,0,0-16,0v8h-8a8,8,0,0,0,0,16h8v8a8,8,0,0,0,16,0V96h8a8,8,0,0,0,0-16Z"/></svg>
        Tracker
      </a>
      <a href="#planner" data-view="planner">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="2.5" width="16" height="19" rx="2"/><path d="M8 7h8M8 12h.01M12 12h.01M16 12h.01M8 16.5h.01M12 16.5h.01M16 16.5h.01"/></svg>
        Planner
      </a>
      <a href="#collection" data-view="collection">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="1.5"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="1.5"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="1.5"/></svg>
        Collection
      </a>
      <a href="#echoes" data-view="echoes">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2.5 20.5 7v10L12 21.5 3.5 17V7Z"/><path d="M12 7.5 16 10v4.5L12 17l-4-2.5V10Z"/></svg>
        Echoes<svg class="nav-car" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>
      </a>
      <a href="#teams" data-view="teams">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.2"/><path d="M3.5 19.5c.6-3.2 2.9-5 5.5-5s4.9 1.8 5.5 5"/><circle cx="17" cy="9" r="2.6"/><path d="M15.8 14.6c2.4-.3 4.3 1.2 4.8 4.4"/></svg>
        Teams
      </a>
      <a href="#extras" data-view="extras">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3.5c.6 3.6 2.9 5.9 6.5 6.5-3.6.6-5.9 2.9-6.5 6.5-.6-3.6-2.9-5.9-6.5-6.5 3.6-.6 5.9-2.9 6.5-6.5Z"/><path d="M19 15.5c.25 1.5 1 2.25 2.5 2.5-1.5.25-2.25 1-2.5 2.5-.25-1.5-1-2.25-2.5-2.5 1.5-.25 2.25-1 2.5-2.5Z"/></svg>
        Extras<i class="nav-dot"></i><svg class="nav-car" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>
      </a>
    </nav>
    <div class="spacer"></div>
    <button class="qs-btn" id="qsBtn" type="button" aria-label="Search (Ctrl+K)"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/></svg><span class="qs-l">Search</span><kbd>Ctrl K</kbd></button>
    <div class="status hidden" id="status"><span class="spin"></span><span id="statusMsg"></span></div>
    <div id="profBox"></div>
  </div>
  <div class="subbar"><div class="bar sub">
    <div id="diskBox"></div>
    <div id="themeBox"></div>
    <div id="srvBox"></div>
    <div class="reset">
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/></svg>
      <span>Daily<span class="lbl-long"> Reset</span></span> <b id="rDaily">--</b>
    </div>
    <div class="reset">
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="16" rx="2"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4"/></svg>
      <span>Weekly<span class="lbl-long"> Reset</span></span> <b id="rWeekly">--</b>
    </div>
    <div class="reset eg" tabindex="0" aria-label="Endgame resets">
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 21V9l4-5 4 5v12"/><path d="M5 21h14"/></svg>
      <span id="egLbl">Endgame</span> <b id="egNext">--</b>
      <svg class="eg-car" width="10" height="10" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="m6 9 6 6 6-6"/></svg>
      <div class="eg-pop" id="egPop"></div>
    </div>
  </div></div>
</header>
<div class="nav-pop" id="ecNavPop" role="menu" aria-label="Echoes"></div>
<div class="nav-pop" id="exNavPop" role="menu" aria-label="Extras"></div>
  <div class="modal" id="pfModal" hidden>
    <div class="modal-box pf-box" role="dialog" aria-modal="true" aria-label="Profiles">
      <div class="modal-head"><h2 class="hq" id="pfHead">Profiles</h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="pfBody"></div>
    </div>
  </div>
  <div class="modal" id="upModal" hidden>
    <div class="modal-box up-box" role="dialog" aria-modal="true" aria-labelledby="upHead">
      <div class="modal-head"><h2 class="hq" id="upHead"></h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="upBody"></div>
    </div>
  </div>
  <div class="modal" id="invModal" hidden>
    <div class="modal-box inv-box" role="dialog" aria-modal="true" aria-labelledby="invHead">
      <div class="modal-head"><h2 class="hq" id="invHead">Inventory</h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="invBody"></div>
    </div>
  </div>
  <div class="modal qs" id="qsModal" hidden>
    <div class="qs-box" role="dialog" aria-modal="true" aria-label="Search">
      <div class="qs-in"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/></svg><input id="qsInp" type="text" placeholder="Search pages, resonators, weapons..." autocomplete="off" spellcheck="false" role="combobox" aria-controls="qsList"></div>
      <div class="qs-list" id="qsList" role="listbox"></div>
      <div class="qs-hint"><span><kbd>&uarr;</kbd><kbd>&darr;</kbd> move</span><span><kbd>Enter</kbd> open</span><span><kbd>Esc</kbd> close</span></div>
    </div>
  </div>
  <div class="modal" id="wnModal" hidden>
    <div class="modal-box wn-box" role="dialog" aria-modal="true" aria-labelledby="wnHead">
      <div class="modal-head"><h2 class="hq" id="wnHead"></h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="wnBody"></div>
    </div>
  </div>
  <div class="modal" id="vsModal" hidden>
    <div class="modal-box vs-box" role="dialog" aria-modal="true" aria-labelledby="vsHead">
      <div class="modal-head"><h2 class="hq" id="vsHead"></h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="vsBody"></div>
    </div>
  </div>
  <div class="modal" id="eiModal" hidden>
    <div class="modal-box ei-box" role="dialog" aria-modal="true" aria-labelledby="eiHead">
      <div class="modal-head"><h2 class="hq" id="eiHead"></h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-body" id="eiBody"></div>
    </div>
  </div>
  <div class="modal" id="cfModal" hidden>
    <div class="modal-box cf-box" role="alertdialog" aria-modal="true" aria-labelledby="cfHead" aria-describedby="cfText">
      <div class="modal-head"><h2 id="cfHead"></h2><button class="modal-x" type="button" data-cf="0" aria-label="Close">&times;</button></div>
      <div class="modal-body"><p id="cfText"></p>
        <div class="cf-btns"><button class="btn-sm" type="button" data-cf="0">Cancel</button><button class="btn-danger" type="button" data-cf="1" id="cfOk"></button></div></div>
    </div>
  </div>

<div class="wrap">
<section class="view on" id="view-home">
  <div class="page-head">
    <div>
      <h1>Home</h1>
      <div class="sub" id="hmSub"></div>
    </div>
    <div class="head-right hm-wallet" id="hmWallet"></div>
  </div>
  <div id="hmUpd"></div>
  <div id="hmWelcome"></div>
  <div class="hm-grid">
    <div class="panel" id="hmNow"></div>
    <div class="panel" id="hmTodo"></div>
  </div>
  <div class="panel" id="hmPull"></div>
  <div class="panel" id="hmAcct"></div>
</section>

<section class="view" id="view-tracker">
  <div class="page-head">
    <div>
      <h1>Pull Tracker</h1>
      <div class="sub" id="sub"></div>
    </div>
    <div class="head-right" id="chips"></div>
  </div>
  <div class="boot"><span class="spin"></span><b>Fetching your pulls</b><span id="bootMsg">Waiting for the script...</span></div>
  <div class="boot-empty" id="bootEmpty"></div>

  <div class="layout">
    <aside class="rail">
      <div class="rail-label">Banner List</div>
      <div class="rail-scroll">
        <div id="banners"></div>
        <div class="more" id="more">Scroll for More<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="m6 9 6 6 6-6"/></svg></div>
      </div>
    </aside>

    <div class="col">
      <div class="row2">
        <div class="panel ov">
          <div class="panel-head"><h2 id="ovTitle">Overview</h2></div>
          <div id="overview"></div>
        </div>
        <div class="panel lk">
          <div class="panel-head">
            <h2 id="luckTitle">5&#10022; Luck Rating</h2>
            <div class="arrows">
              <button class="ibtn" id="luckPrev" title="5&#10022; Luck Rating"></button>
              <button class="ibtn" id="luckNext" title="4&#10022; Luck Rating"></button>
            </div>
          </div>
          <div id="luck"></div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2>Recent Convenes</h2>
          <div class="pills" id="recentPills">
            <button class="pill q4" data-q="4">4<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.5c.7 5.6 4.9 9.8 10.5 10.5-5.6.7-9.8 4.9-10.5 10.5-.7-5.6-4.9-9.8-10.5-10.5C7.1 11.3 11.3 7.1 12 1.5Z"/></svg></button>
            <button class="pill q5 on" data-q="5">5<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.5c.7 5.6 4.9 9.8 10.5 10.5-5.6.7-9.8 4.9-10.5 10.5-.7-5.6-4.9-9.8-10.5-10.5C7.1 11.3 11.3 7.1 12 1.5Z"/></svg></button>
          </div>
        </div>
        <div class="grid-av" id="recent"></div>
        <div class="pager" id="recentPager"></div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <h2>Pull History</h2>
        </div>
        <div class="tools" style="margin:-8px 0 16px">
          <label class="search">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
            <input id="histSearch" type="text" placeholder="Search for something..." autocomplete="off">
          </label>
          <div class="spacer" style="flex:1"></div>
          <div class="dd" id="histPool"></div>
          <div class="pills" id="histPills">
            <button class="pill q5 on" data-q="5">5<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.5c.7 5.6 4.9 9.8 10.5 10.5-5.6.7-9.8 4.9-10.5 10.5-.7-5.6-4.9-9.8-10.5-10.5C7.1 11.3 11.3 7.1 12 1.5Z"/></svg></button>
            <button class="pill q4 on" data-q="4">4<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 1.5c.7 5.6 4.9 9.8 10.5 10.5-5.6.7-9.8 4.9-10.5 10.5-.7-5.6-4.9-9.8-10.5-10.5C7.1 11.3 11.3 7.1 12 1.5Z"/></svg></button>
          </div>
        </div>
        <div class="tw">
          <table class="tbl">
            <thead><tr><th>Pull No.</th><th>Item Name</th><th>Banner</th><th class="num">Pity</th><th>Date Received</th></tr></thead>
            <tbody id="histRows"></tbody>
          </table>
        </div>
        <div class="pager" id="histPager"></div>
      </div>
    </div>
  </div>
</section>

<section class="view" id="view-planner">
  <div class="page-head">
    <div>
      <h1>Pull Planner</h1>
      <div class="sub">Your chance of getting the featured 5&#10022; with what you have saved.</div>
    </div>
  </div>
  <div class="row2">
    <div class="panel">
      <div class="panel-head">
        <h2>Your Convenes</h2>
        <div class="pills" id="plBanner"><button class="pill" data-b="1">Resonator</button><button class="pill" data-b="2">Weapon</button></div>
      </div>
      <div class="pl-have" id="plHave"></div>
      <div class="form">
        <label class="field"><span class="hq"><i class="it" data-ico="ast"></i><b>Astrites per day</b><i class="qi" tabindex="0" role="img" aria-label="Help" data-tip="About 60 from the daily activities. Don't count the Lunite Subscription here: it's in your Inventory and counted on its own.">?</i></span><input class="inp" id="plDaily" type="number" min="0" step="1"></label>
        <label class="field"><span class="hq"><b>Days of saving</b><i class="qi" tabindex="0" role="img" aria-label="Help" data-tip="How many days you'll keep saving before you pull. 0 = pulling now.&#10;&#10;Counted from tomorrow: each day is one daily reset, and you pull after that day's dailies. So update your Astrites after today's dailies and Lunite Subscription, and nothing is counted twice.">?</i></span><input class="inp" id="plDays" type="number" min="0" step="1"><small id="plDaysH"></small></label>
        <label class="field"><span class="hq"><b>Current 5&#10022; pity</b><i class="qi" tabindex="0" role="img" aria-label="Help" id="plPityQ" data-tip="">?</i></span><input class="inp" id="plPity" type="number" min="0" max="79" step="1"><small id="plPityH"></small></label>
        <div class="field" id="plGuarF"><span>Next 5&#10022;</span><div id="plGuarBox"></div></div>
        <div class="field"><span>Goal</span><div id="plGoalBox"></div></div>
        <div class="field"><span class="hq"><i class="it" data-ico="ag"></i><b>Afterglow Coral</b><i class="qi" tabindex="0" role="img" aria-label="Help" id="plAgQ" data-tip="">?</i></span>
          <button type="button" class="sw" role="switch" id="plAgUse" aria-checked="true"><i></i><span>Spend on Tides<small id="plAgH"></small></span></button></div>
      </div>
    </div>
    <div class="panel">
      <div class="panel-head"><h2 class="hq" id="plTitle">Your Chances</h2></div>
      <div id="plOut"></div>
    </div>
  </div>
  <div class="panel" id="cmpPanel" style="margin-top:24px"></div>
  <div class="panel" id="rcPanel" style="margin-top:24px"></div>

</section>

<section class="view" id="view-collection">
  <div class="page-head">
    <div>
      <h1>Collection</h1>
      <div class="sub" id="coSub">Everything you've pulled, with Resonance Chains and weapon ranks.</div>
    </div>
    <div class="head-right" id="coChips"></div>
  </div>
  <div class="panel" id="coPanel">
    <div class="tools" style="margin-bottom:24px">
      <div class="pills" id="coKind"><button class="pill" data-k="res">Resonators</button><button class="pill" data-k="wp">Weapons</button><button class="pill" data-k="inv">Inventory</button></div>
      <label class="search">
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
        <input id="coSearch" type="text" placeholder="Search..." autocomplete="off">
      </label>
      <div class="spacer" style="flex:1"></div>
      <button class="pill" id="coUnowned">Show not owned</button>
      <button class="pill" id="coReset">Cancel</button>
      <button class="pill" id="coEdit"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/></svg><span>Edit</span></button>
      <i class="qi" tabindex="0" role="img" aria-label="Help" style="margin-left:4px" data-tip="Counts come from your pull history and the Wavebands you bought with Corals. Click Edit and use &minus; / + for copies you got elsewhere (events, shop, free characters). A weapon you own more than once also gets a rank row: raise it when you refine one copy with another. Done keeps your changes, Cancel drops them. Your changes are saved with your other settings (see the save status in the top bar).">?</i>
    </div>
    <div id="coList"></div>
    <div id="coInv" hidden></div>
  </div>
  <div class="row2" id="coInvRow" style="margin-top:24px" hidden>
    <div class="panel" id="crPanel"></div>
    <div class="panel" id="wbPanel"></div>
  </div>
</section>

<section class="view" id="view-echoes">
  <div class="page-head">
    <div>
      <h1>Echoes</h1>
      <div class="sub" id="ecSub">Should you swap an echo? Compares the one a character is wearing with another, using their real stats.</div>
    </div>
    <div class="head-right"><div class="pills" id="ecTabs"><button class="pill" data-t="swap">Swap Checker</button><button class="pill" data-t="find">Swap Finder</button><button class="pill" data-t="rare">Best Echoes</button><button class="pill" data-t="best">Best Builds</button><button class="pill" data-t="td">Transducer</button><button class="pill" data-t="tune">Tuning Simulator</button></div><button class="ec-bag" id="ecBagBtn" type="button"><span class="ec-bag-i"></span>Bag<b class="ec-bag-n"></b></button></div>
  </div>
  <div class="stack" id="ecFindBox" hidden><div class="panel" id="ecFind"></div></div>
  <div class="stack" id="ecRareBox" hidden><div class="panel" id="ecRare"></div></div>
  <div class="stack" id="ecBestBox" hidden><div class="panel" id="ecBest"></div></div>
  <div class="stack" id="ecTdBox" hidden><div class="panel" id="ecTd"></div></div>
  <div class="stack" id="ecBagBox" hidden><div class="panel" id="ecBag"></div></div>
  <div class="stack" id="ecSimBox" hidden><div class="panel" id="ecSim"></div><div class="panel" id="ecSimTop"></div></div>
  <div class="stack" id="ecSwap">
    <div class="row2">
      <div class="panel" id="ecKit"></div>
      <div class="panel" id="ecStats"></div>
    </div>
    <div class="row2">
      <div class="panel" id="ecA"></div>
      <div class="panel" id="ecB"></div>
    </div>
    <div class="panel" id="ecOut"></div>
  </div>
</section>

<section class="view" id="view-teams">
  <div class="page-head">
    <div>
      <h1>Teams</h1>
      <div class="sub">Who to build next, and the teams you can make with your resonators.</div>
    </div>
  </div>
  <div class="stack">
    <div class="panel" id="tmFocus"></div>
    <div class="panel" id="tmTeams"></div>
  </div>
</section>
<section class="view" id="view-extras">
  <div class="page-head">
    <div>
      <h1>Extras</h1>
      <div class="sub">Your year in WuWa, a Convene Simulator to try your luck, and achievements.</div>
    </div>
    <div class="head-right"><div class="pills" id="exTabs"><button class="pill" data-t="wrap"><span class="ex-long">WuWa</span>Wrapped</button><button class="pill" data-t="sim"><span class="ex-long">Convene</span>Simulator</button><button class="pill" data-t="ach">Achievements</button></div></div>
  </div>
  <div id="exBody"></div>
</section>
<section class="view" id="view-build">
  <div class="page-head">
    <div>
      <a class="lnk back" href="#collection">&larr; Collection</a>
      <h1 id="bdTitle">Build</h1>
      <div class="bd-rover" id="bdRover" hidden></div>
      <div class="sub">Fill in their weapon, skills and echoes, then save the card as a picture to share.</div>
    </div>
    <div class="head-right">
      <button class="btn-sm" id="bdVs" data-tip="Put this build next to another one, or next to a setup you saved earlier"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" style="width:15px;height:15px;margin-right:6px;vertical-align:-3px"><path d="M7 4v16M17 4v16M3 8h8M13 16h8"/></svg>Compare</button>
      <button class="btn-sm" id="bdReset">Clear build</button>
      <button class="btn-pri" id="bdPng"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 21h14"/></svg>Download PNG</button>
    </div>
  </div>
  <div class="panel bd-prev"><canvas id="bdCanvas" width="1920" height="960"></canvas><p class="note" id="bdNote"></p></div>
  <div class="row2" style="margin-top:24px">
    <div class="panel" id="bdChar"></div>
    <div class="panel" id="bdStats"></div>
  </div>
  <div class="bd-echoes" id="bdEchoes"></div>
  <div class="panel" id="bdAdvice"></div>
  <div class="modal" id="epModal" hidden>
    <div class="modal-box" role="dialog" aria-modal="true" aria-label="Select Echo">
      <div class="modal-head"><h2>Select Echo</h2><button class="modal-x" type="button" data-close aria-label="Close">&times;</button></div>
      <div class="modal-tools"><input class="inp" id="epFind" type="text" placeholder="Search echoes..." autocomplete="off"><div id="epSetBox"></div></div>
      <div class="modal-body" id="epBody"></div>
    </div>
  </div>
</section>
  <footer>
    <div class="src-h">Where the data comes from</div>
    <dl class="src">
      <dt>Your pulls</dt><dd>The game's own Convene History</dd>
      <dt>Banners &amp; 50/50</dt><dd><a href="https://wutheringwaves.kurogames.com/en/main/news/" target="_blank" rel="noopener">Official Wuthering Waves site</a>: current banners, 50/50 rules, Resonator Reviews</dd>
      <dt>Builds &amp; teams</dt><dd><a href="https://game8.co/games/Wuthering-Waves/archives/454729" target="_blank" rel="noopener">game8.co</a>: tier list, teams, substat priority, main stats, Sonata sets, main echoes, weapon ranking, Energy Regen and stat goals, damage types, scaling stat, skill priority, Lv 90 base stats, redemption codes, upcoming characters</dd>
      <dt>Damage numbers</dt><dd><a href="https://www.prydwen.gg/wuthering-waves/characters" target="_blank" rel="noopener">prydwen.gg</a>: simulated damage at each Resonance Chain level, and Mornye's and Iuno's builds: weapons, Sonata sets, main stats, substat priority, skill order and stat goals (version 3.8, copied once: they don't update by themselves)</dd>
      <dt>Game data</dt><dd><a href="https://wutheringwaves.fandom.com/wiki/Wuthering_Waves_Wiki" target="_blank" rel="noopener">Wuthering Waves fandom wiki</a>: substat roll odds (as published by Kuro), echoes, Sonata effects and icons, weapon stats, effects and types</dd>
      <dt>Newest additions</dt><dd><a href="https://encore.moe/" target="_blank" rel="noopener">encore.moe</a>: weapons the wiki has no stats for yet, base stats a build guide doesn't list, skill tree stat nodes and how stats grow with level</dd>
      <dt>Screenshots</dt><dd><a href="https://github.com/naptha/tesseract.js" target="_blank" rel="noopener">Tesseract.js</a>: reads echo screenshots on your PC (nothing is uploaded)</dd>
      <dt>Portraits</dt><dd><a href="https://wuwatracker.com/" target="_blank" rel="noopener">wuwatracker.com</a></dd>
    </dl>
    <div class="src-n"><span>Astrite = pulls &times; 160 &middot; Odds from the in-game Convene rules<span id="appVer"></span></span><span class="dbg"><button class="lnk" data-wn>What's new</button> &middot; <button class="lnk" data-dbg>Copy debug info</button><i class="qi" tabindex="0" role="img" aria-label="Help" data-tip="Something not working? Click this, then paste it into your report on GitHub, along with the newest file from the wuwa-data\logs folder. It holds the app version, your browser and recent errors on this page. Nothing private: no UID, no login links.">?</i></span></div>
  </footer>
</div>

<script>
let DATA = null;

// Standard-banner 5-star resonators: getting one of these on the featured resonator banner = lost 50/50.
const STANDARD_5 = ["Verina", "Encore", "Calcharo", "Lingyang", "Jianxin"];   // fallback when no official notice covers the date
const FEATURED_RES = 1;
const STAR = "\u2726";
const nameKey = s => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
// lookups by display name, matched on a normalized key (e.g. "Yangyang: Xuanling" == "Yangyang Xuanling")
// image files spell "&" as "and" (e.g. Lux & Umbra -> lux-and-umbra)
// Rover has one picture per look; "Rover" and "Rover (Spectro)" etc. use the one picked on the Build page
const roverLook = () => store.get("wuwa.rover") === "m" ? "m" : "f";
const imgFor = (map, n) => { map = map || {}; if (/^Rover( \(|$)/.test(String(n || ""))) n = roverLook() === "m" ? "Male Rover" : "Female Rover"; return map[nameKey(n)] || map[nameKey(String(n || "").replace(/&/g, " and "))]; };
const ICONS = new Proxy({}, { get: (_, n) => imgFor(DATA && DATA.icons, n) });
const ART = new Proxy({}, { get: (_, n) => imgFor(DATA && DATA.art, n) });

// ---------- official banner notices (wutheringwaves.kurogames.com); all their times are server time
let srvHours = 8;   // UTC offset of the player's server, set by the server picker
const srvNow = () => new Date(Date.now() + srvHours * 36e5).toISOString().slice(0, 19).replace("T", " ");
const srvToMs = s => Date.parse(String(s).replace(" ", "T") + "Z") - srvHours * 36e5;
const MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const fmtSrv = s => { const m = /(\d{4})-(\d\d)-(\d\d) (\d\d:\d\d)/.exec(s || ""); return m ? `${MON[+m[2] - 1]} ${+m[3]}, ${m[4]}` : String(s || ""); };
// which official banners feed each pull pool (Anniversary banners share the featured resonator pity)
const OFFICIAL_POOL = { 1: ["resonator", ["featured"]], 2: ["weapon", ["featured"]], 10: ["resonator", ["collab"]], 11: ["weapon", ["collab"]], 12: ["resonator", ["reverb"]], 13: ["weapon", ["reverb"]] };
function officialAt(item, kinds, t) {
  const o = DATA && DATA.official, tt = String(t).slice(0, 16);
  return arr(o && o.banners).filter(b => b.item === item && kinds.includes(b.kind) && String(b.start).slice(0, 16) <= tt && tt <= String(b.end).slice(0, 16));
}
function liveBanners(type) { const m = OFFICIAL_POOL[type]; return m ? officialAt(m[0], m[1], srvNow()) : []; }
// ---------- endgame resets (server time). Tower of Adversity's Hazard Zone and Whimpering Wastes each reset every 28 days,
// on a Monday at 04:00, two weeks apart. The Endstate Matrix runs with the game version: it opens a week after the version
// starts and ends at the first 04:00 after the version's last banner (both read from the official banner notices). Unlike
// the others, its times are 04:00 UTC+8 on every server (the Asia server's), matching the in-game countdown.
const EG_CYCLE = 28 * 864e5;
const egAt = (y, m, d) => Date.UTC(y, m - 1, d, 4) - srvHours * 36e5;
const egNext = (anchor, now) => anchor + Math.ceil((now - anchor + 1) / EG_CYCLE) * EG_CYCLE;
const egDay4 = ms => { const off = 8 * 36e5, t = new Date(ms + off); return Date.UTC(t.getUTCFullYear(), t.getUTCMonth(), t.getUTCDate(), 4) - off; };
const egMs8 = str => Date.parse(String(str).replace(" ", "T") + "Z") - 8 * 36e5;   // a notice time read as UTC+8
function egMatrix(now) {
  const vers = {};
  arr(DATA && DATA.official && DATA.official.banners).filter(b => b.version && b.kind === "featured" && b.start && b.end).forEach(b => {
    const v = vers[b.version] = vers[b.version] || { s: Infinity, e: 0 };
    v.s = Math.min(v.s, egMs8(b.start)); v.e = Math.max(v.e, egMs8(b.end));
  });
  const L = Object.entries(vers).map(([v, x]) => { let close = egDay4(x.e); if (close <= x.e) close += 864e5; return { v, open: egDay4(x.s) + 7 * 864e5, close }; }).sort((a, b) => a.open - b.open);
  if (!L.length) return null;
  const cur = L.find(x => now < x.close);
  if (!cur) return { v: L[L.length - 1].v, off: true };
  return now < cur.open ? { v: cur.v, at: cur.open, opens: true } : { v: cur.v, at: cur.close };
}
function egList(now) {
  const m = egMatrix(now);
  return [
    { n: "Tower of Adversity", s: "Tower", sub: "Hazard Zone", at: egNext(egAt(2026, 12, 7), now), verb: "Resets" },
    { n: "Whimpering Wastes", s: "Wastes", sub: "Chasm and Torrents", at: egNext(egAt(2026, 12, 21), now), verb: "Resets" },
    !m ? { n: "Endstate Matrix", s: "Matrix", sub: "No version info yet", at: 0 }
      : m.off ? { n: "Endstate Matrix", s: "Matrix", sub: "Opens a week into the next version", at: 0 }
      : { n: "Endstate Matrix", s: "Matrix", sub: m.opens ? `Version ${m.v} phase` : `Version ${m.v} phase`, at: m.at, verb: m.opens ? "Opens" : "Ends" }
  ];
}
const EG_ICO = [
  '<path d="M8 21V9l4-5 4 5v12"/><path d="M5 21h14"/><path d="M10 13h4M10 17h4"/>',
  '<path d="M3 15c2.5 0 2.5-2 5-2s2.5 2 5 2 2.5-2 5-2 2 1 3 1.5"/><path d="M3 19c2.5 0 2.5-2 5-2s2.5 2 5 2 2.5-2 5-2 2 1 3 1.5"/><path d="M12 3v7M9 7l3 3 3-3"/>',
  '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><rect x="14" y="14" width="6" height="6" rx="1"/>'
];
const uniqNames = l => l.filter((x, i) => l.findIndex(y => nameKey(y) === nameKey(x)) === i);
const OFFICIAL_NEWS = "https://wutheringwaves.kurogames.com/en/main/news/detail/";
function officialReview(name) {
  const r = (DATA && DATA.official && DATA.official.reviews) || {};
  const k = Object.keys(r).find(x => nameKey(x) === nameKey(name));
  return k ? OFFICIAL_NEWS + r[k] : "";
}

const arr = x => Array.isArray(x) ? x : (x == null ? [] : [x]);
const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const fmt = n => Number(n).toLocaleString("en-US");
const tier = (p, q) => q === 4 ? (p <= 6 ? "good" : p <= 8 ? "mid" : "bad") : (p <= 45 ? "good" : p <= 65 ? "mid" : "bad");
const $ = id => document.getElementById(id);
const store = { get(k) { try { return localStorage.getItem(k); } catch (e) { return null; } }, set(k, v) { try { localStorage.setItem(k, v); } catch (e) {} } };
// ---------- profiles: several people on one PC. A profile is a name plus the UID of a game account: it shows that
// account's pulls, and keeps its own settings, Collection edits, builds and plans. The profile in use keeps its things
// in the usual wuwa.* keys; the others are packed away in wuwa.prof.<id> (all of it goes to saved.js).
const PROF_SHARED = /^wuwa\.(theme$|profiles$|prof\.|_)/;
function profs() {
  let P = null; try { P = JSON.parse(store.get("wuwa.profiles") || "null"); } catch (e) { }
  if (!P || !Array.isArray(P.list) || !P.list.length) P = { list: [{ id: "p1", name: "", uid: "" }], cur: "p1", seen: "" };
  if (!P.list.some(p => p.id === P.cur)) P.cur = P.list[0].id;
  return P;
}
const profSave = P => store.set("wuwa.profiles", JSON.stringify(P));
const profCur = (P = profs()) => P.list.find(p => p.id === P.cur);
const profLabel = p => p.name || (p.uid ? "UID " + p.uid : "New profile");
function profNew(uid) { const P = profs(), id = "p" + Date.now().toString(36); P.list.push({ id, name: "", uid: uid || "" }); profSave(P); return id; }
// swap the profile in use: pack this one's keys away (or, when it's being deleted, drop it), unpack the other's, reload
function profSwitch(id, drop) {
  const P = profs(); if (id === P.cur || !P.list.some(p => p.id === id)) return;
  if (drop) P.list = P.list.filter(p => p.id !== P.cur);
  const ls = localStorage, keys = [];
  for (let i = 0; i < ls.length; i++) { const k = ls.key(i); if (/^wuwa\./.test(k) && !PROF_SHARED.test(k)) keys.push(k); }
  if (!drop) { const bag = {}; keys.forEach(k => bag[k] = ls.getItem(k)); ls.setItem("wuwa.prof." + P.cur, JSON.stringify(bag)); }
  keys.forEach(k => ls.removeItem(k));
  let nb = {}; try { nb = JSON.parse(ls.getItem("wuwa.prof." + id) || "{}") || {}; } catch (e) { }
  Object.keys(nb).forEach(k => ls.setItem(k, nb[k]));
  ls.removeItem("wuwa.prof." + id);
  P.cur = id; profSave(P);
  location.reload();
}
const acctOf = uid => (uid && DATA && DATA.accounts && DATA.accounts[String(uid)]) || null;
const acctPulls = uid => { const a = acctOf(uid); return a ? arr(a.pools).reduce((n, p) => n + arr(p.records).length, 0) : 0; };
function acctPools() {
  const u = String(profCur().uid || ""), a = acctOf(u);
  return a ? arr(a.pools) : DATA && u && String(DATA.player) === u ? arr(DATA.pools) : [];
}
// after the tracker fetched an account's pulls, show that account: its profile, the empty profile in use, or a new one
function profOnData() {
  const P = profs(), me = profCur(P), u = String((DATA && DATA.player) || "");
  if (!u || DATA.t === P.seen) return false;
  const first = !P.seen; P.seen = DATA.t;
  const own = P.list.find(p => p.uid === u);
  if ((first || DATA.fresh) && !me.uid && !own) { me.uid = u; profSave(P); return false; }
  profSave(P);
  if (!DATA.fresh || me.uid === u) return false;
  profSwitch(own ? own.id : profNew(u));
  return true;
}
const chev = d => `<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">${d}</svg>`;
const ICON = {
  first: chev('<path d="m17 18-6-6 6-6"/><path d="M7 6v12"/>'),
  prev: chev('<path d="m15 18-6-6 6-6"/>'),
  next: chev('<path d="m9 18 6-6-6-6"/>'),
  last: chev('<path d="m7 18 6-6-6-6"/><path d="M17 6v12"/>'),
  down: chev('<path d="m6 9 6 6 6-6"/>'),
};

// ================================================================== hover cards: resonators, weapons and echoes, wherever they show up
// what the cards read is worked out at most every few seconds, so moving along a row of faces stays smooth
const hcData = () => {
  const now = Date.now();
  if (!hcData.c || now - hcData.c.at > 4000) {
    let ctx = {}; try { ctx = buildCtx(); } catch (e) { }
    hcData.c = { at: now, items: collItems(), ctx };
  }
  return hcData.c;
};
const hcPct = k => /%$/.test(STAT_LABEL[k] || "");
const hcVal = (k, v) => { const x = num(v, NaN); return isFinite(x) ? (hcPct(k) ? x.toFixed(1) + "%" : fmt(Math.round(x))) : "-"; };
const hcLabel = k => ({ atkP: "ATK%", hpP: "HP%", defP: "DEF%" })[k] || String(STAT_LABEL[k] || k).replace(/ %$/, "");
const hcStars = q => `<span class="hc-st q${q}">${STAR.repeat(q)}</span>`;
function hcRes(name) {
  const D = hcData(), nk = nameKey(name);
  const rover = /^Rover$/i.test(name);
  const it = D.items.find(x => !x.weapon && nameKey(x.name) === nk) || (rover ? null : D.items.find(x => !x.weapon && x.name.startsWith(name + " (")));
  const el = (it && it.el) || elOf(name), ei = el && typeIcon(el), wt = resWeaponType(name), wti = wt && typeIcon(wt);
  const q = it ? it.q : FOUR_STAR_RES.includes(name) ? 4 : 5, pic = ICONS[name] || resPic(name);
  let role = ""; try { role = g8Role(name); } catch (e) { }
  const live = liveBanners(FEATURED_RES).some(b => arr(b.five).some(x => nameKey(x) === nk));
  const seq = it && it.count > 0 ? `<span class="hc-seq">S${Math.min(6, it.count - 1)}</span>` : rover ? "" : `<span class="hc-seq no">Not owned</span>`;
  const rows = [];
  if (rover) {
    const R = D.items.filter(x => x.free);
    rows.push(`<div class="hc-row"><span>Chains</span><b class="hc-els">${R.map(x => { const i = typeIcon(x.el); return `<i>${i ? `<img src="${esc(i)}" alt="">` : ""}S${Math.max(0, Math.min(6, x.count - 1))}</i>`; }).join("")}</b></div>`);
  }
  if (role) rows.push(`<div class="hc-row"><span>Role</span><b>${esc(role)}</b></div>`);
  const B = it && D.ctx[it.k];
  if (B) {
    const b = B.b, wi = b.wpn && (ICONS[b.wpn] || "");
    if (b.wpn) rows.push(`<div class="hc-row"><span>Weapon</span><b class="hc-w">${wi ? `<img src="${esc(wi)}" alt="">` : ""}${esc(b.wpn)}<small>R${B.I.wr}</small></b></div>`);
    if (B.GR.some(g => g)) { const g = gradeOf(B.use); rows.push(`<div class="hc-row"><span>Echoes</span><b><span style="color:${g[1]}">${g[0]}</span><small>${gPct(B.use)}% of ideal</small></b></div>`); }
    const ics = b.echoes.map(e => { const x = echoByName(e.echo); return x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<i></i>`; }).join("");
    if (b.echoes.some(e => e.echo)) rows.push(`<div class="hc-ecs">${ics}</div>`);
  } else if (it && it.count > 0) rows.push(`<div class="hc-row"><span>Build</span><b class="dim">Not filled in yet</b></div>`);
  return `<div class="hc-top"><span class="hc-pic q${q}">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
    <span class="hc-id"><b>${esc(rover ? "Rover" : name)}</b><small>${hcStars(q)}${el && !rover ? `${ei ? `<img src="${esc(ei)}" alt="">` : ""}${esc(el)}` : ""}${wt ? `${wti ? `<img src="${esc(wti)}" alt="">` : DOT}${esc(wt)}` : ""}</small></span>${seq}</div>
    ${rows.length ? `<div class="hc-rows">${rows.join("")}</div>` : ""}${live ? `<div class="hc-tag">On the banner now</div>` : ""}`;
}
function hcWpn(name) {
  const D = hcData(), nk = nameKey(name), w = wStats(name), T = weaponTable()[nk] || {};
  const it = D.items.find(x => x.weapon && x.k === nk), own = it && it.count > 0, r = own ? wRank(it) : 1;
  const q = (w && w.q) || T.q || (it && it.q) || 4, pic = ICONS[name], ti = T.t && typeIcon(T.t);
  const rows = [];
  if (w && w.atk) rows.push(`<div class="hc-row"><span>Lv 90</span><b>ATK ${fmt(+w.atk)}${w.st ? `<small>${esc(String(w.st).replace(/Crit\. /, "Crit "))} ${esc(String(w.sv))}${/flat/i.test(w.st) ? "" : "%"}</small>` : ""}</b></div>`);
  if (w && w.fx) {
    let txt = w.fx.replace(/\(var(\d)\)/g, (_, i) => { const x = ((w.v || [])[i - 1] || [])[r - 1]; return x != null ? String(x).replace(/%$/, "") : "?"; });
    if (txt.length > 260) txt = txt.slice(0, 250).replace(/\s+\S*$/, "") + "...";
    rows.push(`<p class="hc-fx"><small>At R${r}</small>${esc(txt)}</p>`);
  }
  const users = Object.values(D.ctx).filter(B => nameKey(B.b.wpn) === nk).map(B => B.I.name);
  if (users.length) rows.push(`<div class="hc-row"><span>Used by</span><b class="hc-users">${users.slice(0, 6).map(n => { const p = ICONS[n] || resPic(n); return p ? `<img src="${esc(p)}" alt="" title="">` : ""; }).join("")}${users.length > 6 ? `<small>+${users.length - 6}</small>` : ""}</b></div>`);
  return `<div class="hc-top"><span class="hc-pic wp q${q}">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
    <span class="hc-id"><b>${esc(name)}</b><small>${hcStars(q)}${T.t ? `${ti ? `<img src="${esc(ti)}" alt="">` : ""}${esc(T.t)}` : ""}</small></span>
    <span class="hc-seq${own ? "" : " no"}">${own ? "R" + r : "Not owned"}</span></div>${rows.length ? `<div class="hc-rows">${rows.join("")}</div>` : ""}`;
}
// an echo's card: what it is, its main stat and its substats with how high each one rolled
function echoTipHtml(q) {
  if (!q) return "";
  const x = echoByName(q.echo), si = setIconSrc(q.set), subs = (q.subs || []).filter(s => s.k && num(s.v, 0) > 0);
  if (!x && !subs.length) return "";
  const lv = q.lv != null && q.lv !== "" ? +q.lv : 25;
  const main = q.main ? `<div class="hc-main"><span>${esc(hcLabel(q.main))}</span><b>${hcVal(q.main, q.mainV)}</b></div>` : "";
  const sec = SECOND[q.cost] ? `<div class="hc-main sec"><span>${esc(hcLabel(SECOND[q.cost][0]))}</span><b>${hcVal(SECOND[q.cost][0], q.secV != null ? q.secV : SECOND[q.cost][1])}</b></div>` : "";
  const subRows = subs.map(s => {
    const R = ROLLS[s.k] || [], i = R.indexOf(num(s.v, NaN)), f = i < 0 ? 0 : (i + 1) / R.length;
    return `<div class="hc-sub"><span>${esc(hcLabel(s.k))}</span><i class="hc-roll${f >= 1 ? " top" : f >= .75 ? " hi" : ""}"><i style="width:${Math.round(f * 100)}%"></i></i><b>${hcVal(s.k, s.v)}</b></div>`;
  }).join("");
  const cv = echoCV({ subs: q.subs || [] });
  return `<div class="hc-top"><span class="hc-pic ec">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : ""}</span>
    <span class="hc-id"><b>${esc(x ? x.n : "Echo")}</b><small>Cost ${q.cost}${DOT}+${lv}${q.set ? `${DOT}${si ? `<img src="${esc(si)}" alt="">` : ""}${esc(q.set)}` : ""}</small></span></div>
    ${main || sec ? `<div class="hc-mains">${main}${sec}</div>` : ""}${subRows ? `<div class="hc-subs">${subRows}</div>` : ""}${cv > 0 ? `<div class="hc-cv">Crit Value <b>${cv.toFixed(1)}</b></div>` : ""}`;
}
const echoTip = q => { try { const h = echoTipHtml(q); return h ? ` data-tiph="${esc(h)}"` : ""; } catch (e) { return ""; } };
// any resonator or weapon picture on the page, by its file: which one it is ("r:Name" / "w:Name")
function hcFromSrc(src) {
  if (!src || !DATA) return "";
  const n0 = Object.keys(DATA.icons || {}).length;
  if (!hcFromSrc.m || hcFromSrc.n0 !== n0) {
    const names = {}, m = {};
    Object.keys(KITS).forEach(n => names[nameKey(n)] = n);
    Object.values((DATA && DATA.roster) || {}).forEach(v => { if (v && v.name) names[nameKey(v.name)] = v.name; });
    const WT = weaponTable(); Object.entries(WT).forEach(([k, v]) => names[k] = v.n);
    const put = (map, thumbs) => Object.entries(map || {}).forEach(([k, p]) => {
      const nm = /^(male|female)rover$/.test(k) ? "Rover" : names[k]; if (!nm || !p) return;
      const kind = /weapon-/.test(p) || (WT[k] && !KITS[nm]) ? "w" : "r";
      m[p] = kind + ":" + nm; if (thumbs && thumbs[p]) m[thumbs[p]] = kind + ":" + nm;
    });
    put(DATA.icons); put(DATA.art, DATA.thumbs);
    hcFromSrc.m = m; hcFromSrc.n0 = n0;
  }
  return hcFromSrc.m[src] || "";
}
function hcHtml(v) {
  const m = /^([rw]):(.+)$/.exec(v || ""); if (!m) return "";
  try { return m[1] === "w" ? hcWpn(m[2]) : hcRes(m[2]); } catch (e) { return ""; }
}
function avatar(name, q, opts = {}) {
  const src = ICONS[name];
  const wp = src ? /\/weapon-/.test(src) : false;
  const ini = esc(String(name || "?").split(/\s+/).map(w => w[0]).join("").slice(0, 2).toUpperCase());
  const duo = name === "Rover" && DATA ? [imgFor(DATA.icons, "Male Rover"), imgFor(DATA.icons, "Female Rover")] : null;
  const img = duo && duo[0] && duo[1] ? `<i class="rv-l" style="background-image:url(&quot;${esc(duo[0])}&quot;)"></i><i class="rv-r" style="background-image:url(&quot;${esc(duo[1])}&quot;)"></i>`
    : src ? `<i style="background-image:url(&quot;${esc(src)}&quot;)"></i>` : `<span class="ini">${ini}</span>`;
  const badge = opts.pity != null ? `<b class="badge bg-${tier(opts.pity, q)}">${opts.pity}</b>` : "";
  const spark = opts.spark ? `<svg class="spark" viewBox="0 0 24 24" fill="#ffd21f"><path d="M14 3.5c.5 4 3 6.5 7 7-4 .5-6.5 3-7 7-.5-4-3-6.5-7-7 4-.5 6.5-3 7-7Z"/><path d="M6 2c.25 1.9 1.4 3.05 3.3 3.3C7.4 5.55 6.25 6.7 6 8.6 5.75 6.7 4.6 5.55 2.7 5.3 4.6 5.05 5.75 3.9 6 2Z"/></svg>` : "";
  const hc = opts.title || opts.nohc || !name ? "" : ` data-hc="${wp ? "w" : "r"}:${esc(name)}"`;
  return `<div class="av q${q} ${wp ? "wp" : "ch"} ${opts.cls || ""}" title="${esc(opts.title || name)}"${hc}><div class="img">${img}</div>${badge}${spark}</div>`;
}

// ---------- compute stats per banner
let pools = [], allRows = [];
// pulls added by hand from a screenshot: the order inside the ten-pull isn't known, so their 4/5-star pity isn't either
const pk = l => l.filter(f => f.pity != null);
const pityLbl = r => r.pity == null ? "Added by hand, pity unknown" : "Pity " + r.pity;
function computePools() {
pools = acctPools().map(p => {
  const recs = arr(p.records);
  let p5 = 0, p4 = 0, guaranteed = false, won = 0, lost = 0;
  const rows = [];
  recs.forEach((r, i) => {
    p5++; p4++;
    const row = { t: r.t, n: r.n, q: r.q, k: r.k, pool: p.name, type: p.type, idx: i, no: i + 1, pity: r.m && r.q >= 4 ? null : r.q === 4 ? p4 : p5, status: "" };
    if (r.q === 5) {
      if (p.type === FEATURED_RES) {
        // lost = not featured on any official banner running at that time; no notice for that date -> standard list
        const feat = officialAt("resonator", ["featured", "anniversary"], r.t).flatMap(b => arr(b.five).map(nameKey));
        // after a lost 50/50 the next 5-star is always the featured one, so it's Guaranteed even if a notice is missing
        if (guaranteed) { row.status = "guar"; guaranteed = false; }
        else if (feat.length ? !feat.includes(nameKey(r.n)) : STANDARD_5.includes(r.n)) { row.status = "lost"; lost++; guaranteed = true; }
        else { row.status = "won"; won++; }
      }
      p5 = 0; p4 = 0;
    } else if (r.q === 4) p4 = 0;
    rows.push(row);
  });
  const fives = rows.filter(r => r.q === 5), fours = rows.filter(r => r.q === 4);
  const kf = pk(fives), avg = kf.length ? kf.reduce((a, f) => a + f.pity, 0) / kf.length : null;
  return { type: p.type, name: p.name, total: recs.length, p5, p4, rows, fives, fours, avg, won, lost, guaranteed };
}).filter(p => p.total > 0);
allRows = pools.flatMap(p => p.rows).sort((a, b) => a.t < b.t ? 1 : a.t > b.t ? -1 : b.idx - a.idx);
}

// ================================================================== motion
// Entrance animations run only when something new appears (a page opens, a filter or banner changes), never while typing.
const REDUCED = matchMedia("(prefers-reduced-motion: reduce)").matches;
const motion = { first: false };
function popIn(els, clip) {   // fresh cards fade and rise in, one after another
  if (REDUCED) return;
  els = [...els]; els.forEach(el => el.classList.remove("pop-in"));
  // only cards you can see animate; ones further down are left alone, so nothing appears late in a batch
  const box = clip ? clip.getBoundingClientRect() : { top: 0, bottom: innerHeight };
  const seen = els.filter(el => { const r = el.getBoundingClientRect(); return r.bottom > box.top && r.top < box.bottom; });
  if (!seen.length) return;
  seen.forEach((el, i) => el.style.setProperty("--i", Math.min(i, 16)));
  void seen[0].offsetWidth;
  seen.forEach(el => el.classList.add("pop-in"));
}
function replayClass(el, cls) { if (!el || REDUCED) return; el.classList.remove(cls); void el.offsetWidth; el.classList.add(cls); }
// numbers count from their old value to the new one (from 0 when a page opens); bars grow the same way
const NUM_SEL = ".wr-num, .tile .v, .kv b, .meter .top b, .verdict .num, .chip b, .bcard .big, .diff.types td.num";
const NUM_RE = /\d[\d,]*(?:\.\d+)?/g;
const tweens = new WeakMap();
function tweenText(el, from) {
  // a count still running (the page drew itself and then played its entrance again) keeps its real end number, not the 0 it shows now
  const run = tweens.get(el), to = run && !run.done ? run.to : el.textContent;
  if (run && !run.done) { run.done = true; el.textContent = to; }
  if (REDUCED || from === to || el.children.length) return;
  const tNums = to.match(NUM_RE);
  if (!tNums) return;
  let fNums;
  if (from == null) fNums = tNums.map(() => "0");
  else { if (from.replace(NUM_RE, "#") !== to.replace(NUM_RE, "#")) return; fNums = from.match(NUM_RE); }
  const parse = s => parseFloat(s.replace(/,/g, "")), parts = to.split(NUM_RE);
  const show = (v, tok) => { const d = (tok.split(".")[1] || "").length; return tok.includes(",") ? v.toLocaleString("en-US", { minimumFractionDigits: d, maximumFractionDigits: d }) : v.toFixed(d); };
  const id = { to, done: false }, t0 = performance.now(), D = 650;
  tweens.set(el, id);
  const step = now => {
    if (tweens.get(el) !== id || !el.isConnected) return;
    const k = Math.min(1, Math.max(0, (now - t0) / D)), e = 1 - Math.pow(1 - k, 3);
    if (k >= 1) id.done = true;
    el.textContent = k >= 1 ? to : parts.map((p, i) => i < tNums.length ? p + show(parse(fNums[i]) + (parse(tNums[i]) - parse(fNums[i])) * e, tNums[i]) : p).join("");
    if (k < 1) requestAnimationFrame(step);
  };
  step(t0);
}
function snapMotion(root) {
  return root ? { nums: [...root.querySelectorAll(NUM_SEL)].map(e => e.textContent), bars: [...root.querySelectorAll(".track i")].map(e => e.style.width) } : null;
}
function playMotion(root, snap) {
  if (!root || REDUCED) return;
  root.querySelectorAll(NUM_SEL).forEach((el, i) => tweenText(el, !snap ? null : i < snap.nums.length ? snap.nums[i] : el.textContent));
  const bars = [...root.querySelectorAll(".track i")].filter((el, i) => {
    const from = !snap ? "0%" : snap.bars[i];
    if (from == null || from === el.style.width) return false;
    el.dataset.to = el.style.width; el.style.transition = "none"; el.style.width = from; return true;
  });
  if (!bars.length) return;
  void root.offsetWidth;
  bars.forEach(el => { el.style.transition = ""; el.style.width = el.dataset.to; });
}
function enterView() {
  const v = $("view-" + state.view);
  if (!v || REDUCED) return;
  playMotion(v, null);
  popIn(v.querySelectorAll(".bcard, #recent .cell, .coll .cv, .coll .ci, .tile, .bd-slotw, .wb-row, .hn-ban, .hn-up, .hn-chance, .td, .hm-step, .hm-l, .wr-cover, .wr-card, .ach-card, .sim-panel"));
}
// the gold underline glides between the page tabs
const navInk = (() => { const n = document.querySelector(".nav"); if (!n) return null; const i = document.createElement("i"); i.className = "nav-ink"; n.appendChild(i); return i; })();
function moveInk(instant) {
  const a = document.querySelector(".nav a.on");
  if (!navInk || !a) return;
  if (instant) navInk.style.transition = "none";
  navInk.style.width = a.offsetWidth * .8 + "px";
  navInk.style.transform = `translateX(${a.offsetLeft + a.offsetWidth * .1}px)`;
  if (instant) { void navInk.offsetWidth; navInk.style.transition = ""; }
  // narrow windows: the nav scrolls sideways, so keep the current page's link in view
  const n = a.parentElement;
  if (n.scrollWidth > n.clientWidth + 1 && (a.offsetLeft < n.scrollLeft || a.offsetLeft + a.offsetWidth > n.scrollLeft + n.clientWidth))
    n.scrollTo({ left: Math.max(0, a.offsetLeft - (n.clientWidth - a.offsetWidth) / 2), behavior: instant ? "auto" : "smooth" });
}
addEventListener("resize", () => moveInk(true));
addEventListener("load", () => moveInk(true));

// ---------- header
function renderHeader() {
const allPulls = pools.reduce((a, p) => a + p.total, 0);
const mChips = snapMotion($("chips"));
const me = profCur(), acc = acctOf(me.uid);
$("sub").textContent = DATA ? [profLabel(me), me.name && me.uid ? "UID " + me.uid : "", acc ? "updated " + acc.updated : ""].filter(Boolean).join("  \u00b7  ") : "Waiting for data...";
$("chips").innerHTML = !DATA ? "" : [
  [fmt(allPulls), "Pulls", "", '<i class="it" data-ico="rt"></i>'],
  [fmt(allAst()), "Astrites", "", '<i class="it" data-ico="ast"></i>'],
  [pools.reduce((a, p) => a + p.fives.length, 0), "5" + STAR, "g", '<svg class="chip-star" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.5c.7 5.3 4.2 8.8 9.5 9.5-5.3.7-8.8 4.2-9.5 9.5-.7-5.3-4.2-8.8-9.5-9.5 5.3-.7 8.8-4.2 9.5-9.5Z"/></svg>'],
].map(([b, s, c, ic]) => `<div class="chip ${c}">${ic}<b>${b}</b><small>${s}</small></div>`).join("");
itemIcons($("chips"));
playMotion($("chips"), mChips);
}

// ---------- colour theme picker (top bar); the choice is saved and applied before the page paints
(function themes() {
  // [value, name, background, main colour]
  const T = [["discord", "Discord", "#2b2d31", "#5865f2"], ["navy", "Navy", "#111f38", "#f5c451"],
    ["abyss", "Abyss", "#111827", "#6ea8ff"], ["midnight", "Midnight", "#0d1119", "#8fb4ff"], ["obsidian", "Obsidian", "#000000", "#ffd000"],
    ["graphite", "Graphite", "#18191c", "#f1f1f1"], ["tidal", "Tidal", "#111d20", "#4fd1c5"], ["twilight", "Twilight", "#181424", "#a98bff"],
    ["aurora", "Aurora", "#1b1638", "aurora"],
    ["light", "Light", "#ffffff", "#5865f2"], ["paper", "Paper", "#fbf8f2", "#a86a12"], ["frost", "Frost", "#f9fbfd", "#2b78d0"], ["blossom", "Blossom", "#fffafc", "#c94f86"]];
  const LIGHT = ["light", "paper", "frost", "blossom"];
  // a little round swatch: the background with the main colour as a ring (Aurora gets its gradient)
  const swatch = v => {
    const t = T.find(x => x[0] === v) || T[0];
    const ring = t[3] === "aurora" ? "url(#g)" : t[3];
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7c5cff"/><stop offset=".55" stop-color="#ff5fa2"/><stop offset="1" stop-color="#ffb86b"/></linearGradient></defs>` +
      `<circle cx="10" cy="10" r="8" fill="${t[2]}" stroke="${ring}" stroke-width="3.5"/>${LIGHT.includes(t[0]) ? `<circle cx="10" cy="10" r="6.25" fill="none" stroke="#000" stroke-opacity=".12" stroke-width=".75"/>` : ""}</svg>`;
    return "data:image/svg+xml," + encodeURIComponent(svg);
  };
  const cur = document.documentElement.dataset.theme || "discord";   // the head script already checked the saved one
  $("themeBox").innerHTML = csel('id="theme" title="Colour theme"', T.map(x => [x[0], x[1]]), cur, { cls: "srv-dd theme-dd", icon: swatch, search: false });
  window.THEME_SW = { T, swatch };
  window.themePick = v => {   // same as choosing it in the dropdown
    const el = $("theme"), li = el && el.querySelector('li[data-v="' + v + '"]');
    if (!li) return;
    el.dataset.v = v; el.value = v;
    const lab = li.querySelector(".li-l"), sp = el.querySelector(".dd-btn span");
    if (lab) sp.innerHTML = lab.innerHTML; else sp.textContent = li.textContent;
    el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  };
  $("theme").addEventListener("change", e => {
    const root = document.documentElement;
    if (!REDUCED) { root.classList.add("theme-fade"); clearTimeout(themes.t); themes.t = setTimeout(() => root.classList.remove("theme-fade"), 450); }
    root.dataset.theme = e.target.value; root.classList.toggle("light", LIGHT.includes(e.target.value)); store.set("wuwa.theme", e.target.value);
    homeWelcomeSync();
  });
})();

// ---------- daily / weekly reset (04:00 server time; weekly on Monday)
(function resets() {
  const SRV = [["-5", "America"], ["1", "Europe"], ["8", "Asia"], ["8.1", "SEA"], ["8.2", "HMT"]];
  let saved = store.get("wuwa.server");
  if (!saved) {
    const off = -new Date().getTimezoneOffset() / 60;   // guess from this PC's time zone
    saved = off <= -3 ? "-5" : off <= 4 ? "1" : "8";
  }
  if (!SRV.some(x => x[0] === saved)) saved = "8";
  $("srvBox").innerHTML = csel('id="srv" title="Your game server (sets the reset times)"', SRV, saved, { cls: "srv-dd", lead: '<svg class="lead" width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3a14 14 0 0 1 0 18a14 14 0 0 1 0-18Z"/></svg>' });
  $("srv").addEventListener("change", e => { saved = e.target.value; store.set("wuwa.server", saved); tick(); if (pools.length) { renderBanners(); renderView(); } });
  const pad = n => String(n).padStart(2, "0");
  function tick() {
    srvHours = Math.trunc(parseFloat(saved));
    const off = srvHours * 36e5;
    const now = Date.now(), srv = new Date(now + off);          // "server wall clock" in UTC fields
    const day = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
    let daily = day > now ? day : day + 864e5;
    const dow = new Date(daily + off).getUTCDay();               // weekday of the next daily reset
    const weekly = daily + ((8 - dow) % 7) * 864e5;              // next Monday 04:00
    const d = Math.floor((daily - now) / 1000), w = Math.floor((weekly - now) / 1000);
    $("rDaily").textContent = `${pad(Math.floor(d / 3600))}h ${pad(Math.floor(d / 60) % 60)}m ${pad(d % 60)}s`;
    $("rWeekly").textContent = `${pad(Math.floor(w / 86400))}d ${pad(Math.floor(w / 3600) % 24)}h ${pad(Math.floor(w / 60) % 60)}m`;
    // endgame: the bar shows the soonest; the card lists all three
    const cd = ms => { const s = Math.max(0, Math.floor((ms - now) / 1000)); return `${pad(Math.floor(s / 86400))}d ${pad(Math.floor(s / 3600) % 24)}h ${pad(Math.floor(s / 60) % 60)}m`; };
    const when = ms => { const t = new Date(ms + off); return `${["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][t.getUTCDay()]}, ${MON[t.getUTCMonth()]} ${t.getUTCDate()}, ${pad(t.getUTCHours())}:${pad(t.getUTCMinutes())}`; };
    const EG = egList(now), soon = EG.filter(x => x.at).sort((a, b) => a.at - b.at)[0];
    if ($("egPop") && !$("egPop").dataset.built) try {   // qi is defined further down: build on the first tick after it is
      $("egPop").innerHTML = `<div class="eg-head">Endgame resets${qi("In your server's time (pick it at the left).\n\nTower of Adversity: the Hazard Zone resets every 28 days. The Stable and Experimental Zones don't reset.\n\nWhimpering Wastes: resets every 28 days, two weeks after the Tower.\n\nEndstate Matrix: each phase lasts one game version. It opens a week after the version starts and ends when the version does, from the official banner dates. Its times are the same moment on every server (04:00 on the Asia server), so on other servers it isn't at 04:00.")}</div>`
        + EG.map((x, i) => `<div class="eg-row"><svg class="eg-ico" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${EG_ICO[i]}</svg>
          <span class="eg-n"><b>${x.n}</b><small id="egS${i}"></small></span><span class="eg-t"><b id="egT${i}"></b><small id="egD${i}"></small></span></div>`).join("");
      $("egPop").dataset.built = "1";
    } catch (e) { }
    EG.forEach((x, i) => {
      if (!$("egT" + i)) return;
      $("egS" + i).textContent = x.sub;
      $("egT" + i).textContent = x.at ? cd(x.at) : "-";
      $("egD" + i).textContent = x.at ? x.verb + " " + when(x.at) : "";
    });
    if ($("egNext")) { $("egLbl").textContent = soon ? soon.s : "Endgame"; $("egNext").textContent = soon ? cd(soon.at) : "--"; }
  }
  tick(); setInterval(tick, 1000);
})();

// number fields: the mouse wheel scrolls the page and never changes the value (a focused field would step it)
document.addEventListener("wheel", e => { const t = e.target; if (t && t.tagName === "INPUT" && t.type === "number" && document.activeElement === t) t.blur(); }, { passive: true });

// ---------- state
const state = {
  pool: null, luck: 5,
  recentQ: { 4: false, 5: true }, recentPage: 0, recentPer: 40,
  histPool: "", histQ: { 5: true, 4: true, 3: false }, histSearch: "", histPage: 0, histPer: 10,
};
// star filters, rows per page and the history banner are remembered between visits
const FILTERS = (() => { try { return JSON.parse(store.get("wuwa.filters") || "{}") || {}; } catch (e) { return {}; } })();
["recentQ", "recentPer", "histQ", "histPer", "histPool"].forEach(k => { if (FILTERS[k] != null && typeof FILTERS[k] === typeof state[k]) state[k] = FILTERS[k]; });
function saveFilters() {
  ["recentQ", "recentPer", "histQ", "histPer"].forEach(k => FILTERS[k] = state[k]);
  store.set("wuwa.filters", JSON.stringify(FILTERS));
}
const cur = () => pools.find(p => p.type === state.pool);

// ---------- custom dropdown
function dropdown(el, items, value, onChange, opts = {}) {
  if (opts.up) el.classList.add("up");
  const label = () => (items.find(i => String(i.v) === String(value)) || items[0] || { l: "" }).l;
  el.innerHTML = `<button class="dd-btn" type="button"><span>${esc(label())}</span>${ICON.down}</button>
    <ul class="dd-menu">${items.map(i => `<li data-v="${esc(i.v)}" class="${String(i.v) === String(value) ? "sel" : ""}">${esc(i.l)}</li>`).join("")}</ul>`;
  el.querySelector(".dd-btn").onclick = e => {
    e.stopPropagation();
    const was = el.classList.contains("open");
    document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open"));
    if (!was) el.classList.add("open");
  };
  el.querySelectorAll("li").forEach(li => li.onclick = e => {
    e.stopPropagation();
    el.classList.remove("open");
    value = li.dataset.v;
    el.querySelector(".dd-btn span").textContent = li.textContent;
    el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
    onChange(value);
  });
}
// ---------- custom select (used everywhere instead of the native select element)
// csel(attrs, [[value, label], ...], value): fires a bubbling "change" event with el.value set
function csel(attrs, options, val, opts = {}) {
  const cur = options.find(o => String(o[0]) === String(val)) || options[0] || ["", ""];
  const find = (options.length > 12 && opts.search !== false) || opts.search ? `<li class="find"><input class="inp" type="text" placeholder="Search..." autocomplete="off"></li><li class="none hide">No matches</li>` : "";
  // opts.icon(value) -> picture shown before the label (e.g. Sonata set icons); opts.lead: a fixed icon at the start of the button
  const lab = (v, l) => { if (!opts.icon) return esc(l); const s = opts.icon(v); return `<span class="li-l">${s ? `<img src="${esc(s)}" alt="">` : ""}${esc(l)}</span>`; };
  return `<div class="dd cs ${opts.cls || ""}" ${attrs} data-v="${esc(cur[0])}"><button class="dd-btn" type="button">${opts.lead || ""}${opts.icon ? lab(cur[0], cur[1]) : `<span>${esc(cur[1])}</span>`}${ICON.down}</button>` +
    `<ul class="dd-menu">${find}${options.map(([v, l]) => `<li data-v="${esc(v)}" class="${String(v) === String(cur[0]) ? "sel" : ""}${opts.rec && opts.rec[v] ? " is-rec" : ""}">${lab(v, l)}${opts.rec && opts.rec[v] ? `<em class="rec">${esc(opts.rec[v])}</em>` : ""}</li>`).join("")}</ul></div>`;
}
function cselOpen(el) {
  document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open"));
  const btn = el.querySelector(".dd-btn"), menu = el.querySelector(".dd-menu"), r = btn.getBoundingClientRect();
  el.classList.toggle("up", r.bottom + Math.min(300, menu.scrollHeight) + 12 > innerHeight && r.top > 320);
  el.classList.toggle("rt", r.left + menu.offsetWidth > document.documentElement.clientWidth - 8);   // no room on the right: open leftwards
  el.classList.add("open");
  menu.querySelectorAll("li").forEach(li => li.classList.remove("hide", "act"));
  menu.querySelectorAll("li.none").forEach(li => li.classList.add("hide"));
  const s = menu.querySelector("li.sel");
  if (s) menu.scrollTop = s.offsetTop - menu.clientHeight / 2 + s.offsetHeight / 2;
  const f = menu.querySelector(".find .inp");
  if (f) { f.value = ""; setTimeout(() => f.focus(), 0); }
}
function cselPick(li) {
  const el = li.closest(".cs");
  el.classList.remove("open");
  el.dataset.v = li.dataset.v; el.value = li.dataset.v;
  const sp = el.querySelector(".dd-btn span"), lab = li.querySelector(".li-l");
  if (lab) sp.innerHTML = lab.innerHTML; else sp.textContent = li.textContent;
  el.querySelectorAll("li").forEach(x => x.classList.toggle("sel", x === li));
  el.querySelector(".dd-btn").focus();
  el.dispatchEvent(new Event("change", { bubbles: true }));
}
document.addEventListener("click", e => {
  const btn = e.target.closest(".cs > .dd-btn");
  if (btn) {
    e.stopPropagation();
    const el = btn.parentElement;
    if (el.classList.contains("open")) el.classList.remove("open"); else cselOpen(el);
    return;
  }
  const li = e.target.closest(".cs li[data-v]");
  if (li) { e.stopPropagation(); cselPick(li); return; }
  if (e.target.closest(".cs .dd-menu")) e.stopPropagation();   // clicks on the search box / gaps keep it open
}, true);
document.addEventListener("input", e => {
  if (!e.target.closest || !e.target.closest(".cs .find")) return;
  e.stopPropagation();
  const q = e.target.value.trim().toLowerCase(), menu = e.target.closest(".dd-menu");
  let first = true;
  menu.querySelectorAll("li[data-v]").forEach(li => {
    const show = !q || li.textContent.toLowerCase().includes(q);
    li.classList.toggle("hide", !show);
    li.classList.toggle("act", show && first && !!q);
    if (show) first = false;
  });
  const none = menu.querySelector("li.none");
  if (none) none.classList.toggle("hide", !first);   // nothing left to show
}, true);
// keyboard: arrows move, Enter picks, Escape closes (the shared Escape handler closes .dd.open)
document.addEventListener("keydown", e => {
  const el = e.target.closest && e.target.closest(".cs");
  if (!el) return;
  const open = el.classList.contains("open");
  if (!open && (e.key === "ArrowDown" || e.key === "ArrowUp") && e.target.classList.contains("dd-btn")) { e.preventDefault(); cselOpen(el); return; }
  if (!open) return;
  const items = [...el.querySelectorAll("li[data-v]:not(.hide)")];
  let i = items.findIndex(li => li.classList.contains("act"));
  if (i < 0) i = items.findIndex(li => li.classList.contains("sel"));
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault();
    i = Math.max(0, Math.min(items.length - 1, i + (e.key === "ArrowDown" ? 1 : -1)));
    items.forEach((li, k) => li.classList.toggle("act", k === i));
    if (items[i]) items[i].scrollIntoView({ block: "nearest" });
  } else if (e.key === "Enter") {
    e.preventDefault();
    if (items[i]) cselPick(items[i]);
  } else if (e.key === "Tab") el.classList.remove("open");
});

// ---------- tooltips (replaces the browser's title tooltips)
(function tooltips() {
  const tip = document.createElement("div");
  tip.id = "tip";
  document.body.appendChild(tip);
  let cur = null;
  const hide = () => { tip.classList.remove("on"); cur = null; };
  const show = el => {
    cur = el;
    if (!el || !(el.dataset.tip || el.dataset.tiph || el.dataset.hc) || el.closest(".dd.open")) { tip.classList.remove("on"); return; }
    const rich = (el.dataset.hc && hcHtml(el.dataset.hc)) || el.dataset.tiph || "";
    if (rich) tip.innerHTML = rich; else if (el.dataset.tip) tip.textContent = el.dataset.tip; else { tip.classList.remove("on"); return; }
    tip.classList.toggle("rich", !!rich);
    tip.classList.toggle("hc", /^<div class="hc-top/.test(rich));
    const r = el.getBoundingClientRect(), t = tip.getBoundingClientRect();
    let y = r.top - t.height - 8;
    if (y < 4) y = r.bottom + 8;
    let x = Math.max(4, Math.min(innerWidth - t.width - 4, r.left + r.width / 2 - t.width / 2));
    // a rich card goes beside what you point at when there's room, so it never covers it or slides under the top bar
    if (rich && r.right + t.width + 14 < innerWidth) { x = r.right + 10; y = Math.max(70, Math.min(innerHeight - t.height - 8, r.top + r.height / 2 - t.height / 2)); }
    tip.style.left = x + "px"; tip.style.top = y + "px";
    tip.classList.add("on");
  };
  document.addEventListener("mouseover", e => {
    let el = e.target.closest && e.target.closest("[title],[data-tip],[data-tiph],[data-hc]");
    // a resonator or weapon picture anywhere gets its hover card (not big art, menus, echo slots or cards that have their own)
    // (the picture itself, or a small frame around one picture)
    const t0 = e.target, t = t0 && (t0.tagName === "IMG" ? t0 : t0.querySelector && t0.children.length <= 3 && t0.offsetWidth <= 120 ? t0.querySelector(":scope > img") : null);
    if (t && !t.dataset.hc && t.width <= 120 && !t.closest("#tip, .dd, [data-tiph], [data-nohc], .bd-slot, .modal")) {
      const h = hcFromSrc(t.getAttribute("src")); if (h) { t.dataset.hc = h; el = t; }
    } else if (t && t.dataset.hc) el = t;
    if (el && el.hasAttribute("title")) { el.dataset.tip = el.getAttribute("title"); el.removeAttribute("title"); }
    if (el !== cur) show(el);
  });
  // "?" icons also open on tap (phones have no hover) and on keyboard focus
  document.addEventListener("click", e => { const q = e.target.closest && e.target.closest(".qi"); if (q) { e.preventDefault(); show(q); } });
  document.addEventListener("focusin", e => { if (e.target.classList && e.target.classList.contains("qi")) show(e.target); });
  document.addEventListener("focusout", e => { if (e.target === cur) hide(); });
  document.addEventListener("mouseleave", hide);
  window.addEventListener("hashchange", hide);   // switching pages removes the element under it
  document.addEventListener("mousedown", hide, true);
  window.addEventListener("scroll", hide, true);
})();
document.addEventListener("click", () => document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open")));
document.addEventListener("keydown", e => { if (e.key === "Escape") document.querySelectorAll(".dd.open").forEach(d => d.classList.remove("open")); });

function pager(el, total, page, per, perOptions, onPage, onPer, label = "Rows per page") {
  const pages = Math.max(1, Math.ceil(total / per));
  const from = total ? page * per + 1 : 0, to = Math.min(total, (page + 1) * per);
  el.innerHTML = `
    <div class="left">${label} <div class="dd"></div></div>
    <div class="right">
      <span class="info">${from}-${to} <span>of</span> ${fmt(total)}</span>
      <button class="pbtn" data-p="0" ${page === 0 ? "disabled" : ""} title="First">${ICON.first}</button>
      <button class="pbtn" data-p="${page - 1}" ${page === 0 ? "disabled" : ""} title="Previous">${ICON.prev}</button>
      <button class="pbtn" data-p="${page + 1}" ${page >= pages - 1 ? "disabled" : ""} title="Next">${ICON.next}</button>
      <button class="pbtn" data-p="${pages - 1}" ${page >= pages - 1 ? "disabled" : ""} title="Last">${ICON.last}</button>
    </div>`;
  dropdown(el.querySelector(".dd"), perOptions.map(n => ({ v: n, l: String(n) })), per, v => onPer(+v), { up: true });
  el.querySelectorAll(".pbtn").forEach(b => b.onclick = () => onPage(+b.dataset.p));
}

// ---------- banner cards
// art for banners without a featured unit (permanent / beginner)
const PITY_CAP = { 5: 50, 7: 1 };   // Novice Convene: 50, Giveback (selector): 1, everything else: 80
// Astrites a banner's pulls are worth: the Giveback Event Convene runs on a free voucher, so it counts as nothing
const FREE_POOLS = [7];
const astOf = p => FREE_POOLS.includes(p.type) ? 0 : p.total * 160;
const allAst = () => pools.reduce((a, p) => a + astOf(p), 0);
const DEFAULT_ART = { 3: "Encore", 4: "Lustrous Razor", 5: "Jianxin", 6: "Calcharo" };
function bannerInfo(type) { const b = (DATA && DATA.banners) || {}; return b[type] || b[String(type)] || null; }
function timeLeft(end, official) {
  if (!end || end > "2100") return "";
  const ms = (official ? srvToMs(end) : Date.parse(end.replace(" ", "T") + "+08:00")) - Date.now();
  if (!(ms > 0)) return "";
  const d = Math.floor(ms / 864e5), h = Math.floor(ms / 36e5) % 24;
  return d > 0 ? `${d}d ${h}h left` : `${h}h left`;
}
function updateMore() {
  const b = $("banners");
  $("more").classList.toggle("hide", b.scrollTop + b.clientHeight >= b.scrollHeight - 4);
}
$("banners").addEventListener("scroll", updateMore);
window.addEventListener("resize", updateMore);
// the banner card's hover card: who's featured, with their faces, element and whether you have them yet
function bannerTip(name, feat, left, isWpn) {
  let H = null; try { H = isWpn ? null : resHaveAll(); } catch (e) { }
  const rows = feat.map(n => {
    const pic = ICONS[n] || resPic(n), el = isWpn ? "" : elOf(n), ei = el && typeIcon(el);
    const h = H ? H(n) : -2;
    const own = h >= 0 ? `<span class="bt-own">S${h}</span>` : h === -1 ? `<span class="bt-own no">Not owned</span>` : "";
    return `<div class="bt-row"><span class="bt-pic">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
      <span class="bt-nm"><b>${esc(n)}</b>${el ? `<small>${ei ? `<img src="${esc(ei)}" alt="">` : ""}${esc(el)}</small>` : ""}</span>${own}</div>`;
  }).join("");
  return `<div class="bt-h"><b>${esc(name)}</b>${left ? `<span>${esc(left)}</span>` : ""}</div>${rows ? `<div class="bt-list">${rows}</div>` : ""}`;
}
// banner cards with several featured units: which one is showing, per banner type, and the slow rotation
const bnSlide = {};
function bnSet(card, i) {
  const imgs = card.querySelectorAll(".art.sl"), n = imgs.length;
  if (n < 2) return;
  const old = imgs.length ? [...imgs].findIndex(im => im.classList.contains("cur")) : -1;
  i = ((i % n) + n) % n;
  if (old === i) return;
  imgs.forEach((im, k) => { im.classList.toggle("was", k === old); im.classList.toggle("cur", k === i); });
  card.querySelectorAll(".bdots i").forEach((el, k) => el.classList.toggle("cur", k === i));
  card.querySelectorAll(".bwn span").forEach((el, k) => el.classList.toggle("cur", k === i));
}
// a card and the cards linked to it (data-g): the featured resonators and their signature weapons show the same pair
function bnShow(card, i) {
  const g = card.dataset.g;
  bnSlide[g] = i;
  document.querySelectorAll("#banners .bcard").forEach(c => { if (c.dataset.g === g) bnSet(c, i); });
}
if (!REDUCED) setInterval(() => {
  if (document.hidden) return;
  // every 5s; hovering any card of a linked pair holds both
  const cards = [...document.querySelectorAll("#banners .bcard")].filter(c => c.querySelector(".art.sl"));
  const held = new Set(cards.filter(c => c.matches(":hover")).map(c => c.dataset.g));
  new Set(cards.map(c => c.dataset.g)).forEach(g => {
    if (held.has(g)) return;
    bnShow(cards.find(c => c.dataset.g === g), (bnSlide[g] || 0) + 1);
  });
}, 5000);
function renderBanners() {
  const scroll = $("banners").scrollTop, mB = snapMotion($("banners"));
  // the featured resonators shown on the Featured Resonator card, so its weapon card can follow the same order
  const lv1 = liveBanners(1), leadFeat = lv1.length ? uniqNames(lv1.flatMap(b => arr(b.five))).filter(n => ART[n]).slice(0, 4) : [];
  $("banners").innerHTML = pools.map(p => {
    // featured units running right now: official notices first, wuwatracker's list as a fallback
    const bn = bannerInfo(p.type), live = liveBanners(p.type);
    const feat = live.length ? uniqNames(live.flatMap(b => arr(b.five))) : bn && bn.featured ? [bn.featured] : [];
    const end = live.length ? live.map(b => b.end).sort()[0] : bn && bn.end;
    const isWpn = (OFFICIAL_POOL[p.type] || [])[0] === "weapon";
    const slides = feat.filter(n => ART[n]).slice(0, 4);   // several featured units take turns, one at a time
    let g = String(p.type);
    if (p.type === 1 && leadFeat.length > 1) g = "feat";
    if (isWpn && slides.length > 1 && slides.length === leadFeat.length) {
      const pos = w => leadFeat.findIndex(r => ownWeapon(r) && nameKey(ownWeapon(r)) === nameKey(w));
      if (slides.every(w => pos(w) >= 0)) { slides.sort((a, b) => pos(a) - pos(b)); g = "feat"; }
    }
    let arts = slides.slice(0, 1).map(n => ART[n]);
    if (!arts.length && ART[DEFAULT_ART[p.type]]) arts = [ART[DEFAULT_ART[p.type]]];
    if (!arts.length) {
      const lastArt = [...p.fives].reverse().find(r => ART[r.n]) || [...p.fours].reverse().find(r => ART[r.n]);
      if (lastArt) arts = [ART[lastArt.n]];
    }
    const left = end ? timeLeft(end, live.length > 0) : "";
    const cap = PITY_CAP[p.type] || 80;
    const multi = slides.length > 1, cur = multi ? (bnSlide[g] || 0) % slides.length : 0;
    const art = multi
      ? slides.map((n, i) => `<img class="art sl${/weapon-/.test(ART[n]) ? " wp" : ""}${i === cur ? " cur" : ""}" src="${esc(ART[n])}" alt="" loading="lazy">`).join("")
      : arts.map(src => `<img class="art ${/weapon-/.test(src) ? "wp" : ""}" src="${esc(src)}" alt="" loading="lazy">`).join("");
    const who = multi ? `<div class="bwho" aria-hidden="true"><span class="bdots">${slides.map((n, i) => `<i data-i="${i}" class="${i === cur ? "cur" : ""}"></i>`).join("")}</span>
      <span class="bwn">${slides.map((n, i) => `<span class="${i === cur ? "cur" : ""}">${esc(n)}</span>`).join("")}</span></div>` : "";
    const tip = bannerTip(p.name, feat, left, isWpn) + pityTip(p.p5, cap);
    return `<button class="bcard ${p.type === state.pool ? "on" : ""}" data-t="${p.type}" data-g="${g}" data-tiph="${esc(tip)}" aria-label="${esc([p.name, feat.join(", "), left].filter(Boolean).join(", "))}">
      <div class="pity">
        <div class="g"><div class="big">${p.p5}/${cap}</div><div class="lbl">5${STAR} Pity</div>${pityBar(p.p5, cap)}</div>
        <div class="p"${p.type === 7 ? ' style="visibility:hidden" aria-hidden="true"' : ""}><div class="big">${p.p4}/10</div><div class="lbl">4${STAR} Pity</div></div>
      </div>
      <div class="bfoot"><div class="bname">${esc(p.name)}</div>${who}${left ? `<div class="bleft">${left}</div>` : ""}</div>
      ${art}
    </button>`;
  }).join("") || `<div class="panel empty">No pulls found.</div>`;
  $("banners").innerHTML = `<div class="list">${$("banners").innerHTML}</div>`;
  $("banners").scrollTop = scroll;
  $("banners").querySelectorAll(".bdots i").forEach(d => d.onclick = e => {
    e.stopPropagation(); bnShow(d.closest(".bcard"), +d.dataset.i);
  });
  $("banners").querySelectorAll(".bcard").forEach(b => b.onclick = () => {
    state.pool = +b.dataset.t; state.recentPage = 0;
    state.histPool = String(state.pool); state.histPage = 0;
    renderAll();
    popIn($("recent").querySelectorAll(".cell"));
  });
  playMotion($("banners"), mB);
  requestAnimationFrame(updateMore);
}

// ---------- overview + luck
function meter(label, value, pct, cap, capMuted, cls) {
  return `<div class="meter ${cls || ""}">
    <div class="top"><span>${label}</span><b>${value}</b></div>
    <div class="track"><i style="width:${Math.max(0, Math.min(100, pct))}%"></i></div>
    ${cap ? `<div class="cap ${capMuted ? "muted" : ""}">${cap}</div>` : ""}
  </div>`;
}
function renderPanels() {
  const p = cur(); if (!p) return;
  const mO = snapMotion($("overview")), mL = snapMotion($("luck"));
  $("ovTitle").textContent = p.name;
  $("overview").innerHTML = `
    <div class="kv"><span>Total Pulls</span><b>${fmt(p.total)}</b></div>
    <div class="kv"><span>Total Astrites</span><b>${FREE_POOLS.includes(p.type) ? "Free" : fmt(astOf(p))}</b></div>
    <div class="kv g"><span>5${STAR} Pulls</span><b>${p.fives.length}</b></div>
    <div class="kv p"><span>4${STAR} Pulls</span><b>${p.fours.length}</b></div>
    <div class="ov-foot">Next 5${STAR} <b>${p.type === FEATURED_RES ? (p.guaranteed ? "Guaranteed" : "50/50") : "-"}</b></div>`;

  const q = state.luck;
  $("luckTitle").innerHTML = `${q}&#10022; Luck Rating`;
  $("luckPrev").innerHTML = ICON.prev; $("luckNext").innerHTML = ICON.next;
  $("luckPrev").disabled = q === 5; $("luckNext").disabled = q === 4;
  let html;
  if (q === 5) {
    const pities = pk(p.fives).map(f => f.pity);
    const avg = p.avg;
    const rate = p.total ? p.fives.length / p.total * 100 : 0;
    html = meter(p.type === FEATURED_RES ? "Average Featured Pity" : "Average 5" + STAR + " Pity", avg == null ? "???" : avg.toFixed(2),
      avg == null ? 0 : (1 - (avg - 1) / 79) * 100,
      pities.length ? `Best ${Math.min(...pities)} \u00b7 Worst ${Math.max(...pities)}` : "Pull more to unlock");
    html += meter("Pull Ratio", p.fives.length ? rate.toFixed(2) + "%" : "???", rate / 2.5 * 100,
      p.fives.length ? `${p.fives.length} in ${fmt(p.total)} pulls` : "Pull more to unlock");
    if (p.type === FEATURED_RES) {
      const n = p.won + p.lost, wr = n ? p.won / n * 100 : 0;
      html += meter("50/50 Wins", n ? wr.toFixed(1) + "%" : "???", wr, n ? `${p.won} won \u00b7 ${p.lost} lost` : "Pull more to unlock");
    } else {
      html += meter("5" + STAR + " Pulled", String(p.fives.length), Math.min(100, p.fives.length * 10),
        p.type === 7 ? "Every pull is a 5" + STAR + " of your choice" : `${(PITY_CAP[p.type] || 80) - p.p5} pulls until hard pity`, true);
    }
    const lp = poolLuck(p);
    if (lp != null) {
      const c = wantedFives(p), what = p.type === FEATURED_RES ? "featured 5" + STAR : "5" + STAR;
      html += meter(`Luckier than${qi(`Out of every player who made the same ${fmt(p.total)} pulls on this banner, the share who got fewer ${what}s than your ${c} (a tie counts as half).

Worked out exactly from the official odds: 0.8% a pull, 1.8% on average with soft pity, a 5${STAR} by pull 80${p.type === FEATURED_RES ? ", and a 50/50 with the guarantee after a loss" : ""}.`)}`,
        Math.round(lp * 100) + "%", lp * 100, `of players ${DOT} <b>${luckWord(lp)}</b>`);
    }
  } else {
    const pities = pk(p.fours).map(f => f.pity);
    const avg4 = pities.length ? pities.reduce((a, b) => a + b, 0) / pities.length : null;
    const rate4 = p.total ? p.fours.length / p.total * 100 : 0;
    const chars = p.fours.filter(f => /resonator/i.test(f.k)).length;
    html = meter("Average 4" + STAR + " Pity", avg4 == null ? "???" : avg4.toFixed(2), avg4 == null ? 0 : (1 - (avg4 - 1) / 9) * 100,
      pities.length ? `Best ${Math.min(...pities)} \u00b7 Worst ${Math.max(...pities)}` : "Pull more to unlock", false, "p");
    html += meter("Pull Ratio", p.fours.length ? rate4.toFixed(2) + "%" : "???", rate4 / 15 * 100,
      p.fours.length ? `${p.fours.length} in ${fmt(p.total)} pulls` : "Pull more to unlock", false, "p");
    html += meter("Resonators", p.fours.length ? (chars / p.fours.length * 100).toFixed(1) + "%" : "???", p.fours.length ? chars / p.fours.length * 100 : 0,
      p.fours.length ? `${chars} resonators \u00b7 ${p.fours.length - chars} weapons` : "Pull more to unlock", false, "p");
  }
  $("luck").innerHTML = html;
  playMotion($("overview"), mO); playMotion($("luck"), mL);
}
$("luckPrev").onclick = () => { state.luck = 5; renderPanels(); };
$("luckNext").onclick = () => { state.luck = 4; renderPanels(); };

// ---------- recent convenes
function renderRecent() {
  const p = cur(); if (!p) return;
  const list = p.rows.filter(r => state.recentQ[r.q]).reverse();
  const pages = Math.max(1, Math.ceil(list.length / state.recentPer));
  state.recentPage = Math.min(state.recentPage, pages - 1);
  const slice = list.slice(state.recentPage * state.recentPer, (state.recentPage + 1) * state.recentPer);
  $("recent").innerHTML = slice.map(r => `
    <div class="cell q${r.q}">
      ${avatar(r.n, r.q, { pity: r.pity, spark: r.status === "won",
        title: `${r.n}\n${r.t}\n${pityLbl(r)}${r.status === "lost" ? " \u00b7 lost 50/50" : r.status === "won" ? " \u00b7 won 50/50" : r.status === "guar" ? " \u00b7 guaranteed" : ""}` })}
    </div>`).join("") || `<div class="empty">(no records to show)</div>`;
  pager($("recentPager"), list.length, state.recentPage, state.recentPer, [20, 40, 80],
    pg => { state.recentPage = pg; renderRecent(); }, per => { state.recentPer = per; state.recentPage = 0; saveFilters(); renderRecent(); }, "Items per page");
}
$("recentPills").querySelectorAll(".pill").forEach(b => b.onclick = () => {
  const q = +b.dataset.q; state.recentQ[q] = !state.recentQ[q];
  if (!state.recentQ[4] && !state.recentQ[5]) state.recentQ[q] = true;
  $("recentPills").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", !!state.recentQ[+x.dataset.q]));
  state.recentPage = 0; saveFilters(); renderRecent();
});

// ---------- history
function renderHistPool() {
  dropdown($("histPool"), [{ v: "", l: "All banners" }, ...pools.map(p => ({ v: String(p.type), l: p.name }))], state.histPool,
    v => { state.histPool = v; state.histPage = 0; FILTERS.histPool = v; saveFilters(); renderHist(); });
}
const TAG = { won: "Won 50/50", lost: "Lost 50/50", guar: "Guaranteed" };
function renderHist() {
  const q = state.histSearch.toLowerCase();
  const list = allRows.filter(r => (!state.histPool || String(r.type) === state.histPool) && state.histQ[r.q] &&
    (!q || String(r.n).toLowerCase().includes(q) || String(r.pool).toLowerCase().includes(q)));
  const pages = Math.max(1, Math.ceil(list.length / state.histPer));
  state.histPage = Math.min(state.histPage, pages - 1);
  const slice = list.slice(state.histPage * state.histPer, (state.histPage + 1) * state.histPer);
  $("histRows").innerHTML = slice.map(r => `
    <tr class="q${r.q}">
      <td class="no">${fmt(r.no)}</td>
      <td class="name"><div class="c">${r.q >= 4 ? avatar(r.n, r.q, { cls: "sm" }) : `<span class="dot"></span>`}<span>${esc(r.n)}</span>${TAG[r.status] ? `<span class="tag ${r.status}">${TAG[r.status]}</span>` : ""}</div></td>
      <td class="muted">${esc(r.pool)}</td>
      <td class="num ${r.q >= 4 && r.pity != null ? "t-" + tier(r.pity, r.q) : "muted"}"${r.q >= 4 && r.pity == null ? ` title="${pityLbl(r)}"` : ""}>${r.q >= 4 ? (r.pity == null ? "?" : r.pity) : ""}</td>
      <td class="muted">${esc(r.t)}</td>
    </tr>`).join("") || `<tr><td colspan="5" class="empty">No results.</td></tr>`;
  pager($("histPager"), list.length, state.histPage, state.histPer, [10, 25, 50, 100],
    pg => { state.histPage = pg; renderHist(); }, per => { state.histPer = per; state.histPage = 0; saveFilters(); renderHist(); });
}
$("histPills").querySelectorAll(".pill").forEach(b => b.onclick = () => {
  const q = +b.dataset.q; state.histQ[q] = !state.histQ[q];
  b.classList.toggle("on", state.histQ[q]); state.histPage = 0; saveFilters(); renderHist();
});
$("histPills").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", !!state.histQ[b.dataset.q]));
$("recentPills").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", !!state.recentQ[b.dataset.q]));

$("histSearch").addEventListener("input", e => { state.histSearch = e.target.value.trim(); state.histPage = 0; renderHist(); });

// ================================================================== pull planner
// 5-star odds per pull. Official (the in-game Convene rules, the same for every featured banner): 0.8% base, 1.8% on average
// counting the guarantee, a 5-star by pull 80. A flat 0.8% up to 80 would average only 1.69%, so the odds climb before 80;
// the game doesn't say how. This climb (+4% a pull from pull 68) is fitted to give the official 1.8% average (1.80%).
const BASE5 = 0.008, SOFT_START = 68, SOFT_STEP = 0.04, HARD5 = 80;
const rate5 = n => n >= HARD5 ? 1 : n < SOFT_START ? BASE5 : Math.min(1, BASE5 + SOFT_STEP * (n - SOFT_START + 1));
// P[N] = chance of having >= target featured copies after N more pulls
function planCurve(pity, guar, weapon, target, maxN) {
  const K = HARD5, idx = (k, g, c) => (c * 2 + g) * K + k;
  let d = new Float64Array(K * 2 * target);
  d[idx(pity, guar ? 1 : 0, 0)] = 1;
  let done = 0;
  const out = [0];
  for (let n = 1; n <= maxN; n++) {
    const nd = new Float64Array(d.length);
    for (let c = 0; c < target; c++) for (let g = 0; g < 2; g++) for (let k = 0; k < K; k++) {
      const m = d[idx(k, g, c)];
      if (!m) continue;
      const p = rate5(k + 1);
      if (p < 1) nd[idx(k + 1, g, c)] += m * (1 - p);
      const win = weapon || g ? p : p / 2;          // featured 5-star
      if (c + 1 >= target) done += m * win; else nd[idx(0, 0, c + 1)] += m * win;
      if (!weapon && !g) nd[idx(0, 1, c)] += m * p / 2;   // lost the 50/50 -> next one guaranteed
    }
    d = nd;
    out.push(Math.min(1, done));
  }
  return out;
}
// ---------- luck against other players: out of everyone who made the same n pulls (from the same pity), the share who got
// fewer than your c wanted 5-stars (the featured one on the Featured Resonator banner, any 5-star elsewhere); ties count half.
// Exact, from the same official odds as the Planner. null for banners with other rules (beginner and selector ones).
const _luck = {};
// pulls between 5-stars: their average and spread (from the official odds), for long runs where the exact sum gets slow
const luckMoments = () => luckMoments.v || (luckMoments.v = (() => { let sv = 1, mu = 0, m2 = 0; for (let p = 1; p <= HARD5; p++) { const r = rate5(p), pr = sv * r; mu += p * pr; m2 += p * p * pr; sv *= 1 - r; } return [mu, m2 - mu * mu]; })());
const normCdf = z => { const t = 1 / (1 + .3275911 * Math.abs(z) / Math.SQRT2), y = 1 - (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t - .284496736) * t + .254829592) * t * Math.exp(-z * z / 2); return z >= 0 ? (1 + y) / 2 : (1 - y) / 2; };
function luckPct(n, c, weapon, pity0 = 0, guar0 = false, fast = false) {
  if (!(n > 0)) return null;
  if (fast && n > 1000) {   // past 500 pulls the count of 5-stars is as good as a bell curve: same answer, instantly
    const [mu, v5] = luckMoments(), m = weapon ? mu : 1.5 * mu, v = weapon ? v5 : 1.5 * v5 + .25 * mu * mu;
    const N = n + pity0 + (guar0 && !weapon ? .5 * mu : 0), E = N / m + (v - m * m) / (2 * m * m), sd = Math.sqrt(N * v / (m * m * m));
    return Math.max(0, Math.min(1, normCdf((c - E) / sd)));
  }
  const key = [n, c, weapon ? 1 : 0, pity0, guar0 ? 1 : 0].join(":");
  if (_luck[key] == null) {
    const A = c > 0 ? planCurve(pity0, guar0, weapon, c, n)[n] : 1, B = planCurve(pity0, guar0, weapon, c + 1, n)[n];
    _luck[key] = Math.max(0, Math.min(1, (1 - A) + .5 * (A - B)));
  }
  return _luck[key];
}
const LUCK_POOLS = [1, 2, 3, 4];
const wantedFives = p => p.type === FEATURED_RES ? p.fives.filter(f => f.status !== "lost").length : p.fives.length;
const poolLuck = p => p && LUCK_POOLS.includes(p.type) ? luckPct(p.total, wantedFives(p), p.type !== FEATURED_RES) : null;
const luckWord = v => v >= .9 ? "Blessed" : v >= .7 ? "Lucky" : v >= .4 ? "Average" : v >= .15 ? "Unlucky" : "Cursed";
const plan = Object.assign({ b: 1, ast: "", lun: "", tides: "", tidesW: "", daily: "", days: "", goal: 1, oscB: {}, subEnd: 0, renew: true, agUse: true }, JSON.parse(store.get("wuwa.plan") || "{}"));
plan.pity = 0; plan.guar = false; plan.mine = true;   // pity follows your history until you edit it
function planFromHistory() {
  const p = pools.find(x => x.type === plan.b);
  plan.pity = p ? p.p5 : 0; plan.guar = !!(p && p.guaranteed && plan.b === FEATURED_RES); plan.mine = true;
}
const goalLabel = (w, g) => w ? "R" + g : g === 1 ? "Featured 5" + STAR : "S" + (g - 1);
const tideKey = () => plan.b === 2 ? "tidesW" : "tides";   // Forging Tides (weapon) and Radiant Tides are separate
const num = (v, d = 0) => { const x = parseFloat(v); return isFinite(x) ? x : d; };
// ---------- redemption codes: the ones that work right now, and which of them this profile has used
const rcUsed = new Set(JSON.parse(store.get("wuwa.codes") || "[]"));
function rcList() {
  return [].concat((DATA && DATA.codes) || []).filter(x => x && x.c).map(x => ({ c: String(x.c), ast: +x.ast || 0,
    r: !Array.isArray(x.r) ? [] : x.r.length && !Array.isArray(x.r[0]) ? [x.r] : x.r }));
}
const rcUnclaimed = () => rcList().filter(x => !rcUsed.has(x.c)).reduce((a, x) => a + x.ast, 0);
const COPY_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>';
const TICK_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 6 9 17l-5-5"/></svg>';
function renderCodes() {
  const box = $("rcPanel"); if (!box) return;
  const L = rcList(), left = rcUnclaimed(), open = L.filter(x => !rcUsed.has(x.c)).length;
  const help = "Codes that work right now. Redeem them in the game: pause, Settings, Other Settings, Redemption Code. The rewards arrive in your mail, which deletes them after two weeks."
    + "\n\nMark the ones you've used. The Astrites from the rest count toward your pulls above. New codes (like the ones from livestreams) show up here once a day when the tracker runs.";
  const rew = x => x.r.map(([n, q]) => { const a = /^Astrite$/.test(n), p = a && DATA && DATA.items && DATA.items.ast; return `<span class="${a ? "rc-ast" : ""}">${p ? `<img class="it-in" src="${esc(p)}" alt="">` : ""}${esc(n)} <b>&times;${fmt(q)}</b></span>`; }).join("");
  const html = `<div class="panel-head"><h2 class="hq">Redemption codes${qi(help)}</h2>
      ${L.length ? `<span class="rc-sum${left ? "" : " done"}">${left ? `<b>${fmt(left)}</b> Astrites to claim` : open ? `${open} to redeem` : "All redeemed"}</span>` : ""}</div>
    ${L.length ? `<div class="rc-list">${L.map(x => { const used = rcUsed.has(x.c); return `<div class="rc-row${used ? " used" : ""}">
      <button type="button" class="rc-code" data-copy="${esc(x.c)}" aria-label="Copy ${esc(x.c)}"><span>${esc(x.c)}</span><i>${COPY_SVG}</i></button>
      <div class="rc-rew">${rew(x)}</div>
      <button type="button" class="sw" role="switch" aria-checked="${used}" data-code="${esc(x.c)}"><i></i><span>Used</span></button></div>`; }).join("")}</div>`
      : `<p class="note" style="margin:0">No codes are active right now. New ones usually come with the livestream before each version update.</p>`}`;
  if (box.innerHTML !== html) { const fresh = !box.dataset.on; box.innerHTML = html; box.dataset.on = "1"; if (fresh) popIn(box.querySelectorAll(".rc-row")); }
}
document.addEventListener("click", e => {
  const cp = e.target.closest("#rcPanel [data-copy]");
  if (cp) {
    const t = cp.dataset.copy, done = () => {
      cp.classList.add("ok"); cp.querySelector("i").innerHTML = TICK_SVG; cp.querySelector("span").textContent = "Copied";
      clearTimeout(cp._t); cp._t = setTimeout(() => { cp.classList.remove("ok"); cp.querySelector("i").innerHTML = COPY_SVG; cp.querySelector("span").textContent = t; }, 1400);
    };
    const fallback = () => { const a = document.createElement("textarea"); a.value = t; a.style.cssText = "position:fixed;opacity:0"; document.body.appendChild(a); a.select(); try { document.execCommand("copy"); } catch (x) { } a.remove(); done(); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(t).then(done, fallback); else fallback();
    return;
  }
  const sw = e.target.closest("#rcPanel [data-code]");
  if (sw) {
    const c = sw.dataset.code;
    if (rcUsed.has(c)) rcUsed.delete(c); else rcUsed.add(c);
    store.set("wuwa.codes", JSON.stringify([...rcUsed]));
    renderPlanner();
  }
});
// ---------- Next copies, ranked: every limited resonator you own, by how much more damage their next copy does, with the
// banner they're on, the pulls a copy takes from your featured pity and the guide's rating of the node
const resCopies = n => { const it = collItems().find(x => !x.weapon && nameKey(x.name) === nameKey(n)); return it ? it.count : 0; };
const resHave = n => ownedRes().has(nameKey(n)) ? Math.min(6, Math.max(1, resCopies(n)) - 1) : -1;   // S level, -1 = not yours
// limited 5-stars you own, short of S6, with damage numbers (copies of standard and 4-star ones can't be aimed for)
function resHaveAll() {
  const own = ownedRes(), cnt = {};
  collItems().forEach(x => { if (!x.weapon) cnt[nameKey(x.name)] = x.count; });
  return n => { const k = nameKey(n); return own.has(k) ? Math.min(6, Math.max(1, cnt[k] || 0) - 1) : -1; };
}
const cmpNames = (H = resHaveAll()) => Object.keys(KITS).filter(n => (simDps(n) || /support|heal/i.test(g8Role(n))) && !/^Rover/.test(n) && !STANDARD_5.includes(n) && !FOUR_STAR_RES.includes(n) && H(n) >= 0 && H(n) < 6).sort();
// where to get them: on a banner now, back on an announced one, or waiting for a rerun
function cmpWhere(n) {
  const k = nameKey(n), now = liveBanners(FEATURED_RES).find(b => arr(b.five).some(x => nameKey(x) === k));
  if (now) return { on: 1, t: "On now, until " + fmtSrv(now.end).replace(/, .*/, "") };
  const at = srvNow().slice(0, 16), up = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > at && b.item === "resonator" && arr(b.five).some(x => nameKey(x) === k)).sort((a, b) => String(a.start).localeCompare(String(b.start)))[0];
  return up ? { t: "Back from " + fmtSrv(up.start).replace(/, .*/, "") } : { t: "Not on now: waits for a rerun" };
}
// average pulls for c featured copies from your featured pity, and the chance with the pulls you have now
const _cmpP = {};
function cmpPulls(c) {
  const p1 = pools.find(p => p.type === FEATURED_RES), pity = p1 ? Math.min(HARD5 - 1, p1.p5) : 0, guar = !!(p1 && p1.guaranteed), key = [pity, guar, c].join(":");
  if (!_cmpP[key]) { const worst = (HARD5 - pity) + (guar ? 0 : HARD5) + (c - 1) * 2 * HARD5, P = planCurve(pity, guar, false, c, worst);
    let avg = 0; for (let n = 0; n < worst; n++) avg += 1 - P[n]; _cmpP[key] = { avg, worst, P }; }
  const R = _cmpP[key], have = pullsNow(1).n;
  return { avg: R.avg, chance: have >= R.worst ? 1 : R.P[have], have };
}
let _rkKey = "";
function renderCompare() {
  const box = $("cmpPanel"); if (!box || !DATA) return;
  const H = resHaveAll(), p1 = pools.find(p => p.type === FEATURED_RES);
  const key = JSON.stringify([collItems().filter(x => !x.weapon).map(x => x.name + ":" + x.count), p1 && p1.p5, p1 && p1.guaranteed, pullsNow(1).n, srvNow().slice(0, 13), !!(G8() && G8().chars)]);
  if (key === _rkKey && box.dataset.on) return;   // nothing it shows has changed
  _rkKey = key;
  const rows = cmpNames(H).map(n => { const h = H(n), role = g8Role(n);
    const sup = /support|heal/i.test(role), nd = chainNode(n, h);
    return { n, h, role, sup, g: sup ? null : simGain(n, h, h + 1), nd, kind: nd ? chainKind(nd[1]) : null, r: chainRate(n, h), where: cmpWhere(n) }; }).filter(x => x.sup || x.g != null);
  // a support's copy: what it does for the team, best rated first (team buffs before the rest when the rating is the same)
  const KIND_O = { "team-el": 0, team: 0, energy: 1, heal: 2, self: 3, other: 3 };
  const dd = rows.filter(x => !x.sup).sort((a, b) => b.g - a.g);
  const sp = rows.filter(x => x.sup).sort((a, b) => ((b.r && b.r[0]) || 0) - ((a.r && a.r[0]) || 0) || (KIND_O[(a.kind || ["other"])[0]] - KIND_O[(b.kind || ["other"])[0]]));
  const gMax = Math.max(.01, ...dd.map(x => x.g)), pl = cmpPulls(1);
  const kindTxt = k => !k ? "Not known yet" : k[0] === "team-el" ? `Team ${k[1]} DMG${k[2] ? " +" + k[2] : ""}` : k[0] === "team" ? "Buffs the team" : k[0] === "heal" ? "More healing" : k[0] === "energy" ? "More energy" : k[0] === "self" ? "Their own damage" : "Utility";
  const help = "Every limited 5" + STAR + " resonator you own, ranked by how much more damage their next copy does. The numbers come from a simulation of each one's rotation on one target (hover a % for the details), so they compare well between resonators as a %, not as raw damage."
    + "\n\nEvery copy costs the same: on average ~" + fmt(Math.round(pl.avg)) + " pulls from your featured pity, counting 50/50s. You can only pull for the ones on a banner now; the rest wait for a rerun."
    + "\n\nSupports are listed apart and judged by what their next copy does for the team (a team buff, more healing or energy, or only their own damage) and how the build guide rates it, not by their own damage."
    + "\n\nThese are version " + DPS_SIM_V + " numbers, copied once: they don't update by themselves.";
  const pic = n => { const p = ICONS[n] || resPic(n); return p ? `<img src="${esc(p)}" alt="">` : ""; };
  const stars = r => "&#9733;".repeat(r[0]) + "&#9734;".repeat(5 - r[0]);
  const row = (x, i) => `<div class="nx-row${x.where.on ? " on" : ""}${x.sup ? " sup" : ""}">
      <span class="nx-n">${x.sup ? "" : i + 1}</span><span class="pn-pic xs">${pic(x.n)}</span>
      <span class="nx-nm"><b>${esc(x.n)}</b><small>${x.nd ? `<span class="pn-node" data-tip="${esc("S" + (x.h + 1) + " " + x.nd[0] + ": " + x.nd[1])}">S${x.h} to S${x.h + 1}</span>` : "S" + x.h + " to S" + (x.h + 1)}${DOT}<span class="${x.where.on ? "t-good" : ""}">${esc(x.where.t)}</span></small></span>
      ${x.sup ? `<span class="nx-kind${x.kind && /^team/.test(x.kind[0]) ? " team" : ""}">${esc(kindTxt(x.kind))}</span>`
        : `<span class="nx-bar"><span class="track"><i style="width:${Math.max(2, x.g / gMax * 100)}%"></i></span></span>
      <b class="nx-g pn-node" data-tip="${esc(simTip(x.n, x.h, x.h + 1))}">${gainTxt(x.g)}</b>`}
      <span class="nx-rt">${x.r ? `<span class="pn-node cm-st" data-tip="${esc(x.r[1] + (x.r[2] ? ": " + x.r[2] : ""))}">${stars(x.r)}</span>` : ""}</span></div>`;
  const top = dd[0], nowB = dd.find(x => x.where.on);
  let sum = "";
  if (top && !top.where.on) sum = nowB ? `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), but ${esc(top.n)} isn't on a banner now. The best one on now is <b>${esc(nowB.n)} S${nowB.h + 1}</b>, #${dd.indexOf(nowB) + 1} with ${gainTxt(nowB.g)}.`
    : `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), but none of these is on a banner now.`;
  else if (top) sum = `<b>${esc(top.n)} S${top.h + 1}</b> does the most (${gainTxt(top.g)}), and they're on a banner now.`;
  const html = `<div class="panel-head"><h2 class="hq">Your next copies, ranked${qi(help)}</h2><span class="nx-each" data-tip="${esc(`From your featured pity, counting 50/50s. With the ${pl.have} pulls you have now: ${planPct(pl.chance)} chance of one.`)}">~${fmt(Math.round(pl.avg))} pulls a copy on average</span></div>
    ${rows.length ? `${sum ? `<p class="cm-sum nx-sum">${sum}</p>` : ""}<div class="nx-list">${dd.map(row).join("")}</div>
      ${sp.length ? `<h3 class="pn-h nx-h">Supports<small>what the copy does for the team</small></h3><div class="nx-list">${sp.map(row).join("")}</div>` : ""}`
      : `<p class="note" style="margin:0">None of your limited 5${STAR} resonators has damage numbers yet, or they're all at S6.</p>`}`;
  if (box.innerHTML === html) return;
  const fresh = !box.dataset.on, m = snapMotion(box);
  box.innerHTML = html; box.dataset.on = "1";
  if (fresh) popIn(box.querySelectorAll(".nx-row")); else playMotion(box, m);
}
const AG_TIDE = 8, AG_WAVEBAND = 360;   // Afterglow Coral store prices
// currency pictures on labels: <i class="it" data-ico="ast|lun|rt|ft|osc|ag">
function itemIcons(root) {
  const I = (DATA && DATA.items) || {};
  (root || document).querySelectorAll("i.it[data-ico]").forEach(i => {
    const p = I[i.dataset.ico] || "";
    if (i.dataset.on === p) return;
    i.dataset.on = p; i.innerHTML = p ? `<img src="${esc(p)}" alt="">` : ""; i.hidden = !p;
  });
}
const planPct = x => x >= 1 ? "100%" : x >= .9995 ? ">99.9%" : x > 0 && x < .001 ? "<0.1%" : (x * 100).toFixed(1) + "%";
// the planner's maths for the banner picked there (Home shows the same chance)
// when you'd pull after saving D days: the D-th daily reset (04:00 server time) from now; 0 days = now
function pullMoment(D) {
  const off = srvHours * 36e5, now = Date.now(), srv = new Date(now + off);
  let r = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
  if (r <= now) r += 864e5;
  return D > 0 ? r + (D - 1) * 864e5 : now;
}
// the most days you can save and still pull before a banner ends (the daily resets before its end)
const daysBefore = endB => endB ? Math.max(0, Math.floor((srvToMs(endB) - pullMoment(1)) / 864e5) + 1) : -1;
function planCalc() {
  const W = plan.b === 2;
  const live = liveBanners(plan.b), endB = live.length ? live.map(b => b.end).sort()[0] : "";
  const daysLeft = daysBefore(endB);
  const pity = Math.max(0, Math.min(HARD5 - 1, Math.floor(num(plan.pity)))), guar = !W && plan.guar, goal = Math.max(1, Math.min(W ? 5 : 7, plan.goal | 0));
  // Lunite Subscription: 90 Astrites a day for 30 days, plus 300 Lunite per purchase (traded 1:1 for Astrites)
  const D = Math.max(0, Math.floor(num(plan.days)));
  if (plan.subEnd && plan.renew) while (plan.subEnd <= Date.now()) plan.subEnd += 30 * 864e5;   // renewed when it ran out
  const subLeft = plan.subEnd ? Math.max(0, Math.ceil((plan.subEnd - Date.now()) / 864e5)) : 0;
  const renewals = plan.subEnd && plan.renew && D > subLeft ? Math.ceil((D - subLeft) / 30) : 0;
  const subAst = plan.subEnd ? 90 * (plan.renew ? D : Math.min(D, subLeft)) + 300 * renewals : 0;
  const codeAst = rcUnclaimed();   // codes not redeemed yet
  const ast = Math.max(0, num(plan.ast)) + Math.max(0, num(plan.lun)) + Math.max(0, num(plan.daily)) * D + subAst + codeAst;
  const fromAst = Math.floor(ast / 160), base = Math.max(0, Math.floor(num(plan[tideKey()]))) + fromAst;
  // Oscillated Coral: 70 per Tide, 7 per version (the limit resets with each version update);
  // every pull earns some back (15 per 3-star weapon), so count what the pulls themselves pay for too
  const pullsAll = pools.reduce((a, p) => a + p.total, 0), threes = allRows.filter(r => r.q === 3).length;
  const oscPer = 15 * (pullsAll > 100 ? threes / pullsAll : .86);
  const at = pullMoment(D), endMs = endB ? srvToMs(endB) : 0;   // a version update between now and then restocks the store
  const resets = endMs && at > endMs ? 1 + Math.floor((at - endMs) / (42 * 864e5)) : 0;
  const oscCap = Math.max(0, 7 - (plan.oscB[plan.b] || 0)) + 7 * resets;
  const oscHave = invOsc() || 0;
  // Afterglow Coral: 8 per Tide in its store, no limit. Pulls earn it back too (4-star and 5-star drops, lost 50/50s),
  // at the rate your own history shows. Off when you're saving it for a Waveband.
  const agUse = plan.agUse !== false, agHave = agUse ? invAg() || 0 : 0;
  const agPer = !agUse ? 0 : pullsAll > 100 ? coralEarned().ag / pullsAll : .8;
  let fromOsc = 0, fromAg = 0;
  for (let it = 0; it < 60; it++) {
    const tot = base + fromOsc + fromAg;
    const ko = Math.min(oscCap, Math.floor((oscHave + oscPer * tot) / 70)), ka = Math.floor((agHave + agPer * tot) / AG_TIDE);
    if (ko === fromOsc && ka === fromAg) break;
    fromOsc = ko; fromAg = ka;
  }
  const have = base + fromOsc + fromAg;
  const worst = (HARD5 - pity) + (W || guar ? 0 : HARD5) + (goal - 1) * (W ? HARD5 : 2 * HARD5);
  const P = planCurve(pity, guar, W, goal, worst);
  const chance = have >= worst ? 1 : P[have];
  let avg = 0; for (let n = 0; n < worst; n++) avg += 1 - P[n];
  const need = Math.max(0, worst - have);
  return { W, live, endB, daysLeft, pity, guar, goal, D, subLeft, subAst, codeAst, ast, fromAst, fromOsc, fromAg, agUse, agHave, have, worst, P, chance, avg, need };
}
function renderPlanner() {
  renderCodes(); renderCompare();
  const W = plan.b === 2;
  plan.goal = Math.max(1, Math.min(W ? 5 : 7, plan.goal | 0));
  $("plBanner").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", +x.dataset.b === plan.b));
  $("plGuarF").style.display = W ? "none" : "";
  const setv = (id, v) => { if (document.activeElement !== $(id)) $(id).value = v; };
  setv("plDaily", plan.daily); setv("plDays", plan.days);
  setv("plPity", plan.pity);
  // "save until the banner ends" shortcut, from the official end date
  const live = liveBanners(plan.b), endB = live.length ? live.map(b => b.end).sort()[0] : "";
  const daysLeft = daysBefore(endB);
  $("plDaysH").innerHTML = daysLeft >= 0 ? `<button class="lnk" id="plEnd">Until this banner ends (${daysLeft}d)</button>` : "";
  if ($("plEnd")) $("plEnd").onclick = e => { e.preventDefault(); plan.days = String(daysLeft); renderPlanner(); };
  const ver = live.length && live[0].version ? " (Version " + live[0].version + ")" : "";
  const endNote = endB ? `The current banners${ver} end ${fmtSrv(endB)} server time.\n\n` : "";
  $("plGuarBox").innerHTML = csel('id="plGuar"', [["0", "50/50"], ["1", "Guaranteed featured"]], plan.guar ? "1" : "0");
  $("plGoalBox").innerHTML = csel('id="plGoal"', Array.from({ length: W ? 5 : 7 }, (_, i) => i + 1)
    .map(g => [g, goalLabel(W, g) + (g > 1 ? " (" + g + " copies)" : "")]), plan.goal);
  $("plPityQ").dataset.tip = !pools.length ? "No pull history loaded: enter your pity by hand." : "Filled in from your pull history. Change it to try other numbers.";
  $("plPityH").innerHTML = !pools.length || plan.mine ? ""
    : `<button class="lnk" id="plMine">Use my pull history</button>`;
  if ($("plMine")) $("plMine").onclick = e => { e.preventDefault(); planFromHistory(); renderPlanner(); };

  const { pity, guar, goal, D, subLeft, subAst, codeAst, ast, fromAst, fromOsc, fromAg, agUse, agHave, have, worst, P, chance, avg, need } = planCalc();
  $("plAgUse").setAttribute("aria-checked", String(agUse));
  renderPlHave(W, subLeft, subAst);
  itemIcons($("view-planner").querySelector(".form"));   // the pictures on the form's labels (Astrites, Afterglow Coral)
  const agNow = invAg() || 0;
  $("plAgH").textContent = !agUse ? "Saving it" + (agNow ? DOT + fmt(agNow) + " of " + AG_WAVEBAND + " for a Waveband" : "") : fromAg ? "+" + fromAg + " Tide" + (fromAg === 1 ? "" : "s") : agNow ? "" : "None in your Inventory";
  $("plAgQ").dataset.tip = `Your Afterglow Coral comes from your Inventory. ${AG_TIDE} buys one ${W ? "Forging" : "Radiant"} Tide there, with no limit, and every 4${STAR} and 5${STAR} you pull gives more, so the pulls you plan pay for some Tides too.\n\nA Waveband costs ${AG_WAVEBAND}. Turn off Spend on Tides if you're saving for one.`;
  const at = x => { const i = P.findIndex(v => v >= x); return i < 0 ? worst : i; };
  const pct = planPct;
  const cls = chance >= .9 ? "t-good" : chance >= .5 ? "t-mid" : "t-bad";
  const what = goalLabel(W, goal) + (W ? " featured weapon" : goal > 1 ? " featured resonator" : "");
  const planHelp = endNote + (W
    ? "The featured weapon banner always gives the featured weapon, so 80 pulls is the worst case per copy. "
    : "The 5" + STAR + " is guaranteed by pull 80. On the featured resonator banner that 5" + STAR + " is a 50/50: if it's a standard character, the next 5" + STAR + " is guaranteed to be the featured one, so 160 pulls is the worst case. ")
    + "Official odds: 0.8% a pull, 1.8% on average counting the guarantee. The average means the odds climb before pull 80 (soft pity), but the game doesn't publish the climb, so the Planner uses one that matches that 1.8%: from about pull 68.";
  $("plTitle").innerHTML = esc("Chance for " + what) + qi(planHelp);

  let html = `<div class="tiles">
    <div class="tile hero"><span class="l">Your chance</span><span class="v ${cls}">${pct(chance)}</span><span class="s">with ${fmt(have)} pulls</span></div>
    <div class="tile"><span class="l">Pulls you'll have</span><span class="v">${fmt(have)}</span>
      <span class="s">${fmt(Math.floor(num(plan[tideKey()])))} Tides + ${fmt(fromAst)} from ${fmt(ast)} Astrites${num(plan.lun) > 0 ? " &amp; Lunite" : ""}${codeAst ? " (" + fmt(codeAst) + " from codes)" : ""}${fromOsc + fromAg ? " + " + (fromOsc + fromAg) + " bought with Coral" : ""}</span></div>
    <div class="tile"><span class="l">100% guaranteed after</span><span class="v">${fmt(worst)} pulls</span>
      <span class="s ${need ? "" : "t-good"}">${need ? fmt(need) + " more &middot; " + fmt(need * 160 - (ast % 160)) + " Astrites" : "You're covered"}</span></div>
    <div class="tile"><span class="l">On average it takes</span><span class="v">~${fmt(Math.round(avg))} pulls</span>
      <span class="s">with normal luck</span></div>
  </div><h3>Milestones</h3>`;
  [[.5, "50% chance"], [.9, "90% chance"], [1, "Guaranteed"]].forEach(([x, l]) => {
    const n = x >= 1 ? worst : at(x), ok = have >= n;
    html += meter(l, fmt(n) + " pulls", n ? have / n * 100 : 100,
      ok ? "You have enough" : `${fmt(n - have)} more pulls (${fmt((n - have) * 160)} Astrites)`, !ok);
  });
  if (goal > 1) {
    html += `<h3 style="margin-top:24px">Chance per copy with ${fmt(have)} pulls</h3>`;
    for (let g = 1; g <= goal; g++) {
      const wg = (HARD5 - pity) + (W || guar ? 0 : HARD5) + (g - 1) * (W ? HARD5 : 2 * HARD5);
      const c = have >= wg ? 1 : planCurve(pity, guar, W, g, have)[have];
      html += meter(goalLabel(W, g), pct(c), c * 100, "");
    }
  }
  const mP = snapMotion($("plOut"));
  $("plOut").innerHTML = html;
  playMotion($("plOut"), mP);

  store.set("wuwa.plan", JSON.stringify({ b: plan.b, ast: plan.ast, lun: plan.lun, tides: plan.tides, tidesW: plan.tidesW, daily: plan.daily, days: plan.days, goal: plan.goal, oscB: plan.oscB, subEnd: plan.subEnd, renew: plan.renew, agUse: plan.agUse }));
}
$("plBanner").querySelectorAll(".pill").forEach(b => b.onclick = () => { plan.b = +b.dataset.b; planFromHistory(); renderPlanner(); });
// typing stays instant: the Planner works it out once you pause
let _plT = 0;
const planSoon = () => { clearTimeout(_plT); _plT = setTimeout(renderPlanner, 180); };
[["plDaily", "daily"], ["plDays", "days"]].forEach(([id, k]) =>
  $(id).addEventListener("input", e => { plan[k] = e.target.value; planSoon(); }));
$("plPity").addEventListener("input", e => { plan.pity = e.target.value; plan.mine = false; planSoon(); });
$("plAgUse").onclick = () => { plan.agUse = plan.agUse === false; renderPlanner(); };
// days left -> the end date (at a daily reset), so the count goes down by itself
function setSubDays(v) {
  if (v === "") plan.subEnd = 0;
  else {
    const off = srvHours * 36e5, now = Date.now(), srv = new Date(now + off);
    let reset = Date.UTC(srv.getUTCFullYear(), srv.getUTCMonth(), srv.getUTCDate(), 4) - off;
    if (reset <= now) reset += 864e5;
    plan.subEnd = reset + (Math.max(0, Math.floor(num(v))) - 1) * 864e5;
  }
}
$("view-planner").addEventListener("change", e => {
  if (e.target.id === "plGuar") { plan.guar = e.target.value === "1"; plan.mine = false; renderPlanner(); }
  else if (e.target.id === "plGoal") { plan.goal = +e.target.value; renderPlanner(); }
});

// ================================================================== collection
// Rarity for characters you haven't pulled (pulled ones use the rarity from your history). Add new 4-stars here.
const FOUR_STAR_RES = ["Aalto", "Baizhi", "Buling", "Chixia", "Danjin", "Lumi", "Mortefi", "Sanhua", "Taoqi", "Yangyang", "Yuanwu", "Youhu"];
const NOT_UNITS = /stay tuned|powershell/i;
const coll = { kind: "res", unowned: false, edit: false, q: "", adj: JSON.parse(store.get("wuwa.collection") || "{}"), wr: JSON.parse(store.get("wuwa.wrank") || "{}") };
// Rover used to have one count for every element: each element gets it once, then they're set apart
if (coll.adj.rover != null) {
  ["spectro", "havoc", "aero", "electro"].forEach(e => { if (coll.adj["rover" + e] == null) coll.adj["rover" + e] = coll.adj.rover; });
  delete coll.adj.rover; store.set("wuwa.collection", JSON.stringify(coll.adj));
}
// Weapons: every pull is its own copy (each R1) until you refine one with the others, as in the game.
// coll.wr[key] = the rank you refined your main copy to; the copies it took are used up, the rest stay spare.
const wRank = x => Math.max(1, Math.min(5, x.count, +coll.wr[x.k] || 1));
const wSpare = x => Math.max(0, x.count - wRank(x));
// Corals: what you have now, and Wavebands bought with Afterglow Coral (key -> count; they add to the Collection)
const coral = Object.assign({ have: "", osc: "", wb: {} }, JSON.parse(store.get("wuwa.coral") || "{}"));
const coralSave = () => store.set("wuwa.coral", JSON.stringify({ have: coral.have, osc: coral.osc, at: coral.at, wb: coral.wb }));
// ---------- Inventory: what you own. Astrites, Lunite and Radiant/Forging Tides are what you typed (plan.ast, .lun,
// .tides, .tidesW; inv.at = when). Coral is what you typed (coral.have, .osc at coral.at) plus what pulls since then
// earned, so it keeps up by itself until you spend some.
const inv = Object.assign({ at: 0, lt: "" }, JSON.parse(store.get("wuwa.inv") || "{}"));
const invSave = () => store.set("wuwa.inv", JSON.stringify({ at: inv.at, lt: inv.lt }));
if (!inv.at && [plan.ast, plan.lun, plan.tides, plan.tidesW].some(v => v !== "" && v != null)) { inv.at = Date.now(); invSave(); }   // typed before the Inventory existed
if (!coral.at && (coral.have !== "" || coral.osc !== "")) { coral.at = Date.now(); coralSave(); }
let coralMemo = null;
function coralSince() {
  const key = coral.at + ":" + allRows.length + ":" + JSON.stringify(coll.adj).length;
  if (!coralMemo || coralMemo.key !== key) coralMemo = { key, v: coral.at ? coralEarned(coral.at) : { ag: 0, osc: 0 } };
  return coralMemo.v;
}
const invAg = () => coral.have === "" || coral.have == null ? null : Math.max(0, Math.floor(num(coral.have))) + coralSince().ag;
const invOsc = () => coral.osc === "" || coral.osc == null ? null : Math.max(0, Math.floor(num(coral.osc))) + coralSince().osc;
const pullsSince = ms => ms ? allRows.filter(r => srvToMs(r.t) > ms).length : 0;
const invAgo = ms => { const d = Date.now() - ms; return d < 6e4 ? "just now" : d < 36e5 ? Math.floor(d / 6e4) + " min ago" : d < 864e5 ? Math.floor(d / 36e5) + " h ago" : Math.floor(d / 864e5) + " day" + (Math.floor(d / 864e5) === 1 ? "" : "s") + " ago"; };
const invEmpty = () => !inv.at && invAg() == null && invOsc() == null;
const subDaysLeft = () => plan.subEnd ? Math.max(0, Math.ceil((plan.subEnd - Date.now()) / 864e5)) : 0;
// the Planner's "what you have" strip
// pulls you could make right now on a banner (1 = character, 2 = weapon, 3 = the Standard ones, with Lustrous Tides): its Tides, plus Astrites and Lunite at 160 a pull.
// Coral that could buy Tides today is only mentioned: you may be saving it.
function pullsNow(b) {
  const tides = Math.max(0, Math.floor(num(b === 3 ? inv.lt : plan[b === 2 ? "tidesW" : "tides"]))), ast = Math.max(0, num(plan.ast)), lun = Math.max(0, num(plan.lun));
  const fromAst = Math.floor((ast + lun) / 160);
  const ag = b === 3 ? 0 : Math.floor((invAg() || 0) / AG_TIDE), osc = b === 3 ? 0 : Math.min(Math.max(0, 7 - (plan.oscB[b] || 0)), Math.floor((invOsc() || 0) / 70));
  return { n: tides + fromAst, tides, fromAst, ast, lun, ag, osc };
}
function pullsNowTip(b, both) {
  const one = b => { const p = pullsNow(b); return `${b === 3 ? "Standard banners" : b === 2 ? "Weapon banner" : "Character banner"}: ${fmt(p.n)} pulls\n${fmt(p.tides)} ${b === 3 ? "Lustrous" : b === 2 ? "Forging" : "Radiant"} Tides + ${fmt(p.fromAst)} from Astrites and Lunite`; };
  const p = pullsNow(b), n = pullsSince(inv.at);
  return (both ? one(1) + "\n\n" + one(2) + "\n\n" + one(3) : one(b))
    + "\n\nAstrites and Lunite count 160 a pull" + (both ? ", on one banner only: they're shared." : ".")
    + (p.ag + p.osc ? ` Trading Coral for Tides would add ${fmt(p.ag + p.osc)} more.` : "")
    + (n ? `\n\n${n} pull${n === 1 ? "" : "s"} since you last updated your Inventory, so it may be lower.` : "");
}
function renderPlHave(W, subLeft, subAst) {
  const ag = invAg(), osc = invOsc(), n = pullsSince(inv.at);
  const chip = (ico, v, l) => `<span class="pl-hv"><i class="it" data-ico="${ico}"></i><b>${v}</b><span>${l}</span></span>`;
  const subTip = plan.subEnd ? (plan.renew && subLeft ? "Renews " : subLeft ? "Ends " : "Ended ") + new Date(plan.subEnd).toLocaleDateString("en-US", { month: "short", day: "numeric" }) + (subAst ? DOT + "+" + fmt(subAst) + " Astrites while you save" : "") : "";
  $("plHave").innerHTML = `<div class="pl-hv-head"><h3 class="hq">What you have${qi("From your Inventory (a tab in Collection). Edit it there or here: the Planner always uses what's in it.")}</h3>
      <button class="btn-sm" type="button" data-inv>Edit inventory</button></div>
    <div class="pl-hv-row"><span class="pl-hv now" data-tip="${esc(pullsNowTip(W ? 2 : 1))}"><i class="it" data-ico="${W ? "ft" : "rt"}"></i><b>${fmt(pullsNow(W ? 2 : 1).n)}</b><span>pulls now</span></span>${chip("ast", fmt(Math.max(0, num(plan.ast))), "Astrites")}${chip("lun", fmt(Math.max(0, num(plan.lun))), "Lunite")}${chip(W ? "ft" : "rt", fmt(Math.max(0, num(plan[tideKey()]))), W ? "Forging Tides" : "Radiant Tides")}${chip("ag", ag == null ? "-" : fmt(ag), "Afterglow")}${chip("osc", osc == null ? "-" : fmt(osc), "Oscillated")}${plan.subEnd ? `<span class="pl-hv" data-tip="${esc(subTip)}">${hmSvg(HM_P.moon, 15)}<b>${subLeft}</b><span>day${subLeft === 1 ? "" : "s"} of Subscription</span></span>` : ""}</div>
    ${n ? `<p class="pl-hv-at t-mid">${n} pull${n === 1 ? "" : "s"} since you last updated your Astrites and Tides</p>` : inv.at ? `<p class="pl-hv-at">Updated ${invAgo(inv.at)}</p>` : `<p class="pl-hv-at">Nothing in your Inventory yet</p>`}`;
  itemIcons($("plHave"));
}
// Home: Astrites and Lunite as small pills at the top; they open the Inventory tab
function homeWallet() {
  const n = pullsSince(inv.at), when = n ? n + " pull" + (n === 1 ? "" : "s") + " since you last updated it" : inv.at ? "Updated " + invAgo(inv.at) : "";
  const pill = (ico, v, l) => `<a class="hm-wal" href="#collection/inv" data-tip="${l} in your Inventory${when ? DOT + when : ""}. Click to update it."><i class="it" data-ico="${ico}"></i><b>${v}</b><small>${l}</small></a>`;
  if (!inv.at && plan.ast === "" && plan.lun === "") return `<a class="hm-wal add" href="#collection/inv"><i class="it" data-ico="ast"></i><small>Add your Astrites</small></a>`;
  const pn = `<a class="hm-wal pulls" href="#planner" data-tip="${esc(pullsNowTip(1, true) + "\n\nClick to plan with them.")}"><i class="it" data-ico="rt"></i><b>${fmt(pullsNow(1).n)}</b><small>pulls</small></a>`;
  return pill("ast", fmt(Math.max(0, num(plan.ast))), "Astrites") + pill("lun", fmt(Math.max(0, num(plan.lun))), "Lunite") + pn + (n ? `<span class="hm-wal-n" data-tip="${esc(when)}"></span>` : "");
}
// the form: big tiles you type into, then the subscription and the Oscillated Coral shop
function invTile(k, ico, label, val, tip) {
  return `<label class="inv-tile"><i class="it" data-ico="${ico}"></i><span class="inv-tl"><small>${label}${tip ? qi(tip) : ""}</small><input class="inv-in" type="number" min="0" step="1" data-inv-k="${k}" value="${esc(val == null ? "" : val)}" placeholder="0"></span></label>`;
}
function invFormHtml(inModal) {
  const ag = invAg(), osc = invOsc(), sl = subDaysLeft();
  const ob = b => csel(`data-oscb="${b}"`, Array.from({ length: 8 }, (_, i) => [String(i), i + " of 7"]), String(plan.oscB[b] || 0));
  return `<div class="inv-tiles">${invTile("ast", "ast", "Astrites", plan.ast)}${invTile("lun", "lun", "Lunite", plan.lun, "It trades 1:1 for Astrites, so the Planner counts it the same way.")}${invTile("tides", "rt", "Radiant Tides", plan.tides)}${invTile("tidesW", "ft", "Forging Tides", plan.tidesW)}${invTile("lt", "lt", "Lustrous Tides", inv.lt, "For the standard banners. The Planner doesn't use them.")}${invTile("ag", "ag", "Afterglow Coral", ag, "The number at the top of the Afterglow Coral store. " + AG_TIDE + " buys a Tide (no limit) and a Waveband costs " + AG_WAVEBAND + ".\n\nIt keeps up by itself: the Coral your new pulls earn is added for you.")}${invTile("osc", "osc", "Oscillated Coral", osc, "The number at the top of the Oscillated Coral store. 70 buys a Tide, up to 7 Radiant and 7 Forging Tides per version update. Every 3" + STAR + " weapon you pull gives 15.\n\nIt keeps up by itself: the Coral your new pulls earn is added for you.")}</div>
    <div class="inv-more">
      <div><h3 class="hq">Lunite Subscription${qi("It gives 90 Astrites a day for 30 days. Each renewal also gives 300 Lunite, counted as 300 Astrites since you can trade them 1:1.\n\nEnter the days left shown in the game once: it counts down on its own after that. Leave it empty if you don't have one.")}</h3>
        <div class="field"><span>Days left</span><input class="inp" type="number" min="0" step="1" data-inv-k="sub" value="${plan.subEnd ? sl : ""}" placeholder="No subscription">
        <button type="button" class="sw inv-renew" role="switch" aria-checked="${!!plan.renew}"><i></i><span>Renew when it ends<small class="inv-subh"></small></span></button></div></div>
      <div><h3 class="hq">Bought with Oscillated Coral this version${qi("The Oscillated Coral store sells 7 Radiant and 7 Forging Tides per version update, so the Planner only counts the ones still left.")}</h3>
        <div class="inv-ob"><div class="field"><span class="hq"><i class="it" data-ico="rt"></i><b>Radiant Tides</b></span>${ob(1)}</div><div class="field"><span class="hq"><i class="it" data-ico="ft"></i><b>Forging Tides</b></span>${ob(2)}</div></div></div>
    </div>
    <div class="inv-saved"><span class="inv-at"></span>${inModal ? `<button class="btn-sm" type="button" data-close>Done</button>` : ""}</div>`;
}
function invStatus() {
  const sl = subDaysLeft(), C = planCalc(), n = pullsSince(inv.at);
  const sub = !plan.subEnd ? "" : (plan.renew && sl ? "Renews " : sl ? "Ends " : "Ended ") + new Date(plan.subEnd).toLocaleDateString("en-US", { month: "short", day: "numeric" }) + (C.subAst ? DOT + "+" + fmt(C.subAst) + " Astrites while you save" : "");
  document.querySelectorAll(".inv-subh").forEach(x => x.textContent = sub);
  document.querySelectorAll(".inv-renew").forEach(x => x.setAttribute("aria-checked", String(!!plan.renew)));
  document.querySelectorAll(".inv-at").forEach(x => { x.textContent = "Saved as you type" + (n ? DOT + n + " pull" + (n === 1 ? "" : "s") + " since you last updated your Astrites and Tides" : inv.at ? DOT + "updated " + invAgo(inv.at) : ""); x.classList.toggle("t-mid", !!n); });
}
// the window, for editing it from the Planner without leaving
function openInventory() {
  $("invHead").innerHTML = "Inventory" + qi("What you own right now, as the game shows it. It's also a tab in Collection.");
  $("invBody").innerHTML = invFormHtml(true);
  itemIcons($("invBody")); invStatus();
  const m = $("invModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  popIn(m.querySelectorAll(".inv-tile"));
  const f = m.querySelector("[data-inv-k]"); if (f) setTimeout(() => f.focus(), 60);
}
function closeInventory() {
  const m = $("invModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
// everything that shows the Inventory (not the form you're typing in)
function invChanged() {
  renderPlanner();
  if ($("crTiles")) renderCoral();
  if (DATA && $("hmWallet")) { $("hmWallet").innerHTML = homeWallet(); itemIcons($("hmWallet")); }
  invStatus();
}
function bindInv(el) {
  el.addEventListener("input", e => {
    const k = e.target.dataset.invK; if (!k) return;
    const v = e.target.value;
    if (k === "ag" || k === "osc") {   // both start counting again from now
      const a = invAg(), o = invOsc();
      coral.have = a == null ? "" : String(a); coral.osc = o == null ? "" : String(o); coral.at = Date.now();
      coral[k === "ag" ? "have" : "osc"] = v; coralSave();
    } else if (k === "sub") setSubDays(v);
    else if (k === "lt") { inv.lt = v; inv.at = Date.now(); invSave(); }
    else { plan[k] = v; inv.at = Date.now(); invSave(); }
    invChanged();
  });
  el.addEventListener("change", e => { const b = e.target.dataset && e.target.dataset.oscb; if (!b) return; plan.oscB[b] = +e.target.value; invChanged(); });
  el.addEventListener("click", e => { if (e.target.closest(".inv-renew")) { plan.renew = !plan.renew; invChanged(); } });
}
bindInv($("invBody")); bindInv($("coInv"));
$("invModal").addEventListener("click", e => { if (e.target === $("invModal") || e.target.closest("[data-close]")) closeInventory(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("invModal").hidden) closeInventory(); });
document.addEventListener("click", e => { if (e.target.closest("[data-inv]")) openInventory(); });
function collItems() {
  const m = {};
  pools.forEach(p => p.rows.forEach(r => {
    if (r.q < 4) return;
    const k = nameKey(r.n);
    (m[k] = m[k] || { k, name: r.n, q: r.q, weapon: !/resonator/i.test(r.k), pulled: 0 }).pulled++;
  }));
  Object.entries((DATA && DATA.roster) || {}).forEach(([k, v]) => {
    if (v.weapon || m[k] || NOT_UNITS.test(v.name) || /rover/i.test(v.name)) return;
    m[k] = { k, name: v.name, q: FOUR_STAR_RES.includes(v.name) ? 4 : 5, weapon: false, pulled: 0 };
  });
  // everyone has Rover, one card per element (both looks on it): each element has its own Resonance Chain, from the story
  // and events, so it's set in Edit
  roverEls().forEach(e => m[roverKey(e)] = { k: roverKey(e), name: "Rover (" + e + ")", el: e, q: 5, weapon: false, pulled: 1, free: true });
  // every 4- and 5-star weapon too, so ones from the story, events or the shop can be added by hand
  Object.entries(weaponTable()).forEach(([k, v]) => {
    if (m[k] || v.q < 4) return;
    m[k] = { k, name: v.n, q: v.q, weapon: true, pulled: 0 };
  });
  return Object.values(m).map(x => Object.assign(x, { wb: coral.wb[x.k] || 0, count: Math.max(0, x.pulled + (coral.wb[x.k] || 0) + (coll.adj[x.k] || 0)) }));
}
// owned first, most copies first, then by name (re-sorted when you leave Edit)
const collOrder = (a, b) => (b.count > 0) - (a.count > 0) || b.count - a.count || a.name.localeCompare(b.name);
function renderCollection() {
  const items = collItems(), W = coll.kind === "wp", q = coll.q.toLowerCase();
  $("coKind").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", x.dataset.k === coll.kind));
  $("coUnowned").classList.toggle("on", coll.unowned);
  $("coEdit").classList.toggle("on", coll.edit);
  $("coEdit").querySelector("span").textContent = coll.edit ? "Done" : "Edit";
  $("coEdit").querySelector("path").setAttribute("d", coll.edit ? "M4.5 12.5 9.5 17.5 19.5 6.5" : "M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z");   // tick while editing, pencil otherwise
  $("coReset").style.display = coll.edit ? "" : "none";
  const res = items.filter(x => !x.weapon), wps = items.filter(x => x.weapon);
  const own = l => l.filter(x => x.count > 0 && !(x.free && x.k !== roverKey(roverEls()[0])));   // Rover counts once
  const mC = snapMotion($("coChips"));
  $("coChips").innerHTML = [
    [own(res.filter(x => x.q === 5)).length, "5" + STAR + " Resonators", "g"],
    [own(res.filter(x => x.q === 4)).length, "4" + STAR + " Resonators", ""],
    [own(wps.filter(x => x.q === 5)).length, "5" + STAR + " Weapons", "g"],
  ].map(([b, s, c]) => `<div class="chip ${c}"><b>${b}</b><small>${s}</small></div>`).join("");
  // Inventory tab: what you own, then the Corals and the Wavebands bought with them
  const IV = coll.kind === "inv";
  $("coPanel").classList.toggle("inv-mode", IV); $("coList").hidden = IV; $("coInv").hidden = !IV; $("coInvRow").hidden = !IV;
  if (IV) {
    playMotion($("coChips"), mC);
    if (coll.sig !== "inv" || !$("coInv").innerHTML) { $("coInv").innerHTML = invFormHtml(false); itemIcons($("coInv")); invStatus(); popIn($("coInv").querySelectorAll(".inv-tile")); }
    coll.sig = "inv";
    renderCoral(); renderWavebands(); itemIcons($("crPanel"));
    return;
  }
  $("coInv").innerHTML = "";
  const list = (W ? wps : res).filter(x => (x.count > 0 || coll.unowned) && (!q || x.name.toLowerCase().includes(q)));
  const max = W ? 5 : 7;
  const card = x => {
    const rank = x.count ? (W ? "R" + wRank(x) : "S" + Math.min(6, x.count - 1)) : "";
    const extra = W ? 0 : Math.max(0, x.count - max), a = coll.adj[x.k] || 0;
    const tip = `${x.name} - ${x.free ? "everyone has Rover" : "pulled " + x.pulled}${x.wb ? ", " + x.wb + " bought with Coral" : ""}${a ? ", manual " + (a > 0 ? "+" : "") + a : ""}${extra ? ", " + extra + " extra beyond max" : ""}`;
    return `<div class="ci q${x.q} ${x.count ? "" : "off"}" title="${esc(tip)}">
      ${rank ? `<span class="rk ${(W ? wRank(x) >= 5 : x.count >= max) ? "max" : ""}">${rank}</span>` : ""}
      ${avatar(x.name, x.q)}
      <div class="nm">${esc(x.name)}</div>
      <div class="adj ${a ? "ed" : ""}"><button data-k="${esc(x.k)}" data-d="-1" title="One less">&minus;</button><span>&times;${x.count}${extra ? " (+" + extra + ")" : ""}</span><button data-k="${esc(x.k)}" data-d="1" title="One more">+</button></div>
      ${W && x.count > 1 ? `<div class="adj rk-adj ${coll.wr[x.k] > 1 ? "ed" : ""}"><button data-k="${esc(x.k)}" data-r="-1" title="Lower rank" ${wRank(x) <= 1 ? "disabled" : ""}>&minus;</button><span>R${wRank(x)}</span><button data-k="${esc(x.k)}" data-r="1" title="Refine with a spare copy" ${wRank(x) >= Math.min(5, x.count) ? "disabled" : ""}>+</button></div>` : ""}
    </div>`;
  };
  // view mode: big portrait card, S-level up top, one pip per chain / rank
  const big = x => {
    const rank = x.count ? (W ? "R" + wRank(x) : "S" + Math.min(6, x.count - 1)) : "";
    const lit = W ? (x.count ? wRank(x) : 0) : Math.max(0, Math.min(6, x.count - 1));
    const extra = W ? 0 : Math.max(0, x.count - max), spare = W && x.count ? wSpare(x) : 0;
    const art = ART[x.name], icon = ICONS[x.name], th = a => esc((DATA.thumbs && DATA.thumbs[a]) || a);
    const duo = x.free ? [ART["Male Rover"], ART["Female Rover"]] : null;
    const pic = duo && duo[0] && duo[1] ? `<img class="pic rv-l" src="${th(duo[0])}" alt="" loading="lazy" decoding="async"><img class="pic rv-r" src="${th(duo[1])}" alt="" loading="lazy" decoding="async">`
      : art ? `<img class="pic ${W ? "wp" : ""}" src="${esc((DATA.thumbs && DATA.thumbs[art]) || art)}" alt="" loading="lazy" decoding="async">`
      : icon ? `<img class="pic ${W ? "wp" : "ic"}" src="${esc(icon)}" alt="" loading="lazy">`
      : `<span class="ini">${esc(x.name.slice(0, 1))}</span>`;
    const tip = W && !x.count ? `${x.name} - not owned` : W ? `${x.name} - ${x.count === 1 ? "1 copy" : x.count + " copies"}: ${rank}${spare ? " and " + spare + " more at R1" : ""}. Set the rank you refined it to in Edit.`
      : `${x.name}${rank ? " - " + rank : " - not owned"}${x.count ? " (" + x.count + (x.count === 1 ? " copy" : " copies") + ")" : ""}`;
    const bdAttr = W ? "" : ` data-build="${esc(x.k)}"`, bdTag = !W && BUILDS[x.k] ? `<span class="cv-bd">Build</span>` : "";
    const elI = x.el && typeIcon(x.el) ? `<img class="cv-el" src="${esc(typeIcon(x.el))}" alt="${esc(x.el)}">` : "";
    return `<div class="cv q${x.q} ${x.count ? "" : "off"}" title="${esc(W ? tip : tip + DOT + "click to edit their build")}"${bdAttr}>${pic}${bdTag}
      ${rank ? `<span class="cv-rank ${(W ? wRank(x) >= 5 : x.count >= max) ? "max" : ""}">${rank}</span>` : ""}
      <div class="cv-foot"><div class="cv-name">${elI}${esc(x.name)}</div>
        <div class="pips">${Array.from({ length: W ? 5 : 6 }, (_, i) => `<i class="${i < lit ? "on" : ""}"></i>`).join("")}</div>
        ${extra ? `<div class="cv-x">+${extra} extra ${extra === 1 ? "copy" : "copies"}</div>` : ""}${spare ? `<div class="cv-x">+${spare} more ${spare === 1 ? "copy" : "copies"} at R1</div>` : ""}</div>
    </div>`;
  };
  const sec = (q5) => {
    // while editing, cards keep the places they had when Edit was pressed, so the one you're changing doesn't run away
    const at = x => coll.edit && coll.ord && x.k in coll.ord ? coll.ord[x.k] : 1e9;
    const l = list.filter(x => x.q === q5).sort((a, b) => at(a) - at(b) || collOrder(a, b));
    if (!l.length) return "";
    const got = own(l).length;
    return `<div class="coll-sec"><h3>${q5}${STAR} ${W ? "Weapons" : "Resonators"} &middot; ${got}${coll.unowned ? " / " + l.length : ""}</h3>
      <div class="coll ${coll.edit ? "" : "big"}">${l.map(coll.edit ? card : big).join("")}</div></div>`;
  };
  $("coList").innerHTML = sec(5) + sec(4) || `<div class="empty" style="text-align:center">Nothing to show.</div>`;
  playMotion($("coChips"), mC);
  // cards animate in when the tab, the unowned filter or edit mode changes (not on every +/- or search letter)
  const sig = coll.kind + "|" + coll.unowned + "|" + coll.edit;
  if (coll.sig && sig !== coll.sig) popIn($("coList").querySelectorAll(".cv, .ci"));
  coll.sig = sig;
  renderCoral(); renderWavebands();
}
$("coList").addEventListener("click", e => {   // view mode: a resonator card opens their build
  const c = !coll.edit && e.target.closest(".cv[data-build]");
  if (c) location.hash = "#build/" + c.dataset.build;
});
$("coList").addEventListener("click", e => {
  const b = e.target.closest("button[data-k]"); if (!b) return;
  const it = collItems().find(x => x.k === b.dataset.k); if (!it) return;
  if (b.dataset.r) {   // weapon rank: refine the main copy with a spare one, or undo that
    const r = Math.max(1, Math.min(5, it.count, wRank(it) + +b.dataset.r));
    if (r > 1) coll.wr[it.k] = r; else delete coll.wr[it.k];
    store.set("wuwa.wrank", JSON.stringify(coll.wr)); renderCollection(); return;
  }
  const a = (coll.adj[it.k] || 0) + +b.dataset.d;
  if (it.pulled + it.wb + a < (it.free ? 1 : 0)) return;   // Rover can't go below one
  if (a) coll.adj[it.k] = a; else delete coll.adj[it.k];
  store.set("wuwa.collection", JSON.stringify(coll.adj));
  renderCollection();
});
$("coKind").querySelectorAll(".pill").forEach(b => b.onclick = () => { coll.kind = b.dataset.k; renderCollection(); });
$("coUnowned").onclick = () => { coll.unowned = !coll.unowned; renderCollection(); };
// Edit keeps a copy of the counts as they were; Done keeps the changes, Cancel puts that copy back.
// Either way a bar at the bottom can undo it for a few seconds.
const collSnap = () => JSON.stringify({ adj: coll.adj, wr: coll.wr });
const collChanged = () => coll.snap != null && collSnap() !== coll.snap;
const collLoad = snap => { const o = JSON.parse(snap); coll.adj = o.adj; coll.wr = o.wr; store.set("wuwa.collection", JSON.stringify(coll.adj)); store.set("wuwa.wrank", JSON.stringify(coll.wr)); };
$("coEdit").onclick = () => {
  if (!coll.edit) { coll.snap = collSnap(); coll.ord = {}; collItems().sort(collOrder).forEach((x, i) => coll.ord[x.k] = i); coll.edit = true; renderCollection(); return; }
  const before = coll.snap, changed = collChanged();
  coll.edit = false; coll.snap = null; renderCollection();
  if (changed) undoBar("Collection changes saved", () => { collLoad(before); renderCollection(); });
};
$("coReset").onclick = () => {
  if (!coll.edit) return;
  if (!collChanged()) { coll.edit = false; coll.snap = null; renderCollection(); return; }   // nothing to drop
  const before = coll.snap, edited = collSnap();
  collLoad(before); coll.edit = false; coll.snap = null; renderCollection();
  undoBar("Changes discarded", () => { collLoad(edited); renderCollection(); });
};
$("coSearch").addEventListener("input", e => { coll.q = e.target.value.trim(); renderCollection(); });

// ---------- Corals, with the official rules ("Convene Details"):
// 5-star resonator 15 Afterglow (40 from the 8th copy), 4-star resonator 3 (8 from the 8th), 5-star weapon 15,
// 4-star weapon 3, +30 when a featured-banner 5-star isn't the featured one; 3-star weapon 15 Oscillated.
function coralEarned(since) {   // since: only pulls after this time (ms) count
  const copies = {}; let ag = 0, osc = 0;
  Object.entries(coll.adj).forEach(([k, a]) => { if (a > 0) copies[k] = a; });   // copies you added by hand count as owned
  [...allRows].reverse().forEach(r => {                                          // oldest first
    const on = !since || srvToMs(r.t) > since;
    if (r.q === 3) { if (on) osc += 15; return; }
    if (!/resonator/i.test(r.k)) { if (on) ag += r.q === 5 ? 15 : r.q === 4 ? 3 : 0; return; }
    const k = nameKey(r.n), n = copies[k] = (copies[k] || 0) + 1;
    if (!on) return;
    ag += r.q === 5 ? (n <= 7 ? 15 : 40) : r.q === 4 ? (n <= 7 ? 3 : 8) : 0;
    if (r.status === "lost") ag += 30;
  });
  return { ag, osc };
}
function renderCoral() {
  if (!$("crTiles")) {
    $("crPanel").innerHTML = `<div class="panel-head"><h2 class="hq">Corals${qi("Earned is worked out from your pulls with the official rules: 15 per 5" + STAR + " resonator (40 from the 8th copy), 3 per 4" + STAR + " resonator (8 from the 8th), 15 per 5" + STAR + " weapon, 3 per 4" + STAR + " weapon, and 30 extra for each lost 50/50. Oscillated: 15 per 3" + STAR + " weapon.\n\nAdd the Afterglow you have to your Inventory to see how much you've spent. Afterglow buys Radiant, Forging and Lustrous Tides (8 each, no limit) and Wavebands (360 each).\n\nOscillated Coral buys Radiant, Forging and Lustrous Tides: 70 each, up to 7 of each per version update. The Planner counts them in.")}</h2></div><div id="crTiles"></div>`;
  }
  const oh = invOsc();
  const { ag, osc } = coralEarned(), have = invAg(), spent = have == null ? null : ag - have;
  const mT = snapMotion($("crTiles"));
  $("crTiles").innerHTML = `<div class="tiles t3">
    <div class="tile"><span class="l">Afterglow earned</span><span class="v g">${fmt(ag)}</span><span class="s">${have == null ? "from your pulls" : "you have " + fmt(have)}</span></div>
    <div class="tile"><span class="l">Afterglow spent</span><span class="v">${spent == null ? "?" : fmt(Math.max(0, spent))}</span><span class="s">${spent == null ? "add yours to the Inventory" : spent < 0 ? "more than pulls gave" : "so far"}</span></div>
    <div class="tile"><span class="l">Oscillated earned</span><span class="v">${fmt(osc)}</span><span class="s">${oh == null ? "from your pulls" : `you have ${fmt(oh)}: ${Math.floor(oh / 70)} ${Math.floor(oh / 70) === 1 ? "Tide" : "Tides"}`}</span></div>
  </div>`;
  playMotion($("crTiles"), mT);
}
function renderWavebands() {
  const items = collItems(), byK = {};
  items.forEach(x => byK[x.k] = x);
  const rows = Object.keys(coral.wb).filter(k => coral.wb[k] > 0 && byK[k]).sort((a, b) => byK[a].name.localeCompare(byK[b].name));
  const opts = items.filter(x => !x.weapon && x.q === 5 && !STANDARD_5.includes(x.name) && !/rover/i.test(x.name) && !coral.wb[x.k])
    .sort((a, b) => a.name.localeCompare(b.name)).map(x => [x.k, x.name]);
  $("wbPanel").innerHTML = `<div class="panel-head"><h2 class="hq">Wavebands bought with Corals${qi("Your pull history can't see Wavebands bought in the Afterglow Coral store, so add them here: each one counts as a copy in your Collection.\n\nThe Afterglow Coral store sells up to 2 Wavebands of each featured 5" + STAR + " while their banner runs, for 360 each.")}</h2></div>
    ${rows.length ? `<div class="wb-list">${rows.map(k => `<div class="wb-row">${avatar(byK[k].name, 5)}<span class="nm">${esc(byK[k].name)}</span>
      <div class="adj"><button data-wb="${esc(k)}" data-d="-1" title="One less">&minus;</button><span>&times;${coral.wb[k]}</span><button data-wb="${esc(k)}" data-d="1" title="One more">+</button></div></div>`).join("")}</div>`
      : `<p class="note" style="margin:0 0 16px">None yet.</p>`}
    <div class="field"><span>Add a resonator</span>${csel('id="wbPick"', [["", "Pick a resonator"], ...opts], "")}</div>`;
}
$("wbPanel").addEventListener("click", e => {
  const b = e.target.closest("button[data-wb]"); if (!b) return;
  const n = (coral.wb[b.dataset.wb] || 0) + +b.dataset.d;
  if (n > 0) coral.wb[b.dataset.wb] = n; else delete coral.wb[b.dataset.wb];
  coralSave(); renderCollection();
});
$("wbPanel").addEventListener("change", e => {
  if (e.target.id !== "wbPick" || !e.target.value) return;
  coral.wb[e.target.value] = 1; coralSave(); renderCollection();
});

const DOT = " " + String.fromCharCode(183) + " ";
// help icon: the text shows in the tooltip on hover / tap
const qi = (text, id) => `<i class="qi" tabindex="0" role="img" aria-label="Help"${id ? ` id="${id}"` : ""} data-tip="${esc(text)}">?</i>`;
const labelQ = (label, text, id) => `<span class="hq"><b title="${esc(label)}">${label}</b>${qi(text, id)}</span>`;
// ================================================================== echo swap checker
const ELEMENTS = ["Glacio", "Fusion", "Electro", "Aero", "Spectro", "Havoc"];
// substats: key, label, max roll (max roll is only used for the "rolls" count)
const SUBS = [["cr", "Crit Rate %", 10.5], ["cd", "Crit DMG %", 21], ["atkP", "ATK %", 11.6], ["atkF", "ATK", 60],
  ["hpP", "HP %", 11.6], ["hpF", "HP", 580], ["defP", "DEF %", 14.7], ["defF", "DEF", 70], ["er", "Energy Regen %", 12.4],
  ["basic", "Basic Attack DMG %", 11.6], ["heavy", "Heavy Attack DMG %", 11.6], ["skill", "Resonance Skill DMG %", 11.6],
  ["lib", "Resonance Liberation DMG %", 11.6]];
// every value a substat can roll: they come in fixed steps (wutheringwaves.fandom.com/wiki/Echo/Stats)
const P8 = [6.4, 7.1, 7.9, 8.6, 9.4, 10.1, 10.9, 11.6];
const ROLLS = { cr: [6.3, 6.9, 7.5, 8.1, 8.7, 9.3, 9.9, 10.5], cd: [12.6, 13.8, 15, 16.2, 17.4, 18.6, 19.8, 21],
  atkP: P8, hpP: P8, basic: P8, heavy: P8, skill: P8, lib: P8, atkF: [30, 40, 50, 60], defF: [40, 50, 60, 70],
  hpF: [320, 360, 390, 430, 470, 510, 540, 580], defP: [8.1, 9, 10, 10.9, 11.8, 12.8, 13.8, 14.7], er: [6.8, 7.6, 8.4, 9.2, 10, 10.8, 11.6, 12.4] };
function rollOpts(k, v) {
  if (!ROLLS[k]) return [["", "-"]];
  const pct = /%$/.test((SUBS.find(x => x[0] === k) || [0, ""])[1]);
  const lab = x => pct ? x.toFixed(1) + "%" : String(x);
  const out = [["", "Value"], ...ROLLS[k].map(x => [String(x), lab(x)])];
  if (v !== "" && v != null && !ROLLS[k].includes(num(v, NaN))) out.push([String(v), lab(num(v))]);   // an older typed-in value
  return out;
}
// main stats per cost at +25 (5-star echo), and the fixed second main stat
const MAINS = {
  4: [["cr", 22], ["cd", 44], ["atkP", 33], ["hpP", 33], ["defP", 41.8], ["heal", 26.4]],
  3: [["atkP", 30], ["hpP", 30], ["defP", 38], ["er", 32], ...ELEMENTS.map(e => ["el:" + e, 30])],
  1: [["atkP", 18], ["hpP", 22.8], ["defP", 18]],
};
const SECOND = { 4: ["atkF", 150], 3: ["atkF", 100], 1: ["hpF", 2280] };
const STAT_LABEL = Object.assign({ heal: "Healing Bonus %" }, ...SUBS.map(([k, l]) => ({ [k]: l })),
  ...ELEMENTS.map(e => ({ ["el:" + e]: e + " DMG %" })));
const SCALE_LABEL = { atk: "ATK", hp: "HP", def: "DEF" };

// Each resonator's element and Lv 90 base HP / ATK / DEF (newer guides' numbers are read live, see defaultKit).
// Everything else about how they're built (scaling stat, healer, damage split, Energy Regen, weapon) comes from their build guide.
const KITS = {
  "Aalto": ["Aero", 9850, 262, 1075],
  "Aemeath": ["Fusion", 11025, 425, 1148],
  "Augusta": ["Electro", 10300, 462, 1112],
  "Baizhi": ["Glacio", 12812, 212, 1002],
  "Brant": ["Fusion", 11675, 375, 1307],
  "Buling": ["Electro", 10625, 225, 1258],
  "Calcharo": ["Electro", 10500, 437, 1185],
  "Camellya": ["Havoc", 10325, 450, 1161],
  "Cantarella": ["Havoc", 11600, 400, 1099],
  "Carlotta": ["Glacio", 12450, 462, 1197],
  "Cartethyia": ["Aero", 14800, 312, 611],
  "Changli": ["Fusion", 10387, 462, 1099],
  "Chisa": ["Havoc", 10775, 437, 1136],
  "Chixia": ["Fusion", 9087, 300, 953],
  "Ciaccona": ["Aero", 12237, 375, 1197],
  "Danjin": ["Havoc", 9437, 262, 1148],
  "Denia": ["Fusion", 11025, 425, 1148],
  "Encore": ["Fusion", 10512, 425, 1246],
  "Galbrena": ["Fusion", 10300, 462, 1112],
  "Hiyuki": ["Glacio", 10300, 462, 1112],
  "Hsin": ["Electro", 10300, 462, 1112],
  "Iuno": ["Aero", 10525, 450, 1124],
  "Jianxin": ["Aero", 14112, 337, 1124],
  "Jingran": ["Fusion", 15375, 312, 0],
  "Jinhsi": ["Spectro", 10825, 412, 1258],
  "Jiyan": ["Aero", 10487, 437, 1185],
  "Lily": ["Spectro", 16712, 287, 1099],
  "Lingyang": ["Glacio", 10387, 437, 1209],
  "Lucilla": ["Glacio", 12237, 375, 1197],
  "Lucy": ["Spectro", 11025, 425, 1148],
  "Lumi": ["Electro", 8500, 337, 879],
  "Lupa": ["Fusion", 11912, 387, 1185],
  "Luuk Herssen": ["Spectro", 10300, 462, 1112],
  "Lynae": ["Spectro", 12237, 375, 1197],
  "Mornye": ["Fusion", 15375, 287, 1356],
  "Mortefi": ["Fusion", 10025, 250, 1136],
  "Phoebe": ["Spectro", 10825, 412, 1258],
  "Phrolova": ["Havoc", 10775, 437, 1136],
  "Qingxiao": ["Aero", 10300, 462, 1112],
  "Qiuyuan": ["Aero", 12237, 375, 1197],
  "Rebecca": ["Electro", 11600, 400, 1173],
  "Roccia": ["Havoc", 12250, 375, 1197],
  "Rover (Aero)": ["Aero", 10775, 437, 1136],
  "Rover (Electro)": ["Electro", 10775, 437, 1136],
  "Rover (Havoc)": ["Havoc", 10825, 412, 1258],
  "Rover (Spectro)": ["Spectro", 11400, 375, 1368],
  "Sanhua": ["Glacio", 10062, 275, 941],
  "Shorekeeper": ["Spectro", 16712, 287, 1099],
  "Sigrika": ["Aero", 10775, 437, 1136],
  "Suisui": ["Glacio", 16712, 287, 1099],
  "Suoming": ["Electro", 10300, 462, 1112],
  "Taoqi": ["Havoc", 8950, 225, 1564],
  "Verina": ["Spectro", 14237, 337, 1099],
  "Xiangli Yao": ["Electro", 10625, 425, 1222],
  "Yangyang: Xuanling": ["Havoc", 11025, 425, 1148],
  "Yangyang": ["Aero", 10200, 250, 1099],
  "Yinlin": ["Electro", 11000, 400, 1283],
  "Youhu": ["Glacio", 9975, 262, 1051],
  "Yuanwu": ["Electro", 8525, 225, 1637],
  "Zani": ["Spectro", 10775, 437, 1136],
  "Zhezhi": ["Glacio", 12250, 375, 1197],
};
function defaultKit(name) {
  const k = KITS[name], c = g8Char(name), gb = g8Build(name), ge = g8Er(name);   // e.g. Suisui: HP, healer, 260% Energy Regen
  const base = c && (c.base || []).length === 3 ? c.base.map(Number) : k ? k.slice(1, 4) : null;
  const heal = !!(gb && gb.mains && gb.mains.some(g => g.includes("heal")));   // their guide puts Healing Bonus on an echo
  const wpn = ownWeapon(name) || (gb && gb.wpn[0]) || "", ws = wpn ? wStats(wpn) : null;
  return Object.assign({ el: k ? k[0] : "Spectro", stat: (gb && gb.scale) || "atk", role: heal ? "heal" : "dps", b: 25, h: 25, s: 25, l: 25,
    er: ge || "", erRef: ge || 0, hp: base ? base[0] : 0, atk: base ? base[1] : 0, def: base ? base[2] : 0,
    wpn: ws ? wpn : "", wpnAtk: ws ? +ws.atk || 0 : 0, sig: !!ownWeapon(name), known: !!(k && base) }, g8Shares(name) || {});
}
// base stat = the character's own stat at Lv 90 (+ the weapon's ATK for ATK scalers); no echoes
function ecBaseParts(kit, S) {
  const d = KITS[EC.cur] ? defaultKit(EC.cur) : kit;
  const ownDef = d.known ? (kit.stat === "hp" ? d.hp : kit.stat === "def" ? d.def : d.atk) || 0 : 0;
  const own = S.cbase != null && S.cbase !== "" ? num(S.cbase) : ownDef;
  const hasSig = kit.stat === "atk" && !!d.known && !!d.wpn, sigOn = hasSig && S.sig !== false;
  const w = kit.stat !== "atk" ? 0 : sigOn ? num(d.wpnAtk) : num(S.wpnAtk);
  return { d, own, ownDef, hasSig, sigOn, w, base: own + w };
}
// an echo's level, +0 to +25 (none saved = +25). A substat unlocks at +5, +10, +15, +20 and +25. Main stats grow
// in even steps from a fifth of their +25 value at +0 (the flat ATK / HP one too).
const echoLv = e => { const v = parseInt(e && e.lv, 10); return isNaN(v) ? 25 : Math.max(0, Math.min(25, v)); };
const subCap = e => Math.floor(echoLv(e) / 5);
const lvVal = (max, lv, flat) => { if (!(max > 0)) return ""; const v = max * (.2 + .032 * lv); return flat ? Math.round(v) : +v.toFixed(1); };
const mainAt = (e, k) => lvVal((MAINS[e.cost].find(m => m[0] === k) || [0, 0])[1], echoLv(e));
const secAt = e => lvVal(SECOND[e.cost][1], echoLv(e), true);
const fixVals = e => { if (e && SECOND[e.cost]) { e.mainV = mainAt(e, e.main); e.secV = secAt(e); } return e; };
const ECHO_LV_OPTS = Array.from({ length: 26 }, (_, j) => 25 - j).map(v => [String(v), "+" + v + (v % 5 === 0 ? DOT + (v / 5) + (v === 5 ? " substat" : " substats") : "")]);
const lvClip = e => { const cap = subCap(e); e.subs.forEach((x, j) => { if (j >= cap) { x.k = ""; x.v = ""; } }); };
const mainBox = e => `<span class="fixv main" data-tip="Set by the echo's cost, level and main stat">${e.mainV === "" ? "-" : e.mainV + "%"}</span>`;
const newEcho = cost => ({ cost, main: MAINS[cost][0][0], mainV: MAINS[cost][0][1], secV: SECOND[cost][1], subs: [0, 1, 2, 3, 4].map(() => ({ k: "", v: "" })) });
// a substat can only be on an echo once (the game never rolls the same one twice)
const subTaken = (e, k, j) => !!k && e.subs.some((s, i) => i !== j && s.k === k);
const subOptsFor = (e, j) => [["", "(empty)"], ...SUBS.filter(([k]) => !subTaken(e, k, j)).map(([k, l]) => [k, l])];
// echoes saved before that rule: a repeat is cleared (the first one stays)
const dedupeSubs = e => { let ch = false; (e && e.subs || []).forEach((s, j) => { if (subTaken({ subs: e.subs.slice(0, j) }, s.k, -1)) { s.k = ""; s.v = ""; ch = true; } }); return ch; };
let EC = {};
try { EC = JSON.parse(store.get("wuwa.echo") || "{}") || {}; } catch (e) {}
EC.chars = EC.chars || {}; EC.kits = EC.kits || {};
if (Object.values(EC.chars).map(c => [dedupeSubs(c && c.A), dedupeSubs(c && c.B)].some(Boolean)).some(Boolean)) store.set("wuwa.echo", JSON.stringify(EC));
EC.cur = EC.cur || "Jiyan";
const ecSave = () => store.set("wuwa.echo", JSON.stringify(EC));
const ecKey = () => nameKey(EC.cur);
const ecKit = () => EC.kits[ecKey()] || defaultKit(EC.cur);
function ecChar() {
  const k = ecKey();
  const c = EC.chars[k] = EC.chars[k] || { S: {}, A: newEcho(4), B: newEcho(4) };
  fixVals(c.A); fixVals(c.B);
  return c;
}
function ecNames() {
  const m = new Map();   // one entry per character, preferring the spelling used in KITS
  const add = n => { if (n && !m.has(nameKey(n))) m.set(nameKey(n), n); };
  Object.keys(KITS).forEach(add);
  Object.values((DATA && DATA.roster) || {}).forEach(v => { if (!v.weapon && !NOT_UNITS.test(v.name) && !/rover/i.test(v.name)) add(v.name); });
  Object.keys(EC.kits).forEach(k => { const c = EC.kits[k]; if (c && c.name) add(c.name); });
  add(EC.cur);
  return [...m.values()].sort((a, b) => a.localeCompare(b));
}

// sum of the stats one echo gives (element DMG only counts if it matches the character)
function echoVec(e, el) {
  const v = {};
  const add = (k, x) => {
    x = parseFloat(x);
    if (!k || !isFinite(x)) return;
    if (k.indexOf("el:") === 0) { if (k.slice(3) === el) v.elem = (v.elem || 0) + x; return; }
    v[k] = (v[k] || 0) + x;
  };
  add(e.main, e.mainV); add(SECOND[e.cost][0], e.secV === 0 ? 0 : secAt(e));   // secV 0: main stat only
  e.subs.forEach(s => add(s.k, s.v));
  return v;
}
// damage (or healing) of the build, with one echo's stats taken off and another's put on
function evalBuild(S, kit, minus, plus) {
  const g = k => num(S[k]) - (minus[k] || 0) + (plus[k] || 0);
  const st = kit.stat, base = ecBaseParts(kit, S).base;
  const total = num(S.total) - (minus[st + "F"] || 0) - base * (minus[st + "P"] || 0) / 100 + (plus[st + "F"] || 0) + base * (plus[st + "P"] || 0) / 100;
  const cr = g("cr"), cd = g("cd"), er = g("er"), heal = g("heal"), elem = g("elem");
  const sh = [["basic", num(kit.b)], ["heavy", num(kit.h)], ["skill", num(kit.s)], ["lib", num(kit.l)]];
  const sum = sh.reduce((a, x) => a + Math.max(0, x[1]), 0);
  const typed = sum ? sh.reduce((a, x) => a + Math.max(0, x[1]) * g(x[0]), 0) / sum : 0;
  const crit = 1 + Math.min(100, Math.max(0, cr)) / 100 * (cd / 100 - 1);
  let out;
  if (kit.role === "heal") out = total * (1 + heal / 100);
  else out = total * (1 + (elem + typed) / 100) * crit;
  // one hit of each attack type at a 100% multiplier (average crit, before enemy DEF and RES)
  const types = sh.map(([k, share]) => ({ k, share: sum ? Math.max(0, share) / sum * 100 : 0, own: g(k), bonus: elem + g(k), hit: total * (1 + (elem + g(k)) / 100) * crit }));
  return { out, total, cr, cd, er, heal, elem, dmg: elem + typed, types };
}

// ---------- Sonata sets: which piece counts give a bonus, what it does, and which bonuses are plain stats
const setFx = n => (n && DATA && DATA.setFx && DATA.setFx[n]) || null;
function setTiers(n) {   // e.g. [2, 5] for Havoc Eclipse, [3] for Dream of the Lost
  const fx = setFx(n);
  if (fx) { const t = Object.keys(fx).map(Number).filter(x => x > 0).sort((a, b) => a - b); if (t.length) return t; }
  const p = (SONATAS.find(s => s[0] === n) || [n, 2])[1];
  return p === 2 ? [2, 5] : [p];
}
const FX_STAT = [[/^(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG( Bonus)?$/i, s => "el:" + s.split(" ")[0][0].toUpperCase() + s.split(" ")[0].slice(1).toLowerCase()],
  [/^ATK$/i, "atkP"], [/^HP$/i, "hpP"], [/^DEF$/i, "defP"], [/^Energy Regen$/i, "er"], [/^Healing( Bonus)?$/i, "heal"],
  [/^Crit\.? Rate$/i, "cr"], [/^Crit\.? DMG$/i, "cd"], [/^Basic Attack DMG( Bonus)?$/i, "basic"], [/^Heavy Attack DMG( Bonus)?$/i, "heavy"],
  [/^Resonance Skill DMG( Bonus)?$/i, "skill"], [/^Resonance Liberation DMG( Bonus)?$/i, "lib"]];
// a bonus that is only stats with no condition ("Havoc DMG +10%.") becomes a stat vector; anything else returns null
function fxVec(text, el) {
  const parts = String(text || "").trim().replace(/\.$/, "").split(/\.\s+|;\s*|,\s*(?:and\s+)?|\s+and\s+/);
  const v = {};
  for (const p of parts) {
    const m = /^(.+?)\s*\+\s*(\d+(?:\.\d+)?)%$/.exec(p.trim());
    const hit = m && FX_STAT.find(([re]) => re.test(m[1].trim()));
    if (!hit) return null;
    const k = typeof hit[1] === "function" ? hit[1](m[1].trim()) : hit[1];
    if (k.indexOf("el:") === 0) { if (k.slice(3) === el) v.elem = (v.elem || 0) + parseFloat(m[2]); }
    else v[k] = (v[k] || 0) + parseFloat(m[2]);
  }
  return v;
}
const addVec = (a, b) => { const o = Object.assign({}, a); Object.entries(b || {}).forEach(([k, x]) => o[k] = (o[k] || 0) + x); return o; };
// a build's Sonata pieces as the game counts them: a second copy of the same echo doesn't count toward its set
function setPieces(echoes) {
  const seen = new Set();
  return (echoes || []).filter(q => { if (!q || !q.set) return false; if (!q.echo) return true; const k = q.set + "|" + q.echo; if (seen.has(k)) return false; seen.add(k); return true; }).map(q => ({ n: q.set, c: 1 }));
}
// echoes worn twice (or more) with a set: names, for a warning
function dupEchoes(echoes) {
  const c = {}; (echoes || []).forEach(q => { if (q && q.set && q.echo) c[q.echo] = (c[q.echo] || 0) + 1; });
  return Object.keys(c).filter(k => c[k] > 1);
}
const dupWarn = echoes => dupEchoes(echoes).map(n => { const x = echoByName(n); return `Two ${x ? x.n : n}: the game counts the same echo only once toward its Sonata set, so one of them adds nothing to the set bonus. Swap one for a different echo of that set.`; });
function setCounts(list) { const c = {}; list.forEach(x => { const k = num(x.c); if (x.n && k > 0) c[x.n] = (c[x.n] || 0) + k; }); return c; }
const onTiers = cnt => Object.entries(cnt).flatMap(([n, c]) => setTiers(n).filter(t => c >= t).map(t => [n, t]));
// echoes whose set adds nothing (past a 3-piece set's 3rd, or 3-4 pieces of a 2/5-piece set)
function setWaste(cnt) {
  const notes = [], total = Object.values(cnt).reduce((a, x) => a + x, 0);
  if (total > 5) notes.push(`That's ${total} echoes, but a Resonator only wears 5.`);
  Object.entries(cnt).forEach(([n, c]) => {
    const tiers = setTiers(n), max = tiers[tiers.length - 1], used = tiers.filter(t => t <= c).pop() || 0;
    if (c > max) notes.push(`${n} only has a ${tiers.join("- and ")}-piece bonus, so ${c - max} of these ${c} echoes ${c - max === 1 ? "gives" : "give"} nothing from the set.`
      + (max === 3 ? ` The usual setup is 3 ${n} + 2 echoes of a 2-piece set, so both bonuses are on.` : ""));
    else if (used && c > used) notes.push(`${c} ${n}: the ${used}-piece bonus is on and the next one needs ${tiers.find(t => t > c)}, so ${c - used} of them ${c - used === 1 ? "gives" : "give"} nothing from the set yet.`);
  });
  return notes;
}

const fld = (path, label, val, opts = {}) => `<label class="field">${opts.help ? labelQ(label, opts.help) : `<span title="${esc(label)}">${label}</span>`}<input class="inp" type="number" step="any" data-p="${path}" value="${esc(val == null ? "" : val)}" placeholder="${opts.ph || ""}"></label>`;
const sel = (path, options, val, attrs = "", opts = {}) => csel(`data-p="${path}" ${attrs}`, options, val, opts);

function renderEchoKit() {
  const kit = ecKit(), names = ecNames();
  const status = !kit.known && !EC.kits[ecKey()] ? `<p class="note warn" style="margin:0 0 16px">I don't know ${esc(EC.cur)}'s kit (they came out after what I know about the game). Set how they deal damage below; it's saved for next time.</p>`
    : "";
  // source links in one short row; what they mean is in the "?" by the title
  const g8id = (g8Char(EC.cur) || {}).id;
  const links = [g8id ? g8Btn(g8id) : "",
    officialReview(EC.cur) ? wwBtn(officialReview(EC.cur)) : ""].filter(Boolean);
  const src = `the damage types in ${EC.cur}'s recommended substats`;
  const kitHelp = (KITS[EC.cur] || g8Shares(EC.cur)) && !EC.kits[ecKey()] ? `Defaults: ${src}${g8Er(EC.cur) ? ", and the recommended Energy Regen" : ""}. Change them if you build ${EC.cur} differently.`
    : EC.kits[ecKey()] ? `You changed ${EC.cur}'s kit; it's saved. "Reset to default" brings back the default values.`
    : `Set how ${EC.cur} deals damage; it's saved for next time.`;
  const dmg = kit.role === "heal" ? "" : `<h3 style="margin-top:20px">Where their damage comes from (%)</h3>
    <div class="form">${fld("kit.b", "Basic Attack", kit.b)}${fld("kit.h", "Heavy Attack", kit.h)}${fld("kit.s", "Resonance Skill", kit.s)}${fld("kit.l", "Resonance Liberation", kit.l)}</div>`;
  $("ecKit").innerHTML = `<div class="panel-head"><h2 class="hq">Character${qi(kitHelp)}</h2>${EC.kits[ecKey()] ? `<button class="lnk" id="ecKitReset">Reset to default</button>` : ""}</div>
    <div class="form" style="margin-bottom:16px"><div class="field" style="grid-column:1/-1"><span>Resonator</span>${sel("cur", names.map(n => [n, n + (KITS[n] || EC.kits[nameKey(n)] ? "" : "  (set up)")]), EC.cur, 'data-re="1"')}</div></div>
    ${links.length ? `<div class="src-links">${links.join("")}</div>` : ""}${status}
    <div class="form">
      <div class="field"><span>Element</span>${sel("kit.el", ELEMENTS.map(e => [e, e]), kit.el, 'data-re="1"', { icon: typeIcon })}</div>
      <div class="field"><span>Scales with</span>${sel("kit.stat", [["atk", "ATK"], ["hp", "HP"], ["def", "DEF"]], kit.stat, 'data-re="1"')}</div>
      <div class="field"><span>Role</span>${sel("kit.role", [["dps", "Damage"], ["heal", "Healing"]], kit.role, 'data-re="1"')}</div>
      ${fld("kit.er", "Energy Regen goal %", kit.er, { ph: "optional", help: "The result warns you if a swap drops Energy Regen below this, so their Liberation may not be ready on rotation." + (g8Er(EC.cur) ? "\n\n" + g8Er(EC.cur) + "% is recommended for " + EC.cur + "." : "") })}
    </div>${dmg}`;
  if ($("ecKitReset")) $("ecKitReset").onclick = () => { delete EC.kits[ecKey()]; ecSave(); renderEchoes(); };
}
function renderEchoStats() {
  const kit = ecKit(), S = ecChar().S, sl = SCALE_LABEL[kit.stat];
  // Base: the character's Lv 90 stat, filled in; ATK scalers get a signature-weapon switch (off = type your weapon's ATK)
  const B = ecBaseParts(kit, S);
  const ownVal = S.cbase != null && S.cbase !== "" ? S.cbase : (B.ownDef || "");
  let base = `<div class="field">${labelQ("Base " + sl, "", "ecBaseQ")}
    <input class="inp" type="number" step="any" data-p="S.cbase" value="${esc(ownVal)}" placeholder="Lv 90 ${sl}">`;
  if (kit.stat === "atk") {
    if (B.hasSig) base += `<button type="button" class="sw" role="switch" aria-checked="${B.sigOn}" data-sw="sig"><i></i><span>${B.d.sig ? "Signature weapon" : "Best weapon"}<small>${esc(B.d.wpn)} +${fmt(B.d.wpnAtk)} ATK</small></span></button>`;
    if (!B.sigOn) base += `<input class="inp" type="number" step="any" data-p="S.wpnAtk" value="${esc(S.wpnAtk == null ? "" : S.wpnAtk)}" placeholder="Your weapon's ATK">`;
  }
  base += `</div>`;
  const rows = [["total", "Total " + sl], ["cr", "Crit Rate %"], ["cd", "Crit DMG %"]];
  if (kit.role === "heal") rows.push(["heal", "Healing Bonus %"]);
  else rows.push(["elem", kit.el + " DMG Bonus %"], ["basic", "Basic Attack DMG %"], ["heavy", "Heavy Attack DMG %"], ["skill", "Resonance Skill DMG %"], ["lib", "Resonance Liberation DMG %"]);
  rows.push(["er", "Energy Regen %"]);
  // first visit with an empty sheet: take the stats from their build card if it has them
  const bb = BUILDS[ecKey()];
  if (ecBuild() && !["total", "cr", "cd", "elem", "er"].some(k => S[k] !== "" && S[k] != null)) { fillFromBuild(S, kit, bb); ecSave(); }
  // the Sonata sets worn on all 5 echoes; filled from their build card the first time if there is one
  if (!S.sets) {
    const bb = BUILDS[ecKey()], cnt = bb ? setCounts(setPieces(bb.echoes)) : {};
    S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, c]) => ({ n, c: String(c) }));
  }
  while (S.sets.length < 3) S.sets.push({ n: "", c: "" });
  const REC = recSets(EC.cur);
  const setRows = S.sets.slice(0, 3).map((x, i) => `<div class="erow sets">${sel(`S.sets.${i}.n`, recFirst([["", "(none)"], ...SONATAS.map(([n]) => [n, n])], REC), x.n, "", { search: true, icon: setIconSrc, rec: REC })}
    ${sel(`S.sets.${i}.c`, [["", "Pieces"], ...[1, 2, 3, 4, 5].map(k => [String(k), k + (k === 1 ? " echo" : " echoes")])], x.c)}</div>`).join("");
  $("ecStats").innerHTML = `<div class="panel-head"><h2 class="hq">Current Stats${qi("Copy these from the character's Attributes screen, wearing the echo you're thinking of replacing." + (bb ? "\n\n\"Fill from build\" copies the stats and Sonata sets from their build card: the ones you typed there, else the ones worked out from its weapon, echoes and skill tree." : ""))}</h2>
      ${ecBuild() ? `<button class="btn-sm" data-fillb>Fill from build</button>` : ""}</div>
    <div class="form">${base}${rows.map(([k, l, o]) => fld("S." + k, l, S[k], o || {})).join("")}</div>
    <h3 class="hq" style="margin-top:20px">Sonata sets you're wearing${qi("Count all 5 echoes, including the one you're thinking of replacing. Filled in from their build card if you made one.\n\nA set's bonus turns on at its piece count: most sets at 2 and 5, some at 3 (like Dream of the Lost) or 1. Pieces past that do nothing.")}</h3>
    ${setRows}<div id="ecSetNote"></div>`;
}
// the resonator's build card (Collection > click them), if it has anything filled in
// a cost change keeps the main stat when the new cost can have it
const keepMain = (e, k) => { if (k && (MAINS[e.cost] || []).some(m => m[0] === k)) setMain(e, k); return e; };
const ecBuild = () => { const bb = BUILDS[ecKey()]; return bb && bb.echoes && bb.echoes.some(q => q.echo || q.set || q.subs.some(s => s.k)) ? bb : null; };
const buildHasStats = bb => !!(bb && bb.stats && Object.values(bb.stats).some(v => v !== "" && v != null));
const buildCalcFor = (key, b) => { try { const I = buildInfoFor(key, b); return calcStats(I.name, b, I.wr, I.el); } catch (e) { return {}; } };
// copy a build's stats and sets into the checker (Total = the stat the kit scales with): the stats typed on the build,
// else the ones worked out from its weapon, echoes and skill tree (the grey numbers on the Build page)
function fillFromBuild(S, kit, bb) {
  const ty = bb.stats || {}, typed = k => ty[k] !== "" && ty[k] != null;
  let C = {}; try { const I = buildInfoFor(ecKey(), bb); C = calcStats(I.name, bb, I.wr, I.el); } catch (e) { }
  const st = {}; Object.keys(Object.assign({}, C, ty)).forEach(k => { st[k] = typed(k) ? ty[k] : C[k]; });
  const map = { total: st[kit.stat], cr: st.cr, cd: st.cd, elem: st.elem, heal: st.heal, er: st.er, basic: st.basicD, heavy: st.heavyD, skill: st.skillD, lib: st.libD };
  Object.entries(map).forEach(([k, v]) => { if (v !== "" && v != null) S[k] = v; });
  const cnt = setCounts(setPieces(bb.echoes));
  if (Object.keys(cnt).length) S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, c]) => ({ n, c: String(c) }));
}
function renderEchoCard(which) {
  const e = ecChar()[which], kit = ecKit();
  const sec = SECOND[e.cost];
  // Equipped Echo: pick one of the five echoes on their build card instead of typing it again
  const bb = which === "A" ? ecBuild() : null;
  const fromRow = bb ? `<h3 class="hq">From ${esc(EC.cur)}'s build${qi("Click one of the echoes on their build card to fill this one in. You can still change anything after.\n\nIf the New Echo comes out better, press Equip on it: it goes on their build in place of this one, and the two cards trade places. Stats typed on the build move by the difference.")}</h3>
    <div class="bd-slots ec-from">${bb.echoes.map((q, i) => {
      const xi = echoByName(q.echo), si = setIconSrc(q.set);
      return `<div class="bd-slotw ${e.from === i ? "on" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${e.from === i ? "on" : ""}" data-from="${i}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (i + 1)) + (q.set ? DOT + q.set : ""))}">
        ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">${q.cost}</span>`}<span class="cost">${q.cost}</span>
        ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</button><span>CV ${echoCV(q).toFixed(1)}</span></div>`;
    }).join("")}</div>` : "";
  // which echo it is: any echo that can have its Sonata set, 4-costs first
  const eOpts = [["", "Not picked"], ...echoList().filter(x => !e.set || !(x.s || []).length || x.s.includes(e.set) || x.n === e.echo)
    .sort((a, b) => b.c - a.c || a.n.localeCompare(b.n)).map(x => [x.n, x.n + "  (Cost " + x.c + ")"])];
  // New Echo: put it on the build in place of the equipped one (when that one came from the build)
  const eqB = which === "B" ? ecBuild() : null, eA = ecChar().A, slot = eqB && eA.from != null ? eqB.echoes[eA.from] : null;
  const room = slot ? costRoom(eqB, eA.from) : 0, hasSubs = e.subs.some(x => x.k);
  const eqTip = !slot ? "" : +e.cost > room ? `A ${e.cost}-cost echo doesn't fit: ${EC.cur}'s other echoes leave room for cost ${room}.`
    : !e.echo ? "Pick which echo it is first." : !hasSubs ? "Add its substats first."
    : `Puts this echo on ${EC.cur}'s build in place of ${eA.echo || "echo " + (eA.from + 1)}, and moves that one here so you can compare back. Undo is at the bottom of the page for a few seconds.`;
  const equip = slot ? `<button class="btn-sm go" data-equip${+e.cost <= room && e.echo && hasSubs ? "" : " disabled"} data-tip="${esc(eqTip)}">Equip on ${esc(EC.cur)}</button>` : "";
  $("ec" + which).innerHTML = `<div class="panel-head"><h2>${which === "A" ? "Equipped Echo" : "New Echo"}</h2><div class="hq"><span class="note" id="ecWorth${which}"></span>${equip}<button class="btn-sm" data-clear="${which}">Clear</button></div></div>
    ${fromRow}<h3>Echo</h3>${sel(which + ".echo", eOpts, e.echo || "", 'data-re="1"', { search: true, icon: v => { const x = echoByName(v); return (x && x.i) || ""; } })}
    <h3 class="hq" style="margin-top:16px">Main stat${qi("Set the echo's level under the cost: a substat unlocks every 5 levels, and the main stat values follow the cost, level and stat.")}</h3>
    <div class="erow three">${sel(which + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]], e.cost, 'data-re="1"')}
      ${(RM => sel(which + ".main", recFirst(MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), RM), e.main, 'data-re="1"', { search: true, rec: RM }))(recMainMap(EC.cur, ecKit().el, e.cost))}
      ${mainBox(e)}</div>
    <div class="erow three">${sel(which + ".lv", ECHO_LV_OPTS, String(echoLv(e)), 'data-re="1"')}<span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
    <h3 style="margin-top:16px">Sonata</h3>
    ${sel(which + ".set", recFirst([["", "No set"], ...SONATAS.map(([n]) => [n, n])], recSets(EC.cur)), e.set || "", "", { search: true, icon: setIconSrc, rec: recSets(EC.cur) })}
    <h3 style="margin-top:16px">Substats</h3>
    ${e.subs.map((s, i) => i >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(i + 1) * 5}</span></div></div>` : `<div class="erow">${sel(`${which}.subs.${i}.k`, subOptsFor(e, i), s.k, 'data-re="1"', { search: true })}${sel(`${which}.subs.${i}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
    `;
}
function renderEchoOut() {
  const kit = ecKit(), c = ecChar(), S = c.S;
  if ($("ecSetNote")) $("ecSetNote").innerHTML = setWaste(setCounts(S.sets || [])).map(w => `<p class="note warn" style="margin:8px 0 0">${esc(w)}</p>`).join("");
  const A = echoVec(c.A, kit.el), B = echoVec(c.B, kit.el);
  const rolls = e => e.subs.reduce((a, s) => { const d = SUBS.find(x => x[0] === s.k); return a + (d && num(s.v) > 0 ? num(s.v) / d[2] : 0); }, 0);
  const Bp = ecBaseParts(kit, S);
  const slb = SCALE_LABEL[kit.stat], who = Bp.ownDef ? EC.cur + "'s" : "Your character's";
  if ($("ecBaseQ")) $("ecBaseQ").dataset.tip = `${who} own ${slb} at Lv 90, without weapon or echoes.\n\n`
    + (kit.stat !== "atk" ? `${slb}% boosts this ${fmt(Bp.base)}.` : Bp.w > 0 ? `ATK% boosts ${fmt(Bp.base)} (${fmt(Bp.own)} + ${fmt(Bp.w)} from the weapon).` : "Turn on the signature weapon or enter your weapon's ATK below.");
  if (!(num(S.total) > 0) || !(Bp.base > 0)) {
    $("ecOut").innerHTML = `<div class="panel-head"><h2>Result</h2></div><p class="note" style="margin:0">Enter at least the character's Base and Total ${SCALE_LABEL[kit.stat]} (and their crit stats) to compare the two echoes.</p>`;
    $("ecWorthA").textContent = ""; $("ecWorthB").textContent = "";
    return;
  }
  // Sonata sets: which bonuses the swap turns off or on. Plain stat bonuses go into the numbers;
  // ones with a condition can't be a number, so they decide the verdict instead.
  const worn = setCounts(S.sets || []), aSet = c.A.set || "", bSet = c.B.set || "";
  const after = Object.assign({}, worn);
  if (aSet) after[aSet] = Math.max(0, (after[aSet] || 0) - 1);
  if (bSet) after[bSet] = (after[bSet] || 0) + 1;
  const key = ([n, t]) => n + "|" + t, tb = onTiers(worn), ta = onTiers(after);
  const lostT = tb.filter(x => !ta.some(y => key(y) === key(x))), gainT = ta.filter(x => !tb.some(y => key(y) === key(x)));
  let lostV = {}, gainV = {};
  const setChg = [...lostT.map(x => [x, false]), ...gainT.map(x => [x, true])].map(([[n, t], on]) => {
    const text = (setFx(n) || {})[t] || "", v = fxVec(text, kit.el);
    if (v) { if (on) gainV = addVec(gainV, v); else lostV = addVec(lostV, v); }
    return { n, t, on, text, plain: !!v };
  });
  const condLost = setChg.filter(x => !x.on && !x.plain), condGain = setChg.filter(x => x.on && !x.plain);
  const now = evalBuild(S, kit, {}, {}), bare = evalBuild(S, kit, A, {}), swap = evalBuild(S, kit, addVec(A, lostV), addVec(B, gainV)), mE = snapMotion($("ecOut"));
  const gain = swap.out / now.out - 1;
  const worth = x => (x >= 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
  const noun = kit.role === "heal" ? "healing" : "damage";
  $("ecWorthA").textContent = `Worth ${worth(now.out / bare.out - 1)} ${noun}${DOT}${rolls(c.A).toFixed(1)} sub rolls`;
  $("ecWorthB").textContent = `Worth ${worth(swap.out / bare.out - 1)} ${noun}${DOT}${rolls(c.B).toFixed(1)} sub rolls`;
  let verdict = gain > .005 ? ["t-good", "Swap it in"] : gain < -.005 ? ["t-bad", "Keep the equipped echo"] : ["t-mid", "About the same"];
  // a set bonus with a condition (Dream of the Lost, most 5-piece bonuses) is usually worth more than a few % of stats
  if (condLost.length) verdict = ["t-bad", "Keep the equipped echo"];
  else if (condGain.length && gain > -.05) verdict = ["t-good", "Swap it in"];
  const f1 = x => (Math.round(x * 10) / 10).toLocaleString("en-US");
  const row = (l, a, b, unit = "", o = {}) => {
    const d = b - a, cls = Math.abs(d) < .05 ? "muted" : "";
    const cell = x => o.onlyChange ? `<span class="muted">&ndash;</span>` : f1(x) + unit;
    return `<tr${o.dim ? ` class="dim"` : ""}><td>${l}${o.tip ? qi(o.tip) : ""}</td><td class="num muted">${cell(a)}</td><td class="num">${cell(b)}</td><td class="num ${cls} ${d > .05 ? "t-good" : d < -.05 ? "t-bad" : ""}">${d > 0 ? "+" : ""}${f1(d)}${unit}</td></tr>`;
  };
  // every stat the swap changes, including ones this character has no use for
  const delta = addVec(addVec(B, gainV), Object.fromEntries(Object.entries(addVec(A, lostV)).map(([k, x]) => [k, -x])));
  const TYPE_BONUS = { basic: "Basic Attack DMG Bonus", heavy: "Heavy Attack DMG Bonus", skill: "Resonance Skill DMG Bonus", lib: "Resonance Liberation DMG Bonus" };
  const dmgRows = kit.role === "heal" ? row("Healing Bonus", now.heal, swap.heal, "%") : [
    row(kit.el + " DMG Bonus", now.elem, swap.elem, "%"),
    ...now.types.map((t, i) => row(TYPE_BONUS[t.k], t.own, swap.types[i].own, "%", t.share ? {} : { dim: 1, tip: `${EC.cur}'s ${TYPE_BONUS[t.k].replace(" DMG Bonus", "")} share is 0% (set under Character), so this doesn't change their damage.` })),
    row("DMG Bonus, overall", now.dmg, swap.dmg, "%", { tip: `${kit.el} DMG Bonus plus each attack type's bonus, weighted by how much of ${EC.cur}'s damage that type deals. This is the bonus the damage % above uses.` })].join("");
  const UNUSED = { atkP: "ATK", atkF: "ATK", hpP: "HP", hpF: "HP", defP: "DEF", defF: "DEF" };
  const unusedRows = Object.entries(UNUSED).filter(([k, n]) => n.toLowerCase() !== kit.stat && Math.abs(delta[k] || 0) >= .05)
    .map(([k]) => row(STAT_LABEL[k].replace(/ %$/, k.endsWith("P") ? "%" : ""), 0, delta[k], k.endsWith("P") ? "%" : "", { dim: 1, onlyChange: 1, tip: `${EC.cur}'s damage scales with ${SCALE_LABEL[kit.stat]}, so this stat doesn't change it.` })).join("")
    + (kit.role !== "heal" && Math.abs(delta.heal || 0) >= .05 ? row("Healing Bonus", now.heal, swap.heal, "%", { dim: 1, tip: `Doesn't change ${EC.cur}'s damage.` }) : "");
  const warns = [];
  const erGoal = num(kit.er, 0);
  if (erGoal && swap.er < erGoal) warns.push(`Energy Regen drops to ${f1(swap.er)}%, below your goal of ${f1(erGoal)}%: their Liberation may not be ready on rotation.`);
  if (swap.cr > 100) warns.push(`Crit Rate would be ${f1(swap.cr)}%: anything over 100% is wasted.`);
  if (c.A.cost !== c.B.cost) warns.push(`Different cost (${c.A.cost} vs ${c.B.cost}): check the team still fits the 12-cost limit.`);
  if (B.elem == null && String(c.B.main).indexOf("el:") === 0) warns.push(`The new echo's ${STAT_LABEL[c.B.main]} doesn't match ${esc(EC.cur)}'s element (${kit.el}), so it adds nothing.`);
  const hasSets = Object.keys(worn).length > 0;
  if (hasSets && aSet && !worn[aSet]) warns.push(`The equipped echo is ${esc(aSet)}, but your sets above have no ${esc(aSet)}: add it so the swap is counted right.`);
  if (!hasSets && (aSet || bSet) && aSet !== bSet) warns.push(`Add the Sonata sets you're wearing (under Current Stats) to see what the swap does to your set bonuses.`);
  if (hasSets) setWaste(after).filter(w => !setWaste(worn).includes(w)).forEach(w => warns.push("After the swap: " + esc(w)));
  // where the change lands: one hit of each attack type now and after the swap, weighted rows first
  const TYPE_NAME = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Resonance Skill", lib: "Resonance Liberation" };
  const typeRows = kit.role === "heal" ? [] : now.types.map((t, i) => ({ t, a: swap.types[i] })).sort((x, y) => y.t.share - x.t.share);
  const pc = (a, b) => { const d = (b / a - 1) * 100; return Math.abs(d) < .05 ? `<span class="muted">0%</span>` : `<span class="${d > 0 ? "t-good" : "t-bad"}">${d > 0 ? "+" : ""}${d.toFixed(1)}%</span>`; };
  const typeHtml = typeRows.length ? `<h3 class="hq" style="margin:22px 0 10px">Damage by attack type${qi("One hit of each type with a 100% skill multiplier, using average crit, before enemy DEF and RES. Your real hits are this times the move's multiplier, so the change % is the part to look at.\n\nThe share is how much of " + EC.cur + "'s damage comes from that type (set under Character); the overall % above is these changes weighted by it.\n\nForte Circuit moves count as Basic, Heavy, Skill or Liberation DMG depending on the move, so they're inside these rows.")}</h3>
    <div class="tw"><table class="diff types"><tbody>
      <tr><td class="muted">Type</td><td class="num muted">Share</td><td class="num muted">Now</td><td class="num muted">After swap</td><td class="num muted">Change</td></tr>
      ${typeRows.map(({ t, a }) => `<tr class="${t.share ? "" : "dim"}"><td>${TYPE_NAME[t.k]}<div class="share"><i style="width:${t.share.toFixed(1)}%"></i></div></td>
        <td class="num muted">${Math.round(t.share)}%</td><td class="num muted">${fmt(Math.round(t.hit))}</td><td class="num">${fmt(Math.round(a.hit))}</td><td class="num">${pc(t.hit, a.hit)}</td></tr>`).join("")}
    </tbody></table></div>` : "";
  // what the swap does to set bonuses
  const setHtml = setChg.length ? `<div class="set-chg">${setChg.map(x => `<div class="sc ${x.on ? "on" : "off"}">
      ${setIconSrc(x.n) ? `<img src="${esc(setIconSrc(x.n))}" alt="">` : ""}<div><b>${x.on ? "Completes" : "Breaks"} ${esc(x.n)} ${x.t}-piece</b>
      <span>${esc(x.text)}${x.plain ? DOT + "counted in the numbers" : DOT + (x.on ? "a reason to swap" : "a reason to keep it")}</span></div></div>`).join("")}</div>` : "";
  $("ecOut").innerHTML = `<div class="panel-head"><h2 class="hq">Result${qi(`Damage = ${SCALE_LABEL[kit.stat]} x (1 + DMG Bonus) x average crit; healing = ${SCALE_LABEL[kit.stat]} x (1 + Healing Bonus).\n\nSonata sets: plain stat bonuses (like Havoc DMG +10%) are counted in the numbers. Bonuses with a condition (like Dream of the Lost's) can't be a number, so breaking one makes the verdict Keep, and completing one makes it Swap.\n\nNot counted: the main echo's active skill and buffs from teammates.`)}</h2></div>
    <div class="verdict"><span class="num ${verdict[0]}">${worth(gain)}</span><span class="what ${verdict[0]}">${verdict[1]}</span><span class="note">${condLost.length ? noun + " from stats, but the swap breaks a set bonus" : condGain.length && gain > -.05 ? noun + " from stats, and the swap completes a set bonus" : noun + " after swapping"}</span></div>
    <div class="tw"><table class="diff"><tbody>
      <tr><td class="muted">Stat</td><td class="num muted">Now</td><td class="num muted">After swap</td><td class="num muted">Change</td></tr>
      ${row("Total " + SCALE_LABEL[kit.stat], now.total, swap.total)}
      ${row("Crit Rate", now.cr, swap.cr, "%")}${row("Crit DMG", now.cd, swap.cd, "%")}
      ${dmgRows}
      ${row("Energy Regen", now.er, swap.er, "%")}
      ${unusedRows}
    </tbody></table></div>
    ${typeHtml}
    ${setHtml}
    ${warns.map(w => `<p class="note warn" style="margin:0 0 6px">${w}</p>`).join("")}`;
  playMotion($("ecOut"), mE);
}
// ================================================================== echo tuning simulator (just for fun)
// Odds are the ones Kuro publishes: each tune picks one of the 13 substats not already on the echo, all equally likely,
// and its value with these chances (in %, lowest value first). Crit has its own: the three lowest values are by far the
// most common, the top two only 3% each.
const ROLL_ODDS = {
  crit: [23.3333, 23.3333, 23.3333, 8, 8, 8, 3, 3],
  atkF: [6.7961, 52.4272, 37.8641, 2.9126],
  defF: [14.5631, 44.6602, 32.0388, 8.7379],
  other: [6.7961, 7.7670, 20.3883, 24.2718, 17.4757, 14.5631, 5.8252, 2.9126]
};
const rollOdds = k => k === "cr" || k === "cd" ? ROLL_ODDS.crit : ROLL_ODDS[k] || ROLL_ODDS.other;
const rollIdx = (k, v) => { const R = ROLLS[k]; if (!R) return -1; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return bi; };
// how much a roll counts, from how rare it is: the lowest value 50%, up to 100% for the top one, by the share of rolls it beats
const rollCredit = (k, v) => {
  const i = rollIdx(k, v); if (i < 0 || !(v > 0)) return 0;
  const o = rollOdds(k), below = o.slice(0, i).reduce((a, x) => a + x, 0), most = o.slice(0, o.length - 1).reduce((a, x) => a + x, 0);
  return .5 + .5 * below / most;
};
const expCredit = k => { const o = rollOdds(k), t = o.reduce((a, x) => a + x, 0); return ROLLS[k].reduce((a, x, i) => a + rollCredit(k, x) * o[i], 0) / t; };
const SIM = { last: null, busy: false, token: 0, stats: { n: 0, dc: 0, best: 0, top: 0 } };
try { Object.assign(SIM.stats, JSON.parse(localStorage.getItem("wuwa.sim") || "{}")); } catch (e) { }
function simSave() { try { localStorage.setItem("wuwa.sim", JSON.stringify(SIM.stats)); } catch (e) { } }
function simPick(w) { let r = Math.random() * w.reduce((a, b) => a + b, 0); for (let i = 0; i < w.length; i++) { r -= w[i]; if (r < 0) return i; } return w.length - 1; }
function simRoll() {
  const pool = SUBS.map(x => x[0]), out = [];
  for (let n = 0; n < 5; n++) {
    const k = pool.splice(Math.floor(Math.random() * pool.length), 1)[0], r = ROLLS[k];
    const i = simPick(rollOdds(k));
    out.push({ k, i, v: r[i], L: r.length });
  }
  return out;
}
const simTier = s => { const o = rollOdds(s.k), p = o.slice(s.i).reduce((a, x) => a + x, 0) / o.reduce((a, x) => a + x, 0); return p <= .1 ? 3 : p <= .34 ? 2 : s.i > 0 ? 1 : 0; };   // by how rare a roll this good is
const simVal = s => /%$/.test(STAT_LABEL[s.k] || "") ? s.v.toFixed(1) + "%" : String(s.v);
const simCV = list => list.reduce((a, s) => a + (s.k === "cr" ? 2 * s.v : s.k === "cd" ? s.v : 0), 0);
// rarity in general: 1 in how many tuned echoes rolls values this good or better on all five substats, each on its own odds
// (crit's included: its top values are rarer than most). Which stats it got doesn't count: any five are equally likely.
const simRarity = list => {
  let p = 1; list.forEach(x => { const o = rollOdds(x.k); p *= o.slice(x.i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: list.length, dc: list.some(x => x.k === "cr") && list.some(x => x.k === "cd") };
};
const simChip = r => rarChip(r);   // the same chip as everywhere else
function simRowHtml(s, n) {
  const lv = `<span class="lv">+${(n + 1) * 5}</span>`;
  if (!s) return `<div class="sim-row empty" data-n="${n}">${lv}<span class="k">Locked</span><span class="v">&mdash;</span><span class="pips">${"<i></i>".repeat(8)}</span></div>`;
  const pips = Array.from({ length: s.L }, (_, j) => `<i${j <= s.i ? ` class="on"` : ""}></i>`).join("");
  return `<div class="sim-row t${simTier(s)}${s.k === "cr" || s.k === "cd" ? " crit" : ""}" data-n="${n}">${lv}<span class="k">${esc(STAT_LABEL[s.k].replace(/ %$/, ""))}</span><span class="v">${simVal(s)}</span><span class="pips">${pips}</span></div>`;
}
function simSideHtml(list) {
  const st = SIM.stats, cv = list ? simCV(list) : 0, r = list ? simRarity(list) : null;
  const rk = !list ? `<span class="note">Press Tune to roll an echo.</span>`
    : `${simChip(r)}<span class="note">1 in ${fmtOdds(r.n)} echoes</span>`;
  return `<div class="sim-cv"><span class="num">${cv.toFixed(1)}</span><span class="what">Crit Value</span></div>
    <div class="sim-rk">${rk}</div>
    <div class="kv"><span>Echoes tuned</span><b>${st.n.toLocaleString("en-US")}</b></div>
    <div class="kv"><span>Tuners used</span><b>${(st.n * 50).toLocaleString("en-US")}</b></div>
    <div class="kv"><span>Double crits</span><b>${st.dc.toLocaleString("en-US")}${st.n ? ` (${(st.dc / st.n * 100).toFixed(1)}%)` : ""}</b></div>
    <div class="kv"><span>Top rolls</span><b>${st.top.toLocaleString("en-US")}</b></div>
    <div class="kv g"><span>Best Crit Value</span><b>${st.best.toFixed(1)}</b></div>`;
}
function renderSim() {
  const box = $("ecSim"); if (!box) return;
  SIM.token++; SIM.busy = false;
  const list = SIM.last;
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Echo Tuning Simulator${qi("Just for fun: rolls a +25 echo's five substats, like tuning it in game.\n\nOdds are the ones the game publishes:\n- Each substat is one of the 13 that isn't on the echo yet, all equally likely (Crit Rate and Crit DMG together: about 13% of echoes).\n- Values come in fixed steps. Crit Rate and Crit DMG land on one of their three lowest values 70% of the time, and on each of the top two only 3%. Other stats are most often in the middle, with the top value about 3% (flat DEF 9%).\n\nThe rarity chip uses the same tiers as the Echoes pages: how many tuned echoes it takes to roll values this good on all five substats. Which stats it got doesn't count, since any five are equally likely.\n\nCrit Value = Crit Rate x 2 + Crit DMG. The bars show which step each value rolled; gold is the top roll.")}</h2>
    <div class="sim-btns"><button class="btn-sm" data-simreset>Reset stats</button><button class="btn-pri" data-tune>Tune</button></div></div>
    <div class="sim"><div class="sim-echo">${[0, 1, 2, 3, 4].map(n => simRowHtml(list && list[n], n)).join("")}</div><div class="sim-side">${simSideHtml(list)}</div></div>`;
  renderSimTop();
}
// your top 10: the rarest echoes rolled here (by the rarity chip), kept between visits; rarer ones push the rest out
const simFromTop = e => e.s.filter(([k, i]) => ROLLS[k] && ROLLS[k][i] != null).map(([k, i]) => ({ k, i, v: ROLLS[k][i], L: ROLLS[k].length }));
function simTopAdd(list) {
  const st = SIM.stats, r = simRarity(list); if (!r) return -1;
  const e = { s: list.map(x => [x.k, x.i]), n: r.n, cv: +simCV(list).toFixed(1), at: st.n };
  st.top10 = (st.top10 || []).concat([e]).sort((a, b) => b.n - a.n || b.cv - a.cv).slice(0, 10);
  return st.top10.indexOf(e);
}
if (SIM.stats.top10) { SIM.stats.top10 = SIM.stats.top10.filter(e => simFromTop(e).length === 5); SIM.stats.top10.forEach(e => { e.n = simRarity(simFromTop(e)).n; }); SIM.stats.top10.sort((a, b) => b.n - a.n || b.cv - a.cv); }
function renderSimTop(T, hl) {
  const box = $("ecSimTop"); if (!box) return;
  T = T || SIM.stats.top10 || [];
  const help = "The 10 rarest echoes you've tuned here, rarest first, by the same rarity chip as the simulator: how lucky all five rolled values are. A rarer one pushes the 10th out.\n\nClick one to look at it in the simulator again. Reset stats clears this too.";
  const rows = T.map((e, j) => {
    const l = simFromTop(e), r = simRarity(l);
    const subs = l.map(s => `<span class="rk-sub t${simTier(s)}${s.k === "cr" || s.k === "cd" ? " crit" : ""}">${esc(STAT_LABEL[s.k].replace(/ %$/, ""))} <b>${simVal(s)}</b></span>`).join("");
    return `<div class="rk-row${j === hl ? " new" : ""}" role="button" tabindex="0" data-simtop="${j}" title="Show it in the simulator">
      <span class="rk-n">${j + 1}</span><span class="rk-subs">${subs}</span>
      <span class="st-cv"><small>CV</small> <b>${e.cv.toFixed(1)}</b></span>
      <span class="rk-rar">${simChip(r)}<span class="rk-odds"><small>1 in</small> ${fmtOdds(r.n)}</span></span></div>`;
  }).join("");
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Your top 10${qi(help)}</h2><span class="note">${T.length ? T.length + " of 10" : ""}</span></div>
    ${rows ? `<div class="rk-list sim-top">${rows}</div>` : `<div class="empty" style="text-align:center">Your rarest rolls land here. Press Tune to start.</div>`}`;
  if (hl >= 0) { const n = box.querySelector(".rk-row.new"); if (n) popIn([n]); }
}
function simTune() {
  if (SIM.busy) return;
  const list = simRoll(), st = SIM.stats, cv = simCV(list);
  st.n++; if (list.some(s => s.k === "cr") && list.some(s => s.k === "cd")) st.dc++;
  st.top += list.filter(s => s.i === s.L - 1).length; st.best = Math.max(st.best, cv);
  const oldTop = (st.top10 || []).slice(), hi = simTopAdd(list); simSave();
  SIM.last = list; renderSim();
  const box = $("ecSim"), btn = box.querySelector("[data-tune]"), side = box.querySelector(".sim-side");
  if (REDUCED) { renderSimTop(null, hi); return; }
  renderSimTop(oldTop);   // the new one joins the top 10 once it's revealed
  const tok = ++SIM.token; SIM.busy = true; btn.disabled = true; btn.textContent = "Tuning...";
  // hide what's coming, then reveal one slot at a time with a quick shuffle of names first
  const rows = [...box.querySelectorAll(".sim-row")], finals = rows.map(r => r.outerHTML);
  rows.forEach((r, n) => r.outerHTML = simRowHtml(null, n));
  const sideHtml = side.innerHTML, cvEl = side.querySelector(".sim-cv .num"), gEl = side.querySelector(".sim-rk");
  cvEl.textContent = "0.0"; if (gEl) gEl.style.visibility = "hidden";
  const names = SUBS.map(x => x[1].replace(/ %$/, ""));
  let run = 0;
  const step = n => {
    if (tok !== SIM.token) return;
    if (n >= 5) {
      SIM.busy = false; btn.disabled = false; btn.textContent = "Tune";
      const cvNow = side.querySelector(".sim-cv .num").textContent;
      side.innerHTML = sideHtml;
      tweenText(side.querySelector(".sim-cv .num"), cvNow);
      const g = side.querySelector(".sim-rk"); if (g) replayClass(g, "pop");
      renderSimTop(null, hi);
      return;
    }
    const row = box.querySelector(`.sim-row[data-n="${n}"]`);
    row.classList.remove("empty"); row.classList.add("spin");
    const k = row.querySelector(".k"), t0 = performance.now();
    const shuffle = () => {
      if (tok !== SIM.token) return;
      if (performance.now() - t0 < 320) { k.textContent = names[(run++ * 7 + n) % names.length]; setTimeout(shuffle, 55); return; }
      const tmp = document.createElement("div"); tmp.innerHTML = finals[n];
      const fin = tmp.firstElementChild; row.replaceWith(fin); replayClass(fin, "hit");
      const part = list.slice(0, n + 1), el = side.querySelector(".sim-cv .num"), from = el.textContent;
      el.textContent = simCV(part).toFixed(1); tweenText(el, from);
      setTimeout(() => step(n + 1), 140);
    };
    shuffle();
  };
  step(0);
}
function renderEchoes() {
  renderEchoKit(); renderEchoStats(); renderEchoCard("A"); renderEchoCard("B"); renderEchoOut();
}
// ---------- Echoes page tabs: the Swap Checker, the Rarest Echoes and Best Builds leaderboards, the Tuning Simulator
const ecTab = { t: ["find", "rare", "best", "td", "bag", "tune"].includes(store.get("wuwa.ecTab")) ? store.get("wuwa.ecTab") : "swap" };
const EC_SUB = { swap: "Should you swap an echo? Compares the one a character is wearing with another, using their real stats.",
  find: "Echoes worth trading between your resonators: who gains, who gives up, and how much.",
  rare: "Your echoes ranked: how useful they are to whoever wears them, and how lucky.",
  best: "Your resonators ranked by their five echoes: how useful they are, and how lucky.",
  td: "Which echo to use a Transducer on, the odds it pays off, and what the Coral would buy in pulls instead.",
  bag: "Echoes you own but aren't wearing: add them here and the Swap Finder and Transducer check them too.",
  tune: "Tune echoes for fun with the game's real odds, and see how lucky each one comes out." };
const EC_POP = { swap: "#ecSwap > *", find: "#ecFind .sf-card, #ecFind .empty", rare: "#ecRare .rk-card, #ecRare .rk-row", best: "#ecBest .rk-card, #ecBest .bb-row", td: "#ecTd .rk-st, #ecTd .td-row", bag: "#ecBag .bd-slotw, #ecBag .bd-edit, #ecBag .empty", tune: "#ecSimBox > *" };
function renderEchoPage() {
  const T = ecTab.t, mT = snapMotion($("ecTabs"));
  $("ecTabs").querySelectorAll(".pill").forEach(x => x.classList.toggle("on", x.dataset.t === T));
  playMotion($("ecTabs"), mT);
  $("ecBagBtn").classList.toggle("on", T === "bag"); $("ecBagBtn").querySelector(".ec-bag-n").textContent = BAG.length || "";
  $("ecSwap").hidden = T !== "swap"; $("ecFindBox").hidden = T !== "find"; $("ecRareBox").hidden = T !== "rare"; $("ecBestBox").hidden = T !== "best"; $("ecTdBox").hidden = T !== "td"; $("ecBagBox").hidden = T !== "bag"; $("ecSimBox").hidden = T !== "tune"; $("ecSub").textContent = EC_SUB[T];
  if (T === "find") renderFind(); else if (T === "rare") renderRare(); else if (T === "best") renderBest(); else if (T === "td") renderTd(); else if (T === "bag") renderBag(); else if (T === "tune") renderSim(); else renderEchoes();
}
function ecGo(t) {
  if (ecTab.t === t) return;
  ecTab.t = t; store.set("wuwa.ecTab", t); renderEchoPage();
  popIn(document.querySelectorAll(EC_POP[t]));
}
$("ecTabs").querySelectorAll(".pill").forEach(b => b.onclick = () => ecGo(b.dataset.t));
$("ecBagBtn").onclick = () => ecGo("bag");

// ---------- swap finder: echoes worth trading between two resonators. Only trades the game allows as they stand: the
// same cost, every Sonata bonus both builds have stays, each main stat recommended for its new wearer, main echoes (the
// first slot) stay put, and two Rover elements never trade. A quick pass grades every echo for everyone on their own stats,
// then the best trades are graded again on the actually swapped builds (their stats move with the trade).
const sf = { mode: store.get("wuwa.sfMode") === "all" ? "all" : "safe", who: "", all: false, hl: "", open: new Set() };
const sfMoveId = x => x.bag != null ? "b" + x.bag + "." + x.s[0].X.key : "";
const SF_TOL = 0.005;   // a build moving less than half a percent counts as staying the same
const SWAP_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M7 4 3 8l4 4"/><path d="M3 8h13"/><path d="m17 20 4-4-4-4"/><path d="M21 16H8"/></svg>';
function sfSearch() {
  const B = gradedCtx(), keys = Object.keys(B), E = [], out = bagMoves(B);
  keys.forEach(key => B[key].b.echoes.forEach((q, i) => { if (i > 0 && B[key].GR[i]) E.push({ key, i, q }); }));
  if (keys.length < 2 || E.length < 2) return { list: out.sort((a, b) => b.tot - a.tot), n: keys.length };
  // quick pass: every movable echo graded for every resonator at once
  const M = {};
  keys.forEach(key => {
    const x = B[key]; M[key] = E.map(() => 0);
    try {
      const fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: E.map(e => e.q), real: x.b.echoes }), x.kit, x.P);
      E.forEach((e, n) => { const f = fit.find(y => y.i === n); M[key][n] = f && isFinite(f.score) ? f.score : 0; });
    } catch (er) { }
  });
  const cand = [];
  E.forEach((ea, na) => E.forEach((eb, nb) => {
    if (nb <= na || ea.key === eb.key || +ea.q.cost !== +eb.q.cost) return;
    const A = B[ea.key], Z = B[eb.key];
    if (A.rover && Z.rover) return;
    const est = (M[ea.key][nb] - A.GR[ea.i][2] + M[eb.key][na] - Z.GR[eb.i][2]) / 5;
    if (est <= 0.002 || !mainFits(A, eb.q, ea.q) || !mainFits(Z, ea.q, eb.q)) return;
    const nA = A.b.echoes.slice(), nZ = Z.b.echoes.slice(); nA[ea.i] = eb.q; nZ[eb.i] = ea.q;
    if (!sfKeeps(A.b.echoes, nA) || !sfKeeps(Z.b.echoes, nZ) || !sfNoDup(A.b.echoes, nA) || !sfNoDup(Z.b.echoes, nZ)) return;
    cand.push({ ea, eb, est, nA, nZ });
  }));
  cand.sort((a, b) => b.est - a.est);
  // exact pass: both builds graded again after the trade
  cand.slice(0, 160).forEach(c => {
    const A = B[c.ea.key], Z = B[c.eb.key];
    try {
      const bA = Object.assign({}, A.b, { echoes: c.nA }), bZ = Object.assign({}, Z.b, { echoes: c.nZ });
      const GA = echoGrades(buildInfoFor(A.key, bA), bA), GZ = echoGrades(buildInfoFor(Z.key, bZ), bZ);
      const uA = GA.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, uZ = GZ.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5;
      const s1 = { X: A, i: c.ea.i, give: c.ea.q, get: c.eb.q, g0: A.GR[c.ea.i], g1: GA[c.ea.i], u: uA, d: uA - A.use };
      const s2 = { X: Z, i: c.eb.i, give: c.eb.q, get: c.ea.q, g0: Z.GR[c.eb.i], g1: GZ[c.eb.i], u: uZ, d: uZ - Z.use };
      if (s1.d + s2.d > 0.002) out.push({ s: s1.d >= s2.d ? [s1, s2] : [s2, s1], tot: s1.d + s2.d });
    } catch (er) { }
  });
  return { list: out.sort((a, b) => b.tot - a.tot), n: keys.length };
}
function renderFind() {
  const box = $("ecFind"), R = sfSearch(), safe = sf.mode === "safe";
  const inMode = R.list.filter(x => !safe || x.s.every(y => y.d >= -SF_TOL));
  const owners = [...new Map(inMode.flatMap(x => x.s.map(y => [y.X.key, y.X.I]))).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (sf.who && !owners.some(([k]) => k === sf.who)) sf.who = "";
  const hlAt = sf.hl ? inMode.findIndex(x => sfMoveId(x) === sf.hl) : -1;
  if (hlAt >= 0) { sf.who = ""; if (hlAt >= 12) sf.all = true; }
  const l = sf.who ? inMode.filter(x => x.s.some(y => y.X.key === sf.who)) : inMode, shown = sf.all ? l : l.slice(0, 12);
  const pc = v => gPct(v) + "%";
  const dl = d => { const v = d * 100; return Math.abs(v) < 0.05 ? ["eq", "&plusmn;0"] : [v > 0 ? "up" : "dn", (v > 0 ? "+" : "&minus;") + (Math.abs(v) < 1 ? Math.abs(v).toFixed(1) : Math.round(Math.abs(v)))]; };
  const ic = q => { const xi = echoByName(q.echo), si = setIconSrc(q.set);
    return `<span class="bd-slot has"${echoTip(q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const en = q => { const xi = echoByName(q.echo); return bagBlank(q) ? "Empty slot" : esc(xi ? xi.n : "Cost " + q.cost + " echo"); };
  const gr = g => g ? `<span class="sf-g">${gradePill(g)}<small>${pc(g[2])}</small></span>` : `<span class="sf-g"><small>-</small></span>`;
  // an echo row opens to its full stats (dimmed: substats the resonator on that side doesn't use); open rows stay open
  const WT = {}, wantOf = X => !X ? null : WT[X.key] !== undefined ? WT[X.key] : (WT[X.key] = (() => { try { return echoWants(X.I, X.b); } catch (e) { return null; } })());
  const CHEV = '<svg class="sf-chev" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>';
  const det = (q, X, k) => { if (bagBlank(q)) return ["", "", ""]; const on = sf.open.has(k);
    return [` role="button" tabindex="0" aria-expanded="${on}" data-sfo="${esc(k)}"`, CHEV, `<div class="sf-det${on ? " on" : ""}" data-sfd="${esc(k)}"><div>${echoStatsHTML(q, wantOf(X), true)}</div></div>`]; };
  const side = (y, k) => { const [c, t] = dl(y.d), d0 = det(y.give, y.X, k + "|out"), d1 = det(y.get, y.X, k + "|in");
    return `<div class="sf-side">
      <div class="sf-who">${avatar(avName(y.X.I), y.X.I.q)}<span class="sf-nm"><b>${esc(y.X.I.name)}</b><small data-tip="Their build's usefulness: the average of their five echo grades">Build ${pc(y.X.use)} &rarr; ${pc(y.u)}</small></span><span class="sf-d ${c}">${t}</span></div>
      <div class="sf-ec out"${d0[0]}>${ic(y.give)}<span class="sf-en"><small>Gives</small><b>${en(y.give)}</b></span>${gr(y.g0)}${d0[1]}</div>${d0[2]}
      <div class="sf-ec in"${d1[0]}>${ic(y.get)}<span class="sf-en"><small>Gets</small><b>${en(y.get)}</b></span>${gr(y.g1)}${d1[1]}</div>${d1[2]}</div>`; };
  // a bag move: the resonator on the left, the bag on the right (it gives the echo and gets back the one it replaces)
  const bagCard = (x, a, tt) => { const k = sfMoveId(x), b0 = det(a.get, null, k + "|1|out"), b1 = det(a.give, null, k + "|1|in");
    return `<div class="sf-card${sf.hl && k === sf.hl ? " hl" : ""}" data-sfk="${esc(k)}">${side(a, k + "|0")}
      <div class="sf-mid"><span class="sf-swap bag">${BAG_SVG}</span><b class="sf-tot up">${tt}</b><small>from your bag</small>
        <button class="btn-sm go" data-sfb="${x.bag}|${esc(a.X.key)}|${a.i}" data-tip="Put this echo from your bag on ${esc(a.X.I.name)}. ${bagBlank(a.give) ? "" : "The echo it replaces goes into your bag. "}Stats you typed on their build move by what the change does.">Equip</button></div>
      <div class="sf-side bag">
        <div class="sf-who"><span class="sf-bag">${BAG_SVG}</span><span class="sf-nm"><b>Your bag</b><small>Echoes you aren't wearing</small></span></div>
        <div class="sf-ec out"${b0[0]}>${ic(a.get)}<span class="sf-en"><small>Gives</small><b>${en(a.get)}</b></span>${b0[1]}</div>${b0[2]}
        <div class="sf-ec in"${b1[0]}>${bagBlank(a.give) ? `<span class="bd-slot none"><span class="plus">-</span></span><span class="sf-en"><small>Gets</small><b>Nothing</b></span>` : `${ic(a.give)}<span class="sf-en"><small>Gets</small><b>${en(a.give)}</b></span>${b1[1]}`}</div>${b1[2]}</div></div>`; };
  const cards = shown.map(x => { const [a, b] = x.s, [tc, tt] = dl(x.tot), id = x.s.map(y => y.X.key + "." + y.i).join("~");
    if (x.bag != null) return bagCard(x, a, tt);
    return `<div class="sf-card">${side(a, id + "|0")}
      <div class="sf-mid"><span class="sf-swap">${SWAP_SVG}</span><b class="sf-tot ${tc}">${tt}</b><small>in total</small>
        <button class="btn-sm go" data-sf="${esc(a.X.key)}|${a.i}|${esc(b.X.key)}|${b.i}" data-tip="Trade these two echoes on both builds. Stats you typed on them move by what the trade changes.">Equip swap</button></div>
      ${side(b, id + "|1")}</div>`; }).join("");
  const more = l.length > shown.length ? `<button class="btn-sm rk-more" data-sfall>Show all ${l.length}</button>` : sf.all && l.length > 12 ? `<button class="btn-sm rk-more" data-sfall>Show top 12</button>` : "";
  const filter = owners.length > 1 ? csel('id="sfWho"', [["", "All resonators"], ...owners.map(([k, I]) => [k, I.name])], sf.who,
    { icon: k => k ? ICONS[avName(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const help = "Echoes worth trading between two of your resonators, judged with the same usefulness grade as everywhere else. Each side shows their build's usefulness before and after the trade (the average of their five echo grades) and the grade each of the two echoes gets on them.\n\nOnly trades you can make in the game as your builds stand: the two echoes cost the same, every Sonata bonus both builds have stays (the game counts the same echo only once toward a set, so a trade that doubles one up is left out), each echo's main stat is one recommended for its new wearer, and main echoes (the first slot, whose Echo Skill they use) stay put. Two Rover elements never trade with each other.\n\nNobody loses: neither build drops by more than half a percent. Best overall: the biggest total gain, even when one side gives some up.\n\nEquip swap makes the trade on both builds, and Undo is right there. Echoes in your Bag (its own tab) are checked too, with the same rules: one that would do better on a resonator than an echo they wear shows with your bag on the other side, and equipping it puts the echo it replaces in the bag.\n\nClick an echo to open its full stats under it (open both sides to compare). Substats the resonator on that side doesn't use are dimmed; gold and purple values are high rolls.";
  const empty = R.n < 2 && !BAG.length ? "Fill in echoes on at least two resonators' builds (Collection, then a character) and trades between them show up here."
    : safe && R.list.length ? `No trade helps both sides right now. Best overall has ${R.list.length === 1 ? "one" : R.list.length} where one side gives a little up.`
    : "No trade helps right now: each echo is already on the resonator it suits best, among the ones it could go to.";
  box.innerHTML = `<div class="panel-head ph3"><h2 class="hq">Swap finder${qi(help)}</h2>${segSw("sfMode", [["safe", "Nobody loses"], ["all", "Best overall"]], sf.mode, "data-sfm")}<div class="ev-right"><span class="note">${l.length ? l.length + (l.length === 1 ? " trade" : " trades") : ""}</span>${filter}</div></div>
    ${l.length ? `<div class="sf-list">${cards}</div>${more}` : `<div class="empty" style="text-align:center">${empty}</div>`}`;
  segGo(box);
  if (sf.hl) {   // opened from a link: bring that move into view (the highlight stays until the list is drawn again)
    sf.hl = "";
    const c = box.querySelector(".sf-card.hl");
    if (c) setTimeout(() => c.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }), 120);
  }
}
// stats typed on a build move by what a change to its echoes changes (C0: its worked-out stats before)
function typedShift(key, bb, C0) {
  const C1 = buildCalcFor(key, bb), d = k => { const a = parseFloat(C0[k]), b = parseFloat(C1[k]); return isFinite(a) && isFinite(b) ? b - a : 0; };
  const moved = (v, dv, flat) => { const x = parseFloat(v); return v === "" || v == null || !isFinite(x) ? v : String(flat ? Math.round(x + dv) : +(x + dv).toFixed(1)); };
  const st = bb.stats; if (!st) return;
  ["hp", "atk", "def"].forEach(k => { if (k in st) st[k] = moved(st[k], d(k), true); });
  ["er", "cr", "cd", "elem", "heal", "skillD", "basicD", "heavyD", "libD"].forEach(k => { if (k in st) st[k] = moved(st[k], d(k)); });
}
function sfToggle(r) {
  const k = r.dataset.sfo, on = !sf.open.has(k), d = $("ecFind").querySelector(`[data-sfd="${CSS.escape(k)}"]`);
  if (on) sf.open.add(k); else sf.open.delete(k);
  r.setAttribute("aria-expanded", on); if (d) d.classList.toggle("on", on);
}
$("ecFind").addEventListener("click", e => { const r = e.target.closest("[data-sfo]"); if (r && !e.target.closest("button")) sfToggle(r); });
$("ecFind").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sfo]")) { e.preventDefault(); sfToggle(e.target); } });
$("ecFind").addEventListener("change", e => { if (e.target.id === "sfWho") { sf.who = e.target.value; sf.all = false; renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); } });
$("ecFind").addEventListener("click", e => {
  const m = e.target.closest("[data-sfm]");
  if (m) { if (sf.mode !== m.dataset.sfm) { sf.mode = m.dataset.sfm; store.set("wuwa.sfMode", sf.mode); sf.all = false; renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); } return; }
  if (e.target.closest("[data-sfall]")) { sf.all = !sf.all; renderFind(); if (sf.all) popIn($("ecFind").querySelectorAll(".sf-card")); return; }
  const sb = e.target.closest("[data-sfb]");
  if (sb) {   // a bag echo onto a build; the echo it replaces goes into the bag
    const [n, k, i] = sb.dataset.sfb.split("|"), b = BUILDS[k], q = BAG[+n];
    if (!b || !q || !b.echoes[+i]) return;
    const was = { bag: JSON.stringify(BAG), e: JSON.stringify(b.echoes[+i]), st: JSON.stringify(b.stats || null) };
    const old = b.echoes[+i], C0 = buildCalcFor(k, b), back = !bagBlank(old);
    b.echoes[+i] = q; if (back) BAG[+n] = old; else BAG.splice(+n, 1);
    typedShift(k, b, C0); buildSave(); bagSave(); renderFind(); popIn($("ecFind").querySelectorAll(".sf-card"));
    const nm = x => { const xi = echoByName(x.echo); return xi ? xi.n : "the echo"; };
    let who = k; try { who = buildInfoFor(k, b).name; } catch (er) { }
    undoBar(`${nm(q)} is on ${who}${back ? ", " + nm(old) + " went into your bag" : ""}`, () => {
      const b2 = BUILDS[k]; if (!b2) return;
      b2.echoes[+i] = JSON.parse(was.e); const st = JSON.parse(was.st); if (st) b2.stats = st;
      BAG.splice(0, BAG.length, ...JSON.parse(was.bag).map(fixVals)); buildSave(); bagSave();
      if (state.view === "echoes" && ecTab.t === "find") { renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); }
    });
    return;
  }
  const s = e.target.closest("[data-sf]"); if (!s) return;
  const [ka, ia, kb, ib] = s.dataset.sf.split("|"), A = BUILDS[ka], Z = BUILDS[kb];
  if (!A || !Z || !A.echoes[ia] || !Z.echoes[ib]) return;
  const was = { a: JSON.stringify(A.echoes[ia]), z: JSON.stringify(Z.echoes[ib]), sa: JSON.stringify(A.stats || null), sz: JSON.stringify(Z.stats || null) };
  const qa = A.echoes[ia], qz = Z.echoes[ib], CA = buildCalcFor(ka, A), CZ = buildCalcFor(kb, Z);
  A.echoes[ia] = qz; Z.echoes[ib] = qa;
  typedShift(ka, A, CA); typedShift(kb, Z, CZ);
  buildSave(); renderFind(); popIn($("ecFind").querySelectorAll(".sf-card"));
  const nm = q => { const xi = echoByName(q.echo); return xi ? xi.n : "the echoes"; }, who = k => { try { return buildInfoFor(k, BUILDS[k]).name; } catch (er) { return k; } };
  undoBar(`Swapped ${nm(qa)} and ${nm(qz)} between ${who(ka)} and ${who(kb)}`, () => {
    const a2 = BUILDS[ka], z2 = BUILDS[kb]; if (!a2 || !z2) return;
    a2.echoes[ia] = JSON.parse(was.a); z2.echoes[ib] = JSON.parse(was.z);
    const sa = JSON.parse(was.sa), sz = JSON.parse(was.sz); if (sa) a2.stats = sa; if (sz) z2.stats = sz;
    buildSave(); if (state.view === "echoes" && ecTab.t === "find") { renderFind(); popIn($("ecFind").querySelectorAll(".sf-card")); }
  });
});
$("ecFind").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-sfall]")) { e.preventDefault(); e.target.click(); } });

// ---------- Transducer: the best echo to reroll right now, and its odds. A Transducer rerolls the unlocked substats of a
// fully tuned 5-star echo (new stats and values, as when tuning; never one it already has locked); locking 2 or fewer costs
// 1, 3 costs 2, 4 costs 3, and the old substats can be kept, so an echo never gets worse. The odds are exact: a grade is
// the sum of what each substat is worth to its wearer, so every possible reroll is counted, not sampled.
const TD_COST = k => k <= 2 ? 1 : k - 1;                     // Transducers for k locked substats
const TD_CORAL = n => n <= 2 ? 30 * n : 60 + 60 * (n - 2);   // Afterglow Coral for n, the version's 2 discounted ones first
const td = { who: "", all: false };
// pulls per 5-star on average, from the pity model (the Planner's odds)
const avgPulls5 = (() => { let s = 1, e = 0; for (let n = 1; n <= HARD5; n++) { const p = rate5(n); e += n * s * p; s *= 1 - p; if (s < 1e-9) break; } return e; })();
// what each substat is worth to a resonator: T[k][i] = the grade points of value ROLLS[k][i] on its own
function tdTable(x) {
  const ks = Object.keys(ROLLS), list = [];
  ks.forEach(k => ROLLS[k].forEach((v, i) => list.push({ k, i, q: { cost: 1, lv: 25, main: "", mainV: "", set: "", echo: "", subs: [{ k, v: String(v) }, { k: "", v: "" }, { k: "", v: "" }, { k: "", v: "" }, { k: "", v: "" }] } })));
  const T = {}; ks.forEach(k => { T[k] = ROLLS[k].map(() => 0); });
  try {
    const fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: list.map(y => y.q), real: x.b.echoes }), x.kit, x.P);
    list.forEach((y, n) => { const f = fit.find(z => z.i === n); T[y.k][y.i] = f && isFinite(f.score) ? f.score : 0; });
  } catch (e) { }
  return T;
}
// every lock choice for one echo (lock its best k substats, k = 0..4), with the exact odds of each
// the chance a reroll's result (P: odds per bin over the locked part's Ls) is worth x or more
function tdAt(P, Ls, x) { let s = 0; for (let b = 0; b < P.length; b++) if (P[b] && Math.min(1, Ls + b * 0.01) >= x - 1e-9) s += P[b]; return s; }
// how much a plan is worth: expected gain per Coral, times how much likelier it is than farming a fresh echo
const tdScore = p => p.eG / TD_CORAL(p.cost) * Math.min(50, Math.max(1, p.edge));
function tdPlans(q, T) {
  const BIN = 0.01, NB = 160, ks = Object.keys(ROLLS);
  const subs = q.subs.filter(s => s.k && ROLLS[s.k] && parseFloat(s.v) > 0).map(s => ({ k: s.k, v: s.v, c: T[s.k][rollIdx(s.k, parseFloat(s.v))] || 0 }));
  if (subs.length < 5) return [];
  subs.sort((a, b) => b.c - a.c);
  const S0 = Math.min(1, subs.reduce((a, s) => a + s.c, 0));
  const out = [];
  let fresh = null;   // locking nothing is the same as a freshly farmed echo: its odds are the yardstick
  for (let k = 0; k <= 4; k++) {
    const L = subs.slice(0, k), Ls = L.reduce((a, s) => a + s.c, 0), pool = ks.filter(t => !L.some(s => s.k === t)), m = 5 - k;
    // D[c][b]: chosen c of the pool so far, worth b bins (each set of stats counted once, values by their odds)
    let D = Array.from({ length: m + 1 }, () => new Float64Array(NB)); D[0][0] = 1;
    pool.forEach(t => {
      const o = rollOdds(t), tot = o.reduce((a, y) => a + y, 0), N = D.map(a => a.slice());
      for (let c = 0; c < m; c++) for (let b = 0; b < NB; b++) {
        const w = D[c][b]; if (!w) continue;
        T[t].forEach((val, i) => { const nb = Math.min(NB - 1, b + Math.round(val / BIN)); N[c + 1][nb] += w * o[i] / tot; });
      }
      D = N;
    });
    const all = nCk(pool.length, m), dist = D[m], P = Array.from(dist, x => x / all);
    if (k === 0) fresh = P;
    const cur = ECHO_GRADES.find(g => S0 >= g[0] - 1e-9), up = ECHO_GRADES.slice().reverse().find(g => g[0] > S0 + 1e-9);
    let pUp = 0, eG = 0, pGr = 0;
    for (let b = 0; b < NB; b++) {
      const p = dist[b] / all; if (!p) continue;
      const S = Math.min(1, Ls + b * BIN);
      if (S > S0 + 0.005) { pUp += p; eG += p * (S - S0); }
      if (up && S >= up[0] - 1e-9) pGr += p;
    }
    // vs farming: the typical result when it improves (target), how often this reroll gets there (pT) and how often a
    // fresh echo is that good (pF). edge = how many times likelier the Transducer is
    const target = pUp ? S0 + eG / pUp : S0, pT = pUp ? tdAt(P, Ls, target) : 0, pF = Math.max(1e-7, tdAt(fresh, 0, target));
    out.push({ k, lock: L, roll: subs.slice(k), cost: TD_COST(k), S0, pUp, eG, pGr, cur, up, P, Ls, target, pT, pF, edge: pUp ? pT / pF : 0 });
  }
  return out;
}
function tdSearch() {
  const out = [], B = buildCtx(), TT = {}, Tof = x => TT[x.key] || (TT[x.key] = tdTable(x));
  const full = q => echoLv(q) >= 25 && q.subs.filter(s => s.k && parseFloat(s.v) > 0).length === 5;
  // the best lock choice: the most gain per Afterglow Coral spent (fewer Transducers when it's close)
  const pick = plans => plans.slice().sort((a, c) => tdScore(c) - tdScore(a) || a.cost - c.cost)[0];
  Object.values(B).forEach(x => x.b.echoes.forEach((q, i) => {
    if (!full(q)) return;
    const plans = tdPlans(q, Tof(x)).filter(p => p.eG > 1e-6);
    if (plans.length) out.push({ key: x.key, i, q, I: x.I, g: x.GR[i], plans, best: pick(plans) });
  }));
  // bag echoes: graded for the resonator they suit best, as on the Bag tab (one whose recommended main stats include theirs, if any)
  const FB = BAG.some(full) ? bagFits(B) : [];
  BAG.forEach((q, n) => {
    const f = full(q) && FB[n] && FB[n][0]; if (!f) return;
    const plans = tdPlans(q, Tof(f.x)).filter(p => p.eG > 1e-6);
    if (plans.length) out.push({ bag: n, key: f.x.key, i: -1, q, I: f.x.I, g: gradeOf(f.s), plans, best: pick(plans) });
  });
  return out.sort((a, b) => tdScore(b.best) - tdScore(a.best));
}
function renderTd() {
  const box = $("ecTd"), all = tdSearch();
  const owners = [...new Map(all.map(x => [x.key, x.I])).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (td.who && !owners.some(([k]) => k === td.who)) td.who = "";
  const l = td.who ? all.filter(x => x.key === td.who) : all, shown = td.all ? l : l.slice(0, 10);
  const pc = v => gPct(v) + "%", p1 = v => v * 100 < 1 && v > 0 ? "<1%" : Math.round(v * 100) + "%";
  const pulls = c => +(c / AG_TIDE).toFixed(2), share = c => c / AG_TIDE / avgPulls5;
  const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const chip = (s, lk) => `<span class="td-sub ${lk ? "lk" : "rr"}">${lk ? LOCK_SVG : ""}${esc(subLabel(s.k))} <b>${fv(s.k, s.v)}</b></span>`;
  const slot = q => { const xi = echoByName(q.echo), si = setIconSrc(q.set);
    return `<span class="bd-slot has"${echoTip(q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const en = q => { const xi = echoByName(q.echo); return esc(xi ? xi.n : "Cost " + q.cost + " echo"); };
  const planTip = x => x.plans.map(p => `Lock ${p.k}${p.k === x.best.k ? " (this one)" : ""}: ${p.cost} Transducer${p.cost > 1 ? "s" : ""}, ${p1(p.pUp)} chance it improves, +${(p.eG * 100).toFixed(1)}% on average`).join("\n");
  // vs farming: how many times likelier the reroll is to reach its typical result than a freshly farmed echo
  const edge = (x, p) => { const e = Math.round(p.edge), cls = e >= 20 ? "hi" : e >= 8 ? "mid" : "lo";
    return `<span class="td-edge ${cls}" data-tip="${esc(`${p.k ? "Keep " + p.lock.map(z => subLabel(z.k) + " " + (/F$/.test(z.k) ? fmt(Math.round(num(z.v))) : (+num(z.v).toFixed(1)) + "%")).join(" + ") + " and reroll the rest" : "Reroll all 5"}:
${p1(p.pUp)} chance it gets better at all
${p1(p.pT)} chance it gets really good (${gPct(p.target)}% or more for ${x.I.name})

Farm a brand new echo instead: really good only 1 in ${fmt(Math.round(1 / p.pF))} times.

${e > 1 ? "So the reroll is " + e + " times likelier to get you a really good echo. The rarer the rolls you keep, the more a Transducer is worth it." : "So rerolling is no better than farming: farm a new one and save the Coral."}`)}">${e > 1 ? e + "&times;" : "&asymp;"} vs farming</span>`; };
  const rows = shown.map((x, j) => { const p = x.best, c = TD_CORAL(p.cost), when = p.pUp ? p.eG / p.pUp : 0;
    return `<div class="td-row" role="button" tabindex="0" ${x.bag != null ? `data-tdb="${x.bag}" title="Open it in your bag"` : `data-tdk="${esc(x.key)}|${x.i}" title="Open ${esc(x.I.name)}'s build"`}>
      <span class="rk-n">${j + 1}</span>${slot(x.q)}
      <span class="td-nm"><b>${en(x.q)}</b>${x.bag != null ? `<span class="td-who"><span class="td-bag" data-tip="In your bag. Graded for ${esc(x.I.name)}, whom it suits best.">${BAG_SVG}</span>` : `<span class="td-who">`}${avatar(avName(x.I), x.I.q)}<span class="td-whon">${esc(x.I.name)}</span>${gradePill(x.g)}</span></span>
      <span class="td-plan"><span class="td-subs">${p.lock.map(s => chip(s, true)).join("")}${p.roll.map(s => chip(s, false)).join("")}</span>
        <small>${p.k ? "Lock " + p.k + ", reroll " + (5 - p.k) : "Reroll all 5"}${qi(planTip(x))}${edge(x, p)}</small></span>
      <span class="td-odds"><b>${p1(p.pUp)}</b><small>chance it improves</small></span>
      <span class="td-gain" data-tip="When the reroll improves it, its grade goes up by ${(when * 100).toFixed(1)}% on average (about ${(when * 20).toFixed(1)}% for ${esc(x.I.name)}'s whole build${x.bag != null ? " if they wore it" : ""}). ${p.up ? p1(p.pGr) + " of rerolls take it to " + p.up[1] + " or better." : ""}"><b>+${(when * 100).toFixed(1)}%</b><small>${p.up ? `${p1(p.pGr)} to reach ${p.up[1]}` : "when it does"}</small></span>
      <span class="td-cost" data-tip="${p.cost} Transducer${p.cost > 1 ? "s" : ""}: ${c} Afterglow Coral at this version's prices (the 2 discounted ones first), the same as ${pulls(c)} pulls, about ${p1(share(c))} of a 5-star on average. At full price: ${60 * p.cost} Coral, ${pulls(60 * p.cost)} pulls."><b>${p.cost}&times;</b><small>${c} Coral${DOT}${pulls(c)} pulls</small></span></div>`; }).join("");
  const more = l.length > shown.length ? `<button class="btn-sm rk-more" data-tdall>Show all ${l.length}</button>` : td.all && l.length > 10 ? `<button class="btn-sm rk-more" data-tdall>Show top 10</button>` : "";
  const filter = owners.length > 1 ? csel('id="tdWho"', [["", "All resonators"], ...owners.map(([k, I]) => [k, I.name])], td.who,
    { icon: k => k ? ICONS[avName(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const ag = invAg();
  const tile = (v, s, tip) => `<span class="rk-st tdr-st"${tip ? ` data-tip="${esc(tip)}"` : ""}><b>${v}</b><small>${s}</small></span>`;
  const tiles = `<div class="rk-sum">${tile("30 Coral", "1 discounted = " + pulls(30) + " pulls", "Each version the shop sells 2 Transducers for 30 Afterglow Coral each, then up to 99 more for 60. Spent on pulls instead, " + AG_TIDE + " Coral buy a Tide.")}
    ${tile("60 Coral", "after that = " + pulls(60) + " pulls")}
    ${tile(Math.round(avgPulls5) + " pulls", "per 5-star on average", "From the in-game Convene odds, as in the Planner: 30 Coral is about " + p1(share(30)) + " of a 5-star, 60 Coral about " + p1(share(60)) + ".")}
    ${ag != null ? tile(fmt(ag) + " Coral", "you have = " + fmt(Math.floor(ag / AG_TIDE)) + " pulls", "Your Afterglow Coral from Inventory (Collection).") : ""}${filter ? `<span class="rk-fl">${filter}</span>` : ""}</div>`;
  const help = "Where a Transducer does the most good right now, and how likely it is to pay off.\n\nA Transducer rerolls the substats you don't lock on a fully tuned (+25) 5-star echo: each unlocked slot gets a new random stat and value, as when tuning. Locking 2 or fewer costs 1 Transducer, 3 costs 2, 4 costs 3, and you can keep the old substats if the new ones are worse, so the echo never loses (the Transducers are spent either way).\n\nFor every echo on your builds (and in your Bag, for whoever it suits best) the app tries locking its best 0 to 4 substats and counts every possible reroll with the game's odds (any stat is equally likely, values from the published roll odds). The chance is how often the echo comes out better for whoever wears it; the gain is how much its grade goes up on average when it does. The echoes are ranked by expected gain per Coral, weighted by how much likelier the reroll is to pay off than farming a fresh echo (the 'vs farming' tag): an echo with rare rolls to lock (high Crit Rate and Crit DMG, say) is hard to replace and worth a Transducer, while one you'd easily beat by farming ranks low even if a reroll would help it. Each shows its best lock choice: hover the ? for the others.\n\nThe Coral prices assume this version's 2 discounted Transducers are still there. Next to them is what the same Coral would buy in pulls (" + AG_TIDE + " Coral a Tide) and how much of a 5-star that is on average.";
  box.innerHTML = `<div class="panel-head"><h2 class="hq">Transducer${qi(help)}</h2><span class="note">${l.length ? l.length + (l.length === 1 ? " echo" : " echoes") + " to reroll" : ""}</span></div>
    ${tiles}${l.length ? `<div class="tdr-list">${rows}</div>${more}` : `<div class="empty" style="text-align:center">No fully tuned echoes yet. Transducers only work on +25 5-star echoes: set your echoes' levels on their builds (or add them to your Bag) and they show up here.</div>`}`;
}
$("ecTd").addEventListener("change", e => { if (e.target.id === "tdWho") { td.who = e.target.value; td.all = false; renderTd(); popIn($("ecTd").querySelectorAll(".td-row")); } });
$("ecTd").addEventListener("click", e => {
  if (e.target.closest("[data-tdall]")) { td.all = !td.all; renderTd(); if (td.all) popIn($("ecTd").querySelectorAll(".td-row")); return; }
  if (e.target.closest(".qi, .dd")) return;
  const g = e.target.closest("[data-tdb]");
  if (g) { bag.sel = +g.dataset.tdb; ecTab.t = "bag"; store.set("wuwa.ecTab", "bag"); renderEchoPage(); popIn(document.querySelectorAll(EC_POP.bag)); return; }
  const c = e.target.closest("[data-tdk]"); if (!c) return;
  const [key, i] = c.dataset.tdk.split("|");
  bld.key = key; bld.b = null; bld.slot = +i; bld.flash = +i;
  location.hash = "#build/" + key;
});
$("ecTd").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-tdk], [data-tdb]")) { e.preventDefault(); e.target.click(); } });

// ---------- Bag: echoes you own but aren't wearing. Edited like a build's echo; the Swap Finder and Transducer check them too.
const bag = { sel: 0 };
// the game's echo bag icon: a backpack with side pockets, a strap and three sparkles
const BAG_SVG = '<svg viewBox="0 0 24 24" fill="currentColor" fill-rule="evenodd" aria-hidden="true"><path d="M4 8.9V3.1Q4 1.7 5.4 1.7H9.6V8.9ZM20 8.9V3.1Q20 1.7 18.6 1.7H14.4V8.9ZM10.2 8.9V1.5Q10.2 .6 11.1 .6H12.9Q13.8 .6 13.8 1.5V8.9ZM12 2.6Q12.42 6.6 12 8.3Q11.58 6.6 12 2.6ZM4 9.6H20V21.2Q20 22.6 18.6 22.6H5.4Q4 22.6 4 21.2ZM12 10.2Q12.45 12.75 13.9 13.2Q12.45 13.65 12 21.8Q11.55 13.65 10.1 13.2Q11.55 12.75 12 10.2ZM8 10.3Q8.36 12.84 9.85 13.2Q8.36 13.56 8 17.3Q7.64 13.56 6.15 13.2Q7.64 12.84 8 10.3ZM16 10.3Q16.36 12.84 17.85 13.2Q16.36 13.56 16 17.3Q15.64 13.56 14.15 13.2Q15.64 12.84 16 10.3ZM3.4 4.6L1.7 5.6Q1 6 1 6.8V17.5Q1 18.3 1.7 18.7L3.4 19.8ZM20.6 4.6L22.3 5.6Q23 6 23 6.8V17.5Q23 18.3 22.3 18.7L20.6 19.8Z"/></svg>';
$("ecBagBtn").querySelector(".ec-bag-i").innerHTML = BAG_SVG;
// ---------- the Echoes link in the top bar: hovering it (or focusing it) opens a menu of the Echoes page's tabs. The menu
// lives outside the nav, which scrolls sideways on narrow windows, and is placed under the link when it opens.
(() => {
  const a = document.querySelector('.nav a[data-view="echoes"]'), pop = $("ecNavPop");
  if (!a || !pop) return;
  pop.innerHTML = [...$("ecTabs").querySelectorAll(".pill")].map(b => `<button type="button" class="np-it" role="menuitem" data-et="${b.dataset.t}">${esc(b.textContent)}</button>`).join("")
    + `<div class="np-sep"></div><button type="button" class="np-it np-bag" role="menuitem" data-et="bag"><span class="np-bi">${BAG_SVG}</span>Bag<b class="np-n"></b></button>`;
  let t = 0;
  const isOpen = () => pop.classList.contains("open");
  const open = () => {
    clearTimeout(t);
    const T = state.view === "echoes" ? ecTab.t : "";
    pop.querySelectorAll(".np-it").forEach(b => b.classList.toggle("on", b.dataset.et === T));
    pop.querySelector(".np-n").textContent = BAG.length || "";
    const r = a.getBoundingClientRect();
    pop.style.top = Math.round(r.bottom + 4) + "px";
    pop.style.left = Math.round(Math.max(8, Math.min(innerWidth - pop.offsetWidth - 8, r.left))) + "px";
    pop.classList.add("open"); a.classList.add("dd-open"); a.setAttribute("aria-expanded", "true");
  };
  const close = (d = 140) => { clearTimeout(t); t = setTimeout(() => { pop.classList.remove("open"); a.classList.remove("dd-open"); a.setAttribute("aria-expanded", "false"); }, d); };
  a.setAttribute("aria-haspopup", "menu"); a.setAttribute("aria-expanded", "false");
  a.addEventListener("mouseenter", open); a.addEventListener("mouseleave", () => close());
  pop.addEventListener("mouseenter", () => clearTimeout(t)); pop.addEventListener("mouseleave", () => close());
  a.addEventListener("click", () => close(0));
  a.addEventListener("keydown", e => {
    if (e.key === "ArrowDown") { e.preventDefault(); open(); pop.querySelector(".np-it").focus(); }
    else if (e.key === "Escape") close(0);
  });
  pop.addEventListener("keydown", e => {
    const L = [...pop.querySelectorAll(".np-it")], i = L.indexOf(document.activeElement);
    if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); L[(i + (e.key === "ArrowDown" ? 1 : L.length - 1)) % L.length].focus(); }
    else if (e.key === "Escape" || e.key === "Tab") { close(0); a.focus(); if (e.key === "Tab") e.preventDefault(); }
  });
  pop.addEventListener("focusout", e => { if (!pop.contains(e.relatedTarget)) close(0); });
  pop.addEventListener("click", e => {
    const b = e.target.closest("[data-et]"); if (!b) return;
    close(0);
    if (state.view === "echoes") { ecGo(b.dataset.et); scrollTo({ top: 0, behavior: REDUCED ? "auto" : "smooth" }); }
    else location.hash = "#echoes/" + b.dataset.et;
  });
  addEventListener("scroll", () => { if (isOpen()) close(0); }, { passive: true });
  addEventListener("resize", () => { if (isOpen()) close(0); });
})();
const bagBlank = q => !q || (!q.echo && !(q.subs || []).some(s => s.k));
const gradeOf = s => { const g = ECHO_GRADES.find(t => s >= t[0] - 1e-9); return [g[1], g[2], s]; };
const gradeCut = n => ECHO_GRADES.find(t => t[1] === n)[0];
// a grade score as a whole %, rounded down so it always matches its grade (41.6% is Usable, so "41%", not "42%")
const gPct = v => Math.floor(v * 100 + 1e-9);
// ---------- an echo's full stats (main stats, substats coloured by how good the roll is, the ones the wearer doesn't use
// dimmed): the Swap Finder's open rows and the hover cards on Best Builds
const subTier = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
const statLbl = k => { try { return k.indexOf("el:") === 0 ? k.slice(3) + " DMG" : subLabel(k); } catch (e) { return k; } };
function echoStatsHTML(q, want, top) {
  const lv = echoLv(q), cap = subCap(q), sec = SECOND[q.cost], W = want && Object.keys(want).length ? want : null;
  const mv = q.mainV !== "" && q.mainV != null ? q.mainV : q.main ? mainAt(q, q.main) : "";
  const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const subs = (q.subs || []).filter(x => x.k && parseFloat(x.v) > 0);
  const row = (l, v, c) => `<div class="ecs-row${c ? " " + c : ""}"><span>${esc(l)}</span><b>${v}</b></div>`;
  return `<div class="ecs">${top ? `<div class="ecs-top">${esc(q.set || "No Sonata set")}${DOT}+${lv}</div>` : ""}
    ${q.main ? row(statLbl(q.main), mv === "" ? "-" : mv + "%", "main") : ""}${sec ? row(statLbl(sec[0]), fmt(+(q.secV || secAt(q))), "main sec") : ""}
    ${subs.length ? `<div class="ecs-subs">${subs.map(x => row(statLbl(x.k), fv(x.k, x.v), "t" + subTier(x.k, num(x.v)) + (W && !W[x.k] ? " off" : ""))).join("")}</div>` : `<div class="ecs-note">No substats filled in</div>`}
    ${subs.length && subs.length < cap ? `<div class="ecs-note">${cap - subs.length} more not filled in</div>` : ""}${cap < 5 ? `<div class="ecs-note">${5 - cap} more unlock by +25</div>` : ""}</div>`;
}
function echoHeadHTML(q) {
  const xi = echoByName(q.echo), si = setIconSrc(q.set);
  return `<div class="ecs-head"><span class="bd-slot has">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>
    <span class="ecs-nm"><b>${esc(xi ? xi.n : "Cost " + q.cost + " echo")}</b><small>${esc(q.set || "No Sonata set")}${DOT}+${echoLv(q)}</small></span></div>`;
}
// the floating card: above what you point at (below when there's no room), gone on scroll, click or leaving
const ecPop = (() => {
  const el = document.createElement("div"); el.className = "ecp"; el.setAttribute("aria-hidden", "true"); document.body.appendChild(el);
  let cur = null;
  const hide = () => { cur = null; el.classList.remove("on"); };
  const show = (a, html) => {
    if (cur === a) return; cur = a; el.innerHTML = html;
    const r = a.getBoundingClientRect(), w = el.offsetWidth, h = el.offsetHeight;
    let y = r.top - h - 10; if (y < 8) y = r.bottom + 10;
    el.style.left = Math.max(8, Math.min(innerWidth - w - 8, r.left + r.width / 2 - w / 2)) + "px"; el.style.top = y + "px";
    el.classList.add("on");
  };
  window.addEventListener("scroll", hide, true); window.addEventListener("hashchange", hide); document.addEventListener("mousedown", hide, true);
  return { show, hide, get cur() { return cur; } };
})();
// every build once: who they are, their kit and stat parts, and their echo grades
function buildCtx() {
  const B = {};
  Object.keys(BUILDS).forEach(key => {
    const b = BUILDS[key];
    if (!b || !Array.isArray(b.echoes) || b.echoes.length < 2) return;
    try {
      const I = buildInfoFor(key, b), kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el });
      const P = bParts(I.name, b, kit, I.wr), GR = echoGrades(I, b);
      B[key] = { key, b, I, kit, P, GR, use: GR.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, rover: /^Rover \(/.test(I.name) };
    } catch (e) { }
  });
  return B;
}
// the builds with at least one graded echo: the Swap Finder's moves (and Home's) leave empty build cards alone
function gradedCtx() { const B0 = buildCtx(), B = {}; Object.keys(B0).forEach(k => { if (B0[k].GR.some(g => g)) B[k] = B0[k]; }); return B; }
// is an echo's main stat one recommended for them at its cost (no guide: any)
const mainFits = (x, q, out) => { const r = okMains(x.I.name, x.I.el, +q.cost, x.P, num(x.kit && x.kit.er, 0), out); return !r.length || r.includes(q.main); };
// a change keeps every Sonata bonus the build had (the same echo twice counts once)
const sfKeeps = (before, after) => { const S1 = setSummary(after); return setSummary(before).every(s => S1.some(t => t.n === s.n && t.on >= s.on)); };
// and doesn't put a second copy of an echo on it
const sfNoDup = (before, after) => { const d0 = dupEchoes(before); return dupEchoes(after).every(n => d0.includes(n)); };
// each bag echo graded for every resonator (one pass per build): F[n] = [{ x, s, ok }], the ones whose recommended
// main stats include its main stat (ok) first, then by grade
function bagFits(B) {
  const F = BAG.map(() => []);
  if (!BAG.length) return F;
  Object.values(B).forEach(x => {
    let fit = null;
    try { fit = adviseEchoes(x.I.name, Object.assign({}, x.b, { echoes: BAG, real: x.b.echoes }), x.kit, x.P); } catch (e) { }
    BAG.forEach((q, n) => {
      if (!q.subs.some(s => s.k && parseFloat(s.v) > 0)) return;
      const f = fit && fit.find(y => y.i === n); if (!f || !isFinite(f.score)) return;
      const main = mainFits(x, q), set = !q.set || setSummary(x.b.echoes).some(t => t.n === q.set) || !!recSets(x.I.name)[q.set];
      F[n].push({ x, s: f.score, main, set, ok: main && set });
    });
  });
  F.forEach(l => l.sort((a, b) => b.ok - a.ok || b.set - a.set || b.main - a.main || b.s - a.s));
  return F;
}
// bag echoes worth wearing: the best slot on each resonator where one does better than the echo there (same cost, not
// the main echo, a recommended main stat, a Sonata set they use, every set bonus kept, no second copy), graded again on
// the changed build
function bagMoves(B) {
  if (!BAG.length) return [];
  const F = bagFits(B), cand = [], out = [];
  BAG.forEach((q, n) => {
    const top = {};
    F[n].forEach(f => {
      if (!f.main || !f.set) return;
      const x = f.x;
      x.b.echoes.forEach((o, i) => {
        if (i === 0 || +o.cost !== +q.cost || !mainFits(x, q, o)) return;
        const g0 = x.GR[i]; if (!g0 && !bagBlank(o)) return;
        const est = (f.s - (g0 ? g0[2] : 0)) / 5; if (est <= 0.002) return;
        const nE = x.b.echoes.slice(); nE[i] = q;
        if (!sfKeeps(x.b.echoes, nE) || !sfNoDup(x.b.echoes, nE)) return;
        if (!top[x.key] || est > top[x.key].est) top[x.key] = { n, q, x, i, est, nE };
      });
    });
    Object.values(top).forEach(c => cand.push(c));
  });
  cand.sort((a, b) => b.est - a.est);
  cand.slice(0, 80).forEach(c => {
    try {
      const x = c.x, bN = Object.assign({}, x.b, { echoes: c.nE }), G = echoGrades(buildInfoFor(x.key, bN), bN);
      const u = G.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, d = u - x.use;
      if (d > 0.002) out.push({ bag: c.n, s: [{ X: x, i: c.i, give: x.b.echoes[c.i], get: c.q, g0: x.GR[c.i], g1: G[c.i], u, d }], tot: d });
    } catch (er) { }
  });
  return out;
}
// bag echoes with nowhere to go: fully levelled (+25, all five substats in, so nothing better can roll), not an upgrade for
// any build, not a better copy of an echo someone uses as their main echo, and below Good for everyone whose Sonata set
// and main stat it fits. In the game they're EXP material for levelling other echoes. Map: bag index -> { best fit }
function bagDiscards(B, moves, rer) {
  const out = new Map(); if (!BAG.length) return out;
  const TT = {};
  const F = bagFits(B), up = new Set(moves.map(m => m.bag)), cut = gradeCut("Good") - 1e-9;
  BAG.forEach((q, n) => {
    if (up.has(n) || !q.echo || echoLv(q) < 25 || q.subs.filter(x => x.k && parseFloat(x.v) > 0).length < 5) return;
    const best = F[n].find(f => f.ok) || null;
    if (best && best.s >= cut) return;
    if (F[n].some(f => f.main && f.x.b.echoes[0] && f.x.b.echoes[0].echo === q.echo && (!f.x.GR[0] || f.s > f.x.GR[0][2]))) return;
    // rare rolls worth keeping: locked and rerolled with a Transducer, it likely (50%+) beats the weakest echo of its cost on
    // the build it fits best, or a fair chance (15%+) of it that's 5+ times likelier than farming a fresh one that good
    if (best && rer) try {
      const plans = tdPlans(q, TT[best.x.key] || (TT[best.x.key] = tdTable(best.x))).filter(p => p.eG > 1e-6);
      const p = plans.sort((a, c) => tdScore(c) - tdScore(a))[0];
      const w = best.x.b.echoes.map((o, i) => ({ o, i, g: best.x.GR[i] })).filter(z => { if (!(z.i > 0 && +z.o.cost === +q.cost && z.g)) return false; const nE = best.x.b.echoes.slice(); nE[z.i] = q; return sfKeeps(best.x.b.echoes, nE) && sfNoDup(best.x.b.echoes, nE); }).sort((a, c) => a.g[2] - c.g[2])[0];
      const pB = p && w ? tdAt(p.P, p.Ls, w.g[2] + 0.005) : 0;
      if (p && w && pB >= .15 && (p.edge >= 5 || pB >= .5)) { rer.set(n, { best, p, w, pB }); return; }
    } catch (e) { }
    out.set(n, { best });
  });
  return out;
}
const RER_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 11a8 8 0 0 0-14.3-4.9L4 8"/><path d="M4 4v4h4"/><path d="M4 13a8 8 0 0 0 14.3 4.9L20 16"/><path d="M20 20v-4h-4"/></svg>';
const q0cost = q => "cost " + q.cost;
const DIS_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 7h16M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13"/></svg>';
// what the bag's echoes can do (upgrades for a build, and the ones with nowhere to go), worked out again only when the
// builds or the bag change
const bagMemo = { key: "", v: null };
function bagInfo() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (bagMemo.key === key && bagMemo.v) return bagMemo.v;
  const v = { moves: [], dis: new Map(), rer: new Map() };
  try { const B = gradedCtx(); v.moves = bagMoves(B).sort((a, b) => b.tot - a.tot); v.dis = bagDiscards(B, v.moves, v.rer); } catch (e) { }
  bagMemo.key = key; bagMemo.v = v; return v;
}
// the same echo twice: its echo, cost, set, level, main stat and every substat alike (substats in any order). Only once
// it has an echo and a substat, so a half-filled one doesn't match another.
const echoSig = q => !q || !q.echo || !(q.subs || []).some(x => x.k && parseFloat(x.v) > 0) ? ""
  : [q.echo, +q.cost, q.set || "", echoLv(q), q.main, ...q.subs.filter(x => x.k).map(x => x.k + "=" + num(x.v)).sort()].join("|");
// where else this bag echo is: other bag echoes and echoes worn on builds
function bagDups(n) {
  const sig = echoSig(BAG[n]), out = [];
  if (!sig) return out;
  BAG.forEach((q, j) => { if (j !== n && echoSig(q) === sig) out.push({ bag: j }); });
  Object.keys(BUILDS).forEach(k => {
    const b = BUILDS[k];
    ((b && b.echoes) || []).forEach((q, i) => { if (echoSig(q) === sig) { let who = k; try { who = buildInfoFor(k, b).name; } catch (e) { } out.push({ who, i }); } });
  });
  return out;
}
const dupText = (D, x) => {
  const where = D.map(d => d.bag != null ? `echo ${d.bag + 1} in your bag` : `the one ${d.who} is wearing`);
  const list = where.length > 1 ? where.slice(0, -1).join(", ") + " and " + where[where.length - 1] : where[0];
  return `This ${x ? x.n : "echo"} is exactly the same as ${list}: same set, level, main stat and substats. If you added it twice by mistake, remove one; if you really own two, you can ignore this.`;
};
function renderBag() {
  const box = $("ecBag");
  const help = "Echoes you own but aren't wearing. Add them the same way as on a build, and the app checks them too: the Swap Finder shows when one would do better on a resonator than an echo they wear, and the Transducer counts them for whoever they'd suit best.\n\nThe grade under each echo is for the resonator it suits best (their picture), among the ones who use its Sonata set and its main stat. Equipping one from the Swap Finder puts the echo it replaces in here.\n\nWith a reroll badge: worth a Transducer. It isn't an upgrade yet, but it has rolls you'd rarely farm again (5+ times likelier than a fresh echo to get that good after a reroll) and a fair chance (15%+) of beating an echo on the build it suits best once you lock them and reroll the rest, so keep it.\n\nGreyed out, with a bin: nowhere to go. It's +25 with all five substats in, it isn't an upgrade for any of your builds, and it's below Good for everyone whose Sonata set and main stat it fits, and its rolls are easy to get again. In the game you can feed it to an echo you're levelling as EXP material, then remove it here (Remove those does them all at once, and Undo brings them back). Only resonators with a build card are checked.";
  const DIS = BAG.length ? bagInfo().dis : new Map(), RER = BAG.length ? bagInfo().rer : new Map();
  const head = `<div class="panel-head"><h2 class="hq">Bag${qi(help)}</h2><div class="ev-right"><span class="note">${BAG.length ? BAG.length + (BAG.length === 1 ? " echo" : " echoes") : ""}${RER.size ? `${DOT}<span class="bg-rern">${RER.size} worth a Transducer</span>` : ""}${DIS.size ? `${DOT}<span class="bg-disn">${DIS.size} with nowhere to go</span>` : ""}</span>${DIS.size ? `<button class="btn-sm" data-gdis data-tip="Once you've used ${DIS.size === 1 ? "it" : "them"} as EXP material in the game, take ${DIS.size === 1 ? "it" : "them"} out of here too. Undo brings ${DIS.size === 1 ? "it" : "them"} back.">Remove ${DIS.size === 1 ? "it" : "those " + DIS.size}</button>` : ""}<button class="btn-sm ei-open" data-eiopen="bag" data-tip="Paste, drop or pick screenshots of echoes from the game">${EI_CAM}From screenshot</button><button class="btn-sm go" data-gadd>Add echo</button></div></div>`;
  if (!BAG.length) { box.innerHTML = head + `<div class="empty" style="text-align:center">Echoes you own but aren't wearing go here. Add one, and the Swap Finder and Transducer check it too.</div>`; return; }
  bag.sel = Math.max(0, Math.min(BAG.length - 1, bag.sel | 0));
  const F = bagFits(buildCtx()), on = y => DOT + "best on " + esc(y.x.I.name);
  const slots = BAG.map((q, n) => {
    const xi = echoByName(q.echo), si = setIconSrc(q.set), f = F[n].find(y => y.set), sel = n === bag.sel;
    const done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null);
    const dis = DIS.has(n), rr = RER.has(n), dup = bagDups(n).length;
    return `<div class="bd-slotw ${sel ? "on" : ""}${dis ? " dis" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${sel ? "on" : ""}" data-gslot="${n}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (n + 1)) + (q.set ? DOT + q.set : "") + (dis ? DOT + "nowhere to go" : ""))}">
      ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>
      ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}${done ? "" : `<i class="todo"></i>`}${dup ? `<i class="dupw" aria-label="Possible duplicate">!</i>` : dis ? `<i class="disw" aria-label="Nowhere to go">${DIS_SVG}</i>` : rr ? `<i class="rerw" aria-label="Worth a Transducer">${RER_SVG}</i>` : ""}</button>
      <span class="bg-on">${f ? avatar(avName(f.x.I), f.x.I.q, { title: "Suits " + f.x.I.name + " best" }) : ""}CV ${echoCV(q).toFixed(1)}</span>${f ? gradePill(gradeOf(f.s), on(f)) : `<span class="sim-grade sm none">-</span>`}</div>`;
  }).join("") + `<div class="bd-slotw"><button type="button" class="bd-slot bg-add" data-gadd title="Add an echo"><span class="plus">+</span></button><span>Add</span></div>`;
  const n = bag.sel, e = BAG[n], x = echoByName(e.echo), p = String(n), sec = SECOND[e.cost], f = F[n].find(y => y.set);
  const gSel = (path, options, val, opts) => csel(`data-g="${path}"`, options, val, opts);
  const setLabel = ([s, pc]) => [s, s + (pc === 3 ? " (3-piece)" : pc === 1 ? " (1-piece)" : "")];
  const setOpts = [["", "No set"], ...SONATAS.filter(([s]) => !x || !(x.s || []).length || x.s.includes(s) || s === e.set).map(setLabel)];
  const rar = f ? rarChipFor(e, echoWants(f.x.I, f.x.b), f.x.I.name) : echoRarity(e) ? rarChip(echoRarity(e)) : "";
  const fits = F[n].filter(y => y.set).slice(0, 6).map(y => `<span class="bg-fit${y.ok ? "" : " off"}"${y.ok ? "" : ` data-tip="${esc(`${STAT_LABEL[e.main] || "Its main stat"} isn't a main stat recommended for ${y.x.I.name} on a ${e.cost}-cost echo.`)}"`}>${avatar(avName(y.x.I), y.x.I.q)}<b>${esc(y.x.I.name)}</b>${gradePill(gradeOf(y.s))}<small>${gPct(y.s)}%</small></span>`).join("");
  const D = bagDups(n);
  box.innerHTML = head + `<div class="bd-slots">${slots}</div>
    ${D.length ? `<p class="note warn bg-dup" style="margin:0 0 12px">${esc(dupText(D, x))}</p>` : ""}
    ${RER.has(n) ? (r => { const fv = x => subLabel(x.k) + " " + (/F$/.test(x.k) ? fmt(Math.round(num(x.v))) : (+num(x.v).toFixed(1)) + "%"), wo = echoByName(r.w.o.echo);
      return `<p class="note bg-rer">${RER_SVG}<span><b>Worth a Transducer, not the bin.</b> ${r.p.k ? `Its ${esc(r.p.lock.map(fv).join(" and "))} ${r.p.k === 1 ? "is a rare roll" : "are rare rolls"}: lock ${r.p.k === 1 ? "it" : "them"} and reroll the rest` : "Reroll it"}, and there's a ${Math.round(r.pB * 100)}% chance it beats ${esc(r.best.x.I.name)}'s ${esc(wo ? wo.n : "weakest " + q0cost(r.w.o) + " echo")} (${r.w.g[0]}, ${gPct(r.w.g[2])}%). That's ${Math.round(r.p.edge)} times likelier than farming a fresh echo that good. Its best plan is on the Transducer tab.</span></p>`; })(RER.get(n)) : ""}
    ${DIS.has(n) ? (b => `<p class="note bg-dis">${DIS_SVG}<span><b>Nowhere to go.</b> It isn't an upgrade for any of your builds${b ? `, and its best fit is ${esc(b.x.I.name)}, where it's only ${gradeOf(b.s)[0]} (${gPct(b.s)}%)` : ", and nobody you've built uses its Sonata set with this main stat"}. In the game you can feed it to an echo you're levelling as EXP material, then remove it here.</span></p>`)(DIS.get(n).best) : ""}
    <div class="bd-edit">
      <div class="bd-left">
        <button type="button" class="bd-pick ${x ? "has" : ""}" data-gpick="${n}" title="${x ? "Change echo" : "Select echo"}">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<span class="plus">+</span>`}</button>
        <div class="bd-ename">${x ? esc(x.n) : "Select Echo"}</div>
        ${x ? `<span class="note">Cost ${e.cost}</span>` : `<div class="field"><span>Cost</span>${gSel(p + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]], e.cost)}</div>`}
        <div class="field"><span class="hq">Level${qi("The echo's level in the game. A substat unlocks every 5 levels: +5, +10, +15, +20 and +25. The main stat values follow the level.")}</span>${gSel(p + ".lv", ECHO_LV_OPTS, String(echoLv(e)))}</div>
        <div class="field"><span>Sonata</span>${gSel(p + ".set", setOpts, e.set || "", { search: true, icon: setIconSrc })}</div>
        <button class="btn-sm" data-gdel="${n}" style="margin-top:8px">Remove from bag</button>
      </div>
      <div>
        <h3>Main stat</h3>
        <div class="erow">${gSel(p + ".main", MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), e.main, { search: true })}${mainBox(e)}</div>
        <div class="erow"><span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
        <h3 class="bd-subh" style="margin-top:16px">Substats${f ? gradePill(gradeOf(f.s), on(f)) : ""}${rar}</h3>
        ${e.subs.map((s, j) => j >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(j + 1) * 5}</span></div></div>`
          : `<div class="erow">${gSel(`${p}.subs.${j}.k`, subOptsFor(e, j), s.k, { search: true })}${gSel(`${p}.subs.${j}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
        ${fits ? `<h3 class="hq" style="margin-top:16px">Suits${qi("Who could wear this echo, best first: resonators whose build has a bonus of its Sonata set or whose build guide lists it, and whose recommended main stats at this cost include its main stat. The grade is how close its substats come to the best five substats for them.\n\nResonators who don't use its Sonata set aren't listed. Dimmed (only when fewer than six fit): its main stat isn't one recommended for them.")}</h3><div class="bg-fits">${fits}</div>` : ""}
      </div>
    </div>`;
}
// redraw after an edit: changed grades bounce, and the field that was changed keeps the focus
function bagRedraw(path) {
  const box = $("ecBag"), G = () => [...box.querySelectorAll(".bd-slotw .sim-grade, .bd-subh .sim-grade")], old = G().map(g => g.textContent), hadDup = !!box.querySelector(".bg-dup");
  renderBag();
  G().forEach((g, j) => { if (old[j] != null && g.textContent !== old[j]) replayClass(g, "chg"); });
  if (!hadDup) { replayClass(box.querySelector(".bg-dup"), "in"); replayClass(box.querySelector(".bd-slot.on .dupw"), "in"); }
  const fb = path && box.querySelector(`[data-g="${path}"] .dd-btn`); if (fb) fb.focus({ preventScroll: true });
}
function onBagInput(ev) {
  const t = ev.target, path = t.dataset && t.dataset.g, m = path && /^(\d+)[.](.+)$/.exec(path);
  if (!m || !BAG[+m[1]]) return;
  const n = +m[1], f = m[2], ec = BAG[n], v = t.value;
  let k;
  if (f === "cost") { BAG[n] = fixVals(Object.assign(newEcho(+v), { lv: ec.lv, set: ec.set || "", echo: "", subs: ec.subs })); }
  else if (f === "set") { const x = echoByName(ec.echo); ec.set = v; if (v && x && !(x.s || []).includes(v)) ec.echo = ""; }
  else if (f === "main") setMain(ec, v);
  else if (f === "lv") {   // the values follow the new level; substats past its limit go (Undo brings them back)
    const old = JSON.stringify(ec);
    ec.lv = +v; fixVals(ec);
    const cap = subCap(ec), lost = ec.subs.filter((s, j) => j >= cap && s.k).length;
    lvClip(ec);
    if (lost) setTimeout(() => undoBar(`${lost === 1 ? "A substat was" : lost + " substats were"} removed: a +${ec.lv} echo has ${cap}`, () => {
      const at = BAG.indexOf(ec); if (at < 0) return; BAG[at] = JSON.parse(old); bagSave(); if (state.view === "echoes" && ecTab.t === "bag") renderBag();
    }), 0);
  }
  else if ((k = /^subs[.](\d)[.]k$/.exec(f))) {
    if (subTaken(ec, v, +k[1])) { renderBag(); return; }
    const s = ec.subs[k[1]]; s.k = v; if (!(ROLLS[v] || []).includes(num(s.v, NaN))) s.v = "";
  }
  else if ((k = /^subs[.](\d)[.]v$/.exec(f))) ec.subs[k[1]].v = v;
  else return;
  bagSave(); bagRedraw(path);
}
// the echo picker's choice for a bag echo: the echo decides the cost (a new cost resets the main stat, the substats stay)
function bagPick(name) {
  const i = ep.slot, old = BAG[i], x = echoByName(name);
  if (!old || !x) return;
  const e = x.c === +old.cost ? old : (BAG[i] = Object.assign(newEcho(x.c), { lv: old.lv, subs: old.subs }));
  e.echo = x.n; fixVals(e);
  const s = x.s || [];
  e.set = [ep.set, old.set].find(n => n && s.includes(n)) || s[0] || "";
  ep.fresh = false; bagSave();
  closeEchoPicker(); renderBag();
  const box = $("ecBag");
  replayClass(box.querySelector(`.bd-slot[data-gslot="${i}"]`), "ping");
  replayClass(box.querySelector(".bd-edit"), "swap");
}
$("ecBag").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onBagInput(e); });
$("ecBag").addEventListener("click", e => {
  const box = $("ecBag");
  if (e.target.closest("[data-gadd]")) {   // a new echo, straight into the picker (closing it without a pick drops it again)
    BAG.push(Object.assign(newEcho(4), { set: "", echo: "" })); bag.sel = BAG.length - 1; bagSave(); renderBag();
    popIn(box.querySelectorAll(".bd-edit"));
    openEchoPicker(bag.sel, true); ep.fresh = true;
    return;
  }
  const s = e.target.closest("[data-gslot]");
  if (s) {
    const n = +s.dataset.gslot;
    if (n !== bag.sel) { bag.sel = n; renderBag(); replayClass(box.querySelector(".bd-edit"), "swap"); }
    replayClass(box.querySelector(`.bd-slot[data-gslot="${n}"]`), "ping");
    return;
  }
  const pk = e.target.closest("[data-gpick]");
  if (pk) { openEchoPicker(+pk.dataset.gpick, true); return; }
  if (e.target.closest("[data-gdis]")) {   // every echo with nowhere to go at once; Undo puts them all back where they were
    const idx = [...bagInfo().dis.keys()].sort((a, b) => a - b); if (!idx.length) return;
    const old = BAG.slice(), sel = bag.sel;
    for (let j = idx.length - 1; j >= 0; j--) BAG.splice(idx[j], 1);
    bag.sel = 0; bagSave(); renderBag(); popIn(box.querySelectorAll(".bd-slotw"));
    undoBar(`${idx.length} echo${idx.length === 1 ? "" : "es"} removed from the bag`, () => {
      BAG.splice(0, BAG.length, ...old); bag.sel = sel; bagSave();
      if (state.view === "echoes" && ecTab.t === "bag") renderBag();
    });
    return;
  }
  const d = e.target.closest("[data-gdel]");
  if (!d) return;   // goes at once; the bar at the bottom can bring it back
  const n = +d.dataset.gdel, old = BAG[n]; if (!old) return;
  BAG.splice(n, 1); bagSave(); renderBag(); popIn(box.querySelectorAll(".bd-edit"));
  const xi = echoByName(old.echo);
  undoBar(`${xi ? xi.n : "Echo"} removed from the bag`, () => {
    BAG.splice(Math.min(n, BAG.length), 0, old); bag.sel = n; bagSave();
    if (state.view === "echoes" && ecTab.t === "bag") renderBag();
  });
});

// ---------- best builds: each resonator's five echoes together. Usefulness is the average of their echo grades (an
// empty slot counts 0%); rarity is the typical echo's odds (the geometric mean of the five, a slot without substats counting 1 in 1)
const best = { by: store.get("wuwa.bbSort") === "rare" ? "rare" : "use", sc: store.get("wuwa.bbScope") === "for" ? "for" : "all" };
const avName = I => /^Rover \(/.test(I.name) ? "Rover" : I.name;
// rarity "Overall" or "For them" (Best Echoes and Best Builds, rarity view)
// a one-piece toggle: the highlight slides to the picked option. The lists re-render on a switch, so it's drawn where it
// was last time (SEG_AT) and segGo() then moves it to the new one.
const SEG_AT = {};
const segSw = (id, items, val, attr, cls) => {
  const i = Math.max(0, items.findIndex(([v]) => v === val)), f = id in SEG_AT ? SEG_AT[id] : i; SEG_AT[id] = i;
  return `<div class="seg${cls ? " " + cls : ""}" id="${id}" role="group" style="--n:${items.length};--i:${f}" data-to="${i}"><span class="seg-ind"></span>${items.map(([v, l], j) => `<button type="button" class="seg-b${j === i ? " on" : ""}" ${attr}="${v}" aria-pressed="${j === i}">${l}</button>`).join("")}</div>`;
};
const segGo = root => root.querySelectorAll(".seg[data-to]").forEach(el => { void el.offsetWidth; el.style.setProperty("--i", el.dataset.to); el.removeAttribute("data-to"); });
// off (the usefulness view): still there but invisible, so nothing beside it moves; it fades in when rarity is picked
const SC_OFF = {};
const scope = (p, v, off) => { const id = p + "Scope", was = SC_OFF[id]; SC_OFF[id] = !!off;
  return segSw(id, [["all", "Overall"], ["for", "For them"]], v === "for" ? "for" : "all", "data-" + p + "sc", "sm sc-pills" + (off ? " off" : was ? " in" : "")); };
function buildScores() {
  const out = [];
  Object.keys(BUILDS).forEach(key => {
    const b = BUILDS[key];
    if (!b || !Array.isArray(b.echoes) || !b.echoes.some(q => (q.subs || []).some(x => x.k && parseFloat(x.v) > 0))) return;
    let I, want, GR = [];
    try { I = buildInfoFor(key, b); want = echoWants(I, b); } catch (e) { return; }
    try { GR = echoGrades(I, b); } catch (e) { }
    const per = b.echoes.map((q, i) => ({ q, g: GR[i], r: echoRarity(q, want), rf: echoForOdds(q, want, I.name) }));
    const use = per.reduce((a, x) => a + (x.g ? x.g[2] : 0), 0) / 5;
    const L = per.reduce((a, x) => a + (x.r && x.r.n > 1 ? Math.log10(x.r.n) : 0), 0) / 5;
    const Lf = per.reduce((a, x) => a + (x.rf && x.rf.n > 1 ? Math.log10(x.rf.n) : 0), 0) / 5;
    const g = ECHO_GRADES.find(t => use >= t[0] - 1e-9);
    // their stats as on the Attributes screen: typed on the build, else worked out from it
    const ty = b.stats || {}, typed = k => ty[k] !== "" && ty[k] != null && isFinite(parseFloat(ty[k]));
    let C = {}; try { C = calcStats(I.name, b, I.wr, I.el); } catch (e) { }
    const st = {}; ["hp", "atk", "def", "er", "cr", "cd"].forEach(k => { st[k] = typed(k) ? { v: parseFloat(ty[k]), t: true } : C[k] !== "" && C[k] != null ? { v: parseFloat(C[k]), t: false } : null; });
    out.push({ key, b, I, want, per, use, st, grade: [g[1], g[2], use], n: Math.pow(10, L), nf: Math.pow(10, Lf), done: per.filter(x => x.g).length,
      cv: b.echoes.reduce((a, q) => a + echoCV(q), 0) });
  });
  return out;
}
let bbEcp = [];   // the hover cards of the echo rings drawn last
function renderBest() {
  const all = buildScores(), box = $("ecBest");
  bbEcp = [];
  if (!all.length) { box.innerHTML = `<div class="panel-head"><h2>Best builds</h2></div><div class="empty" style="text-align:center">No builds with echo substats yet. Open a character from Collection and fill in their echoes: they show up here.</div>`; return; }
  const FT = best.by === "rare" && best.sc === "for", NN = x => FT ? x.nf : x.n;
  const byUse = all.slice().sort((a, b) => b.use - a.use || b.n - a.n), byRare = all.slice().sort((a, b) => NN(b) - NN(a) || b.use - a.use);
  const l = best.by === "rare" ? byRare : byUse;
  const elIc = I => /^Rover \(/.test(I.name) && typeIcon(I.el) ? `<img class="bb-el" src="${esc(typeIcon(I.el))}" alt="" data-tip="${esc(I.el)}">` : "";
  const rTip = x => `About 1 in ${fmtOdds(NN(x))} for a typical echo of this build${FT ? ", counting only the substats " + esc(x.I.name) + " wants" : ""}: the geometric mean of its five echoes' odds (an echo without ${FT ? "wanted " : ""}substats counts as 1 in 1). Each echo's own odds are on the Best Echoes tab.`;
  const chip = x => rarChip({ n: NN(x) }, rTip(x)) || `<span class="ev-rar r0" style="--g:var(--fg-50)" data-tip="${esc(rTip(x))}"><span class="w">Common</span></span>`;
  const pill = x => gradePill(x.grade, `${DOT}the average of their five echo grades${x.done < 5 ? " (" + (5 - x.done) + " without substats count 0%)" : ""}`);
  const ST6 = [["hp", "HP"], ["atk", "ATK"], ["def", "DEF"], ["er", "Energy Regen", 1], ["cr", "Crit Rate", 1], ["cd", "Crit DMG", 1]];
  const stats = x => {
    const l = ST6.filter(([k]) => x.st[k]); if (!l.length) return "";
    const allT = l.every(([k]) => x.st[k].t), anyT = l.some(([k]) => x.st[k].t);
    const tip = allT ? "As typed on their build (the game's Attributes screen)." : (anyT ? "Some are worked out from their build" : "Worked out from their build") + ", so HP, ATK and DEF can be 1 or 2 off from the game. Type the game's numbers into the build's Stats for exact ones.";
    return `<div class="bb-stats" data-tip="${esc(tip)}">${l.map(([k, n, pc]) => `<span class="bb-st${x.st[k].t ? "" : " calc"}"><small>${n}</small><b>${pc ? (+x.st[k].v.toFixed(1)) + "%" : fmt(Math.round(x.st[k].v))}</b></span>`).join("")}</div>`;
  };
  // each echo's ring: its grade colour by usefulness, its rarity tier (Overall or For them) by rarity
  // pointing at a ring shows the whole echo: its grade (or rarity) for them, then its stats
  const card = (p, x) => {
    const r = FT ? p.rf : p.r, U = best.by !== "rare";
    const sum = U ? (p.g ? `${gradePill(p.g)}<b>${gPct(p.g[2])}%</b><small>for ${esc(x.I.name)}</small>` : `<small>No substats yet</small>`)
      : `${rarChip(r) || `<span class="ev-rar r0" style="--g:var(--fg-50)"><span class="w">Common</span></span>`}${r ? `<b><small>1 in</small> ${fmtOdds(r.n)}</b>` : ""}<small>${FT ? "for " + esc(x.I.name) : "overall"}</small>`;
    return echoHeadHTML(p.q) + `<div class="ecs-g">${sum}</div>` + echoStatsHTML(p.q, U || FT ? x.want : null);
  };
  const ring = (p, x) => {
    const xi = echoByName(p.q.echo), img = xi && xi.i ? `<img src="${esc(xi.i)}" alt="">` : "", nm = xi ? xi.n : "Empty slot";
    const hov = bagBlank(p.q) ? `data-tip="${esc(nm)}"` : `data-tip="" data-ecp="${bbEcp.push(() => card(p, x)) - 1}"`;
    if (best.by !== "rare") return `<span class="bb-ec${p.g ? "" : " none"}${p.g && p.g[0] === "Divine" ? " my" : ""}" style="--g:${p.g ? p.g[1] : "var(--input)"}" ${hov}>${img}</span>`;
    const r = FT ? p.rf : p.r, t = rarTier(r);
    return `<span class="bb-ec${r ? "" : " none"}${t && t.lvl >= 5 ? " my" : ""}" style="--g:${t ? t.col : r ? "color-mix(in oklab,var(--fg) 22%,transparent)" : "var(--input)"}" ${hov}>${img}</span>`;
  };
  // the top 3 on a podium, by the sort picked (the same cards as Best Echoes), with their stats and five echoes
  const U = best.by !== "rare", MED = ["var(--five)", "var(--four)", "var(--three)"];
  const big = x => U ? `<span class="rk-odds" style="color:${x.grade[1]}">${gPct(x.use)}<small style="margin:0 0 0 1px">%</small></span>`
    : `<span class="rk-odds"><small>1 in</small> ${fmtOdds(NN(x))}<small style="margin:0 0 0 3px">per echo</small></span>`;
  const pod = l.length >= 3 ? l.slice(0, 3) : [];
  const podium = pod.length ? `<div class="rk-pod">${pod.map((x, j) => `<div class="rk-card bb-pc p${j + 1}" role="button" tabindex="0" data-bb="${esc(x.key)}" style="--m:${MED[j]}" title="Open ${esc(x.I.name)}'s build">
      <span class="rk-medal">${j + 1}</span>${avatar(avName(x.I), x.I.q)}
      <span class="bb-nm">${esc(x.I.name)}${elIc(x.I)}</span>
      ${big(x)}<span class="rk-tags">${U ? pill(x) : chip(x)}</span>
      <span class="bb-ecs">${x.per.map(p => ring(p, x)).join("")}</span>${stats(x)}</div>`).join("")}</div>` : "";
  const rows = l.slice(pod.length).map((x, j) => `<div class="bb-row" role="button" tabindex="0" data-bb="${esc(x.key)}" title="Open ${esc(x.I.name)}'s build">
      <span class="rk-n">${j + pod.length + 1}</span>
      <span class="rk-who">${avatar(avName(x.I), x.I.q)}<span>${esc(x.I.name)}</span>${elIc(x.I)}</span>
      <span class="bb-ecs">${x.per.map(p => ring(p, x)).join("")}</span>
      ${U ? `<span class="bb-use"><b>${gPct(x.use)}%</b>${pill(x)}</span>` : `<span class="bb-rar">${chip(x)}<span class="rk-odds"><small>1 in</small> ${fmtOdds(NN(x))}</span></span>`}
      <span class="bb-cv" data-tip="Crit Value of the five echoes">CV <b>${x.cv.toFixed(1)}</b></span></div>`).join("");
  const help = "Each resonator's five echoes.\n\nUsefulness is judged for that resonator: the average of their five echo grades (Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder). An empty slot or one without substats counts as 0%, so a full build ranks above a half-done one.\n\nRarity is how lucky the echoes are: the odds of a typical echo of the build (the geometric mean of the five), with the same tiers and gems as single echoes. Overall counts how good all their substat rolls are, the same whoever wears them. For them counts only the substats that resonator wants: getting those exact ones, rolled this well.\n\nClick a resonator to open their build.";
  box.innerHTML = `<div class="panel-head ph3"><h2 class="hq">Best builds${qi(help)}</h2>${segSw("bbSort", [["use", "By usefulness"], ["rare", "By rarity"]], best.by, "data-by")}<div class="ev-right">${scope("bb", best.sc, best.by !== "rare")}</div></div>
    ${podium}${rows ? `<div class="bb-list">${rows}</div>` : ""}`;
  segGo(box);
}
$("ecBest").addEventListener("click", e => {
  const sc = e.target.closest("[data-bbsc]");
  if (sc) { if (best.sc !== sc.dataset.bbsc) { best.sc = sc.dataset.bbsc; store.set("wuwa.bbScope", best.sc); renderBest(); popIn($("ecBest").querySelectorAll(".rk-card, .bb-row")); } return; }
  const s = e.target.closest("[data-by]");
  if (s) { if (best.by !== s.dataset.by) { best.by = s.dataset.by; store.set("wuwa.bbSort", best.by); renderBest(); popIn($("ecBest").querySelectorAll(".rk-card, .bb-row")); } return; }
  const c = e.target.closest("[data-bb]"); if (!c) return;
  bld.key = c.dataset.bb; bld.b = null; bld.slot = 0;
  location.hash = "#build/" + c.dataset.bb;
});
$("ecBest").addEventListener("mouseover", e => {
  const a = e.target.closest("[data-ecp]"), f = a && bbEcp[+a.dataset.ecp];
  if (f) ecPop.show(a, f()); else if (ecPop.cur) ecPop.hide();
});
$("ecBest").addEventListener("mouseleave", () => ecPop.hide());
$("ecBest").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-bb]")) { e.preventDefault(); e.target.click(); } });

// ---------- rarest echoes: every echo on every build, ranked by how lucky its substat rolls are (the same whoever wears it)
const rare = { who: "", all: false, by: store.get("wuwa.rkSort") === "rare" ? "rare" : "use", sc: store.get("wuwa.rkScope") === "for" ? "for" : "all" };
function buildInfoFor(key, b) {   // buildInfo() for any build, not only the open one
  const k0 = bld.key, b0 = bld.b;
  bld.key = key; bld.b = b;
  try { return buildInfo(); } finally { bld.key = k0; bld.b = b0; }
}
function rareEchoes() {
  const out = [];
  Object.keys(BUILDS).forEach(key => {
    const b = BUILDS[key];
    if (!b || !Array.isArray(b.echoes) || !b.echoes.some(q => (q.subs || []).some(x => x.k && parseFloat(x.v) > 0))) return;
    let I, want, GR = [];
    try { I = buildInfoFor(key, b); want = echoWants(I, b); } catch (e) { return; }
    try { GR = echoGrades(I, b); } catch (e) { }
    b.echoes.forEach((q, i) => {
      const r = echoRarity(q, want);
      const rf = echoForOdds(q, want, I.name);
      if (r && isFinite(r.n)) out.push({ key, i, q, I, want, r, t: rarTier(r), g: GR[i], rf, tf: rarTier(rf) });
    });
  });
  return out.sort((a, b) => b.r.n - a.r.n);
}
function renderRare() {
  const all = rareEchoes(), box = $("ecRare");
  const owners = [...new Map(all.map(x => [x.key, x.I])).entries()].sort((a, b) => a[1].name.localeCompare(b[1].name));
  if (rare.who && !owners.some(([k]) => k === rare.who)) rare.who = "";
  const U = rare.by === "use", FT = !U && rare.sc === "for", gs = x => x.g ? x.g[2] : -1;
  // the rarity shown: overall (the same whoever wears it) or for the one wearing it (only their wanted substats)
  const R = x => FT ? x.rf || { n: 1, k: 0, who: x.I.name } : x.r, T = x => FT ? x.tf : x.t;
  const l = (rare.who ? all.filter(x => x.key === rare.who) : all).slice().sort(U ? (a, b) => gs(b) - gs(a) || b.r.n - a.r.n : (a, b) => R(b).n - R(a).n || gs(b) - gs(a));
  const pic = I => /^Rover \(/.test(I.name) ? "Rover" : I.name;
  const help = "Every echo on your builds that has substats. Sort them two ways:\n\nBy usefulness: the grade it gets for whoever wears it (Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder), from how close its substats come to the best five for them.\n\nBy rarity: how lucky it is, about 1 in how many echoes is this lucky (from the game's published odds). Two ways:\nOverall: how good its substat rolls are, whichever stats they are, so it's the same whoever wears it.\nFor them: only the substats the one wearing it wants count: getting those exact ones, rolled this well. Stats they don't use are dimmed.\n\nA rare echo isn't always the best one: the grade badge is what it's worth to them. Click an echo to open that build.";
  const tally = {}; l.forEach(x => { const t = T(x); if (t) tally[t.lvl] = (tally[t.lvl] || 0) + 1; });
  const gTally = {}; l.forEach(x => { if (x.g) gTally[x.g[0]] = (gTally[x.g[0]] || 0) + 1; });
  // how many of each grade (usefulness) or rarity tier (rarity), as tiles under the head
  const sumL = U ? ECHO_GRADES.map(t => [gTally[t[1]] || 0, `<span class="sim-grade sm${t[1] === "Divine" ? " dv" : ""}" style="--g:${t[2]}">${t[1]}</span>`, t[1], t[2]])
    : [...RAR_TIERS.map((t, j) => [tally[j + 1] || 0, `<span class="ev-rar r${j + 1}" style="--g:${t[1]}"><span class="w">${t[0]}</span></span>`, t[0], t[1]]).reverse(),
       [l.filter(x => !T(x)).length, `<span class="ev-rar r0" style="--g:var(--fg-50)"><span class="w">Common</span></span>`, "Common", "var(--fg-50)"]];
  const sum = l.length ? `<span class="rk-tot"><b>${l.length}</b>${l.length === 1 ? "echo" : "echoes"}</span>${sumL.filter(([n]) => n).map(([n, chip, name, col], j) =>
    `<span class="rk-st" style="--d:${j * 40}ms;--gc:${col}" data-tip="${n} of ${l.length} (${Math.round(n / l.length * 100)}%) ${n === 1 ? "is" : "are"} ${name}${name === "Common" ? " (under 1 in 100)" : ""}${U || FT ? " for whoever wears them" : ""}">${chip}<b>${n}</b><i style="--w:${(n / l.length * 100).toFixed(1)}%"></i></span>`).join("")}` : "";
  const filter = owners.length > 1 ? csel('id="rkWho"', [["", "All resonators"], ...owners.map(([k, I]) => [k, I.name])], rare.who,
    { icon: k => k ? ICONS[pic(owners.find(o => o[0] === k)[1])] || "" : "", cls: "rk-who-sel" }) : "";
  const fvS = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
  const tierOf = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
  const subs = x => `<span class="rk-subs">${x.q.subs.filter(s => s.k && parseFloat(s.v) > 0)
    .map(s => `<span class="rk-sub t${tierOf(s.k, num(s.v))}${FT && !x.want[s.k] ? " off" : ""}">${esc(subLabel(s.k))} <b>${fvS(s.k, s.v)}</b></span>`).join("")}</span>`;
  const slot = x => { const xi = echoByName(x.q.echo), si = setIconSrc(x.q.set);
    return `<span class="bd-slot ${xi ? "has" : ""}"${echoTip(x.q)}>${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">?</span>`}<span class="cost">${x.q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>`; };
  const ename = x => { const xi = echoByName(x.q.echo); return esc(xi ? xi.n : "Cost " + x.q.cost + " echo"); };
  const who = x => `<span class="rk-who">${avatar(pic(x.I), x.I.q)}<span>${esc(x.I.name)}</span></span>`;
  const odds = x => `<span class="rk-odds"><small>1 in</small> ${fmtOdds(R(x).n)}</span>`;
  const pct = x => `<span class="rk-odds" style="color:${x.g ? x.g[1] : "var(--fg-50)"}">${x.g ? gPct(x.g[2]) : 0}<small style="margin:0 0 0 1px">%</small></span>`;
  const big = x => U ? pct(x) : odds(x);
  const glow = x => { if (U) return !x.g ? "" : x.g[0] === "Divine" ? " my" : x.g[0] === "Godly" ? " ur" : ""; const t = T(x); return t && t.lvl >= 5 ? " my" : t && t.lvl >= 4 ? " ur" : ""; };
  const MED = ["var(--five)", "var(--four)", "var(--three)"];
  const pod = l.length >= 3 ? l.slice(0, 3) : [];
  const podium = pod.length ? `<div class="rk-pod">${pod.map((x, j) => `<div class="rk-card p${j + 1}${glow(x)}" role="button" tabindex="0" data-rk="${esc(x.key)}|${x.i}" style="--m:${MED[j]}" title="Open ${esc(x.I.name)}'s build">
      <span class="rk-medal">${j + 1}</span>${slot(x)}
      <span class="rk-name"><b>${ename(x)}</b><span>${esc(x.q.set || "No Sonata set")}</span></span>${who(x)}
      ${big(x)}<span class="rk-tags">${U ? gradePill(x.g) : rarChip(R(x)) || `<span class="rk-none">Common</span>`}</span>${subs(x)}</div>`).join("")}</div>` : "";
  const rest = l.slice(pod.length), shown = rare.all ? rest : rest.slice(0, 17);
  const rows = shown.map((x, j) => `<div class="rk-row${glow(x)}" role="button" tabindex="0" data-rk="${esc(x.key)}|${x.i}" title="Open ${esc(x.I.name)}'s build">
      <span class="rk-n">${j + pod.length + 1}</span>${slot(x)}
      <span class="rk-name"><b>${ename(x)}</b><span>${esc(x.q.set || "No Sonata set")}</span></span>${who(x)}${subs(x)}
      ${U ? `<span class="rk-g">${gradePill(x.g)}${x.g ? `<span class="rk-pct">${gPct(x.g[2])}%</span>` : ""}</span>`
        : `<span class="rk-rar">${rarChip(R(x)) || `<span class="rk-none">Common</span>`}${odds(x)}</span>`}</div>`).join("");
  const more = rest.length > shown.length ? `<button class="btn-sm rk-more" data-rkall>Show all ${l.length}</button>` : rare.all && rest.length > 17 ? `<button class="btn-sm rk-more" data-rkall>Show top 20</button>` : "";
  box.innerHTML = `<div class="panel-head ph3"><h2 class="hq">Best echoes${qi(help)}</h2>${segSw("rkSort", [["use", "By usefulness"], ["rare", "By rarity"]], rare.by, "data-rkby")}<div class="ev-right">${scope("rk", rare.sc, U)}</div></div>
    ${sum || filter ? `<div class="rk-sum">${sum}${filter ? `<span class="rk-fl">${filter}</span>` : ""}</div>` : ""}${l.length ? podium + (rows ? `<div class="rk-list">${rows}</div>` : "") + more
      : `<div class="empty" style="text-align:center">No echoes with substats yet. Open a character from Collection and fill in their echoes: they show up here.</div>`}`;
  segGo(box);
}
$("ecRare").addEventListener("change", e => { if (e.target.id === "rkWho") { rare.who = e.target.value; rare.all = false; renderRare(); popIn($("ecRare").querySelectorAll(".rk-card, .rk-row")); } });
$("ecRare").addEventListener("click", e => {
  const sc = e.target.closest("[data-rksc]");
  if (sc) { if (rare.sc !== sc.dataset.rksc) { rare.sc = sc.dataset.rksc; store.set("wuwa.rkScope", rare.sc); renderRare(); popIn($("ecRare").querySelectorAll(".rk-card, .rk-row")); } return; }
  const sb = e.target.closest("[data-rkby]");
  if (sb) { if (rare.by !== sb.dataset.rkby) { rare.by = sb.dataset.rkby; store.set("wuwa.rkSort", rare.by); renderRare(); popIn($("ecRare").querySelectorAll(".rk-card, .rk-row")); } return; }
  if (e.target.closest("[data-rkall]")) { rare.all = !rare.all; renderRare(); if (rare.all) popIn($("ecRare").querySelectorAll(".rk-row")); return; }
  const c = e.target.closest("[data-rk]"); if (!c) return;
  const [key, i] = c.dataset.rk.split("|");
  bld.key = key; bld.b = null; bld.slot = +i; bld.flash = +i;
  location.hash = "#build/" + key;
});
$("ecRare").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-rk]")) { e.preventDefault(); e.target.click(); } });
function setPath(obj, path, val) {
  const p = path.split(".");
  let o = obj;
  for (let i = 0; i < p.length - 1; i++) o = o[p[i]];
  o[p[p.length - 1]] = val;
}
function onEchoInput(e) {
  const t = e.target, path = t.dataset && t.dataset.p;
  if (!path) return;
  if (path === "cur") { EC.cur = t.value; ecSave(); renderEchoes(); return; }
  if (path.indexOf("kit.") === 0) {
    const k = ecKey();
    if (!EC.kits[k]) EC.kits[k] = Object.assign(defaultKit(EC.cur), { name: EC.cur });
    EC.kits[k][path.slice(4)] = t.value;
    EC.kits[k].known = true; EC.kits[k].sure = true;
  } else {
    const c = ecChar(), which = path[0];
    if (/^[AB][.]cost$/.test(path)) { c[which] = keepMain(fixVals(Object.assign(newEcho(+t.value), { lv: c[which].lv, subs: c[which].subs, set: c[which].set })), c[which].main); }
    else if (/^[AB][.]main$/.test(path)) { c[which].main = t.value; fixVals(c[which]); }
    else if (/^[AB][.]echo$/.test(path)) {
      const x = echoByName(t.value), o = c[which];
      if (x && +x.c !== +o.cost) c[which] = keepMain(fixVals(Object.assign(newEcho(x.c), { lv: o.lv, subs: o.subs, set: o.set, from: o.from })), o.main);
      c[which].echo = t.value;
      if (x && (x.s || []).length === 1) c[which].set = x.s[0];
    }
    else if (/^[AB][.]lv$/.test(path)) { c[which].lv = +t.value; fixVals(c[which]); lvClip(c[which]); }
    else if (/^[AB][.]subs[.]\d+[.]k$/.test(path)) {   // new substat type: keep the value only if that stat can roll it
      const j = +path.split(".")[2], s = c[which].subs[j];
      if (subTaken(c[which], t.value, j)) { renderEchoes(); return; }
      s.k = t.value;
      if (!(ROLLS[s.k] || []).includes(num(s.v, NaN))) s.v = "";
    }
    else setPath(c, path, t.value);
  }
  ecSave();
  if (t.dataset.re) renderEchoes(); else renderEchoOut();
}
$("view-echoes").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-simtop]")) { e.preventDefault(); e.target.click(); } });
$("view-echoes").addEventListener("input", e => { if (e.target.tagName === "INPUT") onEchoInput(e); });
$("view-echoes").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onEchoInput(e); });
$("view-echoes").addEventListener("click", e => {
  if (e.target.closest("[data-tune]")) { simTune(); return; }
  const stp = e.target.closest("[data-simtop]");
  if (stp) {
    const x = (SIM.stats.top10 || [])[+stp.dataset.simtop]; if (!x) return;
    SIM.last = simFromTop(x); renderSim();
    const sb = $("ecSim"); if (sb.getBoundingClientRect().top < 60) sb.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "start" });
    popIn(sb.querySelectorAll(".sim-row")); const g = sb.querySelector(".sim-rk"); if (g) replayClass(g, "pop");
    return;
  }
  const sr = e.target.closest("[data-simreset]");
  if (sr) { if (armed(sr, "Click again to reset")) { SIM.stats = { n: 0, dc: 0, best: 0, top: 0 }; simSave(); renderSim(); } return; }
  const cl = e.target.closest("[data-clear]");
  if (cl) {   // clears at once; the bar at the bottom can bring it back
    const c = ecChar(), w = cl.dataset.clear, key = ecKey(), old = JSON.stringify(c[w]);
    c[w] = newEcho(c[w].cost);   // same as a fresh card: cost kept, default main stat, no substats
    ecSave(); renderEchoCard(w); renderEchoOut();
    undoBar(w === "A" ? "Equipped Echo cleared" : "New Echo cleared", () => {
      if (!EC.chars[key]) return;
      EC.chars[key][w] = JSON.parse(old); ecSave();
      if (ecKey() === key) { renderEchoCard(w); renderEchoOut(); }
    });
    return;
  }
  const eq = e.target.closest("[data-equip]");
  if (eq) {   // New Echo goes on the build in place of the equipped one; the two cards trade places
    if (eq.disabled) return;
    const c = ecChar(), key = ecKey(), bb = BUILDS[key], i = c.A.from;
    if (!bb || i == null || !bb.echoes[i]) return;
    const was = { slot: JSON.stringify(bb.echoes[i]), stats: JSON.stringify(bb.stats || {}), A: JSON.stringify(c.A), B: JSON.stringify(c.B), S: JSON.stringify(c.S) };
    const pick = o => fixVals({ cost: o.cost, lv: o.lv, main: o.main, mainV: o.mainV, secV: o.secV, set: o.set || "", echo: o.echo || "", subs: JSON.parse(JSON.stringify(o.subs)) });
    const kit = ecKit(), C0 = buildCalcFor(key, bb);
    bb.echoes[i] = pick(c.B);
    // numbers read in the game wearing the old echo move by what the swap changes (stats, Sonata bonuses and all)
    const C1 = buildCalcFor(key, bb), d = k => { const a = parseFloat(C0[k]), b = parseFloat(C1[k]); return isFinite(a) && isFinite(b) ? b - a : 0; };
    const moved = (v, dv, flat) => { const x = parseFloat(v); return v === "" || v == null || !isFinite(x) ? v : String(flat ? Math.round(x + dv) : +(x + dv).toFixed(1)); };
    const st = bb.stats || {};
    ["hp", "atk", "def"].forEach(k => { st[k] = moved(st[k], d(k), true); });
    ["er", "cr", "cd", "elem", "heal", "skillD", "basicD", "heavyD", "libD"].forEach(k => { st[k] = moved(st[k], d(k)); });
    buildSave();
    const SK = { total: kit.stat, cr: "cr", cd: "cd", elem: "elem", heal: "heal", er: "er", basic: "basicD", heavy: "heavyD", skill: "skillD", lib: "libD" };
    Object.entries(SK).forEach(([k, b]) => { c.S[k] = moved(c.S[k], d(b), k === "total"); });
    const cnt = setCounts(setPieces(bb.echoes));
    c.S.sets = Object.entries(cnt).sort((a, b) => b[1] - a[1]).map(([n, k]) => ({ n, c: String(k) }));
    c.A = Object.assign(pick(bb.echoes[i]), { from: i });
    c.B = pick(JSON.parse(was.A));
    ecSave(); renderEchoes();
    popIn([$("ecA"), $("ecB")]);
    undoBar(`Equipped on ${EC.cur}'s build`, () => {
      const b2 = BUILDS[key], c2 = EC.chars[key]; if (!b2 || !c2) return;
      b2.echoes[i] = JSON.parse(was.slot); b2.stats = JSON.parse(was.stats); buildSave();
      c2.A = JSON.parse(was.A); c2.B = JSON.parse(was.B); c2.S = JSON.parse(was.S); ecSave();
      if (ecKey() === key && state.view === "echoes") renderEchoes();
    });
    return;
  }
  const fr = e.target.closest("[data-from]");
  if (fr) {   // load one of the build card's echoes into Equipped Echo
    const i = +fr.dataset.from, q = (BUILDS[ecKey()] || { echoes: [] }).echoes[i];
    if (!q) return;
    const c = ecChar();
    c.A = JSON.parse(JSON.stringify({ cost: q.cost, lv: q.lv, main: q.main, mainV: q.mainV, secV: q.secV, set: q.set || "", echo: q.echo || "", subs: q.subs }));
    c.A.from = i;
    ecSave(); renderEchoCard("A"); renderEchoOut();
    replayClass($("ecA").querySelector(`.bd-slot[data-from="${i}"]`), "ping");
    popIn([...$("ecA").children].slice(3));
    return;
  }
  const fb = e.target.closest("[data-fillb]");
  if (fb) {   // two clicks, since it overwrites what's typed in
    if (!fb.dataset.armed) {
      fb.dataset.armed = "1"; fb.textContent = "Click again to replace"; fb.classList.add("warn");
      setTimeout(() => { if (fb.isConnected) { delete fb.dataset.armed; fb.textContent = "Fill from build"; fb.classList.remove("warn"); } }, 3000);
      return;
    }
    const bb = BUILDS[ecKey()];
    if (bb) { fillFromBuild(ecChar().S, ecKit(), bb); ecSave(); renderEchoStats(); renderEchoOut(); playMotion($("ecStats"), null); }
    return;
  }
  const b = e.target.closest(".sw[data-sw]"); if (!b) return;
  ecChar().S.sig = b.getAttribute("aria-checked") !== "true";
  ecSave(); renderEchoStats(); renderEchoOut();
});

// ================================================================== build cards
// Sonata sets (wutheringwaves.fandom.com): [name, pieces needed]. 2 = the usual 2-piece / 5-piece sets.
const SONATAS = [["Freezing Frost", 2], ["Molten Rift", 2], ["Void Thunder", 2], ["Sierra Gale", 2], ["Celestial Light", 2], ["Havoc Eclipse", 2],
  ["Rejuvenating Glow", 2], ["Moonlit Clouds", 2], ["Lingering Tunes", 2], ["Frosty Resolve", 2], ["Eternal Radiance", 2], ["Midnight Veil", 2],
  ["Empyrean Anthem", 2], ["Tidebreaking Courage", 2], ["Gusts of Welkin", 2], ["Windward Pilgrimage", 2], ["Flaming Clawprint", 2],
  ["Pact of Neonlight Leap", 2], ["Halo of Starry Radiance", 2], ["Rite of Gilded Revelation", 2], ["Trailblazing Star", 2], ["Chromatic Foam", 2],
  ["Sound of True Name", 2], ["Wishes of Quiet Snowfall", 2], ["Reel of Spliced Memories", 2], ["Song of Feathered Trace", 2],
  ["Heart of Evil's Purge", 2], ["Lamp of Nether Road", 2], ["Heart of Sworn Vigil", 2], ["Flash of Electric Reflection", 2],
  ["Flower of Tinged Yearning", 2], ["Dream of the Lost", 3], ["Law of Harmony", 3], ["Crown of Valor", 3], ["Flamewing's Shadow", 3],
  ["Thread of Severed Fate", 3], ["Shadow of Shattered Dreams", 1]];
const SKILLS = [["na", "Normal Attack", "Basic"], ["skill", "Resonance Skill", "Skill"], ["forte", "Forte Circuit", "Forte"],
  ["lib", "Resonance Liberation", "Liberation"], ["intro", "Intro Skill", "Intro"]];
const BUILD_COSTS = [4, 3, 3, 1, 1];
const COST_MAX = 12;   // the game caps a resonator's five echoes at 12 cost
const costSum = es => es.reduce((a, q) => a + (+q.cost || 0), 0);
// the most slot i may cost. Only slots with an echo in them count: an empty slot's cost is just where it starts (4-3-3-1-1),
// so a 4-4-1-1-1 build can put its second 4-cost in before the 3-cost slot is changed
const costRoom = (b, i) => COST_MAX - b.echoes.reduce((a, q, j) => a + (j !== i && q.echo ? +q.cost || 0 : 0), 0);
// after slot i got pricier: empty slots step down (to 3, then 1), from the last one, until the five fit in 12 again.
// Their Sonata set and substats stay; the main stat goes to the recommended one for that cost.
function costFit(b, i) {
  for (const c of [3, 1]) for (let j = b.echoes.length - 1; j >= 0 && costSum(b.echoes) > COST_MAX; j--) {
    const q = b.echoes[j]; if (j === i || q.echo || +q.cost <= c) continue;
    b.echoes[j] = Object.assign(bldEcho(c), { set: q.set, subs: q.subs });
  }
}
// echoes from the wiki: { n: name, c: cost, s: [Sonata sets it can have], i: icon }
const echoList = () => (DATA && DATA.echoes) || [];
const echoByName = n => n ? echoList().find(x => x.n === n) : null;
const G8_LOGO = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADwAAAA8CAMAAAANIilAAAAABGdBTUEAALGPC/xhBQAAAAFzUkdCAK7OHOkAAABUUExURQEBAKqXOCMiIO3t7RIPBlZMGNvCSv/hUf/////lUvb29sy1Q/reUbikPTc3N5KDMHJyclhYWNra2oODg5WVlcbGxnRnJTkyEENDQ+zRTrOzs6KiomUXTQAAAAJGSURBVEjH7ZfbdqQgFERLQO0GlZt4/f//HNSO2kaUJDMPs1bqSbLYkUud8jQePxB+4b8BG3M9voJ5R95mm6qi8bCG2o8tunj4MYAYvsoQjHHLpq5WugNItYoAnVa1o9cwd8rPDIkox8MwVX4KSxuZJEm5kx/KJp3+rTYhmPrVpmVfPE9V9GXKUJkAXIOVxTMP6lmUBDYAa8gLdMYTdPwU5hXKO1iA0FOYBuHia3DfNP2Kbs9R8LMExMezYNvfY+EdgOTfwWZUypLdntN03bN/zjaYWaVqs4N5/XL0dtpFsTvs/WnPYpavcA1USmnE3DO0Ut7GdoUrKD7lR4zDpkzhFmSFGYYlMEiZX3n7KdolYhywwt38Zh9VYI3o8/OqygvRMCzhZlGt8ADUM+23jdaXcykOKn1Bt8wnipvmjwz1dtoWy7v5WOFCZKTLe5fZr3v2cann67bLnbFPWmA7L1pB071J6rlOBzKlkEyEyA4SIpE+R0CGue7tm8Mc8+nqCIjMXil0OOcphzLZgg2PgcG9e1uB1Rpt5u0UVp610CN57XiDqZ43ld6onWZpeqwqahmixCw9KUlHolgXquf2ftlfDsDY9LzRFSyzGyUX8Ikvjy69gO8VgPlPYG/4NrlRGvrQPUYw2V+ddS9fKXACc98YtFL0RX4WQr3wRbX5+lNbseR3mzaNPKhp0imFdr4+6YaM7YL1wSprblopbobafwC0rtgH4wf+EzMYHt+4+rZqWuixfYrueh2ZM+ubLXOg2/39mfDfwX8A7U9rcHwVGBMAAAAASUVORK5CYII=";   // the build guide site's bee, shown on its button
// the game's own app icon (48px), for links to the official site
const WW_LOGO = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAABrpSURBVGhDhXkFdFZn2m3uP//M7d9pi8fd3d1dvrgbSSBCSNAgCQSXIAVKSZEipVCYEjRYcZrgEocIcSSBAgdoixRq++73BKZ37nTNfdd61jmfkG/v59mPHZT+7MybN++/7jx4knjn4bOdvQ+k9p77j5/c/u6JdPs7SbovPZOePHssXWzolUq29EjJK+5J4z+ulqKTCqTA6AIpbewKqXD6fGnm8nXSqInLpNQx86TF5f+QyrcekjZXnOW1Uipee06KKD4jhU05JpWsuyg9f/lS+vW33/5pv/0u2xNax++///41LQXAf7+F959Pa3d/UO+DJzWPfnwD6cXPuP/0BfqlH3H/yXNIP77Csx9/QMXZu8hYdReJy/uR8Uk/kgrL4eGfgpScYuQVLcao8XMRlTYF0ekzMG7mWpR/eRTL1ldi9op/IL94FWZ8cgChRUcRNaMKQZO+walrd4jvPx+SqKcp3sL889Pada/k7sPvCfYlOu5+h05ad98jMALoe/QU3z1+hLLtrQie1YmYhd2IKrmMhFnX4B03E3YuCoQlFCEqeSI8AjIRED4ekcnFmFm2Das37UNhyQooUorgHT0OSQWLMGHBZoxbsBORU4+gdP1FAfAt1P98+L05b+H+62ls65n26IfX6Lr3CLd6+tF57zv09D9CL8Hf/e4JqBws3dEGv+JbiF3YgZAJJ+GdtRMxJZfgFr8clvYhiKHXA8MT4eSVwmshozAfE2euhndYOkydIhAUNwG5kxeifPPXuHC1Ds+f/4BHz16itvUBnv3wXLaXr37Cz7/88hbunx+SmPUW9sBpab/rTb0T8GO0374vm/C+AH/7gUTZPMNXxzsQML0VsfPbETD2CNxSvoB35tfwz90PA9/5sGUEkjLHwtFdAd/gDIRE5SI+oxjGNj5QN3SCi38iolPzGaFc+IanIiFjHIrnLsecstU4+M1pNLV0oOdOP6P8BP3fPca9+4/w22+/vYX874ckgmXwVVVV/32j43aj0Hj77f4BAnfuo6vvoSwd6ftnuNTUj9CSFihKb8E7pxJ2cethHb0WDvGbYBL6KcbMPoCSBRsRGJnNSHjA3W8kvMKmQtPQFWq6lrB29oebXyR8QxPg5hvBzyPgHRgNV977KZIQEJmOgJgsJGVPZsTKMHn2CpQuWYvrDS14/vKnt5D/9ZBAKy9/VWpo7wq/Q923dN2TrbW7TybRde8hHjz9gdp/hnGr25A0vxlZs08gdfKXGFlcgbSpuxCetw3ho8qxaMUOBEUVIDo5A2HRI+HmPwYm9vFQ1TSAsYUjrB29EJs0CpFxI+HiGQg372C4+4bCyz+c0YqGX2gc/BWJ8A1LgA8JeStSEZKQjeisIlQerx5A/OcnRqmhrXd7n/QCVxo6UHezC209fWjr7ccd6r616zb2HD6PLyqqUdvYjq7u26ipacTeg1ewYu0pTJ6xHYFhuQRqDWNLPzh5psLGKYZRCJfBG5pYw8zKCUGKeETFpcE/OJIWBQ/fEAQrYhEenSyT8QoIhyfJCBM55OgZBEffKIydsRJnLtS+xfrvh1HYpVTf1tXecfcRTl9sxKW6myTQj37K6cudu2FgZA91LStY2PhDEV+IiPiJ1PBCVpf5iEoYwx+Oh76JF0wsvGBhH00SAdDSs4WOoS10DUxhZGoDT78w2azsXDB23FRk501AQnIWimcsQEJKFnwDI+iEWASFxSErZzyCwhP4N23gFhiHiIwp2PjVfrx6/fOf5gMJ9CjVtXQ9baZsjlfXDhDo7cOjH3/C/LKVUFJ6H9q6dnB2TyCIZChiC+DinQ4njygkjSyAd1AGrOwj4eaTBe/gMdA3soKymiG0dI1hYGwBC2sn2dumFnYIDI1GZnahHIWZsxZh/sIVSEodjdG541E6qwyz5y7FKN4Loha2bsyPcDj4RMEnMhNtnbfx4tXrt7D/OCTwVKn2ZqckvF51pQnXb9ySJSSa1+ZtOzBshA7/oB+cPWIJPBUm1mEE6YHIWJbI+BwYmPrAwTWFTSyXUvHGCBUNRsxABm9gZAE7Jw+YWdqRiCMdEAp7Z094+gQjnhHw8g9DWGQi8hmVxJRRSE7Lho2jOxz4nbTMfOZGDDyC4mBk74e5y9bi5etf8PKnN2+hDxwSkJSuNrVLInGvN7WjobWbur8nd90Nm76EmbUfAhTZsPdIhZqGOYYNN4ATAU+YsowazmFFycfI0fNgaRuGIcM0MWjocOgZmMnghZlb2kPP0BRO7r5wdPGGPQk5uvqQiBeJe8vRcHKng2jiak3vC1nljS1CRGwqAqPS4OoXBSe/aNzpf8go/AmBKw1tUlP7HRn8jfbbaO68C847WL1xH/RMAlhF/KlnSxibOsDeUYEQdti8wiVIH1WCnPyFiEsuZKS08T9//4gkdWTguvomMGQUtHQNYWXrDBeCcxCg35q9k6d8tXVwh5ObL9y8gkjCH66eAXD1CoSLhz88Kb3w+EzEsHppG9tj14Fj+OnNz3hNe3dkApfrW6S61h7U3GhHfUsXSfSig/1gdOlhaBt6wNTciX/YD8mZ46GIHsWw5yI1cz5DvwSFE5dCW88SQ4eOgJq6NnT0jGXwejRtghevhecFIFeWTwFQRED2uBuN9+I9D58QuLMaufFefo/fd3LzQWh0GpLS86CpZ4bs8TNR09iKNz//0aVlApfqmqW6lm5ZQjU3O9Dc3o3jl3pgF/0pDNlBTRgBF/dAZBfM4A9Fw8M7Fhn0fmbOYvgHJUNFVR8GBtbQ1jGAprYBdPUGCAzcG8PG3lX2pge170xvCw+7ef/hcTe+FuVURElITJi4t2M+hMdlIJkE1DX1ERybhRWffYmfWJHeTU2/CQIXa5ul2uZuXGu6JZNo6+jEmooW2CXthK6uDUzM/VlGA+QI2DpSp7Y+lNAcanUyvW1JiYTQ0/ZQUdORvS7AC89raOrCyMRS9qhvoEL2qrt3INxJRFQmAdyDRAJCoqCIiJeJOjIvRBRExGwd3BAWww4dGgMtHUN4BsUia2wxHlHer98M5IIYu5XOX78hXb/RiasNbaghgcbmZoxfWYfAyfXQ1HUkEAvYODCR3MNZMt2ZeNGIScyHFzuppq4LzK2DqHVLDFdWZwKbyhHQ0NSTc8CWXhTeFOBdPf3hE6Bg1CLgwwokIiKAKqKT+B1fuUJ5+ATBm9XKztEDdswPX/8IuQTrG5ojKCIJKaMnoOd2H168fCUTELuDUvWVBuly/S1cqm1mBNpQdbkeSfNuwKegGlpWsVBT0WXpdKd5EqA5f0RBSSjk5qaqYUsvO8syUmUO6OqbQkvbEAaGZswdG5hbOdDrQXI5FR4X0hHA5XsRAWo/Oj6VBcJK9rh4T5RRMytHeNNBafFJ/NtaMomUrHyExmbi+JkL+PnXgab2y6+/Skr7Dp+VCVRfbcLV+mYcOVuPkEkXYBb2MYwC5kPHOhYa2maUihvrux3LojXv3VmZnAjalFXHAUOHa8hhfpcD+iyd4l5UIKFlGRzBvwMuTHg/hNIJUcRAQ0sfljZOcoKbEaylgzd2btyE7JHpGDpCXc6d1Mw82HmEYP/Rs5SOjB9vfiGBg8eqpUu1Lfj2cgNl1Iy9x67DJOxTqLmWQtNzLlRtsticrCkLkaSUhxZlos9RQd8ByioGjIod+4O6DEKTTUzkgDrLqZCT6AOWbGJC3yIXRDIP5EKQXD5jEkbC0ztA/rfm/J4RiRuaO6Bs4XK86etGRnIylNX1EBQSAUUUp4HAWFyrb8OvJCA4vHr9i6RUdalBOn/tJs5eagBLKiqOXEBg1npkz6zAyDGzkZQ4EmHh6bB3S4OhmT8rghWHNA/+qCXNjGBNGQE1KKtqyOCF/rW0SYZmYmZNs5Hl5EVt+zGZRVkVBBxJIDYpE+7uXjA0tUZ2Uir8vPwxfsJ0VGzaiDN7d8HfN1Du7MmpGbClDFeVb8bj71/iNRm8oYqevXwjKZ29WC+dr2nBxdpW3Oq6i3baxi0VKBg3BeERyey4SfRWKEyswmBg4gNNHUcS8IaOvjNBG2DQEHV2YVVKaEA+oplpELyTjT2MjM1ZmYzk7hyflMGkDJN7gKx1Fx+kjcxBemwCUhVRyIxhcUhIRcnEibh+4giK8sdiCKUZFZ2A3PzxSEwdhXsPHuOnX37Hsxdv8Pz1b3j49KWkxHFVEt4/VXUJO3ZWciKcSQAObB421KUzZeBA4HZQVTMneI4GRr70ij0bmAOGjzBg9dFjJPTkmq+uoSvLQSTxtIwsmJpZUlb6spzy8ifC3WugRIr6L8aJzNH5qKS3t69cjlkzSzGzdB5qq87g3P49SI2JlcvwuQtXUDStlFtbFb578iOB/8I19AWePH+D/kffS0q7Kk9Ie4+cwbQZyzlg5XJ4U3Cc9YauoTfMKAF7F1suIQGsBIEsiyH0viPUSVBL14zd15hSMZSbmDrrvhrlExYUAk8HF3yzbQtSYuOY6KxiJDS2YJJcjcQIIfRvZeeKJM49fU21eNjagDs36nDgwEG0X7uIqso9GJs7BgeOnsGpb89h195K2eNPn/9Er4unJN/j4fevuO4+kZSKZpZJB8guNXMadAy8ocHar28WCBV1LiPWXvAKzKT+FEwyXw5tntAQUTB2ZEQMOX3qUz7KsodNqHN1HSNMmzARG5Yvwc5PVmLZuAmwtXdm5AyRk1OAhIgYmDKxRW8w49Wcle3i8aO4f6MGrefP4Mb5s+i4egGHN2/EjatX5YcJ9Tdb8ZAef/j9C85oP+Aed/fbfP8BiXBnl5SmzloklW/ajpGjimTQNixh6ppiIXHihpUOF59kqLNh6RtaUj6OsHWOYA8IpeYd2H0HEtbQ2FIeAUxYAh2dPXCRGq5Y8TE2F8/AgilT5eXG1z8EO8rLYcHxWnwvkAkdw/emTZqCB8116K29LFsnCfRcv4Rn97nednTh3mPxmOeF8DZu33+Cnn5JfvjQ9+hHkpEkpZnzd0k7993kDF7CH7Km7gMoEUd2Xc4pvonQMnCGoUUY9RsJn/BxCIqZQlnFcNtiJAw4NjBJxQAnEtOKtVyHzczPxx/nKvfi4Jo12LmYQ18uaziB79+yCZMpjcEsu6JhVdLTVXsrKJvz6Cb4LgJ/Zz21V9F3qwU1jERzR68MvPPeo4HnVP2PGIVn6H1AAmWfNkn/OPAMoRHZBOTKhA3ACFVbetgS1g4+0CYpz8CxCInkupdYBje/LHrcldVGSwauTXmISiOSU4zFBmz7yipaiAyLwKUTh3G8Yjs6r1/AmrJFuHTkAFqrT0Phy9kqOpZa34vHt5rQXfMH8HfWwVwQ7zeePYZLV2ool6eckh+g495DdN59SBJP0E4GlFClNKlkB5eJUFYfN6ho2NM7gVi8ch1ymHjaegb0vnhaMB22nqOhre8u134dJq6OnhH1rc8oGLLbusoLu5iRjEws5Mo0KiUNp5iY1QcOoP9mrQyo/2Ydmr89if1bN+NOw7V/Ay6sU1xrLpPEeVSfOon2Ow9xq+cBbnXfx61eXnvuo5vRaOvul5RSRi2TPP1GE4wzXDkq540vxvLPNuGTz7/CVC7eMXFc/WKL2MZzoKEfiBFqLI06xmw+9tDnaKHBQc7I3JULvTccvWIQljgOATEFcPRMxLwF67DpSA2Ona5D7dlv0c9q013H5GTlud/cIIOU7fof8nkHvo+EL584imuN7fS4hNbOPnTcGSDQ2tnP9x6Jx0CSkl/wKCk2MQ/pueMwd+kn+GTDdqzd/DV27z+GpcvKOauEk8Bo6BoHQ1nDhmODCvSZlGLvFR1WdFwhJRt7NzqBcxA3MgsbVyTEJ+Oz5cuweN5C3G6qw8kvvkDHlfPoqbvyT7D/r70D33a5GleOHcKp4ye5YPVxR+lDS0cfWrv70dJ5Hy183XH7EXPjjqRUXFombdm+H3PKNmDB8h2YOf8rHDlxE1euNsLBIZAAzWHvngwtfRd8NGgwK5S2vKgL0JY27MpG5vL4INZDUePFEwlDEyu4unjg3OH9+L6rGX03alH7zSEcXb8etxuvo7f+mgz2z6yLydxxqQqVO3agpuU2bty6i6a2O/L15q17JHRPvnYwEs3tvewD0xZIeeOXITF9DuJTZyI+eSbSWZEsrLwJ3owJaiPvxiNUtfHhRx/JlUfMN2JpEU8bHF28/lmJIuMzUDSjjCNyOoLD4rD6k8+wdvUanNi3G6+kBzi9fTt2LVmKtgtVuMvGJeQkA2duvLPe+quo+/YEzpy/ikYCbWjuQUNLDxpbe9HUeodXkmnrRXu3IEICiamFUmRcEUIjWSIVY5nMCjlJ1dRN2EWFmWKEsg4GDxnG5V1FrjoiAqLyiDnelwuKla2TPAP5BERgyccbOCKMkRuVnjErmJ8Cm7/YjlNnq1FzvQ5XTp3Dl3Pn4/SXW3HrYjU7cC16GxmRtwS6ay7i6KHDqKHXa7nqim2xjlZPE2QaeW3i7n6rq49RoYQmTF0hCe87usZBx4gjg22s/AwzKS0Po/ImssNayzofNGSovLQMH6EqjwRiWRGLvAWv4lmPEcmIhSYhJQcx8Wns2o4IjkpC4eRS2mwsX7keVeev4+z+SmyaVoINk6ew0RWzV6zG9UP70XPtAu41XUfLhTM4zbmskVIR4IXVCLspSHSh4WYniXSjres+iTACuZNXSXGUjq6hB7QNA+Eflobps8qw7JONHOwK2ZgGJszhyqryvPP3Dz6SS2ZQWCy1bslurCVLSsz8eiQgvjMyI4fyKUd0bDzGjJ2IPRUHsH1bBTatXYv2S99ix9y5KF+0Cp+t3obNa7Zg1+dbsXvTVlQdPIiTR45wrL9Fr/cQdNdbYxQIvK65E7U3unjfzaQW8uoWZXSW5Bucze7rAgfXCEwpmY8x42cgaeQYGBGYqCojVDW5iZlTQqoyARMzKySn5XA5D6WnneRtzI07rxgnZFIc4AJDotndx+B//eV/MGTQh/jggw9hbW7OxN6NUzt3Yu2mfdj69WmcPn8TYkWva+/Ht1du4HxNK8SOfq2JJq60mqYOAu+QiVwngev8TCR23Y1OSSk6sUhyck9gw7LjipeE2OTRXDRyWAqdOftYcsAzk02LJXLQkOEYPHQEPhw0FNk54zCSAKPiUrlpBcsJnZKWzQKQhzHjSliOd+L8tWZs+nIPtzBf5osl/vbeB4hTBOHQ7t1Yt3kf1m2qwD/2nODMcxdPf3yFiw3tuNxwCxfr2uTrZb6+2jjwtEQmRLsqjO/Xt/QKUpJSUEThUys7f/jTY1EJmYhLzWM+cFq0cuI85DFAQt8Mymo6+HDwMO6oavJTOPHgaenycvkBbXLaaPgHhcsRGDduGjZv3omNm77CnEUrsWX7Hhw/WY2bLR0omV0GO1sHTJ08FZu3HcTaz3di645KHDpxkZ93opOjwvmaNlxgFGQSda2UUxuuNA4Av8ymdoXREBFoIIGapvanSl4BKR3i+UviyAKEx2XCzScUTh6BsHFieSRwHX1zzvmGlJghxwxdqGrocYVUxQeDhiE9uwALFq/CxMmUHGf7wLAYxCZmIiQsGtu278befUfw+cavsOWLnZz1j2PPnkPQ09ND4fhp+KriGFZ/thUrmQNnL9RjJyNRebQK564201pw4XozLnJTvEJvHzpxAcfOXpMjIOQlwN9kkl+ra+1VCgxP3hGdlAtP/0gZuL2Ln1z+1LUMYc6OamBqK3dWB0bF2IJbmKoWVz1V2VRIxtNfgbETp2PxktUENh0b2MlzcsdymbdBWsZoJHDXDQoOgy8HOD19I/z1r+9h9JhJKN+wgyV3HRaz21ccOCnAcP7aiH1HqpgX9ThZXYNT52pRdbkJuw+eRuU31ai+yhwhMUGunk3u3KXG3UrhsZlR4fGjEByRCp8gLhxW1D4JCMBO7oGwc/bhMuPCPDDnHKSDQUNVMJzT5jBldSa1GqOhzgHPHKNyJ2BayVwsWPQxli5dARdXF/zXX/6C99//Oz76aDD7yAgoAnzgYGMpb2frN+3AtJkLsWrNZpRv/Bonv72CLTsOoJyyOnTiEgGfx36CrvzmHA5TYodPXhyIxJkrOHLygpxf35y+GK/k4DDmr95Bsc1+YcmwcfaHqbUrnD2DYGnnRnOHqY0H1HRYgQhaPKMRVyEjEQFRnVTYCxJTi+hdc3nMMGaFcvfmUqShARV+PpzNT01Nkz1DC66OjnB3ckBcuAJLuCdMmjabubAPKz7djLmLVuPzrXuwev12yuk4VpVvx6frd2Dn7m8ot6N87xgqKk9i9bptKFv5OcpWrOvYs6f5b/L/VDq5BQbYugbBIzgZwZEplIa+nLSqmvqwcAqGf2QmVJgHQ0hAlZ8NU9YgAXpfWQ2KqFFsepMwiAk+ZKgy3nv/A/zv997HR4OHYgirljK/o6qqAXUSUOH1gw8Hc0X1xuRpc7BwyadyIk/n1JtXMAXLVm1kZfqa4Lcgv7AYpfM+xkZWsQ1bKvi9HVi4tByl81egeM4y5BRO/9f/tVfWMijVNXHgAh8kgxQyGaGqgxEahjAwdyQpA0pIT9b94GFqci5Y2rojK3eOvPNq6ehyqKO0hivzc2X5WZHo1BpaOpyVDOQIKKvQAYyGu5c/FhD84mVrMXPOEuTkT0Jx6WIsWrqGINdgPgtDVs4ETJrKhvc5I0GvTy8tY38qQVHJQowdX7zgLex/PUNVtecOJ2gNHRN63Ige12TdV6VsSESAV9eDhp4FBo/QkHWfmVOCuLg0JEaFIy89FdmpychKTkBkaDBMTUzkaiXLiCO4AC4iIMZxDUotITUbxbOWYNqMhZgxewlK5y5FyazF8uvppQLkNJnU7AUfY0rxAo41k+msSUjNyF/0Fu6fHz1T6whVbdMmQWQoCQwn+GHK2jQtViR7zkqeGKaqi4TkHMwoXoiCzGwUjsxCfmoGCtIzMSErG0V5Y1AwOhN+Xh4wNjGXHzGK5V/MUcNJaugwFfgHhGA0Ez82IYu9JAcp6XnIzS/C+EkzMKGolN6fI18LuGClcCqISchoCY9Nj30L8/97/kaZpJPAHi7g3UNGaDzR1DOR1HRMJAMzO8nW0VsqzC+SUqITpPhQhZQYFiElKiKlJFqigvd8nRmXKOWOTJdC/H0lZxcPydrWUeLqKQ0ZOkL6+wdDJGc7Oyk7e4zk6aOQvHwVkjfN1z9CiohOkTiOi+uTsMjE7sDQ2H0BYbGZPj4+773F9n8dJaX/A0hQkbP58YG1AAAAAElFTkSuQmCC";
const wwBtn = url => `<a class="g8-btn ww-btn" href="${esc(url)}" target="_blank" rel="noopener"><img src="${WW_LOGO}" alt=""><span>Official Resonator Review</span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M9 7h8v8"/></svg></a>`;
const g8Btn = id => `<a class="g8-btn" href="${esc(g8Url(id))}" target="_blank" rel="noopener"><img src="${G8_LOGO}" alt=""><span>Build guide</span><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M9 7h8v8"/></svg></a>`;
const setIconSrc = n => (n && DATA && DATA.sonata && DATA.sonata[nameKey(n)]) || "";
// element and weapon type icons (Fusion, Rectifier...), saved with the upcoming characters
const typeIcon = k => { const I = (DATA && DATA.leaks && DATA.leaks.icons) || {}; return I[k] || (k === "Pistol" ? I.Pistols : "") || ""; };
const EL_COLOR = { Glacio: "#4fb6ff", Fusion: "#ff7a4d", Electro: "#b77bff", Aero: "#4fe3a8", Spectro: "#f3d75c", Havoc: "#e0559f" };
const BUILDS = (() => { try { return JSON.parse(store.get("wuwa.builds") || "{}") || {}; } catch (e) { return {}; } })();
// the Bag: echoes owned but not worn (Echoes page), saved like the builds
const BAG = (() => { try { const a = JSON.parse(store.get("wuwa.bag") || "[]"); return Array.isArray(a) ? a.filter(q => q && SECOND[q.cost] && Array.isArray(q.subs)).map(fixVals) : []; } catch (e) { return []; } })();
const bagSave = () => store.set("wuwa.bag", JSON.stringify(BAG));
Object.values(BUILDS).forEach(b => ((b && b.echoes) || []).forEach(fixVals));
const buildSave = () => store.set("wuwa.builds", JSON.stringify(BUILDS));
if (Object.values(BUILDS).map(b => ((b && b.echoes) || []).map(dedupeSubs).some(Boolean)).some(Boolean)) buildSave();
const bld = { key: "", b: null, safe: true, flash: null, edit: false };
function newBuild(name) {
  return { name, wpn: defaultKit(name).wpn, wr: "", el: "", skills: { na: 10, skill: 10, forte: 10, lib: 10, intro: 10 }, stats: {},
           echoes: BUILD_COSTS.map(c => Object.assign(newEcho(c), { set: "" })) };
}
// a bar at the bottom after something was cleared: "Echo cleared  Undo" for a few seconds
function undoBar(msg, undo) {
  let bar = $("undoBar");
  if (!bar) { bar = document.createElement("div"); bar.id = "undoBar"; bar.setAttribute("role", "status"); document.body.appendChild(bar); }
  clearTimeout(undoBar.t);
  bar.innerHTML = `<span>${esc(msg)}</span>${undo ? `<button type="button" class="undo-btn">Undo</button>` : ""}<i class="undo-time"></i>`;
  bar.classList.remove("out", "in"); void bar.offsetWidth; bar.classList.add("in");   // restarts the slide-in and the timer line
  const hide = () => { bar.classList.add("out"); bar.classList.remove("in"); };
  if (undo) bar.querySelector("button").onclick = () => { clearTimeout(undoBar.t); hide(); undo(); };
  undoBar.t = setTimeout(hide, 6000);
}
// one click arms a destructive button, a second one within 3s does it
function armed(btn, label) {
  if (btn.dataset.armed) return true;
  const txt = btn.textContent;
  btn.dataset.armed = "1"; btn.textContent = label; btn.classList.add("warn");
  setTimeout(() => { if (btn.isConnected && btn.dataset.armed) { delete btn.dataset.armed; btn.textContent = txt; btn.classList.remove("warn"); } }, 3000);
  return false;
}
// every weapon with its type and rarity, spelled as on the wiki (the roster drops some capitals and apostrophes);
// roster weapons the wiki doesn't have yet are kept with an unknown type
function weaponTable() {
  const WT = (DATA && DATA.wtypes) || {}, out = {};
  Object.entries(WT.weapons || {}).forEach(([n, v]) => { out[nameKey(n)] = { n, t: v[0], q: v[1] }; });
  Object.values((DATA && DATA.roster) || {}).forEach(v => { if (v.weapon && !out[nameKey(v.name)]) out[nameKey(v.name)] = { n: v.name, t: "", q: 0 }; });
  return out;
}
// the weapon type a resonator can equip ("" = unknown, then every weapon is offered)
const resWeaponType = name => (((DATA && DATA.wtypes) || {}).resonators || {})[nameKey(name)] || (/rover/i.test(name) ? "Sword" : "");
// Rover's elements, oldest first (from the build guide when it lists them)
const ROVER_ORDER = ["Spectro", "Havoc", "Aero", "Electro"];
function roverEls() {
  const g = G8(), l = g && g.chars ? Object.keys(g.chars).map(n => (n.match(/^Rover \((\w+)\)$/) || [])[1]).filter(Boolean) : [];
  const o = e => { const i = ROVER_ORDER.indexOf(e); return i < 0 ? 99 : i; };
  return (l.length ? l : ROVER_ORDER.slice()).sort((a, b) => o(a) - o(b));
}
const roverKey = e => "rover" + e.toLowerCase();
const roverName = key => { const e = roverEls().find(x => roverKey(x) === key); return e ? "Rover (" + e + ")" : ""; };
// the Collection item a build belongs to (each Rover element has its own)
const bldItem = items => items.find(x => x.k === bld.key);
function buildInfo() {
  const b = bld.b, items = collItems(), it = bldItem(items);
  const name = roverName(bld.key) || (it && it.name) || b.name || bld.key;
  const kit = KITS[name] ? defaultKit(name) : null;
  const el = b.el || (EC.kits[bld.key] && EC.kits[bld.key].el) || (kit && kit.el) || "Spectro";
  const seq = it && it.count ? Math.min(6, it.count - 1) : -1;
  const wIt = b.wpn ? items.find(x => x.weapon && nameKey(x.name) === nameKey(b.wpn)) : null;
  const autoR = wIt && wIt.count ? wRank(wIt) : 1;
  return { name, el, seq, autoR, fromPulls: !!(wIt && wIt.count), wr: +b.wr || autoR, lv: lvParse(b.lv).txt, wlv: lvParse(b.wlv).txt, q: it ? it.q : 5, wq: wIt ? wIt.q : ((weaponTable()[nameKey(b.wpn)] || {}).q || 5), color: EL_COLOR[el] || EL_COLOR.Spectro };
}
function setSummary(echoes) {
  const cnt = {};
  setPieces(echoes).forEach(x => { cnt[x.n] = (cnt[x.n] || 0) + 1; });
  return Object.entries(cnt).map(([n, c]) => {
    const p = (SONATAS.find(s => s[0] === n) || [n, 2])[1];
    return { n, c, on: p === 2 ? (c >= 5 ? 5 : c >= 2 ? 2 : 0) : (c >= p ? p : 0) };
  }).filter(x => x.on).sort((a, b) => b.on - a.on);
}
const echoCV = e => e.subs.reduce((a, s) => a + (s.k === "cr" ? 2 * num(s.v) : s.k === "cd" ? num(s.v) : 0), 0);
const bInput = (path, label, val, ph) => `<label class="field"><span title="${esc(label)}">${label}</span><input class="inp" type="number" step="any" data-b="${path}" value="${esc(val == null ? "" : val)}" placeholder="${ph || ""}"></label>`;
const bSel = (path, options, val, opts) => csel(`data-b="${path}"`, options, val, opts);

// ================================================================== game8 guides: tiers, teams, sets, substat priority
const G8 = () => (DATA && DATA.g8) || null;
// hand-checked builds that replace the guide's (copied by hand from prydwen.gg, version 3.8: Mornye and Iuno). Mornye stacks Energy Regen to
// 260% because her passive turns every 1% over 100% into Crit Rate and Crit DMG for her Liberation, so Liberation DMG and
// crit substats count for her. subs: priority as stars (in-between values keep the order), goals: total stats on the
// Attributes screen (er too), mains: main stats per cost (4, 3, 1), best first, cap: a substat that stops counting at that
// total, crit: show the crit goals even for a healer,
// erWhy: why that Energy Regen goal
const G8_FIX = {
  mornye: { subs: [["Energy Regen", 5], ["Resonance Liberation DMG", 4], ["CRIT DMG", 3.5], ["DEF%", 3], ["CRIT Rate", 2.5], ["ATK%", 2], ["Flat DEF", 1.5], ["Flat ATK", 1]],
    mains: [["defP", "heal"], ["er"], ["defP"]],
    er: 240, goals: { hp: 15000, atk: 1000, def: 3000, cr: 20, cd: 220 }, cap: { cr: 20 }, crit: true,
    erWhy: "240% on the Attributes screen: her echo and passive add about 20% in combat, for the 260% her passive needs. Every 1% over 100% gives her Liberation 0.5% Crit Rate and 1% Crit DMG, so Energy Regen is her best substat up to there." },
  // Iuno (prydwen.gg, build and calcs from 3.6, checked 12 Nov 2026): Energy Regen first until 120-130% as Sub-DPS, then crit;
  // Crown of Valor 3-pc goes with any of four 2-pc sets; weapons in their damage order (Pulsation Bracer is the best one that's always available)
  iuno: { subs: [["Energy Regen", 3.5], ["CRIT Rate", 3], ["CRIT DMG", 3], ["Resonance Liberation DMG", 2], ["ATK%", 1.8], ["Flat ATK", 1]],
    mains: [["cr", "cd"], ["el", "atkP"], ["atkP"]],
    er: 125, goals: { hp: 15000, atk: 1800, def: 1100, cr: 70, cd: 240 },
    erWhy: "120-130% as Sub-DPS, so her Liberation is up every rotation (worked out in a team with Augusta). As Main DPS she needs no extra Energy Regen.",
    sets: [{ p: [["Crown of Valor", 3], ["Sierra Gale", 2]], r: 3, e: "Lady of the Sea" }, { p: [["Crown of Valor", 3], ["Gusts of Welkin", 2]], r: 3, e: "Lady of the Sea" },
      { p: [["Crown of Valor", 3], ["Windward Pilgrimage", 2]], r: 3, e: "Lady of the Sea" }, { p: [["Crown of Valor", 3], ["Sound of True Name", 2]], r: 3, e: "Lady of the Sea" },
      { p: [["Moonlit Clouds", 5]], r: 2, e: "Impermanence Heron" }],
    wpn: ["Moongazer's Sigil", "Verity's Handle", "Blazing Justice", "Aether Strike", "Stonard", "Tragicomedy", "Pulsation Bracer", "Abyss Surges", "Celestial Spiral", "Hollow Mirage", "Legend of Drunken Hero"],
    skills: { forte: 5, lib: 4, intro: 2, skill: 2, na: 1 } }
};
function g8Char(n) {
  const g = G8(); if (!g || !g.chars || !n) return null;
  const k = nameKey(n), f = Object.keys(g.chars).find(x => nameKey(x) === k);
  return f ? Object.assign({ name: f }, g.chars[f], G8_FIX[k] || {}) : null;
}
const g8Url = id => "https://game8.co/games/Wuthering-Waves/archives/" + id;
const TIER_V = { SS: 1, "S+": .85, S: .7, A: .5, B: .3, C: .15 };
function g8Tier(n) {
  const g = G8(), c = g8Char(n);
  const t = g && g.tiers ? Object.entries(g.tiers).find(([k]) => nameKey(k) === nameKey(n)) : null;
  return (t && t[1] && t[1].all) || (c && c.roles && c.roles.all) || "";
}
// their main role: the best-rated one on their guide, else the role they play in their own teams
function g8Role(n) {
  const c = g8Char(n); if (!c) return "";
  const R = Object.entries(c.roles || {}).filter(([k]) => k !== "all").sort((a, b) => (TIER_V[b[1]] || 0) - (TIER_V[a[1]] || 0));
  if (R.length) return R[0][0];
  const cnt = {};
  (c.teams || []).forEach(t => t.m.forEach(m => { if (nameKey(m.c) === nameKey(n)) cnt[m.r] = (cnt[m.r] || 0) + 1; }));
  return (Object.entries(cnt).sort((a, b) => b[1] - a[1])[0] || [""])[0];
}
// attack-type split from game8's substat priority (e.g. Carlotta: Resonance Skill DMG), or null if it names none
function g8Shares(n) {
  const c = g8Char(n); if (!c || !c.subs) return null;
  const sh = { b: 0, h: 0, s: 0, l: 0 }; let any = false;
  c.subs.forEach(([st, w]) => {
    const k = /basic attack/i.test(st) ? "b" : /heavy attack/i.test(st) ? "h" : /res(onance|\.)\s*skill/i.test(st) ? "s" : /liberation/i.test(st) ? "l" : "";
    if (k) { sh[k] += +w || 1; any = true; }
  });
  if (!any) return null;
  const t = sh.b + sh.h + sh.s + sh.l;
  return { b: Math.round(sh.b / t * 100), h: Math.round(sh.h / t * 100), s: Math.round(sh.s / t * 100), l: Math.round(sh.l / t * 100) };
}
function g8Er(n) { const c = g8Char(n); return c && +c.er > 0 ? +c.er : 0; }
// game8's substat names -> our keys ("Res. Skill DMG Bonus" -> skill, "Flat ATK" / "HP" -> flat, "ATK%" -> percent)
function g8SubKey(x) {
  x = String(x).toLowerCase().trim();
  if (/crit\.? ?rate/.test(x)) return "cr";
  if (/crit\.? ?dmg/.test(x)) return "cd";
  if (/energy regen|^er\b/.test(x)) return "er";
  if (/basic attack/.test(x)) return "basic";
  if (/heavy attack/.test(x)) return "heavy";
  if (/res(onance|\.)\s*skill/.test(x)) return "skill";
  if (/liberation/.test(x)) return "lib";
  const m = /^(flat )?(atk|hp|def) ?(%)?$/.exec(x);
  return m ? m[2] + (m[3] ? "P" : "F") : "";
}
// everything game8's guide says about building them: substat stars, main stat per cost (4, 3, 1), scaling stat, weapons, ER goal
function g8Build(n) {
  let c = null; try { c = g8Char(n); } catch (e) { return null; }
  if (!c || !(c.subs || []).length) return null;
  const w = {};
  c.subs.forEach(([x, st]) => { const k = g8SubKey(x); if (k && !(k in w)) w[k] = +st || 1; });
  const mains = (c.mains || []).length === 3 ? c.mains.map(g => [].concat(g || []).filter(Boolean)) : null;
  const one = mains && mains[2][0];
  const scale = one === "hpP" ? "hp" : one === "defP" ? "def" : one === "atkP" ? "atk" : "";
  return { w, mains, scale, wpn: c.wpn || [], er: g8Er(n), id: c.id, goals: c.goals || {}, cap: c.cap || {}, crit: !!c.crit, erWhy: c.erWhy || "" };
}
// saved kits: an Energy Regen goal that was never changed follows the build guide (or goes, when it gives none)
const followG8 = () => Object.keys(EC.kits).forEach(k => {
  const c = EC.kits[k], n = c && c.name; if (!n || !G8()) return;
  const ge = g8Er(n);
  if (num(c.er) === num(c.erRef) && num(c.erRef) !== ge) { c.er = ge || ""; c.erRef = ge || 0; }
});
// game8's recommended Sonata sets for a character: { set: "Best" | "Good" | "Alt" + pieces }, best first
function recSets(n) {
  const c = g8Char(n), m = {};
  ((c && c.sets) || []).forEach(x => (x.p || []).forEach(([s, pc]) => { if (!m[s]) m[s] = (x.r >= 3 ? "Best" : x.r === 2 ? "Good" : "Alt") + DOT + pc + "pc"; }));
  return m;
}
// the build guide's main stats for an echo cost, best first ("el" is that character's element DMG %)
function recMains(name, el, cost) {
  const G = g8Build(name), M = (G && G.mains && G.mains[{ 4: 0, 3: 1, 1: 2 }[+cost]]) || [];
  return M.map(k => k === "el" ? "el:" + el : k).filter(k => (MAINS[+cost] || []).some(m => m[0] === k));
}
// the main stats a slot can take: the guide's, plus element DMG and their scaling stat once the rest of the build reaches
// the Energy Regen goal without an Energy Regen main stat in that slot (out: the echo that leaves it). The guide asks for
// Energy Regen there only to reach the goal.
function okMains(name, el, cost, P, erGoal, out) {
  const r = recMains(name, el, cost);
  if (!r.includes("er") || !(erGoal > 0) || !P) return r;
  if (P.er - (out && out.main === "er" ? num(out.mainV) : 0) < erGoal - .05) return r;
  const G = g8Build(name), sc = G && G.scale ? G.scale + "P" : "";
  return [...new Set([...r, "el:" + el, sc].filter(k => k && (MAINS[+cost] || []).some(m => m[0] === k)))];
}
const recMainMap = (name, el, cost) => Object.fromEntries(recMains(name, el, cost).map(k => [k, "Recommended"]));
const setMain = (e, k) => { e.main = k; e.mainV = mainAt(e, k); };
// a fresh echo for the build being edited: its main stat starts on the recommended one for that cost
function bldEcho(cost) {
  const e = newEcho(cost), I = bld.b ? buildInfo() : null, r = I && recMains(I.name, I.el, cost)[0];
  if (r) setMain(e, r);
  return e;
}
const recFirst = (opts, rec) => {
  const top = opts.filter(o => o[0] === ""), r = Object.keys(rec).map(n => opts.find(o => o[0] === n)).filter(Boolean);
  return [...top, ...r, ...opts.filter(o => o[0] !== "" && !rec[o[0]])];
};
// a resonator's signature weapon (the wiki's owner field, else the built-in kit) and game8's weapon ranking
function ownWeapon(n) {   // a weapon made for them (5-star limited resonators have one)
  const W = (DATA && DATA.wstats) || {}, k = nameKey(n);
  return Object.keys(W).find(w => W[w] && W[w].r && nameKey(W[w].r) === k) || "";
}
const sigWeapon = n => ownWeapon(n);
// who holds each weapon: the build card it's on, or the resonator it's made for (if you own them and their card names no other)
// worked out once and kept until the current render is done (it used to be rebuilt on every check, ~950 per page switch)
let _wHold = null, _wCnt = null;
function wHolders() {
  if (_wHold) return _wHold;
  const own = ownedRes();
  // Rover's forms are one character in the game, holding one weapon
  const H = {}, put = (w, n) => { const k = nameKey(w); n = /^rover/i.test(n) ? "Rover" : n; (H[k] = H[k] || []).includes(n) || H[k].push(n); };
  own.forEach((y, k) => { const b = BUILDS[k] || BUILDS[nameKey(y.name)], sig = ownWeapon(y.name);
    if (b && b.wpn) put(b.wpn, y.name); else if (sig) put(sig, y.name); });
  _wCnt = {}; collItems().forEach(x => { if (x.weapon) _wCnt[nameKey(x.name)] = (_wCnt[nameKey(x.name)] || 0) + (x.count || 0); });
  setTimeout(() => { _wHold = _wCnt = null; }, 0);
  return (_wHold = H);
}
// the others using weapon w, and whether you have a copy left for resonator n
const wHolderKey = n => /^rover/i.test(n) ? "rover" : nameKey(n);
const wUsers = (w, n) => (wHolders()[nameKey(w)] || []).filter(x => wHolderKey(x) !== wHolderKey(n));
function wFree(w, n) {
  const H = wHolders(), k = nameKey(w), hn = wHolderKey(n);
  return (_wCnt[k] || 0) > (H[k] || []).filter(x => wHolderKey(x) !== hn).length;
}
function recWeapons(n, opts) {
  const m = {}, find = w => (opts.find(o => o[0] && nameKey(o[0]) === nameKey(w)) || [])[0];
  const sig = ownWeapon(n), c = g8Char(n), g = (c && c.wpn) || [];
  if (sig && find(sig)) m[find(sig)] = "Signature";
  g.forEach((w, i) => { const v = find(w); if (v && !m[v]) m[v] = i === 0 ? "Best" : i === 1 ? "Good" : "Alt"; });
  return m;
}
const recEchoes = n => { const c = g8Char(n), out = []; ((c && c.sets) || []).forEach(x => { if (x.e && !out.includes(x.e)) out.push(x.e); }); return out; };

// ================================================================== Teams page
const tm = { all: false, allTeams: false, pOpen: new Set(), who: store.get("wuwa.tmWho") || "" };
// the next steps on a resonator's build, most useful first: [what, detail]
function focusSteps(f, B, TD) {
  const k = f.x.k, x = B[k], S = [];
  if (!f.Q || !x) return [["Fill in their build card", "Their echoes, weapon and skills: then the steps to improve them show up here"]];
  const Q = f.Q, good = gradeCut("Good") - 1e-9;
  if (Q.wBest) S.push([`Equip ${esc(Q.wBest.n)}`, `You own it${DOT}${wSwitchWhy(Q)}`]);
  const mv = bagInfo().moves.find(m => m.s[0].X.key === k), y = mv && mv.s[0];
  if (y) S.push([`Equip ${esc(y.get.echo || "an echo")} from your Bag`, `${y.g0 ? y.g0[0] : "Empty slot"} to ${y.g1 ? y.g1[0] : "graded"}${y.give && y.give.echo ? DOT + "in place of " + esc(y.give.echo) : ""}`]);
  const empty = x.b.echoes.filter((q, i) => bagBlank(q) && !(y && y.i === i)).length;
  if (empty) S.push([`Fill ${empty} empty echo slot${empty === 1 ? "" : "s"}`, "Any echo of the right cost beats an empty slot"]);
  x.b.echoes.map((q, i) => ({ q, i, g: x.GR[i] })).filter(z => z.g && z.g[2] < good && !(y && y.i === z.i)).sort((a, c) => a.g[2] - c.g[2]).slice(0, 2)
    .forEach(z => S.push([`Replace ${esc(z.q.echo || "slot " + (z.i + 1))}`, `It's ${z.g[0]} (${gPct(z.g[2])}%)${DOT}farm a ${z.q.cost}-cost${z.q.set ? " " + esc(z.q.set) : ""} echo with ${esc(statLbl(z.q.main))} on it`]));
  const t = TD[k];
  if (t && t.best.edge >= 15) S.push([`Reroll ${esc(t.q.echo || "an echo")} with a Transducer`, `${t.best.k ? "Lock " + t.best.lock.map(z => esc(subLabel(z.k))).join(" + ") : "Reroll all 5"}${DOT}${Math.round(t.best.pUp * 100)}% chance it improves, rolls you'd rarely farm`]);
  if (Q.skill < 9.5) S.push(["Level up their skills", `Average Lv ${Q.skill.toFixed(1)} of 10`]);
  const lk = (x.b.locked || []).length;
  if (lk) S.push([`Unlock ${lk} skill tree node${lk === 1 ? "" : "s"}`, "Stats they're still missing"]);
  if (!S.length) S.push(["Nothing big left", "Their build is in good shape: what's left is luck with echoes"]);
  return S;
}
function ownedRes() {
  const m = new Map();
  collItems().filter(x => !x.weapon && x.count > 0).forEach(x => m.set(x.k, x));
  const g = G8();   // every player has Rover, in each element they've unlocked
  if (g && g.chars) Object.keys(g.chars).filter(n => /^Rover/.test(n)).forEach(n => m.set(nameKey(n), { k: nameKey(n), name: n, q: 5, count: 1, rover: true }));
  return m;
}
const resPic = n => ICONS[n] || (/^Rover/.test(n) ? ICONS["Female Rover"] || ICONS["Male Rover"] : "") || "";
function ownedWeaponRank(w) { const it = w ? collItems().find(x => x.weapon && nameKey(x.name) === nameKey(w)) : null; return it && it.count ? wRank(it) : 1; }
// how built a character is, from their build card: echo scores, empty slots, skill levels, a better weapon they own
function buildQuality(name) {
  const key = nameKey(name), b = BUILDS[key];
  if (!b || !b.echoes || !b.echoes.some(e => e.subs.some(s => s.k && parseFloat(s.v) > 0))) return null;
  const d = defaultKit(name);
  const kit = Object.assign({}, EC.kits[key] || d, { el: b.el || (EC.kits[key] || {}).el || d.el });
  const wr = +b.wr || ownedWeaponRank(b.wpn);
  const P = bParts(name, b, kit, wr);
  if (!(P.base > 0)) return null;
  const E = adviseEchoes(name, b, kit, P).filter(x => x.e.subs.some(s => s.k && parseFloat(s.v) > 0));
  const echo = E.length ? E.reduce((a, x) => a + x.score, 0) / E.length : 0;
  const worst = E.slice().sort((a, c) => a.score - c.score)[0];
  const filled = b.echoes.filter(e => e.echo || e.subs.some(s => s.k)).length;
  const sk = Object.values(b.skills || {}).map(Number).filter(x => x > 0), skill = sk.length ? sk.reduce((a, x) => a + x, 0) / sk.length : 10;
  let wBest = null;
  let wCur = null;
  try { const W = adviseWeapons(name, b, kit, P, { wr }); wBest = weaponSwitch(W, g8Build(name)); wCur = W.find(x => x.cur) || null; } catch (e) { }
  return { echo, worst, filled, skill, wBest, wCur };
}
const wPos = x => x.g8r === 0 ? "top pick" : "#" + (x.g8r + 1) + " pick";
function wSwitchWhy(Q) {
  const w = Q.wBest, c = Q.wCur;
  if (w.g8r >= 0) return "the " + wPos(w) + (c && c.g8r >= 0 ? ", above " + esc(c.n) + " (" + wPos(c) + ")" : c ? "; " + esc(c.n) + " isn't a recommended one" : "");
  return pctS(w.gain) + " damage";
}
function allTeams() {
  const g = G8(), seen = new Map();
  if (!g || !g.chars) return [];
  Object.entries(g.chars).forEach(([owner, c]) => (c.teams || []).forEach(t => {
    if (!t.m || t.m.length !== 3) return;
    const k = t.m.map(m => nameKey(m.c)).sort().join("|");
    const name = String(t.n || "").replace(/^(?:Best )?(?:Team )?Comps? /, "");
    if (!seen.has(k)) seen.set(k, { k, n: name, owner, id: c.id, m: t.m, alt: (t.alt || []).slice() });
    else { const s = seen.get(k); (t.alt || []).forEach(a => { if (!s.alt.some(x => x[0] === a[0] && x[1] === a[1])) s.alt.push(a); }); }
  }));
  return [...seen.values()];
}
const sameRole = (a, b) => a === b || (/support|healer/i.test(a) && /support|healer/i.test(b));
// the same three people under different team names count once: the first one kept (put the best first), the others
// listed in .aka. skip: lineups to leave out (ones you can already make)
const lineupKey = t => t.mem.map(m => nameKey(m.c)).sort().join("+");
function uniqTeams(list, skip) {
  const seen = new Map(), out = [];
  list.forEach(t => { const k = lineupKey(t); if (skip && skip.has(k)) return;
    if (seen.has(k)) { seen.get(k).aka.push(t.n); return; }
    const u = Object.assign({}, t, { aka: [] }); seen.set(k, u); out.push(u); });
  return out;
}
// whose team it is: the main DPS (both, in a dual-DPS team); else a DPS; else the first member
function teamCarries(t) {
  let c = t.mem.filter(m => /main dps/i.test(m.r || ""));
  if (!c.length) c = t.mem.filter(m => /dps/i.test(m.r || "") && !/sub/i.test(m.r || ""));
  // the name as the game writes it (team lists drop punctuation: Yangyang Xuanling)
  return (c.length ? c : t.mem.slice(0, 1)).map(m => { const k = nameKey(m.c), K = Object.keys(KITS).find(x => nameKey(x) === k); return K || m.c; });
}
// the main DPS whose teams resonator k is in (k themselves if they're the main DPS of one)
const carriesWith = (teams, k) => uniqNames(teams.filter(t => t.mem.some(m => nameKey(m.c) === k)).flatMap(teamCarries));
// "Jinhsi", "Jinhsi and Calcharo", "Jinhsi, Calcharo and 3 more"
const nameList = a => a.length <= 2 ? a.join(" and ") : a.length === 3 ? a[0] + ", " + a[1] + " and " + a[2] : a.slice(0, 2).join(", ") + " and " + (a.length - 2) + " more";
// a team's name, plus who stands in for whom: "Shorekeeper Coordinated Attack Team (Verina in for Shorekeeper)"
const teamLabel = t => { const sub = t.mem.filter(m => m.instead && m.has); return t.n + (sub.length ? " (" + sub.map(m => m.c + " in for " + m.instead).join(", ") + ")" : ""); };
function fitTeam(t, own) {
  const used = new Set(t.m.filter(m => own.has(nameKey(m.c))).map(m => nameKey(m.c)));
  const mem = t.m.map(m => {
    if (own.has(nameKey(m.c))) return Object.assign({}, m, { has: true });
    const alt = (t.alt || []).filter(([c, r]) => own.has(nameKey(c)) && !used.has(nameKey(c)) && sameRole(r, m.r))
      .sort((a, b) => (TIER_V[g8Tier(b[0])] || 0) - (TIER_V[g8Tier(a[0])] || 0))[0];
    if (alt) { used.add(nameKey(alt[0])); return Object.assign({}, m, { c: alt[0], instead: m.c, s: [], has: true }); }
    return Object.assign({}, m, { has: false });
  });
  const miss = mem.filter(m => !m.has), subs = mem.filter(m => m.instead).length;
  const tv = mem.reduce((a, m) => a + (TIER_V[g8Tier(m.c)] || .4), 0) / 3;
  return Object.assign({}, t, { mem, miss, subs, score: tv - subs * .06 });
}
function focusList(own, ready) {
  return [...own.values()].map(x => {
    const name = x.name, tier = g8Tier(name), role = g8Role(name);
    const limited = x.q === 5 && !x.rover && !STANDARD_5.includes(name);
    const kind = limited ? 1 : x.rover ? .75 : x.q === 5 ? .8 : .6;
    const Q = buildQuality(name);
    let need = 1;
    if (Q) {
      const wNeed = Q.wBest ? .6 : 0, sNeed = Math.max(0, 1 - Q.skill / 10), eNeed = Math.max(0, 1 - Q.echo / .6), fNeed = (5 - Q.filled) / 5;
      need = Math.min(1, .55 * eNeed + .2 * sNeed + .15 * wNeed + .3 * fNeed);
    }
    const carries = carriesWith(ready, x.k), nTeams = carries.length, others = carries.filter(c => nameKey(c) !== x.k);
    const score = (TIER_V[tier] || .4) * kind * (.3 + .7 * need) * (1 + .12 * Math.min(3, nTeams));
    return { x, name, tier, role, limited, Q, need, nTeams, others, own: others.length < carries.length, score };
  }).sort((a, b) => b.score - a.score);
}
// the Transducer search, kept until your builds or Bag change (it takes a while, and the Teams page reads it on every visit)
let _tdMemo = null;
function tdSearchMemo() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (!_tdMemo || _tdMemo.key !== key) _tdMemo = { key, v: tdSearch() };
  return _tdMemo.v;
}
function renderTeams() {
  const box1 = $("tmFocus"), box2 = $("tmTeams");
  if (!box1) return;
  const g = G8();
  if (!g || !g.chars) {
    box1.innerHTML = `<div class="panel-head"><h2>Focus next</h2></div><p class="note" style="margin:0">Build guides haven't been loaded yet. Run the tracker once while online to fetch them.</p>`;
    box2.innerHTML = ""; return;
  }
  const own = ownedRes(), teams = allTeams().map(t => fitTeam(t, own));
  const ready = uniqTeams(teams.filter(t => !t.miss.length).sort((a, b) => (a.subs - b.subs) || (b.score - a.score))), readyK = new Set(ready.map(lineupKey));
  const F = focusList(own, ready), mE1 = snapMotion(box1), mE2 = snapMotion(box2);
  const BC = buildCtx(), TD = {};
  try { tdSearchMemo().forEach(x => { if (x.bag == null && !TD[x.key]) TD[x.key] = x; }); } catch (e) { }
  const chip = (t, cls) => `<span class="tm-chip ${cls || ""}">${t}</span>`;
  const tierChip = t => t ? chip(t, "tier t" + t.replace("+", "p")) : "";
  const why = f => {
    const out = [];
    if (f.tier) out.push(`<b>${f.tier}</b> on the tier list${f.role ? DOT + f.role : ""}`);
    if (f.limited) out.push(`Limited 5${STAR}: worth the investment`);
    if (!f.Q) out.push(`No echoes on their build card yet: fill it in to get tips`);
    else {
      out.push(`Echoes at <b>${gPct(f.Q.echo)}%</b> of ideal` + (f.Q.worst && f.Q.worst.score < gradeCut("Good") - 1e-9 ? `; weakest is ${esc(f.Q.worst.e.echo || "slot " + (f.Q.worst.i + 1))}` : ""));
      if (f.Q.filled < 5) out.push(`${5 - f.Q.filled} echo slot${5 - f.Q.filled === 1 ? "" : "s"} empty`);
      if (f.Q.skill < 9.5) out.push(`Skills average Lv ${f.Q.skill.toFixed(1)}`);
      if (f.Q.wBest) out.push(`You own a better weapon: ${esc(f.Q.wBest.n)} (${wSwitchWhy(f.Q)})`);
    }
    if (f.others.length) out.push(`Plays in ${esc(nameList(f.others))}'s team${f.others.length === 1 ? "" : "s"}`);
    return out;
  };
  const show = tm.all ? F : F.slice(0, 6), max = F.length ? F[0].score : 1;
  const meta = f => [f.role, f.others.length ? `with ${esc(nameList(f.others))}` : f.own ? "their own team" : "", f.Q ? `echoes at ${gPct(f.Q.echo)}% of ideal` : ""].filter(Boolean).join(DOT);
  box1.innerHTML = `<div class="panel-head"><h2 class="hq">Focus next${qi("Who to invest in now, among the resonators you own. Higher for: a better place on the tier list, limited 5-stars (then standard 5-stars, then 4-stars), supporting more of your main DPS (several teams built around the same main DPS count once), and how much their build card still has to gain (echo scores, empty slots, skill levels, a better weapon you own).\n\nUnder each: what to do next on their build, most useful first (a better weapon you own, an echo from your Bag, empty slots, echoes below Good and what to farm instead, a Transducer worth spending, skills). Characters without a build card count as unbuilt: fill in their echoes on the Build page for steps and a sharper ranking.")}</h2>
      ${F.length > 6 ? `<button class="btn-sm" data-tmall>${tm.all ? "Show top 6" : "Show all " + F.length}</button>` : ""}</div>
    <div class="fc-grid">${show.map((f, i) => `<a class="fc" href="#build/${esc(f.x.k)}">
      <span class="fc-n">${i + 1}</span>
      <span class="fc-pic">${resPic(f.name) ? `<img src="${esc(resPic(f.name))}" alt="">` : ""}</span>
      <div class="fc-body"><div class="fc-top"><b>${esc(f.name)}</b>${tierChip(f.tier)}${f.limited ? chip("Limited", "lim") : ""}</div>
        <div class="fc-bar"><i style="width:${(f.score / max * 100).toFixed(1)}%"></i></div>
        ${meta(f) ? `<div class="fc-meta">${meta(f)}</div>` : ""}
        <ol class="fc-steps">${focusSteps(f, BC, TD).slice(0, 4).map(([t, d]) => `<li><b>${t}</b><small>${d}</small></li>`).join("")}</ol></div></a>`).join("")}</div>`;
  // ---- teams
  const memHtml = m => {
    const sets = (m.s || []).map(s => { const sm = /^(.*) (\d)-pc$/.exec(s); return sm ? [sm[1], sm[2]] : null; }).filter(Boolean);
    const pic = resPic(m.c), k = nameKey(m.c), owned = m.has;
    const inner = `<span class="tm-pic ${m.has ? "" : "miss"}">${pic ? `<img src="${esc(pic)}" alt="">` : ""}</span>
      <span class="tm-name">${esc(m.c)}</span><span class="tm-role">${esc(m.r)}</span>
      ${m.instead ? `<span class="tm-sub">instead of ${esc(m.instead)}</span>` : ""}
      ${sets.length ? `<span class="tm-sets">${sets.map(([s, pc]) => `<span title="${esc(s)} (${pc}-piece)">${setIconSrc(s) ? `<img src="${esc(setIconSrc(s))}" alt="">` : ""}${pc}</span>`).join("")}</span>` : ""}`;
    return owned ? `<a class="tm-mem" href="#build/${esc(k)}">${inner}</a>` : `<div class="tm-mem">${inner}</div>`;
  };
  const teamHtml = t => `<div class="tc">
      <div class="tc-head"><b>${esc(t.n)}</b>${t.subs ? chip(t.subs === 1 ? "1 stand-in" : t.subs + " stand-ins", "dim") : chip("Ready", "ok")}
        <a class="tc-link" href="${esc(g8Url(t.id))}" target="_blank" rel="noopener" title="Open ${esc(t.owner)}'s build guide">Guide<svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M8 7h9v9"/></svg></a></div>
      <div class="tc-mems">${t.mem.map(memHtml).join("")}</div>${t.aka && t.aka.length ? `<div class="tc-aka">Also listed as ${t.aka.map(esc).join(", ")}</div>` : ""}</div>`;
  // characters that would complete the most teams you're one short of
  const near = teams.filter(t => t.miss.length === 1), pull = {};
  near.forEach(t => { const c = t.miss[0].c; (pull[c] = pull[c] || []).push(t); });
  Object.keys(pull).forEach(c => { pull[c] = uniqTeams(pull[c].sort((a, b) => a.subs - b.subs), readyK); if (!pull[c].length) delete pull[c]; });
  const pulls = Object.entries(pull).map(([c, ts]) => ({ c, ts, tier: g8Tier(c), lim: !STANDARD_5.includes(c) && !/^Rover/.test(c) }))
    .sort((a, b) => (b.ts.length * (TIER_V[b.tier] || .4)) - (a.ts.length * (TIER_V[a.tier] || .4))).slice(0, 6);
  // the filter: everyone who's in at least one of your teams
  const inTeam = t => t.mem.some(m => m.has && nameKey(m.c) === tm.who);
  const whoL = uniqNames(ready.flatMap(t => t.mem.filter(m => m.has).map(m => m.c))).sort((a, b) => a.localeCompare(b));
  if (tm.who && !whoL.some(n => nameKey(n) === tm.who)) tm.who = "";
  const whoN = tm.who ? whoL.find(n => nameKey(n) === tm.who) : "";
  const list = tm.who ? ready.filter(inTeam) : ready;
  const tShow = tm.allTeams || tm.who ? list : list.slice(0, 9);
  const whoDd = whoL.length > 1 ? csel('id="tmWho" aria-label="Show the teams of"', [["", "All resonators"], ...whoL.map(n => [nameKey(n), n])], tm.who,
    { cls: "tm-who", search: true, icon: v => v ? resPic(whoL.find(n => nameKey(n) === v) || "") : "" }) : "";
  box2.innerHTML = `<div class="panel-head"><h2 class="hq">Your teams${qi("Recommended teams you can make with the resonators you own, best first. When you're missing someone, a recommended stand-in for that role is used if you have one.\n\nThe numbers next to the set icons are pieces. Click a member to open their build.")}</h2>
      <div class="tm-tools">${whoDd}${!tm.who && ready.length > 9 ? `<button class="btn-sm" data-tmteams>${tm.allTeams ? "Show fewer" : "Show all " + ready.length}</button>` : ""}</div></div>
    ${tm.who ? `<p class="note tm-count">${list.length} team${list.length === 1 ? "" : "s"} with <b>${esc(whoN)}</b></p>` : ""}
    ${ready.length ? `<div class="tc-grid">${tShow.map(teamHtml).join("")}</div>` : `<p class="note" style="margin:0">None of the recommended teams can be made from your resonators yet.</p>`}
    ${pulls.length ? `<h3 class="hq" style="margin-top:28px">One pull away${qi("Characters you don't have who would complete the most recommended teams you're one member short of. Click one to see those teams (the greyed-out face is them).")}</h3>
      <div class="tm-pulls">${pulls.map(p => { const on = tm.pOpen.has(p.c);
        return `<div class="tm-pull${on ? " on" : ""}" role="button" tabindex="0" aria-expanded="${on}" data-tpo="${esc(p.c)}"><span class="tm-pic">${resPic(p.c) ? `<img src="${esc(resPic(p.c))}" alt="">` : ""}</span>
        <div class="tp-body"><div class="fc-top"><b>${esc(p.c)}</b>${tierChip(p.tier)}</div><span class="note">Completes ${p.ts.length} team${p.ts.length === 1 ? "" : "s"}: ${p.ts.slice(0, 3).map(t => esc(teamLabel(t))).join(", ")}${p.ts.length > 3 ? "&hellip;" : ""}</span></div>
        <svg class="sf-chev" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6"/></svg>
        <div class="sf-det${on ? " on" : ""}"><div><div class="tp-list">${p.ts.map(t => `<div class="tp-t"><b>${esc(teamLabel(t))}</b><span class="tp-m">${t.mem.map(m => `<span class="tm-pic${m.has ? "" : " miss"}" data-tip="${esc(m.c + (m.has ? (m.instead ? " (instead of " + m.instead + ")" : "") : DOT + "you'd pull them"))}">${resPic(m.c) ? `<img src="${esc(resPic(m.c))}" alt="">` : ""}</span>`).join("")}</span></div>`).join("")}</div></div></div></div>`; }).join("")}</div>` : ""}`;
  const sig = tm.all + "|" + tm.allTeams + "|" + tm.who;
  if (box1.dataset.sig !== sig) { box1.dataset.sig = sig; popIn(document.querySelectorAll("#view-teams .fc, #view-teams .tc, #view-teams .tm-pull")); }
  else { playMotion(box1, mE1); playMotion(box2, mE2); }
}
function tpToggle(c) {
  const k = c.dataset.tpo, on = !tm.pOpen.has(k);
  if (on) tm.pOpen.add(k); else tm.pOpen.delete(k);
  c.classList.toggle("on", on); c.setAttribute("aria-expanded", on);
  const d = c.querySelector(".sf-det"); if (d) d.classList.toggle("on", on);
}
$("view-teams").addEventListener("change", e => {
  if (e.target.id !== "tmWho") return;
  tm.who = e.target.value || ""; store.set("wuwa.tmWho", tm.who); renderTeams();
});
$("view-teams").addEventListener("keydown", e => { if ((e.key === "Enter" || e.key === " ") && e.target.matches("[data-tpo]")) { e.preventDefault(); tpToggle(e.target); } });
$("view-teams").addEventListener("click", e => {
  const tp = e.target.closest("[data-tpo]"); if (tp) { tpToggle(tp); return; }
  if (e.target.closest("[data-tmall]")) { tm.all = !tm.all; renderTeams(); }
  else if (e.target.closest("[data-tmteams]")) { tm.allTeams = !tm.allTeams; renderTeams(); }
});

// ================================================================== recommendations (Build page)
// The build is kept as parts (base stat, % bonus, flat, crit, bonuses) so a weapon or one echo's substats can be taken
// off and put back on, and the damage compared. Damage = total x (1 + element + attack-type bonuses) x average crit.
const WSTAT_KEY = { "Crit. Rate": "cr", "Crit. DMG": "cd", "ATK": "atkP", "HP": "hpP", "DEF": "defP", "Energy Regen": "er" };
function wStats(n) {
  const W = (DATA && DATA.wstats) || {};
  if (!n) return null;
  if (W[n]) return W[n];
  const k = nameKey(n), f = Object.keys(W).find(x => nameKey(x) === k);
  return f ? W[f] : null;
}
const WP_STAT = [[/^(all-)?attribute dmg bonus$/, "elem"], [/^(glacio|fusion|electro|aero|spectro|havoc) dmg bonus$/, "el"], [/^atk$/, "atkP"], [/^(max )?hp$/, "hpP"],
  [/^def$/, "defP"], [/^energy regen$/, "er"], [/^crit rate$/, "cr"], [/^crit dmg$/, "cd"], [/^basic attack( dmg bonus)?$/, "basic"], [/^heavy attack( dmg bonus)?$/, "heavy"],
  [/^resonance skill dmg bonus$/, "skill"], [/^resonance liberation dmg bonus$/, "lib"], [/^healing bonus$/, "heal"]];
// a passive sentence that is only a stat ("Increases ATK by 12%.") -> stat vector; anything with a condition -> null
function wPlain(s, el) {
  s = s.trim().replace(/\.$/, "");
  let m = /^(?:Increases?|Grants?) (.+?) by ([\d.]+)%$/i.exec(s) || /^(.+?) (?:is )?increased by ([\d.]+)%$/i.exec(s), names, val;
  if (m) { names = m[1]; val = +m[2]; }
  else if ((m = /^Grants? ([\d.]+)% (.+)$/i.exec(s))) { names = m[2]; val = +m[1]; }
  else return null;
  const v = {};
  for (const p of names.split(/\s+and\s+/i).map(x => x.trim().toLowerCase())) {
    const hit = WP_STAT.find(([re]) => re.test(p));
    if (!hit || !isFinite(val)) return null;
    if (hit[1] === "el") { if (p.split(" ")[0] === String(el).toLowerCase()) v.elem = (v.elem || 0) + val; }
    else v[hit[1]] = (v[hit[1]] || 0) + val;
  }
  return v;
}
// a weapon at a rank: { atk (base ATK), vec (2nd stat + plain passive), plain [...], cond [...] }
function weaponParts(n, r, el) {
  const w = wStats(n), vec = {}, plain = [], cond = [];
  if (!w) return null;
  if (WSTAT_KEY[w.st] && w.sv) vec[WSTAT_KEY[w.st]] = +w.sv;
  if (w.fx) {
    const txt = w.fx.replace(/\(var(\d)\)/g, (_, i) => { const x = ((w.v || [])[i - 1] || [])[Math.max(0, Math.min(4, r - 1))]; return x != null ? String(parseFloat(x)) : "?"; }).replace(/Crit\. /g, "Crit ");
    txt.split(/(?<=\.)\s+/).forEach(s => {
      if (!s.trim()) return;
      const v = wPlain(s, el);
      if (v) { Object.entries(v).forEach(([k, x]) => vec[k] = (vec[k] || 0) + x); plain.push(s.trim()); } else cond.push(s.trim());
    });
  }
  return { n, q: w.q, atk: +w.atk || 0, st: w.st, sv: +w.sv || 0, vec, plain, cond };
}
const subVec = e => { const v = {}; e.subs.forEach(s => { const x = parseFloat(s.v); if (s.k && x > 0) v[s.k] = (v[s.k] || 0) + x; }); return v; };
const negVec = v => Object.fromEntries(Object.entries(v || {}).map(([k, x]) => [k, -x]));
// the skill tree's once-only stat nodes: a lower and an upper one above Normal Attack, Resonance Skill, Liberation and Intro.
// Stat A sits on the Normal Attack and Intro columns, stat B on Skill and Liberation. Ids are column + 0 (lower) or 1 (upper);
// b.locked lists the ones not unlocked yet (none by default: Lv 90 is assumed)
const TREE_COL = { na: 0, skill: 1, lib: 1, intro: 0 };
const treeOf = name => { const T = ((DATA && DATA.trees) || {})[nameKey(name)]; return Array.isArray(T) && T.length === 2 ? T : null; };
const nodeOn = (b, id) => !(b.locked || []).includes(id);
const treeShort = l => l.replace(/ DMG Bonus$/, " DMG").replace(/^Healing Bonus$/, "Healing");
function treeVec(name, b) {
  const T = treeOf(name), v = {};
  if (T) Object.entries(TREE_COL).forEach(([k, c]) => {
    const [, st, lo, hi] = T[c]; if (!st) return;
    if (nodeOn(b, k + "0")) v[st] = (v[st] || 0) + +lo;
    if (nodeOn(b, k + "1")) v[st] = (v[st] || 0) + +hi;
  });
  return v;
}
// ---- levels. Every character's base HP / ATK / DEF grows the same way, as does every weapon's ATK and 2nd stat (the game's
// own growth tables). A level is written as in the game, "70/80" (level / level cap): Lv 20, 40 ... 80 come before and
// after ascending, and ascending raises the stats.
const LV_CAPS = [20, 40, 50, 60, 70, 80, 90];
const GROW = {   // share of the Lv 90 value at each of the 96 level steps (Lv 1-20, then 20-40, 40-50 ... 80-90, each phase starting just after ascending)
  hp: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12045,0.12718,0.13393,0.14067,0.14741,0.15415,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26142,0.26816,0.2749,0.28164,0.28838,0.29513,0.30187,0.30861,0.31535,0.3221,0.32883,0.33558,0.34232,0.34906,0.3558,0.36254,0.36929,0.37602,0.38277,0.38951,0.39625,0.44958,0.45633,0.46306,0.46981,0.47655,0.48329,0.49003,0.49678,0.50352,0.51026,0.517,0.57034,0.57707,0.58382,0.59056,0.5973,0.60404,0.61078,0.61753,0.62426,0.63101,0.63775,0.69108,0.69782,0.70457,0.7113,0.71805,0.72479,0.73153,0.73827,0.74502,0.75176,0.7585,0.81183,0.81858,0.82531,0.83206,0.8388,0.84554,0.85228,0.85902,0.86576,0.8725,0.87925,0.93258,0.93932,0.94606,0.95281,0.95954,0.96629,0.97303,0.97977,0.98651,0.99326,1],
  atk: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12045,0.12718,0.13393,0.14067,0.14741,0.15415,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26809,0.27482,0.28157,0.28831,0.29506,0.30179,0.30854,0.31528,0.32202,0.32876,0.3355,0.34224,0.34898,0.35573,0.36246,0.36921,0.37595,0.3827,0.38943,0.39618,0.40292,0.46292,0.46966,0.4764,0.48314,0.48988,0.49662,0.50337,0.51011,0.51685,0.52359,0.53034,0.59034,0.59707,0.60382,0.61056,0.6173,0.62404,0.63078,0.63753,0.64426,0.65101,0.65775,0.71775,0.72449,0.73123,0.73798,0.74471,0.75146,0.7582,0.76494,0.77168,0.77842,0.78517,0.82517,0.8319,0.83865,0.84539,0.85213,0.85887,0.86562,0.87235,0.8791,0.88584,0.89258,0.93258,0.93932,0.94606,0.95281,0.95954,0.96629,0.97303,0.97977,0.98651,0.99326,1],
  def: [0.08182,0.08855,0.09529,0.10204,0.10878,0.11552,0.12226,0.129,0.13574,0.14249,0.14923,0.15597,0.16271,0.16945,0.1762,0.18294,0.18968,0.19642,0.20316,0.2099,0.26293,0.26967,0.27642,0.28316,0.2899,0.29664,0.30338,0.31012,0.31687,0.32361,0.33035,0.33709,0.34383,0.35058,0.35732,0.36406,0.3708,0.37754,0.38428,0.39103,0.39777,0.45079,0.45754,0.46428,0.47102,0.47776,0.4845,0.49125,0.49799,0.50473,0.51147,0.51821,0.57124,0.57798,0.58472,0.59146,0.59821,0.60495,0.61169,0.61843,0.62517,0.63192,0.63866,0.69169,0.69843,0.70518,0.71192,0.71866,0.7254,0.73213,0.73888,0.74562,0.75236,0.7591,0.81214,0.81888,0.82562,0.83236,0.8391,0.84585,0.85259,0.85933,0.86607,0.87281,0.87956,0.93258,0.93932,0.94607,0.95281,0.95955,0.96629,0.97303,0.97977,0.98652,0.99326,1],
  watk: [0.08,0.08674,0.09348,0.10022,0.10696,0.1137,0.12044,0.12718,0.13392,0.14066,0.1474,0.15414,0.1609,0.16764,0.17438,0.18112,0.18786,0.1946,0.20134,0.20809,0.26141,0.26815,0.27491,0.28163,0.28839,0.29513,0.30187,0.30861,0.31535,0.32209,0.32883,0.33557,0.34231,0.34906,0.3558,0.36254,0.36929,0.37602,0.38277,0.38951,0.39626,0.44958,0.45632,0.46306,0.4698,0.47654,0.48329,0.49003,0.49678,0.50352,0.51026,0.517,0.57033,0.57707,0.58381,0.59055,0.59729,0.60403,0.61079,0.61753,0.62427,0.63101,0.63775,0.69108,0.69782,0.70456,0.7113,0.71804,0.7248,0.73152,0.73826,0.74502,0.75176,0.7585,0.81183,0.81857,0.82531,0.83205,0.83879,0.84553,0.85227,0.85903,0.86575,0.87251,0.87925,0.93258,0.93932,0.94606,0.9528,0.95954,0.96628,0.97304,0.97976,0.98652,0.99326,1],
  wsub: [0.22222,0.22222,0.22222,0.22222,0.26543,0.26543,0.26543,0.26543,0.26543,0.30864,0.30864,0.30864,0.30864,0.30864,0.35185,0.35185,0.35185,0.35185,0.35185,0.39506,0.39506,0.39506,0.39506,0.39506,0.39506,0.43827,0.43827,0.43827,0.43827,0.43827,0.48148,0.48148,0.48148,0.48148,0.48148,0.52469,0.52469,0.52469,0.52469,0.52469,0.5679,0.5679,0.5679,0.5679,0.5679,0.5679,0.61111,0.61111,0.61111,0.61111,0.61111,0.65432,0.65432,0.65432,0.65432,0.65432,0.65432,0.69753,0.69753,0.69753,0.69753,0.69753,0.74074,0.74074,0.74074,0.74074,0.74074,0.74074,0.78395,0.78395,0.78395,0.78395,0.78395,0.82716,0.82716,0.82716,0.82716,0.82716,0.82716,0.87037,0.87037,0.87037,0.87037,0.87037,0.91358,0.91358,0.91358,0.91358,0.91358,0.91358,0.95679,0.95679,0.95679,0.95679,0.95679,1] };
const LV_OPTS = (() => { const o = []; for (let a = 6; a >= 0; a--) for (let l = LV_CAPS[a]; l >= (a ? LV_CAPS[a - 1] : 1); l--) o.push(l + "/" + LV_CAPS[a]); return o; })();
function lvParse(v) {
  const m = /^(\d+)\/(\d+)$/.exec(v || ""), asc = m ? LV_CAPS.indexOf(+m[2]) : -1;
  if (asc < 0) return { lv: 90, asc: 6, txt: "90/90", i: 95 };
  const from = asc ? LV_CAPS[asc - 1] : 1, lv = Math.max(from, Math.min(LV_CAPS[asc], +m[1]));
  return { lv, asc, txt: lv + "/" + LV_CAPS[asc], i: [0, 20, 41, 52, 63, 74, 85][asc] + lv - from };   // its row in GROW
}
const charLv = v => { const i = lvParse(v).i; return { hp: GROW.hp[i], atk: GROW.atk[i], def: GROW.def[i] }; };   // share of the Lv 90 value
const wpnLv = v => { const i = lvParse(v).i; return { atk: GROW.watk[i], sub: GROW.wsub[i] }; };
// everything a build adds up to, at its levels: the character's base stats, the weapon (its ATK, 2nd stat and the parts of
// its passive that always apply), the echoes, Sonata bonuses that need no condition, and the skill tree's stat nodes
function statParts(name, b, wr, el) {
  const d = defaultKit(name), c = charLv(b.lv), w = wpnLv(b.wlv), W = weaponParts(b.wpn, wr, el);
  const wv = W ? Object.assign({}, W.vec) : {};
  if (W && WSTAT_KEY[W.st] && W.sv) wv[WSTAT_KEY[W.st]] -= W.sv * (1 - w.sub);
  let ev = {};
  b.echoes.forEach(e => { ev = addVec(ev, echoVec(e, el)); });
  const cnt = setCounts(setPieces(b.echoes));
  onTiers(cnt).forEach(([n, t]) => { const v = fxVec((setFx(n) || {})[t] || "", el); if (v) ev = addVec(ev, v); });
  return { d, W, ev, wAtk: W ? W.atk * w.atk : 0, own: { hp: d.hp * c.hp, atk: d.atk * c.atk, def: d.def * c.def }, all: addVec(addVec(ev, wv), treeVec(name, b)) };
}
// the numbers on the character's Attributes screen (the game rounds HP / ATK / DEF down)
function calcStats(name, b, wr, el) {
  const X = statParts(name, b, wr, el), a = X.all, g = k => a[k] || 0, r1 = x => String(+x.toFixed(1)), dn = x => String(Math.floor(x + 1e-6));
  const flat = (k, base) => X.d.known ? dn(base * (1 + g(k + "P") / 100) + g(k + "F")) : "";
  return { hp: flat("hp", X.own.hp), atk: flat("atk", X.own.atk + X.wAtk), def: flat("def", X.own.def),
    er: r1(100 + g("er")), cr: r1(5 + g("cr")), cd: r1(150 + g("cd")), elem: r1(g("elem")), heal: r1(g("heal")),
    skillD: r1(g("skill")), basicD: r1(g("basic")), heavyD: r1(g("heavy")), libD: r1(g("lib")) };
}
function bParts(name, b, kit, wr) {
  const st = kit.stat, R = b.stats || {}, X = statParts(name, b, wr, kit.el), d = X.d, W = X.W, ev = X.ev, all = X.all;
  const own = d.known ? X.own[st] || 0 : 0;
  const P = {
    base: own + (st === "atk" ? X.wAtk : 0), pct: all[st + "P"] || 0, flat: ev[st + "F"] || 0,
    cr: 5 + (all.cr || 0), cd: 150 + (all.cd || 0), er: 100 + (all.er || 0), elem: all.elem || 0, heal: all.heal || 0,
    basic: all.basic || 0, heavy: all.heavy || 0, skill: all.skill || 0, lib: all.lib || 0, real: false, W, own, known: d.known };
  // stats typed in from the game win: they already include the skill tree's bonuses, teammates aside
  const rv = k => R[k] !== "" && R[k] != null && isFinite(parseFloat(R[k])) ? parseFloat(R[k]) : null;
  if (rv(st) != null && P.base > 0) { P.pct = ((rv(st) - P.flat) / P.base - 1) * 100; P.real = true; }
  [["cr", "cr"], ["cd", "cd"], ["er", "er"], ["elem", "elem"], ["heal", "heal"], ["basicD", "basic"], ["heavyD", "heavy"], ["skillD", "skill"], ["libD", "lib"]]
    .forEach(([a, k]) => { if (rv(a) != null) { P[k] = rv(a); P.real = true; } });
  return P;
}
function bMod(P, st, minus, plus, dBase) {
  const Q = Object.assign({}, P), v = addVec(negVec(minus), plus);
  Q.base += dBase || 0; Q.pct += v[st + "P"] || 0; Q.flat += v[st + "F"] || 0;
  ["cr", "cd", "er", "elem", "heal", "basic", "heavy", "skill", "lib"].forEach(k => { Q[k] += v[k] || 0; });
  return Q;
}
function bOut(P, kit) {
  const total = P.base * (1 + P.pct / 100) + P.flat;
  if (kit.role === "heal") return total * (1 + P.heal / 100);
  const sh = [["basic", num(kit.b)], ["heavy", num(kit.h)], ["skill", num(kit.s)], ["lib", num(kit.l)]], sum = sh.reduce((a, x) => a + Math.max(0, x[1]), 0);
  const typed = sum ? sh.reduce((a, x) => a + Math.max(0, x[1]) * P[x[0]], 0) / sum : 0;
  return total * (1 + (P.elem + typed) / 100) * (1 + Math.min(100, Math.max(0, P.cr)) / 100 * (P.cd / 100 - 1));
}
// the typical value of one substat roll (weighted by the tuning odds)
const avgRoll = k => { const r = ROLLS[k], w = rollOdds(k), t = w.reduce((a, x) => a + x, 0); return r.reduce((a, x, i) => a + x * w[i], 0) / t; };
const subLabel = k => /^(atk|hp|def)P$/.test(k) ? STAT_LABEL[k].replace(/ %$/, "%") : STAT_LABEL[k].replace(/ %$/, "").replace(/^Resonance /, "");
// game8 mode: a substat is worth its stars (3 for the top ones) times how rare its roll is (rollCredit); Energy Regen past the goal counts for nothing (only the part of a roll needed to reach it counts)
const maxRoll = k => ROLLS[k][ROLLS[k].length - 1];
function adviseEchoesG8(name, b, kit, P, G) {
  const erGoal = num(kit.er, 0), w = Object.assign({}, G.w);
  // With an Energy Regen goal, ER is graded build-wide: the ER substats share the part of the goal the rest of the build
  // (base, weapon, main stats) leaves (f = needed / all ER substats); the surplus is a dead stat. An echo without ER is
  // never marked down for it, so its grade doesn't move when ER changes on another echo.
  if (erGoal) delete w.er;
  // (b.real: the build's own echoes, when b.echoes are ones graded for it from elsewhere)
  const erSubs = (b.real || b.echoes).reduce((a, e) => a + e.subs.reduce((s, x) => s + (x.k === "er" && parseFloat(x.v) > 0 ? parseFloat(x.v) : 0), 0), 0);
  const erNeed = Math.max(0, erGoal - (P.er - erSubs)), f = erGoal && erSubs ? Math.min(1, erNeed / erSubs) : 0;
  // an echo from elsewhere onto a build with no ER substats: its ER counts as far as the build needs it
  const fOf = v => erSubs ? f : erGoal && erNeed > 0 ? Math.min(1, erNeed / v) : 0;
  // the best five for an echo; with its ER counting, ER takes a place in them as far as it counts (f)
  const ideal = wi => { const t = Object.keys(wi).filter(k => ROLLS[k]).sort((a, c) => wi[c] - wi[a]).slice(0, 5); return { top: t, sum: t.reduce((a, k) => a + wi[k], 0) || 1 }; };
  // a capped substat (Mornye's Crit Rate up to 20%): its rolls count as far as the build needs them to reach the cap;
  // once the rest of the build reaches it, it drops out of the best five
  const crCap = +(G.cap && G.cap.cr) || 0;
  const crSubs = crCap ? (b.real || b.echoes).reduce((a, e) => a + e.subs.reduce((s, x) => s + (x.k === "cr" && parseFloat(x.v) > 0 ? parseFloat(x.v) : 0), 0), 0) : 0;
  const crNeed = crCap ? Math.max(0, crCap - (P.cr - crSubs)) : 0;
  const crOf = v => crSubs ? Math.min(1, crNeed / crSubs) : crNeed > 0 ? Math.min(1, crNeed / v) : 0;
  if (crCap && crNeed <= 0) delete w.cr;
  const base = ideal(w), withEr = erGoal && G.w.er ? ideal(Object.assign({}, w, { er: G.w.er })) : base;
  const val = (k, v) => {   // its stars x how rare a roll it is
    if (!ROLLS[k]) return 0;
    if (k === "er" && erGoal) return (G.w.er || 0) * rollCredit(k, v) * fOf(v);
    if (k === "cr" && crCap) return (G.w.cr || 0) * rollCredit(k, v) * crOf(v);
    return (w[k] || 0) * rollCredit(k, v);
  };
  const r1 = v => +v.toFixed(1);
  const erNote = !erGoal || !erSubs ? "" : `\n\nEnergy Regen: ${name}'s echoes have ${r1(erSubs)}% of it in substats and ${erNeed > 0 ? r1(Math.min(erNeed, erSubs)) + "% of that is needed" : "none of it is needed"} to reach the ${r1(erGoal)}% goal, so each Energy Regen roll counts ${Math.round(f * 100)}%. ${f < 1 ? "The rest is past the goal and does nothing, which is why ER on one echo changes the grade of the others with ER." : ""}`;
  return b.echoes.map((e, i) => {
    const has = e.echo || e.subs.some(s => s.k);
    const subs = e.subs.map((s, j) => { const x = parseFloat(s.v); return !s.k || !(x > 0) ? { j, k: "", v: 0, gain: 0 } : { j, k: s.k, v: x, gain: val(s.k, x) }; });
    const erX = subs.find(x => x.k === "er"), fe = erGoal && erX ? fOf(erX.v) : 0, top = fe >= .5 ? withEr.top : base.top;
    const idSum = base.sum + fe * (withEr.sum - base.sum);
    const sum = subs.reduce((a, x) => a + x.gain, 0), score = Math.max(0, Math.min(1, sum / idSum));
    const erKeep = x => x.k === "er" && erGoal && P.er - x.v < erGoal;   // dropping it would put ER under the goal
    const weak = subs.filter(x => !erKeep(x)).sort((a, c) => a.gain - c.gain)[0];
    let aim = null;
    if (weak) {
      const on = subs.filter(x => x.k && x.j !== weak.j).map(x => x.k);
      Object.keys(w).filter(k => ROLLS[k] && !on.includes(k) && k !== weak.k).forEach(k => {
        const g = w[k] * expCredit(k);
        if (!aim || g > aim.g) aim = { k, g, stars: G.w[k] };
      });
      if (aim && aim.g <= weak.gain) aim = null;
    }
    // main stat: is it one game8 lists for this cost?
    let main = null;
    const opts = (G.mains ? okMains(name, kit.el, e.cost, P, erGoal, e) : []).map(k => k === "el" ? "el:" + kit.el : k)
      .filter(k => MAINS[e.cost].some(m => m[0] === k));
    const erMain = e.main === "er" && erGoal && P.er - num(e.mainV) < erGoal;
    if (opts.length && !opts.includes(e.main) && !erMain) main = { k: opts[0], opts, g8: true };
    const crit = e.subs.some(x => (x.k === "cr" || x.k === "cd") && parseFloat(x.v) > 0) || e.main === "cr" || e.main === "cd";
    return { i, e, has, worth: sum, score, weak, aim, main, crit, ideal: top, g8: true, erNote: erX && !b.real ? erNote : "" };
  });
}
// a grade for each echo of a build: how close its substats come to the best five for this character (their substat
// priority's stars x how rare its roll is, against five top rolls of their five best stats). Crit has the most stars
// for almost every DPS, so it still counts most, but stats they don't use count for nothing. null without substats yet.
const ICON_UP = '<svg class="up" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 19V5M5 12l7-7 7 7"/></svg>';
const LOCK_SVG = '<svg class="lk" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/></svg>';
// grade cut-offs, as % of a perfect echo for them: for a typical DPS, Divine is about 1 echo in 5,000, Godly about the
// top 1% of echoes the game rolls, Great the top 5%, Good the top 20% and Usable the top half
const ECHO_GRADES = [[.8, "Divine", "var(--five)"], [.65, "Godly", "var(--five)"], [.55, "Great", "var(--four)"], [.42, "Good", "var(--three)"], [.3, "Usable", "var(--good)"], [0, "Fodder", "var(--fg-50)"]];
function echoGrades(I, b) {
  const name = I.name, kit = Object.assign({}, EC.kits[nameKey(name)] || defaultKit(name), { el: I.el });
  let fit = null;
  try { fit = adviseEchoes(name, b, kit, bParts(name, b, kit, I.wr)); } catch (e) { }
  return b.echoes.map((q, i) => {
    if (!q.subs.some(x => x.k && parseFloat(x.v) > 0)) return null;
    const x = fit && fit.find(y => y.i === i); if (!x || !isFinite(x.score)) return null;
    const g = ECHO_GRADES.find(t => x.score >= t[0] - 1e-9);
    return [g[1], g[2], x.score, x.erNote || ""];
  });
}
const gradePill = (g, more) => g ? `<span class="sim-grade sm${g[0] === "Divine" ? " dv" : ""}" style="--g:${g[1]}" data-tip="${gPct(g[2])}% of the best substats this echo could have for them${more || ""}${esc(g[3] || "")}">${g[0]}</span>` : "";
// the substats a character wants, with their stars: their guide's priority, or the best five worked out for them
function echoWants(I, b) {
  const kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el }), G = g8Build(I.name), want = {};
  if (G) Object.keys(G.w).forEach(k => { if (ROLLS[k]) want[k] = G.w[k]; });
  else { try { const P = bParts(I.name, b, kit, I.wr); if (P.base > 0) { const A = adviseEchoes(I.name, b, kit, P); ((A[0] && A[0].ideal) || []).forEach((k, j) => { want[k] = Math.max(1, 3 - Math.floor(j / 2)); }); } } catch (er) { } }
  return want;
}
// rarity: 1 in how many tuned echoes rolls values this good or better on all its substats, each on its own published odds
// (crit's included: its high values are rarer than most). It's the same whoever wears it: which stats an echo got doesn't
// count, since any five of the 13 are equally likely. null without substats. (want is no longer used.)
function echoRarity(q, want) {
  const subs = (q && q.subs || []).filter(x => x.k && ROLLS[x.k] && parseFloat(x.v) > 0);
  if (!subs.length) return null;
  let p = 1;
  subs.forEach(x => { const o = rollOdds(x.k), i = rollIdx(x.k, parseFloat(x.v)); p *= o.slice(i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: subs.length, dc: subs.some(x => x.k === "cr") && subs.some(x => x.k === "cd") };
}
// rarity for one character ("For them"): 1 in how many echoes gets their wanted substats (these exact ones, any five of
// the 13 being equally likely) with rolls this good or better. who = their name for the chip's tooltip. An echo with none
// of them counts 1 in 1. null without substats at all.
const nCk = (n, k) => { let r = 1; for (let i = 1; i <= k; i++) r = r * (n - k + i) / i; return r; };
function echoForOdds(q, want, who) {
  if (!(q && q.subs || []).some(x => x.k && ROLLS[x.k] && parseFloat(x.v) > 0)) return null;
  const subs = q.subs.filter(x => x.k && want && want[x.k] && ROLLS[x.k] && parseFloat(x.v) > 0);
  if (!subs.length) return { n: 1, k: 0, who };
  const N = Math.max(subs.length, subCap(q));   // a lower-level echo has fewer substats
  let p = nCk(13 - subs.length, N - subs.length) / nCk(13, N);   // these stats all on it
  subs.forEach(x => { const o = rollOdds(x.k), i = rollIdx(x.k, parseFloat(x.v)); p *= o.slice(i).reduce((a, y) => a + y, 0) / o.reduce((a, y) => a + y, 0); });
  return { n: 1 / p, k: subs.length, who };
}
const fmtOdds = n => n < 1000 ? String(Math.max(1, Math.round(n))) : n < 1e6 ? (+(n / 1e3).toFixed(n < 1e4 ? 1 : 0)) + "k" : (+(n / 1e6).toFixed(n < 1e7 ? 1 : 0)) + "M";
// rarity tier from 1 in N: each tier is 10x rarer than the one before, and its 3 gems split it in thirds
// (1M = Mythic with 1 gem, 2.2M+ 2 gems, 4.6M+ 3 gems). Under 1 in 100 shows nothing.
const RAR_TIERS = [["Rare", "var(--three)"], ["Very rare", "var(--four)"], ["Epic", "var(--five)"], ["Legendary", "var(--five)"], ["Mythic", "var(--five)"], ["Unreal", "var(--five)"]];
const rarTier = r => {
  if (!r || !(r.n >= 100)) return null;
  const L = Math.log10(r.n), lvl = Math.min(RAR_TIERS.length, Math.floor(L) - 1);
  const pip = lvl === RAR_TIERS.length && L >= RAR_TIERS.length + 2 ? 3 : Math.min(3, Math.floor((L - Math.floor(L)) * 3 + 1e-9) + 1);
  return { name: RAR_TIERS[lvl - 1][0], col: RAR_TIERS[lvl - 1][1], lvl, pip };
};
const RAR_GEM = '<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M8 1.2 14.2 8 8 14.8 1.8 8Z" fill="currentColor"/><path d="M8 1.2 11 8 8 14.8 5 8Z" fill="#fff" opacity=".28"/></svg>';
// the rarity chip. r from echoRarity (overall) or echoForOdds (r.who: for that character); r.more is added to its tooltip
const rarChip = (r, tip) => {
  const t = rarTier(r), more = r && r.more || "";
  const what = r && r.who ? (r.k ? `gets ${esc(r.who)}'s ${r.k === 1 ? "wanted substat" : r.k + " wanted substats"} with rolls this good or better` : "") : `rolls values this good or better on ${r && r.k === 1 ? "its substat" : "its " + (r && r.k) + " substats"}`;
  if (!t) return r && r.n > 0 && !tip ? `<span class="ev-rar r0" style="--g:var(--fg-50)" data-tip="${r.who && !r.k ? `Common: none of its substats are ones ${esc(r.who)} wants.` : `Common: about 1 in ${fmtOdds(r.n)} echoes ${what}. Rare starts at 1 in 100.`}${more}"><span class="w">Common</span></span>` : "";
  const pips = [1, 2, 3].map(i => `<i class="${i <= t.pip ? "on" : ""}">${RAR_GEM}</i>`).join("");
  if (tip) return `<span class="ev-rar r${t.lvl}" style="--g:${t.col}" data-tip="${esc(t.name + ", " + t.pip + " of 3 gems. " + tip)}"><span class="pips">${pips}</span><span class="w">${t.name}</span></span>`;
  const how = r.who ? `Only the substats ${esc(r.who)} wants count: getting those exact ones (any five of the 13 are equally likely), and each roll from the game's published odds.`
    : `From the game's published odds, where Crit Rate and Crit DMG have their own. Which stats it got doesn't count: any five are equally likely.`;
  return `<span class="ev-rar r${t.lvl}" style="--g:${t.col}" data-tip="${t.name}, ${t.pip} of 3 gems: about 1 in ${fmtOdds(r.n)} echoes ${what}. ${how}\n\nEach tier is 10 times rarer than the one before, and its gems split it in thirds. It's how lucky the echo is, not how good: the grade is what it's worth to them.${more}"><span class="pips">${pips}</span><span class="w">${t.name}</span></span>`;
};
// the build page's chip: rarity for the one wearing it ("For them"), with the overall odds in its tooltip
const rarChipFor = (q, want, who) => {
  const f = echoForOdds(q, want, who); if (!f) return "";
  const r = echoRarity(q, want);
  return rarChip(Object.assign({}, f, { more: r ? `\n\nOverall (whoever wears it): about 1 in ${fmtOdds(r.n)} echoes rolls values this good or better on ${r.k === 1 ? "its substat" : "its " + r.k + " substats"}.` : "" }));
};
function adviseEchoes(name, b, kit, P) {
  const G = g8Build(name);
  if (G) return adviseEchoesG8(name, b, kit, P, G);
  const st = kit.stat, out0 = bOut(P, kit), erGoal = num(kit.er, 0);
  const list = b.echoes.map((e, i) => {
    const has = e.echo || e.subs.some(s => s.k);
    const sv = subVec(e), P0 = bMod(P, st, sv, {}), o0 = bOut(P0, kit);
    const worth = out0 / o0 - 1;
    // best possible substats for this character on this echo: five top rolls, picked greedily
    let Pi = P0; const pool = SUBS.map(x => x[0]), ideal = [];
    for (let n = 0; n < 5; n++) {
      let best = null, bo = -1;
      pool.forEach(k => { if (ideal.includes(k)) return; const o = bOut(bMod(Pi, st, {}, { [k]: ROLLS[k][ROLLS[k].length - 1] }), kit); if (o > bo) { bo = o; best = k; } });
      ideal.push(best); Pi = bMod(Pi, st, {}, { [best]: ROLLS[best][ROLLS[best].length - 1] });
    }
    const idealWorth = bOut(Pi, kit) / o0 - 1, score = idealWorth > 0 ? Math.max(0, Math.min(1, worth / idealWorth)) : 0;
    // each substat's share; the weakest is the one to reroll (an empty slot first)
    const subs = e.subs.map((s, j) => {
      const x = parseFloat(s.v);
      if (!s.k || !(x > 0)) return { j, k: "", v: 0, gain: 0 };
      return { j, k: s.k, v: x, gain: out0 / bOut(bMod(P, st, { [s.k]: x }, {}), kit) - 1 };
    });
    const erKeep = s => s.k === "er" && erGoal && P.er - s.v < erGoal;   // dropping it would put ER under the goal
    const weak = subs.filter(s => !erKeep(s)).sort((a, b) => a.gain - b.gain)[0];
    let aim = null;
    if (weak) {
      const Pw = bMod(P, st, weak.k ? { [weak.k]: weak.v } : {}, {}), on = e.subs.filter((s, j) => s.k && j !== weak.j).map(s => s.k);
      SUBS.map(x => x[0]).filter(k => !on.includes(k) && k !== weak.k).forEach(k => {
        const g = bOut(bMod(Pw, st, {}, { [k]: avgRoll(k) }), kit) / out0 - 1;
        if (!aim || g > aim.g) aim = { k, g };
      });
    }
    // main stat: would another one for this cost do more?
    let main = null;
    const mOpts = MAINS[e.cost].filter(([k]) => k.indexOf("el:") !== 0 || k === "el:" + kit.el);
    const curV = echoVec({ cost: e.cost, main: e.main, mainV: e.mainV, secV: 0, subs: [] }, kit.el);
    const erMain = e.main === "er" && erGoal && P.er - num(e.mainV) < erGoal;   // it keeps Energy Regen at the goal
    mOpts.forEach(([k, v]) => {
      if (k === e.main || erMain) return;
      const nv = echoVec({ cost: e.cost, main: k, mainV: v, secV: 0, subs: [] }, kit.el);
      const g = bOut(bMod(P, st, curV, nv), kit) / out0 - 1;
      if (g > .01 && (!main || g > main.g)) main = { k, g };
    });
    const crit = e.subs.some(s => (s.k === "cr" || s.k === "cd") && parseFloat(s.v) > 0) || e.main === "cr" || e.main === "cd";
    return { i, e, has, worth, score, weak, aim, main, crit, ideal };
  });
  return list;
}
function adviseWeapons(name, b, kit, P, I) {
  const st = kit.stat, out0 = bOut(P, kit), wType = resWeaponType(name), cur = P.W;
  const curVec = cur ? cur.vec : {}, curAtk = st === "atk" && cur ? cur.atk : 0;
  const owned = collItems().filter(x => x.weapon && x.count > 0);
  const cands = new Map();
  const add = (n, r, own) => { const w = wStats(n), WT = weaponTable()[nameKey(n)]; if (!w || (wType && WT && WT.t && WT.t !== wType)) return; const k = nameKey(n); if (!cands.has(k)) cands.set(k, { n: WT ? WT.n : n, r, own }); };
  if (b.wpn) add(b.wpn, I.wr, true);
  owned.forEach(x => add(x.name, wRank(x), wFree(x.name, name)));
  const d = defaultKit(name);
  if (d.known && d.wpn) add(d.wpn, 1, owned.some(x => nameKey(x.name) === nameKey(d.wpn)) && wFree(d.wpn, name));
  const G = g8Build(name), rank = [];
  if (G) [ownWeapon(name), ...G.wpn].filter(Boolean).forEach(n => { if (!rank.includes(nameKey(n))) rank.push(nameKey(n)); add(n, 1, owned.some(x => nameKey(x.name) === nameKey(n)) && wFree(n, name)); });
  return [...cands.values()].map(c => {
    const W = weaponParts(c.n, c.r, kit.el);
    const Q = bMod(P, st, curVec, W.vec, (st === "atk" ? W.atk : 0) - curAtk);
    return Object.assign(c, { W, gain: bOut(Q, kit) / out0 - 1, cur: !!b.wpn && nameKey(c.n) === nameKey(b.wpn), sig: !!sigWeapon(name) && nameKey(c.n) === nameKey(sigWeapon(name)), g8r: rank.indexOf(nameKey(c.n)) });
  }).sort((a, b) => G ? ((a.g8r < 0 ? 99 : a.g8r) - (b.g8r < 0 ? 99 : b.g8r)) || (b.gain - a.gain) : b.gain - a.gain);
}
// The owned weapon worth switching to, or null. With a build guide its weapon ranking decides (a higher-ranked one you own);
// without one, the damage maths does, but a signature weapon is kept unless the other is clearly better.
function weaponSwitch(Wl, G) {
  const curW = Wl.find(x => x.cur); if (!curW) return null;
  if (G && Wl.some(x => x.g8r >= 0)) {
    const b = Wl.filter(x => x.g8r >= 0).find(x => x.own);
    return b && !b.cur && (curW.g8r < 0 || b.g8r < curW.g8r) ? b : null;
  }
  const b = Wl.find(x => x.own);
  if (!b || b.cur || !(b.gain > .005)) return null;
  return curW.sig && curW.W.cond.length && b.gain < .08 ? null : b;
}
const STAR_G = String.fromCharCode(9733);
const pctS = x => (x >= 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
function renderAdvice() {
  const box = $("bdAdvice"); if (!box || !bld.b) return;
  const b = bld.b, I = buildInfo(), name = I.name, key = nameKey(name);
  const kit = Object.assign({}, EC.kits[key] || defaultKit(name), { el: I.el });
  const d = defaultKit(name), mE = snapMotion(box), G = g8Build(name);
  const head = G ? `<div class="panel-head"><h2 class="hq">Recommendations${qi(`Follows ${name}'s recommended build: substat priority (the stars), the main stat for each echo cost, the weapon ranking${G.er ? " and the " + G.er + "% Energy Regen goal" : ""}.\n\nUses the stats you typed into Stats when there are any. Otherwise they're worked out from the weapon and echoes, without skill-tree stat bonuses.`)}</h2>${G.id ? g8Btn(G.id) : ""}</div>`
    : `<div class="panel-head"><h2 class="hq">Recommendations${qi(`Estimates from a damage formula: ${SCALE_LABEL[kit.stat]} x (1 + DMG Bonus) x average crit${kit.role === "heal" ? " (healing for healers)" : ""}, with ${name}'s attack-type split from the Echo Swap Checker.\n\n`
    + `Uses the stats you typed into Stats when there are any (most exact). Otherwise they're worked out from the weapon and echoes, without skill-tree stat bonuses.\n\nNot counted: weapon and Sonata effects with a condition (they're listed), and buffs from teammates.`)}</h2></div>`;
  if (!d.known && !EC.kits[key]) { box.innerHTML = head + `<p class="note" style="margin:0">There's no kit data for ${esc(name)} yet, so their stats can't be judged.</p>`; return; }
  const P = bParts(name, b, kit, I.wr);
  if (!(P.base > 0)) { box.innerHTML = head + `<p class="note" style="margin:0">Pick a weapon above to see recommendations.</p>`; return; }
  const filled = b.echoes.filter(e => e.echo || e.subs.some(s => s.k)).length;
  // ---- echoes
  const E = adviseEchoes(name, b, kit, P), withSubs = E.filter(x => x.e.subs.some(s => s.k && parseFloat(s.v) > 0));
  const sorted = withSubs.slice().sort((a, c) => a.score - c.score), worst = sorted[0];
  const bad = sorted.filter(x => x.score < .3);
  const slotName = x => x.e.echo ? esc(x.e.echo) : `Cost ${x.e.cost} echo (slot ${x.i + 1})`;
  const tier = s => s >= .55 ? "good" : s >= .3 ? "mid" : "bad";
  const tips = [];
  // ---- stat goals as tiles: what the build has now against the guide's target, with a bar that fills from where every
  // character starts (100% Energy Regen, 5% Crit Rate, 150% Crit DMG, 0 HP) to the goal
  const erGoal = num(kit.er, 0), GL = (G && G.goals) || {}, crit = kit.role !== "heal" || !!(G && G.crit);
  const R0 = b.stats || {}, typed = k => R0[k] !== "" && R0[k] != null && isFinite(parseFloat(R0[k])) ? parseFloat(R0[k]) : null;
  const CS = calcStats(name, b, I.wr, I.el), flatNow = k => typed(k) != null ? typed(k) : +CS[k] || 0;
  const r1 = v => Math.round(v * 10) / 10;
  const gTile = (l, v, goal, from, pct, tip, warn) => {
    const fm = x => pct ? r1(x) + "%" : fmt(Math.round(x));
    if (!goal) return `<div class="tile goal"><span class="l">${l}${tip ? qi(tip) : ""}</span><span class="v">${fm(v)}</span>`
      + `<span class="s${warn ? " t-bad" : ""}">${warn || "No set target"}</span></div>`;
    const f = Math.max(0, Math.min(1, (v - from) / (goal - from))), t = warn ? "bad" : v >= goal - .05 ? "good" : f >= .75 ? "mid" : "bad";
    return `<div class="tile goal"><span class="l">${l}${tip ? qi(tip) : ""}</span><span class="v">${fm(v)}</span>`
      + `<div class="adv-bar ${t}"><i style="width:${(f * 100).toFixed(1)}%"></i></div>`
      + `<span class="s t-${t}">${warn || (v >= goal - .05 ? `Goal ${fm(goal)} met` : `${pct ? r1(goal - v) + "%" : fmt(Math.ceil(goal - v))} short of ${fm(goal)}`)}</span></div>`;
  };
  const src = G ? `${name}'s build guide` : "the goal set under Character";
  const goalT = [];
  if (erGoal) goalT.push(gTile("Energy Regen", P.er, erGoal, 100, true, G && G.er === erGoal && G.erWhy ? `${name}'s build guide aims for ${G.erWhy}` : `${G && G.er === erGoal ? `${name}'s build guide aims` : "The goal set under Character aims"} for ${erGoal}% Energy Regen, so their Liberation is ready every rotation. Energy Regen substats or a 3-cost Energy Regen main stat raise it.`));
  [["hp", "HP"], ["atk", "ATK"], ["def", "DEF"]].forEach(([k, l]) => { if (GL[k]) goalT.push(gTile(l, flatNow(k), GL[k], 0, false, `${name}'s build guide aims for about ${fmt(GL[k])} ${l} (total, as on the Attributes screen). ${l}% substats and main stats, and flat ${l} from 1-cost echoes, raise it.`)); });
  if (crit) {
    const over = P.cr > 100.05 ? "Over 100%: the rest is wasted" : "";
    goalT.push(gTile("Crit Rate", P.cr, GL.cr, 5, true, (GL.cr ? `${name}'s build guide aims for ${GL.cr}% Crit Rate. ` : "") + "Anything over 100% is wasted: swap a Crit Rate roll for Crit DMG then.", over));
    goalT.push(gTile("Crit DMG", P.cd, GL.cd, 150, true, GL.cd ? `${name}'s build guide aims for ${GL.cd}% Crit DMG.` : "Every character starts with 150%. Aim for about twice your Crit Rate (a 1:2 ratio)."));
  }
  // the damage type their guide rates highest among the substats: its DMG Bonus is the one to stack after crit
  const DT = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Resonance Skill", lib: "Resonance Liberation" };
  const DS = { basic: "Basic Attack", heavy: "Heavy Attack", skill: "Skill", lib: "Liberation" };
  const topT = G && crit ? Object.keys(DT).filter(t => (G.w[t] || 0) >= 2).sort((a, c) => G.w[c] - G.w[a])[0] : null;
  if (topT) goalT.push(`<div class="tile goal"><span class="l">${DS[topT]} DMG${qi(`${name}'s damage is mostly ${DT[topT]}, so ${DT[topT]} DMG Bonus is the damage bonus to stack after crit.`)}</span>`
    + `<span class="v">${r1(P[topT] || 0)}%</span><span class="s">Main damage type</span></div>`);
  setWaste(setCounts(setPieces(b.echoes))).concat(dupWarn(b.echoes)).forEach(w => tips.push(["warn", esc(w)]));
  const lowE = b.echoes.filter(q => q.echo && echoLv(q) < 25);
  if (lowE.length === 1) {
    const q = lowE[0], more = 5 - subCap(q), m25 = mainAt(Object.assign({}, q, { lv: 25 }), q.main);
    tips.push(["lv", `<b>Level ${esc(q.echo)} to +25</b> (it's +${echoLv(q)}): ${more ? `it unlocks ${more === 1 ? "a 5th substat" : more + " more substats"} and ` : ""}its ${esc(subLabel(q.main))} main stat goes from ${q.mainV}% to ${m25}%.`]);
  } else if (lowE.length) tips.push(["lv", `<b>Level ${lowE.map(q => esc(q.echo) + " (+" + echoLv(q) + ")").join(lowE.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ")} to +25</b>: every 5 levels unlocks a substat, and their main stats grow with each level.`]);
  if (filled < 5) tips.push(["info", `${5 - filled} echo slot${5 - filled === 1 ? " is" : "s are"} empty on this card: fill ${5 - filled === 1 ? "it" : "them"} in for the full picture.`]);
  const fix = x => {
    const lines = [];
    if (x.weak) {
      const val = x.weak.k && (x.weak.k.endsWith("F") ? x.weak.v : x.weak.v.toFixed(1) + "%");
      const stars = n => STAR_G.repeat(Math.max(1, n || 1));
      if (x.g8 && x.aim) lines.push(`${x.weak.k ? `Reroll ${subLabel(x.weak.k)} ${val}${G.w[x.weak.k] ? " (" + stars(G.w[x.weak.k]) + ")" : " (not a priority)"}` : "Tune its empty substat slot"} and aim for <b>${subLabel(x.aim.k)}</b> (${stars(x.aim.stars)}).`);
      else if (!x.g8 && x.aim && x.aim.g > 0) lines.push(`${x.weak.k ? `Reroll ${subLabel(x.weak.k)} ${val} (worth ${pctS(x.weak.gain)})` : "Tune its empty substat slot"} and aim for <b>${subLabel(x.aim.k)}</b>: an average roll is about ${pctS(x.aim.g)} ${kit.role === "heal" ? "healing" : "damage"}.`);
    }
    const ml = k => STAT_LABEL[k].replace(/ %$/, "%");
    if (x.main && x.main.g8) lines.push(`Main stat: use <b>${x.main.opts.map(ml).join("</b> or <b>")}</b> on a ${x.e.cost}-cost, not ${ml(x.e.main)}.`);
    else if (x.main) lines.push(`Main stat: <b>${ml(x.main.k)}</b> would beat ${ml(x.e.main)} here (${pctS(x.main.g)}).`);
    const critMatters = G ? Math.max(G.w.cr || 0, G.w.cd || 0) >= 2 : kit.role !== "heal";
    if (critMatters && !x.crit) lines.push(`No Crit Rate or Crit DMG on it: crit stats are at the top of ${name}'s priority.`);
    return lines;
  };
  let lead;
  if (!withSubs.length) lead = `<p class="note" style="margin:0">Add the substats of ${name}'s echoes below to see which ones to improve.</p>`;
  else {
    // all of them together, graded like one echo (the average of their %), with what that means for spending Tuners
    const avg = withSubs.reduce((a, x) => a + x.score, 0) / withSubs.length, g = ECHO_GRADES.find(t => avg >= t[0] - 1e-9);
    const w = slotName(worst), wp = gPct(worst.score) + "%";
    const say = {
      Godly: ["Your echoes are Godly.", `There's nothing left to min-max: even the weakest, ${w}, is at ${wp}.`],
      Great: ["Your echoes are Great.", `No need to spend more Tuners on them. If you want to push further anyway, start with ${w} (${wp}).`],
      Good: ["Your echoes are Good.", `Worth tuning further when you have spare Tuners: start with ${w}, the weakest (${wp}).`],
      Usable: ["Your echoes are only Usable.", `Aim for better substats: ${w} is the first to improve (${wp}).`],
      Fodder: ["Your echoes need work.", `Most of their substats don't help ${name}: replace ${w} first (${wp}).`] }[g[1]];
    const nb = bad.filter(x => x !== worst).length;
    lead = `<p class="adv-lead"><b class="adv-grade" style="--g:${g[1] === "Fodder" ? "var(--bad)" : g[2]}">${say[0]}</b> ${say[1]}`
      + `${nb ? ` <b class="t-bad">${nb === 1 ? "One more echo needs" : nb + " more echoes need"} changing</b> too.` : ""}</p>`;
  }
  const rowHtml = x => {
    const lines = (x === worst || x.score < .3) ? fix(x) : [];
    const xi = echoByName(x.e.echo), si = setIconSrc(x.e.set);
    return `<div class="adv-echo ${x === worst ? "worst" : ""}">
      <button type="button" class="bd-slot ${xi ? "has" : ""}" data-aslot="${x.i}"${echoTip(x.e)} title="Open this echo">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">${x.e.cost}</span>`}<span class="cost">${x.e.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</button>
      <div class="adv-main"><div class="adv-top"><b>${slotName(x)}</b>${x.score < .3 ? `<span class="adv-tag bad">Change this</span>` : x === worst ? `<span class="adv-tag">Weakest</span>` : ""}
        ${x.g8 ? "" : `<span class="adv-num note">substats worth ${pctS(x.worth)}</span>`}</div>
        <div class="adv-bar ${tier(x.score)}" title="${gPct(x.score)}% of the best substats this echo could have for ${esc(name)} (${x.ideal.map(subLabel).join(", ")})"><i style="width:${(x.score * 100).toFixed(1)}%"></i></div>
        ${lines.length ? `<ul class="adv-list">${lines.map(l => `<li>${l}</li>`).join("")}</ul>` : ""}</div>
      <span class="adv-score t-${tier(x.score)}">${gPct(x.score)}%</span></div>`;
  };
  const echoQi = G ? `Each bar is how close an echo's substats come to the best five for ${name} in their substat priority (${Object.keys(G.w).filter(k => ROLLS[k]).map(k => subLabel(k) + " " + STAR_G.repeat(G.w[k])).join(", ")}). A 3-star stat counts three times a 1-star one, and higher rolls count more.${num(kit.er, 0) ? `\n\nEnergy Regen only counts up to ${num(kit.er, 0)}%: an Energy Regen roll you could lose without dropping under that counts as a dead stat.` : ""}\n\nThe line at the top grades all of them together (the average of their %), with the same grades as the echo cards: Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder.\n\nThe worst echo always gets a tip, even when everything is good: that's where min-maxing pays off most.`
    : null;
  const goalHtml = goalT.length ? `<h3 class="hq">Stat goals${qi(`What ${name} has now against the targets in ${src}. Uses the stats you typed into Stats when there are any, otherwise the worked-out ones.`)}</h3><div class="tiles goals">${goalT.join("")}</div>` : "";
  const echoHtml = goalHtml + `<h3 class="hq">Echoes${qi(echoQi || `Each bar is how close an echo's substats come to the best five ${name} could have on it (100% = five top rolls of their most useful stats). "Worth" is how much ${kit.role === "heal" ? "healing" : "damage"} its substats add.\n\nThe line at the top grades all of them together (the average of their %), with the same grades as the echo cards: Divine 80%+, Godly 65%+, Great 55%+, Good 42%+, Usable 30%+, below that Fodder.\n\nThe worst echo always gets a tip, even when everything is good: that's where min-maxing pays off most.`)}</h3>
    ${lead}${tips.map(([c, t]) => `<p class="note ${c === "warn" ? "warn" : c === "lv" ? "adv-lv" : ""}" style="margin:0 0 8px">${c === "lv" ? ICON_UP + "<span>" + t + "</span>" : t}</p>`).join("")}
    ${withSubs.length ? `<div class="adv-echoes">${sorted.map(rowHtml).join("")}</div>` : ""}`;
  // ---- Sonata sets: the guide's set combinations (best first) against what this card wears, and the main echo that goes with them
  const GS = ((g8Char(name) || {}).sets || []).filter(o => (o.p || []).length).slice(0, 6);
  let setHtml = "";
  if (GS.length) {
    const cnt = {}; b.echoes.forEach(q => { if (q.set) cnt[nameKey(q.set)] = (cnt[nameKey(q.set)] || 0) + 1; });
    const has = o => o.p.every(([n, pc]) => (cnt[nameKey(n)] || 0) >= pc);
    const wears = n => b.echoes.some(q => q.echo && nameKey(q.echo) === nameKey(n));
    const cur = GS.findIndex(has), best = GS[0], anySet = b.echoes.some(q => q.set);
    const txt = o => o.p.map(([n, pc]) => `${pc}pc <b>${esc(n)}</b>`).join(" + ");
    // sets rated the same are equally good (Iuno's Crown of Valor goes with any of four 2pc sets): the place counts the ratings above
    const nth = ["", "2nd", "3rd", "4th", "5th", "6th"], place = cur >= 0 ? new Set(GS.filter(o => (o.r || 0) > (GS[cur].r || 0)).map(o => o.r)).size : -1;
    let sLead = place === 0 ? `<p class="adv-lead"><b class="t-good">These are ${name}'s best Sonata sets</b>: ${txt(GS[cur])}.</p>`
      : place > 0 ? `<p class="adv-lead"><b class="t-mid">This is ${name}'s ${nth[place]} choice of Sonata sets.</b> The best is ${txt(best)}.</p>`
      : `<p class="adv-lead"><b class="t-bad">Use ${txt(best)}</b>: ${anySet ? "the sets on this card aren't one of " + name + "'s recommended ones" : "the best Sonata sets for " + name}.</p>`;
    const aim = cur >= 0 ? GS[cur] : best;
    if (aim.e && !wears(aim.e)) sLead += `<p class="note" style="margin:-4px 0 12px">Its main echo is <b>${esc(aim.e)}</b>: put it in the first slot, so its Echo Skill is the one you use.</p>`;
    const row = (o, j) => {
      const xe = o.e ? echoByName(o.e) : null;
      const sets = o.p.map(([n, pc]) => { const ic = setIconSrc(n); return `<span class="ss-set">${ic ? `<img src="${esc(ic)}" alt="">` : ""}<small>${pc}pc</small>${esc(n)}</span>`; }).join("");
      const me = o.e ? `<span class="ss-echo${wears(o.e) ? " on" : ""}" data-tip="Main echo${wears(o.e) ? " (on this card)" : ""}">${xe && xe.i ? `<img src="${esc(xe.i)}" alt="">` : ""}<span>${esc(o.e)}</span></span>` : "<span></span>";
      const tag = j === cur ? `<span class="adv-tag">On this card</span>` : `<span class="adv-tag dim">${o.r >= 3 ? "Best" : o.r === 2 ? "Good" : "Alt"}</span>`;
      return `<div class="ss-row${j === cur ? " cur" : ""}"><span class="wl-rank${j === 0 ? " top" : ""}">${j + 1}</span><span class="ss-sets">${sets}</span>${me}${tag}</div>`;
    };
    setHtml = `<h3 class="hq" style="margin-top:28px">Sonata sets${qi(`The Sonata set combinations recommended for ${name}, best first, with the main echo that goes with them when there is one. The one this card wears is highlighted.`)}</h3>
      ${sLead}<div class="ss-list">${GS.map(row).join("")}</div>`;
  }
  // ---- weapon
  const Wl = adviseWeapons(name, b, kit, P, I), curW = Wl.find(x => x.cur), best = Wl[0];
  let wLead = "";
  if (!b.wpn) wLead = `<p class="note" style="margin:0 0 12px">No weapon on the card: pick the one ${name} uses so it can be compared.</p>`;
  else if (!curW) wLead = `<p class="note" style="margin:0 0 12px">There are no stats for ${esc(b.wpn)} yet.</p>`;
  else if (G && Wl.some(x => x.g8r >= 0)) {
    const ranked = Wl.filter(x => x.g8r >= 0), top = ranked[0], bestOwned = ranked.find(x => x.own);
    const pos = x => x.g8r === 0 ? "top pick" : "#" + (x.g8r + 1) + " pick";
    if (weaponSwitch(Wl, G)) wLead = `<p class="adv-lead"><b class="t-good">Use ${esc(bestOwned.n)}</b> (R${bestOwned.r}): it's the ${pos(bestOwned)} for ${name}${curW.g8r >= 0 ? `, above ${esc(curW.n)} (${pos(curW)})` : `; ${esc(curW.n)} isn't a recommended one`}.</p>`;
    else if (curW.g8r >= 0) wLead = `<p class="adv-lead"><b class="t-good">${esc(curW.n)} is the best weapon you own for ${name}</b>: the ${pos(curW)}.</p>`;
    else wLead = `<p class="adv-lead"><b class="t-bad">None of your weapons are recommended for ${name}.</b></p>`;
    if (top && !top.own) wLead += `<p class="note" style="margin:-4px 0 12px">The top pick is ${esc(top.n)}${top.sig ? `, made for ${name}` : ""} (you don't have it).</p>`;
  }
  else {
    const bestOwned = Wl.find(x => x.own);
    const noun = kit.role === "heal" ? "healing" : "damage";
    // the equipped weapon is the one their builds use and has effects that can't be counted: only a clear win beats it
    const keepSig = curW.sig && curW.W.cond.length && bestOwned && !bestOwned.cur && bestOwned.gain < .08;
    if (keepSig && bestOwned.gain > .005) wLead = `<p class="adv-lead"><b class="t-good">Keep ${esc(curW.n)}.</b> ${esc(bestOwned.n)} is ${pctS(bestOwned.gain)} on plain stats, but ${esc(curW.n)} is made for ${name} and its effects with a condition (not counted here) are usually worth more.</p>`;
    else if (weaponSwitch(Wl, G)) wLead = `<p class="adv-lead"><b class="t-good">Use ${esc(bestOwned.n)}</b> (R${bestOwned.r}): about ${pctS(bestOwned.gain)} ${noun} over ${esc(curW.n)}${bestOwned.W.cond.length || curW.W.cond.length ? ", before effects with a condition" : ""}.</p>`;
    else wLead = `<p class="adv-lead"><b class="t-good">${esc(curW.n)} is the best weapon you own for ${name}</b>${Wl.length > 1 ? "" : ""}.</p>`;
    const sig = Wl.find(x => x.sig && !x.own);
    if (sig) wLead += `<p class="note" style="margin:-4px 0 12px">${esc(sig.n)}, the weapon ${name}'s builds use, would be ${pctS(sig.gain)} at R1 (you don't have it)${sig.W.cond.length ? ", before its effects with a condition, which usually make it better still" : ""}.</p>`;
  }
  // one row per weapon: the guide's rank first, then the weapon with its tags under the name, its 2nd stat and the
  // difference against the equipped one
  const wRow = x => {
    const ic = ICONS[x.n], WT = weaponTable()[nameKey(x.n)] || {}, q = +WT.q || 0, stat = x.W.st && x.W.sv ? esc(x.W.st.replace(/\.$/, "")) + " " + x.W.sv + "%" : "&ndash;";
    const tip = `${x.n} R${x.r}: ${x.W.st && x.W.sv ? x.W.st.replace(/\.$/, "") + " " + x.W.sv + "%" : "no 2nd stat"}${x.W.atk ? ", Base ATK " + x.W.atk : ""}.`
      + (x.W.plain.length ? `\n\nCounted: ${x.W.plain.join(" ")}` : "") + (x.W.cond.length ? `\n\nNot counted (has a condition): ${x.W.cond.join(" ")}` : "");
    const tags = (x.sig ? `<span class="adv-tag">Their pick</span>` : "") + (x.cur ? `<span class="adv-tag">Equipped</span>` : "")
      + (x.own ? `<span class="adv-tag dim">R${x.r}</span>` : `<span class="adv-tag dim">Not owned</span>`);
    const gain = x.cur ? `<span class="muted">&ndash;</span>` : `<span class="${G ? "muted" : x.gain > .005 ? "t-good" : x.gain < -.005 ? "t-bad" : "muted"}">${pctS(x.gain)}</span>`;
    return `<div class="wl-row${x.cur ? " cur" : ""}${x.own ? "" : " off"}">
      ${G ? `<span class="wl-rank${x.g8r === 0 ? " top" : ""}">${x.g8r >= 0 ? x.g8r + 1 : ""}</span>` : ""}
      <span class="wl-ic${q ? " q" + q : ""}">${ic ? `<img src="${esc(ic)}" alt="">` : ""}</span>
      <span class="wl-main"><span class="wl-name">${esc(x.n)}${qi(tip)}</span><span class="wl-tags">${tags}</span></span>
      <span class="wl-stat">${stat}</span><span class="wl-gain">${gain}</span></div>`;
  };
  const wQi = G ? `The recommended weapons for ${name}, best first (their own weapon at the top), then the other weapons you own. The best one you own is the one to use. The % on the right is ${kit.role === "heal" ? "healing" : "damage"} compared with the equipped weapon, from Base ATK, the 2nd stat and effects without a condition. The ranking also counts effects that need a condition, so a top pick can show lower here than it really is. Hover a weapon's "?" for its stats and effects.` : null;
  const ranked = G ? Wl.filter(x => x.g8r >= 0) : Wl, others = G ? Wl.filter(x => x.g8r < 0) : [];
  const wHead = (t, cls) => `<div class="wl-head${cls ? " " + cls : ""}${G ? "" : " norank"}"><span>${t}</span><span class="wl-stat">2nd stat</span><span class="wl-gain">vs equipped</span></div>`;
  const weaponHtml = `<h3 class="hq" style="margin-top:28px">Weapon${qi(wQi || `Weapons you own that ${name} can equip, at the rank your pulls give them, plus the weapon their builds use. The % is ${kit.role === "heal" ? "healing" : "damage"} compared with the equipped one: Base ATK, the 2nd stat and passive effects without a condition. Hover a weapon's "?" for what was and wasn't counted.`)}</h3>
    ${wLead}${Wl.length ? `<div class="wl${G ? "" : " norank"}">${ranked.length ? wHead(G ? "Recommended" : "Weapon") + ranked.map(wRow).join("") : ""}
      ${others.length ? wHead(others.every(x => x.own) ? "Other weapons you own" : "Other weapons", "sub") + others.map(wRow).join("") : ""}</div>` : ""}`;
  // ---- skills: their guide's levelling priority against the levels on this card
  const SP = ((g8Char(name) || {}).skills) || {};
  let skillHtml = "";
  // skill-tree stat nodes still locked on this card, the ones whose stat matters to them first
  const TRa = treeOf(name);
  const lockedI = [0, 1].filter(u => !nodeOn(b, "forte" + u)).map(u => ({ l: "Inherent Skill " + (u + 1), sk: "Forte Circuit", inh: true }));
  const lockedN = lockedI.concat(!TRa ? [] : Object.keys(TREE_COL).flatMap(k => [0, 1].filter(u => !nodeOn(b, k + u)).map(u => {
    const [l, st, lo, hi] = TRa[TREE_COL[k]]; return { l, st, v: u ? +hi : +lo, sk: SKILLS.find(x => x[0] === k)[1] };
  })).sort((a, c) => ((G && G.w[c.st]) || 0) - ((G && G.w[a.st]) || 0) || c.v - a.v));
  const nodeHtml = lockedN.length ? `<p class="adv-lead"${Object.keys(SP).length >= 4 ? ' style="margin-top:14px"' : ""}><b class="t-bad">Unlock</b> ${lockedN.map(n => n.inh ? `<b>${n.l}</b> (on ${n.sk})` : `<b>${n.l} +${n.v}%</b> (above ${n.sk})`).join(lockedN.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ")} on the skill tree: ${lockedI.length ? "one-time unlocks you keep for good" : lockedN.length === 1 ? "a stat bonus you unlock once and keep" : "stat bonuses you unlock once and keep"}.</p>` : "";
  if (Object.keys(SP).length < 4 && nodeHtml) skillHtml = `<h3 class="hq" style="margin-top:28px">Skill tree</h3>${nodeHtml}`;
  if (Object.keys(SP).length >= 4) {
    const rows = SKILLS.filter(([k]) => SP[k]).map(([k, l]) => ({ k, l, st: +SP[k], lv: Math.max(1, Math.min(10, +(b.skills || {})[k] || 10)) }))
      .sort((a, c) => c.st - a.st || SKILLS.findIndex(x => x[0] === a.k) - SKILLS.findIndex(x => x[0] === c.k));
    const up = rows.filter(r => r.st >= 4 && r.lv < 10), next = rows.filter(r => r.st === 3 && r.lv < 10);
    const list = l => l.map(r => `<b>${r.l}</b>`).join(l.length > 2 ? ", " : " and ").replace(/, (?=[^,]*$)/, " and ");
    const sLead = up.length ? `<p class="adv-lead"><b class="t-bad">Level up</b> ${list(up)} first: ${up.length === 1 ? "it's" : "they're"} top priority in ${name}'s build guide.</p>`
      : next.length ? `<p class="adv-lead"><b class="t-good">The key skills are maxed.</b> Next up: ${list(next)}.</p>`
      : `<p class="adv-lead"><b class="t-good">Every skill that matters is maxed.</b></p>`;
    const pips = n => `<span class="sk-stars">${STAR_G.repeat(n)}<i>${STAR_G.repeat(5 - n)}</i></span>`;
    skillHtml = `<h3 class="hq" style="margin-top:28px">Skill levels${qi(`How much each skill is worth levelling for ${name}, from their build guide: 5 stars first, 1 star last. The levels are the ones set on this card under Skills; change them to match the game.`)}</h3>${sLead}
      <div class="sk-rows">${rows.map(r => `<div class="sk-row"><span class="sk-name">${r.l}</span>${pips(r.st)}<span class="sk-lv ${r.lv >= 10 ? "max" : ""}">Lv ${r.lv}<small>/10</small></span>
        <span>${r.lv >= 10 ? `<span class="adv-tag dim">Maxed</span>` : r.st >= 4 ? `<span class="adv-tag bad">Level up</span>` : r.st === 3 ? `<span class="adv-tag">After those</span>` : `<span class="adv-tag dim">Low priority</span>`}</span></div>`).join("")}</div>${nodeHtml}`;
  }
  // ---- levels: a character or weapon under Lv 90 loses more than any echo tuning gets back
  const cL = lvParse(b.lv), wL = lvParse(b.wlv), SL = SCALE_LABEL[kit.stat] || "ATK", lowL = [];
  const less = f => Math.round((1 - f) * 100);
  if (cL.lv < 90) lowL.push(`<b>${esc(name)}</b> (Lv ${cL.txt}, base ${SL} ${less(charLv(b.lv)[kit.stat] || 1)}% lower than at 90)`);
  if (b.wpn && wL.lv < 90) lowL.push(`<b>${esc(b.wpn)}</b> (Lv ${wL.txt}, its ATK ${less(wpnLv(b.wlv).atk)}% and 2nd stat ${less(wpnLv(b.wlv).sub)}% lower)`);
  const lvHtml = lowL.length ? `<p class="adv-lead adv-lv">${ICON_UP}<span><b class="t-bad">Level up</b> ${lowL.join(" and ")} to 90 first: that's more than any echo tuning gets back.</span></p>` : "";
  const html = head + (P.real ? "" : `<p class="note" style="margin:-16px 0 16px">Worked out from the card's weapon and echoes. Type ${name}'s stats into Stats above for exact numbers.</p>`) + lvHtml + echoHtml + setHtml + weaponHtml + skillHtml;
  if (box.dataset.k !== key) { box.dataset.k = key; box.innerHTML = html; popIn(box.querySelectorAll(".adv-echo, .ss-row, .wl-row, .sk-row")); }
  else if (box.innerHTML !== html) { box.innerHTML = html; playMotion(box, mE); }
}
function renderBuild() {
  if (!DATA) return;   // drawn again once data.js has loaded
  const items = collItems(), it = bldItem(items);
  if (!bld.b) {
    bld.b = BUILDS[bld.key];
    if (!bld.b) { bld.b = newBuild(roverName(bld.key) || (it ? it.name : bld.key)); bld.b.echoes = bld.b.echoes.map(q => Object.assign(bldEcho(q.cost), { set: "" })); }
  }
  const b = bld.b, I = buildInfo();
  $("bdTitle").textContent = I.name;
  // Rover: which element this build is for, and the look used on the card
  const rv = roverName(bld.key), mR = snapMotion($("bdRover"));
  $("bdRover").innerHTML = rv ? `<div class="pills">${roverEls().map(e => `<button class="pill${roverKey(e) === bld.key ? " on" : ""}" data-rel="${roverKey(e)}">${typeIcon(e) ? `<img class="el-ico" src="${esc(typeIcon(e))}" alt="">` : `<i class="el-dot" style="background:${EL_COLOR[e] || "var(--fg-50)"}"></i>`}${e}</button>`).join("")}</div>
    <div class="pills">${[["f", "Female"], ["m", "Male"]].map(([v, l]) => `<button class="pill${roverLook() === v ? " on" : ""}" data-rlook="${v}">${l}</button>`).join("")}${qi("Each element of Rover has its own build. The look is the picture used for Rover everywhere in the app, and on the build card.")}</div>` : "";
  $("bdRover").hidden = !rv; playMotion($("bdRover"), mR);
  const TR = treeOf(I.name);
  // the skill tree as the game draws it: each skill at the bottom, its lower node above, the upper node on top.
  // Forte Circuit's two diamonds are the inherent skills; the others are stat bonuses
  const tNode = (k, u, l) => {
    const id = k + u, on = nodeOn(b, id), forte = k === "forte";
    if (!forte && !TR) return "";
    const st = forte ? null : TR[TREE_COL[k]], name = forte ? "Inherent" : treeShort(st[0]), val = forte ? "Skill " + (u + 1) : "+" + (u ? st[3] : st[2]) + "%";
    const full = forte ? "Inherent Skill " + (u + 1) : st[0] + " " + val;
    return `<button type="button" class="st-node${forte ? " dia" : ""}${on ? " on" : ""}" data-node="${id}" aria-pressed="${on}" aria-label="${esc(full)}, ${esc(l)} column"><i></i><span>${esc(name)}</span><b>${val}</b></button><span class="st-lk"></span>`;
  };
  const LINK = { na: 6, skill: 18, forte: 30, lib: 18, intro: 6 };
  // character panel: element, weapon, rank, skill levels
  // only the weapons of the type they can equip, best rarity first
  const wType = resWeaponType(I.name);
  const weapons = Object.values(weaponTable()).filter(w => !wType || !w.t || w.t === wType)
    .sort((x, y) => (y.q - x.q) || x.n.localeCompare(y.n)).map(w => [w.n, w.n + (w.q ? " (" + w.q + STAR + ")" : "")]);
  const same = b.wpn && weapons.find(w => nameKey(w[0]) === nameKey(b.wpn));
  const WREC = recWeapons(I.name, weapons);   // signature, then game8's picks
  if (same) b.wpn = same[0]; else if (b.wpn) weapons.unshift([b.wpn, b.wpn]);
  const plural = { Broadblade: "Broadblades", Sword: "Swords", Rectifier: "Rectifiers" };
  const wHelp = (wType ? `Only ${plural[wType] || wType} are listed: the weapons ${I.name} can equip. ` : "") + "Levels are written as in the game: 70/80 is level 70 of 80. Lv 20, 40 ... 80 come twice, before and after ascending. The rank starts from how many copies of the weapon you've pulled; change it if you got more elsewhere.";
  $("bdChar").innerHTML = `<div class="panel-head"><h2 class="hq">Weapon &amp; skills${qi(wHelp)}</h2></div>
    <div class="form" style="margin-bottom:20px">
      <div class="field"><span>Level</span>${bSel("lv", LV_OPTS.map(v => [v, "Lv. " + v]), I.lv, { search: true })}</div>
      ${rv ? "" : `<div class="field"><span>Element</span>${bSel("el", ELEMENTS.map(e => [e, e]), I.el, { icon: typeIcon })}</div>`}
      <div class="field" style="grid-column:1/-1"><span>${wType ? "Weapon (" + wType + ")" : "Weapon"}</span>${bSel("wpn", recFirst([["", "None"], ...weapons], WREC), b.wpn, { search: true, rec: WREC })}</div>
      ${b.wpn ? `<div class="field"><span>Weapon level</span>${bSel("wlv", LV_OPTS.map(v => [v, "Lv. " + v]), I.wlv, { search: true })}</div>` : ""}
      <div class="field"><span>Rank</span>${bSel("wr", [1, 2, 3, 4, 5].map(r => [String(r), "R" + r + (r === I.autoR && !b.wr && I.fromPulls ? " (from your Collection)" : "")]), String(I.wr))}</div>
    </div>
    <h3 class="hq">Skill levels${qi("Laid out like the game's skill tree. Set each skill's level with - and +. The nodes above a skill are unlocked only once: they count as unlocked, so click any you haven't got yet to turn them off, and the stats and tips leave them out. The upper node needs the one below it.")}</h3>
    <div class="st-wrap"><div class="stree">${SKILLS.map(([k, l, sh]) => { const lv = b.skills[k] || 10; return `<div class="st-col" style="--lk:${LINK[k]}px">${tNode(k, 1, l)}${tNode(k, 0, l)}
      <div class="st-skill"><span class="st-name" title="${esc(l)}"><span class="lg">${l}</span><span class="sm">${sh}</span></span><div class="step">
      <button type="button" data-step="${k}" data-d="-1" aria-label="Lower ${esc(l)}"${lv <= 1 ? " disabled" : ""}>&minus;</button><input class="step-n" type="text" inputmode="numeric" maxlength="2" autocomplete="off" value="${lv}" data-skn="${k}" aria-label="${esc(l)} level (1 to 10)">
      <button type="button" data-step="${k}" data-d="1" aria-label="Raise ${esc(l)}"${lv >= 10 ? " disabled" : ""}>+</button></div></div></div>`; }).join("")}</div></div>`;
  // stats panel (optional, from the Attributes screen)
  const S = b.stats || (b.stats = {});
  const typed = Object.values(S).some(v => v !== "" && v != null);
  $("bdStats").innerHTML = `<div class="panel-head"><h2 class="hq">Stats${qi("Worked out from the levels, weapon, echoes, Sonata bonuses and skill tree, and shown in grey. HP, ATK and DEF can be 1 or 2 off from the game.\n\nThe game also counts a few things this can't know: resonance chains, some characters' own bonuses, and set or weapon effects that need a condition (like Dream of the Lost's Crit Rate). If a number doesn't match the character's Attributes screen, type the game's number: typed numbers are used instead, on the card and for the tips.")}</h2>
    ${typed ? `<button class="btn-sm" data-stats-calc>Use worked-out stats</button>` : ""}</div>
    <div class="form">${bInput("stats.hp", "HP", S.hp)}${bInput("stats.atk", "ATK", S.atk)}${bInput("stats.def", "DEF", S.def)}${bInput("stats.er", "Energy Regen %", S.er)}
      ${bInput("stats.cr", "Crit Rate %", S.cr)}${bInput("stats.cd", "Crit DMG %", S.cd)}${bInput("stats.elem", I.el + " DMG Bonus %", S.elem)}${bInput("stats.heal", "Healing Bonus %", S.heal)}
      ${bInput("stats.skillD", "Res. Skill DMG %", S.skillD)}${bInput("stats.basicD", "Basic Attack DMG %", S.basicD)}${bInput("stats.heavyD", "Heavy Attack DMG %", S.heavyD)}${bInput("stats.libD", "Liberation DMG %", S.libD)}</div>`;
  statHints();
  // the five echoes: a row of round slots, and the editor of the selected one below
  const sel = bld.slot = Math.max(0, Math.min(4, bld.slot | 0));
  const e = b.echoes[sel], x = echoByName(e.echo), p = "echoes." + sel, sec = SECOND[e.cost];
  const setLabel = ([n, pc]) => [n, n + (pc === 3 ? " (3-piece)" : pc === 1 ? " (1-piece)" : "")];
  const REC = recSets(I.name);   // game8's picks for them go first
  const RM = recMainMap(I.name, I.el, e.cost);   // and the recommended main stats
  // with an echo picked, only the sets it can roll
  const setOpts = [["", "No set"], ...SONATAS.filter(([n]) => !x || !(x.s || []).length || x.s.includes(n) || n === e.set).map(setLabel)];
  const sets = setSummary(b.echoes), cvAll = b.echoes.reduce((a, q) => a + echoCV(q), 0), GR = echoGrades(I, b);
  const slots = b.echoes.map((q, i) => {
    const xi = echoByName(q.echo), si = setIconSrc(q.set), done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null);
    return `<div class="bd-slotw ${i === sel ? "on" : ""}"><button type="button" class="bd-slot ${xi ? "has" : ""} ${i === sel ? "on" : ""}" data-slot="${i}"${echoTip(q)} title="${esc((xi ? xi.n : "Echo " + (i + 1)) + (q.set ? DOT + q.set : ""))}">
      ${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>
      ${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}${done ? "" : `<i class="todo"></i>`}</button><span>CV ${echoCV(q).toFixed(1)}</span>${gradePill(GR[i]) || `<span class="sim-grade sm none">-</span>`}</div>`;
  }).join("");
  const summary = sets.map(s => s.on + "pc " + s.n).join(DOT);
  // View or Edit (the last one picked; View to start with)
  const view = !bld.edit;
  const modeHtml = `<div class="pills ev-mode">${[["view", "View"], ["edit", "Edit"]].map(([v, l]) => `<button type="button" class="pill${(v === "view") === view ? " on" : ""}" data-emode="${v}">${l}</button>`).join("")}</div>`;
  let cards = "";
  if (view) {
    // the substats this character wants, with their stars: their guide's priority, or the best five worked out for them
    const GE = g8Build(I.name), want = echoWants(I, b);
    // how rare a substat's roll is (0 the most common .. 3 rare), as in the Tuning Simulator
    const tierOf = (k, v) => { const R = ROLLS[k]; if (!R || !(v > 0)) return 0; let bi = 0; R.forEach((x, j) => { if (Math.abs(x - v) < Math.abs(R[bi] - v)) bi = j; }); return simTier({ k, i: bi, L: R.length }); };
    const fv = (k, v) => /F$/.test(k) ? fmt(Math.round(num(v))) : (+num(v).toFixed(1)) + "%";
    let kitE = null, PE = null;
    try { kitE = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el }); PE = bParts(I.name, b, kitE, I.wr); } catch (er) { }
    const mainsFor = q => GE && GE.mains ? okMains(I.name, I.el, +q.cost, PE, num(kitE && kitE.er, 0), q) : null;
    cards = b.echoes.map((q, i) => {
      const xi = echoByName(q.echo), si = setIconSrc(q.set);
      if (!q.echo && !q.subs.some(x => x.k)) return `<div class="ev-card empty" role="button" tabindex="0" data-eedit="${i}"><span class="plus">+</span><span>Add a ${q.cost}-cost echo</span></div>`;
      const M = mainsFor(q), mk = q.main;
      const mCls = M && M.length ? (M.includes(mk) ? " want" : " off") : "";
      const subs = q.subs.map((x, j) => {
        if (j >= subCap(q)) return `<li class="ev-sub none lock"><span class="k">${LOCK_SVG}Unlocks at +${(j + 1) * 5}</span></li>`;
        if (!x.k) return `<li class="ev-sub none"><span class="k">Empty</span></li>`;
        const w = want[x.k] || 0, has = x.v !== "" && x.v != null;
        return `<li class="ev-sub${w ? " want" : ""}"><span class="k"><span class="kl">${esc(subLabel(x.k))}</span>${w ? `<i class="ev-st">${STAR_G.repeat(w)}</i>` : ""}</span><span class="v t${tierOf(x.k, num(x.v))}">${has ? fv(x.k, x.v) : "-"}</span></li>`;
      }).join("");
      const nW = q.subs.filter(x => x.k && want[x.k]).length;
      const rt = rarTier(echoForOdds(q, want, I.name));
      return `<div class="ev-card${rt && rt.lvl >= 5 ? " my" : rt && rt.lvl >= 4 ? " ur" : ""}" role="button" tabindex="0" data-eedit="${i}" title="Edit this echo">
        <div class="ev-head"><span class="bd-slot ${xi ? "has" : ""}">${xi && xi.i ? `<img class="pic" src="${esc(xi.i)}" alt="">` : `<span class="plus">+</span>`}<span class="cost">${q.cost}</span>${si ? `<img class="set" src="${esc(si)}" alt="">` : ""}</span>
          <span class="ev-name"><b>${esc(xi ? xi.n : "No echo picked")}</b><span>${esc(q.set || "No Sonata set")}</span></span>${echoLv(q) < 25 ? `<span class="ev-lv" data-tip="Level +${echoLv(q)}: ${subCap(q)} of 5 substats unlocked">+${echoLv(q)}</span>` : ""}</div>
        <div class="ev-main${mCls}"><span>${esc(STAT_LABEL[q.main] ? subLabel(q.main) : "Main stat")}</span><b>${q.mainV !== "" && q.mainV != null ? (+num(q.mainV).toFixed(1)) + "%" : "-"}</b></div>
        <div class="ev-main sec"><span>${esc(STAT_LABEL[SECOND[q.cost][0]])}</span><span>${fmt(secAt(q))}</span></div>
        <ul class="ev-subs">${subs}</ul>
        <div class="ev-foot">${GR[i] ? `${gradePill(GR[i], `${DOT}Crit Value ${echoCV(q).toFixed(1)}${Object.keys(want).length ? DOT + nW + " of 5 substats wanted" : ""}`)}<span class="ev-pct">${gPct(GR[i][2])}%</span>` : `<span class="ev-pct">No substats yet</span>`}${rarChipFor(q, want, I.name)}</div>
      </div>`;
    }).join("");
  }
  $("bdEchoes").innerHTML = `<div class="panel">
    <div class="panel-head"><h2 class="hq">Echoes${qi((view ? "Click an echo to edit it. Highlighted substats are the ones " + I.name + " wants (their stars are its place in the substat priority), and a value's colour shows how rare that roll is: gold for 1 in 10 or rarer, purple for 1 in 3 or rarer (from the game's published odds). A red main stat isn't the recommended one for that cost.\n\n" : "Click a slot to edit that echo. A dot on a slot means it still misses its echo, Sonata set or a substat. ") + "Set each echo's level in Edit: a substat unlocks every 5 levels, and the main stat values follow the level.\n\nThe grade badge is how close an echo's substats come to the best five for this character: each substat counts its stars in their priority times how rare its roll is (the lowest value counts half, the top one fully, from the game's published odds), against five top rolls of their five best stats. Divine is 80% or more (about 1 echo in 5,000 for a typical DPS), Godly 65% (about 1 in 100), Great 55% (1 in 20), Good 42% (1 in 5), Usable 30%, below that Fodder. Crit has the most stars for almost every DPS so it counts most, but a stat they don't use counts for nothing: double crit with three dead stats is Good at best. Hover a badge for its Crit Value and how many of its substats they want.\n\nThe gems are how lucky the echo is for " + I.name + ": about how many echoes it takes to get the substats they want, rolled this well (only those count). Hover it for the overall odds, the same whoever wears it. Rare is 1 in 100 or rarer, then each tier is 10 times rarer: Very rare 1 in 1,000, Epic 10,000, Legendary 100,000, Mythic 1 million, Unreal 10 million. Its 1 to 3 gems split a tier in thirds, so a 1 in 3M Mythic has 2 gems and a 1 in 1M one has 1. Hover it for the exact odds. A rare echo isn't always a better one: three of their stats at top rolls can be rarer than five average ones, while the grade is how close it comes to their best five.")}</h2>
      <div class="ev-right"><span class="note">${esc(summary || "No set bonus yet")}${DOT}Crit Value ${cvAll.toFixed(1)}${DOT}<span class="cost-tot ${costSum(b.echoes) > COST_MAX ? "over" : ""}">Cost ${costSum(b.echoes)}/${COST_MAX}</span></span>${view ? "" : `<button class="btn-sm ei-open" data-eiopen="build" data-tip="Fill the selected slot from a screenshot of the echo in the game">${EI_CAM}From screenshot</button>`}${modeHtml}</div></div>
    ${view ? "" : `<div class="bd-slots">${slots}</div>`}
    ${costSum(b.echoes) > COST_MAX ? `<p class="note warn" style="margin:0 0 12px">These echoes cost ${costSum(b.echoes)}, over the ${COST_MAX} the game allows. Swap one for a cheaper echo.</p>` : ""}
    ${setWaste(setCounts(setPieces(b.echoes))).concat(dupWarn(b.echoes)).map(w => `<p class="note warn" style="margin:0 0 12px">${esc(w)}</p>`).join("")}
    ${view ? `<div class="ev-grid">${cards}</div>` : `<div class="bd-edit">
      <div class="bd-left">
        <button type="button" class="bd-pick ${x ? "has" : ""}" data-pick="${sel}" title="${x ? "Change echo" : "Select echo"}">${x && x.i ? `<img src="${esc(x.i)}" alt="">` : `<span class="plus">+</span>`}</button>
        <div class="bd-ename">${x ? esc(x.n) : "Select Echo"}</div>
        ${x ? `<span class="note">Cost ${e.cost}</span>` : `<div class="field"><span>Cost</span>${bSel(p + ".cost", [[4, "Cost 4"], [3, "Cost 3"], [1, "Cost 1"]].filter(([c]) => c === +e.cost || c <= costRoom(b, sel)), e.cost)}</div>`}
        <div class="field"><span class="hq">Level${qi("The echo's level in the game. A substat unlocks every 5 levels: +5, +10, +15, +20 and +25. The main stat values follow the level.")}</span>${bSel(p + ".lv", ECHO_LV_OPTS, String(echoLv(e)))}</div>
        <div class="field"><span>Sonata</span>${bSel(p + ".set", recFirst(setOpts, REC), e.set || "", { search: true, icon: setIconSrc, rec: REC })}</div>
        <button class="btn-sm" data-bclear="${sel}" style="margin-top:8px">Clear echo</button>
      </div>
      <div>
        <h3>Main stat</h3>
        <div class="erow">${bSel(p + ".main", recFirst(MAINS[e.cost].map(([k]) => [k, STAT_LABEL[k]]), RM), e.main, { search: true, rec: RM })}${mainBox(e)}</div>
        <div class="erow"><span class="fixed">${STAT_LABEL[sec[0]]}</span><span class="fixv" data-tip="Set by the echo's cost and level">${fmt(secAt(e))}</span></div>
        <h3 class="bd-subh" style="margin-top:16px">Substats${gradePill(GR[sel])}${rarChipFor(e, echoWants(I, b), I.name)}</h3>
        ${e.subs.map((s, j) => j >= subCap(e) ? `<div class="erow"><div class="sub-lock">${LOCK_SVG}<span>Unlocks at +${(j + 1) * 5}</span></div></div>`
          : `<div class="erow">${bSel(`${p}.subs.${j}.k`, subOptsFor(e, j), s.k, { search: true })}${bSel(`${p}.subs.${j}.v`, rollOpts(s.k, s.v), s.v === "" || s.v == null ? "" : String(num(s.v)))}</div>`).join("")}
      </div>
    </div>`}</div>`;
  if (bld.flash != null) {
    const c = view ? $("bdEchoes").querySelector(`[data-eedit="${bld.flash}"]`) : $("bdEchoes");
    bld.flash = null;
    if (c) setTimeout(() => { c.scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }); if (view) replayClass(c, "flash"); }, 120);
  }
  drawBuild(); renderAdvice();
}

// ---------- echo picker: a grid of echo pictures grouped by cost, filtered by Sonata set and name
const ep = { slot: 0, set: "", q: "", bag: false, fresh: false };
// it opens from the build page and the Echoes page's Bag, so it lives on the page itself (not inside the hidden build page)
document.body.appendChild($("epModal"));
function openEchoPicker(i, inBag) {
  ep.bag = !!inBag; ep.fresh = false;   // a build's slot, or an echo in the bag
  const L = ep.bag ? BAG : bld.b.echoes, cnt = {};
  if (!ep.bag) L.forEach(q => { if (q.set) cnt[q.set] = (cnt[q.set] || 0) + 1; });
  // start on this slot's set, else the set most of the other echoes use
  ep.slot = i; ep.q = "";
  // (nothing picked yet: game8's best set for them)
  const REC = ep.bag ? {} : recSets(buildInfo().name);
  ep.set = L[i].set || (Object.entries(cnt).sort((a, c) => c[1] - a[1])[0] || [""])[0] || Object.keys(REC)[0] || "";
  $("epFind").value = "";
  $("epSetBox").innerHTML = csel('id="epSet"', recFirst([["", "All Sonatas"], ...SONATAS.map(([n]) => [n, n])], REC), ep.set, { search: true, icon: setIconSrc, rec: REC });
  renderEchoPicker();
  $("epModal").classList.remove("closing");
  $("epModal").hidden = false; document.body.classList.add("noscroll");
  popIn($("epBody").querySelectorAll(".ep-tile"), $("epBody"));
  setTimeout(() => $("epFind").focus(), 0);
}
function renderEchoPicker() {
  const q = ep.q.trim().toLowerCase(), cur = ((ep.bag ? BAG : bld.b.echoes)[ep.slot] || {}).echo;
  const list = echoList().filter(x => (!ep.set || (x.s || []).includes(ep.set)) && (!q || x.n.toLowerCase().includes(q)));
  const recN = ep.bag ? [] : recEchoes(buildInfo().name), recL = recN.map(n => list.find(x => x.n === n)).filter(Boolean);
  const room = ep.bag ? COST_MAX : costRoom(bld.b, ep.slot), over = x => x.c > room && x.n !== cur;
  const tile = x => `<button type="button" class="ep-tile ${x.n === cur ? "on" : ""}" data-echo="${esc(x.n)}"${over(x) ? ` disabled title="Over the ${COST_MAX} cost limit"` : ""}><span class="ep-pic">${x.i ? `<img src="${esc(x.i)}" alt="" loading="lazy">` : ""}</span>${esc(x.n)}</button>`;
  $("epBody").innerHTML = (recL.length ? `<div class="ep-rec"><h3>Recommended main echo</h3><div class="ep-grid">${recL.map(tile).join("")}</div></div>` : "") + [4, 3, 1].map(c => {
    const xs = list.filter(x => x.c === c);
    return xs.length ? `<h3 class="${c > room ? "ep-over" : ""}">Cost ${c}${c > room ? `<span class="note">would go over ${COST_MAX} cost</span>` : ""}</h3><div class="ep-grid">${xs.map(x => `<button type="button" class="ep-tile ${x.n === cur ? "on" : ""}" data-echo="${esc(x.n)}"${over(x) ? ` disabled title="Over the ${COST_MAX} cost limit"` : ""}>
      <span class="ep-pic">${x.i ? `<img src="${esc(x.i)}" alt="" loading="lazy">` : ""}</span>${esc(x.n)}</button>`).join("")}</div>` : "";
  }).join("") || `<p class="note" style="margin-top:20px">No echoes match.</p>`;
}
function closeEchoPicker() {   // fades and shrinks out before it's hidden
  const m = $("epModal");
  if (m.hidden || m.classList.contains("closing")) return;
  if (ep.bag && ep.fresh) {   // a bag echo just added and nothing picked: it goes again
    ep.fresh = false;
    if (bagBlank(BAG[ep.slot])) { BAG.splice(ep.slot, 1); bagSave(); renderBag(); }
  }
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
function pickEcho(name) {
  if (ep.bag) { bagPick(name); return; }
  const b = bld.b, i = ep.slot, old = b.echoes[i], x = echoByName(name);
  if (!x || x.c > costRoom(b, i)) return;
  // the echo decides the cost; a new cost resets the main stat (its values differ) but keeps the substats
  // an untouched slot (no echo, no substats, the default main stat) also takes the recommended main stat
  const fresh = !old.echo && !old.subs.some(q => q.k) && old.main === MAINS[old.cost][0][0];
  const e = x.c === old.cost ? old : (b.echoes[i] = Object.assign(bldEcho(x.c), { subs: old.subs }));
  e.echo = x.n;
  if (fresh && e === old) { const I = buildInfo(), r = recMains(I.name, I.el, e.cost)[0]; if (r) setMain(e, r); }
  const s = x.s || [], cnt = {};
  b.echoes.forEach((q, j) => { if (j !== i && q.set) cnt[q.set] = (cnt[q.set] || 0) + 1; });
  const common = (Object.entries(cnt).sort((a, c) => c[1] - a[1])[0] || [""])[0];
  e.set = [ep.set, old.set, common].find(n => n && s.includes(n)) || s[0] || "";
  costFit(b, i);
  BUILDS[bld.key] = b; buildSave();
  closeEchoPicker(); renderBuild();
  replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${i}"]`), "ping");
  replayClass($("bdEchoes").querySelector(".bd-edit"), "swap");
}
$("epModal").addEventListener("click", e => {
  if (e.target === $("epModal") || e.target.closest("[data-close]")) { closeEchoPicker(); return; }
  const t = e.target.closest(".ep-tile");
  if (t) pickEcho(t.dataset.echo);
});
$("epModal").addEventListener("change", e => { if (e.target.id === "epSet") { ep.set = e.target.value; renderEchoPicker(); popIn($("epBody").querySelectorAll(".ep-tile"), $("epBody")); } });
$("epFind").addEventListener("input", e => { ep.q = e.target.value; renderEchoPicker(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("epModal").hidden && !document.querySelector("#epModal .dd.open")) closeEchoPicker(); });
// the worked-out stats, shown in grey in the Stats fields
function buildCalc() { const I = buildInfo(); return calcStats(I.name, bld.b, I.wr, I.el); }
function statHints() {
  if (!bld.b || !$("bdStats")) return;
  const C = buildCalc();
  $("bdStats").querySelectorAll('input[data-b^="stats."]').forEach(i => { i.placeholder = C[i.dataset.b.slice(6)] || ""; });
}
function onBuildInput(e) {
  const t = e.target, path = t.dataset && t.dataset.b;
  if (!path || !bld.b) return;
  const b = bld.b, v = t.value;
  let m, re = false;
  if ((m = /^echoes[.](\d)[.]cost$/.exec(path))) {
    const old = b.echoes[m[1]];
    if (+v !== +old.cost && +v > costRoom(b, +m[1])) { renderBuild(); return; }
    b.echoes[m[1]] = Object.assign(bldEcho(+v), { set: old.set, subs: old.subs }); costFit(b, +m[1]); re = true;
  } else if ((m = /^echoes[.](\d)[.]echo$/.exec(path))) {   // an echo with only one possible set fills the set in
    const ec = b.echoes[m[1]], x = echoByName(v);
    ec.echo = v; if (x && x.s && x.s.length === 1) ec.set = x.s[0]; re = true;
  } else if ((m = /^echoes[.](\d)[.]set$/.exec(path))) {    // a set that echo can't have clears the echo
    const ec = b.echoes[m[1]], x = echoByName(ec.echo);
    ec.set = v; if (v && x && !(x.s || []).includes(v)) ec.echo = ""; re = true;
  } else if ((m = /^echoes[.](\d)[.]main$/.exec(path))) {
    const ec = b.echoes[m[1]];
    ec.main = v; ec.mainV = mainAt(ec, v); re = true;
  } else if ((m = /^echoes[.](\d)[.]lv$/.exec(path))) {
    // the values follow the new level; substats past its limit go
    const ec = b.echoes[m[1]], old = JSON.stringify(ec);
    ec.lv = +v; fixVals(ec);
    const cap = subCap(ec), lost = ec.subs.filter((x, j) => j >= cap && x.k).length;
    lvClip(ec);
    if (lost) {
      const key = bld.key, i = +m[1];
      setTimeout(() => undoBar(`${lost === 1 ? "A substat was" : lost + " substats were"} removed: a +${ec.lv} echo has ${cap}`, () => {
        const bb = BUILDS[key]; if (!bb) return; bb.echoes[i] = JSON.parse(old); buildSave(); if (bld.key === key) { bld.b = bb; renderBuild(); }
      }), 0);
    }
    re = true;
  } else if ((m = /^echoes[.](\d)[.]subs[.](\d)[.]k$/.exec(path))) {
    const s = b.echoes[m[1]].subs[m[2]];
    if (subTaken(b.echoes[m[1]], v, +m[2])) { renderBuild(); return; }
    s.k = v; if (!(ROLLS[v] || []).includes(num(s.v, NaN))) s.v = ""; re = true;
  } else {
    setPath(b, path, path.indexOf("skills.") === 0 ? +v : v);
    re = path === "el" || path === "wpn";
  }
  BUILDS[bld.key] = b; buildSave();
  if (re) renderBuild(); else { statHints(); drawBuildSoon(); if (/^echoes[.]/.test(path)) bdEchoLive(); }
}
// a substat value (or main stat value) changed: refresh the slots' CV, grades and to-do dots, the Substats heading and
// the Crit Value total in place, without redrawing the editor
function bdEchoLive() {
  const b = bld.b, box = $("bdEchoes"); if (!b || !box) return;
  let I; try { I = buildInfo(); } catch (er) { return; }
  let GR = []; try { GR = echoGrades(I, b); } catch (er) { }
  box.querySelectorAll(".bd-slotw").forEach((w, i) => {
    const q = b.echoes[i]; if (!q) return;
    const cv = w.querySelector(":scope > span:not(.sim-grade)"); if (cv) cv.textContent = "CV " + echoCV(q).toFixed(1);
    const g = w.querySelector(":scope > .sim-grade"), html = gradePill(GR[i]) || `<span class="sim-grade sm none">-</span>`;
    if (g && g.outerHTML !== html) { g.outerHTML = html; replayClass(w.querySelector(":scope > .sim-grade"), "chg"); }
    const done = q.echo && q.set && q.subs.slice(0, subCap(q)).every(s => s.k && s.v !== "" && s.v != null), slot = w.querySelector(".bd-slot"), dot = slot && slot.querySelector(".todo");
    if (done && dot) dot.remove(); else if (!done && slot && !dot) slot.insertAdjacentHTML("beforeend", `<i class="todo"></i>`);
  });
  const h = box.querySelector(".bd-subh"), e = b.echoes[bld.slot];
  if (h && e) {
    const old = h.querySelector(".sim-grade"), oldTxt = old ? old.textContent : "";
    h.innerHTML = "Substats" + gradePill(GR[bld.slot]) + rarChipFor(e, echoWants(I, b), I.name);
    const nw = h.querySelector(".sim-grade"); if (nw && nw.textContent !== oldTxt) replayClass(nw, "chg");
  }
  const note = box.querySelector(".panel-head .ev-right .note"), sets = setSummary(b.echoes).map(s => s.on + "pc " + s.n).join(DOT);
  if (note) note.innerHTML = `${esc(sets || "No set bonus yet")}${DOT}Crit Value ${b.echoes.reduce((a, q) => a + echoCV(q), 0).toFixed(1)}${DOT}<span class="cost-tot ${costSum(b.echoes) > COST_MAX ? "over" : ""}">Cost ${costSum(b.echoes)}/${COST_MAX}</span>`;
}
// keeps the "%" after a value box's number while typing
$("view-build").addEventListener("input", e => { if (e.target.tagName === "INPUT" && e.target.dataset.b) onBuildInput(e); });
$("view-build").addEventListener("change", e => { if (e.target.classList && e.target.classList.contains("cs")) onBuildInput(e); });
$("view-build").addEventListener("click", e => {
  if (e.target.closest("[data-stats-calc]") && bld.b) {   // drop the typed numbers (Undo puts them back)
    const key = bld.key, old = JSON.stringify(bld.b.stats || {});
    bld.b.stats = {}; BUILDS[key] = bld.b; buildSave(); renderBuild();
    undoBar("Using the worked-out stats", () => { const bb = BUILDS[key]; if (!bb) return; bb.stats = JSON.parse(old); buildSave(); if (bld.key === key) { bld.b = bb; renderBuild(); } });
    return;
  }
  const em = e.target.closest("[data-emode]");
  if (em) {
    if (!bld.edit === (em.dataset.emode === "view")) return;
    bld.edit = em.dataset.emode === "edit"; renderBuild();
    popIn($("bdEchoes").querySelectorAll(".ev-card, .bd-slotw, .bd-edit"), $("bdEchoes"));
    return;
  }
  const ee = e.target.closest("[data-eedit]");
  if (ee) {   // View: open that echo in Edit
    bld.slot = +ee.dataset.eedit; bld.edit = true; renderBuild();
    popIn($("bdEchoes").querySelectorAll(".bd-slotw, .bd-edit"), $("bdEchoes"));
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${bld.slot}"]`), "ping");
    return;
  }
  const as = e.target.closest("[data-aslot]");
  if (as) {   // a recommendation's echo: open it in the editor above
    bld.slot = +as.dataset.aslot; bld.edit = true; renderBuild();
    $("bdEchoes").scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "start" });
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${bld.slot}"]`), "ping");
    return;
  }
  const sl = e.target.closest("[data-slot]");
  if (sl) {
    const i = +sl.dataset.slot;
    if (i !== bld.slot) { bld.slot = i; renderBuild(); replayClass($("bdEchoes").querySelector(".bd-edit"), "swap"); }
    replayClass($("bdEchoes").querySelector(`.bd-slot[data-slot="${i}"]`), "ping");
    return;
  }
  const pk = e.target.closest("[data-pick]");
  if (pk) { openEchoPicker(+pk.dataset.pick); return; }
  const nd = e.target.closest("[data-node]");
  if (nd) {   // a skill-tree node on/off: turning the lower one off takes the upper one with it, and the upper one needs the lower
    const id = nd.dataset.node, k = id.slice(0, -1), upper = id.endsWith("1"), L = new Set(bld.b.locked || []);
    if (L.has(id)) { L.delete(id); if (upper) L.delete(k + "0"); } else { L.add(id); if (!upper) L.add(k + "1"); }
    bld.b.locked = [...L]; BUILDS[bld.key] = bld.b; buildSave();
    nd.closest(".st-col").querySelectorAll("[data-node]").forEach(x => { const on = !L.has(x.dataset.node); x.classList.toggle("on", on); x.setAttribute("aria-pressed", on); });
    replayClass(nd, "bump"); drawBuildSoon(); return;
  }
  const st = e.target.closest("[data-step]");
  if (st) {   // skill level -/+ : only the stepper and the card change
    const k = st.dataset.step, lv = Math.max(1, Math.min(10, (bld.b.skills[k] || 10) + +st.dataset.d)), box = st.parentElement;
    skillSet(box.querySelector(".step-n"), lv, true); return;
  }
  const c = e.target.closest("[data-bclear]");
  if (!c) return;   // clears at once; the bar at the bottom can bring it back
  const i = +c.dataset.bclear, key = bld.key, old = JSON.stringify(bld.b.echoes[i]);
  bld.b.echoes[i] = Object.assign(bldEcho(bld.b.echoes[i].cost), { set: "" });
  BUILDS[bld.key] = bld.b; buildSave(); renderBuild();
  undoBar("Echo cleared", () => {
    const b = BUILDS[key]; if (!b) return;
    b.echoes[i] = JSON.parse(old); buildSave();
    if (bld.key === key) { bld.b = b; bld.slot = i; renderBuild(); }
  });
});
// skill levels can also be typed in: 1 to 10, saved as soon as it's a real level; arrow keys step it
function skillSet(inp, lv, final) {
  const k = inp.dataset.skn, box = inp.parentElement;
  lv = Math.max(1, Math.min(10, Math.round(lv) || 1));
  if ((bld.b.skills[k] || 10) !== lv) { bld.b.skills[k] = lv; BUILDS[bld.key] = bld.b; buildSave(); drawBuildSoon(); }
  if (final) { if (inp.value !== String(lv)) inp.value = lv; replayClass(inp, "bump"); }
  box.querySelectorAll("button").forEach(x => { x.disabled = +x.dataset.d < 0 ? lv <= 1 : lv >= 10; });
}
$("view-build").addEventListener("input", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  const v = t.value.replace(/D/g, "").slice(0, 2); if (v !== t.value) t.value = v;
  const n = +v; if (v && n >= 1 && n <= 10) skillSet(t, n, false);
});
$("view-build").addEventListener("focusin", e => { if (e.target.matches && e.target.matches(".step-n")) setTimeout(() => e.target.select(), 0); });
$("view-build").addEventListener("focusout", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  skillSet(t, t.value === "" ? (bld.b.skills[t.dataset.skn] || 10) : +t.value, true);
});
$("view-build").addEventListener("keydown", e => {
  const t = e.target; if (!t.matches || !t.matches(".step-n")) return;
  if (e.key === "Enter") { e.preventDefault(); t.blur(); }
  else if (e.key === "Escape") { t.value = bld.b.skills[t.dataset.skn] || 10; t.blur(); }
  else if (e.key === "ArrowUp" || e.key === "ArrowDown") { e.preventDefault(); skillSet(t, (bld.b.skills[t.dataset.skn] || 10) + (e.key === "ArrowUp" ? 1 : -1), true); t.select(); }
});
$("bdReset").onclick = async () => {
  const name = (buildInfo() || {}).name || "this resonator";
  if (!await confirmBox({ title: `Clear ${name}'s build?`, ok: "Clear build",
    text: `This removes their weapon, skill levels, stats and all five echoes, and can't be undone. Other resonators' builds stay as they are.` })) return;
  delete BUILDS[bld.key]; buildSave(); bld.b = null; renderBuild();
};

// ---------- the card (drawn on a canvas, saved as PNG)
// Pictures come from icons/data/*.js (data URLs written by the script) so the canvas can be exported even from file://
const IMG_DATA = {}, imgCache = {};
window.__img = (k, d) => { IMG_DATA[k] = d; };
const loadImage = u => new Promise(res => { if (!u) return res(null); const im = new Image(); im.onload = () => res(im); im.onerror = () => res(null); im.src = u; });
function cardImage(src) {
  if (!src) return Promise.resolve({ img: null, safe: true });
  if (imgCache[src]) return imgCache[src];
  const file = String(src).split("/").pop();
  return imgCache[src] = new Promise(res => {
    const done = () => IMG_DATA[file] ? loadImage(IMG_DATA[file]).then(img => res({ img, safe: true }))
      : loadImage(src).then(img => res({ img, safe: !img || location.protocol !== "file:" }));
    const s = document.createElement("script");
    s.src = "icons/data/" + encodeURIComponent(file) + ".js";
    s.onload = () => { s.remove(); done(); }; s.onerror = () => { s.remove(); done(); };
    document.head.appendChild(s);
  });
}
const CARD_FONT = '"Inter","Segoe UI Variable Text","Segoe UI",system-ui,sans-serif';
const ELL = String.fromCharCode(8230);
const SUB_SHORT = { cr: "Crit Rate", cd: "Crit DMG", atkP: "ATK", atkF: "ATK", hpP: "HP", hpF: "HP", defP: "DEF", defF: "DEF", er: "Energy Regen",
  basic: "Basic Attack", heavy: "Heavy Attack", skill: "Res. Skill", lib: "Liberation", heal: "Healing Bonus" };
const isPct = k => !/F$/.test(k);
const statName = k => k.indexOf("el:") === 0 ? k.slice(3) + " DMG" : SUB_SHORT[k] || k;
const statVal = (k, v) => isPct(k) ? num(v).toFixed(1) + "%" : fmt(Math.round(num(v)));
const hexA = (hex, a) => { const n = parseInt(hex.slice(1), 16); return `rgba(${n >> 16},${(n >> 8) & 255},${n & 255},${a})`; };
function rr(ctx, x, y, w, h, r) {
  ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
}
function drawCover(ctx, img, x, y, w, h, posY) {
  const s = Math.max(w / img.width, h / img.height), iw = img.width * s, ih = img.height * s;
  ctx.drawImage(img, x + (w - iw) / 2, y + (h - ih) * posY, iw, ih);
}
function drawContain(ctx, img, x, y, w, h) {
  const s = Math.min(w / img.width, h / img.height), iw = img.width * s, ih = img.height * s;
  ctx.drawImage(img, x + (w - iw) / 2, y + (h - ih) / 2, iw, ih);
}
function fitText(ctx, s, w) {
  s = String(s);
  if (ctx.measureText(s).width <= w) return s;
  while (s.length > 1 && ctx.measureText(s + ELL).width > w) s = s.slice(0, -1);
  return s + ELL;
}
function wrapLines(ctx, s, w, max) {
  const words = String(s).split(" "), lines = [];
  let cur = "";
  words.forEach(word => { const t = cur ? cur + " " + word : word; if (ctx.measureText(t).width > w && cur) { lines.push(cur); cur = word; } else cur = t; });
  if (cur) lines.push(cur);
  if (lines.length > max) { lines.length = max; lines[max - 1] = fitText(ctx, lines[max - 1] + " " + words.slice(-1), w); }
  return lines;
}
function panelBox(ctx, x, y, w, h) {
  rr(ctx, x, y, w, h, 16); ctx.fillStyle = "rgba(255,255,255,.045)"; ctx.fill();
  ctx.strokeStyle = "rgba(255,255,255,.08)"; ctx.lineWidth = 1; ctx.stroke();
}
function setBadge(ctx, n, img, x, y, s) {
  if (img) { drawContain(ctx, img, x, y, s, s); return; }
  let h = 0; for (const c of n) h = (h * 31 + c.charCodeAt(0)) % 360;
  ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2 - 2, 0, Math.PI * 2);
  ctx.fillStyle = `hsla(${h},55%,45%,.35)`; ctx.fill(); ctx.strokeStyle = `hsla(${h},70%,70%,.8)`; ctx.lineWidth = 1.5; ctx.stroke();
  ctx.fillStyle = "#fff"; ctx.font = `800 ${Math.round(s * .36)}px ${CARD_FONT}`; ctx.textAlign = "center";
  ctx.fillText(n.split(" ").filter(w => w.length > 2 || w === n.split(" ")[0]).map(w => w[0]).join("").slice(0, 2).toUpperCase(), x + s / 2, y + s * .63);
  ctx.textAlign = "left";
}
let drawSeq = 0, drawTimer = 0;
const drawBuildSoon = () => { clearTimeout(drawTimer); drawTimer = setTimeout(() => { drawBuild(); renderAdvice(); }, 150); };
async function drawBuild() {
  const cv = $("bdCanvas");
  if (!cv || !bld.b) return;
  const seq = ++drawSeq, b = bld.b, I = buildInfo(), C = I.color, F = CARD_FONT;
  const sets = setSummary(b.echoes);
  const setIcon = n => (n && DATA && DATA.sonata && DATA.sonata[nameKey(n)]) || "";
  const want = { art: ART[I.name] || ICONS[I.name], wpn: b.wpn ? ART[b.wpn] || ICONS[b.wpn] : "", el: typeIcon(I.el) };
  [...b.echoes.map(e => e.set), ...sets.map(s => s.n)].forEach(n => { if (n) want["set:" + n] = setIcon(n); });
  b.echoes.forEach(e => { const x = echoByName(e.echo); if (x && x.i) want["echo:" + x.n] = x.i; });
  const got = {};
  await Promise.all(Object.entries(want).map(([k, s]) => cardImage(s).then(r => { got[k] = r; })));
  if (seq !== drawSeq) return;
  bld.safe = Object.values(got).every(r => r.safe);
  $("bdNote").textContent = bld.safe ? "" : "Run the script once more so the pictures are ready for the PNG (it saves a copy the page is allowed to export).";
  const img = k => got[k] && got[k].img;

  const ctx = cv.getContext("2d"), W = 1920, H = 960;
  if (cv.width !== W || cv.height !== H) { cv.width = W; cv.height = H; }
  ctx.textAlign = "left"; ctx.textBaseline = "alphabetic"; ctx.filter = "none";
  const art = img("art"), wht = a => `rgba(255,255,255,${a})`, GOLD = "#ffd36a";
  const spacing = s => { if ("letterSpacing" in ctx) ctx.letterSpacing = s; };
  const glass = (x, y, w, h, r, a) => {
    rr(ctx, x, y, w, h, r == null ? 16 : r); ctx.fillStyle = a == null ? "rgba(255,255,255,.06)" : a; ctx.fill();
    ctx.strokeStyle = wht(.12); ctx.lineWidth = 1; ctx.stroke();
  };
  const right = (s, x, y) => { ctx.textAlign = "right"; ctx.fillText(s, x, y); ctx.textAlign = "left"; };
  const center = (s, x, y) => { ctx.textAlign = "center"; ctx.fillText(s, x, y); ctx.textAlign = "left"; };
  // how good a substat roll is: low green, mid blue, high purple, top roll gold
  const rollColor = (k, v) => {
    const r = ROLLS[k], i = r ? r.indexOf(num(v, NaN)) : -1;
    if (i < 0) return "#fff";
    const f = i / (r.length - 1);
    return f >= 1 ? GOLD : f > .6 ? "#d79bff" : f > .3 ? "#6cc8ff" : "#8fe0a0";
  };

  // background: the portrait blown up and blurred, tinted with the element colour
  ctx.fillStyle = "#0d0c13"; ctx.fillRect(0, 0, W, H);
  if (art) { ctx.save(); ctx.globalAlpha = .6; ctx.filter = "blur(48px)"; drawCover(ctx, art, -120, -120, W + 240, H + 240, .3); ctx.restore(); ctx.filter = "none"; }
  let g = ctx.createLinearGradient(0, 0, W, H);
  g.addColorStop(0, hexA(C, .3)); g.addColorStop(.5, "rgba(13,12,19,.5)"); g.addColorStop(1, "rgba(13,12,19,.78)");
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  [[W * .78, H * .18, 760, .2], [W * .55, H * 1.05, 700, .14]].forEach(([gx, gy, gr, ga]) => {
    g = ctx.createRadialGradient(gx, gy, 10, gx, gy, gr); g.addColorStop(0, hexA(C, ga)); g.addColorStop(1, hexA(C, 0));
    ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  });

  // ---- left column: portrait, weapon, crit value
  const LX = 36, LW = 470;
  ctx.save(); rr(ctx, LX, 36, LW, 590, 18); ctx.clip();
  ctx.fillStyle = hexA(C, .18); ctx.fillRect(LX, 36, LW, 590);
  if (art) drawCover(ctx, art, LX, 36, LW, 590, .12);
  else { ctx.fillStyle = hexA(C, .4); ctx.font = `900 260px ${F}`; center(I.name.slice(0, 1), LX + LW / 2, 420); }
  ctx.restore();
  rr(ctx, LX, 36, LW, 590, 18); ctx.strokeStyle = wht(.25); ctx.lineWidth = 1.5; ctx.stroke();

  const wc = I.wq === 4 ? "#c883ec" : I.wq === 3 ? "#6fa8ff" : GOLD;
  glass(LX, 646, LW, 176);
  g = ctx.createRadialGradient(LX + LW - 100, 734, 6, LX + LW - 100, 734, 100); g.addColorStop(0, hexA(wc, .3)); g.addColorStop(1, hexA(wc, 0));
  ctx.fillStyle = g; ctx.fillRect(LX + LW - 210, 650, 206, 168);
  if (img("wpn")) drawContain(ctx, img("wpn"), LX + LW - 182, 660, 164, 148);
  if (b.wpn) {
    ctx.font = `400 20px ${F}`; ctx.fillStyle = wc; spacing("4px"); ctx.fillText(STAR.repeat(I.wq || 5), LX + 26, 684); spacing("0px");
    ctx.font = `700 26px ${F}`; ctx.fillStyle = "#fff";
    wrapLines(ctx, b.wpn, 250, 2).forEach((l, i) => ctx.fillText(l, LX + 26, 722 + i * 32));
    ctx.font = `500 19px ${F}`; ctx.fillStyle = wht(.8); ctx.fillText("Lv. " + I.wlv, LX + 26, 798);
    const rx = LX + 26 + ctx.measureText("Lv. " + I.wlv).width + 16, rt = "Rank " + I.wr;
    ctx.font = `600 16px ${F}`; const rw = ctx.measureText(rt).width + 20;
    rr(ctx, rx, 777, rw, 28, 6); ctx.fillStyle = hexA(wc, .14); ctx.fill(); ctx.strokeStyle = hexA(wc, .7); ctx.stroke();
    ctx.fillStyle = "#fff"; ctx.fillText(rt, rx + 10, 797);
  } else { ctx.font = `600 22px ${F}`; ctx.fillStyle = wht(.4); ctx.fillText("No weapon", LX + 26, 742); }

  const cvTot = b.echoes.reduce((a, e) => a + echoCV(e), 0);
  glass(LX, 842, LW, 82);
  ctx.font = `700 17px ${F}`; ctx.fillStyle = wht(.75); spacing("3px"); ctx.fillText("CRIT VALUE", LX + 26, 890); spacing("0px");
  ctx.font = `800 38px ${F}`; ctx.fillStyle = GOLD; right(cvTot.toFixed(1), LX + LW - 26, 897);

  // ---- header: element, name, level / sequence; watermark
  const RX = 552, RW = W - 36 - RX;
  ctx.beginPath(); ctx.arc(RX + 26, 84, 24, 0, Math.PI * 2); ctx.fillStyle = hexA(C, .16); ctx.fill(); ctx.strokeStyle = C; ctx.lineWidth = 2.5; ctx.stroke();
  if (img("el")) drawContain(ctx, img("el"), RX + 11, 69, 30, 30);
  else { ctx.font = `800 22px ${F}`; ctx.fillStyle = C; center(I.el.slice(0, 1), RX + 26, 92); }
  let ns = 46; ctx.font = `800 ${ns}px ${F}`;
  while (ns > 30 && ctx.measureText(I.name).width > 820) { ns -= 2; ctx.font = `800 ${ns}px ${F}`; }
  ctx.fillStyle = "#fff"; ctx.fillText(I.name, RX + 66, 92);
  ctx.font = `500 20px ${F}`; ctx.fillStyle = wht(.78);
  ctx.fillText("Lv. " + I.lv + DOT + I.el + DOT + (I.seq < 0 ? "Not owned" : "S" + I.seq), RX + 68, 124);
  ctx.font = `700 15px ${F}`; ctx.fillStyle = wht(.6); spacing("3px"); right("WUWA COMPANION", W - 36, 58); spacing("0px");

  // ---- stats panel with the sequence nodes down its left side
  const SY = 150, SW = 880, SH = 330;
  glass(RX, SY, SW, SH, 18, "rgba(255,255,255,.07)");
  for (let i = 0; i < 6; i++) {
    const cy = SY + 40 + i * 50, on = i < I.seq;
    ctx.beginPath(); ctx.arc(RX + 44, cy, 18, 0, Math.PI * 2);
    ctx.fillStyle = on ? hexA(C, .3) : "rgba(13,12,19,.35)"; ctx.fill();
    ctx.strokeStyle = on ? C : wht(.18); ctx.lineWidth = on ? 2 : 1.5; ctx.stroke();
    ctx.font = `700 15px ${F}`; ctx.fillStyle = on ? "#fff" : wht(.3); center(String(i + 1), RX + 44, cy + 5);
  }
  ctx.fillStyle = wht(.12); ctx.fillRect(RX + 88, SY + 22, 1, SH - 44);
  // what they typed from the Attributes screen; otherwise the worked-out stats (or, without base stats, what the echoes add, with a +)
  const S0 = b.stats || {}, has0 = k => S0[k] !== "" && S0[k] != null, CS = calcStats(I.name, b, I.wr, I.el);
  const S = Object.assign({}, Object.fromEntries(Object.entries(CS).filter(([, v]) => v !== "" && +v !== 0)), Object.fromEntries(Object.keys(S0).filter(has0).map(k => [k, S0[k]]))), has = k => S[k] !== "" && S[k] != null, tot = {};
  b.echoes.forEach(e => Object.entries(echoVec(e, I.el)).forEach(([k, v]) => { tot[k] = (tot[k] || 0) + v; }));
  const pct = v => (+v.toFixed(1)) + "%";
  const flatPct = (k) => {
    if (has(k)) return fmt(Math.round(num(S[k])));
    const p = tot[k + "P"] || 0, f = tot[k + "F"] || 0;
    return p || f ? [p ? "+" + pct(p) : "", f ? "+" + fmt(Math.round(f)) : ""].filter(Boolean).join("  ") : "";
  };
  const pctOf = (k, t) => has(k) ? pct(num(S[k])) : tot[t] ? "+" + pct(tot[t]) : "";
  const cols = [
    [["HP", flatPct("hp")], ["ATK", flatPct("atk")], ["DEF", flatPct("def")], ["Energy Regen", pctOf("er", "er")], ["Crit. Rate", pctOf("cr", "cr")], ["Crit. DMG", pctOf("cd", "cd")]],
    [["Skill DMG", pctOf("skillD", "skill")], ["Basic Attack DMG", pctOf("basicD", "basic")], ["Heavy Attack DMG", pctOf("heavyD", "heavy")],
     ["Liberation DMG", pctOf("libD", "lib")], [I.el + " DMG Bonus", pctOf("elem", "elem")], ["Healing Bonus", pctOf("heal", "heal")]],
  ];
  const colW = (SW - 110 - 60) / 2;
  cols.forEach((rows, c) => rows.forEach(([l, v], j) => {
    const x = RX + 112 + c * (colW + 36), y = SY + 47 + j * 50;
    ctx.font = `600 19px ${F}`; ctx.fillStyle = v ? "#fff" : wht(.35); ctx.fillText(l, x, y);
    const lw = ctx.measureText(l).width;
    ctx.font = `600 19px ${F}`; const vt = v || (!c && j < 3 ? "0" : "0%"), vw = ctx.measureText(vt).width;
    ctx.fillStyle = v ? GOLD : wht(.3); right(vt, x + colW, y);
    if (x + lw + 14 < x + colW - vw - 14) { ctx.fillStyle = wht(.14); ctx.fillRect(x + lw + 14, y - 7, colW - lw - vw - 28, 1); }
  }));

  // ---- skill levels as a little skill tree
  const TX = RX + SW + 24, TW = W - 36 - TX;
  const tree = [["na", "Normal", [196, 286]], ["skill", "Skill", [172, 262]], ["forte", "Forte", [150, 244]], ["lib", "Liberation", [172, 262]], ["intro", "Intro", [196, 286]]];
  tree.forEach(([k, label, ys], i) => {
    const cx = TX + TW / 10 + i * TW / 5, lv = b.skills[k] || 10, forte = k === "forte";
    ctx.strokeStyle = wht(.35); ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(cx, ys[0]); ctx.lineTo(cx, 372); ctx.stroke();
    ys.forEach((y, yi) => {
      const lit = nodeOn(b, k + (yi ? "0" : "1"));
      ctx.beginPath();
      if (forte) { ctx.moveTo(cx, y - 26); ctx.lineTo(cx + 26, y); ctx.lineTo(cx, y + 26); ctx.lineTo(cx - 26, y); ctx.closePath(); }
      else ctx.arc(cx, y, 21, 0, Math.PI * 2);
      ctx.fillStyle = "rgba(13,12,19,.55)"; ctx.fill(); ctx.strokeStyle = lit ? hexA(C, .9) : wht(.22); ctx.lineWidth = 2; ctx.stroke();
      ctx.beginPath(); ctx.moveTo(cx, y - 8); ctx.lineTo(cx + 3, y - 3); ctx.lineTo(cx + 8, y); ctx.lineTo(cx + 3, y + 3); ctx.lineTo(cx, y + 8);
      ctx.lineTo(cx - 3, y + 3); ctx.lineTo(cx - 8, y); ctx.lineTo(cx - 3, y - 3); ctx.closePath(); ctx.fillStyle = lit ? "#fff" : wht(.25); ctx.fill();
    });
    ctx.beginPath(); ctx.arc(cx, 372, 7, 0, Math.PI * 2); ctx.fillStyle = C; ctx.fill();
    ctx.font = `700 19px ${F}`; ctx.fillStyle = lv >= 10 ? "#fff" : wht(.75); center("Lv. " + lv, cx, 414);
    ctx.font = `500 16px ${F}`; ctx.fillStyle = wht(.7); center(label, cx, 438);
  });

  // ---- crit value pill + active Sonata sets
  const PY = 496;
  ctx.font = `600 18px ${F}`;
  const cvT = "CV: ", cvV = cvTot.toFixed(1), cvW = ctx.measureText(cvT + cvV).width + 28;
  rr(ctx, RX, PY, cvW, 38, 8); ctx.fillStyle = "rgba(13,12,19,.35)"; ctx.fill(); ctx.strokeStyle = hexA(GOLD, .7); ctx.lineWidth = 1.5; ctx.stroke();
  ctx.fillStyle = "#fff"; ctx.fillText(cvT, RX + 14, PY + 26); ctx.fillStyle = GOLD; ctx.fillText(cvV, RX + 14 + ctx.measureText(cvT).width, PY + 26);
  let px = W - 36;
  sets.slice(0, 3).forEach(s => {
    ctx.font = `600 17px ${F}`; const t = s.n + " (" + s.on + ")", tw = ctx.measureText(t).width + 58;
    px -= tw;
    rr(ctx, px, PY, tw, 38, 8); ctx.fillStyle = "rgba(13,12,19,.35)"; ctx.fill(); ctx.strokeStyle = wht(.3); ctx.lineWidth = 1.5; ctx.stroke();
    setBadge(ctx, s.n, img("set:" + s.n), px + 10, PY + 6, 26);
    ctx.fillStyle = "#fff"; ctx.fillText(t, px + 44, PY + 26);
    px -= 12;
  });
  if (!sets.length) { ctx.font = `500 17px ${F}`; ctx.fillStyle = wht(.4); right("No Sonata set bonus yet", W - 36, PY + 26); }

  // ---- the five echoes
  const EY = 548, EH = 372, EW = (RW - 4 * 14) / 5;
  b.echoes.forEach((e, i) => {
    const x = RX + i * (EW + 14), x2 = x + EW;
    glass(x, EY, EW, EH, 12, "rgba(13,12,19,.38)");
    ctx.save(); rr(ctx, x, EY, EW, EH, 12); ctx.clip();
    ctx.fillStyle = wht(.07); ctx.fillRect(x, EY, EW, 30);
    ctx.font = `600 12px ${F}`; ctx.fillStyle = wht(.78); spacing("1px");
    center(fitText(ctx, (e.echo || "No echo").toUpperCase() + (echoLv(e) < 25 ? "  +" + echoLv(e) : ""), EW - 24), x + EW / 2, EY + 20); spacing("0px");
    // picture, set icon, main stat
    g = ctx.createRadialGradient(x + 70, EY + 96, 4, x + 70, EY + 96, 80); g.addColorStop(0, hexA(C, .22)); g.addColorStop(1, hexA(C, 0));
    ctx.fillStyle = g; ctx.fillRect(x, EY + 30, EW, 124);
    const eImg = img("echo:" + e.echo);
    if (eImg) drawContain(ctx, eImg, x + 6, EY + 34, 120, 110);
    else setBadge(ctx, e.set || "?", e.set ? img("set:" + e.set) : null, x + 34, EY + 62, 60);
    if (e.set && eImg) {
      ctx.beginPath(); ctx.arc(x2 - 32, EY + 56, 18, 0, Math.PI * 2); ctx.fillStyle = "rgba(13,12,19,.7)"; ctx.fill();
      ctx.strokeStyle = wht(.25); ctx.lineWidth = 1; ctx.stroke();
      setBadge(ctx, e.set, img("set:" + e.set), x2 - 46, EY + 42, 28);
    }
    ctx.font = `500 17px ${F}`; ctx.fillStyle = wht(.85); right(fitText(ctx, statName(e.main), EW - 140), x2 - 14, EY + 104);
    ctx.font = `800 30px ${F}`; ctx.fillStyle = "#fff"; right(statVal(e.main, e.mainV), x2 - 14, EY + 138);
    // substats in striped rows, values coloured by roll
    e.subs.forEach((s, j) => {
      const y = EY + 150 + j * 34;
      ctx.fillStyle = j % 2 ? wht(.025) : wht(.06); ctx.fillRect(x + 4, y, EW - 8, 32);
      if (j >= subCap(e)) { ctx.font = `500 14px ${F}`; ctx.fillStyle = wht(.3); ctx.fillText("Unlocks at +" + (j + 1) * 5, x + 14, y + 21); return; }
      if (!s.k) { ctx.font = `500 15px ${F}`; ctx.fillStyle = wht(.22); ctx.fillText("-", x + 14, y + 22); return; }
      const hv = s.v !== "" && s.v != null, vt = hv ? statVal(s.k, s.v) : "?";
      ctx.font = `700 16px ${F}`; const vw = ctx.measureText(vt).width;
      ctx.font = `500 16px ${F}`; ctx.fillStyle = s.k === "cr" || s.k === "cd" ? "#fff" : wht(.82);
      ctx.fillText(fitText(ctx, statName(s.k), EW - 40 - vw), x + 14, y + 22);
      ctx.font = `700 16px ${F}`; ctx.fillStyle = hv ? rollColor(s.k, s.v) : wht(.4); right(vt, x2 - 14, y + 22);
    });
    ctx.restore();
    // crit value of this echo
    const cvE = echoCV(e);
    ctx.fillStyle = wht(.1); ctx.fillRect(x + 12, EY + EH - 44, EW - 24, 1);
    ctx.font = `700 13px ${F}`; ctx.fillStyle = wht(.6); spacing("2px"); ctx.fillText("CV", x + 14, EY + EH - 17); spacing("0px");
    ctx.font = `800 22px ${F}`; ctx.fillStyle = cvE ? GOLD : wht(.3); right(cvE.toFixed(1), x2 - 14, EY + EH - 15);
  });
}
$("bdPng").onclick = async () => {
  if (!bld.b) return;
  await drawBuild();
  if (!bld.safe) return;
  try {
    $("bdCanvas").toBlob(blob => {
      if (!blob) return;
      const a = document.createElement("a");
      a.href = URL.createObjectURL(blob);
      a.download = buildInfo().name.replace(/[^\w &'-]+/g, "") + " build.png";
      document.body.appendChild(a); a.click(); a.remove();
      setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    }, "image/png");
  } catch (err) { $("bdNote").textContent = "The browser blocked the export: run the script once more so the pictures are ready."; }
};

// ================================================================== Home: what's on now, what to do next, the account at a glance
const AVG5 = (() => { let s = 0, surv = 1; for (let n = 1; n <= HARD5; n++) { s += surv; surv *= 1 - rate5(n); } return s; })();   // average pulls per 5-star
const verN = v => (String(v || "").match(/\d+/g) || []).slice(0, 3).reduce((a, x, i) => a + (+x) * [1e6, 1e3, 1][i], 0);
const fmtDay = t => { const m = /(\d{4})-(\d\d)-(\d\d)/.exec(t || ""); return m ? MON[+m[2] - 1] + " " + (+m[3]) : ""; };
const hmSvg = (p, s) => `<svg width="${s || 18}" height="${s || 18}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
const HM_P = {
  code: '<path d="M3 7.5A1.5 1.5 0 0 1 4.5 6h15A1.5 1.5 0 0 1 21 7.5V10a2 2 0 0 0 0 4v2.5a1.5 1.5 0 0 1-1.5 1.5h-15A1.5 1.5 0 0 1 3 16.5V14a2 2 0 0 0 0-4Z"/><path d="M15 6.5v2M15 11v2M15 15.5v2"/>',
  coral: '<path d="M12 3c3.5 4 6 7.2 6 10.2A6 6 0 0 1 6 13.2C6 10.2 8.5 7 12 3Z"/><path d="M9.5 14.5a2.5 2.5 0 0 0 2.5 2.5"/>',
  moon: '<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5Z"/>',
  pulls: '<path d="M12 3c.6 4.6 3.4 7.4 8 8-4.6.6-7.4 3.4-8 8-.6-4.6-3.4-7.4-8-8 4.6-.6 7.4-3.4 8-8Z"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  cal: '<rect x="3" y="4.5" width="18" height="16" rx="2"/><path d="M3 9.5h18M8 2.5v4M16 2.5v4"/>',
  go: '<path d="m9 6 6 6-6 6"/>',
  bag: '<path d="M5 8h14l-1.2 12.1a1 1 0 0 1-1 .9H7.2a1 1 0 0 1-1-.9L5 8z"/><path d="M9 8V6.5a3 3 0 0 1 6 0V8"/>',
  dl: '<path d="M12 3v12M7 10l5 5 5-5"/><path d="M4 17v2.5A1.5 1.5 0 0 0 5.5 21h13a1.5 1.5 0 0 0 1.5-1.5V17"/>',
};
const home = { allTodo: false };
function appUpdate() {
  const u = DATA && DATA.update, v = DATA && DATA.app && DATA.app.version;
  return u && u.tag && v && verN(u.tag) > verN(v) ? u : null;
}
const KIND_NAME = { featured: "Featured", collab: "Collab", reverb: "Reverb", anniversary: "Anniversary" };
function homeNow(C) {
  const pic = n => { const s = ICONS[n] || resPic(n); return s ? `<img src="${esc(s)}" alt="" title="${esc(n)}">` : ""; };
  const rows = Object.keys(OFFICIAL_POOL).map(Number).map(type => {
    const live = liveBanners(type); if (!live.length) return null;
    const W = OFFICIAL_POOL[type][0] === "weapon";
    return { type, W, p: pools.find(x => x.type === type), feat: uniqNames(live.flatMap(b => arr(b.five))), end: live.map(b => b.end).sort()[0], kind: live[0].kind };
  }).filter(Boolean);
  const ban = r => {
    const pity = r.p ? r.p.p5 : 0, label = r.kind === "reverb" ? (r.W ? "Weapon" : "Resonator") + " Reverb Convene" : (KIND_NAME[r.kind] || "Featured") + (r.W ? " Weapon" : " Resonator") + " Convene";
    const g = r.type !== FEATURED_RES ? "" : r.p && r.p.guaranteed ? `<span class="tm-chip ok">Guaranteed</span>` : `<span class="tm-chip">50/50</span>`;
    return `<a class="hn-ban" href="#tracker" data-pool="${r.type}">
      <span class="hn-pics">${r.feat.slice(0, r.W ? 2 : 3).map(pic).join("")}</span>
      <span class="hn-mid"><b>${esc(label)}</b><span>${esc(r.feat.join(", "))}</span></span>
      <span class="hn-pity"><b>${pity}<small>/${HARD5}</small></b><span>5${STAR} pity</span></span>
      <span class="hn-side">${g}<span class="hn-left">${timeLeft(r.end, true)}</span></span></a>`;
  };
  const cls = C.chance >= .9 ? "t-good" : C.chance >= .5 ? "t-mid" : "t-bad";
  const what = goalLabel(C.W, C.goal) + (C.W ? " featured weapon" : C.goal > 1 ? " featured resonator" : "");
  const meta = [];   // the daily and weekly resets are in the top bar already
  if (plan.subEnd) meta.push(`${hmSvg(HM_P.moon, 13)}Lunite Subscription <b>${C.subLeft ? C.subLeft + " day" + (C.subLeft === 1 ? "" : "s") + " left" : "ended"}</b>`);
  return `<div class="panel-head"><h2>Right now</h2></div>
    ${rows.length ? `<div class="hn-list">${rows.map(ban).join("")}</div>` : `<p class="note" style="margin:0">The banners on now show up once the tracker has run while online.</p>`}
    <a class="hn-chance" href="#planner"><span class="v ${cls}">${planPct(C.chance)}</span>
      <span class="hn-cm"><b>Chance for ${esc(what)}</b><span>with the ${fmt(C.have)} pulls you'll have${C.D ? " in " + C.D + " day" + (C.D === 1 ? "" : "s") : ""}</span></span>
      <span class="td-go">${hmSvg(HM_P.go, 16)}</span></a>
    ${meta.length ? `<div class="hn-meta">${meta.map(m => `<span>${m}</span>`).join("")}</div>` : ""}
    <h3 class="hm-sec hq">Coming next${qi("Banners that are announced but haven't started, then characters teased for later versions. New banners are usually announced a few days before the current ones end, and show up here once the tracker has run after that.")}</h3>
    ${homeUpcoming(C)}`;
}
function homeUpcoming(C) {
  const o = (DATA && DATA.official) || {}, now = srvNow().slice(0, 16), all = arr(o.banners);
  const leakPic = {}, pic = n => { const s = ICONS[n] || resPic(n) || leakPic[n]; return s ? `<img src="${esc(s)}" alt="" title="${esc(n)}">` : ""; };
  const soon = all.filter(b => String(b.start).slice(0, 16) > now), by = {}, items = [];
  soon.forEach(b => { (by[b.start] = by[b.start] || []).push(b); });
  Object.keys(by).sort().forEach(st => {
    const L = by[st], res = uniqNames(L.filter(b => b.item === "resonator").flatMap(b => arr(b.five)));
    const names = res.length ? res : uniqNames(L.flatMap(b => arr(b.five)));
    const d = Math.max(0, Math.ceil((srvToMs(st) - Date.now()) / 864e5));
    items.push({ names, ver: L[0].version, when: "Starts " + fmtSrv(st), sub: d ? "in " + d + " day" + (d === 1 ? "" : "s") : "today" });
  });
  // new 5-stars from the next version's maintenance notice, before their banner notice is out
  const maxV = Math.max(0, ...all.map(b => verN(b.version))), ann = {};
  arr(o.upcoming).filter(x => x && x.name && verN(x.version) > maxV && !soon.some(b => arr(b.five).some(n => nameKey(n) === nameKey(x.name))))
    .forEach(x => { (ann[x.version] = ann[x.version] || []).push(x.name); });
  Object.keys(ann).sort((a, b) => verN(a) - verN(b)).forEach(v => items.push({ names: uniqNames(ann[v]), ver: v, when: "New 5" + STAR, sub: "dates not out yet" }));
  // characters teased for later versions, before any notice: grouped by version, with the version's start date when known
  const LK = (DATA && DATA.leaks) || {}, seen = new Set(items.flatMap(x => x.names).map(nameKey)), lv = {};
  arr(LK.chars).filter(x => x && x.name && verN(x.ver) > maxV && !seen.has(nameKey(x.name)) && !ICONS[x.name])
    .forEach(x => { (lv[x.ver] = lv[x.ver] || []).push(x); });
  Object.keys(lv).sort((a, b) => verN(a) - verN(b)).forEach(v => {
    const st = (LK.rel || {})[v], d = st ? Math.ceil((srvToMs(st + " 00:00") - Date.now()) / 864e5) : null;
    lv[v].forEach(x => { if (x.img) leakPic[x.name] = x.img; });
    items.push({ names: lv[v].map(x => x.name), ver: v, teased: 1, when: st ? "Starts " + fmtSrv(st + " 00:00").replace(/, .*/, "") : "Later", sub: st ? (d > 0 ? "in " + d + " day" + (d === 1 ? "" : "s") : "today") : "dates not out yet" });
  });
  if (!items.length) return `<div class="hn-none">Not announced yet${C.endB ? DOT + "these banners end " + esc(fmtSrv(C.endB)) : ""}</div>`;
  return `<div class="hn-list">${items.map(x => { const t = x.teased ? "button" : "div"; return `<${t} class="hn-up${x.teased ? " tz" : ""}"${x.teased ? ` type="button" data-up="${esc(x.ver)}"` : ""}><span class="hn-pics">${x.names.slice(0, 3).map(pic).join("")}</span>
    <span class="hn-mid"><b>${esc(x.names.join(", "))}</b><span>${x.ver ? "Version " + esc(x.ver) : ""}${x.teased ? DOT + "teased" : ""}</span></span>
    <span class="hn-when"><b>${esc(x.when)}</b><span>${esc(x.sub)}</span></span>${x.teased ? `<span class="td-go">${hmSvg(HM_P.go, 16)}</span>` : ""}</${t}>`; }).join("")}</div>`;
}
const hmEcho = { key: "", v: null };
function homeEchoes() {
  const key = JSON.stringify([BUILDS, BAG, !!(G8() && G8().chars)]);
  if (hmEcho.key === key && hmEcho.v) return hmEcho.v;
  const v = { moves: [], all: [] };
  v.moves = bagInfo().moves;
  try { v.all = rareEchoes(); } catch (e) { }
  hmEcho.key = key; hmEcho.v = v; return v;
}
// ---------- what to pull next: each banner's 5-star scored for your account: the teams it completes or improves, its place
// on the tier list, the copies you have, a weapon your resonators are missing
const STD_W = () => { const W = (DATA && DATA.wstats) || {}, T = weaponTable(); return Object.keys(W).filter(n => W[n] && !W[n].r && (T[nameKey(n)] || {}).q === 5); };
// a resonator's element, and their Resonance Chain node i (0-5) as [name, effect], when the game data has it
const elOf = n => { const k = nameKey(n), K = KITS[n] || KITS[Object.keys(KITS).find(x => nameKey(x) === k)]; return (K || [])[0] || ""; };   // team lists may drop punctuation (Yangyang Xuanling)
const chainNode = (n, i) => { const C = ((DATA && DATA.chains) || {})[nameKey(n)]; return Array.isArray(C) && C[i] ? C[i].map(x => String(x).replace(/\s+/g, " ").trim()) : null; };
// what a chain node does, roughly: [kind, element, %]. team-el: an element's DMG Bonus for the whole team; team: a buff for
// the whole team; heal; energy; self: more damage for them
function chainKind(t) {
  t = String(t || "");
  const el = t.match(/(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG Bonus[^.]*?(all team members|all Resonators|the team|nearby Resonators|team members)/i)
    || t.match(/(all team members|all Resonators|the team|team members)[^.]*?(Glacio|Fusion|Electro|Aero|Spectro|Havoc) DMG/i);
  const pc = (t.match(/by (\d+(?:\.\d+)?%)/) || [])[1] || "";
  if (el) return ["team-el", /^(Glacio|Fusion|Electro|Aero|Spectro|Havoc)$/i.test(el[1]) ? el[1] : el[2], pc];
  if (/(all team members|all Resonators in the team|the whole team|team members'|nearby Resonators)[^.]*(ATK|DMG|Crit)/i.test(t)) return ["team", "", pc];
  if (/Heal|recover|Shield/i.test(t) && !/DMG|Crit/i.test(t)) return ["heal", "", pc];
  if (/Energy|Concerto|Cooldown/i.test(t) && !/DMG|Crit|ATK/i.test(t)) return ["energy", "", pc];
  if (/DMG|Crit|ATK|Multiplier|damage/i.test(t)) return ["self", "", pc];
  return ["other", "", pc];
}
// the guide's rating of Resonance Chain node i (0-5): [stars 1-5, label, why], or null
const chainRate = (n, i) => { const c = g8Char(n), q = c && arr(c.seq).find(x => +x[0] === i + 1); return q ? [+q[1], q[2], q[3]] : null; };
const RATE_W = { 5: 1.2, 4: 1, 3: .6, 2: .3, 1: .15 };
// Simulated damage at each Resonance Chain level, S0 to S6: one target, their own rotation, with two teammates' buffs.
// A fixed copy of version 3.8's numbers: it doesn't update by itself. key -> [rotation seconds, [DPS S0..S6], teammates]
const DPS_SIM_V = "3.8";
const DPS_SIM = {
  aalto: [5.5, [12903,12903,13763,16944,17730,18342,19612], ""],
  aemeath: [10.96, [146568,156675,191124,247491,261606,261606,465426], "Lynae+Mornye"],
  augusta: [12.51, [117278,137202,171642,202030,212882,212882,289208], "Iuno+The Shorekeeper"],
  brant: [7.67, [78893,91385,123328,151452,151452,157401,196223], "Lupa+Jingran"],
  calcharo: [13.4, [29219,29219,29311,31974,34451,34805,37994], ""],
  camellya: [15.5, [74249,81786,100572,112935,118199,126877,161059], "Lynae+Mornye"],
  cantarella: [7.06, [40355,47727,63137,74367,74367,75041,92336], "Phrolova+Qiuyuan"],
  carlotta: [13.3, [90807,100246,121103,152529,161685,167117,212136], "Lynae+Mornye"],
  cartethyia: [13.23, [107200,122853,161578,201993,213731,213731,263152], "Ciaccona+Chisa"],
  changli: [9.78, [68304,68498,80348,85102,91264,112413,141034], "Brant+Lupa"],
  chisa: [7.21, [31826,37678,50835,64347,64347,69410,89147], "Aemeath+Denia"],
  chixia: [8.83, [29162,30622,30622,31421,31421,34872,34872], ""],
  ciaccona: [4.5, [84287,94667,100525,102785,117711,123806,134816], "Cartethyia+Chisa"],
  danjin: [7.61, [16075,17697,19416,20157,20704,23349,25033], ""],
  denia: [5.63, [83102,88727,117285,168777,176688,180485,263568], "Aemeath+Chisa"],
  encore: [11.69, [31763,32960,34013,34013,36574,36919,39482], ""],
  galbrena: [12.2, [116333,125420,156697,188381,202250,205755,291763], "Lupa+Mornye"],
  hiyuki: [10.5, [162781,184523,221075,290851,306790,319535,423759], "Lucilla+Suisui"],
  hsin: [10.6, [215294,234405,276931,342552,362770,362770,579518], "Suoming+The Shorekeeper"],
  iuno: [13.36, [112013,126388,146978,174328,174328,184846,241705], "Lynae+Mornye"],
  jingran: [13.37, [167329,179776,241043,278255,293390,293390,470749], "Iuno+The Shorekeeper"],
  jinhsi: [10.2, [96558,111129,111129,128200,137615,158510,194439], "Hsin+The Shorekeeper"],
  jiyan: [12.17, [58922,58922,65466,80382,86054,100965,132430], "Iuno+Ciaccona"],
  lingyang: [12.7, [25234,25234,25234,26279,28345,29359,32339], ""],
  lucilla: [7.53, [91534,97324,114416,128958,129569,132141,196969], "Hiyuki+Suisui"],
  lucy: [11.83, [104445,110212,137101,186148,196251,196251,273857], "Rebecca+Mornye"],
  lumi: [12.41, [10762,10762,11100,11569,12231,12231,12552], ""],
  lupa: [7.18, [55225,64023,73910,95989,116146,120801,139400], "Aemeath+Mornye"],
  luukherssen: [12.4, [127869,145202,181097,225804,241357,247885,353878], "Denia+Mornye"],
  lynae: [6.84, [79761,85371,95476,114987,121451,131645,151415], "Aemeath+Mornye"],
  mortefi: [5.9, [29027,30541,30541,31647,41172,43657,47410], "Jingran+Lupa"],
  phoebe: [11.6, [93822,103808,121025,151499,168096,174802,187201], "Lynae"],
  phrolova: [9.78, [132778,143072,174702,231511,248237,248237,348688], "Lucilla+Qiuyuan"],
  qingxiao: [12.4, [169516,195156,225322,273146,290349,293229,395003], "Denia+Mornye"],
  qiuyuan: [6.35, [31079,35828,40431,49401,53577,58030,68121], "Sigrika+Ciaccona"],
  rebecca: [6.56, [71049,72521,83640,103998,113500,119662,151140], "Yangyang Xuanling+Suisui"],
  roccia: [6.65, [47605,49493,58178,68655,85055,89531,108901], "Phrolova+Cantarella"],
  roveraero: [5.96, [19408,19408,19408,21035,22130,22929,25269], ""],
  roverelectro: [7.69, [41311,41311,41311,44780,47029,49945,49945], "Hsin+Suisui"],
  roverhavoc: [11.3, [28228,28922,28922,28922,31534,32778,38428], ""],
  roverspectro: [5.56, [21732,23608,26016,26016,26016,27643,30546], ""],
  sanhua: [3.4, [32793,32793,32793,37014,40408,51666,56869], "Suoming+The Shorekeeper"],
  sigrika: [11.36, [153622,164589,213787,238022,255231,262283,418233], "Qiuyuan+Ciaccona"],
  suoming: [8.47, [68857,76501,86545,101775,109539,114020,140268], "Hsin+The Shorekeeper"],
  taoqi: [8.44, [7222,7222,7826,7826,7826,8376,8590], ""],
  xiangliyao: [13.3, [73383,84147,91457,100627,103916,131364,157151], "Lynae+Mornye"],
  yangyang: [5.03, [16094,16094,16094,16641,18003,21059,21495], ""],
  yangyangxuanling: [11.38, [198998,219891,254241,309507,328347,328347,545789], "Chisa+Suisui"],
  yinlin: [6.46, [58753,60759,63161,82369,87546,92183,103646], "The Shorekeeper"],
  yuanwu: [2.96, [26470,26470,26470,32779,32779,34827,38943], ""],
  zani: [12.64, [92760,112544,131727,144547,155455,159766,194597], "Phoebe+The Shorekeeper"],
  zhezhi: [7.02, [55428,60933,66871,76652,80999,101139,119679], "Carlotta+The Shorekeeper"]
};
const simDps = n => DPS_SIM[nameKey(n)] || null;
// how much more damage going from S a to S b does (0.295 = +29.5%), or null without numbers
const simGain = (n, a, b) => { const x = simDps(n); if (!x) return null; const p = x[1][Math.max(0, a)], q = x[1][b]; return p && q ? q / p - 1 : null; };
const gainTxt = g => (g >= 0 ? "+" : "") + (Math.abs(g) < .1 ? (g * 100).toFixed(1) : Math.round(g * 1000) / 10).toString().replace(/\.0$/, "") + "%";
const kDps = v => v >= 1e6 ? (v / 1e6).toFixed(2) + "M" : Math.round(v / 1e3) + "k";
function simTip(n, a, b) {
  const x = simDps(n); if (!x) return "";
  return `Simulated on one target: their own rotation (${x[0]}s), with ${x[2] ? x[2].replace(/\+/g, " and ") + " buffing them" : "no teammates"}.\n\nS${Math.max(0, a)}: ${kDps(x[1][Math.max(0, a)])} DPS\nS${b}: ${kDps(x[1][b])} DPS\n\nVersion ${DPS_SIM_V} numbers: they don't update by themselves. Compare the % between resonators, not the DPS: each one is simulated with different teammates.`;
}
// the soonest new limited resonators: an announced banner, the next version's notice, or what's been teased; { names, at }
function nextNewRes() {
  const o = (DATA && DATA.official) || {}, all = arr(o.banners), now = srvNow().slice(0, 16), maxV = Math.max(0, ...all.map(b => verN(b.version)));
  const ban = all.filter(b => String(b.start).slice(0, 16) > now && b.item === "resonator" && b.kind === "featured").sort((a, b) => String(a.start).localeCompare(String(b.start)));
  if (ban.length) return { names: uniqNames(arr(ban[0].five)), at: ban[0].start };
  const up = arr(o.upcoming).filter(x => x && x.name && verN(x.version) > maxV);
  if (up.length) return { names: uniqNames(up.map(x => x.name)), at: "" };
  const LK = (DATA && DATA.leaks) || {}, lk = arr(LK.chars).filter(x => x && x.name && verN(x.ver) > maxV && !ICONS[x.name]);
  if (!lk.length) return null;
  const v = lk.map(x => x.ver).sort((a, b) => verN(a) - verN(b))[0], st = (LK.rel || {})[v];
  return { names: lk.filter(x => x.ver === v).map(x => x.name), at: st ? st + " 00:00" : "" };
}
// how much an upgrade for this role moves your damage: a main DPS fully, a sub-DPS about 3/4, a support about half
const ROLE_W = r => /sub/i.test(r) ? .75 : /support|heal/i.test(r) ? .5 : /dps/i.test(r) ? 1 : .8;
// worked out again only when what it reads changes (it checks every limited resonator you are missing for reruns)
let _paMemo = null;
function pullAdvice() {
  const key = JSON.stringify([ownedRes().size, collItems().map(x => x.name + ":" + x.count), Object.keys(BUILDS).map(k => k + ":" + (BUILDS[k].wpn || "")), plan.tides, plan.tidesW, inv.lt, srvNow().slice(0, 13), !!(G8() && G8().chars), DATA && DATA.official && arr(DATA.official.banners).length]);
  if (_paMemo && _paMemo.key === key) return _paMemo.v;
  const v = pullAdvice0(); _paMemo = { key, v }; return v;
}
function pullAdvice0() {
  const g = G8(); if (!g || !g.chars) return null;
  const own = ownedRes(), teams = allTeams(), fit = o => teams.map(t => fitTeam(t, o)), T0 = fit(own);
  const ready0 = uniqTeams(T0.filter(t => !t.miss.length).sort((a, b) => a.subs - b.subs)), readyK = new Set(ready0.map(lineupKey));
  const items = collItems(), copies = n => { const it = items.find(x => !x.weapon && nameKey(x.name) === nameKey(n)); return it ? it.count : 0; };
  const inTeams = k => carriesWith(ready0, k).length;   // how many main DPS's teams they're in
  const res = name => {
    const k = nameKey(name), tier = g8Tier(name), tv = TIER_V[tier] || .4, n = own.has(k) ? Math.max(1, copies(name)) : 0, why = [];
    let sc, doneC = [];
    if (!n) {
      const o2 = new Map(own); o2.set(k, { k, name, q: 5, count: 1 });
      const T1 = fit(o2), done = uniqTeams(T1.filter((t, i) => !t.miss.length && T0[i].miss.length).sort((a, b) => a.subs - b.subs), readyK), better = T1.filter((t, i) => !t.miss.length && !T0[i].miss.length && t.subs < T0[i].subs);
      doneC = uniqNames(done.flatMap(teamCarries)); const betterC = uniqNames(better.flatMap(teamCarries));
      if (done.length) why.push(`New teams for ${esc(nameList(doneC.map(c => nameKey(c) === k ? "themselves" : c)))}: ${done.slice(0, 2).map(t => esc(teamLabel(t))).join(", ")}${done.length > 2 ? "&hellip;" : ""}`);
      if (better.length) why.push(`Takes over from a stand-in in ${esc(nameList(betterC))}'s team${betterC.length === 1 ? "" : "s"}`);
      if (!done.length && !better.length) why.push("Not in any recommended team you're close to making");
      sc = tv * (0.45 + 0.3 * Math.min(doneC.length, 6) + 0.12 * Math.min(betterC.length, 6)) * (.75 + .25 * ROLE_W(g8Role(name)));
    } else {
      const S = n - 1, C = carriesWith(ready0, k), used = C.length, withC = nameList(C.map(c => nameKey(c) === k ? "their own" : c + "'s"));
      if (S >= 6) return { name, k, sc: 0, why: ["You have their whole Resonance Chain (S6): nothing more to get"], have: S };
      const node = chainNode(name, S), role = g8Role(name), rate = chainRate(name, S);
      let helped = used, w = ROLE_W(role), what = used ? `a boost in ${esc(withC)} team${used === 1 ? "" : "s"}` : "but they're in none of the teams you can make";
      if (node) {
        const [kind, el, pc] = chainKind(node[1]), mine = ready0.filter(t => t.mem.some(m => nameKey(m.c) === k));
        if (kind === "team-el") {
          const H = uniqNames(mine.flatMap(t => t.mem.filter(m => nameKey(m.c) !== k && elOf(m.c) === el && !/support|heal/i.test(m.r || g8Role(m.c))).map(m => m.c)));
          helped = H.length; w = 1;
          what = `the team gets ${pc ? "+" + pc + " " : ""}${el} DMG Bonus: ${H.length ? `it helps ${esc(nameList(H))}, the ${el} damage dealer${H.length === 1 ? "" : "s"} they play with` : `but none of the damage dealers they play with are ${el}`}`;
        } else if (kind === "team") { w = 1; what = used ? `a buff for the whole team, in ${esc(withC)} team${used === 1 ? "" : "s"}` : "a buff for the whole team, but they're in none of the teams you can make"; }
        else if (kind === "self") what = `more damage for them${role ? " (" + esc(role) + ")" : ""}${used ? `, in ${esc(withC)} team${used === 1 ? "" : "s"}` : ", but they're in none of the teams you can make"}`;
        else if (kind === "heal") { w = .3; what = "more healing: nice to have, but no more damage"; }
        else if (kind === "energy") { w = .4; what = "more energy: smoother rotations, but little more damage"; }
        else { w = .5; what = "a small extra, not much more damage"; }
      }
      if (rate) w = RATE_W[rate[0]] * (node && chainKind(node[1])[0] === "team-el" && !helped ? .3 : 1);
      // simulated damage, for a damage dealer whose node isn't a team buff: +22% counts like a 4-star node
      const gain = /support|heal/i.test(role) ? null : simGain(name, S, S + 1), teamNode = node && /^team/.test(chainKind(node[1])[0]);
      if (gain != null && !teamNode) w = Math.max(.1, Math.min(1.4, gain / .22));
      const nm = node ? `<span class="pn-node" data-tip="${esc("S" + (S + 1) + " " + node[0] + ": " + node[1])}">S${S + 1} ${esc(node[0])}</span>` : `Resonance Chain node ${S + 1}`;
      if (gain != null && !teamNode) why.push(`Another copy unlocks ${nm}: <span class="pn-node" data-tip="${esc(simTip(name, S, S + 1))}">${gainTxt(gain).replace(/^[+]/, "")} more damage</span> for them`);
      else { why.push(`Another copy unlocks ${nm}, ${what}`);
        if (gain != null) why.push(`<span class="pn-node" data-tip="${esc(simTip(name, S, S + 1))}">${gainTxt(gain).replace(/^[+]/, "")} more damage</span> for them`); }
      if (rate) why.push(`<span class="pn-node" data-tip="${esc(rate[2])}">S${S + 1} is rated ${"&#9733;".repeat(rate[0])}${"&#9734;".repeat(5 - rate[0])} ${esc(rate[1])}</span>`);
      sc = tv * (0.2 + 0.14 * Math.min(helped, 4)) * (S === 0 ? 1 : .8) * w;
      return Object.assign({ name, k, sc, why, have: S, rate, gain: teamNode ? null : gain }, tier ? { why: why.concat([`${tier} on the tier list${role ? DOT + esc(role) : ""}`]) } : {});
    }
    if (tier) why.push(`${tier} on the tier list${g8Role(name) ? DOT + esc(g8Role(name)) : ""}`);
    return { name, k, sc, why, have: n ? n - 1 : -1, doneC };
  };
  const ownedW = items.filter(x => x.weapon && x.count > 0).map(x => nameKey(x.name));
  const wpn = name => {
    const k = nameKey(name), why = [], hits = [];
    [...own.values()].forEach(x => {
      const G = g8Build(x.name); if (!G) return;
      const rank = [ownWeapon(x.name), ...G.wpn].filter(Boolean).map(nameKey).filter((v, i, a) => a.indexOf(v) === i);
      const r = rank.indexOf(k); if (r < 0 || r > 3) return;
      if (ownedW.includes(k) && (nameKey((BUILDS[x.k] || {}).wpn || "") === k || wFree(k, x.name))) return;   // they have it already
      const ob = rank.findIndex(w => w !== k && (w === nameKey(ownWeapon(x.name)) || nameKey((BUILDS[x.k] || {}).wpn || "") === w ? ownedW.includes(w) : ownedW.includes(w) && wFree(w, x.name)));
      const busy = rank.slice(0, ob < 0 ? rank.length : ob).filter(w => w !== k && ownedW.includes(w) && !wFree(w, x.name)).map(w => [(weaponTable()[w] || {}).n || w, wUsers(w, x.name)[0]]);
      if (ob >= 0 && ob <= r) return;   // they already have one at least as good
      const role = g8Role(x.name);
      let v = (TIER_V[g8Tier(x.name)] || .4) * (ob < 0 ? 1 : Math.min(1, (ob - r) / 3)) * (r === 0 ? 1 : .75) * (1 + .1 * Math.min(inTeams(x.k), 3)) * ROLE_W(role);
      if (/support|heal/i.test(role) && ob >= 0 && ob <= 2) v = Math.min(v, .3);   // their top-3 weapon already does the job
      hits.push({ x, r, ob, role, busy, best: ob >= 0 ? rank[ob] : "", v });
    });
    hits.sort((a, b) => b.v - a.v);
    hits.slice(0, 2).forEach(h => { const bn = h.best ? (weaponTable()[h.best] || {}).n || h.best : "";
      why.push(`${h.r === 0 ? "The top pick" : "The #" + (h.r + 1) + " pick"} for ${esc(h.x.name)}${h.role ? " (" + esc(h.role) + ")" : ""}: ${bn ? `your best for them now is ${esc(bn)}, the #${h.ob + 1}` : "you own none of their recommended weapons"}${h.busy.length ? ` (${esc(h.busy[0][0])} is on ${esc(h.busy[0][1])})` : ""}`);
      if (/support|heal/i.test(h.role) && h.ob >= 0 && h.ob <= 2) why.push(`A support's weapon mostly adds a little to the team, and ${esc(bn)} already does the job`); });
    if (hits.length > 2) why.push(`Also good for ${hits.slice(2, 5).map(h => esc(h.x.name)).join(", ")}`);
    if (!hits.length) why.push("None of your resonators needs it: they already have a weapon at least as good, or don't use it");
    const have = ownedW.includes(k); if (have) why.push("You already own it: another copy only raises its Rank");
    return { name, k, sc: hits.reduce((a, h, i) => a + h.v * (i ? .35 : 1), 0) * (have ? .3 : 1), why, who: uniqNames(hits.map(h => h.x.name)) };
  };
  const live = t => uniqNames(liveBanners(t).flatMap(b => arr(b.five)));
  const now = srvNow().slice(0, 16), up = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > now && b.item === "resonator" && b.kind === "featured");
  const out = [], p1 = pools.find(p => p.type === FEATURED_RES);
  const upW = arr(DATA && DATA.official && DATA.official.banners).filter(b => String(b.start).slice(0, 16) > now && b.item === "weapon" && b.kind === "featured");
  const soonAll = [...uniqNames(up.flatMap(b => arr(b.five))).map(res), ...uniqNames(upW.flatMap(b => arr(b.five))).map(wpn)].sort((a, b) => b.sc - a.sc);
  const day = at => at ? " (from " + fmtSrv(at).replace(/, .*/, "") + ")" : "";
  const saveFor = x => { const soon = soonAll[0];
    if (soon && soon.sc > x.sc * 1.3 && soon.sc > .3) { const b = [...up, ...upW].find(y => arr(y.five).includes(soon.name)); x.save = { text: `${esc(soon.name)}${day(b && b.start)}: they'd do more for your teams`, names: [soon.name], at: b && b.start, sub: "they'd do more for your teams" }; } };
  // what's worth more than a weak pull now: the next new resonator, or a rerun of a limited one you're missing
  const LIMITED = Object.keys(KITS).filter(n => !STANDARD_5.includes(n) && !/^Rover/.test(n) && !own.has(nameKey(n)) && g8Char(n));
  const rerun = LIMITED.map(res).filter(r => r.doneC.length).sort((a, b) => b.sc - a.sc)[0];
  const saveText = W => { const nn = nextNewRes(), parts = [];
    if (nn) parts.push(`the new ${esc(nameList(nn.names))}${day(nn.at)}${W ? ", and their signature weapon" : ""}`);
    if (!W && rerun) parts.push(`a rerun of ${esc(rerun.name)}, who'd make new teams for ${esc(nameList(rerun.doneC.map(c => nameKey(c) === rerun.k ? "themselves" : c)))}`);
    return parts.length ? parts.join(", or ") : "a banner that does more for your teams"; };
  const rerunWhy = r => "new teams for " + nameList(r.doneC.map(c => nameKey(c) === r.k ? "themselves" : c));
  const saveInfo = W => { const nn = nextNewRes(), o = { text: saveText(W), W };
    if (nn) Object.assign(o, { names: nn.names, at: nn.at, isNew: 1, rerun: !W && rerun ? { name: rerun.name, why: rerunWhy(rerun) } : null });
    else if (!W && rerun) Object.assign(o, { names: [rerun.name], sub: "when they're back: " + rerunWhy(rerun) });
    return o; };
  const R = live(FEATURED_RES).map(res).sort((a, b) => b.sc - a.sc);
  if (R.length) {
    const best = R[0];
    if (p1 && p1.guaranteed) best.why.unshift(`Your next 5${STAR} on this banner is guaranteed to be the featured one`);
    saveFor(best);
    // a copy whose next node the guide rates 2 stars or less, or anything that does little for you: save instead
    const lowGain = best.have >= 0 && best.gain != null && best.gain < .1, lowRate = best.have >= 0 && best.rate && best.rate[0] <= 2 && best.gain == null;
    if (!best.save && (lowGain || lowRate || best.sc < .45))
      best.save = Object.assign(saveInfo(false), { why: lowGain ? `S${best.have + 1} only does ${gainTxt(best.gain).replace(/^[+]/, "")} more damage` : lowRate ? `S${best.have + 1} is only rated ${best.rate[0]}/5` : "" });
    out.push(Object.assign(best, { ban: "Featured Resonator Convene", tide: "Radiant Tides", also: R.slice(1) }));
  }
  const Wl = live(2).map(wpn).sort((a, b) => b.sc - a.sc);
  if (Wl.length) { saveFor(Wl[0]); if (!Wl[0].save && Wl[0].sc < .45) Wl[0].save = saveInfo(true); out.push(Object.assign(Wl[0], { ban: "Featured Weapon Convene", tide: "Forging Tides", W: true, also: Wl.slice(1) })); }
  // one Astrite budget: the featured banners compete, so only the one that does more for you says pull
  const fe = out.filter(x => !x.std && !x.save).sort((a, b) => b.sc - a.sc);
  if (fe.length === 2 && PULL_V(fe[1].sc)[1] <= "v2") { fe[1].pick = ["Second choice", "v4"]; fe[1].why.unshift(`${esc(fe[0].name)} does more for you with the same Astrites`); }
  // Forging Tides are as hard to get as Astrites: when this weapon isn't worth it, keep them for one that is
  const fw = out.find(x => x.ban === "Featured Weapon Convene"), ftN = Math.max(0, Math.floor(num(plan.tidesW) || 0));
  if (fw && ftN && !fw.save && (fw.pick || PULL_V(fw.sc)[1] !== "v1" && PULL_V(fw.sc)[1] !== "v2"))
    fw.why.push(`Keep your ${fmt(ftN)} Forging Tide${ftN === 1 ? "" : "s"} for a weapon that matters more, like the signature weapon of the next resonator you pull`);
  // standard: you can't aim, so it's worth what its 5-stars are worth to you on average
  const SR = STANDARD_5.map(res).sort((a, b) => b.sc - a.sc);
  if (SR.length) out.push(Object.assign({}, SR[0], { ban: "Standard Resonator Convene", tide: "Lustrous Tides", sc: SR.reduce((a, r) => a + r.sc, 0) / SR.length, std: true, also: SR.slice(1) }));
  const SW = STD_W().map(wpn).sort((a, b) => b.sc - a.sc);
  if (SW.length) out.push(Object.assign({}, SW[0], { ban: "Standard Weapon Convene", tide: "Lustrous Tides", W: true, sc: SW.reduce((a, r) => a + r.sc, 0) / SW.length, std: true, n: SW.length, also: SW.slice(1) }));
  // Lustrous Tides only go to the standard banners: the one worth more to you gets them
  const st = out.filter(x => x.std).sort((a, b) => b.sc - a.sc);
  st.forEach((x, i) => { x.pick = i === 0 ? ["Your goal", "v1"] : ["Second choice", "v4"]; });
  if (SR.length) out.find(x => x.ban === "Standard Resonator Convene").n = SR.length;
  return out;
}
// the standard banners can't be aimed: how glad you'd be to get each 5-star there
const STD_V = sc => sc >= .45 ? ["Great to get", "v1"] : sc >= .2 ? ["Useful", "v2"] : sc > .05 ? ["A little", "v3"] : ["Not needed", "v4"];
const PULL_V = sc => sc >= .85 ? ["Great pull", "v1"] : sc >= .45 ? ["Good pull", "v2"] : sc >= .2 ? ["Optional", "v3"] : ["Skip", "v4"];
function homePull() {
  let A = null; try { A = pullAdvice(); } catch (e) { }
  const help = "Where your pulls do the most for your account right now, banner by banner. A resonator scores for the main DPS whose teams it completes or improves (taking over from a stand-in; variations of one main DPS's team count once), its place on the tier list, and, if you have them, what their next Resonance Chain node does (hover its name): a buff for one element only counts in your teams with a damage dealer of that element, and healing or energy counts for little. A weapon scores when it's a top pick in the build guide of a resonator you own whose best weapon you have is lower down.\n\nWeapons and copies count most for a main DPS, about 3/4 for a sub-DPS and about half for a support, whose top-3 weapon usually already does the job. The featured resonator and weapon banners are paid for with the same Astrites, so only the one that does more for you says pull; the other says Second choice. Forging Tides are treated the same way: when a weapon isn't worth it, keep them for one that is.\n\nAnother copy of a damage dealer is judged by how much more damage it does in a simulation of their rotation on one target (version 3.8 numbers, fixed). Other copies go by the build guide's rating of the node (hover it for why). When what's on isn't worth it (under +10% damage, a node rated 2 stars or less, or little use to your teams), it says Save, and what for: the next new resonator, or a rerun of a limited one you're missing that would make new teams.";
  const head = `<div class="panel-head"><h2 class="hq">What to pull next${qi(help)}</h2><a class="lnk" href="#planner">Planner &rsaquo;</a></div>`;
  if (!A) return head + `<p class="note" style="margin:0">Build guides haven't been loaded yet. Run the tracker once while online to fetch them.</p>`;
  if (!A.length) return head + `<p class="note" style="margin:0">No banner info yet: it shows up once the tracker has run while online.</p>`;
  const pic = n => { const s = ICONS[n] || resPic(n); return s ? `<img src="${esc(s)}" alt="">` : ""; };
  // someone not out yet has a picture from the teasers
  const upPic = n => { const s = ICONS[n] || resPic(n) || (arr(DATA && DATA.leaks && DATA.leaks.chars).find(y => y && nameKey(y.name) === nameKey(n)) || {}).img; return s ? `<img src="${esc(s)}" alt="">` : ""; };
  const alsoSub = (x, a) => x.W ? (a.who && a.who.length ? "for " + nameList(a.who) : "none of yours need it") : a.have >= 6 ? "you have S6" : a.have >= 0 ? "you have S" + a.have : "not yours yet";
  const alsoRow = x => (x.also || []).length ? `<div class="pn-also"><div class="pn-also-h">${x.std ? "Also in it" : "Also on now"}</div>${x.also.slice(0, 4).map(a => { const [v, c] = x.std ? STD_V(a.sc) : PULL_V(a.sc);
    return `<div class="pn-ar"><span class="pn-pic xs${x.W ? " w" : ""}">${pic(a.name)}</span><span class="pn-an"><b>${esc(a.name)}</b><small>${esc(alsoSub(x, a))}</small></span><span class="pn-v sm ${c}" data-tip="${esc(a.why.map(w => w.replace(/<[^>]+>/g, "")).join("\n").replace(/&#39;/g, "'").replace(/&amp;/g, "&"))}">${v}</span></div>`; }).join("")}</div>` : "";
  // a Save: who to save for first, then what's on now and why it isn't worth it
  const saveCard = x => { const sv = x.save, tN = Math.max(0, Math.floor(num(x.W ? plan.tidesW : plan.tides) || 0)), one = sv.names.length === 1;
    const when = sv.at ? "from " + fmtSrv(sv.at).replace(/, .*/, "") : "";
    const sub = sv.W ? `${one ? "their signature weapon" : "their signature weapons"}${when ? ", " + when : ""}` : sv.isNew ? `new${when ? ", " + when : ""}` : esc(sv.sub || "") + (when ? DOT + when : "");
    return `<div class="pn-card save">
      <div class="pn-ban"><span>${x.ban}</span><small>${x.tide}</small></div>
      <div class="pn-top"><span class="pn-pics">${sv.names.slice(0, 3).map(n => `<span class="pn-pic">${upPic(n)}</span>`).join("")}</span><span class="pn-nm"><small class="pn-pre">Save for</small><b>${esc(nameList(sv.names))}</b><small>${sub}</small></span><span class="pn-v v3">Save</span></div>
      ${sv.rerun ? `<div class="pn-or"><span class="pn-pic xs">${upPic(sv.rerun.name)}</span><span>Or a rerun of <b>${esc(sv.rerun.name)}</b>: ${esc(sv.rerun.why)}</span></div>` : ""}
      ${tN ? `<div class="pn-keep">Keep your ${fmt(tN)} ${x.W ? "Forging" : "Radiant"} Tide${tN === 1 ? "" : "s"} for ${one ? "it" : "them"} too</div>` : ""}
      <div class="pn-now"><div class="pn-now-h"><span class="pn-pic xs${x.W ? " w" : ""}">${pic(x.name)}</span><span><b>${esc(x.name)}</b> is on now${x.W ? "" : x.have >= 0 ? DOT + "you have S" + x.have : ""}</span></div>
        <ul class="pn-why">${[sv.why, ...x.why].filter(Boolean).slice(0, 3).map(w => `<li>${w}</li>`).join("")}</ul></div>
      ${alsoRow(x)}</div>`; };
  const card = x => { if (x.save && x.save.names && x.save.names.length) return saveCard(x);
    const [v, c] = x.save ? ["Save", "v3"] : x.pick || PULL_V(x.sc);
    return `<div class="pn-card">
      <div class="pn-ban"><span>${x.ban}</span><small>${x.tide}</small></div>
      <div class="pn-top"><span class="pn-pic${x.W ? " w" : ""}">${pic(x.name)}</span><span class="pn-nm"><b>${esc(x.name)}</b><small>${x.std ? `the best of its ${x.n} for you` : x.W ? "5" + STAR + " weapon" : x.have >= 0 ? "you have S" + x.have : "you don't have them yet"}</small></span><span class="pn-v ${c}">${v}</span></div>
      <ul class="pn-why">${x.save ? `<li><b>Save for ${x.save.text}</b>${x.save.why ? ": " + x.save.why : ""}${x.W && num(plan.tidesW) > 0 ? `. That goes for your ${fmt(Math.floor(num(plan.tidesW)))} Forging Tides too` : !x.W && num(plan.tides) > 0 ? `. That goes for your ${fmt(Math.floor(num(plan.tides)))} Radiant Tides too` : ""}</li>` : ""}${x.why.slice(0, 3).map(w => `<li>${w}</li>`).join("")}</ul>
      ${alsoRow(x)}</div>`; };
  const FE = A.filter(x => !x.std), ST = A.filter(x => x.std), lt = Math.max(0, Math.floor(num(inv.lt) || 0));
  const stHelp = "Nobody spends Astrites on the standard banners: they run on Lustrous Tides, which come from the store each version, events and Coral. They work on both standard banners, so this is where yours should go.\n\nThe standard banners can't be aimed, so each card shows the 5-star there you'd be happiest to get, and the two are compared by the average over all their 5-stars: the one worth more to you is your goal.";
  return head + `<div class="pn-secs">` + (FE.length ? `<div class="pn-sec"><h3 class="pn-h">Featured banners<small>Astrites, Radiant and Forging Tides</small></h3><div class="pn-grid">${FE.map(card).join("")}</div></div>` : "")
    + (ST.length ? `<div class="pn-sec"><h3 class="pn-h hq">Standard banners${qi(stHelp)}<small>${lt ? `your ${fmt(lt)} Lustrous Tide${lt === 1 ? "" : "s"}` : "Lustrous Tides only"}</small></h3><div class="pn-grid">${ST.map(card).join("")}</div></div>` : "") + `</div>`;
}
// "12h", "1d 4h", "under an hour"
const hmLeft = ms => { const h = Math.floor(ms / 36e5); return h >= 24 ? Math.floor(h / 24) + "d " + (h % 24) + "h" : h ? h + "h" : "under an hour"; };
function homeTodo(C, F) {
  const T = [], add = (w, ic, t, s, href) => T.push({ w, ic, t, s, href });
  const icon = k => `<span class="td-ic">${hmSvg(HM_P[k])}</span>`;
  const face = n => `<span class="td-ic pic">${resPic(n) ? `<img src="${esc(resPic(n))}" alt="">` : ""}</span>`;
  if (DATA && !pools.length) add(120, icon("pulls"), "Get your pulls", "Open Convene, then History in game, and run the tracker", "#tracker");
  const codes = rcList().filter(x => !rcUsed.has(x.c));
  if (codes.length) {
    const a = codes.reduce((s, x) => s + x.ast, 0);
    add(100, icon("code"), codes.length === 1 ? "Redeem a code" : "Redeem " + codes.length + " codes", codes.slice(0, 3).map(x => esc(x.c)).join(", ") + (a ? DOT + "+" + fmt(a) + " Astrites" : ""), "#planner/codes");
  }
  if (plan.subEnd && !plan.renew && C.subLeft > 0 && C.subLeft <= 3) add(90, icon("moon"), "Your Lunite Subscription runs out", C.subLeft + " day" + (C.subLeft === 1 ? "" : "s") + " left", "#collection/inv");
  const ob = plan.b === 2 ? 2 : 1, osc = invOsc() || 0, left = Math.max(0, 7 - (plan.oscB[ob] || 0)), k = Math.min(left, Math.floor(osc / 70));
  if (k > 0) add(80, icon("coral"), `Buy ${k} ${ob === 2 ? "Forging" : "Radiant"} Tide${k === 1 ? "" : "s"} with Oscillated Coral`, `You have ${fmt(osc)}${DOT}${left} left in the shop this version`, "#collection/inv");
  const now = Date.now();
  egList(now).forEach((g, i) => {
    if (!g.at || g.verb === "Opens") return;
    const ms = g.at - now; if (ms <= 0 || ms > 2 * 864e5) return;
    add(95 - i, `<span class="td-ic">${hmSvg(EG_ICO[i])}</span>`, `${esc(g.n)} ${g.verb === "Ends" ? "ends" : "resets"} in ${hmLeft(ms)}`, `${esc(g.sub)}${DOT}clear it before then for this cycle's rewards`, "#teams");
  });
  const dup = BAG.map((q, n) => n).filter(n => bagDups(n).length);
  if (dup.length) {
    const n = dup[0], D = bagDups(n)[0], k = new Set(dup.map(j => echoSig(BAG[j]))).size;
    add(75, icon("bag"), k === 1 ? "Check a possible duplicate in your Bag" : `Check ${k} possible duplicates in your Bag`,
      `${esc(BAG[n].echo)} (echo ${n + 1}) is the same as ${D.bag != null ? "echo " + (D.bag + 1) + " in your Bag" : "the one " + esc(D.who) + " is wearing"}`, "#echoes/bag/" + n);
  }
  const EH = homeEchoes(), usedB = new Set(), usedK = new Set();
  EH.moves.filter(m => { const k = m.s[0].X.key; if (usedB.has(m.bag) || usedK.has(k)) return false; usedB.add(m.bag); usedK.add(k); return true; }).slice(0, 2).forEach((m, j) => {
    const x = m.s[0], give = x.give && x.give.echo ? esc(x.give.echo) : "";
    add(66 - j, face(x.X.I.name), `Equip ${esc(x.get.echo || "an echo")} from your Bag on ${esc(x.X.I.name)}`,
      `${x.g0 ? x.g0[0] : "Empty slot"} to ${x.g1 ? x.g1[0] : "graded"}${give ? DOT + "in place of " + give : ""}`, "#echoes/find/" + encodeURIComponent(sfMoveId(m)));
  });
  const DIS = bagInfo().dis;
  if (DIS.size) add(45, icon("bag"), DIS.size === 1 ? "Discard an echo from your Bag" : `Discard ${DIS.size} echoes from your Bag`, `Not an upgrade for anyone${DOT}use ${DIS.size === 1 ? "it" : "them"} as EXP material for other echoes`, "#echoes/bag/" + Math.min(...DIS.keys()));
  const undone = BAG.map((q, n) => n).filter(n => { const q = BAG[n]; return !(q.echo && q.set && q.subs.slice(0, subCap(q)).every(x => x.k && x.v !== "" && x.v != null)); });
  if (undone.length) add(50, icon("bag"), undone.length === 1 ? "Finish an echo in your Bag" : `Finish ${undone.length} echoes in your Bag`, "Still missing their echo, set or substats", "#echoes/bag/" + undone[0]);
  const nInv = pullsSince(inv.at);
  if (nInv >= 10) add(70, icon("pulls"), "Update your Inventory", `${nInv} pulls since you last updated your Astrites and Tides`, "#collection/inv");
  if (F.length && !F[0].Q) {
    const f = F[0], why = [f.tier ? f.tier + " on the tier list" : "", f.limited ? "limited 5" + STAR : "", f.others.length ? "with " + esc(nameList(f.others)) : ""].filter(Boolean).join(DOT);
    add(70, face(f.name), "Build next: " + esc(f.name), "Fill in their build card for tips" + (why ? DOT + why : ""), "#build/" + esc(f.x.k));
  }
  let n = 0;
  F.filter(f => f.Q).slice(0, 6).forEach((f, i) => {   // the built ones the Teams page ranks highest
    if (n >= 5) return;
    const Q = f.Q, b = BUILDS[f.x.k] || {}, nm = esc(f.name), fixes = [];
    if (Q.wBest) fixes.push([`Equip ${esc(Q.wBest.n)} on ${nm}`, `You own it${DOT}${wSwitchWhy(Q)}`]);
    if (Q.filled < 5) fixes.push([`Fill ${nm}'s empty echo slots`, `${5 - Q.filled} of 5 empty`]);
    else if (Q.worst && Q.worst.score < gradeCut("Good") - 1e-9) fixes.push([`Replace ${nm}'s weakest echo`, `${esc(Q.worst.e.echo || "Slot " + (Q.worst.i + 1))} is graded ${gradeOf(Q.worst.score)[0]}`]);
    const lk = (b.locked || []).length;
    if (lk) fixes.push([`Unlock ${lk} skill tree node${lk === 1 ? "" : "s"} on ${nm}`, "Stats they're still missing"]);
    if (Q.skill < 9) fixes.push([`Level up ${nm}'s skills`, `Average Lv ${Q.skill.toFixed(1)} of 10`]);
    fixes.slice(0, 2).forEach(([t, s]) => { if (n < 5) { add(60 - i, face(f.name), t, s, "#build/" + esc(f.x.k)); n++; } });
  });
  T.sort((a, b) => b.w - a.w);
  const show = home.allTodo ? T : T.slice(0, 6);
  const help = "Things worth doing now, most useful first. Each one clears by itself once it's done: mark codes as used, update your Oscillated Coral in the Planner, or change the build card."
    + "\n\nBuild tips cover the resonators the Teams page says to focus on: an echo below Good is worth replacing. Bag tips show an echo in your Bag that would do better on a build (the Swap Finder has them all), Bag echoes still to fill in or added twice, and ones with nowhere to go (EXP material in the game). Endgame modes show up two days before they reset.";
  return `<div class="panel-head"><h2 class="hq">To do${qi(help)}</h2>${T.length > 6 ? `<button class="btn-sm" type="button" data-hm-all>${home.allTodo ? "Show fewer" : "Show all " + T.length}</button>` : ""}</div>
    ${T.length ? `<div class="td-list">${show.map(x => `<a class="td" href="${x.href}">${x.ic}<span class="td-b"><span class="td-t">${x.t}</span><span class="td-s">${x.s}</span></span><span class="td-go">${hmSvg(HM_P.go, 16)}</span></a>`).join("")}</div>`
      : `<div class="td-done">${TICK_SVG}All caught up</div>`}`;
}
function homeAcct(F) {
  const all = pools.reduce((a, p) => a + p.total, 0);
  const fives = pk(pools.filter(p => !PITY_CAP[p.type]).flatMap(p => p.fives));   // beginner banners have their own pity
  const avg = fives.length ? fives.reduce((a, f) => a + f.pity, 0) / fives.length : null, diff = avg == null ? 0 : AVG5 - avg;
  const luck = avg == null ? "No 5" + STAR + " yet" : diff >= .5 ? diff.toFixed(1) + " pulls luckier than average" : diff <= -.5 ? (-diff).toFixed(1) + " pulls unluckier than average" : "Right on average";
  const lc = avg == null ? "" : diff >= .5 ? "t-good" : diff <= -.5 ? "t-bad" : "";
  const f1 = pools.find(p => p.type === FEATURED_RES), n50 = f1 ? f1.won + f1.lost : 0;
  const items = collItems(), res = items.filter(x => !x.weapon && x.count > 0).length, resAll = items.filter(x => !x.weapon).length;
  const built = F.filter(f => f.Q).length;
  const last = allRows.filter(r => r.q === 5).slice(0, 12);
  const EA = homeEchoes().all, gT = {}; EA.forEach(x => { if (x.g) gT[x.g[0]] = (gT[x.g[0]] || 0) + 1; });
  const eTop = ECHO_GRADES.filter(t => gT[t[1]]).slice(0, 3).map(t => `<b class="hm-g${t[1] === "Divine" ? " dv" : ""}" style="--g:${t[2]}">${gT[t[1]]} ${t[1]}</b>`).join(DOT);
  return `<div class="panel-head"><h2>Your account</h2><a class="lnk" href="#tracker">Pull Tracker &rsaquo;</a></div>
    <div class="tiles hm-tiles">
      <div class="tile"><span class="l">Total pulls</span><span class="v">${fmt(all)}</span><span class="s">${fmt(allAst())} Astrites</span></div>
      <div class="tile"><span class="l hq">5${STAR} average pity${qi("Across every banner except the beginner ones. With the community-estimated odds, a 5-star takes about " + AVG5.toFixed(1) + " pulls on average.")}</span><span class="v">${avg == null ? "-" : avg.toFixed(1)}</span><span class="s ${lc}">${luck}</span></div>
      <div class="tile"><span class="l">50/50s won</span><span class="v">${n50 ? Math.round(f1.won / n50 * 100) + "%" : "-"}</span><span class="s">${n50 ? f1.won + " won" + DOT + f1.lost + " lost" : "None yet"}</span></div>
      <div class="tile"><span class="l">Resonators owned</span><span class="v">${res} of ${resAll}</span><span class="s">${built} with a build card</span></div>
      <a class="tile hm-tl" href="#echoes/rare" title="Open Best Echoes"><span class="l">Echoes on your builds</span><span class="v">${fmt(EA.length)}</span><span class="s">${eTop || "None with substats yet"}</span></a>
    </div>
    ${last.length ? `<h3 class="hm-sec">Latest 5${STAR}s</h3><div class="hm-last">${last.map(r => `<div class="hm-l">${avatar(r.n, 5, { pity: r.pity, spark: r.status === "won",
      title: `${r.n}\n${r.t}\n${pityLbl(r)}${r.status === "lost" ? DOT + "lost 50/50" : r.status === "won" ? DOT + "won 50/50" : r.status === "guar" ? DOT + "guaranteed" : ""}` })}<span>${esc(fmtDay(r.t))}</span></div>`).join("")}</div>` : ""}`;
}
// first visit: how to get going; steps tick themselves off, and the card can be hidden
function homeWelcome() {
  if (store.get("wuwa._welcome")) return "";
  const me = profCur(), TS = window.THEME_SW, th = document.documentElement.dataset.theme || "discord";
  const step = (done, n, t, tip, body) => `<div class="hm-step${done ? " done" : ""}"><span class="hm-n">${done ? TICK_SVG : n}</span><b class="hq">${t}${tip ? qi(tip) : ""}</b>${body}</div>`;
  const diskOk = typeof disk !== "undefined" && disk.state === "ok";
  return `<div class="hm-wel" id="hmWel">
    <button class="modal-x hm-x" type="button" data-hm-hide aria-label="Hide" title="Hide">&times;</button>
    <h2>Welcome to WuWa Companion</h2>
    <div class="hm-steps">
      ${step(pools.length > 0, 1, "Get your pulls", "In the game, open Convene, then History, and leave it open. Then double-click run-wuwa.bat in the app folder: it finds the history link in the game's files and fetches every banner. Run it again whenever you want your newest pulls.\n\nThe game only keeps about 6 months of history, but everything fetched once stays saved here.\n\nUsed wuwatracker before? Put its exported file (the one ending in wuwatracker-pulls.json) next to run-wuwa.bat and your older pulls are added on the next run.",
        `<p>Open Convene &rsaquo; History in game, then run <code>run-wuwa.bat</code>.</p>`)}
      ${step(!!(me.name || me.uid), 2, "Your profile", "Sharing this PC? Each player gets a profile with their own pulls, builds and settings. The UID is at the bottom of the screen in game.",
        `<p>Give it a name and your UID.</p><button class="btn-sm" type="button" data-pf-open>Profiles</button>`)}
      ${step(diskOk, 3, "Save to this PC", "Your builds, Collection edits and settings are also written to saved.js in the wuwa-data folder, so clearing the browser's data loses nothing. Works in any browser.\n\nIt starts on its own when you open the app with run-wuwa.bat. Opened the page another way? Click Save to PC: your browser asks whether to open WuWa Companion the first time.",
        diskOk ? `<p>Saving to the wuwa-data folder.</p>` : `<p>Starts on its own with run-wuwa.bat.</p><button class="btn-sm" type="button" data-hm-disk>Save to PC</button>`)}
      ${step(!!store.get("wuwa.theme"), 4, "Pick a theme", "", TS ? `<div class="hm-sws">${TS.T.map(t => `<button type="button" class="hm-sw${t[0] === th ? " on" : ""}" data-theme="${esc(t[0])}" title="${esc(t[1])}" aria-label="${esc(t[1])}"><img src="${TS.swatch(t[0])}" alt=""></button>`).join("")}</div>` : "")}
      ${step(false, 5, "From another PC?", "A backup is one file with every profile's builds, Collection edits, plans, Inventory and settings. Make it on the PC you used before: open your profile menu (top right), then Manage profiles, then Download backup. Copy that file over, then restore it here. Your pulls don't need it: they come from the game.",
        `<p>On your old PC: your profile menu &rsaquo; <b>Manage profiles</b> &rsaquo; <b>Download backup</b>. Then restore that file here.</p><button class="btn-sm" type="button" data-bk-in>Restore a backup</button>`)}
    </div></div>`;
}
function homeWelcomeSync() {
  const el = $("hmWelcome"); if (!el) return;
  const w = homeWelcome();
  if (homeWelcomeSync.last !== w) { homeWelcomeSync.last = w; el.innerHTML = w; }
}
// an update started from the page: kept in sessionStorage, so it survives the reloads while the new version installs
const upd = { on: false, msg: "", slow: false, from: "" };
(() => { const v = sessionStorage.getItem("wuwa.upd"); if (v) { const [from, at] = v.split("|"); if (Date.now() - +at < 10 * 6e4) Object.assign(upd, { on: true, from }); else sessionStorage.removeItem("wuwa.upd"); } })();
function updStart() {
  Object.assign(upd, { on: true, msg: "", slow: false, from: DATA.app.version });
  sessionStorage.setItem("wuwa.upd", upd.from + "|" + Date.now());
  clearTimeout(upd.t); upd.t = setTimeout(() => { if (upd.on && !upd.msg) { upd.slow = true; renderHomeUpd(); } }, 20000);
  renderHomeUpd();
}
function updEnd(msg) { Object.assign(upd, { on: false, msg: "", slow: false }); sessionStorage.removeItem("wuwa.upd"); if (msg) undoBar(msg, null); renderHomeUpd(); }
function renderHomeUpd() { if ($("hmUpd")) $("hmUpd").innerHTML = homeUpdate(); }
function homeUpdate() {
  const u = appUpdate(); if (!u) return "";
  return `<div class="hm-upd">${hmSvg(HM_P.dl, 22)}<div class="hm-ut"><b>Version ${esc(String(u.tag).replace(/^v/i, ""))} is out</b><span>You have ${esc(DATA.app.version)}${u.published ? DOT + "released " + esc(fmtDay(u.published)) : ""}</span></div>
    ${u.url ? `<a class="btn-sm" href="${esc(u.url)}" target="_blank" rel="noopener">What's new</a>` : ""}
    ${upd.on ? `<span class="hm-uping"><span class="spin"></span>${esc(upd.msg || "Starting the update\u2026")}</span>`
      : `<a class="hm-upbtn" href="wuwacompanion://update" data-hm-update>Update now</a>`}
    ${qi(upd.slow ? "Nothing happening? Your browser may have blocked it. Close this page, then double-click update-wuwa.bat in the app folder: it does the same."
      : "Downloads the new version and installs it, then this page reloads by itself. Everything in wuwa-data (your pulls, builds and settings) stays as it is.\n\nThe first time, your browser asks whether to open WuWa Companion: allow it (and tick \"Always allow\" so it doesn't ask again).\n\nIf the button doesn't work, close this page and double-click update-wuwa.bat in the app folder.")}
    ${upd.slow ? `<span class="hm-upslow">Nothing happening? Close this page and run update-wuwa.bat.</span>` : ""}</div>`;
}
// bits outside the Home page: the dot on its tab when an update is out, the version in the footer
function homeChrome() {
  const a = document.querySelector('.nav a[data-view="home"]');
  if (a) a.classList.toggle("upd", !!appUpdate());
  if ($("appVer")) $("appVer").textContent = DATA && DATA.app && DATA.app.version ? " \u00b7 WuWa Companion " + DATA.app.version : "";
}
function renderHome() {
  if (!$("view-home")) return;
  const me = profCur(), acc = acctOf(me.uid);
  $("hmSub").textContent = DATA ? [profLabel(me), me.name && me.uid ? "UID " + me.uid : "", acc ? "updated " + acc.updated : ""].filter(Boolean).join("  \u00b7  ") : "Waiting for data...";
  $("hmUpd").innerHTML = homeUpdate();
  homeWelcomeSync();
  if (!DATA) {
    $("hmNow").innerHTML = `<div class="hm-wait"><span class="spin"></span>Waiting for the tracker&hellip;</div>`;
    $("hmTodo").innerHTML = ""; $("hmAcct").innerHTML = ""; if ($("hmPull")) $("hmPull").innerHTML = ""; $("hmWallet").innerHTML = ""; return;
  }
  const C = planCalc(), own = ownedRes();
  let F = [];
  if (G8() && G8().chars) F = focusList(own, uniqTeams(allTeams().map(t => fitTeam(t, own)).filter(t => !t.miss.length).sort((a, b) => a.subs - b.subs)));
  const mN = snapMotion($("hmNow")), mA = snapMotion($("hmAcct"));
  $("hmNow").innerHTML = homeNow(C);
  $("hmTodo").innerHTML = homeTodo(C, F);
  $("hmWallet").innerHTML = homeWallet(); itemIcons($("hmWallet"));
  $("hmAcct").innerHTML = homeAcct(F);
  if ($("hmPull")) { const mP = snapMotion($("hmPull")); $("hmPull").innerHTML = homePull(); playMotion($("hmPull"), mP); }
  playMotion($("hmNow"), mN); playMotion($("hmAcct"), mA);
}
$("view-home").addEventListener("click", e => {
  const pb = e.target.closest("[data-pool]");
  if (pb) {   // the link opens the Pull Tracker on that banner
    const t = +pb.dataset.pool;
    if (pools.some(p => p.type === t)) { state.pool = t; state.recentPage = 0; state.histPool = String(t); state.histPage = 0; renderBanners(); renderPanels(); renderRecent(); renderHistPool(); renderHist(); }
    return;
  }
  if (e.target.closest("[data-hm-update]")) { updStart(); return; }   // the link itself opens the updater
  if (e.target.closest("[data-hm-all]")) { home.allTodo = !home.allTodo; renderHome(); if (home.allTodo) popIn(document.querySelectorAll("#hmTodo .td")); return; }
  const sw = e.target.closest(".hm-sw");   // not [data-theme]: <html> has that attribute too
  if (sw) { if (window.themePick) themePick(sw.dataset.theme); return; }
  if (e.target.closest("[data-hm-disk]")) { diskClick(); return; }
  if (e.target.closest("[data-hm-hide]")) {
    const el = $("hmWelcome"), done = () => { store.set("wuwa._welcome", "1"); el.style.cssText = ""; homeWelcomeSync(); };
    if (REDUCED) { done(); return; }
    el.style.height = el.offsetHeight + "px"; el.style.overflow = "hidden"; void el.offsetHeight;
    el.style.transition = "height .32s var(--ease), opacity .2s"; el.style.height = "0px"; el.style.opacity = "0";
    setTimeout(done, 330);
  }
});

// ---------- backup: every profile's settings, builds, Collection edits and plans in one file (for another PC, or to keep safe)
function backupDownload() {
  const data = {};
  for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (/^wuwa\.(?!_)/.test(k)) data[k] = localStorage.getItem(k); }
  const blob = new Blob([JSON.stringify({ app: "WuWa Companion", kind: "backup", v: 1, at: Date.now(), data })], { type: "application/json" });
  const a = document.createElement("a");
  a.href = URL.createObjectURL(blob); a.download = "wuwa-backup-" + new Date().toISOString().slice(0, 10) + ".json";
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  undoBar("Backup downloaded", null);
}
async function backupRestore(file) {
  let B = null;
  try { B = JSON.parse(await file.text()); } catch (e) { }
  if (!B || B.kind !== "backup" || !B.data || typeof B.data !== "object") { undoBar("That file isn't a WuWa Companion backup", null); return; }
  let P = null; try { P = JSON.parse(B.data["wuwa.profiles"] || "null"); } catch (e) { }
  const n = P && Array.isArray(P.list) ? P.list.length : 1;
  const when = new Date(+B.at || Date.now()).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });
  const ok = await confirmBox({ title: "Restore this backup?", ok: "Restore",
    text: `It's from ${when} and has ${n} profile${n === 1 ? "" : "s"}. It replaces the settings, builds, Collection edits and plans of every profile on this PC. Your pulls aren't affected: they come from the game.` });
  if (!ok) return;
  Object.keys(localStorage).filter(k => /^wuwa\.(?!_)/.test(k)).forEach(k => localStorage.removeItem(k));
  Object.entries(B.data).forEach(([k, v]) => { if (/^wuwa\.(?!_)/.test(k) && typeof v === "string") localStorage.setItem(k, v); });
  localStorage.setItem("wuwa._stamp", String(Date.now()));   // newer than saved.js, so the restored copy is what gets saved
  location.reload();
}
function backupPick() {
  const inp = document.createElement("input");
  inp.type = "file"; inp.accept = ".json,application/json";
  inp.onchange = () => { if (inp.files && inp.files[0]) backupRestore(inp.files[0]); };
  inp.click();
}
// "Copy debug info" (footer): what someone pastes into a problem report. No UID, no login links, no folder paths.
function debugInfo() {
  const ls = localStorage, P = profs(), app = (DATA && DATA.app) || {};
  let L = []; try { L = JSON.parse(ls.getItem("wuwa._log") || "[]"); } catch (e) { }
  const when = t => new Date(t).toISOString().replace("T", " ").slice(0, 19) + " UTC";
  const keys = [];
  for (let i = 0; i < ls.length; i++) { const k = ls.key(i); if (/^wuwa\./.test(k)) keys.push(k.replace(/^wuwa\.prof\..*/, "wuwa.prof.*") + " " + (ls.getItem(k) || "").length); }
  let pulls = 0; try { pulls = acctPools().reduce((n, p) => n + arr(p.records).length, 0); } catch (e) { }
  return [
    "WuWa Companion " + (app.version || "?") + (DATA && DATA.update && DATA.update.tag ? " (newest: " + DATA.update.tag + ")" : ""),
    "Pulls fetched: " + ((DATA && DATA.generated) || "never") + (DATA && DATA.fresh === false ? " (from saved file)" : ""),
    "Browser: " + navigator.userAgent,
    "Opened from: " + (location.protocol === "file:" ? "file on the PC" : location.protocol),
    "Page: " + state.view + " | theme " + (document.documentElement.dataset.theme || "?") + " | server " + (store.get("wuwa.server") || "?"),
    "Profiles: " + P.list.length + " | pulls shown: " + pulls + " | Save to PC: " + (disk.state || "off") + (hp.ok ? " (helper)" : disk.h ? " (folder)" : "") + (upd.on ? " | updating" : ""),
    "Stored: " + (keys.sort().join(", ") || "nothing"),
    "Recent page errors:" + (L.length ? "" : " none"),
    ...L.slice(-20).map(x => "  " + when(x.t) + " [" + x.k + "]" + (x.n > 1 ? " x" + x.n : "") + " " + x.m)
  ].join("\n");
}
function debugCopy() {
  const t = debugInfo(), done = () => undoBar("Debug info copied. Paste it into your report", null);
  const fallback = () => { const a = document.createElement("textarea"); a.value = t; a.style.cssText = "position:fixed;opacity:0"; document.body.appendChild(a); a.select(); try { document.execCommand("copy"); } catch (x) { } a.remove(); done(); };
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(t).then(done, fallback); else fallback();
}
document.addEventListener("click", e => {
  const rel = e.target.closest("[data-rel]"); if (rel) { location.hash = "#build/" + rel.dataset.rel; return; }
  const rl = e.target.closest("[data-rlook]"); if (rl) { store.set("wuwa.rover", rl.dataset.rlook); renderBuild(); return; }
  if (e.target.closest("[data-dbg]")) { debugCopy(); return; }
  if (e.target.closest("[data-bk-out]")) backupDownload();
  else if (e.target.closest("[data-bk-in]")) backupPick();
});

// ================================================================== page tabs
// ================================================================== Extras: WuWa Wrapped, Convene Simulator, Achievements
const EX_TABS = [["wrap", "WuWa Wrapped"], ["sim", "Convene Simulator"], ["ach", "Achievements"]];
const ex = { t: EX_TABS.some(x => x[0] === store.get("wuwa.exTab")) ? store.get("wuwa.exTab") : "wrap", y: "", sig: "" };
const pickOne = l => l[Math.floor(Math.random() * l.length)];
const byTime = (a, b) => a.t < b.t ? -1 : a.t > b.t ? 1 : a.type - b.type || a.idx - b.idx;
const ymd = t => { const m = /(\d{4})-(\d\d)-(\d\d)/.exec(t || ""); return m ? `${MON[+m[2] - 1]} ${+m[3]}, ${m[1]}` : ""; };
const portrait = n => { const a = ART[n] || ICONS[n]; return a ? (DATA && DATA.thumbs && DATA.thumbs[a]) || a : ""; };
const ex3 = n => n.length > 1 ? n.slice(0, -1).join(", ") + " and " + n[n.length - 1] : n[0] || "";
function exGo(t) {
  if (ex.t === t) return;
  ex.t = t; store.set("wuwa.exTab", t); renderExtras(true);
}
function renderExtras(fresh) {
  const box = $("exBody"); if (!box) return;
  $("exTabs").querySelectorAll(".pill").forEach(b => b.classList.toggle("on", b.dataset.t === ex.t));
  const sig = ex.t + "|" + ex.y + "|" + allRows.length;
  fresh = fresh || ex.sig !== sig; ex.sig = sig;
  if (ex.t !== "ach") ach.fresh = null;
  if (ex.t === "sim") renderConv(fresh); else if (ex.t === "ach") renderAch(fresh); else renderWrap(fresh);
  achDot();
}

// ---------------------------------------------------------------- WuWa Wrapped: one year of your pulls, builds and luck
const wrapYears = () => [...new Set(allRows.map(r => String(r.t).slice(0, 4)).filter(y => /^\d{4}$/.test(y)))].sort().reverse();
// the Convene title: how much you pulled, and how lucky it went
const WRAP_SIZE = [[1500, "Tidal Wave"], [600, "Storm Chaser"], [200, "Wave Rider"], [0, "Calm Waters"]];
function wrapStats(y) {
  const rows = allRows.filter(r => String(r.t).startsWith(y)).sort(byTime);
  const fives = rows.filter(r => r.q === 5), fours = rows.filter(r => r.q === 4);
  const fifty = fives.filter(f => f.status === "won" || f.status === "lost");
  let st = 0, best = 0; fifty.forEach(f => { if (f.status === "won") { st++; best = Math.max(best, st); } else st = 0; });
  const byMonth = Array(12).fill(0), byDay = {};
  rows.forEach(r => { byMonth[+String(r.t).slice(5, 7) - 1]++; const d = String(r.t).slice(0, 10); byDay[d] = (byDay[d] || 0) + 1; });
  const bigDay = Object.entries(byDay).sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1))[0] || null;
  const lucky = pk(fives).sort((a, b) => a.pity - b.pity || byTime(a, b))[0] || null;
  const slow = pk(fives).sort((a, b) => b.pity - a.pity || byTime(a, b))[0] || null;
  const c4 = {}; fours.filter(r => /resonator/i.test(r.k)).forEach(r => { c4[r.n] = (c4[r.n] || 0) + 1; });
  const fav4 = Object.entries(c4).sort((a, b) => b[1] - a[1])[0] || null;
  // luck on the Featured Resonator banner this year, from the pity and guarantee it had when the year started
  let luck = null;
  const p1 = pools.find(p => p.type === FEATURED_RES);
  if (p1) {
    const inY = p1.rows.filter(r => String(r.t).startsWith(y));
    if (inY.length) {
      let pity = 0, guar = false;
      for (const r of p1.rows) { if (String(r.t).slice(0, 4) >= y) break; pity++; if (r.q === 5) { pity = 0; guar = r.status === "lost"; } }
      luck = luckPct(inY.length, inY.filter(r => r.q === 5 && r.status !== "lost").length, false, Math.min(HARD5 - 1, pity), guar);
    }
  }
  let top = null;
  if (y === srvNow().slice(0, 4)) try { Object.values(gradedCtx()).forEach(x => { if (!top || x.use > top.use) top = x; }); } catch (e) { }
  const ach = achList().filter(a => a.on && String(a.date).startsWith(y));
  const size = WRAP_SIZE.find(s => rows.length >= s[0])[1];
  return { y, rows, n: rows.length, paid: rows.filter(r => !FREE_POOLS.includes(r.type)).length, fives, fours, won: fifty.filter(f => f.status === "won").length, lost: fifty.filter(f => f.status === "lost").length,
    fifty, best, byMonth, bigDay, lucky, slow, fav4, luck, top, ach, title: (luck != null ? (luckWord(luck) === "Average" ? "Steady" : luckWord(luck)) + " " : "") + size,
    avg: pk(fives).length ? pk(fives).reduce((a, f) => a + f.pity, 0) / pk(fives).length : null };
}
function renderWrap(fresh) {
  const box = $("exBody"), Y = wrapYears();
  if (!Y.length) { box.innerHTML = `<div class="panel"><p class="note" style="margin:0">No pulls yet: your year in review appears once the tracker has your Convene history.</p></div>`; return; }
  if (!Y.includes(ex.y)) ex.y = Y.includes(srvNow().slice(0, 4)) ? srvNow().slice(0, 4) : Y[0];
  const S = wrapStats(ex.y), me = profCur();
  achFlag("wrapped");
  const days = Math.round(S.paid * 160 / 60);
  const card = (cls, head, body) => `<div class="wr-card ${cls}"><div class="wr-h">${head}</div>${body}</div>`;
  const hero = (r, lbl, sub) => r ? `<div class="wr-hero">${portrait(r.n) ? `<img src="${esc(portrait(r.n))}" alt="">` : ""}<div class="wr-hero-t"><b>${esc(r.n)}</b><span>${lbl}</span><small>${sub}</small></div></div>` : `<p class="note">${S.fives.length ? `This year's 5${STAR} pulls were added by hand, so their pity isn't known.` : `No 5${STAR} this year.`}</p>`;
  const mMax = Math.max(1, ...S.byMonth), mTop = S.byMonth.indexOf(Math.max(...S.byMonth));
  const cards = [
    card("wide haul", `Your 5${STAR} haul<span class="wr-n wr-num">${S.fives.length}</span>`,
      S.fives.length ? `<div class="wr-avs">${S.fives.map(f => avatar(f.n, 5, { pity: f.pity, spark: f.status === "won", title: `${f.n}\n${f.t}\n${pityLbl(f)}${f.status === "lost" ? DOT + "lost 50/50" : f.status === "won" ? DOT + "won 50/50" : ""}` })).join("")}</div>
        ${S.avg != null ? `<p class="wr-foot">A 5${STAR} every <b class="wr-num">${S.avg.toFixed(1)}</b> pulls on average</p>` : ""}` : `<p class="note">No 5${STAR} this year yet.</p>`),
    card("luck", "Luckiest pull", hero(S.lucky, S.lucky ? `at pity <b>${S.lucky.pity}</b>` : "", S.lucky ? esc(ymd(S.lucky.t)) : "")),
    card("slow", "Longest wait", hero(S.slow, S.slow ? `at pity <b>${S.slow.pity}</b>` : "", S.slow ? esc(ymd(S.slow.t)) : "")),
    card("coin", "Your 50/50s", S.fifty.length ? `<div class="wr-big"><span class="t-good wr-num">${S.won}</span><i>won</i><span class="t-bad wr-num">${S.lost}</span><i>lost</i></div>
      <div class="wr-coins">${S.fifty.map((f, i) => `<i class="${f.status}" style="--i:${i}" data-tip="${esc(f.n + DOT + (f.status === "won" ? "won" : "lost") + DOT + ymd(f.t))}"></i>`).join("")}</div>
      <p class="wr-foot">Longest win streak: <b>${S.best}</b></p>` : `<p class="note">No 50/50s this year.</p>`),
    card("wide month", "Busiest month", `<div class="wr-bars">${S.byMonth.map((v, i) => `<div class="wr-bar${i === mTop && v ? " top" : ""}" data-tip="${esc(MON[i] + DOT + fmt(v) + " pulls")}"><i style="--h:${(v / mMax * 100).toFixed(1)}%;--i:${i}"></i><span>${MON[i].slice(0, 1)}</span></div>`).join("")}</div>
      <p class="wr-foot">${S.byMonth[mTop] ? `<b>${MON[mTop]}</b> with ${fmt(S.byMonth[mTop])} pulls` : ""}${S.bigDay ? `${DOT}biggest day <b>${esc(ymd(S.bigDay[0]))}</b> (${fmt(S.bigDay[1])})` : ""}</p>`),
    card("pct", "Your luck", S.luck != null ? `<div class="wr-pct"><b class="wr-num">${Math.round(S.luck * 100)}%</b><span>luckier than other players on the Featured Resonator banner this year</span></div>
      <div class="track"><i style="width:${(S.luck * 100).toFixed(1)}%"></i></div><p class="wr-foot"><b>${luckWord(S.luck)}</b>${qi("Out of every player who made the same Featured Resonator pulls this year, starting from the pity you had on January 1, the share who got fewer featured 5" + STAR + "s than you. From the official odds.")}</p>`
      : `<p class="note">No Featured Resonator pulls this year.</p>`),
    S.fav4 ? card(S.top ? "fav" : "wide fav", `Most loyal 4${STAR}`, hero({ n: S.fav4[0] }, `came home <b>${S.fav4[1]}</b> time${S.fav4[1] === 1 ? "" : "s"}`, "")) : "",
    S.top ? card("build", "Best-built right now", hero({ n: S.top.I.name }, `echoes graded <b>${gradeOf(S.top.use)[0]}</b>`, `${gPct(S.top.use)}% of ideal`)) : "",
    card("wide achw", `Achievements this year<span class="wr-n wr-num">${S.ach.length}</span>`, S.ach.length ? `<div class="wr-badges">${S.ach.slice(0, 8).map(a => achBadge(a, true)).join("")}</div>` : `<p class="note">None yet this year.</p>`)
  ].join("");
  box.innerHTML = `<div class="wr-top">${Y.length > 1 ? `<div class="pills" id="wrYears">${Y.map(y => `<button class="pill${y === ex.y ? " on" : ""}" data-wy="${y}">${y}</button>`).join("")}</div>` : "<span></span>"}
      <button class="btn-pri" id="wrPng" type="button"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 21h14"/></svg>Save as picture</button></div>
    <div class="wr-cover">
      <div class="wr-glow"></div>
      <div class="wr-cover-t"><span class="wr-kick">WuWa Wrapped</span><h2><span class="wr-num">${S.y}</span></h2><p>${esc(profLabel(me))}${DOT}<b>${esc(S.title)}</b></p></div>
      <div class="wr-stats">
        <div><b class="wr-num">${fmt(S.n)}</b><span>Convenes</span></div>
        <div><b class="wr-num">${fmt(S.paid * 160)}</b><span>Astrites${qi("What those pulls are worth in Astrites (160 each), whatever you paid with. That's about " + fmt(days) + " days of daily activity Astrites.")}</span></div>
        <div><b class="wr-num g">${S.fives.length}</b><span>5${STAR} pulls</span></div>
        <div><b class="wr-num p">${S.fours.length}</b><span>4${STAR} pulls</span></div>
      </div>
    </div>
    <p class="note wr-png-note" id="wrNote"></p>
    <div class="wr-grid">${cards}</div>`;
  if (fresh) { playMotion(box, null); popIn(box.querySelectorAll(".wr-cover, .wr-card")); }
  box.querySelectorAll("[data-wy]").forEach(b => b.onclick = () => { ex.y = b.dataset.wy; renderExtras(true); });
  $("wrPng").onclick = () => wrapPng(S);
  const g = box.querySelector(".wr-grid"); wrFill(g);
  if (!wrFill.ro) wrFill.ro = new ResizeObserver(() => { const x = $("exBody") && $("exBody").querySelector(".wr-grid"); if (x) wrFill(x); });
  wrFill.ro.disconnect(); wrFill.ro.observe(g);
}
// every row of the Wrapped grid ends flush: a card that would leave a gap stretches to the end of its row
function wrFill(g) {
  const n = getComputedStyle(g).gridTemplateColumns.split(" ").filter(Boolean).length || 1;
  let left = n, last = null;
  const span = (c, k) => { c.dataset.sp = k; c.style.gridColumn = "span " + k; };
  [...g.children].forEach(c => {
    const w = Math.min(c.classList.contains("wide") ? 2 : 1, n);
    if (w > left && last) { span(last, +last.dataset.sp + left); left = n; }
    span(c, w); left -= w; last = c;
    if (!left) left = n;
  });
  if (last && left < n) span(last, +last.dataset.sp + left);
}
// the shareable picture: 1080 x 1350, dark in every theme like the build card
async function wrapPng(S) {
  const W = 1080, H = 1350, cv = document.createElement("canvas"); cv.width = W; cv.height = H;
  const ctx = cv.getContext("2d"), F = CARD_FONT, me = profCur();
  const five = S.fives.slice(-18), got = await Promise.all(five.map(f => cardImage(ICONS[f.n] || resPic(f.n))));
  if (got.some(r => !r.safe)) { $("wrNote").textContent = "Run the script once more so the pictures are ready for the picture (it saves a copy the page is allowed to export)."; return; }
  const g = ctx.createLinearGradient(0, 0, W, H); g.addColorStop(0, "#0c1020"); g.addColorStop(.55, "#151230"); g.addColorStop(1, "#1d1426");
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
  const glow = (x, y, r, c) => { const rg = ctx.createRadialGradient(x, y, 0, x, y, r); rg.addColorStop(0, c); rg.addColorStop(1, "rgba(0,0,0,0)"); ctx.fillStyle = rg; ctx.fillRect(0, 0, W, H); };
  glow(900, 120, 520, "rgba(255,200,60,.22)"); glow(120, 1200, 560, "rgba(170,110,255,.18)");
  ctx.textBaseline = "alphabetic"; ctx.fillStyle = "#ffd25a"; ctx.font = `800 30px ${F}`;
  ctx.fillText("WUWA WRAPPED", 72, 118);
  ctx.fillStyle = "#fff"; ctx.font = `900 190px ${F}`; ctx.fillText(S.y, 64, 300);
  ctx.font = `600 36px ${F}`; ctx.fillStyle = "rgba(255,255,255,.75)"; ctx.fillText(profLabel(me), 72, 362);
  ctx.font = `800 36px ${F}`; const tw = ctx.measureText(S.title).width;
  ctx.fillStyle = "rgba(255,210,90,.16)"; rRect(ctx, 72, 392, tw + 48, 60, 30); ctx.fill();
  ctx.fillStyle = "#ffd25a"; ctx.fillText(S.title, 96, 434);
  const stats = [[fmt(S.n), "Convenes"], [fmt(S.paid * 160), "Astrites"], [String(S.fives.length), "5\u2726 pulls"],
    [S.fifty.length ? S.won + " - " + S.lost : "-", "50/50 won - lost"], [S.luck != null ? Math.round(S.luck * 100) + "%" : "-", "luckier than others"], [S.lucky ? String(S.lucky.pity) : "-", "luckiest pity"]];
  stats.forEach(([v, l], i) => {
    const x = 72 + (i % 3) * 320, y = 520 + Math.floor(i / 3) * 190;
    ctx.fillStyle = "rgba(255,255,255,.06)"; rRect(ctx, x, y, 296, 160, 22); ctx.fill();
    ctx.fillStyle = i === 2 ? "#ffd25a" : "#fff"; ctx.font = `800 ${v.length > 7 ? 50 : 62}px ${F}`; ctx.fillText(v, x + 28, y + 88);
    ctx.fillStyle = "rgba(255,255,255,.62)"; ctx.font = `600 26px ${F}`; ctx.fillText(l, x + 28, y + 130);
  });
  ctx.fillStyle = "rgba(255,255,255,.85)"; ctx.font = `800 30px ${F}`; ctx.fillText(!five.length ? "No 5\u2726 this year" : S.fives.length > five.length ? "Your 5\u2726 haul (latest " + five.length + " of " + S.fives.length + ")" : "Your 5\u2726 haul", 72, 958);
  five.forEach((f, i) => {
    const s = 96, x = 72 + (i % 9) * 106, y = 990 + Math.floor(i / 9) * 128, im = got[i] && got[i].img;
    ctx.save(); ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2, 0, Math.PI * 2); ctx.closePath();
    ctx.fillStyle = "#2a2440"; ctx.fill(); ctx.clip(); if (im) ctx.drawImage(im, x, y, s, s); ctx.restore();
    ctx.lineWidth = 4; ctx.strokeStyle = f.status === "lost" ? "rgba(255,255,255,.35)" : "#ffd25a"; ctx.beginPath(); ctx.arc(x + s / 2, y + s / 2, s / 2 - 2, 0, Math.PI * 2); ctx.stroke();
    if (f.pity == null) return;
    const t = String(f.pity); ctx.font = `800 22px ${F}`; const bw = ctx.measureText(t).width + 18;
    ctx.fillStyle = f.pity <= 40 ? "#3fae6a" : f.pity <= 65 ? "#c79a1c" : "#c8503c"; rRect(ctx, x + s - bw + 6, y + s - 26, bw, 30, 15); ctx.fill();
    ctx.fillStyle = "#fff"; ctx.fillText(t, x + s - bw + 15, y + s - 4);
  });
  ctx.fillStyle = "rgba(255,255,255,.45)"; ctx.font = `600 24px ${F}`; ctx.fillText("WuWa Companion", 72, H - 56);
  try {
    cv.toBlob(blob => {
      if (!blob) return;
      const a = document.createElement("a"); a.href = URL.createObjectURL(blob); a.download = "WuWa Wrapped " + S.y + ".png";
      document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    }, "image/png");
    $("wrNote").textContent = "";
  } catch (err) { $("wrNote").textContent = "The browser blocked the export: run the script once more so the pictures are ready."; }
}
function rRect(ctx, x, y, w, h, r) { ctx.beginPath(); ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r); ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath(); }

// ---------------------------------------------------------------- Convene Simulator: the official odds, play money only
const SIM_B = [[1, "Featured Resonator"], [2, "Featured Weapon"], [3, "Standard Resonator Convene"]];
const sim = { b: 1, feat: "", from: "mine", res: [], hist: [] };
function simReset() {
  const p = sim.from === "mine" ? pools.find(x => x.type === sim.b) : null;
  Object.assign(sim, { pity: p ? Math.min(HARD5 - 1, p.p5) : 0, p4: p ? Math.min(9, p.p4) : 0, guar: !!(p && sim.b === FEATURED_RES && p.guaranteed), n: 0, f5: 0, fw: 0, f4: 0, res: [], hist: [], dbl: 0, tens: 0, multi5: 0 });
  sim.start = { pity: sim.pity, guar: sim.guar };
}
function simPool() {
  const L = liveBanners(sim.b === 3 ? 0 : sim.b), W = Object.values(weaponTable());
  const feats = uniqNames(L.flatMap(b => arr(b.five))), up4 = uniqNames(L.flatMap(b => arr(b.four)));
  if (!feats.includes(sim.feat)) sim.feat = feats[0] || "";
  const histW4 = uniqNames(allRows.filter(r => r.q === 4 && !/resonator/i.test(r.k)).map(r => r.n));
  const w4 = histW4.length ? histW4 : W.filter(w => w.q === 4).map(w => w.n), w3 = W.filter(w => w.q === 3).map(w => w.n);
  return { feats, up4, all4: sim.b === 2 ? w4 : FOUR_STAR_RES.concat(w4), w3: w3.length ? w3 : ["3" + STAR + " weapon"] };
}
function simOne(P) {
  sim.pity++; sim.p4++; sim.n++;
  if (Math.random() < rate5(sim.pity)) {
    let n, feat = sim.b !== 3;
    if (sim.b === 1) { if (sim.guar || Math.random() < .5) { n = sim.feat || "Featured 5" + STAR; sim.guar = false; } else { n = pickOne(STANDARD_5); feat = false; sim.guar = true; } }
    else if (sim.b === 2) n = sim.feat || "Featured weapon";
    else n = pickOne(STANDARD_5);
    const r = { n, q: 5, pity: sim.pity, feat, w: sim.b === 2, no: sim.n };
    sim.f5++; if (feat || sim.b === 3) sim.fw++; sim.hist.push(r); sim.pity = 0; sim.p4 = 0;
    if (r.pity <= 10) achFlag("simLucky");
    return r;
  }
  if (sim.p4 >= 10 || Math.random() < .06) {
    const n = P.up4.length && Math.random() < .5 ? pickOne(P.up4) : pickOne(P.all4);
    sim.p4 = 0; sim.f4++;
    return { n, q: 4, w: !FOUR_STAR_RES.includes(n), no: sim.n };
  }
  return { n: pickOne(P.w3), q: 3, w: true, no: sim.n };
}
const simTens = () => { try { return Object.assign({ t: 0, d: 0, best: 0 }, JSON.parse(store.get("wuwa.simTens") || "{}")); } catch (e) { return { t: 0, d: 0, best: 0 }; } };
const MULTI_WORD = ["", "", "Double", "Triple", "Quadruple", "Quintuple", "Sextuple", "Septuple", "Octuple", "Nonuple", "Decuple"];
// one ten-pull's results: counts a double (or more) and the featured-then-standard order
function simTen(ten, T) {
  const F5 = ten.filter(r => r.q === 5), f = F5.length;
  const both = f >= 2 && sim.b === 1 && F5.some((r, i) => r.feat && F5.slice(i + 1).some(x => !x.feat));
  T.t++; sim.tens = (sim.tens || 0) + 1;
  if (f >= 2) { T.d++; sim.dbl = (sim.dbl || 0) + 1; T.best = Math.max(T.best || 0, f); achFlag("simDbl"); if (f >= 3) achFlag("simTri"); if (f >= 4) achFlag("simQuad"); }
  if (both) achFlag("simBoth");
  if (f >= 2 && f >= sim.multi5) { sim.multi5 = f; sim.both = sim.both || both; }
}
function simPull(k) {
  const P = simPool(), out = [], T = simTens();
  sim.multi5 = 0; sim.both = false;
  if (k === "until") {
    // ten at a time, like in the game, until the ten-pull that brings the one you want
    const want = () => out.some(r => r.q === 5 && (r.feat || sim.b === 3));
    for (let i = 0; i < 2 * HARD5 / 10 + 1 && !want(); i++) { const ten = []; for (let j = 0; j < 10; j++) ten.push(simOne(P)); out.push(...ten); simTen(ten, T); }
    sim.res = out.filter(r => r.q >= 4).slice(-20); sim.until = out.length;
  } else {
    for (let i = 0; i < k; i++) out.push(simOne(P)); sim.res = out; sim.until = 0;
    if (k === 10) simTen(out, T);
  }
  store.set("wuwa.simTens", JSON.stringify(T));
  renderConv(false, true);
}
function renderConv(fresh, reveal) {
  const box = $("exBody"), P = simPool();
  const key = sim.b + "|" + sim.from + "|" + allRows.length;   // a new banner, start or pull history starts over
  if (sim.key !== key) { sim.key = key; simReset(); }
  const lp = sim.n ? luckPct(sim.n, sim.fw, sim.b !== FEATURED_RES, sim.start.pity, sim.start.guar, true) : null;
  const tile = (l, v, c, sub) => `<div class="tile"><span class="l">${l}</span><b class="v${c ? " " + c : ""}${/^[d,./% -]+$/.test(v) ? "" : " txt"}">${v}</b>${sub ? `<span class="s">${sub}</span>` : ""}</div>`;
  const fiveWord = sim.b === 3 ? "5" + STAR : "featured 5" + STAR;
  const help = "Play money only: nothing here touches your pulls, pity or Astrites.\n\nThe same odds as the game's Convene rules: 0.8% a pull for a 5" + STAR + " (1.8% on average with soft pity, one by pull 80), 6% for a 4" + STAR + " (one every 10 pulls at most), and on the Featured Resonator banner a 50/50 for the featured one, guaranteed after a loss. Half the 4" + STAR + "s are the banner's featured ones.";
  const card = (r, i) => `<div class="sim-card q${r.q}${r.feat === false && r.q === 5 ? " off" : ""}" style="--i:${i}">
      <div class="sim-in"><div class="sim-back"><span>${STAR}</span></div>
        <div class="sim-front">${portrait(r.n) ? `<img class="${r.w ? "wp" : ""}" src="${esc(portrait(r.n))}" alt="" loading="lazy">` : `<span class="sim-ph">${STAR}</span>`}
          <div class="sim-cap"><span class="sim-st">${STAR.repeat(r.q)}</span><b>${esc(r.n)}</b>${r.q === 5 ? `<small>pity ${r.pity}${r.q === 5 && r.feat === false ? DOT + "lost 50/50" : ""}</small>` : ""}</div></div></div></div>`;
  const best = sim.res.reduce((a, r) => Math.max(a, r.q), 0);
  box.innerHTML = `<div class="panel sim-panel">
    <div class="panel-head"><h2 class="hq">Convene Simulator${qi(help)}</h2>
      <div class="sim-opts">${csel('id="simB" aria-label="Banner"', SIM_B.map(([v, l]) => [String(v), l]), String(sim.b), { cls: "sim-dd" })}
        ${sim.b !== 3 && P.feats.length > 1 ? csel('id="simF" aria-label="Featured"', P.feats.map(n => [n, n]), sim.feat, { cls: "sim-dd", icon: v => ICONS[v] || resPic(v) }) : ""}
        <div class="pills" id="simFrom">${[["mine", "Your pity"], ["fresh", "From 0"]].map(([v, l]) => `<button class="pill${sim.from === v ? " on" : ""}" data-sf="${v}">${l}</button>`).join("")}</div></div></div>
    <div class="sim-stage${reveal && best === 5 ? " gold" : reveal && best === 4 ? " purple" : ""}" id="simStage">
      ${sim.res.length ? `${sim.until ? `<p class="sim-sum">It took <b>${sim.until / 10}</b> ten-pull${sim.until === 10 ? "" : "s"} (${fmt(sim.until)} pulls, ${fmt(sim.until * 160)} Astrites). The 4${STAR} and 5${STAR} ones:</p>` : ""}
        ${reveal && sim.multi5 ? `<div class="sim-dbl" style="--d:${(260 + sim.res.length * 110 + 300) / 1000}s"><span>${STAR.repeat(sim.multi5)}</span>${MULTI_WORD[sim.multi5]} 5${STAR}!${sim.both ? `<small>Next 5${STAR} guaranteed</small>` : ""}</div>` : ""}
        <div class="sim-cards${sim.res.length < 5 ? " few" : ""}${reveal ? " flip" : " shown"}" style="--n:${Math.min(5, sim.res.length)}">${sim.res.map(card).join("")}</div>`
      : `<div class="sim-empty"><span>${STAR}</span><p>Pick a banner and Convene. Your real pity is the starting point unless you pick From 0.</p></div>`}
    </div>
    <div class="sim-btns"><button class="btn-sm" type="button" data-sp="1">Convene &times;1</button><button class="btn-pri" type="button" data-sp="10">Convene &times;10</button>
      <button class="btn-sm" type="button" data-sp="until">Until a ${fiveWord}</button><span class="sim-gap"></span><button class="btn-sm" type="button" data-sp="reset">Start over</button></div>
    <div class="sim-tiles" style="--c:${sim.b === 1 ? 4 : 3}">${tile("Convenes", fmt(sim.n), "", fmt(sim.n * 160) + " Astrites")}${(() => { const T = simTens(); return tile("Double 5" + STAR + qi("Ten-pulls with two or more 5" + STAR + "s: " + sim.dbl + " of " + sim.tens + " this session.\n\nAll-time here: " + T.d + " of " + fmt(T.t) + " ten-pulls" + (T.best > 2 ? ", best " + T.best + " in one" : "") + ".\n\nOver many pulls about 1 ten-pull in 170 has two or more (0.6%). From low pity it's about 1 in 360; near soft pity about 1 in 20."), String(sim.dbl || 0), sim.dbl ? "g" : ""); })()}${tile(sim.b === 3 ? "5" + STAR : "Featured 5" + STAR, String(sim.fw), "g")}
      ${sim.b === 1 ? tile("Lost 50/50s", String(sim.f5 - sim.fw)) : ""}${tile("4" + STAR, String(sim.f4), "p")}${tile("5" + STAR + " pity", sim.pity + "/" + HARD5)}
      ${sim.b === 1 ? tile("Next 5" + STAR, sim.guar ? "Guaranteed" : "50/50") : ""}${tile("Luckier than" + qi("Out of every player who made these same pulls from the same pity, the share who'd get fewer " + fiveWord + "s, from the official odds."), lp == null ? "-" : Math.round(lp * 100) + "%")}</div>
    ${sim.hist.length ? `<h3 class="pn-h">This session's 5${STAR}s${sim.hist.length > 40 ? `<small class="sim-more">latest 40 of ${fmt(sim.hist.length)}</small>` : ""}</h3><div class="sim-hist">${sim.hist.slice(-40).map(r => `<span class="sim-h${r.feat || sim.b === 3 ? "" : " off"}">${ICONS[r.n] || resPic(r.n) ? `<img src="${esc(ICONS[r.n] || resPic(r.n))}" alt="">` : ""}<b>${esc(r.n)}</b><small>pull ${r.no}${DOT}pity ${r.pity}</small></span>`).join("")}</div>` : ""}
  </div>`;
  if (fresh) popIn(box.querySelectorAll(".sim-panel"));
  if (reveal) {
    const cs = box.querySelector(".sim-cards");
    if (cs && !REDUCED) { cs.onclick = () => cs.classList.add("shown"); setTimeout(() => cs.classList.add("shown"), 260 + sim.res.length * 110 + 700); }
    else if (cs) cs.classList.add("shown");
  }
  box.querySelectorAll("[data-sp]").forEach(b => b.onclick = () => {
    const k = b.dataset.sp, y0 = b.getBoundingClientRect().top;
    if (k === "reset") { simReset(); renderConv(false); } else simPull(k === "until" ? k : +k);
    const nb = $("exBody").querySelector(`[data-sp="${k}"]`);
    if (nb) { const dy = nb.getBoundingClientRect().top - y0; if (Math.abs(dy) > .5) window.scrollTo({ top: scrollY + dy, behavior: "instant" }); nb.focus({ preventScroll: true }); }
  });
  box.querySelectorAll("[data-sf]").forEach(b => b.onclick = () => { if (sim.from === b.dataset.sf) return; sim.from = b.dataset.sf; renderConv(false); });
}
$("exBody").addEventListener("change", e => {
  if (e.target.id === "simB") { sim.b = +e.target.value; renderConv(false); }
  else if (e.target.id === "simF") { sim.feat = e.target.value; simReset(); renderConv(false); }
});

// ---------------------------------------------------------------- Achievements: worked out from your pulls, collection, builds and teams
const ACH_ICON = {
  pull: '<path d="M12 2.5c.8 4.4 4.1 7.7 8.5 8.5-4.4.8-7.7 4.1-8.5 8.5-.8-4.4-4.1-7.7-8.5-8.5 4.4-.8 7.7-4.1 8.5-8.5Z"/>',
  luck: '<path d="M12 12c-2.6-1-4.6-3.2-4.6-5.4A2.6 2.6 0 0 1 12 5a2.6 2.6 0 0 1 4.6 1.6c0 2.2-2 4.4-4.6 5.4Zm0 0c1 2.6 3.2 4.6 5.4 4.6A2.6 2.6 0 0 0 19 12a2.6 2.6 0 0 0-1.6-4.6M12 12c-1 2.6-3.2 4.6-5.4 4.6A2.6 2.6 0 0 1 5 12a2.6 2.6 0 0 1 1.6-4.6M12 12v9.5" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>',
  sad: '<circle cx="12" cy="12" r="8.5" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="9" cy="10" r="1.3"/><circle cx="15" cy="10" r="1.3"/><path d="M8.5 16.2c2-1.8 5-1.8 7 0" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>',
  crown: '<path d="M3.5 8 8 11.5 12 5l4 6.5L20.5 8 19 18H5Z"/>',
  echo: '<path d="M12 2.5 20.5 7v10L12 21.5 3.5 17V7Z" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 7.5 16 10v4.5L12 17l-4-2.5V10Z"/>',
  team: '<circle cx="8.5" cy="8" r="3"/><circle cx="16" cy="9" r="2.5"/><path d="M3 19c.5-3.3 2.8-5 5.5-5s5 1.7 5.5 5Zm11.5 0c-.2-1.6-.8-2.9-1.7-3.8.8-.6 1.6-.8 2.4-.8 2.3 0 4 1.5 4.3 4.6Z"/>',
  spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M5.6 5.6l2.8 2.8M15.6 15.6l2.8 2.8M18.4 5.6l-2.8 2.8M8.4 15.6l-2.8 2.8" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
};
const ACH_TIERS = ["bronze", "silver", "gold", "prism"];
const achSeen = () => { try { return JSON.parse(store.get("wuwa.achSeen") || "[]"); } catch (e) { return []; } };
const achDates = () => { try { return JSON.parse(store.get("wuwa.achDates") || "{}"); } catch (e) { return {}; } };
const achFlags = () => { try { return JSON.parse(store.get("wuwa.achFlags") || "{}"); } catch (e) { return {}; } };
function achFlag(k) { const f = achFlags(); if (f[k]) return; f[k] = srvNow().slice(0, 10); store.set("wuwa.achFlags", JSON.stringify(f)); }
function achList() {
  const A = [], rows = allRows.slice().sort(byTime), D = achDates(), FL = achFlags();
  const add = (id, ic, tier, t, d, on, prog, date, secret) => A.push({ id, ic, tier, t, d, on: !!on, prog, date: on ? date || D[id] || "" : "", secret: !!secret });
  const nth = k => rows[k - 1] ? rows[k - 1].t : "";
  [[1, "First Ripple", "Make your first Convene", 0], [100, "Rising Tide", "Make 100 Convenes", 0], [1000, "Tidal Surge", "Make 1,000 Convenes", 1], [3000, "Ocean of Astrite", "Make 3,000 Convenes (480,000 Astrites)", 2]]
    .forEach(([n, t, d, tier]) => add("pull" + n, "pull", tier, t, d, rows.length >= n, [rows.length, n], nth(n)));
  const fives = rows.filter(r => r.q === 5);
  [[1, "Golden Glimmer", "Pull your first 5" + STAR, 0], [10, "Golden Hoard", "Pull 10 5" + STAR + "s", 1], [30, "Sun Collector", "Pull 30 5" + STAR + "s", 2]]
    .forEach(([n, t, d, tier]) => add("five" + n, "pull", tier, t, d, fives.length >= n, [fives.length, n], fives[n - 1] && fives[n - 1].t));
  const early = pk(fives).find(f => f.pity <= 10), one = pk(fives).find(f => f.pity === 1), wire = pk(fives).find(f => f.pity >= HARD5 - 1);
  add("early", "luck", 1, "Early Bird", "Pull a 5" + STAR + " within 10 pulls of the last one", early, null, early && early.t);
  add("single", "luck", 3, "Miracle Pull", "Pull a 5" + STAR + " on the very first pull after the last one", one, null, one && one.t, true);
  add("wire", "sad", 0, "Down to the Wire", "Pull a 5" + STAR + " at pity " + (HARD5 - 1) + " or later", wire, null, wire && wire.t);
  // several 5-stars in one ten-pull (its ten rows share a time on the same banner)
  const tens = [];
  pools.forEach(p => {
    const n = {}; p.rows.forEach(r => { n[r.t] = (n[r.t] || 0) + 1; });
    const g = {}; p.fives.forEach(f => { if (n[f.t] >= 10) (g[f.t] = g[f.t] || []).push(f); });
    Object.entries(g).forEach(([t, F]) => tens.push({ t, type: p.type, F: F.sort((a, b) => a.idx - b.idx) }));
  });
  tens.sort((a, b) => a.t.localeCompare(b.t));
  const multi = k => tens.find(x => x.F.length >= k);
  const m2 = multi(2), m3 = multi(3), m4 = multi(4);
  add("double", "luck", 2, "Double Gold", "Pull two 5" + STAR + "s in one ten-pull", m2, null, m2 && m2.t);
  add("triple", "luck", 3, "Triple Crown", "Pull three 5" + STAR + "s in one ten-pull", m3, null, m3 && m3.t, true);
  add("quad", "luck", 3, "Starfall", "Pull four or more 5" + STAR + "s in one ten-pull", m4, null, m4 && m4.t, true);
  // the good order: the featured one first, then a lost 50/50, so the next 5-star is guaranteed
  const both = tens.find(x => x.type === FEATURED_RES && x.F.some((f, i) => (f.status === "won" || f.status === "guaranteed" || f.status === "guar") && x.F.slice(i + 1).some(g => g.status === "lost")));
  add("both", "luck", 2, "Best of Both", "In one ten-pull, get the featured 5" + STAR + " and then a standard one: your next 5" + STAR + " is guaranteed", both, null, both && both.t);
  const fifty = pools.filter(p => p.type === FEATURED_RES).flatMap(p => p.fives).filter(f => f.status === "won" || f.status === "lost");
  const streak = (k, n) => { let s = 0; for (const f of fifty) { s = f.status === k ? s + 1 : 0; if (s >= n) return f; } return null; };
  const w3 = streak("won", 3), w5 = streak("won", 5), l3 = streak("lost", 2), won1 = fifty.find(f => f.status === "won");
  add("won1", "luck", 0, "Heads!", "Win a 50/50", won1, null, won1 && won1.t);
  add("won3", "luck", 1, "Coin Whisperer", "Win three 50/50s in a row", w3, null, w3 && w3.t);
  add("won5", "luck", 3, "Can't Lose", "Win five 50/50s in a row", w5, null, w5 && w5.t);
  add("lost2", "sad", 0, "Not Again", "Lose two 50/50s in a row", l3, null, l3 && l3.t);
  const lp = poolLuck(pools.find(p => p.type === FEATURED_RES));
  add("blessed", "luck", 3, "Blessed by the Tides", "Be luckier than 90% of players on the Featured Resonator banner", lp != null && lp >= .9, lp != null ? [Math.round(lp * 100), 90] : null);
  add("cursed", "sad", 1, "Storm-Cursed", "Be luckier than fewer than 10% of players on the Featured Resonator banner", lp != null && lp < .1, null, "", true);
  // collection
  const items = collItems(), res5 = items.filter(x => !x.weapon && x.q === 5 && x.count > 0 && !(x.free && x.k !== roverKey(roverEls()[0])));
  const s6 = items.find(x => !x.weapon && !x.free && x.count >= 7), r5 = items.find(x => x.weapon && x.q === 5 && x.count > 0 && wRank(x) >= 5);
  add("s6", "crown", 3, "Full Resonance", "Unlock a resonator's whole Resonance Chain (S6)", s6);
  add("r5", "crown", 2, "Perfect Refinement", "Refine a 5" + STAR + " weapon to R5", r5);
  [[10, "Growing Roster", 1], [25, "Grand Roster", 2]].forEach(([n, t, tier]) => add("roster" + n, "crown", tier, t, "Own " + n + " 5" + STAR + " resonators", res5.length >= n, [res5.length, n]));
  const els = new Set(res5.map(x => x.free ? "" : elOf(x.name)).filter(Boolean));
  add("six", "crown", 2, "Six Elements", "Own a 5" + STAR + " resonator of every element", els.size >= 6, [els.size, 6]);
  // builds and echoes
  let B = {}; try { B = buildCtx(); } catch (e) { }
  const full = Object.values(B).filter(x => x.b.echoes.every(q => q.echo && q.subs.some(s => s.k)));
  add("build1", "echo", 0, "Echo Crafter", "Fill in all five echoes on a build", full.length >= 1, [full.length, 1]);
  add("build10", "echo", 2, "Master Tuner", "Fill in all five echoes on 10 builds", full.length >= 10, [full.length, 10]);
  const div = Object.values(B).some(x => x.GR.some(g => g && g[0] === "Divine"));
  add("divine", "echo", 3, "Divine Echo", "Have an echo graded Divine", div);
  const cvTop = Math.max(0, ...Object.values(B).map(x => x.b.echoes.reduce((a, q) => a + echoCV(q), 0)));
  add("cv200", "echo", 2, "Crit Lord", "Reach 200 Crit Value across one build's echoes", cvTop >= 200, [Math.round(cvTop), 200]);
  // teams and the rest
  let ready = 0; try { const own = ownedRes(); ready = uniqTeams(allTeams().map(t => fitTeam(t, own)).filter(t => !t.miss.length)).length; } catch (e) { }
  add("team5", "team", 0, "Team Player", "Be able to make 5 recommended teams", ready >= 5, [ready, 5]);
  add("team20", "team", 2, "Strategist", "Be able to make 20 recommended teams", ready >= 20, [ready, 20]);
  const codes = rcList();
  add("codes", "spark", 0, "Code Breaker", "Redeem every code that works right now", codes.length && !rcUnclaimed() && codes.every(x => rcUsed.has(x.c)));
  add("wrapped", "spark", 0, "Looking Back", "Open WuWa Wrapped", FL.wrapped, null, FL.wrapped);
  add("simDbl", "spark", 1, "Twin Stars", "Pull two 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simDbl, null, FL.simDbl);
  add("simTri", "spark", 2, "Triple Practice", "Pull three 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simTri, null, FL.simTri, true);
  add("simQuad", "spark", 3, "Simulated Starfall", "Pull four or more 5" + STAR + "s in one ten-pull in the Convene Simulator", FL.simQuad, null, FL.simQuad, true);
  add("simBoth", "spark", 1, "Best of Both, Practised", "In the Convene Simulator, get the featured 5" + STAR + " and then a standard one in one ten-pull", FL.simBoth, null, FL.simBoth);
  add("simLucky", "spark", 1, "Practice Run", "Pull a 5" + STAR + " within 10 pulls in the Convene Simulator", FL.simLucky, null, FL.simLucky, true);
  // the day something without a pull date was first seen
  let ch = false; const today = srvNow().slice(0, 10);
  A.forEach(a => { if (a.on && !a.date) { a.date = D[a.id] = today; ch = true; } });
  if (ch) store.set("wuwa.achDates", JSON.stringify(D));
  return A;
}
function achBadge(a, small) {
  return `<span class="ach-b ${ACH_TIERS[a.tier]}${a.on ? "" : " off"}${small ? " sm" : ""}"${small ? ` data-tip="${esc(a.t + DOT + a.d)}"` : ""}><svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${a.on || !a.secret ? ACH_ICON[a.ic] : '<text x="12" y="17" text-anchor="middle" font-size="13" font-weight="800">?</text>'}</svg></span>`;
}
const ach = { f: "all" };
function renderAch(fresh) {
  const A = achList(), on = A.filter(a => a.on);
  if (!ach.fresh) { ach.s0 = new Set(achSeen()); ach.fresh = new Set(); }
  on.forEach(a => { if (!ach.s0.has(a.id)) ach.fresh.add(a.id); });
  const box = $("exBody"), seen = { has: id => !ach.fresh.has(id) };
  const list = A.filter(a => ach.f === "all" || (ach.f === "on") === a.on).sort((a, b) => (b.on - a.on) || (a.on ? String(b.date).localeCompare(String(a.date)) : (b.prog ? b.prog[0] / b.prog[1] : 0) - (a.prog ? a.prog[0] / a.prog[1] : 0)));
  const pct = A.length ? on.length / A.length * 100 : 0;
  box.innerHTML = `<div class="panel ach-panel">
    <div class="panel-head"><h2 class="hq">Achievements${qi("Worked out from your pulls, Collection, builds and teams, so they unlock by themselves. Pull achievements are dated by the pull that earned them; the rest by the day the app first saw them.")}</h2>
      <div class="pills" id="achF">${[["all", "All"], ["on", "Unlocked"], ["off", "Locked"]].map(([v, l]) => `<button class="pill${ach.f === v ? " on" : ""}" data-af="${v}">${l}</button>`).join("")}</div></div>
    <div class="ach-sum"><b class="wr-num">${on.length}</b><span>of ${A.length} unlocked</span><div class="track"><i style="width:${pct.toFixed(1)}%"></i></div></div>
    <div class="ach-grid">${list.map(a => { const hid = a.secret && !a.on;
      return `<div class="ach-card${a.on ? "" : " off"}${a.on && !seen.has(a.id) ? " new" : ""}">${achBadge(a)}
        <div class="ach-t"><b>${hid ? "Secret achievement" : esc(a.t)}</b><span>${hid ? "Keep playing to find out" : esc(a.d)}</span>
          ${a.on ? `<small>${a.date ? "Unlocked " + esc(ymd(a.date)) : "Unlocked"}</small>` : a.prog && !hid ? `<div class="ach-prog"><div class="track"><i style="width:${Math.min(100, a.prog[0] / a.prog[1] * 100).toFixed(1)}%"></i></div><small>${fmt(Math.min(a.prog[0], a.prog[1]))} / ${fmt(a.prog[1])}</small></div>` : ""}</div>
        ${a.on && !seen.has(a.id) ? `<span class="ach-new">New</span>` : ""}</div>`; }).join("")}</div></div>`;
  if (fresh) { playMotion(box, null); popIn(box.querySelectorAll(".ach-card")); }
  box.querySelectorAll("[data-af]").forEach(b => b.onclick = () => { ach.f = b.dataset.af; renderAch(true); });
  store.set("wuwa.achSeen", JSON.stringify(on.map(a => a.id)));
}
// a dot on Extras (and on the Achievements tab) while something new is unlocked
let _achT = 0;
function achDot() {
  clearTimeout(_achT);
  _achT = setTimeout(() => {
    let n = 0; try { const s = new Set(achSeen()); n = achList().filter(a => a.on && !s.has(a.id)).length; } catch (e) { }
    if (state.view === "extras" && ex.t === "ach") n = 0;
    const a = document.querySelector('.nav a[data-view="extras"]'); if (a) a.classList.toggle("upd", n > 0);
    const p = $("exTabs") && $("exTabs").querySelector('[data-t="ach"]'); if (p) p.classList.toggle("dot", n > 0);
  }, 400);
}
$("exTabs").querySelectorAll(".pill").forEach(b => b.onclick = () => exGo(b.dataset.t));
// the Extras link in the top bar opens a menu of its tabs, like Echoes
(() => {
  const a = document.querySelector('.nav a[data-view="extras"]'), pop = $("exNavPop");
  if (!a || !pop) return;
  pop.innerHTML = EX_TABS.map(([t, l]) => `<button type="button" class="np-it" role="menuitem" data-xt="${t}">${esc(l)}</button>`).join("");
  let t = 0;
  const isOpen = () => pop.classList.contains("open");
  const open = () => {
    clearTimeout(t);
    pop.querySelectorAll(".np-it").forEach(b => b.classList.toggle("on", state.view === "extras" && b.dataset.xt === ex.t));
    const r = a.getBoundingClientRect();
    pop.style.top = Math.round(r.bottom + 4) + "px";
    pop.style.left = Math.round(Math.max(8, Math.min(innerWidth - pop.offsetWidth - 8, r.left))) + "px";
    pop.classList.add("open"); a.classList.add("dd-open"); a.setAttribute("aria-expanded", "true");
  };
  const close = (d = 140) => { clearTimeout(t); t = setTimeout(() => { pop.classList.remove("open"); a.classList.remove("dd-open"); a.setAttribute("aria-expanded", "false"); }, d); };
  a.setAttribute("aria-haspopup", "menu"); a.setAttribute("aria-expanded", "false");
  a.addEventListener("mouseenter", open); a.addEventListener("mouseleave", () => close());
  pop.addEventListener("mouseenter", () => clearTimeout(t)); pop.addEventListener("mouseleave", () => close());
  a.addEventListener("click", () => close(0));
  a.addEventListener("keydown", e => {
    if (e.key === "ArrowDown") { e.preventDefault(); open(); pop.querySelector(".np-it").focus(); }
    else if (e.key === "Escape") close(0);
  });
  pop.addEventListener("keydown", e => {
    const L = [...pop.querySelectorAll(".np-it")], i = L.indexOf(document.activeElement);
    if (e.key === "ArrowDown" || e.key === "ArrowUp") { e.preventDefault(); L[(i + (e.key === "ArrowDown" ? 1 : L.length - 1)) % L.length].focus(); }
    else if (e.key === "Escape" || e.key === "Tab") { close(0); a.focus(); if (e.key === "Tab") e.preventDefault(); }
  });
  pop.addEventListener("focusout", e => { if (!pop.contains(e.relatedTarget)) close(0); });
  pop.addEventListener("click", e => {
    const b = e.target.closest("[data-xt]"); if (!b) return;
    close(0);
    if (state.view === "extras") { exGo(b.dataset.xt); scrollTo({ top: 0, behavior: REDUCED ? "auto" : "smooth" }); }
    else location.hash = "#extras/" + b.dataset.xt;
  });
  addEventListener("scroll", () => { if (isOpen()) close(0); }, { passive: true });
  addEventListener("resize", () => { if (isOpen()) close(0); });
})();
// ================================================================== Quick search (Ctrl+K or /): jump to any page, tab, resonator or weapon
const QS_SVG = {
  page: '<path d="M4 5.5h16M4 12h16M4 18.5h10" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>',
  act: '<path d="M13 2.5 4.5 13.5H12l-1 8 8.5-11H12Z"/>',
  wpn: '<path d="M14.5 3.5h6v6L10 20l-2-2-2.5 2.5-1-1L7 17l-2-2ZM12.5 9.5l2 2" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>',
  find: '<circle cx="11" cy="11" r="6.5" fill="none" stroke="currentColor" stroke-width="2.2"/><path d="m16 16 4.5 4.5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
};
const qsIco = k => `<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">${QS_SVG[k]}</svg>`;
const qs = { q: "", i: 0, list: [] };
function qsIndex() {
  const L = [], page = (t, s, go, kw) => L.push({ t, s, k: "Page", ic: "page", go, kw: kw || "" });
  const hash = h => () => { location.hash = h; };
  page("Home", "What's on now and your account", hash("#home"));
  page("Pull Tracker", "Pity, luck and Convene history", hash("#tracker"), "pulls pity history luck convene");
  page("Planner", "Pull plans and odds", hash("#planner"), "astrite plan odds goal");
  page("Redemption codes", "Planner", hash("#planner/codes"), "codes redeem");
  page("Collection", "Resonators and weapons", hash("#collection"), "roster chains");
  page("Inventory", "Collection: Astrites, Lunite, Tides and Corals", hash("#collection/inv"), "astrite lunite coral tides currency");
  $("ecTabs").querySelectorAll(".pill").forEach(b => page(b.textContent, "Echoes", hash("#echoes/" + b.dataset.t), "echoes"));
  page("Bag", "Echoes you own but aren't wearing", hash("#echoes/bag"), "echoes bag spare");
  page("Teams", "Focus next and your teams", hash("#teams"), "team comps");
  EX_TABS.forEach(([t, l]) => page(l, "Extras", hash("#extras/" + t), "extras fun"));
  L.push({ t: "Convene \u00d710", s: "Convene Simulator", k: "Action", ic: "act", kw: "simulator pull gacha ten", go: () => { location.hash = "#extras/sim"; setTimeout(() => simPull(10), 120); } });
  L.push({ t: "Compare builds", s: "Two builds side by side", k: "Action", ic: "act", kw: "compare versus vs side by side setup snapshot", go: () => vsOpen(state.view === "build" ? bld.key : "") });
  L.push({ t: "Echoes from screenshots", s: "Paste, drop or pick them", k: "Action", ic: "act", kw: "import ocr screenshot picture echo bag", go: () => eiOpen(null, state.view === "build" && bld.edit ? "build" : "bag") });
  L.push({ t: "What's new", s: "This version's changes", k: "Action", ic: "act", kw: "changelog update news", go: () => wnOpen() });
  collItems().filter(x => x.count > 0).forEach(x => {
    if (x.weapon) L.push({ t: x.name, s: `R${wRank(x)}${DOT}${x.q}${STAR} weapon`, k: "Weapon", ic: "wpn", img: ICONS[x.name], kw: "weapon",
      go: () => { coll.kind = "wp"; coll.q = x.name; location.hash = "#collection"; setTimeout(() => { const i = $("coSearch"); if (i) i.value = x.name; renderCollection(); }, 60); } });
    else L.push({ t: x.name, s: [`S${Math.min(6, x.count - 1)}`, x.el || elOf(x.name), BUILDS[x.k] ? "Build" : "No build yet"].filter(Boolean).join(DOT), k: "Resonator", img: ICONS[x.name] || resPic(x.name), kw: "resonator build " + (x.el || elOf(x.name)), go: hash("#build/" + x.k) });
  });
  return L;
}
// best first: the whole name, then the start of it, then the start of a word, then anywhere, then letters in order
function qsScore(x, q) {
  const t = x.t.toLowerCase(), all = (t + " " + x.s + " " + x.kw).toLowerCase();
  if (t === q) return 100;
  if (t.startsWith(q)) return 90 - t.length / 100;
  if (new RegExp("\\b" + q.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).test(t)) return 75;
  if (t.includes(q)) return 60;
  if (q.split(/\s+/).every(w => all.includes(w))) return 45;
  let i = 0; for (const c of t) if (c === q[i]) i++;
  return i === q.length && q.length > 1 ? 20 : 0;
}
const qsRecent = () => { try { return JSON.parse(store.get("wuwa.qsRecent") || "[]"); } catch (e) { return []; } };
function qsRender() {
  const q = qs.q.trim().toLowerCase(), I = qs.all || (qs.all = qsIndex());
  let list, head = "";
  if (!q) {
    const R = qsRecent().map(t => I.find(x => x.k + ":" + x.t === t)).filter(Boolean).slice(0, 5);
    list = R.concat(I.filter(x => x.k === "Page" && !R.includes(x)).slice(0, 8 - R.length));
    head = R.length ? "Recent" : "Pages";
  } else {
    const sc = I.map(x => [x, qsScore(x, q)]), real = sc.some(p => p[1] >= 45);
    list = sc.filter(p => p[1] >= (real ? 45 : 1)).sort((a, b) => b[1] - a[1] || a[0].t.localeCompare(b[0].t)).slice(0, 40).map(p => p[0]);
  }
  qs.list = list; qs.i = Math.min(qs.i, Math.max(0, list.length - 1));
  const mark = t => { if (!q) return esc(t); const i = t.toLowerCase().indexOf(q); return i < 0 ? esc(t) : esc(t.slice(0, i)) + "<mark>" + esc(t.slice(i, i + q.length)) + "</mark>" + esc(t.slice(i + q.length)); };
  $("qsList").innerHTML = (head ? `<div class="qs-head">${head}</div>` : "") + (list.length ? list.map((x, i) => `<button type="button" class="qs-it${i === qs.i ? " on" : ""}" data-qi="${i}" role="option" aria-selected="${i === qs.i}">
      <span class="qs-ic${x.img ? " pic" : ""}">${x.img ? `<img src="${esc(x.img)}" alt="">` : qsIco(x.ic || "page")}</span>
      <span class="qs-t"><b>${mark(x.t)}</b><small>${esc(x.s)}</small></span><span class="qs-k">${x.k}</span></button>`).join("")
    : `<div class="qs-none">Nothing matches &ldquo;${esc(qs.q)}&rdquo;</div>`);
}
function qsOpen() {
  const m = $("qsModal"); if (!m.hidden) return;
  qs.q = ""; qs.i = 0; qs.all = null; $("qsInp").value = "";
  m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  qsRender(); setTimeout(() => $("qsInp").focus(), 0);
}
function qsClose() {
  const m = $("qsModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 160);
}
function qsGo(i) {
  const x = qs.list[i]; if (!x) return;
  const key = x.k + ":" + x.t, R = qsRecent().filter(t => t !== key); R.unshift(key);
  store.set("wuwa.qsRecent", JSON.stringify(R.slice(0, 6)));
  qsClose(); x.go();
}
$("qsInp").addEventListener("input", e => { qs.q = e.target.value; qs.i = 0; qsRender(); $("qsList").scrollTop = 0; });
$("qsInp").addEventListener("keydown", e => {
  if (e.key === "ArrowDown" || e.key === "ArrowUp") {
    e.preventDefault(); if (!qs.list.length) return;
    qs.i = (qs.i + (e.key === "ArrowDown" ? 1 : qs.list.length - 1)) % qs.list.length;
    $("qsList").querySelectorAll(".qs-it").forEach((b, i) => { b.classList.toggle("on", i === qs.i); b.setAttribute("aria-selected", i === qs.i); if (i === qs.i) b.scrollIntoView({ block: "nearest" }); });
  } else if (e.key === "Enter") { e.preventDefault(); qsGo(qs.i); }
});
$("qsList").addEventListener("click", e => { const b = e.target.closest("[data-qi]"); if (b) qsGo(+b.dataset.qi); });
$("qsList").addEventListener("mousemove", e => {
  const b = e.target.closest("[data-qi]"); if (!b || +b.dataset.qi === qs.i) return;
  qs.i = +b.dataset.qi; $("qsList").querySelectorAll(".qs-it").forEach((x, i) => x.classList.toggle("on", i === qs.i));
});
$("qsModal").addEventListener("click", e => { if (e.target === $("qsModal")) qsClose(); });
$("qsBtn").onclick = qsOpen;
document.addEventListener("keydown", e => {
  const typing = /^(INPUT|TEXTAREA|SELECT)$/.test(document.activeElement && document.activeElement.tagName) || (document.activeElement && document.activeElement.isContentEditable);
  if ((e.ctrlKey || e.metaKey) && !e.altKey && e.key.toLowerCase() === "k") { e.preventDefault(); if ($("qsModal").hidden) qsOpen(); else qsClose(); }
  else if (e.key === "/" && !typing && $("qsModal").hidden && $("cfModal").hidden) { e.preventDefault(); qsOpen(); }
  else if (e.key === "Escape" && !$("qsModal").hidden) { e.stopImmediatePropagation(); qsClose(); }
}, true);

// ================================================================== What's new: shown once after an update, and from the footer or quick search
// each item: [title, text, link, kind]; kind is "new", "imp" (improved) or "fix" (fixed)
const WN_KIND = { new: ["New"], imp: ["Improved"], fix: ["Fixed"] };
const wnSvg = d => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + d + '</svg>';
const WN_ICON = {
  new: wnSvg('<path d="M12 3l1.9 5.1L19 10l-5.1 1.9L12 17l-1.9-5.1L5 10l5.1-1.9z"/><path d="M19 15v4M17 17h4"/>'),
  imp: wnSvg('<path d="m3 17 6-6 4 4 8-8"/><path d="M14 7h7v7"/>'),
  fix: wnSvg('<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.8-3.8a6 6 0 0 1-7.9 7.9l-6.9 6.9a2.1 2.1 0 0 1-3-3l6.9-6.9a6 6 0 0 1 7.9-7.9z"/>')
};
const WHATS_NEW = [
  { v: "1.4.6", items: [
    ["Save to PC in every browser", "Your builds, Collection edits, plans and settings are saved to the wuwa-data folder in Firefox too, and Chrome and Edge no longer ask you to pick the folder. A small helper does it: run-wuwa.bat starts it hidden, and it stops by itself a few minutes after you close the page.", "", "new"],
    ["Rarity pill lined up", "In Best Builds, the hover card's rarity pill starts at the left edge like the stats under it.", "#echoes", "fix"],
  ] },
  { v: "1.4.5", items: [
    ["Save to PC works the first time", "Picking the wuwa-data folder on a new install no longer shows an \"Unexpected end of JSON input\" error. Before, it only started saving after the page was opened again.", "", "fix"],
  ] },
  { v: "1.4.4", items: [
    ["Featured banners, one at a time", "The Tracker's Featured Resonator and Featured Weapon cards show each featured unit by itself, taking turns every few seconds, with each weapon next to the resonator it's made for. Hover to pause, or click the dots to pick one.", "#tracker", "new"],
    ["Fits laptop screens", "Pages use the width of a laptop screen instead of a narrow strip in the middle, and the top bar no longer pushes the profile button off the edge.", "", "fix"],
  ] },
  { v: "1.4.3", items: [
    ["Suits: only who uses the set", "In the Bag, Suits now lists only resonators whose build or build guide uses the echo's Sonata set, and the grade under each echo follows the same rule.", "#echoes/bag", "imp"],
    ["Wrapped shows its numbers right away", "Opening WuWa Wrapped the first time no longer leaves its numbers at 0 until you switch years.", "#extras/wrap", "fix"],
    ["Free selector pulls count as free", "The Giveback Event Convene (the free 5\u2726 selector) no longer adds Astrites to your totals, and its banner skips the pity countdowns that don't apply to it.", "#tracker", "fix"],
    ["Novice Convene hard pity", "Its \"pulls until hard pity\" now counts down from 50, its real limit.", "#tracker", "fix"],
  ] },
  { v: "1.4.2", items: [
    ["Iuno's build, checked again", "Her weapons, Sonata sets, main stats, substats, skill order and stat goals now follow a second guide: Energy Regen first until 125%, Crown of Valor with any of four 2-piece sets, and the always-available weapons ranked too.", "#build/iuno"],
    ["Equally good sets", "Sonata sets rated the same now count as equally good, and up to six options are listed.", ""],
    ["Screenshot, paste, repeat", "On a build page, each Ctrl+V goes to the next echo slot: paste all five, check them, then Save all. Enter saves the one on screen, and \"Save right away when sure\" saves clean reads without waiting.", ""],
    ["Echoes below +25 read right", "The flat ATK or HP under the main stat is no longer taken for a substat on lower-level echoes, and numbers like 2,280 are read correctly.", ""],
    ["Extras", "WuWa Wrapped (your year in pulls, with a picture to share), a Convene Simulator with the real odds, and Achievements.", "#extras"],
    ["Luck against other players", "The Tracker's 5\u2726 Luck Rating says how many players you're luckier than, from the official odds.", "#tracker"],
    ["Echoes from screenshots", "Paste a screenshot of an echo (Ctrl+V), drop it or pick it: its stats are read for you, you check them, then save it to the Bag or a build.", "#echoes/bag"],
    ["Compare builds", "Two builds side by side, or one build now against a setup you saved before changing its echoes (with the damage difference). On a build page, or right-click a resonator.", ""],
    ["Right-click menu", "Right-click a resonator or weapon picture: open their build, their teams, compare, find it in Collection or copy the name. Shift + right-click gives the browser's menu.", ""],
    ["Pity bar", "Each banner card on the Tracker shows where you are on the way to 80, with the soft-pity stretch shaded. Point at the card for the odds of your next pull and ten-pull.", "#tracker"],
    ["Hover cards", "Point at any resonator, weapon or echo to see who or what it is: chain, weapon, echo grade, stats and substats.", ""],
    ["Quick search", "Press Ctrl+K (or /) anywhere to jump to a page, a resonator's build or a weapon.", ""],
    ["What to pull next", "Your next copies ranked by the damage they add, supports by what they do for the team.", "#planner"],
    ["Echoes", "A Bag for echoes you aren't wearing, the Transducer, the Swap Finder, and an Echoes menu in the top bar.", "#echoes"],
    ["Rover, one element at a time", "Each Rover element has its own Resonance Chain in the Collection.", "#collection"],
    ["Teams and banners", "Filter Your teams by resonator, and hover a banner on the Tracker to see who's on it.", "#teams"],
    ["Better on phones", "Pages fit small screens: tabs, tables and cards no longer run off the side.", ""]
  ] }
];
function wnOpen() {
  const W = WHATS_NEW[0];
  $("wnHead").innerHTML = `What's new <span class="wn-v">${esc(W.v)}</span>`;
  $("wnBody").innerHTML = `<div class="wn-list">${W.items.map(([t, d, h, k], i) => `<${h ? `a href="${h}"` : "div"} class="wn-it${WN_KIND[k] ? " k-" + k : ""}" style="--i:${i}">${WN_KIND[k] ? `<span class="wn-ic">${WN_ICON[k]}</span><span><span class="wn-h"><b>${esc(t)}</b><span class="wn-tag">${WN_KIND[k][0]}</span></span>` : `<span class="wn-n">${i + 1}</span><span><b>${esc(t)}</b>`}<small>${esc(d)}</small></span>${h ? `<svg class="wn-go" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m9 6 6 6-6 6"/></svg>` : ""}</${h ? "a" : "div"}>`).join("")}</div>
    <div class="wn-foot"><button class="btn-pri" type="button" data-close>Got it</button></div>`;
  const m = $("wnModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  store.set("wuwa.seenVer", W.v);
  setTimeout(() => { const b = m.querySelector(".wn-foot .btn-pri"); if (b) b.focus(); }, 0);
}
function wnClose() {
  const m = $("wnModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
$("wnModal").addEventListener("click", e => { if (e.target === $("wnModal") || e.target.closest("[data-close]") || e.target.closest("a.wn-it")) wnClose(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("wnModal").hidden) wnClose(); });
document.addEventListener("click", e => { if (e.target.closest("[data-wn]")) { e.preventDefault(); wnOpen(); } });
// once per version, a moment after the page opens; someone opening the app for the first time sees the welcome instead
setTimeout(() => {
  const seen = store.get("wuwa.seenVer");
  if (seen === WHATS_NEW[0].v) return;
  if (!seen && !pools.length && !Object.keys(BUILDS).length) { store.set("wuwa.seenVer", WHATS_NEW[0].v); return; }
  wnOpen();
}, 900);
// ================================================================== Echoes from screenshots: paste (Ctrl+V), drop or pick them, check what was read, save
// The picture never leaves this PC: the text reader (Tesseract.js, downloaded once and kept by the browser) runs on the page itself.
const EI_CAM = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 8.5h3l1.6-2.5h6.8L17 8.5h3a1 1 0 0 1 1 1V18a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V9.5a1 1 0 0 1 1-1Z"/><circle cx="12" cy="13.2" r="3.4"/></svg>';
// list: the pictures waiting, each with where it goes (dest, key, slot). dest / key / slot: where the next picture goes.
const ei = { list: [], i: 0, dest: "bag", key: "", slot: 0, prog: 0, msg: "", big: false, auto: store.get("wuwa.eiAuto") === "1" };
function eiLoadOcr() {
  if (eiLoadOcr.p) return eiLoadOcr.p;
  eiLoadOcr.p = new Promise((res, rej) => {
    if (window.Tesseract) return res(window.Tesseract);
    const s = document.createElement("script");
    s.src = "https://cdn.jsdelivr.net/npm/tesseract.js@5/dist/tesseract.min.js"; s.async = true;
    s.onload = () => window.Tesseract ? res(window.Tesseract) : rej(new Error("reader missing"));
    s.onerror = () => rej(new Error("offline"));
    document.head.appendChild(s);
  }).then(T => T.createWorker("eng", 1, { logger: m => {
    if (!m || typeof m.progress !== "number") return;
    ei.prog = m.progress; ei.msg = /recogniz/i.test(m.status || "") ? "Reading the screenshot" : "Getting the text reader ready (only the first time)";
    const b = $("eiProg"); if (b) { b.style.width = Math.round(ei.prog * 100) + "%"; const t = $("eiProgT"); if (t) t.textContent = ei.msg; }
  } }));
  eiLoadOcr.p.catch(() => { eiLoadOcr.p = null; });
  return eiLoadOcr.p;
}
// bigger, grey, dark text on light: what the reader is best at
function eiPrep(url) {
  return new Promise((res, rej) => {
    const im = new Image();
    im.onload = () => {
      const sc = Math.max(1, Math.min(3, 1800 / im.naturalWidth)), w = Math.round(im.naturalWidth * sc), h = Math.round(im.naturalHeight * sc);
      const cv = document.createElement("canvas"); cv.width = w; cv.height = h;
      const cx = cv.getContext("2d"); cx.imageSmoothingQuality = "high"; cx.drawImage(im, 0, 0, w, h);
      const d = cx.getImageData(0, 0, w, h), p = d.data; let sum = 0;
      for (let i = 0; i < p.length; i += 4) { const l = .299 * p[i] + .587 * p[i + 1] + .114 * p[i + 2]; p[i] = l; sum += l; }
      const inv = sum / (p.length / 4) < 128;
      for (let i = 0; i < p.length; i += 4) { let l = p[i]; if (inv) l = 255 - l; l = Math.max(0, Math.min(255, (l - 128) * 1.5 + 128)); p[i] = p[i + 1] = p[i + 2] = l; }
      cx.putImageData(d, 0, 0); res(cv);
    };
    im.onerror = () => rej(new Error("not a picture"));
    im.src = url;
  });
}
// ---- turning the text into an echo
const eiNorm = s => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
function eiSim(a, b) {   // 0..1, how alike two names are (edit distance)
  if (!a || !b) return 0; if (a === b) return 1;
  const m = a.length, n = b.length, d = Array.from({ length: n + 1 }, (_, j) => j);
  for (let i = 1; i <= m; i++) { let pr = d[0]; d[0] = i; for (let j = 1; j <= n; j++) { const t = d[j]; d[j] = Math.min(d[j] + 1, d[j - 1] + 1, pr + (a[i - 1] === b[j - 1] ? 0 : 1)); pr = t; } }
  return 1 - d[n] / Math.max(m, n);
}
function eiBest(lines, names) {
  let best = null, sc = 0;
  names.forEach(n => {
    const k = eiNorm(n); if (k.length < 4) return;
    lines.forEach(l => {
      const t = eiNorm(l); if (t.length < 3) return;
      const s = t.includes(k) ? 1 : eiSim(t, k);
      if (s > sc || (s === sc && best && k.length > eiNorm(best).length)) { sc = s; best = n; }   // a tie goes to the longer name (Nightmare: X over X)
    });
  });
  return sc >= .72 ? { n: best, sure: sc >= .86 } : null;
}
function eiStatKey(label, pct) {
  const t = " " + String(label).toLowerCase().replace(/[^a-z]+/g, " ") + " ";
  if (/cr[il1]t/.test(t)) return /dm|dam/.test(t) ? "cd" : "cr";
  if (/energy|regen/.test(t)) return "er";
  if (/heal/.test(t)) return "heal";
  const el = ELEMENTS.find(e => t.includes(" " + e.toLowerCase())); if (el) return "el:" + el;
  if (/basic/.test(t)) return "basic";
  if (/heavy/.test(t)) return "heavy";
  if (/libera/.test(t)) return "lib";
  if (/skill/.test(t)) return "skill";
  if (/ atk |attack| at k /.test(t)) return pct ? "atkP" : "atkF";
  if (/ hp | h p /.test(t)) return pct ? "hpP" : "hpF";
  if (/ def /.test(t)) return pct ? "defP" : "defF";
  return "";
}
function eiParse(text) {
  const lines = String(text || "").split(/\n+/).map(l => l.trim().replace(/(^|[\s+])[lI|](?=\d)/g, "$11").replace(/(\d)[oO](?=[\d.%])/g, "$10").replace(/(\d)[,.](\d{3})(?!\d)/g, "$1$2").replace(/(\d),(?=\d%\s*$)/, "$1.")).filter(Boolean);
  const warn = new Set(), stats = [];
  let cost = 0, lv = 25;
  lines.forEach(l => {
    const c = /c[o0]st\D{0,3}([134])\b/i.exec(l); if (c && !cost) cost = +c[1];
    const v = /(?:^|\s)\+\s?(\d{1,2})\b/.exec(l); if (v && +v[1] <= 25 && !/%/.test(l)) lv = +v[1];
    const m = /^(.*?[a-z].*?)[\s:.]*([\d]{1,4}(?:[.,]\d{1,2})?)\s*(%?)\s*$/i.exec(l.replace(/[|]/g, " "));
    if (!m) return;
    const pct = !!m[3] || /[.,]/.test(m[2]), k = eiStatKey(m[1], pct);
    if (k) stats.push({ k, v: parseFloat(m[2].replace(",", ".")), pct });
  });
  const ec = eiBest(lines, echoList().map(x => x.n)), x = ec ? echoByName(ec.n) : null;
  // the fixed second main stat tells the cost when "COST" wasn't read
  // It's the flat ATK (cost 4 and 3) or flat HP (cost 1) whose size matches the echo's level: below +25 it's
  // smaller (ATK 36 on a +5 cost 3), so a fixed cut-off would take it for a substat.
  const at = c => fixVals(Object.assign(newEcho(c), { lv })).secV, fits = (v, e) => Math.abs(v - e) <= Math.max(2, e * .04);
  const secCosts = S => S.k === "hpF" ? [1] : S.k === "atkF" ? [4, 3] : [];
  let secAt = stats.findIndex((S, i) => i <= 2 && secCosts(S).some(c => (!cost || cost === c) && fits(S.v, at(c))));
  if (secAt < 0) secAt = stats.findIndex(S => (S.k === "atkF" && S.v > 60) || (S.k === "hpF" && S.v > 580));
  // the game always lists it second, right under the main stat
  if (secAt < 0 && stats.length >= 3 && secCosts(stats[1]).length && (!cost || secCosts(stats[1]).includes(cost))) secAt = 1;
  if (!cost && secAt >= 0) {
    const S = stats[secAt];
    cost = S.k === "hpF" ? 1 : Math.abs(at(4) - S.v) < Math.abs(at(3) - S.v) ? 4 : 3;
  }
  if (!cost && x) cost = x.c;
  if (!cost) { cost = 4; warn.add("cost"); }
  if (x && x.c !== cost) warn.add("echo");
  // main stat first, the fixed one second, then the substats (the game's order)
  let rest = stats.slice();
  if (secAt >= 0) rest.splice(secAt, 1);
  const okMain = k => MAINS[cost].some(([m]) => m === k);
  let main = "";
  const mi = rest.findIndex(s => okMain(s.k) && (secAt < 0 || stats.indexOf(s) < secAt));
  if (mi >= 0) { main = rest[mi].k; rest.splice(mi, 1); } else { main = MAINS[cost][0][0]; warn.add("main"); }
  const subs = [], seen = new Set();
  rest.forEach(s => {
    if (subs.length >= 5 || !ROLLS[s.k] || seen.has(s.k)) return;
    const R = ROLLS[s.k], near = R.reduce((a, b) => Math.abs(b - s.v) < Math.abs(a - s.v) ? b : a, R[0]);
    if (Math.abs(near - s.v) > (hcPct(s.k) ? .35 : 6)) warn.add("sv" + subs.length);
    seen.add(s.k); subs.push({ k: s.k, v: String(near) });
  });
  const want = Math.floor(lv / 5);
  for (let j = subs.length; j < 5; j++) { subs.push({ k: "", v: "" }); if (j < want) warn.add("sk" + j); }
  const st = eiBest(lines, SONATAS.map(s => s[0]));
  let set = st ? st.n : "";
  if (x && !set && x.s.length === 1) set = x.s[0];
  else if (x && set && !x.s.includes(set) && !st.sure) warn.add("set");
  if (!set) warn.add("set");
  if (!x) warn.add("echo"); else if (ec && !ec.sure) warn.add("echo");
  const q = fixVals(Object.assign(newEcho(cost), { lv, main, subs, set, echo: x ? x.n : "" }));
  return { q, warn, found: stats.length };
}
// ---- the window
function eiOpen(files, from) {
  const m = $("eiModal"), fresh = m.hidden;
  if (fresh && from === "build" && bld.key) { ei.dest = "build"; ei.key = bld.key; ei.slot = bld.slot || 0; }
  else if (fresh && from === "bag") ei.dest = "bag";
  if (files && files.length) eiAdd(files);
  if (m.hidden) { m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll"); }
  eiRender();
}
function eiClose() {
  const m = $("eiModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  ei.list.forEach(x => URL.revokeObjectURL(x.url)); ei.list = []; ei.i = 0; ei.big = false;
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
// where the next picture goes: the Bag, or the build's next slot nobody in the queue has taken yet
function eiTarget() {
  if (ei.dest !== "build" || !ei.key) return { dest: "bag", key: "", slot: 0 };
  const used = new Set(ei.list.filter(x => x.dest === "build" && x.key === ei.key).map(x => x.slot));
  let sl = ei.slot; for (let n = 0; n < 5 && used.has(sl); n++) sl = (sl + 1) % 5;
  ei.slot = (sl + 1) % 5;
  return { dest: "build", key: ei.key, slot: sl };
}
function eiAdd(files) {
  const add = [...files].filter(f => f && /^image\//.test(f.type));
  add.forEach(f => ei.list.push(Object.assign({ url: URL.createObjectURL(f), st: "wait" }, eiTarget())));
  if (add.length && ei.list.length > add.length) ei.i = ei.list.length - add.length;   // show the one just pasted
  eiNext();
}
const eiReady = it => it && it.st === "ok" && it.q && it.q.echo && (it.dest === "bag" || it.key);
const eiSure = it => eiReady(it) && !it.warn.size;
async function eiNext() {
  const it = ei.list.find(x => x.st === "wait"); if (!it || ei.list.some(x => x.st === "read")) return;
  it.st = "read"; ei.prog = 0; ei.msg = "Getting the text reader ready (only the first time)"; eiRender();
  try {
    const w = await eiLoadOcr(), cv = await eiPrep(it.url);
    ei.msg = "Reading the screenshot";
    const r = await w.recognize(cv);
    const P = eiParse(r && r.data && r.data.text);
    Object.assign(it, P, { st: P.found ? "ok" : "none", text: r.data.text });
    // "Save right away when sure": nothing to check, so it goes straight where it was headed
    if (ei.auto && eiSure(it)) { eiSaveItems([it]); return eiNext(); }
  } catch (e) { it.st = "err"; it.err = /offline|load/i.test(String(e && e.message)) ? "The text reader couldn't be downloaded. It needs the internet the first time." : "That picture couldn't be read."; }
  eiRender(); eiNext();
}
const EI_HELP = "Take a screenshot of an echo's details in the game: the Snipping Tool (Win+Shift+S) is enough, then press Ctrl+V here. You can also drop picture files here, several at once.\n\nFor a whole build: screenshot, Ctrl+V, screenshot, Ctrl+V... Each one goes to the next echo slot (1, 2, 3...), shown on its picture. Check them, then Save all. Enter saves the one on screen.\n\nThe picture is read on this PC and never uploaded. The text reader itself (about 4 MB) is downloaded the first time and kept by the browser.\n\nWorks with the game in English. Check what was read before saving: anything the reader wasn't sure about is marked.";
function eiRender() {
  const body = $("eiBody"); if (!body || $("eiModal").hidden) return;
  ei.i = Math.max(0, Math.min(ei.i, ei.list.length - 1));
  const it = ei.list[ei.i];
  $("eiHead").innerHTML = `Echoes from screenshots${qi(EI_HELP)}`;
  const nextT = ei.dest === "build" && ei.key ? `the next one goes to ${esc(((collItems().find(r => r.k === ei.key) || {}).name) || "")}'s echo ${ei.slot + 1}` : "the next one goes to the Bag";
  const auto = `<div class="ei-auto"><button type="button" class="sw" role="switch" aria-checked="${ei.auto}" data-eiauto><i></i><span>Save right away when sure</span></button>${qi("A screenshot read with nothing to check is saved as soon as it's read, without waiting for you. Undo is still there. Anything the reader wasn't sure about waits here for you.")}</div>`;
  const drop = `<div class="ei-dropw${it ? " sm" : ""}"><label class="ei-drop${it ? " sm" : ""}" id="eiDrop">${EI_CAM}<span><b>${it ? "Paste the next one (Ctrl+V)" : "Paste a screenshot with Ctrl+V"}</b><small>${it ? nextT : "or drop pictures here, or click to choose them"}</small></span><input type="file" accept="image/*" multiple hidden id="eiFile"></label>${auto}</div>`;
  if (!it) { body.innerHTML = drop; return; }
  const tag = x => x.dest === "build" ? String(x.slot + 1) : "Bag";
  const nav = ei.list.length > 1 ? `<div class="ei-nav">${ei.list.map((x, i) => `<button type="button" class="ei-th${i === ei.i ? " on" : ""} ${x.st}${eiSure(x) ? " sure" : eiReady(x) ? " chk" : ""}" data-eii="${i}" data-tip="${x.dest === "build" ? "Echo " + (x.slot + 1) : "Bag"}${x.q && x.q.echo ? DOT + esc(x.q.echo) : ""}${eiReady(x) && !eiSure(x) ? DOT + "has something to check" : ""}"><img src="${esc(x.url)}" alt=""><b class="ei-tag">${tag(x)}</b></button>`).join("")}</div>` : "";
  let right;
  if (it.st === "wait" || it.st === "read") right = `<div class="ei-busy"><span class="spin"></span><b id="eiProgT">${esc(it.st === "wait" ? "Waiting" : ei.msg)}</b><div class="track"><i id="eiProg" style="width:${Math.round(ei.prog * 100)}%"></i></div></div>`;
  else if (it.st === "err" || it.st === "none") right = `<div class="ei-busy"><b>${esc(it.st === "err" ? it.err : "No echo stats found in this picture.")}</b><small>${it.st === "none" ? "Crop it to the echo's details panel and try again." : ""}</small><div class="ei-btns"><button class="btn-sm" type="button" data-eiact="drop">Remove it</button>${it.st === "err" ? `<button class="btn-pri" type="button" data-eiact="retry">Try again</button>` : ""}</div></div>`;
  else right = eiForm(it);
  body.innerHTML = `${nav}<div class="ei-main"><div class="ei-pic${ei.big ? " big" : ""}" data-eiact="zoom" data-tip="${ei.big ? "Smaller" : "Bigger"}"><img src="${esc(it.url)}" alt="Your screenshot"></div><div class="ei-side">${right}</div></div>${drop}`;
}
function eiForm(it) {
  const q = it.q, W = it.warn, x = echoByName(q.echo);
  const chk = k => W.has(k) ? `<i class="ei-chk" data-tip="Check this: the reader wasn't sure">!</i>` : "";
  const echoes = echoList().filter(e => e.c === q.cost).map(e => [e.n, e.n]);
  const sets = (x && x.s.length ? x.s : SONATAS.map(s => s[0])).map(n => [n, n]);
  const fld = (lab, k, html) => `<div class="ei-f${W.has(k) ? " warn" : ""}"><span>${lab}${chk(k)}</span>${html}</div>`;
  const subs = q.subs.map((s, j) => `<div class="ei-sub${W.has("sk" + j) || W.has("sv" + j) ? " warn" : ""}">${csel(`data-eif="sk${j}" aria-label="Substat ${j + 1}"`, subOptsFor(q, j), s.k, { cls: "ei-dd" })}${csel(`data-eif="sv${j}" aria-label="Value ${j + 1}"`, rollOpts(s.k, s.v), String(s.v), { cls: "ei-dd ei-v" })}${chk("sk" + j) || chk("sv" + j)}</div>`).join("");
  const own = collItems().filter(r => !r.weapon && r.count > 0).sort((a, b) => a.name.localeCompare(b.name));
  if (it.dest === "build" && !own.some(r => r.k === it.key)) it.key = (own.find(r => BUILDS[r.k]) || own[0] || {}).k || "";
  const tb = BUILDS[it.key], tName = (own.find(r => r.k === it.key) || {}).name || "";
  const nReady = ei.list.filter(eiReady).length;
  const slotOpts = [0, 1, 2, 3, 4].map(i => { const e = tb && tb.echoes[i]; return [String(i), `Echo ${i + 1}${e && e.echo ? DOT + e.echo : tb ? DOT + "empty" : ""}`]; });
  return `<div class="ei-form">
    ${fld("Echo", "echo", csel(`data-eif="echo" aria-label="Echo"`, [["", "Pick the echo"], ...echoes], q.echo, { cls: "ei-dd", search: true, icon: v => (echoByName(v) || {}).i || "" }))}
    <div class="ei-row">${fld("Cost", "cost", `<div class="pills ei-cost">${[4, 3, 1].map(c => `<button type="button" class="pill${q.cost === c ? " on" : ""}" data-eic="${c}">${c}</button>`).join("")}</div>`)}
      ${fld("Level", "lv", csel(`data-eif="lv" aria-label="Level"`, ECHO_LV_OPTS, String(echoLv(q)), { cls: "ei-dd" }))}</div>
    ${fld("Sonata set", "set", csel(`data-eif="set" aria-label="Sonata set"`, [["", "Pick the set"], ...sets], q.set, { cls: "ei-dd", icon: v => setIconSrc(v) }))}
    ${fld("Main stat", "main", csel(`data-eif="main" aria-label="Main stat"`, MAINS[q.cost].map(([k]) => [k, STAT_LABEL[k] + DOT + fixVals(Object.assign(newEcho(q.cost), { lv: echoLv(q), main: k })).mainV]), q.main, { cls: "ei-dd" }))}
    <div class="ei-f"><span>Substats</span><div class="ei-subs">${subs}</div></div>
    <div class="ei-f"><span>Save to</span><div class="ei-dest"><div class="pills">${[["bag", "Bag"], ["build", "A build"]].map(([v, l]) => `<button type="button" class="pill${it.dest === v ? " on" : ""}" data-eid="${v}">${l}</button>`).join("")}</div>
      ${it.dest === "build" ? `${csel(`data-eif="key" aria-label="Resonator"`, own.map(r => [r.k, r.name]), it.key, { cls: "ei-dd", search: true, icon: v => { const r = own.find(z => z.k === v); return r ? ICONS[r.name] || resPic(r.name) : ""; } })}${csel(`data-eif="slot" aria-label="Slot"`, slotOpts, String(it.slot), { cls: "ei-dd" })}` : ""}</div></div>
    ${it.dest === "build" && tb && tb.echoes[it.slot] && tb.echoes[it.slot].echo ? `<p class="note">Replaces ${esc(tName)}'s ${esc(tb.echoes[it.slot].echo)}. Undo brings it back.</p>` : ""}
    <div class="ei-btns">${ei.list.length > 1 ? `<button class="btn-sm" type="button" data-eiact="drop">Skip this one</button>` : ""}${nReady > 1 ? `<button class="btn-sm go" type="button" data-eiact="all" data-tip="Saves every picture that's been read, each to its own slot">Save all ${nReady}</button>` : ""}<button class="btn-pri" type="button" data-eiact="save"${!eiReady(it) ? " disabled" : ""}>Save${it.dest === "bag" ? " to Bag" : tName ? " to " + esc(tName) : ""}<kbd>Enter</kbd></button></div>
  </div>`;
}
function eiSaveItems(L) {
  L = L.filter(eiReady); if (!L.length) return;
  const undos = [], names = new Set(); let where = "";
  L.forEach(it => {
    const q = JSON.parse(JSON.stringify(fixVals(it.q)));
    if (it.dest === "bag") {
      BAG.push(q); where = "the Bag";
      undos.push(() => { const i = BAG.indexOf(q); if (i >= 0) BAG.splice(i, 1); });
    } else {
      const r = collItems().find(x => x.k === it.key); if (!r) return;
      const key = it.key, sl = it.slot, made = !BUILDS[key]; if (made) BUILDS[key] = newBuild(roverName(key) || r.name);
      const b = BUILDS[key], prev = b.echoes[sl];
      b.echoes[sl] = q; names.add(r.name); where = L.length > 1 ? r.name + "'s build" : r.name + "'s echo " + (sl + 1);
      if (bld.key === key) bld.b = b;
      undos.push(() => { if (made) delete BUILDS[key]; else b.echoes[sl] = prev; if (bld.key === key) bld.b = BUILDS[key] || null; });
    }
    URL.revokeObjectURL(it.url); const i = ei.list.indexOf(it); if (i >= 0) { ei.list.splice(i, 1); if (ei.i > i) ei.i--; }
  });
  if (!undos.length) return;
  bagSave(); buildSave();
  if (names.size > 1) where = "their builds";
  undoBar((undos.length > 1 ? undos.length + " echoes" : (L[0].q.echo || "Echo")) + " saved to " + where, () => {
    undos.slice().reverse().forEach(f => f()); bagSave(); buildSave(); hcData.c = null; renderView();
  });
  hcData.c = null; renderView();
  if (!ei.list.length) eiClose(); else eiRender();
}
function eiSave() { eiSaveItems([ei.list[ei.i]]); }
// edits in the preview
$("eiBody").addEventListener("change", e => {
  const f = e.target.dataset && e.target.dataset.eif; if (!f) return;
  const it = ei.list[ei.i], v = e.target.value;
  // changing where this picture goes also points the next pastes there
  if (f === "key" && it) { it.key = ei.key = v; it.slot = 0; ei.slot = 1; return eiRender(); }
  if (f === "slot" && it) { it.slot = +v; if (it.key === ei.key) ei.slot = (it.slot + 1) % 5; return eiRender(); }
  if (!it || !it.q) return;
  const q = it.q; it.warn.delete(f);
  if (f === "echo") { const x = echoByName(v); q.echo = v; if (x) { if (x.c !== q.cost) { q.cost = x.c; if (!MAINS[q.cost].some(m => m[0] === q.main)) q.main = MAINS[q.cost][0][0]; } if (!x.s.includes(q.set)) q.set = x.s.length === 1 ? x.s[0] : ""; } }
  else if (f === "set") q.set = v;
  else if (f === "lv") q.lv = +v;
  else if (f === "main") q.main = v;
  else if (/^sk\d$/.test(f)) { const j = +f[2]; q.subs[j] = { k: v, v: v && ROLLS[v] ? String(ROLLS[v][ROLLS[v].length - 1]) : "" }; it.warn.delete("sv" + j); }
  else if (/^sv\d$/.test(f)) { const j = +f[2]; q.subs[j].v = v; it.warn.delete("sk" + j); }
  fixVals(q); eiRender();
});
$("eiBody").addEventListener("click", e => {
  if (e.target.closest("#eiDrop") && e.target.closest(".qi")) return;
  const it = ei.list[ei.i];
  const th = e.target.closest("[data-eii]"); if (th) { ei.i = +th.dataset.eii; return eiRender(); }
  const c = e.target.closest("[data-eic]"); if (c && it && it.q) { const q = it.q; q.cost = +c.dataset.eic; it.warn.delete("cost"); if (!MAINS[q.cost].some(m => m[0] === q.main)) q.main = MAINS[q.cost][0][0]; const x = echoByName(q.echo); if (x && x.c !== q.cost) q.echo = ""; fixVals(q); return eiRender(); }
  const d = e.target.closest("[data-eid]");
  if (d && it) {
    it.dest = ei.dest = d.dataset.eid;
    if (it.dest === "build") { if (!it.key) it.key = ei.key || (state.view === "build" && bld.key) || ""; ei.key = it.key; ei.slot = (it.slot + 1) % 5; }
    return eiRender();
  }
  const au = e.target.closest("[data-eiauto]");
  if (au) {
    ei.auto = !ei.auto; store.set("wuwa.eiAuto", ei.auto ? "1" : "0"); au.setAttribute("aria-checked", ei.auto);
    if (ei.auto) { const S = ei.list.filter(eiSure); if (S.length) eiSaveItems(S); }
    return;
  }
  const a = e.target.closest("[data-eiact]"); if (!a) return;
  const k = a.dataset.eiact;
  if (k === "save") eiSave();
  else if (k === "all") eiSaveItems(ei.list.slice());
  else if (k === "zoom") { ei.big = !ei.big; eiRender(); }
  else if (k === "drop" && it) { URL.revokeObjectURL(it.url); ei.list.splice(ei.i, 1); eiRender(); }
  else if (k === "retry" && it) { it.st = "wait"; eiNext(); }
});
$("eiBody").addEventListener("change", e => { if (e.target.id === "eiFile") { eiAdd(e.target.files); e.target.value = ""; } });
$("eiModal").addEventListener("click", e => { if (e.target === $("eiModal") || e.target.closest("[data-close]")) eiClose(); });
document.addEventListener("keydown", e => {
  if ($("eiModal").hidden || document.querySelector(".dd.open")) return;
  if (e.key === "Escape") eiClose();
  // Enter saves the one on screen (when no button or box has the keyboard)
  else if (e.key === "Enter" && !(e.target.closest && e.target.closest("button, input, textarea, .dd")) && eiReady(ei.list[ei.i])) { e.preventDefault(); eiSave(); }
});
document.addEventListener("click", e => { const b = e.target.closest("[data-eiopen]"); if (b) { e.preventDefault(); eiOpen(null, b.dataset.eiopen); } });
// Ctrl+V with a picture anywhere (not while typing in a box), or dropping picture files on the page
const eiImgs = dt => [...((dt && dt.files) || [])].filter(f => /^image\//.test(f.type));
document.addEventListener("paste", e => {
  const imgs = [...((e.clipboardData && e.clipboardData.items) || [])].filter(x => x.kind === "file" && /^image\//.test(x.type)).map(x => x.getAsFile()).filter(Boolean);
  if (!imgs.length) return;
  const typing = /^(INPUT|TEXTAREA)$/.test(document.activeElement && document.activeElement.tagName) && $("eiModal").hidden;
  if (typing) return;
  e.preventDefault(); eiOpen(imgs, state.view === "build" ? "build" : "bag");
});
document.addEventListener("dragover", e => { if (e.dataTransfer && [...e.dataTransfer.types].includes("Files")) { e.preventDefault(); document.body.classList.add("ei-drag"); } });
document.addEventListener("dragleave", e => { if (!e.relatedTarget) document.body.classList.remove("ei-drag"); });
document.addEventListener("drop", e => {
  document.body.classList.remove("ei-drag");
  const imgs = eiImgs(e.dataTransfer); if (!imgs.length) return;
  e.preventDefault(); eiOpen(imgs, state.view === "build" ? "build" : "bag");
});
// ---------- pity bar on the Tracker's banner cards: 0 to 80, the soft-pity stretch shaded, where you are now
function pityMedian() {
  if (pityMedian.v) return pityMedian.v;
  let sv = 1, p = 1; for (; p <= HARD5; p++) { sv *= 1 - rate5(p); if (sv <= .5) break; }
  return (pityMedian.v = p);
}
function pityBar(n, cap) {
  const pc = x => Math.max(0, Math.min(100, x / cap * 100)).toFixed(2) + "%", full = cap === HARD5;
  return `<div class="pbar${full && n + 1 >= SOFT_START ? " hot" : ""}" style="--p:${pc(n)};--s:${pc(SOFT_START - 1)};--m:${pc(pityMedian())}" aria-hidden="true">${full ? `<i class="pb-soft"></i><i class="pb-med"></i>` : ""}<i class="pb-fill"></i></div>`;
}
function pityTip(n, cap) {
  if (cap !== HARD5) return "";
  let s = 1; for (let i = 1; i <= 10; i++) s *= 1 - rate5(n + i);
  const pct = x => x >= .995 ? "100" : x >= .1 ? String(Math.round(x * 100)) : (x * 100).toFixed(1);
  return `<div class="bt-pity"><div><span>Next pull</span><b>${pct(rate5(n + 1))}% for a 5${STAR}</b></div><div><span>Next ten-pull</span><b>${pct(1 - s)}%</b></div>
    <small>Soft pity from pull ${SOFT_START}${DOT}half of players have one by pull ${pityMedian()}${DOT}sure by ${HARD5}</small></div>`;
}

// ---------- jump chips: long pages get a row of section buttons that follows you down
const jump = { el: null, H: [], key: "", t: 0, raf: 0 };
const JUMP_VIEWS = ["build", "planner"];
const jumpTop = () => { const t = document.querySelector(".topbar"); return t ? Math.max(0, t.getBoundingClientRect().bottom) : 0; };
const jumpLabel = h => [...h.childNodes].filter(n => n.nodeType === 3 || (n.nodeType === 1 && !n.matches(".qi, button, .dd, small, img, svg, .pills, .seg"))).map(n => n.textContent).join("").replace(/\s+/g, " ").trim();
function jumpScan() {
  const v = $("view-" + state.view);
  let H = [];
  if (v && JUMP_VIEWS.includes(state.view) && v.offsetHeight > innerHeight * 2)
    H = [...v.querySelectorAll("h3.hq, .panel > .panel-head h2, .panel > h2")].filter(h => h.offsetParent && !h.closest(".modal")).map(h => ({ h, l: jumpLabel(h), r: h.getBoundingClientRect() })).filter(x => x.l && x.l.length <= 30)
      .sort((p, q) => Math.abs(p.r.top - q.r.top) > 40 ? p.r.top - q.r.top : p.r.left - q.r.left);   // in the order they sit on the page
  const seen = new Set(); H = H.filter(x => !seen.has(x.l) && seen.add(x.l));
  if (H.length < 3) H = [];
  jump.H = H;
  if (!jump.el) {
    const el = jump.el = document.createElement("nav");
    el.className = "jump"; el.setAttribute("aria-label", "Jump to a section");
    document.body.appendChild(el);
    el.addEventListener("click", e => {
      const b = e.target.closest("[data-jmp]"), x = b && jump.H[+b.dataset.jmp]; if (!x) return;
      jump.lock = +b.dataset.jmp; clearTimeout(jump.lockT); jump.lockT = setTimeout(() => { jump.lock = null; jumpSpy(); }, 1500);
      jump.lockY = null;
      const top = x.h.getBoundingClientRect().top + scrollY - jumpTop() - el.offsetHeight - 22;
      window.scrollTo({ top: Math.max(0, top), behavior: REDUCED ? "auto" : "smooth" });
    });
  }
  const key = state.view + "|" + H.map(x => x.l).join("|");
  if (key !== jump.key) { jump.key = key; jump.el.innerHTML = `<i class="jump-ink"></i>` + H.map((x, i) => `<button type="button" data-jmp="${i}" style="--i:${i}">${esc(x.l)}</button>`).join(""); jump.a = -1; }
  jumpSpy();
}
function jumpSpy() {
  const el = jump.el; if (!el) return;
  const top = jumpTop(), v = $("view-" + state.view), head = v && v.querySelector(".page-head");
  const past = head ? head.getBoundingClientRect().bottom < top : jump.H.length && jump.H[0].h.getBoundingClientRect().top < top;
  const show = !!(jump.H.length && past && !document.body.classList.contains("noscroll"));
  el.style.top = top + 10 + "px";
  if (show && !el.classList.contains("on")) jump.a = -1;   // the highlight lands on its chip without gliding in from nowhere
  el.classList.toggle("on", show);
  if (!show) return;
  let a = 0; jump.H.forEach((x, i) => { if (x.h.getBoundingClientRect().top <= top + el.offsetHeight + 60) a = i; });
  if (innerHeight + scrollY >= document.documentElement.scrollHeight - 4) a = jump.H.length - 1;
  if (jump.lock != null && jump.H[jump.lock]) a = jump.lock;
  const ink = el.querySelector(".jump-ink"), B = el.querySelectorAll("button");
  if (ink && B[a] && (a !== jump.a || ink.offsetWidth !== B[a].offsetWidth)) {
    // the gold highlight glides from chip to chip, stretching a little on the way
    if (jump.a < 0) ink.classList.add("na");
    ink.style.width = B[a].offsetWidth + "px"; ink.style.transform = `translateX(${B[a].offsetLeft - 4}px)`;
    if (jump.a >= 0 && jump.a !== a) replayClass(ink, "mv");
    if (jump.a < 0) { void ink.offsetWidth; ink.classList.remove("na"); }
    jump.a = a;
  }
  B.forEach((b, i) => {
    b.classList.toggle("act", i === a);
    if (i === a && el.scrollWidth > el.clientWidth) {   // on a narrow screen the chip you're at stays in view
      const l = b.offsetLeft - 12, r = b.offsetLeft + b.offsetWidth + 12;
      if (l < el.scrollLeft) el.scrollLeft = l; else if (r > el.scrollLeft + el.clientWidth) el.scrollLeft = r - el.clientWidth;
    }
  });
}
addEventListener("scroll", () => {
  if (jump.raf) return;
  jump.raf = requestAnimationFrame(() => {
    jump.raf = 0;
    if (performance.now() - jump.t > 800) { jump.t = performance.now(); jumpScan(); } else jumpSpy();
  });
}, { passive: true });
addEventListener("resize", () => { jump.key = ""; jumpScan(); });
// the click's smooth scroll has landed (or you took over with the wheel or a finger): the highlight follows the page again
const jumpFree = () => { if (jump.lock == null) return; jump.lock = null; clearTimeout(jump.lockT); jumpSpy(); };
addEventListener("scrollend", jumpFree);
addEventListener("wheel", jumpFree, { passive: true });
addEventListener("touchstart", jumpFree, { passive: true });

// ---------- every page keeps its scroll position for when you come back (for this browser tab)
const scrollMem = (() => { try { return JSON.parse(sessionStorage.getItem("wuwa.scroll") || "{}"); } catch (e) { return {}; } })();
const viewKey = () => state.view === "build" ? "build/" + bld.key : state.view;
function scrollSave() {
  if (!state.view) return;
  scrollMem[viewKey()] = Math.round(scrollY);
  try { sessionStorage.setItem("wuwa.scroll", JSON.stringify(scrollMem)); } catch (e) { }
}
function scrollRestore() {
  const y = scrollMem[viewKey()] || 0;
  window.scrollTo({ top: y, behavior: "instant" });
  if (y) requestAnimationFrame(() => { if (Math.abs(scrollY - y) > 2) window.scrollTo({ top: y, behavior: "instant" }); });
}
addEventListener("pagehide", scrollSave);

// ---------- pictures shimmer softly until they've loaded
document.addEventListener("load", e => { const t = e.target; if (t && t.tagName === "IMG") t.classList.add("ld"); }, true);
document.addEventListener("error", e => { const t = e.target; if (t && t.tagName === "IMG") t.classList.add("ld"); }, true);

// ---------- right-click a resonator or weapon picture for a menu of shortcuts
const ctx = { el: null };
const CTX_ICO = {
  build: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.5 2.5-2.4-.6-.6-2.4z"/></svg>',
  teams: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18.5 14a6.5 6.5 0 0 1 3 6"/></svg>',
  vs: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 4v16M17 4v16M3 8h8M13 16h8"/></svg>',
  find: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>',
  copy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="8" y="8" width="13" height="13" rx="2"/><path d="M16 8V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h3"/></svg>'
};
const goHash = h => { if (location.hash === h) showView(h.slice(1)); else location.hash = h; };
function ctxValue(t) {
  if (!t || !t.closest || t.closest("input, textarea, [contenteditable], .dd, #tip, .ctx, .modal")) return "";
  const hc = t.closest("[data-hc]"); if (hc) return hc.dataset.hc;
  const im = t.tagName === "IMG" ? t : t.children && t.children.length <= 3 && t.offsetWidth <= 200 ? t.querySelector(":scope > img") : null;
  return im ? hcFromSrc(im.getAttribute("src")) : "";
}
function ctxClose(now) {
  const m = ctx.el; if (!m) return; ctx.el = null;
  if (now || REDUCED) { m.remove(); return; }
  m.classList.add("out"); setTimeout(() => m.remove(), 130);
}
function ctxOpen(v, x, y) {
  ctxClose(true);
  const kind = v[0], name = v.slice(2), L = [];
  if (kind === "r") {
    const rover = name === "Rover", k = rover ? "rover" : nameKey(name);
    const owned = rover || collItems().some(i => !i.weapon && i.k === k && i.count > 0);
    L.push(["build", "Open build", () => goHash("#build/" + k)]);
    const inTeam = () => { try { const own = ownedRes(); return allTeams().map(t => fitTeam(t, own)).some(t => !t.miss.length && t.mem.some(m => m.has && nameKey(m.c) === k)); } catch (e) { return false; } };
    if (owned && !rover && inTeam()) L.push(["teams", "Their teams", () => { tm.who = k; store.set("wuwa.tmWho", k); goHash("#teams"); }]);
    const bk = rover ? vsKeys().find(x => /^rover/.test(x)) : vsKeys().includes(k) ? k : "";
    if (bk) L.push(["vs", "Compare build...", () => vsOpen(bk)]);
  } else {
    L.push(["find", "Find in Collection", () => { coll.kind = "wp"; coll.q = name; goHash("#collection"); setTimeout(() => { const i = $("coSearch"); if (i) i.value = name; renderCollection(); }, 60); }]);
  }
  L.push(["copy", "Copy name", () => {
    const done = () => undoBar(`Copied "${name}"`);
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(name).then(done, () => { });
  }]);
  const pic = kind === "r" ? resPic(name) : ICONS[name];
  const m = document.createElement("div");
  m.className = "ctx"; m.setAttribute("role", "menu"); m.setAttribute("aria-label", name);
  m.innerHTML = `<div class="ctx-h">${pic ? `<img src="${esc(pic)}" alt="">` : ""}<b>${esc(name)}</b></div>` +
    L.map((it, i) => `<button type="button" role="menuitem" data-ctx="${i}">${CTX_ICO[it[0]] || ""}<span>${esc(it[1])}</span></button>`).join("");
  document.body.appendChild(m);
  const W = m.offsetWidth, H = m.offsetHeight, vw = document.documentElement.clientWidth, left = x + W + 8 > vw, up = y + H + 8 > innerHeight;
  m.style.left = Math.max(8, left ? x - W : x) + "px"; m.style.top = Math.max(8, up ? y - H : y) + "px";
  m.style.transformOrigin = (left ? "right " : "left ") + (up ? "bottom" : "top");
  m.addEventListener("click", ev => { const b = ev.target.closest("[data-ctx]"); if (!b) return; const f = L[+b.dataset.ctx][2]; ctxClose(); f(); });
  m.addEventListener("contextmenu", ev => ev.preventDefault());
  ctx.el = m;
  const tip = $("tip"); if (tip) tip.classList.remove("on");
  const f = m.querySelector("button"); if (f) f.focus({ preventScroll: true });
}
document.addEventListener("contextmenu", e => {
  if (e.shiftKey) return;   // Shift + right-click: the browser's own menu
  const v = ctxValue(e.target);
  if (!/^[rw]:./.test(v || "")) { ctxClose(); return; }
  e.preventDefault(); ctxOpen(v, e.clientX, e.clientY);
});
document.addEventListener("mousedown", e => { if (ctx.el && !ctx.el.contains(e.target)) ctxClose(); }, true);
addEventListener("scroll", () => ctxClose(), { passive: true });
addEventListener("resize", () => ctxClose());
addEventListener("blur", () => ctxClose());
document.addEventListener("keydown", e => {
  if (!ctx.el) return;
  if (e.key === "Escape") { e.preventDefault(); e.stopPropagation(); ctxClose(); return; }
  if (e.key === "ArrowDown" || e.key === "ArrowUp" || e.key === "Tab") {
    const B = [...ctx.el.querySelectorAll("button")], i = B.indexOf(document.activeElement), d = e.key === "ArrowUp" || (e.key === "Tab" && e.shiftKey) ? -1 : 1;
    e.preventDefault(); B[(i + d + B.length) % B.length].focus();
  }
}, true);

// ---------- compare two builds side by side (or one resonator's build now against a setup saved earlier)
const vs = { a: "", b: "", sa: -1, sb: -1 };   // sa / sb: -1 = their build now, else which saved setup
const vsSnaps = () => { try { return JSON.parse(store.get("wuwa.snaps") || "{}") || {}; } catch (e) { return {}; } };
const vsSnapSet = S => store.set("wuwa.snaps", JSON.stringify(S));
const vsKeys = () => Object.keys(BUILDS).filter(k => BUILDS[k] && Array.isArray(BUILDS[k].echoes) && BUILDS[k].echoes.length >= 2);
function vsSide(key, si, calc) {
  const S = vsSnaps()[key] || [], snap = si >= 0 ? S[si] : null;
  let b = snap ? snap.b : BUILDS[key];
  if (!b) return null;
  // two setups of one resonator: everything worked out from the echoes, so stats typed in from the game earlier don't hide the change
  if (calc) b = Object.assign({}, b, { stats: {} });
  const I = buildInfoFor(key, b), kit = Object.assign({}, EC.kits[nameKey(I.name)] || defaultKit(I.name), { el: I.el });
  let GR = []; try { GR = echoGrades(I, b); } catch (e) { }
  const use = GR.reduce((a, g) => a + (g ? g[2] : 0), 0) / 5, g = ECHO_GRADES.find(t => use >= t[0] - 1e-9);
  const ty = b.stats || {}, typed = k => ty[k] !== "" && ty[k] != null && isFinite(parseFloat(ty[k]));
  let C = {}; try { C = calcStats(I.name, b, I.wr, I.el); } catch (e) { }
  const st = {}; ["hp", "atk", "def", "er", "cr", "cd", "elem"].forEach(k => { const v = typed(k) ? parseFloat(ty[k]) : C[k] !== "" && C[k] != null ? parseFloat(C[k]) : NaN; st[k] = isFinite(v) ? v : null; });
  let out = 0; try { out = bOut(bParts(I.name, b, kit, I.wr), kit); } catch (e) { }
  return { key, b, I, kit, GR, use, grade: GR.some(x => x) ? [g[1], g[2], use] : null, st, out, cv: b.echoes.reduce((a, q) => a + echoCV(q), 0), snap };
}
function vsOpen(key) {
  const K = vsKeys(), S = vsSnaps();
  vs.a = key || vs.a || (state.view === "build" && bld.key) || K[0] || ""; vs.sa = -1;
  if ((S[vs.a] || []).length) { vs.b = vs.a; vs.sb = S[vs.a].length - 1; }
  else { vs.b = K.find(k => k !== vs.a) || vs.a; vs.sb = -1; }
  const m = $("vsModal");
  if (m.hidden) { m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll"); }
  vsRender(true);
}
function vsClose() {
  const m = $("vsModal"); if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing"); setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
function vsRender(fresh) {
  const box = $("vsBody"), mo = fresh ? null : snapMotion(box);
  const K = vsKeys(); [vs.a, vs.b].forEach(k => { if (k && BUILDS[k] && !K.includes(k)) K.push(k); });
  const nm = {}; K.forEach(k => { try { nm[k] = buildInfoFor(k, BUILDS[k]).name; } catch (e) { nm[k] = k; } });
  const opts = K.map(k => [k, nm[k]]).sort((x, y) => x[1].localeCompare(y[1]));
  const icon = k => resPic(/^Rover \(/.test(nm[k] || "") ? "Rover" : nm[k]);
  $("vsHead").innerHTML = `Compare builds${qi("Pick two builds to see their stats and echoes next to each other; the better number of each row is lit up.\n\nTo see if new echoes made a build better: Save this setup, change their echoes, then compare Now against the saved one. Damage only shows for two setups of the same resonator (different resonators hit in different ways).")}`;
  if (!K.length) { box.innerHTML = `<div class="empty" style="text-align:center">No builds with echoes yet. Fill in a resonator's echoes from Collection first.</div>`; return; }
  const same = vs.a === vs.b, A = vsSide(vs.a, vs.sa, same), B = vsSide(vs.b, vs.sb, same);
  const when = t => { const d = new Date(t); return d.toLocaleDateString(undefined, { day: "numeric", month: "short" }) + ", " + d.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" }); };
  const pick = (side, X) => {
    const k = side === "a" ? vs.a : vs.b, si = side === "a" ? vs.sa : vs.sb, S = vsSnaps()[k] || [];
    const sOpts = [["-1", "Now"], ...S.map((s, i) => [String(i), "Saved " + when(s.t)])];
    const wpn = X && X.b.wpn ? `<span class="vs-w">${ICONS[X.b.wpn] ? `<img src="${esc(ICONS[X.b.wpn])}" alt="">` : ""}<span>${esc(X.b.wpn)}</span><small>R${X.I.wr || 1}</small></span>` : `<span class="vs-w none">No weapon set</span>`;
    const sets = X ? (() => { const c = {}; X.b.echoes.forEach(q => { if (q.set) c[q.set] = (c[q.set] || 0) + 1; }); return Object.entries(c).filter(([, n]) => n >= 2).sort((p, q) => q[1] - p[1]).map(([s, n]) => `<span class="vs-set" data-tip="${esc(s)}">${setIconSrc(s) ? `<img src="${esc(setIconSrc(s))}" alt="">` : ""}${n}pc</span>`).join(""); })() : "";
    const rings = X ? X.b.echoes.map((q, i) => { const xi = echoByName(q.echo), g = X.GR[i]; return `<span class="bb-ec${g ? "" : " none"}" style="--g:${g ? g[1] : "var(--input)"}"${bagBlank(q) ? ` data-tip="Empty slot"` : echoTip(q)}>${xi && xi.i ? `<img src="${esc(xi.i)}" alt="">` : ""}</span>`; }).join("") : "";
    return `<div class="vs-pick ${side}">
      ${csel(`data-vs="${side}" aria-label="Resonator"`, opts, k, { icon, cls: "vs-dd" })}
      <div class="vs-sub">${csel(`data-vss="${side}" aria-label="Setup"`, sOpts, String(si), { cls: "vs-dd sm" })}${si < 0
        ? `<button type="button" class="btn-sm" data-vsave="${side}" data-tip="Keep a copy of this build as it is now, to compare against after you change it">Save this setup</button>`
        : `<button type="button" class="btn-sm" data-vdel="${side}">Remove</button>`}</div>
      ${wpn}<div class="vs-sets">${sets}</div><div class="bb-ecs vs-ecs">${rings}</div></div>`;
  };
  const f1 = x => (+x.toFixed(1)).toLocaleString() + "%";
  const ROWS = [
    ["Echo grade", X => X.grade ? X.use : null, (x, X) => `${gradePill(X.grade)}<b>${gPct(x)}%</b>`, "The average of the five echo grades, each judged for its own resonator"],
    ["Crit Value", X => X.cv || null, x => x.toFixed(1), "Crit Rate x2 + Crit DMG from the five echoes' substats"],
    ["HP", X => X.st.hp, x => fmt(Math.round(x))], ["ATK", X => X.st.atk, x => fmt(Math.round(x))], ["DEF", X => X.st.def, x => fmt(Math.round(x))],
    ["Energy Regen", X => X.st.er, f1], ["Crit Rate", X => X.st.cr, f1], ["Crit DMG", X => X.st.cd, f1],
    [same ? (A && A.I.el ? A.I.el : "Element") + " DMG" : "Element DMG", X => X.st.elem, f1]
  ];
  const row = ([l, get, show, tip]) => {
    const va = A ? get(A) : null, vb = B ? get(B) : null; if (va == null && vb == null) return "";
    const mx = Math.max(Math.abs(va || 0), Math.abs(vb || 0)) || 1, wa = va != null && vb != null && va > vb + 1e-9, wb = va != null && vb != null && vb > va + 1e-9;
    const cell = (v, X, w, s) => `<span class="vs-v ${s}${w ? " win" : ""}" style="--w:${v == null ? 0 : Math.max(3, v / mx * 100).toFixed(1)}%">${v == null ? `<em>-</em>` : show(v, X)}</span>`;
    return `<div class="vs-row">${cell(va, A, wa, "a")}<span class="vs-l"${tip ? ` data-tip="${esc(tip)}"` : ""}>${l}</span>${cell(vb, B, wb, "b")}</div>`;
  };
  let dmg = "";
  if (same && A && B && A.out > 0 && B.out > 0) {
    const d = B.out / A.out - 1, s = x => (x > 0 ? "+" : "") + (x * 100).toFixed(1) + "%";
    dmg = `<div class="vs-row vs-dmg"><span class="vs-v a${d < -1e-4 ? " win" : ""}">${d < -1e-4 ? `<b>${s(-d / (1 + d))}</b>` : `<em>-</em>`}</span><span class="vs-l" data-tip="${esc(`How much more damage one setup does than the other, worked out from their echoes, weapon and Sonata sets, with ${A.I.name}'s skill mix from their guide. For two setups of one resonator every number here is worked out the same way, so it can be a little off from the game`)}">Damage</span><span class="vs-v b${d > 1e-4 ? " win" : ""}">${d > 1e-4 ? `<b>${s(d)}</b>` : `<em>-</em>`}</span></div>`;
  }
  box.innerHTML = `<div class="vs-head">${pick("a", A)}<button type="button" class="vs-x" data-vswap data-tip="Swap sides">VS</button>${pick("b", B)}</div>
    <div class="vs-rows">${dmg}${ROWS.map(row).join("")}</div>`;
  playMotion(box, mo);
}
$("vsModal").addEventListener("click", e => {
  if (e.target === $("vsModal") || e.target.closest("[data-close]")) { vsClose(); return; }
  if (e.target.closest("[data-vswap]")) { [vs.a, vs.b, vs.sa, vs.sb] = [vs.b, vs.a, vs.sb, vs.sa]; vsRender(); return; }
  const sv = e.target.closest("[data-vsave]");
  if (sv) {
    const side = sv.dataset.vsave, k = side === "a" ? vs.a : vs.b, S = vsSnaps(), L = S[k] = S[k] || [];
    L.push({ t: Date.now(), b: JSON.parse(JSON.stringify(BUILDS[k])) }); while (L.length > 5) L.shift();
    vsSnapSet(S);
    if (side === "a") vs.sa = L.length - 1; else vs.sb = L.length - 1;
    // the other side shows them as they are now, ready for after the change
    if (side === "a") { vs.b = k; vs.sb = -1; } else { vs.a = k; vs.sa = -1; }
    vsRender(); undoBar("Setup saved. Change their echoes, then come back to compare");
    return;
  }
  const dl = e.target.closest("[data-vdel]");
  if (dl) {
    const side = dl.dataset.vdel, k = side === "a" ? vs.a : vs.b, si = side === "a" ? vs.sa : vs.sb, S = vsSnaps(), L = S[k] || [], gone = L[si];
    if (!gone) return;
    L.splice(si, 1); if (!L.length) delete S[k]; vsSnapSet(S);
    [["a", "sa"], ["b", "sb"]].forEach(([s, f]) => { if (vs[s] === k) { if (vs[f] === si) vs[f] = -1; else if (vs[f] > si) vs[f]--; } });
    vsRender();
    undoBar("Saved setup removed", () => { const S2 = vsSnaps(), L2 = S2[k] = S2[k] || []; L2.splice(Math.min(si, L2.length), 0, gone); vsSnapSet(S2); vsRender(); });
  }
});
$("vsModal").addEventListener("change", e => {
  const t = e.target;
  if (t.dataset.vs) { if (t.dataset.vs === "a") { vs.a = t.value; vs.sa = -1; } else { vs.b = t.value; vs.sb = -1; } vsRender(); }
  else if (t.dataset.vss) { if (t.dataset.vss === "a") vs.sa = +t.value; else vs.sb = +t.value; vsRender(); }
});
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("vsModal").hidden && !document.querySelector(".dd.open")) vsClose(); });
$("bdVs").addEventListener("click", () => vsOpen(bld.key));
const VIEWS = ["home", "tracker", "planner", "collection", "echoes", "teams", "extras", "build"];
function renderView() {
  if (state.view === "home") renderHome();
  else if (state.view === "planner") renderPlanner();
  else if (state.view === "collection") renderCollection();
  else if (state.view === "echoes") renderEchoPage();
  else if (state.view === "teams") renderTeams();
  else if (state.view === "extras") renderExtras();
  else if (state.view === "build") renderBuild();
}
function showView(v) {
  scrollSave();
  let [base, arg, sub] = String(v || "").split("/");
  if (base === "build") {
    if (arg === "rover") arg = roverKey(roverEls().find(e => BUILDS[roverKey(e)]) || roverEls()[0]);
    if (!arg) base = "collection";
    else if (state.view !== "build" || bld.key !== arg) bld.edit = false;
    if (arg && bld.key !== arg) { bld.key = arg; bld.b = null; bld.slot = 0; }
  }
  state.view = VIEWS.includes(base) ? base : "home";
  if (state.view !== "extras") ach.fresh = null;
  if (state.view !== "collection" && coll.edit && !collChanged()) { coll.edit = false; coll.snap = null; }
  if (state.view === "collection" && arg === "inv") { coll.kind = "inv"; history.replaceState(null, "", "#collection"); }
  if (state.view === "echoes" && ["swap", "find", "rare", "best", "td", "bag", "tune"].includes(arg)) {
    ecTab.t = arg; store.set("wuwa.ecTab", arg); history.replaceState(null, "", "#echoes");
    if (arg === "bag" && sub != null && sub !== "" && !isNaN(+sub)) bag.sel = +sub;
    if (arg === "find" && sub) { sf.hl = decodeURIComponent(sub); sf.who = ""; }
  }
  if (state.view === "extras" && EX_TABS.some(x => x[0] === arg)) { ex.t = arg; store.set("wuwa.exTab", arg); history.replaceState(null, "", "#extras"); }
  document.querySelectorAll(".view").forEach(s => s.classList.toggle("on", s.id === "view-" + state.view));
  document.querySelectorAll(".nav a").forEach(a => a.classList.toggle("on", a.dataset.view === (state.view === "build" ? "collection" : state.view)));
  moveInk(!navInk || !navInk.dataset.ready); if (navInk) navInk.dataset.ready = "1";
  renderView();
  enterView();
  scrollRestore(); setTimeout(jumpScan, 80);
  if (state.view === "tracker") requestAnimationFrame(updateMore);
  if (state.view === "planner" && arg === "codes" && $("rcPanel")) setTimeout(() => $("rcPanel").scrollIntoView({ behavior: REDUCED ? "auto" : "smooth", block: "center" }), 60);
}
window.addEventListener("hashchange", () => showView(location.hash.slice(1)));

function renderAll() {
  document.body.classList.toggle("nodata", !pools.length);
  document.body.classList.toggle("nopulls", !!DATA && !pools.length);
  renderProfBox();
  if (DATA && !pools.length) {
    const me = profCur();
    $("bootEmpty").innerHTML = `<b>No pulls for ${esc(profLabel(me))} yet${qi(me.uid
      ? `Pulls show up once the tracker has fetched them for UID ${me.uid}: open Convene > History in game on that account, then run the tracker.`
      : "Add this profile's UID (shown in game at the bottom of the screen), then open Convene > History in game on that account and run the tracker. The Collection, Echoes and Teams pages work without pulls: add the resonators you own in Collection > Edit.")}</b>
      <button class="btn-sm" type="button" data-pf-open>Manage profiles</button>`;
  }
  renderHeader(); renderBanners(); renderPanels(); renderRecent(); renderHistPool(); renderHist();
  homeChrome();
  renderView(); achDot();
  if (!motion.first && pools.length) { motion.first = true; enterView(); }
}

// ---------- saving to the PC: everything the page remembers is written to wuwa-data\saved.js, so clearing the
// browser's data loses nothing. Written by the save helper, a small server on this PC that run-wuwa.bat starts (hidden,
// works in every browser). While it isn't running, Chrome/Edge keep using a wuwa-data folder picked in older versions.
const disk = { h: null, state: "off", timer: 0, busy: false, again: false, prevDone: false, msg: "" };
function idbKV(mode, fn) {
  return new Promise((res, rej) => {
    const r = indexedDB.open("wuwa", 1);
    r.onupgradeneeded = () => r.result.createObjectStore("kv");
    r.onerror = () => rej(r.error);
    r.onsuccess = () => { const t = r.result.transaction("kv", mode), q = fn(t.objectStore("kv")); t.oncomplete = () => res(q && q.result); t.onerror = () => rej(t.error); };
  });
}
const diskStamp = () => +(localStorage.getItem("wuwa._stamp") || 0);
let diskAt = +((window.__wuwaSaved || {}).at || 0);   // when the file on the PC was last written
function diskPayload() {
  const data = {};
  for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (/^wuwa\.(?!_)/.test(k)) data[k] = localStorage.getItem(k); }
  const at = diskStamp() || Date.now();
  return { at, txt: "// WuWa Companion: your settings, Collection edits, builds and plans, written by the page.\n// The page loads it back if the browser forgets them. saved-prev.js is the copy from before your last visit.\nwindow.__wuwaSaved = " + JSON.stringify({ at, data }) + ";\n" };
}
async function diskWriteFile(name, txt) {
  const w = await (await disk.h.getFileHandle(name, { create: true })).createWritable();
  await w.write(txt); await w.close();
}
async function diskRead(name) { try { return await (await (await disk.h.getFileHandle(name)).getFile()).text(); } catch (e) { return null; } }

// the save helper: helper.js, which it writes next to this page, gives its port and a key other websites can't read
const hp = { port: 0, key: "", ok: false, busy: false, starting: 0, look: Date.now(), tick: 0 };
window.__wuwaHelper = h => {
  if (!h || !(h.port > 0) || !/^[0-9a-f]+$/.test(h.key || "")) return;
  if (h.port !== hp.port || h.key !== hp.key) { hp.port = h.port; hp.key = h.key; hp.ok = false; }
  if (!hp.ok) hpPing();
};
function hpFetch(path, opt) {
  return fetch(`http://127.0.0.1:${hp.port}${path}?k=${hp.key}`, Object.assign({ cache: "no-store" }, opt))
    .then(r => r.text().then(t => { if (!r.ok) throw new Error(t || "HTTP " + r.status); return t; }));
}
async function hpPing() {
  if (!hp.port || hp.busy) return;
  hp.busy = true;
  const was = hp.ok;
  try { hp.ok = (await hpFetch("/ping")) === "wuwa-ok"; } catch (e) { hp.ok = false; }
  hp.busy = false;
  if (hp.ok && !was) { hp.starting = 0; disk.msg = ""; disk.state = "ok"; if (diskStamp() > diskAt) diskSave(); else diskShow("ok"); }
  else if (!hp.ok && was) { hp.port = 0; hp.look = Date.now(); diskFallback(); }
}
// not connected: look for helper.js (it appears when the helper starts), every 3s for two minutes, then every 15s.
// Connected: check in every 30s, which also keeps the helper running (it stops ~5 minutes after the last check-in).
setInterval(() => {
  hp.tick++;
  if (!hp.ok && (Date.now() - hp.look < 12e4 || hp.tick % 5 === 0)) loadScript("helper.js");
}, 3000);
setInterval(() => { if (hp.ok) hpPing(); }, 30000);
document.addEventListener("visibilitychange", () => { if (document.hidden) return; if (hp.ok) hpPing(); else loadScript("helper.js"); });
loadScript("helper.js");
// start the helper from the page (the app wasn't opened with run-wuwa.bat, or the helper stopped): a wuwasave: link,
// set up by run-wuwa.bat. The browser asks once whether to open it.
function hpStart() {
  hp.starting = Date.now(); hp.look = Date.now(); disk.msg = "";
  diskShow(disk.state);
  location.href = "wuwasave://start";
  const at = hp.starting;
  setTimeout(() => {
    if (hp.ok || hp.starting !== at) return;
    hp.starting = 0;
    diskShow(disk.state, "Saving didn't start. If your browser asked whether to open WuWa Companion, allow it. Still nothing? Run run-wuwa.bat once (it sets this button up), then try again.");
  }, 20000);
}
// no helper: a folder picked in Chrome/Edge before (older versions asked for one) still works while it's allowed
async function diskFallback() {
  if (disk.h) {
    try {
      if (await disk.h.queryPermission({ mode: "readwrite" }) === "granted") { disk.state = "ok"; if (diskStamp() > diskAt) diskSave(); else diskShow("ok"); return; }
    } catch (e) { }
  }
  diskShow("off");
}
async function diskSave() {
  const viaHelper = hp.ok;
  if (!viaHelper && (!disk.h || disk.state === "off")) return;
  if (disk.busy) { disk.again = true; return; }
  disk.busy = true; diskShow("saving");
  try {
    const p = diskPayload();
    if (viaHelper) await hpFetch("/save", { method: "POST", headers: { "Content-Type": "text/plain;charset=UTF-8" }, body: p.txt });
    else {
      if (!disk.prevDone) {   // once per visit, keep the file as it was before, in case something goes wrong today
        const old = await diskRead("saved.js");
        if (old && old.length > 60) await diskWriteFile("saved-prev.js", old);
        disk.prevDone = true;
      }
      await diskWriteFile("saved.js", p.txt);
    }
    diskAt = p.at; diskShow("ok");
  } catch (e) {
    disk.busy = false;
    if (viaHelper) {   // the helper stopped: use the folder if there is one, else offer to start it again
      hp.ok = false; hp.port = 0; hp.look = Date.now(); loadScript("helper.js");
      await diskFallback();
      if (disk.state === "ok") return diskSave();
      return diskShow("off", "The save helper stopped, so your latest changes are only in this browser. Click to start it again.");
    }
    diskShow(e && e.name === "NotAllowedError" ? "off" : "err", e && e.message);
  }
  disk.busy = false;
  if (disk.again) { disk.again = false; diskSave(); }
}
window.__wuwaDirty = () => {
  if (disk.state === "ok" || disk.state === "saving" || disk.state === "err") { clearTimeout(disk.timer); disk.timer = setTimeout(diskSave, 500); }
  else diskShow(disk.state);
};
// the top bar's button: Saved to PC, Saving..., Couldn't save (click to retry), or Save to PC (click to start the helper)
function diskShow(state, msg) {
  disk.state = state; if (msg !== undefined) disk.msg = msg || "";
  const box = $("diskBox"); if (!box) return;
  const ico = `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H10l2 2.5h5.5A2.5 2.5 0 0 1 20 10v6.5a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 16.5Z"/></svg>`;
  let cls, label, tip;
  if (state === "saving") { cls = "ok"; label = "Saving\u2026"; tip = "Writing wuwa-data\\saved.js"; }
  else if (state === "err") { cls = "bad"; label = "Couldn't save \u2013 retry"; tip = "Writing saved.js failed" + (disk.msg ? ": " + disk.msg : "") + ". Click to try again."; }
  else if (state === "ok") {
    cls = "ok"; label = "Saved to PC";
    tip = "Everything is in wuwa-data\\saved.js and loads back if the browser forgets it. The copy from before this visit is saved-prev.js."
      + (hp.ok ? "\n\nA small helper writes it: it runs hidden on this PC while the app is open, and stops by itself a few minutes after you close it." : "");
  }
  else if (hp.starting) { cls = "warn"; label = "Starting\u2026"; tip = "Starting to save to your PC. If your browser asks whether to open WuWa Companion, allow it."; }
  else {
    cls = "warn"; label = "Save to PC";
    tip = "Right now your settings, Collection edits, builds and plans are only kept by this browser. Click to also save them to wuwa-data\\saved.js, so clearing the browser loses nothing.\n\nThis starts on its own when you open the app with run-wuwa.bat. The first time you click, your browser asks whether to open WuWa Companion: allow it, and tick \"Always allow\".";
  }
  if (disk.msg && state !== "err") tip = disk.msg + "\n\n" + tip;
  const html = `<button class="disk ${cls}" id="diskBtn" data-tip="${esc(tip)}">${ico}<span>${label}</span></button>`;
  if (box.innerHTML !== html) {
    const was = box.firstElementChild && box.firstElementChild.className;
    box.innerHTML = html;
    if (was && was !== `disk ${cls}`) replayClass(box.firstElementChild, "flip");
  }
  homeWelcomeSync();
}
function diskClick() {
  disk.msg = "";
  if (disk.state === "err") diskSave();
  else if (disk.state === "off" && !hp.starting) hpStart();
}
$("diskBox").addEventListener("click", e => { if (e.target.closest("#diskBtn")) diskClick(); });
(async () => {
  diskShow("off");
  if (!window.showDirectoryPicker || !window.indexedDB) return;
  try {
    const h = await idbKV("readonly", s => s.get("dir"));
    if (!h) return;
    disk.h = h;
    if (!hp.ok) await diskFallback();
  } catch (e) { }
})();

// ---------- profile switcher (top bar) and the Profiles window
function renderProfBox() {
  const P = profs(), opts = P.list.map(p => [p.id, profLabel(p)]).concat([["__manage", "Manage profiles"]]);
  const html = csel('id="prof" title="Profile"', opts, P.cur, { cls: "srv-dd prof-dd" });
  if ($("profBox").innerHTML !== html && !$("profBox").querySelector(".dd.open")) $("profBox").innerHTML = html;
}
$("profBox").addEventListener("change", e => {
  if (e.target.id !== "prof") return;
  if (e.target.value === "__manage") { $("profBox").innerHTML = ""; renderProfBox(); openProfiles(); }
  else profSwitch(e.target.value);
});
function renderProfiles() {
  const P = profs(), many = P.list.length > 1;
  $("pfHead").innerHTML = "Profiles" + qi("For more than one player on this PC. Each profile shows the pulls of the game account with its UID, and keeps its own settings, Collection edits, builds and plans. When the tracker fetches an account that has no profile yet, one is made for it.");
  $("pfBody").innerHTML = P.list.map(p => {
    const n = acctPulls(p.uid), a = acctOf(p.uid), on = p.id === P.cur;
    return `<div class="pf-row" data-id="${esc(p.id)}">
      <div class="field"><span>Name</span><input class="inp" type="text" data-pf="name" value="${esc(p.name)}" placeholder="${esc(p.uid ? "UID " + p.uid : "Name")}" maxlength="24" autocomplete="off"></div>
      <div class="field"><span>UID</span><input class="inp" type="text" data-pf="uid" value="${esc(p.uid)}" placeholder="9 digits" inputmode="numeric" maxlength="12" autocomplete="off"></div>
      <div class="pf-act">${on ? `<span class="pf-on">In use</span>` : `<button class="btn-sm" type="button" data-pf-use>Use</button>`}${many ? `<button class="btn-sm" type="button" data-pf-del>Delete</button>` : ""}</div>
      <div class="pf-meta">${a ? fmt(n) + " pulls \u00b7 updated " + esc(a.updated) : p.uid ? "No pulls fetched for this UID yet" : "No UID yet"}</div>
    </div>`;
  }).join("") + `<button class="btn-sm pf-add" type="button" id="pfAdd">+ Add profile</button>`
    + `<div class="pf-bk"><b class="hq">Backup${qi("One file with every profile's settings, builds, Collection edits and plans. Use it to move to another PC, or keep it somewhere safe.\n\nPulls aren't in it: they come from the game, and are kept in the <uid>.json files in wuwa-data.")}</b>
      <div class="pf-bk-b"><button class="btn-sm" type="button" data-bk-out>Download backup</button><button class="btn-sm" type="button" data-bk-in>Restore backup</button></div></div>`;
}
// confirm window for big, hard-to-undo actions: confirmBox({ title, text, ok }) -> Promise<true | false>
function confirmBox({ title, text, ok }) {
  const m = $("cfModal");
  $("cfHead").textContent = title; $("cfText").textContent = text; $("cfOk").textContent = ok;
  m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  setTimeout(() => m.querySelector('.cf-btns [data-cf="0"]').focus(), 0);   // Cancel has focus, so Enter can't clear by accident
  return new Promise(res => { confirmBox.done = res; });
}
function confirmEnd(yes) {
  const m = $("cfModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  const res = confirmBox.done; confirmBox.done = null; if (res) res(yes);
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
$("cfModal").addEventListener("click", e => {
  const b = e.target.closest("[data-cf]");
  if (b) confirmEnd(b.dataset.cf === "1"); else if (e.target === $("cfModal")) confirmEnd(false);
});
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("cfModal").hidden) { e.stopImmediatePropagation(); confirmEnd(false); } }, true);
// Coming next: the characters teased for one version
function openUpcoming(v) {
  const LK = (DATA && DATA.leaks) || {}, L = arr(LK.chars).filter(x => x && x.name && x.ver === v), st = (LK.rel || {})[v];
  if (!L.length) return;
  const d = st ? Math.ceil((srvToMs(st + " 00:00") - Date.now()) / 864e5) : null;
  const go = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M7 17 17 7M9 7h8v8"/></svg>';
  $("upHead").innerHTML = `Version ${esc(v)}${qi("Teased for this version: none of them are on an official banner notice yet, so what's shown here (and the order they come in) can still change. The list is checked again every time the tracker runs.")}`;
  $("upBody").innerHTML = `<p class="up-when">${st ? `Version starts <b>${esc(fmtSrv(st + " 00:00").replace(/, .*/, ""))}</b>${d > 0 ? DOT + "in " + d + " day" + (d === 1 ? "" : "s") : ""}` : "Release dates not out yet"}</p>
    <div class="up-grid">${L.map(x => {
      const pic = ICONS[x.name] || x.img, wpn = String(x.wpn || "").replace(/^Pistol$/, "Pistols");
      const ico = (k, wp) => { const p = typeIcon(k); return p ? `<img class="up-ico${wp ? " wp" : ""}" src="${esc(p)}" alt="">` : ""; };
      return `<div class="up-card">
        ${pic ? `<img class="up-pic" src="${esc(pic)}" alt="">` : `<span class="up-pic"></span>`}
        <b class="up-name">${esc(x.name)}</b>
        <span class="up-q">${x.q ? `<span style="color:var(--${x.q >= 5 ? "five" : "four"})">${x.q}${STAR}</span>` : !x.el && !wpn ? "Details not out yet" : ""}</span>
        <span class="up-tags">${x.el ? `<span class="up-tag el" style="--ec:${EL_COLOR[x.el] || "var(--fg-50)"}">${ico(x.el) || `<i class="el-dot" style="background:var(--ec)"></i>`}${esc(x.el)}</span>` : ""}${wpn ? `<span class="up-tag">${ico(wpn, 1)}${esc(wpn)}</span>` : ""}</span>
        ${x.id ? `<a class="g8-btn up-src" href="${esc(g8Url(x.id))}" target="_blank" rel="noopener"><img src="${G8_LOGO}" alt=""><span>More info</span>${go}</a>` : ""}
      </div>`; }).join("")}</div>`;
  const m = $("upModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
  popIn(m.querySelectorAll(".up-card"));
}
function closeUpcoming() {
  const m = $("upModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("click", e => { const u = e.target.closest("[data-up]"); if (u) openUpcoming(u.dataset.up); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("upModal").hidden) closeUpcoming(); });
// the echo cards act as buttons from the keyboard too
document.addEventListener("keydown", e => { const c = (e.key === "Enter" || e.key === " ") && e.target.closest && e.target.closest("[data-eedit]"); if (c) { e.preventDefault(); c.click(); } });
$("upModal").addEventListener("click", e => { if (e.target === $("upModal") || e.target.closest("[data-close]")) closeUpcoming(); });
function openProfiles() {
  renderProfiles();
  const m = $("pfModal"); m.classList.remove("closing"); m.hidden = false; document.body.classList.add("noscroll");
}
function closeProfiles() {
  const m = $("pfModal");
  if (m.hidden || m.classList.contains("closing")) return;
  document.body.classList.remove("noscroll");
  if (REDUCED) { m.hidden = true; return; }
  m.classList.add("closing");
  setTimeout(() => { m.hidden = true; m.classList.remove("closing"); }, 180);
}
document.addEventListener("click", e => { if (e.target.closest("[data-pf-open]")) openProfiles(); });
document.addEventListener("keydown", e => { if (e.key === "Escape" && !$("pfModal").hidden) closeProfiles(); });
$("pfModal").addEventListener("click", e => {
  if (e.target === $("pfModal") || e.target.closest("[data-close]")) { closeProfiles(); return; }
  if (e.target.closest("#pfAdd")) {
    profNew(""); renderProfiles(); renderProfBox();
    const rows = $("pfBody").querySelectorAll(".pf-row"), r = rows[rows.length - 1];
    popIn([r], $("pfBody")); r.querySelector('[data-pf="name"]').focus();
    return;
  }
  const row = e.target.closest(".pf-row"); if (!row) return;
  const id = row.dataset.id;
  if (e.target.closest("[data-pf-use]")) { profSwitch(id); return; }
  const del = e.target.closest("[data-pf-del]");
  if (del && armed(del, "Click again to delete")) {
    const P = profs();
    if (id === P.cur) { profSwitch(P.list.find(p => p.id !== id).id, true); return; }
    P.list = P.list.filter(p => p.id !== id); profSave(P); localStorage.removeItem("wuwa.prof." + id);
    renderProfiles(); renderProfBox();
  }
});
$("pfModal").addEventListener("input", e => {
  const inp = e.target.closest("[data-pf]"), row = inp && inp.closest(".pf-row"); if (!row) return;
  const P = profs(), p = P.list.find(x => x.id === row.dataset.id); if (!p) return;
  const meta = row.querySelector(".pf-meta");
  if (inp.dataset.pf === "name") { p.name = inp.value.trim().slice(0, 24); profSave(P); renderProfBox(); renderHeader(); return; }
  const uid = inp.value.replace(/\D/g, ""); if (uid !== inp.value) inp.value = uid;
  const twin = uid && P.list.find(x => x.id !== p.id && x.uid === uid);
  meta.classList.toggle("bad", !!twin);
  if (twin) { meta.textContent = "Profile " + profLabel(twin) + " already has this UID"; return; }
  p.uid = uid; profSave(P);
  const a = acctOf(uid);
  meta.textContent = a ? fmt(acctPulls(uid)) + " pulls \u00b7 updated " + a.updated : uid ? "No pulls fetched for this UID yet" : "No UID yet";
  inp.closest(".pf-row").querySelector('[data-pf="name"]').placeholder = uid ? "UID " + uid : "Name";
  renderProfBox();
  if (p.id === P.cur && DATA) setData(DATA);   // the pulls shown follow the UID
});

// ---------- live updates: the PowerShell script writes data.js + status.js next to this page
function setData(d) {
  if (upd.on && d && d.app && d.app.version && d.app.version !== upd.from) { sessionStorage.removeItem("wuwa.upd"); location.reload(); return; }   // the new version is in
  DATA = d;
  if (profOnData()) return;   // switching to the account that was just fetched
  computePools();
  if (!pools.some(p => p.type === state.pool)) state.pool = (pools.find(p => p.type === FEATURED_RES) || pools[0] || {}).type;
  if (state.histPool && !pools.some(p => String(p.type) === state.histPool)) state.histPool = "";
  if (plan.mine) planFromHistory();
  followG8();
  renderAll();
}
function loadScript(src) {
  const el = document.createElement("script");
  el.src = src + "?t=" + Date.now();
  el.onload = el.onerror = () => el.remove();
  document.head.appendChild(el);
}
let gotData = false, lastStatus = null, toastTimer = null;
window.__wuwaData = d => { gotData = true; if (d) setData(d); else renderAll(); };
window.__wuwaStatus = s => {
  if (!s) return;
  if (s.state === "error" && window.__wuwaLog) __wuwaLog("tracker", s.msg);
  if (upd.on) {   // progress of an update started from the page
    if (s.state === "loading" && s.msg && upd.msg !== s.msg) { upd.msg = s.msg; upd.slow = false; renderHomeUpd(); }
    else if (s.state === "error" && /^Update failed/.test(s.msg || "")) updEnd(s.msg);
    else if (s.state === "done" && /newest version/.test(s.msg || "")) updEnd("You already have the newest version");
  }
  const key = s.state + "|" + s.t + "|" + s.msg;
  if (key === lastStatus) return;
  lastStatus = key;
  const el = $("status"), msg = $("statusMsg");
  el.className = "status";
  $("loadbar").classList.toggle("on", s.state === "loading");
  $("bootMsg").textContent = s.msg || "";
  if (s.state === "loading") {
    el.classList.add("busy"); msg.textContent = s.msg || "Fetching new pulls...";
  } else if (s.state === "error") {
    if (s.t && (!DATA || DATA.t !== s.t)) loadScript("data.js");
    el.classList.add("err"); msg.textContent = s.msg || "Something went wrong";
  } else if (s.state === "done") {
    if (!DATA || DATA.t !== s.t) loadScript("data.js");   // new data is ready
    el.classList.add("ok"); msg.textContent = s.msg || "Up to date";
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { if (lastStatus === key) el.className = "status hidden"; }, 4000);
  }
  el.dataset.tip = msg.textContent;   // narrow windows show only the icon; the message is its tooltip
};
loadScript("data.js");
setInterval(() => loadScript("status.js"), 1000);
loadScript("status.js");
showView(location.hash.slice(1));
renderAll();
</script>
</body>
</html>
'@

# ---------------------------------------------------------------- wuwatracker import

function Import-WuwaTracker([string]$file, $history) {
    Write-Host "Importing $file ..." -ForegroundColor Cyan
    $j = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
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

# wuwatracker exports to import: -Import <file>, or any *wuwatracker-pulls*.json next to the script / in wuwa-data
$importFiles = @()
if ($Import) { $importFiles += (Resolve-Path -LiteralPath $Import).Path }
foreach ($dir in @($ScriptDir, $OutDir)) {
    $importFiles += @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "*wuwatracker-pulls*" -and $_.Extension -eq ".json" } |
        ForEach-Object { $_.FullName })
}
$importFiles = @($importFiles | Select-Object -Unique)
Write-Host "Looking for wuwatracker exports in: $ScriptDir ; $OutDir -> found $($importFiles.Count)" -ForegroundColor DarkGray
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
    Set-Status "error" "No convene link found. Open Convene > History in game and run again."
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
        $importNote = [string](@(Import-WuwaTracker $f $history) | Select-Object -Last 1)
        Rename-Item -LiteralPath $f -NewName ([IO.Path]::GetFileName($f) + ".imported") -ErrorAction SilentlyContinue
    } catch {
        $importNote = "Import failed: $($_.Exception.Message)"
        $script:HadError = $true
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
$stamp = Write-Report $player $history $OutDir -Fresh:([bool]$params)
$doneMsg = "Up to date"
if (-not $params) { $doneMsg = "Showing saved data (couldn't reach the game)" }
if ($importNote) { $doneMsg = "$doneMsg - $importNote" }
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
