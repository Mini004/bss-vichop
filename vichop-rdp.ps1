<#
vichop-rdp.ps1: once per PC, in an admin PowerShell. Makes the Windows users for Vic Hop and fast
RDP shortcuts for them, with the same RDP settings RDPWrapKit applies (checked on a PC where it ran):

  - Remote Desktop on, one session per user, no limit on sessions (an RDP wrapper is still needed
    for several sessions at once, and on Windows Home for RDP at all)
  - RDP over TCP only: RDPWrapKit's fix for low FPS and lag on 127.0.0.2
  - minimised RDP windows keep drawing (RemoteDesktop_SuppressWhenMinimized=2)
  - the users' passwords never expire, so a session never stops at a password change prompt
  - one .rdp file per user on your desktop: 127.0.0.2, no wallpaper/themes/animations, LAN speed,
    compression, auto-reconnect, no drive/printer/audio redirection

  powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-rdp.ps1 [-Users macro1,macro2,macro3,macro4] [-Width 1366 -Height 768]

Existing users keep their password. Existing .rdp files are replaced. Restart the PC afterwards.
#>
param(
    [string[]]$Users = @('macro1', 'macro2', 'macro3', 'macro4'),
    [int]$Width = 1366, [int]$Height = 768,
    [string]$RdpDir = [Environment]::GetFolderPath('Desktop'),
    [switch]$RdpOnly   # only write the .rdp files (no admin needed)
)
$ErrorActionPreference = 'Stop'

if (-not $RdpOnly) {
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) { throw 'Run this in PowerShell opened with "Run as administrator".' }

    $new = @($Users | Where-Object { -not (Get-LocalUser -Name $_ -ErrorAction SilentlyContinue) })
    if ($new.Count) {
        Write-Host "New Windows users: $($new -join ', '). Choose one password for them (RDP needs one; typing is hidden)."
        $pw = Read-Host 'Password' -AsSecureString
        $pw2 = Read-Host 'Same password again' -AsSecureString
        $plain = { param($s) [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)) }
        if ((& $plain $pw) -ne (& $plain $pw2)) { throw 'The two passwords differ: nothing was changed.' }
        foreach ($u in $new) { New-LocalUser -Name $u -Password $pw -PasswordNeverExpires -AccountNeverExpires -Description 'Vic Hop RDP user' | Out-Null; Write-Host "  made $u" }
    }
    foreach ($u in $Users) {
        Set-LocalUser -Name $u -PasswordNeverExpires $true
        # S-1-5-32-555 = Remote Desktop Users, whatever the Windows language calls it
        if (-not (Get-LocalGroupMember -SID 'S-1-5-32-555' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match "\\$u$" })) {
            Add-LocalGroupMember -SID 'S-1-5-32-555' -Member $u
        }
    }

    function Set-Reg([string]$key, [string]$name, [int]$value) {
        if (-not (Test-Path $key)) { New-Item $key -Force | Out-Null }
        Set-ItemProperty $key $name $value -Type DWord
    }
    $ts = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
    $pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services'
    Set-Reg $ts 'fDenyTSConnections' 0                       # Remote Desktop on
    Set-Reg $ts 'fSingleSessionPerUser' 1                    # one session per user
    Set-Reg $pol 'MaxInstanceCount' 999999                   # no limit on sessions
    Set-Reg "$pol\Client" 'fClientDisableUDP' 1              # TCP only (low FPS / lag fix)
    Set-Reg 'HKLM:\SOFTWARE\Microsoft\Terminal Server Client' 'RemoteDesktop_SuppressWhenMinimized' 2
    Write-Host 'RDP settings applied.'
}

$rdp = @'
screen mode id:i:1
desktopwidth:i:{W}
desktopheight:i:{H}
use multimon:i:0
session bpp:i:32
smart sizing:i:1
dynamic resolution:i:1
autoreconnection enabled:i:1
enableworkspacereconnect:i:1
compression:i:1
networkautodetect:i:0
bandwidthautodetect:i:0
connection type:i:6
keyboardhook:i:0
audiocapturemode:i:0
audiomode:i:0
redirectclipboard:i:1
redirectdrives:i:0
redirectprinters:i:0
redirectsmartcards:i:0
redirectwebauthn:i:0
videoplaybackmode:i:1
displayconnectionbar:i:1
disable wallpaper:i:1
allow font smoothing:i:0
allow desktop composition:i:0
disable full window drag:i:1
disable menu anims:i:1
disable themes:i:1
bitmapcachepersistenable:i:1
authentication level:i:0
prompt for credentials:i:0
negotiate security layer:i:1
enablecredsspsupport:i:1
full address:s:127.0.0.2
username:s:{U}
'@
New-Item -ItemType Directory -Force $RdpDir | Out-Null
foreach ($u in $Users) {
    $text = $rdp.Replace('{W}', $Width).Replace('{H}', $Height).Replace('{U}', "$env:COMPUTERNAME\$u")
    [IO.File]::WriteAllText((Join-Path $RdpDir "$u.rdp"), $text)
    Write-Host "  $u.rdp"
}
Write-Host "RDP shortcuts in $RdpDir. Restart the PC once, then open each .rdp file and sign in (tick 'Remember me')."
