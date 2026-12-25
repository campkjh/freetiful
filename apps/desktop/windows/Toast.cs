using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace FreetifulDesk
{
    /// <summary>
    /// 오른쪽 아래 새 글 알림 — 보낸 사람 · 방 이름 · 내용. 쓰던 창을 빼앗지 않고, 누르면 그 방 · 6초 뒤 사라짐 · 마우스를 올리면 기다림 · 세 장까지.
    /// 전체 화면(발표·게임·영상)일 때는 띄우지 않는다(안 읽은 수는 그대로 남는다).
    /// </summary>
    static class Toasts
    {
        static readonly List<ToastForm> Items = new List<ToastForm>();
        public static Action<string> Open;
        public static int Count => Items.Count;

        public static void Show(string room, string title, string sub, string body)
        {
            if (Native.SHQueryUserNotificationState(out var state) == 0 && (state == 2 || state == 3 || state == 4)) return;
            // 같은 방의 앞 알림은 새 것으로 바꾼다
            if (room != null) Clear(room);
            while (Items.Count >= 3) Items[0].Drop();
            var f = new ToastForm(room, title, sub, body);
            Items.Add(f);
            Place();
            f.Show();
            if (Prefs.NotifySound) Native.PlaySound("Notification.IM", IntPtr.Zero, 0x00210003); // 윈도 '인스턴트 메시지 알림' 소리(컴퓨터 소리 설정을 따른다)
        }
        public static void Clear(string room) { foreach (var f in Items.Where(x => x.Room == room).ToList()) f.Drop(); }
        public static void ClearAll() { foreach (var f in Items.ToList()) f.Drop(); }
        /// <summary>사라지기 시작한 알림 — 자리를 비운다(남은 것은 내려온다)</summary>
        internal static void Gone(ToastForm f) { if (Items.Remove(f)) Place(); }
        /// <summary>개발용 — 맨 아래 알림을 누른다</summary>
        public static void Click() => Items.LastOrDefault()?.Press();

        /// <summary>새 것이 맨 아래, 앞의 것은 위로</summary>
        static void Place()
        {
            var a = Screen.PrimaryScreen.WorkingArea;
            var y = a.Bottom;
            for (var i = Items.Count - 1; i >= 0; i--)
            {
                var f = Items[i];
                var gap = (int)(12 * f.Scale());
                y -= f.Height + gap;
                f.MoveTo(new Point(a.Right - f.Width - gap, y));
            }
        }
    }

    sealed class ToastForm : Form
    {
        public readonly string Room;
        readonly string _title, _sub, _body;
        readonly Timer _life = new Timer { Interval = 6000 }, _move = new Timer { Interval = 15 };
        readonly Bitmap _icon;
        Point _to;
        double _at;
        bool _over, _overX, _placed, _leaving;
        const TextFormatFlags BodyFlags = TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding | TextFormatFlags.TextBoxControl;

        public ToastForm(string room, string title, string sub, string body)
        {
            Room = room; _title = title; _sub = sub; _body = body;
            AutoScaleMode = AutoScaleMode.None;
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.White;
            Cursor = Cursors.Hand;
            Text = "알림";
            AccessibleRole = AccessibleRole.Alert;
            AccessibleName = title + " " + sub + " " + body;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true);
            var k = this.Scale();
            // 글이 한 줄이면 낮은 카드, 두 줄이면 높은 카드(그보다 길면 …)
            using (var t = Tone.Font(13 * k))
            {
                int w = (int)(344 * k), one = TextRenderer.MeasureText("가", t, Size.Empty, BodyFlags).Height;
                var h = TextRenderer.MeasureText(body, t, new Size(w - (int)(66 * k) - (int)(16 * k), int.MaxValue), BodyFlags).Height;
                Size = new Size(w, (int)((h > one * 1.5 ? 92 : 72) * k));
            }
            using (var i = App.Icon(64)) _icon = i.ToBitmap();
            Opacity = 0;
            _life.Tick += (s, e) => Drop();
            _move.Tick += (s, e) => Step();
        }
        protected override bool ShowWithoutActivation => true;
        protected override CreateParams CreateParams
        {
            get
            {
                var p = base.CreateParams;
                p.ExStyle |= 0x08000000 | 0x80 | 0x8; // 누르기 전엔 앞으로 안 나옴 · 작업 표시줄에 안 보임 · 늘 위
                p.ClassStyle |= 0x20000; // 그림자
                return p;
            }
        }
        protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); Native.Dress(Handle, Color.White, true); }
        protected override void OnShown(EventArgs e) { base.OnShown(e); _life.Start(); _move.Start(); }
        protected override void Dispose(bool d) { if (d) { _life.Dispose(); _move.Dispose(); _icon.Dispose(); } base.Dispose(d); }

        public void MoveTo(Point p)
        {
            _to = p;
            if (!_placed) { _placed = true; Location = new Point(p.X, p.Y + (int)(16 * this.Scale())); }
            if (IsHandleCreated) _move.Start();
        }
        void Step()
        {
            if (_leaving)
            {
                _at -= 0.12;
                if (_at > 0) { Opacity = _at; return; }
                _move.Stop();
                Close();
                return;
            }
            _at = Math.Min(1, _at + 0.11);
            Opacity = _at;
            var dy = _to.Y - Top;
            Location = new Point(_to.X, Math.Abs(dy) <= 1 ? _to.Y : Top + (int)Math.Round(dy * 0.28 + Math.Sign(dy) * 0.5));
            if (_at >= 1 && Top == _to.Y) _move.Stop();
        }
        /// <summary>스르르 사라진다</summary>
        public void Drop()
        {
            if (_leaving || IsDisposed) return;
            _leaving = true;
            _life.Stop();
            Toasts.Gone(this);
            if (IsHandleCreated && Visible) _move.Start(); else Dispose();
        }
        public void Press() { var r = Room; Drop(); if (r != null) Toasts.Open?.Invoke(r); }

        Rectangle Cross() { var k = this.Scale(); return new Rectangle(Width - (int)(30 * k), (int)(8 * k), (int)(22 * k), (int)(22 * k)); }
        protected override void OnMouseEnter(EventArgs e) { _over = true; _life.Stop(); Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _over = _overX = false; _life.Interval = 3000; _life.Start(); Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseMove(MouseEventArgs e) { var x = Cross().Contains(e.Location); if (x != _overX) { _overX = x; Invalidate(); } base.OnMouseMove(e); }
        protected override void OnMouseClick(MouseEventArgs e) { base.OnMouseClick(e); if (e.Button != MouseButtons.Left || Cross().Contains(e.Location)) Drop(); else Press(); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var k = this.Scale();
            var g = e.Graphics;
            g.Smooth();
            g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
            using (var p = new Pen(Tone.Line)) g.DrawRectangle(p, 0, 0, Width - 1, Height - 1);
            g.DrawImage(_icon, 14 * k, 16 * k, 40 * k, 40 * k);
            int x = (int)(66 * k), w = Width - x - (int)(16 * k), y = (int)(14 * k);
            using (var b = Tone.Font(14 * k, true)) using (var s = Tone.Font(12.5f * k)) using (var t = Tone.Font(13 * k))
            {
                var room = w - (int)(18 * k); // 닫기 단추 자리
                var tw = Math.Min(room, TextRenderer.MeasureText(g, _title, b, Size.Empty, TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix).Width + 1);
                g.Text(_title, b, Tone.T1, new Rectangle(x, y, tw, (int)(20 * k)));
                if (_sub.Length > 0 && room - tw > 40 * k) g.Text(_sub, s, Tone.T3, new Rectangle(x + tw + (int)(6 * k), y, room - tw - (int)(6 * k), (int)(20 * k)));
                TextRenderer.DrawText(g, _body, t, new Rectangle(x, y + (int)(23 * k), w, (int)(40 * k)), Tone.T2, BodyFlags | TextFormatFlags.EndEllipsis);
            }
            if (_over)
            {
                var c = Cross();
                if (_overX) g.FillRound(Tone.Fill, c, 7 * k);
                Glyph.Draw(g, Glyph.Close, Tone.T3, new RectangleF(c.X + 5 * k, c.Y + 5 * k, c.Width - 10 * k, c.Height - 10 * k));
            }
        }
    }

    /// <summary>작업 표시줄 뱃지(아이콘 위 빨간 숫자)</summary>
    static class Taskbar
    {
        [ComImport, Guid("ea1afb91-9e28-4b86-90e9-9e9f8a5eefaf"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface ITaskbarList3
        {
            void HrInit(); void AddTab(IntPtr h); void DeleteTab(IntPtr h); void ActivateTab(IntPtr h); void SetActiveAlt(IntPtr h);
            void MarkFullscreenWindow(IntPtr h, [MarshalAs(UnmanagedType.Bool)] bool full);
            void SetProgressValue(IntPtr h, ulong done, ulong total); void SetProgressState(IntPtr h, int state);
            void RegisterTab(IntPtr tab, IntPtr h); void UnregisterTab(IntPtr tab); void SetTabOrder(IntPtr tab, IntPtr before); void SetTabActive(IntPtr tab, IntPtr h, uint r);
            void ThumbBarAddButtons(IntPtr h, uint n, IntPtr b); void ThumbBarUpdateButtons(IntPtr h, uint n, IntPtr b); void ThumbBarSetImageList(IntPtr h, IntPtr l);
            void SetOverlayIcon(IntPtr h, IntPtr icon, [MarshalAs(UnmanagedType.LPWStr)] string about);
        }
        [ComImport, Guid("56fdf344-fd6d-11d0-958a-006097c9a090"), ClassInterface(ClassInterfaceType.None)]
        class TaskbarList { }

        static ITaskbarList3 _list;
        public static void Overlay(IntPtr h, int n)
        {
            try
            {
                if (_list == null) { _list = (ITaskbarList3)new TaskbarList(); _list.HrInit(); }
                if (n <= 0) { _list.SetOverlayIcon(h, IntPtr.Zero, null); return; }
                using (var i = Badge.Overlay(n)) _list.SetOverlayIcon(h, i.Handle, "안 읽은 글 " + n + "개");
            }
            catch (Exception e) { Debugging.Log("작업 표시줄 뱃지를 못 바꿈 " + e.Message); }
        }
    }
}
