using System;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace FreetifulDesk
{
    static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            Debugging.Read(args);
            if (Array.IndexOf(args, "--quit") >= 0) { SingleInstance.CallQuit(); return; } // 설치·삭제 프로그램이 부른다
            var after = Array.IndexOf(args, "--after");
            if (after >= 0 && after + 1 < args.Length && int.TryParse(args[after + 1], out var pid)) WaitFor(pid); // 스스로 다시 켤 때 — 앞의 것이 다 꺼진 다음에
            // 하나만 실행 — 이미 켜져 있으면 그 창을 앞으로 부르고 나는 끝낸다
            using (var mutex = new Mutex(true, SingleInstance.Name, out var first))
            {
                if (!first) { SingleInstance.CallFirst(); return; }
                Native.SetCurrentProcessExplicitAppUserModelID("Freetiful.Desk" + App.Flavor);
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += (s, e) => Debugging.Log("오류 " + e.Exception);
                AppDomain.CurrentDomain.UnhandledException += (s, e) => Debugging.Log("큰 오류 " + e.ExceptionObject);
                using (var desk = new Desk(Array.IndexOf(args, "--autostart") >= 0)) Application.Run(desk);
                GC.KeepAlive(mutex);
            }
        }

        static void WaitFor(int pid)
        {
            try { using (var p = System.Diagnostics.Process.GetProcessById(pid)) p.WaitForExit(15000); } catch (Exception) { /* 이미 꺼졌다 */ }
        }
    }

    /// <summary>두 번째로 켜진 것이 첫 번째에게 보내는 신호 — '창을 보여 줘' · (설치 프로그램이) '꺼 줘'</summary>
    static class SingleInstance
    {
        public static readonly string Name = "FreetifulDesk" + App.Flavor;
        static readonly string ShowName = Name + ".Show", QuitName = Name + ".Quit";
        static readonly System.Collections.Generic.List<object> Kept = new System.Collections.Generic.List<object>();

        public static void Listen(SynchronizationContext ui, Action show, Action quit)
        {
            On(ShowName, ui, show);
            On(QuitName, ui, quit);
        }
        static void On(string name, SynchronizationContext ui, Action run)
        {
            var signal = new EventWaitHandle(false, EventResetMode.AutoReset, name);
            Kept.Add(signal);
            Kept.Add(ThreadPool.RegisterWaitForSingleObject(signal, (s, timeout) => ui.Post(_ => run(), null), null, Timeout.Infinite, false));
        }
        static bool Call(string name)
        {
            try { using (var e = EventWaitHandle.OpenExisting(name)) e.Set(); return true; } catch (WaitHandleCannotBeOpenedException) { return false; }
        }

        public static void CallFirst() { Native.AllowSetForegroundWindow(-1); Call(ShowName); }

        /// <summary>켜져 있는 것을 끄고, 다 꺼질 때까지 기다린다(길어야 10초)</summary>
        public static void CallQuit()
        {
            if (!Call(QuitName)) return;
            for (var i = 0; i < 100; i++)
            {
                if (!Mutex.TryOpenExisting(Name, out var m)) return;
                m.Dispose();
                Thread.Sleep(100);
            }
        }
    }

    static class App
    {
        public const string Name = "프리티풀 어드민";
        public static readonly string Version = typeof(App).Assembly.GetName().Version.ToString(3);
#if DEBUG
        /// <summary>개발용은 설치된 것과 따로 돈다(설정·로그인·하나만 실행 모두 별개)</summary>
        public const string Flavor = ".Dev";
#else
        public const string Flavor = "";
#endif
        public static System.Drawing.Icon Icon(int size)
        {
            using (var s = typeof(App).Assembly.GetManifestResourceStream("app.ico")) return new System.Drawing.Icon(s, size, size);
        }
    }

    static class Native
    {
        [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern uint RegisterWindowMessage(string s);
        [DllImport("user32.dll")] public static extern bool FlashWindowEx(ref FLASHWINFO f);
        [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] public static extern void SetCurrentProcessExplicitAppUserModelID(string id);
        [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)] public static extern string SHGetKnownFolderPath([MarshalAs(UnmanagedType.LPStruct)] Guid id, uint flags, IntPtr token);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
        [DllImport("winmm.dll", CharSet = CharSet.Unicode)] public static extern bool PlaySound(string name, IntPtr mod, uint flags);

        [StructLayout(LayoutKind.Sequential)]
        public struct FLASHWINFO { public uint cbSize; public IntPtr hwnd; public uint dwFlags; public uint uCount; public uint dwTimeout; }

        public static void Flash(IntPtr h)
        {
            var f = new FLASHWINFO { cbSize = (uint)Marshal.SizeOf(typeof(FLASHWINFO)), hwnd = h, dwFlags = 2 | 12, uCount = 3 }; // 작업 표시줄만 · 앞에 올 때까지
            FlashWindowEx(ref f);
        }

        /// <summary>윈도 11 — 제목줄 색을 왼쪽 메뉴와 맞추고 모서리를 둥글게(윈도 10 은 조용히 지나간다)</summary>
        public static void Dress(IntPtr h, System.Drawing.Color caption, bool round = false)
        {
            var c = caption.R | caption.G << 8 | caption.B << 16;
            DwmSetWindowAttribute(h, 35, ref c, 4);
            if (round) { var v = 2; DwmSetWindowAttribute(h, 33, ref v, 4); }
        }
    }
}
