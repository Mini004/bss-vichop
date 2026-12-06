<#
vichop-main.ps1: private-server Vic Hop, main's side. Runs in main's own Windows session, next to
main's Revo.

Why: a searcher's Revo that the hub sent into a watcher's private server reports a Vicious to main
with the public server Revo picked (the redirect happens below Revo), so main's Revo starts Roblox
for that public server (EXPERIMENTS 12-05). Moving main on after it loaded there gets Bee Swarm's
save-lock kick ("This file is still saving on the previous server", error 267), and the public
server may be gone already ("server unavailable"). Main's Revo starts RobloxPlayerBeta.exe itself
with "roblox://placeId=...&gameInstanceId=<id>" (seen 12-05; not through the roblox:// handler).
So this script watches this session's new Roblox processes: one started for a public server the
hub redirected a searcher away from in the last 10 minutes is stopped at once, before it connects,
and Roblox is started for that watcher's private server instead. Fallback: main's Roblox log shows
main joined such a public server -> open the private server (may get the 267 kick).
A Windows searcher's redirect (101-149) counts only after the hub logged it landing in the
watcher's server (12-06: one that did not get there sent main to the wrong server). After a follow,
the server main joined goes to the hub (/api/vichop/main): the panel shows whether main got there.

Links: from the hub (GET /api/link/W, the link the searchers are sent with); a file with one line
per watcher, "<number> <private server link>", is used only when the hub does not answer (numbers
as on the hub: 1 and 4 for alts 1 and 4, 51, 52 ... for outside watchers). Default
%LOCALAPPDATA%\bss\vichop-links.txt. Links and command lines are never printed.

  powershell -ExecutionPolicy Bypass -File vichop-main.ps1 -Hub https://<hub>

Actions go to %LOCALAPPDATA%\bss\main.jsonl. Stop with Ctrl+C.
#>
param(
    [Parameter(Mandatory = $true)][string]$Hub,
    [string]$Links = (Join-Path $env:LOCALAPPDATA 'bss\vichop-links.txt'),
    [int]$WithinS = 600
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Hub = $Hub.TrimEnd('/')
$Place = 1537690962
$LogDir = Join-Path $env:LOCALAPPDATA 'Roblox\logs'
$Out = Join-Path $env:LOCALAPPDATA 'bss\main.jsonl'
[void](New-Item -ItemType Directory -Force (Split-Path $Out))

# The previous version pointed roblox:// links at this script (put back on Ctrl+C, not when its
# window was closed): give them back to Roblox, this version has no -Open
$Handler = 'HKCU:\Software\Classes\roblox\shell\open\command'
$SavedOpen = Join-Path $env:LOCALAPPDATA 'bss\roblox-open.txt'
if ((Get-ItemProperty $Handler -ErrorAction SilentlyContinue).'(default)' -match 'vichop-main\.ps1' -and (Test-Path $SavedOpen)) {
    Set-Item $Handler -Value (Get-Content $SavedOpen -Raw).Trim()
    Write-Host 'roblox:// links open Roblox directly again'
}

$codes = @{}
if (Test-Path $Links) {
    foreach ($l in Get-Content $Links) {
        $m = [regex]::Match($l, '^\s*(\d{1,2})\s+\S*privateServerLinkCode=([0-9A-Za-z_-]{8,64})')
        if ($m.Success) { $codes[[int]$m.Groups[1].Value] = $m.Groups[2].Value }
    }
}
Write-Host ("watchers with a link in ${Links}: " + $(if ($codes.Count) { ($codes.Keys | Sort-Object) -join ', ' } else { 'none' }) + ' (the hub gives the links; these only if it does not answer)')

function Write-Rec($rec) { ($rec | ConvertTo-Json -Compress) | Add-Content -Encoding ascii $Out }
function Get-Hub([int]$timeout) { Invoke-RestMethod "$Hub/api/vichop" -TimeoutSec $timeout }
# The redirect that sent a searcher away from public server $job in the last $WithinS seconds
# ($null if none), in the hub's answer $d
# A Windows searcher (101-149) counts only once the hub saw it land in the watcher's server: on
# 12-06 searcher 101's Revo ended up in that very public server instead, found a Vicious there, and
# main went to the watcher's server for nothing.
function Find-Redirect($d, [string]$job) {
    @($d.events | Where-Object { $_.kind -eq 'redirect' -and $_.public -eq $job -and ($d.t - $_.t) -lt $WithinS } | Where-Object {
        $r = $_
        # within 5 min either way: a "kept" redirect (another public id Revo picked in that night) may come after the landing
        $r.searcher -lt 101 -or @($d.events | Where-Object { $_.kind -eq 'landed' -and $_.searcher -eq $r.searcher -and $_.watcher -eq $r.watcher -and [math]::Abs($_.t - $r.t) -lt 300 }).Count
    }) | Select-Object -First 1
}
# The watcher's link code: the hub's (the link the searchers are sent with), else this PC's file
function Get-Code([int]$w) {
    try { $l = [string](Invoke-RestMethod "$Hub/api/link/$w" -Headers @{ 'X-BSS' = '1' } -TimeoutSec 3) } catch { $l = '' }
    $c = [regex]::Match($l, 'privateServerLinkCode=([0-9A-Za-z_-]{8,64})').Groups[1].Value
    if ($c) { $c } else { [string]$codes[$w] }
}
function Get-PrivateUrl([string]$code) { "roblox://experiences/start?placeId=$Place&linkCode=$code" }
# Where main joined after following a redirect, for the hub's panel (main in watcher W's server, or not)
function Send-Main([string]$s) {
    try {
        Invoke-RestMethod -Method Post "$Hub/api/vichop/main" -Headers @{ 'X-BSS' = '1' } -ContentType 'application/json' `
            -Body (@{ server = $s } | ConvertTo-Json -Compress) -TimeoutSec 3 | Out-Null
    } catch { }
}

# This session's Roblox processes (other sessions' command lines are not readable anyway)
$Session = (Get-Process -Id $PID).SessionId
function Get-Games { @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $Session }) }
# The Roblox program for the private server: the stopped one's, else this user's newest (12-06: a
# Roblox that was already gone had no path, and starting with none ended this script)
function Get-RobloxExe($p) {
    if ($p.ExecutablePath) { return $p.ExecutablePath }
    (Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxPlayerBeta.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).FullName
}

# The server main's newest Roblox log joined last ('' if none)
function Get-Server {
    $f = Get-ChildItem $LogDir -Filter '*Player*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if (-not $f) { return '' }
    # Roblox keeps its log open: read it shared
    $fs = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite')
    try { $text = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
    $m = [regex]::Matches($text, "! Joining game '([0-9a-fA-F-]+)'")
    if ($m.Count) { $m[$m.Count - 1].Groups[1].Value } else { '' }
}

$d = Get-Hub 5
Write-Host "hub ok ($(@($d.watchers.PSObject.Properties).Count) watchers reporting)"
$seen = @{}; foreach ($p in Get-Games) { $seen[$p.Id] = $true }  # running before: not acted on
$priv = 0  # the Roblox this script started for a private server
$followed = $false  # a redirect was followed: the next server main joins goes to the hub
$last = Get-Server
Write-Host "main is in $(if ($last) { $last.Substring(0, 8) } else { 'no game' }); waiting for a Vicious redirect"

# One error must not end the script (main would follow nothing until someone notices)
while ($true) { try {
    Start-Sleep -Milliseconds 300
    # 1. a Roblox just started by Revo for a redirected public server: stop it before it connects
    try { $games = Get-Games } catch { $games = @() }
    foreach ($g in $games) {
        $id = $g.Id
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        $p = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        $job = [regex]::Match([string]$p.CommandLine, 'gameInstanceId=([0-9a-fA-F-]{36})').Groups[1].Value
        if (-not $job) { continue }
        try { $r = Find-Redirect (Get-Hub 2) $job } catch { Write-Host "hub unreachable: $_"; continue }
        if (-not $r) { continue }
        $w = [int]$r.watcher
        $rec = [ordered]@{ t = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); via = 'launch'; joined = $job; watcher = $w; action = '' }
        $code = Get-Code $w
        if (-not $code) {
            $rec.action = 'no link for this watcher'
            Write-Host "$(Get-Date -Format T) main is starting for $($job.Substring(0, 8)) = watcher ${w}'s night, but neither the hub nor $Links has its link"
        } else {
            Stop-Process -Id $id -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 500
            # a Roblox started earlier for this private server may still be up (Revo starting the
            # public one again): keep it; otherwise start one
            if ($priv -and (Get-Process -Id $priv -ErrorAction SilentlyContinue)) { $rec.action = 'stopped (private one already running)' }
            else {
                $priv = (Start-Process -FilePath (Get-RobloxExe $p) -ArgumentList (Get-PrivateUrl $code) -PassThru).Id
                $seen[$priv] = $true
                $rec.action = 'stopped, started watcher private server'
            }
            $followed = $true
            Write-Host "$(Get-Date -Format T) main was starting for $($job.Substring(0, 8)) (searcher alt $($r.searcher) was sent from there to watcher $w): $($rec.action)"
        }
        Write-Rec $rec
    }

    # 2. fallback: main joined a redirected public server after all (or is in a watcher's server)
    try { $s = Get-Server } catch { continue }
    if (-not $s -or $s -eq $last) { continue }
    $last = $s
    if ($followed) { Send-Main $s; $followed = $false }
    try { $d = Get-Hub 5 } catch { Write-Host "hub unreachable: $_"; continue }
    $r = Find-Redirect $d $s
    $rec = [ordered]@{ t = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); via = 'log'; joined = $s; watcher = $null; action = 'none' }
    $own = @($d.watchers.PSObject.Properties | Where-Object { $_.Value.server -eq $s }) | Select-Object -First 1
    if ($own) {
        $rec.watcher = [int]$own.Name; $rec.action = 'in watcher private server'
        Write-Host "$(Get-Date -Format T) main is in watcher $($own.Name)'s private server"
    } elseif ($r) {
        $w = [int]$r.watcher
        $rec.watcher = $w
        $code = Get-Code $w
        if ($code) {
            Start-Process (Get-PrivateUrl $code)
            $followed = $true
            $rec.action = 'opened watcher private server (after the join)'
            Write-Host "$(Get-Date -Format T) main joined $($s.Substring(0, 8)) (not caught at the start), searcher alt $($r.searcher) was sent from there to watcher ${w}: opening watcher ${w}'s private server"
        } else {
            $rec.action = 'no link for this watcher'
            Write-Host "$(Get-Date -Format T) main joined $($s.Substring(0, 8)) = watcher ${w}'s night, but neither the hub nor $Links has its link"
        }
    }
    Write-Rec $rec
} catch { Write-Host "$(Get-Date -Format T) error, going on: $_" } }
