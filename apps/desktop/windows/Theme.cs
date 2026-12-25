using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.Windows.Forms;

namespace FreetifulDesk
{
    /// <summary>색·글꼴 — 프리티풀 공통(차가운 회색 · 파랑 #3182F6 · 단추 48 / r14 / 17 / 굵기 최대 700)</summary>
    static class Tone
    {
        public static readonly Color T1 = Color.FromArgb(0x19, 0x1F, 0x28), T2 = Color.FromArgb(0x4E, 0x59, 0x68), T3 = Color.FromArgb(0x8B, 0x95, 0xA1);
        public static readonly Color Fill = Color.FromArgb(0xF2, 0xF4, 0xF6), Line = Color.FromArgb(0xE5, 0xE8, 0xEB), Mid = Color.FromArgb(0x6B, 0x76, 0x84);
        public static readonly Color Blue = Color.FromArgb(0x31, 0x82, 0xF6), BlueDown = Color.FromArgb(0x22, 0x72, 0xEB), Soft = Color.FromArgb(0xE8, 0xF3, 0xFF), Red = Color.FromArgb(0xF0, 0x44, 0x52);

        static readonly string Face = Pick();
        static string Pick()
        {
            using (var f = new InstalledFontCollection())
            {
                var have = new HashSet<string>();
                foreach (var x in f.Families) have.Add(x.Name);
                foreach (var n in new[] { "Pretendard", "맑은 고딕", "Malgun Gothic" }) if (have.Contains(n)) return n;
            }
            return SystemFonts.MessageBoxFont.FontFamily.Name;
        }
        /// <summary>px 크기(96dpi 기준) 글꼴 — 배율은 부르는 쪽이 곱한다</summary>
        public static Font Font(float px, bool bold = false) => new Font(Face, px, bold ? FontStyle.Bold : FontStyle.Regular, GraphicsUnit.Pixel);

        public static float Scale(this Control c) => c.DeviceDpi / 96f;

        public static GraphicsPath Round(RectangleF r, float d)
        {
            var p = new GraphicsPath();
            d = Math.Min(d * 2, Math.Min(r.Width, r.Height));
            if (d <= 0) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public static void Smooth(this Graphics g) { g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality; }
        public static void FillRound(this Graphics g, Color c, RectangleF r, float d) { using (var p = Round(r, d)) using (var b = new SolidBrush(c)) g.FillPath(b, p); }

        public static void Text(this Graphics g, string s, Font f, Color c, Rectangle r, TextFormatFlags extra = 0) =>
            TextRenderer.DrawText(g, s, f, r, c, TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.EndEllipsis | TextFormatFlags.VerticalCenter | extra);
    }

