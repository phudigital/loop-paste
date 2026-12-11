// Loop Paste cho Windows — giao diện (WinForms, .NET Framework 4.5, chạy trên Windows 8 trở lên).
using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Windows.Forms;

namespace LoopPaste
{
    public class MainForm : Form
    {
        readonly Store store = new Store();
        readonly KeyboardHook hook;
        readonly NotifyIcon tray = new NotifyIcon();
        readonly ContextMenuStrip trayMenu = new ContextMenuStrip();
        readonly Timer clock = new Timer { Interval = 1000 };
        bool exiting, refreshing, balloonShown;
        Updater.Result update;
        bool installing;
        readonly Timer updateTimer = new Timer { Interval = 3600 * 1000 };

        // Thanh bên
        readonly ListBox scenarioList = new ListBox();
        // Đầu
        readonly CheckBox toggle = new CheckBox();
        readonly Label status = new Label(), nextLabel = new Label(), sessionNum = new Label(), sessionCap = new Label();
        readonly Panel header = new Panel();
        // Banner
        readonly Panel permBanner = new Panel(), updBanner = new Panel();
        readonly Label updText = new Label();
        readonly Button updAction = new Button(), updPage = new Button();
        // Bảng
        readonly DataGridView grid = new DataGridView();
        // Chân
        readonly TextBox newText = new TextBox();
        readonly Label stats = new Label();
        readonly ContextMenuStrip optMenu = new ContextMenuStrip();
        ToolStripMenuItem miWrap, miShuffleLoop;

        static readonly Font UiFont = new Font("Segoe UI", 9.5f);
        static readonly Font BoldFont = new Font(UiFont, FontStyle.Bold);
        static readonly Font SmallFont = new Font(UiFont.FontFamily, 8f);
        static readonly Font IconFont = new Font(UiFont.FontFamily, 12f, FontStyle.Bold);
        static readonly Color Green = Color.FromArgb(22, 140, 60);
        static readonly Color OnBg = Color.FromArgb(226, 245, 231), OffBg = Color.FromArgb(242, 242, 242);
        static readonly Color CurBg = Color.FromArgb(214, 232, 252);

        public MainForm(bool justUpdated)
        {
            Text = "Loop Paste " + Updater.CurrentVersion;
            Font = UiFont;
            AutoScaleMode = AutoScaleMode.Font;
            Size = new Size(960, 620);
            MinimumSize = new Size(760, 460);
            StartPosition = FormStartPosition.CenterScreen;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            BuildLayout();
            BuildTray();

            hook = new KeyboardHook();
            hook.Paste += () => { if (IsHandleCreated) BeginInvoke((Action)store.HandlePaste); };
            permBanner.Visible = !hook.IsRunning;

            store.Changed += RefreshAll;
            store.Alert += (title, sub) => AlertPopup.ShowAlert(title, sub);
            store.Changed += TryAutoInstall;   // tắt loop → cài bản mới đang chờ
            updateTimer.Tick += (s, e) => AutoCheck();
            updateTimer.Start();
            clock.Tick += (s, e) => { if (store.Enabled) UpdateHeader(); };
            clock.Start();
            RefreshAll();

            Shown += async (s, e) =>
            {
                if (justUpdated) ShowUpdateInfo("Đã cập nhật lên bản " + Updater.CurrentVersion + ".", null, null);
                await System.Threading.Tasks.Task.Delay(3000);
                AutoCheck();
            };
        }

        // ===================== Bố cục =====================

        void BuildLayout()
        {
            // Đặt kích thước trước khi chỉnh SplitterDistance để tránh lỗi "ngoài phạm vi".
            var split = new SplitContainer { Size = new Size(940, 580), FixedPanel = FixedPanel.Panel1 };
            split.SplitterDistance = 230;
            split.Dock = DockStyle.Fill;
            Controls.Add(split);
            Load += (s, e) => { try { split.Panel1MinSize = 170; } catch { } };

            // ----- Thanh bên kịch bản -----
            var sideTitle = new Label { Text = "KỊCH BẢN LOOP", Dock = DockStyle.Top, Height = 28,
                Padding = new Padding(8, 8, 0, 0), ForeColor = Color.DimGray, Font = new Font(UiFont, FontStyle.Bold) };
            scenarioList.Dock = DockStyle.Fill;
            scenarioList.IntegralHeight = false;
            scenarioList.DrawMode = DrawMode.OwnerDrawFixed;
            scenarioList.ItemHeight = 40;
            scenarioList.BorderStyle = BorderStyle.None;
            scenarioList.DrawItem += DrawScenario;
            scenarioList.SelectedIndexChanged += (s, e) =>
            {
                if (refreshing || scenarioList.SelectedIndex < 0) return;
                store.SelectScenario(store.Scenarios[scenarioList.SelectedIndex].Id);
            };
            scenarioList.DoubleClick += (s, e) => RenameActive();
            var scMenu = new ContextMenuStrip();
            scMenu.Items.Add("Đổi tên…", null, (s, e) => RenameActive());
            scMenu.Items.Add("Nhân bản kịch bản", null, (s, e) => { if (store.Active != null) store.DuplicateScenario(store.Active.Id); });
            scMenu.Items.Add("Chuyển lên", null, (s, e) => { if (store.Active != null) store.MoveScenario(store.Active.Id, -1); });
            scMenu.Items.Add("Chuyển xuống", null, (s, e) => { if (store.Active != null) store.MoveScenario(store.Active.Id, 1); });
            scMenu.Items.Add(new ToolStripSeparator());
            scMenu.Items.Add("Xoá kịch bản…", null, (s, e) => DeleteActive());
            scenarioList.ContextMenuStrip = scMenu;
            scenarioList.MouseDown += (s, e) =>
            {
                if (e.Button != MouseButtons.Right) return;
                int i = scenarioList.IndexFromPoint(e.Location);
                if (i >= 0) scenarioList.SelectedIndex = i;
            };

            var sideBtns = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 38, Padding = new Padding(4) };
            sideBtns.Controls.Add(MakeButton("+ Thêm", (s, e) => { store.AddScenario(); RenameActive(); }));
            sideBtns.Controls.Add(MakeButton("Đổi tên", (s, e) => RenameActive()));
            sideBtns.Controls.Add(MakeButton("Xoá", (s, e) => DeleteActive()));
            split.Panel1.Controls.Add(scenarioList);
            split.Panel1.Controls.Add(sideBtns);
            split.Panel1.Controls.Add(sideTitle);

