// Steve AI Connect - drawn controls of the window (gui.ps1). C# 5: compiled on the PC by Add-Type, then kept in %LOCALAPPDATA%\SteveCADConnect\cache.
// Every size is in 96-DPI units and multiplied by Skin.K, so the window is crisp at 100-200 %.
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace SteveCad
{
    public static class Win
    {
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, string l);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int val, int size);
        [DllImport("uxtheme.dll", CharSet = CharSet.Unicode)] public static extern int SetWindowTheme(IntPtr h, string app, string idList);
        [DllImport("user32.dll", EntryPoint = "SendMessageW")] static extern IntPtr SendInt(IntPtr h, int m, IntPtr w, IntPtr l);
        // puts the line with this text at the top of a multi-line text box
        public static void ScrollTo(TextBox t, string find)
        {
            int i = t.Text.IndexOf(find, StringComparison.Ordinal); if (i < 0) return;
            t.SelectionStart = 0; t.SelectionLength = 0; SendInt(t.Handle, 0xB6, IntPtr.Zero, (IntPtr)(t.GetLineFromCharIndex(i) - SendInt(t.Handle, 0xCE, IntPtr.Zero, IntPtr.Zero).ToInt32()));   // EM_LINESCROLL, EM_GETFIRSTVISIBLELINE
        }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint PrivateExtractIcons(string f, int i, int cx, int cy, IntPtr[] h, int[] id, uint n, uint flags);
        [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);
        // icon of an exe, or a png, as an n x n picture; null when it has none
        public static Image IconOf(string file, int n)
        {
            if (file.EndsWith(".png", StringComparison.OrdinalIgnoreCase)) using (var m = new System.IO.MemoryStream(System.IO.File.ReadAllBytes(file))) using (var i = Image.FromStream(m)) return new Bitmap(i, n, n);
            var h = new IntPtr[1]; int k = Math.Max(32, n);
            if (PrivateExtractIcons(file, 0, k, k, h, new int[1], 1, 0) == 0 || h[0] == IntPtr.Zero) return null;
            try { using (var ic = Icon.FromHandle(h[0])) using (var b = ic.ToBitmap()) return new Bitmap(b, n, n); } finally { DestroyIcon(h[0]); }
        }
    }

    public static class Skin
    {
        public static float K = 1f;
        public static Color Page, Surface, Line, Hover, Text, Muted, Faint, Accent, AccentHover, Soft, OnAccent, Green, Disabled;
        public static Font Name, Button;
        public static int S(double v) { return (int)Math.Round(v * K); }
        public static GraphicsPath Round(RectangleF r, float rad)
        {
            var p = new GraphicsPath(); float d = rad * 2;
            p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure();
            return p;
        }
        public static void Prep(Graphics g) { g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality; g.InterpolationMode = InterpolationMode.HighQualityBicubic; }
        // focus ring just inside the edge
        public static void Ring(Graphics g, Size s, float rad, Color c)
        {
            using (var p = Round(new RectangleF(3 * K, 3 * K, s.Width - 6 * K, s.Height - 6 * K), Math.Max(1, rad - 2 * K))) using (var pen = new Pen(c, 1.5f * K)) g.DrawPath(pen, p);
        }
    }

    // one program or assistant: logo + name, click / Space switches it on and off
    public class Chip : Control
    {
        bool on, linked, hover; Image logo, grey;
        public event EventHandler CheckedChanged;
        public string Key = "";
        public bool Flat;     // lower tile for small screens
        public bool Locked;   // on and cannot be switched off (Setup: an assistant that is already on the PC)
        public bool Checked { get { return on; } set { if (on == value) return; on = value; Invalidate(); AccessibilityNotifyClients(AccessibleEvents.StateChange, -1); if (CheckedChanged != null) CheckedChanged(this, EventArgs.Empty); } }
        // already connected: the mark is green
        public bool Linked { get { return linked; } set { if (linked == value) return; linked = value; Invalidate(); } }
        public Image Logo { get { return logo; } set { logo = value; grey = null; Invalidate(); } }
        public Chip()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.Selectable, true);
            TabStop = true; Cursor = Cursors.Hand; AccessibleRole = AccessibleRole.CheckButton;
        }
        public void Toggle() { if (Enabled && !Locked) Checked = !Checked; }
        protected override void OnClick(EventArgs e) { Focus(); Toggle(); base.OnClick(e); }
        protected override void OnKeyDown(KeyEventArgs e) { if (e.KeyCode == Keys.Space) { Toggle(); e.Handled = true; } base.OnKeyDown(e); }
        protected override bool IsInputKey(Keys k) { return k == Keys.Space || base.IsInputKey(k); }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override void OnTextChanged(EventArgs e) { AccessibleName = Text; Invalidate(); base.OnTextChanged(e); }
        protected override AccessibleObject CreateAccessibilityInstance() { return new ChipAccess(this); }
        class ChipAccess : ControlAccessibleObject
        {
            Chip c; public ChipAccess(Chip o) : base(o) { c = o; }
            public override AccessibleStates State { get { return base.State | (c.on ? AccessibleStates.Checked : 0); } }
            public override string DefaultAction { get { return c.on ? "Uncheck" : "Check"; } }
            public override void DoDefaultAction() { c.Toggle(); }
        }
        static Image Fade(Image src)
        {
            var b = new Bitmap(src.Width, src.Height);
            using (var g = Graphics.FromImage(b)) using (var a = new System.Drawing.Imaging.ImageAttributes())
            {
                var m = new System.Drawing.Imaging.ColorMatrix(new float[][] { new float[] { .5f, .2f, .2f, 0, 0 }, new float[] { .3f, .6f, .3f, 0, 0 }, new float[] { .2f, .2f, .5f, 0, 0 }, new float[] { 0, 0, 0, .5f, 0 }, new float[] { 0, 0, 0, 0, 1 } });
                a.SetColorMatrix(m); g.DrawImage(src, new Rectangle(0, 0, b.Width, b.Height), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, a);
            }
            return b;
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; float k = Skin.K; g.Clear(Skin.Page); Skin.Prep(g);
            using (var p = Skin.Round(new RectangleF(k, k, Width - 2 * k, Height - 2 * k), 12 * k))
            {
                using (var b = new SolidBrush(on ? Skin.Soft : hover && Enabled ? Skin.Hover : Skin.Page)) g.FillPath(b, p);
                using (var pen = new Pen(on ? Skin.Accent : Skin.Line, (on ? 1.5f : 1f) * k)) g.DrawPath(pen, p);
            }
            if (logo != null)
            {
                if (!on && grey == null) grey = Fade(logo);
                int s = Skin.S(34); g.DrawImage(on ? logo : grey, new Rectangle((Width - s) / 2, Skin.S(Flat ? 8 : 17), s, s));
            }
            TextRenderer.DrawText(g, Text, Skin.Name, new Rectangle(Skin.S(4), Skin.S(Flat ? 43 : 60), Width - Skin.S(8), Skin.S(22)), on ? Skin.Text : Skin.Muted, on ? Skin.Soft : hover && Enabled ? Skin.Hover : Skin.Page,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine);
            float d = 15 * k, x = Width - d - 7 * k, y = 7 * k;
            if (on)
            {
                using (var b = new SolidBrush(linked ? Skin.Green : Skin.Accent)) g.FillEllipse(b, x, y, d, d);
                using (var pen = new Pen(Skin.Soft, 1.7f * k)) { pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round; g.DrawLines(pen, new[] { new PointF(x + 4.2f * k, y + 7.8f * k), new PointF(x + 6.6f * k, y + 10.2f * k), new PointF(x + 11 * k, y + 5.2f * k) }); }
            }
            else if (linked) { float r = 7 * k; using (var b = new SolidBrush(Skin.Green)) g.FillEllipse(b, x + d - r - 2 * k, y + 2 * k, r, r); }
            if (Focused && ShowFocusCues) Skin.Ring(g, Size, 12 * k, Skin.Text);
        }
    }

    // the one big button
    public class MainButton : Button
    {
        bool hover, down;
        public MainButton() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); Cursor = Cursors.Hand; }
        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true; Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; float k = Skin.K; g.Clear(Skin.Page); Skin.Prep(g);
            Color fill = !Enabled ? Skin.Disabled : hover && !down ? Skin.AccentHover : Skin.Accent;
            using (var p = Skin.Round(new RectangleF(0, 0, Width, Height), 12 * k)) using (var b = new SolidBrush(fill)) g.FillPath(b, p);
            TextRenderer.DrawText(g, Text, Skin.Button, ClientRectangle, Enabled ? Skin.OnAccent : Skin.Muted, fill, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.SingleLine);
            if (Focused && ShowFocusCues) Skin.Ring(g, Size, 12 * k, Skin.OnAccent);
        }
    }

    // thin moving line while something is being done; draws nothing when it is off
    public class ThinBar : Control
    {
        Timer t = new Timer(); int start;
        public ThinBar() { SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); SetStyle(ControlStyles.Selectable, false); TabStop = false; t.Interval = 25; t.Tick += delegate { Invalidate(); }; }
        public bool Running { get { return t.Enabled; } set { if (value == t.Enabled) return; start = Environment.TickCount; t.Enabled = value; Invalidate(); } }
        protected override void Dispose(bool d) { if (d) t.Dispose(); base.Dispose(d); }
        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics; g.Clear(Skin.Page); if (!t.Enabled) return; Skin.Prep(g);
            using (var p = Skin.Round(new RectangleF(0, 0, Width, Height), Height / 2f))
            {
                using (var b = new SolidBrush(Skin.Line)) g.FillPath(b, p);
                g.SetClip(p); float f = (unchecked(Environment.TickCount - start) % 1500) / 1500f, w = Width * .32f, x = -w + (Width + w) * f;
                using (var q = Skin.Round(new RectangleF(x, 0, w, Height), Height / 2f)) using (var b = new SolidBrush(Skin.Accent)) g.FillPath(b, q);
            }
        }
    }

    // menu colours that follow the theme (the system ones are light blue on hover: unreadable in the dark theme)
    public class MenuSkin : ToolStripProfessionalRenderer
    {
        public MenuSkin() : base(new Colors()) { RoundedEdges = false; }
        protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) { e.ArrowColor = Skin.Muted; base.OnRenderArrow(e); }
        protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e)
        {
            var g = e.Graphics; Skin.Prep(g); var r = e.ImageRectangle; float u = r.Height / 16f;
            using (var pen = new Pen(Skin.Accent, 2f * u)) { pen.StartCap = LineCap.Round; pen.EndCap = LineCap.Round; pen.LineJoin = LineJoin.Round; g.DrawLines(pen, new[] { new PointF(r.X + 3 * u, r.Y + 8.5f * u), new PointF(r.X + 6.5f * u, r.Y + 12 * u), new PointF(r.X + 13 * u, r.Y + 4.5f * u) }); }
        }
        class Colors : ProfessionalColorTable
        {
            public Colors() { UseSystemColors = false; }
            public override Color ToolStripDropDownBackground { get { return Skin.Surface; } }
            public override Color ImageMarginGradientBegin { get { return Skin.Surface; } }
            public override Color ImageMarginGradientMiddle { get { return Skin.Surface; } }
            public override Color ImageMarginGradientEnd { get { return Skin.Surface; } }
            public override Color MenuBorder { get { return Skin.Line; } }
            public override Color MenuItemBorder { get { return Skin.Hover; } }
            public override Color MenuItemSelected { get { return Skin.Hover; } }
            public override Color MenuItemSelectedGradientBegin { get { return Skin.Hover; } }
            public override Color MenuItemSelectedGradientEnd { get { return Skin.Hover; } }
            public override Color SeparatorDark { get { return Skin.Line; } }
            public override Color SeparatorLight { get { return Skin.Surface; } }
        }
    }
}
