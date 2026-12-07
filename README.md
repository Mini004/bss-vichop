# bss-vichop

Private-server Vic Hop for Bee Swarm Simulator on Windows, with Revolution Macro ("Revo").

**Status: early and buggy.** Every part has run in daily use, but a whole setup from scratch on a
new PC has not been done yet. Expect to fix things yourself.

**Not a cheat.** Nothing here reads or changes Roblox's memory or files. The scripts only look at
the screen and send normal mouse input, like Natro or Revo. Not affiliated with Roblox or
Revolution Macro. Revo is not included: download it yourself. The free version is enough, and the
Vic Hop relay between main and the searchers works without logging in to Revo.

## How it works

1. **Watchers:** alt accounts, each sitting AFK in its own Bee Swarm private server.
2. Every 10 seconds the watcher script checks each watcher's screen: day or night?
3. When a night starts, the next server hop of a **searcher** (Revo) goes into that private server
   instead of a public one. The searcher looks for Vicious Bee there.
4. When a searcher finds Vicious Bee, your **main** (Revo) is put into the same private server.

A small **hub** (a PowerShell web server on http://localhost:8090) connects the parts: watchers
report to it, searchers and main ask it where to go. Its page shows every watcher's day/night and
what happened.

<details>
<summary>The same, in technical detail</summary>

- **Night check** (`vichop-watcher.ps1`): every 10 s it raises each watcher's Roblox window
  (no focus change), reads 5 grass points (from a 1280x720 layout, scaled to the window) and takes
  the median green value: below 100 is night. Once per server, 20 s after it first shows up, it
  zooms all the way out and turns the camera straight down so the points see grass. Every 4 min it
  sends a wheel notch and a right click against Roblox's 20-minute idle kick. Readings go to the hub
  (`POST /api/vichop/watch`) and to `%LOCALAPPDATA%\bss\watch.jsonl`.
- **Auto-rejoin:** a watcher whose game closed or disconnected is started again through Roblox
  Account Manager's web server (`LaunchAccount` with the watcher's private server link).
- **Searcher** (`vichop-searcher.ps1`, `vichop-standin.cs`): the installer compiles a small
  stand-in program and points this Windows user's `roblox://` and `roblox-player://` link handlers
  at it. Every Roblox start Revo makes goes through it: at a night no other searcher took, it
  starts Roblox for that watcher's private server instead of Revo's public one. Otherwise it passes
  the start on unchanged.
- **Main** (`vichop-main.ps1`): Revo's searcher reports the Vicious to main with the public server
  it thinks it is in, so main's Revo starts Roblox for that public server. The script sees that new
  Roblox process, stops it before it connects, and starts Roblox for the watcher's private server
  instead. It then checks main's Roblox log: not in that server within 45 s means it tries again
  (at most 3 times, only while that night lasts).
- **Hub** (`vichop-hub.ps1`): watchers are numbered 51-99, searchers 101-149. Private server links
  are stored encrypted for the hub's Windows user (DPAPI) and handed out only to the scripts.
  Events are logged to `%LOCALAPPDATA%\bss\hub\vichop.jsonl`.

</details>

## What you need

