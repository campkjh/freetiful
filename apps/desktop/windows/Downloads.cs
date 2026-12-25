using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;

namespace FreetifulDesk
{
    /// <summary>파일을 받으면 창 아래에 뜨는 줄 — 이름 · 받는 중 % · [열기] [폴더 보기]. 다 받고 9초 뒤 사라진다(마우스를 올리면 기다린다)</summary>
    sealed class DownloadBar : Panel
    {
        sealed class Row : Control
        {
            public readonly string Path;
            public bool Done, Failed;
            public int Percent = -1;
            readonly PillButton _open = new PillButton { Small = true, Text = "열기", Visible = false }, _folder = new PillButton { Small = true, Primary = false, Text = "폴더 보기", Visible = false };
            readonly Timer _life = new Timer { Interval = 9000 };
            public event Action<Row> Gone;
            bool _overX;

            public Row(string path)
            {
                Path = path;
                SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
                BackColor = Color.White;
                _open.Click += (s, e) => { Run(new ProcessStartInfo(Path) { UseShellExecute = true }); Gone?.Invoke(this); };
                _folder.Click += (s, e) => { Run(new ProcessStartInfo("explorer.exe", "/select,\"" + Path + "\"") { UseShellExecute = false }); Gone?.Invoke(this); };
                Controls.Add(_open);
                Controls.Add(_folder);
                _life.Tick += (s, e) => { if (!ClientRectangle.Contains(PointToClient(MousePosition))) Gone?.Invoke(this); };
            }
            static void Run(ProcessStartInfo i) { try { using (Process.Start(i)) { } } catch (Exception e) { Debugging.Log("파일을 못 엶 " + e.Message); } }
            protected override void Dispose(bool d) { if (d) _life.Dispose(); base.Dispose(d); }

            public void End(bool ok)
            {
                Done = ok;
                Failed = !ok;
                _open.Visible = _folder.Visible = ok;
                _life.Start();
                PerformLayout();
                Invalidate();
            }
            Rectangle Cross() { var k = this.Scale(); return new Rectangle(Width - (int)(36 * k), (Height - (int)(24 * k)) / 2, (int)(24 * k), (int)(24 * k)); }
            protected override void OnLayout(LayoutEventArgs e)
            {
                var k = this.Scale();
                int h = (int)(30 * k), y = (Height - h) / 2, x = Cross().Left - (int)(8 * k);
                foreach (var b in new[] { _folder, _open }) { var w = b.WidthFor(); x -= w; b.SetBounds(x, y, w, h); x -= (int)(6 * k); }
                base.OnLayout(e);
            }
            protected override void OnMouseMove(MouseEventArgs e) { var o = Cross().Contains(e.Location); if (o != _overX) { _overX = o; Invalidate(); } base.OnMouseMove(e); }
            protected override void OnMouseLeave(EventArgs e) { _overX = false; Invalidate(); base.OnMouseLeave(e); }
            protected override void OnMouseClick(MouseEventArgs e) { if ((Done || Failed) && Cross().Contains(e.Location)) Gone?.Invoke(this); base.OnMouseClick(e); }
            protected override void OnPaint(PaintEventArgs e)
            {
                var k = this.Scale();
                var g = e.Graphics;
                g.Smooth();
                using (var p = new Pen(Tone.Line)) g.DrawLine(p, 0, 0, Width, 0);
                Glyph.Draw(g, Glyph.Update, Failed ? Tone.Red : Tone.Blue, new RectangleF(16 * k, (Height - 22 * k) / 2, 22 * k, 22 * k));
                var x = (int)(48 * k);
                var right = Done ? _open.Left - (int)(10 * k) : Cross().Left;
                using (var b = Tone.Font(13.5f * k, true)) g.Text(System.IO.Path.GetFileName(Path), b, Tone.T1, new Rectangle(x, Height / 2 - (int)(19 * k), Math.Max(10, right - x), (int)(19 * k)));
                var t = Done ? "다운로드 폴더에 받았어요" : Failed ? "받지 못했어요 — 다시 눌러 주세요" : Percent >= 0 ? Percent + "% 받는 중" : "받는 중이에요";
                using (var f = Tone.Font(12 * k)) g.Text(t, f, Tone.T3, new Rectangle(x, Height / 2 + (int)(1 * k), Math.Max(10, right - x), (int)(17 * k)));
                if (Done || Failed)
                {
                    var c = Cross();
                    if (_overX) g.FillRound(Tone.Fill, c, 7 * k);
                    Glyph.Draw(g, Glyph.Close, Tone.T3, new RectangleF(c.X + 6 * k, c.Y + 6 * k, c.Width - 12 * k, c.Height - 12 * k));
                }
            }
        }

        public DownloadBar() { BackColor = Color.White; Height = 0; Visible = false; }

        public void Track(CoreWebView2DownloadOperation op, string path)
        {
            var row = new Row(path);
            foreach (var old in Controls.OfType<Row>().Where(r => r.Done || r.Failed).ToList()) if (Controls.Count >= 3) Remove(old);
            row.Gone += Remove;
            Controls.Add(row);
            Fit();
            op.BytesReceivedChanged += (s, e) =>
            {
                var all = op.TotalBytesToReceive;
                var p = all.HasValue && all.Value > 0 ? (int)Math.Min(100, op.BytesReceived * 100 / (long)all.Value) : -1;
                if (p != row.Percent && !row.IsDisposed) { row.Percent = p; row.Invalidate(); }
            };
            op.StateChanged += (s, e) =>
            {
                if (row.IsDisposed || op.State == CoreWebView2DownloadState.InProgress) return;
                Debugging.Log("파일 " + op.State + (op.State == CoreWebView2DownloadState.Interrupted ? " " + op.InterruptReason : "") + " " + path);
                row.End(op.State == CoreWebView2DownloadState.Completed);
            };
        }
        void Remove(Row r) { Controls.Remove(r); r.Dispose(); Fit(); }
        void Fit()
        {
            var h = (int)(56 * this.Scale());
            var rows = Controls.OfType<Row>().ToList();
            Height = h * rows.Count;
            Visible = rows.Count > 0;
            for (var i = 0; i < rows.Count; i++) rows[i].SetBounds(0, h * i, ClientSize.Width, h);
        }
        protected override void OnSizeChanged(EventArgs e)
        {
            base.OnSizeChanged(e);
            foreach (var r in Controls.OfType<Row>()) r.Width = ClientSize.Width;
        }
    }
}
