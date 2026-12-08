# Vic Hop setup guide

## FAQ

**Is it a cheat?** No. It doesn't change Roblox or the game. It looks at the screen and presses keys/clicks, like Natro or Revo. The kit also reads Roblox's own logs and starts Roblox. Like any macro, that is not a guarantee about bans.

**Does it work well?** Not yet. It's very new and very buggy right now.

**Is it easy to set up?** No. You need a few Windows users on one PC and you RDP into them. If you're not good with PCs, wait for a better version.

**How does it work?**

1. Your alts each sit in their own private server (the "watchers").
2. About every 10 s they check if it's night.
3. When it's night, a searcher (Revo) joins that server and looks for Vic.
4. If it finds Vic, your main gets sent there.

**What do I need?** Alt accounts (one per watcher plus one per searcher), one private server per watcher, Revo (free version is enough), Windows 10 or 11 (Home or Pro, with an RDP wrapper, see step 2), and lots of RAM: each alt runs its own Roblox window.

**Why RDP?** Each RDP is like its own separate screen, so main, watchers and searchers don't fight over your mouse.

**How many watchers?** About four is a good start. More watchers means more nights found, but more RAM. Seven in one user crashed.

## What you will end up with

One PC, four Windows users, four Remote Desktop (RDP) windows. The example user names are just examples.

| User | What runs there | What you see |
|---|---|---|
| RDP1 (`macro1`) | Hub + main, with Revo role Main | Hub page, hub/main PowerShell consoles, main's Roblox and Revo. |
| RDP2 (`macro2`) | All watchers + Roblox Account Manager (Multi Roblox on) | Several Roblox windows and the Vic Hop watchers menu. |
| RDP3 (`macro3`) | Searcher 101, with Revo role Searcher | One searcher's Roblox and Revo. |
| RDP4 (`macro4`) | Searcher 102, with Revo role Searcher | The other searcher's Roblox and Revo. |

## 1. Before you start

Check these off:

- [ ] A Windows 10/11 PC, Home or Pro. This guide is Windows only.
- [ ] Admin access for creating Windows users and enabling RDP.
- [ ] Enough RAM. 32 GB was tested; start with about four watchers.
- [ ] Your main, one alt per watcher, and two separate searcher alts.
- [ ] One Bee Swarm private server per watcher.
- [ ] Revo ready to install separately in RDP1, RDP3 and RDP4. The kit doesn't download it. The Vic Hop relay works with free Revo without logging in to Revo.
- [ ] Nothing extra for several Roblox windows: Account Manager's **Multi Roblox** setting does that (step 8).
- [ ] An RDP wrapper, to keep four RDP sessions active at once; read the caveat in step 2.

**You should see:** a tick beside each item before you continue.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 2. RDP wrapper and the files

1. Install an RDP wrapper, on Home and on Pro. Windows lets only one user be active at a time: connecting a second RDP user would disconnect the first, and Home has no Remote Desktop host at all. An RDP wrapper adds both, so all four users can run at once. This setup was tested with one. We don't ship or link one: pick one you trust. It changes a Windows system service, and it may go against Windows' licence terms. Your choice.
2. In your normal Windows user, open Start, type `PowerShell` and open it normally. Paste this block and press Enter:

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
$zip = "$env:TEMP\bss-vichop.zip"
Invoke-WebRequest https://github.com/Mini004/bss-vichop/archive/refs/heads/main.zip -OutFile $zip -UseBasicParsing
Expand-Archive $zip "$env:TEMP\bss-vichop" -Force
New-Item -ItemType Directory -Force C:\Users\Public\bss | Out-Null
Copy-Item "$env:TEMP\bss-vichop\bss-vichop-main\*" C:\Users\Public\bss -Force
```

All four users use this folder, `C:\Users\Public\bss`. Don't move or rename the files: every later command runs them from there.

Optional check: open File Explorer and paste `C:\Users\Public\bss` into its address bar. You should see files including `vichop-rdp.ps1`, `vichop-install.ps1`, `vichop-hub.ps1`, `vichop-hub.html`, `vichop-setup.ps1`, `vichop-watcher.ps1` and `vichop-standin.cs`.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 3. Make the users and RDP shortcuts (one command)

1. Open Start, type `PowerShell`, right-click it and choose **Run as administrator**.
2. Paste this and press Enter:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-rdp.ps1
```

