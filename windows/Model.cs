// Loop Paste cho Windows — dữ liệu + logic (tương đương Sources/Model.swift của bản macOS).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Windows.Forms;

namespace LoopPaste
{
    [DataContract]
    public class Item
    {
        [DataMember(Name = "id")] public Guid Id = Guid.NewGuid();
        [DataMember(Name = "text")] public string Text = "";
        /// <summary>Tổng số lần dán.</summary>
        [DataMember(Name = "count")] public int Count;
        /// <summary>Số lần dán trong lần bật hiện tại / gần nhất.</summary>
        [DataMember(Name = "sessionCount")] public int SessionCount;

        public Item() { }
        public Item(string text) { Text = text; }
    }

    [DataContract]
    public class Session
    {
        [DataMember(Name = "id")] public Guid Id = Guid.NewGuid();
        [DataMember(Name = "start")] public string StartIso;
        [DataMember(Name = "end")] public string EndIso;
        [DataMember(Name = "pastes")] public int Pastes;
        [DataMember(Name = "loops")] public int Loops;   // số vòng đi hết danh sách trong lần bật này

        public DateTime Start { get { return Util.ParseIso(StartIso) ?? DateTime.Now; } }
        public DateTime? End { get { return Util.ParseIso(EndIso); } }
    }

    [DataContract]
    public class Scenario
    {
        [DataMember(Name = "id")] public Guid Id = Guid.NewGuid();
        [DataMember(Name = "name")] public string Name = "Kịch bản";
        [DataMember(Name = "items")] public List<Item> Items = new List<Item>();
        [DataMember(Name = "currentID")] public Guid? CurrentId;
        [DataMember(Name = "wrap")] public bool Wrap = true;
        [DataMember(Name = "shuffleEachLoop")] public bool ShuffleEachLoop;   // RANDOM: hết mỗi vòng tự trộn lại
        [DataMember(Name = "sessions")] public List<Session> Sessions = new List<Session>();

        public int TotalPastes { get { return Items.Sum(i => i.Count); } }
        public int SessionPastes { get { return Items.Sum(i => i.SessionCount); } }
        public int CurrentIndex { get { return Items.FindIndex(i => i.Id == CurrentId); } }

        [OnDeserialized]
        void Fix(StreamingContext c)
        {
            if (Items == null) Items = new List<Item>();
            if (Sessions == null) Sessions = new List<Session>();
            if (string.IsNullOrWhiteSpace(Name)) Name = "Kịch bản";
        }
    }

    [DataContract]
    public class Settings
    {
        [DataMember(Name = "order")] public List<Guid> Order = new List<Guid>();
        [DataMember(Name = "activeID")] public Guid? ActiveId;
        [DataMember(Name = "sound")] public bool Sound;
        [DataMember(Name = "autoCheckUpdates")] public bool AutoCheckUpdates = true;
        [DataMember(Name = "lastUpdateCheck")] public string LastUpdateCheck;
        [DataMember(Name = "autoInstallUpdates")] public bool? AutoInstallUpdates;   // thêm ở 2.0.1 (thiếu = bật)
        // Thêm ở 2.1.0 (thiếu = mặc định)
        [DataMember(Name = "alertPastesOn")] public bool? AlertPastesOn;
        [DataMember(Name = "alertPastesEvery")] public int? AlertPastesEvery;
        [DataMember(Name = "alertLoopsOn")] public bool? AlertLoopsOn;
        [DataMember(Name = "alertLoopsEvery")] public int? AlertLoopsEvery;
        [DataMember(Name = "alertLoopsStop")] public bool? AlertLoopsStop;
        [DataMember(Name = "alertSound")] public bool? AlertSound;
        [DataMember(Name = "publishDelay")] public double? PublishDelay;   // giây
        // Thêm ở 2.3.0
        [DataMember(Name = "autoBackup")] public bool? AutoBackup;
        [DataMember(Name = "lastAutoBackup")] public string LastAutoBackup;
    }

    /// <summary>File sao lưu toàn bộ (mọi kịch bản + cài đặt). Cùng định dạng với bản macOS.</summary>
    [DataContract]
    public class Backup
    {
        [DataMember(Name = "app")] public string App = "LoopPaste";
        [DataMember(Name = "format")] public int Format = 1;
        [DataMember(Name = "created")] public string Created;
        [DataMember(Name = "appVersion")] public string AppVersion;
        [DataMember(Name = "platform")] public string Platform;
        [DataMember(Name = "settings")] public Settings Settings;
        [DataMember(Name = "scenarios")] public List<Scenario> Scenarios;
    }

