<#
vichop-hub.ps1: the private-server Vic Hop hub on Windows, for a setup without the Linux server
(12-06): the coordinator of bss-hub (bss-macro/crates/hub/src/vichop.rs, its rules ported as they
are) with the same API, so vichop-watcher.ps1, vichop-main.ps1 and the searcher stand-in work with
it unchanged (-Hub http://localhost:8090). It runs in one Windows user of the PC the RDP sessions
are on: every session of that PC reaches localhost, and listening on localhost needs no admin
rights (other addresses would). Use http://localhost:8090, not 127.0.0.1 (Windows' web server
answers the name it was given). The page: http://localhost:8090/ (vichop-hub.html, next to this).

  watchers  51-99, added with their private server link (the page's + Watcher, or vichop-setup's A);
            the links are kept DPAPI-encrypted for this Windows user (%LOCALAPPDATA%\bss\hub\
            links.txt) and handed out only with the X-BSS header (/api/link/N), as on Linux
  searchers 101-149 (no registration)
  events    %LOCALAPPDATA%\bss\hub\vichop.jsonl; the page's counts are read from it at start

  powershell -ExecutionPolicy Bypass -File vichop-hub.ps1 [-Port 8090]

One request at a time (a few per second at most). Stop with Ctrl+C.
#>
param([int]$Port = 8090)
$ErrorActionPreference = 'Stop'
$Dir = Join-Path $env:LOCALAPPDATA 'bss\hub'
[void](New-Item -ItemType Directory -Force $Dir)
$LinksFile = Join-Path $Dir 'links.txt'
$LogFile = Join-Path $Dir 'vichop.jsonl'
$Page = Join-Path $PSScriptRoot 'vichop-hub.html'
$QuietS = 60  # a watcher's report older than this is not trusted (it reports every ~12 s)
$Place = 1537690962

$Watchers = @{}          # watcher -> @{ state; server; g; seen; night_since; taken_by; phase }
$Events = New-Object Collections.ArrayList  # the last 100
$Sent = @{}       # searcher -> @(watcher it was sent to, when), until it reports where it landed
$Counts = @{}     # nights / sent / landed / vicious -> number -> how many
$Links = @{}      # watcher -> its private server link

function Now { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0 }
function Test-Searcher([int]$n) { $n -ge 101 -and $n -le 149 }

# Nights per watcher; sent (not kept), landed and Vicious (main followed it into a night) per searcher
function Add-Count($ev) {
    $what = $null; $who = $null
    switch ($ev.kind) {
        'night' { $what = 'nights'; $who = $ev.watcher }
        'redirect' { if (-not $ev.kept) { $what = 'sent'; $who = $ev.searcher } }
        'landed' { $what = 'landed'; $who = $ev.searcher }
        'main' { if ($null -ne $ev.watcher) { $what = 'vicious'; $who = $ev.searcher } }
    }
    if (-not $what -or $null -eq $who) { return }
    if (-not $Counts[$what]) { $Counts[$what] = @{} }
    $Counts[$what]["$who"] = 1 + [int]$Counts[$what]["$who"]
}

function Write-Event($ev) {
    Add-Count $ev
    Add-Content -Path $LogFile -Encoding utf8 -Value ($ev | ConvertTo-Json -Compress -Depth 4)
    [void]$Events.Add($ev)
    while ($Events.Count -gt 100) { $Events.RemoveAt(0) }
}