    /// <summary>메뉴 그림 — 웹과 같은 그림(24×24 벡터)을 배율에 맞춰 또렷하게 그린다</summary>
    static class Glyph
    {
        public const string Talk = "M12 1.56494C6.201 1.56494 1.5 5.81794 1.5 11.0649C1.5 13.5919 2.598 15.8829 4.376 17.5839L3.508 21.8339C3.48952 21.9248 3.49667 22.0191 3.52867 22.1061C3.56066 22.1931 3.61624 22.2696 3.68918 22.3269C3.76212 22.3841 3.84956 22.42 3.94171 22.4304C4.03386 22.4409 4.1271 22.4255 4.211 22.3859L8.942 20.1529C9.93827 20.4267 10.9668 20.5652 12 20.5649C17.799 20.5649 22.5 16.3119 22.5 11.0649C22.5 5.81794 17.799 1.56494 12 1.56494Z";
        public const string Calendar = "M7 1.3C7.6 1.3 8 1.7 8 2.3V2.956H16V2.3C16 1.7 16.4 1.3 17 1.3C17.6 1.3 18 1.7 18 2.3V2.956H18.9959C20.1009 2.95605 20.9959 3.85105 20.9959 4.95605V7.4H3.00391V4.95605C3.00391 3.85105 3.89891 2.95605 5.00391 2.95605H6V2.3C6 1.7 6.4 1.3 7 1.3ZM3.00391 9H20.9959V18.9481C20.9959 20.0531 20.1009 20.9481 18.9959 20.9481H5.00391C3.89891 20.9481 3.00391 20.0531 3.00391 18.9481V9Z";
        public const string Workspace = "M3.5 3V21C3.5 21.2652 3.60536 21.5196 3.79289 21.7071C3.98043 21.8946 4.23478 22 4.5 22H14.5V17C14.5 16.7348 14.6054 16.4804 14.7929 16.2929C14.9804 16.1054 15.2348 16 15.5 16H20.5V3C20.5 2.73478 20.3946 2.48043 20.2071 2.29289C20.0196 2.10536 19.7652 2 19.5 2H4.5C4.23478 2 3.98043 2.10536 3.79289 2.29289C3.60536 2.48043 3.5 2.73478 3.5 3ZM16 17.5H19.6L16 21.1V17.5Z";
        public const string Admin = "M4 12H6.7C7.3 12 7.7 12.4 7.7 13V20.2C7.7 20.8 7.3 21.25 6.7 21.25H4C3.4 21.25 3 20.8 3 20.2V13C3 12.4 3.4 12 4 12ZM10.632 7.6H13.369C13.95 7.6 14.369 8.05 14.369 8.6V20.25C14.369 20.8 13.95 21.25 13.369 21.25H10.632C10.05 21.25 9.632 20.8 9.632 20.25V8.6C9.632 8.05 10.05 7.6 10.632 7.6ZM17.263 3.2H20C20.55 3.2 21 3.65 21 4.2V20.25C21 20.8 20.55 21.25 20 21.25H17.263C16.7 21.25 16.263 20.8 16.263 20.25V4.2C16.263 3.65 16.7 3.2 17.263 3.2Z";
        public const string Setting = "M12 15.667C11.5185 15.667 11.0417 15.5722 10.5969 15.3879C10.152 15.2036 9.74785 14.9336 9.40738 14.5931C9.06692 14.2526 8.79685 13.8484 8.61259 13.4036C8.42833 12.9588 8.33349 12.482 8.33349 12.0005C8.33349 11.519 8.42833 11.0422 8.61259 10.5974C8.79685 10.1526 9.06692 9.74836 9.40738 9.40789C9.74785 9.06743 10.152 8.79735 10.5969 8.6131C11.0417 8.42884 11.5185 8.334 12 8.334C12.9724 8.334 13.905 8.72029 14.5926 9.40789C15.2802 10.0955 15.6665 11.0281 15.6665 12.0005C15.6665 12.9729 15.2802 13.9055 14.5926 14.5931C13.905 15.2807 12.9724 15.667 12 15.667ZM21.033 13.952C20.53 13.4311 20.2492 12.7351 20.25 12.011V11.99C20.2492 11.2659 20.53 10.5699 21.033 10.049L21.972 9.079C22.358 8.679 22.432 8.071 22.155 7.59L20.897 5.412C20.762 5.17755 20.5542 4.9935 20.3052 4.88775C20.0562 4.78201 19.7794 4.76033 19.517 4.826L18.202 5.154C17.4958 5.3308 16.7485 5.2242 16.12 4.857L16.102 4.847C15.4829 4.48722 15.0274 3.90155 14.831 3.213L14.455 1.904C14.3809 1.64368 14.2239 1.41462 14.0079 1.2515C13.7919 1.08837 13.5287 1.00008 13.258 1H10.742C10.187 1 9.69699 1.369 9.54499 1.904L9.13999 3.313C8.96217 3.94272 8.54417 4.47743 7.97599 4.802C7.91731 4.83482 7.85929 4.86882 7.80199 4.904C7.2319 5.2435 6.55057 5.34345 5.90699 5.182L4.48199 4.826C4.21964 4.76041 3.94307 4.78202 3.69409 4.88756C3.44512 4.99311 3.23727 5.17685 3.10199 5.411L1.84499 7.59C1.70979 7.82444 1.65452 8.09649 1.68754 8.3651C1.72055 8.6337 1.84005 8.88428 2.02799 9.079L2.96699 10.049C3.46999 10.57 3.75099 11.266 3.75099 11.989V12.011C3.75099 12.735 3.46999 13.431 2.96699 13.952L2.46399 14.472C2.15032 14.7963 1.95079 15.214 1.89558 15.6618C1.84037 16.1096 1.93249 16.5632 2.15799 16.954L3.10299 18.589C3.38099 19.071 3.94299 19.31 4.48299 19.175L5.90799 18.819C6.55157 18.6576 7.2329 18.7575 7.80299 19.097C7.85999 19.132 7.91799 19.166 7.97699 19.199C8.54599 19.521 8.96099 20.058 9.14099 20.688L9.54499 22.097C9.69699 22.632 10.187 23 10.742 23H13.258C13.813 23 14.303 22.632 14.455 22.097L14.859 20.688C15.039 20.058 15.454 19.521 16.023 19.199C16.082 19.166 16.14 19.132 16.197 19.097C16.7671 18.7575 17.4484 18.6576 18.092 18.819L19.517 19.175C19.7793 19.2406 20.0559 19.219 20.3049 19.1134C20.5539 19.0079 20.7617 18.8242 20.897 18.59L22.155 16.411C22.2902 16.1766 22.3455 15.9045 22.3124 15.6359C22.2794 15.3673 22.1599 15.1167 21.972 14.922L21.032 13.952H21.033Z";
        public const string Update = "M12 2C6.477 2 2 6.477 2 12C2 17.523 6.477 22 12 22C17.523 22 22 17.523 22 12C22 6.477 17.523 2 12 2ZM10.9 6.5H13.1V12.9L15.6 10.4L17.1 11.9L12 17L6.9 11.9L8.4 10.4L10.9 12.9V6.5Z";
        public const string Close = "M5.6 4.2L12 10.6L18.4 4.2L19.8 5.6L13.4 12L19.8 18.4L18.4 19.8L12 13.4L5.6 19.8L4.2 18.4L10.6 12L4.2 5.6L5.6 4.2Z";
        public const string Back = "M15.5 3.8L17.2 5.5L10.7 12L17.2 18.5L15.5 20.2L7.3 12L15.5 3.8Z";
        public const string Forward = "M8.5 3.8L6.8 5.5L13.3 12L6.8 18.5L8.5 20.2L16.7 12L8.5 3.8Z";