    public static class Util
    {
        public static string Iso(DateTime d) { return d.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture); }

        public static DateTime? ParseIso(string s)
        {
            DateTime d;
            if (!string.IsNullOrEmpty(s) && DateTime.TryParse(s, CultureInfo.InvariantCulture,
                    DateTimeStyles.AdjustToUniversal | DateTimeStyles.AssumeUniversal, out d))
                return d.ToLocalTime();
            return null;
        }

        public static T ReadJson<T>(string path) where T : class
        {
            try
            {
                using (var fs = File.OpenRead(path))
                    return new DataContractJsonSerializer(typeof(T)).ReadObject(fs) as T;
            }
            catch { return null; }
        }

        public static T ParseJson<T>(string json) where T : class
        {
            try
            {
                using (var ms = new MemoryStream(Encoding.UTF8.GetBytes(json)))
                    return new DataContractJsonSerializer(typeof(T)).ReadObject(ms) as T;
            }
            catch { return null; }
        }

        public static void WriteJson<T>(string path, T obj)
        {
            try
            {
                var tmp = path + ".tmp";
                using (var fs = File.Create(tmp))
                    new DataContractJsonSerializer(typeof(T)).WriteObject(fs, obj);
                if (File.Exists(path)) File.Replace(tmp, path, null);
                else File.Move(tmp, path);
            }
            catch { }
        }

        public static IEnumerable<string> SplitLines(string raw)
        {
            return (raw ?? "").Replace("\r\n", "\n").Replace('\r', '\n').Split('\n')
                .Select(l => l.Trim()).Where(l => l.Length > 0);
        }

        [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

        public static bool OurAppIsForeground()
        {
            uint pid;
            GetWindowThreadProcessId(GetForegroundWindow(), out pid);
            return pid == (uint)System.Diagnostics.Process.GetCurrentProcess().Id;
        }

        public static string GetClipboardText()
        {
            for (int i = 0; i < 10; i++)
            {
                try { return Clipboard.ContainsText() ? Clipboard.GetText() : null; }
                catch (ExternalException) { System.Threading.Thread.Sleep(25); }
            }
            return null;
        }

        public static bool SetClipboardText(string text)
        {
            try { Clipboard.SetDataObject(new DataObject(DataFormats.UnicodeText, text), true, 10, 40); return true; }
            catch { return false; }
        }
    }

    /// <summary>Danh sách kịch bản, con trỏ, bật/tắt, lưu %APPDATA%\LoopPaste\settings.json + scenarios\&lt;id&gt;.json.</summary>
    public class Store
    {
        public List<Scenario> Scenarios = new List<Scenario>();
        public Guid? ActiveId;
        public bool Sound;
        public bool AutoCheckUpdates = true;
        public DateTime? LastUpdateCheck;
        public bool AutoInstallUpdates = true;

        // Cảnh báo (tính theo lần bật hiện tại)
        public bool AlertPastesOn;
        public int AlertPastesEvery = 50;
        public bool AlertLoopsOn;
        public int AlertLoopsEvery = 1;
        public bool AlertLoopsStop;     // đạt số vòng cảnh báo thì tự tắt loop
        public bool AlertSound = true;
        public double PublishDelay = 0.25;   // giây trước khi nạp nội dung kế vào clipboard
        public bool AutoBackup = true;       // tự sao lưu mỗi ngày vào thư mục backups (giữ 14 bản)
        public DateTime? LastAutoBackup;
        public readonly string BackupDir;

        /// <summary>Cảnh báo cần hiện: (tiêu đề, dòng phụ).</summary>
        public event Action<string, string> Alert;

        public bool Enabled { get; private set; }
        public bool Finished { get; private set; }
        public bool ForeignClipboard { get; private set; }

        /// <summary>Gọi khi dữ liệu đổi (giao diện vẽ lại).</summary>
        public event Action Changed;

        const int MaxSessions = 300;
        readonly string dir, scenarioDir, settingsPath;
        readonly HashSet<Guid> dirty = new HashSet<Guid>();
        readonly Timer saveTimer = new Timer { Interval = 400 };
        readonly Timer publishTimer = new Timer { Interval = 250 };
        readonly Timer backupTimer = new Timer { Interval = 3600 * 1000 };
        bool pendingPublish;

