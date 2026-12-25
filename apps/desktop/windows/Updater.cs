using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Timer = System.Windows.Forms.Timer;

namespace FreetifulDesk
{
    /// <summary>
    /// 새 버전 — 켤 때와 6시간마다 https://freetiful.com/download/version.json 을 본다. 있으면 조용히 알리고(왼쪽 메뉴 [업데이트]), 누르면 받아서 깐다.
    /// 받은 설치 파일은 우리 사이트의 https + 크기 + sha256(version.json)이 모두 맞을 때만 연다. 다른 사이트로 넘기는 이동은 따라가지 않는다.
    /// </summary>
    static class Updater
    {
        public sealed class Found { public string Version, Sha256, Notes; public Uri Url; public long Size; }
        public enum Phase { Idle, Checking, Latest, Available, Loading, Installing, Failed }

        public static Phase Now { get; private set; } = Phase.Idle;
        public static Found Release { get; private set; }
        public static double Progress { get; private set; }
        static string _why = "";
        public static event Action Changed;

        static readonly Timer Clock = new Timer { Interval = 8000 };
        static readonly HttpClient Http = Client();
        static HttpClient Client()
        {
            var c = new HttpClient(new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false }) { Timeout = TimeSpan.FromMinutes(10), MaxResponseContentBufferSize = 100000 };
            c.DefaultRequestHeaders.CacheControl = new CacheControlHeaderValue { NoCache = true };
            c.DefaultRequestHeaders.UserAgent.ParseAdd("FreetifulDesk/" + App.Version);
            return c;
        }

        public static void SetUp()
        {
            // 켜고 8초 뒤 한 번, 그 뒤로 6시간마다
            Clock.Tick += (s, e) => { Clock.Interval = 6 * 3600 * 1000; if (Prefs.AutoCheck) Check(true); };
            Clock.Start();
            // 지난 업데이트가 남긴 설치 파일 치우기
            try { foreach (var d in Directory.GetDirectories(Path.GetTempPath(), "freetiful-desk-*")) try { Directory.Delete(d, true); } catch (Exception) { } } catch (Exception) { }
        }

        static void To(Phase p, string why = "") { Now = p; _why = why; Changed?.Invoke(); }

        /// <summary>quiet = 저절로 보는 것(못 봐도 조용)</summary>
        public static async void Check(bool quiet)
        {
            if (Now == Phase.Checking || Now == Phase.Loading || Now == Phase.Installing) return;
            if (!quiet) To(Phase.Checking);
            Found r = null;
            var ok = false;
            try
            {
                using (var stop = new CancellationTokenSource(20000)) using (var a = await Http.GetAsync(Sites.Url("/download/version.json"), stop.Token))
                {
                    if (a.StatusCode == System.Net.HttpStatusCode.OK)
                    {
                        var root = new JavaScriptSerializer().DeserializeObject(await a.Content.ReadAsStringAsync()) as Dictionary<string, object>;
                        r = Read(root);
                        ok = r != null;
                    }
                }
            }
            catch (Exception e) { Debugging.Log("새 버전을 못 봄 " + e.Message); }
            if (!ok) { if (!quiet) To(Phase.Failed, "새 버전을 확인하지 못했어요. 잠시 뒤 다시 해 주세요."); return; }
            if (Newer(r.Version, App.Version)) { Release = r; To(Phase.Available); }
            else { Release = null; if (!quiet || Now == Phase.Available) To(Phase.Latest); }
        }

        static Found Read(Dictionary<string, object> root)
        {
            if (root == null || !root.TryGetValue("windows", out var o) || !(o is Dictionary<string, object> m)) return null;
            string v = m.Str("version"), sha = m.Str("sha256")?.ToLowerInvariant(), path = m.Str("url");
            if (v == null || !Regex.IsMatch(v, @"^[0-9]{1,4}(\.[0-9]{1,4}){1,3}$") || sha == null || !Regex.IsMatch(sha, "^[0-9a-f]{64}$") || path == null) return null;
            long size;
            try { size = Convert.ToInt64(m["size"]); } catch (Exception) { return null; }
            if (size <= 0 || size > 60000000) return null;
            if (!Uri.TryCreate(Sites.Base, path, out var u) || !Sites.IsOurs(u) || !u.AbsolutePath.StartsWith("/download/", StringComparison.Ordinal) || !u.AbsolutePath.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) return null;
            return new Found { Version = v, Sha256 = sha, Url = u, Size = size, Notes = Bridge.Clean(root.Str("notes"), 200) };
        }