        // '~' 로 시작하면 선으로 그린다
        public const string Reload = "~M19.5 12C19.5 16.14 16.14 19.5 12 19.5C7.86 19.5 4.5 16.14 4.5 12C4.5 7.86 7.86 4.5 12 4.5C14.5 4.5 16.8 5.8 18.2 7.8M18.6 3.4V8H14";
        public const string Out = "~M13.5 4H20V10.5M20 4L11.5 12.5M10 5.5H7C5.6 5.5 4.5 6.6 4.5 8V17C4.5 18.4 5.6 19.5 7 19.5H16C17.4 19.5 18.5 18.4 18.5 17V14";

        static readonly Dictionary<string, GraphicsPath> Cache = new Dictionary<string, GraphicsPath>();

        /// <summary>M L H V C Z(대문자)만 읽는다 — 위 그림들이 쓰는 전부</summary>
        static GraphicsPath Parse(string d)
        {
            if (Cache.TryGetValue(d, out var done)) return done;
            var p = new GraphicsPath(FillMode.Alternate);
            var i = d[0] == '~' ? 1 : 0;
            PointF at = default, start = default;
            var cmd = 'M';
            float Num()
            {
                while (i < d.Length && (d[i] == ' ' || d[i] == ',')) i++;
                var s = i;
                if (i < d.Length && d[i] == '-') i++;
                while (i < d.Length && (char.IsDigit(d[i]) || d[i] == '.')) i++;
                return float.Parse(d.Substring(s, i - s), CultureInfo.InvariantCulture);
            }
            while (i < d.Length)
            {
                if (d[i] == ' ' || d[i] == ',') { i++; continue; }
                if (char.IsLetter(d[i])) cmd = d[i++];
                PointF to;
                switch (cmd)
                {
                    case 'M': at = start = new PointF(Num(), Num()); p.StartFigure(); cmd = 'L'; break;
                    case 'L': to = new PointF(Num(), Num()); p.AddLine(at, to); at = to; break;
                    case 'H': to = new PointF(Num(), at.Y); p.AddLine(at, to); at = to; break;
                    case 'V': to = new PointF(at.X, Num()); p.AddLine(at, to); at = to; break;
                    case 'C': var a = new PointF(Num(), Num()); var b = new PointF(Num(), Num()); to = new PointF(Num(), Num()); p.AddBezier(at, a, b, to); at = to; break;
                    case 'Z': p.CloseFigure(); at = start; break;
                    default: throw new FormatException("모르는 그림 명령 " + cmd);
                }
            }
            return Cache[d] = p;
        }

