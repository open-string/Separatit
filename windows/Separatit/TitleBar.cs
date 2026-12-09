using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;

namespace Separatit;

// Colors a window's title bar like the surface beneath it, as the Mac's title bar blends into the mixer.
// Windows 10 takes only the dark title bar. Windows 11 also takes the caption color and rounds borderless windows.
internal static class TitleBar
{
    private const int DarkModeBefore20H1 = 19, DarkMode = 20, CornerPreference = 33, CaptionColor = 35;
    private const int RoundCorners = 2;

    internal static void Apply(Window window, bool dark, Color caption, bool round = false)
    {
        var handle = new WindowInteropHelper(window).Handle;
        if (handle == IntPtr.Zero)
        {
            void Initialized(object? sender, EventArgs args)
            {
                window.SourceInitialized -= Initialized;
                Apply(window, dark, caption, round);
            }
            window.SourceInitialized += Initialized;
            return;
        }
        int on = dark ? 1 : 0;
        if (DwmSetWindowAttribute(handle, DarkMode, ref on, sizeof(int)) != 0)
            DwmSetWindowAttribute(handle, DarkModeBefore20H1, ref on, sizeof(int));
        int color = caption.R | caption.G << 8 | caption.B << 16;
        DwmSetWindowAttribute(handle, CaptionColor, ref color, sizeof(int));
        if (round)
        {
            int corners = RoundCorners;
            DwmSetWindowAttribute(handle, CornerPreference, ref corners, sizeof(int));
        }
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
}
