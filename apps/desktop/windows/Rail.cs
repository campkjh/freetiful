using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Windows.Forms;

namespace FreetifulDesk
{
    /// <summary>왼쪽 얇은 세로 메뉴 — 톡방 · 캘린더 · 워크스페이스 · 어드민 · (새 버전) · 맨 아래 설정. 탭과 화살표로도 고른다.</summary>
    sealed class Rail : Control
    {
        public const int W = 76;
        sealed class Item { public string Key, Title, Icon; public Rectangle At; }

        readonly List<Item> _items = new List<Item>();
        readonly ToolTip _tip = new ToolTip { InitialDelay = 600 };
        List<Section> _visible = new List<Section> { Section.Talk, Section.Calendar };
        Section _section;
        int _unread;
        string _update;
        bool _signedIn;
        Item _over;

        public event Action<Section> Pick;
        public event Action PickSettings, PickUpdate;

        public Rail()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Tone.Fill;
            AccessibleName = "메뉴";
            AccessibleRole = AccessibleRole.MenuBar;
            Rebuild();
        }

        public Section Section { get => _section; set { _section = value; Invalidate(); } }
        public int Unread { set { _unread = value; Invalidate(); } }
        /// <summary>새 버전 번호(없으면 null) — 있으면 [업데이트] 가 생긴다</summary>
        public string NewVersion { set { if (_update == value) return; _update = value; Rebuild(); } }
        public bool SignedIn { set { _signedIn = value; Rebuild(); } }
        /// <summary>보일 메뉴(권한 있는 것만)</summary>
        public List<Section> Menus { get => _visible; set { _visible = value; Rebuild(); } }

        void Rebuild()
        {
            _items.Clear();
            if (_signedIn) foreach (var s in _visible)
                _items.Add(new Item { Key = s.Key(), Title = s.Title(), Icon = s == Section.Talk ? Glyph.Talk : s == Section.Calendar ? Glyph.Calendar : s == Section.Workspace ? Glyph.Workspace : Glyph.Admin });
            if (_update != null) _items.Add(new Item { Key = "update", Title = "업데이트", Icon = Glyph.Update });
            _items.Add(new Item { Key = "settings", Title = "설정", Icon = Glyph.Setting });
            Place();
            Invalidate();
        }

