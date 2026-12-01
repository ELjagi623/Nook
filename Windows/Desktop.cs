using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace Nook
{
    internal interface IPetDesktop
    {
        CGRect[] VisibleFrames { get; }
        CGRect MainFrame { get; }
        CGRect ScreenFrame(CGPoint point);
        void MoveTo(CGPoint origin);
        void Show();
        void Hide();
        void Quit();
    }

    internal sealed class MenuEntry
    {
        internal readonly string title;
        internal readonly Action action;
        internal readonly bool enabled;
        internal readonly List<MenuEntry> children;

        internal MenuEntry(string title, Action action = null, bool enabled = true, List<MenuEntry> children = null)
        {
            this.title = title;
            this.action = action;
            this.enabled = enabled;
            this.children = children;
        }
    }

    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
#if !NO_TESTS
            if (args.Length == 1 && args[0] == "--self-test") return SelfTests.Run();
#endif

            bool first;
            using (var instance = new Mutex(true, @"Local\Nook.Windows", out first))
            {
                if (!first) return 0;
                try
                {
                    Desktop.SetProcessDPIAware();
                    Application.EnableVisualStyles();
                    Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
                    using (var desktop = new Desktop())
                    {
                        var controller = new PetWindowController(CharacterCatalog.initial, desktop);
                        using (controller.animator)
                        {
                            desktop.Bind(controller);
                            try
                            {
                                controller.show();
                                Application.Run(desktop);
                            }
                            finally { controller.shutdown(); }
                        }
                    }
                    return 0;
                }
                catch (Exception error)
                {
                    MessageBox.Show("Nook 无法继续运行。\n\n" + error.Message, "Nook", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return 1;
                }
                finally { instance.ReleaseMutex(); }
            }
        }
    }

    internal sealed class Desktop : Form, IPetDesktop
    {
        private const int WindowEdge = 180;
        private const int MouseMoveMessage = 0x0200, LeftDown = 0x0201, LeftUp = 0x0202, LeftDoubleClick = 0x0203;
        private const int RightUp = 0x0205, ContextMenuMessage = 0x007B, CancelMode = 0x001F, CaptureChanged = 0x0215;
        private const int DisplayChange = 0x007E, SettingChange = 0x001A, SetWorkArea = 0x002F;
        private readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer { Interval = 15 };
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private readonly double pixelScale;
        private readonly int pixelEdge;
        private readonly double renderScale;
        private CGRect primaryWorkArea;
        private PetWindowController controller;
        private LayerSurface surface;
        private NotifyIcon trayIcon;
        private ContextMenuStrip trayMenu;
        private Icon trayImage;
        private double lastTick;
        private uint pointerStartTick;
        private CGPoint origin;
        private Point lastPixel;
        private bool hasPresented, pointerCaptured, menuOpen;
        private RenderState lastPaint;
        private List<MonitorFrame> monitors;
        private const int ExToolWindow = 0x00000080, ExLayered = 0x00080000, ExNoActivate = 0x08000000;

        internal Desktop()
        {
            using (var graphics = Graphics.FromHwnd(IntPtr.Zero)) pixelScale = graphics.DpiX / 96.0;
            pixelEdge = Math.Max(1, (int)Math.Round(WindowEdge * pixelScale));
            renderScale = pixelEdge / (double)WindowEdge;
            Text = "Nook";
            AccessibleName = "桌宠";
            FormBorderStyle = FormBorderStyle.None;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            TopMost = true;
            ClientSize = new Size(pixelEdge, pixelEdge);
            readScreens();
            timer.Tick += (sender, args) =>
            {
                var now = clock.Elapsed.TotalSeconds;
                var elapsed = now - lastTick;
                lastTick = now;
                if (pointerCaptured) trackCapturedPointer();
                controller.advance(elapsed);
                refresh();
            };
        }

        internal void Bind(PetWindowController value)
        {
            controller = value;
            var visibility = new ToolStripMenuItem("隐藏小黑", null, (sender, args) => toggleVisibility());
            var pause = new ToolStripMenuItem(controller.pauseMenuTitle, null, (sender, args) =>
            {
                catchUpPausedClock();
                controller.togglePause();
                refresh();
            });
            trayMenu = new ContextMenuStrip();
            trayMenu.Items.Add(visibility);
            trayMenu.Items.Add(pause);
            trayMenu.Items.Add(new ToolStripMenuItem("召回到主屏", null, (sender, args) => recallPet()));
            trayMenu.Items.Add(new ToolStripSeparator());
            trayMenu.Items.Add(new ToolStripMenuItem("退出 Nook", null, (sender, args) => Quit()));
            trayMenu.Opening += (sender, args) =>
            {
                visibility.Text = Visible ? "隐藏小黑" : "显示小黑";
                pause.Text = controller.pauseMenuTitle;
            };
            var avatar = controller.animator.availablePoses.FirstOrDefault(pose => pose.id == "look_up_bust_01");
            trayImage = createTrayImage(controller.animator.spriteFor(avatar).image, SystemInformation.SmallIconSize);
            trayIcon = new NotifyIcon { Icon = trayImage, Text = "Nook 桌宠", ContextMenuStrip = trayMenu };
            trayIcon.Visible = true;
        }

        private static Icon createTrayImage(PetImage image, Size size)
        {
            if (image == null) return (Icon)SystemIcons.Application.Clone();
            using (var stream = image.open())
            using (var source = new Bitmap(stream))
            using (var bitmap = new Bitmap(size.Width, size.Height))
            {
                var bounds = image.alphaBounds;
                var crop = new RectangleF((float)(bounds.minX * source.Width), (float)(bounds.minY * source.Height),
                    (float)(bounds.width * source.Width), (float)(bounds.height * source.Height));
                var scale = 0.84f * Math.Min(bitmap.Width / crop.Width, bitmap.Height / crop.Height);
                var width = crop.Width * scale;
                var height = crop.Height * scale;
                using (var painter = Graphics.FromImage(bitmap))
                using (var background = new SolidBrush(Color.FromArgb(196, 235, 225)))
                {
                    painter.SmoothingMode = SmoothingMode.AntiAlias;
                    painter.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    painter.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    painter.FillEllipse(background, bitmap.Width * 0.02f, bitmap.Height * 0.02f,
                        bitmap.Width * 0.96f, bitmap.Height * 0.96f);
                    painter.DrawImage(source, new RectangleF((bitmap.Width - width) / 2, (bitmap.Height - height) / 2,
                        width, height), crop, GraphicsUnit.Pixel);
                }
                var handle = bitmap.GetHicon();
                if (handle == IntPtr.Zero) return (Icon)SystemIcons.Application.Clone();
                try
                {
                    using (var icon = Icon.FromHandle(handle)) return (Icon)icon.Clone();
                }
                finally { DestroyIcon(handle); }
            }
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var style = base.CreateParams;
                style.ExStyle |= ExToolWindow | ExLayered | ExNoActivate;
                return style;
            }
        }

        protected override bool ShowWithoutActivation { get { return true; } }

        public CGRect[] VisibleFrames { get { return monitors.Select(monitor => monitor.work).ToArray(); } }
        public CGRect MainFrame { get { return primaryWorkArea; } }

        public CGRect ScreenFrame(CGPoint point)
        {
            var best = MainFrame;
            var distance = double.PositiveInfinity;
            foreach (var monitor in monitors)
            {
                var frame = monitor.full;
                if (frame.contains(point)) return monitor.work;
                var dx = Math.Max(0, Math.Max(frame.minX - point.x, point.x - frame.maxX));
                var dy = Math.Max(0, Math.Max(frame.minY - point.y, point.y - frame.maxY));
                var separation = dx * dx + dy * dy;
                if (separation >= distance) continue;
                distance = separation;
                best = monitor.work;
            }
            return best;
        }

        public void MoveTo(CGPoint value) { origin = value; }

        public new void Show()
        {
            present();
            base.Show();
            lastTick = clock.Elapsed.TotalSeconds;
            applyTimerState();
        }

        public new void Hide()
        {
            if (IsDisposed) return;
            timer.Stop();
            base.Hide();
        }

        public void Quit() { Close(); }

        private void toggleVisibility()
        {
            catchUpPausedClock();
            if (Visible)
            {
                cancelCapturedPointer();
                controller.savePosition();
                Hide();
                lastTick = clock.Elapsed.TotalSeconds;
            }
            else Show();
        }

        private void recallPet()
        {
            catchUpPausedClock();
            cancelCapturedPointer();
            controller.resetPosition();
            if (Visible) refresh();
            else Show();
        }

        private void cancelCapturedPointer()
        {
            if (!pointerCaptured) return;
            pointerCaptured = false;
            Capture = false;
            controller.pointerCanceled();
        }

        private void refresh()
        {
            if (IsDisposed || !Visible) return;
            present();
            applyTimerState();
        }

        private void applyTimerState()
        {
            if (menuOpen || !controller.needsTick)
            {
                timer.Stop();
                return;
            }
            if (timer.Enabled) return;
            lastTick = clock.Elapsed.TotalSeconds;
            timer.Start();
        }

        private void catchUpPausedClock()
        {
            if (timer.Enabled || menuOpen) return;
            var now = clock.Elapsed.TotalSeconds;
            controller.advancePausedClock(now - lastTick);
            lastTick = now;
        }

        private CGPoint pointerPosition(IntPtr mouseCoordinates)
        {
            var coordinate = mouseCoordinates.ToInt64();
            var physical = PointToScreen(new Point(unchecked((short)coordinate), unchecked((short)(coordinate >> 16))));
            return new CGPoint(physical.X / pixelScale, -physical.Y / pixelScale);
        }

        private double pointerTime()
        {
            return unchecked((uint)GetMessageTime() - pointerStartTick) / 1000.0;
        }

        private void trackCapturedPointer()
        {
            // A nonactivating window may stop receiving mouse messages outside its bounds.
            var pixel = Cursor.Position;
            var point = new CGPoint(pixel.X / pixelScale, -pixel.Y / pixelScale);
            var time = unchecked((uint)Environment.TickCount - pointerStartTick) / 1000.0;
            var primaryButton = SystemInformation.MouseButtonsSwapped ? 2 : 1;
            if ((GetAsyncKeyState(primaryButton) & 0x8000) == 0)
                finishPointer(point, time);
            else if (pixel.X < lastPixel.X || pixel.X >= lastPixel.X + pixelEdge ||
                pixel.Y < lastPixel.Y || pixel.Y >= lastPixel.Y + pixelEdge)
                controller.pointerDragged(point, time);
        }

        private void finishPointer(CGPoint point, double time)
        {
            pointerCaptured = false;
            Capture = false;
            controller.pointerUp(point, time);
        }

        protected override void WndProc(ref Message message)
        {
            if (message.Msg == 0x0021)
            {
                message.Result = (IntPtr)3; // MA_NOACTIVATE still delivers the mouse event.
                return;
            }
            if (controller != null)
            {
                switch (message.Msg)
                {
                    case LeftDown:
                    case LeftDoubleClick:
                        if (!pointerCaptured)
                        {
                            catchUpPausedClock();
                            pointerStartTick = unchecked((uint)GetMessageTime());
                            pointerCaptured = true;
                            Capture = true;
                            controller.pointerDown(pointerPosition(message.LParam), 0);
                            refresh();
                        }
                        return;
                    case MouseMoveMessage:
                        if (pointerCaptured)
                        {
                            controller.pointerDragged(pointerPosition(message.LParam), pointerTime());
                            refresh();
                        }
                        return;
                    case LeftUp:
                        if (pointerCaptured)
                        {
                            finishPointer(pointerPosition(message.LParam), pointerTime());
                            refresh();
                        }
                        return;
                    case CaptureChanged:
                    case CancelMode:
                        if (pointerCaptured)
                        {
                            pointerCaptured = false;
                            controller.pointerCanceled();
                            if (message.Msg == CancelMode) Capture = false;
                            refresh();
                        }
                        break;
                    case RightUp:
                    case ContextMenuMessage:
                        if (!menuOpen) showMenu();
                        return;
                    case DisplayChange:
                    case SettingChange:
                        if (message.Msg != DisplayChange && message.WParam.ToInt64() != SetWorkArea) break;
                        readScreens();
                        controller.screenParametersChanged();
                        refresh();
                        break;
                }
            }
            base.WndProc(ref message);
        }

        private void showMenu()
        {
            catchUpPausedClock();
            var actions = new List<Action> { null };
            var menu = buildMenu(controller.contextMenu(), actions);
            var pointer = Cursor.Position;
            var priorForeground = GetForegroundWindow();
            menuOpen = true;
            controller.setMenuOpen(true);
            timer.Stop();
            try
            {
                SetForegroundWindow(Handle);
                const uint RightButton = 0x0002, NoNotify = 0x0080, ReturnCommand = 0x0100;
                var choice = TrackPopupMenuEx(menu, RightButton | NoNotify | ReturnCommand, pointer.X, pointer.Y, Handle, IntPtr.Zero);
                PostMessage(Handle, 0, IntPtr.Zero, IntPtr.Zero);
                if (priorForeground != IntPtr.Zero && priorForeground != Handle && GetForegroundWindow() == Handle)
                    SetForegroundWindow(priorForeground);
                if (choice != 0 && choice < actions.Count && actions[(int)choice] != null) actions[(int)choice]();
            }
            finally
            {
                DestroyMenu(menu);
                controller.setMenuOpen(false);
                menuOpen = false;
                lastTick = clock.Elapsed.TotalSeconds;
                if (!IsDisposed) refresh();
            }
        }

        private static IntPtr buildMenu(List<MenuEntry> entries, List<Action> actions)
        {
            var menu = CreatePopupMenu();
            if (menu == IntPtr.Zero) throw new Win32Exception();
            try
            {
                const uint Popup = 0x0010, Separator = 0x0800, Grayed = 0x0001;
                foreach (var entry in entries)
                {
                    var title = entry.title == null ? null : entry.title.Replace("&", "&&");
                    var state = entry.enabled ? 0U : Grayed;
                    var item = IntPtr.Zero;
                    if (title == null) state |= Separator;
                    else if (entry.children != null)
                    {
                        item = buildMenu(entry.children, actions);
                        state |= Popup;
                    }
                    else
                    {
                        item = (IntPtr)actions.Count;
                        actions.Add(entry.action);
                    }
                    if (AppendMenu(menu, state, item, title)) continue;
                    var error = new Win32Exception();
                    if ((state & Popup) != 0) DestroyMenu(item);
                    throw error;
                }
                return menu;
            }
            catch
            {
                DestroyMenu(menu);
                throw;
            }
        }

        private void present()
        {
            var now = new RenderState(controller.animator);
            var left = (int)Math.Round(origin.x * pixelScale);
            var top = (int)Math.Round(-origin.y * pixelScale) - pixelEdge;
            var point = new Point(left, top);
            if (!hasPresented || !lastPaint.matches(now, renderScale))
            {
                if (surface == null) surface = new LayerSurface(pixelEdge);
                surface.Paint(controller.animator, renderScale);
                surface.Present(Handle, point);
                lastPaint = now;
            }
            else if (lastPixel != point)
            {
                const uint NoSize = 0x0001, NoZOrder = 0x0004, NoActivate = 0x0010;
                if (!SetWindowPos(Handle, IntPtr.Zero, left, top, 0, 0, NoSize | NoZOrder | NoActivate))
                    throw new Win32Exception();
            }
            lastPixel = point;
            hasPresented = true;
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                if (trayIcon != null)
                {
                    trayIcon.Visible = false;
                    trayIcon.Dispose();
                    trayIcon = null;
                }
                if (trayMenu != null)
                {
                    trayMenu.Dispose();
                    trayMenu = null;
                }
                if (trayImage != null)
                {
                    trayImage.Dispose();
                    trayImage = null;
                }
                timer.Dispose();
                if (surface != null)
                {
                    surface.Dispose();
                    surface = null;
                }
            }
            base.Dispose(disposing);
        }

        private struct MonitorFrame
        {
            internal CGRect full, work;
            internal bool primary;
        }

        private void readScreens()
        {
            var current = new List<MonitorFrame>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, dc, rect, data) =>
            {
                var info = new MonitorInfo { size = Marshal.SizeOf(typeof(MonitorInfo)) };
                if (GetMonitorInfo(monitor, ref info))
                    current.Add(new MonitorFrame { full = toPoints(info.monitor), work = toPoints(info.work), primary = (info.flags & 1) != 0 });
                return true;
            }, IntPtr.Zero);
            if (current.Count == 0)
            {
                var area = SystemInformation.WorkingArea;
                var fallback = toPoints(new NativeRect { left = area.Left, top = area.Top, right = area.Right, bottom = area.Bottom });
                current.Add(new MonitorFrame { full = fallback, work = fallback, primary = true });
            }
            var primary = current.FindIndex(monitor => monitor.primary);
            primaryWorkArea = current[Math.Max(primary, 0)].work;
            monitors = current;
        }

        private CGRect toPoints(NativeRect rect)
        {
            return new CGRect(rect.left / pixelScale, -rect.bottom / pixelScale, (rect.right - rect.left) / pixelScale,
                              (rect.bottom - rect.top) / pixelScale);
        }

        private struct RenderState
        {
            private readonly PetSprite current;
            private readonly PetSprite? previous;
            private readonly PetTransform transform;
            private readonly double wallRotation, opacity;
            private readonly PetFacing facing;

            internal RenderState(PetAnimator animator)
            {
                current = animator.sprite;
                previous = animator.previousSprite;
                transform = animator.pose;
                wallRotation = animator.wallRotation;
                opacity = animator.transitionProgress;
                facing = animator.facing;
            }

            internal bool matches(RenderState other, double scale)
            {
                // Coalesce transforms smaller than a quarter of a physical pixel.
                var tolerance = 0.25 / scale;
                return current.sameAs(other.current) && previous.HasValue == other.previous.HasValue &&
                    (!previous.HasValue || previous.Value.sameAs(other.previous.Value)) &&
                    facing == other.facing && wallRotation == other.wallRotation && opacity == other.opacity &&
                    Math.Abs(transform.offsetY - other.transform.offsetY) < tolerance &&
                    Math.Abs(transform.scaleX - other.transform.scaleX) * WindowEdge < tolerance &&
                    Math.Abs(transform.scaleY - other.transform.scaleY) * WindowEdge < tolerance &&
                    Math.Abs(transform.rotation - other.transform.rotation) * WindowEdge * Math.PI / 180 < tolerance;
            }
        }

        private sealed class LayerSurface : IDisposable
        {
            private readonly int edge;
            private readonly IntPtr dc, dib, previousObject;
            private readonly Bitmap bitmap;
            private readonly Graphics painter;
            private readonly ImageAttributes alpha;
            private readonly ColorMatrix colorMatrix = new ColorMatrix();

            internal LayerSurface(int pixels)
            {
                edge = pixels;
                try
                {
                    dc = CreateCompatibleDC(IntPtr.Zero);
                    if (dc == IntPtr.Zero) throw new Win32Exception();
                    var header = new BitmapHeader
                    {
                        size = Marshal.SizeOf(typeof(BitmapHeader)),
                        width = edge, height = -edge, planes = 1, bits = 32
                    };
                    IntPtr bits;
                    dib = CreateDIBSection(dc, ref header, 0, out bits, IntPtr.Zero, 0);
                    if (dib == IntPtr.Zero || bits == IntPtr.Zero) throw new Win32Exception();
                    previousObject = SelectObject(dc, dib);
                    if (previousObject == IntPtr.Zero || previousObject == new IntPtr(-1)) throw new Win32Exception();
                    bitmap = new Bitmap(edge, edge, edge * 4, PixelFormat.Format32bppPArgb, bits);
                    painter = Graphics.FromImage(bitmap);
                    painter.PageUnit = GraphicsUnit.Pixel;
                    painter.InterpolationMode = InterpolationMode.Bilinear;
                    painter.PixelOffsetMode = PixelOffsetMode.Half;
                    alpha = new ImageAttributes();
                    alpha.SetWrapMode(WrapMode.TileFlipXY);
                }
                catch
                {
                    Dispose();
                    throw;
                }
            }

            internal void Paint(PetAnimator animator, double renderScale)
            {
                painter.ResetTransform();
                // Windows passes mouse input through zero-alpha pixels of a layered window.
                painter.Clear(Color.FromArgb(0, 0, 0, 0));
                if (animator.previousSprite.HasValue)
                    paintSprite(animator, animator.previousSprite.Value, 1 - animator.transitionProgress, renderScale);
                paintSprite(animator, animator.sprite, animator.transitionProgress, renderScale);
                painter.Flush(FlushIntention.Sync);
            }

            private void paintSprite(PetAnimator animator, PetSprite sprite, double opacity, double renderScale)
            {
                if (opacity <= 0) return;
                var layout = animator.layoutFor(new CGSize(WindowEdge, WindowEdge), sprite, animator.wallRotation != 0);
                var radians = (animator.pose.rotation + animator.wallRotation) * Math.PI / 180;
                var xScale = animator.pose.scaleX * animator.mirrorScaleFor(sprite) * renderScale;
                var yScale = animator.pose.scaleY * renderScale;
                var cos = Math.Cos(radians);
                var sin = Math.Sin(radians);
                var a = cos * xScale;
                var b = sin * xScale;
                var c = -sin * yScale;
                var d = cos * yScale;
                var pivotX = layout.anchor.x * layout.size.width;
                var pivotY = layout.anchor.y * layout.size.height;
                var originX = (layout.center.x - layout.size.width / 2 + pivotX) * renderScale - pivotX * a - pivotY * c;
                var originY = (layout.center.y - layout.size.height / 2 + pivotY + animator.pose.offsetY) * renderScale
                              - pivotX * b - pivotY * d;
                using (var matrix = new Matrix((float)a, (float)b, (float)c, (float)d, (float)originX, (float)originY))
                    painter.Transform = matrix;

                var image = animator.imageFor(sprite, edge);
                var width = (float)layout.size.width;
                var height = (float)layout.size.height;
                if (image != null)
                {
                    if (opacity >= 1)
                    {
                        painter.DrawImage(image, 0, 0, width, height);
                        return;
                    }
                    colorMatrix.Matrix33 = (float)opacity;
                    alpha.SetColorMatrix(colorMatrix);
                    painter.DrawImage(image, new[]
                    {
                        new PointF(0, 0), new PointF(width, 0), new PointF(0, height)
                    }, new RectangleF(0, 0, image.Width, image.Height), GraphicsUnit.Pixel, alpha);
                    return;
                }

                using (var brush = new SolidBrush(Color.FromArgb((int)Math.Round(255 * opacity), Color.Black)))
                {
                    painter.FillEllipse(brush, 0.22f * width, 0.46f * height, 0.56f * width, 0.43f * height);
                    for (var toe = 0; toe < 4; ++toe)
                        painter.FillEllipse(brush, (0.04f + 0.24f * toe) * width,
                            (toe == 0 || toe == 3 ? 0.27f : 0.09f) * height, 0.2f * width, 0.27f * height);
                }
            }

            internal void Present(IntPtr window, Point position)
            {
                var size = new Size(edge, edge);
                var source = Point.Empty;
                var blend = new BlendFunction { opacity = 255, alphaFormat = 1 };
                if (!UpdateLayeredWindow(window, IntPtr.Zero, ref position, ref size, dc, ref source, 0, ref blend, 2))
                    throw new Win32Exception();
            }

            public void Dispose()
            {
                if (alpha != null) alpha.Dispose();
                if (painter != null) painter.Dispose();
                if (bitmap != null) bitmap.Dispose();
                if (previousObject != IntPtr.Zero && previousObject != new IntPtr(-1)) SelectObject(dc, previousObject);
                if (dib != IntPtr.Zero) DeleteObject(dib);
                if (dc != IntPtr.Zero) DeleteDC(dc);
            }
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct NativeRect { internal int left, top, right, bottom; }

        [StructLayout(LayoutKind.Sequential)]
        private struct MonitorInfo { internal int size; internal NativeRect monitor, work; internal int flags; }

        [StructLayout(LayoutKind.Sequential)]
        private struct BitmapHeader
        {
            internal int size, width, height;
            internal short planes, bits;
            internal int compression, imageSize, xResolution, yResolution, colors, importantColors;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct BlendFunction { internal byte operation, flags, opacity, alphaFormat; }

        private delegate bool MonitorEnumerator(IntPtr monitor, IntPtr dc, IntPtr rect, IntPtr data);

        [DllImport("user32.dll")] internal static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] private static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, MonitorEnumerator callback, IntPtr data);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);
        [DllImport("user32.dll", SetLastError = true)] private static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll", SetLastError = true)] private static extern bool UpdateLayeredWindow(IntPtr window, IntPtr destinationDc,
            ref Point position, ref Size size, IntPtr sourceDc, ref Point source, uint key, ref BlendFunction blend, uint flags);
        [DllImport("user32.dll", SetLastError = true)] private static extern IntPtr CreatePopupMenu();
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern bool AppendMenu(IntPtr menu, uint flags, IntPtr item, string title);
        [DllImport("user32.dll")] private static extern bool DestroyMenu(IntPtr menu);
        [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] private static extern uint TrackPopupMenuEx(IntPtr menu, uint flags, int x, int y, IntPtr window, IntPtr parameters);
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")] private static extern int GetMessageTime();
        [DllImport("user32.dll")] private static extern short GetAsyncKeyState(int key);
        [DllImport("gdi32.dll", SetLastError = true)] private static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll", SetLastError = true)] private static extern IntPtr CreateDIBSection(IntPtr dc, ref BitmapHeader info,
            uint usage, out IntPtr bits, IntPtr section, uint offset);
        [DllImport("gdi32.dll", SetLastError = true)] private static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
        [DllImport("gdi32.dll")] private static extern bool DeleteObject(IntPtr obj);
        [DllImport("gdi32.dll")] private static extern bool DeleteDC(IntPtr dc);
    }
}
