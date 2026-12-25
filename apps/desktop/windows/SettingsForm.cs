using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace FreetifulDesk
{
    /// <summary>켜고 끄는 단추</summary>
    sealed class Switch : Control
    {
        bool _on;
        public event Action<bool> Flipped;
        public Switch(string name)
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.Selectable, true);
            BackColor = Color.White;
            Cursor = Cursors.Hand;
            TabStop = true;
            AccessibleRole = AccessibleRole.CheckButton;
            AccessibleName = name;
        }
        public bool On { get => _on; set { if (_on == value) return; _on = value; Invalidate(); } }
        void Flip() { On = !On; Flipped?.Invoke(On); }
        protected override void OnClick(EventArgs e) { Focus(); Flip(); base.OnClick(e); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Space) Flip(); base.OnKeyDown(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Smooth();
            var c = _on ? Tone.Blue : Color.FromArgb(0xD1, 0xD6, 0xDB);
            g.FillRound(Enabled ? c : Color.FromArgb(100, c), new RectangleF(0, 0, Width, Height), Height / 2f);
            var d = Height - 6f;
            using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, _on ? Width - d - 3 : 3, 3, d, d);
            if (Focused && ShowFocusCues) using (var p = Tone.Round(new RectangleF(1, 1, Width - 2, Height - 2), Height / 2f - 1)) using (var pen = new Pen(Color.FromArgb(0x90, 0xC2, 0xFF), 2)) g.DrawPath(pen, p);
        }
    }

    /// <summary>설정 — 자동 시작 · 알림 · 새 버전 · 계정. 설명은 제목 옆 ⓘ 에(화면에 긴 글을 늘어놓지 않는다)</summary>
    sealed class SettingsForm : DeskForm
    {
        sealed class Row { public string Text, Sub = ""; public Switch Switch; public PillButton Button; public Rectangle At; }
        sealed class Group { public string Title, Help; public List<Row> Rows = new List<Row>(); public Rectangle At, Tip; }

        readonly List<Group> _groups = new List<Group>();
        readonly ToolTip _tip = new ToolTip { InitialDelay = 150, AutoPopDelay = 20000 };
        readonly Row _version, _account, _sound, _body;
        Group _hot;

        public SettingsForm(Desk desk) : base(desk, null, new Size(460, 600), new Size(100, 100))
        {
            Text = "설정";
            BackColor = Tone.Fill;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = false;
            ShowInTaskbar = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);

            var general = Add("일반", "창을 닫아도 꺼지지 않고 오른쪽 아래(트레이)에 남아 알림을 받아요. 완전히 끄려면 그 아이콘을 오른쪽 클릭하고 끝내기를 눌러 주세요.");
            Toggle(general, "컴퓨터를 켤 때 자동 시작", () => Prefs.AutoStart, v =>
            {
                try { Prefs.AutoStart = v; } catch (Exception) { new AskForm("자동 시작을 바꾸지 못했어요", "회사 컴퓨터 정책이나 보안 프로그램이 막고 있을 수 있어요.", "확인", null).ShowDialog(this); }
            });
            var bell = Add("알림", "보고 있는 톡방의 글은 알림을 띄우지 않아요. 방마다 끄려면 톡방 목록에서 오른쪽 클릭하고 채팅방 알림 끄기를 눌러 주세요.");
            Toggle(bell, "새 글 알림", () => Prefs.Notify, v => { Prefs.Notify = v; Reread(); });
            _sound = Toggle(bell, "소리", () => Prefs.NotifySound, v => Prefs.NotifySound = v);
            _body = Toggle(bell, "알림에 글 내용 보이기", () => Prefs.NotifyBody, v => Prefs.NotifyBody = v);
            var up = Add("새 버전", "켤 때와 6시간마다 새 버전이 있는지 확인해요. 받은 파일이 온전한지 확인한 뒤에만 바꿔요.");
            Toggle(up, "저절로 확인하기", () => Prefs.AutoCheck, v => Prefs.AutoCheck = v);
            _version = Act(up, "버전 " + App.Version, "확인", () => { if (Updater.Now == Updater.Phase.Available) Updater.Install(); else Updater.Check(false); });
            var who = Add("계정", "로그아웃하면 이 컴퓨터에 쓰다 만 글도 지워요.");
            _account = Act(who, "", "로그아웃", () =>
            {
                if (new AskForm("로그아웃할까요?", "다시 로그인할 때까지 새 글 알림이 오지 않아요.", "로그아웃", "취소").ShowDialog(this) == DialogResult.OK) desk.SignOut();
            });
            Reread();
            Arrange(true);
        }
        protected override Color Caption => Tone.Fill;

        Group Add(string title, string help) { var g = new Group { Title = title, Help = help }; _groups.Add(g); return g; }
        readonly List<Action> _reads = new List<Action>();
        Row Toggle(Group g, string text, Func<bool> get, Action<bool> set)
        {
            var r = new Row { Text = text, Switch = new Switch(text) };
            r.Switch.Flipped += v => { set(v); r.Switch.On = get(); };
            _reads.Add(() => r.Switch.On = get());
            Controls.Add(r.Switch);
            g.Rows.Add(r);
            return r;
        }
        Row Act(Group g, string text, string button, Action run)
        {
            var r = new Row { Text = text, Button = new PillButton { Small = true, Primary = false, Text = button, BackColor = Color.White } };
            r.Button.Click += (s, e) => run();
            Controls.Add(r.Button);
            g.Rows.Add(r);
            return r;
        }

        /// <summary>지금 값으로 다시 그린다(다른 창·트레이에서 바꿨을 때도)</summary>
        public void Reread()
        {
            if (IsDisposed || _account == null) return;
            foreach (var r in _reads) r();
            _sound.Switch.Enabled = _body.Switch.Enabled = Prefs.Notify;
            _version.Sub = Updater.Text;
            var busy = Updater.Now == Updater.Phase.Checking || Updater.Now == Updater.Phase.Loading || Updater.Now == Updater.Phase.Installing;
            _version.Button.Visible = !busy;
            _version.Button.Primary = Updater.Now == Updater.Phase.Available;
            _version.Button.Text = Updater.Now == Updater.Phase.Available ? "업데이트" : "확인";
            _account.Text = Desk.SignedIn && Desk.UserName.Length > 0 ? Desk.UserName : "로그인하지 않았어요";
            _account.Button.Visible = Desk.SignedIn;
            Arrange(false);
            Invalidate();
        }

        void Arrange(bool fit)
        {
            var k = this.Scale();
            int P(float v) => (int)(v * k);
            int pad = P(20), y = P(14), w = P(460) - 2 * pad;
            foreach (var g in _groups)
            {
                g.Tip = new Rectangle(pad, y, w, P(22));
                y += P(28);
                var top = y;
                foreach (var r in g.Rows)
                {
                    r.At = new Rectangle(pad, y, w, P(r == _version && _version.Sub.Length > 0 ? 62 : 50));
                    if (r.Switch != null) r.Switch.SetBounds(r.At.Right - P(16 + 44), r.At.Y + (r.At.Height - P(26)) / 2, P(44), P(26));
                    if (r.Button != null) { var bw = r.Button.WidthFor(); r.Button.SetBounds(r.At.Right - P(14) - bw, r.At.Y + (r.At.Height - P(30)) / 2, bw, P(30)); }
                    y += r.At.Height;
                }
                g.At = new Rectangle(pad, top, w, y - top);
                y += P(18);
            }
            if (fit || ClientSize.Height != y + P(6)) ClientSize = new Size(P(460), y + P(6));
            if (fit) { var a = Screen.FromControl(Desk.Main ?? (Control)this).WorkingArea; Location = new Point(a.X + (a.Width - Width) / 2, a.Y + Math.Max(0, (a.Height - Height) / 2)); }
        }
        protected override void OnDpiChanged(DpiChangedEventArgs e) { base.OnDpiChanged(e); Arrange(false); Invalidate(); }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            var g = _groups.FirstOrDefault(x => x.Tip.Contains(e.Location));
            if (g != _hot) { _hot = g; _tip.SetToolTip(this, g == null ? null : Wrap(g.Help)); Invalidate(); }
            base.OnMouseMove(e);
        }
        /// <summary>윈도 툴팁은 줄을 안 바꿔 한 줄로 길게 나온다 — 읽기 좋은 폭에서 나눈다</summary>
        static string Wrap(string s)
        {
            var o = new System.Text.StringBuilder();
            var n = 0;
            foreach (var w in s.Split(' ')) { if (n + w.Length > 30) { o.Append('\n'); n = 0; } else if (n > 0) { o.Append(' '); n++; } o.Append(w); n += w.Length; }
            return o.ToString();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var k = this.Scale();
            var g = e.Graphics;
            g.Smooth();
            using (var head = Tone.Font(13 * k, true)) using (var text = Tone.Font(14 * k)) using (var sub = Tone.Font(12.5f * k)) using (var line = new Pen(Tone.Fill)) using (var info = Tone.Font(10 * k, true))
                foreach (var it in _groups)
                {
                    var tw = TextRenderer.MeasureText(g, it.Title, head, Size.Empty, TextFormatFlags.NoPadding).Width;
                    g.Text(it.Title, head, Tone.T2, new Rectangle(it.Tip.X + (int)(4 * k), it.Tip.Y, tw + 2, it.Tip.Height));
                    var c = it == _hot ? Tone.T2 : Tone.T3;
                    var r = new RectangleF(it.Tip.X + tw + 11 * k, it.Tip.Y + 4 * k, 14 * k, 14 * k);
                    using (var p = new Pen(c, 1.3f * k)) g.DrawEllipse(p, r);
                    g.Text("i", info, c, Rectangle.Round(r), TextFormatFlags.HorizontalCenter);
                    g.FillRound(Color.White, it.At, 14 * k);
                    for (var i = 0; i < it.Rows.Count; i++)
                    {
                        var row = it.Rows[i];
                        if (i > 0) g.DrawLine(line, row.At.X + 16 * k, row.At.Y, row.At.Right - 16 * k, row.At.Y);
                        var right = row.Switch != null ? row.Switch.Left : row.Button.Visible ? row.Button.Left : row.At.Right - (int)(8 * k);
                        var box = new Rectangle(row.At.X + (int)(16 * k), row.At.Y, right - row.At.X - (int)(26 * k), row.At.Height);
                        if (row.Sub.Length == 0) g.Text(row.Text, text, Tone.T1, box);
                        else
                        {
                            g.Text(row.Text, text, Tone.T1, new Rectangle(box.X, box.Y + (int)(11 * k), box.Width, (int)(20 * k)));
                            g.Text(row.Sub, sub, Tone.T3, new Rectangle(box.X, box.Y + (int)(32 * k), box.Width, (int)(18 * k)));
                        }
                    }
                }
        }
    }

    /// <summary>작은 물음 창 — 아래 단추 48 · r14 · 17/600</summary>
    sealed class AskForm : Form
    {
        readonly string _title, _desc;
        readonly PillButton _yes = new PillButton(), _no;
        public AskForm(string title, string desc, string yes, string no)
        {
            _title = title; _desc = desc;
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = MinimizeBox = ShowInTaskbar = false;
            StartPosition = FormStartPosition.CenterParent;
            BackColor = Color.White;
            Icon = App.Icon(32);
            Text = App.Name;
            KeyPreview = true;
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
            var k = this.Scale();
            int P(float v) => (int)(v * k);
            ClientSize = new Size(P(360), P(176));
            var w = no == null ? P(320) : P(156);
            _yes.Text = yes;
            _yes.SetBounds(no == null ? P(20) : P(184), P(108), w, P(48));
            _yes.Click += (s, e) => { DialogResult = DialogResult.OK; Close(); };
            Controls.Add(_yes);
            if (no != null)
            {
                _no = new PillButton { Primary = false, Text = no };
                _no.SetBounds(P(20), P(108), w, P(48));
                _no.Click += (s, e) => { DialogResult = DialogResult.Cancel; Close(); };
                Controls.Add(_no);
            }
        }
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Native.Dress(Handle, Color.White); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Escape) { DialogResult = DialogResult.Cancel; Close(); } base.OnKeyDown(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var k = this.Scale();
            using (var t = Tone.Font(19 * k, true)) e.Graphics.Text(_title, t, Tone.T1, new Rectangle((int)(22 * k), (int)(22 * k), Width - (int)(56 * k), (int)(28 * k)));
            using (var d = Tone.Font(14 * k)) TextRenderer.DrawText(e.Graphics, _desc, d, new Rectangle((int)(22 * k), (int)(54 * k), ClientSize.Width - (int)(44 * k), (int)(44 * k)), Tone.T2, TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding);
        }
    }
}
