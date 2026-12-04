// Steve AI Connect - Setup.exe
// One file to send to other people. It carries the whole tool (payload.zip, embedded resource),
// unpacks it into %LOCALAPPDATA%\SteveCADConnect\tool (per user, no admin rights) and installs everything without
// the tool's window (v1.10: app\SteveCADConnect.ps1 -Setup). Registration and the AI assistant are set up inside the CAD.
// Built by build\build-exe.ps1 with the C# compiler that ships with Windows (.NET Framework 4.x), so no extra software is needed to build or to run it.
//
// Command line (IT): Setup.exe -Connect [-Cad ...] [-Client ...]   -> unpack, then run the tool's command line and wait.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Web.Script.Serialization;
using System.Threading;
using System.Windows.Forms;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("Steve AI Connect")]
[assembly: AssemblyDescription("Cài đặt Steve AI Connect: nối ZWCAD, AutoCAD, ADSCivil với Claude, ChatGPT, Gemini")]
[assembly: AssemblyCompany("Steve Tran")]
[assembly: AssemblyProduct("Steve AI Connect")]
[assembly: AssemblyCopyright("© 2026 Steve Tran · 0987 779 228")]
[assembly: AssemblyVersion("@VERSION@.0")]
[assembly: AssemblyFileVersion("@VERSION@.0")]

static class Program
{
    const string Contact = "Steve Tran | 0987 779 228";

    // Crisp text on screens scaled 125-200 %: without this Windows stretches the windows as a picture and the text is blurred.
    // Every size below is written for 96 DPI; Fit() scales the finished form by K.
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    static float K = 1f;
    // height (96-DPI units) a text needs in a box this wide: long lines take two rows instead of being cut off
    static int TextH(string text, Font font, int width) { return (int)Math.Ceiling(TextRenderer.MeasureText(text, font, new Size((int)(width * K), 0), TextFormatFlags.WordBreak).Height / K); }
    static void Fit(Form f) { f.AutoScaleMode = AutoScaleMode.None; if (K > 1.01f) f.Scale(new SizeF(K, K)); }

