using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Linq;
using System.Net.NetworkInformation;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using Timer = System.Windows.Forms.Timer;

namespace FreetifulDesk
{
    /// <summary>프로그램 전체 — 창들과 알림·뱃지·트레이 아이콘을 잇는다. 창을 다 닫아도 트레이에 남아 새 글을 받는다.</summary>
    sealed class Desk : ApplicationContext
    {
        public static Desk Current { get; private set; }

        public readonly MainForm Main;
        readonly Dictionary<string, RoomForm> _rooms = new Dictionary<string, RoomForm>();
        readonly List<BrowserForm> _browsers = new List<BrowserForm>();
        readonly NotifyIcon _tray = new NotifyIcon();
        readonly Timer _tick = new Timer { Interval = 5000 };
        readonly SynchronizationContext _ui;
        SettingsForm _settings;
        string _tapped;
        bool _restored, _quitting, _ended;

        public string UserName { get; private set; } = "";
        public int Unread { get; private set; }
        public bool SignedIn => Main.SignedIn;
        public IEnumerable<RoomForm> Rooms => _rooms.Values.ToList();

        public Desk(bool autostart)
        {
            Current = this;
            Main = new MainForm(this);
            _ui = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();
            SingleInstance.Listen(_ui, ShowMain, Quit);

            _tray.Text = App.Name;
            _tray.ContextMenuStrip = TrayMenu();
            _tray.MouseClick += (s, e) => { if (e.Button == MouseButtons.Left) { if (Main.Visible && Main.WindowState != FormWindowState.Minimized && Unread == 0) Main.Close(); else ShowMain(); } };
            SetUnread(0);
            _tray.Visible = true;

            // 창을 닫아 숨어 있어도 새 글을 읽게 — 5초마다 목록 화면을 깨운다
            _tick.Tick += (s, e) => Main.Talk.Send("tick");
            _tick.Start();
            SystemEvents.PowerModeChanged += (s, e) => { if (e.Mode == PowerModes.Resume) _ui.Post(_ => Later(2000, () => { Main.Talk.Send("tick"); NetworkBack(); }), null); };
            NetworkChange.NetworkAvailabilityChanged += (s, e) => { if (e.IsAvailable) _ui.Post(_ => NetworkBack(), null); };
            Toasts.Open = OpenFromNotice;
            Updater.Changed += () => { Main.NewVersion(Updater.Release?.Version); _settings?.Reread(); };
            Updater.SetUp();

            // 컴퓨터를 켤 때 저절로 켜졌으면 창 없이(트레이에만) — 사람이 켰으면 창을 연다
            if (autostart) Main.StartHidden(); else ShowMain();
            Debugging.Start(this);
        }

        static void Later(int ms, Action run)
        {
            var t = new Timer { Interval = ms };
            t.Tick += (s, e) => { t.Dispose(); run(); };
            t.Start();
        }

        IEnumerable<WebPane> Panes => Main.Panes.Concat(_rooms.Values.Select(r => r.Pane)).Concat(_browsers.Select(b => b.Pane)).ToList();
        void NetworkBack() { foreach (var p in Panes) p.NetworkBack(); }

        /// <summary>웹 칸 하나를 만들어 잇는다</summary>
        public WebPane Make(PaneRole role, Uri home)
        {
            var p = new WebPane(role, home);
            p.Said += OnSaid;
            p.Wants += OnWants;
            p.Shortcut = k => Key(p.FindForm() as DeskForm, k);
            return p;
        }

        // ── 켜고 끄기 ──

        public void ShowMain()
        {
            Main.Bring();
            if (SignedIn) Restore();
        }

        public void Quit()
        {
            BeginQuit();
            Toasts.ClearAll();
            foreach (var r in Rooms) r.Close();
            foreach (var b in _browsers.ToList()) b.Close();
            Main.Close();
            Ended();
        }
        /// <summary>큰 창이 정말 닫혔다(끝내기 · 컴퓨터 끄기) — 프로그램도 끝낸다</summary>
        public void Ended()
        {
            if (_ended) return;
            _ended = true;
            _tray.Visible = false;
            ExitThread();
        }
        /// <summary>끄기 시작 — 띄워 둔 방을 적어 둔다(다시 켜면 그대로). 컴퓨터를 끌 때도 부른다</summary>
        public void BeginQuit()
        {
            if (_quitting) return;
            _quitting = true;
            if (SignedIn && _restored) Prefs.OpenRooms = _rooms.Keys.ToList();
        }
        public bool Quitting => _quitting;

        /// <summary>스스로 다시 켜기 — 새로 켜진 것이 내가 다 꺼지길 기다린다</summary>
        public void Restart()
        {
            try { using (var me = Process.GetCurrentProcess()) Process.Start(new ProcessStartInfo(Application.ExecutablePath, "--after " + me.Id) { UseShellExecute = false }); }
            catch (Exception e) { Debugging.Log("다시 못 켬 " + e.Message); return; }
            Quit();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) { _tray.Visible = false; _tray.Dispose(); _tick.Dispose(); }
            base.Dispose(disposing);
        }

