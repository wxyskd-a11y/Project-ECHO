using System;
using System.Runtime.InteropServices;

namespace Echo {
    // WebView2 is a child HWND. WPF Geometry.Clip only affects the surrounding visuals.
    public static class StageRegion {
        [StructLayout(LayoutKind.Sequential)]
        struct Rect { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr hwnd, out Rect rect);
        [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr hwnd, IntPtr region, bool redraw);
        [DllImport("gdi32.dll")] static extern IntPtr CreateEllipticRgn(int l, int t, int r, int b);
        [DllImport("gdi32.dll")] static extern IntPtr CreateRectRgn(int l, int t, int r, int b);
        [DllImport("gdi32.dll")] static extern int CombineRgn(IntPtr dest, IntPtr a, IntPtr b, int mode);
        [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);

        public static bool Apply(IntPtr hwnd, bool arch) {
            if (hwnd == IntPtr.Zero) return false;
            if (!arch) return SetWindowRgn(hwnd, IntPtr.Zero, true) != 0;
            // Client pixels already include the Viewbox transform and the monitor DPI.
            Rect size;
            if (!GetClientRect(hwnd, out size) || size.Right < 4 || size.Bottom < size.Right) return false;
            int w = size.Right;
            // Keep one pixel clear for the gold outline.
            IntPtr region = CreateEllipticRgn(1, 1, w - 1, w - 1);
            IntPtr lower = CreateRectRgn(1, w / 2, w - 1, size.Bottom);
            try {
                const int RGN_OR = 2;
                if (region == IntPtr.Zero || lower == IntPtr.Zero ||
                    CombineRgn(region, region, lower, RGN_OR) == 0 ||
                    SetWindowRgn(hwnd, region, true) == 0) return false;
                region = IntPtr.Zero; // Windows now owns the region.
                return true;
            } finally {
                if (region != IntPtr.Zero) DeleteObject(region);
                if (lower != IntPtr.Zero) DeleteObject(lower);
            }
        }
    }
}