    [STAThread]
    static int Main(string[] args)
    {
        try { SetProcessDPIAware(); using (var g = Graphics.FromHwnd(IntPtr.Zero)) K = g.DpiX / 96f; } catch { }
        Application.EnableVisualStyles();
        string tool = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SteveCADConnect", "tool");
        Form splash = null; Label status = null;
        try
        {
            if (args.Length == 0) { splash = MakeSplash(out status); splash.Show(); Application.DoEvents(); }
            Unpack(tool);
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            string script = Path.Combine(tool, @"app\SteveCADConnect.ps1");
            if (args.Length > 0)
            {
                // command line: pass the switches through, show the output, return its exit code
                var psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" " + JoinArgs(args));
                psi.UseShellExecute = false;
                var p = Process.Start(psi); p.WaitForExit(); return p.ExitCode;
            }
            // v1.12: the customer ticks which of the programs found on this PC to connect (nothing is ticked for them)
            status.Text = "Đang tìm phần mềm trên máy…";
            List<Dictionary<string, object>> ais;
            var found = Detect(ps, script, tool, out ais);
            splash.Hide();
            string aiPick = "";
            List<string> picked = found.Count == 0 ? new List<string>() : PickSoftware(found, ais, tool, out aiPick);
            if (found.Count > 0 && picked == null) return 0;   // cancelled
            splash.Show(); status.Text = "Đang cài đặt…"; Application.DoEvents();
            // v1.10: install without the tool's window. Progress shows here; registration and the assistant are chosen
            // later inside the CAD panel. The last line of the script is "@@DONE {json}".
            var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File \"" + script + "\" -Setup" + (picked.Count > 0 ? " -Cad " + string.Join(",", picked.ToArray()) : "") + (aiPick.Length > 0 ? " -Client " + aiPick : ""));
            si.UseShellExecute = false; si.CreateNoWindow = true; si.WorkingDirectory = tool;
            si.RedirectStandardOutput = true; si.RedirectStandardInput = true; si.StandardOutputEncoding = new UTF8Encoding(false);
            var g = Process.Start(si);
            g.StandardInput.Close();
            string done = null; var lines = new List<string>();
            var reader = new Thread(delegate()
            {
                string l;
                while ((l = g.StandardOutput.ReadLine()) != null)
                {
                    lock (lines) { if (l.StartsWith("@@DONE ")) done = l.Substring(7); else if (l.Trim().Length > 0) lines.Add(l.Trim()); }
                }
            });
            reader.IsBackground = true; reader.Start();
            DateTime end = DateTime.Now.AddMinutes(20);
            while (!g.HasExited && DateTime.Now < end)
            {
                lock (lines) if (lines.Count > 0) status.Text = lines[lines.Count - 1];
                Application.DoEvents(); Thread.Sleep(120);
            }
            if (!g.HasExited) { try { g.Kill(); } catch { } throw new Exception("Cài đặt quá lâu (hơn 20 phút). Kiểm tra mạng Internet rồi chạy lại."); }
            reader.Join(3000);
            splash.Hide();
            List<string> errs;
            lock (lines) errs = lines.FindAll(x => x.IndexOf("Lỗi", StringComparison.Ordinal) >= 0 || x.StartsWith("LỖI"));
            // the same failure is often logged twice ("Lỗi: x" by the step, "LỖI: x" by the script): show it once
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            errs = errs.FindAll(x => { string k = x.Trim(); int i = k.IndexOf(':'); if (i >= 0 && i < 8) k = k.Substring(i + 1).Trim(); return seen.Add(k); });
            ShowDone(done, g.ExitCode, errs, script, ps, aiPick);
            return 0;
        }
        catch (Exception ex)
        {
            if (splash != null) splash.Hide();
            MessageBox.Show("Không cài được Steve AI Connect:\n\n" + ex.Message + "\n\nCần hỗ trợ: " + Contact,
                "Steve AI Connect", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally { if (splash != null) splash.Close(); }
    }

    // programs found on this PC: @@DETECT [{cad,label,info,running}]; empty when the script fails (the picker is skipped)
    // also the assistants that work inside the CAD: @@AI [{id,label,installed}]
    static List<Dictionary<string, object>> Detect(string ps, string script, string tool, out List<Dictionary<string, object>> ais)
    {
        var res = new List<Dictionary<string, object>>();
        ais = new List<Dictionary<string, object>>();
        try
        {
            var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" -Detect");
            si.UseShellExecute = false; si.CreateNoWindow = true; si.WorkingDirectory = tool;
            si.RedirectStandardOutput = true; si.RedirectStandardInput = true; si.StandardOutputEncoding = new UTF8Encoding(false);
            var p = Process.Start(si); p.StandardInput.Close();
            string line, json = null, aiJson = null;
            while ((line = p.StandardOutput.ReadLine()) != null) { if (line.StartsWith("@@DETECT ")) json = line.Substring(9); else if (line.StartsWith("@@AI ")) aiJson = line.Substring(5); }
            if (aiJson != null)
                foreach (object o in new JavaScriptSerializer().Deserialize<System.Collections.ArrayList>(aiJson)) { var d = o as Dictionary<string, object>; if (d != null) ais.Add(d); }
            if (!p.WaitForExit(60000)) { try { p.Kill(); } catch { } }
            if (json == null) return res;
            var arr = new JavaScriptSerializer().Deserialize<System.Collections.ArrayList>(json);
            foreach (object o in arr) { var d = o as Dictionary<string, object>; if (d != null) res.Add(d); }
        }
        catch { }
        return res;
    }

    // the picker: one card per program found, none ticked; "Cài và kết nối" needs at least one. null = cancelled
    // v1.13.2: assistants are cards too and several can be picked (Invoke-Setup installs every one of -Client a,b)
    static List<string> PickSoftware(List<Dictionary<string, object>> found, List<Dictionary<string, object>> ais, string tool, out string aiPick)
    {
        Func<List<string>> cads; Func<string> aiIds;
        var f = BuildPicker(found, ais, tool, out cads, out aiIds);
        aiPick = "";
        if (f.ShowDialog() != DialogResult.OK) return null;
        aiPick = aiIds();
        return cads();
    }

    static readonly Color Blue = Color.FromArgb(37, 99, 235), Ink = Color.FromArgb(17, 24, 39), Muted = Color.FromArgb(107, 114, 128),
                          Line = Color.FromArgb(229, 231, 235), Navy = Color.FromArgb(15, 23, 42), Gold = Color.FromArgb(255, 196, 0);

    // badge (short text, colour) per program and assistant: plain shapes, not the vendors' logos
    static readonly Dictionary<string, object[]> Badge = new Dictionary<string, object[]> {
        { "zwcad", new object[] { "ZW", Color.FromArgb(200, 30, 45) } }, { "autocad", new object[] { "A", Color.FromArgb(220, 38, 38) } },
        { "adscivil", new object[] { "AD", Color.FromArgb(234, 88, 12) } }, { "revit", new object[] { "R", Color.FromArgb(37, 99, 235) } },
        { "office", new object[] { "O", Color.FromArgb(194, 65, 12) } },
        { "codex", new object[] { "CO", Color.FromArgb(16, 163, 127) } }, { "antigravity", new object[] { "AG", Color.FromArgb(52, 168, 83) } },
        { "claudecode", new object[] { "CL", Color.FromArgb(204, 120, 92) } } };

    // the picker window, without showing it (tests render it with DrawToBitmap). tool = the unpacked tool folder (logos)
    static Form BuildPicker(List<Dictionary<string, object>> found, List<Dictionary<string, object>> ais, string tool, out Func<List<string>> cads, out Func<string> aiIds)
    {
        var f = new Form();
        f.Text = "Steve AI Connect"; f.StartPosition = FormStartPosition.CenterScreen; f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false; f.MinimizeBox = false; f.BackColor = Color.White; f.TopMost = true;
        try { f.Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
        const int W = 620, M = 28, CW = W - 2 * M;
        // header band, the same navy and gold as the progress window
        var head = new Panel(); head.BackColor = Navy; head.SetBounds(0, 0, W, 78); f.Controls.Add(head);
        var t1 = new Label(); t1.Text = "Cài đặt Steve AI Connect"; t1.ForeColor = Color.White; t1.Font = new Font("Segoe UI Semibold", 14f); t1.SetBounds(M - 2, 14, CW, 30); head.Controls.Add(t1);
        var t2 = new Label(); t2.Text = "Chọn phần mềm CAD và trợ lý AI, rồi bấm Cài và kết nối."; t2.ForeColor = Gold; t2.Font = new Font("Segoe UI", 9.5f); t2.SetBounds(M, 46, CW, 22); head.Controls.Add(t2);
        int y = 96;

        // 1. programs: two cards a row
        var s1 = new Step(1, "Phần mềm muốn dùng với AI", "Tìm thấy trên máy này. Chọn một hoặc nhiều."); s1.SetBounds(M, y, CW - 110, 44); f.Controls.Add(s1);
        var cadCards = new List<Card>(); var keys = new List<string>();
        var all = new LinkLabel(); all.Text = "Chọn tất cả"; all.Font = new Font("Segoe UI", 9.5f); all.TextAlign = ContentAlignment.MiddleRight;
        all.LinkColor = Blue; all.ActiveLinkColor = Blue; all.LinkBehavior = LinkBehavior.HoverUnderline; all.SetBounds(W - M - 110, y + 2, 110, 22); f.Controls.Add(all);
        y += 52;
        int colW = (CW - 12) / 2, i = 0;
        foreach (var d in found)
        {
            string key = (string)d["cad"], label = (string)d["label"], info = d.ContainsKey("info") ? (string)d["info"] : "";
            var c = new Card(); c.Title = label; c.Note = info.Length > 0 && info != label ? info : "Đã cài trên máy";
            if (d.ContainsKey("running") && (bool)d["running"]) { c.Pill = "Đang mở"; c.TagColor = Color.FromArgb(22, 128, 61); }
            SetBadge(c, key, tool);
            c.SetBounds(M + (i % 2) * (colW + 12), y + (i / 2) * 64, colW, 56);
            f.Controls.Add(c); cadCards.Add(c); keys.Add(key); i++;
        }
        y += ((found.Count + 1) / 2) * 64 + 14;
        all.LinkClicked += delegate { foreach (var c in cadCards) c.Checked = true; };

        // 2. assistants: one tile each, several allowed; those already on the PC are connected anyway (shown ticked, locked)
        var aiCards = new List<Card>(); var ids = new List<string>();
        if (ais != null && ais.Count > 0)
        {
            var sep = new Panel(); sep.BackColor = Line; sep.SetBounds(M, y, CW, 1); f.Controls.Add(sep); y += 18;
            var s2 = new Step(2, "Trợ lý AI", "Chọn một hoặc nhiều. Gói miễn phí không dùng được, cần tài khoản trả phí. Bộ cài tự tải về, lần đầu mở chỉ cần đăng nhập. Không chọn thì để sau.");
            s2.SetBounds(M, y, CW, 58); f.Controls.Add(s2); y += 66;
            var note = new Dictionary<string, string> { { "codex", "Tài khoản trả phí: ChatGPT Plus trở lên" }, { "antigravity", "Tài khoản trả phí: Google AI Plus trở lên" }, { "claudecode", "Tài khoản trả phí: Claude Pro trở lên" } };
            var name = new Dictionary<string, string> { { "codex", "ChatGPT Codex" }, { "antigravity", "Antigravity (Gemini)" }, { "claudecode", "Claude Code" } };
            int n = ais.Count, tw = (CW - 12 * (n - 1)) / n, k = 0;
            foreach (var a in ais)
            {
                string id = (string)a["id"]; bool inst = a.ContainsKey("installed") && (bool)a["installed"];
                var c = new Card(); c.Tile = true; c.Title = name.ContainsKey(id) ? name[id] : (string)a["label"]; c.Note = note.ContainsKey(id) ? note[id] : "";
                SetBadge(c, id, tool);
                if (inst) { c.Checked = true; c.Locked = true; c.Pill = "Đã có"; c.TagColor = Muted; }
                c.SetBounds(M + k * (tw + 12), y, tw, 124);
                f.Controls.Add(c); aiCards.Add(c); ids.Add(id); k++;
            }
            y += 124 + 8;
        }

        // footer: light band with the buttons
        y += 14;
        var foot = new Panel(); foot.BackColor = Color.FromArgb(249, 250, 251); foot.SetBounds(0, y, W, 64); f.Controls.Add(foot);
        var fl = new Panel(); fl.BackColor = Line; fl.SetBounds(0, 0, W, 1); foot.Controls.Add(fl);
        var hint = new Label(); hint.Font = new Font("Segoe UI", 9f); hint.ForeColor = Muted; hint.SetBounds(M, 22, 250, 22); foot.Controls.Add(hint);
        var ok = new PillButton(); ok.Text = "Cài và kết nối"; ok.Primary = true; ok.SetBounds(W - M - 150 - 10 - 90, 14, 150, 36); ok.DialogResult = DialogResult.OK; foot.Controls.Add(ok); f.AcceptButton = ok;
        var no = new PillButton(); no.Text = "Hủy"; no.SetBounds(W - M - 90, 14, 90, 36); no.DialogResult = DialogResult.Cancel; foot.Controls.Add(no); f.CancelButton = no;
        EventHandler upd = delegate
        {
            int nc = 0, na = 0; foreach (var c in cadCards) if (c.Checked) nc++; foreach (var c in aiCards) if (c.Checked && !c.Locked) na++;
            ok.Enabled = nc > 0;
            hint.Text = nc == 0 ? "Chọn ít nhất một phần mềm" : "Đã chọn " + nc + " phần mềm" + (na > 0 ? ", cài " + na + " trợ lý" : "");
        };
        foreach (var c in cadCards) c.CheckedChanged += upd;
        foreach (var c in aiCards) c.CheckedChanged += upd;
        upd(null, null);
        f.ClientSize = new Size(W, y + 64);
        Fit(f);
        cads = delegate { var r = new List<string>(); for (int j = 0; j < cadCards.Count; j++) if (cadCards[j].Checked) r.Add(keys[j]); return r; };
        aiIds = delegate { var r = new List<string>(); for (int j = 0; j < aiCards.Count; j++) if (aiCards[j].Checked && !aiCards[j].Locked) r.Add(ids[j]); return string.Join(",", r.ToArray()); };
        return f;
    }

    static void SetBadge(Card c, string key, string tool)
    {
        object[] b; if (Badge.TryGetValue(key, out b)) { c.BadgeText = (string)b[0]; c.BadgeColor = (Color)b[1]; } else { c.BadgeText = key.Substring(0, 1).ToUpper(); c.BadgeColor = Blue; }
        string logo = Path.Combine(tool, @"app\logos\" + key + ".png");   // only Antigravity has one (its official logo)
        try { if (File.Exists(logo)) using (var img = Image.FromFile(logo)) c.Logo = new Bitmap(img); } catch { }
    }

    static GraphicsPath Round(RectangleF r, float rad)
    {
        var p = new GraphicsPath(); float d = rad * 2;
        p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure();
        return p;
    }

    // drawn controls: every size is in 96-DPI units; Paint scales by K, fonts are in pixels so they scale with it
    static Graphics Prep(PaintEventArgs e)
    {
        var g = e.Graphics; g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
        g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.ScaleTransform(K, K); return g;
    }
    static Font Px(float size, bool bold) { return new Font("Segoe UI" + (bold ? " Semibold" : ""), size, GraphicsUnit.Pixel); }

    // a numbered step: circle, title, one line of help (wraps)
    class Step : Control
    {
        int num; string title, help;
        public Step(int n, string t, string h) { num = n; title = t; help = h; SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); BackColor = Color.White; }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = Prep(e); float w = Width / K;
            using (var b = new SolidBrush(Blue)) g.FillEllipse(b, 0, 1, 24, 24);
            using (var fn = Px(13, true)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                g.DrawString(num.ToString(), fn, Brushes.White, new RectangleF(0, 1, 24, 24), sf);
            using (var fn = Px(15.5f, true)) using (var b = new SolidBrush(Ink)) g.DrawString(title, fn, b, 34, 1);
            using (var fn = Px(12.5f, false)) using (var b = new SolidBrush(Muted)) g.DrawString(help, fn, b, new RectangleF(34, 23, w - 34, 40));
        }
    }

    // a selectable card: badge, title, note, optional tag, check box. Tile = stacked layout for the assistants
    class Card : Control
    {
        public string Title = "", Note = "", BadgeText = "", Pill = ""; public Color BadgeColor = Blue, TagColor = Muted; public Image Logo;
        public bool Tile, Locked; bool on, hover;
        public event EventHandler CheckedChanged;
        public bool Checked { get { return on; } set { if (on == value) return; on = value; Invalidate(); if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty); } }
        public Card()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
            BackColor = Color.White; Cursor = Cursors.Hand; TabStop = true;
        }
        void Toggle() { if (!Locked) Checked = !Checked; }
        protected override void OnClick(EventArgs e) { Focus(); Toggle(); base.OnClick(e); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Space) { Toggle(); e.Handled = true; } base.OnKeyDown(e); }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = Prep(e); float w = Width / K, h = Height / K;
            Color fill = on && !Locked ? Color.FromArgb(239, 246, 255) : hover && !Locked ? Color.FromArgb(249, 250, 251) : Color.White;
            Color edge = on && !Locked ? Blue : (hover || Focused) && !Locked ? Color.FromArgb(147, 197, 253) : Line;
            using (var p = Round(new RectangleF(1, 1, w - 2, h - 2), 10)) using (var b = new SolidBrush(fill)) using (var pen = new Pen(edge, on && !Locked ? 1.6f : 1f)) { g.FillPath(b, p); g.DrawPath(pen, p); }
            float bx = 14, by = Tile ? 14 : (h - 34) / 2;
            DrawBadge(g, bx, by, 34);
            DrawCheck(g, w - 14 - 20, Tile ? 16 : (h - 20) / 2);
            using (var tf = Px(14, true)) using (var nf = Px(12, false)) using (var ib = new SolidBrush(Ink)) using (var mb = new SolidBrush(Muted))
            using (var sf = new StringFormat { Trimming = StringTrimming.EllipsisCharacter, FormatFlags = StringFormatFlags.NoWrap })
            {
                if (Tile)
                {
                    if (Pill.Length > 0) DrawTag(g, bx + 34 + 8, by + 8);
                    g.DrawString(Title, tf, ib, new RectangleF(14, 58, w - 28, 20), sf);
                    g.DrawString(Note, nf, mb, new RectangleF(14, 78, w - 28, 32));
                }
                else
                {
                    float tx = bx + 34 + 12, right = w - 14 - 20 - 10;
                    if (Pill.Length > 0) right = DrawTag(g, right, h / 2 - 19, true) - 6;
                    g.DrawString(Title, tf, ib, new RectangleF(tx, h / 2 - 19, right - tx, 20), sf);
                    g.DrawString(Note, nf, mb, new RectangleF(tx, h / 2 + 1, w - 14 - 20 - 10 - tx, 18), sf);
                }
            }
        }
        void DrawBadge(Graphics g, float x, float y, float s)
        {
            if (Logo != null) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.DrawImage(Logo, x, y, s, s); return; }
            using (var p = Round(new RectangleF(x, y, s, s), 8)) using (var b = new SolidBrush(BadgeColor)) g.FillPath(b, p);
            using (var fn = Px(BadgeText.Length > 1 ? 13 : 16, true)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                g.DrawString(BadgeText, fn, Brushes.White, new RectangleF(x, y + 0.5f, s, s), sf);
        }
        void DrawCheck(Graphics g, float x, float y)
        {
            var r = new RectangleF(x, y, 20, 20);
            using (var p = Round(r, 5))
            {
                if (on) { using (var b = new SolidBrush(Locked ? Color.FromArgb(156, 163, 175) : Blue)) g.FillPath(b, p); }
                else using (var pen = new Pen(Color.FromArgb(209, 213, 219), 1.5f)) g.DrawPath(pen, p);
            }
            if (on) using (var pen = new Pen(Color.White, 2.2f) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round })
                g.DrawLines(pen, new[] { new PointF(x + 5, y + 10.5f), new PointF(x + 8.6f, y + 14f), new PointF(x + 15, y + 6.5f) });
        }
        // a small pill; right = true: x is its right edge. Returns its left edge
        float DrawTag(Graphics g, float x, float y, bool right = false)
        {
            using (var fn = Px(11, true))
            {
                float tw = g.MeasureString(Pill, fn).Width + 10, left = right ? x - tw : x;
                using (var p = Round(new RectangleF(left, y, tw, 18), 9)) using (var b = new SolidBrush(Color.FromArgb(28, TagColor))) g.FillPath(b, p);
                using (var b = new SolidBrush(TagColor)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                    g.DrawString(Pill, fn, b, new RectangleF(left, y, tw, 18), sf);
                return left;
            }
        }
    }

    // flat rounded button; Primary = filled blue, else white with a border. Grey when disabled
    class PillButton : Button
    {
        public bool Primary; bool hover;
        public PillButton() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); Cursor = Cursors.Hand; }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.Clear(Parent != null ? Parent.BackColor : Color.White);
            var g = Prep(e); float w = Width / K, h = Height / K;
            Color fill = Primary ? (!Enabled ? Color.FromArgb(191, 197, 206) : hover ? Color.FromArgb(29, 78, 216) : Blue) : hover ? Color.FromArgb(243, 244, 246) : Color.White;
            using (var p = Round(new RectangleF(0.5f, 0.5f, w - 1, h - 1), 8)) using (var b = new SolidBrush(fill))
            {
                g.FillPath(b, p);
                if (!Primary) using (var pen = new Pen(Color.FromArgb(209, 213, 219))) g.DrawPath(pen, p);
            }
            using (var fn = Px(13.5f, true)) using (var b = new SolidBrush(Primary ? Color.White : Ink)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                g.DrawString(Text, fn, b, new RectangleF(0, 0, w, h), sf);
        }
    }

    static void Unpack(string tool)
    {
        Directory.CreateDirectory(tool);
        // fresh copy of the program folders; the user's data (settings, API key, workspace) lives elsewhere
        foreach (string d in new[] { "app", "CAD", "server", "templates" })
        {
            string p = Path.Combine(tool, d);
            try { if (Directory.Exists(p)) Directory.Delete(p, true); } catch { /* in use: files are overwritten below */ }
        }
        string bin = Path.Combine(tool, "chat");
        if (Directory.Exists(bin)) foreach (string f in Directory.GetFiles(bin, "*.old-*", SearchOption.AllDirectories)) try { File.Delete(f); } catch { }
        string root = Path.GetFullPath(tool).TrimEnd('\\') + "\\";
        using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
        using (var zip = new ZipArchive(s, ZipArchiveMode.Read))
        {
            foreach (ZipArchiveEntry e in zip.Entries)
            {
                string dest = Path.GetFullPath(Path.Combine(root, e.FullName.Replace('/', '\\')));
                if (!dest.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;   // never write outside the tool folder
                if (e.Name.Length == 0) { Directory.CreateDirectory(dest); continue; }
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                try { e.ExtractToFile(dest, true); }
                catch (IOException)
                {
                    // the chat window is open: a loaded exe / dll cannot be overwritten, but it can be renamed
                    File.Move(dest, dest + ".old-" + Guid.NewGuid().ToString("N"));
                    e.ExtractToFile(dest, true);
                }
            }
        }
    }

    // the end: what was found, a button per CAD to start it, and where to go next (inside the CAD)
    static void ShowDone(string json, int code, List<string> errs, string script, string ps, string aiPick)
    {
        var cads = new List<Dictionary<string, object>>(); string ver = ""; int nAi = 0;
        try
        {
            var r = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json ?? "{}");
            if (r.ContainsKey("version")) ver = (string)r["version"];
            var a = r.ContainsKey("cads") ? r["cads"] as System.Collections.ArrayList : null;
            if (a != null) foreach (object o in a) { var d = o as Dictionary<string, object>; if (d != null) cads.Add(d); }
            var k = r.ContainsKey("clients") ? r["clients"] as System.Collections.ArrayList : null;
            if (k != null) nAi = k.Count;
        }
        catch { }
        var f = new Form();
        f.Text = "Steve AI Connect " + ver; f.StartPosition = FormStartPosition.CenterScreen; f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false; f.MinimizeBox = false; f.BackColor = Color.White; f.TopMost = true;
        try { f.Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
        int y = 18;
        bool ok = code == 0 && json != null && errs.Count == 0;
        var h = new Label(); h.Font = new Font("Segoe UI Semibold", 13f); h.AutoSize = false; h.SetBounds(22, y, 460, 30);
        h.Text = ok ? "✓  Đã cài xong" : "Đã cài, có lỗi cần xem";
        h.ForeColor = ok ? Color.FromArgb(22, 128, 61) : Color.FromArgb(180, 83, 9); f.Controls.Add(h); y += 38;
        string msg; bool hasRevit = false, hasOffice = false, hasCad = false;
        foreach (var c0 in cads) { string k = (string)c0["cad"]; if (k == "revit") hasRevit = true; else if (k == "office") hasOffice = true; else hasCad = true; }
        if (cads.Count == 0) msg = "Chưa có phần mềm nào được chọn, hoặc máy chưa có ZWCAD, AutoCAD, ADSCivil, Revit. Chạy lại file cài này khi đã chọn phần mềm.";
        else msg = (hasCad ? "Mở CAD, sang tab Steve AI trên ribbon rồi bấm Steve AI (hoặc gõ lệnh AI).\n" : "") +
                   (nAi > 0 ? "Lần đầu: đăng ký (miễn phí) ngay trong khung chat." : "Lần đầu: đăng ký (miễn phí) và chọn trợ lý AI cần cài, ngay trong khung chat.") +
                   (aiPick.Length > 0 ? "\nLần đầu mở trợ lý: đăng nhập tài khoản. Màn hình đăng nhập bằng tiếng Anh; dòng chữ vàng bên dưới khung chat dịch sang tiếng Việt và chỉ cần bấm gì." : "") +
                   (hasCad ? "\nCAD đang mở thì lưu bản vẽ, đóng hẳn rồi mở lại." : "") +
                   (hasRevit ? "\n\nRevit: chưa có khung chat trong Revit. Dùng Claude Code hoặc Codex bên ngoài; lần đầu mở Revit hãy chọn Always Load cho add-in Steve AI." : "") +
                   (hasOffice ? "\n\nOffice: trong Claude Code hoặc Codex, nhờ AI đọc, tạo, sửa file Word, Excel, PowerPoint (thư mục Tài liệu, Desktop, Downloads; thư mục khác thì AI mở hộp thoại để bạn chọn)." : "");
        if (errs.Count > 0) msg += "\n\n⚠ " + string.Join("\n⚠ ", errs.GetRange(0, Math.Min(3, errs.Count)).ToArray()) + "\nCần hỗ trợ: " + Contact;
        var m = new Label(); m.Font = new Font("Segoe UI", 10f); m.AutoSize = false; m.Text = msg;
        int mh = TextH(msg, m.Font, 430) + 16;   // a little narrower than the label: the label wraps a bit earlier than the measure
        m.SetBounds(22, y, 460, mh); f.Controls.Add(m); y += mh + 10;
        foreach (var c in cads)
        {
            string cad = (string)c["cad"], label = (string)c["label"];
            if (cad == "office") continue;   // files: nothing to open
            var b = new Button(); b.Text = "Mở " + label; b.Font = new Font("Segoe UI", 10f); b.SetBounds(22, y, 460, 36);
            b.FlatStyle = FlatStyle.Flat; b.BackColor = Color.FromArgb(0, 104, 236); b.ForeColor = Color.White; b.FlatAppearance.BorderSize = 0;
            b.Click += delegate
            {
                try
                {
                    var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\" -Launch " + cad + " -CadVersion \"" + label.Replace("\"", "") + "\"");
                    si.UseShellExecute = false; si.CreateNoWindow = true; si.RedirectStandardInput = true;
                    Process.Start(si).StandardInput.Close();
                }
                catch (Exception ex) { MessageBox.Show(ex.Message, "Steve AI Connect"); }
                f.Close();
            };
            f.Controls.Add(b); y += 42;
        }
        var close = new Button(); close.Text = "Đóng"; close.Font = new Font("Segoe UI", 10f); close.SetBounds(382, y + 4, 100, 32);
        close.Click += delegate { f.Close(); }; f.Controls.Add(close); f.CancelButton = close;
        f.ClientSize = new Size(504, y + 50);
        Fit(f);
        Application.Run(f);
    }

    static string JoinArgs(string[] args)
    {
        var parts = new string[args.Length];
        for (int i = 0; i < args.Length; i++)
            parts[i] = (args[i].IndexOfAny(new[] { ' ', '\t', '"' }) >= 0) ? "\"" + args[i].Replace("\"", "\\\"") + "\"" : args[i];
        return string.Join(" ", parts);
    }

    static Form MakeSplash(out Label status)
    {
        var f = new Form();
        f.FormBorderStyle = FormBorderStyle.None; f.StartPosition = FormStartPosition.CenterScreen;
        f.ShowInTaskbar = true; f.Text = "Steve AI Connect"; f.TopMost = true;
        f.BackColor = Color.FromArgb(15, 23, 42);
        f.ClientSize = new Size(440, 120);
        try { f.Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
        var t1 = new Label(); t1.Text = "Steve AI Connect"; t1.ForeColor = Color.White; t1.Font = new Font("Segoe UI Semibold", 14f);
        t1.SetBounds(24, 18, 400, 32); t1.BackColor = Color.Transparent;
        var t2 = new Label(); t2.Text = "Đang cài đặt…"; t2.ForeColor = Color.FromArgb(255, 196, 0);
        t2.Font = new Font("Segoe UI", 10f); t2.SetBounds(26, 56, 400, 24); t2.BackColor = Color.Transparent;
        var bar = new ProgressBar(); bar.Style = ProgressBarStyle.Marquee; bar.MarqueeAnimationSpeed = 30; bar.SetBounds(26, 90, 388, 8);
        f.Controls.Add(t1); f.Controls.Add(t2); f.Controls.Add(bar);
        status = t2;
        Fit(f);
        return f;
    }
}