        static bool Newer(string a, string b)
        {
            Version V(string s) { var p = s.Split('.'); int N(int i) => i < p.Length ? int.Parse(p[i]) : 0; return new Version(N(0), N(1), N(2), N(3)); }
            return V(a) > V(b);
        }

        public static async void Install()
        {
            if (Now == Phase.Loading || Now == Phase.Installing) return;
            var r = Release;
            if (r == null) { Check(false); return; }
            Progress = 0;
            To(Phase.Loading);
            const string bad = "받은 파일이 온전하지 않아 바꾸지 않았어요. 잠시 뒤 다시 해 주세요.";
            var dir = Path.Combine(Path.GetTempPath(), "freetiful-desk-" + Guid.NewGuid().ToString("N"));
            var file = Path.Combine(dir, "FreetifulAdmin-setup.exe");
            try
            {
                Directory.CreateDirectory(dir);
                using (var a = await Http.GetAsync(r.Url, HttpCompletionOption.ResponseHeadersRead))
                {
                    if (a.StatusCode != System.Net.HttpStatusCode.OK) { To(Phase.Failed, "새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요."); return; }
                    using (var from = await a.Content.ReadAsStreamAsync()) using (var to = new FileStream(file, FileMode.CreateNew, FileAccess.Write, FileShare.None))
                    {
                        var buf = new byte[81920];
                        long got = 0;
                        int n;
                        while (true)
                        {
                            var read = from.ReadAsync(buf, 0, buf.Length);
                            if (await Task.WhenAny(read, Task.Delay(30000)) != read) { To(Phase.Failed, "새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요."); return; }
                            if ((n = await read) <= 0) break;
                            got += n;
                            if (got > r.Size) { To(Phase.Failed, bad); return; }
                            await to.WriteAsync(buf, 0, n);
                            var p = (double)got / r.Size;
                            if (p - Progress >= 0.02) { Progress = p; Changed?.Invoke(); }
                        }
                    }
                }
                To(Phase.Installing);
                // 확인이 끝난 파일을 연 채로 실행한다 — 확인과 실행 사이에 다른 것이 바꿔치기 못 하게
                using (var f = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read))
                {
                    if (f.Length != r.Size || await Task.Run(() => Hash(f)) != r.Sha256) { To(Phase.Failed, bad); return; }
                    using (Process.Start(new ProcessStartInfo(file, "/SILENT /SUPPRESSMSGBOXES /NORESTART") { UseShellExecute = false, WorkingDirectory = dir })) { }
                }
                Desk.Current?.Quit(); // 설치 프로그램이 바꿔 끼운 뒤 다시 켜 준다
            }
            catch (Exception e)
            {
                Debugging.Log("업데이트 못 함 " + e);
                To(Phase.Failed, e is IOException || e is UnauthorizedAccessException ? "새 버전을 저장하지 못했어요. 디스크 자리를 확인해 주세요." : "새 버전을 받지 못했어요. 인터넷을 확인하고 다시 해 주세요.");
            }
            finally { if (Now == Phase.Failed) try { Directory.Delete(dir, true); } catch (Exception) { } }
        }
        static string Hash(Stream s) { using (var h = SHA256.Create()) return BitConverter.ToString(h.ComputeHash(s)).Replace("-", "").ToLowerInvariant(); }

        public static string Text
        {
            get
            {
                switch (Now)
                {
                    case Phase.Checking: return "확인하는 중이에요";
                    case Phase.Latest: return "최신 버전이에요";
                    case Phase.Available: return "새 버전 " + Release.Version + "이 나왔어요" + (Release.Notes.Length > 0 ? " · " + Release.Notes : "");
                    case Phase.Loading: return "받는 중 " + (int)(Progress * 100) + "%";
                    case Phase.Installing: return "바꾸는 중이에요 — 곧 다시 켜져요";
                    case Phase.Failed: return _why;
                    default: return "";
                }
            }
        }
    }
}