3. It asks for one password for the new users `macro1` to `macro4`, twice. RDP needs one. Keep it yourself.
4. Restart the PC.

What it does, so you don't have to click through Windows settings:

| Setting | Why |
|---|---|
| Users `macro1`-`macro4`, in **Remote Desktop Users**, password never expires | A password-change prompt would stop that session. |
| Remote Desktop on, one session per user, no session limit | Four sessions at once (with the wrapper). |
| RDP over TCP only | Fixes low FPS and lag on local RDP. |
| Minimised RDP windows keep drawing | The scripts and Revo read the screen. |
| `macro1.rdp` ... `macro4.rdp` on your desktop | Fast settings: 127.0.0.2, no wallpaper, themes or animations, LAN speed, auto-reconnect. Window 1366x768. |

Other window size: add `-Width 1920 -Height 1080`. Other user names: add `-Users name1,name2,name3,name4`.

**You should see:** `made macro1` ... `made macro4`, `RDP settings applied.` and four `.rdp` files on your desktop.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 4. Open all four RDP windows

1. Double-click `macro1.rdp` on your desktop. If Windows asks about the publisher, tick **Don't ask me again** and click **Connect**.
2. Type the password from step 3, tick **Remember me**, and sign in. The first sign-in can take a minute.
3. Do the same for `macro2.rdp`, `macro3.rdp` and `macro4.rdp`. Do this before starting games.

**You should see:** four RDP windows, each with its own desktop. Keep them open.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 5. RDP1: start the hub

In **RDP1 (`macro1`)**, open PowerShell normally. Paste:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role hub
```

Keep the new hub console open. Its desktop shortcut is called **Vic Hop hub**. The installer also makes it start at this user's next login.

**You should see:** a console line beginning `Vic Hop hub on http://localhost:8090/` and a browser page at **http://localhost:8090/** titled `Vic Hop hub`. The page heading is `Private Vic Hop`. Before adding watchers it says `No watcher yet: add one with A in "Vic Hop watchers" on the watchers' desktop.` Any user on this PC can open that address.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 6. RDP1: set up main