# A watcher's reading; logs a night's start and end
function Set-Watch([int]$alt, [string]$state, [string]$server, $g, [double]$t) {
    $x = $Watchers[$alt]
    $wasNight = $x -and $null -ne $x.night_since
    if (-not $x) { $x = @{ state = ''; server = ''; g = $null; seen = $t; night_since = $null; taken_by = $null; phase = '' }; $Watchers[$alt] = $x }
    $x.state = $state; $x.server = $server; $x.g = $g; $x.seen = $t
    if ($state -eq 'night' -and -not $wasNight) {
        $x.night_since = $t; $x.taken_by = $null; $x.phase = ''
        Write-Event ([ordered]@{ t = $t; kind = 'night'; watcher = $alt; server = $server })
    } elseif ($state -ne 'night' -and $wasNight) {
        $since = $x.night_since; $by = $x.taken_by
        $x.night_since = $null; $x.taken_by = $null; $x.phase = ''
        Write-Event ([ordered]@{ t = $t; kind = 'night_end'; watcher = $alt; server = $server; len_s = [math]::Round($t - $since); taken_by = $by; now = $state })
    }
}

# The nights nobody took from watchers that are not quiet, oldest first (ties: lowest number)
function Get-Queue([double]$t, [int]$not = 0) {
    @($Watchers.Keys | Where-Object { $_ -ne $not -and $null -ne $Watchers[$_].night_since -and $null -eq $Watchers[$_].taken_by -and $t - $Watchers[$_].seen -lt $QuietS } |
        Sort-Object { $Watchers[$_].night_since }, { $_ })
}

# The oldest night nobody took: leased to $searcher ($null if none)
function Get-Night([int]$searcher, [double]$t) {
    $w = Get-Queue $t $searcher | Select-Object -First 1
    if ($null -eq $w) { return $null }
    $Watchers[$w].taken_by = $searcher; $Watchers[$w].phase = 'joining'
    $w
}

# A searcher hops on: the night it was in has been searched
function Set-Left([int]$searcher) {
    foreach ($x in $Watchers.Values) { if ($x.taken_by -eq $searcher) { $x.phase = 'searched' } }
}

# Where a searcher landed after its redirect: the watcher's server, or a mismatch naming whose it is
function Set-Landed([int]$searcher, [string]$server, [double]$t) {
    $s = $Sent[$searcher]
    if (-not $s) { return }
    $Sent.Remove($searcher)
    $w = $s[0]; $x = $Watchers[$w]
    if (-not $x -or $t - $s[1] -gt 120) { return }
    if ($x.server -eq $server) {
        $x.phase = 'searching'
        Write-Event ([ordered]@{ t = $t; kind = 'landed'; searcher = $searcher; watcher = $w; server = $server })
        return
    }
    # @(...)[0], not Select-Object -First 1: its "nothing" would be written as {} instead of null
    $owner = @($Watchers.Keys | Where-Object { $Watchers[$_].server -eq $server })[0]
    Write-Event ([ordered]@{ t = $t; kind = 'mismatch'; searcher = $searcher; watcher = $w; landed = $server; owner = $owner })
}

# Where main joined after following a redirect: the watcher whose server it is and the searcher that
# took its night (Revo sends main only for a Vicious), or none (a public server)
function Set-Main([string]$server, [double]$t) {
    if (-not $server) { return }
    $w = @($Watchers.Keys | Where-Object { $Watchers[$_].server -eq $server })[0]
    $by = if ($null -ne $w) { $Watchers[$w].taken_by } else { $null }
    Write-Event ([ordered]@{ t = $t; kind = 'main'; server = $server; watcher = $w; searcher = $by })
}

# Revo of $searcher started public server $public, but its game stays in the night it took
function Set-Kept([int]$searcher, [string]$public, [double]$t) {
    $w = @($Watchers.Keys | Where-Object { $Watchers[$_].taken_by -eq $searcher })[0]
    if ($null -eq $w -or -not $public) { return }
    Write-Event ([ordered]@{ t = $t; kind = 'redirect'; searcher = $searcher; watcher = $w; server = $Watchers[$w].server; public = $public; kept = $true })
}

# A private server game link (Bee Swarm, privateServerLinkCode=), as bss-ctl keeps it; '' if not one
function Get-GameLink([string]$s) {
    if ($s.Length -gt 300 -or $s -match '[\r\n]') { return '' }
    $c = [regex]::Match($s, 'privateServerLinkCode=([0-9A-Za-z_-]{8,64})').Groups[1].Value
    if ($c) { "https://www.roblox.com/games/$Place/?privateServerLinkCode=$c" } else { '' }
}

