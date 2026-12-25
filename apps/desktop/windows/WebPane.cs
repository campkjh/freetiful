using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace FreetifulDesk
{
    enum PaneRole { Talk, Section, Room, Browser }

    /// <summary>웹 화면 하나(톡방 · 방 창 · 캘린더 · 어드민 …). 주소를 거르고, 파일을 올리고 받고, 인터넷이 끊기면 안내하고 스스로 다시 연다.</summary>
    sealed class WebPane : UserControl
    {
        static Task<CoreWebView2Environment> _env;
        /// <summary>모든 창이 같은 저장소를 쓴다(로그인·방 목록 나눠 받기). 숨은 창도 새 글을 읽게 늦추기를 끈다</summary>
        static Task<CoreWebView2Environment> Env() => _env ?? (_env = CoreWebView2Environment.CreateAsync(null, Path.Combine(Prefs.Folder, "WebView2"),
            new CoreWebView2EnvironmentOptions("--disable-background-timer-throttling --disable-renderer-backgrounding --disable-backgrounding-occluded-windows --autoplay-policy=user-gesture-required", "ko-KR")));

        public readonly PaneRole Role;
        public readonly Uri Home;
        public readonly WebView2 Web = new WebView2();
        /// <summary>웹이 한 말(종류 · 내용)</summary>
        public event Action<WebPane, string, Dictionary<string, object>> Said;
        /// <summary>새 창으로 열어 달라(freetiful.com 안 주소)</summary>
        public event Action<WebPane, Uri> Wants;
        /// <summary>단축키 — 처리했으면 참</summary>
        public Func<Keys, bool> Shortcut;
        /// <summary>볼 것이 생겼다(화면이 준비됐거나 안내가 떴다) — 켜는 동안의 덮개를 걷는다</summary>
        public event Action Opened;
        /// <summary>안쪽 링크 창의 제목</summary>
        public event Action<string> Titled;
        public bool Ready { get; private set; }
        public Uri Address { get; private set; }

        readonly Notice _notice = new Notice();
        readonly Timer _retry = new Timer { Interval = 5000 };
        readonly DownloadBar _bar = new DownloadBar();
        readonly List<DateTime> _bounced = new List<DateTime>();
        readonly List<DateTime> _crashed = new List<DateTime>();
        Uri _last;
        /// <summary>안내가 떠 있나(창이 숨어 있으면 Visible 은 늘 거짓이라 따로 적어 둔다)</summary>
        bool _started, _loading, _showing;
        /// <summary>지금 떠 있는 문서(0 = 아직 아무것도 못 띄움)</summary>
        ulong _doc;

        public WebPane(PaneRole role, Uri home)
        {
            Role = role;
            Home = _last = home;
            BackColor = Color.White;
            Web.Dock = DockStyle.Fill;
            Web.DefaultBackgroundColor = Color.White;
            Web.KeyDown += (s, e) => { if (Shortcut != null && Shortcut(e.KeyData | ModifierKeys)) { e.Handled = true; e.SuppressKeyPress = true; } };
            _notice.Dock = DockStyle.Fill;
            _notice.Visible = false;
            _bar.Dock = DockStyle.Bottom;
            Controls.Add(_notice);
            Controls.Add(Web);
            Controls.Add(_bar);
            _retry.Tick += (s, e) => { if (_showing && !_loading) Visit(_last); };
        }

        protected override void Dispose(bool disposing) { if (disposing) _retry.Dispose(); base.Dispose(disposing); }

        // ── 열기 ──

        public async void Start()
        {
            if (_started) return;
            _started = true;
            try
            {
                var env = await Env();
                if (IsDisposed) return;
                await Web.EnsureCoreWebView2Async(env);
                if (IsDisposed) return;
                SetUp(Web.CoreWebView2);
                Visit(_last);
            }
            catch (WebView2RuntimeNotFoundException) { _env = null; _started = false; NoRuntime(); }
            catch (Exception e)
            {
                Debugging.Log("웹뷰를 못 켬 " + e);
                _env = null;
                _started = false;
                Show("화면을 켜지 못했어요", "프로그램을 껐다 켜 주세요. 계속되면 컴퓨터를 다시 켜 주세요.", "다시 열기", Start);
            }
        }

        /// <summary>윈도 11 과 요즘 윈도 10 에는 이미 있다 — 없는 컴퓨터에서만 보인다. 깔고 돌아오면 저절로 열린다</summary>
        void NoRuntime()
        {
            Show("화면을 그리는 부품이 없어요", "마이크로소프트 WebView2 를 한 번 깔면 바로 쓸 수 있어요.", "마이크로소프트에서 받기", () => Shell(new Uri("https://go.microsoft.com/fwlink/p/?LinkId=2124703")));
            _retry.Start();
        }

        void SetUp(CoreWebView2 w)
        {
            var s = w.Settings;
            s.AreBrowserAcceleratorKeysEnabled = false; // 찾기·새로 고침·인쇄 단축키를 브라우저가 가로채지 않게(Ctrl+F 는 웹으로)
            s.AreHostObjectsAllowed = false;
            s.IsStatusBarEnabled = false;
            s.IsPasswordAutosaveEnabled = false;
            s.IsGeneralAutofillEnabled = false;
            s.IsPinchZoomEnabled = false;
            s.IsSwipeNavigationEnabled = false;
            s.IsBuiltInErrorPageEnabled = false;
            s.UserAgent = s.UserAgent + " FreetifulDesk/" + App.Version;
#if DEBUG
            s.AreDevToolsEnabled = true;
#else
            s.AreDevToolsEnabled = false;
#endif
            w.AddScriptToExecuteOnDocumentCreatedAsync(Bridge.Script());
            if (Debugging.Seed != null) w.AddScriptToExecuteOnDocumentCreatedAsync(Debugging.Seed);

            w.WebMessageReceived += OnMessage;
            w.NavigationStarting += OnNavigate;
            w.FrameNavigationStarting += (o, e) => { if (Uri.TryCreate(e.Uri, UriKind.Absolute, out var u) && u.Scheme == "http" && !Sites.IsOurs(u)) e.Cancel = true; };
            w.ContentLoading += (o, e) => { Ready = false; _doc = e.NavigationId; };
            w.NavigationCompleted += OnLoaded;
            w.SourceChanged += (o, e) => { Address = Uri.TryCreate(w.Source, UriKind.Absolute, out var u) ? u : null; KeepInside(); };
            w.NewWindowRequested += (o, e) => { e.Handled = true; if (Uri.TryCreate(e.Uri, UriKind.Absolute, out var u)) OpenNew(u); };
            w.PermissionRequested += (o, e) =>
            {
                // 알림은 프로그램이 직접 띄운다 · 마이크·카메라·위치는 안 쓴다 · 붙여넣기만 우리 화면에 허용
                e.State = e.PermissionKind == CoreWebView2PermissionKind.ClipboardRead && Sites.IsOurs(e.Uri) ? CoreWebView2PermissionState.Allow : CoreWebView2PermissionState.Deny;
                e.Handled = true;
            };
            w.DownloadStarting += OnDownload;
            w.ContextMenuRequested += OnMenu;
            w.ProcessFailed += OnCrash;
            w.WindowCloseRequested += (o, e) => { if (Role == PaneRole.Room || Role == PaneRole.Browser) FindForm()?.Close(); };
            w.DocumentTitleChanged += (o, e) => { if (Role == PaneRole.Browser) Titled?.Invoke(Bridge.Clean(w.DocumentTitle, 80)); };
            Web.ZoomFactor = Prefs.Zoom;
        }

        public void Visit(Uri u)
        {
            _last = u;
            if (Web.CoreWebView2 == null) { Start(); return; }
            Ready = false;
            Web.CoreWebView2.Navigate(u.AbsoluteUri);
        }

        public void Back() { if (Web.CoreWebView2 != null && Web.CoreWebView2.CanGoBack) Web.CoreWebView2.GoBack(); }
        public void Forward() { if (Web.CoreWebView2 != null && Web.CoreWebView2.CanGoForward) Web.CoreWebView2.GoForward(); }
        public void Reload() { if (_showing || Web.CoreWebView2 == null) Visit(_last); else Web.CoreWebView2.Reload(); }
        public void NetworkBack() { if (_showing) Visit(_last); }
        public void FocusWeb() { if (Web.CoreWebView2 != null && Web.Visible) Web.Focus(); }
        public void Zoom(double z) { if (Web.CoreWebView2 != null) Web.ZoomFactor = z; }

        // ── 웹에 말하기 ──

        public void Send(string type, string key = null, object value = null, string key2 = null, object value2 = null)
        {
            if (IsDisposed || !Ready || Web.CoreWebView2 == null || !Sites.IsOurs(Web.CoreWebView2.Source)) return;
            var d = new Dictionary<string, object> { ["type"] = type };
            if (key != null) d[key] = value;
            if (key2 != null && value2 != null) d[key2] = value2;
            Web.CoreWebView2.PostWebMessageAsJson(Bridge.Json(d));
        }
        public void Cmd(string name) => Send("cmd", "name", name);

        void OnMessage(object s, CoreWebView2WebMessageReceivedEventArgs e)
        {
            if (!Sites.IsOurs(e.Source)) return;
            var d = Bridge.Parse(e.WebMessageAsJson);
            var type = d?.Str("type");
            if (type == null) return;
            if (type == "ready") { Ready = true; Opened?.Invoke(); }
            Said?.Invoke(this, type, d);
        }

        // ── 주소 지키기 ──

        bool Free => Role == PaneRole.Browser || Role == PaneRole.Section && Home.AbsolutePath == "/admin";

        /// <summary>이 칸에서 열어도 되는 우리 주소인가 — 사내 화면이 폰용 홈(/main) 같은 곳으로 새지 않게</summary>
        bool Allowed(string path)
        {
            bool Under(string p) => path == p || path.StartsWith(p + "/", StringComparison.Ordinal);
            if (Free) return true;
            return Under("/desk") || Role == PaneRole.Talk && (Under("/auth") || Under("/email"));
        }

        void OnNavigate(object s, CoreWebView2NavigationStartingEventArgs e)
        {
            _loading = true;
            if (!Uri.TryCreate(e.Uri, UriKind.Absolute, out var u)) { e.Cancel = true; return; }
            if (u.Scheme == "about") return;
            if (Sites.IsOurs(u))
            {
                if (Allowed(u.AbsolutePath)) return;
                e.Cancel = true;
                _loading = false;
                if (e.IsUserInitiated && !e.IsRedirected) OpenNew(u); else GoHome();
                return;
            }
            if (Role == PaneRole.Talk && Sites.IsLogin(u)) return;
            e.Cancel = true;
            _loading = false;
            if (e.IsUserInitiated && !e.IsRedirected) Outside(u);
        }

        /// <summary>새로 읽지 않고 주소만 바뀌는 이동(화면 안 이동)도 본다</summary>
        void KeepInside() { if (Address != null && Sites.IsOurs(Address) && !Allowed(Address.AbsolutePath)) GoHome(); }

        void GoHome()
        {
            var now = DateTime.UtcNow;
            _bounced.RemoveAll(t => (now - t).TotalSeconds > 10);
            _bounced.Add(now);
            if (_bounced.Count > 3) { Fail("화면을 열지 못했어요", "잠시 뒤 다시 열어 볼게요."); return; }
            BeginInvoke(new Action(() => Visit(Home)));
        }

        void OnLoaded(object s, CoreWebView2NavigationCompletedEventArgs e)
        {
            _loading = false;
            if (!e.IsSuccess)
            {
                var why = e.WebErrorStatus;
                if (why == CoreWebView2WebErrorStatus.OperationCanceled) return;
                if (why == CoreWebView2WebErrorStatus.ConnectionAborted && _doc != 0 && _doc != e.NavigationId) return; // 파일 받기 — 보던 화면은 그대로 있다
                if (e.HttpStatusCode >= 400 && Free) { Recovered(); return; }
                var off = why == CoreWebView2WebErrorStatus.Disconnected || why == CoreWebView2WebErrorStatus.HostNameNotResolved || why == CoreWebView2WebErrorStatus.CannotConnect;
                Fail(off ? "인터넷 연결을 확인해 주세요" : "화면을 불러오지 못했어요", off ? "연결되면 바로 다시 열어요." : "잠시 뒤 다시 열어 볼게요.");
                return;
            }
            // 서버가 잠깐 아플 때 하얀 오류 글 대신 안내 + 다시 열기
            if (!Free && e.HttpStatusCode >= 400 && Sites.IsOurs(Address)) { Fail("화면을 불러오지 못했어요", "잠시 뒤 다시 열어 볼게요."); return; }
            Recovered();
        }

        void Fail(string title, string desc) { Show(title, desc, "다시 열기", () => Visit(_last)); _retry.Start(); }
        void Show(string title, string desc, string button, Action again)
        {
            _notice.Set(title, desc, button, again);
            _showing = true;
            _notice.Visible = true;
            _notice.BringToFront();
            Web.Visible = false;
            Opened?.Invoke();
        }
        void Recovered()
        {
            _retry.Stop();
            Task.Delay(4000).ContinueWith(_ => { if (!IsDisposed) Opened?.Invoke(); }, TaskScheduler.FromCurrentSynchronizationContext()); // 화면이 '준비됐어요' 를 못 보내도 덮개는 걷는다
            if (!_showing) return;
            _showing = false;
            Web.Visible = true;
            _notice.Visible = false;
        }

        void OnCrash(object s, CoreWebView2ProcessFailedEventArgs e)
        {
            Debugging.Log("웹뷰 멈춤 " + e.ProcessFailedKind);
            if (e.ProcessFailedKind == CoreWebView2ProcessFailedKind.BrowserProcessExited)
            {
                // 화면을 그리는 쪽이 통째로 꺼졌다 — 되살릴 수 없으니 프로그램을 다시 켠다
                Show("화면이 멈췄어요", "프로그램을 다시 켜면 바로 이어서 쓸 수 있어요.", "다시 켜기", () => Desk.Current?.Restart());
                return;
            }
            if (e.ProcessFailedKind != CoreWebView2ProcessFailedKind.RenderProcessExited && e.ProcessFailedKind != CoreWebView2ProcessFailedKind.RenderProcessUnresponsive) return;
            var now = DateTime.UtcNow;
            _crashed.RemoveAll(t => (now - t).TotalSeconds > 60);
            _crashed.Add(now);
            Ready = false;
            if (_crashed.Count > 3) { Fail("화면이 멈췄어요", "잠시 뒤 다시 열어 볼게요."); return; }
            BeginInvoke(new Action(() => Visit(Address != null && Sites.IsOurs(Address) ? Address : _last)));
        }

        // ── 새 창 · 바깥 ──

        /// <summary>새 창으로 열리는 주소 — 우리 사이트는 프로그램 안 새 창, 나머지는 기본 브라우저</summary>
        public void OpenNew(Uri u) { if (Sites.IsOurs(u)) Wants?.Invoke(this, u); else Outside(u); }
        static void Outside(Uri u) { if (Sites.IsWeb(u) || u.Scheme == "mailto" || u.Scheme == "tel") Shell(u); }
        public static void Shell(Uri u)
        {
            Debugging.Log("바깥으로 " + u.Scheme + " " + u.Host);
            try { Process.Start(new ProcessStartInfo(u.AbsoluteUri) { UseShellExecute = true }); } catch (Exception e) { Debugging.Log("브라우저를 못 엶 " + e.Message); }
        }

        // ── 파일 받기 ──

        void OnDownload(object s, CoreWebView2DownloadStartingEventArgs e)
        {
            var u = Uri.TryCreate(e.DownloadOperation.Uri, UriKind.Absolute, out var x) ? x : null;
            if (u == null || u.Scheme != "https" && u.Scheme != "blob" && u.Scheme != "data" && !Sites.IsOurs(u)) { e.Cancel = true; return; }
            var dir = Path.GetFullPath(Files.Downloads); // WebView2 는 '/' 가 섞인 경로를 거절한다
            try { Directory.CreateDirectory(dir); } catch (Exception x2) { Debugging.Log("받을 폴더를 못 만듦 " + x2.Message); }
            var path = Files.Unique(Path.Combine(dir, Files.SafeName(Path.GetFileName(e.ResultFilePath))));
            e.ResultFilePath = path;
            e.Handled = true; // 브라우저 받기 판 대신 우리 줄
            _bar.Track(e.DownloadOperation, path);
        }

        // ── 오른쪽 클릭 — 브라우저 냄새 나는 것은 뺀다 ──

        static readonly HashSet<string> Keep = new HashSet<string> { "undo", "redo", "cut", "copy", "paste", "pasteAndMatchStyle", "selectAll", "spellCheck", "copyLinkLocation", "copyImage", "emoji", "separator" };
        void OnMenu(object s, CoreWebView2ContextMenuRequestedEventArgs e)
        {
            var items = e.MenuItems;
            for (var i = items.Count - 1; i >= 0; i--) if (items[i].Kind != CoreWebView2ContextMenuItemKind.Separator && !Keep.Contains(items[i].Name)) items.RemoveAt(i);
            // 남은 줄 다듬기
            for (var i = items.Count - 1; i >= 0; i--)
                if (items[i].Kind == CoreWebView2ContextMenuItemKind.Separator && (i == 0 || i == items.Count - 1 || items[i - 1].Kind == CoreWebView2ContextMenuItemKind.Separator)) items.RemoveAt(i);
            if (items.Count == 0) e.Handled = true;
        }
    }

    static class Files
    {
        public static string Downloads
        {
            get
            {
                if (Debugging.Downloads != null) return Debugging.Downloads;
                try { return Native.SHGetKnownFolderPath(new Guid("374DE290-123F-4565-9164-39C4925E467B"), 0, IntPtr.Zero); }
                catch (Exception) { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); }
            }
        }

        /// <summary>받을 이름 — 경로·예약된 이름·글 방향 뒤집기(확장자 속이기)를 막는다</summary>
        public static string SafeName(string s)
        {
            var t = Bridge.Clean(s, 160);
            foreach (var c in Path.GetInvalidFileNameChars()) t = t.Replace(c, '_');
            t = t.Trim().TrimEnd('.');
            var stem = Path.GetFileNameWithoutExtension(t).ToUpperInvariant();
            if (t.Length == 0) return "파일";
            if (stem == "CON" || stem == "PRN" || stem == "AUX" || stem == "NUL" || stem.Length == 4 && (stem.StartsWith("COM") || stem.StartsWith("LPT")) && char.IsDigit(stem[3])) t = "_" + t;
            return t;
        }

        public static string Unique(string path)
        {
            if (!File.Exists(path)) return path;
            var dir = Path.GetDirectoryName(path);
            var name = Path.GetFileNameWithoutExtension(path);
            var ext = Path.GetExtension(path);
            for (var n = 1; n < 1000; n++)
            {
                var p = Path.Combine(dir, name + " (" + n + ")" + ext);
                if (!File.Exists(p)) return p;
            }
            return Path.Combine(dir, name + " " + DateTime.Now.ToString("yyyyMMddHHmmss") + ext);
        }
    }
}