        public Store()
        {
            dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "LoopPaste");
            scenarioDir = Path.Combine(dir, "scenarios");
            settingsPath = Path.Combine(dir, "settings.json");
            BackupDir = Path.Combine(dir, "backups");
            Directory.CreateDirectory(scenarioDir);
            saveTimer.Tick += (s, e) => SaveNow();
            publishTimer.Tick += (s, e) =>
            {
                publishTimer.Stop();
                pendingPublish = false;
                if (Enabled) PublishCurrent();
                Notify();
            };
            Load();
            AutoBackupIfDue();
            backupTimer.Tick += (s, e) => AutoBackupIfDue();
            backupTimer.Start();
        }

        // ---------- Truy vấn ----------

        public Scenario Active { get { return Scenarios.FirstOrDefault(s => s.Id == ActiveId); } }
        public List<Item> Items { get { var a = Active; return a != null ? a.Items : new List<Item>(); } }
        public int CurrentIndex { get { var a = Active; return a != null ? a.CurrentIndex : -1; } }
        public Item CurrentItem { get { int i = CurrentIndex; return i >= 0 ? Items[i] : null; } }
        public Session RunningSession { get { var a = Active; return Enabled && a != null ? a.Sessions.LastOrDefault() : null; } }

        public string StatusText
        {
            get
            {
                if (Items.Count == 0) return "Danh sách trống — hãy thêm nội dung bên dưới.";
                if (Finished) return "Đã dán hết danh sách. Bật lại để chạy từ đầu.";
                if (!Enabled) return "Đang tắt — clipboard của bạn không bị thay đổi.";
                if (ForeignClipboard) return "Clipboard đã bị đổi từ bên ngoài. Nhấp đúp vào dòng cần dán để nạp lại.";
                int i = CurrentIndex;
                if (i >= 0) return "Clipboard đang chứa nội dung #" + (i + 1) + ". Bấm Ctrl+V để dán, app tự chuyển sang nội dung kế.";
                return "";
            }
        }

        void Notify() { var h = Changed; if (h != null) h(); }
        void Touch(Scenario s) { if (s != null) dirty.Add(s.Id); ScheduleSave(); Notify(); }
        public void TouchActive() { Touch(Active); }

        // ---------- Kịch bản ----------

        public void SelectScenario(Guid id)
        {
            if (id == ActiveId || !Scenarios.Any(s => s.Id == id)) return;
            if (Enabled) SetEnabled(false);
            Finished = false; ForeignClipboard = false;
            ActiveId = id;
            ScheduleSave(); Notify();
        }

        public Guid AddScenario(string name = null)
        {
            var s = new Scenario { Name = name ?? UniqueName("Kịch bản " + (Scenarios.Count + 1)) };
            Scenarios.Add(s);
            dirty.Add(s.Id);
            SelectScenario(s.Id);
            Touch(s);
            return s.Id;
        }

        public void RenameScenario(Guid id, string name)
        {
            var s = Scenarios.FirstOrDefault(x => x.Id == id);
            if (s == null || string.IsNullOrWhiteSpace(name)) return;
            s.Name = name.Trim();
            Touch(s);
        }

        public void DuplicateScenario(Guid id)
        {
            int i = Scenarios.FindIndex(x => x.Id == id);
            if (i < 0) return;
            var src = Scenarios[i];
            var copy = new Scenario { Name = UniqueName(src.Name + " (bản sao)"), Wrap = src.Wrap };
            copy.Items = src.Items.Select(it => new Item(it.Text)).ToList();
            copy.CurrentId = copy.Items.Count > 0 ? (Guid?)copy.Items[0].Id : null;
            Scenarios.Insert(i + 1, copy);
            dirty.Add(copy.Id);
            SelectScenario(copy.Id);
            Touch(copy);
        }

        public void DeleteScenario(Guid id)
        {
            int i = Scenarios.FindIndex(x => x.Id == id);
            if (i < 0) return;
            if (id == ActiveId)
            {
                if (Enabled) SetEnabled(false);
                ActiveId = i + 1 < Scenarios.Count ? (Guid?)Scenarios[i + 1].Id : (i > 0 ? (Guid?)Scenarios[i - 1].Id : null);
            }
            Scenarios.RemoveAt(i);
            dirty.Remove(id);
            try { File.Delete(ScenarioPath(id)); } catch { }
            if (Scenarios.Count == 0) AddScenario("Kịch bản 1");
            ScheduleSave(); Notify();
        }