| What | Why |
|------|-----|
| A Windows 10/11 **Pro** PC | Windows Home cannot accept Remote Desktop (RDP) connections. |
| A way to run several RDP sessions at once | Windows Pro allows only 1 active session. See step A. |
| RAM: tested with 32 GB | Every watcher, searcher and main is its own Roblox. |
| Alt accounts | 1 per watcher, 1 per searcher. Main is your own account. |
| 1 Bee Swarm private server per watcher | The watcher sits in it. |
| Revolution Macro (free, no login needed) | Revo plays main and the searchers (Vic Hop roles Main and Searcher). |
| A multi-instance tool | More than 1 Roblox window in one Windows user (the watchers' user). |

**How many watchers?** Start with 4. More watchers check more servers, so you catch more nights,
but each one costs RAM. 7 watchers in one user crashed on our PC.

## Layout: 1 PC, 4 Windows users

Each part runs in its own Windows user, and you look at each user through its own RDP window on
your desktop. That way they don't fight over one mouse and screen.

| Windows user | Runs |
|--------------|------|
| RDP1 (e.g. `macro1`) | hub + main (Revo, Vic Hop role Main) |
| RDP2 (`macro2`) | all watchers (Roblox Account Manager, one private server per watcher) |
| RDP3 (`macro3`) | searcher 101 (Revo, Vic Hop role Searcher) |
| RDP4 (`macro4`) | searcher 102 (more searchers: 103 ... 149, one Windows user each) |

## Step A: Windows users and RDP (once per PC, needs admin)

1. **Turn Remote Desktop on:** Settings > System > Remote Desktop > On.
2. **Several sessions at once:** Windows Pro lets only one user be active at a time. Connecting a
   second RDP user would disconnect the first. To run all 4 at once you need an RDP wrapper. This
   setup was tested with one. We don't ship or link one: pick one you trust. It changes a Windows
   system service, and it may go against Windows' licence terms. Your choice.
3. **Make the users:** open PowerShell as admin (Start, type `PowerShell`, right-click, *Run as
   administrator*) and paste. It asks you for a password for each user: RDP needs one.
   ```powershell
   foreach ($u in 'macro1','macro2','macro3','macro4') { net user $u * /add; net localgroup "Remote Desktop Users" $u /add }
   ```
4. **One RDP window per user:** press Win+R, type `mstsc`, Enter, then *Show Options*.
   - Computer: `127.0.0.2`. Not `127.0.0.1` or `localhost`: Windows refuses RDP to those.
   - User name: `macro1`.
   - Display tab: a window, not full screen (e.g. 1366x768), so you can see all of them.
   - General tab: *Save As* `macro1.rdp` on your desktop.

   Do the same for `macro2`, `macro3` and `macro4`. Double-click a `.rdp` file to connect. The
   first login of each user takes a minute.

## Step B: get the files (once per PC)

In any user, open PowerShell and paste:

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; $z = "$env:TEMP\bss-vichop.zip"; Invoke-WebRequest https://github.com/Mini004/bss-vichop/archive/refs/heads/main.zip -OutFile $z -UseBasicParsing; Expand-Archive $z "$env:TEMP\bss-vichop" -Force; New-Item -ItemType Directory -Force C:\Users\Public\bss | Out-Null; Copy-Item "$env:TEMP\bss-vichop\bss-vichop-main\*" C:\Users\Public\bss -Force
```

This puts the scripts in `C:\Users\Public\bss`, where every user can run them. Do steps 1-4 in
order: the hub first.

## Step 1: RDP1 (hub + main)

Paste the first line, wait for it to finish, then the second:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role hub
```
```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role main
```

- A **Vic Hop hub** window opens and stays open. The hub page opens: http://localhost:8090 (any
  user of the PC can open it).
