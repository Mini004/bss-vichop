# bss-vichop

Private-server Vic Hop for Bee Swarm Simulator on Windows, using Revolution Macro (Revo) for main and searchers. **Status: early and buggy.** Parts have run in daily use, but a whole fresh setup on a new PC has not been done. **Not a cheat:** it uses screen checks, normal input, Roblox launches and Roblox's own logs; it does not read or modify game memory. Start with the [step-by-step guide](GUIDE.md). Revo is not included. Its free version is enough for the Vic Hop relay, without logging in to Revo (reported by the user). Not affiliated with Roblox or Revolution Macro.

## How it works, technically

This describes the shipped Windows kit. File names below refer to the flat public download.

### Hub and numbering

`vichop-hub.ps1` runs a PowerShell 5.1 `HttpListener` at **http://localhost:8090/**. All four Windows users on the same PC reach it. Use `localhost`, not `127.0.0.1`: the listener answers the name it registered. The default listener needs no admin rights. `-Port` changes the hub's port, but the other roles would also need the matching `-Hub` URL. The installer uses port 8090.

Watchers are **51-99**. Setup's `A` asks the hub for the lowest free number, or uses an existing number you enter. Searchers are **101-149**, one number per Windows user, with no registration step. Main has no number.

The hub handles one request at a time. `Set-Watch` records day/night/out reports. `Get-Queue` orders unclaimed nights by start time, then watcher number. Reports at least 60 s old are quiet and cannot supply a queued night. `Get-Night` gives a night to one searcher. Its phases are `joining`, `searching` after a matching landing, and `searched` when that searcher next hops. A night stays taken until it ends, even if the searcher fails to join.

`vichop-hub.html` refreshes every 5 s while the page is visible. Rows show `Day`, `Night`, `Joining`, `Searching`, `Searched`, `out`, `not reporting` or `quiet` plus an age. `Link` replaces a link; submitting an empty link removes the hub's watcher entry. `Copy link` copies it without displaying it in the table. Add accounts through setup's `A`; there is no add button on this page.

Counts survive a hub restart. Live reports, leases and recent events do not. The hub retains 100 recent events in memory, returns the newest 30 through the API, and displays the newest 10. `Vicious` counts main's follow reports that match a watcher/searcher. The report comes from the logged join; it is not proof of an accepted connection or a kill.

### Watcher: screen, camera and rejoin

`vichop-watcher.ps1` watches several Roblox windows in one Windows session. It restores number-to-process mappings from `watch-pids.txt`, checking process start times. Without a saved mapping, it assigns windows in game-start order. An Account Manager relaunch is matched to a process that did not exist before the launch.

Each loop aims for **10 s**. Camera work, launches and network waits can make it longer. `Up` raises each window without activating it. `Read-Greens` reads these five client coordinates from a 1280x720 layout, scaled to the current client size:

```text
(100,230)  (480,460)  (780,430)  (1130,260)  (820,120)
```

Covered or off-screen points are skipped. At least three points must be readable. The middle sorted green value is night when **below 100** (`-NightG`, default 100); otherwise it is day. This is a grass brightness check, not recognition of the sky or a night message.

`Read-Log` reads the window's Roblox Player log for its server and a later disconnect. A missing window, minimised window, unreadable grass or disconnected game reports `out`, rather than treating a dark disconnect dialog as night.

Once the server has first been seen for **20 s**, `Use` focuses the window through its title bar, then `Set-Camera` runs twice: zoom fully out and right-drag straight down. This is once per server, or again after a detected disconnect. **The shipped script does not re-aim the camera every four minutes.** Every **240 s** it instead sends one zoom-out wheel notch and a right click without dragging, to prevent Roblox's 20-minute idle kick. `-NoCamera` skips initial camera setup. `-Once` prints one reading pass without input or hub reports.

With setup's `R` configured, a missing or disconnected watcher is eligible for auto-rejoin after **20 s**. A window with no server becomes eligible after it has run for **180 s**, then the 20 s delay. `Start-Rejoin` gets the link from the hub and makes a GET request to Account Manager at **http://localhost:7963/LaunchAccount** with query parameters `Account`, `PlaceId` (1537690962), `JobId` (the whole private server link) and `Password`. `-Ram` changes that address; keep Account Manager's default port for the walkthrough.