        public void MoveScenario(Guid id, int delta)
        {
            int i = Scenarios.FindIndex(x => x.Id == id), j = i + delta;
            if (i < 0 || j < 0 || j >= Scenarios.Count) return;
            var s = Scenarios[i]; Scenarios.RemoveAt(i); Scenarios.Insert(j, s);
            ScheduleSave(); Notify();
        }

        string UniqueName(string b)
        {
            string name = b; int n = 2;
            while (Scenarios.Any(s => s.Name == name)) name = b + " " + n++;
            return name;
        }

        // ---------- Điều khiển loop ----------

        public void SetEnabled(bool on)
        {
            var a = Active;
            if (a == null) { Enabled = false; Notify(); return; }
            if (on)
            {
                if (a.Items.Count == 0 || Enabled) return;
                if (Finished || a.CurrentIndex < 0) a.CurrentId = a.Items[0].Id;
                Finished = false;
                // Mỗi lần bật là một phiên mới: bộ đếm "lần này" về 0.
                foreach (var it in a.Items) it.SessionCount = 0;
                a.Sessions.Add(new Session { StartIso = Util.Iso(DateTime.Now) });
                if (a.Sessions.Count > MaxSessions) a.Sessions.RemoveRange(0, a.Sessions.Count - MaxSessions);
                Enabled = true;
                PublishCurrent();
            }
            else
            {
                if (!Enabled) return;
                Enabled = false;
                pendingPublish = false;
                publishTimer.Stop();
                CloseSession(a);
            }
            Touch(a);
        }

        void CloseSession(Scenario a)
        {
            var last = a.Sessions.LastOrDefault();
            if (last == null || last.EndIso != null) return;
            if (last.Pastes == 0) a.Sessions.RemoveAt(a.Sessions.Count - 1);
            else last.EndIso = Util.Iso(DateTime.Now);
        }

        public void SetCurrent(Guid id)
        {
            var a = Active; if (a == null) return;
            a.CurrentId = id;
            Finished = false;
            if (Enabled) PublishCurrent();
            Touch(a);
        }

        public void Move(int delta)
        {
            var a = Active; if (a == null || a.Items.Count == 0) return;
            int n = a.Items.Count, b = Math.Max(a.CurrentIndex, 0);
            int t = a.Wrap ? ((b + delta) % n + n) % n : Math.Min(Math.Max(b + delta, 0), n - 1);
            SetCurrent(a.Items[t].Id);
        }

        public void PublishCurrent()
        {
            var it = CurrentItem;
            if (it == null) return;
            Util.SetClipboardText(it.Text);
            ForeignClipboard = false;
        }

        /// <summary>Gọi trên luồng giao diện mỗi khi người dùng bấm Ctrl+V ở bất kỳ đâu.</summary>
        public void HandlePaste()
        {
            var a = Active;
            if (!Enabled || pendingPublish || a == null) return;
            int i = a.CurrentIndex;
            if (i < 0) return;
            if (Util.OurAppIsForeground()) return;   // đang soạn trong cửa sổ Loop Paste
            if (Util.GetClipboardText() != a.Items[i].Text)
            {
                ForeignClipboard = true;   // bạn vừa copy thứ khác: không đếm, không ghi đè
                Notify();
                return;
            }

            a.Items[i].Count++;
            a.Items[i].SessionCount++;
            var last = a.Sessions.LastOrDefault();
            if (last != null) last.Pastes++;
            if (Sound) System.Media.SystemSounds.Asterisk.Play();

            int next = i + 1;
            bool completedLoop = next >= a.Items.Count;
            if (completedLoop && last != null) last.Loops++;
            bool stop = CheckAlerts(a, last, completedLoop);

            if (next < a.Items.Count) a.CurrentId = a.Items[next].Id;
            else if (a.Wrap)
            {
                if (a.ShuffleEachLoop) Reshuffle(a.Items, a.Items[i].Id);
                a.CurrentId = a.Items[0].Id;
            }
            else
            {
                a.CurrentId = a.Items[0].Id;
                Finished = true;
                Enabled = false;
                CloseSession(a);
                Touch(a);
                return;
            }
            if (stop) { Touch(a); SetEnabled(false); return; }
            pendingPublish = true;
            publishTimer.Stop(); publishTimer.Start();
            Touch(a);
        }