        ContextMenuStrip TrayMenu()
        {
            var m = new ContextMenuStrip { ShowImageMargin = false, ShowCheckMargin = true };
            ToolStripMenuItem Add(string t, Action run) { var i = new ToolStripMenuItem(t); i.Click += (s, e) => run(); m.Items.Add(i); return i; }
            Add("열기", ShowMain).Font = new Font(m.Font, FontStyle.Bold);
            m.Items.Add(new ToolStripSeparator());
            var bell = Add("새 글 알림", () => { Prefs.Notify = !Prefs.Notify; _settings?.Reread(); });
            Add("설정", ShowSettings);
            Add("새 버전 확인", () => { ShowSettings(); Updater.Check(false); });
            m.Items.Add(new ToolStripSeparator());
            Add("끝내기", Quit);
            m.Opening += (s, e) => bell.Checked = Prefs.Notify;
            return m;
        }

        // ── 앞에 있나 → 읽음 처리·알림 판단(웹과 프로그램이 같은 값을 쓴다) ──

        public void Soon() => _ui?.Post(_ => RefreshActive(), null);
        void RefreshActive()
        {
            if (_quitting) return;
            var f = Form.ActiveForm;
            Main.SetActive(f == Main && Main.Visible && Main.WindowState != FormWindowState.Minimized);
            foreach (var r in _rooms.Values) r.SetActive(f == r && r.WindowState != FormWindowState.Minimized);
        }

        // ── 웹이 한 말 ──

        RoomForm RoomOf(WebPane p) => _rooms.Values.FirstOrDefault(r => r.Pane == p);

        void OnSaid(WebPane p, string type, Dictionary<string, object> d)
        {
            var talk = p == Main.Talk;
            switch (type)
            {
                case "ready": Ready(p, d.Flag("signedIn")); break;
                case "perms":
                    if (!talk) break;
                    UserName = Bridge.Clean(d.Str("name"), 40);
                    Main.Permit(Sections.All.Where(s => d.Flag(s.Key())).ToList());
                    _settings?.Reread();
                    break;
                case "unread": if (talk) SetUnread(d.Count("count")); break;
                case "message": if (talk) Fresh(d); break;
                case "read": if (Bridge.Room(d.Str("roomId")) is string read) Toasts.Clear(read); break;
                case "openRoom":
                    if (!(Bridge.Room(d.Str("id")) is string id)) break;
                    if (d.Str("mode") == "window") OpenRoom(id, Bridge.Clean(d.Str("name"), 80)); else if (!talk) { Main.Bring(); Main.ShowRoom(id, null); }
                    break;
                case "title":
                    var who = Bridge.Room(d.Str("id"));
                    if (talk) Main.Titled(who);
                    else if (RoomOf(p) is RoomForm f && f.Id == who) f.Titled(Bridge.Clean(d.Str("title"), 80), Bridge.Clean(d.Str("sub"), 20));
                    break;
                case "section": if (Sections.TryParse(d.Str("section"), out var sec)) { Main.Bring(); Main.Go(sec, d.Str("query")); } break;
                case "find": Find(); break;
                case "pin": RoomOf(p)?.Pin(); break;
                case "close": RoomOf(p)?.Close(); break;
                case "external": if (Uri.TryCreate(d.Str("url") ?? "", UriKind.Absolute, out var u)) p.OpenNew(u); break;
            }
        }

        void Ready(WebPane p, bool on)
        {
            if (p == Main.Talk)
            {
                Main.Signed(on);
                if (on)
                {
                    Main.SendActive(p);
                    if (Main.Visible) Restore();
                    if (_tapped != null) { var t = _tapped; _tapped = null; OpenFromNotice(t); }
                }
                else
                {
                    SetUnread(0);
                    UserName = "";
                    Toasts.ClearAll();
                    foreach (var r in Rooms) r.Close();
                    _settings?.Reread();
                }
            }
            else if (RoomOf(p) is RoomForm f) { if (on) f.Hello(); }
            else Main.SendActive(p);
        }

        /// <summary>새 창으로 열리는 freetiful.com 주소 — 사내 화면이면 그 자리로, 어드민이면 어드민 메뉴로, 나머지는 안쪽 창</summary>
        void OnWants(WebPane p, Uri u)
        {
            var parts = u.AbsolutePath.Trim('/').Split('/');
            if (parts.Length == 3 && parts[0] == "desk" && parts[1] == "room" && Bridge.Room(parts[2]) is string id) { OpenRoom(id, ""); return; }
            if (parts[0] == "desk") { ShowMain(); return; }
            if (parts[0] == "admin" && SignedIn && Main.Menus.Contains(Section.Admin) && !(p.Role == PaneRole.Section && p.Home.AbsolutePath == "/admin")) { Main.Bring(); Main.Go(Section.Admin); Main.Current.Visit(u); return; }
            var b = new BrowserForm(this, u);
            _browsers.Add(b);
            b.FormClosed += (s, e) => _browsers.Remove(b);
            b.Bring();
        }

        // ── 새 글 ──

