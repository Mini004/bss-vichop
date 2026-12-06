# bss-vichop

Private-server Vic Hop for Bee Swarm Simulator on Windows, with Revolution Macro ("Revo").

Watcher accounts sit in their own private servers and tell a small hub whether it is day or night
there. When a night starts, a searcher's next Revo hop goes into that private server instead of a
public one. When a searcher finds Vicious Bee, main is put into the same private server.

Revo is not included: it needs its own licence. Everything runs as normal Windows users (RDP
sessions) on one PC, without admin rights. Not affiliated with Roblox or Revolution Macro.

## Layout: 1 PC, 4 Windows users (RDP)

| User | Role |
|------|------|
| RDP1 | hub + main (Revo, Vic Hop role Main) |
| RDP2 | watchers (Roblox Account Manager, one private server per watcher account) |
| RDP3 | searcher 101 (Revo, Vic Hop role Searcher) |
| RDP4 | searcher 102 (more searchers: 103 ... 149, one per Windows user) |

## Step 0: get the files (once per PC)

In any user, open PowerShell and paste:

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; $z = "$env:TEMP\bss-vichop.zip"; Invoke-WebRequest https://github.com/Mini004/bss-vichop/archive/refs/heads/main.zip -OutFile $z -UseBasicParsing; Expand-Archive $z "$env:TEMP\bss-vichop" -Force; New-Item -ItemType Directory -Force C:\Users\Public\bss | Out-Null; Copy-Item "$env:TEMP\bss-vichop\bss-vichop-main\*" C:\Users\Public\bss -Force
```

Every user runs the scripts from `C:\Users\Public\bss`. Do steps 1-4 in order: the hub first.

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

Then install Revo in RDP1 and set its Vic Hop role to **Main**.

## Step 2: RDP2 (watchers), first time

1. Paste:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role watcher
   ```
   It installs Roblox, starts Roblox Account Manager (downloads 3.7.2 if this user has none) and
   opens **Vic Hop watchers** (also on the desktop).
2. In Account Manager: **Settings > Developer > Enable Web Server**, then **Web Server > Allow
   LaunchAccount** and a **password** (6+ letters/numbers). Close Account Manager and open it again.
3. In **Vic Hop watchers**: type `R`, Enter, type that password, Enter.
4. More than one watcher window in one user needs a multi-instance tool running.

## Step 3: add a watcher account (RDP2, once per account)

1. Account Manager > **Add Account** > log in to the account.
2. On that account: Bee Swarm > make its **private server** and copy its link. It must look like
   `roblox.com/games/1537690962/...?privateServerLinkCode=...` (a `share?code=` link: open it in
   a browser once and copy the address it turns into).
3. In **Vic Hop watchers**: `A`, Enter, paste the link, Enter, just Enter at the number question,
   then type the account's name exactly as Account Manager shows it, Enter.
4. The hub gives it a number: 51, then 52 ... About 20 s later the account joins its private
   server, and the hub page shows **Watcher 51: Day** (or Night). When it drops out, it is started
   again by itself.

## Step 4: RDP3 and RDP4 (searchers)

Close Revo and Roblox in that user first, then paste:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role searcher -Searcher 101
```

RDP4: the same line with `-Searcher 102`. It installs Roblox and sends this user's Roblox starts
through the Vic Hop stand-in (the hub from step 1 must be running). Then install Revo in that
user: Vic Hop role **Searcher**, Server Hop on, Vic Hop > General > **Hop Timeout 25**. Start Revo.

**Check it works** on the hub page:

- every watcher shows Day or Night, updated about every 10 s;
- at a night: "alt 101 sent to watcher 51", then "alt 101 is in watcher 51's server";
- at a Vicious: "main is in watcher 51's server".

## Every day / after a PC restart

1. Log in to all 4 users.
2. RDP1: Vic Hop hub and Vic Hop main open by themselves. Start Revo.
3. RDP2: start Account Manager, then **Vic Hop watchers** > `S`. Every watcher comes back through
   Account Manager.
4. RDP3, RDP4: start Revo.

Keep all 4 RDP windows open and not minimised (Revo and the watcher script read the screen).
Never **Sign out** of a user: that stops everything in it.

## When something is off

- Main went to a public server: the **Vic Hop main** window is not open in RDP1. Run step 1's
  main line again.
- A watcher is "quiet": its game or script stopped, or its window is minimised. Press `S` in Vic
  Hop watchers.
- "landed in a server no watcher reports": press **Link** on that watcher's row on the hub page
  and paste the right link.
- Roblox will not start, or broke after an update: in that user run
  ```powershell
  powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role roblox
  ```
  (in a searcher user it also puts the stand-in back).

## What has been tested

- In daily use (with a Linux version of the hub): the watcher script with Account Manager
  auto-rejoin, the searcher stand-in, and main following into the private server.
- The Windows hub (`vichop-hub.ps1`) and the installer: automated checks, the hub started on a
  second PC, the watcher and main roles run in real users. A whole Windows-only setup from
  scratch has not been run yet.

## Files

| File | What it does |
|------|--------------|
| `vichop-install.ps1` | sets one Windows user up for one role (`-Role hub, main, watcher, searcher, roblox`) |
| `vichop-hub.ps1`, `vichop-hub.html` | the hub and its page on http://localhost:8090 |
| `vichop-main.ps1` | puts main into the watcher's private server when Revo sends it to a searcher's Vicious |
| `vichop-setup.ps1`, `vichop-setup.cmd` | the **Vic Hop watchers** menu (add watchers, Account Manager, restart) |
| `vichop-watcher.ps1` | reports each watcher's day/night to the hub and restarts dropped watchers |
| `vichop-searcher.ps1`, `vichop-standin.cs` | the searcher's stand-in for Roblox starts |

## License

MIT, see [LICENSE](LICENSE).