        /// <summary>Báo khi đạt mốc số lần dán / số vòng của lần bật này. Trả về true nếu cần tự tắt loop.</summary>
        bool CheckAlerts(Scenario a, Session session, bool completedLoop)
        {
            if (session == null) return false;
            var lines = new List<string>();
            bool stop = false;
            if (AlertPastesOn && AlertPastesEvery > 0 && session.Pastes % AlertPastesEvery == 0)
                lines.Add("Đã dán " + session.Pastes + " lần");
            if (completedLoop && AlertLoopsOn && AlertLoopsEvery > 0 && session.Loops % AlertLoopsEvery == 0)
            {
                lines.Add("Hoàn thành " + session.Loops + " vòng danh sách");
                if (AlertLoopsStop && a.Wrap) stop = true;
            }
            if (lines.Count == 0) return false;
            RaiseAlert(string.Join(" · ", lines), a.Name + (stop ? " · đã tự tắt loop" : ""));
            return stop;
        }

        public void RaiseAlert(string title, string sub)
        {
            if (AlertSound) System.Media.SystemSounds.Exclamation.Play();
            var h = Alert; if (h != null) h(title, sub);
        }

        /// <summary>Gọi sau khi đổi cài đặt trong hộp Cài đặt.</summary>
        public void ApplySettings()
        {
            AlertPastesEvery = Math.Max(1, AlertPastesEvery);
            AlertLoopsEvery = Math.Max(1, AlertLoopsEvery);
            PublishDelay = Math.Min(2, Math.Max(0.05, PublishDelay));
            publishTimer.Interval = (int)(PublishDelay * 1000);
            ScheduleSave();
            Notify();
        }

        // ---------- Chỉnh sửa danh sách ----------

        void EnsureCurrent(Scenario a) { if (a.CurrentIndex < 0) a.CurrentId = a.Items.Count > 0 ? (Guid?)a.Items[0].Id : null; }

        public void Add(string text)
        {
            var a = Active; if (a == null) return;
            var t = (text ?? "").Trim();
            if (t.Length == 0) return;
            a.Items.Add(new Item(t));
            EnsureCurrent(a);
            Touch(a);
        }

        public void AddLines(string raw, bool replace)
        {
            var a = Active; if (a == null) return;
            var items = Util.SplitLines(raw).Select(l => new Item(l)).ToList();
            if (replace)
            {
                a.Items = items;
                a.CurrentId = items.Count > 0 ? (Guid?)items[0].Id : null;
                Finished = false;
            }
            else a.Items.AddRange(items);
            EnsureCurrent(a);
            if (Enabled) { if (a.Items.Count == 0) SetEnabled(false); else PublishCurrent(); }
            Touch(a);
        }

        public void SetText(Guid id, string text)
        {
            var a = Active; if (a == null) return;
            var it = a.Items.FirstOrDefault(x => x.Id == id);
            if (it == null || it.Text == text) return;
            it.Text = text ?? "";
            if (Enabled && a.CurrentId == id) PublishCurrent();
            Touch(a);
        }

        public void Delete(Guid id)
        {
            var a = Active; if (a == null) return;
            int idx = a.Items.FindIndex(x => x.Id == id);
            if (idx < 0) return;
            bool wasCurrent = a.CurrentId == id;
            a.Items.RemoveAt(idx);
            if (wasCurrent && a.Items.Count > 0) a.CurrentId = a.Items[Math.Min(idx, a.Items.Count - 1)].Id;
            EnsureCurrent(a);
            if (wasCurrent && Enabled) { if (a.Items.Count == 0) SetEnabled(false); else PublishCurrent(); }
            Touch(a);
        }

        public void Duplicate(Guid id)
        {
            var a = Active; if (a == null) return;
            int i = a.Items.FindIndex(x => x.Id == id);
            if (i < 0) return;
            a.Items.Insert(i + 1, new Item(a.Items[i].Text));
            Touch(a);
        }

        public void MoveItem(Guid id, int delta)
        {
            var a = Active; if (a == null) return;
            int i = a.Items.FindIndex(x => x.Id == id), j = i + delta;
            if (i < 0 || j < 0 || j >= a.Items.Count) return;
            var it = a.Items[i]; a.Items.RemoveAt(i); a.Items.Insert(j, it);
            Touch(a);
        }

        public void ResetCount(Guid id)
        {
            var a = Active; if (a == null) return;
            var it = a.Items.FirstOrDefault(x => x.Id == id);
            if (it == null) return;
            it.Count = 0; it.SessionCount = 0;
            Touch(a);
        }

        public void ResetAllCounts()
        {
            var a = Active; if (a == null) return;
            foreach (var it in a.Items) { it.Count = 0; it.SessionCount = 0; }
            var running = Enabled ? a.Sessions.LastOrDefault() : null;
            a.Sessions.Clear();
            if (running != null) { running.Pastes = 0; a.Sessions.Add(running); }
            Touch(a);
        }