        void SetUnread(int n)
        {
            Unread = n;
            Main.SetUnread(n);
            var old = _tray.Icon;
            _tray.Icon = Badge.Tray(n);
            old?.Dispose();
            _tray.Text = n > 0 ? App.Name + " · 안 읽은 글 " + (n > 300 ? "300+" : n.ToString()) : App.Name;
        }

        void Fresh(Dictionary<string, object> d)
        {
            var id = Bridge.Room(d.Str("roomId"));
            if (id == null) return;
            _rooms.TryGetValue(id, out var win);
            if (Main.Viewing == id || win != null && win.Viewing) return;
            string room = Bridge.Clean(d.Str("room"), 60), sender = Bridge.Clean(d.Str("sender"), 40), body = Bridge.Clean(d.Str("body"), 200);
            if (!Prefs.Notify) return;
            var n = d.Count("count");
            var text = !Prefs.NotifyBody || body.Length == 0 ? "새 메시지가 왔어요" : n > 1 ? body + "  (외 " + (n - 1) + "개)" : body;
            Debugging.Log("알림: " + sender + " · " + room + " · " + text);
            Toasts.Show(id, sender.Length > 0 ? sender : room, sender.Length > 0 && room != sender ? room : "", text);
            var f = (Form)win ?? Main;
            if (f.Visible) Native.Flash(f.Handle);
        }

        public void OpenFromNotice(string id)
        {
            if (id == null) return;
            if (!SignedIn) { _tapped = id; ShowMain(); return; }
            if (_rooms.TryGetValue(id, out var r)) { r.Bring(); return; }
            ShowMain();
            Main.ShowRoom(id, null);
        }

        // ── 방 창 ──

        public void OpenRoom(string id, string name)
        {
            if (id == null || !SignedIn) return;
            if (!_rooms.TryGetValue(id, out var r)) r = AddRoom(id, name);
            r.Bring();
        }
        RoomForm AddRoom(string id, string name)
        {
            var r = new RoomForm(this, id, name, _rooms.Count);
            _rooms[id] = r;
            r.FormClosed += (s, e) =>
            {
                _rooms.Remove(id);
                if (!_quitting && _restored) Prefs.OpenRooms = _rooms.Keys.ToList();
                Soon();
            };
            if (_restored) Prefs.OpenRooms = _rooms.Keys.ToList();
            return r;
        }
        /// <summary>다시 켜면 그대로 — 지난번에 띄워 둔 방 창들(큰 창이 처음 보일 때 한 번)</summary>
        void Restore()
        {
            if (_restored) return;
            _restored = true;
            var ids = Prefs.OpenRooms;
            foreach (var id in ids) if (!_rooms.ContainsKey(id)) AddRoom(id, "").ShowQuiet();
            if (ids.Count > 0) Main.Bring();
        }

        // ── 단축키(어느 창에서나 같다) ──

        public bool Key(DeskForm f, Keys k)
        {
            var ctrl = (k & Keys.Modifiers) == Keys.Control;
            var code = k & Keys.KeyCode;
            if (ctrl && code >= Keys.D1 && code <= Keys.D4) { var i = code - Keys.D1; if (SignedIn && i < Main.Menus.Count) { Main.Bring(); Main.Go(Main.Menus[i]); } return true; }
            if (ctrl) switch (code)
            {
                case Keys.K: Find(); return true;
                case Keys.N: if (SignedIn) { ShowMain(); Main.Go(Section.Talk); Main.Talk.FocusWeb(); Main.Talk.Cmd("new"); } return true;
                case Keys.R: f?.Reload(); return true;
                case Keys.W: f?.Close(); return true;
                case Keys.Oemcomma: ShowSettings(); return true;
                case Keys.Oemplus: case Keys.Add: SetZoom(Prefs.Zoom + 0.1); return true;
                case Keys.OemMinus: case Keys.Subtract: SetZoom(Prefs.Zoom - 0.1); return true;
                case Keys.D0: case Keys.NumPad0: SetZoom(1); return true;
            }
            // 화면이 뜨기 전에는 웹이 Esc 를 못 받는다 — 그동안은 창이 직접 닫는다
            if (k == Keys.Escape && f is RoomForm early && !early.Pane.Ready) { early.Close(); return true; }
            if (k == Keys.F5) { f?.Reload(); return true; }
            if (k == (Keys.Alt | Keys.Left) || k == Keys.BrowserBack) return f?.Step(-1) ?? false;
            if (k == (Keys.Alt | Keys.Right) || k == Keys.BrowserForward) return f?.Step(1) ?? false;
            return false;
        }
        void Find()
        {
            if (!SignedIn) return;
            ShowMain();
            Main.Go(Section.Talk);
            Main.Talk.FocusWeb();
            Main.Talk.Cmd("find");
        }
        void SetZoom(double z) { Prefs.Zoom = Math.Max(0.7, Math.Min(1.6, z)); foreach (var p in Panes) p.Zoom(Prefs.Zoom); }

        public void ShowSettings()
        {
            if (_settings == null || _settings.IsDisposed) _settings = new SettingsForm(this);
            _settings.Bring();
        }
        public void SignOut() => Main.Talk.Cmd("logout");
    }
}
