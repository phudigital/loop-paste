// Loop Paste cho Windows — khởi động, móc phím Ctrl+V, cập nhật qua GitHub Releases.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Runtime.Serialization;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace LoopPaste
{
    static class Program
    {
        [STAThread]
        static int Main(string[] args)
        {
            // Bước cài bản cập nhật: LoopPaste.new.exe --apply-update "<đích>" <pid cũ>
            if (args.Length >= 3 && args[0] == "--apply-update")
                return Updater.ApplyUpdate(args[1], args[2]);

            bool created;
            using (var mutex = new Mutex(true, "LoopPaste.SingleInstance.vn.pdl", out created))
            {
                if (!created)
                {
                    // Đã có một Loop Paste đang chạy: báo nó hiện cửa sổ.
                    NativeMethods.PostMessage((IntPtr)0xffff, NativeMethods.WM_SHOWME, IntPtr.Zero, IntPtr.Zero);
                    return 0;
                }
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2 cho GitHub
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Updater.CleanupLeftovers();
                Application.Run(new MainForm(args.Contains("--updated")));
                GC.KeepAlive(mutex);
            }
            return 0;
        }
    }

    static class NativeMethods
    {
        public static readonly int WM_SHOWME = RegisterWindowMessage("LoopPaste.vn.pdl.ShowMe");
        [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, int msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int RegisterWindowMessage(string s);
    }

    /// <summary>Theo dõi Ctrl+V toàn hệ thống bằng low-level keyboard hook (chỉ nghe, không chặn phím).</summary>
    sealed class KeyboardHook : IDisposable
    {
        const int WH_KEYBOARD_LL = 13, WM_KEYDOWN = 0x100, WM_KEYUP = 0x101, WM_SYSKEYDOWN = 0x104, WM_SYSKEYUP = 0x105;
        const int VK_V = 0x56, VK_CONTROL = 0x11, VK_MENU = 0x12, VK_LWIN = 0x5B, VK_RWIN = 0x5C;

        delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll", SetLastError = true)] static extern IntPtr SetWindowsHookEx(int id, HookProc fn, IntPtr hMod, uint threadId);
        [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(IntPtr h);
        [DllImport("user32.dll")] static extern IntPtr CallNextHookEx(IntPtr h, int nCode, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] static extern short GetAsyncKeyState(int vk);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string name);

        readonly HookProc proc;   // giữ tham chiếu để GC không thu hồi
        IntPtr hook;
        bool vDown;
        public event Action Paste;

        public KeyboardHook()
        {
            proc = Callback;
            hook = SetWindowsHookEx(WH_KEYBOARD_LL, proc, GetModuleHandle(null), 0);
        }

        public bool IsRunning { get { return hook != IntPtr.Zero; } }

        static bool Down(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }

        IntPtr Callback(int nCode, IntPtr wParam, IntPtr lParam)
        {
            if (nCode >= 0)
            {
                int msg = wParam.ToInt32();
                int vk = Marshal.ReadInt32(lParam);
                if (vk == VK_V)
                {
                    if (msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN)
                    {
                        // Bỏ qua phím lặp khi giữ V; cần Ctrl, không có Alt/Win.
                        if (!vDown && Down(VK_CONTROL) && !Down(VK_MENU) && !Down(VK_LWIN) && !Down(VK_RWIN))
                        {
                            var h = Paste; if (h != null) h();
                        }
                        vDown = true;
                    }
                    else if (msg == WM_KEYUP || msg == WM_SYSKEYUP) vDown = false;
                }
            }
            return CallNextHookEx(hook, nCode, wParam, lParam);
        }

        public void Dispose()
        {
            if (hook != IntPtr.Zero) { UnhookWindowsHookEx(hook); hook = IntPtr.Zero; }
        }
    }

#pragma warning disable CS0649 // các trường do DataContractJsonSerializer gán
    [DataContract]
    class GhAsset
    {
        [DataMember(Name = "name")] public string Name;
        [DataMember(Name = "browser_download_url")] public string Url;
    }

    [DataContract]
    class GhRelease
    {
        [DataMember(Name = "tag_name")] public string Tag;
        [DataMember(Name = "html_url")] public string HtmlUrl;
        [DataMember(Name = "body")] public string Body;
        [DataMember(Name = "assets")] public GhAsset[] Assets;
    }
#pragma warning restore CS0649

    /// <summary>
    /// Cập nhật qua GitHub Releases: release có tag dạng v1.2 và file đính kèm tên kết thúc bằng "-Windows.exe".
    /// </summary>
    static class Updater
    {
        public static string CurrentVersion { get { return BuildInfo.Version; } }
        public static string Repo { get { return BuildInfo.Repo; } }
        public static string ReleasesPage { get { return "https://github.com/" + Repo + "/releases"; } }

        public class Result
        {
            public string Version, Notes, Page, AssetUrl, Error;
            public bool IsNewer;
        }

        static WebClient Client()
        {
            var wc = new WebClient();
            wc.Headers[HttpRequestHeader.UserAgent] = "LoopPaste/" + CurrentVersion;
            wc.Headers[HttpRequestHeader.Accept] = "application/vnd.github+json";
            wc.Encoding = System.Text.Encoding.UTF8;
            return wc;
        }

        public static async Task<Result> CheckAsync()
        {
            var r = new Result();
            try
            {
                string json;
                using (var wc = Client())
                    json = await wc.DownloadStringTaskAsync("https://api.github.com/repos/" + Repo + "/releases/latest");
                var rel = Util.ParseJson<GhRelease>(json);
                if (rel == null || string.IsNullOrEmpty(rel.Tag)) { r.Error = "Phản hồi từ GitHub không hợp lệ."; return r; }
                r.Version = rel.Tag.Trim().TrimStart('v', 'V');
                r.Notes = rel.Body;
                r.Page = rel.HtmlUrl;
                var asset = (rel.Assets ?? new GhAsset[0]).FirstOrDefault(a =>
                    a.Name != null && a.Name.EndsWith("-Windows.exe", StringComparison.OrdinalIgnoreCase));
                r.AssetUrl = asset != null ? asset.Url : null;
                r.IsNewer = Compare(r.Version, CurrentVersion) > 0;
            }
            catch (WebException ex)
            {
                var resp = ex.Response as HttpWebResponse;
                r.Error = resp != null && resp.StatusCode == HttpStatusCode.NotFound
                    ? "Repo " + Repo + " chưa có bản phát hành nào (hoặc là repo riêng tư)."
                    : "Không kiểm tra được cập nhật: " + ex.Message;
            }
            catch (Exception ex) { r.Error = "Không kiểm tra được cập nhật: " + ex.Message; }
            return r;
        }

        public static int Compare(string a, string b)
        {
            Func<string, int[]> parts = s => (s ?? "").Split('.').Select(p =>
            {
                int n; var digits = new string(p.Where(char.IsDigit).ToArray());
                return int.TryParse(digits, out n) ? n : 0;
            }).ToArray();
            var pa = parts(a); var pb = parts(b);
            for (int i = 0; i < Math.Max(pa.Length, pb.Length); i++)
            {
                int x = i < pa.Length ? pa[i] : 0, y = i < pb.Length ? pb[i] : 0;
                if (x != y) return x < y ? -1 : 1;
            }
            return 0;
        }

        static string ExePath { get { return Application.ExecutablePath; } }
        static string NewExePath { get { return Path.Combine(Path.GetDirectoryName(ExePath), "LoopPaste.new.exe"); } }

        /// <summary>Tải bản mới cạnh file exe hiện tại rồi chạy nó ở chế độ --apply-update. Trả về lỗi (null nếu ổn).</summary>
        public static async Task<string> DownloadAndLaunchAsync(string assetUrl)
        {
            if (string.IsNullOrEmpty(assetUrl)) return "Bản phát hành không có file …-Windows.exe. Mở trang GitHub để tải tay.";
            string target = NewExePath;
            try { File.WriteAllText(target, ""); }
            catch
            {
                return "Không có quyền ghi vào thư mục " + Path.GetDirectoryName(ExePath) +
                       ". Hãy đặt LoopPaste.exe ở thư mục khác (vd. Desktop, Documents) hoặc tải tay.";
            }
            try
            {
                using (var wc = Client())
                    await wc.DownloadFileTaskAsync(new Uri(assetUrl), target);
            }
            catch (Exception ex)
            {
                TryDelete(target);
                return "Tải bản cập nhật thất bại: " + ex.Message;
            }
            if (new FileInfo(target).Length < 10000) { TryDelete(target); return "File tải về không hợp lệ."; }
            try
            {
                Process.Start(new ProcessStartInfo(target,
                    "--apply-update \"" + ExePath + "\" " + Process.GetCurrentProcess().Id) { UseShellExecute = false });
            }
            catch (Exception ex) { return "Không chạy được bản cập nhật: " + ex.Message; }
            return null;
        }

        /// <summary>Chạy trong LoopPaste.new.exe: chờ bản cũ thoát, chép đè, mở lại.</summary>
        public static int ApplyUpdate(string target, string pidText)
        {
            int pid;
            if (int.TryParse(pidText, out pid))
            {
                try { Process.GetProcessById(pid).WaitForExit(30000); } catch { }
            }
            string self = Application.ExecutablePath;
            for (int i = 0; i < 50; i++)
            {
                try { File.Copy(self, target, true); break; }
                catch { Thread.Sleep(200); }
            }
            try { Process.Start(new ProcessStartInfo(target, "--updated") { UseShellExecute = false }); } catch { }
            return 0;
        }

        /// <summary>Xoá LoopPaste.new.exe còn sót sau khi cập nhật.</summary>
        public static void CleanupLeftovers()
        {
            string p = NewExePath;
            if (!File.Exists(p) || string.Equals(p, ExePath, StringComparison.OrdinalIgnoreCase)) return;
            ThreadPool.QueueUserWorkItem(_ =>
            {
                for (int i = 0; i < 25 && File.Exists(p); i++) { TryDelete(p); Thread.Sleep(400); }
            });
        }

        static void TryDelete(string p) { try { File.Delete(p); } catch { } }
    }
}