            // ----- Đầu: công tắc + trạng thái + bộ đếm lần bật -----
            header.Dock = DockStyle.Top;
            header.Height = 96;
            header.Padding = new Padding(12, 8, 12, 8);
            toggle.Appearance = Appearance.Button;
            toggle.AutoSize = false;
            toggle.Size = new Size(190, 36);
            toggle.Location = new Point(12, 10);
            toggle.Font = new Font(UiFont.FontFamily, 11f, FontStyle.Bold);
            toggle.TextAlign = ContentAlignment.MiddleCenter;
            toggle.FlatStyle = FlatStyle.Flat;
            toggle.AutoCheck = false;   // trạng thái do store quyết định
            toggle.Click += (s, e) => store.SetEnabled(!store.Enabled);
            status.AutoSize = false; status.Location = new Point(12, 50); status.Height = 20;
            status.ForeColor = Color.DimGray;
            nextLabel.AutoSize = false; nextLabel.Location = new Point(12, 70); nextLabel.Height = 20;
            nextLabel.Font = new Font(UiFont, FontStyle.Bold); nextLabel.AutoEllipsis = true;
            status.AutoEllipsis = true;

            var prev = MakeButton("◀", (s, e) => store.Move(-1)); prev.Width = 40;
            var next = MakeButton("▶", (s, e) => store.Move(1)); next.Width = 40;
            var tip = new ToolTip();
            tip.SetToolTip(prev, "Lùi về nội dung trước");
            tip.SetToolTip(next, "Bỏ qua, sang nội dung kế");
            sessionNum.AutoSize = false; sessionNum.Size = new Size(130, 40);
            sessionNum.TextAlign = ContentAlignment.MiddleCenter;
            sessionNum.Font = new Font(UiFont.FontFamily, 20f, FontStyle.Bold);
            sessionCap.AutoSize = false; sessionCap.Size = new Size(170, 18);
            sessionCap.TextAlign = ContentAlignment.MiddleCenter; sessionCap.ForeColor = Color.DimGray;
            sessionCap.Font = new Font(UiFont.FontFamily, 8f);
            tip.SetToolTip(sessionNum, "Số lần dán kể từ lúc bật loop. Mỗi lần bật lại đếm từ 0; tổng cộng dồn vẫn giữ.");
            header.Controls.AddRange(new Control[] { toggle, status, nextLabel, prev, next, sessionNum, sessionCap });
            header.Resize += (s, e) =>
            {
                int r = header.ClientSize.Width - 12;
                next.Location = new Point(r - 40, 30);
                prev.Location = new Point(r - 86, 30);
                sessionNum.Location = new Point(r - 86 - 150, 12);
                sessionCap.Location = new Point(r - 86 - 170, 54);
                int w = Math.Max(100, r - 86 - 180 - 12);
                status.Width = w; nextLabel.Width = w;
            };

            // ----- Banner quyền (hiếm khi cần trên Windows) -----
            permBanner.Dock = DockStyle.Top; permBanner.Height = 34; permBanner.BackColor = Color.FromArgb(255, 236, 210);
            permBanner.Controls.Add(new Label { Text = "Không bắt được phím Ctrl+V (hook bàn phím bị chặn). Hãy thoát và mở lại Loop Paste.",
                Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft, Padding = new Padding(10, 0, 0, 0) });

            // ----- Banner cập nhật -----
            updBanner.Dock = DockStyle.Top; updBanner.Height = 40; updBanner.Visible = false;
            updBanner.BackColor = Color.FromArgb(221, 235, 252);
            updText.Dock = DockStyle.Fill; updText.TextAlign = ContentAlignment.MiddleLeft;
            updText.Padding = new Padding(10, 0, 0, 0); updText.AutoEllipsis = true;
            var updBtns = new FlowLayoutPanel { Dock = DockStyle.Right, Width = 330, FlowDirection = FlowDirection.RightToLeft, Padding = new Padding(4) };
            var updClose = MakeButton("✕", (s, e) => updBanner.Visible = false); updClose.Width = 32;
            updAction.AutoSize = true; updAction.Height = 28;
            updAction.Click += (s, e) =>
            {
                if (update == null || !update.IsNewer) { CheckUpdates(); return; }
                InstallUpdate();
            };
            updPage.Text = "Mở GitHub"; updPage.AutoSize = true; updPage.Height = 28;
            updPage.Click += (s, e) => OpenUrl(update != null && update.Page != null ? update.Page : Updater.ReleasesPage);
            updBtns.Controls.AddRange(new Control[] { updClose, updAction, updPage });
            updBanner.Controls.Add(updText);
            updBanner.Controls.Add(updBtns);