In **RDP1**, paste this in the original PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role main
```

1. Let Roblox install if it is missing.
2. Leave the new main console open. Its desktop shortcut is **Vic Hop main**; it also starts at this user's login.
3. Open Roblox and sign in to your main account.
4. Install Revo in this Windows user. Set its Vic Hop role to **Main**.
5. In Revo's Vic Hop settings, set the relay to **Local** (everything is on one PC). Main and both searchers must use the same relay, or they never hear about each other's Vicious finds. Start Revo.

**You should see:** main's console says `hub ok (` followed by the number of reporting watchers, and a line ending `waiting for a Vicious redirect`. Zero watchers is normal at this point. You also have main's Roblox and Revo open in RDP1.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 7. RDP2: install the watcher tools

In **RDP2 (`macro2`)**, open PowerShell normally and paste:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role watcher
```

Let it finish. It installs Roblox if missing. It starts this user's Account Manager, or downloads version 3.7.2 if it cannot find one.

**You should see:** Roblox Account Manager and the menu opened by the **Vic Hop watchers** desktop shortcut. The menu shows `Watchers in this session: none` before any are added, and keys including `A add a watcher`, `S restart the watcher script` and `R auto-rejoin (Account Manager)`.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 8. RDP2: Account Manager settings (Multi Roblox and web server)

1. Close every Roblox window in this Windows user.
2. In Account Manager, click the **gear** icon at the top right. That opens **Settings**.

   ![Account Manager: the gear icon at the top right opens Settings](images/ram-main.png)

3. **General** tab: tick **Multi Roblox**. It lets several Roblox windows run in this user; without it, starting a second watcher closes the first.

   ![Settings, General tab, Multi Roblox ticked](images/ram-multi-roblox.png)

   If a box says `Roblox is currently running, multi roblox will not work if roblox is open.`, click **OK**, close the Roblox window(s) and tick it again.

   ![Warning: Roblox is currently running](images/ram-roblox-running.png)

4. **Developer** tab:
   - Tick **Enable Web Server**. Keep **Port** at `7963`. A box says Account Manager must be restarted: click **OK** (you restart it in step 5).
   - Tick **Allow LaunchAccount Method**.
   - **Webserver Password**: type a password of 6 or more letters/numbers. Keep it to yourself.
   - Leave everything else off, especially **Allow External Connections** and **Allow GetCookie Method**.

   ![Settings, Developer tab: Enable Web Server and Allow LaunchAccount Method ticked, a Webserver Password typed](images/ram-developer.png)

   ![Account Manager must be restarted to enable this setting](images/ram-restart.png)

5. Close Settings, close Account Manager and open it again (desktop shortcut **Roblox Account Manager**). Keep it running.
6. In **Vic Hop watchers**, type `R` and press Enter.
7. At `Account Manager's web server password`, type the same Webserver Password and press Enter. The typing is hidden. This is the password from step 4, not a Roblox password.

**You should see:** `Auto-rejoin for watcher(s): none.` and `No watchers here yet: A adds one.` This is normal before you add the first watcher. Account Manager stays open with Multi Roblox on.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 9. RDP2: add the first watcher

1. In Account Manager, use **Add Account** and log in to the first watcher alt.
2. Make its private server: in a web browser, sign in to roblox.com as that watcher alt, open Bee Swarm Simulator's game page, go to **Servers**, create a private server, then open that server's **Configure** page and copy its link. Use a game link like `https://www.roblox.com/games/1537690962/?privateServerLinkCode=...`. If you have a `share?code=` link, open it in a browser once and copy the address it turns into.
3. In **Vic Hop watchers**, type `A`, then Enter.
4. At the private server link question, paste its link and press Enter.
5. At `Its watcher number if the hub has it already (Enter: the hub gives a new one)`, just press Enter.
6. At the Account Manager name question, type the account name exactly as Account Manager lists it, including capitals. Press Enter.
7. Wait. Account Manager starts the account after about 20 s. Loading and the camera setup take more time.

**You should see:** `The hub made it watcher 51.` on an empty setup, then `Watcher 51: the watcher script starts that account in its private server through Account Manager in about 20 s.` A separate watcher console opens. Roblox joins the private server, zooms fully out and looks straight down. The hub gets a `Watcher 51` row with `Day` or a night phase.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 10. RDP2: add the other watchers

Repeat step 9 for each other watcher, one at a time. Give each its own account and private server. Start with about four watchers total. The hub gives the next free number, normally 52, 53 and 54.

Each `A` restarts the watcher script with all saved watchers. Keep the games windowed, on screen and not minimised; overlapping Roblox windows are OK. Don't open unrelated Roblox games in this Windows user.

**You should see:** one Roblox window per watcher. The menu lists the saved numbers after `Watchers in this session:`. The separate watcher console starts with `watchers -> http://localhost:8090 (night below green 100)` and reports lines containing `watcher 51: day (green` followed by the actual green value. Each saved watcher gets a row on the hub.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 11. RDP3 and RDP4: set up the Revo searchers

In **RDP3 (`macro3`)**, close Revo and Roblox if open. Open PowerShell and paste:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role searcher -Searcher 101
```

1. Let it finish. It installs Roblox if missing and sets up this user's searcher stand-in.
2. Open Roblox and sign in to the searcher alt.
3. Install Revo in this user.
4. Set **Vic Hop role Searcher**, **Server Hop on**, **Vic Hop > General > Hop Timeout 25**.
5. Set the Vic Hop relay to **Local**, the same as main in step 6.
6. Start Revo.
7. In **RDP4 (`macro4`)**, do the same with a different searcher alt and this command:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role searcher -Searcher 102
```

**You should see:** installer output beginning `searcher 101: this user's Roblox starts go through` and ending `(hub ok).`, or `searcher 102:` in RDP4. Each RDP has its own Revo and Roblox. The installer finishes; there is no separate searcher PowerShell window that must stay running.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 12. Check the hub page

Open **http://localhost:8090/** in any of the four users. Give it time to catch a real night and a Revo hop.

- Each watcher has its own `Watcher 51`, `Watcher 52`, etc. row.
- In daylight the phase is `Day`. At night it becomes `Night` with `queued`, then `Joining`, `Searching` and finally `Searched` as Revo works through it. Some phases can pass between page refreshes.
- Watcher reports aim for about 10 s apart. The visible page refreshes every 5 s.
- The queue line says `Queue: empty` when no unclaimed night is waiting, or names a watcher when one is waiting.
- At a night, recent events should include `alt 101 sent to watcher 51` and then `alt 101 is in watcher 51's server` for that example pairing. Searcher 102 uses the same wording with 102.
- A retry may say `alt 101 stays in watcher 51's night (Revo picked another server)`. That means the private game was kept.
- When Revo finds a Vicious and main joins, look for `main is in watcher 51's server` for that watcher.
- Counts appear after `Nights seen:` and `Searchers (Vicious = main followed it into a night):`. Before activity they can say `none`. `Vicious` here counts a main follow, not a confirmed kill.

**You should see:** current day/night phases, followed by searcher send/landing events when a night is taken, and a main event when Revo finds Vic. A night without Vic won't send main.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 13. Every day / after restarting the PC

1. Open all four `.rdp` files first, before games start. Leave every RDP window open and not minimised.
2. RDP1: **Vic Hop hub** and **Vic Hop main** start at login. Keep both consoles open. Check that the main console says `hub ok` and `waiting for a Vicious redirect`. If not, open http://localhost:8090, and once the page loads, close **Vic Hop main** and open it again from its desktop shortcut. Then start Revo.
3. RDP2: start Account Manager (Multi Roblox stays on from step 8).
4. RDP2: open **Vic Hop watchers** on the desktop, type `S` and press Enter. With `R` already set up, missing games return through Account Manager one at a time.
5. RDP3 and RDP4: start Revo.
6. Check the hub as in step 12.

**You should see:** hub/main consoles running, all watcher rows returning to `Day` or a night phase, and searcher events when a queued night is taken. You don't need to add the saved watchers again.

If it doesn't look like that, see [Known problems](README.md#known-problems).

## 14. Rules while it runs

- Keep all four RDP windows open. Step 3 makes minimised RDP windows keep drawing, but this kit has not been tested minimised: if in doubt, leave them up.
- Never **Sign out** of a macro user while it runs. That stops its programs.
- Leave hub/main consoles and Account Manager running.
- Leave watcher cameras fully out and straight down. Don't play in those windows.
- Keep private links and Account Manager details private. Main normally gets links from the hub; you don't need setup's `C` and `P`.
- To remove a watcher, use `X` in **Vic Hop watchers**, enter its number, then answer `y` to the confirmation. This removes its local auto-rejoin entry as well as its hub entry.

**You should see:** watchers staying in their own private servers, with the hub continuing to show current phases. After removal, setup says `The hub dropped watcher 51.` for that example, and the remaining watchers keep their numbers.

If it doesn't look like that, see [Known problems](README.md#known-problems).
