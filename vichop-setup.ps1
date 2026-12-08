<#
vichop-setup.ps1: sets up private-server Vic Hop watchers in this Windows session (an RDP session
like macro2) and gives main their links. Double-click vichop-setup.cmd next to it; it needs
vichop-watcher.ps1 in the same folder.

In a watcher session:
  A  add a watcher: paste its private server link; the hub gives it a number (51-99) and keeps
     the link for the searchers. With Account Manager set up (R first): type the account's name
     as Account Manager lists it, and the watcher script starts that account in the server
     itself. Without: you log in to the account in the browser yourself (this script never sees
     accounts or passwords) and the browser joins the server. The watcher script restarts with
     every watcher of this session. A link that is a watcher here already is only sent to the
     hub again: how this session's watchers move to another hub (same numbers).
  J  join them all again (after a restart of the PC): one by one, in their order (with R set up:
     the watcher script does it through Account Manager instead). The watcher
     script numbers the Roblox windows in the order their games started, so the order matters.
  S  restart the watcher script.
  R  auto-rejoin through Roblox Account Manager (running in this session, accounts logged in
     there by the user, Web Server and Allow LaunchAccount on, a web password): asks that password
     (kept DPAPI-encrypted for this Windows user in ram-password.txt) and each watcher's account
     name as Account Manager lists it (vichop-ram.txt, "N account"), then restarts the watcher
     script, which starts a watcher's account again on its private server when its game is gone.
     Do it once before adding watchers: A then asks each new watcher's account name itself.
  X  remove a watcher: lists this session's watchers (account, when its game started), asks the
     number, closes that watcher's Roblox window (the one the watcher script holds for it, from
     watch-pids.txt), drops its lines here and its number on the hub, and restarts the watcher
     script with the others (before its 20-s auto-rejoin could start the account again).
  C  copy the lines for main ("N link") to the clipboard. Not needed any more: main gets each
     watcher's link from the hub; main's file is only used when the hub does not answer.
In main's session:
  P  put the lines from the clipboard into main's links file (%LOCALAPPDATA%\bss\vichop-links.txt:
     same number replaced, other lines kept), then restart main's script.

This session's watchers: %LOCALAPPDATA%\bss\vichop-watchers.txt, "N link" per line, main's format.
Links stay in these files, the clipboard and the hub; they are never printed. Roblox's own
single-window rule still applies: several windows in one session need Account Manager's Multi Roblox
turned on.
#>
param([string]$Hub = 'http://localhost:8090')
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Hub = $Hub.TrimEnd('/')
$Dir = Join-Path $env:LOCALAPPDATA 'bss'
$Mine = Join-Path $Dir 'vichop-watchers.txt'
$MainFile = Join-Path $Dir 'vichop-links.txt'
[void](New-Item -ItemType Directory -Force $Dir)
$Session = (Get-Process -Id $PID).SessionId
# the game link searchers need (bss-ctl watcher-link takes only privateServerLinkCode=)
$LinkRe = '^https://www\.roblox\.com/games/1537690962/?[^\s?]*\?privateServerLinkCode=[0-9A-Za-z_-]{8,64}$'

# "N link" lines of a file: number (as text: an [ordered] table takes an int key as a position) -> link
function Read-Lines([string]$path) {
    $m = [ordered]@{}
    if (Test-Path $path) {
        foreach ($l in Get-Content $path) { Add-Line $m $l }
    }
    $m
}

# Adds a valid "N link" line to $m, or "N" alone (a watcher taken from the running script, link
# not known here: '') (a second -match would overwrite $Matches: groups kept first)
function Add-Line($m, [string]$l) {
    if ($l -notmatch '^\s*(\d{1,2})(?:\s+(\S+))?\s*$') { return }
    $n = $Matches[1]; $link = [string]$Matches[2]
    if (-not $link -or $link -match $LinkRe) { $m[$n] = $link }
}

# Writes $new's lines into the file: a line of the same number is replaced, every other line kept
function Set-Lines([string]$path, $new) {
    $out = @(); $done = @{}
    if (Test-Path $path) {
        foreach ($l in Get-Content $path) {
            if ($l -match '^\s*(\d{1,2})(\s|$)' -and $new.Contains($Matches[1])) {
                $k = $Matches[1]
                if (-not $done[$k]) { $out += "$k $($new[$k])".Trim(); $done[$k] = 1 }
            } else { $out += $l }
        }
    }
    foreach ($k in $new.Keys) { if (-not $done[$k]) { $out += "$k $($new[$k])".Trim() } }
    Set-Content -Path $path -Encoding ascii -Value $out
}

function Get-Games { @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $Session }) }