function Save-Links {
    $lines = foreach ($n in ($Links.Keys | Sort-Object)) {
        "$n " + (ConvertTo-SecureString $Links[$n] -AsPlainText -Force | ConvertFrom-SecureString)
    }
    Set-Content -Path $LinksFile -Encoding ascii -Value @($lines)
}

function Read-Links {
    if (-not (Test-Path $LinksFile)) { return }
    foreach ($l in Get-Content $LinksFile) {
        if ($l -notmatch '^(\d+) (\S+)$') { continue }
        $n = [int]$Matches[1]
        $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR((ConvertTo-SecureString $Matches[2]))
        try { $Links[$n] = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
    }
}

# A job id from the body: hex and dashes only
function Get-JobId($body, [string]$key) { (([string]$body.$key) -replace '[^0-9a-fA-F-]', '') -replace '^(.{40}).*$', '$1' }

function Get-State {
    $t = Now
    $ws = [ordered]@{}
    foreach ($n in ($Watchers.Keys | Sort-Object)) {
        $x = $Watchers[$n]
        $ws["$n"] = [ordered]@{ state = $x.state; server = $x.server; g = $x.g; age_s = [math]::Round($t - $x.seen); quiet = ($t - $x.seen -ge $QuietS)
            night_s = $(if ($null -ne $x.night_since) { [math]::Round($t - $x.night_since) } else { $null }); taken_by = $x.taken_by; phase = $x.phase }
    }
    $ev = @(); for ($i = $Events.Count - 1; $i -ge 0 -and $ev.Count -lt 30; $i--) { $ev += , $Events[$i] }
    [ordered]@{ t = $t; watchers = $ws; outside = @($Links.Keys | Sort-Object); queue = @(Get-Queue $t); counts = $Counts; events = $ev }
}

# One request -> @(status, body, content type)
function Invoke-Route($q, [string]$text) {
    $path = $q.Url.AbsolutePath; $post = $q.HttpMethod -eq 'POST'
    $json = 'application/json'
    if (-not $post -and $path -eq '/') { return 200, [IO.File]::ReadAllText($Page), 'text/html' }
    if (-not $post -and $path -eq '/api/vichop') { return 200, (Get-State | ConvertTo-Json -Compress -Depth 6), $json }
    $guarded = $q.Headers['X-BSS'] -eq '1'
    if ($path -match '^/api/link/(\d{1,3})$') {
        if (-not $guarded) { return 403, 'missing X-BSS header', 'text/plain' }
        $l = $Links[[int]$Matches[1]]
        if ($l) { return 200, $l, 'text/plain' } else { return 404, "no link for $($Matches[1])", 'text/plain' }
    }
    if (-not $post -or $path -notmatch '^/api/vichop/') { return 404, 'not found', 'text/plain' }
    if (-not $guarded) { return 403, 'missing X-BSS header', 'text/plain' }
    try { $b = if ($text) { $text | ConvertFrom-Json } else { [pscustomobject]@{} } } catch { return 400, 'not JSON', 'text/plain' }
    $t = Now
    $alt = 0; if ($b.alt -is [int] -or $b.alt -is [long]) { $alt = [int]$b.alt }
    switch -Regex ($path) {
        '^/api/vichop/watch$' {
            if (-not $Links.ContainsKey($alt)) { return 404, 'no such alt or outside watcher (add its link on the hub first)', 'text/plain' }
            $state = if ($b.state) { [string]$b.state } else { 'out' }
            if ($state -notin 'day', 'night', 'out') { return 400, 'state: day | night | out', 'text/plain' }
            $g = if ($b.g -is [int] -or $b.g -is [long]) { [long]$b.g } else { $null }
            Set-Watch $alt $state (Get-JobId $b 'server') $g $t
            return 200, '{}', $json
        }
        '^/api/vichop/hop$' {
            if (-not (Test-Searcher $alt)) { return 404, 'no such alt', 'text/plain' }
            $public = Get-JobId $b 'public'
            if ($b.kept -eq $true) { Set-Kept $alt $public $t; return 200, '{}', $json }
            Set-Left $alt
            $w = Get-Night $alt $t
            if ($null -eq $w) { return 200, '{}', $json }
            $Sent[$alt] = @($w, $t)
            Write-Event ([ordered]@{ t = $t; kind = 'redirect'; searcher = $alt; watcher = $w; server = $Watchers[$w].server; public = $public })
            return 200, "{`"to`":`"watcher$w`",`"watcher`":$w}", $json
        }
        '^/api/vichop/landed$' {
            if (-not (Test-Searcher $alt)) { return 404, 'no such alt', 'text/plain' }
            Set-Landed $alt (Get-JobId $b 'server') $t
            return 200, '{}', $json
        }
        '^/api/vichop/main$' { Set-Main (Get-JobId $b 'server') $t; return 200, '{}', $json }
        '^/api/vichop/outside(?:/(\d{1,3}))?$' {
            $given = [bool]$Matches[1]; $n = [int]$Matches[1]
            $raw = ([string]$b.link).Trim()
            if ($given -and -not $raw) {
                if (-not $Links.ContainsKey($n)) { return 404, 'no such outside watcher', 'text/plain' }
                $Links.Remove($n); $Watchers.Remove($n); Save-Links
                return 200, "watcher $n removed", 'text/plain'
            }
            if (-not $raw) { return 400, "paste the watcher's private server link", 'text/plain' }
            $link = Get-GameLink $raw
            if (-not $link) { return 400, 'not a private server game link: paste the roblox.com link with privateServerLinkCode=', 'text/plain' }
            # a number given that the hub does not have yet is taken as is (moving watchers from another hub)
            if ($given -and ($n -lt 51 -or $n -gt 99)) { return 404, 'outside watchers are numbered 51-99', 'text/plain' }
            if (-not $given) { $n = 51..99 | Where-Object { -not $Links.ContainsKey($_) } | Select-Object -First 1 }
            if (-not $n) { return 409, 'no free watcher number (51-99)', 'text/plain' }
            $Links[$n] = $link; Save-Links
            if ($given) { return 200, "saved for watcher $n", 'text/plain' }
            return 200, "{`"n`":$n}", $json
        }
    }
    404, 'not found', 'text/plain'
}

Read-Links
if (Test-Path $LogFile) { foreach ($l in Get-Content $LogFile) { try { Add-Count ($l | ConvertFrom-Json) } catch { } } }

$http = New-Object Net.HttpListener
$http.Prefixes.Add("http://localhost:$Port/")
$http.Start()
Write-Host "Vic Hop hub on http://localhost:$Port/ ($($Links.Count) watcher links). Ctrl+C stops it."
try {
    while ($http.IsListening) {
        $task = $http.GetContextAsync()
        while (-not $task.AsyncWaitHandle.WaitOne(500)) { }  # Ctrl+C works between waits
        $ctx = $task.GetAwaiter().GetResult()
        try {
            $text = if ($ctx.Request.HasEntityBody) { (New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8)).ReadToEnd() } else { '' }
            $code, $body, $type = Invoke-Route $ctx.Request $text
        } catch { $code, $body, $type = 500, "$_", 'text/plain' }
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes([string]$body)
            $r = $ctx.Response
            $r.StatusCode = $code; $r.ContentType = "$type; charset=utf-8"; $r.Headers['Cache-Control'] = 'no-store'
            $r.ContentLength64 = $bytes.Length
            $r.OutputStream.Write($bytes, 0, $bytes.Length); $r.Close()
        } catch { }
    }
} finally { $http.Stop() }
