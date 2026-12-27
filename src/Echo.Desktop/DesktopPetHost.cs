using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Echo {
    // Win32 helpers for transparent desktop pet mode: global cursor polling,
    // DPI query, click-through extended style toggling, and alpha silhouette masks.
    public static class DesktopPetNative {
        const int GWL_EXSTYLE = -20;
        const int WS_EX_TRANSPARENT = 0x00000020;
        const int WS_EX_TOOLWINDOW = 0x00000080;

        [StructLayout(LayoutKind.Sequential)]
        public struct WinPoint { public int X, Y; }

        [StructLayout(LayoutKind.Sequential)]
        public struct WinRect { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")] static extern bool GetCursorPos(out WinPoint pt);
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hwnd, out WinRect rect);
        [DllImport("user32.dll", EntryPoint = "GetWindowLong")] static extern int GetWindowLong32(IntPtr hwnd, int index);
        [DllImport("user32.dll", EntryPoint = "GetWindowLongPtr")] static extern IntPtr GetWindowLongPtr64(IntPtr hwnd, int index);
        [DllImport("user32.dll", EntryPoint = "SetWindowLong")] static extern int SetWindowLong32(IntPtr hwnd, int index, int value);
        [DllImport("user32.dll", EntryPoint = "SetWindowLongPtr")] static extern IntPtr SetWindowLongPtr64(IntPtr hwnd, int index, IntPtr value);
        [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr hwnd);
        [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr hwnd);
        [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr hwnd, IntPtr hdc);
        [DllImport("gdi32.dll")] static extern int GetDeviceCaps(IntPtr hdc, int index);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int cx, int cy, uint flags);

        static long GetExStyle(IntPtr hwnd) {
            return IntPtr.Size == 8 ? GetWindowLongPtr64(hwnd, GWL_EXSTYLE).ToInt64() : GetWindowLong32(hwnd, GWL_EXSTYLE);
        }

        static void SetExStyle(IntPtr hwnd, long style) {
            if (IntPtr.Size == 8) SetWindowLongPtr64(hwnd, GWL_EXSTYLE, new IntPtr(style));
            else SetWindowLong32(hwnd, GWL_EXSTYLE, (int)style);
        }

        public static WinPoint GetCursorScreenPos() {
            WinPoint pt;
            GetCursorPos(out pt);
            return pt;
        }

        public static WinRect GetWindowBoundsPx(IntPtr hwnd) {
            WinRect r;
            GetWindowRect(hwnd, out r);
            return r;
        }

        public static double GetDpiScale(IntPtr hwnd) {
            try {
                if (hwnd != IntPtr.Zero) {
                    uint dpi = GetDpiForWindow(hwnd);
                    if (dpi >= 48 && dpi <= 480) return dpi / 96.0;
                }
            } catch {}
            IntPtr hdc = IntPtr.Zero;
            try {
                hdc = GetDC(IntPtr.Zero);
                if (hdc != IntPtr.Zero) {
                    int dpiX = GetDeviceCaps(hdc, 88); // LOGPIXELSX
                    if (dpiX >= 48 && dpiX <= 480) return dpiX / 96.0;
                }
            } catch {}
            finally { if (hdc != IntPtr.Zero) ReleaseDC(IntPtr.Zero, hdc); }
            return 1.0;
        }

        public static bool SetToolWindow(IntPtr hwnd) {
            if (hwnd == IntPtr.Zero) return false;
            long style = GetExStyle(hwnd);
            long next = style | WS_EX_TOOLWINDOW;
            if (next != style) SetExStyle(hwnd, next);
            return true;
        }

        public static bool IsWindowClickThrough(IntPtr hwnd) {
            if (hwnd == IntPtr.Zero) return false;
            return (GetExStyle(hwnd) & WS_EX_TRANSPARENT) != 0;
        }

        public static bool SetWindowClickThrough(IntPtr hwnd, bool clickThrough) {
            if (hwnd == IntPtr.Zero) return false;
            long style = GetExStyle(hwnd);
            long next = clickThrough ? (style | WS_EX_TRANSPARENT) : (style & ~WS_EX_TRANSPARENT);
            if (next != style) {
                SetExStyle(hwnd, next);
                // Force Win32 to refresh hit-test state without moving or activating.
                const uint SWP_NOMOVE = 0x0002, SWP_NOSIZE = 0x0001, SWP_NOZORDER = 0x0004, SWP_NOACTIVATE = 0x0010, SWP_FRAMECHANGED = 0x0020;
                SetWindowPos(hwnd, IntPtr.Zero, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
            }
            return true;
        }

        // Build a compact dilated alpha mask (e.g. 48x64) from a transparent PNG for O(1) hit testing.
        public static byte[] BuildPngAlphaMask(string path, int maskW, int maskH) {
            var raw = new byte[maskW * maskH];
            using (var src = new Bitmap(path))
            using (var scaled = new Bitmap(maskW, maskH, PixelFormat.Format32bppArgb)) {
                using (var g = Graphics.FromImage(scaled)) {
                    g.Clear(Color.Transparent);
                    double scale = Math.Min((double)maskW / Math.Max(1, src.Width), (double)maskH / Math.Max(1, src.Height));
                    float dw = (float)(src.Width * scale);
                    float dh = (float)(src.Height * scale);
                    float dx = (maskW - dw) * 0.5f;
                    float dy = maskH - dh;
                    g.DrawImage(src, dx, dy, dw, dh);
                }
                var data = scaled.LockBits(new Rectangle(0, 0, maskW, maskH), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                try {
                    var px = new byte[Math.Abs(data.Stride) * maskH];
                    Marshal.Copy(data.Scan0, px, 0, px.Length);
                    for (int y = 0; y < maskH; y++) {
                        int row = y * data.Stride;
                        for (int x = 0; x < maskW; x++) {
                            raw[y * maskW + x] = px[row + x * 4 + 3];
                        }
                    }
                } finally { scaled.UnlockBits(data); }
            }
            return DilateMask(raw, maskW, maskH);
        }

        public static byte[] DilateMask(byte[] src, int w, int h) {
            var dst = new byte[w * h];
            for (int y = 0; y < h; y++) {
                int y0 = Math.Max(0, y - 1), y1 = Math.Min(h - 1, y + 1);
                for (int x = 0; x < w; x++) {
                    int x0 = Math.Max(0, x - 1), x1 = Math.Min(w - 1, x + 1);
                    byte m = 0;
                    for (int yy = y0; yy <= y1; yy++) {
                        int row = yy * w;
                        for (int xx = x0; xx <= x1; xx++) {
                            byte v = src[row + xx];
                            if (v > m) m = v;
                        }
                    }
                    dst[y * w + x] = m;
                }
            }
            return dst;
        }
    }
}