Launches are serial. A probable launch waits up to **180 s** for a new window. A launch error with a reason can retry after **60 s**. Account Manager 3.7.2 can return HTTP 400 with no text even when it launches successfully; the script waits for a window in that case. Account Manager holds the Roblox logins. The watcher script uses its web password, not Roblox passwords.

### Searcher stand-in

`vichop-searcher.ps1` compiles `vichop-standin.cs` to `vichop-roblox.exe` and changes this user's `roblox://` and `roblox-player://` handlers under `HKCU\Software\Classes`. It saves the previous handlers. `-Remove` restores them and deletes the stand-in configuration. Stop Revo and close Roblox before installing or reinstalling it.

The stand-in intercepts a Bee Swarm public start containing `placeId=1537690962&gameInstanceId=...`. It asks the hub for a night. With one available, it fetches that watcher's link and starts Roblox with `roblox://experiences/start?placeId=1537690962&linkCode=...`. With no queued night, no working hub, or another kind of launch, it passes the original arguments through.

Before a private start it closes this session's existing Roblox game. This avoids handing the private link to a running client, which closed the game in tests. It stays alive with its child game and uses a kill-on-close Windows job, so Revo can stop the game through the stand-in.

Revo may immediately start another public server when the old game closes. `standin-last.txt` suppresses those starts for **30 s**, or the original public server's retries for **120 s**. The first 20 s allow for startup; after that the saved private process must still be running. Suppressed starts post `kept:true` to the hub, which records their public IDs as aliases of that night. The stand-in checks fresh Player logs once a second for up to **120 s**, while its child runs, and reports the first joined server through `/api/vichop/landed`.

Revo does the actual field search and Vicious detection. The kit does not replace that logic. The setup instruction is Vic Hop role **Searcher**, **Server Hop on**, Vic Hop > General > **Hop Timeout 25**.

### Main

`vichop-main.ps1` runs alongside main's Revo. Revo's searcher reports a Vicious using the public server it originally picked, even though the stand-in put it in a private one. Main's Revo then starts Roblox for that public ID.

The script checks new Roblox processes in its own session about every **300 ms**. `Find-Redirect` matches the public ID against redirects less than **600 s** old. For searchers 101-149 it also requires a matching `landed` event within **300 s** either side of the redirect; a kept alias can come after the landing. It stops the public start and starts the watcher's private link instead. A private game already running is kept. `Test-InWatcher` prevents a redundant restart when main is there already.

If the start escapes interception, the log fallback opens the private link after main's public join. This can be too late to avoid a save-lock kick. Links come from the hub; the optional local links file is a fallback when a usable hub link cannot be read.

`Start-Private`, `Get-JoinState` and `Step-Want` check fresh log text every **3 s**. Success requires the watcher's server and `Connection accepted from`. A failure, disconnect, wrong accepted server, or no success in **45 s** can retry, no sooner than **10 s** after the last start. There are at most **3 tries**, and retries require the watcher still to report night. Separately, a changed logged server after a private start goes to `/api/vichop/main`; that report does not wait for the acceptance check.

### Setup menu and installer roles

`vichop-setup.ps1` manages the watchers in its Windows session. `vichop-setup.cmd` is a launcher for that menu. Use the installer's **Vic Hop watchers** desktop shortcut for the setup in the guide; it passes the hub URL explicitly.

| Key | Action |
|---|---|
| `A` | Add a link and number; with `R` done, ask for the Account Manager account and start it through the watcher script. Otherwise join through the browser. |
| `R` | Save Account Manager's web password and account mappings, then restart the watcher script. Can be done before adding accounts. |
| `S` | Restart the watcher script with this session's saved numbers. With `R` done it also brings back missing games. |
| `J` | Join all again. With Account Manager configured, use auto-rejoin; otherwise ask before closing open games and join in order through the browser. |
| `X` | Ask which watcher to remove and confirm; close its known window, remove local entries, restart the remaining watchers, then remove the hub entry. |
| `C` / `P` | Copy links for main / merge them into main's fallback file. Normally unnecessary: main asks the hub. |
| `Q` | Quit the setup menu. |