        public void ClearHistory()
        {
            var a = Active; if (a == null) return;
            var running = Enabled ? a.Sessions.LastOrDefault() : null;
            a.Sessions.Clear();
            if (running != null) a.Sessions.Add(running);
            Touch(a);
        }

        public void ClearAll()
        {
            var a = Active; if (a == null) return;
            SetEnabled(false);
            a.Items.Clear(); a.CurrentId = null; Finished = false;
            Touch(a);
        }

        public void SetWrap(bool v) { var a = Active; if (a != null) { a.Wrap = v; Touch(a); } }
        public void SetShuffleEachLoop(bool v) { var a = Active; if (a != null) { a.ShuffleEachLoop = v; Touch(a); } }

        static readonly Random rng = new Random();

        /// <summary>Trộn (Fisher–Yates); nếu có avoidFirst thì tránh để nội dung vừa dán đứng đầu.</summary>
        static void Reshuffle(List<Item> items, Guid? avoidFirst)
        {
            if (items.Count < 2) return;
            for (int k = items.Count - 1; k > 0; k--)
            {
                int j = rng.Next(k + 1);
                var t = items[k]; items[k] = items[j]; items[j] = t;
            }
            if (avoidFirst.HasValue && items[0].Id == avoidFirst.Value)
            {
                int j = rng.Next(1, items.Count);
                var t = items[0]; items[0] = items[j]; items[j] = t;
            }
        }

        /// <summary>Trộn ngẫu nhiên thứ tự nội dung của kịch bản đang chọn; con trỏ về dòng đầu, bộ đếm giữ nguyên.</summary>
        public void Shuffle()
        {
            var a = Active; if (a == null || a.Items.Count < 2) return;
            Reshuffle(a.Items, null);
            a.CurrentId = a.Items[0].Id;
            Finished = false;
            if (Enabled) PublishCurrent();
            Touch(a);
        }

        /// <summary>Sao chép toàn bộ nội dung kịch bản đang chọn vào clipboard, mỗi nội dung một dòng.
        /// Đang bật loop thì tắt trước. Trả về số nội dung đã chép (-1 nếu không ghi được clipboard).</summary>
        public int CopyAllToClipboard(out bool loopStopped)
        {
            loopStopped = false;
            var items = Items;
            if (items.Count == 0) return 0;
            if (Enabled) { SetEnabled(false); loopStopped = true; }
            return Util.SetClipboardText(string.Join("\r\n", items.Select(i => i.Text))) ? items.Count : -1;
        }

        /// <summary>Nội dung file .txt: mỗi dòng một nội dung (nhập lại được), hoặc kèm bộ đếm (cách nhau bằng tab).</summary>
        public string ExportText(bool withCounts)
        {
            var sb = new StringBuilder();
            if (withCounts) sb.Append("Nội dung\tLần bật này\tTổng\r\n");
            foreach (var it in Items)
            {
                sb.Append(it.Text);
                if (withCounts) sb.Append('\t').Append(it.SessionCount).Append('\t').Append(it.Count);
                sb.Append("\r\n");
            }
            return sb.ToString();
        }
        public void SetSound(bool v) { Sound = v; ScheduleSave(); }
        public void SetAutoCheck(bool v) { AutoCheckUpdates = v; ScheduleSave(); }
        public void SetAutoInstall(bool v) { AutoInstallUpdates = v; ScheduleSave(); Notify(); }

        // ---------- Lưu / đọc ----------

        string ScenarioPath(Guid id) { return Path.Combine(scenarioDir, id.ToString().ToUpperInvariant() + ".json"); }

