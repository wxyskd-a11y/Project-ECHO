using System;
using System.Collections.Concurrent;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;

namespace Echo {
    // Borderless, per-pixel transparent DirectComposition Win32 window hosting
    // CoreWebView2CompositionController for 60 FPS transparent Live2D on the desktop.
    public sealed class DirectCompPetWindow : IDisposable {
        [ComImport, Guid("C37EA93A-E7AA-450D-B16F-9746CB0407F3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDCompositionDevice {
            [PreserveSig] int Commit();
            [PreserveSig] int WaitForCommitCompletion();
            [PreserveSig] int GetFrameStatistics(IntPtr statistics);
            [PreserveSig] int CreateTargetForHwnd(IntPtr hwnd, [MarshalAs(UnmanagedType.Bool)] bool topmost, out IDCompositionTarget target);
            [PreserveSig] int CreateVisual(out IDCompositionVisual visual);
        }

        [ComImport, Guid("EACDD04C-117E-4E17-88F4-D1B12B0E3D89"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDCompositionTarget {
            [PreserveSig] int SetRoot(IDCompositionVisual visual);
        }

        [ComImport, Guid("4D93059D-097B-4651-9A60-F0F25116E2F3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        interface IDCompositionVisual {
        }

        delegate IntPtr WndProcDelegate(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        struct WNDCLASSEX {
            public uint cbSize;
            public uint style;
            public WndProcDelegate lpfnWndProc;
            public int cbClsExtra;
            public int cbWndExtra;
            public IntPtr hInstance;
            public IntPtr hIcon;
            public IntPtr hCursor;
            public IntPtr hbrBackground;
            public string lpszMenuName;
            public string lpszClassName;
            public IntPtr hIconSm;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct WinPoint { public int X, Y; }

        [StructLayout(LayoutKind.Sequential)]
        struct WinRect { public int Left, Top, Right, Bottom; }

        [DllImport("dcomp.dll")]
        static extern int DCompositionCreateDevice(IntPtr dxgiDevice, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IDCompositionDevice dcompDevice);

        [DllImport("user32.dll", EntryPoint = "RegisterClassExW", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern ushort RegisterClassEx(ref WNDCLASSEX lpwcx);

        [DllImport("user32.dll", EntryPoint = "CreateWindowExW", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern IntPtr CreateWindowEx(
            uint dwExStyle, string lpClassName, string lpWindowName, uint dwStyle,
            int x, int y, int nWidth, int nHeight,
            IntPtr hWndParent, IntPtr hMenu, IntPtr hInstance, IntPtr lpParam);

        [DllImport("user32.dll")] static extern IntPtr DefWindowProc(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam);
        [DllImport("user32.dll")] static extern bool DestroyWindow(IntPtr hwnd);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int nCmdShow);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int cx, int cy, uint flags);
        [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hwnd, out WinRect rect);
        [DllImport("user32.dll")] static extern bool GetCursorPos(out WinPoint pt);
        [DllImport("user32.dll")] static extern IntPtr SetCapture(IntPtr hwnd);
        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr LoadCursor(IntPtr hInstance, IntPtr cursorName);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetModuleHandle(string lpModuleName);

        const uint CS_DBLCLKS = 0x0008;
        const uint WS_POPUP = 0x80000000;
        const uint WS_EX_TOPMOST = 0x00000008;
        const uint WS_EX_TOOLWINDOW = 0x00000080;
        const uint WS_EX_NOREDIRECTIONBITMAP = 0x00200000;
        const int SW_HIDE = 0;
        const int SW_SHOWNOACTIVATE = 4;
        static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
        const uint SWP_NOACTIVATE = 0x0010;
        const uint SWP_SHOWWINDOW = 0x0040;
        const uint SWP_NOSIZE = 0x0001;
        const uint SWP_NOZORDER = 0x0004;

        const uint WM_MOUSEMOVE = 0x0200;
        const uint WM_LBUTTONDOWN = 0x0201;
        const uint WM_LBUTTONUP = 0x0202;
        const uint WM_LBUTTONDBLCLK = 0x0203;
        const uint WM_RBUTTONDOWN = 0x0204;
        const uint WM_RBUTTONUP = 0x0205;
        const uint WM_MOUSEWHEEL = 0x020A;
        const uint WM_CAPTURECHANGED = 0x0215;

        static readonly string ClassName = "EchoDirectCompPetWindow_" + Guid.NewGuid().ToString("N").Substring(0, 8);
        static bool _classRegistered;

        readonly WndProcDelegate _wndProc;
        IDCompositionDevice _dcompDevice;
        IDCompositionTarget _dcompTarget;
        IDCompositionVisual _dcompVisual;
        CoreWebView2Environment _env;
        CoreWebView2CompositionController _controller;

        bool _leftDown;
        bool _dragging;
        bool _holdingStage;
        long _downTickMs;
        WinPoint _downScreen;
        WinPoint _downClient;
        WinRect _downWinRect;
        bool _disposed;

        public IntPtr Handle { get; private set; }
        public CoreWebView2 CoreWebView2 { get { return _controller != null ? _controller.CoreWebView2 : null; } }
        public bool IsReady { get; private set; }
        public bool IsFailed { get; private set; }
        public bool IsDragging { get { return _dragging; } }
        public bool IsMouseDown { get { return _leftDown; } }
        public string LastError { get; private set; }
        public int WidthPx { get; private set; }
        public int HeightPx { get; private set; }
        public int LeftPx { get; private set; }
        public int TopPx { get; private set; }

        // PowerShell drains UI events cleanly on the WPF DispatcherTimer without cross-thread issues.
        public ConcurrentQueue<string> UiEvents { get; private set; }
        public ConcurrentQueue<string> WebMessages { get; private set; }

        public DirectCompPetWindow(int leftPx, int topPx, int widthPx, int heightPx) {
            UiEvents = new ConcurrentQueue<string>();
            WebMessages = new ConcurrentQueue<string>();
            LeftPx = leftPx;
            TopPx = topPx;
            WidthPx = Math.Max(120, widthPx);
            HeightPx = Math.Max(160, heightPx);
            _wndProc = new WndProcDelegate(WndProc);

            IntPtr hInstance = GetModuleHandle(null);
            if (!_classRegistered) {
                var wc = new WNDCLASSEX {
                    cbSize = (uint)Marshal.SizeOf(typeof(WNDCLASSEX)),
                    style = CS_DBLCLKS,
                    lpfnWndProc = _wndProc,
                    hInstance = hInstance,
                    hCursor = LoadCursor(IntPtr.Zero, new IntPtr(32512)), // IDC_ARROW
                    lpszClassName = ClassName
                };
                if (RegisterClassEx(ref wc) == 0) {
                    throw new InvalidOperationException("RegisterClassEx failed: " + Marshal.GetLastWin32Error());
                }
                _classRegistered = true;
            }

            Handle = CreateWindowEx(
                WS_EX_NOREDIRECTIONBITMAP | WS_EX_TOPMOST | WS_EX_TOOLWINDOW,
                ClassName,
                "Project ECHO Pet",
                WS_POPUP,
                LeftPx, TopPx, WidthPx, HeightPx,
                IntPtr.Zero, IntPtr.Zero, hInstance, IntPtr.Zero);
            if (Handle == IntPtr.Zero) {
                throw new InvalidOperationException("CreateWindowEx failed: " + Marshal.GetLastWin32Error());
            }

            Guid iid = new Guid("C37EA93A-E7AA-450D-B16F-9746CB0407F3");
            int hr = DCompositionCreateDevice(IntPtr.Zero, ref iid, out _dcompDevice);
            if (hr != 0 || _dcompDevice == null) {
                throw new InvalidOperationException("DCompositionCreateDevice failed: 0x" + hr.ToString("X8"));
            }
            hr = _dcompDevice.CreateTargetForHwnd(Handle, true, out _dcompTarget);
            if (hr != 0 || _dcompTarget == null) {
                throw new InvalidOperationException("CreateTargetForHwnd failed: 0x" + hr.ToString("X8"));
            }
            hr = _dcompDevice.CreateVisual(out _dcompVisual);
            if (hr != 0 || _dcompVisual == null) {
                throw new InvalidOperationException("CreateVisual failed: 0x" + hr.ToString("X8"));
            }
            hr = _dcompTarget.SetRoot(_dcompVisual);
            if (hr != 0) {
                throw new InvalidOperationException("SetRoot failed: 0x" + hr.ToString("X8"));
            }
            _dcompDevice.Commit();
        }

        public async Task<bool> InitializeWebViewAsync(string userDataFolder, string stageDir, string vendorDir, string modelDir, string claudeDir, string initialUrl) {
            try {
                _env = await CoreWebView2Environment.CreateAsync(null, userDataFolder, null);
                if (_disposed || Handle == IntPtr.Zero) return false;
                _controller = await _env.CreateCoreWebView2CompositionControllerAsync(Handle);
                if (_disposed || Handle == IntPtr.Zero) {
                    try { _controller.Close(); } catch {}
                    return false;
                }
                _controller.DefaultBackgroundColor = Color.FromArgb(0, 0, 0, 0);
                _controller.BoundsMode = CoreWebView2BoundsMode.UseRawPixels;
                _controller.Bounds = new Rectangle(0, 0, WidthPx, HeightPx);
                _controller.RootVisualTarget = _dcompVisual;
                _controller.IsVisible = true;
                _dcompDevice.Commit();

                var core = _controller.CoreWebView2;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.IsStatusBarEnabled = false;
                core.Settings.IsZoomControlEnabled = false;

                var allow = CoreWebView2HostResourceAccessKind.Allow;
                if (!string.IsNullOrEmpty(stageDir)) core.SetVirtualHostNameToFolderMapping("echo.stage", stageDir, allow);
                if (!string.IsNullOrEmpty(vendorDir)) core.SetVirtualHostNameToFolderMapping("echo.vendor", vendorDir, allow);
                if (!string.IsNullOrEmpty(modelDir)) core.SetVirtualHostNameToFolderMapping("echo.model", modelDir, allow);
                if (!string.IsNullOrEmpty(claudeDir)) core.SetVirtualHostNameToFolderMapping("echo.claude", claudeDir, allow);

                core.WebMessageReceived += (s, e) => {
                    try { WebMessages.Enqueue(e.TryGetWebMessageAsString()); } catch {}
                };
                core.Navigate(initialUrl);
                IsReady = true;
                UiEvents.Enqueue("webview_init");
                return true;
            } catch (Exception ex) {
                IsFailed = true;
                LastError = ex.Message;
                UiEvents.Enqueue("webview_failed|" + ex.Message);
                return false;
            }
        }

        public void Show() {
            if (_disposed || Handle == IntPtr.Zero) return;
            ShowWindow(Handle, SW_SHOWNOACTIVATE);
            SetWindowPos(Handle, HWND_TOPMOST, LeftPx, TopPx, WidthPx, HeightPx, SWP_NOACTIVATE | SWP_SHOWWINDOW);
            if (_controller != null) {
                _controller.IsVisible = true;
                try { _dcompDevice.Commit(); } catch {}
            }
        }

        public void Hide() {
            if (_disposed || Handle == IntPtr.Zero) return;
            if (_controller != null) _controller.IsVisible = false;
            ShowWindow(Handle, SW_HIDE);
        }

        public void SetBoundsPx(int leftPx, int topPx, int widthPx, int heightPx) {
            if (_disposed || Handle == IntPtr.Zero) return;
            LeftPx = leftPx;
            TopPx = topPx;
            bool resized = (widthPx != WidthPx || heightPx != HeightPx);
            WidthPx = Math.Max(120, widthPx);
            HeightPx = Math.Max(160, heightPx);
            SetWindowPos(Handle, HWND_TOPMOST, LeftPx, TopPx, WidthPx, HeightPx, SWP_NOACTIVATE);
            if (resized && _controller != null) {
                _controller.Bounds = new Rectangle(0, 0, WidthPx, HeightPx);
                try { _dcompDevice.Commit(); } catch {}
            }
        }

        public void ExecuteScript(string script) {
            if (_disposed || _controller == null || _controller.CoreWebView2 == null) return;
            try { var _ = _controller.CoreWebView2.ExecuteScriptAsync(script); } catch {}
        }

        static int LowWord(IntPtr p) { return (short)(p.ToInt64() & 0xFFFF); }
        static int HighWord(IntPtr p) { return (short)((p.ToInt64() >> 16) & 0xFFFF); }

        static CoreWebView2MouseEventVirtualKeys MapKeys(IntPtr wParam) {
            int k = (int)(wParam.ToInt64() & 0xFFFF);
            var vk = CoreWebView2MouseEventVirtualKeys.None;
            if ((k & 0x0001) != 0) vk |= CoreWebView2MouseEventVirtualKeys.LeftButton;
            if ((k & 0x0002) != 0) vk |= CoreWebView2MouseEventVirtualKeys.RightButton;
            if ((k & 0x0004) != 0) vk |= CoreWebView2MouseEventVirtualKeys.Shift;
            if ((k & 0x0008) != 0) vk |= CoreWebView2MouseEventVirtualKeys.Control;
            return vk;
        }

        IntPtr WndProc(IntPtr hwnd, uint msg, IntPtr wParam, IntPtr lParam) {
            switch (msg) {
                case WM_LBUTTONDOWN: {
                    _leftDown = true;
                    _dragging = false;
                    _holdingStage = false;
                    _downTickMs = Environment.TickCount;
                    GetCursorPos(out _downScreen);
                    _downClient = new WinPoint { X = LowWord(lParam), Y = HighWord(lParam) };
                    GetWindowRect(hwnd, out _downWinRect);
                    SetCapture(hwnd);
                    return IntPtr.Zero;
                }
                case WM_MOUSEMOVE: {
                    int cx = LowWord(lParam), cy = HighWord(lParam);
                    if (_leftDown) {
                        WinPoint cur;
                        GetCursorPos(out cur);
                        int dx = cur.X - _downScreen.X;
                        int dy = cur.Y - _downScreen.Y;
                        int heldMs = unchecked(Environment.TickCount - (int)_downTickMs);
                        // Hold >=300ms inside upper head area engages sustained head-patting without moving window!
                        bool inHeadZone = _downClient.Y < (int)(HeightPx * 0.36);
                        if (!_dragging && !_holdingStage && inHeadZone && heldMs >= 300 && Math.Abs(dx) <= 14 && Math.Abs(dy) <= 14 && _controller != null) {
                            _holdingStage = true;
                            try { _controller.SendMouseInput(CoreWebView2MouseEventKind.LeftButtonDown, CoreWebView2MouseEventVirtualKeys.LeftButton, 0, new Point(_downClient.X, _downClient.Y)); } catch {}
                        }
                        if (!_dragging && !_holdingStage && (Math.Abs(dx) > 6 || Math.Abs(dy) > 6)) {
                            _dragging = true;
                        }
                        if (_dragging) {
                            LeftPx = _downWinRect.Left + dx;
                            TopPx = _downWinRect.Top + dy;
                            SetWindowPos(hwnd, IntPtr.Zero, LeftPx, TopPx, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
                            UiEvents.Enqueue("drag_move|" + LeftPx + "|" + TopPx);
                            return IntPtr.Zero;
                        }
                    }
                    if (_controller != null) {
                        try { _controller.SendMouseInput(CoreWebView2MouseEventKind.Move, MapKeys(wParam), 0, new Point(cx, cy)); } catch {}
                    }
                    return IntPtr.Zero;
                }
                case WM_LBUTTONUP: {
                    int cx = LowWord(lParam), cy = HighWord(lParam);
                    bool wasDown = _leftDown;
                    bool wasDragging = _dragging;
                    bool wasHolding = _holdingStage;
                    _leftDown = false;
                    _dragging = false;
                    _holdingStage = false;
                    ReleaseCapture();
                    if (wasDragging) {
                        UiEvents.Enqueue("drag_end|" + LeftPx + "|" + TopPx);
                    } else if (wasHolding && _controller != null) {
                        try { _controller.SendMouseInput(CoreWebView2MouseEventKind.LeftButtonUp, CoreWebView2MouseEventVirtualKeys.None, 0, new Point(cx, cy)); } catch {}
                    } else if (wasDown && _controller != null) {
                        // Forward quick tap into Live2D stage (head pet / horn / cheek / tail / cloud).
                        var pt = new Point(cx, cy);
                        try {
                            _controller.SendMouseInput(CoreWebView2MouseEventKind.LeftButtonDown, CoreWebView2MouseEventVirtualKeys.LeftButton, 0, pt);
                            _controller.SendMouseInput(CoreWebView2MouseEventKind.LeftButtonUp, CoreWebView2MouseEventVirtualKeys.None, 0, pt);
                        } catch {}
                    }
                    return IntPtr.Zero;
                }
                case WM_LBUTTONDBLCLK: {
                    _leftDown = false;
                    _dragging = false;
                    ReleaseCapture();
                    UiEvents.Enqueue("dblclick");
                    return IntPtr.Zero;
                }
                case WM_RBUTTONDOWN: {
                    return IntPtr.Zero;
                }
                case WM_RBUTTONUP: {
                    WinPoint cur;
                    GetCursorPos(out cur);
                    UiEvents.Enqueue("rclick|" + cur.X + "|" + cur.Y);
                    return IntPtr.Zero;
                }
                case WM_MOUSEWHEEL: {
                    int keys = (int)(wParam.ToInt64() & 0xFFFF);
                    int delta = (short)((wParam.ToInt64() >> 16) & 0xFFFF);
                    if ((keys & 0x0008) != 0) { // Ctrl + Wheel resizes pet smoothly
                        UiEvents.Enqueue("wheel_resize|" + delta);
                    }
                    return IntPtr.Zero;
                }
                case WM_CAPTURECHANGED: {
                    if (_dragging) UiEvents.Enqueue("drag_end|" + LeftPx + "|" + TopPx);
                    if (_holdingStage && _controller != null) {
                        try { _controller.SendMouseInput(CoreWebView2MouseEventKind.LeftButtonUp, CoreWebView2MouseEventVirtualKeys.None, 0, new Point(_downClient.X, _downClient.Y)); } catch {}
                    }
                    _leftDown = false;
                    _dragging = false;
                    _holdingStage = false;
                    return IntPtr.Zero;
                }
            }
            return DefWindowProc(hwnd, msg, wParam, lParam);
        }

        public void Dispose() {
            if (_disposed) return;
            _disposed = true;
            try { if (_controller != null) _controller.Close(); } catch {}
            _controller = null;
            _env = null;
            if (_dcompVisual != null) { try { Marshal.ReleaseComObject(_dcompVisual); } catch {} _dcompVisual = null; }
            if (_dcompTarget != null) { try { Marshal.ReleaseComObject(_dcompTarget); } catch {} _dcompTarget = null; }
            if (_dcompDevice != null) { try { Marshal.ReleaseComObject(_dcompDevice); } catch {} _dcompDevice = null; }
            if (Handle != IntPtr.Zero) {
                try { DestroyWindow(Handle); } catch {}
                Handle = IntPtr.Zero;
            }
        }
    }
}
