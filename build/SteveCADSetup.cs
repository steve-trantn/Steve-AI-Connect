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
            List<string> picked = found.Count == 0 ? new List<string>() : PickSoftware(found, ais, out aiPick);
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

    // the picker: one box per program found, none ticked; "Cài và kết nối" needs at least one. null = cancelled
    static List<string> PickSoftware(List<Dictionary<string, object>> found, List<Dictionary<string, object>> ais, out string aiPick)
    {
        aiPick = "";
        var f = new Form();
        f.Text = "Steve AI Connect"; f.StartPosition = FormStartPosition.CenterScreen; f.FormBorderStyle = FormBorderStyle.FixedDialog;
        f.MaximizeBox = false; f.MinimizeBox = false; f.BackColor = Color.White; f.TopMost = true;
        try { f.Icon = Icon.ExtractAssociatedIcon(Assembly.GetExecutingAssembly().Location); } catch { }
        var h = new Label(); h.Font = new Font("Segoe UI Semibold", 13f); h.Text = "Chọn phần mềm muốn kết nối với AI"; h.SetBounds(22, 18, 556, 30); f.Controls.Add(h);
        var sub = new Label(); sub.Font = new Font("Segoe UI", 9.5f); sub.ForeColor = Color.FromArgb(75, 85, 99); sub.AutoSize = false;
        sub.Text = "Đây là các phần mềm tìm thấy trên máy này. Tích cái nào cần dùng với AI; muốn thêm phần mềm khác thì chạy lại file cài này."; sub.SetBounds(22, 50, 556, 40); f.Controls.Add(sub);
        int y = 100;
        var boxes = new List<CheckBox>(); var keys = new List<string>();
        foreach (var d in found)
        {
            var cb = new CheckBox(); cb.Font = new Font("Segoe UI", 10.5f); cb.AutoSize = false; cb.SetBounds(26, y, 546, 28);
            string info = d.ContainsKey("info") ? (string)d["info"] : "";
            cb.Text = (string)d["label"] + (info.Length > 0 && info != (string)d["label"] ? "   ·   " + info : "") + (d.ContainsKey("running") && (bool)d["running"] ? "   (đang mở)" : "");
            int ch = Math.Max(28, TextH(cb.Text, cb.Font, 480) + 6); cb.Height = ch; cb.CheckAlign = ContentAlignment.TopLeft; cb.TextAlign = ContentAlignment.TopLeft;
            f.Controls.Add(cb); boxes.Add(cb); keys.Add((string)d["cad"]); y += ch + 4;
        }
        var all = new LinkLabel(); all.Text = "Chọn tất cả"; all.Font = new Font("Segoe UI", 9.5f); all.SetBounds(26, y, 120, 22);
        all.LinkClicked += delegate { foreach (var b in boxes) b.Checked = true; }; f.Controls.Add(all); y += 30;
        // v1.13: the assistant to install for the customer (official installers), who then only signs in
        var radios = new List<RadioButton>(); var ids = new List<string>();
        if (ais != null && ais.Count > 0)
        {
            var h2 = new Label(); h2.Font = new Font("Segoe UI Semibold", 11.5f); h2.Text = "Trợ lý AI muốn dùng"; h2.SetBounds(22, y, 556, 26); f.Controls.Add(h2); y += 28;
            var sub2 = new Label(); sub2.Font = new Font("Segoe UI", 9.5f); sub2.ForeColor = Color.FromArgb(75, 85, 99); sub2.AutoSize = false;
            sub2.Text = "Bộ cài tự tải và cài trợ lý bạn chọn. Lần đầu mở, bạn chỉ cần đăng nhập tài khoản (có hướng dẫn tiếng Việt)."; sub2.SetBounds(22, y, 556, 36); f.Controls.Add(sub2); y += 38;
            var desc = new Dictionary<string, string> {
                { "codex", "ChatGPT (Codex)  ·  khuyên dùng, đăng nhập ChatGPT, gói Free cũng được" },
                { "antigravity", "Antigravity (Gemini)  ·  đăng nhập tài khoản Google (Gmail)" },
                { "claudecode", "Claude Code  ·  cần tài khoản Claude trả phí (Pro/Max)" } };
            bool anyInstalled = false;
            foreach (var a in ais) if (a.ContainsKey("installed") && (bool)a["installed"]) anyInstalled = true;
            foreach (var a in ais)
            {
                string id = (string)a["id"]; bool inst = a.ContainsKey("installed") && (bool)a["installed"];
                var rb = new RadioButton(); rb.Font = new Font("Segoe UI", 10f); rb.AutoSize = false; rb.SetBounds(26, y, 556, 26);
                rb.Text = (desc.ContainsKey(id) ? desc[id] : (string)a["label"]) + (inst ? "   (đã có)" : "");
                rb.Checked = !anyInstalled && id == "codex";
                int rh = Math.Max(26, TextH(rb.Text, rb.Font, 480) + 4); rb.Height = rh; rb.CheckAlign = ContentAlignment.TopLeft; rb.TextAlign = ContentAlignment.TopLeft;
                f.Controls.Add(rb); radios.Add(rb); ids.Add(id); y += rh + 2;
            }
            var none = new RadioButton(); none.Font = new Font("Segoe UI", 10f); none.AutoSize = false; none.SetBounds(26, y, 556, 26);
            none.Text = anyInstalled ? "Giữ trợ lý đang có trên máy, không cài thêm" : "Chưa cài, chọn sau trong khung chat của CAD";
            none.Checked = anyInstalled; f.Controls.Add(none); radios.Add(none); ids.Add(""); y += 30;
        }
        y += 8;
        var ok = new Button(); ok.Text = "Cài và kết nối"; ok.Font = new Font("Segoe UI", 10f); ok.SetBounds(348, y, 130, 34); ok.Enabled = false;
        ok.FlatStyle = FlatStyle.Flat; ok.BackColor = Color.FromArgb(0, 104, 236); ok.ForeColor = Color.White; ok.FlatAppearance.BorderSize = 0;
        ok.DialogResult = DialogResult.OK; f.Controls.Add(ok); f.AcceptButton = ok;
        var no = new Button(); no.Text = "Hủy"; no.Font = new Font("Segoe UI", 10f); no.SetBounds(488, y, 90, 34); no.DialogResult = DialogResult.Cancel; f.Controls.Add(no); f.CancelButton = no;
        EventHandler upd = delegate { bool any = false; foreach (var b in boxes) if (b.Checked) any = true; ok.Enabled = any; ok.BackColor = any ? Color.FromArgb(0, 104, 236) : Color.FromArgb(156, 163, 175); };
        foreach (var b in boxes) b.CheckedChanged += upd;
        upd(null, null);
        f.ClientSize = new Size(600, y + 56);
        Fit(f);
        if (f.ShowDialog() != DialogResult.OK) return null;
        var res = new List<string>();
        for (int i = 0; i < boxes.Count; i++) if (boxes[i].Checked) res.Add(keys[i]);
        for (int i = 0; i < radios.Count; i++) if (radios[i].Checked) aiPick = ids[i];
        return res;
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