        void Load()
        {
            var loaded = new Dictionary<Guid, Scenario>();
            foreach (var f in Directory.GetFiles(scenarioDir, "*.json"))
            {
                var s = Util.ReadJson<Scenario>(f);
                if (s == null) continue;
                var last = s.Sessions.LastOrDefault();
                if (last != null && last.EndIso == null) last.EndIso = last.StartIso;   // app bị tắt đột ngột
                loaded[s.Id] = s;
            }
            var st = Util.ReadJson<Settings>(settingsPath) ?? new Settings();
            if (st.Order == null) st.Order = new List<Guid>();

            bool created = false;
            if (loaded.Count == 0)
            {
                var s = new Scenario { Name = "Kịch bản 1" };
                s.Items = new[] { "Nội dung mẫu số 1", "Nội dung mẫu số 2", "Nội dung mẫu số 3" }.Select(t => new Item(t)).ToList();
                loaded[s.Id] = s;
                created = true;
            }
            foreach (var id in st.Order)
            {
                Scenario s;
                if (loaded.TryGetValue(id, out s)) { Scenarios.Add(s); loaded.Remove(id); }
            }
            Scenarios.AddRange(loaded.Values.OrderBy(s => s.Name, StringComparer.CurrentCultureIgnoreCase));
            foreach (var s in Scenarios) EnsureCurrent(s);
            ActiveId = Scenarios.Any(s => s.Id == st.ActiveId) ? st.ActiveId : Scenarios[0].Id;
            Sound = st.Sound;
            AutoCheckUpdates = st.AutoCheckUpdates;
            LastUpdateCheck = Util.ParseIso(st.LastUpdateCheck);
            AutoInstallUpdates = st.AutoInstallUpdates ?? true;
            AlertPastesOn = st.AlertPastesOn ?? false;
            AlertPastesEvery = Math.Max(1, st.AlertPastesEvery ?? 50);
            AlertLoopsOn = st.AlertLoopsOn ?? false;
            AlertLoopsEvery = Math.Max(1, st.AlertLoopsEvery ?? 1);
            AlertLoopsStop = st.AlertLoopsStop ?? false;
            AlertSound = st.AlertSound ?? true;
            PublishDelay = Math.Min(2, Math.Max(0.05, st.PublishDelay ?? 0.25));
            publishTimer.Interval = (int)(PublishDelay * 1000);
            AutoBackup = st.AutoBackup ?? true;
            LastAutoBackup = Util.ParseIso(st.LastAutoBackup);
            if (created) { foreach (var s in Scenarios) dirty.Add(s.Id); SaveNow(); }
        }

        public void ScheduleSave() { saveTimer.Stop(); saveTimer.Start(); }

        public void SaveNow()
        {
            saveTimer.Stop();
            foreach (var s in Scenarios.Where(x => dirty.Contains(x.Id))) Util.WriteJson(ScenarioPath(s.Id), s);
            dirty.Clear();
            Util.WriteJson(settingsPath, CurrentSettings());
        }

        Settings CurrentSettings()
        {
            return new Settings
            {
                Order = Scenarios.Select(s => s.Id).ToList(),
                ActiveId = ActiveId,
                Sound = Sound,
                AutoCheckUpdates = AutoCheckUpdates,
                LastUpdateCheck = LastUpdateCheck.HasValue ? Util.Iso(LastUpdateCheck.Value) : null,
                AutoInstallUpdates = AutoInstallUpdates,
                AlertPastesOn = AlertPastesOn, AlertPastesEvery = AlertPastesEvery,
                AlertLoopsOn = AlertLoopsOn, AlertLoopsEvery = AlertLoopsEvery,
                AlertLoopsStop = AlertLoopsStop, AlertSound = AlertSound,
                PublishDelay = PublishDelay,
                AutoBackup = AutoBackup,
                LastAutoBackup = LastAutoBackup.HasValue ? Util.Iso(LastAutoBackup.Value) : null
            };
        }

        // ---------- Sao lưu / khôi phục toàn bộ ----------

        public static string BackupFileName(string suffix = "")
        {
            return "LoopPaste-saoluu-" + DateTime.Now.ToString("yyyy-MM-dd-HHmm", CultureInfo.InvariantCulture) + suffix + ".json";
        }

        /// <summary>Ghi toàn bộ kịch bản + cài đặt ra một file JSON (ném lỗi nếu không ghi được).</summary>
        public void WriteBackup(string path)
        {
            var st = CurrentSettings();
            st.LastUpdateCheck = null; st.LastAutoBackup = null;
            var b = new Backup { Created = Util.Iso(DateTime.Now), AppVersion = Updater.CurrentVersion, Platform = "Windows",
                Settings = st, Scenarios = Scenarios };
            // Đang bật loop: ghi lần bật hiện tại như đã kết thúc, để bản sao lưu tự nhất quán.
            var run = RunningSession;
            if (run != null) run.EndIso = Util.Iso(DateTime.Now);
            try
            {
                var tmp = path + ".tmp";
                using (var fs = File.Create(tmp))
                    new DataContractJsonSerializer(typeof(Backup)).WriteObject(fs, b);
                if (File.Exists(path)) File.Delete(path);
                File.Move(tmp, path);
            }
            finally { if (run != null) run.EndIso = null; }
        }