        public static void Draw(Graphics g, string path, Color c, RectangleF r)
        {
            var st = g.Save();
            g.Smooth();
            g.TranslateTransform(r.X, r.Y);
            g.ScaleTransform(r.Width / 24f, r.Height / 24f);
            if (path[0] == '~') using (var p = new Pen(c, 2.2f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) g.DrawPath(p, Parse(path));
            else using (var b = new SolidBrush(c)) g.FillPath(b, Parse(path));
            g.Restore(st);
        }
    }

    /// <summary>둥근 단추 — 큰 것(48 / r14 / 17) · 작은 것(30 / r9 / 13)</summary>
    sealed class PillButton : Control
    {
        public bool Primary = true, Small;
        bool _over, _down;
        public PillButton()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.Selectable, true);
            BackColor = Color.Transparent;
            TabStop = true;
            AccessibleRole = AccessibleRole.PushButton;
        }
        protected override void OnMouseEnter(EventArgs e) { _over = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _over = _down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { _down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { _down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnTextChanged(EventArgs e) { AccessibleName = Text; Invalidate(); base.OnTextChanged(e); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space) OnClick(EventArgs.Empty); base.OnKeyDown(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        public int WidthFor() { using (var f = Tone.Font(13 * this.Scale(), true)) return TextRenderer.MeasureText(Text, f, Size.Empty, TextFormatFlags.NoPadding).Width + (int)(26 * this.Scale()); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            e.Graphics.Smooth();
            var bg = Primary ? (_over || _down ? Tone.BlueDown : Tone.Blue) : Small ? (_over ? Tone.Line : Tone.Fill) : (_over ? Color.FromArgb(0xD8, 0xEA, 0xFF) : Tone.Soft);
            var fg = Primary ? Color.White : Small ? Tone.T2 : Tone.BlueDown;
            if (!Enabled) bg = Color.FromArgb(110, bg);
            var r = new RectangleF(0, 0, Width, Height);
            if (_down) r.Inflate(-1 * k, -1 * k);
            e.Graphics.FillRound(bg, r, (Small ? 9 : 14) * k);
            using (var f = Tone.Font((Small ? 13 : 17) * k, true)) e.Graphics.Text(Text, f, fg, ClientRectangle, TextFormatFlags.HorizontalCenter);
            if (Focused && ShowFocusCues) using (var p = Tone.Round(new RectangleF(1, 1, Width - 2, Height - 2), (Small ? 9 : 14) * k)) using (var pen = new Pen(Color.FromArgb(0x90, 0xC2, 0xFF), 2 * k)) e.Graphics.DrawPath(pen, p);
        }
    }

    /// <summary>창 안 안내 — 인터넷이 끊겼을 때 · 부품이 없을 때</summary>
    sealed class Notice : Control
    {
        readonly PillButton _go = new PillButton();
        string _title = "", _desc = "";
        Action _run;
        public Notice()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Color.White;
            _go.Click += (s, e) => _run?.Invoke();
            Controls.Add(_go);
        }
        public void Set(string title, string desc, string button, Action run) { _title = title; _desc = desc; _go.Text = button; _run = run; PerformLayout(); Invalidate(); }
        protected override void OnLayout(LayoutEventArgs e)
        {
            var k = this.Scale();
            var w = (int)(Math.Min(280, Math.Max(120, Width / k - 40)) * k);
            _go.SetBounds((Width - w) / 2, (int)(Height / 2 + 52 * k), w, (int)(48 * k));
            base.OnLayout(e);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            var g = e.Graphics;
            g.Smooth();
            var y = Height / 2f - 100 * k;
            using (var b = new SolidBrush(Tone.Fill)) g.FillEllipse(b, Width / 2f - 34 * k, y, 68 * k, 68 * k);
            Glyph.Draw(g, Glyph.Talk, Color.FromArgb(0xB0, 0xB8, 0xC1), new RectangleF(Width / 2f - 15 * k, y + 19 * k, 30 * k, 30 * k));
            using (var f = Tone.Font(17 * k, true)) g.Text(_title, f, Tone.T1, new Rectangle(0, (int)(y + 84 * k), Width, (int)(26 * k)), TextFormatFlags.HorizontalCenter);
            using (var f = Tone.Font(13.5f * k)) g.Text(_desc, f, Tone.T3, new Rectangle(0, (int)(y + 113 * k), Width, (int)(22 * k)), TextFormatFlags.HorizontalCenter);
        }
    }
}
