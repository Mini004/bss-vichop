<#
.SYNOPSIS
  Private-server Vic Hop watcher for a Windows PC or RDP session: the Windows twin of
  server/watcher (docs/private-vichop-prompt.md). The hub serves it at /vichop-watcher.ps1.
  Watches one Roblox window, or several in one session (the windows may overlap).

.DESCRIPTION
  Each Roblox window sits in its own private server; this tells the hub's coordinator
  (vichop.rs) whether it is day or night there, as watcher number N. Mouse only, no keys (the
  user's wish), no hive claim.
  - Numbers: -Watchers 51,52,53 go to the windows in the order their games were started (oldest
    first). A window that appears later takes the one number no window holds; a closed window's
    number reports "out". Register each number's private server link on the hub in that order.
  - Each window's server is its own Roblox log ("! Joining game '<id>'"): the log created first
    after that game started.
  - Every 10 s each window in turn is raised to the top without activating it (no input), and
    five grass pixels around the spawn pad are read (server/watcher's points on its 1280x720
    client, scaled to the window); a point covered by another window or off the screen is
    skipped. Median green below NightG is night (alt 1, 12-05: day 155-182, night 72).
  - Input needs the window in front: the script clicks its title bar (window frame, not the
    game), then, 20 s after the window's server first shows up, zooms all the way out and turns
    the camera straight down (right-button drag), and every 4 min scrolls one notch (zoom out,
    already at the limit) and right-clicks without a drag, against the 20-minute idle kick
    (keep the RDP window open: a minimised one may take no input). A window without a title bar
    (fullscreen) is only used when it is already in front.
  - "out" when the game is closed, minimised, unreadable, or its log shows a disconnect after the
    join: the disconnect dialog darkens the grass like night does.
  - Auto-rejoin (vichop-setup's R): a watcher with a Roblox Account Manager account in
    %LOCALAPPDATA%\bss\vichop-ram.txt ("N account") whose game is gone, disconnected, or not in a
    server 3 minutes after it started, is started again 20 s later through Account Manager's web
    server (LaunchAccount, its password from ram-password.txt, DPAPI) on its private server (link
    from the hub, never printed). One at a time: the window of a Roblox process that was not there
    before the launch is that watcher's (an older window no number holds is left alone and does
    not stop it). Which window is which watcher is kept in watch-pids.txt for the script's next
    start (else the order the games started in decides). Account
    Manager keeps the logins; this script never sees them. A new RDP connection closes the games
    of the other sessions (12-05): this brings them back.
  The private server links never leave the hub: paste each there ("+ Outside watcher"), which
  gives the number. Readings go to %LOCALAPPDATA%\bss\watch.jsonl. Stop with Ctrl+C.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File vichop-watcher.ps1 -Watchers 51,52,53 -Hub https://miniserver.example.ts.net

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File vichop-watcher.ps1 -Watchers 51,52 -Hub x -Once
  One pass, printed: windows raised, no clicks or scrolls, nothing sent. Check the green by day
  and at night.
#>
param(
    # untyped, split below: `powershell -File` hands "51,52" over as one string (5152 if typed
    # int[]), and a typed parameter would turn the numbers back into text when reassigned
    [Parameter(Mandatory = $true)][Alias('Watcher')]$Watchers,
    [Parameter(Mandatory = $true)][string]$Hub,
    [int]$NightG = 100,
    # Account Manager's web server (its Port setting)
    [string]$Ram = 'http://localhost:7963',
    [switch]$NoCamera,
    [switch]$Once
)
$ErrorActionPreference = 'Stop'
$Watchers = @($Watchers -split '[,\s]+' | Where-Object { $_ } | ForEach-Object { [int]$_ })
if (-not $Watchers.Count -or @($Watchers | Where-Object { $_ -lt 51 -or $_ -gt 99 }).Count) { throw 'watcher numbers are 51-99, e.g. -Watchers 51,52' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Hub = $Hub.TrimEnd('/')
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class VhWin {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, int data, UIntPtr extra);
}
'@
# physical pixels for the windows, the screen copy and the pointer alike
[void][VhWin]::SetProcessDPIAware()

$MOVE = 0x1; $LDOWN = 0x2; $LUP = 0x4; $RDOWN = 0x8; $RUP = 0x10; $WHEEL = 0x800
$Points = @(@(100, 230), @(480, 460), @(780, 430), @(1130, 260), @(820, 120))
$LogDir = Join-Path $env:LOCALAPPDATA 'Roblox\logs'
$Session = (Get-Process -Id $PID).SessionId
$Out = Join-Path $env:LOCALAPPDATA 'bss\watch.jsonl'
[void](New-Item -ItemType Directory -Force (Split-Path $Out))
$Bmp = New-Object Drawing.Bitmap 1, 1
$Gfx = [Drawing.Graphics]::FromImage($Bmp)

# Auto-rejoin: watcher number -> its Account Manager account, and Account Manager's web password
$Acct = @{}
$f = Join-Path $env:LOCALAPPDATA 'bss\vichop-ram.txt'
if (Test-Path $f) { foreach ($l in Get-Content $f) { if ($l -match '^\s*(\d{1,2})\s+(\S+)\s*$') { $Acct[[int]$Matches[1]] = $Matches[2] } } }
$RamPw = ''
$f = Join-Path $env:LOCALAPPDATA 'bss\ram-password.txt'
if ($Acct.Count -and (Test-Path $f)) {
    $s = (Get-Content $f -Raw).Trim() | ConvertTo-SecureString
    $RamPw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
$Pending = $null  # the launch whose window is awaited: N, At (before the call), Before (Roblox ids then), Wait (s)

# Starts watcher N's account on its private server through Account Manager: '' or what failed
function Start-Rejoin([int]$n) {
    try { $link = ([string](Invoke-RestMethod "$Hub/api/link/$n" -Headers @{ 'X-BSS' = '1' } -TimeoutSec 5)).Trim() }
    catch { return "no link from the hub ($($_.Exception.Message))" }
    # Account Manager takes the whole link as JobId (privateServerLinkCode=) and gets the access code itself
    $q = 'Account={0}&PlaceId=1537690962&JobId={1}&Password={2}' -f [uri]::EscapeDataString($Acct[$n]),
        [uri]::EscapeDataString($link), [uri]::EscapeDataString($RamPw)
    # its source answers 200 once account and PlaceId pass its checks, but 3.7.2 answered 400 with no
    # text while still starting the game (12-06): the caller waits for a window either way
    try { [void](Invoke-RestMethod "$($Ram.TrimEnd('/'))/LaunchAccount?$q" -TimeoutSec 60); '' }
    catch {
        $e = $_
        # its answer has no length: PowerShell 5.1 leaves ErrorDetails empty, so read it here; it
        # also puts its error in a ws-error header
        $body = try { (New-Object IO.StreamReader($e.Exception.Response.GetResponseStream())).ReadToEnd() } catch { '' }
        $maybe = $e.Exception.Response -and -not $body.Trim()  # an answer without text: the 12-06 case
        $hdr = try { [string]$e.Exception.Response.Headers['ws-error'] } catch { '' }
        if ($hdr -and $body -notmatch [regex]::Escape($hdr)) { $body = "$body [$hdr]" }
        if ($body -match 'Invalid Account') { $body += " (the name must be exactly as in Account Manager's Username column, capitals too, or its login expired there)" }
        if ($maybe) { $body += ' (no text: the game may start anyway)' }
        "Account Manager: $($e.Exception.Message) $body".Trim()
    }
}

function Get-Games {
    # the Roblox game windows of this session, oldest game first: the order the user opened them
    @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue |
        Where-Object { $_.SessionId -eq $Session -and $_.MainWindowHandle -ne [IntPtr]::Zero } | Sort-Object StartTime)
}

function Get-Client([IntPtr]$h) {
    $r = New-Object 'VhWin+RECT'; [void][VhWin]::GetClientRect($h, [ref]$r)
    $w = New-Object 'VhWin+RECT'; [void][VhWin]::GetWindowRect($h, [ref]$w)
    $p = New-Object 'VhWin+POINT'; [void][VhWin]::ClientToScreen($h, [ref]$p)
    # the title bar: the frame above the client area (none when fullscreen)
    @{ X = $p.X; Y = $p.Y; W = $r.Right; H = $r.Bottom; Top = $w.Top; Left = $w.Left }
}

# Each game's own log: the earliest Player log, not yet given to another game, created at or
# after the game started (games sorted oldest first).
$logOf = @{}
function Update-Logs($games) {
    foreach ($p in $games) {
        if ($logOf.ContainsKey($p.Id)) { continue }
        $start = $p.StartTime.ToUniversalTime().AddSeconds(-2)
        $taken = @($logOf.Values)
        $f = Get-ChildItem $LogDir -Filter '*Player*.log' -ErrorAction SilentlyContinue |
            Where-Object { $_.CreationTimeUtc -ge $start -and $taken -notcontains $_.FullName } |
            Sort-Object CreationTimeUtc | Select-Object -First 1
        if ($f) { $logOf[$p.Id] = $f.FullName }
    }
}

# This game's server and whether a disconnect follows that join (lines as in our clients' engine
# logs, 12-05: "Disconnection Notification. Reason: N", "Connection lost", "Disconnected from
# server for reason").
function Read-Log([string]$path) {
    if (-not $path) { return @{ Server = ''; Gone = $true } }
    # Roblox keeps its log open: read it shared
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try { $text = (New-Object IO.StreamReader($fs)).ReadToEnd() } finally { $fs.Dispose() }
    $i = $text.LastIndexOf("! Joining game '")
    if ($i -lt 0) { return @{ Server = ''; Gone = $true } }
    $tail = $text.Substring($i)
    @{
        Server = [regex]::Match($tail, "^! Joining game '([0-9a-fA-F-]+)'").Groups[1].Value
        Gone   = [regex]::IsMatch($tail, 'Disconnection Notification|Connection lost|Disconnected from server')
    }
}

# Top of the stack without activating it: no input reaches the game.
function Up([IntPtr]$h) {
    [void][VhWin]::SetWindowPos($h, [IntPtr]::new(-1), 0, 0, 0, 0, 0x13)  # topmost, no move/size/activate
    [void][VhWin]::SetWindowPos($h, [IntPtr]::new(-2), 0, 0, 0, 0, 0x13)  # back among the others, on top
}

# Greens of the points this window shows (a point covered or off the screen is skipped).
function Read-Greens([IntPtr]$h, $c) {
    foreach ($pt in $Points) {
        $q = New-Object 'VhWin+POINT'
        $q.X = $c.X + [int]($pt[0] * $c.W / 1280); $q.Y = $c.Y + [int]($pt[1] * $c.H / 720)
        if ([VhWin]::GetAncestor([VhWin]::WindowFromPoint($q), 2).ToInt64() -ne $h.ToInt64()) { continue }
        $Gfx.CopyFromScreen($q.X, $q.Y, 0, 0, $Bmp.Size)
        [int]$Bmp.GetPixel(0, 0).G
    }
}

# Input goes to the window in front: a click on its title bar (the frame, not the game).
function Use([IntPtr]$h, $c) {
    Up $h  # in front may still be under windows raised since
    if ([VhWin]::GetForegroundWindow().ToInt64() -eq $h.ToInt64()) { return $true }
    if ($c.Y - $c.Top -lt 10) { return $false }  # no title bar: fullscreen
    [void][VhWin]::SetCursorPos($c.X + [int]($c.W / 2), $c.Top + [int](($c.Y - $c.Top) / 2))
    [VhWin]::mouse_event($LDOWN, 0, 0, 0, [UIntPtr]::Zero); [VhWin]::mouse_event($LUP, 0, 0, 0, [UIntPtr]::Zero)
    # a game just brought in front can miss the first input (12-05: one of two cameras did not turn)
    Start-Sleep -Milliseconds 1000
    [VhWin]::GetForegroundWindow().ToInt64() -eq $h.ToInt64()
}

function Set-Park($c) { [void][VhWin]::SetCursorPos($c.X + $c.W - 10, $c.Y + $c.H - 10) }

# server/watcher's camera: zoom all the way out, a slow right-drag down (the camera stops at
# straight down, so more drag does no harm), pointer to the corner
function Set-Camera($c) {
    [void][VhWin]::SetCursorPos($c.X + [int]($c.W / 2), $c.Y + [int]($c.H * 300 / 720))
    for ($i = 0; $i -lt 100; $i++) { [VhWin]::mouse_event($WHEEL, 0, 0, -120, [UIntPtr]::Zero); Start-Sleep -Milliseconds 5 }
    Start-Sleep -Milliseconds 300
    [VhWin]::mouse_event($RDOWN, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 200
    for ($i = 0; $i -lt 20; $i++) { [VhWin]::mouse_event($MOVE, 0, 25, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 50 }
    [VhWin]::mouse_event($RUP, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 300
    Set-Park $c
}

# number -> its window's game and what was done to it
$Slots = @{}  # a plain table: an [ordered] one takes an int key as a position
foreach ($n in $Watchers) { $Slots[$n] = @{ Pid = 0; CamFor = ''; FirstSeen = @{}; LastIdle = Get-Date; Said = ''; Lost = $null; NextTry = Get-Date } }
# Which window is which watcher, kept for this script's next start ("N pid start-ticks"): Account
# Manager's relaunches change the order the games started in
$PidFile = Join-Path $env:LOCALAPPDATA 'bss\watch-pids.txt'
function Save-Pids {
    Set-Content -Path $PidFile -Encoding ascii -Value @($Watchers | Where-Object { $Slots[$_].Pid } | ForEach-Object {
        $p = Get-Process -Id $Slots[$_].Pid -ErrorAction SilentlyContinue; "$_ $($Slots[$_].Pid) $(if ($p) { $p.StartTime.Ticks })" })
}
$games = Get-Games
# windows placed by the last run keep their numbers (same process: same start time); the others go
# to the free numbers in the order their games started
if (Test-Path $PidFile) {
    foreach ($l in Get-Content $PidFile) {
        if ($l -notmatch '^(\d+) (\d+) (\d*)$') { continue }
        $n = [int]$Matches[1]; $id = [int]$Matches[2]; $ticks = $Matches[3]
        $g = $games | Where-Object { $_.Id -eq $id } | Select-Object -First 1
        if ($Slots.ContainsKey($n) -and $g -and (-not $ticks -or [string]$g.StartTime.Ticks -eq $ticks)) { $Slots[$n].Pid = $id }
    }
}
$left = @($games | Where-Object { $id = $_.Id; -not @($Watchers | Where-Object { $Slots[$_].Pid -eq $id }).Count })
$free = @($Watchers | Where-Object { -not $Slots[$_].Pid })
for ($i = 0; $i -lt [Math]::Min($left.Count, $free.Count); $i++) { $Slots[$free[$i]].Pid = $left[$i].Id }
Save-Pids
Write-Host "watchers -> $Hub (night below green $NightG); windows in the order their games started:"
foreach ($n in $Watchers) { Write-Host ("  watcher {0}: {1}" -f $n, $(if ($Slots[$n].Pid) { "game started " + (Get-Process -Id $Slots[$n].Pid).StartTime.ToString('HH:mm:ss') } else { 'no window yet' })) }
if ($games.Count -gt $Watchers.Count) { Write-Host "  $($games.Count - $Watchers.Count) more Roblox window(s) than numbers: not watched" }
$auto = @($Watchers | Where-Object { $Acct.ContainsKey($_) })
if ($auto.Count -and -not $RamPw) { Write-Host '  no Account Manager password saved (vichop-setup, R): no auto-rejoin'; $Acct = @{} }
elseif ($auto.Count) { Write-Host "  auto-rejoin through Account Manager: watcher(s) $($auto -join ', ')" }
Write-Host 'Ctrl+C stops.'

while ($true) {
    $began = Get-Date
    $games = Get-Games
    $alive = @($games | ForEach-Object { $_.Id })
    foreach ($n in $Watchers) { if ($Slots[$n].Pid -and $alive -notcontains $Slots[$n].Pid) { $Slots[$n].Pid = 0 } }
    # a new window takes the one number no window holds
    $free = @($Watchers | Where-Object { -not $Slots[$_].Pid })
    $new = @($games | Where-Object { $id = $_.Id; -not @($Watchers | Where-Object { $Slots[$_].Pid -eq $id }).Count })
    # a window of a Roblox process that was not there before Account Manager's launch is the launched
    # watcher's (12-06: matching by start time missed one); else the one free number's
    $mine = if ($Pending) { @($new | Where-Object { $Pending.Before -notcontains $_.Id }) } else { @() }
    $to = $null
    if ($mine.Count) { $to = $Pending.N; $win = $mine[0] } elseif ($free.Count -eq 1 -and $new.Count -eq 1) { $to = $free[0]; $win = $new[0] }
    if ($to) {
        $x = $Slots[$to]; $x.Pid = $win.Id; $x.CamFor = ''; $x.FirstSeen = @{}; $x.Lost = $null
        if ($Pending -and $Pending.N -eq $to) { $Pending = $null }
        Save-Pids
        Write-Host ("{0:HH:mm:ss} watcher {1}: new window (game started {2:HH:mm:ss})" -f (Get-Date), $to, $win.StartTime)
        $new = @($new | Where-Object { $_.Id -ne $win.Id })
    }
    if ($Pending -and ((Get-Date) - $Pending.At).TotalSeconds -ge $Pending.Wait) {
        Write-Host ("{0:HH:mm:ss} watcher {1}: no new window {2} s after Account Manager's launch" -f (Get-Date), $Pending.N, $Pending.Wait)
        $Pending = $null
    }
    Update-Logs $games

    foreach ($n in $Watchers) {
        $x = $Slots[$n]
        $state = 'out'; $g = $null; $greens = @(); $why = ''; $server = ''; $idle = ''; $lost = $false
        $p = $games | Where-Object { $_.Id -eq $x.Pid } | Select-Object -First 1
        if (-not $p) { $lost = $true; $why = if ($new.Count -and $free -contains $n) { 'which window? restart the script' } else { 'no window' } }
        else {
            $h = $p.MainWindowHandle
            $log = Read-Log $logOf[$p.Id]
            $server = $log.Server
            if ([VhWin]::IsIconic($h)) { $why = 'minimised' }
            # after a Reconnect the camera is back to default: turn it again
            elseif (-not $server -or $log.Gone) {
                $why = 'not in a server (disconnected?)'; $x.CamFor = ''
                $lost = ($server -and $log.Gone) -or ((Get-Date) - $p.StartTime).TotalSeconds -ge 180
            }
            else {
                $c = Get-Client $h
                if (-not $Once -and -not $NoCamera -and $x.CamFor -ne $server) {
                    if (-not $x.FirstSeen.ContainsKey($server)) { $x.FirstSeen[$server] = Get-Date }
                    if (((Get-Date) - $x.FirstSeen[$server]).TotalSeconds -lt 20) { $why = 'game loading' }
                    # twice: the camera stops at fully out and straight down, so a second pass costs nothing
                    elseif (Use $h $c) { Set-Camera $c; Set-Camera $c; $x.CamFor = $server; $x.LastIdle = Get-Date }
                    else { $why = 'cannot bring it in front for the camera (no title bar?)' }
                }
                if (-not $why) {
                    if (-not $Once -and ((Get-Date) - $x.LastIdle).TotalSeconds -ge 240) {
                        if (Use $h $c) {
                            # a wheel notch alone did not hold Windows Roblox's 20-min kick (12-05, two
                            # windows kicked): also a right click without a drag (the camera does not move)
                            Set-Park $c
                            [VhWin]::mouse_event($WHEEL, 0, 0, -120, [UIntPtr]::Zero)
                            Start-Sleep -Milliseconds 100
                            [VhWin]::mouse_event($RDOWN, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80
                            [VhWin]::mouse_event($RUP, 0, 0, 0, [UIntPtr]::Zero)
                            $x.LastIdle = Get-Date
                        } else { $idle = 'idle input failed: window not in front (RDP minimised?)' }
                    }
                    Up $h
                    Start-Sleep -Milliseconds 400
                    try { $greens = @(Read-Greens $h $c) } catch { $greens = @() }
                    if ($greens.Count -ge 3) {
                        $g = ($greens | Sort-Object)[[int][Math]::Floor($greens.Count / 2)]
                        $state = if ($g -lt $NightG) { 'night' } else { 'day' }
                    } else { $why = 'grass not visible (window off screen, or the RDP window minimised?)' }
                }
            }
        }
        if (-not $lost) { $x.Lost = $null } elseif (-not $x.Lost) { $x.Lost = Get-Date }
        $t = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $line = [ordered]@{ alt = $n; t = $t; in_game = ($state -ne 'out'); g = $g; state = $state; server = $server } | ConvertTo-Json -Compress
        if ($Once) { Write-Host $line; Write-Host ("  greens: {0}   {1}" -f ($greens -join ' '), $why); continue }
        Add-Content -Path $Out -Value $line
        $sent = ''
        try {
            Invoke-RestMethod -Method Post -Uri "$Hub/api/vichop/watch" -Headers @{ 'X-BSS' = '1' } `
                -ContentType 'application/json' -Body $line -TimeoutSec 5 | Out-Null
        } catch { $sent = "hub: $($_.Exception.Message)" }
        $now = "$state $why $idle $sent".Trim() -replace '\s+', ' '
        if ($now -ne $x.Said) { Write-Host ("{0:HH:mm:ss} watcher {1}: {2} (green {3})" -f (Get-Date), $n, $now, $g); $x.Said = $now }
    }
    # Auto-rejoin, one watcher at a time (a window no number holds does not stop it: only a window
    # started after the launch counts as the launched watcher's)
    if (-not $Once -and -not $Pending) {
        $n = @($Watchers | Where-Object { $x = $Slots[$_]; $Acct.ContainsKey($_) -and $x.Lost -and
            ((Get-Date) - $x.Lost).TotalSeconds -ge 20 -and (Get-Date) -ge $x.NextTry }) | Select-Object -First 1
        if ($n) {
            $x = $Slots[$n]
            if ($x.Pid) { Stop-Process -Id $x.Pid -Force -ErrorAction SilentlyContinue; $x.Pid = 0 }
            $at = Get-Date
            $before = @(Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $Session } | ForEach-Object { $_.Id })
            $err = Start-Rejoin $n
            $x.NextTry = (Get-Date).AddSeconds(60)
            # an error with a reason launched nothing; one without text may still start the game (see Start-Rejoin)
            if ($err -and $err -notlike '*may start anyway*') { Write-Host ("{0:HH:mm:ss} watcher {1}: rejoin failed, again in 1 min: {2}" -f (Get-Date), $n, $err) }
            else {
                # 3.7.2's answer to a launch that works is that 400 without text: same wait as a 200
                $Pending = @{ N = $n; At = $at; Before = $before; Wait = 180 }
                Write-Host ("{0:HH:mm:ss} watcher {1}: rejoining through Account Manager{2}" -f (Get-Date), $n, $(if ($err) { " (it answered 400 without text, as it does when it launches)" }))
            }
        }
    }
    if ($Once) { break }
    $rest = 10 - ((Get-Date) - $began).TotalSeconds
    if ($rest -gt 0) { Start-Sleep -Milliseconds ([int]($rest * 1000)) }
}