`vichop-install.ps1` runs from the shared download folder. Roles need no admin in the normal setup:

| `-Role` | What it installs or starts |
|---|---|
| `hub` | Desktop and Startup shortcuts named `Vic Hop hub`, starts the hub if none answers, opens its page. |
| `main` | Roblox if missing; desktop and Startup shortcuts named `Vic Hop main`; replaces this session's running main script. |
| `watcher` | Roblox if missing; finds and starts Account Manager, or downloads 3.7.2 if absent; desktop shortcut `Vic Hop watchers` and opens the menu. |
| `searcher -Searcher 101` | Roblox if missing; compiles and installs the stand-in for that number. No persistent PowerShell agent or Startup guard. |
| `roblox` | Runs Roblox's installer again, repairs missing link targets, then reinstalls the stand-in if `standin.txt` exists. |

Roblox comes from its own download endpoint. Account Manager comes from its GitHub 3.7.2 release. Revo must be installed separately. Several watcher windows in one user use Account Manager's **Multi Roblox** setting. Hub and main start at this user's login; watchers and Revo need the daily startup steps in the guide. Shortcut names above are not custom console window titles set by these scripts.

### HTTP endpoints

These are local hub routes, not Account Manager routes. Mutating requests use JSON and `X-BSS: 1`; link reads also need that header. The fixed header is a request guard, not a login or a secret.

| Method and path | Used by / body or response |
|---|---|
| `GET /` | Browser: `vichop-hub.html`. |
| `GET /api/vichop` | Page, installers and main: watchers, outside numbers, queue, counts and recent events. |
| `GET /api/link/N` | Watcher, stand-in, main and Copy link: private link as text. |
| `POST /api/vichop/outside` | Setup `A`: `{link}`; returns `{n}`. |
| `POST /api/vichop/outside/N` | Setup/page: `{link}` sets N; an empty link removes it. |
| `POST /api/vichop/watch` | Watcher: `{alt,state,server,g,...}`. State is `day`, `night` or `out`; hub uses receipt time. |
| `POST /api/vichop/hop` | Stand-in: `{alt,public}`; returns `{watcher,to}` or `{}`. `kept:true` records an alias without taking another night. |
| `POST /api/vichop/landed` | Stand-in: `{alt,server}`; hub compares it with the assigned watcher's server. |
| `POST /api/vichop/main` | Main: `{server}`; hub records the matching watcher/searcher, or a mismatch. |

### Where things are stored

Paths below are relative to **`%LOCALAPPDATA%\bss` in the Windows user running that part**. Shared scripts stay in `C:\Users\Public\bss`.

| File | Contents |
|---|---|
| `hub\links.txt` | Watcher links encrypted with Windows DPAPI for the hub's Windows user. |
| `hub\vichop.jsonl` | Hub events; counts are rebuilt from it at startup. |
| `vichop-watchers.txt` | This watcher session's `N link` entries, in plain text. |
| `vichop-ram.txt` | Watcher-to-Account-Manager account mappings, in plain text. |
| `ram-password.txt` | Account Manager web password encrypted with DPAPI for the watcher user. |
| `watch-pids.txt` | Watcher numbers, process IDs and start ticks for mapping windows. |
| `watch.jsonl` | Per-watcher readings and server IDs. |
| `standin.txt` | Searcher's hub URL and number. |
| `roblox-handlers.txt` | Saved protocol handlers for `-Remove`. |
| `vichop-roblox.exe`, `standin-last.txt` | Compiled stand-in and recent private-start state. |
| `searcher.jsonl`, `main.jsonl` | Searcher launches/landings and main actions. |
| `vichop-links.txt` | Optional plain-text link fallback for main. |

Roblox's own logs are under `%LOCALAPPDATA%\Roblox\logs`. The kit reads them. DPAPI does not encrypt the separate plain-text watcher/fallback files or clipboard copies. Keep links, account mappings and Account Manager credentials private.

### Data flow at night and at a Vicious