            // ----- Bảng nội dung -----
            grid.Dock = DockStyle.Fill;
            grid.AllowUserToAddRows = false;
            grid.AllowUserToDeleteRows = false;
            grid.AllowUserToResizeRows = false;
            grid.RowHeadersVisible = false;
            grid.SelectionMode = DataGridViewSelectionMode.FullRowSelect;
            grid.MultiSelect = false;
            grid.BackgroundColor = SystemColors.Window;
            grid.BorderStyle = BorderStyle.None;
            grid.CellBorderStyle = DataGridViewCellBorderStyle.SingleHorizontal;
            grid.ColumnHeadersHeightSizeMode = DataGridViewColumnHeadersHeightSizeMode.AutoSize;
            grid.RowTemplate.Height = 28;
            grid.EditMode = DataGridViewEditMode.EditOnKeystrokeOrF2;
            grid.Columns.Add(new DataGridViewTextBoxColumn { Name = "mark", HeaderText = "", Width = 30, ReadOnly = true });
            grid.Columns.Add(new DataGridViewTextBoxColumn { Name = "no", HeaderText = "#", Width = 44, ReadOnly = true });
            grid.Columns.Add(new DataGridViewTextBoxColumn { Name = "text", HeaderText = "Nội dung (F2 để sửa)", AutoSizeMode = DataGridViewAutoSizeColumnMode.Fill });
            grid.Columns.Add(new DataGridViewTextBoxColumn { Name = "sess", HeaderText = "Lần bật này", Width = 96, ReadOnly = true });
            grid.Columns.Add(new DataGridViewTextBoxColumn { Name = "total", HeaderText = "Tổng", Width = 70, ReadOnly = true });
            foreach (DataGridViewColumn c in grid.Columns) c.SortMode = DataGridViewColumnSortMode.NotSortable;
            grid.Columns["mark"].DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleCenter;
            grid.Columns["no"].DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleRight;
            grid.Columns["sess"].DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleCenter;
            grid.Columns["total"].DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleCenter;
            grid.CellEndEdit += (s, e) =>
            {
                var id = RowId(e.RowIndex);
                if (id.HasValue) store.SetText(id.Value, Convert.ToString(grid.Rows[e.RowIndex].Cells["text"].Value));
            };
            grid.CellDoubleClick += (s, e) =>
            {
                if (e.RowIndex < 0 || grid.Columns[e.ColumnIndex].Name == "text") return;
                var id = RowId(e.RowIndex); if (id.HasValue) store.SetCurrent(id.Value);
            };
            grid.CellMouseDown += (s, e) =>
            {
                if (e.Button == MouseButtons.Right && e.RowIndex >= 0) grid.CurrentCell = grid.Rows[e.RowIndex].Cells["text"];
            };
            grid.KeyDown += GridKeyDown;
            var rowMenu = new ContextMenuStrip();
            rowMenu.Items.Add("Đặt làm nội dung tiếp theo", null, (s, e) => WithSelected(store.SetCurrent));
            rowMenu.Items.Add("Sửa nội dung (F2)", null, (s, e) => { if (grid.CurrentCell != null) { grid.CurrentCell = grid.CurrentRow.Cells["text"]; grid.BeginEdit(true); } });
            rowMenu.Items.Add("Nhân đôi dòng", null, (s, e) => WithSelected(store.Duplicate));
            rowMenu.Items.Add("Chuyển lên (Alt+↑)", null, (s, e) => WithSelected(id => store.MoveItem(id, -1)));
            rowMenu.Items.Add("Chuyển xuống (Alt+↓)", null, (s, e) => WithSelected(id => store.MoveItem(id, 1)));
            rowMenu.Items.Add("Xoá bộ đếm dòng này", null, (s, e) => WithSelected(store.ResetCount));
            rowMenu.Items.Add(new ToolStripSeparator());
            rowMenu.Items.Add("Xoá dòng (Delete)", null, (s, e) => WithSelected(store.Delete));
            grid.ContextMenuStrip = rowMenu;