        void Place()
        {
            var k = this.Scale();
            int x = (int)(8 * k), w = Width - 2 * x, h = (int)(56 * k), gap = (int)(4 * k), top = (int)(12 * k), bottom = Height - (int)(12 * k);
            foreach (var it in _items.Where(i => i.Key != "settings" && i.Key != "update")) { it.At = new Rectangle(x, top, w, h); top += h + gap; }
            foreach (var it in _items.Where(i => i.Key == "settings" || i.Key == "update").Reverse()) { bottom -= h; it.At = new Rectangle(x, bottom, w, h); bottom -= gap; }
        }
        protected override void OnSizeChanged(EventArgs e) { Place(); base.OnSizeChanged(e); }
        protected override void OnDpiChangedAfterParent(EventArgs e) { Place(); base.OnDpiChangedAfterParent(e); }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            var it = _items.FirstOrDefault(i => i.At.Contains(e.Location));
            if (it != _over)
            {
                _over = it;
                Invalidate();
                var n = _visible.FindIndex(s => s.Key() == it?.Key);
                _tip.SetToolTip(this, it == null ? null : it.Key == "update" ? "새 버전 " + _update + "이 나왔어요" : n >= 0 ? it.Title + "  Ctrl+" + (n + 1) : it.Title);
            }
            base.OnMouseMove(e);
        }
        protected override void OnMouseLeave(EventArgs e) { _over = null; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e)
        {
            var it = e.Button == MouseButtons.Left ? _items.FirstOrDefault(i => i.At.Contains(e.Location)) : null;
            if (it != null) Press(it.Key);
            base.OnMouseDown(e);
        }
        void Press(string key)
        {
            if (key == "settings") PickSettings?.Invoke();
            else if (key == "update") PickUpdate?.Invoke();
            else if (Sections.TryParse(key, out var s)) Pick?.Invoke(s);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            var g = e.Graphics;
            g.Smooth();
            using (var f = Tone.Font(10.5f * k, true)) foreach (var it in _items)
            {
                var on = it.Key == _section.Key();
                if (on) { g.FillRound(Color.FromArgb(16, 0, 27, 55), new RectangleF(it.At.X, it.At.Y + 1.5f * k, it.At.Width, it.At.Height), 14 * k); g.FillRound(Color.White, it.At, 14 * k); }
                else if (it == _over) g.FillRound(Color.FromArgb(0xE8, 0xEB, 0xEF), it.At, 14 * k);
                var c = it.Key == "update" ? Tone.Blue : on ? Tone.T1 : Tone.Mid;
                var s = 22 * k;
                var ix = it.At.X + (it.At.Width - s) / 2;
                var iy = it.At.Y + 8 * k;
                Glyph.Draw(g, it.Icon, c, new RectangleF(ix, iy, s, s));
                g.Text(it.Title, f, c, new Rectangle(it.At.X - (int)(6 * k), (int)(it.At.Y + 33 * k), it.At.Width + (int)(12 * k), (int)(16 * k)), TextFormatFlags.HorizontalCenter);
                if (it.Key == "talk" && _unread > 0) Badge.Paint(g, _unread, ix + s - 5 * k, iy - 5 * k, k);
            }
        }
    }

    /// <summary>안 읽은 수 — 메뉴의 빨간 알약 · 작업 표시줄 뱃지 · 트레이 아이콘</summary>
    static class Badge
    {
        public static void Paint(Graphics g, int n, float x, float y, float k)
        {
            var t = n > 300 ? "300+" : n.ToString();
            using (var f = Tone.Font(10 * k, true))
            {
                var tw = TextRenderer.MeasureText(t, f, Size.Empty, TextFormatFlags.NoPadding).Width;
                var w = Math.Max(16 * k, tw + 8 * k);
                g.FillRound(Tone.Red, new RectangleF(x, y, w, 16 * k), 8 * k);
                g.Text(t, f, Color.White, new Rectangle((int)x, (int)y, (int)Math.Ceiling(w), (int)(16 * k)), TextFormatFlags.HorizontalCenter);
            }
        }

        /// <summary>작업 표시줄에 겹치는 작은 동그라미</summary>
        public static Icon Overlay(int n)
        {
            var s = Math.Max(16, Native.GetSystemMetrics(49)); // 작은 아이콘 크기(배율 포함)
            using (var b = new Bitmap(s, s)) using (var g = Graphics.FromImage(b))
            {
                g.Smooth();
                using (var br = new SolidBrush(Tone.Red)) g.FillEllipse(br, 0, 0, s - 1, s - 1);
                g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
                var t = n > 99 ? "99+" : n.ToString();
                using (var f = Tone.Font(s * (t.Length == 1 ? 0.72f : t.Length == 2 ? 0.58f : 0.42f), true)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center, FormatFlags = StringFormatFlags.NoWrap })
                    g.DrawString(t, f, Brushes.White, new RectangleF(-s * 0.2f, s * 0.04f, s * 1.4f, s), sf);
                return Own(b);
            }
        }

        /// <summary>트레이 아이콘 — 안 읽은 글이 있으면 오른쪽 아래에 빨간 점</summary>
        public static Icon Tray(int n)
        {
            var s = Math.Max(16, Native.GetSystemMetrics(49));
            using (var src = App.Icon(s)) using (var b = new Bitmap(s, s)) using (var g = Graphics.FromImage(b))
            {
                g.Smooth();
                g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                using (var ib = src.ToBitmap()) g.DrawImage(ib, new Rectangle(0, 0, s, s));
                if (n > 0)
                {
                    var d = s * 0.5f;
                    using (var w = new SolidBrush(Color.White)) g.FillEllipse(w, s - d - 1, s - d - 1, d + 1, d + 1);
                    using (var r = new SolidBrush(Tone.Red)) g.FillEllipse(r, s - d, s - d, d - 1, d - 1);
                }
                return Own(b);
            }
        }

        static Icon Own(Bitmap b)
        {
            var h = b.GetHicon();
            try { using (var i = Icon.FromHandle(h)) return (Icon)i.Clone(); } finally { Native.DestroyIcon(h); }
        }
    }
}