- Roblox installs if it is missing. A **Vic Hop main** window opens and stays open ("waiting for a
  Vicious redirect").
- Both open again by themselves at every login of RDP1. Never close them.

Then log in to Roblox with your main account, install Revo in RDP1 and set its Vic Hop role to
**Main**.

## Step 2: RDP2 (watchers), first time

1. Paste:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role watcher
   ```
   It installs Roblox, starts Roblox Account Manager (downloads 3.7.2 if this user has none) and
   opens **Vic Hop watchers** (also on the desktop).
2. In Account Manager: **Settings > Developer > Enable Web Server**, then **Web Server > Allow
   LaunchAccount** and a **password** (6+ letters/numbers). Close Account Manager and open it again.
3. In **Vic Hop watchers**: type `R`, Enter, type that password, Enter. Now dropped watchers rejoin
   by themselves.
4. Start your multi-instance tool. Without it, opening a second Roblox window closes the first.

## Step 3: add a watcher account (RDP2, once per account)

1. Account Manager > **Add Account** > log in to the account.
2. On that account: Bee Swarm > make its **private server** and copy its link. It must look like
   `roblox.com/games/1537690962/...?privateServerLinkCode=...`. A `share?code=` link does not work
   as it is: open it in a browser once and copy the address it turns into.
3. In **Vic Hop watchers**: `A`, Enter, paste the link, Enter, just Enter at the number question,
   then type the account's name exactly as Account Manager shows it, Enter.
4. The hub gives it a number: 51, then 52 ... About 20 s later the account joins its private
   server, and the hub page shows **Watcher 51: Day** (or Night).

To remove a watcher: `X`, Enter, its number, `y`. That closes its window, removes it from the hub
and restarts the watcher script. The other watchers keep their numbers and links.

## Step 4: RDP3 and RDP4 (searchers)

Close Revo and Roblox in that user first, then paste:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role searcher -Searcher 101
```

RDP4: the same line with `-Searcher 102`. It installs Roblox and sends this user's Roblox starts
through the Vic Hop stand-in (the hub from step 1 must be running). Then log in to Roblox with
the searcher's alt, install Revo in that user and set: Vic Hop role **Searcher**, Server Hop on,
Vic Hop > General > **Hop Timeout 25**. Start Revo.

**Check it works** on the hub page:

- every watcher shows Day or Night, updated about every 10 s;
- at a night: "alt 101 sent to watcher 51", then "alt 101 is in watcher 51's server";
- at a Vicious: "main is in watcher 51's server".

## Every day / after a PC restart

1. Open all 4 `.rdp` files first, **before** any game runs: a new RDP connection has closed the
   Roblox games in the other users.
2. RDP1: Vic Hop hub and Vic Hop main open by themselves. Start Revo.
3. RDP2: start Account Manager and your multi-instance tool, then **Vic Hop watchers** > `S`.
   Every watcher comes back through Account Manager.
4. RDP3, RDP4: start Revo.

Rules while it runs:

- Keep all 4 RDP windows open and **not minimised**. A minimised RDP window stops drawing, and Revo
  and the watcher script read the screen.
- Never **Sign out** of a user: that stops everything in it.

## When something is off

- **Main went to a public server:** the **Vic Hop main** window is not open in RDP1. Run step 1's
  main line again.
- **A watcher is "quiet"** on the hub page: its game or the watcher script stopped, or its RDP
  window is minimised. Press `S` in Vic Hop watchers.
- **A watcher says Night in the daytime:** its camera went back to Roblox's default view, so the
  grass points see something dark. Press `S` in Vic Hop watchers: the camera is turned down again
  20 s later. (A fix that re-aims it every 4 min is being tested.)
- **"landed in a server no watcher reports":** press **Link** on that watcher's row on the hub page
  and paste the right link.
- **Roblox will not start, or broke after an update:** Roblox's installer can fail in one user
  while other users run Roblox ("Access is denied" on their processes). In that user run
  ```powershell
  powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role roblox
  ```
  (in a searcher user it also puts the stand-in back).

## What has been tested

- In daily use: the watcher script with Account Manager auto-rejoin (4 watchers in one RDP user),
  the searcher stand-in, main following into the private server, removing a watcher (`X`).
- The Windows hub (`vichop-hub.ps1`) and the installer: automated checks, the hub started on a
  second PC, the watcher and main roles run in real users.
- Not yet: a whole Windows-only setup from scratch on a new PC.

## Files

| File | What it does |
|------|--------------|
| `vichop-install.ps1` | sets one Windows user up for one role (`-Role hub, main, watcher, searcher, roblox`) |
| `vichop-hub.ps1`, `vichop-hub.html` | the hub and its page on http://localhost:8090 |
| `vichop-main.ps1` | puts main into the watcher's private server when Revo sends it to a searcher's Vicious |
| `vichop-setup.ps1`, `vichop-setup.cmd` | the **Vic Hop watchers** menu (add/remove watchers, Account Manager, restart) |
| `vichop-watcher.ps1` | reports each watcher's day/night to the hub and restarts dropped watchers |
| `vichop-searcher.ps1`, `vichop-standin.cs` | the searcher's stand-in for Roblox starts |

## License

MIT, see [LICENSE](LICENSE).