            // ----- Chân: thêm nội dung + tuỳ chọn -----
            var footer = new Panel { Dock = DockStyle.Bottom, Height = 64, Padding = new Padding(10, 6, 10, 8) };
            stats.Dock = DockStyle.Top; stats.Height = 18; stats.TextAlign = ContentAlignment.MiddleRight;
            stats.ForeColor = Color.DimGray; stats.Font = new Font(UiFont.FontFamily, 8f);
            var row = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 5, RowCount = 1 };
            row.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            for (int i = 0; i < 4; i++) row.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            newText.Dock = DockStyle.Fill;
            newText.Margin = new Padding(0, 5, 6, 0);
            newText.KeyDown += (s, e) => { if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; AddNew(); } };
            SetCue(newText, "Thêm nội dung mới (1 dòng), nhấn Enter…");
            var addBtn = MakeButton("Thêm", (s, e) => AddNew());
            var importBtn = MakeButton("Nhập nhiều dòng…", (s, e) => ShowImport());
            var shuffleBtn = MakeButton("Trộn ngẫu nhiên", (s, e) => ConfirmShuffle());
            tip.SetToolTip(shuffleBtn, "RANDOM: trộn ngẫu nhiên thứ tự các nội dung");
            var optBtn = MakeButton("Tuỳ chọn ▾", null);
            optBtn.Click += (s, e) => optMenu.Show(optBtn, new Point(0, optBtn.Height));
            row.Controls.Add(newText, 0, 0); row.Controls.Add(addBtn, 1, 0);
            row.Controls.Add(importBtn, 2, 0); row.Controls.Add(shuffleBtn, 3, 0); row.Controls.Add(optBtn, 4, 0);
            footer.Controls.Add(row);
            footer.Controls.Add(stats);
            BuildOptionsMenu();

            // Thứ tự dock: thêm Fill trước, Top sau cùng là trên cùng.
            split.Panel2.Controls.Add(grid);
            split.Panel2.Controls.Add(footer);
            split.Panel2.Controls.Add(updBanner);
            split.Panel2.Controls.Add(permBanner);
            split.Panel2.Controls.Add(header);
            grid.BringToFront();
        }

        void BuildOptionsMenu()
        {
            optMenu.Items.Add("Nhập từ file .txt…", null, (s, e) => ImportFile());
            optMenu.Items.Add("Xuất danh sách ra file .txt…", null, (s, e) => ExportFile(false));
            optMenu.Items.Add("Xuất kèm bộ đếm ra file .txt…", null, (s, e) => ExportFile(true));
            optMenu.Items.Add("Lịch sử các lần bật…", null, (s, e) => ShowHistory());
            optMenu.Items.Add(new ToolStripSeparator());
            miWrap = new ToolStripMenuItem("Quay vòng khi hết danh sách", null, (s, e) => store.SetWrap(!store.Active.Wrap));
            miShuffleLoop = new ToolStripMenuItem("RANDOM: tự trộn lại sau mỗi vòng", null,
                (s, e) => store.SetShuffleEachLoop(!store.Active.ShuffleEachLoop));
            optMenu.Items.AddRange(new ToolStripItem[] { miWrap, miShuffleLoop, new ToolStripSeparator() });
            optMenu.Items.Add("Xoá bộ đếm…", null, (s, e) =>
            {
                if (Confirm("Xoá toàn bộ bộ đếm?", "Số lần dán (lần này và tổng) của mọi nội dung trong kịch bản này về 0, lịch sử các lần bật bị xoá. Danh sách nội dung được giữ nguyên."))
                    store.ResetAllCounts();
            });
            optMenu.Items.Add("Xoá toàn bộ danh sách…", null, (s, e) =>
            {
                if (Confirm("Xoá toàn bộ danh sách?", "Mọi nội dung và bộ đếm của kịch bản này sẽ bị xoá, không hoàn tác được."))
                    store.ClearAll();
            });
            optMenu.Items.Add(new ToolStripSeparator());
            optMenu.Items.Add("Cài đặt cảnh báo, cập nhật…", null, (s, e) => ShowSettings());
            optMenu.Items.Add("Kiểm tra cập nhật…", null, (s, e) => CheckUpdates());
            optMenu.Items.Add("Giới thiệu", null, (s, e) => MessageBox.Show(this,
                "Loop Paste " + Updater.CurrentVersion + "\nMỗi lần bấm Ctrl+V dán một nội dung khác trong danh sách.\nCập nhật từ: github.com/" + Updater.Repo,
                "Loop Paste", MessageBoxButtons.OK, MessageBoxIcon.Information));
            optMenu.Opening += (s, e) =>
            {
                miWrap.Checked = store.Active != null && store.Active.Wrap;
                miShuffleLoop.Checked = store.Active != null && store.Active.ShuffleEachLoop;
                miShuffleLoop.Enabled = store.Active != null && store.Active.Wrap;
            };
        }

        void BuildTray()
        {
            tray.Icon = Icon ?? SystemIcons.Application;
            tray.Text = "Loop Paste";
            tray.Visible = true;
            tray.ContextMenuStrip = trayMenu;
            tray.DoubleClick += (s, e) => ShowMain();
            trayMenu.Opening += (s, e) => BuildTrayMenu();
            BuildTrayMenu();
        }

        void BuildTrayMenu()
        {
            trayMenu.Items.Clear();
            var a = store.Active;
            var t = new ToolStripMenuItem("Bật loop “" + (a != null ? a.Name : "") + "”", null, (s, e) => store.SetEnabled(!store.Enabled))
            { Checked = store.Enabled };
            trayMenu.Items.Add(t);
            var cur = store.CurrentItem;
            if (cur != null) trayMenu.Items.Add(new ToolStripMenuItem("Dán tiếp: #" + (store.CurrentIndex + 1) + " — " + Short(cur.Text, 50)) { Enabled = false });
            trayMenu.Items.Add("Bỏ qua → nội dung kế", null, (s, e) => store.Move(1));
            trayMenu.Items.Add("Lùi ← nội dung trước", null, (s, e) => store.Move(-1));
            trayMenu.Items.Add(new ToolStripSeparator());
            var sc = new ToolStripMenuItem("Kịch bản");
            foreach (var s0 in store.Scenarios)
            {
                var id = s0.Id;
                sc.DropDownItems.Add(new ToolStripMenuItem(s0.Name, null, (s, e) => store.SelectScenario(id)) { Checked = id == store.ActiveId });
            }
            trayMenu.Items.Add(sc);
            if (a != null)
                trayMenu.Items.Add(new ToolStripMenuItem("Lần bật này " + a.SessionPastes + " · tổng " + a.TotalPastes + " lần dán") { Enabled = false });
            trayMenu.Items.Add(new ToolStripSeparator());
            trayMenu.Items.Add(update != null && update.IsNewer ? "Cập nhật lên bản " + update.Version + "…" : "Kiểm tra cập nhật…", null,
                (s, e) => { ShowMain(); if (update != null && update.IsNewer) updBanner.Visible = true; else CheckUpdates(); });
            trayMenu.Items.Add("Mở cửa sổ Loop Paste", null, (s, e) => ShowMain());
            trayMenu.Items.Add("Cài đặt…", null, (s, e) => { ShowMain(); ShowSettings(); });
            trayMenu.Items.Add("Thoát", null, (s, e) => ExitApp());
        }

        // ===================== Vẽ lại =====================

        void RefreshAll()
        {
            if (refreshing) return;
            refreshing = true;
            try
            {
                // Danh sách kịch bản
                scenarioList.BeginUpdate();
                if (scenarioList.Items.Count != store.Scenarios.Count)
                {
                    scenarioList.Items.Clear();
                    foreach (var s in store.Scenarios) scenarioList.Items.Add(s.Id);
                }
                else for (int i = 0; i < store.Scenarios.Count; i++) scenarioList.Items[i] = store.Scenarios[i].Id;
                scenarioList.SelectedIndex = store.Scenarios.FindIndex(s => s.Id == store.ActiveId);
                scenarioList.EndUpdate();
                scenarioList.Invalidate();

                RefreshGrid();
                UpdateHeader();

                var a = store.Active;
                stats.Text = a == null ? "" : a.Items.Count + " nội dung · lần bật này " + a.SessionPastes + " · tổng " + a.TotalPastes + " lần dán";
                tray.Text = Short("Loop Paste — " + (store.Enabled ? "BẬT" : "tắt") + (a != null ? " · " + a.Name : ""), 63);
            }
            finally { refreshing = false; }
        }

        void RefreshGrid()
        {
            if (grid.IsCurrentCellInEditMode) return;
            var items = store.Items;
            int cur = store.CurrentIndex;
            if (grid.Rows.Count != items.Count)
            {
                grid.Rows.Clear();
                if (items.Count > 0) grid.Rows.Add(items.Count);
            }
            for (int i = 0; i < items.Count; i++)
            {
                var r = grid.Rows[i];
                var it = items[i];
                r.Tag = it.Id;
                Set(r.Cells["mark"], i == cur ? "▶" : "");
                Set(r.Cells["no"], (i + 1).ToString());
                Set(r.Cells["text"], it.Text);
                Set(r.Cells["sess"], it.SessionCount > 0 ? "✔ " + it.SessionCount + " lần" : "0 lần");
                Set(r.Cells["total"], it.Count.ToString());
                var bg = i == cur ? CurBg : SystemColors.Window;
                if (r.DefaultCellStyle.BackColor != bg) r.DefaultCellStyle.BackColor = bg;
                r.Cells["sess"].Style.ForeColor = it.SessionCount > 0 ? Green : Color.Gray;
                r.Cells["sess"].Style.Font = it.SessionCount > 0 ? BoldFont : null;
                r.Cells["total"].Style.ForeColor = Color.DimGray;
                r.Cells["mark"].Style.ForeColor = SystemColors.Highlight;
            }
            if (cur >= 0 && cur < grid.Rows.Count && grid.DisplayedRowCount(false) > 0)
            {
                int first = grid.FirstDisplayedScrollingRowIndex, shown = grid.DisplayedRowCount(false);
                if (cur < first || cur >= first + shown)
                    grid.FirstDisplayedScrollingRowIndex = Math.Max(0, cur - shown / 2);
            }
        }

        static void Set(DataGridViewCell c, string v) { if (!Equals(c.Value, v)) c.Value = v; }

        void UpdateHeader()
        {
            var a = store.Active;
            toggle.Text = store.Enabled ? "● Loop đang BẬT" : "○ Loop đang tắt";
            toggle.Checked = store.Enabled;
            toggle.BackColor = store.Enabled ? Green : Color.White;
            toggle.ForeColor = store.Enabled ? Color.White : Color.Black;
            header.BackColor = store.Enabled ? OnBg : OffBg;
            status.Text = store.StatusText;
            var cur = store.CurrentItem;
            nextLabel.Text = store.Enabled && cur != null ? "Sắp dán: #" + (store.CurrentIndex + 1) + " — " + cur.Text : "";
            sessionNum.Text = a != null ? a.SessionPastes.ToString() : "0";
            sessionNum.ForeColor = store.Enabled ? Green : Color.Black;
            var run = store.RunningSession;
            if (run != null)
            {
                var d = DateTime.Now - run.Start;
                sessionCap.Text = run.Loops + " vòng · " + (d.TotalHours >= 1 ? ((int)d.TotalHours) + " giờ " : "") + d.Minutes + " phút " + d.Seconds + " giây";
            }
            else sessionCap.Text = a != null && a.Sessions.Count > 0 ? "lần bật gần nhất" : "lần bật này";
            Text = "Loop Paste " + Updater.CurrentVersion + (a != null ? " — " + a.Name : "");
        }

        void DrawScenario(object sender, DrawItemEventArgs e)
        {
            if (e.Index < 0 || e.Index >= store.Scenarios.Count) return;
            var s = store.Scenarios[e.Index];
            bool sel = (e.State & DrawItemState.Selected) != 0;
            using (var bg = new SolidBrush(sel ? CurBg : scenarioList.BackColor)) e.Graphics.FillRectangle(bg, e.Bounds);
            bool running = store.Enabled && s.Id == store.ActiveId;
            var icon = running ? "⟳" : "•";
            using (var b = new SolidBrush(running ? Green : Color.Gray))
                e.Graphics.DrawString(icon, IconFont, b, e.Bounds.X + 6, e.Bounds.Y + 8);
            TextRenderer.DrawText(e.Graphics, s.Name, sel ? BoldFont : UiFont,
                new Rectangle(e.Bounds.X + 26, e.Bounds.Y + 3, e.Bounds.Width - 30, 20), Color.Black,
                TextFormatFlags.EndEllipsis | TextFormatFlags.Left);
            TextRenderer.DrawText(e.Graphics, s.Items.Count + " dòng · " + s.TotalPastes + " lần dán", SmallFont,
                new Rectangle(e.Bounds.X + 26, e.Bounds.Y + 21, e.Bounds.Width - 30, 16), Color.DimGray,
                TextFormatFlags.EndEllipsis | TextFormatFlags.Left);
        }

        // ===================== Hành động =====================

        Guid? RowId(int row) { return row >= 0 && row < grid.Rows.Count ? grid.Rows[row].Tag as Guid? : null; }

        void WithSelected(Action<Guid> f)
        {
            if (grid.CurrentRow == null) return;
            var id = RowId(grid.CurrentRow.Index);
            if (id.HasValue) f(id.Value);
        }

        void GridKeyDown(object sender, KeyEventArgs e)
        {
            if (grid.IsCurrentCellInEditMode) return;
            if (e.KeyCode == Keys.Delete) { WithSelected(store.Delete); e.Handled = true; }
            else if (e.KeyCode == Keys.Enter) { WithSelected(store.SetCurrent); e.Handled = true; }
            else if (e.Alt && (e.KeyCode == Keys.Up || e.KeyCode == Keys.Down))
            {
                int d = e.KeyCode == Keys.Up ? -1 : 1;
                int row = grid.CurrentRow != null ? grid.CurrentRow.Index : -1;
                WithSelected(id => store.MoveItem(id, d));
                int target = row + d;
                if (target >= 0 && target < grid.Rows.Count) grid.CurrentCell = grid.Rows[target].Cells["text"];
                e.Handled = true;
            }
        }

        void AddNew()
        {
            store.Add(newText.Text);
            newText.Clear();
        }

        void RenameActive()
        {
            var a = store.Active; if (a == null) return;
            var name = Prompt("Đổi tên kịch bản", "Tên kịch bản:", a.Name);
            if (name != null) store.RenameScenario(a.Id, name);
        }

        void DeleteActive()
        {
            var a = store.Active; if (a == null) return;
            if (store.Scenarios.Count <= 1) { MessageBox.Show(this, "Cần giữ lại ít nhất một kịch bản.", "Loop Paste"); return; }
            if (Confirm("Xoá kịch bản “" + a.Name + "”?", "Toàn bộ nội dung, bộ đếm và lịch sử của kịch bản này sẽ bị xoá, không hoàn tác được."))
                store.DeleteScenario(a.Id);
        }

        void ImportFile()
        {
            using (var dlg = new OpenFileDialog { Filter = "Văn bản (*.txt)|*.txt|Mọi file (*.*)|*.*" })
            {
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                try { store.AddLines(File.ReadAllText(dlg.FileName, Encoding.UTF8), false); }
                catch (Exception ex) { MessageBox.Show(this, "Không đọc được file: " + ex.Message, "Loop Paste"); }
            }
        }

        void ConfirmShuffle()
        {
            if (store.Items.Count < 2) return;
            if (Confirm("Trộn ngẫu nhiên thứ tự?", "Thứ tự " + store.Items.Count + " nội dung của kịch bản này sẽ được xáo ngẫu nhiên (thứ tự cũ không lấy lại được), dán tiếp từ dòng đầu. Bộ đếm được giữ nguyên.\n\nNên xuất file .txt trước nếu muốn giữ thứ tự cũ."))
                store.Shuffle();
        }

        void ExportFile(bool withCounts)
        {
            if (store.Items.Count == 0) { MessageBox.Show(this, "Danh sách đang trống.", "Loop Paste"); return; }
            var name = store.Active != null ? store.Active.Name : "Loop Paste";
            foreach (var c in Path.GetInvalidFileNameChars()) name = name.Replace(c, '-');
            using (var dlg = new SaveFileDialog { Filter = "Văn bản (*.txt)|*.txt", FileName = name + (withCounts ? " - bo dem" : "") + ".txt",
                Title = withCounts ? "Xuất danh sách kèm bộ đếm" : "Xuất danh sách" })
            {
                if (dlg.ShowDialog(this) != DialogResult.OK) return;
                try { File.WriteAllText(dlg.FileName, store.ExportText(withCounts), new UTF8Encoding(true)); }
                catch (Exception ex) { MessageBox.Show(this, "Không ghi được file: " + ex.Message, "Loop Paste"); }
            }
        }

        void ShowImport()
        {
            using (var f = new Form { Text = "Nhập nhiều nội dung vào “" + (store.Active != null ? store.Active.Name : "") + "”",
                Size = new Size(560, 440), StartPosition = FormStartPosition.CenterParent, Font = UiFont,
                MinimizeBox = false, MaximizeBox = false, ShowInTaskbar = false })
            {
                var hint = new Label { Text = "Dán danh sách vào đây — mỗi dòng là một nội dung. Dòng trống sẽ bị bỏ qua.",
                    Dock = DockStyle.Top, Height = 28, Padding = new Padding(4, 6, 0, 0), ForeColor = Color.DimGray };
                var box = new TextBox { Multiline = true, ScrollBars = ScrollBars.Both, WordWrap = false, Dock = DockStyle.Fill,
                    Font = new Font("Consolas", 10f), AcceptsReturn = true };
                var bottom = new Panel { Dock = DockStyle.Bottom, Height = 76, Padding = new Padding(4) };
                var add = new RadioButton { Text = "Thêm vào cuối danh sách", Checked = true, Location = new Point(6, 6), AutoSize = true };
                var rep = new RadioButton { Text = "Thay thế toàn bộ danh sách", Location = new Point(230, 6), AutoSize = true };
                var count = new Label { Location = new Point(6, 42), AutoSize = true, ForeColor = Color.DimGray, Text = "0 dòng" };
                var ok = new Button { Text = "Nhập", DialogResult = DialogResult.OK, Size = new Size(90, 30), Anchor = AnchorStyles.Right | AnchorStyles.Bottom, Enabled = false };
                var cancel = new Button { Text = "Huỷ", DialogResult = DialogResult.Cancel, Size = new Size(90, 30), Anchor = AnchorStyles.Right | AnchorStyles.Bottom };
                bottom.Controls.AddRange(new Control[] { add, rep, count, ok, cancel });
                bottom.Resize += (s, e) => { ok.Location = new Point(bottom.Width - 100, 38); cancel.Location = new Point(bottom.Width - 196, 38); };
                box.TextChanged += (s, e) => { int n = Util.SplitLines(box.Text).Count(); count.Text = n + " dòng"; ok.Enabled = n > 0; };
                f.Controls.Add(box); f.Controls.Add(bottom); f.Controls.Add(hint);
                box.BringToFront();
                f.AcceptButton = null; f.CancelButton = cancel;
                if (f.ShowDialog(this) == DialogResult.OK) store.AddLines(box.Text, rep.Checked);
            }
        }

        void ShowSettings()
        {
            using (var f = new Form { Text = "Cài đặt Loop Paste", FormBorderStyle = FormBorderStyle.FixedDialog, MaximizeBox = false,
                MinimizeBox = false, ShowInTaskbar = false, StartPosition = FormStartPosition.CenterParent, Font = UiFont,
                ClientSize = new Size(500, 470), AutoScaleMode = AutoScaleMode.Font })
            {
                int y = 12;
                Func<string, Label> head = t =>
                {
                    var l = new Label { Text = t, Location = new Point(14, y), AutoSize = true, Font = new Font(UiFont, FontStyle.Bold) };
                    f.Controls.Add(l); y += 26; return l;
                };
                Func<string, bool, CheckBox> check = (t, v) =>
                {
                    var c = new CheckBox { Text = t, Checked = v, Location = new Point(24, y), AutoSize = true };
                    f.Controls.Add(c); y += 26; return c;
                };
                Func<string, int, int, string, NumericUpDown> number = (pre, v, max, post) =>
                {
                    f.Controls.Add(new Label { Text = pre, Location = new Point(44, y + 3), AutoSize = true });
                    var n = new NumericUpDown { Minimum = 1, Maximum = max, Value = Math.Min(max, Math.Max(1, v)),
                        Location = new Point(100, y), Width = 80, TextAlign = HorizontalAlignment.Right };
                    f.Controls.Add(n);
                    f.Controls.Add(new Label { Text = post, Location = new Point(188, y + 3), AutoSize = true, ForeColor = Color.DimGray });
                    y += 30; return n;
                };

                head("Cảnh báo (đếm theo lần bật hiện tại)");
                var cPastes = check("Cảnh báo theo số lần dán", store.AlertPastesOn);
                var nPastes = number("Cứ mỗi", store.AlertPastesEvery, 100000, "lần dán thì cảnh báo");
                var cLoops = check("Cảnh báo theo số vòng loop", store.AlertLoopsOn);
                var nLoops = number("Cứ mỗi", store.AlertLoopsEvery, 10000, "vòng (dán hết danh sách) thì cảnh báo");
                var cStop = check("Tự tắt loop khi đạt số vòng cảnh báo", store.AlertLoopsStop);
                cStop.Left = 44;
                var cAlertSound = check("Phát âm thanh khi cảnh báo", store.AlertSound);
                var test = new Button { Text = "Thử cảnh báo", Location = new Point(24, y), AutoSize = true };
                f.Controls.Add(test); y += 40;
                Action sync = () => { nPastes.Enabled = cPastes.Checked; nLoops.Enabled = cStop.Enabled = cLoops.Checked; };
                cPastes.CheckedChanged += (s, e) => sync(); cLoops.CheckedChanged += (s, e) => sync(); sync();

                head("Khi dán");
                var cSound = check("Phát tiếng mỗi lần dán", store.Sound);
                f.Controls.Add(new Label { Text = "Độ trễ nạp nội dung kế", Location = new Point(24, y + 3), AutoSize = true });
                var nDelay = new NumericUpDown { DecimalPlaces = 2, Increment = 0.05m, Minimum = 0.05m, Maximum = 2m,
                    Value = (decimal)Math.Min(2, Math.Max(0.05, store.PublishDelay)), Location = new Point(190, y), Width = 70,
                    TextAlign = HorizontalAlignment.Right };
                f.Controls.Add(nDelay);
                f.Controls.Add(new Label { Text = "giây (tăng nếu app đích dán nhầm dòng kế)", Location = new Point(266, y + 3), AutoSize = true, ForeColor = Color.DimGray });
                y += 40;

                head("Cập nhật");
                var cAuto = check("Tự kiểm tra cập nhật", store.AutoCheckUpdates);
                var cInstall = check("Tự cài bản mới (khi loop đang tắt)", store.AutoInstallUpdates);

                var ok = new Button { Text = "Lưu", DialogResult = DialogResult.OK, Size = new Size(90, 30), Location = new Point(300, 426) };
                var cancel = new Button { Text = "Huỷ", DialogResult = DialogResult.Cancel, Size = new Size(90, 30), Location = new Point(396, 426) };
                f.Controls.Add(ok); f.Controls.Add(cancel);
                f.AcceptButton = ok; f.CancelButton = cancel;
                test.Click += (s, e) =>
                {
                    bool keep = store.AlertSound; store.AlertSound = cAlertSound.Checked;
                    store.RaiseAlert("Đã dán " + nPastes.Value + " lần", "Thử cảnh báo · " + (store.Active != null ? store.Active.Name : ""));
                    store.AlertSound = keep;
                };

                if (f.ShowDialog(this) != DialogResult.OK) return;
                store.AlertPastesOn = cPastes.Checked; store.AlertPastesEvery = (int)nPastes.Value;
                store.AlertLoopsOn = cLoops.Checked; store.AlertLoopsEvery = (int)nLoops.Value;
                store.AlertLoopsStop = cStop.Checked; store.AlertSound = cAlertSound.Checked;
                store.Sound = cSound.Checked; store.PublishDelay = (double)nDelay.Value;
                store.AutoCheckUpdates = cAuto.Checked;
                bool installTurnedOn = cInstall.Checked && !store.AutoInstallUpdates;
                store.AutoInstallUpdates = cInstall.Checked;
                store.ApplySettings();
                if (installTurnedOn) TryAutoInstall();
            }
        }

        void ShowHistory()
        {
            var a = store.Active; if (a == null) return;
            using (var f = new Form { Text = "Lịch sử các lần bật — " + a.Name, Size = new Size(600, 460),
                StartPosition = FormStartPosition.CenterParent, Font = UiFont, MinimizeBox = false, ShowInTaskbar = false })
            {
                var hint = new Label { Text = "Mỗi dòng là một lần bật → tắt loop và số lần dán trong lần đó. Lần bật không dán gì sẽ không được ghi.",
                    Dock = DockStyle.Top, Height = 40, Padding = new Padding(6, 6, 6, 0), ForeColor = Color.DimGray };
                var lv = new ListView { View = View.Details, FullRowSelect = true, Dock = DockStyle.Fill, GridLines = true };
                lv.Columns.Add("Bắt đầu", 200); lv.Columns.Add("Thời lượng", 160); lv.Columns.Add("Số lần dán", 100, HorizontalAlignment.Right); lv.Columns.Add("Số vòng", 80, HorizontalAlignment.Right);
                Action fill = () =>
                {
                    lv.Items.Clear();
                    foreach (var s in Enumerable.Reverse(a.Sessions))
                    {
                        var it = new ListViewItem(s.Start.ToString("dd/MM/yyyy HH:mm"));
                        it.SubItems.Add(Duration(s));
                        it.SubItems.Add(s.Pastes.ToString());
                        it.SubItems.Add(s.Loops.ToString());
                        if (s.EndIso == null) it.ForeColor = Green;
                        lv.Items.Add(it);
                    }
                };
                fill();
                var bottom = new Panel { Dock = DockStyle.Bottom, Height = 46 };
                var sum = new Label { Location = new Point(8, 14), AutoSize = true, ForeColor = Color.DimGray,
                    Text = a.Sessions.Count + " lần bật · " + a.Sessions.Sum(s => s.Pastes) + " lần dán" };
                var close = new Button { Text = "Đóng", DialogResult = DialogResult.OK, Size = new Size(90, 30), Anchor = AnchorStyles.Right | AnchorStyles.Top };
                var clear = new Button { Text = "Xoá lịch sử…", Size = new Size(110, 30), Anchor = AnchorStyles.Right | AnchorStyles.Top };
                clear.Click += (s, e) =>
                {
                    if (!Confirm("Xoá lịch sử các lần bật?", "Bộ đếm tổng của từng dòng vẫn được giữ.")) return;
                    store.ClearHistory(); fill();
                    sum.Text = a.Sessions.Count + " lần bật · " + a.Sessions.Sum(x => x.Pastes) + " lần dán";
                };
                bottom.Controls.AddRange(new Control[] { sum, close, clear });
                bottom.Resize += (s, e) => { close.Location = new Point(bottom.Width - 100, 8); clear.Location = new Point(bottom.Width - 220, 8); };
                f.Controls.Add(lv); f.Controls.Add(bottom); f.Controls.Add(hint);
                lv.BringToFront();
                f.AcceptButton = close;
                f.ShowDialog(this);
            }
        }

        static string Duration(Session s)
        {
            if (s.EndIso == null) return "đang chạy";
            var sec = (int)((s.End ?? s.Start) - s.Start).TotalSeconds;
            if (sec < 60) return sec + " giây";
            if (sec < 3600) return (sec / 60) + " phút";
            return (sec / 3600) + " giờ " + ((sec % 3600) / 60) + " phút";
        }

        // ===================== Cập nhật =====================

        async void CheckUpdates()
        {
            ShowMain();
            ShowUpdateInfo("Đang kiểm tra cập nhật…", null, null);
            store.LastUpdateCheck = DateTime.Now; store.ScheduleSave();
            var r = await Updater.CheckAsync();
            OnUpdateResult(r, false);
        }

        // Kiểm tra tự động: mỗi giờ xem đã quá 6 giờ từ lần kiểm tra trước chưa.
        async void AutoCheck()
        {
            if (!store.AutoCheckUpdates || installing) return;
            if (store.LastUpdateCheck.HasValue && (DateTime.Now - store.LastUpdateCheck.Value).TotalHours < 6)
            {
                TryAutoInstall();
                return;
            }
            store.LastUpdateCheck = DateTime.Now; store.ScheduleSave();
            var r = await Updater.CheckAsync();
            if (r.Error == null && r.IsNewer) OnUpdateResult(r, true);
        }

        // Tự tải và cài nếu bật "Tự cài" và loop đang tắt (không cắt ngang lúc đang dán).
        void TryAutoInstall()
        {
            if (installing || update == null || !update.IsNewer || !store.AutoInstallUpdates || store.Enabled) return;
            InstallUpdate();
        }

        async void InstallUpdate()
        {
            if (installing || update == null) return;
            installing = true;
            updAction.Enabled = false;
            ShowUpdateInfo("Đang tải bản " + update.Version + "…", null, null);
            var err = await Updater.DownloadAndLaunchAsync(update.AssetUrl);
            if (err == null) { ExitApp(); return; }
            installing = false;
            ShowUpdateInfo(err, "Thử lại", null);
        }

        void OnUpdateResult(Updater.Result r, bool silent)
        {
            if (r.Error != null) { if (!silent) ShowUpdateInfo(r.Error, "Thử lại", null); return; }
            update = r;
            if (r.IsNewer)
            {
                ShowUpdateInfo("Có bản mới " + r.Version + " (bạn đang dùng " + Updater.CurrentVersion + ")." +
                    (store.AutoInstallUpdates && store.Enabled ? " Sẽ tự cài khi bạn tắt loop." : ""),
                    "Cập nhật && mở lại", "Mở GitHub");
                if (store.AutoInstallUpdates && !store.Enabled) { TryAutoInstall(); return; }
                if (silent && !Visible)
                    tray.ShowBalloonTip(5000, "Loop Paste", "Có bản mới " + r.Version + ". Mở cửa sổ để cập nhật.", ToolTipIcon.Info);
            }
            else if (!silent) ShowUpdateInfo("Bạn đang dùng bản mới nhất (" + Updater.CurrentVersion + ").", null, null);
        }

        void ShowUpdateInfo(string text, string action, string page)
        {
            updText.Text = text;
            updAction.Visible = action != null; updAction.Enabled = true;
            if (action != null) updAction.Text = action;
            updPage.Visible = page != null || action == "Thử lại";
            updBanner.Visible = true;
        }

        // ===================== Tiện ích =====================

        static Button MakeButton(string text, EventHandler click)
        {
            var b = new Button { Text = text, AutoSize = true, Height = 28, Margin = new Padding(3, 3, 3, 3) };
            if (click != null) b.Click += click;
            return b;
        }

        static string Short(string s, int n) { s = (s ?? "").Replace("\n", " "); return s.Length <= n ? s : s.Substring(0, n - 1) + "…"; }

        bool Confirm(string title, string msg)
        {
            return MessageBox.Show(this, msg, title, MessageBoxButtons.OKCancel, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button2) == DialogResult.OK;
        }

        string Prompt(string title, string label, string value)
        {
            using (var f = new Form { Text = title, Size = new Size(420, 160), StartPosition = FormStartPosition.CenterParent,
                FormBorderStyle = FormBorderStyle.FixedDialog, MinimizeBox = false, MaximizeBox = false, Font = UiFont, ShowInTaskbar = false })
            {
                var l = new Label { Text = label, Location = new Point(12, 12), AutoSize = true };
                var t = new TextBox { Text = value, Location = new Point(12, 36), Width = 380, Anchor = AnchorStyles.Left | AnchorStyles.Right | AnchorStyles.Top };
                var ok = new Button { Text = "OK", DialogResult = DialogResult.OK, Location = new Point(220, 72), Size = new Size(84, 30) };
                var cancel = new Button { Text = "Huỷ", DialogResult = DialogResult.Cancel, Location = new Point(308, 72), Size = new Size(84, 30) };
                f.Controls.AddRange(new Control[] { l, t, ok, cancel });
                f.AcceptButton = ok; f.CancelButton = cancel;
                f.Shown += (s, e) => t.SelectAll();
                return f.ShowDialog(this) == DialogResult.OK && t.Text.Trim().Length > 0 ? t.Text.Trim() : null;
            }
        }

        [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);
        static void SetCue(TextBox t, string cue)
        {
            t.HandleCreated += (s, e) => SendMessage(t.Handle, 0x1501 /* EM_SETCUEBANNER */, (IntPtr)1, cue);
        }

        static void OpenUrl(string url)
        {
            try { System.Diagnostics.Process.Start(url); } catch { }
        }

        void ShowMain()
        {
            Show();
            if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
            Activate();
        }

        void ExitApp()
        {
            exiting = true;
            store.Shutdown();
            tray.Visible = false;
            Application.Exit();
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == NativeMethods.WM_SHOWME) { ShowMain(); return; }
            base.WndProc(ref m);
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            // Đóng cửa sổ chỉ ẩn xuống khay hệ thống để loop vẫn chạy.
            if (!exiting && e.CloseReason == CloseReason.UserClosing)
            {
                e.Cancel = true;
                Hide();
                if (!balloonShown)
                {
                    balloonShown = true;
                    tray.ShowBalloonTip(4000, "Loop Paste vẫn đang chạy",
                        "Biểu tượng ở khay hệ thống (góc phải thanh tác vụ). Nhấp đúp để mở lại, chuột phải để thoát.", ToolTipIcon.Info);
                }
                return;
            }
            store.Shutdown();
            base.OnFormClosing(e);
        }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            hook.Dispose();
            tray.Visible = false;
            tray.Dispose();
            base.OnFormClosed(e);
        }
    }

    /// <summary>Bảng cảnh báo nổi phía trên màn hình có con trỏ; không lấy focus app đang dán, tự ẩn sau 4 giây, bấm để ẩn.</summary>
    class AlertPopup : Form
    {
        static AlertPopup current;
        readonly Timer hideTimer = new Timer { Interval = 4000 };

        AlertPopup(string title, string sub)
        {
            FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true;
            StartPosition = FormStartPosition.Manual; BackColor = Color.FromArgb(255, 244, 214);
            Padding = new Padding(2);
            var t = new Label { Text = title, AutoSize = true, Font = new Font("Segoe UI", 13f, FontStyle.Bold), Location = new Point(16, 12) };
            var s = new Label { Text = sub, AutoSize = true, Font = new Font("Segoe UI", 9.5f), ForeColor = Color.DimGray, Location = new Point(18, 44) };
            Controls.Add(t); Controls.Add(s);
            int w = Math.Max(t.PreferredWidth, s.PreferredWidth) + 40;
            ClientSize = new Size(Math.Max(260, w), 76);
            var screen = Screen.FromPoint(Cursor.Position).WorkingArea;
            Location = new Point(screen.Left + (screen.Width - Width) / 2, screen.Top + 24);
            EventHandler close = (o, e) => Close();
            Click += close; t.Click += close; s.Click += close;
            hideTimer.Tick += close;
            Paint += (o, e) => { using (var p = new Pen(Color.FromArgb(230, 150, 30), 2)) e.Graphics.DrawRectangle(p, 1, 1, Width - 2, Height - 2); };
        }

        protected override bool ShowWithoutActivation { get { return true; } }

        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.ExStyle |= 0x08000000 /* WS_EX_NOACTIVATE */ | 0x00000080 /* WS_EX_TOOLWINDOW */ | 0x00000008 /* WS_EX_TOPMOST */;
                return cp;
            }
        }

        protected override void OnShown(EventArgs e) { base.OnShown(e); hideTimer.Start(); }

        protected override void OnFormClosed(FormClosedEventArgs e)
        {
            hideTimer.Dispose();
            if (current == this) current = null;
            base.OnFormClosed(e);
        }

        public static void ShowAlert(string title, string sub)
        {
            if (current != null) current.Close();
            current = new AlertPopup(title, sub);
            current.Show();
        }
    }
}
