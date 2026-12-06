// vichop-standin: private-server Vic Hop for a Windows searcher (Revo in its searcher role, in an
// RDP user like macro3). The Windows twin of server/revo-shim: Revo's own Roblox start is changed
// before Roblox runs. vichop-searcher.ps1 compiles this to %LOCALAPPDATA%\bss\vichop-roblox.exe and
// points that user's roblox / roblox-player handlers at it.
//
// Why: swapping Revo's Roblox after it started (the first vichop-searcher.ps1, 12-05) does not work
// for the searcher role: its Revo saw its game die and hopped on at once, 12 of 13 times (12-06),
// and main then followed it into the wrong server. Here the process Revo started stays alive for as
// long as the game runs, whichever server the game is in.
//
// A Bee Swarm public server start ("roblox://placeId=1537690962&gameInstanceId=<id>"): the hub is
// asked (POST /api/vichop/hop, as revo-shim does); a queued night -> Roblox starts on that watcher's
// private server instead (its link from GET /api/link/W, never written anywhere), and the server
// the game joins (its Roblox log's "! Joining game") goes to /api/vichop/landed. Any other link,
// no night or no hub: Roblox starts with the arguments unchanged. A private start first closes this
// user's running game (Roblox hands a new start to it, which a private link closed, 12-06), and Revo's
// starts in the next 30 s (or of that public server, 2 min) are ignored. Roblox runs in a job that ends it
// when this process ends, so Revo stopping "its Roblox" stops the game. Actions go to
// %LOCALAPPDATA%\bss\searcher.jsonl.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

public static class VichopStandin
{
    const string Place = "1537690962";
    // %LOCALAPPDATA% as the scripts use it (the setup writes standin.txt there)
    static string Local = Environment.GetEnvironmentVariable("LOCALAPPDATA") ?? Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    static string Bss = Path.Combine(Local, "bss");
    static string Hub = "";
    static int Searcher;

    [STAThread]
    public static int Main(string[] args)
    {
        string arg = string.Join(" ", args);
        string real = RealRoblox();
        if (real == null) return 1;  // no Roblox installed in this user: nothing to start
        // the setup's hub and searcher number ("hub=...", "searcher=N")
        try
        {
            foreach (string l in File.ReadAllLines(Path.Combine(Bss, "standin.txt")))
            {
                if (l.StartsWith("hub=")) Hub = l.Substring(4).Trim().TrimEnd('/');
                if (l.StartsWith("searcher=")) int.TryParse(l.Substring(9).Trim(), out Searcher);
            }
        }
        catch (Exception) { }

        string launch = arg, pub = "", action = "not a Bee Swarm public server: unchanged";
        int watcher = 0;
        Match m = Regex.Match(arg, "placeId=" + Place + "&gameInstanceId=([0-9a-fA-F-]{36})");
        string state = Path.Combine(Bss, "standin-last.txt");  // the last redirect: "public pid unix-time"
        if (m.Success)
        {
            pub = m.Groups[1].Value;
            // Revo starting a server soon after a private start, or the one it was sent away from again: it
            // saw its old game close and hopped at once (12-06), and Roblox hands that start to the new game,
            // which then left the night. While the private game is starting or running, keep it; the hub
            // logs that public id as the night's too (main follows Revo's report of a Vicious there).
            try
            {
                string[] l = File.ReadAllText(state).Split(' ');
                long age = Now() - long.Parse(l[2]);
                if ((age < 30 || l[0] == pub && age < 120) && (age < 20 || Running(int.Parse(l[1]))))
                {
                    try { Http("POST", Hub + "/api/vichop/hop", "{\"alt\":" + Searcher + ",\"public\":\"" + pub + "\",\"kept\":true}", 3000); } catch (Exception) { }
                    Record(pub, 0, "Revo started a server " + age + " s after the private start: kept the private game", "");
                    return 0;
                }
            }
            catch (Exception) { }
            if (Hub == "" || Searcher < 101 || Searcher > 149) action = "no hub or searcher number (vichop-searcher.ps1): public server";
            else
            {
                try
                {
                    string r = Http("POST", Hub + "/api/vichop/hop", "{\"alt\":" + Searcher + ",\"public\":\"" + pub + "\"}", 3000);
                    Match w = Regex.Match(r, "\"watcher\"\\s*:\\s*(\\d+)");
                    if (!w.Success) action = "public (no night queued)";
                    else
                    {
                        watcher = int.Parse(w.Groups[1].Value);
                        string code = Regex.Match(Http("GET", Hub + "/api/link/" + watcher, null, 3000), "privateServerLinkCode=([0-9A-Za-z_-]{8,64})").Groups[1].Value;
                        if (code == "") action = "no link for this watcher on the hub: public server";
                        else
                        {
                            launch = "roblox://experiences/start?placeId=" + Place + "&linkCode=" + code;
                            action = "started watcher private server";
                        }
                    }
                }
                catch (Exception e) { action = "hub: " + e.Message + ": public server"; }
            }
        }
        Record(pub, watcher, action, "");

        DateTime since = DateTime.UtcNow.AddSeconds(-2);
        if (launch != arg)
        {
            // Roblox hands a start to the game already running ("Deeplinking NoReload!" in the new one's log,
            // "App NoReload receiving deeplink" in the game's): public hops work so, but on the private link
            // the running game closed instead (12-06, twice). Close it so the private server starts cold, as
            // the start that worked did.
            File.WriteAllText(state, pub + " 0 " + Now());
            int me = Process.GetCurrentProcess().SessionId;
            foreach (var o in Process.GetProcessesByName("RobloxPlayerBeta").Where(x => x.SessionId == me))
            {
                try { o.Kill(); o.WaitForExit(5000); } catch (Exception) { }
            }
        }
        // unchanged: each argument as it came (Roblox's own roblox-player link, or anything else)
        string pass = launch != arg ? "\"" + launch + "\"" : string.Join(" ", args.Select(a => "\"" + a + "\""));
        var p = Process.Start(new ProcessStartInfo(real, pass) { UseShellExecute = false });
        if (launch != arg) File.WriteAllText(state, pub + " " + p.Id + " " + Now());
        IntPtr job = CreateJobObject(IntPtr.Zero, null);
        var info = new JOBOBJECT_EXTENDED_LIMIT_INFORMATION();
        info.BasicLimitInformation.LimitFlags = 0x2000;  // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        if (job != IntPtr.Zero && SetInformationJobObject(job, 9, ref info, (uint)Marshal.SizeOf(info))) AssignProcessToJobObject(job, p.Handle);

        if (watcher > 0)
        {
            // where the private start landed, once, within 2 minutes
            var t = new Thread(() =>
            {
                for (int i = 0; i < 120 && !p.HasExited; i++)
                {
                    Thread.Sleep(1000);
                    string s = Joined(since);
                    if (s == "") continue;
                    try { Http("POST", Hub + "/api/vichop/landed", "{\"alt\":" + Searcher + ",\"server\":\"" + s + "\"}", 3000); } catch (Exception) { }
                    Record(pub, watcher, "landed", s);
                    return;
                }
            }) { IsBackground = true };
            t.Start();
        }
        p.WaitForExit();
        return p.ExitCode;
    }