1. A watcher reads night and posts `/api/vichop/watch`. The hub logs `night` and queues it.
2. At Revo's next public hop, the searcher stand-in posts `/api/vichop/hop`. The hub leases the oldest available night and logs `redirect`.
3. The stand-in reads `/api/link/N`, starts that private server and posts `/api/vichop/landed`. A matching server becomes `Searching`; a mismatch is shown on the page.
4. Revo searches. Its next ordinary hop marks that night `Searched`. A day/out report ends the night and clears its lease.
5. If Revo finds Vicious, its own relay tells main's Revo. There is no separate Vicious-find POST in this kit.
6. Main's Revo launches the public ID it was told. Main's script matches the confirmed redirect or kept alias, opens the private server and watches for an accepted join. It also reports a changed logged server to `/api/vichop/main`. The page says `main is in watcher 51's server` for a matching example. Revo handles main's play there.

## Requirements and layout

Windows 10/11 (Home or Pro), simultaneous RDP sessions through an RDP wrapper, plenty of RAM (32 GB tested), your main plus one alt per watcher and per searcher, one private server per watcher, Revo, Roblox Account Manager with **Multi Roblox** on for the watchers. Start with about four watchers. Seven in one Windows user crashed in use; the cause is unknown.

Windows normally allows only one active session, and Home has no Remote Desktop host. An RDP wrapper adds both, so Home works as well as Pro. This setup was tested with one. We don't ship or link one: pick one you trust. It changes a Windows system service, and it may go against Windows' licence terms. Your choice.

| Windows user | Runs |
|---|---|
| RDP1 (`macro1`) | Hub + main, Revo Vic Hop role Main. |
| RDP2 (`macro2`) | All watchers, Account Manager (Multi Roblox on). |
| RDP3 (`macro3`) | Searcher 101, Revo Vic Hop role Searcher. |
| RDP4 (`macro4`) | Searcher 102, Revo Vic Hop role Searcher. |

Use the [guide](GUIDE.md) for user creation, RDP connections, downloads and startup.

## Known problems

**Open** means the shipped kit still has the problem or limit. **Fixed in shipped files** describes code present in this download; it does not imply a fresh setup or every recovery path has been tested live.

### Still open and setup limits

