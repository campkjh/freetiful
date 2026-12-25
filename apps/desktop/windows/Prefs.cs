using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

namespace FreetifulDesk
{
    /// <summary>설정(이 컴퓨터에만 · %LOCALAPPDATA%\Freetiful\Desk) — 로그인 정보는 여기 없다(웹 저장소에 그대로)</summary>
    static class Prefs
    {
        public static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Freetiful", "Desk" + App.Flavor);
        static readonly string FilePath = Path.Combine(Folder, "settings.json");
        static readonly Dictionary<string, object> D = Read();

        static Dictionary<string, object> Read()
        {
            try { return new JavaScriptSerializer().DeserializeObject(File.ReadAllText(FilePath, Encoding.UTF8)) as Dictionary<string, object> ?? new Dictionary<string, object>(); }
            catch (Exception) { return new Dictionary<string, object>(); }
        }
        static void Write()
        {
            try
            {
                Directory.CreateDirectory(Folder);
                var tmp = FilePath + ".tmp";
                File.WriteAllText(tmp, new JavaScriptSerializer().Serialize(D), new UTF8Encoding(false));
                if (File.Exists(FilePath)) File.Replace(tmp, FilePath, null); else File.Move(tmp, FilePath);
            }
            catch (Exception e) { Debugging.Log("설정을 못 적음 " + e.Message); }
        }
        static bool Flag(string k, bool def) => D.TryGetValue(k, out var v) && v is bool b ? b : def;
        static void Put(string k, object v) { D[k] = v; Write(); }
        static IEnumerable<string> List(string k) => D.TryGetValue(k, out var v) && v is object[] a ? a.OfType<string>() : Enumerable.Empty<string>();

        public static bool Notify { get => Flag("notify", true); set => Put("notify", value); }
        public static bool NotifySound { get => Flag("notifySound", true); set => Put("notifySound", value); }
        /// <summary>알림에 글 내용을 보일까(끄면 '새 메시지가 왔어요')</summary>
        public static bool NotifyBody { get => Flag("notifyBody", true); set => Put("notifyBody", value); }
        public static bool AutoCheck { get => Flag("autoCheck", true); set => Put("autoCheck", value); }
        /// <summary>'창을 닫아도 알림을 받아요' 를 한 번 알려 줬나</summary>
        public static bool ToldTray { get => Flag("toldTray", false); set => Put("toldTray", value); }

        public static double Zoom
        {
            get { try { return D.TryGetValue("zoom", out var v) ? Math.Max(0.7, Math.Min(1.6, Convert.ToDouble(v))) : 1; } catch (Exception) { return 1; } }
            set => Put("zoom", Math.Round(value, 1));
        }

        // 다시 켜면 그대로
        public static Section Section { get => Sections.TryParse(D.Str("section"), out var s) ? s : Section.Talk; set => Put("section", value.Key()); }
        public static List<string> OpenRooms { get => List("openRooms").Select(Bridge.Room).Where(x => x != null).Take(12).ToList(); set => Put("openRooms", value.Take(12).ToArray()); }
        public static List<string> PinnedRooms { get => List("pinnedRooms").Select(Bridge.Room).Where(x => x != null).Take(60).ToList(); set => Put("pinnedRooms", value.Take(60).ToArray()); }

        public static bool Has(string key) => D.ContainsKey("at:" + key);
        /// <summary>창 자리 — 모니터를 뗐으면(화면 밖이면) 처음 자리로</summary>
        public static void Restore(Form f, string key, Size size)
        {
            var k = f.DeviceDpi / 96f;
            var area = Screen.PrimaryScreen.WorkingArea;
            var w = Math.Min((int)(size.Width * k), area.Width);
            var h = Math.Min((int)(size.Height * k), area.Height);
            f.StartPosition = FormStartPosition.Manual;
            f.Bounds = new Rectangle(area.X + (area.Width - w) / 2, area.Y + (area.Height - h) / 2, w, h);
            if (key == null || !(D.TryGetValue("at:" + key, out var v) && v is object[] a) || a.Length != 5) return;
            try
            {
                var r = new Rectangle(Convert.ToInt32(a[0]), Convert.ToInt32(a[1]), Convert.ToInt32(a[2]), Convert.ToInt32(a[3]));
                if (r.Width < 200 || r.Height < 200) return;
                var head = new Rectangle(r.X + 20, r.Y, Math.Max(40, r.Width - 40), 30);
                if (!Screen.AllScreens.Any(s => s.WorkingArea.IntersectsWith(head))) return;
                f.Bounds = r;
                if (Convert.ToInt32(a[4]) == 1) f.WindowState = FormWindowState.Maximized;
            }
            catch (Exception) { }
        }
        public static void Remember(Form f, string key)
        {
            var r = f.WindowState == FormWindowState.Normal ? f.Bounds : f.RestoreBounds;
            if (r.Width < 200 || r.Height < 200) return;
            // 방 자리는 최근 60개만
            var rooms = D.Keys.Where(x => x.StartsWith("at:room-")).ToList();
            if (rooms.Count > 60) foreach (var x in rooms.Take(rooms.Count - 60)) D.Remove(x);
            Put("at:" + key, new object[] { r.X, r.Y, r.Width, r.Height, f.WindowState == FormWindowState.Maximized ? 1 : 0 });
        }

        // 컴퓨터를 켤 때 자동 시작 — 처음엔 꺼 둔다(설정에서 켠다)
        const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        static readonly string RunName = "FreetifulDesk" + App.Flavor;
        public static bool AutoStart
        {
            get { try { using (var k = Registry.CurrentUser.OpenSubKey(RunKey)) return k?.GetValue(RunName) is string s && s.IndexOf(Application.ExecutablePath, StringComparison.OrdinalIgnoreCase) >= 0; } catch (Exception) { return false; } }
            set
            {
                using (var k = Registry.CurrentUser.CreateSubKey(RunKey))
                    if (value) k.SetValue(RunName, "\"" + Application.ExecutablePath + "\" --autostart"); else k.DeleteValue(RunName, false);
            }
        }
    }
}