    // The newest Roblox version folder's player (Roblox's own installer may fail in RDP users,
    // EXPERIMENTS 12-05: the folder is there, the handlers are ours)
    static string RealRoblox()
    {
        string v = Path.Combine(Local, "Roblox", "Versions");
        if (!Directory.Exists(v)) return null;
        return Directory.GetDirectories(v).Select(d => Path.Combine(d, "RobloxPlayerBeta.exe")).Where(File.Exists)
            .OrderByDescending(f => File.GetLastWriteTimeUtc(f)).FirstOrDefault();
    }

    // The first server joined in the Roblox logs created since `since` ("" if none yet; a start handed
    // to a running game leaves a short log without a join)
    static string Joined(DateTime since)
    {
        string dir = Path.Combine(Local, "Roblox", "logs");
        try
        {
            foreach (var f in new DirectoryInfo(dir).GetFiles("*Player*.log").Where(x => x.CreationTimeUtc >= since).OrderBy(x => x.CreationTimeUtc))
            {
                // Roblox keeps its log open: read it shared
                using (var s = new FileStream(f.FullName, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                using (var r = new StreamReader(s))
                {
                    Match m = Regex.Match(r.ReadToEnd(), "! Joining game '([0-9a-fA-F-]+)'");
                    if (m.Success) return m.Groups[1].Value;
                }
            }
        }
        catch (Exception) { }
        return "";
    }

    static long Now() { return DateTimeOffset.UtcNow.ToUnixTimeSeconds(); }

    static bool Running(int pid)
    {
        try { var g = Process.GetProcessById(pid); return !g.HasExited && g.ProcessName == "RobloxPlayerBeta"; }
        catch (Exception) { return false; }
    }

    static string Http(string method, string url, string body, int timeoutMs)
    {
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        var q = (HttpWebRequest)WebRequest.Create(url);
        q.Method = method;
        q.Timeout = timeoutMs;
        q.Headers["X-BSS"] = "1";
        if (body != null)
        {
            byte[] b = Encoding.UTF8.GetBytes(body);
            q.ContentType = "application/json";
            q.ContentLength = b.Length;
            using (var s = q.GetRequestStream()) s.Write(b, 0, b.Length);
        }
        using (var a = (HttpWebResponse)q.GetResponse())
        using (var r = new StreamReader(a.GetResponseStream())) return r.ReadToEnd();
    }

    static void Record(string pub, int watcher, string action, string server)
    {
        try
        {
            Directory.CreateDirectory(Bss);
            string line = "{\"t\":" + DateTimeOffset.UtcNow.ToUnixTimeSeconds() + ",\"public\":\"" + pub + "\",\"watcher\":" + (watcher > 0 ? watcher.ToString() : "null")
                + ",\"action\":\"" + action.Replace("\\", "/").Replace("\"", "'") + "\"" + (server != "" ? ",\"server\":\"" + server + "\"" : "") + "}";
            lock (typeof(VichopStandin)) File.AppendAllText(Path.Combine(Bss, "searcher.jsonl"), line + Environment.NewLine);
        }
        catch (Exception) { }
    }

    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_BASIC_LIMIT_INFORMATION
    {
        public long PerProcessUserTimeLimit, PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass, SchedulingClass;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct IO_COUNTERS { public ulong ReadOps, WriteOps, OtherOps, ReadBytes, WriteBytes, OtherBytes; }

    [StructLayout(LayoutKind.Sequential)]
    struct JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    {
        public JOBOBJECT_BASIC_LIMIT_INFORMATION BasicLimitInformation;
        public IO_COUNTERS IoInfo;
        public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr attributes, string name);
    [DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int infoClass, ref JOBOBJECT_EXTENDED_LIMIT_INFORMATION info, uint length);
    [DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
}
