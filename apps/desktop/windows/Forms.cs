using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace FreetifulDesk
{
    /// <summary>프로그램 창 공통 — 아이콘 · 자리 기억 · 단축키 · 앞에 있나</summary>
    class DeskForm : Form
    {
        protected readonly Desk Desk;
        readonly string _key;
        bool _shown, _quiet;

        protected DeskForm(Desk desk, string key, Size size, Size min)
        {
            Desk = desk;
            _key = key;
            AutoScaleMode = AutoScaleMode.None; // 크기는 DeviceDpi 로 직접 맞춘다
            BackColor = Color.White;
            Icon = App.Icon(32);
            Text = App.Name;
            var k = DeviceDpi / 96f;
            MinimumSize = new Size((int)(min.Width * k), (int)(min.Height * k));
            Prefs.Restore(this, key, size);
        }

        /// <summary>제목줄 색(윈도 11)</summary>
        protected virtual Color Caption => Color.White;
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Native.Dress(Handle, Caption); }

        protected override bool ShowWithoutActivation => _quiet;
        /// <summary>앞으로 안 나오고 조용히 띄운다</summary>
        public void ShowQuiet() { _quiet = true; Show(); _quiet = false; }

        /// <summary>앞으로 — 숨었거나 작아져 있으면 다시 보이게</summary>
        public void Bring()
        {
            if (!Visible) Show();
            if (WindowState == FormWindowState.Minimized) Native.ShowWindow(Handle, 9);
            Activate();
            Native.SetForegroundWindow(Handle);
        }

        // 자리를 되살리는 동안(다른 배율 모니터) 윈도가 크기를 또 바꾸지 않게
        protected override void OnDpiChanged(DpiChangedEventArgs e) { if (!_shown) e.Cancel = true; base.OnDpiChanged(e); }
        protected override void OnShown(EventArgs e) { base.OnShown(e); _shown = true; }

        protected override bool ProcessCmdKey(ref Message m, Keys k) => Desk.Key(this, k) || base.ProcessCmdKey(ref m, k);
        protected override void OnActivated(EventArgs e) { base.OnActivated(e); Desk.Soon(); }
        protected override void OnDeactivate(EventArgs e) { base.OnDeactivate(e); Desk.Soon(); }
        protected override void OnSizeChanged(EventArgs e) { base.OnSizeChanged(e); Desk?.Soon(); }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (e.CloseReason == CloseReason.WindowsShutDown) Desk.BeginQuit();
            if (_shown && _key != null) Prefs.Remember(this, _key);
            base.OnFormClosing(e);
        }

        public virtual void Reload() { }
        /// <summary>뒤로(-1) · 앞으로(1)</summary>
        public virtual bool Step(int n) => false;
    }

    /// <summary>큰 창 — 얇은 메뉴 | 톡방(목록 | 방) · 캘린더 · 워크스페이스 · 어드민. 톡방 화면은 창을 닫아도 살아 있어 새 글을 계속 받는다.</summary>
    sealed class MainForm : DeskForm
    {
        static readonly uint TaskbarReady = Native.RegisterWindowMessage("TaskbarButtonCreated");

        public readonly WebPane Talk;
        readonly Rail _rail = new Rail();
        readonly Panel _stack = new Panel();
        readonly Splash _splash = new Splash();
        readonly Dictionary<Section, WebPane> _others = new Dictionary<Section, WebPane>();
        string _room;
        bool _active, _first;
        int _unread;

        public Section Section { get; private set; }
        public bool SignedIn { get; private set; }
        public List<Section> Menus => _rail.Menus;
        /// <summary>지금 보이는 칸</summary>
        public WebPane Current => Section != Section.Talk && _others.TryGetValue(Section, out var p) ? p : Talk;
        public IEnumerable<WebPane> Panes => new[] { Talk }.Concat(_others.Values);
        /// <summary>지금 눈앞에 보이는 방(이 방 글은 알림을 안 띄운다)</summary>
        public string Viewing => _active && Section == Section.Talk ? _room : null;
        protected override Color Caption => Tone.Fill;

        public MainForm(Desk desk) : base(desk, "main", new Size(1160, 780), new Size(840, 520))
        {
            _rail.Dock = DockStyle.Left;
            _rail.Width = (int)(Rail.W * this.Scale());
            _rail.Visible = false;
            _rail.Pick += s => Go(s);
            _rail.PickSettings += desk.ShowSettings;
            _rail.PickUpdate += () => { desk.ShowSettings(); Updater.Install(); };
            _stack.Dock = DockStyle.Fill;
            _stack.BackColor = Color.White;
            _splash.Dock = DockStyle.Fill;

            Talk = desk.Make(PaneRole.Talk, Sites.Url(Section.Talk.Path()));
            Talk.Dock = DockStyle.Fill;
            Talk.Opened += () => _splash.Visible = false;
            _stack.Controls.Add(Talk);
            Controls.Add(_splash);
            Controls.Add(_stack);
            Controls.Add(_rail);
        }

        protected override void OnShown(EventArgs e) { base.OnShown(e); Talk.Start(); }
        /// <summary>창 없이 켜기(컴퓨터를 켤 때) — 화면은 안 보이지만 톡방은 돌기 시작한다</summary>
        public void StartHidden()
        {
            foreach (var c in new Control[] { this, _stack, Talk, Talk.Web }) { var h = c.Handle; GC.KeepAlive(h); }
            Talk.Start();
        }

        protected override void OnDpiChanged(DpiChangedEventArgs e) { base.OnDpiChanged(e); _rail.Width = (int)(Rail.W * e.DeviceDpiNew / 96f); ApplyBadge(); }
        protected override void WndProc(ref Message m)
        {
            base.WndProc(ref m);
            if (m.Msg == (int)TaskbarReady) ApplyBadge();
        }

        /// <summary>닫기 = 숨기기(새 글 알림은 계속) — 끝내기는 트레이 아이콘에서</summary>
        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            base.OnFormClosing(e);
            if (Desk.Quitting || e.CloseReason != CloseReason.UserClosing && e.CloseReason != CloseReason.None) return;
            e.Cancel = true;
            Hide();
            Desk.Soon();
            if (!Prefs.ToldTray && SignedIn) { Prefs.ToldTray = true; Toasts.Show(null, "창을 닫아도 알림을 받아요", "", "끝내려면 오른쪽 아래 아이콘을 오른쪽 클릭해 주세요"); }
        }

        protected override void OnFormClosed(FormClosedEventArgs e) { base.OnFormClosed(e); Desk.Ended(); }

        // ── 로그인 ──

        public void Signed(bool on)
        {
            if (on && !SignedIn) _first = true; // 지난번 메뉴로 가는 것은 권한(perms)을 안 다음에
            SignedIn = on;
            _rail.SignedIn = on;
            _rail.Visible = on;
            if (on) return;
            _room = null;
            foreach (var p in _others.Values) { _stack.Controls.Remove(p); p.Dispose(); }
            _others.Clear();
            Section = Section.Talk;
            _rail.Section = Section;
            Talk.Visible = true;
        }

        public void Permit(List<Section> v)
        {
            if (v.Count == 0) v.Add(Section.Talk);
            _rail.Menus = v;
            if (!SignedIn) return;
            if (_first) { _first = false; Go(v.Contains(Prefs.Section) ? Prefs.Section : v[0]); }
            else if (!v.Contains(Section)) Go(v[0]);
        }

        // ── 메뉴 ──

        public void Go(Section s, string query = null)
        {
            if (!SignedIn || !_rail.Menus.Contains(s)) return;
            Section = s;
            _rail.Section = s;
            Prefs.Section = s;
            var home = Sites.Url(s.Path());
            var to = Query(home, query);
            if (s != Section.Talk && !_others.ContainsKey(s))
            {
                var p = Desk.Make(PaneRole.Section, home);
                p.Dock = DockStyle.Fill;
                _others[s] = p;
                _stack.Controls.Add(p);
                if (to != null) p.Visit(to); else p.Start();
            }
            else if (s != Section.Talk && to != null) Current.Visit(to);
            var now = Current;
            now.Visible = true;
            now.BringToFront();
            foreach (var p in Panes) if (p != now) p.Visible = false;
            if (s == Section.Talk && to != null)
            {
                // 다른 메뉴의 [원문] — 그 방의 그 글로
                var q = System.Web.HttpUtility.ParseQueryString(to.Query);
                if (Bridge.Room(q["room"]) is string id) ShowRoom(id, Bridge.Room(q["m"]));
            }
            SetActive(_active, true);
            now.FocusWeb();
        }
        /// <summary>웹이 준 주소 쿼리 — 우리 주소에 붙여도 되는 것만</summary>
        static Uri Query(Uri home, string q)
        {
            if (string.IsNullOrEmpty(q) || q.Length > 600 || q.IndexOf('#') >= 0) return null;
            var u = new UriBuilder(home) { Query = q.TrimStart('?') }.Uri;
            return Sites.IsOurs(u) && u.AbsolutePath == home.AbsolutePath ? u : null;
        }
        public override void Reload() => Current.Reload();
        public override bool Step(int n)
        {
            if (Section != Section.Admin) return false;
            if (n < 0) Current.Back(); else Current.Forward();
            return true;
        }
        public void NewVersion(string v) => _rail.NewVersion = v;

        // ── 방 · 앞에 있나 ──

        public void ShowRoom(string id, string message)
        {
            if (Section != Section.Talk) Go(Section.Talk);
            Talk.Send("room", "id", id, "message", message);
            Talk.FocusWeb();
        }
        public void Titled(string id) { _room = id; Desk.Soon(); }

        public void SetActive(bool on, bool again = false)
        {
            if (on == _active && !again) return;
            _active = on;
            foreach (var p in Panes) SendActive(p);
        }
        public void SendActive(WebPane p) => p.Send("active", "value", _active && p == Current);

        // ── 뱃지 ──

        public void SetUnread(int n) { _unread = n; _rail.Unread = n; ApplyBadge(); }
        void ApplyBadge() { if (IsHandleCreated) Taskbar.Overlay(Handle, _unread); }
    }

    /// <summary>방 하나를 띄운 창 — 여러 개를 따로 · 늘 위에 두기 · 자리 기억</summary>
    sealed class RoomForm : DeskForm
    {
        public readonly string Id;
        public readonly WebPane Pane;
        bool _active;
        public bool Viewing => _active;

        public RoomForm(Desk desk, string id, string name, int nth) : base(desk, "room-" + id, new Size(440, 720), new Size(360, 440))
        {
            Id = id;
            Text = name.Length > 0 ? name : "톡방";
            if (!Prefs.Has("room-" + id))
            {
                // 처음 여는 방 = 큰 창 옆으로 조금씩 비껴서
                var area = Screen.FromControl(desk.Main).WorkingArea;
                var off = (int)((40 + nth % 8 * 28) * this.Scale());
                Location = new Point(Math.Max(area.X, Math.Min(desk.Main.Left + off, area.Right - Width)), Math.Max(area.Y, Math.Min(desk.Main.Top + off, area.Bottom - Height)));
            }
            Pane = desk.Make(PaneRole.Room, Sites.Url("/desk/room/" + id));
            Pane.Dock = DockStyle.Fill;
            Controls.Add(Pane);
            if (Prefs.PinnedRooms.Contains(id)) TopMost = true;
        }

        protected override void OnShown(EventArgs e) { base.OnShown(e); Pane.Start(); }
        protected override void OnActivated(EventArgs e) { base.OnActivated(e); Pane.FocusWeb(); }

        public void Titled(string title, string sub) { if (title.Length > 0) Text = sub.Length > 0 ? title + "  " + sub : title; }
        public void Hello() { Pane.Send("pinned", "value", TopMost); Pane.Send("active", "value", _active); }
        public void SetActive(bool on) { if (on == _active) return; _active = on; Pane.Send("active", "value", on); }
        public void Pin()
        {
            TopMost = !TopMost;
            var p = Prefs.PinnedRooms;
            p.Remove(Id);
            if (TopMost) p.Add(Id);
            Prefs.PinnedRooms = p;
            Pane.Send("pinned", "value", TopMost);
        }
        public override void Reload() => Pane.Reload();
    }

    /// <summary>freetiful.com 안 링크를 여는 창(사내 화면이 아닌 것) — 뒤로 · 앞으로 · 새로 고침 · 브라우저로</summary>
    sealed class BrowserForm : DeskForm
    {
        public readonly WebPane Pane;
        public BrowserForm(Desk desk, Uri u) : base(desk, "browser", new Size(1060, 760), new Size(420, 420))
        {
            Text = "프리티풀";
            Pane = desk.Make(PaneRole.Browser, u);
            Pane.Dock = DockStyle.Fill;
            Pane.Titled += t => { if (t.Length > 0) Text = t; };
            var bar = new ToolRow();
            bar.Add(Glyph.Back, "뒤로  Alt+←", () => Pane.Back());
            bar.Add(Glyph.Forward, "앞으로  Alt+→", () => Pane.Forward());
            bar.Add(Glyph.Reload, "새로 고침  F5", Reload);
            bar.Add(Glyph.Out, "브라우저로 열기", () => { if (Sites.IsOurs(Pane.Address)) WebPane.Shell(Pane.Address); }, true);
            Controls.Add(Pane);
            Controls.Add(bar);
        }
        protected override void OnShown(EventArgs e) { base.OnShown(e); Pane.Start(); }
        public override void Reload() => Pane.Reload();
        public override bool Step(int n) { if (n < 0) Pane.Back(); else Pane.Forward(); return true; }
    }

    /// <summary>안쪽 링크 창 위의 얇은 단추 줄</summary>
    sealed class ToolRow : Control
    {
        sealed class Item { public string Icon, Tip; public Action Run; public bool Right; public Rectangle At; }
        readonly List<Item> _items = new List<Item>();
        readonly ToolTip _tip = new ToolTip();
        Item _over;
        public ToolRow()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            Dock = DockStyle.Top;
            BackColor = Color.White;
            Height = (int)(44 * this.Scale());
        }
        public void Add(string icon, string tip, Action run, bool right = false) => _items.Add(new Item { Icon = icon, Tip = tip, Run = run, Right = right });
        protected override void OnLayout(LayoutEventArgs e)
        {
            var k = this.Scale();
            int s = (int)(34 * k), y = (Height - s) / 2, l = (int)(8 * k), r = Width - (int)(8 * k);
            foreach (var it in _items) if (it.Right) { r -= s; it.At = new Rectangle(r, y, s, s); r -= (int)(2 * k); } else { it.At = new Rectangle(l, y, s, s); l += s + (int)(2 * k); }
            base.OnLayout(e);
        }
        protected override void OnMouseMove(MouseEventArgs e)
        {
            var it = _items.FirstOrDefault(i => i.At.Contains(e.Location));
            if (it != _over) { _over = it; _tip.SetToolTip(this, it?.Tip); Invalidate(); }
            base.OnMouseMove(e);
        }
        protected override void OnMouseLeave(EventArgs e) { _over = null; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseClick(MouseEventArgs e) { if (e.Button == MouseButtons.Left) _items.FirstOrDefault(i => i.At.Contains(e.Location))?.Run(); base.OnMouseClick(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            e.Graphics.Smooth();
            foreach (var it in _items)
            {
                if (it == _over) e.Graphics.FillRound(Tone.Fill, it.At, 10 * k);
                Glyph.Draw(e.Graphics, it.Icon, Tone.T2, new RectangleF(it.At.X + 8 * k, it.At.Y + 8 * k, it.At.Width - 16 * k, it.At.Height - 16 * k));
            }
            using (var p = new Pen(Tone.Fill)) e.Graphics.DrawLine(p, 0, Height - 1, Width, Height - 1);
        }
    }

    /// <summary>켜는 동안 — 아이콘과 도는 표시</summary>
    sealed class Splash : Control
    {
        readonly Timer _t = new Timer { Interval = 30 };
        readonly Bitmap _icon;
        float _a;
        public Splash()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Color.White;
            using (var i = App.Icon(256)) _icon = i.ToBitmap();
            _t.Tick += (s, e) => { _a = (_a + 11) % 360; Invalidate(Around()); };
        }
        Rectangle Around() { var k = this.Scale(); return new Rectangle((int)(Width / 2 - 20 * k), (int)(Height / 2 + 20 * k), (int)(40 * k), (int)(40 * k)); }
        protected override void OnVisibleChanged(EventArgs e) { _t.Enabled = Visible; base.OnVisibleChanged(e); }
        protected override void Dispose(bool d) { if (d) { _t.Dispose(); _icon.Dispose(); } base.Dispose(d); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            var g = e.Graphics;
            g.Smooth();
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            var s = 72 * k;
            g.DrawImage(_icon, Width / 2f - s / 2, Height / 2f - s, s, s);
            using (var p = new Pen(Color.FromArgb(0xD1, 0xD6, 0xDB), 2.6f * k) { StartCap = System.Drawing.Drawing2D.LineCap.Round, EndCap = System.Drawing.Drawing2D.LineCap.Round }) g.DrawArc(p, Width / 2f - 10 * k, Height / 2f + 30 * k, 20 * k, 20 * k, _a, 270);
        }
    }
}