        /// <summary>Đọc file sao lưu; trả null và thông điệp lỗi nếu không hợp lệ.</summary>
        public static Backup ReadBackup(string path, out string error)
        {
            error = null;
            var b = Util.ReadJson<Backup>(path);
            if (b == null || b.App != "LoopPaste" || b.Scenarios == null)
            { error = "File này không phải bản sao lưu của Loop Paste (hoặc đã bị hỏng)."; return null; }
            if (b.Format > 1)
            { error = "Bản sao lưu được tạo bởi phiên bản Loop Paste mới hơn. Hãy cập nhật app rồi thử lại."; return null; }
            return b;
        }

        /// <summary>Khôi phục: replace=false thêm các kịch bản vào cuối (đổi tên nếu trùng); replace=true thay toàn bộ
        /// kịch bản và cài đặt, sau khi tự sao lưu dữ liệu hiện tại vào thư mục backups. Trả về số kịch bản.</summary>
        public int RestoreBackup(Backup b, bool replace)
        {
            if (Enabled) SetEnabled(false);
            Finished = false; ForeignClipboard = false;
            var incoming = b.Scenarios.Where(s => s != null).ToList();
            foreach (var s in incoming)
            {
                var last = s.Sessions.LastOrDefault();
                if (last != null && last.EndIso == null) last.EndIso = last.StartIso;
                EnsureCurrent(s);
            }
            if (!replace)
            {
                Guid? first = null;
                foreach (var s in incoming)
                {
                    if (Scenarios.Any(x => x.Id == s.Id)) s.Id = Guid.NewGuid();
                    s.Name = UniqueName(s.Name);
                    if (first == null) first = s.Id;
                    Scenarios.Add(s); dirty.Add(s.Id);
                }
                if (first.HasValue) ActiveId = first;
            }
            else
            {
                Directory.CreateDirectory(BackupDir);
                WriteBackup(Path.Combine(BackupDir, BackupFileName("-truoc-khi-khoi-phuc")));
                if (incoming.Count == 0) return 0;
                foreach (var old in Scenarios) { try { File.Delete(ScenarioPath(old.Id)); } catch { } }
                Scenarios = incoming;
                dirty.Clear(); foreach (var s in Scenarios) dirty.Add(s.Id);
                var st = b.Settings;
                ActiveId = st != null && Scenarios.Any(s => s.Id == st.ActiveId) ? st.ActiveId : Scenarios[0].Id;
                if (st != null)
                {
                    Sound = st.Sound;
                    AlertPastesOn = st.AlertPastesOn ?? AlertPastesOn;
                    AlertPastesEvery = Math.Max(1, st.AlertPastesEvery ?? AlertPastesEvery);
                    AlertLoopsOn = st.AlertLoopsOn ?? AlertLoopsOn;
                    AlertLoopsEvery = Math.Max(1, st.AlertLoopsEvery ?? AlertLoopsEvery);
                    AlertLoopsStop = st.AlertLoopsStop ?? AlertLoopsStop;
                    AlertSound = st.AlertSound ?? AlertSound;
                    PublishDelay = Math.Min(2, Math.Max(0.05, st.PublishDelay ?? PublishDelay));
                    ApplySettings();
                }
            }
            SaveNow(); Notify();
            return incoming.Count;
        }

        /// <summary>Các file trong thư mục sao lưu, mới nhất trước.</summary>
        public List<string> AutoBackups()
        {
            if (!Directory.Exists(BackupDir)) return new List<string>();
            return Directory.GetFiles(BackupDir, "*.json").OrderByDescending(f => Path.GetFileName(f), StringComparer.Ordinal).ToList();
        }

        /// <summary>Mỗi ngày một bản, giữ 14 bản tự động gần nhất.</summary>
        public void AutoBackupIfDue(bool force = false)
        {
            if (!force && !AutoBackup) return;
            if (!force && LastAutoBackup.HasValue && (DateTime.Now - LastAutoBackup.Value).TotalHours < 20) return;
            try
            {
                Directory.CreateDirectory(BackupDir);
                WriteBackup(Path.Combine(BackupDir, BackupFileName()));
            }
            catch { return; }
            LastAutoBackup = DateTime.Now;
            ScheduleSave();
            foreach (var old in AutoBackups().Where(f => !f.Contains("truoc-khi")).Skip(14))
                try { File.Delete(old); } catch { }
        }

        public void Shutdown()
        {
            if (Enabled) SetEnabled(false);
            SaveNow();
        }
    }
}