| Symptom | Cause / status | Workaround |
|---|---|---|
| Watcher says Night during the day; one long `Searched` night stops new nights. | **Open.** Camera can return to the default view. Grass points then hit dark pad/hive pixels. The shipped camera setup runs once per server. | `S` in Vic Hop watchers; after the server is seen, camera setup waits 20 s. Leave its view fully out and straight down. Periodic camera re-aim is not shipped. |
| All watchers go quiet after a log read; console has `Add-Content` / file in use. | **Open.** A long external read locked `watch.jsonl`. Its append has no try/catch and terminates the script. | Read a copy or only a short tail. Release the reader, then `S`. Log-lock recovery is not shipped. |
| Nights end `not searched`; no searcher events or `searcher.jsonl`. | **Open.** Roblox can register its protocol handlers back to itself, bypassing the stand-in, likely during an update. | Stop Revo, close Roblox and rerun that user's searcher install command. The automatic handler guard is not shipped. |
| Watcher is `quiet`, `out` or `not reporting`. | **Open operational limit.** Game/script stopped, window is minimised/off screen, input failed, or reports cannot reach the hub. `quiet` starts at 60 s without a report. | Keep RDP and Roblox windows visible. Start Account Manager (Multi Roblox on), then `S`; check the watcher console. |
| Games in other users close when connecting another RDP. | **Open; exact cause unknown.** Seen when opening a new RDP connection. | Connect all four RDPs before games start. Account Manager auto-rejoin brings watchers back; restart Revo as needed. |
| Screen checks/input stop after minimising RDP, or all work stops after signing out. | **Open operational limit.** These roles need live interactive desktops; signing out ends that user's programs. | Keep all RDP windows open and not minimised. Do not sign out. |
| Seven watchers in one user crash. | **Open; cause unknown.** Every account adds a Roblox client and resource use. This is an observation, not a measured hard limit. | Start with about four and leave RAM headroom. |
| A second watcher closes the first. | **Setup limit.** Roblox allows one window per user unless Account Manager's **Multi Roblox** is on. | Turn on **Multi Roblox** in Account Manager's Settings (gear icon, General tab), then press `S` in Vic Hop watchers. |
| RDP disconnects the other user, or Home cannot host it. | **Setup limit.** Windows has one active session without a wrapper; Home has no RDP host without one. | Use the requirements above and the guide's RDP caveat. |
| Rejoin says `Invalid Account`, `Invalid Password`, or cannot connect. | **Setup limit.** Account name must match Account Manager's Username exactly, capitals included; login may have expired, web password may be wrong/short, or web server/launch permission is off. | Use the existing Account Manager settings in the guide, a 6+ character web password, and `R` to correct mappings/password. Keep Account Manager running. |
| Add rejects a `share?code=` link. | **Input limit.** Setup accepts the Bee Swarm game link with `privateServerLinkCode=`, not the share form. | Open the share link in a browser once and copy the address it turns into. |
| Searcher `landed in a server no watcher reports`. | **Open configuration problem; cause may be a wrong link.** Reported server does not match the intended watcher. | Use that row's `Link` button to set the right link. If it names another watcher instead, the saved window-to-number mapping is wrong: close those watcher games and press `S`, so Account Manager starts each one again for its own number (changing the start order does not fix saved mappings). |
| Main's console shows no `hub ok`, or its loop stopped. | **Open.** Main asks the hub once at start (`vichop-main.ps1`, `Get-Hub`); if the hub was not answering yet (both start at login), main can stop while its console stays open. | Open http://localhost:8090 first. When the page loads, close **Vic Hop main** and open it again from the desktop shortcut. Check for `hub ok` and `waiting for a Vicious redirect`. |
| Main still visits a public server before the private one; possible error 267 save-lock kick. | **Open timing limit.** A start can escape interception or hand its link to an already-running game. The log fallback then acts after joining. | Keep Vic Hop main running; let its private-join recovery run. No guaranteed prevention is shipped. |
| Main's private join says the experience ended/server became unavailable. | **Open; cause unknown.** Failure was seen more than once. | Shipped recovery allows 45 s per attempt, at most three tries while night lasts. Recovery for this exact live error was not verified. |
| Main cannot match an older redirect, or a failed searcher's night stays taken. | **Shipped limits.** Main uses recent API events only (30), with a 10-minute redirect window; a night is not released on failed landing. | Keep the hub running and watch fresh events. The next day/night cycle clears the taken night. There is no manual retry/release control. |
| Hub restart loses active queue/phase and recent routing evidence. | **Shipped limit.** Only links and counts are restored. | Let watchers report again; avoid restarting during a search or follow. |
| `X` removed the watcher locally but the hub still shows it, or says no window is known. | **Recovery limit.** Hub was unreachable or no valid saved process mapping existed. | Close the removed watcher's window yourself if asked. Use its hub `Link` button and leave the link empty. |

### Fixed in shipped files, with remaining limits noted

