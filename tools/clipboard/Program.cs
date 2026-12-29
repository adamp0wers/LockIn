using System;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace LockIn.ClipboardTools
{
    internal static class Program
    {
        [DllImport("user32.dll")]
        static extern bool SetProcessDPIAware();

        [STAThread]
        static void Main()
        {
            bool first;
            using (var wake = new EventWaitHandle(false, EventResetMode.AutoReset,
                @"Local\LockIn.MapClipboard.Open", out first))
            {
                if (!first) { wake.Set(); return; }
                SetProcessDPIAware();
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                using (var form = new MainForm())
                {
                    var listener = ThreadPool.RegisterWaitForSingleObject(wake,
                        delegate { form.RequestOpen(); }, null, Timeout.Infinite, false);
                    try { Application.Run(form); }
                    finally { listener.Unregister(null); }
                }
            }
        }
    }

    internal sealed class MainForm : Form
    {
        static readonly Color Light = Color.FromArgb(242, 243, 245);
        static readonly Color Muted = Color.FromArgb(176, 186, 201);
        static readonly Color Gold = Color.FromArgb(245, 197, 112);
        static readonly Color Green = Color.FromArgb(130, 231, 186);
        static readonly Color Line = Color.FromArgb(51, 57, 69);
        readonly Label state, path, message, lastCopy;
        readonly Button pause;
        readonly Icon launcherIcon;
        NotifyIcon tray;
        ContextMenuStrip menu;
        MapWatcher watcher;
        object session;
        string folder;
        bool paused;
        volatile bool closing;

        internal MainForm()
        {
            SuspendLayout();
            AutoScaleDimensions = new SizeF(96, 96);
            AutoScaleMode = AutoScaleMode.Dpi;
            Text = "Lock In!";
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(558, 310);
            Font = new Font("Segoe UI", 10);
            ForeColor = Light;
            BackColor = Color.FromArgb(18, 21, 28);
            launcherIcon = System.Drawing.Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            if (launcherIcon != null) Icon = launcherIcon;
            var emblem = new Panel { Bounds = new Rectangle(22, 18, 36, 36) };
            emblem.Paint += delegate(object sender, PaintEventArgs e) { e.Graphics.DrawIcon(Icon, emblem.ClientRectangle); };
            Controls.Add(emblem);
            Caption("Map Clipboard", 68, 14, 310, 42, Light).Font = new Font(Font.FontFamily, 18, FontStyle.Bold);
            state = Caption("", 410, 20, 126, 30, Light);
            state.Font = new Font(Font, FontStyle.Bold);
            state.TextAlign = ContentAlignment.MiddleCenter;
            Caption("Copies new map screenshots from Lock In!", 20, 58, 516, 24, Muted);
            Divider(96);
            Caption("WoW Screenshots folder", 20, 108, 516, 24, Light).Font = new Font(Font, FontStyle.Bold);
            path = Caption("No folder selected", 22, 140, 366, 36, Muted);
            path.BackColor = Color.FromArgb(30, 35, 46);
            path.Padding = new Padding(9, 0, 7, 0);
            path.AutoEllipsis = true;
            ActionButton("Choose folder\u2026", 398, 140, 138, true, Choose);
            message = Caption("", 20, 180, 518, 32, Muted);
            Caption("Last copy", 20, 214, 90, 24, Muted);
            lastCopy = Caption("None this session", 112, 214, 424, 24, Light);
            Divider(250);
            Caption("Minimize to keep running in the tray.", 20, 262, 310, 36, Muted);
            pause = ActionButton("Pause", 338, 262, 96, false, Toggle);
            ActionButton("Exit", 444, 262, 92, false, delegate { Close(); });
            UpdateState();
            Hint("Choose Screenshots or its parent folder.", Muted);
            ResumeLayout(false);
        }

        Label Caption(string text, int x, int y, int w, int h, Color color)
        {
            var label = new Label { Text = text, Bounds = new Rectangle(x, y, w, h), ForeColor = color,
                TextAlign = ContentAlignment.MiddleLeft, UseMnemonic = false };
            Controls.Add(label);
            return label;
        }

        void Divider(int y)
        {
            Controls.Add(new Panel { Bounds = new Rectangle(22, y, 514, 1), BackColor = Line });
        }

        Button ActionButton(string text, int x, int y, int width, bool primary, EventHandler click)
        {
            var button = new Button { Text = text, Bounds = new Rectangle(x, y, width, 36),
                FlatStyle = FlatStyle.Flat, BackColor = primary ? Gold : Color.FromArgb(36, 42, 53),
                ForeColor = primary ? BackColor : Light, Cursor = Cursors.Hand };
            if (primary) button.Font = new Font(Font, FontStyle.Bold);
            button.FlatAppearance.BorderColor = primary ? Gold : Line;
            button.FlatAppearance.MouseOverBackColor = primary ? Color.FromArgb(255, 217, 148) : Line;
            button.Click += click;
            Controls.Add(button);
            return button;
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            if (closing || tray != null) return;
            menu = new ContextMenuStrip();
            menu.Items.Add("Open Map Clipboard", null, delegate { Restore(); });
            menu.Items.Add("Exit", null, delegate { Close(); });
            tray = new NotifyIcon { Icon = Icon, Text = "Map Clipboard", ContextMenuStrip = menu, Visible = true };
            tray.MouseClick += delegate(object sender, MouseEventArgs args) { if (args.Button == MouseButtons.Left) Restore(); };
            tray.BalloonTipClicked += delegate { Restore(); };
            UpdateState();
            try
            {
                var file = FolderFile(false);
                if (file.Exists && file.Length < 4096) Watch(File.ReadAllText(file.FullName).Trim(), false);
            }
            catch (Exception) { Hint("Could not read the saved folder. Choose a folder to start.", Gold); }
        }

        // Read and write only the folder chosen by the user, never beside the executable.
        static FileInfo FolderFile(bool create)
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (String.IsNullOrEmpty(local) || local.StartsWith(@"\\", StringComparison.Ordinal))
                throw new IOException();
            DriveType type = new DriveInfo(Path.GetPathRoot(local)).DriveType;
            if (type != DriveType.Fixed && type != DriveType.Removable) throw new IOException();
            var file = new FileInfo(Path.Combine(local, "LockIn", "map-folder.txt"));
            // Reuse the previous screenshot selection until the user saves a new one.
            if (!create && !file.Exists)
                file = new FileInfo(Path.Combine(local, "EncounterCoordinator", "map-folder.txt"));
            var dir = file.Directory;
            if (create) dir.Create();
            if ((dir.Exists && (dir.Attributes & FileAttributes.ReparsePoint) != 0) ||
                (file.Exists && (file.Attributes & FileAttributes.ReparsePoint) != 0))
                throw new IOException();
            return file;
        }

        void Choose(object sender, EventArgs args)
        {
            using (var dialog = new FolderBrowserDialog {
                Description = "Choose your local WoW Screenshots folder or the game folder containing it.",
                ShowNewFolderButton = false, RootFolder = Environment.SpecialFolder.MyComputer })
            {
                if (folder != null) dialog.SelectedPath = folder;
                if (dialog.ShowDialog(this) == DialogResult.OK && !closing) Watch(dialog.SelectedPath, true);
            }
        }

        void Watch(string input, bool remember)
        {
            var token = new object();
            MapWatcher next;
            string selected;
            try
            {
                selected = MapWatcher.Folder(input);
                if (selected == null) throw new DirectoryNotFoundException();
                next = new MapWatcher(selected, crop => Deliver(token, crop), error => Report(token, error));
            }
            catch (Exception)
            {
                Hint(watcher == null ? "Folder unavailable. Choose a local WoW Screenshots folder."
                    : "Cannot use that folder. Still watching the folder above.", Gold);
                return;
            }
            // Keep the previous selection intact if the new folder can't be watched.
            Stop();
            folder = selected;
            watcher = next;
            session = token;
            paused = false;
            UpdateState();
            Hint("Click \u201cCopy map\u201d in WoW. Wait for \u201cMap copied\u201d before pasting.", Muted);
            if (remember)
            {
                try { File.WriteAllText(FolderFile(true).FullName, folder); }
                catch (Exception) { Hint("Watching this session. Could not save the folder choice.", Gold); }
            }
        }

        void Stop()
        {
            session = null;
            if (watcher != null) watcher.Dispose();
            watcher = null;
        }

        void Toggle(object sender, EventArgs args)
        {
            if (watcher == null)
            {
                if (folder != null) Watch(folder, false);
                return;
            }
            Stop();
            paused = true;
            UpdateState();
            Hint("New screenshots are ignored until you resume.", Muted);
        }

        void UpdateState()
        {
            bool active = watcher != null;
            state.Text = active ? "Watching" : paused ? "Paused" : "Stopped";
            state.ForeColor = active ? Green : paused ? Gold : Muted;
            state.BackColor = active ? Color.FromArgb(23, 60, 50) : paused ? Color.FromArgb(64, 49, 28) : Line;
            path.Text = folder ?? "No folder selected";
            path.ForeColor = folder == null ? Muted : Light;
            pause.Enabled = folder != null;
            pause.Visible = folder != null;
            pause.Text = active ? "Pause" : "Resume";
            if (tray != null) tray.Text = "Map Clipboard \u00b7 " + state.Text;
        }

        void Hint(string text, Color color)
        {
            message.Text = text;
            message.ForeColor = color;
        }

        // The worker owns crop and disposes it immediately upon return. Synchronous
        // dispatch keeps it alive while the STA copies it. Recheck the session on
        // the UI thread in case the user paused, switched folders or closed.
        void Deliver(object token, Bitmap crop)
        {
            if (closing || !IsHandleCreated) return;
            Invoke((MethodInvoker)delegate
            {
                if (closing || session != token) return;
                MapClipboard.Copy(crop);
                if (closing || session != token) return;
                lastCopy.Text = DateTime.Now.ToString("g") + "    " + crop.Width + " \u00d7 " + crop.Height + " px";
                Hint("Map copied. Press Ctrl+V in Discord to paste.", Green);
                if (tray != null) tray.ShowBalloonTip(3000, "Map copied", "Press Ctrl+V in Discord to paste.", ToolTipIcon.Info);
            });
        }

        void Report(object token, string error)
        {
            Post(delegate
            {
                if (closing || session != token) return;
                if (error.StartsWith("Folder unavailable", StringComparison.Ordinal))
                {
                    Stop();
                    UpdateState();
                }
                Hint(error, Gold);
                if (tray != null && !Visible) tray.ShowBalloonTip(3500, "Map Clipboard", error, ToolTipIcon.Warning);
            });
        }

        void Post(MethodInvoker action)
        {
            if (closing || !IsHandleCreated) return;
            try { BeginInvoke(action); }
            catch (InvalidOperationException) { /* The form was closed before dispatch. */ }
        }

        internal void RequestOpen() { Post(Restore); }

        void Restore()
        {
            if (closing) return;
            WindowState = FormWindowState.Normal;
            if (!Visible) Show();
            Activate();
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            if (tray != null && WindowState == FormWindowState.Minimized) Hide();
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            base.OnFormClosing(e);
            if (!e.Cancel) closing = true;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && !IsDisposed)
            {
                closing = true;
                Stop();
                if (tray != null) { tray.Visible = false; tray.Dispose(); }
                if (menu != null) menu.Dispose();
                if (launcherIcon != null) launcherIcon.Dispose();
            }
            base.Dispose(disposing);
        }
    }
}