function Send-Hub([string]$path, [string]$link) {
    Invoke-RestMethod -Method Post "$Hub$path" -Headers @{ 'X-BSS' = '1' } -ContentType 'application/json' `
        -Body (@{ link = $link } | ConvertTo-Json -Compress) -TimeoutSec 15
}

# Stops this session's copy of a script (its command line has no links)
function Stop-Script([string]$file) {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.SessionId -eq $Session -and $_.ProcessId -ne $PID -and [string]$_.CommandLine -match [regex]::Escape($file) } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Restart-Script([string]$file, [string[]]$a) {
    Stop-Script $file
    Start-Process powershell -ArgumentList (@('-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $PSScriptRoot $file)`"") + $a)
    Write-Host "$file started in its own window."
}

function Start-Watchers {
    $m = Read-Lines $Mine
    if (-not $m.Count) { Write-Host 'No watchers here yet: A adds one.'; return }
    Restart-Script 'vichop-watcher.ps1' @('-Watchers', ($m.Keys -join ','), '-Hub', $Hub)
}

# The account is logged in by the user; the browser's join starts Roblox on that account
function Join-Watcher([string]$n, [string]$link) {
    Write-Host ''
    Write-Host "Watcher ${n}: in the browser, log in to (or switch to) the Roblox account for watcher $n."
    Start-Process 'https://www.roblox.com/login'
    [void](Read-Host 'Press Enter once that account is logged in')
    $before = @(Get-Games | ForEach-Object { $_.Id })
    Start-Process $link
    Write-Host 'The browser opens the private server: let it open Roblox (click Join if it asks). Waiting for the game...'
    for ($i = 0; $i -lt 90; $i++) {
        Start-Sleep -Seconds 2
        $now = @(Get-Games | ForEach-Object { $_.Id })
        if (@($now | Where-Object { $before -notcontains $_ }).Count) {
            $gone = @($before | Where-Object { $now -notcontains $_ }).Count
            if ($gone) { Write-Host "  $gone earlier Roblox window(s) closed: is Multi Roblox on in Account Manager's Settings?" }
            Write-Host "Watcher ${n}: Roblox started."
            return $true
        }
    }
    Write-Host "Watcher ${n}: no new Roblox window in 3 minutes."
    $false
}

function Add-Watcher {
    $link = (Read-Host "Paste the watcher's private server link (roblox.com/games/1537690962/...?privateServerLinkCode=...)").Trim()
    if ($link -notmatch $LinkRe) {
        Write-Host 'Not a Bee Swarm private server game link: it needs privateServerLinkCode=. A share link (share?code=) does not do: open it in the browser once and copy the address it turns into.'
        return
    }
    $m = Read-Lines $Mine
    $n = @($m.Keys | Where-Object { $m[$_] -eq $link }) | Select-Object -First 1
    if ($n) {
        # sent again: how this session's watchers move to another hub, same numbers
        try { [void](Send-Hub "/api/vichop/outside/$n" $link) } catch { Write-Host "hub: $($_.Exception.Message) $($_.ErrorDetails.Message)"; return }
        Write-Host "That link is watcher $n already; the hub has it now. S restarts the watcher script."
        return
    }
    $n = (Read-Host 'Its watcher number if the hub has it already (Enter: the hub gives a new one)').Trim()
    $running = $n -and $m.Contains($n)
    try {
        if (-not $n) { $n = [string](Send-Hub '/api/vichop/outside' $link).n; Write-Host "The hub made it watcher $n." }
        elseif ($n -notmatch '^(5[1-9]|[6-9]\d)$') { Write-Host 'Watcher numbers are 51-99.'; return }
        else { [void](Send-Hub "/api/vichop/outside/$n" $link); Write-Host "The hub's link for watcher $n is this one now." }
    } catch { Write-Host "hub: $($_.Exception.Message) $($_.ErrorDetails.Message)"; return }
    $add = [ordered]@{}; $add[$n] = $link
    Set-Lines $Mine $add
    # a watcher taken from the running script: its game is already open, only its link was missing
    if ($running) { Write-Host "Watcher ${n}'s link saved (its game is already running)."; return }
    # Account Manager set up (R): the watcher script starts the account in the server by itself
    if (Test-Path (Join-Path $Dir 'ram-password.txt')) {
        $a = (Read-Host "Watcher ${n}: its account's name in Account Manager (Enter: log in through the browser instead)").Trim()
        if ($a -match '^\S+$') {
            $add = [ordered]@{}; $add[$n] = $a
            Set-Lines (Join-Path $Dir 'vichop-ram.txt') $add
            Write-Host "Watcher ${n}: the watcher script starts that account in its private server through Account Manager in about 20 s."
            Start-Watchers; return
        }
    }
    if (Join-Watcher $n $link) { Start-Watchers }
}

