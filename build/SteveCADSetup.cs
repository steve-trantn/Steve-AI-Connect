// Steve AI Connect - Setup.exe
// One file to send to other people. It carries the whole tool (payload.zip, embedded resource),
// unpacks it into %LOCALAPPDATA%\SteveCADConnect\tool (per user, no admin rights) and installs everything without
// the tool's window (v1.10: app\SteveCADConnect.ps1 -Setup). Registration and the AI assistant are set up inside the CAD.
// Built by build\build-exe.ps1 with the C# compiler that ships with Windows (.NET Framework 4.x), so no extra software is needed to build or to run it.
//
// Without arguments nothing is unpacked, written or downloaded before the person presses "Cài đặt" (and accepted the terms of use,
// app\dieu-khoan.txt, asked once per version): the programs are looked up by scripts that run from memory.
// Command line (IT): Setup.exe -Connect [-Cad ...] [-Client ...] [-AcceptEula]   -> unpack, then run the tool's command line and wait.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Linq;
using System.IO.Compression;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Threading;
using System.Windows.Forms;
using System.Runtime.InteropServices;
using SteveCad;   // app\ui.cs: the drawn controls, the same as in the tool's window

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
            if (args.Length > 0) Unpack(tool);
            string ps = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
            string script = Path.Combine(tool, @"app\SteveCADConnect.ps1");
            if (args.Length > 0)
            {
                // command line: pass the switches through, show the output, return its exit code
                var psi = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\" " + JoinArgs(args));
                psi.UseShellExecute = false;
                var p = Process.Start(psi); p.WaitForExit(); return p.ExitCode;
            }
            // the programs found on this PC are switched on already: one click on "Cài đặt" is enough
            status.Text = "Đang tìm phần mềm trên máy…";
            List<Dictionary<string, object>> ais = null, found = null;
            while (true)
            {
                Background(delegate { found = Detect(ps, tool, out ais); });
                splash.Hide();
                if (found != null) break;   // null = the search itself failed, which is not "no CAD on this PC"
                if (MessageBox.Show("Chưa kiểm tra được phần mềm trên máy.\n\nBấm Retry để thử lại. Vẫn không được thì liên hệ: " + Contact, "Steve AI Connect", MessageBoxButtons.RetryCancel, MessageBoxIcon.Warning) != DialogResult.Retry) return 0;
                splash.Show();
            }
            string eula = PayloadText("app/dieu-khoan.txt"); bool ask = SavedEula() != EulaVersion(eula);
            string aiPick; bool report;
            List<string> picked = PickSoftware(found, ais, tool, ask ? eula : null, out aiPick, out report);
            if (picked == null) return 0;   // "Thoát": this PC is as it was
            splash.Show(); status.Text = "Đang cài đặt…"; Application.DoEvents();
            Background(delegate { Unpack(tool); });
            string more = ask ? " -AcceptEula -ErrorReports " + (report ? "on" : "off") : "";
            // v1.10: install without the tool's window. Progress shows here; registration and the assistant are chosen
            // later inside the CAD panel. The last line of the script is "@@DONE {json}".
            var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File \"" + script + "\" -Setup" + (picked.Count > 0 ? " -Cad " + string.Join(",", picked.ToArray()) : "") + (aiPick.Length > 0 ? " -Client " + aiPick : "") + more);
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
                Application.DoEvents(); Thread.Sleep(20);
            }
            if (!g.HasExited) { try { g.Kill(); } catch { } throw new Exception("Cài đặt quá lâu (hơn 20 phút). Kiểm tra mạng Internet rồi chạy lại."); }
            reader.Join(3000);
            splash.Hide();
            List<string> errs;
            lock (lines) errs = lines.FindAll(x => x.IndexOf("Lỗi", StringComparison.Ordinal) >= 0 || x.StartsWith("LỖI"));
            // the same failure is often logged twice ("Lỗi: x" by the step, "LỖI: x" by the script): show it once
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            errs = errs.FindAll(x => { string k = x.Trim(); int i = k.IndexOf(':'); if (i >= 0 && i < 8) k = k.Substring(i + 1).Trim(); return seen.Add(k); });
            ShowDone(done, g.ExitCode, errs, tool, ps);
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

    // slow work beside the window, so the moving line keeps moving; an error is thrown here
    static void Background(ThreadStart work)
    {
        Exception err = null;
        var t = new Thread(delegate() { try { work(); } catch (Exception ex) { err = ex; } }); t.IsBackground = true; t.Start();
        while (!t.Join(15)) Application.DoEvents();
        if (err != null) throw new Exception(err.Message, err);
    }

    // ---------- payload, read without unpacking ----------
    static byte[] PayloadBytes(string name)
    {
        using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
        using (var zip = new ZipArchive(s, ZipArchiveMode.Read))
            foreach (ZipArchiveEntry e in zip.Entries)
                if (string.Equals(e.FullName.Replace('\\', '/'), name, StringComparison.OrdinalIgnoreCase))
                    using (var i = e.Open()) using (var m = new MemoryStream()) { i.CopyTo(m); return m.ToArray(); }
        return null;
    }
    static string PayloadText(string name) { var b = PayloadBytes(name); if (b == null) throw new Exception("File cài thiếu " + name + ". Tải lại file cài."); return new StreamReader(new MemoryStream(b), Encoding.UTF8).ReadToEnd(); }
    static string EulaVersion(string text) { var m = Regex.Match(text, @"^[^\n]*\n[^\n:]*:\s*(\S+)"); return m.Success ? m.Groups[1].Value : ""; }
    static string SavedEula()
    {
        try
        {
            string f = Path.Combine(Environment.GetEnvironmentVariable("LOCALAPPDATA"), @"SteveCADConnect\settings.json");
            object v; return File.Exists(f) && new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(File.ReadAllText(f)).TryGetValue("EulaVersion", out v) ? Convert.ToString(v) : null;
        }
        catch { return null; }
    }
    // app\core.ps1 with the scripts it loads put in their place, so that it can run without files
    static string InlineScript(string name, string tool)
    {
        string t = Regex.Replace(PayloadText("app/" + name), @"(?m)^\. \(Join-Path \$PSScriptRoot '([\w-]+\.ps1)'\).*$", m => InlineScript(m.Groups[1].Value, tool));
        return t.Replace("$PSScriptRoot", "'" + Path.Combine(tool, "app").Replace("'", "''") + "'");
    }

    // programs found on this PC: @@DETECT [{cad,label,info,running,icon}]; null when the script fails. Runs from memory (stdin), writes nothing.
    // also the assistants that work inside the CAD: @@AI [{id,label,installed,icon}]. icon = the exe or png that has it
    static List<Dictionary<string, object>> Detect(string ps, string tool, out List<Dictionary<string, object>> ais)
    {
        var res = new List<Dictionary<string, object>>();
        ais = new List<Dictionary<string, object>>();
        try
        {
            string code = InlineScript("core.ps1", tool) + "\nfunction Export-LogoPng([string]$key, [string]$source) { return $source }\n" +
                "$out = New-Object IO.StreamWriter ([Console]::OpenStandardOutput()), (New-Object Text.UTF8Encoding $false)\n" +
                "$out.WriteLine('@@DETECT ' + (ConvertTo-Json -InputObject @(Get-DetectedSoftware) -Compress))\n" +
                "$out.WriteLine('@@AI ' + (ConvertTo-Json -InputObject @(Get-DetectedAi) -Compress)); $out.Flush()\n";
            var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command \"$r = New-Object IO.StreamReader ([Console]::OpenStandardInput()), ([Text.Encoding]::UTF8); . ([scriptblock]::Create($r.ReadToEnd()))\"");
            si.UseShellExecute = false; si.CreateNoWindow = true; si.WorkingDirectory = Environment.SystemDirectory;
            si.RedirectStandardOutput = true; si.RedirectStandardInput = true; si.StandardOutputEncoding = new UTF8Encoding(false);
            var p = Process.Start(si);
            byte[] cb = new UTF8Encoding(false).GetBytes(code); p.StandardInput.BaseStream.Write(cb, 0, cb.Length); p.StandardInput.Close();
            string line, json = null, aiJson = null;
            while ((line = p.StandardOutput.ReadLine()) != null) { if (line.StartsWith("@@DETECT ")) json = line.Substring(9); else if (line.StartsWith("@@AI ")) aiJson = line.Substring(5); }
            if (aiJson != null)
                foreach (object o in new JavaScriptSerializer().Deserialize<System.Collections.ArrayList>(aiJson)) { var d = o as Dictionary<string, object>; if (d != null) ais.Add(d); }
            if (!p.WaitForExit(60000)) { try { p.Kill(); } catch { } }
            if (json == null) return null;
            var arr = new JavaScriptSerializer().Deserialize<System.Collections.ArrayList>(json);
            foreach (object o in arr) { var d = o as Dictionary<string, object>; if (d != null) res.Add(d); }
        }
        catch { return null; }
        return res;
    }

    // the picker: every program found is on, one button. null = cancelled
    // v1.13.2: several assistants can be picked (Invoke-Setup installs every one of -Client a,b)
    static List<string> PickSoftware(List<Dictionary<string, object>> found, List<Dictionary<string, object>> ais, string tool, string eula, out string aiPick, out bool report)
    {
        Func<List<string>> cads; Func<string> aiIds; Func<bool> rep;
        var f = BuildPicker(found, ais, tool, eula, out cads, out aiIds, out rep);
        aiPick = ""; report = false;
        if (f.ShowDialog() != DialogResult.OK) return null;
        aiPick = aiIds(); report = rep();
        return cads();
    }

    static readonly Color Blue = Color.FromArgb(29, 78, 216), Ink = Color.FromArgb(17, 24, 39), Muted = Color.FromArgb(90, 98, 110), Green = Color.FromArgb(22, 140, 70);
    static void InitSkin()   // the light theme of the tool's window
    {
        Skin.K = K; Skin.Page = Skin.Surface = Color.White; Skin.Line = Color.FromArgb(222, 226, 232); Skin.Hover = Color.FromArgb(248, 250, 252);
        Skin.Text = Ink; Skin.Muted = Muted; Skin.Faint = Color.FromArgb(150, 157, 167); Skin.Accent = Blue; Skin.AccentHover = Color.FromArgb(30, 64, 175);
        Skin.Soft = Color.FromArgb(239, 245, 255); Skin.OnAccent = Color.White; Skin.Green = Green; Skin.Disabled = Color.FromArgb(222, 226, 232);
        Skin.Name = Px(12 * K, false); Skin.Button = Px(16.5f * K, true);
    }
    static Form NewForm(string title)
    {
        InitSkin();
        var f = new Form(); f.Text = title; f.StartPosition = FormStartPosition.CenterScreen; f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false; f.MinimizeBox = false; f.BackColor = Color.White; f.TopMost = true;
        try { f.Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
        return f;
    }
    // the brand panel on the left of the install window: what this is, version
    const int Side = 236;
    static void AddSide(Form f, int height)
    {
        var p = new Panel(); p.Name = "side"; p.BackColor = Color.FromArgb(15, 32, 68); p.SetBounds(0, 0, Side, height);
        var logo = new PictureBox(); logo.SetBounds(28, 32, 60, 60); logo.SizeMode = PictureBoxSizeMode.Zoom; try { logo.Image = Image.FromStream(new MemoryStream(PayloadBytes("app/logos/steve.png"))); } catch { } p.Controls.Add(logo);
        Color soft = Color.FromArgb(186, 201, 228); int y = 110;
        SideText(p, "Steve AI Connect", Lb(19, true), Color.White, y, 28); y += 30;
        var v = Assembly.GetExecutingAssembly().GetName().Version;
        SideText(p, "Phiên bản " + v.ToString(3), Lb(12.5f, false), soft, y, 20); y += 38;
        SideText(p, "Ra lệnh cho CAD bằng tiếng Việt, AI làm ngay trên bản vẽ của bạn.", Lb(13.5f, false), Color.White, y, 62); y += 76;
        foreach (string t in new string[] { "Miễn phí, không cần đăng ký", "Đọc, vẽ, sửa, bóc khối lượng", "Sai thì hoàn tác bằng UNDO" }) { SideText(p, "✓  " + t, Lb(12.5f, false), soft, y, 20); y += 25; }
        f.Controls.Add(p);
    }
    static void SideText(Panel p, string text, Font font, Color color, int y, int h)
    {
        var l = new Label(); l.Text = text; l.Font = font; l.ForeColor = color; l.UseMnemonic = false; l.SetBounds(25, y, Side - 34, h); p.Controls.Add(l);
    }
    static Label Text(Form f, string text, Font font, Color color, int x, int y, int w, int h, ContentAlignment align = ContentAlignment.TopLeft)
    {
        var l = new Label(); l.Text = text; l.Font = font; l.ForeColor = color; l.TextAlign = align; l.UseMnemonic = false; l.SetBounds(x, y, w, h); f.Controls.Add(l); return l;
    }

    // badge (short text, colour) per program and assistant: plain shapes, not the vendors' logos
    static readonly Dictionary<string, object[]> Badge = new Dictionary<string, object[]> {
        { "zwcad", new object[] { "ZW", Color.FromArgb(200, 30, 45) } }, { "autocad", new object[] { "A", Color.FromArgb(220, 38, 38) } },
        { "adscivil", new object[] { "AD", Color.FromArgb(234, 88, 12) } }, { "revit", new object[] { "R", Color.FromArgb(37, 99, 235) } },
        { "codex", new object[] { "CO", Color.FromArgb(16, 163, 127) } }, { "antigravity", new object[] { "AG", Color.FromArgb(52, 168, 83) } },
        { "claudecode", new object[] { "CL", Color.FromArgb(204, 120, 92) } } };

    // eula = the terms to accept on this screen, null when this version was accepted before
    // the picker window, without showing it (tests render it with DrawToBitmap). tool = the unpacked tool folder (logos)
    static int Low = 0;   // tests: height of a small screen, in 96-DPI units
    static Form BuildPicker(List<Dictionary<string, object>> found, List<Dictionary<string, object>> ais, string tool, string eula, out Func<List<string>> cads, out Func<string> aiIds, out Func<bool> report)
    {
        var f = NewForm("Cài đặt Steve AI Connect");
        const int W = Side + 560, M = Side + 32, CW = 496, Tile = 92, Gap = 9;
        var tip = new ToolTip(); tip.AutoPopDelay = 15000;
        int avail = (Low > 0 ? Low : (int)(Screen.PrimaryScreen.WorkingArea.Height / K)) - 40;   // 40 = the title bar
        bool low = eula != null && avail < 612; int tileH = low ? 68 : Tile;                      // low screen (1366x768 at 125 %): flatter tiles, the button stays visible
        int y = low ? 12 : 24;
        Text(f, "Kết nối với phần mềm", Lb(13.5f, true), Ink, M - 2, y, CW, 22); y += 28;
        var cadChips = new List<Chip>(); int x = M;
        foreach (var d in found)
        {
            string key = (string)d["cad"], label = (string)d["label"], info = d.ContainsKey("info") ? (string)d["info"] : "";
            var c = NewChip(key, ShortName.ContainsKey(key) ? ShortName[key] : label, tool, d.ContainsKey("icon") ? (string)d["icon"] : "");
            c.Checked = true;
            tip.SetToolTip(c, (info.Length > 0 ? info : label) + (d.ContainsKey("running") && (bool)d["running"] ? "\nĐang mở" : ""));
            c.Flat = low; c.SetBounds(x, y, Tile, tileH); x += Tile + Gap; f.Controls.Add(c); cadChips.Add(c);
        }
        y += tileH + (low ? 10 : 18);

        // assistants: those on the PC are connected anyway (on, locked); none there: Claude Code is on, so one click ends with a working assistant
        var aiChips = new List<Chip>();
        var need = new Dictionary<string, string> { { "codex", "tài khoản ChatGPT trả phí (Plus/Pro)" }, { "antigravity", "tài khoản Google trả phí (Google AI Plus trở lên)" }, { "claudecode", "tài khoản Claude trả phí" } };
        if (ais != null && ais.Count > 0)
        {
            Text(f, "Trợ lý AI", Lb(13.5f, true), Ink, M - 2, y, CW, 22); y += 28; x = M; bool any = false;
            foreach (var a in ais)
            {
                string id = (string)a["id"]; bool inst = a.ContainsKey("installed") && (bool)a["installed"]; any |= inst;
                var c = NewChip(id, ShortName.ContainsKey(id) ? ShortName[id] : (string)a["label"], tool, a.ContainsKey("icon") ? (string)a["icon"] : "");
                c.Checked = inst; c.Locked = inst;
                tip.SetToolTip(c, inst ? "Đã có trên máy, sẽ được nối." : "Bộ cài tự tải về. Cần " + (need.ContainsKey(id) ? need[id] : "tài khoản trả phí") + ".");
                c.Flat = low; c.SetBounds(x, y, Tile, tileH); x += Tile + Gap; f.Controls.Add(c); aiChips.Add(c);
            }
            if (!any) { var c = aiChips.Find(q => q.Key == "claudecode"); if (c != null) c.Checked = true; }
            y += tileH + (low ? 4 : 8);
            Text(f, "Trợ lý AI dùng tài khoản trả phí của hãng: ChatGPT Plus, Google AI Plus hoặc Claude Pro trở lên.", Lb(12, false), Muted, M - 2, y, CW + 4, 34); y += 34 + (eula == null ? 10 : 8);
        }

        CheckBox agree = null, rp = null;
        if (eula != null)
        {
            Text(f, "Điều khoản sử dụng", Lb(13.5f, true), Ink, M - 2, y, CW, 22); y += 26;
            // as high as this screen allows: everything else below needs about 190
            int room = avail - y - (low ? 142 : 190), th = Math.Max(64, Math.Min(128, room));
            var edge = new Panel(); edge.BackColor = Skin.Line; edge.SetBounds(M, y, CW, th); f.Controls.Add(edge);
            var inner = new Panel(); inner.BackColor = Skin.Hover; inner.SetBounds(1, 1, CW - 2, th - 2); edge.Controls.Add(inner);
            var tb = new TextBox(); tb.Name = "terms"; tb.Multiline = true; tb.ReadOnly = true; tb.ScrollBars = ScrollBars.Vertical; tb.BorderStyle = BorderStyle.None; tb.BackColor = Skin.Hover; tb.ForeColor = Ink;
            tb.Font = Lb(12.5f, false); tb.Text = Regex.Replace(eula, "\r?\n", "\r\n"); tb.AccessibleName = "Điều khoản sử dụng"; tb.SetBounds(10, 7, CW - 13, th - 15); inner.Controls.Add(tb);
            f.Shown += delegate { Win.ScrollTo(tb, "TÓM TẮT"); };
            y += th + (low ? 6 : 10);
            agree = Tick(f, "Tôi đã đọc và đồng ý với điều khoản sử dụng", M, y, CW); agree.Name = "agree"; y += 26;
            rp = Tick(f, "Gửi báo lỗi ẩn danh để sửa lỗi nhanh hơn (không bắt buộc)", M, y, CW); rp.Name = "report"; y += 30;
        }

        if (!low) { Text(f, "Cài cho tài khoản Windows này, không cần quyền quản trị. Cần khoảng 350 MB trống, chưa kể trợ lý AI.", Lb(12, false), Muted, M - 2, y, CW + 4, 34); y += 40; }
        // footer: what happens next on the left, the two buttons on the right
        var rule = new Panel(); rule.BackColor = Skin.Line; rule.SetBounds(Side, y, W - Side, 1); f.Controls.Add(rule); y += 15;
        var ok = new MainButton(); ok.Text = "Cài đặt"; ok.SetBounds(M + CW - 150, y, 150, 44); ok.DialogResult = DialogResult.OK; f.Controls.Add(ok); f.AcceptButton = ok; f.ActiveControl = ok;
        var quit = new Button(); quit.Name = "quit"; quit.Text = "Thoát"; quit.Font = Lb(13.5f, false); quit.ForeColor = Ink; quit.BackColor = Color.White; quit.FlatStyle = FlatStyle.Flat; quit.FlatAppearance.BorderColor = Skin.Line;
        quit.SetBounds(M + CW - 150 - 10 - 84, y, 84, 44); quit.DialogResult = DialogResult.Cancel; f.Controls.Add(quit); f.CancelButton = quit;   // Esc
        var hint = Text(f, "", Lb(12.5f, false), Muted, M - 2, y - 5, CW - 150 - 10 - 84 - 10, 54, ContentAlignment.MiddleLeft);
        y += 44 + 15;
        if (agree != null) f.ActiveControl = agree;
        EventHandler upd = delegate
        {
            bool any = cadChips.Exists(c => c.Checked);
            ok.Enabled = any && (agree == null || agree.Checked);
            var inst = aiChips.FindAll(c => c.Checked && !c.Locked);
            hint.Text = found.Count == 0 ? "Chưa thấy ZWCAD, AutoCAD, ADSCivil, Revit. Cài CAD rồi chạy lại."
                : !any ? "Chọn ít nhất một phần mềm."
                : agree != null && !agree.Checked ? "Tích ô đồng ý để tiếp tục."
                : inst.Count > 0 ? "Sẽ tự cài thêm " + string.Join(", ", inst.ConvertAll(c => c.Text).ToArray()) + "."
                : aiChips.Count > 0 && !aiChips.Exists(c => c.Checked) ? "Chọn trợ lý AI sau, trong khung chat của CAD." : "Tự cài và nối. Lần đầu khoảng 1-3 phút.";
        };
        foreach (var c in cadChips) c.CheckedChanged += upd;
        foreach (var c in aiChips) c.CheckedChanged += upd;
        if (agree != null) agree.CheckedChanged += upd;
        upd(null, null);
        AddSide(f, y); f.ClientSize = new Size(W, y);
        Fit(f);
        cads = delegate { return cadChips.FindAll(c => c.Checked).ConvertAll(c => c.Key); };
        aiIds = delegate { return string.Join(",", aiChips.FindAll(c => c.Checked && !c.Locked).ConvertAll(c => c.Key).ToArray()); };
        report = delegate { return rp != null && rp.Checked; };
        return f;
    }
    static CheckBox Tick(Form f, string text, int x, int y, int w)
    {
        var c = new CheckBox(); c.Text = text; c.Font = Lb(13, false); c.ForeColor = Ink; c.UseMnemonic = false; c.SetBounds(x + 1, y, w, 22); f.Controls.Add(c); return c;
    }
    static readonly Dictionary<string, string> ShortName = new Dictionary<string, string> { { "zwcad", "ZWCAD" }, { "autocad", "AutoCAD" }, { "adscivil", "ADSCivil" }, { "revit", "Revit" },
        { "codex", "ChatGPT" }, { "antigravity", "Antigravity" }, { "claudecode", "Claude Code" } };

    // logo = the program's own icon; else app\logos\<key>.png of the payload; else a letter badge
    static Chip NewChip(string key, string name, string tool, string icon)
    {
        var c = new Chip(); c.Key = key; c.Text = name;
        int n = (int)(34 * K);
        try { if (!string.IsNullOrEmpty(icon) && File.Exists(icon)) c.Logo = Win.IconOf(icon, n); } catch { }
        try { if (c.Logo == null) { var png = PayloadBytes("app/logos/" + key + ".png"); if (png != null) c.Logo = new Bitmap(Image.FromStream(new MemoryStream(png)), n, n); } } catch { }
        if (c.Logo != null) return c;
        object[] b; if (!Badge.TryGetValue(key, out b)) b = new object[] { key.Substring(0, 1).ToUpper(), Blue };
        var bmp = new Bitmap(n, n);
        using (var g = Graphics.FromImage(bmp)) using (var p = Skin.Round(new RectangleF(0, 0, n, n), 8 * K)) using (var br = new SolidBrush((Color)b[1]))
        using (var fn = Px(14 * K, true)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
        { Skin.Prep(g); g.TextRenderingHint = TextRenderingHint.AntiAlias; g.FillPath(br, p); g.DrawString((string)b[0], fn, Brushes.White, new RectangleF(0, 0, n, n), sf); }
        c.Logo = bmp; return c;
    }

    // Px: real pixels, for drawn controls. Lb: a size at 96 DPI, for labels and links; whole pixels, a fraction makes the letters stand apart
    static Font Lb(float size, bool bold) { return Px((float)Math.Round(size * K), bold); }
    static Font Px(float size, bool bold) { return new Font("Segoe UI" + (bold ? " Semibold" : ""), size, GraphicsUnit.Pixel); }

    // The new files are complete on the disk before anything of the old version moves; when a step fails the old version is put back.
    // A loaded exe / dll (chat window open) cannot be overwritten or deleted, but it can be moved.
    static void Unpack(string tool)
    {
        tool = Path.GetFullPath(tool).TrimEnd('\\'); string home = Path.GetDirectoryName(tool), id = Guid.NewGuid().ToString("N"), stage = tool + ".new-" + id, old = tool + ".old-" + id;
        Directory.CreateDirectory(tool);
        foreach (string d in Directory.GetDirectories(home, Path.GetFileName(tool) + ".*")) if (Regex.IsMatch(d, @"\.(new|old)-[0-9a-f]{32}$")) try { Directory.Delete(d, true); } catch { }   // left by an earlier run
        string bin = Path.Combine(tool, "chat");
        if (Directory.Exists(bin)) foreach (string f in Directory.GetFiles(bin, "*.old-*", SearchOption.AllDirectories)) try { File.Delete(f); } catch { }
        var moved = new List<string[]>();   // { file, its old version or null }
        try
        {
            var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            using (Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            using (var zip = new ZipArchive(s, ZipArchiveMode.Read))
                foreach (ZipArchiveEntry e in zip.Entries)
                {
                    string to = Path.GetFullPath(Path.Combine(stage, e.FullName.Replace('/', '\\')));
                    if (!to.StartsWith(stage + "\\", StringComparison.OrdinalIgnoreCase)) continue;   // never write outside the tool folder
                    if (e.Name.Length == 0) { Directory.CreateDirectory(to); continue; }
                    Directory.CreateDirectory(Path.GetDirectoryName(to)); e.ExtractToFile(to, true); names.Add(to.Substring(stage.Length + 1));
                }
            foreach (string n in names)
            {
                string dest = Path.Combine(tool, n), bak = Path.Combine(old, n);
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                if (File.Exists(dest)) { Directory.CreateDirectory(Path.GetDirectoryName(bak)); File.Move(dest, bak); moved.Add(new[] { dest, bak }); } else moved.Add(new[] { dest, null });
                File.Move(Path.Combine(stage, n), dest);
            }
        }
        catch
        {
            for (int i = moved.Count - 1; i >= 0; i--) try { if (File.Exists(moved[i][0])) File.Delete(moved[i][0]); if (moved[i][1] != null) File.Move(moved[i][1], moved[i][0]); } catch { }
            throw;
        }
        finally { try { Directory.Delete(stage, true); } catch { } }
        // files of the old version that the new one no longer has; the user's data (settings, API key, workspace) lives elsewhere
        var keep = new HashSet<string>(moved.ConvertAll(m => m[0]), StringComparer.OrdinalIgnoreCase);
        foreach (string d in new[] { "app", "CAD", "server", "templates" })
        {
            string p = Path.Combine(tool, d); if (!Directory.Exists(p)) continue;
            foreach (string f in Directory.GetFiles(p, "*", SearchOption.AllDirectories)) if (!keep.Contains(f)) try { File.Delete(f); } catch { }
        }
        try { if (Directory.Exists(old)) Directory.Delete(old, true); } catch { }   // a loaded dll stays until the next install
    }

    // the end: one sentence, one button that starts the first CAD, the other CADs as quiet links
    // closing the final window opens the assistant for the first time (Tag = "ai"); the CAD loads its tab by itself when it starts
    static void ShowDone(string json, int code, List<string> errs, string tool, string ps)
    {
        var f = BuildDone(json, code, errs); Application.Run(f);
        if ((string)f.Tag != "ai") return;
        try
        {
            var si = new ProcessStartInfo(ps, "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + Path.Combine(tool, @"app\SteveAI.ps1") + "\"");
            si.UseShellExecute = false; si.CreateNoWindow = true; si.RedirectStandardInput = true;
            Process.Start(si).StandardInput.Close();
        }
        catch (Exception ex) { MessageBox.Show("Chưa mở được trợ lý: " + ex.Message + "\n\nMở CAD, vào tab Steve AI rồi bấm Steve AI.", "Steve AI Connect"); }
    }
    static Form BuildDone(string json, int code, List<string> errs)
    {
        int nCad = 0; bool ai = false;
        try
        {
            var r = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(json ?? "{}");
            var a = r.ContainsKey("cads") ? r["cads"] as System.Collections.ArrayList : null; if (a != null) nCad = a.Count;
            var k = r.ContainsKey("clients") ? r["clients"] as System.Collections.ArrayList : null;
            if (k != null) foreach (object o in k) if ("codex antigravity claudecode".Split(' ').Contains(o as string)) ai = true;   // Claude Desktop alone has no chat window here
        }
        catch { }
        bool ok = code == 0 && json != null && errs.Count == 0 && nCad > 0;
        var f = NewForm("Steve AI Connect"); f.Tag = ok && ai ? "ai" : "";
        const int W = 400, M = 32, CW = W - 2 * M;
        Color warn = Color.FromArgb(180, 83, 9); int y = 30;
        var logo = new PictureBox(); logo.SetBounds((W - 64) / 2, y, 64, 64); logo.SizeMode = PictureBoxSizeMode.Zoom; try { logo.Image = Image.FromStream(new MemoryStream(PayloadBytes("app/logos/steve.png"))); } catch { } f.Controls.Add(logo); y += 80;
        Text(f, ok ? "Cài đặt thành công" : "Đã cài, có lỗi cần xem", Lb(20, true), ok ? Green : warn, M, y, CW, 32, ContentAlignment.MiddleCenter); y += 44;
        var msg = new List<string>();   // only when something went wrong
        if (nCad == 0) msg.Add("Chưa có phần mềm nào được chọn, hoặc máy chưa có ZWCAD, AutoCAD, ADSCivil, Revit. Chạy lại file cài này khi đã có.");
        if (errs.Count > 0) foreach (string e in errs.GetRange(0, Math.Min(3, errs.Count))) msg.Add("⚠ " + e);
        if (!ok) msg.Add("Cần hỗ trợ: " + Contact);
        foreach (string t in msg)
        {
            var fn = Lb(13.5f, false); int h = TextH(t, fn, CW - 12) + 4;   // a little narrower than the label, which wraps earlier
            Text(f, t, fn, t.StartsWith("⚠") ? warn : Ink, M, y, CW, h); y += h + 6;
        }
        y += 8;
        var b = new MainButton(); b.Text = "Đóng"; b.SetBounds(M, y, CW, 48); b.Click += delegate { f.Close(); }; f.Controls.Add(b); f.AcceptButton = b; f.ActiveControl = b; y += 48 + 28;
        var esc = new Button(); esc.SetBounds(-200, 0, 10, 10); esc.TabStop = false; esc.Click += delegate { f.Close(); }; f.Controls.Add(esc); f.CancelButton = esc;
        f.ClientSize = new Size(W, y);
        Fit(f);
        return f;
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
        var f = NewForm("Steve AI Connect"); f.FormBorderStyle = FormBorderStyle.None; f.ShowInTaskbar = true;
        f.ClientSize = new Size(440, 128);
        Text(f, "Steve AI Connect", Lb(18, true), Ink, 28, 24, 384, 30);
        var t2 = Text(f, "Đang cài đặt…", Lb(13, false), Muted, 30, 58, 380, 22); t2.AutoEllipsis = true;
        var bar = new ThinBar(); bar.SetBounds(31, 94, 378, 3); bar.Running = true; f.Controls.Add(bar);
        f.Paint += delegate(object o, PaintEventArgs e) { using (var pen = new Pen(Skin.Line)) e.Graphics.DrawRectangle(pen, 0, 0, f.Width - 1, f.Height - 1); };
        status = t2;
        Fit(f);
        return f;
    }
}