| Symptom | Cause / shipped fix | Workaround if seen again |
|---|---|---|
| Main goes to public after a PC restart. | Main script was started by hand and did not return at login. **Installer fix:** `-Role main` creates a Startup shortcut. | Run the main role once in RDP1; keep its console running. Startup does not revive a window you close later. |
| Main console ended with a missing `FilePath`. | The Roblox process had already exited and its executable path was gone. **Fixed:** `Get-RobloxExe` falls back to the newest installed player; loop errors are caught. | Rerun main's installer if its console is stopped. |
| False `main followed a redirect into a server no watcher reports` after a successful follow. | A redundant private start left follow-report state set. **Fixed:** `Test-InWatcher` keeps the existing private game without setting a new follow. | Check fresh landing/main events; a real mismatch can still occur. Fix has automated checks, not a recorded live regression pass. |
| Roblox will not start, or update gives `Access is denied`. | Installer can fail in one user while others run Roblox, leaving broken handlers. **Repair shipped:** Roblox-only role repairs missing targets and reinstalls a configured searcher's stand-in. | Run the command below in the affected user; stop Revo/Roblox there first if it is a searcher. |
| Account Manager returns HTTP 400 but a game opens. | 3.7.2 returned an empty error response for successful launches. **Handled:** treat a textless response as a probable launch and wait for its window. | Watch for a new game; errors with a reason still need correction. |
| Auto-rejoin launches twice, stalls on a stray window, or swaps watcher numbers after restart. | Earlier matching used process start time and a shorter wait; the original missed match's cause is unknown. **Mitigated:** compare pre-launch process IDs, wait 180 s, persist process/start-time mappings. | `S` after checking the games. If mapping is absent, start windows in saved watcher order. |
| Searcher leaves private immediately; main follows a Vicious to the wrong server. | Swapping Roblox after Revo launched it made Revo hop again. Running Roblox also handed links between processes; Revo's next public start displaced the private one. **Fixed approach:** stand-in before launch, cold private start, kept-start suppression/aliases and confirmed-landing filter for main. Real Revo nights and a main follow were observed with these safeguards. | Reinstall the stand-in if bypassed. Use searcher Hop Timeout 25. A failed landing still consumes that night. |
| Removed watcher starts again, or remaining numbers shift. | Removing only a hub entry leaves local auto-rejoin active. **Removal workflow shipped:** setup `X` closes its known game, drops local entries and restarts remaining watchers before removing it on the hub. | Remove through `X`, not only the page. A hub/window failure needs the manual cleanup described above. |

Roblox repair command:

```powershell
powershell -ExecutionPolicy Bypass -File C:\Users\Public\bss\vichop-install.ps1 -Role roblox
```

## What has been tested / not tested

- Daily-use evidence includes four watcher clients in one RDP user, Account Manager auto-rejoin, the searcher stand-in with real Revo, private landings in roughly 5-6 s in recorded runs, and main following a Windows searcher's find. The old README also reports watcher removal in use; its dated implementation entry records 15 fake-process checks and had not yet run it live at that point.
- The Windows hub had 37 automated checks, including guards, link encryption, queue/lease events, mismatches, counts and persistence. Its page script was syntax-checked and viewed with sample data. The hub started on a second PC; watcher and main roles have run in real users.
- Installer helpers had 15 checks against temporary folders/registry keys. Setup's add/move path had 12 checks. The stand-in had 25 checks including kept starts. Main's executable fallback, routing filter, duplicate-follow protection and retry logic had automated checks.
- **Not tested:** a whole fresh Windows-only setup from scratch on a new PC. Partial use on a second PC found the handler-overwrite problem; it does not establish a successful fresh setup.
- No recorded live verification of retry recovery for the specific server-unavailable error, or of the duplicate-follow fix. Automated checks are not proof those failures are gone in use.
- The four-minute camera re-aim and log-append error recovery are not in the shipped watcher. The automatic searcher-handler guard is not included either. Other Revo free-version features were not checked.

## Files

| File | Purpose |
|---|---|
| `README.md` | Technical behavior, limits and known problems. |
| `GUIDE.md` | Beginner setup and daily startup. |
| `vichop-rdp.ps1` | Once per PC, as admin: macro users (password never expires, Remote Desktop Users), RDP on with one session per user and no session limit, TCP-only RDP, minimised RDP windows keep drawing, fast `.rdp` shortcuts for 127.0.0.2. |
| `vichop-install.ps1` | Per-user installer for hub, main, watcher, searcher and Roblox-only roles. |
| `vichop-hub.ps1` | Local HTTP coordinator, links, queue, events and counts. |
| `vichop-hub.html` | Hub page, status rows, Link and Copy link. |
| `vichop-setup.ps1` | Watcher setup/removal/rejoin menu; optional fallback links for main. |
| `vichop-setup.cmd` | Runs the setup script beside it and pauses on exit. |
| `vichop-watcher.ps1` | Screen readings, camera/anti-idle mouse input and Account Manager rejoin. |
| `vichop-searcher.ps1` | Compile/install/remove the searcher protocol stand-in. |
| `vichop-standin.cs` | Searcher launch routing, retry suppression and landing reports. |
| `vichop-main.ps1` | Redirect main, verify/retry private joins and report its server. |
| `LICENSE` | MIT licence. |

## License

MIT. See [LICENSE](LICENSE).
