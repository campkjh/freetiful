using System;
using System.Diagnostics;
#if DEBUG
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;
#endif

namespace FreetifulDesk
{
    /// <summary>
    /// 개발용(DEBUG 빌드에만 있다 · 배포판에는 아래 빈 껍데기뿐) — 가짜 서버로 열기와 자동 시험.
    ///   --url http://localhost:3350   이 컴퓨터의 개발 서버로 연다(localhost·127.0.0.1 만 받는다)
    ///   --seed 파일.js                문서가 열리기 전에 넣을 스크립트(가짜 계정)
    ///   --downloads 폴더              받은 파일을 둘 곳
    ///   --control 폴더                폴더의 cmd 파일을 한 줄씩 실행하고 log.txt 에 적는다(러너가 화면을 넘기며 찍을 때)
    /// </summary>
    static class Debugging
    {
#if DEBUG
        public static Uri Url;
        public static string Seed, Downloads;
        static string _control;

        public static void Read(string[] a)
        {
            string Of(string k) { var i = Array.IndexOf(a, k); return i >= 0 && i + 1 < a.Length ? a[i + 1] : null; }
            if (Uri.TryCreate(Of("--url") ?? "", UriKind.Absolute, out var u) && (u.Host == "localhost" || u.Host == "127.0.0.1")) Url = new Uri(u.GetLeftPart(UriPartial.Authority));
            if (Url != null && Of("--seed") is string s) Seed = File.ReadAllText(s, Encoding.UTF8);
            Downloads = Of("--downloads");
            _control = Of("--control");
        }

        [Conditional("DEBUG")]
        public static void Log(string s)
        {
            try { File.AppendAllText(Path.Combine(_control ?? Path.GetTempPath(), "log.txt"), DateTime.Now.ToString("HH:mm:ss.fff ") + s + "\r\n", new UTF8Encoding(false)); } catch (Exception) { }
        }

        static bool _busy;
        public static void Start(Desk d)
        {
            Log("켜짐 " + App.Version + " · 화면 " + Screen.PrimaryScreen.Bounds + " · 배율 " + d.Main.DeviceDpi / 96f);
            if (_control == null) return;
            var t = new Timer { Interval = 200 };
            t.Tick += async (s, e) =>
            {
                var f = Path.Combine(_control, "cmd");
                if (_busy || !File.Exists(f)) return;
                _busy = true;
                try
                {
                    var lines = File.ReadAllLines(f, Encoding.UTF8);
                    File.Delete(f);
                    foreach (var l in lines.Where(x => x.Trim().Length > 0))
                    {
                        string r;
                        try { r = await Run(d, l.Trim()); } catch (Exception x) { r = "실패 " + x.GetType().Name + " " + x.Message; }
                        Log("> " + l.Trim() + " → " + r);
                    }
                }
                catch (IOException) { }
                finally { _busy = false; }
            };
            t.Start();
        }

        static WebPane Pane(Desk d, string n) => n == "main" ? d.Main.Current : n == "talk" ? d.Main.Talk : n.StartsWith("win:") ? d.Rooms.FirstOrDefault(r => r.Id.StartsWith(n.Substring(4)))?.Pane : null;

        static async Task<string> Run(Desk d, string line)
        {
            var i = line.IndexOf(' ');
            var cmd = i < 0 ? line : line.Substring(0, i);
            var arg = i < 0 ? "" : line.Substring(i + 1).Trim();
            var m = d.Main;
            switch (cmd)
            {
                case "wait": await Task.Delay(int.Parse(arg)); return "";
                case "go": Sections.TryParse(arg, out var s); m.Go(s); return m.Section.ToString();
                case "open": d.OpenRoom(Bridge.Room(arg), ""); return "";
                case "notice": d.OpenFromNotice(Bridge.Room(arg)); return "";
                case "settings": d.ShowSettings(); return "";
                case "close": m.Close(); return m.Visible ? "보임" : "숨김";
                case "show": d.ShowMain(); return m.Visible ? "보임" : "숨김";
                case "size": { var p = arg.Split(' '); m.ClientSize = new Size(int.Parse(p[0]), int.Parse(p[1])); return ""; }
                case "at": { var p = arg.Split(' '); m.Location = new Point(int.Parse(p[0]), int.Parse(p[1])); return ""; }
                case "pin": d.Rooms.FirstOrDefault()?.Pin(); return "";
                case "rooms": foreach (var x in d.Rooms.ToList()) x.Close(); return "방 창 닫음";
                case "front": { var x = d.Rooms.FirstOrDefault(v => v.Id.StartsWith(arg)); x?.Activate(); x?.Pane.FocusWeb(); return x == null ? "없음" : ""; }
                case "popup": for (var n = 0; n < 150 && Toasts.Count == 0; n++) await Task.Delay(100); await Task.Delay(700); return "알림 판 " + Toasts.Count;
                case "key": return d.Key(Form.ActiveForm as DeskForm ?? m, (Keys)new KeysConverter().ConvertFromInvariantString(arg)) ? "처리함" : "안 함";
                case "send": SendKeys.SendWait(arg); return "";
                case "toast": Toasts.Click(); return "";
                case "update": Updater.Check(false); await Task.Delay(1500); return Updater.Now.ToString() + " " + Updater.Text;
                case "install": Updater.Install(); return Updater.Now.ToString();
                case "version": return Updater.Now + " " + Updater.Text;
                case "state":
                    return "메뉴 " + m.Section + " · 큰 창 " + (m.Visible ? m.WindowState.ToString() + (Form.ActiveForm == m ? " 앞" : "") : "숨김") + " · 방 창 [" + string.Join(", ", d.Rooms.Select(r => r.Text + (r.TopMost ? " 핀" : "") + (Form.ActiveForm == r ? " 앞" : "")))
                        + "] · 보는 방 " + (m.Viewing ?? "없음") + " · 로그인 " + d.SignedIn + " · 이름 " + d.UserName + " · 안 읽음 " + d.Unread + " · 알림 판 " + Toasts.Count + " · 메뉴들 " + string.Join(",", m.Menus) + " · 자동 시작 " + Prefs.AutoStart;
                case "js":
                {
                    var j = arg.IndexOf(' ');
                    var p = Pane(d, arg.Substring(0, j));
                    return p == null ? "칸 없음" : await p.Web.CoreWebView2.ExecuteScriptAsync("(function(){" + arg.Substring(j + 1) + "})()");
                }
                case "shot":
                {
                    await Task.Delay(250);
                    var b = Screen.PrimaryScreen.Bounds;
                    using (var bmp = new Bitmap(b.Width, b.Height)) using (var g = Graphics.FromImage(bmp))
                    {
                        g.CopyFromScreen(b.Location, Point.Empty, b.Size);
                        bmp.Save(Path.Combine(_control, arg + ".png"), ImageFormat.Png);
                    }
                    return arg + ".png";
                }
                case "webshot":
                {
                    var p = arg.Split(' ');
                    using (var f = File.Create(Path.Combine(_control, p[1] + ".png"))) await Pane(d, p[0]).Web.CoreWebView2.CapturePreviewAsync(Microsoft.Web.WebView2.Core.CoreWebView2CapturePreviewImageFormat.Png, f);
                    return p[1] + ".png";
                }
                case "mark": return "표시";
                case "quit": d.Quit(); return "끔";
                default: return "모르는 명령";
            }
        }
#else
        public static readonly Uri Url = null;
        public static readonly string Seed = null, Downloads = null;
        public static void Read(string[] a) { }
        [Conditional("DEBUG")] public static void Log(string s) { }
        public static void Start(Desk d) { }
#endif
    }
}