function Join-All {
    $m = Read-Lines $Mine
    if (-not $m.Count) { Write-Host 'No watchers here yet: A adds one.'; return }
    $nolink = @($m.Keys | Where-Object { -not $m[$_] })
    if ($nolink.Count) { Write-Host "No link here for watcher(s) $($nolink -join ', '): A, paste its link, type its number."; return }
    $ram = @(Get-Content (Join-Path $Dir 'vichop-ram.txt') -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\s*\d{1,2}\s+\S+' })
    if ($ram.Count -and (Test-Path (Join-Path $Dir 'ram-password.txt'))) {
        Write-Host 'Auto-rejoin is on (R): the watcher script starts every missing game through Account Manager, one at a time.'
        Start-Watchers; return
    }
    $open = Get-Games
    if ($open.Count) {
        $a = Read-Host "$($open.Count) Roblox window(s) are open in this session. Watchers are numbered by the order their games start, so these close first. Close them? (y/n)"
        if ($a -ne 'y') { return }
        $open | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
    foreach ($n in @($m.Keys)) { if (-not (Join-Watcher $n $m[$n])) { Write-Host 'Stopped here: J starts over.'; return } }
    Start-Watchers
}

# Account Manager's web password (typed hidden, saved DPAPI-encrypted) and each watcher's account
function Set-Ram {
    $m = Read-Lines $Mine
    Write-Host 'Account Manager, in this session: Settings (gear icon): Developer: Enable Web Server, Allow LaunchAccount Method and a Webserver Password (6+ letters/numbers); restart it.'
    $pw = Join-Path $Dir 'ram-password.txt'
    if (-not (Test-Path $pw) -or (Read-Host 'Change the saved Account Manager password? (y/n)') -eq 'y') {
        $s = Read-Host "Account Manager's web server password" -AsSecureString
        if ($s.Length) { $s | ConvertFrom-SecureString | Set-Content -Path $pw -Encoding ascii }
    }
    $file = Join-Path $Dir 'vichop-ram.txt'
    $acc = [ordered]@{}
    if (Test-Path $file) { foreach ($l in Get-Content $file) { if ($l -match '^\s*(\d{1,2})\s+(\S+)\s*$') { $acc[$Matches[1]] = $Matches[2] } } }
    foreach ($n in @($m.Keys)) {
        $a = (Read-Host "Watcher ${n}: its account's name in Account Manager ($(if ($acc[$n]) { 'Enter keeps it, - removes it' } else { 'Enter: none' }))").Trim()
        if ($a -eq '-') { $acc.Remove($n) } elseif ($a) { $acc[$n] = $a }
    }
    Set-Content -Path $file -Encoding ascii -Value @($acc.Keys | ForEach-Object { "$_ $($acc[$_])" })
    Write-Host "Auto-rejoin for watcher(s): $(if ($acc.Count) { $acc.Keys -join ', ' } else { 'none' })."
    Start-Watchers
}

function Copy-ForMain {
    $m = Read-Lines $Mine
    $ks = @($m.Keys | Where-Object { $m[$_] })
    if (-not $ks.Count) { Write-Host 'No watcher with a link here yet: A adds one.'; return }
    Set-Clipboard -Value @($ks | ForEach-Object { "$_ $($m[$_])" })
    Write-Host "Copied the lines for watchers $($ks -join ', '). In main's session run vichop-setup and choose P."
}

# Drops watcher N's line from a "N ..." file, every other line kept
function Remove-Line([string]$path, [string]$n) {
    if (Test-Path $path) { Set-Content -Path $path -Encoding ascii -Value @(Get-Content $path | Where-Object { $_ -notmatch "^\s*$n(\s|$)" }) }
}

# Removes one watcher of this session: its game window, its lines here, its number on the hub
function Remove-Watcher {
    $m = Read-Lines $Mine
    if (-not $m.Count) { Write-Host 'No watchers here.'; return }
    $acc = @{}
    foreach ($l in @(Get-Content (Join-Path $Dir 'vichop-ram.txt') -ErrorAction SilentlyContinue)) {
        if ($l -match '^\s*(\d{1,2})\s+(\S+)\s*$') { $acc[$Matches[1]] = $Matches[2] }
    }
    # the window the watcher script holds for each number ("N pid start-ticks"; same start time: same process)
    $win = @{}
    foreach ($l in @(Get-Content (Join-Path $Dir 'watch-pids.txt') -ErrorAction SilentlyContinue)) {
        if ($l -notmatch '^(\d+) (\d+) (\d*)$') { continue }
        $k = $Matches[1]; $id = [int]$Matches[2]; $t = $Matches[3]
        $p = Get-Games | Where-Object { $_.Id -eq $id } | Select-Object -First 1
        if ($p -and (-not $t -or [string]$p.StartTime.Ticks -eq $t)) { $win[$k] = $p }
    }
    foreach ($k in $m.Keys) {
        Write-Host ("  watcher {0}: {1}, {2}" -f $k, $(if ($acc[$k]) { "account $($acc[$k])" } else { 'no Account Manager account' }),
            $(if ($win[$k]) { "its game started $($win[$k].StartTime.ToString('HH:mm:ss'))" } else { 'no window known' }))
    }
    $n = (Read-Host 'Number of the watcher to remove (Enter: none)').Trim()
    if (-not $n) { return }
    if (-not $m.Contains($n)) { Write-Host "Watcher $n is not one of this session's."; return }
    if ((Read-Host "Remove watcher ${n}: close its Roblox window and take it off the hub? (y/n)") -ne 'y') { return }
    # the window first, then the watcher script at once: the running one starts the account again 20 s after its window is gone
    if ($win[$n]) { Stop-Process -Id $win[$n].Id -Force -ErrorAction SilentlyContinue; Write-Host "Watcher ${n}'s Roblox window closed." }
    else { Write-Host "No window known for watcher $n (the watcher script never held one): close its Roblox window yourself." }
    Remove-Line $Mine $n
    Remove-Line (Join-Path $Dir 'vichop-ram.txt') $n
    if ((Read-Lines $Mine).Count) { Start-Watchers }
    else { Stop-Script 'vichop-watcher.ps1'; Write-Host 'No watchers left here: the watcher script is stopped.' }
    try { [void](Send-Hub "/api/vichop/outside/$n" ''); Write-Host "The hub dropped watcher $n." }
    catch { Write-Host "hub: $($_.Exception.Message) $($_.ErrorDetails.Message) (dashboard: watcher $n's Link button, leave it empty)" }
}

function Paste-ToMain {
    $new = [ordered]@{}
    foreach ($l in @(Get-Clipboard)) { Add-Line $new $l }
    foreach ($k in @($new.Keys)) { if (-not $new[$k]) { $new.Remove($k) } }
    if (-not $new.Count) { Write-Host 'No "N link" lines on the clipboard: choose C in the watcher session first.'; return }
    Set-Lines $MainFile $new
    Write-Host "Main's links file now has watchers $((Read-Lines $MainFile).Keys -join ', ') (from the clipboard: $($new.Keys -join ', '))."
    if ((Read-Host "Restart main's script so it reads them? (y/n)") -eq 'y') { Restart-Script 'vichop-main.ps1' @('-Hub', $Hub) }
}

# A session whose watchers were started by hand: take their numbers, in the running script's order
# (= the order their games started), so a new watcher is added after them
if (-not (Read-Lines $Mine).Count) {
    $run = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
        Where-Object { $_.SessionId -eq $Session -and [string]$_.CommandLine -match 'vichop-watcher\.ps1' } | Select-Object -First 1
    $ns = @(([regex]::Match([string]$run.CommandLine, '-Watchers?\s+"?([\d,\s]+)').Groups[1].Value -split '[,\s]+') | Where-Object { $_ -match '^\d{1,2}$' })
    if ($ns.Count) {
        Set-Content -Path $Mine -Encoding ascii -Value $ns
        Write-Host "Took watchers $($ns -join ', ') from the running watcher script. A adds a new one after them."
    }
}

while ($true) {
    $m = Read-Lines $Mine
    Write-Host ''
    Write-Host ("Watchers in this session: {0}   Roblox windows open: {1}" -f $(if ($m.Count) { $m.Keys -join ', ' } else { 'none' }), (Get-Games).Count)
    Write-Host 'A add a watcher   X remove a watcher   J join all again   S restart the watcher script   R auto-rejoin (Account Manager)'
    Write-Host "C copy lines for main   P (in main's session) put the copied lines into main's links (both not needed: main asks the hub)   Q quit"
    $c = Read-Host 'Choose'
    if ($null -eq $c) { break }  # end of input
    switch ($c.Trim().ToUpper()) {
        'A' { Add-Watcher }
        'X' { Remove-Watcher }
        'J' { Join-All }
        'S' { Start-Watchers }
        'R' { Set-Ram }
        'C' { Copy-ForMain }
        'P' { Paste-ToMain }
        'Q' { exit }
        default { Write-Host 'A, X, J, S, R, C, P or Q' }
    }
}
